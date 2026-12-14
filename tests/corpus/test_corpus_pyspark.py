"""Corpus tests for the generated PySpark scripts (the code a user would actually run), not only the converted SQL.

For each case the package is used the way the command line uses it: the case's SQL is turned into one PySpark script per
file with ``pyspark_outputs``. A corpus case ends in a SELECT, which a migration would persist, so the last statement is
wrapped as ``CREATE OR REPLACE TABLE corpus_result AS <select>``; that is the shape that makes the generator build
DataFrame steps for CTEs. The script is then executed against the seeded Iceberg tables and the table it writes is compared
with ``expected.csv`` (the DuckDB oracle result).

What is real: the script text, the DataFrame/Spark SQL steps, the Iceberg writes, the comparison.
What is replaced: the JDBC copy from the source database. The generated ``SOURCES`` map is emptied, because the seed tables are
already in the Iceberg catalog under the names the script expects. Nothing here talks to Snowflake.

Rows are compared without regard to order: a table has no row order, so ORDER BY is not checked on this path
(``test_corpus.py`` checks it on the converted SQL).
"""
from __future__ import annotations

import ast
import re
import subprocess
import sys

import corpus_lib as L
import pytest

from sql2iceberg.detect import detect_path
from sql2iceberg.pyspark_gen import MigrationConfig, pyspark_outputs

RESULT_TABLE = "corpus_result"
MODES = ("auto", "mixed")  # auto: DataFrame steps only where the query is complex; mixed: DataFrame steps wherever possible
CASES = L.case_dirs()
JDBC_PLACEHOLDER = "jdbc:snowflake://corpus.invalid/"  # never connected to: the JDBC copy is removed before the script runs


def _params(*, xfail=True):
    """One parameter per case and mode. ``xfail=False`` leaves the xfail mark off (see the offline test below)."""
    out = []
    for case_dir in CASES:
        case = L.load_case(case_dir)
        for mode in MODES:
            marks = []
            if xfail and case.get("expected_outcome") == "xfail":
                marks.append(pytest.mark.xfail(reason=case["xfail_reason"], strict=True))
            out.append(pytest.param(case_dir, mode, id=f"{case['domain']}/{case['id']}-{mode}", marks=marks))
    return out


def _migration_sql(case_dir) -> str:
    """The case's SQL with its last statement (the result query) wrapped as a CREATE TABLE AS."""
    stmts = L.split_statements((case_dir / "source.sql").read_text(encoding="utf-8"))
    last = stmts[-1]
    if not re.match(r"\s*(WITH|SELECT)\b", last, re.IGNORECASE):
        raise AssertionError(f"{case_dir.name}: the last statement is not a query, cannot wrap it as CTAS")
    stmts[-1] = f"CREATE OR REPLACE TABLE {RESULT_TABLE} AS\n{last}"
    return ";\n\n".join(stmts) + ";\n"


def _generate(case_dir, mode, tmp_path, *, namespace, warehouse, jars=()):
    """Generate the script exactly as ``sql2iceberg pyspark`` would. Returns (script text, per-statement report)."""
    case = L.load_case(case_dir)
    sql_file = tmp_path / f"{case['id']}.sql"
    sql_file.write_text(_migration_sql(case_dir), encoding="utf-8")
    statements = detect_path(sql_file, dialect=case["source_dialect"])
    cfg = MigrationConfig(
        platform=case["source_dialect"], catalog="corpus", namespace=namespace, catalog_type="hadoop",
        warehouse=warehouse, iceberg_package="", jdbc_package="", jdbc_url=JDBC_PLACEHOLDER, jars=list(jars),
    )
    infos = pyspark_outputs(statements, cfg, mode=mode)
    assert len(infos) == 1, f"expected one script for one SQL file, got {[i.name for i in infos]}"
    info = infos[0]
    bad = [e for e in info.report if e["status"] in ("unsupported", "unparsed")]
    if bad:
        pytest.fail("; ".join(f"{e['id']} is {e['status']}: " + ", ".join(f["code"] for f in e["findings"]) for e in bad))
    return info.script, info.report


_SOURCES_RE = re.compile(r"^SOURCES = (\{.*?^\})\n", re.DOTALL | re.MULTILINE)


def _sources(script: str) -> dict:
    m = _SOURCES_RE.search(script)
    assert m, "generated script has no SOURCES map"
    return ast.literal_eval(m.group(1))


def _without_jdbc_copy(script: str) -> str:
    """Empty the SOURCES map so the ingest loop copies nothing (the seed tables are already in the catalog)."""
    new, n = _SOURCES_RE.subn("SOURCES = {}\n", script, count=1)
    assert n == 1
    return new


