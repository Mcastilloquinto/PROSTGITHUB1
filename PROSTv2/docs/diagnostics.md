# Intermediate tables (diagnostics)

Marola, 6 Dec 2026. Module `engine/report/diagnostics.do`; scenario switch `run.outputs.diagnostics` (default false).

## Purpose

To check that the projection is computed right, cell by cell, before looking at the aggregates. The tables follow the
order of the PROST modules: people of the country (block 1), people of the scheme (block 2), then money (Marola,
7 Dec 2026): wages (block 3), individual accounts (block 4), pension amounts (block 5), flows against Financing.csv
(block 6) and the aggregate indicators (block 7).

The engine is a microsimulation, so every table is by year, sex and single age, and by wage decile, pension class (DB,
DC) and pension type (old-age, disability, survivor) where they apply.

## How to run it

Set `diagnostics: true` under `run.outputs` of the scenario. `scenarios/MEX/baseline_diag.yaml` is the Mexican baseline
with the switch on. It uses the same seed and horizon, so its results are the same as those of `baseline.yaml`.

With the switch on, the projection does not change: the programs read the data in a copy (a frame), draw no random
numbers and do not change the order of the rows. With it off, every program exits at once.

## Files (outputs folder, `1_PROSTv2-<scenario>-Diag-*.csv`)

| File | Rows |
|---|---|
| `0-Checks` | One row per check: cells checked, cells outside the tolerance, largest value, tolerance |
| `1-Population` | year x sex x age: population, mortality rate of the table, life expectancy from the rates, life expectancy of the file |
| `2A-Affiliates-by-age` | year x sex x pension class x age |
| `2B-Affiliates-by-decile` | year x sex x pension class x wage decile of the year |
| `2C-Affiliates-by-age-group-and-decile` | year x sex x pension class x 5-year age group x wage decile of the year |
| `2D-Pensions-by-age` | year x sex x pension class x pension type x age |
| `2E-Pensions-by-decile` | year x sex x pension class x pension type x decile at retirement |
| `3A-Wages-by-age` | year x sex x pension class x age |
| `3B-Wages-by-decile` | year x sex x pension class x wage decile of the year |
| `4-Accounts-by-age` | year x sex x pension class x age (only with a funded DC scheme) |
| `5A-Pension-amounts-by-age` | year x sex x pension class x pension type x age |
| `5B-Pension-amounts-by-decile` | year x sex x pension class x pension type x decile at retirement |
| `6-Flows` | year x sex; the columns of Financing.csv (`fin_*`) in the rows of both sexes |
| `7-Indicators` | year x sex x pension class |

Total rows: sex, class, type and decile `Total` (code 99); age `Total` (code 999). Table 2C has totals over sex and
class only.

Every table keeps sums: weighted numbers of people, weighted amounts, and `n_records`, the number of records of the
sample behind the cell. Any total is a sum of rows, and the rates are computed from the sums. A cell with few records
is noise. Do not show cells with fewer than 5 records in a deliverable.

## Definitions

Affiliates are taken from the data of the year after the retirement and disability draws, before the retirees leave.

| Column | Meaning |
|---|---|
| `aff_total` | Affiliates in the year: `aff_continuing` (carried over) + `aff_new`. Includes those who die, retire or become disabled in the year |
| `deaths`, `deaths_expected`, `deaths_var` | Died in the year; sum of weight x the mortality rate used by the draw (a missing rate, age beyond the table, counts as 1, as in the draw); sum of weight² x q x (1 - q) |
| `retired` | Retired in the year, split in `retired_pension`, `retired_lumpsum`, `retired_nothing`, and in `retired_from_active` (at least one month contributed in the year) and `retired_from_inactive` |
| `retired_option_dc` | Retired DB members who took the DC pension under the option right. The affiliate tables keep them in the DB class: the class of the affiliate tables is the class at the start of the year |
| `deaths_no_rate` | Deaths of people above the last age of the mortality table: there is no rate, and the draw makes the death certain (also in the pension tables) |
| `disabled` | Became disabled in the year |
| `aff_end` | Still affiliated at the end of the year: the people carried over next year |
| `alive` = `active` + `inactive` | Alive at the end of the year; active: at least one month contributed in the year |
| `contrib_months` | Months contributed. `contributors_fte` = months / 12; `density_year` = months / (12 x alive) |
| `eligible`, `retired_eligible` | Alive affiliates who meet the pension conditions and the retirement age; those of them who retired |
| `los_years`, `loa_years` | Years of contributions and of affiliation; `career_density` = los_years / loa_years |
| `wage_sum`, `wage_n` | Wages and number of the active; `wage_avg_active` = wage_sum / wage_n |
| `wage_decile_year` | Decile of the wage of the year among the active, all ages and both sexes, weighted (0 = no wage this year). Not the engine's `wage_decile`, which is a rank within sex and age assigned at random at entry |
| `population`, `coverage_affiliates`, `coverage_active` | Population of the population file; alive / population; active / population |

