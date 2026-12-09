"""WORLD BANK PROSTv2 PENSION ANALYSIS

Title:   Base-year file of affiliates and affiliation rates for Albania (steps C3 and C5 of the Albanian plan)
Country: Albania          Base year: 2022          Date: November 2026

What the file holds (one row per person, the layout of the Mexican and Mozambican base-year files)
  G0  People with a contributory wage in June 2022 (ALB_2022_Contributors_clean.dta)       664,509
  G1  People declared in June with no wage and no contribution: contributed in other months 17,238
      (decision AD3; observed members of group I1)
  G2  People who contributed in 2022 but not in June, not in any file (I1): the yearly SII
      totals (686,756 employees and urban self-employed, 62,070 rural; AD1, AD2) less the
      June counts. Copies of June contributors of the same category
  G3  People who did not contribute in 2022 and will retire (I2): estimated from the old-age
      pensioners' contribution histories (method of docs/open_questions_albania.md, Part 3)
  Inactive people who will never retire (I3) are left out (AI4).

Service, affiliation and months worked in 2022: there is no service in the contributor data. Each
person receives the record of a donor from the contribution histories of old-age pensioners
(ALB_contribution_histories.dta) of the same sex and age, in a year in which the donor
  G0: contributed, drawn with probability proportional to the months contributed in the year
      (a person contributing in June is more likely to have worked many months);
  G1, G2: contributed, but not in every month, drawn with probability proportional to 12 - months;
  G3: did not contribute.
The donor gives: months contributed in the year (dens), service at the end of the year (los),
affiliation (loa) and the length of the current run of years with the same status (spell_length).
  - The donor gives an age of entry, the months before 1995 and the density of contribution since
    1995. The person's own career runs from that age of entry: service before 1995 only for the years
    the person was old enough to be affiliated then; 1995-2021 at the donor's density; plus the
    months of 2022. (Copying the donor's service as it stands would give people born after 1975 the
    long pre-1995 careers of the donors, all born 1941-1967.)
  - The histories cover ages 28 to 75: below 28 the donor of age 28; at old ages without a donor, the
    nearest younger age.
  - Donor age of entry: the first year with a contribution; for careers that began before 1995, the
    age implied by the months before 1994 contributed without interruption.
  - The donors are people who reached a pension: their attachment is above that of all
    contributors. The labour-market anchor of the projection corrects the share contributing.

Reference wage (career-average, revalued with the average wage): the June wage, i.e. the person
is assumed to have kept the same position relative to the average wage over the career (AR5:
the decree wages before 1994 are not reproduced). G1 and G3 have no June wage: the wage of a
June contributor of the same sex, five-year age group (and category for G1), drawn at random.

Inactive persons with pension prospects (G3), by sex and single age a:
  p(a)  share of future old-age pensioners who contributed in the year at age a (histories,
        years 2012-2021 (AI5); all years for ages below 45, where 2012+ has no data)
  R     old-age pensions awarded per year, 2019-2021 average, by sex (pensioner file)
  ages 45 to the year before the normal age: G3(a) = R x (1 - p(a))
  ages 25-44: G3(a) = C(a) x k x odds(a) / odds_ref, where C(a) are the June contributors,
        odds = (1 - p) / p, and k and odds_ref are the ratio G3 / C and the mean odds at 45-49 (AI3)
  No correction for deaths before retirement (stated in Part 3).

Mothers of six or more children, all older than 8 (route of Article 93, group 1; AN2, AN14, AN22):
elig_group = 1 for a random share of women, by year of birth:
  s0  = (awards of this kind / old-age awards to women, 2016-2022) / (share of women aged 55 in this
        file with 30 years of service) x 1.15/1.7 (the first run gave 1.7% of awards, target 1.15%)
  s(yob) = s0 x f(CTFR(yob)) / f(CTFR(1964)) for women born after 1964, s0 before, where CTFR is the
        completed fertility of the cohort (UN WPP 2024 medium variant, step 00010) and f(m) is the
        share of women with six or more children when the number of children is binomial(n, m/n)
        with mean m. n is fitted (least squares on logs, with a free scale) to the share of mothers'
        pensions among women's old-age pensions, cohorts 1940-1960 of the pensioner file
        (20% of the women born 1935-1944, 4% of those born 1960; user request of 19 Nov 2026).
        Replaces the log-linear trend in the year of birth, which fitted less well (sum of squares
        0.27 against 0.14) and fell towards zero instead of following the projected fertility.

Date of birth within the year (age_frac, used for retirement ages in months): from the birth date,
the share of 2022 after the birthday. G3 have none: the projection draws it.

Affiliation rates (C5): the year of joining cannot be read from the file (affiliation comes from
donors). The rate at age a is the rise of the share of the population affiliated (persons in this
file / population 2022, PROST 15) from age a - 1 to age a, by sex, ages 15-40, never below zero
(a synthetic cohort). People who joined and left without a pension (I3) are not in the file, so
the rates are a lower bound: checked in the first run against contributors over time.

Labour-market target (open labour market of the projection): the share of the affiliates' months
contributed in 2022, held constant (labor_market_assumptions_ALB.csv). PROST 15 has no comparable path.

Outputs (Albania/Inputs)
  synthetic_affiliates_ALB_100pct_annualized.dta   every person, weight 1
  synthetic_affiliates_ALB_1pct_annualized.dta     1% random sample, weight 100
  Defaults/affiliation/affiliation_ALB.csv         gender, age, affiliation_rate
  labor_market_assumptions_ALB.csv                 year, emp_rate, turnover_target
Checks: Albania/Outputs/ALB_baseyear_affiliates_checks.csv
Seed: 2022.
"""
import csv
import os

