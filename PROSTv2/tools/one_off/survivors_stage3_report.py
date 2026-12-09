"""Survivors stage 3 (19 Nov 2026): survivor cover bought with the DC annuity. Mexico 0.1%, the working baseline with
stage 3 (run mexsurv3) against the same scenario before stage 3 (run mexsurv2_on). Writes build/tests/survivors_stage3.md.
    python tools/one_off/survivors_stage3_report.py
"""
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
W = ROOT.parent / "Mexico" / "Outputs"
f0 = pd.read_csv(W / "mexsurv2_on" / "1_PROSTv2-MEX_surv2_on-Financing.csv").set_index("year")
f1 = pd.read_csv(W / "mexsurv3" / "1_PROSTv2-MEX_surv2_on-Financing.csv").set_index("year")
cols0 = set(f0.columns)


def ins(f, y):
    return f.at[y, "spend_survivor_insurer"] if "spend_survivor_insurer" in f.columns else float("nan")


def p_award(folder):
    p = pd.read_csv(W / folder / "1_PROSTv2-MEX_surv2_on-Pensioners-2025-2104.csv", low_memory=False,
                    usecols=["pension_class", "pension_type", "pensioner_source", "weight", "pension_benefit_award", "startyear"])
    p = p[(p.pensioner_source == "projected") & (p.pension_type == "Old-age") & (p.pension_class == "DC") & (p.pension_benefit_award > 0)]
    return p.groupby(pd.cut(p.startyear, [2024, 2035, 2050, 2075, 2104])).apply(
        lambda d: (d.pension_benefit_award * d.weight).sum() / d.weight.sum())


a0, a1 = p_award("mexsurv2_on"), p_award("mexsurv3")
L = ["# Mexico 0.1%: survivor cover bought with the DC annuity (stage 3)", "",
     "| Year | DC old-age pensioners | Survivor pensions without / with stage 3 (m) | Of which paid by insurers, with stage 3 (m) | Insurer-paid survivor pensions without / with (% wage bill) | Spending % wage bill without / with |",
     "|---|---:|---:|---:|---:|---:|"]
for y in (2030, 2040, 2050, 2075, 2100):
    wb0, wb1 = f0.at[y, "wage_bill"], f1.at[y, "wage_bill"]
    L.append(f"| {y} | {f1.at[y, 'n_oldage'] / 1e6:.2f} | {f0.at[y, 'n_survivor'] / 1e6:.2f} / {f1.at[y, 'n_survivor'] / 1e6:.2f} | "
             f"{f1.at[y, 'n_survivor_insurer'] / 1e6:.2f} | {100 * ins(f0, y) / wb0:.2f} / {100 * ins(f1, y) / wb1:.2f} | "
             f"{100 * f0.at[y, 'spending'] / wb0:.2f} / {100 * f1.at[y, 'spending'] / wb1:.2f} |")
L += ["", "Mean DC old-age pension at award (nominal), by period of award: without / with stage 3", "", "| Awarded | Without | With | Change |", "|---|---:|---:|---:|"]
for k in a0.index:
    L.append(f"| {k} | {a0[k]:,.0f} | {a1[k]:,.0f} | {100 * (a1[k] / a0[k] - 1):+.1f}% |")
out = ROOT / "build" / "tests" / "survivors_stage3.md"
out.write_text("\n".join(L) + "\n", encoding="utf-8")
print("\n".join(L))
