# SQL corpus: synthetic domain data and complex-SQL tests

Synthetic datasets for business domains, plus moderate-to-complex Snowflake SQL cases. Each case is converted with
sql2iceberg, run on local Spark with Iceberg tables, and the result is compared with an expected result that comes
from a hand-written DuckDB oracle. Everything runs offline. Built with AI assistance.

Domains: `retail` (12 cases), `finance` (10), `logistics` (10), `healthcare_claims` (10).

## Layout

```
tests/corpus/
  tools/generate_data.py   seeded generator (python generate_data.py retail [--size full] [--check])
  tools/run_oracle.py      runs every oracle.sql in DuckDB and writes / checks expected.csv
  tools/corpus_lib.py      shared helpers (schema, loading, canonical values, comparison)
  conftest.py, test_corpus.py
  <domain>/schema.yaml     tables, columns, types, keys, seed
  <domain>/data/           committed `ci` size seed files (Parquet) and checksums.json
  <domain>/cases/<id>/     source.sql, oracle.sql, expected.csv, case.yaml
```

## Running

```
pip install duckdb pyyaml pyarrow 'pyspark>=3.5,<4.2'
pytest tests/corpus -k "not converted"                 # data, case files, oracle checks (seconds)
ICEBERG_JAR=/path/iceberg-spark-runtime-4.1_2.13-1.12.0.jar pytest tests/corpus   # adds the Spark/Iceberg runs (~2 min)
```

The Spark runs need Java 17 and a local Iceberg runtime jar (`ICEBERG_JAR`, or a jar in the repo's `jars/` folder);
without one they are skipped with that reason. They are marked `spark`, so `pytest -m "not spark"` leaves them out.
Run `tests/corpus` on its own: if another test already started a Spark session without the corpus catalog, the Spark
runs skip with a message saying so.

Full-size data (up to about 100,000 rows per table, generated on demand into `<domain>/data_full/`, not committed) is
tested only on request: `pytest tests/corpus -m corpus_full`. Those tests run the oracle live on the full data (there is
no stored expected result) and compare it with the converted SQL on Spark.

Tested with: Python 3.13.17, DuckDB 2.0.1, SQLGlot 30.30.0, PySpark 4.1.4, Iceberg runtime 1.12.0 (Spark 4.1, Scala 2.13),
Spark session time zone UTC, ANSI mode as the Spark 4 default (on).

## What a case is

- `source.sql`: Snowflake SQL, one or more statements. The last statement returns the result. Table names are unqualified.
- `oracle.sql`: the same question written by hand for DuckDB, not produced by SQLGlot or by the converter. Several oracles
  use a different method on purpose (epoch arithmetic instead of DATEDIFF, UPDATE + INSERT instead of MERGE, own date spine).
- `expected.csv`: the result of `oracle.sql` on the seed data. NULL is written as `\N`, so NULL and empty string differ.
  Regenerate with `python tests/corpus/tools/run_oracle.py`; `--check` compares without writing.
- `case.yaml`: id, domain, source_dialect, complexity (L2 or L3), constructs used, `order_sensitive`, `float_tolerance`,
  `shared_parser` (true if the oracle shares the SQLGlot parser with the package; none do today), `expected_outcome`
  (`pass` or `xfail` with `xfail_reason`) and notes on every place where Snowflake and DuckDB could differ, with the
  official documentation links. Where a difference could change the result, the data or query avoids it and the note says so.

### Test behaviour

- Every stored `expected.csv` is compared with a fresh oracle run.
- A converted case that returns a different result is a real failure. Nobody should edit `expected.csv` to make it pass.
- A construct the converter reports as unsupported is declared `expected_outcome: xfail` with a reason. xfail is strict:
  if the case starts to pass, the test fails until the case is changed to `pass`.
- Seed data is checked against `checksums.json` (content hash per table) by regenerating it from the seed in schema.yaml.

### Adding a case

1. Write `source.sql` (Snowflake) and `oracle.sql` (DuckDB) under `<domain>/cases/<new_id>/`. Order results totally, or
   set `order_sensitive: false`. Always state `NULLS FIRST/LAST` for nullable sort keys.
2. Write `case.yaml` (copy an existing one). Reason through the dialect differences before trusting the result.
3. `python tests/corpus/tools/run_oracle.py`, read `expected.csv`, then run `pytest tests/corpus`.

To use the harness for your own SQL, copy a case folder, replace the two SQL files, and regenerate `expected.csv`.

## File formats (public contract)

`schema.yaml` and `case.yaml` carry `format_version: 1`. Other tools may read them. Any change to a field's meaning, or
removing a field, needs a new `format_version`; adding optional fields does not. The readers in `corpus_lib.py` refuse
unknown versions.

## Data

Synthetic and deterministic: `random.Random(seed)` only, no network, no clock; the seed is in `schema.yaml`. Values are
obviously fake (`@example.test` e-mail addresses, made-up names). `ci` size is committed (hundreds to a few thousand rows per
table); `--size full` writes up to about tens of thousands of rows per table to `<domain>/data_full/` (not committed).
Planted edge cases in retail: NULL and empty string in the same column, repeated customer ids (late-arriving rows) and
retransmitted events, soft deletes, padded and mixed-case strings, unicode names, zero and negative amounts, half-way
rounding ties, month-end and leap-day timestamps, timestamps around US daylight-saving changes (stored without time zone),
JSON with missing keys and arrays of different length, skewed customer and product popularity, a 35-column customer table.

Licenses: code in this folder is MIT like the package; the generated datasets and case files are CC-BY-4.0 (see `LICENSE-DATA.md`).

## What is not covered

- Expected results come from DuckDB and from reasoning about Snowflake's documented behavior. **No query has been run on a
  real Snowflake account**, so a difference that neither the documentation nor the data checks expose could remain.
- The converted SQL is run through `convert_statement` one statement at a time. The generated PySpark scripts
  (`run_all.py`, per-CTE DataFrame steps) are not exercised by this corpus yet.
- Only Snowflake as the source dialect, and only Spark 4.1 with the Hadoop catalog as the target.
- Full-size runs compare the converter with the oracle only; they say nothing about Snowflake itself.
- Time zones: `logistics` uses `timestamptz` columns (UTC instants). Results never return a time-zone-aware column, because PySpark
  hands those back in the driver machine's zone; queries convert to local wall-clock values, dates, strings or numbers inside the SQL.
  Some notes there rest on documented-but-unverified Snowflake assumptions (stated in each case.yaml).
