# Methodology

What the model computes, in the order it computes it. Each section names the program that does
it (`engine/<folder>/<file>.do`, program `prost_<file>`) and the block of the rule spec it reads
(`docs/block_library.md`). Formulas are the ones in the code on 17 Nov 2026. Where the code has a
known weakness the section says so and points to `docs/open_questions.md`.

Units: money is local currency a month unless stated; rates are fractions in the YAML and
percent in the compiled tables; service (`los`) and affiliation (`loa`) are in months.

## 1. Overview

The model is a dynamic microsimulation with a yearly step.

1. **Affiliate loop.** A sample of the affiliates of the base year is carried forward one year at
   a time. Each year new affiliates enter, everybody ages, some die, work histories and wages
   move, pension rights are recalculated, and some retire. The retirees of the year, with their
   pension, are set aside.
2. **Pensioner loop.** The pensions in payment in the base year, plus the retirees and survivor
   pensions created by the affiliate loop, are carried forward: death, survivor pensions,
   indexation.
3. **Reports.** Yearly tables of affiliates and pensions, the pension records, the final-year
   affiliates, and a financing report.

Each row is a person (or a pension) with a `weight`: the number of people it stands for. All
reported totals are weighted.

The run is deterministic: one seed (`run.seed`), and every random draw happens in a fixed order.

## 2. Inputs (`engine/load/`)

| Input | Program | Use |
|---|---|---|
| Base-year affiliates | `presample_check`, `baseyear_affiliates` | One row a person: age, sex, wage, service, affiliation, wage decile, scheme, account balance. If the file has weights above 1 it is taken as already sampled and the sampling rate is 100 / mean weight. |
| Base-year pensions | `pensioners`, `baseyear_pensioners` | One row a pension in payment. |
| Population by age, sex and year | `population` | New affiliates; working-age population for the workforce rules. Extended after its last year with the last growth rates. |
| Affiliation rates by age and sex | `new_affiliate_pool` | New affiliates of each year = rate × population, sampled systematically with a random start; each draws a wage decile uniformly. |
| Mortality and life expectancy by age, sex, year | `mortality_life_expectancy` | Death; annuity factors. The last year is carried forward. |
| Macro assumptions | `wage_growth`, `indexation_series` | One file (`macro.macro_file`): inflation, real wage growth, real GDP growth, GDP, anchor. Nominal wage growth = (1 + cpi)(1 + real wage growth) − 1 is computed. GDP levels are checked against the growth rates and missing years are filled; the run saves what it used. |
| Labour market | `labour_market`, `models_and_tables` | Open mode: yearly employment-rate and turnover targets and two estimated hazard models (job exit, job entry). Closed workforce: the workforce path. |
| Life-cycle wage model, entrant wages | `lifecycle_model`, `baseyear_affiliates` | Wage growth by age relative to the average; starting wages. |
| Retirement model or rate table | `models_and_tables` | Retirement behaviour (section 8). |
| Compiled rules | `rules_db`, `rules_dc`, `load_scenario` | Every rule and setting, from the YAML. |

## 3. New affiliates (`sim/new_affiliates`; scenario `labour_market`)

- **Open mode:** all the people of the year's pool enter.
- **Closed workforce:** hires = target workforce − workforce at the start of the year, drawn at
  random from the year's pool (which gives their age, sex and wage-decile profile). The target is
  given by the first rule present for the year in the workforce file:
  1. `target_headcount`;
  2. `wap_share` × working-age population;
  3. current workforce + `replacement_ratio` × last year's exits (retirements and deaths);
  4. last target × (1 + `pop_growth_mult` × growth of the total population);
  5. last target × (1 + `workforce_growth`).
- A new affiliate joins the DC scheme if the year is at or after the DC scheme's first
  contribution year, otherwise the DB scheme.

## 4. Ageing and death (`sim/roll_forward`, `age_and_eligibility_gaps`, `mortality`)

Age increases by one. A person dies in the year if a uniform draw is below the mortality rate of
their age, sex and year.

## 5. Work and wages (`sim/labour_market_and_wages`)

**Months worked in the year (`dens`, 0–12).**
- Closed workforce: everybody works 12 months.
- Open mode: each person has a monthly exit hazard and entry hazard from the two models
  (complementary log-log; covariates include the length of the current spell). One multiplier is
  applied to both hazards (entry × m, exit ÷ m) so that the expected employment rate at year end
  equals the target; it is found by a root search on the closed-form 12-month solution of the
  two-state chain. Employment is then simulated month by month. A new affiliate who draws zero
  months is redrawn (`max_retries` times, then given `new_aff_min_months`). Hazards are kept
  inside [`prob_floor`, `prob_ceiling`].

Service, affiliation, contribution density (`los / loa`) and spell length are updated.

**Wages.** A person who keeps working keeps their wage position; a person who starts or resumes
draws a wage from the distribution of their wage decile, sex and age group. Wages then grow with
the life-cycle profile of the person's age relative to the average, and are rescaled so that the
average wage grows at the nominal wage growth of the year.

