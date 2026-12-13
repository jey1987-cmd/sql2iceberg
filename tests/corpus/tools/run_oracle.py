"""Run each case's oracle.sql in DuckDB on the seed data and write expected.csv.

    python tests/corpus/tools/run_oracle.py                 # write expected.csv for every case
    python tests/corpus/tools/run_oracle.py retail          # one domain
    python tests/corpus/tools/run_oracle.py --check         # compare stored expected.csv with a fresh run
    python tests/corpus/tools/run_oracle.py --show CASE_ID  # print the first rows of one case
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import corpus_lib as L


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("domain", nargs="?")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--show")
    a = ap.parse_args()
    bad = 0
    for case_dir in L.case_dirs(a.domain):
        domain = case_dir.parents[1].name
        if a.show and case_dir.name != a.show:
            continue
        cols, rows = L.run_oracle(domain, case_dir)
        if a.show:
            print(cols)
            for r in rows[:15]:
                print([L.canon(v) for v in r])
            print(f"({len(rows)} rows)")
            continue
        exp = case_dir / "expected.csv"
        if a.check:
            ecols, erows = L.read_expected(exp)
            case = L.load_case(case_dir)
            diffs = L.compare(cols, rows, ecols, erows, order_sensitive=case["order_sensitive"],
                              tol=case.get("float_tolerance", 0.0))
            print(f"{'OK  ' if not diffs else 'DIFF'} {domain}/{case_dir.name} ({len(rows)} rows)")
            for d in diffs:
                print("     ", d)
            bad += bool(diffs)
        else:
            L.write_expected(exp, cols, rows)
            print(f"wrote {exp.relative_to(L.CORPUS)} ({len(rows)} rows)")
    return 1 if bad else 0


if __name__ == "__main__":
    raise SystemExit(main())