Pensions are taken from the pension data of the year after deaths and indexation, before the year-end update.

| Column | Meaning |
|---|---|
| `stock_start` | Pensions in payment at the start of the year (started before this year) |
| `new` | Pensions that start this year: new retirees, new disabled, survivor pensions |
| `deaths`, `deaths_pension` | Pensioners who died this year; of them, those who were paid a pension (not a lump sum only). `deaths_expected` and `deaths_var` as for the affiliates; only `stock_start` is exposed (the new ones faced this year's mortality as affiliates) |
| `alive_end` | Records alive at the end of the year, split in `paid` (paid a pension this year) and `lumpsum_only` (a lump sum, no pension) |
| `ending` | Survivor pensions that end at the year-end update (end age of a child, end of a temporary pension) |
| `start_other` | Records with no start year or a start year after the year (should be 0) |
| `wage_decile_ret` | Decile of the reference wage among the year's new retirees, fixed after (0 = none: base-year and survivor pensions) |

Money (blocks 3 to 5), with the formulas of the engine. Amounts in local currency; wages and pensions monthly, the
bills and spending a year (x `pay_periods`).

| Column | Meaning |
|---|---|
| `contributors_any`, `wage_bill`, `contrib_wage_bill` | As in Financing.csv: weight of the records with months contributed; weight x wage x months x pay_periods / 12; the same with the contribution base stopped after `contrib_stop_service` years |
| `db_contrib_ee`, `db_contrib_er` | `contrib_wage_bill` x the DB employee rate and the employer rate paid, of the year |
| `ref_wage_sum`, `ref_wage_n` | Reference wage of the alive affiliates who have one |
| `dc_contributors`, `dc_covered_wage_bill`, `dc_contrib_er`, `_ee`, `_gov`, `dc_cuota_social`, `dc_contrib_total`, `dc_at_ceiling` | As the `dc_*` columns of Financing.csv: DC members (class at the start of the year) who contribute |
| `iacc_start` (`_new`, `_cont`) | Account balance before the year's contributions and return (kept right before `prost_funded_dc`): all, new affiliates, carried over |
| `acc_start_alive`, `acc_contrib` (`_er`, `_ee`, `_gov`), `acc_end_alive`, `acc_expected_end` | Affiliates alive at the end of the year: balance before, contributions of the year, balance after, and (before + contributions) x (1 + net return of the year) |
| `acc_return`, `acc_return_rate` | `acc_end_alive` - `acc_start_alive` - `acc_contrib`, and over (balance before + contributions) |
| `iacc_deaths`, `iacc_retired`, `iacc_disabled`, `iacc_carry` | Balance after the year of those who died (not updated), retired, became disabled, and are still affiliated (carried to next year) |
| `n_paid_fin`, `spending` | As Financing.csv: records alive with a pension (not missing); weight x pension x pay_periods |
| `benefit_sum`, `benefit_n`; `new_benefit_*` | Pensions above zero; the same for the pensions that start this year (`new_benefit_annual` x pay_periods) |
| `new_ref_benefit_sum`, `new_ref_wage_sum` | New pensions with a reference wage: pension and reference wage. `replacement_rate_new` = the ratio |
| `lumpsum_sum`, `lumpsum_n` | Lump sums paid this year |
| `topup_spending`, `topup_n` | Top-up to the minimum paid by the state (`gov_minpen_subsidy` x pay_periods); records with the minimum pension |
| `amt_stock_pre` | Monthly pensions in payment before this year, alive, before this year's increase: DB part / (1 + `pension_index`) + DC part / (1 + `pension_index` if the DC pension is indexed) |
| `amt_died_last` | Last monthly pension of those in payment who died this year |
| `amt_carry` | Monthly pensions carried to next year (alive, not ending; x the survivor share factor of the year-end update) |

Block 6 (`6-Flows`): the sums of blocks 3 and 5 by year and sex, split as Financing.csv splits them (`spend_oldage`,
`spend_survivor` = survivors not of the DC class, `spend_survivor_insurer` = survivors of the DC class, `spend_other`,
`n_*`), with `revenue_db` = DB contributions and `balance_db` = `revenue_db` - pensions; in the rows of both sexes, the
columns of Financing.csv as `fin_*`.

Block 7 (`7-Indicators`), by year, sex and class (population: the population file):

| Column | Meaning |
|---|---|
| `contributors_fte`, `avg_wage_annual` | Months contributed / 12; wage bill / contributors_fte |
| `employment_rate_15_64` | contributors_fte / population 15-64 |
| `system_dependency_all`, `benefit_ratio_all`, `spending_wage_bill_all` | All pensions paid / contributors_fte; average pension a year / average wage a year; spending / wage bill |
| `contributions_wage_bill` | (DB contributions + DC contributions) / wage bill |
| `benefit_ratio_oa`, `coverage_oa_65plus`, `old_age_dependency`, `inverse_employment_rate` | Old age: average pension / average wage; old-age pensions / population 65+; population 65+ / 15-64; population 15-64 / contributors_fte |
| `spending_wage_bill_oa`, `decomposition_product` | Old-age spending / wage bill, and the product of the four terms above (the IMF decomposition; with GDP, x wage bill / GDP gives spending / GDP) |
| `replacement_rate_new_oa`, `new_pension_to_avg_wage_oa` | New old-age pensions: pension / reference wage; average new pension a year / average wage a year |
| `spending_all_pct_gdp`, `wage_bill_pct_gdp` | When Financing.csv has GDP |

## Identities and checks (`0-Checks`)

| Check | What must hold | Tolerance |
|---|---|---|
| `life_expectancy` | Life expectancy from the mortality rates = the life expectancy file. From the rates: l(x+1) = l(x)(1 - q(x)); L(x) = (l(x) + l(x+1)) / 2; at the last age L = l / q; e(x) = sum of L from x on / l(x) | 0.01 years |
| `affiliates_flow` | `aff_continuing`(t, x) = `aff_end`(t - 1, x - 1), by sex and class | exact (1e-6) |
| `affiliates_deaths_year`, `_age` | (deaths - expected) / standard deviation, by year x sex and by age x sex; only cells where at least 5 deaths of records are expected (expected² / variance), since one death of a record of weight 100 is far from the normal approximation | 4 |
| `coverage` | Affiliates alive / population not above 1 | 1 |
| `pensions_flow` | `stock_start`(t, x) = `alive_end`(t - 1, x - 1) - `ending`(t - 1, x - 1), by sex, class and type | exact (1e-6) |
| `pensions_deaths_year`, `_age` | As for the affiliates | 4 |
| `pensions_start_year` | `start_other` = 0 | 0 |
| `new_pensions` | New old-age and disability pensions = affiliates who left with a pension or a lump sum (or with nothing, when the scenario keeps zero pensions) + new disabled, by year x sex x age | exact (1e-6) |
| `accounts_accumulation` | Balance after the year = (balance before + contributions) x (1 + net return), alive affiliates, by year x sex x age x class (with a funded DC scheme) | exact (1e-6) |
| `accounts_carry` | Balances before the year of the affiliates carried over = balances carried at the end of last year, one year younger | exact (1e-6) |
| `pension_amounts_flow` | DB: pensions in payment before this year's increase + last pensions of those who died = pensions carried at the end of last year, one year younger, by year x sex x age x type | exact (1e-6) |
| `flows_wages`, `flows_contributions`, `flows_spending` | The sums of these tables = Financing.csv (contributors and wage bills; DB and DC contributions; pensions paid and spending by type), by year (only when Financing.csv is in the outputs folder) | exact (1e-6) |
| `indicators_decomposition` | Old-age spending / wage bill = the product of the four terms | 1e-9 |

The flow identities are bookkeeping: any difference is an error of the engine. The deaths are random: a value beyond 4
standard deviations is very unlikely by chance and points to the rates or to who is exposed.

With `run.mortality_at_start_of_year`, the engine uses the rate of age x - 1 in the table of year t - 1 for a person aged
x in year t. Table 1 shows the rates as they are in the file; `deaths_expected` uses the rates of the draw.

## Tests

`tests/unit/test_diagnostics.do` (102 checks; 74 before blocks 3 to 7): the total rows, the lag, the sums of one year of affiliates and of
pensions, and an export of two years built so that every identity holds. In that export the life expectancy file is
0.1 year off at the last age, so that check must find 4 cells outside.

Block D6 (blocks 3 to 7): two years of a DC member with an account, a new member above the DC ceiling, a DC retiree, a
DB and a DC pension, and a Financing.csv built by hand with the wage bill of the second year 1% off: every new check
finds nothing outside except `flows_wages`, which must find that year.