import numpy as np
import pandas as pd
from scipy.stats import binom

ROOT = r"C:\Users\Duncan\OneDrive\World Bank\Albania"
IN_DIR = os.path.join(ROOT, "Inputs")
OUT_DIR = os.path.join(ROOT, "Outputs")
SEED = 2022
BASE_YEAR = 2022

YEARLY_NONRURAL = 686_756        # SII: employees and urban self-employed contributing in 2022 (AD1)
YEARLY_RURAL = 62_070            # SII: rural self-employed contributing in 2022 (AD2)
MIN_DONOR_AGE, MAX_DONOR_AGE = 28, 75
P_FROM_YEAR = 2012               # years used for the share contributing (AI5)
G3_MIN_AGE, G3_REF_AGES = 25, range(45, 50)
NORMAL_AGE = {1: 65, 2: 61}      # last whole age before the normal age of 2022 is 64 (men), 60 (women)
AWARD_YEARS = range(2019, 2022)
MOTHER_YEARS = range(2016, 2023)
MOTHER_REF_YOB = 1964            # mean year of birth of the mothers' awards 2016-2022 (aged 55 then)
MOTHER_TREND_YOB = (1940, 1960)  # cohorts whose mothers' pensions are complete in the pensioner file
MOTHER_BINOM_N = range(6, 41)    # grid for the binomial parameter n of the number of children
CTFR_FILE = os.path.join(IN_DIR, "Defaults", "fertility", "cohort_fertility_ALB.csv")   # step 00010
MOTHER_RUN_CORRECTION = 0.0115 / 0.017   # run alb2: 1.7% of the women's awards against 1.15% in the data (AN22)
AFFILIATION_MAX_AGE = 40        # no new affiliates counted above this age (the rise above it is noise)
SAMPLE_SHARE = 0.01

checks = []


def check(item, value, note=""):
    checks.append([item, value, note])


rng = np.random.default_rng(SEED)


