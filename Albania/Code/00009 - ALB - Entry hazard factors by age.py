"""WORLD BANK PROSTv2 PENSION ANALYSIS

Title:   Factors on the entry hazard by sex and age (AN19, option a; user decision of 18 Nov 2026)
Country: Albania          Base year: 2022          Date: November 2026

Option (a) of AN19: calibrate the return to contributing by age so that the share of the year
contributed by affiliates aged 45-64 follows the contribution histories of the old-age pensioners.
  target  t(g, a5) = months contributed / 12, histories 1995-2021 (all years: 2012+ has almost no
                     rows below 55), by sex and five-year age group a5 = 45, 50, 55, 60
  model   m(g, a5) = full-year equivalents / affiliates in a reference run, projection years 2025-2035
  factor  = [t / (1 - t)] / [m / (1 - m)]  (odds ratio; in the steady state of the two-state monthly
            chain the odds of contributing are proportional to the entry hazard)
applied to every single age of the group; 1 at other ages. The employment anchor of the engine then
rescales all ages to the same overall target, so the factors move contributions between ages.
Usage:   python "00009 - ALB - Entry hazard factors by age.py" <runs folder of the reference run> [previous factors csv]
         With a previous factors file, the new factor is the previous one times the odds ratio (one more round).
Output:  Albania/Inputs/Defaults/transitions/entry_hazard_factors_ALB.csv; check table on screen
"""
import os
import sys

import pandas as pd

ROOT = r"C:\Users\Duncan\OneDrive\World Bank\Albania"
OUT = os.path.join(ROOT, "Inputs", "Defaults", "transitions", "entry_hazard_factors_ALB.csv")
GROUPS = (45, 50, 55, 60)
YEARS = (2025, 2035)


def model_shares(runs):
    f = [x for x in os.listdir(runs) if x.endswith("Inyear-Affiliate-Reporting-Breakdowns.csv")][0]
    d = pd.read_csv(os.path.join(runs, f), low_memory=False, dtype={"dens": str, "age": str, "wage_decile": str, "gender": str})
    d = d[(d.wage_decile == "Total") & (d.dens == "Total") & (d.age != "Total") & (d.gender != "Total")].copy()
    d["age"] = d.age.astype(int)
    d["gender"] = d.gender.map({"Male": 1, "Female": 2})
    d["a5"] = (d.age // 5) * 5
    d = d[d.year.between(*YEARS) & d.a5.isin(GROUPS)]
    s = d.groupby(["gender", "a5"])[["num_contributors", "num_affiliates"]].sum()
    return s.num_contributors / s.num_affiliates


def main(runs, previous=None):
    h = pd.read_stata(os.path.join(ROOT, "Inputs", "ALB_contribution_histories.dta"), convert_categoricals=False,
                      columns=["age", "gender", "months"])
    h["a5"] = (h.age // 5) * 5
    target = h[h.a5.isin(GROUPS)].groupby(["gender", "a5"]).months.mean() / 12
    model = model_shares(runs)
    odds = lambda p: p / (1 - p)
    ratio = odds(target) / odds(model)
    prev = None
    if previous:
        prev = pd.read_csv(previous).set_index(["gender", "age"]).entry_factor
    rows = []
    print(f"{'sex':>3} {'ages':>6} {'target':>7} {'model':>7} {'odds ratio':>10} {'factor':>7}")
    for (g, a5), r in ratio.items():
        for a in range(a5, a5 + 5):
            base = float(prev.get((g, a), 1.0)) if prev is not None else 1.0
            rows.append((g, a, round(base * float(r), 6)))
        print(f"{g:>3} {a5:>3}-{a5 + 4:<2} {target[(g, a5)]:>7.3f} {model[(g, a5)]:>7.3f} {r:>10.3f} {rows[-1][2]:>7.3f}")
    pd.DataFrame(rows, columns=["gender", "age", "entry_factor"]).to_csv(OUT, index=False)
    print("written", OUT)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
