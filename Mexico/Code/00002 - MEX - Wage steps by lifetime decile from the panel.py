"""
00002 - MEX - Wage steps by lifetime decile, from the longitudinal data (wage plan W1; user decisions of 19 Nov 2026)

NOT USED by the Mexican baseline since 19 Nov 2026: the user chose the base-year steps of 00003, because
these panel steps flattened the projected age profile of wages (PROSTv2/docs/wage_decile_plan.md, section 7).
Kept for comparison.

The projection keeps each affiliate in one wage decile WITHIN THEIR SEX AND AGE for life
(docs/wage_decile_plan.md). Every year a worker's wage moves with the average wage and with a step that
depends on sex, age and that decile:

    wage(t+1) = wage(t) x (1 + aggregate wage growth) x step(sex, age, decile)

    step(sex, age, decile) = how a worker's wage RELATIVE TO THE AVERAGE WAGE changes from one year to the next

The same rule is used for every country (engine: wages.growth_method = lifetime_decile_steps). Mexico takes
the steps from the longitudinal data (user decision 1); Mozambique and Albania from the base-year wages at
each age.

Method (panel):
  1. Annual wage of each person and year: mean of the monthly wages of the months contributed. Only years
     with at least MIN_MONTHS months count (partial years mix wage changes with months worked).
  2. Relative wage = annual wage / mean annual wage of the year (all counted person-years).
  3. Lifetime decile of each person, fixed once: their mean relative wage over all their counted years,
     ranked among the people of the same sex and year of birth (so within sex and age at any date).
     A first version ranked people every year within sex and age, on the previous year's wage; it did not
     keep people at their rank (regression to the mean: from 20 to 60 the relative wage of the lowest decile
     rose 25-40 times and that of the highest fell), so the projection's wage distribution would have
     collapsed. With a decile fixed per person, the steps describe how a fixed group of people moves with
     age, which is what the projection assumes.
  4. Step = relative wage in t+1 / relative wage in t, for each person counted in both years (the same
     people at both ages). Steps outside [STEP_MIN, STEP_MAX] are dropped (data errors). People with fewer
     than MIN_YEARS counted years are not ranked (their mean is mostly one year's luck).
  5. Geometric mean of the steps by sex, age (at t) and decile, over every year of the panel; ages above
     MAX_AGE take the step 1 (as max_reliable_age of the old life-cycle model); cells with fewer than
     MIN_CELL steps use the neighbouring ages (+-2) of the same sex and decile; then a 5-year moving
     average over age of the log step.

Input (read only): MEX/2 Input from client - longitudinal microdata about affiliates.dta (monthly)
Output: Mexico/Inputs/Defaults/lifecycle wages/wage_steps_MEX.csv   gender, age, decile, wage_step, n_steps, source
Checks: Mexico/Outputs/wage_steps_MEX_checks.csv
"""
import os

import numpy as np
import pandas as pd

SRC = r"C:\Users\Duncan\OneDrive\World Bank\MEX\2 Input from client - longitudinal microdata about affiliates.dta"
OUT = r"C:\Users\Duncan\OneDrive\World Bank\Mexico\Inputs\Defaults\lifecycle wages\wage_steps_MEX.csv"
CHECKS = r"C:\Users\Duncan\OneDrive\World Bank\Mexico\Outputs\wage_steps_MEX_checks.csv"
MIN_MONTHS = 10
MIN_AGE, MAX_AGE = 15, 60          # steps estimated at ages 15-60; 1 above (max_reliable_age of the Mexican scenario)
STEP_MIN, STEP_MAX = 0.2, 5.0
MIN_CELL = 200
MIN_YEARS = 3                      # counted years needed to rank a person
CACHE = r"C:\Users\Duncan\OneDrive\World Bank\Mexico\Outputs\wage_panel_annual_MEX.pkl"   # annual wages (rebuilt if absent)
CHUNK = 5_000_000

# 1. Annual wages (chunked: the file is monthly and large); kept in CACHE for reruns
if os.path.exists(CACHE):
    a = pd.read_pickle(CACHE)
