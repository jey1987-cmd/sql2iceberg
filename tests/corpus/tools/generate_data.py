"""Generate seed data for a corpus domain. Deterministic: same seed, same rows.

    python tests/corpus/tools/generate_data.py retail            # ci size, writes retail/data/*.parquet + checksums.json
    python tests/corpus/tools/generate_data.py retail --size full   # up to ~100k rows per table, not committed
    python tests/corpus/tools/generate_data.py retail --check    # regenerate in memory and compare with checksums.json
"""
from __future__ import annotations

import argparse
import importlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import corpus_lib as L


def build(domain: str, size: str):
    schema = L.load_schema(domain)
    gen = importlib.import_module(f"gen_{domain}")
    tables = gen.generate(size, schema["seed"])
    for name, spec in schema["tables"].items():
        width = len(spec["columns"])
        bad = [r for r in tables[name] if len(r) != width]
        if bad:
            raise ValueError(f"{domain}.{name}: row has {len(bad[0])} values, schema has {width}")
    return schema, tables


def checksums(schema: dict, tables: dict) -> dict:
    return {n: {"rows": len(tables[n]), "sha256": L.table_checksum(tables[n])} for n in schema["tables"]}


def write(domain: str, size: str) -> Path:
    import pyarrow as pa
    import pyarrow.parquet as pq

    schema, tables = build(domain, size)
    out = L.data_dir(domain, size)
    out.mkdir(parents=True, exist_ok=True)
    for name, spec in schema["tables"].items():
        sch = L.arrow_schema(spec)
        cols = list(zip(*tables[name])) if tables[name] else [() for _ in sch]
        table = pa.Table.from_arrays([pa.array(list(c), type=f.type) for c, f in zip(cols, sch)], schema=sch)
        pq.write_table(table, out / f"{name}.parquet", compression="zstd")
    (out / "checksums.json").write_text(
        json.dumps({"seed": schema["seed"], "size": size, "tables": checksums(schema, tables)}, indent=1) + "\n")
    return out


def check(domain: str, size: str) -> list[str]:
    schema, tables = build(domain, size)
    stored = json.loads((L.data_dir(domain, size) / "checksums.json").read_text())["tables"]
    now = checksums(schema, tables)
    return [f"{n}: stored {stored.get(n)} != regenerated {now[n]}" for n in now if stored.get(n) != now[n]]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("domain")
    ap.add_argument("--size", default="ci", choices=["ci", "full"])
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args()
    if a.check:
        problems = check(a.domain, a.size)
        print("\n".join(problems) or "datasets match the seed")
        return 1 if problems else 0
    out = write(a.domain, a.size)
    print(f"wrote {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
