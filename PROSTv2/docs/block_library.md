# Pension building-block library (proposal, Phase 1a)

A country's pension system is written as a **rule spec** (`rules/<ISO3>/rules.yaml`): a list
of **schemes**, each assembled from the blocks below, plus **links** between schemes.
Everything that is behaviour or macro-economics (retirement behaviour, labour market,
returns, wage growth, compliance) is **not** here; it goes in a scenario file
(`scenarios/<ISO3>/<name>.yaml`, section 5).

Status column: **E** = the current engine already computes this (Mozambique or Mexico
uses it, or the code path exists); **N** = new block, defined in the schema now, engine
module to be written when a country needs it. Phase 1 only has to reproduce the **E**
blocks; **N** blocks are accepted by the schema but the compiler refuses to compile them
for the engine until their module exists (so nothing is silently ignored).

## 1. Conventions (apply to every block)

| Topic | Convention |
|---|---|
| Rates and shares | Fractions: `0.07` = 7%. A fraction may be written `"1/35"`. |
| Ages | Years (may be fractional). |
| Service, contribution or residence periods | Years by default, or `{weeks: 500}`, `{months: 180}`; converted with 52 weeks and 12 months a year. |
| Money | `{amount: 1.1106, unit: SM}`. `unit` is the currency code of the spec or the id of a **reference amount** (minimum wage, UMA, average wage…). Amounts are **monthly** unless the reference amount says otherwise. `null` = no limit / not applicable. |
| Time-varying values | Any parameter marked **tv** takes either one value, or a list of steps: `- {from: 2026, value: 65}`. `from` = first **calendar year** the value applies; `cohort_from` = first **birth year** it applies to. The last step is carried forward. Both can be combined (`from` and `cohort_from` on the same step = both conditions). |
| By sex | Any age or duration marked **sex** takes one value or `{male: …, female: …}` (each side may be tv). |
| Sources | Every block has a required `source:` — an id from the `sources:` list of the spec, or text starting with `TODO`. The compiler lists all TODOs. |
| Effective dates of a whole block | A block may carry `applies: {from: 2026, until: 2040, cohort_from: 1970, cohort_until: 1989}` to switch it on or off. |

## 2. Spec skeleton

```yaml
spec_version: "1.0"
country: MOZ
currency: MZN
sources: {…}              # id → citation, url, note
reference_amounts: {…}    # id → label, period, values (tv), growth after the last year
schemes: [ … ]            # one entry per scheme / tier
links: [ … ]              # relations between schemes (option right, offsets, top-ups)
custom: [ … ]             # escape hatch, section 4
```

**Scheme header**

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `id` | string | yes | Short name used in outputs (`civil_db`, `imss_dc`). |
| `label` | string | yes | Name for charts and tables. |
| `type` | enum | yes | `earnings_related_db`, `points`, `ndc`, `funded_dc`, `basic`, `social_assistance`. |
| `membership` | object | no | Who belongs: `first_contribution_from`, `first_contribution_before` (calendar years), `birth_from`, `birth_before`, `categories` (list of job/sector categories). This is how a cohort phase-in between two schemes is written (Mexico: DB if first contribution before 1997, DC from 1997). |
| `payment.periods_per_year` | integer tv | no (12) | Pension payments a year (Mozambique 13). |

## 3. Blocks

### 3.1 `contribution_base` — covered earnings (E)

