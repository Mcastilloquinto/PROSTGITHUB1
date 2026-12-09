"""Compare an Albanian run with the 2022 SII aggregates and the PROST 15 baseline output.

    python tools/one_off/compare_alb_run.py <runs folder> <scenario name>
Writes <runs folder>/ALB_run_vs_benchmarks.md and prints it.
Amounts: PROST 15 in ALL million a year; the run's Financing file in ALL a year (converted here).
"""
import glob
import io
import sys
from pathlib import Path

import openpyxl
import pandas as pd

PROST = r"C:\\Users\\Duncan\\OneDrive\\World Bank\\Albania\\Docs\\PROST_baseline_2022"
YEARS = [2023, 2025, 2030, 2040, 2050, 2060, 2070, 2080]
SII_2022 = {"contributors (yearly)": 748_826, "old-age pensioners": 572_736, "disability pensioners": 67_167,
            "survivor pensioners": 47_020, "spending (ALL million)": 126_807, "revenue (ALL million)": 103_269,
            "new old-age pensions": 35_288}
ROWS = {"contributors": "10 Total Effective Contributors", "old age": "12 Old age", "disability": "13 Disability",
        "survivors": "14 Survivors", "pension spending": "30 Total Pension Payments", "contributions": "28 Employer & Employee Contributions",
        "GDP": "18 Nominal GDP"}


def prost15():
    with open(glob.glob(PROST + r"\\Output_Prost15*.xlsx")[0], "rb") as fh:
        wb = openpyxl.load_workbook(io.BytesIO(fh.read()), read_only=True, data_only=True)
    rows = list(wb["Summary"].iter_rows(min_row=5, max_row=60, values_only=True))
    years = [int(y) for y in rows[0][1:] if y is not None]
    out = {}
    for r in rows[1:]:
        if isinstance(r[0], str):
            for k, lab in ROWS.items():
                if r[0].strip().endswith(lab.split(" ", 1)[1]) and r[0].strip().startswith(lab.split(" ", 1)[0]):
                    out[k] = dict(zip(years, r[1:1 + len(years)]))
    return out


def main(folder, name):
    folder = Path(folder)
    fin = pd.read_csv(folder / f"1_PROSTv2-{name}-Financing.csv").set_index("year")
    p15 = prost15()
    lines = [f"# {name}: first comparison", "", "## Against PROST 15 (thousands of people; ALL million a year; % of GDP)", "",
             "| Year | Contributors run / P15 | Old-age pensioners run / P15 | Disability run / P15 | Survivors run / P15 | Spending run / P15 | Contributions run / P15 | Spending % GDP run / P15 |",
             "|---|---|---|---|---|---|---|---|"]
    for y in YEARS:
        if y not in fin.index:
            continue
        f = fin.loc[y]
        g = lambda k: p15.get(k, {}).get(y)
        sp_gdp_run = 100 * f.spending / (f.gdp_lcu_billions * 1e9) if pd.notna(f.get("gdp_lcu_billions")) else float("nan")
        sp_gdp_p15 = 100 * g("pension spending") / g("GDP") if g("GDP") else float("nan")
        lines.append(f"| {y} | {f.contributors / 1e3:,.0f} / {g('contributors') or float('nan'):,.0f} | {f.n_oldage / 1e3:,.0f} / {g('old age') or float('nan'):,.0f} | "
                     f"{f.n_other / 1e3:,.0f} / {g('disability') or float('nan'):,.0f} | {f.n_survivor / 1e3:,.0f} / {g('survivors') or float('nan'):,.0f} | "
                     f"{f.spending / 1e6:,.0f} / {g('pension spending') or float('nan'):,.0f} | {(f.contrib_employee + f.contrib_employer) / 1e6:,.0f} / {g('contributions') or float('nan'):,.0f} | "
                     f"{sp_gdp_run:.2f} / {sp_gdp_p15:.2f} |")
    lines += ["", "## First projection year against the SII figures of 2022", ""]
    f = fin.iloc[0]
    lines += [f"- Contributors {fin.index[0]}: {f.contributors:,.0f} (SII 2022 yearly: {SII_2022['contributors (yearly)']:,})",
              f"- Old-age / disability / survivor pensioners: {f.n_oldage:,.0f} / {f.n_other:,.0f} / {f.n_survivor:,.0f}",
              f"- Spending: {f.spending / 1e6:,.0f} million (SII 2022: {SII_2022['spending (ALL million)']:,}); "
              f"contributions: {(f.contrib_employee + f.contrib_employer) / 1e6:,.0f} million (SII revenue 2022: {SII_2022['revenue (ALL million)']:,})"]
    p = pd.read_csv(folder / f"1_PROSTv2-{name}-Pensioners-{fin.index[0]}-{fin.index[-1]}.csv", low_memory=False,
                    usecols=["pensioner_source", "pension_type", "pension_age_award", "pension_benefit_award", "weight", "los", "startyear", "gender"])
    old_age = p.pension_type.isin([1, "1", "Old-age", "Old age"])
    new = p[(p.pensioner_source == "projected") & old_age & (p.pension_benefit_award > 0)]
    by_year = new.groupby("startyear").weight.sum()
    lines += ["", "## New old-age pensions (SII 2022: 35,288 a year; mean service 27 years)", "",
              "| Year | New pensions | Mean age at award, men / women | Mean service (years) |", "|---|---|---|---|"]
    for y in [y for y in YEARS if y in by_year.index]:
        n = new[new.startyear == y]
        age = lambda g: (n[n.gender == g].pension_age_award * n[n.gender == g].weight).sum() / max(n[n.gender == g].weight.sum(), 1)
        lines.append(f"| {y} | {by_year[y]:,.0f} | {age(1):.1f} / {age(2):.1f} | {(n.los * n.weight).sum() / n.weight.sum() / 12:.1f} |")
    out = folder / "ALB_run_vs_benchmarks.md"
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
