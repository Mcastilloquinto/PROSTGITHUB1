# Disability pensions in PROSTv2: a generic proposal (AN20)

Written 18 Nov 2026 at the user's request ("propose a generic way to incorporate disability
pensions into all three countries"). Revised 19 Nov 2026 with the user's answers (section 5).
Nothing in the engine is changed by this note. Rule values below that are not yet in the folders
are marked "to confirm".

## 1. Where things stand

| | Disability pensions in the base-year file | New awards in the model | Rules known |
|---|---|---|---|
| Mexico | 301 rows of the 0.1% file (Ley 73 invalidity pensions in payment) | none | Ley 73 invalidity: 150 weeks, the old-age formula (art. 167 of the 1973 law, as for old age at 65 with no reduction). Ley 97 invalidity (Invalidity and Life Insurance): 35% of the average wage of the last 500 weeks, at least the guaranteed minimum, 250 weeks (150 with 75% loss); IMSS pays the insurer the capital sum net of the account. Incidence by age in the IMSS valuation (`va-siv-2022.pdf`) |
| Albania | 646 rows of the 1% file (64,584 pensions: full, partial, with care) | none (A6, decision of 18 Nov 2026) | Law 7703: to confirm (question 1). Awards by year and type in the disability file (about 2,300 a year) |
| Mozambique | **none**: the model covers the public-sector scheme (INPS, not INSS). The raw file `Dados Pensionistas (Set 2024)` has three pension types only: APOSENTAÇÃO 43,180, SOBREVIVÊNCIA 31,627, SANGUE 263 | none | **Left out for now** (user, 19 Nov 2026): no disability pensions can be identified in the base data. Retirements for incapacity, if any, are inside APOSENTAÇÃO and cannot be separated |

The engine already reserves status 3 (disabled) in every report (C13), pension type 2 in the
pensioner file, and survivors of a pensioner whatever the type. Pensions in payment are paid,
indexed and ended by death like any other.

## 2. Proposal: one `disability` block per scheme

The same pattern as survivors: a block of the DB scheme and of the DC scheme, the rules follow the
scheme of the insured person, the behaviour (incidence) goes in the scenario.

**Rules (`rules/<country>/rules.yaml`, scheme block `disability`)**

```yaml
disability:
  enabled: true
  condition:                          # who is covered when disability occurs
    min_service: {weeks: 150}         # or {by_age: [{age_from: 20, value: ...}]} for an age-related period (Albania?)
    insured_within: ...               # same keys as survivors.active_member_condition (conservation of rights,
    restored_after_return: ...        #   restoration on return), so the coverage test is written once
  degrees:                            # levels of disability, each with its share of the base
    - {id: full, share: 1.0}
    - {id: partial, share: 0.5}       # Albania: to confirm
  base:                               # what the share applies to
    method: accrued_pension           # accrued_pension | projected_pension | share_of_reference_wage
    # projected_pension: service counted to the normal age (common in Europe; to confirm for Albania)
    # share_of_reference_wage: {rate: 0.35, reference_wage: last_500_weeks}  (Mexico Ley 97)
    age_reduction: none               # the early reduction is never applied to a disability pension
  minimum_pension: same_as_old_age    # or none
  financing: pay_as_you_go            # or capital_sum_net_of_account (Mexico Ley 97, as for the survivors of stage 2)
  source: ...
```

A disability pension stays a disability pension for life (user, 19 Nov 2026): there is no switch
to an old-age pension at the normal age and no recovery. For Mexico Ley 97, where the law hands the
person to the old-age branch at 65, the pension is still reported as disability; only the payer
of the capital sum changes (stage D3).