| Parameter | Type | Unit | Req. | Meaning |
|---|---|---|---|---|
| `floor` | money tv | monthly | no (none) | Minimum covered wage. |
| `ceiling` | money tv | monthly | no (none) | Maximum covered wage. |
| `above` | `first_tier_ceiling` or money tv | monthly | no (none) | Funded scheme only (Marola, 6 Dec 2026): the wage level where the base starts. The base is the part of the wage between this level and the ceiling. `first_tier_ceiling` (with `links: second_tier`, `split: by_wage_band`): the level is the ceiling of the first pillar of each year, read by the engine, so the two bases meet exactly whatever that ceiling does; use this for a second pillar on the wage above the first pillar's ceiling. An amount (same unit as the ceiling) is also accepted, but then the two values are separate: the DB ceiling is reloaded only in the years its list dates and grows by its own rule in between, while the amount is taken from the reference amount of every year (in the first run of `TST_bands` this left a gap between the two bases). Not with `floor`. (E) |
| `after_last_step` | enum | — | no (`fixed`) | How floor and ceiling move after the last dated value: `fixed`, `prices`, `wages`, `minimum_pension_index`. Floor and ceiling are read from their dated values up to the last year either of them is dated; the growth starts the year after. |
| `ceiling_after_last_step` | enum | — | no (as `after_last_step`) | Growth of the ceiling when it differs from the floor's: the four rules above, or `same_amount_as_floor` (each year the ceiling rises by the amount by which the floor rises; Albania from 2026). DB scheme only for now. (E) |

### 3.2 `contributions` — who pays what (E; tiers E; `self_employed` loaded but not simulated)

| Parameter | Type | Unit | Req. | Meaning |
|---|---|---|---|---|
| `employee.rate`, `employer.rate`, `government.rate`, `self_employed.rate` | number tv | fraction of covered wage | no (0) | Flat rate of each payer. |
| `<payer>.tiers` | list of `{from, bands: [{up_to: money\|null, rate}]}` | — | no | Rate by wage band, **added** to the flat rate; a worker takes the rate of the lowest band whose upper limit is at or above the wage. |
| `government.flat_subsidy` | list of `{from, bands: [{up_to, amount: money}]}` | per month contributed | no | Flat government contribution by wage band (Mexican *cuota social*). |
| `tiers_after_last_step` | enum | — | no (`wages`) | How band limits (and flat subsidies) move after the last dated table: `fixed`, `prices`, `wages`. |
| `stop_after_service` | duration tv | years | no | No contributions after this service (Mozambique 35). |
| `credited_to` | enum | — | no | `scheme` (pooled) or `individual_account`. Implied by the scheme type. |

### 3.3 `eligibility` — when a pension can be claimed (E, except `residence` N)

| Parameter | Type | Unit | Req. | Meaning |
|---|---|---|---|---|
| `normal_age` | number tv sex | years | yes | Normal retirement age. |
| `min_service` | duration tv | years | yes (0 allowed) | Minimum contribution period. |
| `early_routes` | list (below) | — | no | Early retirement: a member may retire before the normal age when **any** route is met. |
| `groups` | list of `{id, label}` | — | no | Groups of members a route can be reserved for (variable `elig_group` of the affiliate data). |
| `early_age` | number tv sex | years | no | Older form of one route: this age with the minimum service. Not together with `early_routes`. |
| `early_with_service` | duration tv | years | no | Older form of one route: any age with this service (Mozambique 35). Not together with `early_routes`. |
| `mandatory_age` | number tv | years | no | Everyone still active leaves at this age, with or without pension rights. |
| `categories` | list of `{id, label, normal_age (tv)}` | — | no | Higher normal age for job categories (Mozambique: strategic careers 70). A member of such a category retires before that age only through a route without an age condition. (`early_before_normal_only_with_service` is accepted and has no effect: it describes this behaviour.) |
| `min_residence` | duration tv | years | no | Residence test for basic pensions (N). |
| `min_annuity_multiple_of_minimum` | number tv | × minimum pension | no | DC early retirement only if the annuity is at least this multiple of the minimum pension (Mexico LSS art. 158; 0 = off). |
| `min_annuity_reference_age` | number | years | no | DC: the minimum pension of that test is the one at this age (art. 158: 60); absent = the person's own age. |

A route of `early_routes`:

| Key | Type | Req. | Meaning |
|---|---|---|---|
| `id`, `label` | text | id | Name of the route. |
| `from_age` | `{age: number tv sex}`, `{years_before_normal: n}` or `null` | yes | Age from which the route is open; `null` = any age. |
| `min_service` | duration tv sex, or `null` | yes | Service the route asks for; `null` = the scheme's minimum only. The scheme's minimum always applies as well. |
| `reduction` | `{per_year: r}`, `{per_month: r}` or `none` | no (= `adjustments.early.reduction_per_year`) | Share of the pension lost for each year (month) before the normal age. When several routes are met, the lowest applies. |
| `applies_to` | `{sex: all\|male\|female, group: id}` | no (everyone) | Who may use the route. |

