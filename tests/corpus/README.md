# SQL corpus: synthetic domain data and complex-SQL tests

Synthetic datasets for business domains, plus moderate-to-complex Snowflake SQL cases. Each case is converted with
sql2iceberg and checked two ways on local Spark with Iceberg tables: the converted Spark SQL, and the **generated PySpark script**
(the code a migration would run). Both results are compared with an expected result that comes from a hand-written DuckDB
oracle. Everything runs offline. Built with AI assistance.

Domains: `retail` (12 cases), `finance` (10), `logistics` (10), `healthcare_claims` (10).

## Domains and cases

Each domain has its own seed data and cases. Row counts are for the committed `ci` size; `--size full` generates more. The table below each domain lists every case with its level and main constructs (the full list is in each `case.yaml`).

### retail (12 cases, 10 tables)

orders, customers, products, returns, promotions and web events. Late-arriving customer rows, SCD2, JSON event payloads, a 35-column customer table.

| Table | Columns | Rows |
|---|---|---|
| `dim_date` | 10 | 1096 |
| `customers` | 35 | 400 |
| `customer_dim_scd2` | 6 | 217 |
| `customer_stage` | 4 | 91 |
| `products` | 11 | 60 |
| `promotions` | 6 | 12 |
| `orders` | 9 | 1500 |
| `order_items` | 8 | 3863 |
| `returns` | 6 | 282 |
| `events` | 6 | 2778 |

| Case | Level | Main constructs | Expected |
|---|---|---|---|
| `cohort_retention` | L3 | multi-CTE, JOIN, MIN aggregate, DATE_TRUNC, CAST AS DATE, DATEDIFF month | pass |
| `date_spine_generator` | L2 | GENERATOR, SEQ4, ROW_NUMBER window, DATEADD, TABLE(), LEFT JOIN | xfail |
| `date_spine_moving_avg` | L3 | multi-CTE, calendar spine from dim_date, LEFT JOIN, COALESCE, IFF, SUM/AVG/COUNT window ROWS 6 PRECEDING | pass |
| `dedup_customers_latest` | L2 | CTE, SELECT * with QUALIFY, ROW_NUMBER dedup, COUNT_IF, NULLIF, TRIM | pass |
| `flatten_purchase_lines` | L3 | multi-CTE, PARSE_JSON, LATERAL FLATTEN, VARIANT path access (:), cast with ::, ARRAY_SIZE | pass |
| `monthly_orders_to_char` | L2 | TO_CHAR with format string on a TIMESTAMP_NTZ column, GROUP BY expression, COUNT, SUM decimal, ORDER BY | pass |
| `monthly_revenue_running_total` | L2 | CTE, JOIN, DATE_TRUNC, CAST AS DATE, GROUP BY, SUM window ROWS UNBOUNDED PRECEDING | pass |
| `returns_by_category` | L2 | JOIN, LEFT JOIN, GROUP BY, COUNT_IF, IFF, conditional aggregation | pass |
| `scd2_merge` | L3 | CREATE OR REPLACE TABLE AS, MERGE INTO, WHEN MATCHED UPDATE, WHEN NOT MATCHED INSERT, UNION ALL staging, JOIN | pass |
| `segments_set_ops` | L3 | multi-CTE, INTERSECT, EXCEPT, UNION ALL, correlated scalar subquery, EXISTS | pass |
| `sessionization_funnel` | L3 | multi-CTE, QUALIFY dedup, LAG window, DATEDIFF second, IFF, running SUM window | pass |
| `top_customers_by_region` | L2 | CTE, JOIN, GROUP BY, COUNT DISTINCT, RANK window, QUALIFY | pass |

### finance (10 cases, 9 tables)

accounts, transactions, FX rates and balances. Wide transaction table, as-of joins on FX rates, SCD2 account status, corrections to merge.

