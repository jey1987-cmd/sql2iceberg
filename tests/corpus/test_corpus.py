"""Corpus tests: seed data is reproducible, expected.csv matches its oracle, converted SQL gives the expected result."""
from __future__ import annotations

import json

import corpus_lib as L
import pytest

from sql2iceberg import convert_statement

CASES = L.case_dirs()


def _param(case_dir):
    case = L.load_case(case_dir)
    marks = []
    if case.get("expected_outcome") == "xfail":
        marks.append(pytest.mark.xfail(reason=case["xfail_reason"], strict=True))
    return pytest.param(case_dir, id=f"{case['domain']}/{case['id']}", marks=marks)


CASE_PARAMS = [_param(c) for c in CASES]
DOMAINS = sorted({c.parents[1].name for c in CASES})


# ------------------------------------------------------------------ data and case files
@pytest.mark.parametrize("domain", DOMAINS)
def test_seed_data_regenerates_identically(domain):
    """The committed parquet files and checksums.json equal a fresh generation from the recorded seed."""
    import pyarrow.parquet as pq
    from generate_data import build, checksums

    schema, tables = build(domain, "ci")
    stored = json.loads((L.data_dir(domain) / "checksums.json").read_text())
    assert stored["seed"] == schema["seed"]
    assert stored["tables"] == checksums(schema, tables), "regenerated data differs from checksums.json"
    for name in schema["tables"]:
        rows = [tuple(r.values()) for r in pq.read_table(L.data_dir(domain) / f"{name}.parquet").to_pylist()]
        assert L.table_checksum(rows) == stored["tables"][name]["sha256"], f"{name}.parquet does not match checksums.json"


@pytest.mark.parametrize("case_dir", CASES, ids=lambda c: f"{c.parents[1].name}/{c.name}")
def test_case_files_are_complete(case_dir):
    case = L.load_case(case_dir)
    assert case["id"] == case_dir.name and case["domain"] == case_dir.parents[1].name
    assert case["complexity"] in ("L2", "L3")
    assert case["constructs"] and case["notes"], "constructs and notes are required"
    assert case["expected_outcome"] in ("pass", "xfail")
    for f in ("source.sql", "oracle.sql", "expected.csv"):
        assert (case_dir / f).stat().st_size > 0, f


@pytest.mark.parametrize("case_dir", CASES, ids=lambda c: f"{c.parents[1].name}/{c.name}")
def test_expected_matches_fresh_oracle_run(case_dir):
    case = L.load_case(case_dir)
    cols, rows = L.run_oracle(case["domain"], case_dir)
    ecols, erows = L.read_expected(case_dir / "expected.csv")
    diffs = L.compare(cols, rows, ecols, erows, order_sensitive=case["order_sensitive"],
                      tol=case.get("float_tolerance", 0.0))
    assert not diffs, diffs


# ------------------------------------------------------------------ comparator self-test
def test_compare_detects_differences_and_honours_options():
    cols, exp = ["a", "b"], [["1", "x"], ["2", "\\N"]]
    assert not L.compare(cols, [(1, "x"), (2, None)], cols, exp, order_sensitive=True)
    assert L.compare(cols, [(1, "x"), (2, "")], cols, exp, order_sensitive=True), "'' is not NULL"
    assert L.compare(cols, [(2, None), (1, "x")], cols, exp, order_sensitive=True), "order matters when order_sensitive"
    assert not L.compare(cols, [(2, None), (1, "x")], cols, exp, order_sensitive=False)
    assert L.compare(["a"], [(1.0000001,)], ["a"], [["1"]], order_sensitive=True)
    assert not L.compare(["a"], [(1.0000001,)], ["a"], [["1"]], order_sensitive=True, tol=1e-6)


# ------------------------------------------------------------------ converted SQL on Spark + Iceberg
def _run_converted(spark, case_dir, case):
    """Convert each statement with the package and run it; return (columns, rows) of the last one."""
    before = {r.tableName for r in spark.sql("SHOW TABLES").collect()}
    result = None
    try:
        for stmt in L.split_statements((case_dir / "source.sql").read_text(encoding="utf-8")):
            conv = convert_statement(stmt, dialect=case["source_dialect"])
            if conv.status in ("unsupported", "unparsed"):
                pytest.fail("conversion " + conv.status + ": " + "; ".join(f"{f.code}: {f.message}" for f in conv.findings))
            result = spark.sql(conv.spark_sql)
        return result.columns, [tuple(r) for r in result.collect()]
    finally:
        for t in {r.tableName for r in spark.sql("SHOW TABLES").collect()} - before:
            spark.sql(f"DROP TABLE IF EXISTS {t}")


@pytest.mark.spark
@pytest.mark.parametrize("case_dir", CASE_PARAMS)
def test_converted_sql_matches_expected(case_dir, seed_domain):
    case = L.load_case(case_dir)
    cols, rows = _run_converted(seed_domain(case["domain"]), case_dir, case)
    ecols, erows = L.read_expected(case_dir / "expected.csv")
    diffs = L.compare(cols, rows, ecols, erows, order_sensitive=case["order_sensitive"],
                      tol=case.get("float_tolerance", 0.0))
    assert not diffs, diffs


@pytest.mark.spark
@pytest.mark.corpus_full
@pytest.mark.parametrize("case_dir", [c for c in CASES if L.load_case(c)["expected_outcome"] == "pass"],
                         ids=lambda c: f"{c.parents[1].name}/{c.name}")
def test_full_size_converted_matches_oracle(case_dir, seed_domain):
    """On request (pytest -m corpus_full): generate the full-size data, run the oracle live on it and compare."""
    case = L.load_case(case_dir)
    spark = seed_domain(case["domain"], "full")
    cols, rows = _run_converted(spark, case_dir, case)
    ecols, erows_raw = L.run_oracle(case["domain"], case_dir, "full")
    diffs = L.compare(cols, rows, ecols, [[L.canon(v) for v in r] for r in erows_raw],
                      order_sensitive=case["order_sensitive"], tol=case.get("float_tolerance", 0.0))
    assert not diffs, diffs