## 6. Funded DC scheme (`blocks/funded_dc`; spec `contributions`, `funded_dc`, `minimum_pension`)

- **Contributions.** Employee, employer and government contributions by wage band (tiers); a
  flat government subsidy per month worked can depend on the band. Band limits after the last
  dated table move by `tiers_after_last_step`.
- **Account.** `balance(t) = (balance(t−1) + contributions(t)) × (1 + net return)`, with net
  return = gross return − asset fee; if the return is real it is converted with the inflation of
  the year.
- **Annuity.** Annuity factor for remaining life expectancy T, nominal discount rate
  r = (1 + real annuity rate)(1 + inflation) − 1 and pension growth g (the indexation rule if the
  annuity is indexed, else 0): `AF = (1 − ((1 + g)/(1 + r))^T) / max(r − g, annuity_min_spread)`.
  Monthly pension = balance / (12 × AF).
- **Eligibility.** Minimum service, and the normal age or the early age (early retirement can
  require the annuity to reach a multiple of the minimum pension).
- **Minimum pension.** Base amount, with optional supplements by age, service and wage steps:
  `min = base × (1 + share × steps) + amount × steps` applied for each of the three. The top-up
  is the difference to the annuity. **Payout:** annuity, or `lump_sum` (the whole account is
  paid at retirement; no pension).

## 7. Earnings-related DB scheme (`blocks/`)

**Reference wage (`reference_wage`; spec `reference_wage`).** One of: moving average of the
last N covered wages (exponential form), best N of the career, best N of the last M, or the exact
average of the last N annual wages (N can change by year). Past wages are not revalued (the
coefficients exist in the spec; the code notes the limitation).

**Eligibility (`eligibility_db`; spec `eligibility`).** Service ≥ minimum service, and age ≥ the
normal age or ≥ the early age. With `early_with_service`, a pension at any age once service
reaches that number of years. Job categories can carry a higher normal age (section 8).

**Conservation of rights (`insured_condition_db`; spec `eligibility.insured_condition`; off when
absent).** A DB member keeps the right to the pension while insured: contributing in the year, or
stopped no longer ago than a share of the service (at least a number of months), and owing no new
service after a return from a long absence (`restored_after_return`). With
`kept_if_met_while_insured`, the right is kept for good once the age and the service were met while
insured: in the year, at the last contribution, or later while the months since the last contribution
were still within the limit (correction of 7 Dec 2026). Mexico, 1973 law, art. 182-183: a quarter of the time
contributed, at least 12 months; 26 new weeks after 3 years out, 52 after 6.

**Pensioners still in the base-year affiliate file (`setup/pensioners_in_affiliates.do`; scenario
`data.pensioners_in_affiliate_file`; off when absent).** When the affiliate register is not cleaned of
people who already receive a pension, they are counted twice. With the option on, in each age x sex
cell of the base year, the DB members with no contribution who meet the old-age conditions and could
have claimed are removed, up to `share` x the old-age DB pensioners of the cell, those able to claim
for the longest time first. Pensioners who work and contribute are not handled.

**Replacement rate (`accrual`; spec `accrual`, `adjustments`).** For the person's wage band:

```
rate = base_rate + increment_per_year × max(years of service − minimum service, 0)
rate = min(rate, max_rate)
rate = rate × max(1 − years early × reduction_per_year, 0)          # early retirement
rate = rate × (1 + increment × min(years late, max_years))          # late retirement, if linear
```

With a service-period reform (`service_period_reform`), service before the reform year accrues
`increment_per_year` and service from it the new rate.

**Minimum and maximum (`minimum_pension_db`, `maximum_pension_db`).** As for the DC scheme.

**Pension (`benefit_db`).**
`pension = max(min(reference wage × rate, maximum), minimum)` if eligible, else 0.

The same calculation is done for retirement one year later (`expected_benefit_next_year`), for
the retirement decision.

**Growth of thresholds (`threshold_indexation`, program `prost_grow`).** While a dated table has
a row for the year its value is used. After the last row each threshold grows every year by the
rule of its block: `fixed`, `prices`, `wages` or `minimum_pension_index`
(= (a₁·inflation + a₂·real wage growth + a₃·anchor)/100 with the coefficients of
`indexation.minimum_pension_index`).

## 8. Retirement (`sim/retirement`; scenario `retirement`)

A person can retire only if eligible for a pension. Who does is decided by `retirement.behaviour`:

1. **when_eligible:** pension wealth now (pension × annuity factor) is compared with pension
   wealth one year later; a person retires when working one more year is an implicit tax
   (the gain in pension wealth is smaller than the pension forgone).
2. **model:** an estimated yearly probability of retiring (complementary log-log on age, sex and
   indicators of the early and normal ages); a uniform draw decides.
3. **rate_table:** a yearly retirement rate by sex and years from the person's own retirement
   age; a uniform draw decides.

