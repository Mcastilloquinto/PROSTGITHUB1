"""Wage plan W3 (docs/wage_decile_plan.md, 19 Nov 2026): age profile of wages in runs with and without the
lifetime-decile steps.

    python tools/one_off/compare_wage_steps.py <label=folder|name> [...]

For each run: mean wage of the contributors by sex and age group relative to the mean wage of all contributors,
in 2025, 2050 and 2075 (from the Inyear-Affiliate-Reporting-Breakdowns file); the ratio at 55-59 / 20-24, the
base-year figure of the life-cycle (the plan's check: no drift of the age profile); spending / wage bill.
Writes build/tests/wage_steps_comparison.md.
"""
import sys
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
YEARS = (2025, 2035, 2050, 2075)
GROUPS = [(20, 24), (25, 29), (35, 39), (45, 49), (55, 59), (60, 64)]


def profile(folder, name):
    f = Path(folder) / f"1_PROSTv2-{name}-Inyear-Affiliate-Reporting-Breakdowns.csv"
    out = {}
    cols = ["year", "age", "gender", "wage_decile", "dens", "num_contributors", "wage"]
    parts = []
    for ch in pd.read_csv(f, usecols=cols, chunksize=2_000_000, low_memory=False, dtype=str):
        ch = ch[ch.year.astype(int).isin(YEARS) & (ch.wage_decile == "Total") & (ch.dens == "Total")]
        parts.append(ch)
    a = pd.concat(parts)
    for c in ("year", "num_contributors", "wage"):
        a[c] = pd.to_numeric(a[c], errors="coerce")
    a = a[(a.age != "Total") & (a.gender.isin(["Male", "Female"]))].dropna(subset=["wage", "num_contributors"]).copy()
    a["age"] = a.age.astype(int)
    # Mean wage of all contributors of the year (the breakdown file has no total row)
    tot = a.groupby("year").apply(lambda g: np.average(g.wage, weights=g.num_contributors))
    for y in YEARS:
        for sex in ("Male", "Female"):
            x = a[(a.year == y) & (a.gender == sex)]
            for lo, hi in GROUPS:
                g = x[x.age.between(lo, hi)]
                w = np.average(g.wage, weights=g.num_contributors) if g.num_contributors.sum() > 0 else np.nan
                out[(y, sex, f"{lo}-{hi}")] = w / tot[y]
    fin = pd.read_csv(Path(folder) / f"1_PROSTv2-{name}-Financing.csv").set_index("year")
    sw = {y: 100 * fin.at[y, "spending"] / fin.at[y, "wage_bill"] for y in (2030, 2050, 2075) if y in fin.index}
    # Contributors (millions) and the share aged 50-64
    for y in YEARS:
        x = a[a.year == y]
        sw[("contrib", y)] = x.num_contributors.sum() / 1e6
        sw[("share50", y)] = x.num_contributors[x.age.between(50, 64)].sum() / x.num_contributors.sum()
    return out, sw


def main(args):
    runs = {}
    for s in args:
        lab, rest = s.split("=", 1)
        folder, name = rest.split("|")
        runs[lab] = profile(folder, name)
    L = ["# Wage age profiles: lifetime-decile steps against the old rule", "",
         "Mean wage of contributors of the age group / mean wage of all contributors.", ""]
    for sex in ("Male", "Female"):
        L += [f"## {sex}", "", "| Run | Year | " + " | ".join(f"{lo}-{hi}" for lo, hi in GROUPS) + " | 55-59 / 20-24 |",
              "|---|---|" + "---:|" * (len(GROUPS) + 1)]
        for lab, (p, _) in runs.items():
            for y in YEARS:
                v = [p.get((y, sex, f"{lo}-{hi}"), np.nan) for lo, hi in GROUPS]
                L.append(f"| {lab} | {y} | " + " | ".join(f"{x:.2f}" for x in v) + f" | {v[4] / v[0]:.2f} |")
        L.append("")
    L += ["## Spending / wage bill (%)", "", "| Run | 2030 | 2050 | 2075 |", "|---|---:|---:|---:|"]
    for lab, (_, sw) in runs.items():
        L.append(f"| {lab} | " + " | ".join(f"{sw.get(y, np.nan):.2f}" for y in (2030, 2050, 2075)) + " |")
    L += ["", "## Contributors (millions; share aged 50-64)", "", "| Run | " + " | ".join(str(y) for y in YEARS) + " |",
          "|---|" + "---:|" * len(YEARS)]
    for lab, (_, sw) in runs.items():
        L.append(f"| {lab} | " + " | ".join(f"{sw[('contrib', y)]:.2f} ({100 * sw[('share50', y)]:.0f}%)" for y in YEARS) + " |")
    out = ROOT / "build/tests/wage_steps_comparison.md"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(L) + "\n", encoding="utf-8")
    print("\n".join(L))


if __name__ == "__main__":
    main(sys.argv[1:])
