"""WORLD BANK PROSTv2 PENSION ANALYSIS

Title:   Base-year file of pensions in payment for Albania (step C4 of the Albanian plan)
Country: Albania          Base year: 2022          Date: November 2026

Input:  Albania/Inputs/ALB_2022_Pensioners.dta (step 00001: every pension in payment, end of 2022)
Output: Albania/Inputs/synthetic_pensioners_ALB_100pct.dta   every pension; weights raised to the SII totals
        Albania/Inputs/synthetic_pensioners_ALB_1pct.dta     1% sample within each type; weights to the same totals
        Albania/Outputs/ALB_baseyear_pensioners_checks.csv

- The files are a full count. Weights are raised by type to the totals of the SII workbook (AD6,
  source of truth): old age 572,736; invalidity 67,167; survivors 47,020.
- pension_benefit = the pension of the compulsory scheme. State compensations and supplementary
  pensions stay in their own columns (A10 is stage 6; AR16): not projected.
- A survivor row is a family pension (AR8). Child pensions end at 18, or at 25 for children aged 18-24
  in 2022 (they can only still be paid as students); surv_end_age. Spouse and parent pensions are for life.
- Disability pensions in payment are kept, indexed and ended by death (A6).
Seed: 2022.
"""
import csv
import os

import numpy as np
import pandas as pd

ROOT = r"C:\Users\Duncan\OneDrive\World Bank\Albania"
IN_DIR = os.path.join(ROOT, "Inputs")
OUT_DIR = os.path.join(ROOT, "Outputs")
SEED = 2022
TOTALS = {1: 572_736, 2: 67_167, 3: 47_020}         # SII workbook, sheet 2.b (AD6)
CHILD_END, STUDENT_END = 18, 25
SAMPLE_SHARE = 0.01


def main():
    checks = []
    p = pd.read_stata(os.path.join(IN_DIR, "ALB_2022_Pensioners.dta"), convert_categoricals=False)
    out = pd.DataFrame({
        "id": np.arange(1, len(p) + 1, dtype="int32"),
        "source_id": p.source_id,
        "gender": p.gender.astype("int8"),
        "pension_type": p.pension_type.astype("int8"),
        "pension_class": np.int8(1),
        "pension_id": p.pension_type.astype("int8"),
        "pension_subtype": p.pension_subtype.astype("int8"),
        "survivor_class": p.survivor_class.astype("int8"),
        "pension_benefit": p.pension_benefit.astype(float),
        "compensations": p.compensations.astype(float),
        "supplementary": p.supplementary.astype(float),
        "urban": p.urban,
        "yob": p.yob.astype("int16"),
        "startyear": p.startyear.astype("int16"),
        "age": p.age.astype("int16"),
        "los": p.los,
    })
    child = (out.pension_type == 3) & (out.survivor_class == 2)
    out["surv_end_age"] = np.where(child & (out.age < CHILD_END), CHILD_END,
                                   np.where(child & (out.age < STUDENT_END), STUDENT_END, np.nan))
    n_ended = int((child & (out.age >= STUDENT_END)).sum())
    out["weight"] = out.pension_type.map({t: TOTALS[t] / int((out.pension_type == t).sum()) for t in TOTALS})
    labels = {"pension_benefit": "Monthly pension of the compulsory scheme (ALL)",
              "compensations": "Monthly compensations, state budget (ALL); not projected",
              "supplementary": "Monthly supplementary pensions by law (ALL); not projected",
              "surv_end_age": "Age at which a child's survivor pension ends",
              "weight": "Pensions represented (type total of the SII workbook / rows)"}
    out.to_stata(os.path.join(IN_DIR, "synthetic_pensioners_ALB_100pct.dta"), write_index=False, variable_labels=labels, version=118)

    # 1% sample within each type, weights to the same totals
    s = pd.concat([out[out.pension_type == t].sample(frac=SAMPLE_SHARE, random_state=SEED) for t in TOTALS])
    s = s.sort_values("id").copy()
    s["weight"] = s.pension_type.map({t: TOTALS[t] / int((s.pension_type == t).sum()) for t in TOTALS})
    s.to_stata(os.path.join(IN_DIR, "synthetic_pensioners_ALB_1pct.dta"), write_index=False, variable_labels=labels, version=118)

    names = {1: "old age", 2: "disability", 3: "survivor"}
    for t in (1, 2, 3):
        f = out[out.pension_type == t]
        checks.append([f"{names[t]}: rows / weighted total", len(f), f"{TOTALS[t]}"])
        checks.append([f"{names[t]}: mean pension (ALL a month)", round(float(f.pension_benefit.mean())), ""])
        checks.append([f"{names[t]}: spending a year at end-2022 level (ALL million, weighted)",
                       round(float((f.pension_benefit * f.weight).sum() * 12 / 1e6)), ""])
    checks.append(["Child survivor pensions with an end age", int(out.surv_end_age.notna().sum()), "18, or 25 for ages 18-24"])
    checks.append(["Child survivor pensions aged 25 or more (kept for life)", n_ended, "probably disabled children"])
    checks.append(["1% sample rows", len(s), ""])
    checks.append(["Total spending a year, end-2022 level (ALL million)", round(float((out.pension_benefit * out.weight).sum() * 12 / 1e6)),
                   "SII spending 2022: 126,807 million (pensions rose during the year, AD8)"])
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(os.path.join(OUT_DIR, "ALB_baseyear_pensioners_checks.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["item", "value", "note"])
        w.writerows(checks)
    for c in checks:
        print(f"{c[0][:80]:<80} {c[1]!s:>12}  {c[2]}")


if __name__ == "__main__":
    main()