| Table | Columns | Rows |
|---|---|---|
| `dim_date` | 10 | 1096 |
| `customers` | 14 | 165 |
| `accounts` | 12 | 220 |
| `account_status_history` | 5 | 344 |
| `merchants` | 7 | 60 |
| `transactions` | 37 | 3272 |
| `fx_rates` | 5 | 2322 |
| `balances` | 6 | 2469 |
| `txn_corrections` | 6 | 70 |

| Case | Level | Main constructs | Expected |
|---|---|---|---|
| `balance_reconciliation` | L3 | multi-CTE, QUALIFY dedup, LEFT JOIN, CROSS JOIN with calendar (dim_date) spine, SUM window ROWS UNBOUNDED PRECEDING, INTERSECT | pass |
| `dedup_transactions_latest` | L2 | CTE, SELECT * with QUALIFY, ROW_NUMBER dedup, COUNT_IF, IFF, PARSE_JSON | pass |
| `fee_pivot_by_currency` | L2 | CTE, QUALIFY, ROW_NUMBER dedup, IFF, conditional aggregation, pivot-style columns | pass |
| `fx_asof_usd_totals` | L3 | multi-CTE, QUALIFY dedup, LEFT JOIN with inequality (as-of join), QUALIFY ROW_NUMBER over join, ORDER BY ... DESC NULLS LAST, IFF | pass |
| `merge_corrections` | L3 | CREATE OR REPLACE TABLE AS with CTE, QUALIFY dedup, MERGE INTO, WHEN MATCHED AND ... THEN DELETE, WHEN MATCHED AND ... THEN UPDATE, WHEN NOT MATCHED AND ... THEN INSERT | pass |
| `peer_outliers_correlated` | L3 | multi-CTE, QUALIFY dedup, JOIN, GROUP BY, correlated scalar subquery with AVG, EXISTS | pass |
| `rolling_30d_outflow` | L3 | multi-CTE, QUALIFY dedup, CROSS JOIN with calendar (dim_date) spine, LEFT JOIN, COALESCE, SUM window ROWS 29 PRECEDING | pass |
| `running_balance_month_end` | L2 | CTE, QUALIFY, ROW_NUMBER dedup, SUM window ROWS UNBOUNDED PRECEDING, MAX/MIN/COUNT window with PARTITION BY, DATE_TRUNC | pass |
| `status_asof_buckets` | L3 | multi-CTE, QUALIFY dedup, SCD2 as-of join with BETWEEN, LAG window, COALESCE, DATEDIFF day | pass |
| `top_merchants_per_month` | L2 | CTE, JOIN, GROUP BY, COUNT DISTINCT, SUM window PARTITION BY, QUALIFY | pass |

### logistics (10 cases, 9 tables)

shipments, scan events and device telemetry across time zones. DST and local-midnight edge cases, `timestamptz`, JSON telemetry arrays of different length.

| Table | Columns | Rows |
|---|---|---|
| `dim_date` | 10 | 1096 |
| `carriers` | 6 | 6 |
| `depots` | 8 | 12 |
| `routes` | 7 | 42 |
| `shipments` | 39 | 900 |
| `shipment_events` | 9 | 4841 |
| `devices` | 6 | 60 |
| `device_assignments` | 6 | 229 |
| `device_readings` | 7 | 4185 |

