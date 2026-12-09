"""Employment targets by sex and 5-year age group for Mexico (test of labour_market.targets_by_group, 24 Nov 2026).

    python tools/one_off/make_mex_group_targets.py

The base-year share of the year worked by sex and age group (0.1% base file) is scaled so that, with the base-year
composition, the overall rate follows the H1 ramp of the baseline: 0.3152 in the base year to 0.4528 (the target of
labor_market_assumptions.csv) in 2029, then constant. So the age profile of the base year is kept: older affiliates
do not take the same rise as everybody else (the problem of option C: contributors aged 60+ rising from 0.5 to 2.6
million with a single multiplier). An ASSUMPTION for the test, not a data source: IMSS contributors by age are not
in the folders. Writes Mexico/Inputs/labor_market_targets_by_group_MEX.csv.
"""
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
MEX = ROOT.parent / "Mexico" / "Inputs"
a = pd.read_stata(MEX / "synthetic_affiliates_MEX_0p1pct_sample_annualized.dta", columns=["age", "gender", "dens", "weight"])
a["age_grp"] = (a.age // 5 * 5).clip(15, 75)
a["w"] = a.weight * a.dens / 12
base = (a.w.sum() / a.weight.sum())
r = a.groupby(["gender", "age_grp"]).apply(lambda x: x.w.sum() / x.weight.sum(), include_groups=False).rename("r0").reset_index()
target = pd.read_csv(MEX / "labor_market_assumptions.csv").set_index("year").emp_rate
t_final = float(target.loc[2029])
rows = []
for k, y in enumerate(range(2025, 2030), start=1):
    overall = base + (t_final - base) * k / 5
    for _, g in r.iterrows():
        rows.append({"year": y, "gender": int(g.gender), "age_grp": int(g.age_grp), "emp_rate": round(min(g.r0 * overall / base, 0.95), 6)})
out = MEX / "labor_market_targets_by_group_MEX.csv"
pd.DataFrame(rows).to_csv(out, index=False)
print(f"base {base:.4f} -> {t_final:.4f}; {len(rows)} rows written to {out}")
