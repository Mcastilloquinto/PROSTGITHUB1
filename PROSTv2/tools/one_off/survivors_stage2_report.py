"""Survivors stage 2e (19 Nov 2026): Ley 97 deaths in service, run with both survivor blocks on against the same run
with the Ley 97 block off (scenarios/MEX/survivor_tests). Writes build/tests/survivors_stage2.md.
    python tools/one_off/survivors_stage2_report.py
"""
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
W = ROOT.parent / "Mexico" / "Outputs"
# Since 19 Nov 2026 the insurance figures are the siv_* columns of Financing.csv (runs before that wrote a separate file)
_siv = W / "mexsurv2_on" / "1_PROSTv2-MEX_surv2_on-Invalidity-Life-Insurance.csv"
if _siv.exists():
    s = pd.read_csv(_siv).set_index("year")
else:
    s = pd.read_csv(W / "mexsurv2_on" / "1_PROSTv2-MEX_surv2_on-Financing.csv").set_index("year").filter(like="siv_")
    s.columns = [c[4:] for c in s.columns]
f1 = pd.read_csv(W / "mexsurv2_on" / "1_PROSTv2-MEX_surv2_on-Financing.csv").set_index("year")
f0 = pd.read_csv(W / "mexsurv2_off" / "1_PROSTv2-MEX_surv2_off-Financing.csv").set_index("year")
L = ["# Mexico 0.1%: survivors of Ley 97 members who die in service (stages 2c-2e)", "",
     "| Year | Deaths of DC members | Covered | Capital sums (bn) | Paid by IMSS (bn) | IMSS % wage bill | Premium (bn) | Premium % wage bill | Accounts above capital (bn) | Heirs' accounts (bn) | Survivor pensions, block off / on (m) | Spending % wage bill, off / on |",
     "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|"]
for y in (2025, 2026, 2030, 2040, 2050, 2075, 2100):
    r = s.loc[y]
    wb = f1.at[y, "wage_bill"]
    L.append(f"| {y} | {r.deaths_dc:,.0f} | {r.covered_dc:,.0f} | {r.capital_sums / 1e9:,.1f} | {r.imss_cost / 1e9:,.1f} | "
             f"{100 * r.imss_cost / wb:.2f} | {r.premium / 1e9:,.1f} | {100 * r.premium / wb:.2f} | {r.excess_raised / 1e9:,.2f} | "
             f"{r.heirs_lump / 1e9:,.1f} | {f0.at[y, 'n_survivor'] / 1e6:.2f} / {f1.at[y, 'n_survivor'] / 1e6:.2f} | "
             f"{100 * f0.at[y, 'spending'] / f0.at[y, 'wage_bill']:.2f} / {100 * wb and 100 * f1.at[y, 'spending'] / wb:.2f} |")
p = pd.read_csv(W / "mexsurv2_on" / "1_PROSTv2-MEX_surv2_on-Pensioners-2025-2104.csv", low_memory=False,
                usecols=["pension_class", "pensioner_source", "weight", "pension_benefit_award", "age", "startyear"])
x = p[p.pensioner_source == "survivor"]
g = x.groupby("pension_class").apply(lambda d: pd.Series({"records (weighted, m)": d.weight.sum() / 1e6,
                                                          "mean pension at award": (d.pension_benefit_award * d.weight).sum() / d.weight.sum()}))
L += ["", "Survivor pensions created over the projection, by scheme of the deceased (1 = Ley 73, 2 = Ley 97):", "", "```", g.round(2).to_string(), "```"]
out = ROOT / "build" / "tests" / "survivors_stage2.md"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text("\n".join(L) + "\n", encoding="utf-8")
print("\n".join(L))