| Case | Level | Main constructs | Expected |
|---|---|---|---|
| `assignment_asof_join` | L3 | multi-CTE, QUALIFY dedup, LEFT JOIN as-of range join, open-ended interval (valid_to NULL), EXCEPT, INTERSECT | pass |
| `carrier_scorecard` | L2 | JOIN, GROUP BY, COUNT_IF, IFF, conditional aggregation, SUM decimal | pass |
| `device_sessions_gap` | L3 | multi-CTE, QUALIFY dedup, LAG window, DATEDIFF second, IFF, running SUM window ROWS UNBOUNDED PRECEDING | pass |
| `events_per_local_day_dst` | L2 | CTE, QUALIFY dedup, CONVERT_TIMEZONE 3-argument, CAST AS TIMESTAMP_NTZ, CAST AS DATE, UNION ALL windows | pass |
| `flatten_telemetry_payload` | L3 | multi-CTE, QUALIFY dedup, PARSE_JSON, LATERAL FLATTEN, VARIANT path access (:), nested path doc:geo.lat | pass |
| `hop_dwell_percentiles` | L3 | multi-CTE, QUALIFY dedup, LAG window x2, string concatenation ||, DATEDIFF second, IN list | pass |
| `incremental_event_merge` | L3 | CREATE OR REPLACE TABLE AS, QUALIFY dedup in CTAS, MERGE INTO, WHEN MATCHED AND condition UPDATE, WHEN NOT MATCHED INSERT, subquery source with QUALIFY | pass |
| `late_event_dedup` | L2 | CTE, QUALIFY, ROW_NUMBER dedup, COUNT_IF, IFF, DATEDIFF second | pass |
| `on_time_local_sla` | L3 | multi-CTE, QUALIFY dedup x2, CONVERT_TIMEZONE 3-argument, CAST AS TIMESTAMP_NTZ, CAST AS DATE, DATE_TRUNC | pass |
| `top_lanes_per_carrier` | L2 | JOIN, GROUP BY, SUM decimal, MIN, COUNT_IF, RANK window over aggregate | pass |

### healthcare_claims (10 cases, 9 tables)

members, eligibility, claims and providers. Entirely synthetic, with no real codes or people. Reversals and adjustments, coverage gaps and overlaps.

| Table | Columns | Rows |
|---|---|---|
| `dim_date` | 10 | 1096 |
| `plans` | 8 | 6 |
| `members` | 14 | 560 |
| `eligibility_spans` | 6 | 817 |
| `providers` | 9 | 80 |
| `provider_updates` | 4 | 64 |
| `dx_categories` | 4 | 36 |
| `claims` | 18 | 2094 |
| `claim_lines` | 37 | 5464 |

| Case | Level | Main constructs | Expected |
|---|---|---|---|
| `allowed_vs_paid_by_plan` | L2 | CTE, QUALIFY dedup, ROW_NUMBER, multi-table JOIN, COUNT_IF, SUM | pass |
| `claim_cost_percentiles` | L3 | multi-CTE, QUALIFY dedup, JOIN, SUM, HAVING, PERCENTILE_CONT WITHIN GROUP | pass |
| `claims_vs_eligibility_segments` | L3 | multi-CTE, QUALIFY dedup, correlated NOT EXISTS with BETWEEN range, EXCEPT, INTERSECT, UNION ALL | pass |
| `diagnosis_category_pivot` | L3 | multi-CTE, QUALIFY dedup, PARSE_JSON, LATERAL FLATTEN, VARIANT path access (:), cast with :: | pass |
| `eligibility_gaps` | L2 | CTE, LAG window, DATEDIFF day, CASE, COUNT DISTINCT, SUM/MIN/MAX | pass |
| `member_months_pmpm` | L3 | multi-CTE, calendar spine from dim_date, LAST_DAY, range JOIN (overlap predicate), SELECT DISTINCT, QUALIFY dedup | pass |
| `net_paid_after_reversals` | L2 | CTE, QUALIFY dedup, ROW_NUMBER, COUNT_IF, IFF, conditional aggregation | pass |
| `provider_merge_incremental` | L3 | CREATE OR REPLACE TABLE AS, MERGE INTO, WHEN MATCHED AND condition UPDATE, WHEN NOT MATCHED INSERT, IS DISTINCT FROM, string concatenation || | pass |
| `provider_top3_by_specialty` | L2 | CTE, QUALIFY dedup, ROW_NUMBER window, QUALIFY top-N, JOIN, SUM | pass |
| `readmission_30day` | L3 | multi-CTE, QUALIFY dedup, LAG window, DATEDIFF day, IFF, correlated EXISTS subquery | pass |

## Layout

