import pytest

from sql2iceberg.convert import CONVERTED, REVIEW, UNSUPPORTED, convert_statement


def codes(result):
    return {f.code for f in result.findings}


def test_qualify_converts_cleanly():
    r = convert_statement(
        "SELECT id FROM orders QUALIFY ROW_NUMBER() OVER (PARTITION BY id ORDER BY ts DESC) = 1"
    )
    assert r.status == CONVERTED and "QUALIFY" not in r.spark_sql.upper()


@pytest.mark.parametrize(
    "sql,code",
    [
        ("SELECT f.key FROM events e, LATERAL FLATTEN(input => e.payload:items) f", "FLATTEN"),
        ("SELECT k, LISTAGG(v, ',') WITHIN GROUP (ORDER BY v ASC, w DESC) FROM t GROUP BY k", "WITHIN_GROUP"),
        ("SELECT SEQ4() FROM TABLE(GENERATOR(ROWCOUNT => 10))", "GENERATOR"),
    ],
)
def test_known_invalid_spark_output_is_flagged_unsupported(sql, code):
    r = convert_statement(sql)
    assert r.status == UNSUPPORTED and code in codes(r)


@pytest.mark.parametrize(
    "sql,code",
    [
        ("SELECT DATEADD(day, 7, ts) FROM orders", "DATEADD"),
        ("SELECT a / b FROM t", "DIVIDE"),
        ("SELECT name FROM t WHERE REGEXP_LIKE(name, '^a.*')", "REGEXP_LIKE"),
        ("SELECT payload:customer.id::string FROM events", "VARIANT_PATH"),
    ],
)
def test_semantic_differences_need_review(sql, code):
    r = convert_statement(sql)
    assert r.status == REVIEW and code in codes(r)


def test_unparseable_statement_is_reported():
    r = convert_statement("SELECT ((")
    assert r.status == "unparsed"


@pytest.mark.parametrize(
    "sql,expected",
    [
        ("SELECT TRY_TO_NUMBER(c) FROM t", "TRY_CAST(c AS DECIMAL(38, 0))"),
        ("SELECT TRY_TO_DECIMAL(c, 10, 2) FROM t", "TRY_CAST(c AS DECIMAL(10, 2))"),
        ("SELECT TRY_TO_DOUBLE(c) FROM t", "TRY_CAST(c AS DOUBLE)"),
        ("SELECT TRY_TO_DATE(c) FROM t", "TRY_TO_DATE(c)"),
        ("SELECT TRY_TO_DATE(c, 'yyyymmdd') FROM t", "TRY_TO_DATE(c, 'yyyyMMdd')"),
    ],
)
def test_try_functions_stay_safe(sql, expected):
    r = convert_statement(sql)
    assert expected in r.spark_sql and "DROPPED" not in codes(r)


def test_plain_to_date_is_not_made_safe():
    assert "TRY_" not in convert_statement("SELECT TO_DATE(c) FROM t").spark_sql


def test_flatten_value_becomes_lateral_view_explode():
    r = convert_statement("SELECT f.value:sku::string AS sku FROM events e, LATERAL FLATTEN(input => e.payload:items) f")
    assert r.status == REVIEW and "FLATTEN_JSON" in codes(r)
    assert "LATERAL VIEW EXPLODE(FROM_JSON(GET_JSON_OBJECT(e.payload, '$.items'), 'array<string>')) f AS value" in r.spark_sql


def test_listagg_within_group_becomes_sorted_array_join():
    r = convert_statement("SELECT k, LISTAGG(DISTINCT v, ',') WITHIN GROUP (ORDER BY v) FROM t GROUP BY k")
    assert r.status == CONVERTED and "WITHIN GROUP" not in r.spark_sql
    assert "SORT_ARRAY(COLLECT_SET(v), TRUE)" in r.spark_sql and "ARRAY_JOIN" in r.spark_sql


def test_array_agg_within_group_inside_array_to_string():
    r = convert_statement("SELECT ARRAY_TO_STRING(ARRAY_AGG(id) WITHIN GROUP (ORDER BY id), '|') FROM t")
    assert r.status == CONVERTED and "WITHIN GROUP" not in r.spark_sql and "SORT_ARRAY(COLLECT_LIST(id), TRUE)" in r.spark_sql


def test_percentile_cont_is_exact_not_approximate():
    r = convert_statement("SELECT PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY amount) FROM o")
    assert "PERCENTILE(amount, 0.9)" in r.spark_sql and "APPROX" not in r.spark_sql


def test_datediff_counts_boundaries_like_snowflake():
    r = convert_statement("SELECT DATEDIFF('day', a, b), DATEDIFF(month, a, b) FROM o")
    assert "DATEDIFF(DAY, CAST(a AS DATE), CAST(b AS DATE))" in r.spark_sql
    assert "DATEDIFF(MONTH, DATE_TRUNC('MONTH', a), DATE_TRUNC('MONTH', b))" in r.spark_sql