else:
    parts = []
    for ch in pd.read_stata(SRC, columns=["id", "gender", "yob", "wage", "dens", "year"], chunksize=CHUNK, convert_categoricals=False):
        ch = ch[(ch.dens > 0) & (ch.wage > 0)]
        parts.append(ch.groupby(["id", "year"]).agg(gender=("gender", "first"), yob=("yob", "first"),
                                                   wsum=("wage", "sum"), months=("wage", "size")))
        print("chunk", len(parts), flush=True)
    a = pd.concat(parts).groupby(level=[0, 1]).agg(gender=("gender", "first"), yob=("yob", "first"),
                                                  wsum=("wsum", "sum"), months=("months", "sum")).reset_index()
    a.to_pickle(CACHE)
a = a[a.months >= MIN_MONTHS].copy()
a["w"] = a.wsum / a.months
a["rel"] = a.w / a.groupby("year").w.transform("mean")
a["age"] = a.year - a.yob
print("person-years with", MIN_MONTHS, "or more months:", len(a), "| years", a.year.min(), "-", a.year.max(), flush=True)

# 3. Lifetime decile: mean relative wage over the person's counted years, ranked within sex and year of birth
p_mean = a.groupby("id").agg(gender=("gender", "first"), yob=("yob", "first"), rel=("rel", "mean"), n=("rel", "size"))
p_mean = p_mean[p_mean.n >= MIN_YEARS]
p_mean["decile"] = p_mean.groupby(["gender", "yob"]).rel.transform(
    lambda x: np.minimum((x.rank(method="first") - 1) * 10 // len(x) + 1, 10) if len(x) >= 10 else np.nan)
a = a.merge(p_mean[["decile"]], left_on="id", right_index=True, how="inner")
print("persons ranked:", len(p_mean), flush=True)

# 4. Steps from t to t+1 for the same person
a = a.sort_values(["id", "year"])
nx = a.groupby("id").shift(-1)
ok = nx.year == a.year + 1
s = pd.DataFrame({"gender": a.gender[ok], "age": a.age[ok], "decile": a.decile[ok], "step": (nx.rel / a.rel)[ok]}).dropna()
n_all = len(s)
s = s[s.step.between(STEP_MIN, STEP_MAX) & s.age.between(MIN_AGE, MAX_AGE)]
print("steps:", n_all, "| kept:", len(s), flush=True)
s["lstep"] = np.log(s.step)

# 5. Geometric means by cell, thin cells from +-2 ages, smoothing
g = s.groupby(["gender", "age", "decile"]).lstep.agg(["sum", "size"]).reset_index()
rows = []
for sex in (1, 2):
    for d in range(1, 11):
        c = g[(g.gender == sex) & (g.decile == d)].set_index("age")
        ages = range(MIN_AGE, MAX_AGE + 1)
        raw = {}
        for age in ages:
            k = 0
            while True:
                w = c.loc[[x for x in range(age - k, age + k + 1) if x in c.index]]
                if w["size"].sum() >= MIN_CELL or k >= 5:
                    break
                k += 1
            raw[age] = (w["sum"].sum() / w["size"].sum() if w["size"].sum() > 0 else 0.0, int(w["size"].sum()))
        lr = pd.Series({k: v[0] for k, v in raw.items()})
        sm = lr.rolling(5, center=True, min_periods=1).mean()
        for age in ages:
            rows.append({"gender": sex, "age": age, "decile": d, "wage_step": round(float(np.exp(sm[age])), 6),
                         "n_steps": raw[age][1], "source": f"panel {int(a.year.min())}-{int(a.year.max())} (decile fixed per person, step t to t+1)"})
out = pd.DataFrame(rows)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
out.to_csv(OUT, index=False)

# Checks: a worker who stays in a decile from 20 to 60: relative wage at 60 / at 20 = product of the steps
chk = []
for sex in (1, 2):
    for d in (1, 3, 5, 8, 10):
        x = out[(out.gender == sex) & (out.decile == d) & out.age.between(20, 59)]
        chk.append([f"sex {sex} decile {d}: relative wage at 60 / at 20 (product of steps)", round(float(x.wage_step.prod()), 3)])
# Cross-section of the last year: median relative wage at 55 / at 20 (what the median should follow)
ly = a[a.year == a.year.max()]
for sex in (1, 2):
    m20, m55 = ly[(ly.gender == sex) & (ly.age == 20)].rel.median(), ly[(ly.gender == sex) & (ly.age == 55)].rel.median()
    chk.append([f"sex {sex}: cross-section {int(a.year.max())}, median relative wage at 55 / at 20", round(float(m55 / m20), 3)])
pd.DataFrame(chk, columns=["item", "value"]).to_csv(CHECKS, index=False)
for c in chk:
    print(f"{c[0]:<75} {c[1]}")
