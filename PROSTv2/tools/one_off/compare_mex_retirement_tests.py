"""Compare the three retirement test variants of Mexico (0.1%) with the golden run (user request, 18 Nov 2026).

Writes build/tests/mex_retirement_tests.md: age at award of the projected old-age pensions, numbers of
new retirees and pensioners, and spending, for the golden run and each variant.
    python tools/one_off/compare_mex_retirement_tests.py
"""
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
RUNS = {
    "Golden": (ROOT / "tests/golden/MEX", "MEX_golden01"),
    "A: model curve to 75": (ROOT / "build/stage/mexret_A_curve/runs", "MEX_ret_A_curve"),
    "B: pensioner-database rates": (ROOT / "build/stage/mexret_B_table/runs", "MEX_ret_B_table"),
    "C: non-contributors claim": (ROOT / "build/stage/mexret_C_inactive/runs", "MEX_ret_C_inactive"),
    # 19 Nov 2026 (user decision): the model without an age cap, and B' (rates from the exact start dates)
    "A, no cap": (ROOT.parent / "Mexico/Outputs/mexret_A_nocap", "MEX_ret_A_nocap"),
    "B': start-date rates": (ROOT.parent / "Mexico/Outputs/mexret_Bp_table", "MEX_ret_Bp_table"),
}
BANDS = [("60", 60, 60), ("61-64", 61, 64), ("65", 65, 65), ("66-69", 66, 69), ("70-74", 70, 74), ("75", 75, 75), ("76+", 76, 200)]


def run_stats(folder, name):
    f = lambda kind: folder / f"1_PROSTv2-{name}-{kind}"
    p = pd.read_csv(f("Pensioners-2025-2104.csv"), low_memory=False,
                    usecols=["pensioner_source", "pension_type", "pension_age_award", "pension_benefit_award", "weight", "los", "startyear"])
    p = p[(p.pensioner_source == "projected") & (p.pension_type == "Old-age")]
    paid = p[p.pension_benefit_award > 0]
    out = {}
    tot = paid.weight.sum()
    for lab, lo, hi in BANDS:
        out[f"share at {lab}"] = paid.weight[(paid.pension_age_award >= lo) & (paid.pension_age_award <= hi)].sum() / tot
    out["mean age at award"] = (paid.pension_age_award * paid.weight).sum() / tot
    out["mean service at award (years)"] = (paid.los * paid.weight).sum() / tot / 12
    out["projected pensions with an amount (m)"] = tot / 1e6
    out["projected awards without an amount (lump sum) (m)"] = p.weight[p.pension_benefit_award.fillna(0) <= 0].sum() / 1e6
    fin = pd.read_csv(f("Financing.csv")).set_index("year")
    for y in (2025, 2030, 2050, 2075, 2100):
        out[f"old-age pensioners {y} (m)"] = fin.at[y, "n_oldage"] / 1e6
    for y in (2030, 2050, 2075, 2100):
        out[f"spending / wage bill {y} (%)"] = 100 * fin.at[y, "spending"] / fin.at[y, "wage_bill"]
    a = pd.read_csv(f("Inyear-Affiliate-Reporting-Totals.csv"), low_memory=False)
    a = a[(a.age == "Total") & (a.gender == "Total") & (a.wage_decile == "Total") & (a.dens == "Total")].set_index("year")
    for y in (2030, 2050, 2100):
        out[f"new retirees {y} (thousand)"] = a.at[y, "retired"] / 1e3
        out[f"contributors {y} (m)"] = a.at[y, "num_contributors"] / 1e6
    return out


def main():
    cols = {lab: run_stats(*v) for lab, v in RUNS.items()}
    t = pd.DataFrame(cols)
    fmt = lambda k, v: f"{100 * v:.1f}%" if k.startswith("share") else f"{v:,.2f}"
    lines = ["# Mexico 0.1%: retirement test variants against the golden run", "",
             "| | " + " | ".join(t.columns) + " |", "|---|" + "---:|" * len(t.columns)]
    for k, r in t.iterrows():
        lines.append(f"| {k} | " + " | ".join(fmt(k, v) for v in r) + " |")
    out = ROOT / "build/tests/mex_retirement_tests.md"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))
    # Detailed age distribution, ages 59-76
    rows = {}
    for lab, (folder, name) in RUNS.items():
        p = pd.read_csv(folder / f"1_PROSTv2-{name}-Pensioners-2025-2104.csv", low_memory=False,
                        usecols=["pensioner_source", "pension_type", "pension_age_award", "pension_benefit_award", "weight"])
        p = p[(p.pensioner_source == "projected") & (p.pension_type == "Old-age") & (p.pension_benefit_award > 0)]
        rows[lab] = p.groupby("pension_age_award").weight.sum() / p.weight.sum() * 100
    d = pd.DataFrame(rows).fillna(0).loc[57:80].round(1)
    print(d.to_string())
    with open(out, "a", encoding="utf-8") as fh:
        fh.write("\n## Share of the projected old-age pensions by age at award (%)\n\n```\n" + d.to_string() + "\n```\n")


if __name__ == "__main__":
    main()
