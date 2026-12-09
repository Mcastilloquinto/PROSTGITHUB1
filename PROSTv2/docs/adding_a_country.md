# Adding a country

What you need, in order, to run the model for a new country (`XXX` = its ISO3 code). No engine
code is written for a new country unless one of its rules has no block yet (step 6).

## 1. Prepare the data (outside this project)

The pre-processing scripts are in each country's `Code` folder (`..\Mozambique\Code`, `..\Mexico\Code`,
`..\Albania\Code`; raw data in `Data`, built inputs in `Inputs`, results in `Outputs`) and are not part of this project. They
produce the files below. Put them in one input folder for the country; the scenario names each
file relative to that folder.

| File | Contents | Needed |
|---|---|---|
| Base-year affiliates (`.dta`) | One row a person: `id`, `year`, `age`, `gender` (1/2), `yob`, `wage`, `los` and `loa` (months), `dens`, `wage_decile`, `status`, `pension_class` (1 DB, 2 DC), `iacc`, `spell_length`, `reference_wage`, `weight` if already sampled; `job_cat` if job categories are used | always |
| Base-year pensions (`.dta`) | One row a pension: `id`, `pension_id`, `age`, `gender`, `startyear`, `pension_benefit`, `pension_class`, `pension_type` (1 old age, 3 survivor), `weight` | always |
| Population (`.csv`) | By age, sex and year | always |
| Mortality, life expectancy (`.csv`) | By age, sex and year | always |
| Affiliation rates (`.csv`) | New affiliates per person by age and sex | always |
| Macro assumptions (`.csv`) | `year, cpi, real_wage_growth, gdp_real_growth, gdp_lcu_billions, anchor` (percent a year) | always |
| Life-cycle wage model (`.ster`), entrant wages (`.csv`) | From pre-processing step 05 | always |
| Workforce path (`.csv`) | `year` and any of `target_headcount, wap_share, replacement_ratio, pop_growth_mult, workforce_growth` | closed workforce |
| Labour-market targets (`.csv`), job entry and exit models (`.ster`) | From step 04 | open mode |
| Retirement model (`.ster`) or rate table (`.csv`) | From steps 07–08 | behaviour `model` / `rate_table` |
| Survivor estimates (`.csv`) | Claim rate, share of families (step 09) | survivors, unless set in the scenario |
| Job-category shares (`.csv`) | By sex and wage decile (step 10) | job categories |

Take the column names from the Mozambican or Mexican file of the same kind
(`tests\golden\inputs\MOZ`, `tests\golden\inputs\MEX`): the engine reads them by name.

### Optional files and switches for registers that are not clean (added 8 Dec 2026, from the Mexican review)

Every one is off when absent, and the same for any country. Use them when the country's data show the problem they
fix; record the outside figure that justifies each in the scenario comment.

