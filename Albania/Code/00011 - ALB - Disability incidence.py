"""
00011 - ALB - Disability incidence (stage D1 of docs/disability_proposal.md; user decision of 19 Nov 2026)

Annual chance that a covered affiliate becomes a disability pensioner, by sex and age:

    rate(g, a) = disability pensions awarded in 2016-2022 at age a (per year) / covered affiliates of age a in 2022

computed by five-year age group (20-24 ... 60-64; under 20 with 20-24) and given to each single age of the group.

Covered (the same test as engine/blocks/disability.do, so that the engine applies the rates to the people they
were estimated on): below the normal retirement age of 2022, at least 12 months of service (the minimum of the
reduced pension, Art. 37/1, and of the young, Art. 35), and contributions in the last five years: contributed
in 2022, or a period without contributions of at most 48 months (so that 12 months fall in the five years), or the
full insurance period of Art. 92 (37 years 8 months in 2022), which waives that test.

Shares of the new disability pensions by degree, by sex (awards 2016-2022): partial, with care; the rest full.
'Reduced' pensions (Art. 37/1) are not a degree: the engine pays them to the fully disabled who miss the period.

Limits: the awards are those still in payment in 2022 (awards of 2016-2021 that ended by death are missing:
a small understatement); the covered affiliates are those of 2022, used for every year.

Inputs (Albania/Inputs): ALB_2022_Pensioners.dta, synthetic_affiliates_ALB_100pct_annualized.dta
Output: Albania/Inputs/Defaults/disability/disability_incidence_ALB.csv  gender, age, rate, share_partial, share_care
Checks: Albania/Outputs/ALB_disability_incidence_checks.csv
"""
import os

import numpy as np
import pandas as pd

ROOT = r"C:\Users\Duncan\OneDrive\World Bank\Albania"
IN_DIR = os.path.join(ROOT, "Inputs")
OUT = os.path.join(IN_DIR, "Defaults", "disability", "disability_incidence_ALB.csv")
AWARD_YEARS = (2016, 2022)
NORMAL_AGE_2022 = {1: 65, 2: 736 / 12}      # rules/ALB/rules.yaml, eligibility.normal_age
MIN_MONTHS = 12                              # Art. 35 (below 20) and Art. 37/1 (reduced pension)
RECENT_GAP = 5 * 12 - 12                     # Art. 35(2): 12 months within the last 5 years
WAIVER_MONTHS = 452                          # Art. 92 insurance period of 2022 (37 years 8 months)
AGE_GROUPS = [(15, 24), (25, 29), (30, 34), (35, 39), (40, 44), (45, 49), (50, 54), (55, 59), (60, 64)]

p = pd.read_stata(os.path.join(IN_DIR, "ALB_2022_Pensioners.dta"), convert_categoricals=False,
                  columns=["pension_type", "pension_subtype", "subtype_text", "gender", "startyear", "yob", "weight"])
d = p[(p.pension_type == 2) & p.startyear.between(*AWARD_YEARS)].copy()
d["age"] = d.startyear - d.yob
n_years = AWARD_YEARS[1] - AWARD_YEARS[0] + 1

a = pd.read_stata(os.path.join(IN_DIR, "synthetic_affiliates_ALB_100pct_annualized.dta"), convert_categoricals=False,
                  columns=["age", "gender", "los", "dens", "spell_length", "weight"])
below = a.age < a.gender.map(NORMAL_AGE_2022)
recent = (a.dens > 0) | (a.spell_length <= RECENT_GAP) | (a.los >= WAIVER_MONTHS)
a["covered"] = below & (a.los >= MIN_MONTHS) & recent

rows, checks = [], []
for g in (1, 2):
    dg, ag = d[d.gender == g], a[(a.gender == g) & a.covered]
    share_partial = float((dg.subtype_text == "PARTIAL DISABILITY").mean())
    share_care = float(dg.subtype_text.str.contains("WITH CARE").mean())
    checks += [[f"gender {g}: awards {AWARD_YEARS[0]}-{AWARD_YEARS[1]} a year", round(dg.weight.sum() / n_years, 1)],
               [f"gender {g}: covered affiliates 2022", int(ag.weight.sum())],
               [f"gender {g}: share partial", round(share_partial, 4)], [f"gender {g}: share with care", round(share_care, 4)]]
    top = int(np.ceil(NORMAL_AGE_2022[g])) - 1
    for lo, hi in AGE_GROUPS:
        hi_g = min(hi, top)
        if lo > hi_g:
            continue
        aw = dg.weight[dg.age.between(lo, hi_g)].sum() / n_years
        ex = ag.weight[ag.age.between(lo, hi_g)].sum()
        rate = aw / ex if ex > 0 else 0.0
        checks.append([f"gender {g}: ages {lo}-{hi_g}: awards a year / covered / rate", f"{aw:.1f} / {ex:.0f} / {rate:.5f}"])
        for age in range(lo, hi_g + 1):
            rows.append({"gender": g, "age": age, "rate": round(rate, 7),
                         "share_partial": round(share_partial, 5), "share_care": round(share_care, 5)})
out = pd.DataFrame(rows)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
out.to_csv(OUT, index=False)
# Check: the rates applied to the covered affiliates of 2022 give back the awards a year
m = a[a.covered].merge(out, on=["gender", "age"], how="left")
checks.append(["Expected awards a year at the 2022 covered affiliates", round(float((m.rate.fillna(0) * m.weight).sum()), 1)])
checks.append(["Awards a year in the data", round(d.weight.sum() / n_years, 1)])
pd.DataFrame(checks, columns=["item", "value"]).to_csv(os.path.join(ROOT, "Outputs", "ALB_disability_incidence_checks.csv"), index=False)
for c in checks:
    print(f"{c[0]:<70} {c[1]}")