# ------------------------------------------------------------------ donors
def donor_table():
    h = pd.read_stata(os.path.join(IN_DIR, "ALB_contribution_histories.dta"), convert_categoricals=False,
                      columns=["pension_id_number", "year", "age", "gender", "months", "months_pre1994", "yob",
                               "los_start", "status"])
    h = h.sort_values(["pension_id_number", "year"]).reset_index(drop=True)
    los_end = h.los_start + h.months
    # Age at the start of affiliation: careers before 1995 from the months before 1994 (assumed without
    # interruption); otherwise the first year with a contribution
    first = h[h.months > 0].groupby("pension_id_number").year.min()
    first_year = h.pension_id_number.map(first)
    entry = np.where(h.months_pre1994 > 0, np.maximum(h.yob + 16, 1995 - h.months_pre1994 / 12), first_year)
    h["entry_age"] = np.clip(np.floor(entry - h.yob), 16, h.age)
    h["entry_age"] = h.entry_age.fillna(h.age)          # no contribution yet: affiliation starts now
    h["pre"] = h.months_pre1994
    # Density of contribution from 1995 to the end of the year
    h["dpost"] = ((los_end - h.months_pre1994) / (12 * (h.year - 1994))).clip(0, 1)
    # Current run of years with the same status, in months (worked months if contributing, 12 a year if not)
    run = (h.status != h.groupby("pension_id_number").status.shift()).cumsum()
    h["spell"] = np.where(h.status == 1, h.groupby(run).months.cumsum(), 12 * (h.groupby(run).cumcount() + 1))
    return h[["pension_id_number", "year", "age", "gender", "months", "status", "entry_age", "pre", "dpost", "spell"]]


DONOR_COLS = ["months", "entry_age", "pre", "dpost", "spell"]


def draw_donors(people, donors, pool, weight):
    """For every person (gender, age), one donor row from `pool` rows of the same gender and donor age,
    drawn with probability proportional to `weight`; then the person's own career from the donor's:
      - affiliation starts at the donor's age of entry (career = 2022 - year of entry, before 2022);
      - service before 1995 = the donor's, but only for the years the person was affiliated before 1995;
      - service 1995-2021 = the donor's density since 1995 x the person's years affiliated in 1995-2021;
      - plus the months of 2022 (the donor's months in the year drawn)."""
    d = donors[pool].copy()
    d["w"] = weight(d)
    d = d[d.w > 0]
    out = pd.DataFrame(index=people.index, columns=DONOR_COLS, dtype=float)
    dage = people.age.clip(MIN_DONOR_AGE, MAX_DONOR_AGE)
    for (g, a), idx in people.groupby([people.gender, dage]).groups.items():
        cell = d[(d.gender == g) & (d.age == a)]
        a2 = a
        while cell.empty and a2 > MIN_DONOR_AGE:      # old ages with no donor: the nearest younger age
            a2 -= 1
            cell = d[(d.gender == g) & (d.age == a2)]
        if cell.empty:
            raise ValueError(f"no donor for gender {g}, age {a}")
        if a2 != a:
            check(f"Donor age {a} replaced by {a2} (gender {g}, no donor at that age)", len(idx), "persons")
        pick = rng.choice(len(cell), size=len(idx), p=(cell.w / cell.w.sum()).to_numpy())
        out.loc[idx] = cell[DONOR_COLS].to_numpy()[pick]
    age = people.age.astype(float)
    yob = BASE_YEAR - age
    entry_age = np.minimum(out.entry_age, age)
    career = np.maximum(BASE_YEAR - (yob + entry_age), 0)                  # whole years affiliated before 2022
    pre_years = np.clip(1995 - (yob + entry_age), 0, career)
    pre = np.minimum(out.pre, 12 * pre_years)
    post = np.round(out.dpost * 12 * (career - pre_years))
    res = pd.DataFrame(index=people.index)
    res["months"] = out.months
    res["los_end"] = pre + post + out.months
    res["loa_end"] = np.maximum(12 * career + 12, res.los_end)
    res["spell"] = np.minimum(out.spell, res.loa_end)
    return res