**Scenario (`survivor_behaviour`'s neighbour, `disability_behaviour`)**

```yaml
disability_behaviour:
  incidence_file: Defaults/disability/disability_incidence_<C>.csv  # year (optional), gender, age, rate, share_by_degree
  mortality_multiplier: 1.5                   # either one number for all ages ...
  # mortality_multiplier: {file: Defaults/disability/disabled_mortality_<C>.csv}   # ... or a table: gender, age, multiplier
  inactive_exposed: true                      # covered non-contributors can become disabled (conservation of rights)
  source: ...
```

**Engine (one new program, two hooks)**

1. Affiliate loop, after mortality and before retirement: an affiliate below the normal age who is
   covered draws disability with the incidence rate for their age and sex. A person who becomes
   disabled leaves the affiliates the same way a retiree does (status 3, pension type 2) and gets
   the pension of the block (base x share of the degree, then the minimum). This reuses the
   hand-over to the pensioner file of the retirement step.
2. Pensioner loop: the mortality of pension type 2 times the multiplier (one number, or the value
   for the person's sex and age from the table). No change of type at the normal age. Survivors of
   disability pensioners use the pensioner-death settings, as for old age.
3. Reporting: the columns of status 3 and pension type 2 are filled; spending on disability is a
   separate line of the financing report (today it is in `spend_other`). With capital-sum financing,
   the capital sum is reported in the year of award, as decided for the survivors of Ley 97.

With `enabled: false` (the default) no draw is made and no random number is used, so the goldens
stay identical; that is the first test.

## 3. Pre-processing: incidence from each country's data

One method for Mexico and Albania, a new step in `Generic\` (copied, not changed in place):
  incidence(g, a) = new disability pensions of the year(s), by sex and age at award
                    / covered affiliates of that sex and age (base-year file, weighted)
smoothed over age (log-linear or a five-year moving average) and checked against the awards of the
first projection years. The degree shares come from the same awards.

| Country | New awards | Exposed | Remarks |
|---|---|---|---|
| Mexico | IMSS valuation 2022, new invalidity pensions by age and sex (Invalidity and Life Insurance); for Ley 73 the raw pensioner file (`BM_IMSS_PENS73_2020_V2.txt`, types 2 and 3, 230,584 and 238,906 pensions with exact dates of birth and award; which code is invalidity and which work risk is to confirm) | base-year affiliates covered under the condition | the valuation also gives the disabled mortality it uses, by age (a table) |
| Albania | disability file, awards 2016-2022 by start year, age and type (full / partial / with care) | base-year affiliates (00004) | about 2,300 a year; PROST 15 has about 100,000 in payment in the long run, a benchmark |
| Mozambique | not built (left out for now) | | |

## 4. Stages

| Stage | Content | Goldens |
|---|---|---|
| D0 | Schema, library entry, compiler, empty engine program; block off everywhere | identical |
| D1 | Incidence, award with an accrued or projected base, disabled mortality (number or table), reporting. Albania first, once question 1 is answered | identical (blocks off in the golden specs) |
| D2 | Mexico Ley 73 invalidity (the old-age formula, 150 weeks, conservation of rights from the survivor block) | Mexico golden changes once the block is switched on (approval) |
| D3 | Mexico Ley 97 invalidity with the capital sum net of the account, sharing the reference wage of 500 weeks and the capital-sum code of survivors stage 2 | as D2 |

## 5. Questions and answers

| # | Question | Answer |
|---|---|---|
| 1 (answered 19 Nov 2026; see section 6) | **Albania, Law 7703: three facts about disability pensions are missing.** (a) How many years of insurance does a person need to receive a disability pension, and does that number depend on age (for example, fewer years for someone disabled at 25 than at 50)? (b) How is the amount calculated: on the years the person actually contributed, or are the missing years up to retirement age added as if they had kept working? (c) What share of the full pension is paid for partial disability, and how much extra is paid when the person needs someone to care for them? | **Open** |
| 2 | Mozambique: rules and data for disability | Leave it switched off for now (user, 19 Nov 2026). The INPS file has no disability pensions |
| 3 | Should a disability pension switch to an old-age pension at the normal age? | No: once a person has a disability pension, they keep it for life (user, 19 Nov 2026). No recovery either |
| 4 | Disabled mortality: one multiplier, or a table by age? | Both: the scenario takes either one number or a table by sex and age (user, 19 Nov 2026) |

## 6. Built: stages D0 and D1 (19 Nov 2026; the user agreed the proposal and gave the Albanian rules)

**Albanian rules** (Law 7703, Chapter III, Arts. 35-39/1 as amended by Laws 104/2014 and 111/2016; given by
the user; `rules/ALB/rules.yaml`, source `user_2026_11_19`):

| Rule | Spec | Engine |
|---|---|---|
| Insurance period: 3/4 of the years from 20 to the age at onset; under 20, 12 months | `condition.min_service.share_of_years_since_age`, `below_age` | yes |
| 12 months of contributions in the last 5 years, waived with the full Art. 92 period | `recent_contributions`, `recent_waived_with_service` | approximated: contributed this year, or no more than 48 months without contributing, or the Art. 92 period |
| Full: the old-age formula (Art. 32) on the service to date, no age reduction; at least 75% of the net minimum wage | `degrees.full`, `base: accrued_pension`, `minimum` | yes; the floor uses the contribution floor = the GROSS minimum wage (AN23) |
| Partial: 50% of the full pension, only with the period | `degrees.partial` | yes |
| Reduced (Art. 37/1): full disability without the period, at least 12 months: full x service / period needed | `when_condition_not_met: pro_rata_service` | yes |
| Care (Art. 38): + 15% of the net wage of the last year | `care_supplement` | yes, on the gross wage (AN23) |
| Children (Art. 39): 5% of the basic pension per child, at most 20% | `child_supplement` | written, not simulated (no children of the disabled in the model) |
| Option for the old-age pension at the normal age if higher (Art. 35(3)) | `at_normal_age: keep` | not modelled (user decision: a disability pension is kept for life) |

**Engine.**
- `engine/blocks/disability.do`: the draw comes after the retirement step. Covered affiliates of the DB
  scheme below the normal age become disabled with the incidence rate of their sex and age. The degree
  (partial, with care, full) is drawn from the shares of the incidence file. Status 3, pension type 2.
- Disabled mortality: the scenario multiplier, one number or a table by sex and age.
- Deaths of disability pensioners leave survivors as for old age.
- With the block off nothing is drawn: both goldens identical.
- Schema, compiler (`db_disability.csv`, `dis_*` settings; a DC block switched on stops the compile), and 12
  hand-calculated unit checks (`tests/unit/test_disability.do`).

**Albanian incidence** (`Albania\Code\00011`): awards 2016-2022 / covered affiliates of 2022, by sex and
five-year age group. Rates run from 0.01% under 25 to 0.8% a year at 60-64 (men). Shares: partial 1.2% / 0.8%,
with care 1.0% / 0.4% (men / women). Applied to the 2022 covered affiliates they give 2,114 awards a year,
against 2,128 in the data.

**First run (alb5, 1%).**
- 2,900-3,900 new disability pensions a year in 2023-2025, 2,100 in 2030.
- The engine counts more covered affiliates than the base-year file (939,000 against 788,000 in 2023): the
  open labour market brings people back to contributing at once (as AN19 and H1). The awards of the first
  years are therefore high.
- Half or more of the new pensions are reduced (period not met). **This matches the data:** 59% of the
  disability pensions awarded in 2016-2022 have recorded service below 3/4 of the years since 20. The SII
  file labels them "FULL DISABILITY" (only those with care are labelled "reduced"), and their median pension
  is 32% lower (14,465 against 21,312 ALL), as the pro-rata reduction implies.

Next: D2 and D3 (Mexico) when you ask for them; Mozambique stays off.
