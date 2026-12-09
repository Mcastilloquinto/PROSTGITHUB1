"""
00013 - ALB - Lifetime wage decile of the contribution histories
Third version, 19 Nov 2026 (user request: AN26 revisited). The previous version (relative positions on the
contributors' cut points) is kept as Albania/Outputs/00013_previous_version_relative_positions.py.txt and its output
as Albania/Inputs/ALB_history_lifetime_decile_RELATIVE.dta.

The contribution histories (ALB_contribution_histories.dta, step 00002) have months contributed by year but no
wages. They belong to old-age pensioners (97-98% of the awards of 2016-2022), whose starting pension follows the
formula of Art. 32 (rules/ALB/rules.yaml):

    starting pension = SP x service / full period  +  1% x service x reference wage
=>  reference wage   = (starting pension / service in years - SP / full period in years) / 1%

Steps (user, 19 Nov 2026):
 1. Implied wage by year of award. For each award year 2016-2022 the reference wage is backed out with that
    year's full insurance period of Art. 92 (SII table: 35y8m in 2016 ... 37y8m in 2022) and that year's SP, taken
    as the minimum of the awards of the year (the spike of the starting pensions: no old-age pension is paid below
    the social pension, Art. 32(4)). It is then brought to 2022 terms with the growth of the SII average
    contributory wage (the valorisation of the assessment base follows the average contribution: workbook sheet
    '3. benefit formula rules'). 2018-2022 from the workbook (Cont_total, SII employed state + private); 2016-2017
    extrapolated back at the average growth of 2018-2020 (ASSUMPTION: no SII wage series before 2018 in the
    folders). The implied wages are compared with the 2022 wages of the contributors
    (Albania/Outputs/ALB_implied_wage_by_award_year.csv).
 2. Pensioners NOT at the minimum: their implied wage (2022 terms) is pooled with the wages of the base-year
    affiliates of the same sex aged CONTRIB_AGES (observed June 2022 wages, and the wages imputed in 00004 to those
    without a June wage). The decile cut points are those of the pooled distribution, by sex.
 3. Pensioners AT the minimum (their formula pension is below the social pension, so their implied wage is not
    identified): a wage is imputed from their contribution density. Density = service / months from age 20 to
    the award (the whole career, including the service before 1994). The person's density percentile among ALL
    pensioners of the same sex gives the wage at the same percentile of the implied wages of the pensioners not at
    the minimum (same sex), capped at the highest wage consistent with a pension at the minimum (the wage at which
    the formula gives exactly SP, given the person's service and award year).
    The imputed wage is placed on the cut points of step 2 (the pool does not include them).

Left out (no decile; dropped from the estimation in 00014): kinds 4 (early or reduced: the reduction depends on
the months early) and 5 (other), pensions without service, and awards before 2016 (about 1% of the histories:
the SII table and the minimum of those years are not reliable, and only 10% of those awards have a history).

Input:  Albania/Inputs/ALB_2022_Pensioners.dta, ALB_contribution_histories.dta,
        synthetic_affiliates_ALB_100pct_annualized.dta; Albania/Data/2022 aggregate workbook (read-only)
Output: Albania/Inputs/ALB_history_lifetime_decile.dta   pension_id_number, wage_decile_life, ref_wage_backout
Checks: Albania/Outputs/ALB_history_lifetime_decile_checks.csv, ALB_implied_wage_by_award_year.csv
"""
import os

import numpy as np
import openpyxl
import pandas as pd

ROOT = r"C:\Users\Duncan\OneDrive\World Bank\Albania"
SEED = 20221119
CONTRIB_AGES = (40, 59)            # affiliates whose wages enter the pool (assumption kept from the previous version)
AWARD_YEARS = range(2016, 2023)
# Full insurance period of Art. 92 (months), categories II-III, SII table in sheet '3. benefit formula rules'
FULL_MONTHS = {2016: 428, 2017: 432, 2018: 436, 2019: 440, 2020: 444, 2021: 448, 2022: 452}
rng = np.random.default_rng(SEED)

# ---------------------------------------------------------------- wage index (SII average contributory wage)
wb = openpyxl.load_workbook(os.path.join(ROOT, "Data", "2022", "Aggregate Data_active participants_22.05.2023.xlsx"),
                            read_only=True, data_only=True)