```
tests/corpus/
  tools/generate_data.py   seeded generator (python generate_data.py retail [--size full] [--check])
  tools/run_oracle.py      runs every oracle.sql in DuckDB and writes / checks expected.csv
  tools/corpus_lib.py      shared helpers (schema, loading, canonical values, comparison)
  conftest.py, test_corpus.py           data, oracle and converted-SQL tests
  test_corpus_pyspark.py                generated PySpark scripts: generate, run, compare
  <domain>/schema.yaml     tables, columns, types, keys, seed
  <domain>/data/           committed `ci` size seed files (Parquet) and checksums.json
  <domain>/cases/<id>/     source.sql, oracle.sql, expected.csv, case.yaml
```

## Running

```
pip install duckdb pyyaml pyarrow 'pyspark>=3.5,<4.2'
pytest tests/corpus -m "not spark"                     # data, case files, oracle checks, script generation (seconds)
ICEBERG_JAR=/path/iceberg-spark-runtime-4.1_2.13-1.12.0.jar pytest tests/corpus   # adds the Spark/Iceberg runs (~4 min)
```

The Spark runs need Java 17 and a local Iceberg runtime jar (`ICEBERG_JAR`, or a jar in the repo's `jars/` folder);
without one they are skipped with that reason. They are marked `spark`, so `pytest -m "not spark"` leaves them out.
Run `tests/corpus` on its own: if another test already started a Spark session without the corpus catalog, the Spark
runs skip with a message saying so.

On **Windows**, the Hadoop catalog needs `winutils.exe` (set `HADOOP_HOME`); without it the Spark runs fail when the first namespace is
created. The simplest route is WSL or Linux, which is where these tests were run. On Windows without winutils, the offline
tests (`-m "not spark"`) still run, and the stand-alone-script test is skipped.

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

### Two ways each case is run on Spark

1. **Converted SQL** (`test_corpus.py`): each statement goes through `convert_statement` and the result runs with `spark.sql`.
   The final rows are compared with `expected.csv`, including ORDER BY when the case is order-sensitive.
2. **Generated PySpark script** (`test_corpus_pyspark.py`): the case's SQL goes through the same code path as
   `sql2iceberg pyspark` (`detect_path`, then `pyspark_outputs`). A corpus case ends in a SELECT, so its last statement is wrapped as
   `CREATE OR REPLACE TABLE corpus_result AS <select>`; that is the form a migration persists, and it makes the generator build
   DataFrame steps for CTEs, joins, windows, pivots and set operations. The script is run against the seeded Iceberg tables and the
   `corpus_result` table it writes is compared with `expected.csv`. Each case runs in two modes: `auto` (the default: DataFrame steps for
   complex queries) and `mixed` (DataFrame steps wherever the generator can build them). One case also runs as a separate
   `python script.py` process with its own Spark session (skipped on Windows).

   What is real: the generated script text and everything it executes. What is replaced: the JDBC copy from the source database. The
   script's `SOURCES` map is emptied, because the seed tables are already in the catalog under the names the script expects; the
   offline test checks that every table the script would copy exists in the domain's `schema.yaml`. Rows are compared **without regard to
   order**, since a table has no row order; use path 1 to check ORDER BY. A guard test fails if fewer than three cases per domain
   produce DataFrame steps, so the suite cannot quietly test only plain Spark SQL.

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
- The generated per-file PySpark scripts are run (see "Two ways each case is run"), but not through `run_all.py` and not with
  the JDBC ingest step, which needs a real source database. Their ordering of rows is not checked. Scripts that depend on other
  scripts (several SQL files in one folder) are not covered: each corpus case is one file.
- Only Snowflake as the source dialect, and only Spark 4.1 with the Hadoop catalog as the target.
- Full-size runs compare the converter with the oracle only; they say nothing about Snowflake itself.
- Time zones: `logistics` uses `timestamptz` columns (UTC instants). Results never return a time-zone-aware column, because PySpark
  hands those back in the driver machine's zone; queries convert to local wall-clock values, dates, strings or numbers inside the SQL.
  Some notes there rest on documented-but-unverified Snowflake assumptions (stated in each case.yaml).