Examples: Mozambique, any age with 35 years: `from_age: null, min_service: 35, reduction: none`. Mexico (Ley 73),
from 60: `from_age: {age: 60}, min_service: null`. Albania, three years early with a full insurance period:
`from_age: {years_before_normal: 3}, min_service: [...], reduction: {per_month: 0.006}`.

**Ages in months.** A normal age or route age may be a fraction (`"736/12"` = 61 years 4 months). The engine
then gives each member a date of birth within the year and applies the age to the share of the cohort that
reaches it during the year; late retirement is counted in whole years.

### 3.4 `reference_wage` — earnings base of a DB pension (E)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `method` | enum | yes | `final_average` (exact mean of the last N annual wages), `moving_average` (each year: (N−1)/N × previous + 1/N × current — the Mexican engine setting), `best_of_career` (best N years), `best_of_last` (best N within the last M years), `lifetime_average` (average of the whole career: a running average weighted by months of service, past wages revalued each year by `valorization`). |
| `years` | integer tv | yes, except `lifetime_average` | N. |
| `window` | integer tv | for `best_of_last` | M. |
| `max_years_kept` | integer | no | Longest N the scheme will ever use (sizes the wage history). |
| `valorization` | weights tv | no (0, 0, 0) | Revaluation of past wages each year = `prices` × CPI + `real_wages` × real wage growth + `anchor` × anchor series. |

### 3.5 `accrual` — earnings-related DB formula (E)

Replacement rate = `base_rate` + `increment_per_year` × (service − `min_service`), capped at
`max_rate`; pension = replacement rate × reference wage, plus the `flat_component` if there is one.

| Parameter | Type | Unit | Req. | Meaning |
|---|---|---|---|---|
| `form` | enum | — | yes | `base_plus_increment` (above) or `linear` (`rate_per_year` × all service). |
| `rate_per_year`, `max_rate` | number | fraction | for `linear` | Rate earned per year of service, and its ceiling (`null` = none). Compiled as one band: `rate_per_year` × minimum service at the minimum service, plus `rate_per_year` for each further year. |
| `flat_component` | block (below) | — | no | An amount added to the earnings-related part (two-part pension). |
| `schedule` | list of `{from, bands}` | — | for `base_plus_increment` | One table per effective date. |
| `bands[].up_to` | money or null | reference wage | yes | Upper limit of the wage band (`null` = top band). A person takes the lowest band whose limit is at or above the reference wage. |
| `bands[].base_rate` | number | fraction | yes | Replacement rate at the minimum service. |
| `bands[].increment_per_year` | number | fraction a year | yes | Added per year of service beyond the minimum. |
| `bands[].max_rate` | number | fraction | no (none) | Cap on the replacement rate. |
| `bands_after_last_step` | enum | — | no (`wages`) | How band limits move after the last table. |
| `service_period_reform` | `{from_year, rate}` | — | no | Service from `from_year` accrues `rate` a year; earlier service keeps `increment_per_year`. |

`flat_component` (Albania: basic amount = social pension × insurance period ÷ full period):

| Key | Type | Req. | Meaning |
|---|---|---|---|
| `amount` | money tv | yes | Full amount a month (may be written in a reference amount). |
| `after_last_step` | enum | no (`fixed`) | Growth of the amount after its last dated value: `fixed`, `prices`, `wages`, `minimum_pension_index`. |
| `pro_rata` | boolean | no (true) | true: amount × service ÷ `full_after`; false: the full amount for every pensioner. |
| `full_after` | duration tv sex | if `pro_rata` | Service that gives the full amount. |
| `cap` | number or null | no (1) | Ceiling on service ÷ `full_after` (`null` = none). |

The early and late adjustments apply to the flat component as to the earnings-related part. The
minimum and maximum pension apply to the sum.

