"""WORLD BANK PROSTv2 PENSION ANALYSIS

Title:   Retirement rates (step C8) and survivor parameters (step C10) for Albania
Country: Albania          Base year: 2022          Date: November 2026

Retirement rates (behaviour rate_table of the scenario). The engine applies the rate of the row
(year, sex, years from the normal age) to affiliates who can draw a pension; with ages in months
the key is floor(age + age_frac - normal age). Method of "Generic\15 - Pre-processing - Estimate
retirement hazards from the pensioner database": old-age pensions awarded 2016-2022, by sex and
years between the age at award and the normal age of the year of award (k):
    rate(k) = awards at k / awards at k or later
computed in three groups, because each key is reached by a different eligible group:
  mothers with many children (women): the route opens at 55 whatever the normal age, so their rates
            are estimated by age (55, 56, 57, 58+) from their awards and placed, for each year to 2056,
            at the key of that age (55 is 6 years before the normal age in 2023, 12 in 2056);
  k = -3..-1: awards with the full insurance period of the year (the early route);
  k >= 0:   every other award.
Normal age by year of award: men 65; women 61 years 4 months in 2022, 2 months less for each year
before (SII table). Full insurance period: 37 years 8 months in 2022, 4 months less for each year
before. Ages at award are whole years in the file: k = floor(age at award + 0.5 - normal age).
Keys 3 and above are pooled into one rate (few awards): awards at 3 or later / years at risk at
keys 3-10. The rates are held after the last key (engine). One table per year 2023-2056 (the mothers' keys move
with the normal age); the 2056 table is used afterwards.
Known bias: a cross-section of recent awards, not followed cohorts; people who die before retiring
are not in the at-risk counts. To compare with the awards of the first run.

Survivor parameters (scenario survivor_behaviour):
  claim rate   = survivor pensions awarded in 2022 (SII: 1,745) / deaths in 2022 of pensioners
                 (old age and disability, SII totals) and of affiliates with 15 years of service
                 (base-year file), from the PROST 15 probabilities of dying
  multi share  = share of survivor pensions awarded 2016-2022 paid to more than one person
                 (share of the deceased's pension 75% or 100%: a spouse with children, AR8)
  orphan share = share of those awards paid to children only
Outputs: Albania/Inputs/Defaults/retirement/retirement_rates_ALB.csv
         Albania/Inputs/Defaults/survivors/survivor_parameters_ALB.csv
         Albania/Outputs/ALB_retirement_survivor_checks.csv
"""
import csv
import os

import numpy as np
import pandas as pd

ROOT = r"C:\Users\Duncan\OneDrive\World Bank\Albania"
IN_DIR = os.path.join(ROOT, "Inputs")
OUT_DIR = os.path.join(ROOT, "Outputs")
AWARD_YEARS = range(2016, 2023)
RATE_YEAR = 2023
SURVIVOR_AWARDS_2022 = 1_745          # SII workbook, new pensions 2022
TOTALS = {1: 572_736, 2: 67_167}
MOTHER_AGE = 55                       # age of the mothers' route (Art. 93)
LAST_RULE_YEAR = 2056                 # last change of the normal age (SII table)
POOL_FROM = 3                         # keys 3 and above: one rate (awards at 3+ / years at risk at 3-10)


def normal_age(gender, year):
    return np.where(gender == 1, 65.0, 736 / 12 - (2022 - year) * 2 / 12)


def normal_age_rule(gender, year):
    """Normal age of the SII table in a projection year (general categories): men 65 to 2032, then one
    month more a year to 67 in 2056; women 61 years 4 months in 2022, two months more a year to 67."""
    if gender == 1:
        return 65 + min(max(year - 2032, 0), 24) / 12
    return min(736 + 2 * (year - 2022), 804) / 12


def full_period(year):
    return (452 - (2022 - year) * 4) / 12


def hazards(k, lo, hi):
    out = {}
    for x in range(lo, hi + 1):
        at_risk = int((k >= x).sum())
        out[x] = (int((k == x).sum()) / at_risk) if at_risk else np.nan
    return out


