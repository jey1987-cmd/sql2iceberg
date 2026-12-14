# Known issues behind the checks

Observed with SQLGlot 30.30.0 and PySpark 3.5.6 on made-up queries (no Snowflake account used).

Unsupported (output fails in Spark): SEQ4/GENERATOR, FLATTEN that uses KEY/PATH/SEQ/THIS, WITHIN GROUP with mixed ASC/DESC keys.
SQLGlot does not raise for these even with unsupported_level=RAISE.

Rewritten by sql2iceberg since 0.2.0 (SQLGlot's direct translation failed in Spark or gave other results):
`LISTAGG`/`ARRAY_AGG ... WITHIN GROUP` become a sorted `collect_list`/`collect_set` plus `array_join`; `LATERAL FLATTEN` (VALUE/INDEX only)
becomes `LATERAL VIEW [POS]EXPLODE(from_json(col, 'array<string>'))` and is flagged `FLATTEN_JSON` (assumes JSON text, as VARIANT/ARRAY
columns arrive over JDBC); `PERCENTILE_CONT` becomes the exact `percentile` (SQLGlot gave `percentile_approx`); `DATEDIFF(day|month|
quarter|year, ...)` counts calendar boundaries like Snowflake (Spark counts elapsed units on timestamps); `ARRAY_SIZE(variant:path)`
parses the JSON first. Checked against a live Snowflake account on 100 table-level checks; see CHANGELOG.

Known remaining difference: in my test, a windowed `AVG` over a `NUMBER(p,2)` column came back from Snowflake with 5 decimals and from Spark with 6
(the two column totals were 15229.52982 and 15229.529997, a difference around the 8th significant digit). Other engine versions may differ.

Review (runs, but may differ from Snowflake; confirm on your own Snowflake account):
DATEADD on timestamps returns a DATE; division by zero is NULL in Spark 3.5 and an error in Snowflake;
TO_DATE format argument dropped; REGEXP_LIKE whole-string vs RLIKE partial match; VARIANT path access assumes a JSON
string column; OBJECT_CONSTRUCT becomes STRUCT.

Not yet tested: Iceberg-specific behavior (MERGE INTO, CREATE OR REPLACE TABLE AS SELECT on Iceberg).
Run `SQL2ICE_ICEBERG=1 pytest -m spark` with network access to Maven Central.

## Found by the PostgreSQL and Oracle corpus cases (Spark 4.1.4, SQLGlot 30.30.0)

Twelve constructs in `tests/corpus` convert without the right result. Each is a strict xfail case, so fixing one makes its test fail until the case is switched to `pass`. Silent means the converter reports nothing.

Silent, wrong result:
- Oracle `ADD_MONTHS(last_day_of_month, n)`: Oracle returns the last day of the target month, Spark keeps the day number (`2022-04-30` + 1 month is `2022-05-31` in Oracle, `2022-05-30` in Spark).
- Oracle `a || b` with a NULL operand: Oracle treats NULL as an empty string, Spark returns NULL.
- PostgreSQL `EXTRACT(DOW FROM x)`: 0 is Sunday in PostgreSQL, 1 in Spark, so every value is one too high.
- PostgreSQL integer division (`bigint / bigint`): truncates in PostgreSQL, a double in Spark. Only the generic DIVIDE (division by zero) review flag is raised.
- PostgreSQL `x::numeric` without precision: becomes `CAST(x AS DECIMAL)`, which is `DECIMAL(10,0)` in Spark and rounds the cents away. Same generic DIVIDE flag only.

Flagged for review, but the result is wrong or the SQL does not run:
- Oracle `col(+)` outer join: the marker is dropped (finding `DROPPED`) and the join becomes an inner join.
- Oracle `TRUNC(number, n)`: becomes `CAST(x AS BIGINT)` (finding `DROPPED`), so the scale is lost.
- PostgreSQL `EXTRACT(EPOCH FROM interval)`: passed through; Spark cannot extract EPOCH from an interval.
- PostgreSQL `jsonb_array_elements(...)` in FROM: passed through; Spark has no such function (finding `VARIANT_PATH`), and the implicit lateral reference in the comma join is not valid in Spark either.
- PostgreSQL `generate_series(...) AS g(d)` in FROM: becomes `FROM EXPLODE(SEQUENCE(...), _u(g))`, which Spark cannot resolve, with no finding.

Reported as unsupported (correctly): Oracle `ROWNUM`, Oracle `KEEP (DENSE_RANK FIRST|LAST ORDER BY ...)`.

Also seen: `payload::jsonb` becomes `CAST(payload AS JSONB)` and `payload::json` becomes `TO_JSON(payload)`; Spark has no JSONB type and `TO_JSON` does not take a string. A plain `payload ->> 'key'` converts to `GET_JSON_OBJECT` and works (`pg_jsonb_page_views`). These two casts are not covered by a case yet.

Converted correctly on the seed data (cases that pass): PostgreSQL `DISTINCT ON`, `FILTER (WHERE)`, ordered `string_agg`, `AT TIME ZONE` on `timestamptz`, `percentile_cont ... WITHIN GROUP`, `CROSS JOIN LATERAL ... LIMIT`, `->>` on JSON text; Oracle `NVL`/`NVL2`/`DECODE`, `FETCH FIRST n ROWS ONLY`, `LISTAGG ... WITHIN GROUP`, `MINUS`/`INTERSECT`, `MONTHS_BETWEEN`, `LAST_DAY`, `TRUNC(ts, 'MM')`, `TO_CHAR` date formats.

## Found while building the synthetic corpus (Spark 3.5.6)

- `TO_CHAR` / `TO_VARCHAR(x, fmt)` on a column whose type SQLGlot cannot see used to become `CAST(x AS STRING)` and the format was dropped (SQLGlot only logs a warning). A date/time format model (`YYYY`, `YY`, `MM`, `DD`, `HH24`, `HH12` with `AM`/`PM`, `MI`, `SS`, `FF1`..`FF9`, separators and quoted text) is now converted to `DATE_FORMAT(x, 'yyyy-MM-dd ...')`. Formats the converter does not understand (number formats such as `'999.99'`, month and day names, plain `HH`, time zone elements, `FF` without a digit) are still converted to a plain cast and flagged DROPPED.
- `MONTHNAME(x)` is emitted unchanged and Spark has no such function. Now flagged unsupported.
- `payload:user.id::NUMBER` can come out as `GET_PATH(...)`, which Spark lacks. Now flagged unsupported.
