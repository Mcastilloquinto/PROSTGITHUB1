"""Checksums and headline figures of the golden baseline, written as Markdown.

Usage:  python build_manifest.py > manifest_tables.md
Reads nothing but the input files (to hash them) and the golden outputs.
"""
import hashlib
from datetime import datetime
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
GOLDEN = ROOT / "tests" / "golden"
INPUT = ROOT.parent / "Mozambique" / "Inputs"
D = "Defaults"

INPUTS = {
    "MOZ": [
        "synthetic_affiliates_MOZ_10pct_sample_annualized.dta",
        "synthetic_pensioners_MOZ_10pct_sample.dta",
        "db_parameters_MOZ.xlsx", "dc_parameters_MOZ.xlsx",
        "wage_growth_MOZ.csv", "workforce_assumptions_MOZ.csv", "gdp_assumptions_MOZ.csv",
        f"{D}/population/population_MOZ.csv",
        f"{D}/affiliation/affiliation_MOZ_10_SYNTHETIC_DATA_10pct.csv",
        f"{D}/mortality/mortality_MOZ.csv",
        f"{D}/life-expectancy/life_expectancy_MOZ.csv",
        f"{D}/retirement/retirement_rates_MOZ.csv",
        f"{D}/careers/job_category_shares_decile_MOZ.csv",
        f"{D}/lifecycle wages/lifecycle_wages_MOZ_cage.ster",
        f"{D}/lifecycle wages/entrant_wages_MOZ.csv",
        f"{D}/survivors/survivor_parameters_MOZ.csv",
    ],
    "MEX": [
        "synthetic_affiliates_1pct_sample_annualized.dta",
        "synthetic_pensioners_1pct_sample.dta",
        "db_parameters_MEX.xlsx", "dc_parameters_MEX.xlsx",
        "wage_growth_MEX.csv", "labor_market_assumptions.csv",
        f"{D}/population/population_MEX.csv",
        f"{D}/affiliation/affiliation_MEX_10_SYNTHETIC_DATA_10pct.csv",
        f"{D}/mortality/mortality_MEX.csv",
        f"{D}/life-expectancy/life_expectancy_MEX.csv",
        f"{D}/transitions/job_entry_model_MEX_10_ANNUAL_DATA_VERY_LOW.ster",
        f"{D}/transitions/job_exit_model_MEX_10_ANNUAL_DATA_VERY_LOW.ster",
        f"{D}/transitions/retirement_model_MEX_ANNUAL_DATA_VERY_LOW_AGE_ONLY.ster",
        f"{D}/lifecycle wages/lifecycle_wages_MEX_cage.ster",
        f"{D}/lifecycle wages/entrant_wages_MEX.csv",
    ],
}


def sha256(path, block=1 << 20):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            b = f.read(block)
            if not b:
                break
            h.update(b)
    return h.hexdigest()


def table(paths, base):
    out = ["| file | bytes | modified | SHA-256 |", "|---|---|---|---|"]
    for p in paths:
        if not p.exists():
            out.append(f"| `{p.relative_to(base).as_posix()}` | MISSING | | |")
            continue
        st = p.stat()
        out.append(f"| `{p.relative_to(base).as_posix()}` | {st.st_size:,} | "
                   f"{datetime.fromtimestamp(st.st_mtime):%Y-%m-%d %H:%M} | `{sha256(p)}` |")
    return out


def headline(country):
    g = GOLDEN / country
    out = []
    aff = next(g.glob("*Inyear-Affiliate-Reporting-Totals.csv"), None)
    pen = next(g.glob("*Inyear-Pensioner-Reporting-Totals.csv"), None)
    fin = next(g.glob("*Financing.csv"), None)
    if aff is None or pen is None:
        return ["(outputs not found)"]
    a = pd.read_csv(aff).set_index("year")
    p = pd.read_csv(pen).set_index("year")
    years = [a.index.min(), 2050, a.index.max()]
    out += ["| year | affiliates | contributors | new affiliates | newly retired | old-age and other pensions (status 2) | survivor pensions (status 4) | average pension (monthly) |",
            "|---|---|---|---|---|---|---|---|"]
    for y in years:
        out.append(f"| {y} | {a.loc[y, 'num_affiliates']:,.0f} | {a.loc[y, 'num_contributors']:,.0f} | "
                   f"{a.loc[y, 'num_new_affiliates']:,.0f} | {p.loc[y, 'newly_retired']:,.0f} | "
                   f"{p.loc[y, 'retired']:,.0f} | {p.loc[y, 'widowed']:,.0f} | {p.loc[y, 'avg_pension']:,.2f} |")
    if fin is not None:
        f = pd.read_csv(fin).set_index("year")
        out += ["", "| year | revenue | spending | balance | balance, % of GDP |", "|---|---|---|---|---|"]
        for y in years:
            out.append(f"| {y} | {f.loc[y, 'revenue']:,.0f} | {f.loc[y, 'spending']:,.0f} | "
                       f"{f.loc[y, 'balance']:,.0f} | {f.loc[y, 'balance_pct_gdp']:.3f} |")
    return out


def main():
    for c in ("MOZ", "MEX"):
        print(f"\n### {c} — inputs read by the run (`Mozambique/Inputs`)\n")
        print("\n".join(table([INPUT / f for f in INPUTS[c]], INPUT)))
        print(f"\n### {c} — golden files (`tests/golden/{c}`)\n")
        print("\n".join(table(sorted((GOLDEN / c).glob("*")), GOLDEN)))
        print(f"\n### {c} — headline figures\n")
        print("\n".join(headline(c)))


if __name__ == "__main__":
    main()