| What | Where | File format | When |
|---|---|---|---|
| Base-year affiliates by scheme class from another source than the aggregates | pre-processing (base-year generator, Mexican copy `Mexico\Code\00010`, change 6; builder `00015`) | csv: `data_year` (one value), `age` (age in that year), `share_old` (share of class 1 among contributors); optional `gender`, `share_old_noncontr`. Moved to the base year by cohort | the aggregates split the two classes differently from the institution's own figures by age (Mexico: 1973-law share 99% at 62-66 against 73% for the same cohort in the IMSS data) |
| Contributors counted in one month | pre-processing (`contr_ref_month` in the generator, `contr_ref` in the annual conversion) | none | the aggregates count contributors in a month (December) and the microdata are monthly |
| Small groups of the donor pool borrow the nearest ages | pre-processing (`min_donors`) | none | a cell of the microdata has very few persons |
| Old-age DB pensioners still in the affiliate register | scenario `data.pensioners_in_affiliate_file.share` | none (pensioner file) | the inactive members who meet the conditions are about as many as the pensioners of their ages |
| Cap on the eligible DB members by base-year age | scenario `data.pensioners_in_affiliate_file.max_eligible_file` | csv: `age` (base-year age), `gender`, `max_eligible` (people). Mexico: members at risk of the award table x awards of the base year / awards of the table (`Mexico\Code\00013`) | new DB pensions of the first years above the institution's awards because of too many eligible members |
| Backlog without a pension of the base year | scenario `data.no_hope_backlog: remove` | none | the first projection year has far more lump sums (or exits without a pension) than the next ones |
| Claims of members without the service (refused, balance taken) | scenario `retirement.claim_without_service` | csv `gender`, `age`, `rate`; or `gender`, `age`, `count` (refusals in a year of data; rates set in the first projection year). Mexico: 2021 refusals (`Mexico\Code\00016`) | members without the service take their balance at the earliest age of claim, not only when they have no hope (Mexico: 67% of the 2021 refusals at 60-64); Diag-2A columns `claim_risk`, `claim_left` show the members at risk |
| Cap on the eligible by total and sex instead of by age | scenario `data.pensioners_in_affiliate_file.max_eligible_by: sex_total` | the cap file above | the cap file gives the right total but the model has the eligible at other ages, so a cap by age removes members it cannot put back elsewhere (Mexico, run v6: 45,600 men removed although the men's total matched) |
| Members without the service keep their account past the oldest age | scenario `retirement.claim_without_service.after_oldest_age: keep` | the claims file above (its last age gives the rate of older ages) | many members leave with their balance at the oldest age, against few refusals at that age in the data (Mexico: 29% of the lump sums at 75 against 3.4% of the 2021 refusals) |
| Accounts nobody claims (members without the service who stop contributing) | scenario `retirement.claim_without_service.unclaimed_from_age` and `unclaimed_balance_to` (`member` or `fund`) | the age of the rule of the country, if it has one (Mexico: 70) | with `after_oldest_age: keep` the members who never claim build up at old ages (Mexico, run v7: 9.7 million aged 60 and over in 2050; average age at the lump sum 72 in 2100); with the default they all take a lump sum at the oldest age |
| Contributors over the population as an assumption (by sex and age group, held at the first projection year, with an optional yearly change) | scenario `labour_market.contributors_over_population` | none (the population file of the scenario) |
| Tolerance of the Diag-0 coverage check | scenario `run.outputs.diagnostics_coverage_tolerance` | none | a few cells just above 1 from the sampling noise of weighted records |
| GDP in the macro file | pre-processing (Mexican copy `Mexico\Code\00017`; file `Defaults/gdp/gdp_<ISO3>.csv`: `year`, `gdp_lcu_billions`, `gdp_real_growth`, `source`) | csv | shares of GDP in Financing (`macro.gdp_shares: true`); one level and the real growth are enough |
| New affiliates only up to the population not yet affiliated | scenario `labour_market.entry_within_population` | none | affiliates pass the population of some cells (Diag-0 coverage check) |
| Employment target held at the base-year rate | scenario `labour_market.target_hold_base_rate` | none | the target file's rate does not match the base-year file |
| Start of the first year from the contributors of one month | scenario `labour_market.first_year_start_state: reference_month` | base-file variable `contr_ref` (0/1) | contributors of the aggregates are counted in a month |
| DC survivor pensions of deaths in service, calibration factor | scenario `survivor_behaviour.dc_in_service_factor` | none | the number of DC survivor pensions is far from a valuation |
| Account of a DB member at the DB award | rules `<db scheme>.account_at_award` (`paid_to_member_share`, `rest_to: government`) | none | DB members also hold an individual account (transition generation) |
| Disability incidence | scenario `disability_behaviour.incidence_file` | csv: `gender`, `age`, `rate`, `share_partial`, `share_care` (Mexico: IMSS valuation table, `Mexico\Code\00014`) | DB disability pensions on in the rules |

## 2. Write the rules: `rules\XXX\rules.yaml`

Copy the nearest existing spec (`rules\MOZ\rules.yaml`: one DB scheme; `rules\MEX\rules.yaml`: DB
plus funded DC with an option right) and change it block by block with `docs\block_library.md`
open. Rules of thumb:

- One entry in `schemes` per scheme; today one `earnings_related_db` and at most one `funded_dc`.
- A country with no DC scheme has no `funded_dc` scheme at all.
- Rates are fractions (`0.07`, or `"1/35"`). Money is `{amount: ..., unit: ...}` in the currency
  or in a reference amount defined under `reference_amounts` (a minimum wage, a unit of account).
- A value that changes over time is a list of `{from: year, value: ...}`.
- Every block has a `source`: the law and article. `"TODO: source"` is accepted and listed.
- Say how each threshold moves after its last dated value (`after_last_step` and similar keys):
  `fixed`, `prices`, `wages` or `minimum_pension_index`.
- A rule with no block: do not approximate it silently. Either use the `custom: true` escape
  hatch with a documented expression, or stop and go to step 6.

Check it:

```
python tools\prost_rules.py validate rules\XXX\rules.yaml
```

## 3. Write the scenario: `scenarios\XXX\baseline.yaml`

Copy `scenarios\MOZ\baseline.yaml`. Set `name` (prefix of the output files), `country`, `rules`,
the base year, horizon and seed, the input folder and files, the macro file, the labour-market
mode, the retirement behaviour, the survivor assumptions and, under `finance`, the employer rate
actually paid, the administration cost share and the valuation discount rate of each scheme.
Everything in a scenario is an assumption or a run setting, never a legal rule.

## 4. Compile and run a small test first

```
python tools\prost_rules.py compile scenarios\XXX\baseline.yaml
powershell -File tools\run_scenario.ps1 scenarios\XXX\baseline.yaml
```

The compiler validates both files, lists the `TODO` sources, and stops with a message if the
spec asks for something the engine cannot compute. Start with a small sample and a short horizon
(a copy of the scenario with `horizon: 5` and a 1% file). Outputs go to the folder named under
`run.outputs.folder`; the Stata log is `build\work\<name>\run.log`.

Read in the log: the detected sampling rate; the workforce rule used each year (closed
workforce); the retirement counts of the first years.

## 5. Check the results

- The base year: contributors, wage bill, number and average amount of pensions against the
  administrative totals.
- The first projection years: new old-age pensions against recent history (a first-year spike
  usually means an eligibility age below the ages of people still working).
- The financing report against the scheme's accounts.
- `docs\variable_dictionary.md` explains the output columns.

Record the benchmark figures and their sources for the country; Phase 3 turns them into
automatic benchmark checks.

## 6. If a rule has no block

1. Describe the rule in `docs\open_questions.md` and agree the formula with the user.
2. Add the block or the new key to `docs\block_library.md` and `schema\rules.schema.json`.
3. Map it in `tools\engine_tables.py` (a table column or a switch in `settings.csv`).
4. Write the calculation in the block's program under `engine\blocks\`; the default value of the
   switch must leave the existing countries unchanged.
5. Run the regression tests (both goldens must stay identical), add a hand-calculated test case
   for the new rule, and write the `CHANGELOG.md` entry.

## 7. Freeze a golden baseline for the country (optional, recommended)

Once the results are accepted: a scenario under `tests\golden\`, its own copy of the rules,
`python tests\golden\freeze_inputs.py <scenario>` to copy its inputs into the project, the run's
outputs in `tests\golden\<XXX>\`, and the checksums in `tests\golden\MANIFEST.md`. Choose a
sample that runs in about ten minutes.
