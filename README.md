<p align="center">
  <img src="https://raw.githubusercontent.com/jey1987-cmd/sql2iceberg/main/docs/assets/logo.png" alt="sql2iceberg: SQL to PySpark to Apache Iceberg" width="520">
</p>

<p align="center">
  <a href="https://pypi.org/project/sql2iceberg/"><img alt="PyPI" src="https://img.shields.io/pypi/v/sql2iceberg"></a>
  <a href="https://pypi.org/project/sql2iceberg/"><img alt="Python versions" src="https://img.shields.io/pypi/pyversions/sql2iceberg"></a>
  <a href="https://github.com/jey1987-cmd/sql2iceberg/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/jey1987-cmd/sql2iceberg/actions/workflows/ci.yml/badge.svg"></a>
  <a href="https://github.com/jey1987-cmd/sql2iceberg/blob/main/LICENSE"><img alt="License: MIT" src="https://img.shields.io/pypi/l/sql2iceberg"></a>
</p>

# sql2iceberg

Take the SQL in your code base, convert it to **PySpark**, persist the result as **Apache Iceberg** tables, expose those
tables to **Snowflake, AWS (Glue/Athena) and GCP (BigQuery)**, and **validate** the migration.

**Built for any SQL code base and any industry, tested end to end on Snowflake.** A bundled SQL corpus (retail, finance, logistics, healthcare claims; 64 complex cases in Snowflake, PostgreSQL and Oracle SQL) lets you [validate the conversion before you migrate](#validate-before-you-migrate-pick-a-corpus-convert-test). Snowflake, Postgres, MySQL, SQL Server and Oracle SQL are
parsed and converted (any dialect SQLGlot supports can be added). The full path, source to Iceberg to three target platforms, was
run against real Snowflake, AWS and Google Cloud accounts; the other databases are experimental.

**New to this? In plain words:** you point the tool at a folder of SQL files. For each file it writes a PySpark script that copies the
tables it needs from your database, does the same transformation, and saves the result as an Iceberg table. Simple queries stay as
SQL; complex ones (CTEs, subqueries, window functions, UNION, PIVOT) are built step by step with PySpark DataFrames. The output folder
has a README with the order to run things in, and a ready-made check that compares the results with your original SQL.
**[Start with the step-by-step guide](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/getting-started.md)**, no Spark knowledge needed.

**Status: alpha.** One source platform (Snowflake) and three target platforms were exercised against real
accounts; everything else is written but untested and labelled so. See [what was tested](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/environments.md#what-was-tested)
and [what is not supported yet](#limitations).

```
your code ──detect──▶ SQL ──convert──▶ Spark SQL ──generate──▶ PySpark job ──run──▶ Iceberg on S3 / GCS
                                                                                      │
                          validate ◀──── counts, nulls, sums ────────────────────────┤
                                                                                      ├─▶ Snowflake (external Iceberg table)
                                                                                      ├─▶ AWS Glue / Athena
                                                                                      └─▶ BigQuery (BigLake)
```

## Table of contents

- [Core capabilities](#core-capabilities)
- [Step-by-step guide for beginners](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/getting-started.md)
- [Install](#install)
- [Environment dependencies (summary)](#environment-dependencies-summary)
- [Quick start](#quick-start)
- [Validate before you migrate: pick a corpus, convert, test](#validate-before-you-migrate-pick-a-corpus-convert-test)
- [Python API](#python-api)
- [Documentation](#documentation)
- [Getting help and reporting problems](#getting-help-and-reporting-problems)
- [Limitations](#limitations)
- [License](#license)

## Core capabilities

| # | Capability | Command / API | Status |
|---|---|---|---|
| 1 | **Detect** the SQL platform and find SQL in `.sql`, `.py`, `.ipynb` | `detect`, `detect_platform()` | Snowflake tested; other dialects parse via SQLGlot |
| 2 | **Connect** to the source (you set up authentication first) | `connectors.get_connector()` | Snowflake tested live; Postgres, MySQL, SQL Server, Oracle **experimental** (mock-tested only) |
| 3 | **Convert** to Spark SQL and flag what cannot be trusted | `convert`, `convert_statement()` | tested |
| 4 | **Generate PySpark jobs**, one per SQL file: JDBC read, write Iceberg; Spark SQL for simple statements, DataFrame steps mixed with Spark SQL for complex ones | `pyspark`, `pyspark_scripts()` | tested end to end (Snowflake to Iceberg on S3 and on GCS) |
| 5 | **Expose** Iceberg tables to other platforms | `publish`, `publish.*Publisher` | Snowflake, AWS Glue/Athena, BigQuery all tested live |
| 6 | **Validate** counts, non-null counts and column sums across platforms | `validate`, `validate.validate()` | tested live across four platforms |
| 7 | **Report**: converted PySpark, plan of changes, validation results (Markdown and JSON) | all commands | tested |
| 8 | **Trace** every step with timings, secrets redacted | `--trace trace.jsonl`, `tracing.span()` | tested |
| 9 | **Diagnose** your environment; open a pre-filled GitHub issue | `doctor`, `issue` | tested |

Safety defaults: `publish` prints a plan and changes nothing unless you pass `--apply`; credentials are only read from
environment variables or your cloud profile; generated scripts never contain secrets.

## Install

```bash
pip install sql2iceberg                       # core: detect + convert (needs only sqlglot)
pip install "sql2iceberg[spark]"              # run the generated PySpark jobs locally
pip install "sql2iceberg[snowflake,aws,gcp]"  # connectors and publishers you need
pip install "sql2iceberg[all]"                # spark + snowflake + aws + gcp
pip install "sql2iceberg[pytest]"             # pytest plugin and fixtures
```

Extras: `spark`, `snowflake`, `postgres`, `mysql`, `mssql`, `oracle`, `aws`, `gcp`, `pytest`, `all`, `dev`.

## Environment dependencies (summary)

| Needed for | Requirement |
|---|---|
| everything | Python 3.10 or newer |
| running generated Spark jobs | **Java 17** (Java 21 should work), `pyspark` 4.0 or 4.1 (the default Iceberg jar is for Spark 4.1; `pip install "sql2iceberg[spark]"` installs a matching one). Do not set `SPARK_HOME` to another Spark. |
| Iceberg tables | Iceberg Spark runtime jar matching your Spark (we used `iceberg-spark-runtime-4.1_2.13-1.12.0`) |
| Iceberg on S3 / GCS | `iceberg-aws-bundle` / `iceberg-gcp-bundle` jars |
| reading the source over JDBC | the JDBC driver jar (we used `snowflake-jdbc-3.19.0`) |
| Snowflake | account, role that can create external volumes, catalog integrations and Iceberg tables; a warehouse |
| AWS | an AWS profile or environment credentials with S3, Glue and (to count) Athena permissions |
| GCP | `gcloud auth login`, a project **with billing enabled**, a BigQuery connection to the bucket |
| behind a TLS-inspecting proxy | a CA bundle for Python and a Java truststore: see [troubleshooting](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/troubleshooting.md) |

Full details, versions we tested and the list of every package and jar: [docs/environments.md](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/environments.md) and
[docs/packages.md](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/packages.md). Run `sql2iceberg doctor` to check your machine.

## Quick start

```bash
# 1. which platform is this code base for, and what SQL is in it? (add --platform postgres|mysql|mssql|oracle|snowflake to override)
sql2iceberg detect path/to/code
# 2. generate one PySpark script per SQL file, plus a README, a run order and reports
sql2iceberg pyspark path/to/code --out out --platform snowflake --source-schema MY_DB.MY_SCHEMA \n    --jdbc-url "jdbc:snowflake://<account>.snowflakecomputing.com/?warehouse=<WH>&role=<ROLE>" --warehouse ./warehouse
#    for S3 use: --catalog-type jdbc --catalog-uri jdbc:sqlite:catalog.db --warehouse s3://my-bucket/warehouse --namespace live
# 3. read out/README.md (what was generated, in which order to run it, what to double-check), then run it
#    (set SNOWFLAKE_USER and SNOWFLAKE_PRIVATE_KEY_PATH or SNOWFLAKE_PASSWORD first)
python out/run_all.py
# 4. check the results against your original SQL (row counts, non-empty counts, column sums)
sql2iceberg validate out/reports/validate.json --out out/reports
# 5. expose the tables to other platforms: read the plan first, then --apply
sql2iceberg publish publish.json
sql2iceberg publish publish.json --apply
```

What `sql2iceberg pyspark` writes:

```
out/
  README.md                         start here: scripts in run order, what needs attention
  run_all.py                        runs all scripts in the right order
  scripts/<sql file>_pyspark.py     one PySpark script per SQL file
  reports/conversion_report.md      every statement: how it was converted, what to check
  reports/validate.json             ready-made check of the results (step 4)
```

`--mode auto` (default) keeps simple statements as Spark SQL and builds complex ones from DataFrame steps; `--mode sql` and
`--mode mixed` force one style; `--combined` also writes a single `scripts/pipeline_pyspark.py`. To convert without generating
code, use `sql2iceberg convert path/to/code --out out`.

Add `--trace trace.jsonl` to any command to record a timed trace of the run.
Worked examples from real runs (configs, plans, results): [docs/examples.md](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/examples.md).

## Validate before you migrate: pick a corpus, convert, test

Your SQL is not tied to one industry, and neither is the converter: the risky parts are constructs (window functions, `QUALIFY`,
`MERGE`, `FLATTEN`, pivots, time zones, rounding), not business domains. The repository ships a **SQL corpus**: synthetic data
for four domains (retail, finance, logistics, healthcare claims) and 64 moderate-to-complex SQL cases (42 Snowflake, 11 PostgreSQL, 11 Oracle), each with a hand-written
DuckDB oracle and a stored expected result. Use it to check that conversion works for the kind of SQL you have, in **your own**
Spark and Iceberg setup, before you trust any generated PySpark with real data.

**What this does and does not prove.** For every case the corpus runs both the converted Spark SQL and the **generated PySpark
script** (the same code path as `sql2iceberg pyspark`, in `auto` and `mixed` modes) on local Spark with Iceberg tables, and compares
the rows with the expected result. Two things are replaced: the JDBC copy from your source database (the seed tables are already
in Iceberg), and row order for the script path (a table has no order). It does not run `run_all.py` or scripts that depend on other
scripts. Expected results come from DuckDB plus the documented behaviour of the source dialect, not from a live Snowflake, PostgreSQL or Oracle
server. MySQL and SQL Server have no cases yet. Thirteen cases are recorded as known gaps (strict xfail): constructs where the converter does not
yet give the right answer, several of them without any warning (see [Known gaps](https://github.com/jey1987-cmd/sql2iceberg/blob/main/tests/corpus/README.md#known-gaps-the-13-xfail-cases)). A pass means "this construct converts and runs correctly on this data". It does not
replace the final check on your own data (step 5).

**1. Get the corpus.** It is in the source repository (and the sdist), not in the pip wheel.

```bash
git clone https://github.com/jey1987-cmd/sql2iceberg && cd sql2iceberg
pip install -e ".[spark]" duckdb pyyaml pyarrow pytest      # on Windows also: pip install tzdata
pytest tests/corpus -m "not spark"                          # seconds: data and oracles are consistent, every case generates a script
```

**2. Pick a domain and cases.** Choose by the constructs your SQL uses, not by industry. Each case lists its constructs in
`tests/corpus/<domain>/cases/<case>/case.yaml`; the full list is in [tests/corpus/README.md](https://github.com/jey1987-cmd/sql2iceberg/blob/main/tests/corpus/README.md).

| If your SQL has | Start with |
|---|---|
| `QUALIFY` / `ROW_NUMBER` de-duplication | `retail/dedup_customers_latest`, `logistics/late_event_dedup` |
| `MERGE`, slowly changing dimensions, incremental loads | `retail/scd2_merge`, `finance/merge_corrections`, `logistics/incremental_event_merge` |
| Sessionization, funnels, cohorts | `retail/sessionization_funnel`, `retail/cohort_retention` |
| Running totals, rolling windows, date spines | `finance/rolling_30d_outflow`, `retail/date_spine_moving_avg` |
| As-of joins, interval joins | `finance/fx_asof_usd_totals`, `logistics/assignment_asof_join` |
| `LATERAL FLATTEN` over JSON | `retail/flatten_purchase_lines`, `logistics/flatten_telemetry_payload` |
| Pivots, percentiles, top-N per group | `finance/fee_pivot_by_currency`, `healthcare_claims/claim_cost_percentiles`, `retail/top_customers_by_region` |
| Correlated subqueries, set operations | `finance/peer_outliers_correlated`, `retail/segments_set_ops` |
| PostgreSQL: `DISTINCT ON`, `FILTER`, `string_agg`, `AT TIME ZONE`, `percentile_cont`, `LATERAL` | `finance/pg_distinct_on_monthly_fees`, `healthcare_claims/pg_string_agg_claim_codes`, `logistics/pg_at_time_zone_local_deliveries`, `finance/pg_percentile_lateral_top3` |
| Oracle: `NVL`/`DECODE`, `LISTAGG`, `MINUS`/`INTERSECT`, `MONTHS_BETWEEN` | `finance/ora_nvl_decode_top_amounts`, `retail/ora_listagg_status_trail`, `logistics/ora_set_ops_lane_overlap`, `finance/ora_months_between_tenure` |
| Constructs that do not convert correctly yet (check yours): Oracle `ROWNUM`, `(+)`, `\|\|` with NULL, `ADD_MONTHS`, `TRUNC(n, d)`; PostgreSQL `::numeric`, integer `/`, `EXTRACT(DOW/EPOCH)`, `generate_series` in FROM, `jsonb_array_elements` | the 13 xfail cases, see [Known gaps](https://github.com/jey1987-cmd/sql2iceberg/blob/main/tests/corpus/README.md#known-gaps-the-13-xfail-cases) |
| Time zones and daylight saving | `logistics/events_per_local_day_dst`, `logistics/on_time_local_sla` |
| Coverage gaps, reversals, claims-style logic | `healthcare_claims/eligibility_gaps`, `healthcare_claims/net_paid_after_reversals` |

**3. Run the corpus through the converter on your machine.** This needs Java 17 and an Iceberg Spark runtime jar that matches your Spark
(see [environments](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/environments.md)). Without the jar the Spark tests are skipped with a message saying so.

```bash
export ICEBERG_JAR=/path/to/iceberg-spark-runtime-4.1_2.13-1.12.0.jar     # PowerShell: $env:ICEBERG_JAR = "C:/path/to/iceberg-spark-runtime-4.1_2.13-1.12.0.jar"
pytest tests/corpus -k retail                               # one domain, or one case: -k sessionization_funnel
pytest tests/corpus                                         # everything, about 4 minutes
```

On Windows the Hadoop catalog needs `winutils.exe` (`HADOOP_HOME`); WSL or Linux avoids that.
Each case runs twice on Spark: once as converted SQL (`test_converted_sql_matches_expected`) and once as the generated PySpark script
(`test_generated_pyspark_matches_expected[...-auto|-mixed]`).

Read the result like this: **passed** means the converted SQL and the generated script returned exactly the expected rows. **xfail** means a construct is known to
be unsupported (the reason is printed; today `GENERATOR/SEQ4`). **failed** means the conversion gave a different answer. That is a real
bug: do not edit `expected.csv`, [open an issue](#getting-help-and-reporting-problems).

**4. Convert your own SQL and check it on sample data.** Convert, read the findings, then prove the Spark SQL on a small sample.

```bash
sql2iceberg convert path/to/your/sql --out out          # read out/ for every statement that needs attention
sql2iceberg verify my_cases/monthly_revenue --iceberg   # runs one case folder on local Spark and Iceberg, compares with expected rows
```

A case folder is three files: `case.json` (the SQL, the table schemas, the expected-result schema, optional `"ordered"` and `"float_tolerance"`),
the sample table CSVs, and `expected.csv`, the rows your original SQL returns on that same sample. Export it from your own database.
Copy [examples/cases/qualify](https://github.com/jey1987-cmd/sql2iceberg/tree/main/examples/cases/qualify) as a template. For a bigger
suite with an oracle and typed data, copy a folder from `tests/corpus/<domain>/cases/` instead.

**5. Only then generate and run the PySpark jobs.** Follow the [Quick start](#quick-start): `sql2iceberg pyspark`, run on a small
data slice first, then `sql2iceberg validate` to compare row counts, non-null counts and sums with the source.

Everything in this section runs offline: no Snowflake account, no cloud, no model calls.

## Python API

```python
from sql2iceberg import detect_path, convert_statement
from sql2iceberg.pyspark_gen import MigrationConfig, pyspark_pipeline
from sql2iceberg.publish import SnowflakePublisher, SnowflakeTarget, tables_from_jdbc_catalog
from sql2iceberg.validate import validate, Target, ColumnSpec

stmts = detect_path("pipelines/", dialect="snowflake")
script, report = pyspark_pipeline(stmts, MigrationConfig(platform="snowflake", warehouse="s3://b/wh",
                                                         catalog_type="jdbc", catalog_uri="jdbc:sqlite:catalog.db"))
```

## Documentation

- [Getting started: step by step, no experience needed](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/getting-started.md)
- [Environments and what was tested](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/environments.md)
- [Every package, jar and service used in this build](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/packages.md)
- [Examples from the live tests](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/examples.md)
- [Troubleshooting frequent problems](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/troubleshooting.md)
- [Known conversion differences between Snowflake and Spark](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/known-issues.md)
- [Roadmap](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/roadmap.md)

## Getting help and reporting problems

- Run `sql2iceberg doctor`, then `sql2iceberg issue --title "short summary" --open` to open a GitHub issue pre-filled with
  your environment (names and versions only, never values or credentials).
- Attach a trace (`--trace trace.jsonl`) after reading it. Secrets are redacted but check anyway.
- Issues: <https://github.com/jey1987-cmd/sql2iceberg/issues>. Please read [troubleshooting](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/troubleshooting.md) first.
- Security problems: do not open a public issue; see [CONTRIBUTING.md](https://github.com/jey1987-cmd/sql2iceberg/blob/main/CONTRIBUTING.md#security).

## Limitations

- Only **Snowflake as a source** and **Snowflake, AWS Glue/Athena, BigQuery as targets** were run against real systems.
  Postgres, MySQL, SQL Server and Oracle connectors, REST/Hive catalogs, Spark 3.5, Azure and Databricks are untested.
- Iceberg format-version **2** was tested on all three targets. **Version 3** was verified in one case: a Spark-written v3 table read by a Snowflake external Iceberg table over S3 (counts and sums matched). Athena and BigQuery on v3 are untested.
- BigQuery cannot read an S3 warehouse. The GCP path writes a second Iceberg copy to GCS.
- Snowflake object-store tables and BigQuery tables point at one metadata file (a snapshot): refresh after new writes.
- Validation compares counts, non-null counts and sums. It does not compare every row.
- Tested on Windows 10 with Python 3.13. Linux and macOS should work; CI covers Linux but live tests were not run there.
- Conversion uses [SQLGlot](https://github.com/tobymao/sqlglot); the converter flags constructs that behave differently in
  Spark (see [known issues](https://github.com/jey1987-cmd/sql2iceberg/blob/main/docs/known-issues.md)) but a clean result still needs your own verification.

## License

MIT. Not affiliated with Snowflake, the Apache Software Foundation, Amazon or Google. "Iceberg" is a trademark of the ASF.
