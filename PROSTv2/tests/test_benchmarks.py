"""Benchmark checks: model results against external figures (tests/benchmarks/benchmarks.yaml).

    python tests/test_benchmarks.py [<run folder>]

Without a run folder the checks read the golden outputs. A check whose target is TODO reports the
model's value and counts as "no target"; a check with a target fails if the model is further away
than its tolerance. Exit code 0 unless a check with a target fails or a value cannot be read.
"""
import sys
from pathlib import Path

import pandas as pd
import yaml

ROOT = Path(__file__).resolve().parents[1]
TABLES = {"affiliate_totals": "Inyear-Affiliate-Reporting-Totals.csv", "pensioner_totals": "Inyear-Pensioner-Reporting-Totals.csv",
          "financing": "Financing.csv"}


def main():
    spec = yaml.safe_load((ROOT / "tests" / "benchmarks" / "benchmarks.yaml").read_text(encoding="utf-8"))
    run_folder = Path(sys.argv[1]) if len(sys.argv) > 1 else None
    fails = todo = ok = 0
    for name, block in spec.items():
        folder = run_folder or (ROOT / "tests" / "golden" / block["golden_folder"])
        print(f"\n{name}  ({folder})")
        cache = {}
        for c in block["checks"]:
            f = folder / f"1_PROSTv2-{name}-{TABLES[c['table']]}"
            try:
                df = cache.setdefault(f, pd.read_csv(f))
                value = float(df.loc[df["year"] == c["year"], c["column"]].iloc[0])
            except Exception as e:                      # a missing file, column or year is a failure
                print(f"  FAIL  {c['id']}: cannot read {c['column']} for {c['year']} in {f.name} ({type(e).__name__})")
                fails += 1
                continue
            if c["target"] == "TODO":
                todo += 1
                print(f"  ----  {c['id']}: model {value:,.2f}; no target yet  ({c['description']})")
                continue
            gap = 100 * (value / float(c["target"]) - 1)
            good = abs(gap) <= float(c["tolerance_pct"])
            ok += good
            fails += not good
            print(f"  {'PASS' if good else 'FAIL'}  {c['id']}: model {value:,.2f}, target {float(c['target']):,.2f} "
                  f"({gap:+.1f}%, tolerance {c['tolerance_pct']}%)  [{c['source']}]")
    print(f"\nBENCHMARKS: {ok} passed, {fails} failed, {todo} without a target (TODO)")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
