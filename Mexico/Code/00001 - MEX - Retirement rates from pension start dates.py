"""
00001 - MEX - Retirement rates from pension start dates (option B', user decision of 19 Nov 2026)

Annual retirement rates of the eligible, by sex and years from the normal retirement age, from the exact
dates of birth and of the start of the old-age pensions of the 1973 law in payment in 2020.

    rate(g, k) = awards at age 65 + k / awards at age 65 + k or later      (k = age at award - normal age)

for the awards of AWARD_YEARS, ages 60-79 (k = -5 .. 14); the engine holds the last rate for later keys.
Same definition as Generic step 15 (a synthetic cohort of people who all retire eventually), but:
  - the age at award is exact (start date - birth date), not age in 2020 - (2020 - start year), which
    can be one year off and dropped part of the awards at 60 (open_questions.md, section I);
  - single ages to 79 instead of holding the rate at 65;
  - the key is the number of years from the normal retirement age (column years_from_retage), so the
    rates move with the retirement age of the rules (engine/sim/retirement.do, rule 3).

Input (read only)
  MEX/_IMSS Documents/Data_received in 2022/BM_IMSS_PENS73_2020_V2.txt   (IMSS, 1973-law pensions, 2020)
    Tipo_pension 1 = cesantía en edad avanzada y vejez (old age)
Output
  Mexico/Inputs/Defaults/retirement/retirement_rates_MEX_pension_start_dates.csv
      year, gender (1 men, 2 women), years_from_retage, retirement_rate, retirees, at_risk
"""
import os

import numpy as np
import pandas as pd

SRC = r"C:\Users\Duncan\OneDrive\World Bank\MEX\_IMSS Documents\Data_received in 2022\BM_IMSS_PENS73_2020_V2.txt"
OUT = r"C:\Users\Duncan\OneDrive\World Bank\Mexico\Inputs\Defaults\retirement\retirement_rates_MEX_pension_start_dates.csv"
AWARD_YEARS = (2015, 2019)
NORMAL_AGE = 65          # Ley 73, art. 138 (vejez at 65; cesantía from 60): the key 0 of the table
MIN_AGE, MAX_AGE = 60, 79
TABLE_YEAR = 2025        # first projection year; the engine uses the table for every year

d = pd.read_csv(SRC, dtype=str, usecols=["Fecha_nacimiento", "Genero", "Tipo_pension", "Fecha_inicio_pension"])
d = d[d.Tipo_pension == "1"]
b = pd.to_datetime(d.Fecha_nacimiento, format="%d/%m/%Y", errors="coerce")
s = pd.to_datetime(d.Fecha_inicio_pension, format="%d/%m/%Y", errors="coerce")
# Exact age in whole years at the start date
age = s.dt.year - b.dt.year - ((s.dt.month < b.dt.month) | ((s.dt.month == b.dt.month) & (s.dt.day < b.dt.day))).astype(int)
d = pd.DataFrame({"gender": d.Genero.map({"M": 1, "F": 2}), "age": age, "sy": s.dt.year})
print("old-age pensions:", len(d), "| unreadable dates:", int(d.age.isna().sum()))
d = d[d.sy.between(*AWARD_YEARS) & (d.age >= MIN_AGE) & d.gender.notna()]
print(f"awards {AWARD_YEARS[0]}-{AWARD_YEARS[1]} at {MIN_AGE} or over:", len(d))

rows = []
for g, x in d.groupby("gender"):
    n = x.age.value_counts().sort_index()
    at_risk = n[::-1].cumsum()[::-1]
    for a in range(MIN_AGE, MAX_AGE + 1):
        rows.append({"year": TABLE_YEAR, "gender": int(g), "years_from_retage": a - NORMAL_AGE,
                     "retirement_rate": round(float(n.get(a, 0) / at_risk.get(a, np.nan)), 6),
                     "retirees": int(n.get(a, 0)), "at_risk": int(at_risk.get(a, 0))})
out = pd.DataFrame(rows)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
out.to_csv(OUT, index=False)
print(out.pivot(index="years_from_retage", columns="gender", values="retirement_rate").round(3).to_string())