### 3.6 `points` — points system (N)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `points_per_year` | enum + params | yes | `earnings_over_reference` (wage ÷ reference amount), `contributions_over_cost` (contributions ÷ point cost). |
| `point_cost` | money tv | if by cost | Price of one point. |
| `point_value` | money tv | yes | Monthly pension per point at award. |
| `point_value_after_last_step` | enum | no | `prices`, `wages`, `fixed`. |
| `max_points_per_year` | number tv | no | Ceiling on points earned in a year. |

### 3.7 `ndc` — notional defined contribution (N)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `credited_rate` | number tv | yes | Share of covered wage credited to the notional account. |
| `notional_return` | enum | yes | `wage_growth`, `wage_bill_growth`, `gdp_growth`, `fixed`. |
| `fixed_return` | number tv | if `fixed` | Annual notional return. |
| `annuity_divisor` | enum | yes | `life_expectancy` (cohort life expectancy at retirement) or `table` (file named in the scenario). |
| `front_loaded_rate` | number tv | no | Interest advanced in the divisor (Swedish 1.6% norm). |

### 3.8 `funded_dc` — individual accounts (E)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| (moved) | | | The asset fee, the flat fee and the annuity discount rate are assumptions, not legal rules: they are in the scenario under `finance.<scheme id>` (`asset_fee`, `flat_fee`, `annuity_discount_rate`), next to `gross_return` (17 Nov 2026). |
| `payout.type` | enum | yes | `annuity` (E), `lump_sum` (E: the whole account is paid at retirement, no pension), `programmed_withdrawal` (N). |
| `payout.below_minimum` | enum | no (`top_up`) | What happens when the pension the account buys is below the minimum pension (Marola, 6 Dec 2026): `top_up` = raised to the minimum, as before; `lump_sum` = the account is paid in one sum and there is no pension from it. The threshold is the scheme's minimum pension, or the first pillar's when the scheme is a second pillar (`links: second_tier`), times `payout.below_minimum_multiple` (default 1). (E) |
| `payout.indexed` | boolean tv | no (true) | Annuity indexed in payment (uses the scheme's `indexation`). |
| `payout.term` | enum | no | `life_expectancy` (E). |

The gross return of the accounts is a scenario assumption, not a rule.

### 3.9 `basic` — flat-rate or residence-based pension (E for `basis: universal`; N otherwise)

Non-contributory pension (Marola, 6 Dec 2026; engine: `blocks/non_contributory.do`). A scheme of `type: basic` with
`eligibility.normal_age` (one age, or one by sex), `basic.amount`, `basic.after_last_step` (growth of the amount after
its last dated value; default prices) and the switch `basic.paid_to`. Number of pensions each year
(`coverage: population`, the default: the population file of the run, so people who never contributed are counted):

| `paid_to` | Who receives it | Number of pensions |
|---|---|---|
| `everyone` (default) | Everybody of the age, pensioners included | Population of the age |
| `no_pension` | Only people with no contributory pension; anyone with a pension of any amount gets nothing | Population of the age less the people of the age with a contributory pension |
| `{pension_below: money}` | People whose pension is below the amount, in full; nothing at or above it | Population of the age less the people of the age with a pension at or above the amount |

Outputs: Financing.csv columns `nc_population`, `nc_with_pension`, `nc_n`, `nc_amount`, `nc_spend`, `nc_spend_pct_gdp`; the
spending is not part of the scheme's spending or balance. `basic.amount` is the amount of one payment and `payment.periods_per_year`
of the basic scheme the payments a year (12 when absent; Mexico: 6,200 pesos every two months, 6 payments). Not yet: records by person (so no results by decile), `coverage: members`, gradual
reduction (`means_test.withdrawal_rate`), `basis: residence` or `contributions`.

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `amount` | money tv | yes | Full monthly amount. |
| `basis` | enum | yes | `universal`, `residence`, `contributions`. |
| `full_after` | duration | if not universal | Years of residence or contributions for the full amount. |
| `pro_rata` | boolean | no | Proportional reduction below `full_after`. |

### 3.10 `minimum_pension` — floor on the pension (E)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `amount` | money tv | yes | Base monthly minimum. |
| `after_last_step` | enum | no (`minimum_pension_index`) | Growth of the minimum for **new** awards after the last dated value: `minimum_pension_index`, `wages`, `prices`, `fixed`. |
| `by_age`, `by_service` | `{from, to, steps_per_year, add_amount: money, add_share}` | no | Supplements per step of age or service above `from` (Mexico DC guaranteed pension). `by_service` also takes `relative_to_min_service: true` (Marola, 6 Dec 2026): `from` and `to` are then years above the minimum service of the scheme in each year, so the steps start where the right to a pension starts and move with it (Mexico: 850 weeks in 2025 to 1,000 from 2031). |
| `by_wage` | `{reference: money, from_multiple, to_multiple, steps_per_multiple, add_amount, add_share}` | no | Supplements by career wage relative to a reference wage. |
| `supplements_after_last_step` | enum | no (`fixed`) | Growth of the supplement amounts: `fixed`, `prices`, `wages`, `minimum_pension_index`. The wage that wage steps refer to (`by_wage.reference`) moves like the minimum pension itself (`after_last_step`). |
| `top_up_paid_by` | enum | no (`government`) | Who finances the difference: `government` (reported as subsidy) or `scheme` (the pension is the same; no subsidy is reported). (E) |
| `applied` | enum | no (`last`) | `last`: the minimum is the floor of the pension after every adjustment. `before_early_reduction`: the minimum is the floor of the unreduced pension and the early-retirement reduction is taken from the result, so an early pension = max(unreduced pension, minimum) × (1 − reduction) (Albania, Law 7703 Art. 31/1 and 32(4)). DB scheme only. (E) |
| `condition` | enum | no (`eligible`) | `eligible` (anyone entitled to the scheme's pension). |

### 3.11 `maximum_pension` — cap (E; unused by both countries)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `amount` | money tv | yes (`null` = none) | Monthly cap. |
| `age_scale`, `service_scale` | `{threshold, rate}` | no | Cap grows by `rate` per year above the threshold. |
| `after_last_step` | enum | no (`fixed`) | Growth after the last dated value: `fixed`, `prices`, `wages`, `minimum_pension_index`. |

### 3.12 `means_test` — income- or pension-tested benefits and clawbacks (N)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `tested_income` | list | yes | What counts: ids of other schemes' pensions, `earnings`, `other_income`. |
| `free_amount` | money tv | no (0) | Income disregarded. |
| `withdrawal_rate` | number tv | yes | Benefit lost per unit of tested income above the free amount (1 = top-up to a minimum income; 0.5 = taper). |
| `unit` | enum | no | `individual` or `couple`. |

> **Growth rules (17 Nov 2026).** Every `*_after_last_step` key is read by the engine: `fixed`,
> `prices` (inflation of the year), `wages` (wage growth of the year) or `minimum_pension_index`
> (the DB scheme's index; not available in a funded scheme). A funded scheme's minimum pension
> defaults to `wages`.

### 3.13 `adjustments` — early and late retirement (E for linear; actuarial N)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `early.method` | enum | no | `linear` (E) or `actuarial` (N). |
| `early.reduction_per_year` | number tv | if linear | Share of the pension lost per year before the normal age. The default of every early route; a route may give its own (`eligibility.early_routes[].reduction`). |
| `late.method` | enum | no (`none`) | `none` (E: no credit beyond extra service), `linear` (E: the replacement rate, after its maximum and any early reduction, is multiplied by 1 + increment x years late), `actuarial` (N). |
| `late.increment_per_year` | number | if linear | Increase per year after the normal age (one value; not dated). |
| `late.max_years` | number | no | Years of deferral that earn an increment. |

### 3.14 `life_expectancy_link` — automatic adjustment (N)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `target` | enum | yes | `normal_age`, `benefit` (sustainability factor), `min_service`. |
| `pass_through` | number | yes | Share of the gain in life expectancy passed on (e.g. 2/3). |
| `reference_age`, `base_year` | number, year | yes | Life expectancy at this age, relative to this year. |
| `review_every_years`, `step` | integer, number | no | How often and in what increments the age moves. |

### 3.15 `indexation` — pensions in payment and moving thresholds (E)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `in_payment` | weights tv | yes | Annual increase = `prices` × CPI + `real_wages` × real wage growth + `anchor` × anchor series. |
| `first_indexation` | enum | no (`year_after_award`) | Or `year_of_award`. |
| `minimum_pension_index` | weights tv | no (= `in_payment`) | Index used wherever a block says `minimum_pension_index`. |
| `top_up_follows_pension` | boolean | no (true) | The government top-up is indexed like the pension it tops up. |
| `decided_rates` | list of `{year, rate}` | no | Increases of pensions in payment already decided: in those years the rate replaces the formula. The user can list any set of years. |

### 3.16 `lump_sum` — members who leave without pension rights (E; unused by both countries)

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `enabled` | boolean tv | yes | |
| `basis` | enum | yes | `employee_contributions` (DB refund) or `account_balance` (DC). |
| `interest_rate` | number tv | no (0) | Annual interest on refunded contributions. |

### 3.17 `survivors` — survivor benefits (E for a DB scheme; E for deaths in service of DC members since 19 Nov 2026; DC pensioners' deaths N, stage 3)

A block of the scheme the deceased belonged to. Beneficiaries are a list of classes; each has its
own share of the deceased's pension. Form of 17 Nov 2026 (the earlier fixed spouse-and-children
form is no longer accepted). The same structure in every scheme and country (user, 19 Nov 2026): one
rule table layout (`db_survivor.csv`, `dc_survivor.csv`), one family program (`prost_survivors`), and in
every scenario one record for the spouse and one for each child (`survivor_behaviour.records_per_family`).

Funded DC schemes (Mexico Ley 97): `base.for_active_member: {share_of_reference_wage: {rate, weeks,
revaluation}, minimum}` (the second reference wage of the last N weeks), `excess_of_account:
raise_pensions | lump_sum`, and `financing: {method: capital_sum_net_of_account, premium_rate,
heirs_get_account_when_no_pension}`. Engine: `engine/blocks/survivors_dc.do`; report
`...-Invalidity-Life-Insurance.csv`.

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `enabled` | boolean | yes | |
| `on_death_of` | list | if enabled | `pensioner`, `active_member` (the engine needs both). |
| `active_member_condition` | enum or object | no (`scheme_min_service`) | What the deceased active member needed: `scheme_min_service` (the old-age minimum), `none`, or `{min_service: duration, insured_within: {share_of_service, min_months}}`. `insured_within` is the conservation of rights: the person contributed in the year of death, or stopped no longer ago than that share of the service, and at least `min_months`. |
| `base` | object | no | `for_pensioner: pension_in_payment`; `for_active_member: accrued_pension` (the scheme's formula at the date of death, no early reduction). Or `for_active_member: {share_of_reference_wage: {rate, weeks, revaluation: prices/wages/none}, minimum: scheme_minimum_pension/none}`: the disability pension the deceased would have had (Mexico Ley 97: 35% of the last 500 weeks, revalued with prices). Accepted by the schema since 18 Nov 2026; engine in survivors stage 2 (N), so a DC survivors block must stay `enabled: false` until then. |
| `classes` | list | if enabled | One entry per class, below. A `spouse` class with a `share` and a `child` class with an `end_age` are required. |
| `family_share` | number tv | no | Flat rule: a spouse with children receives this total instead of the spouse share plus a share per child. |
| `family_cap` | number tv | no (no cap) | Ceiling on the sum of one family's shares; above it every share is reduced in proportion. |
| `death_grant.months` | number tv | no | Lump sum of that many monthly pensions, paid in the year of death. |
| `starts` | object | no | `after_pensioner_death` and `after_active_member_death`: `year_of_death` or `year_after_death`. |

Classes:

| Class | Keys | Meaning |
|---|---|---|
| `spouse` | `share`; `life_pension_from_age`, `temporary_years` | Share for a spouse (alone, or in a family under the per-child rule). A spouse younger than `life_pension_from_age` at the death is paid for `temporary_years` only. |
| `child` | `share`; `share_if_no_parent`; `end_age`; `student_end_age` | Share for each child; a higher share when no parent survives; paid to `end_age`, students to `student_end_age`. |
| `parent` | `share`; `only_if_no: [spouse, child]` | Share for each dependent parent, paid for life, only when there is no spouse and no child. |

Not in the model (decision of 17 Nov 2026): the end of a spouse's pension on remarriage and its
settlement; a final payment when a child's pension ends. Known simplification: when a child's
pension ends, a spouse whose share was reduced by the family cap keeps the reduced share.

Family structure is an assumption, in the scenario (`survivor_behaviour`): `claim_rate` (a death
leaves a spouse or children), `multi_survivor_share` (of those, a spouse with children),
`orphan_only_share` (children alone), `children_per_family`, `records_per_family`,
`parents_only_rate` and `parents_per_family`, `spouse_age_gap`, `parent_age_gap`, `student_share`;
and `pensioner_deaths` with other values of the four rates for the death of a pensioner.

### 3.18 `disability` — DB schemes (E since 19 Nov 2026); funded DC schemes (N, stops the compile)

A disability pension is kept for life (no switch at the normal age, no recovery). Behaviour (incidence,
disabled mortality) is in the scenario's `disability_behaviour`. Full description: `docs/disability_proposal.md`.

| Key | Values | Meaning |
|---|---|---|
| `enabled` | bool | |
| `condition.min_service` | `fixed: <duration>` or `share_of_years_since_age: {share, age}` | Insurance period needed at onset |
| `condition.below_age` | `{age, min_service}` | Younger persons qualify with this service |
| `condition.recent_contributions` | `{min_service, within_years}` | Contributions shortly before onset (engine: length of the current period without contributions) |
| `condition.recent_waived_with_service` | dated duration, or by sex | Service that waives the recent test |
| `degrees.full.share`, `degrees.partial.{share, requires_condition}` | number | Share of the full pension |
| `when_condition_not_met` | `{method: none \| pro_rata_service, min_service}` | Full disability without the period: nothing, or full x service / period needed |
| `base` | `accrued_pension` | Old-age formula on the service to date, no age reduction |
| `minimum` | `{share, of: contribution_floor}` | Floor of the full pension |
| `care_supplement.share_of_last_wage` | number | Added for those who need care |
| `child_supplement` | `{share_per_child, max_share, end_age, student_end_age}` | Written for the record; not simulated |
| `at_normal_age` | `keep` | |

### 3.19 `links` — relations between schemes (option right E; others N)

| `type` | Parameters | Meaning |
|---|---|---|
| `option_right` | `from`, `to`, `rule: higher_of` | Members of `from` who also meet the conditions of `to` take the higher pension (Mexico transition generation). |
| `offset` | `benefit`, `reduced_by`, `rate` | One tier's pension reduces another's. |
| `top_up` | `target`, `to_amount` | A tier tops total pensions up to an amount. |
| `second_tier` | `first`, `second`, `split`, `contributions`, `minimum_on`, `db_accrual_factor` | Multi-pillar (Marola, 6 Dec 2026; engine: `blocks/second_tier.do`). The funded scheme `second` is a second pillar whose pension is paid together with the pension of the DB scheme `first`. Everybody is in the first pillar, which decides ages, minimum service and retirement; the members of the second pillar are those of its `membership` block (`first_contribution_from` or `birth_from`; everybody when it has none; the column `second_tier` of the base-year file decides when the file has it). `split: by_wage_band` = the second pillar takes its rates on the wage above a level (`contribution_base.above` of the funded scheme); `split: by_rate` = both take their rates on the same wage and the first-pillar pension of a member is pension × [1 − (1 − `db_accrual_factor`) × service in the second pillar ÷ service]. `contributions: carve_out` (taken out of the first pillar's revenue) or `add_on`. `minimum_on: total` (the first pillar's minimum tops up the two pensions together) or `first_tier`. With this link the first pillar takes its rates on the wage inside its own floor and ceiling (`contrib_wage_bill` of Financing.csv; without the link the engine takes the whole wage, as before): with `by_wage_band` write `above: first_tier_ceiling` in the second pillar so the two bases meet. The pension expected with one more year of work, used by the retirement model, follows the same rules (the account is not in it). A member who leaves without a first-pillar pension gets the account as a lump sum. Financing.csv: `spend_oldage_accounts`, `spend_oldage_first_pillar`, `revenue_carve_out`; `revenue` and `spending` are those of the first pillar. Not with `option_right`. (E) |

## 4. Escape hatch: `custom`

For a rule no block can express. Use only when needed; every use is listed by the
compiler and in the test report.

```yaml
custom:
  - id: moz_example
    custom: true                       # required flag
    scheme: civil_db
    replaces: accrual.replacement_rate # the quantity the expression defines
    expression: "min(0.40 + 0.02 * max(service - 15, 0), 0.9)"
    note: why no block fits
    source: TODO
```

The expression language is deliberately small: numbers; the variables `age`, `service`,
`reference_wage`, `wage`, `year`, `birth_year`, `sex_male`, `normal_age`, `min_service`,
`minimum_pension`; the operators `+ - * / ( )`, comparisons, `and`/`or`; and the functions
`min`, `max`, `cond`, `floor`, `ceil`. No assignments, loops, strings or file access. The
compiler parses it and rejects anything else; the engine evaluates it with `generate`.

## 5. What is *not* in the rule spec (scenario file)

| Section | Content |
|---|---|
| `run` | Name, base year, horizon, seed, sample, outputs to write (including the person-year export). |
| `data` | Input folder and files: base-year affiliates and pensioners, population, mortality, life expectancy, affiliation rates. |
| `macro` | Wage growth, CPI, anchor series, GDP; real GDP growth after the last year. |
| `labour_market` | Mode (open with hazard models / closed workforce), model files, targets, workforce path, entrant wages. |
| `retirement` | Behaviour: when eligible / model / table of rates; anchor; "no hope" exits. |
| `wages` | Life-cycle model, reliable-age limit, wage-statistics pooling. |
| `survivor_behaviour` | Claim rate, multi-survivor share, family structure, spouse age gap. |
| `finance` | Employer rate actually paid, administration cost share, valuation discount rate, real return and its real/nominal flag. |
| `job_categories` | Shares used to assign categories to new entrants. |
| `charts` | Labels, currency name, years. |

## 6. Coverage of the two current countries

| Feature today | Block |
|---|---|
| Retirement ages by year (MOZ 60 → 65) | `eligibility.normal_age` with `from` steps |
| Early retirement with 35 years; no contributions after 35 years | `eligibility.early_with_service` (compiled as an early route); `contributions.stop_after_service` |
| Retirement at 70 for strategic careers | `eligibility.categories` |
| 1/35 a year, 15-year minimum, 100% cap | `accrual` (one band) |
| Mexico Ley 73 table (22 wage bands) | `accrual` (22 bands in UMA) |
| Last wage → 2 years → 5 years | `reference_wage.years` with `from` steps |
| 13 payments | `payment.periods_per_year` |
| Survivors 50% / 70% | `survivors` |
| Mexico DB/DC by first contribution year; option right | `membership`; `links: option_right` |
| Mexico DC contributions by wage band, *cuota social* | `contributions.employer.tiers`, `government.flat_subsidy` |
| Mexico guaranteed pension by age, weeks and wage | `minimum_pension.by_age/by_service/by_wage` |
| Minimum pension 1.1106 minimum wages | `minimum_pension.amount` in unit `SM` |
| Weeks of contributions (500; 825 → 1000) | `eligibility.min_service: {weeks: …}` with `from` steps |
| Albania: basic amount + 1% a year of the career-average wage | `accrual.form: linear` + `accrual.flat_component`; `reference_wage.method: lifetime_average` |
| Albania: ages rising by months; early pension with a full insurance period; mothers with many children | `eligibility.normal_age` in months; `eligibility.early_routes` (+ `groups`) |
| Albania: pension not below the social pension; increases already decided | `minimum_pension` in unit `SP`; `indexation.decided_rates` |