def test_array_size_of_variant_path_parses_json_first():
    r = convert_statement("SELECT ARRAY_SIZE(p:items) FROM o")
    assert "SIZE(FROM_JSON(GET_JSON_OBJECT(p, '$.items'), 'array<string>'))" in r.spark_sql


@pytest.mark.parametrize(
    "dialect,sql",
    [
        ("postgres", "SELECT k, STRING_AGG(v, ',' ORDER BY v) FROM t GROUP BY k"),
        ("mysql", "SELECT k, GROUP_CONCAT(v ORDER BY v SEPARATOR ',') FROM t GROUP BY k"),
        ("oracle", "SELECT k, LISTAGG(v, ',') WITHIN GROUP (ORDER BY v) FROM t GROUP BY k"),
    ],
)
def test_ordered_string_aggregation_is_rewritten_for_every_dialect(dialect, sql):
    r = convert_statement(sql, dialect=dialect)
    assert r.status == CONVERTED and "WITHIN GROUP" not in r.spark_sql
    assert "ARRAY_JOIN(TRANSFORM(SORT_ARRAY(COLLECT_LIST(v), TRUE)" in r.spark_sql


def test_percentile_cont_is_exact_in_postgres_too():
    r = convert_statement("SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY x) FROM t", dialect="postgres")
    assert "PERCENTILE(x, 0.5)" in r.spark_sql and "APPROX" not in r.spark_sql


def test_datediff_counts_boundaries_for_sql_server_but_not_for_mysql():
    tsql = convert_statement("SELECT DATEDIFF(day, a, b) FROM t", dialect="tsql").spark_sql
    assert "CAST(a AS DATE)" in tsql or "CAST(CAST(a AS TIMESTAMP) AS DATE)" in tsql
    mysql = convert_statement("SELECT DATEDIFF(b, a) FROM t", dialect="mysql").spark_sql
    assert "DATE_TRUNC" not in mysql


def test_oracle_rownum_is_flagged_unsupported():
    r = convert_statement("SELECT a FROM t WHERE ROWNUM <= 10", dialect="oracle")
    assert r.status == UNSUPPORTED and "ROWNUM" in codes(r)


@pytest.mark.parametrize(
    "fmt,pattern",
    [
        ("YYYY-MM", "yyyy-MM"),
        ("YYYY-MM-DD HH24:MI:SS", "yyyy-MM-dd HH:mm:ss"),
        ("YYYY-MM-DD HH24:MI:SS.FF3", "yyyy-MM-dd HH:mm:ss.SSS"),
        ("DD/MM/YY", "dd/MM/yy"),
        ("HH12:MI AM", "hh:mm a"),
        ("yyyy-mm-dd", "yyyy-MM-dd"),
        ('YYYY "at" HH24', "yyyy 'at' HH"),
    ],
)
@pytest.mark.parametrize("func", ["TO_CHAR", "TO_VARCHAR"])
def test_to_char_date_format_is_kept_for_untyped_columns(func, fmt, pattern):
    """SQLGlot drops the format when it cannot see that the column is a timestamp; a date format model proves it."""
    r = convert_statement(f"SELECT {func}(ts, '{fmt}') AS m FROM t")
    assert r.status == CONVERTED and "DROPPED" not in codes(r)
    assert r.spark_sql == "SELECT DATE_FORMAT(ts, '" + pattern.replace("'", chr(92) + "'") + "') AS m FROM t"


@pytest.mark.parametrize(
    "fmt",
    ["999.99", "DD MON YYYY", "HH:MI", "HH12:MI", "HH24:MI AM", "YYYY-MM-DD HH24:MI:SS.FF", "TZH:TZM", '"at"', ""],
)
def test_to_char_formats_that_cannot_be_translated_stay_flagged(fmt):
    r = convert_statement(f"SELECT TO_CHAR(x, '{fmt}') FROM t")
    assert "DROPPED" in codes(r), "a format that is not translated must still be reported as dropped"


def test_to_char_without_format_and_typed_input_are_unchanged():
    assert convert_statement("SELECT TO_CHAR(x) FROM t").spark_sql == "SELECT CAST(x AS STRING) FROM t"
    r = convert_statement("SELECT TO_CHAR(CAST(x AS DATE), 'YYYY-MM-DD') FROM t")
    assert r.spark_sql == "SELECT DATE_FORMAT(CAST(x AS DATE), 'yyyy-MM-dd') FROM t" and r.status == CONVERTED


def test_to_char_date_format_applies_to_other_source_dialects():
    r = convert_statement("SELECT TO_CHAR(ts, 'YYYY-MM-DD HH24:MI:SS') FROM t", dialect="postgres")
    assert r.spark_sql == "SELECT DATE_FORMAT(ts, 'yyyy-MM-dd HH:mm:ss') FROM t"