def main():
    checks = []
    p = pd.read_stata(os.path.join(IN_DIR, "ALB_2022_Pensioners.dta"), convert_categoricals=False,
                      columns=["pension_type", "pension_subtype", "gender", "startyear", "age_at_retirement", "age",
                               "los", "survivor_class", "survivor_share"])
    oa = p[(p.pension_type == 1) & p.startyear.isin(AWARD_YEARS)].copy()
    oa["k"] = np.floor(oa.age_at_retirement + 0.5 - normal_age(oa.gender, oa.startyear)).astype(int)
    oa["full"] = oa.los / 12 >= full_period(oa.startyear) - 1e-9
    rows = []
    for g in (1, 2):
        sub = oa[oa.gender == g]
        mothers = sub[sub.pension_subtype == 3]
        rest = sub[sub.pension_subtype != 3]
        rates = {}
        early = rest[rest.full]
        rates.update({x: v for x, v in hazards(early.k, -3, -1).items() if not np.isnan(v)})
        late = rest[rest.k >= 0].k
        rates.update({x: v for x, v in hazards(late, 0, POOL_FROM - 1).items() if not np.isnan(v)})
        rates[POOL_FROM] = int((late >= POOL_FROM).sum()) / int(sum((late >= x).sum() for x in range(POOL_FROM, 11)))
        # Mothers with many children: the route opens at 55 whatever the normal age, so their rates are
        # set by age (55, 56, 57; 58 and over pooled) and placed at the key of that age in each year
        if g == 2:
            ma = mothers.age_at_retirement[mothers.age_at_retirement >= MOTHER_AGE]
            h = {m: v for m, v in hazards(ma, MOTHER_AGE, MOTHER_AGE + 2).items()}
            later = ma[ma >= MOTHER_AGE + 3]
            h_late = len(later) / max(sum((ma >= m).sum() for m in range(MOTHER_AGE + 3, MOTHER_AGE + 8)), 1)
            checks.append(["Mothers' route: rate by age 55 / 56 / 57 / 58+", " / ".join(f"{h[m]:.3f}" for m in sorted(h)) + f" / {h_late:.3f}",
                           "placed at the key of each age in each year"])
        for y in range(RATE_YEAR, LAST_RULE_YEAR + 1):
            r = dict(rates)
            if g == 2:
                for m in range(MOTHER_AGE, 70):
                    k = int(np.floor(m + 0.5 - normal_age_rule(2, y)))
                    if k > -4:
                        break
                    r[k] = h.get(m, h_late)
            for x in sorted(r):
                rows.append([y, g, x, round(float(r[x]), 6)])
        checks.append([f"Retirement rates, gender {g}: keys", f"{min(rates)}..{max(rates)}",
                       " ".join(f"{x}:{rates[x]:.3f}" for x in sorted(rates))])
        checks.append([f"Old-age awards 2016-2022, gender {g}: share at k<0 / 0 / 1-2 / 3+",
                       " / ".join(f"{v:.3f}" for v in ((sub.k < 0).mean(), (sub.k == 0).mean(), sub.k.between(1, 2).mean(), (sub.k >= 3).mean())), ""])
    os.makedirs(os.path.join(IN_DIR, "Defaults", "retirement"), exist_ok=True)
    with open(os.path.join(IN_DIR, "Defaults", "retirement", "retirement_rates_ALB.csv"), "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["year", "gender", "years_from_retage", "retirement_rate"])
        w.writerows(rows)

    # ---------------- survivors
    q = pd.read_csv(os.path.join(IN_DIR, "Defaults", "mortality", "mortality_ALB.csv"))
    q["gender"] = q.sex.map({"male": 1, "female": 2})
    q = q.set_index(["gender", "age"])["y2022"]
    pen = p[p.pension_type.isin([1, 2])].copy()
    pen["w"] = pen.pension_type.map({t: TOTALS[t] / int((pen.pension_type == t).sum()) for t in TOTALS})
    pen["q"] = [q.get((g, min(max(a, 0), 100)), np.nan) for g, a in zip(pen.gender, pen.age)]
    d_pen = float((pen.q * pen.w).sum())
    aff = pd.read_stata(os.path.join(IN_DIR, "synthetic_affiliates_ALB_100pct_annualized.dta"), columns=["gender", "age", "los", "weight"])
    aff = aff[aff.los >= 180]
    aff_q = np.array([q.get((g, min(a, 100)), np.nan) for g, a in zip(aff.gender, aff.age)])
    d_aff = float((aff_q * aff.weight).sum())
    claim = SURVIVOR_AWARDS_2022 / (d_pen + d_aff)
    sv = p[(p.pension_type == 3) & p.startyear.isin(AWARD_YEARS)]
    multi = float((sv.survivor_share >= 0.75).mean())
    orphan = float((sv.survivor_class == 2).mean())
    os.makedirs(os.path.join(IN_DIR, "Defaults", "survivors"), exist_ok=True)
    with open(os.path.join(IN_DIR, "Defaults", "survivors", "survivor_parameters_ALB.csv"), "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["year", "surv_claim_rate", "surv_multi_share", "orphan_only_share", "deaths_pensioners", "deaths_affiliates_15y", "survivor_awards"])
        w.writerow([2022, round(claim, 6), round(multi, 6), round(orphan, 6), round(d_pen), round(d_aff), SURVIVOR_AWARDS_2022])
    checks += [["Deaths 2022: pensioners (old age, disability)", round(d_pen), "PROST 15 mortality"],
               ["Deaths 2022: affiliates with 15 years of service", round(d_aff), ""],
               ["Survivor claim rate", round(claim, 4), f"{SURVIVOR_AWARDS_2022} awards / deaths"],
               ["Share of survivor awards to more than one person", round(multi, 4), "share of the pension 75% or 100%"],
               ["Share of survivor awards to children only", round(orphan, 4), ""]]
    with open(os.path.join(OUT_DIR, "ALB_retirement_survivor_checks.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["item", "value", "note"])
        w.writerows(checks)
    for c in checks:
        print(f"{c[0][:70]:<70} {c[1]!s:>12}  {c[2]}")


if __name__ == "__main__":
    main()
