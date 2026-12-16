"""Shared helpers for the corpus: schema, loading seed data, canonical values, comparison.

Public contract: schema.yaml and case.yaml carry ``format_version`` (see tests/corpus/README.md).
"""
from __future__ import annotations

import csv
import datetime as dt
import hashlib
import json
import os
import re
from decimal import Decimal, InvalidOperation
from pathlib import Path

import yaml

# Set SQL2ICEBERG_CORPUS_DIR to run the corpus tests against a corpus in another folder (for example a fetched copy).
CORPUS = Path(os.environ.get("SQL2ICEBERG_CORPUS_DIR") or Path(__file__).resolve().parent.parent).resolve()
SUPPORTED_FORMAT = 1
NULL_TOKEN = r"\N"


# ---------------------------------------------------------------- schema
def load_schema(domain: str) -> dict:
    schema = yaml.safe_load((CORPUS / domain / "schema.yaml").read_text(encoding="utf-8"))
    if schema.get("format_version") != SUPPORTED_FORMAT:
        raise ValueError(f"{domain}/schema.yaml: unsupported format_version {schema.get('format_version')!r}")
    return schema


def load_case(case_dir: Path) -> dict:
    case = yaml.safe_load((case_dir / "case.yaml").read_text(encoding="utf-8"))
    if case.get("format_version") != SUPPORTED_FORMAT:
        raise ValueError(f"{case_dir}/case.yaml: unsupported format_version {case.get('format_version')!r}")
    return case


def arrow_type(t: str):
    import pyarrow as pa

    m = re.fullmatch(r"decimal\((\d+),\s*(\d+)\)", t)
    if m:
        return pa.decimal128(int(m[1]), int(m[2]))
    return {
        "bigint": pa.int64(), "int": pa.int32(), "double": pa.float64(), "boolean": pa.bool_(),
        "date": pa.date32(), "timestamp": pa.timestamp("us"), "timestamptz": pa.timestamp("us", tz="UTC"),
        "varchar": pa.string(),
    }[t]


def arrow_schema(table_spec: dict):
    import pyarrow as pa

    return pa.schema([(c, arrow_type(t)) for c, t in table_spec["columns"].items()])


def case_dirs(domain: str | None = None) -> list[Path]:
    domains = [domain] if domain else sorted(p.name for p in CORPUS.iterdir() if (p / "schema.yaml").exists())
    out: list[Path] = []
    for d in domains:
        out += sorted(p for p in (CORPUS / d / "cases").glob("*") if (p / "case.yaml").exists())
    return out


def data_dir(domain: str, size: str = "ci") -> Path:
    return CORPUS / domain / ("data" if size == "ci" else f"data_{size}")


