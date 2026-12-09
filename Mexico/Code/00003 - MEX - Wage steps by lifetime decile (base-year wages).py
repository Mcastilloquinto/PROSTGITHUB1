"""
00003 - MEX - Wage steps by lifetime decile, from the base-year wages at each age (used by the Mexican baseline)
(wage plan, 19 Nov 2026). Same code as Mozambique/11 - MOZ - Wage steps by lifetime decile (base-year
wages).py. Adopted for Mexico by the user on 19 Nov 2026 in place of the panel steps of 00002, which
flattened the projected age profile of wages (PROSTv2/docs/wage_decile_plan.md, section 7).

The projection keeps each affiliate in one wage decile WITHIN THEIR SEX AND AGE for life. Every year a
worker's wage moves with the average wage and with a step that depends on sex, age and that decile:

    wage(t+1) = wage(t) x (1 + aggregate wage growth) x step(sex, age, decile)

Same rule for every country (engine: wages.growth_method = lifetime_decile_steps). Mexico takes the steps from
its longitudinal data; Mozambique and Albania, which have one cross-section of wages, from the base-year wages:

    step(sex, a, d) = W(sex, a + 1, d) / W(sex, a, d)

where W(sex, a, d) is the mean wage of the contributors of that sex and age in decile d. Deciles are ranked
as the engine ranks them (engine/setup/baseyear_affiliates.do): cut points of the contributors of the same
sex aged a-2 to a+2 (weighted), so that thin single ages still have ten groups. A worker who stays in
decile d therefore follows the wage of decile d across ages: the median of their age stays at the median.
Smoothing: 5-year moving average over age of the log step. Ages above MAX_AGE (the scenario's
max_reliable_age): step 1. Cells with fewer than MIN_CELL contributors take the neighbouring ages.

Input: Mexico/Inputs/synthetic_affiliates_1pct_sample_v5_annualized.dta (the base-year file of the current runs)
Output: Mexico/Inputs/Defaults/lifecycle wages/wage_steps_MEX_cross_v5.csv  gender, age, decile, wage_step, n, source
The earlier file, wage_steps_MEX_cross.csv (built from the first base-year file), is kept.

Run from any folder: the paths are taken from the place of this file in the repository.
"""
import os

import numpy as np
import pandas as pd

# [Marola, 8 Dec 2026] CHANGE: paths from the place of this file (Mexico/Code), the base-year file of the current runs,
# and a new output name so that the earlier file is kept. Original lines:
#   SRC = r"C:\Users\Duncan\OneDrive\World Bank\Mexico\Inputs\synthetic_affiliates_1pct_sample_annualized.dta"
#   OUT = r"C:\Users\Duncan\OneDrive\World Bank\Mexico\Inputs\Defaults\lifecycle wages\wage_steps_MEX_cross.csv"
INPUTS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Inputs")
SRC = os.path.join(INPUTS, "synthetic_affiliates_1pct_sample_v5_annualized.dta")
OUT = os.path.join(INPUTS, "Defaults", "lifecycle wages", "wage_steps_MEX_cross_v5.csv")
COUNTRY = "MEX"
MIN_AGE, MAX_AGE = 18, 60        # scenarios/MEX wages.max_reliable_age = 60
WINDOW = 2                       # cut points from ages a-2 .. a+2 (the engine's rule)
MIN_CELL = 30


def wquantiles(x, w, qs):
    o = np.argsort(x)
    x, w = x[o], w[o]
    cw = (np.cumsum(w) - 0.5 * w) / w.sum()
    return np.interp(qs, cw, x)


def steps(a):
    c = a[(a.dens > 0) & (a.wage > 0)]
    rows = []
    for sex in (1, 2):
        cs = c[c.gender == sex]
        W, N = {}, {}
        for age in range(MIN_AGE, MAX_AGE + 1):
            win = cs[cs.age.between(age - WINDOW, age + WINDOW)]
            one = cs[cs.age == age]
            k = 0
            while len(one) < MIN_CELL and k < 5:                    # thin single age: widen it
                k += 1
                one = cs[cs.age.between(age - k, age + k)]
            if len(win) < 10 or len(one) == 0:
                continue
            cuts = wquantiles(win.wage.to_numpy(float), win.weight.to_numpy(float), np.linspace(0.1, 0.9, 9))
            d = np.searchsorted(cuts, one.wage.to_numpy(float), side="right") + 1
            for dec in range(1, 11):
                m = d == dec
                if m.any():
                    W[(age, dec)] = np.average(one.wage.to_numpy(float)[m], weights=one.weight.to_numpy(float)[m])
                    N[(age, dec)] = int(m.sum())
        for dec in range(1, 11):
            ls = {}
            for age in range(MIN_AGE, MAX_AGE):
                if (age, dec) in W and (age + 1, dec) in W:
                    ls[age] = np.log(W[(age + 1, dec)] / W[(age, dec)])
            sm = pd.Series(ls).sort_index().rolling(5, center=True, min_periods=1).mean()
            for age in range(MIN_AGE, MAX_AGE):
                rows.append({"gender": sex, "age": age, "decile": dec,
                             "wage_step": round(float(np.exp(sm.get(age, 0.0))), 6), "n": N.get((age, dec), 0),
                             "source": f"base-year wages, {COUNTRY}, deciles within sex and age (+-{WINDOW} years)"})
    return pd.DataFrame(rows)


if __name__ == "__main__":
    a = pd.read_stata(SRC, convert_categoricals=False, columns=["age", "gender", "dens", "wage", "weight"])
    out = steps(a)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    out.to_csv(OUT, index=False)
    for sex in (1, 2):
        for d in (1, 5, 10):
            x = out[(out.gender == sex) & (out.decile == d) & out.age.between(20, 54)]
            print(f"sex {sex} decile {d}: wage at 55 / wage at 20 relative to the average (product of steps) = {x.wage_step.prod():.3f}")