Options: an **anchor** that fixes the number of new retirees as a share of the eligible;
**job categories** (a category's normal age replaces the scheme's when higher; before it a
person in such a category retires only with `early_with_service`); everybody still working at
the mandatory age leaves; optionally people who can no longer reach the minimum service leave.

**Option right (`blocks/option_right`; spec `links`).** A DB member who may choose takes the DC
pension when it is higher.

**Top-up and lump sums (`blocks/top_up_and_lump_sum`).** The top-up to the minimum pension is
recorded (a government subsidy, or paid by the scheme: `top_up_paid_by`). A retiree who is not
eligible for a pension receives the DC balance as a lump sum, or, in the DB scheme when
`lump_sum.enabled`, employee contributions with interest:
`months of service × average covered wage × employee rate × (1 + interest)^years of service`.

## 9. Survivors (`blocks/survivors_of_active_members`, `pens/mortality_and_survivors`, program `prost_survivors`; spec `survivors`)

The survivor rules are those of the scheme the deceased belonged to. Today the engine creates
survivor pensions for the DB scheme (Mozambique; Mexico's 1973 law); the DC scheme is planned.

**Who.** A pensioner who dies; an active member who dies and meets `active_member_condition`: the
scheme's minimum service, none, or an own service requirement, optionally with the conservation of
rights (the person contributed in the year of death, or stopped no longer ago than a share of the
service and at least a number of months).

**Base.** The pension in payment (pensioner), or the pension accrued at death under the scheme's
formula, without the reduction for early retirement (active member).

**Families.** Nobody is drawn at random: each death creates survivor records whose weights are the
probabilities of the family types, set in the scenario:

| Family | Probability per death | Pension of each record |
|---|---|---|
| A spouse alone | claim rate x (1 - share with children - share of children alone) | spouse share |
| A spouse with children | claim rate x share with children | per-child rule: spouse share + child share x children; flat rule: `family_share` split equally |
| Children alone | claim rate x share of children alone | `share_if_no_parent` each |
| Parents alone | `parents_only_rate` | parent share each |

If the shares of a family add to more than `family_cap`, all are reduced in proportion. Pensioner
deaths can use their own rates (`pensioner_deaths`): old pensioners rarely leave children.

**Who they are.** Spouse: the other sex, `spouse_age_gap` years younger than a man (older than a
woman); a spouse below `life_pension_from_age` is paid for `temporary_years`. Children: an age
drawn evenly below `end_age`; paid to `end_age`, a share `student_share` of them to
`student_end_age`. Parents: `parent_age_gap` years older than the deceased, paid for life.

**Start.** The year of death or the year after, separately for pensioners' and active members'
deaths. A death grant of `death_grant.months` pensions can be paid.

Not modelled: remarriage, the final payment to an orphan, the return of a spouse to the full share
when the children's pensions end, survivors of disability pensioners, and survivor cover bought
from a DC account.

## 10. Pensions in payment (`engine/pens/`, `blocks/indexation_in_payment`)

Each year: new pensions are added; pensioners die by the mortality table (not in the first year
of a pension); survivor pensions are created; pensions are indexed by
`(α₁·inflation + α₂·real wage growth + α₃·anchor)/100` from the year after the award (or from
the award year: `first_indexation`); ages advance; children's and temporary pensions end.

## 11. Reports (`engine/report/`)

- Yearly affiliate tables: totals and breakdowns by age, sex, wage decile and months worked.
- Yearly pension tables: totals and breakdowns by sex, age group, scheme, pension type, and by
  wage decile at retirement.
- Pension records (one row a pension, all years) and the affiliates of the final year.
- Financing: contributors, wage bill, contributions (employee; employer at the rate actually
  paid and at the legal rate), spending by type, administration costs (a share of revenue),
  balance, Treasury transfer; as shares of GDP when a GDP series is given.
- Optional: person-year file (`outputs.person_year_file`; very large), histograms, charts.

## 12. Known limits and weaknesses

- Disability is reported but not modelled; survivor pensions exist for the DB scheme only.
- One DB and at most one DC scheme; no points or NDC schemes yet. Since 6 Dec 2026 (Marola): the DC scheme can be a second
  pillar paid together with the DB pension (`links: second_tier`, by wage band or by rate), and a non-contributory pension
  (scheme type `basic`) can be paid to everybody of the age, to people without a pension or to people with a pension below
  an amount. Not yet: survivors of the second pillar, moves between schemes during the career, two benefits for one person,
  gradual means tests, records by person of the non-contributory pension. First runs in Stata on 6 Dec 2026 (unit tests and the scenario `TST_bands`): see CHANGELOG.
- Programmed withdrawal and actuarial adjustments are not available (F1, F2).
- Past wages in the reference wage are not revalued.
- The wage decile at retirement is computed within each year's retirees (weighted).
- Full list: Part 1 of `docs/open_questions.md`; line-level detail of the original
  script: `docs/current_architecture.md`.