# ---------------------------------------------------------------- checksums
def table_checksum(rows: list[tuple]) -> str:
    h = hashlib.sha256()
    for r in rows:
        h.update(json.dumps([None if v is None else (v if isinstance(v, (bool, int)) else str(v)) for v in r],
                            ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
        h.update(b"\n")
    return h.hexdigest()


# ---------------------------------------------------------------- statements
def split_statements(sql: str) -> list[str]:
    """Split a SQL file into statements (sqlglot-free, so the oracle side stays independent)."""
    out, cur, quote = [], [], None
    i = 0
    while i < len(sql):
        ch = sql[i]
        if quote:
            cur.append(ch)
            if ch == quote:
                quote = None
        elif ch in ("'", '"'):
            quote = ch
            cur.append(ch)
        elif ch == "-" and sql[i:i + 2] == "--":
            j = sql.find("\n", i)
            i = len(sql) if j < 0 else j
            continue
        elif ch == ";":
            out.append("".join(cur).strip())
            cur = []
        else:
            cur.append(ch)
        i += 1
    out.append("".join(cur).strip())
    return [s for s in out if s]


# ---------------------------------------------------------------- DuckDB side
def duckdb_with_seed(domain: str, size: str = "ci"):
    import duckdb

    con = duckdb.connect(":memory:")
    con.execute("SET TimeZone = 'UTC'")
    for f in sorted(data_dir(domain, size).glob("*.parquet")):
        con.execute(f'CREATE TABLE "{f.stem}" AS SELECT * FROM read_parquet(\'{f.as_posix()}\')')
    return con


def run_oracle(domain: str, case_dir: Path, size: str = "ci") -> tuple[list[str], list[tuple]]:
    con = duckdb_with_seed(domain, size)
    cur = None
    for stmt in split_statements((case_dir / "oracle.sql").read_text(encoding="utf-8")):
        cur = con.execute(stmt)
    cols = [d[0] for d in cur.description]
    return cols, cur.fetchall()


# ---------------------------------------------------------------- canonical values
def canon(v) -> str:
    if v is None:
        return NULL_TOKEN
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, Decimal):
        return format(v, "f")
    if isinstance(v, float):
        return repr(v)
    if isinstance(v, dt.datetime):
        if v.tzinfo is not None:  # time-zone-aware values are written in UTC
            return v.astimezone(dt.timezone.utc).isoformat(sep=" ")
        return v.isoformat(sep=" ")
    if isinstance(v, dt.date):
        return v.isoformat()
    return str(v)


def write_expected(path: Path, cols: list[str], rows: list[tuple]) -> None:
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow([c.lower() for c in cols])
        for r in rows:
            w.writerow([canon(v) for v in r])


def read_expected(path: Path) -> tuple[list[str], list[list[str]]]:
    with path.open(newline="", encoding="utf-8") as f:
        rows = list(csv.reader(f))
    return rows[0], rows[1:]


# ---------------------------------------------------------------- comparison
def _num(s: str):
    try:
        return Decimal(s)
    except InvalidOperation:
        return None


def _cell_equal(actual, expected: str, tol: float) -> bool:
    if actual is None or expected == NULL_TOKEN:
        return actual is None and expected == NULL_TOKEN
    if isinstance(actual, (int, float, Decimal)) and not isinstance(actual, bool):
        e = _num(expected)
        if e is None:
            return False
        a = Decimal(str(actual)) if isinstance(actual, float) else Decimal(actual)
        if a == e:
            return True
        return tol > 0 and abs(a - e) <= Decimal(str(tol)) * max(Decimal(1), abs(e))
    return canon(actual) == expected


def compare(cols: list[str], rows: list[tuple], exp_cols: list[str], exp_rows: list[list[str]], *,
            order_sensitive: bool, tol: float = 0.0) -> list[str]:
    """Return a list of differences (empty means equal). Columns are compared by position."""
    diffs: list[str] = []
    if len(cols) != len(exp_cols):
        return [f"column count {len(cols)} != expected {len(exp_cols)} ({cols} vs {exp_cols})"]
    for a, b in zip(cols, exp_cols):
        if a.lower() != b.lower():
            diffs.append(f"column name {a!r} != expected {b!r}")
    if len(rows) != len(exp_rows):
        diffs.append(f"row count {len(rows)} != expected {len(exp_rows)}")
    if diffs:
        return diffs
    if order_sensitive:
        pairs = list(zip(rows, exp_rows))
    else:
        pairs = list(zip(sorted(rows, key=lambda r: tuple(_sort_key(canon(v)) for v in r)),
                         sorted(exp_rows, key=lambda r: tuple(_sort_key(x) for x in r))))
    for i, (r, e) in enumerate(pairs):
        for j, (a, b) in enumerate(zip(r, e)):
            if not _cell_equal(a, b, tol):
                diffs.append(f"row {i} col {exp_cols[j]}: got {canon(a)!r}, expected {b!r}")
                if len(diffs) >= 10:
                    return diffs
    return diffs


def _sort_key(s: str):
    """Same order for actual and expected cells; numbers sort numerically (6 decimals), NULL last."""
    if s == NULL_TOKEN:
        return (2, Decimal(0), "")
    n = _num(s)
    if n is not None and n.is_finite():
        return (0, n.quantize(Decimal("0.000001")), "")
    return (1, Decimal(0), s)