# ------------------------------------------------------------------ offline: every case generates a valid script
@pytest.mark.parametrize("case_dir,mode", _params(xfail=False))
def test_script_is_generated_and_compiles(case_dir, mode, tmp_path):
    """No Spark needed: the script generates, is valid Python, and reads only tables that exist in the domain schema.

    A case that is xfail because the converter reports a construct as unsupported cannot generate a script: that is the
    expected outcome. A case that is xfail because it returns different rows still generates a script and is checked here.
    """
    case = L.load_case(case_dir)
    try:
        script, report = _generate(case_dir, mode, tmp_path, namespace=case["domain"], warehouse=str(tmp_path / "wh"))
    except pytest.fail.Exception:
        if case.get("expected_outcome") == "xfail":
            pytest.xfail(case["xfail_reason"])
        raise
    compile(script, f"{case['id']}_pyspark.py", "exec")
    assert script.rstrip().endswith("spark.stop()")
    known = set(L.load_schema(case["domain"])["tables"])
    unknown = set(_sources(script)) - known
    assert not unknown, f"script would copy tables that are not in {case['domain']}/schema.yaml: {sorted(unknown)}"
    assert any(e["status"] != "skipped" for e in report)


def test_dataframe_steps_are_really_generated_in_every_domain(tmp_path):
    """Guard against testing only plain Spark SQL: in every domain several cases must produce DataFrame API steps."""
    per_domain: dict[str, int] = {}
    for case_dir in CASES:
        case = L.load_case(case_dir)
        if case["expected_outcome"] == "xfail":
            continue
        out = tmp_path / case["domain"] / case["id"]
        out.mkdir(parents=True)
        _, report = _generate(case_dir, "auto", out, namespace=case["domain"], warehouse=str(out / "wh"))
        if any(e.get("df_steps", 0) > 0 for e in report):
            per_domain[case["domain"]] = per_domain.get(case["domain"], 0) + 1
    domains = {L.load_case(c)["domain"] for c in CASES}
    assert domains <= {d for d, n in per_domain.items() if n >= 3}, f"cases with DataFrame steps per domain: {per_domain}"


# ------------------------------------------------------------------ Spark + Iceberg: run the generated script
def _tables(spark, ns):
    return {r.tableName for r in spark.sql(f"SHOW TABLES IN corpus.{ns}").collect()}


def _drop_new_tables(spark, ns, before):
    for t in _tables(spark, ns) - before:
        spark.sql(f"DROP TABLE IF EXISTS corpus.{ns}.{t}")


@pytest.mark.spark
@pytest.mark.parametrize("case_dir,mode", _params())
def test_generated_pyspark_matches_expected(case_dir, mode, seed_domain, tmp_path):
    """Run the generated script on the seeded tables; the Iceberg table it writes must equal expected.csv."""
    case = L.load_case(case_dir)
    ns = case["domain"]
    spark = seed_domain(ns)
    warehouse = spark.conf.get("spark.sql.catalog.corpus.warehouse")
    script, _ = _generate(case_dir, mode, tmp_path, namespace=ns, warehouse=warehouse)
    script = _without_jdbc_copy(script)
    tail = "\nspark.stop()\n"
    assert script.endswith(tail)
    script = script[: -len(tail)] + "\n"  # keep the shared test session alive; everything else runs as generated
    before = _tables(spark, ns)
    try:
        exec(compile(script, f"{case['id']}_pyspark.py", "exec"), {"__name__": "generated_pyspark"})  # noqa: S102 - running the generated script is the test
        assert RESULT_TABLE in _tables(spark, ns), "the script ran but did not create the result table"
        result = spark.sql(f"SELECT * FROM corpus.{ns}.{RESULT_TABLE}")
        cols, rows = result.columns, [tuple(r) for r in result.collect()]
    finally:
        _drop_new_tables(spark, ns, before)
    ecols, erows = L.read_expected(case_dir / "expected.csv")
    diffs = L.compare(cols, rows, ecols, erows, order_sensitive=False, tol=case.get("float_tolerance", 0.0))
    assert not diffs, diffs


@pytest.mark.spark
@pytest.mark.skipif(sys.platform == "win32", reason="Spark on Windows needs winutils for a separate process; CI and Linux run it")
def test_generated_script_runs_as_a_separate_program(seed_domain, tmp_path):
    """The generated file works when started on its own (``python script.py``), with its own Spark session."""
    import os

    from conftest import _iceberg_jar

    case_dir = next(c for c in CASES if c.name == "top_customers_by_region")
    case = L.load_case(case_dir)
    ns = case["domain"]
    spark = seed_domain(ns)
    warehouse = spark.conf.get("spark.sql.catalog.corpus.warehouse")
    script, _ = _generate(case_dir, "auto", tmp_path, namespace=ns, warehouse=warehouse, jars=[_iceberg_jar()])
    path = tmp_path / "standalone_pyspark.py"
    path.write_text(_without_jdbc_copy(script), encoding="utf-8")
    before = _tables(spark, ns)
    try:
        env = {**os.environ, "PYSPARK_PYTHON": sys.executable}
        run = subprocess.run([sys.executable, "-I", str(path)], check=False, cwd=tmp_path, env=env, capture_output=True, text=True, timeout=600)
        assert run.returncode == 0, run.stderr[-2000:]
        result = spark.sql(f"SELECT * FROM corpus.{ns}.{RESULT_TABLE}")  # the other process wrote it to the shared warehouse
        cols, rows = result.columns, [tuple(r) for r in result.collect()]
    finally:
        _drop_new_tables(spark, ns, before)
    ecols, erows = L.read_expected(case_dir / "expected.csv")
    assert not L.compare(cols, rows, ecols, erows, order_sensitive=False, tol=case.get("float_tolerance", 0.0))
