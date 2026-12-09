"""
00010 - ALB - Cohort fertility from UN WPP

Completed fertility of each cohort of Albanian women (children per woman by age 50, by year of
birth), from the UN World Population Prospects 2024, medium variant: age-specific fertility rates
by single year of age 15-49 and calendar year 1950-2100. The cohort born in year y is at age a in
year y + a, so its completed fertility is the sum over a = 15..49 of ASFR(a, y + a) / 1000.
Complete for cohorts born 1935-2051 (estimates to 2023, projections after).

Used by 00004 for the share of women who will qualify for the mothers' route (six or more
children, Article 93; AN22, user request of 19 Nov 2026).

Input (read only)
  Generic/Input/Defaults/fertility/Input data/WPP2024_Fertility_by_Age1.csv   (UN DESA, WPP 2024)
Output
  Albania/Inputs/Defaults/fertility/cohort_fertility_ALB.csv   yob, ctfr, source
"""
import os

import pandas as pd

SRC = (r"C:\Users\Duncan\OneDrive\World Bank\Generic\Input\Defaults\fertility\Input data"
       r"\WPP2024_Fertility_by_Age1.csv")
OUT_DIR = r"C:\Users\Duncan\OneDrive\World Bank\Albania\Inputs\Defaults\fertility"
ISO3 = "ALB"
VARIANT = "Medium"

parts = []
for ch in pd.read_csv(SRC, usecols=["ISO3_code", "Variant", "Time", "AgeGrpStart", "ASFR"], chunksize=2_000_000,
                      low_memory=False):
    s = ch[(ch.ISO3_code == ISO3) & (ch.Variant == VARIANT)]
    if len(s):
        parts.append(s)
d = pd.concat(parts)
d["yob"] = d.Time - d.AgeGrpStart
asfr = d.pivot_table(index="yob", columns="AgeGrpStart", values="ASFR")
asfr = asfr[asfr.notna().all(axis=1)]                     # cohorts observed at every age 15-49
out = pd.DataFrame({"yob": asfr.index.astype(int), "ctfr": (asfr.sum(axis=1) / 1000).round(4).to_numpy()})
out["source"] = "UN WPP 2024 medium variant, sum of ASFR along the cohort"
os.makedirs(OUT_DIR, exist_ok=True)
out.to_csv(os.path.join(OUT_DIR, f"cohort_fertility_{ISO3}.csv"), index=False)
print(out[out.yob % 5 == 0].to_string(index=False))
