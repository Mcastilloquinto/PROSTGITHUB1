"""Results of the Mexican test runs of the items folded in from Marola's edits (23-24 Nov 2026), Mexico at 0.1%.

    python tools/one_off/marola_tests_report.py

Reads the runs mar_<scenario> in World Bank/Mexico/Outputs (tools/one_off/make_marola_tests.py) and writes
build/tests/marola_tests.md. Runs that are missing are left out.
"""
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT.parent / "Mexico" / "Outputs"
RUNS = [("m0_base", "reference (baseline at 0.1%)"), ("m1_cap", "C6: base reference wage capped"),
        ("m2_guar", "G/G2: state pays at exhaustion"), ("m3_mort", "L: mortality at start of year"),
        ("m4_claim", "model + claim when not contributing"), ("m5_table", "B' table"),
        ("m6_table_claim", "B' table + claim when not contributing"), ("m7_never", "model + 10% never claim"),
        ("m8_groups", "C: targets by sex and age group"), ("m9_rerank", "entrants re-ranked"),
        ("m10_gap", "gender gap path (+10% by 2050)"), ("m11_panel", "entry/exit fitted to panel transitions"), ("m12_c4", "retirement model with correction 4")]
YEARS = (2025, 2030, 2050, 2075, 2100)
BANDS = [("60", 60, 60), ("61-64", 61, 64), ("65", 65, 65), ("66-74", 66, 74), ("75+", 75, 200)]


def files(tag):
    d = OUT / f"mar_{tag}"
    name = f"MEX_{tag}"
    return d, (lambda kind: d / f"1_PROSTv2-{name}-{kind}")


def stats(tag):
    d, f = files(tag)
    if not f("Financing.csv").exists():
        return None
    out = {}
    fin = pd.read_csv(f("Financing.csv")).set_index("year")
    for y in YEARS:
        if y in fin.index:
            out[f"spending / wage bill {y} (%)"] = 100 * fin.at[y, "spending"] / fin.at[y, "wage_bill"]
    for y in YEARS:
        if y in fin.index:
            out[f"contributors {y} (m)"] = fin.at[y, "contributors"] / 1e6
            out[f"old-age pensioners {y} (m)"] = fin.at[y, "n_oldage"] / 1e6
    p = pd.read_csv(f("Pensioners-2025-2104.csv"), low_memory=False,
                    usecols=["pensioner_source", "pension_type", "pension_class", "pension_age_award", "pension_benefit_award", "weight", "startyear"])
    p = p[(p.pensioner_source == "projected") & (p.pension_type.astype(str).isin(["Old-age", "1"]))]
    paid = p[p.pension_benefit_award > 0]
    for y in (2025, 2026, 2030):
        x = paid[paid.startyear == y]
        for c in sorted(x.pension_class.astype(str).unique()):
            out[f"new old-age pensions {y}, class {c} (thousand)"] = x.weight[x.pension_class.astype(str) == c].sum() / 1e3
    tot = paid.weight.sum()
    for lab, lo, hi in BANDS:
        out[f"share of projected awards at {lab} (%)"] = 100 * paid.weight[(paid.pension_age_award >= lo) & (paid.pension_age_award <= hi)].sum() / tot
    out["mean age at award"] = (paid.pension_age_award * paid.weight).sum() / tot
    out["awards without an amount (m)"] = p.weight[p.pension_benefit_award.fillna(0) <= 0].sum() / 1e6
    dc = fin if "dc_paid_state" in fin.columns else None          # dc_* columns of Financing.csv (24 Nov 2026)
    if dc is None and f("DC-Financing.csv").exists():                # runs made before: a file of its own
        dc = pd.read_csv(f("DC-Financing.csv")).set_index("year")
    if dc is not None:
        for y in (2030, 2050, 2075, 2100):
            if y in dc.index:
                out[f"DC pensions paid by the state {y} (bn MXN)"] = dc.at[y, "dc_paid_state"] / 1e9
                out[f"DC pensions paid from accounts {y} (bn MXN)"] = dc.at[y, "dc_paid_accounts"] / 1e9
                out[f"DC pensions with a state payment {y} (thousand)"] = dc.at[y, "dc_n_state"] / 1e3
        for y in (2030, 2050):
            if y in dc.index:
                out[f"DC contributions {y} (bn MXN)"] = dc.at[y, "dc_contrib_total"] / 1e9
    a = pd.read_csv(f("Inyear-Affiliate-Reporting-Breakdowns.csv"), low_memory=False, dtype=str,
                    usecols=["year", "age", "gender", "wage_decile", "dens", "num_affiliates", "num_contributors", "wage"])
    a = a[(a.wage_decile == "Total") & (a.dens == "Total")]
    for c in ("year", "age", "num_affiliates", "num_contributors", "wage"):
        a[c] = pd.to_numeric(a[c], errors="coerce")
    tot_g = a[a.gender == "Total"]
    for y in (2025, 2030, 2050):
        x = tot_g[(tot_g.year == y) & (tot_g.age >= 60)]
        if len(x):
            out[f"contributors aged 60+ {y} (thousand)"] = x.num_contributors.sum() / 1e3
    for y in (2025, 2050, 2100):
        m = a[(a.year == y) & a.age.isna() & (a.gender.isin(["1", "Male", "male"]))]
        w = a[(a.year == y) & a.age.isna() & (a.gender.isin(["2", "Female", "female"]))]
        if len(m) and len(w) and m.wage.iloc[0] > 0:
            out[f"women's / men's average wage {y}"] = w.wage.iloc[0] / m.wage.iloc[0]
    return out


def main():
    cols = {}
    for tag, lab in RUNS:
        s = stats(tag)
        if s is not None:
            cols[f"{tag}: {lab}"] = s
    t = pd.DataFrame(cols)
    lines = ["# Mexico 0.1%: tests of the items folded in from Marola's edits", "",
             "Runs in World Bank/Mexico/Outputs/mar_*; scenarios in scenarios/MEX/marola_tests (tools/one_off/make_marola_tests.py).", ""]
    names = list(t.columns)
    lines += ["| | " + " | ".join(n.split(":")[0] for n in names) + " |", "|---|" + "---:|" * len(names)]
    for k, r in t.iterrows():
        lines.append(f"| {k} | " + " | ".join("" if pd.isna(v) else f"{v:,.3f}" if abs(v) < 10 else f"{v:,.1f}" for v in r) + " |")
    lines += ["", "Columns: " + "; ".join(names)]
    out = ROOT / "build" / "tests" / "marola_tests.md"
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