sii = None
seen_total = False
for row in wb["Cont_total"].iter_rows(values_only=True):
    r = [c for c in row if c is not None]
    if r and r[0] == "1+2":
        seen_total = True
    if seen_total and r and r[0] == "SII":
        sii = dict(zip(range(2018, 2023), r[7:12]))      # block 'average wage', 2018-2022
        break
if sii is None:
    raise SystemExit("SII average wage (state + private) not found in Cont_total")
g = (sii[2020] / sii[2018]) ** 0.5
sii[2017] = sii[2018] / g
sii[2016] = sii[2017] / g
to2022 = {y: sii[2022] / sii[y] for y in AWARD_YEARS}

# ---------------------------------------------------------------- pensioners and their implied wages
p = pd.read_stata(os.path.join(ROOT, "Inputs", "ALB_2022_Pensioners.dta"), convert_categoricals=False,
                  columns=["id", "pension_type", "pension_subtype", "has_history", "startyear", "start_benefit", "los", "gender", "yob"])
o = p[(p.pension_type == 1) & (p.has_history == 1)].copy()
n_all = len(o)
o = o[o.pension_subtype.isin([1, 2, 3]) & (o.los > 0) & (o.start_benefit > 0) & o.startyear.isin(AWARD_YEARS)].copy()
sp = o.groupby("startyear").start_benefit.agg(lambda x: x.mode().iloc[0])      # the minimum of each award year
o["sp"] = o.startyear.map(sp)
o["full"] = o.startyear.map(FULL_MONTHS)
o["at_minimum"] = o.start_benefit <= o.sp * 1.005
o["wage_award"] = (o.start_benefit / (o.los / 12) - o.sp / (o.full / 12)) / 0.01
o["wage_2022"] = o.wage_award * o.startyear.map(to2022)
# highest wage consistent with a pension at the minimum (formula = SP), 2022 terms
o["cap_2022"] = (o.sp * (1 - o.los / o.full)) / (0.01 * o.los / 12) * o.startyear.map(to2022)

# Contribution density over the whole career: service / months from age 20 to the award (capped at 1). The density
# from the yearly history (1995 on) was tried first: it is 0 for 72% of the men at the minimum (their service is
# mostly before 1994), so it cannot rank them; the career density includes the service before 1994.
o["density"] = (o.los / (12 * (o.startyear - o.yob - 20))).clip(0, 1)
n_nodens = int(o.density.isna().sum())

# ---------------------------------------------------------------- affiliates (observed and imputed wages)
a = pd.read_stata(os.path.join(ROOT, "Inputs", "synthetic_affiliates_ALB_100pct_annualized.dta"), convert_categoricals=False,
                  columns=["age", "gender", "wage", "reference_wage", "weight", "base_group"])
a = a[a.age.between(*CONTRIB_AGES) & (a.reference_wage > 0)]

# ---------------------------------------------------------------- step 1: comparison table
rows = []
for sex in (1, 2):
    for y in AWARD_YEARS:
        x = o[(o.gender == sex) & (o.startyear == y)]
        nm = x[~x.at_minimum]
        rows.append({"sex": sex, "award_year": y, "awards": len(x), "share_at_minimum": round(x.at_minimum.mean(), 3),
                     "SP_used": sp[y], "full_period_months": FULL_MONTHS[y], "index_to_2022": round(to2022[y], 4),
                     "median_wage_award_terms (not at min.)": round(nm.wage_award.median()),
                     "median_wage_2022_terms (not at min.)": round(nm.wage_2022.median()),
                     "mean_wage_2022_terms (not at min.)": round(nm.wage_2022.mean()),
                     "p25_2022": round(nm.wage_2022.quantile(.25)), "p75_2022": round(nm.wage_2022.quantile(.75))})
    for lab, w in (("June 2022 contributors, ages 40-59", a[(a.gender == sex) & (a.base_group == 0)].reference_wage),
                   ("affiliates 40-59, observed and imputed", a[a.gender == sex].reference_wage)):
        rows.append({"sex": sex, "award_year": lab, "awards": len(w), "median_wage_2022_terms (not at min.)": round(w.median()),
                     "mean_wage_2022_terms (not at min.)": round(w.mean()), "p25_2022": round(w.quantile(.25)), "p75_2022": round(w.quantile(.75))})
cmp_ = pd.DataFrame(rows)
cmp_.to_csv(os.path.join(ROOT, "Outputs", "ALB_implied_wage_by_award_year.csv"), index=False)
print(cmp_.to_string(index=False))