def same_cell_wage(people, source, keys):
    """A wage drawn from a source person of the same cell (keys); 5-year age groups."""
    src = source.assign(agrp=(source.age // 5) * 5)
    ppl = people.assign(agrp=(people.age.clip(source.age.min(), source.age.max()) // 5) * 5)
    out = pd.Series(np.nan, index=people.index)
    cat = pd.Series(np.nan, index=people.index)
    for key, idx in ppl.groupby(keys).groups.items():
        key = key if isinstance(key, tuple) else (key,)
        mask = np.ones(len(src), bool)
        for k, v in zip(keys, key):
            mask &= (src[k] == v).to_numpy()
        cell = src[mask]
        if cell.empty:
            cell = src[src.gender == ppl.loc[idx[0], "gender"]]
        pick = rng.integers(0, len(cell), size=len(idx))
        out.loc[idx] = cell.wage.to_numpy()[pick]
        cat.loc[idx] = cell.category.to_numpy()[pick]
    return out, cat


def main():
    donors = donor_table()
    check("Donor rows (pensioner histories)", len(donors), "ages 28-75, years 1995-2021")

    c = pd.read_stata(os.path.join(IN_DIR, "ALB_2022_Contributors_clean.dta"), convert_categoricals=False,
                      columns=["id", "yob", "birthdate", "age", "gender", "category", "wage", "contributed_month", "wage_zero"])
    c["rural"] = c.category.isin([3, 4])
    g0 = c[c.contributed_month == 1].copy()
    g1 = c[c.contributed_month == 0].copy()
    g0["base_group"], g1["base_group"] = 0, 1
    check("G0 June contributors", len(g0), "")
    check("G0 rural", int(g0.rural.sum()), "")
    check("G1 declared with no wage (observed I1)", len(g1), "")

    # G2: contributed in 2022, not in June
    n_rural = YEARLY_RURAL - int(g0.rural.sum())
    n_urban = YEARLY_NONRURAL - int((~g0.rural).sum()) - int((~g1.rural).sum())
    check("G2 to add: non-rural", n_urban, f"{YEARLY_NONRURAL} - June - G1")
    check("G2 to add: rural", n_rural, f"{YEARLY_RURAL} - June")
    parts = []
    for rural, n in ((False, n_urban), (True, n_rural)):
        src = g0[g0.rural == rural]
        parts.append(src.iloc[rng.integers(0, len(src), size=n)].copy())
    g2 = pd.concat(parts, ignore_index=True)
    g2["base_group"] = 2

    # Wages of G1 (no June wage): a June contributor of the same sex, age group and category
    g1["wage"], _ = same_cell_wage(g1, g0, ["gender", "agrp", "category"])

    # Donor records
    for df, pool, w in ((g0, donors.status == 1, lambda d: d.months),
                        (g1, (donors.status == 1) & (donors.months < 12), lambda d: 12 - d.months),
                        (g2, (donors.status == 1) & (donors.months < 12), lambda d: 12 - d.months)):
        rec = draw_donors(df, donors, pool, w)
        df["dens"], df["los"], df["loa"], df["spell_length"] = rec.months, rec.los_end, rec.loa_end, rec.spell

    # G3: inactive in 2022, will retire
    pensions = pd.read_stata(os.path.join(IN_DIR, "ALB_2022_Pensioners.dta"), convert_categoricals=False,
                             columns=["pension_type", "pension_subtype", "gender", "startyear", "los", "yob"])
    oa = pensions[pensions.pension_type == 1]
    R = oa[oa.startyear.isin(AWARD_YEARS)].groupby("gender").size() / len(AWARD_YEARS)
    recent = donors[donors.year >= P_FROM_YEAR]
    p_recent = recent.groupby(["gender", "age"]).status.mean()
    p_all = donors.groupby(["gender", "age"]).status.mean()
    C = g0.groupby(["gender", "age"]).size()
    rows = []
    for g in (1, 2):
        check(f"R: old-age awards a year 2019-2021, gender {g}", round(float(R[g])), "")
        n3 = {}
        for a in range(45, NORMAL_AGE[g]):
            n3[a] = R[g] * (1 - p_recent[(g, a)])
        k = sum(n3[a] for a in G3_REF_AGES) / sum(C.get((g, a), 0) for a in G3_REF_AGES)
        odds = lambda a: (1 - p_all[(g, max(a, MIN_DONOR_AGE))]) / p_all[(g, max(a, MIN_DONOR_AGE))]
        odds_ref = np.mean([odds(a) for a in G3_REF_AGES])
        for a in range(G3_MIN_AGE, 45):
            n3[a] = C.get((g, a), 0) * k * odds(a) / odds_ref
        check(f"G3 ratio to June contributors at 45-49, gender {g}", round(k, 3), "held below 45, scaled by the odds of not contributing")
        for a, n in n3.items():
            rows.append((g, a, int(round(n))))
    n3 = pd.DataFrame(rows, columns=["gender", "age", "n"])
    g3 = n3.loc[n3.index.repeat(n3.n)].drop(columns="n").reset_index(drop=True)
    g3["yob"] = BASE_YEAR - g3.age
    g3["birthdate"] = pd.NaT
    g3["base_group"] = 3
    g3["wage"] = np.nan
    ref, cat = same_cell_wage(g3, g0, ["gender", "agrp"])
    g3["reference_wage"], g3["category"] = ref, cat
    rec = draw_donors(g3, donors, donors.status == 0, lambda d: np.ones(len(d)))
    g3["dens"], g3["los"], g3["loa"], g3["spell_length"] = 0, rec.los_end, rec.loa_end, rec.spell
    for g in (1, 2):
        sub = n3[n3.gender == g]
        check(f"G3 inactive with pension prospects, gender {g}", int(sub.n.sum()),
              f"ages {sub.age.min()}-{sub.age.max()}; at 45-64: {int(sub[sub.age >= 45].n.sum())}")

    a = pd.concat([g0, g1, g2, g3], ignore_index=True)
    a["reference_wage"] = a.reference_wage.fillna(a.wage)
    a.loc[a.dens == 0, "wage"] = np.nan
    a["id"] = np.arange(1, len(a) + 1)
    a["year"] = BASE_YEAR
    a["pension_class"] = 1
    a["status"] = 1
    a["iacc"] = 0.0
    a["weight"] = 1
    # Date of birth within the year: share of 2022 after the birthday
    bd = pd.to_datetime(a.birthdate)
    doy = bd.dt.dayofyear.where(~bd.isna())
    a["age_frac"] = ((365 - doy) / 365).clip(0, 0.9999).astype("float32")
    # Wage deciles: cut points of the reference wage of the people who contributed in 2022
    cuts = np.quantile(a.loc[a.dens > 0, "reference_wage"], np.linspace(0.1, 0.9, 9))
    a["wage_decile_ref"] = (np.searchsorted(cuts, a.reference_wage.to_numpy(), side="right") + 1).astype("int8")
    a["wage_decile"] = a.wage_decile_ref.where(a.dens > 0)

    # Mothers of six or more children, all older than 8 (group 1; AN22, user 18 Nov 2026)
    w_awards = oa[(oa.gender == 2) & oa.startyear.isin(MOTHER_YEARS)]
    share_awards = float((w_awards.pension_subtype == 3).mean())
    at55 = a[(a.gender == 2) & (a.age == 55)]
    p30 = float((at55.los >= 360).mean())
    s0 = min(share_awards / p30, 1.0) * MOTHER_RUN_CORRECTION
    # Decline by year of birth, following the cohort's completed fertility: share of mothers' pensions among
    # women's old-age pensions in payment, by year of birth 1940-1960 (all awarded under the route; later
    # cohorts are incomplete), fitted as k x P(children >= 6), children ~ binomial(n, CTFR / n)
    wp = pensions[(pensions.pension_type == 1) & (pensions.gender == 2)]
    coh = wp[wp.yob.between(*MOTHER_TREND_YOB)].groupby("yob").pension_subtype.apply(lambda x: (x == 3).mean())
    ctfr = pd.read_csv(CTFR_FILE).set_index("yob").ctfr
    obs, m = np.log(coh.to_numpy(float)), ctfr.reindex(coh.index).to_numpy(float)
    fits = []
    for n in MOTHER_BINOM_N:
        lp = np.log(binom.sf(5, n, m / n))
        fits.append((float(np.sum((obs - lp - np.mean(obs - lp)) ** 2)), n))
    sse, n_best = min(fits)
    yob_c = a.yob.clip(upper=ctfr.index.max()).to_numpy()
    ratio = binom.sf(5, n_best, ctfr.reindex(yob_c).to_numpy(float) / n_best) / binom.sf(5, n_best, ctfr[MOTHER_REF_YOB] / n_best)
    s_yob = s0 * np.where(a.yob.to_numpy() > MOTHER_REF_YOB, ratio, 1.0)
    a["elig_group"] = 0
    women = (a.gender == 2).to_numpy()
    a.loc[women, "elig_group"] = (rng.random(int(women.sum())) < s_yob[women]).astype(int)
    check("Mothers: share of old-age awards to women 2016-2022", round(share_awards, 4), "")
    check("Mothers: share of women aged 55 in this file with 30 years of service", round(p30, 3), "")
    check("Mothers: share of women given group 1, born 1964 or before", round(s0, 4),
          f"= share / p30 x {MOTHER_RUN_CORRECTION:.3f} (first run gave 1.7% of awards for a target of 1.15%)")
    check("Mothers: binomial n of the number of children (fitted)", n_best,
          f"cohorts {MOTHER_TREND_YOB[0]}-{MOTHER_TREND_YOB[1]}: share {coh.iloc[0]:.3f} to {coh.iloc[-1]:.3f}; "
          f"sum of squares (logs) {sse:.3f}")
    for y in (1964, 1970, 1975, 1980, 1990, 2000, 2010):
        r = binom.sf(5, n_best, ctfr[y] / n_best) / binom.sf(5, n_best, ctfr[MOTHER_REF_YOB] / n_best)
        check(f"Mothers: share of women born {y} given group 1", round(float(s0 * (r if y > MOTHER_REF_YOB else 1)), 5),
              f"cohort fertility {ctfr[y]:.2f} (UN WPP 2024)")

    keep = ["age", "gender", "id", "pension_class", "yob", "year", "wage_decile_ref", "los", "loa", "iacc", "status",
            "spell_length", "dens", "weight", "wage", "reference_wage", "wage_decile", "age_frac", "elig_group",
            "category", "base_group"]
    a = a[keep]
    ints = {"age": "int16", "gender": "int8", "id": "int32", "pension_class": "int8", "yob": "int16", "year": "int16",
            "los": "int16", "loa": "int16", "status": "int8", "spell_length": "int16", "dens": "int8", "weight": "int16",
            "elig_group": "int8", "category": "int8", "base_group": "int8"}
    for k, t in ints.items():
        if a[k].isna().any():
            raise ValueError(f"{k}: {int(a[k].isna().sum())} missing values")
        a[k] = a[k].round().astype(t)
    labels = {"los": "Length of service (months), from a donor history", "loa": "Length of affiliation (months), from a donor history",
              "dens": "Months contributed in 2022, from a donor history", "spell_length": "Months in the current run (donor)",
              "wage": "Contributory monthly wage, June 2022 (ALL); missing if no month in 2022",
              "reference_wage": "Career-average wage: the June wage, or a drawn wage (ALL)",
              "age_frac": "Share of 2022 after the birthday", "elig_group": "1 = mother with six or more children (route of Art. 93)",
              "category": "1 employee, 2 urban self-employed, 3 rural highland, 4 rural lowland",
              "base_group": "0 June contrib., 1 no June wage, 2 contrib. 2022 not June, 3 inactive, will retire"}
    labels = {k: v[:80] for k, v in labels.items()}
    a.to_stata(os.path.join(IN_DIR, "synthetic_affiliates_ALB_100pct_annualized.dta"), write_index=False,
               variable_labels=labels, version=118)
    s1 = a.sample(frac=SAMPLE_SHARE, random_state=SEED).sort_values("id").copy()
    s1["weight"] = int(round(1 / SAMPLE_SHARE))
    s1.to_stata(os.path.join(IN_DIR, "synthetic_affiliates_ALB_1pct_annualized.dta"), write_index=False,
                variable_labels=labels, version=118)

    # Checks of the file
    check("Persons in the file", len(a), "")
    for gname, sub in a.groupby("base_group"):
        check(f"Group {gname}: persons / mean months 2022 / mean service (years) / mean age", len(sub),
              f"{sub.dens.mean():.2f} / {sub.los.mean() / 12:.1f} / {sub.age.mean():.1f}")
    check("Persons who contributed in 2022", int((a.dens > 0).sum()), f"target {YEARLY_NONRURAL + YEARLY_RURAL}")
    check("Mean months contributed in 2022, contributors", round(float(a.loc[a.dens > 0, "dens"].mean()), 2), "")
    check("Persons with 15 or more years of service", int((a.los >= 180).sum()), "")
    for g in (1, 2):
        near = a[(a.gender == g) & a.age.between(55, 64)]
        check(f"Mean service at 55-64, gender {g} (years)", round(float(near.los.mean() / 12), 1), "new old-age pensions 2022: 27 years")
    check("1% sample rows", len(s1), "weight 100")

    # ---------------- affiliation rates (C5): rise of the share affiliated from one age to the next
    pop = pd.read_csv(os.path.join(IN_DIR, "Defaults", "population", "population_ALB.csv"))
    pop = pop[["age", "sex", f"y{BASE_YEAR}"]].rename(columns={f"y{BASE_YEAR}": "pop"})
    pop["gender"] = pop.sex.map({"male": 1, "female": 2})
    pop["pop"] = pop["pop"] * 1000
    aff = a.groupby(["gender", "age"]).size().rename("aff").reset_index()
    r = pop.merge(aff, on=["gender", "age"], how="left").fillna({"aff": 0}).sort_values(["gender", "age"])
    r["cover"] = r.aff / r["pop"]
    r["affiliation_rate"] = (r.cover - r.groupby("gender").cover.shift()).clip(lower=0).fillna(r.cover)
    r.loc[(r.age < 15) | (r.age > AFFILIATION_MAX_AGE), "affiliation_rate"] = 0
    r = r[(r.age >= 15) & (r.age <= 64)]
    os.makedirs(os.path.join(IN_DIR, "Defaults", "affiliation"), exist_ok=True)
    r[["gender", "age", "affiliation_rate"]].to_csv(os.path.join(IN_DIR, "Defaults", "affiliation", "affiliation_ALB.csv"), index=False)
    check("New affiliates a year at the 2022 population", round(float((r.affiliation_rate * r["pop"]).sum())), "")
    for g in (1, 2):
        rr = r[r.gender == g].set_index("age")
        check(f"Share affiliated, gender {g}: ages 20 / 25 / 30 / 40 / 50", " / ".join(f"{rr.cover[x]:.3f}" for x in (20, 25, 30, 40, 50)), "")
        check(f"Affiliation rate, gender {g}: ages 18 / 22 / 26 / 30 / 35", " / ".join(f"{rr.affiliation_rate[x]:.4f}" for x in (18, 22, 26, 30, 35)), "")

    # ---------------- labour-market target: share of affiliates' months contributed, held at its 2022 value
    emp = float(a.dens.sum() / 12 / len(a))
    pd.DataFrame({"year": [BASE_YEAR + 1], "emp_rate": [round(emp, 6)], "turnover_target": [0]}).to_csv(
        os.path.join(IN_DIR, "labor_market_assumptions_ALB.csv"), index=False)
    check("Employment-rate target (months contributed / 12 / affiliates), held", round(emp, 4), "labor_market_assumptions_ALB.csv")

    os.makedirs(OUT_DIR, exist_ok=True)
    with open(os.path.join(OUT_DIR, "ALB_baseyear_affiliates_checks.csv"), "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["item", "value", "note"])
        w.writerows(checks)
    for x in checks:
        print(f"{x[0][:95]:<95} {x[1]!s:>12}  {x[2]}")


if __name__ == "__main__":
    main()
