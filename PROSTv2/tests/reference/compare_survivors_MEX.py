"""Effect of the Mexican survivor rules: a run with them against the golden run without them.

    python tests/reference/compare_survivors_MEX.py <run folder> <name> [<golden folder> <golden name>]

Prints, for a few years, the survivor pensions in payment, spending, and the new survivor pensions
by origin, and checks that nothing else moved (old-age pensions, contributors).
"""
import sys
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
run, name = Path(sys.argv[1]), sys.argv[2]
gold = Path(sys.argv[3]) if len(sys.argv) > 3 else ROOT / "tests" / "golden" / "MEX"
gname = sys.argv[4] if len(sys.argv) > 4 else "MEX_golden01"


def tab(folder, n, key):
    return pd.read_csv(folder / f"1_PROSTv2-{n}-{key}.csv")


a, b = tab(gold, gname, "Inyear-Pensioner-Reporting-Totals"), tab(run, name, "Inyear-Pensioner-Reporting-Totals")
fa, fb = tab(gold, gname, "Financing"), tab(run, name, "Financing")
print(f"{'year':>6} {'survivor pensions':>36} {'old-age pensions':>30} {'pension spending a year':>44}")
print(f"{'':>6} {'without':>17} {'with':>18} {'without':>14} {'with':>15} {'without':>21} {'with':>22}")
for y in (2025, 2030, 2040, 2050, 2075, 2100):
    ra, rb = a[a.year == y].iloc[0], b[b.year == y].iloc[0]
    sa, sb = fa[fa.year == y].iloc[0], fb[fb.year == y].iloc[0]
    print(f"{y:>6} {ra.widowed:>17,.0f} {rb.widowed:>18,.0f} {ra.retired:>14,.0f} {rb.retired:>15,.0f} {sa.spending:>21,.0f} {sb.spending:>22,.0f}  ({100*(sb.spending/sa.spending-1):+.1f}%)")
p = pd.read_csv(run / next(f.name for f in run.glob(f"1_PROSTv2-{name}-Pensioners-*.csv")), low_memory=False)
s = p[(p.pensioner_source == "survivor")]
print("\nnew survivor pensions created in the projection (weighted), by first year:")
g = s.groupby("startyear").apply(lambda d: pd.Series({"pensions": d.weight.sum(), "mean pension at award": (d.weight * d.pension_benefit_award).sum() / d.weight.sum(),
                                                       "children (end age set)": d.loc[d.surv_end_age.notna(), "weight"].sum()}), include_groups=False)
print(g.loc[[y for y in (2025, 2026, 2030, 2040, 2050) if y in g.index]].round(0).to_string())
aff_a, aff_b = tab(gold, gname, "Inyear-Affiliate-Reporting-Totals"), tab(run, name, "Inyear-Affiliate-Reporting-Totals")
same = (aff_a.drop(columns=[c for c in aff_a if aff_a[c].dtype == object]).fillna(-1) == aff_b.drop(columns=[c for c in aff_b if aff_b[c].dtype == object]).fillna(-1)).all().all()
print("\naffiliate yearly totals identical to the golden:", bool(same))
print("old-age pensions in payment identical:", bool((a.retired == b.retired).all()))