# ---------------------------------------------------------------- steps 2 and 3
o["wage_used"] = np.where(o.at_minimum, np.nan, o.wage_2022)
o["imputed"] = 0
n_cap = 0
cut_rows = []
for sex in (1, 2):
    m = o.gender == sex
    # density deciles over all pensioners of this sex
    # Percentile mapping: the density percentile among ALL pensioners of this sex (ties share the average rank) gives
    # the wage at the same percentile of the wages of the pensioners not at the minimum; capped at the highest wage
    # consistent with a pension at the minimum. (A random donor of the same density decile was tried first: within a
    # low-density cell only the high earners clear the minimum, so the donors were selected upwards and the women at
    # the minimum got a higher median wage, 32,165, than the women above it, 31,470.)
    pct = o.loc[m, "density"].rank(method="average", pct=True)
    nonmin = np.sort(o.loc[m & ~o.at_minimum, "wage_2022"].to_numpy(float))
    rec = o.index[m & o.at_minimum]
    mapped = np.quantile(nonmin, pct.loc[rec].fillna(0).clip(0, 1).to_numpy())
    cap = o.loc[rec, "cap_2022"].clip(lower=0).to_numpy(float)
    o.loc[rec, "wage_used"] = np.minimum(mapped, cap)
    o.loc[rec, "imputed"] = 1
    n_cap += int((cap < mapped).sum())
    pool = np.concatenate([a.loc[a.gender == sex, "reference_wage"].to_numpy(float),
                           o.loc[m & ~o.at_minimum & (o.wage_2022 > 0), "wage_2022"].to_numpy(float)])
    cuts = np.quantile(pool, np.linspace(0.1, 0.9, 9))
    cut_rows.append([sex] + [round(c) for c in cuts])
    o.loc[m, "wage_decile_life"] = np.searchsorted(cuts, o.loc[m, "wage_used"].to_numpy(), side="right") + 1
    print(f"sex {sex}: pooled cut points", [round(c) for c in cuts])

out = o.loc[o.wage_decile_life.notna(), ["id", "wage_decile_life", "wage_used"]].rename(
    columns={"id": "pension_id_number", "wage_used": "ref_wage_backout"})
out["wage_decile_life"] = out.wage_decile_life.astype("int8")
out.to_stata(os.path.join(ROOT, "Inputs", "ALB_history_lifetime_decile.dta"), write_index=False,
             variable_labels={"pension_id_number": "Pension number (id of ALB_2022_Pensioners.dta)",
                              "wage_decile_life": "Lifetime decile on the pooled affiliate + pensioner wages (sex)",
                              "ref_wage_backout": "Reference wage, 2022 terms (backed out, or imputed at the minimum)"})

chk = [["old-age pensions with a history", n_all], ["given a decile (awards 2016-2022, kinds 1-3)", len(out)],
       ["at the minimum: wage imputed from density", int(o.at_minimum.sum())],
       ["at the minimum: mapped wage above the bound, set to the bound", n_cap],
       ["without a density (no history year before the award)", n_nodens],
       ["not at the minimum with a backed-out wage <= 0", int(((~o.at_minimum) & (o.wage_2022 <= 0)).sum())],
       ["SII wage growth used for 2016-2017 (a year, assumption)", round(g - 1, 4)]]
for sex in (1, 2):
    chk.append([f"sex {sex}: pooled cut points (ALL, 2022)", " ".join(str(c) for c in cut_rows[sex - 1][1:])])
    for lab, sel in (("not at the minimum", ~o.at_minimum), ("at the minimum (imputed)", o.at_minimum)):
        x = o[(o.gender == sex) & sel]
        chk.append([f"sex {sex}, {lab}: share by decile 1-10",
                    " ".join(f"{v:.3f}" for v in x.wage_decile_life.value_counts(normalize=True).reindex(range(1, 11), fill_value=0))])
        chk.append([f"sex {sex}, {lab}: median density / median wage 2022", f"{x.density.median():.3f} / {x.wage_used.median():.0f}"])
pd.DataFrame(chk, columns=["item", "value"]).to_csv(os.path.join(ROOT, "Outputs", "ALB_history_lifetime_decile_checks.csv"), index=False)
for c in chk:
    print(f"{c[0]:<70} {c[1]}")
print(out.wage_decile_life.value_counts(normalize=True).sort_index().round(3).to_dict())
