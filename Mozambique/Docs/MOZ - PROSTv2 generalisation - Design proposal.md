# Making PROSTv2 run Mozambique (civil scheme, with survivors) without losing Mexico

Design memo, revised 10 November 2026 for the new contributor data (ANEXO A) and the new synthetic base-year file. Military and ex-combatant pensions are out of scope. No model code was changed and the model has not been run.

Every statement about the model refers to the master copy `Mozambique/1 - PROSTv2 - Build projection database.do` (4,605 lines, unchanged since 3 November) and was re-checked against it; line numbers refer to that file. Statements about data were re-checked against the files in `Mozambique/Input`.

## 0. What changed since the last version, and why

| Topic | Before | Now | Reason |
|---|---|---|---|
| Base-year contributors | 369,201-row extract, service ~90% imputed | `synthetic_affiliates_MOZ_10pct_sample_annualized.dta`: 52,664 persons x weight 10 = 526,640, built from all 500,897 ANEXO A records and matched to the reported tables (total, sex x salary bracket, sex x age group) | New data and new generator |
| Length of service | mostly imputed | 87% observed start dates; Feb-May 2007 registration dates and missing / infeasible dates imputed | `DATA_INICIO_FUNCOES` is usable |
| Weights (old item 2.9.3) | headcount scale-up 1.437 would be read as a 69.6% sample | **Resolved**: the synthetic file has weight 10 = 1/sample fraction, the model's convention; the model reads it as a 10% sample (lines 275-285) and gives new affiliates weight 10. The pensioner file keeps weight 1 and is then not re-sampled (line 3889) | Weights moved out of the prep into the generator |
| Pay periods | 13 payments suspected from pension spending | 13 also confirmed by contributions: the 7% deductions x 13 = 97% of the reported 2024 employee contributions (x 12: 90%) | ANEXO A has the deduction |
| Contributions | everybody contributes | 4.9% of staff have no deduction (38% of those 60+, 65% of those with 35+ years of service) | ANEXO A |
| Wage | one definition | base + seniority + TSU no-loss adjustment (the salary for pensions and contributions; the adjustment grows with the base) | Team confirmation |
| New blockers found | - | new hires would be DC (2.10), no MOZ DC workbook (2.10), survivors load as retirees (3), no MOZ copies of the default inputs (2.11), estimated models loaded unconditionally (2.1, 2.8) | Feasibility check |
| Survivors | design only | design calibrated to the inflow and benefit levels in the pensioner file (section 3) | Pensioner data |
| Military | section 4 | removed | Out of scope |

## 1. The scheme against the model (re-checked)

| Feature | Model (current file) | Mozambique civil scheme | Fit |
|---|---|---|---|
| Time step | Annual rows; months worked (`dens`) from a 12-step Markov chain (Stage 5, lines 2159-2360) | Everyone works all year: `dens = 12` in the synthetic file (except 2024 hires) | Fits |
| Workforce | Affiliates move in and out of work; stock steered by an employment-rate target through a hazard multiplier (lines 2254-2271); new affiliates = population x affiliation rate (Step 1.1, lines 388-453) | Closed public workforce; posts set by policy (grow at half the population growth, or 1-in-3 replacement) | **Gap** (2.1) |
| Retirement | `retirement_rule` 1 (implicit tax) or 2 (estimated age-gender probability, ages clamped to 60-65, line 3310); optional anchor to a share of the eligible (lines 3338-3366) | Rates by age and sex from 50 (0.14%) to 59 (4.95%), drifting 2025-2050, then 90-100% at 60-65; a 2026+ table for the age-65 law | **Gap** (2.2) |
| Eligibility | `min service AND (age >= normal OR age >= early)` (line 3050) | 15 years; 35 years at any age, modelled as early age 50 | Fits |
| DB formula | `standard_rate + late_bonus x max(yos - min_service_req, 0)`, capped at `accrual_max`, early penalty multiplicative (lines 3069-3076); `accrual_rate` unused (line 1460) | 1/35 per year, 15-year minimum, 100% cap, no penalty | Fits one `accrual` row (2.4) |
| Pensionable wage | EWMA with one N for the whole run (lines 239-243, 3012-3019) | last wage (2024-25), 2-year (2026), 5-year (2027+); reform to lifetime average | **Gap** (2.3) |
| Revalorisation, min/max pension | coefficient columns; `min_pension`, `max_pension` sheets | none | Fits (zeros) |
| Indexation | `alpha1/2/3` x CPI, real wage, anchor | wages capped at inflation; modelled as inflation | Fits (`alpha1 = 1`) |
| Pay periods | 12 hard-coded: implicit tax (line 3286) and the GDP shares in `1b - PROSTv2 - Output charts.do` (lines 447-449) | 13 | **Gap** (2.5) |
| Financing | none in the model; `contribution_rate_ee/er` read but used only for lump sums (line 3439) | 7% employee; 7% employer by law, 1.4% (2024), 3.8% (2025), 3% or 7% scenarios; 2% administration; deficit paid by the Treasury | **Gap** (2.6) |
| DC scheme | `dc_year_start = 1997` (line 227): new affiliates who start from that year are DC (lines 1925-1926); `option_right = 1` (line 225) | No DC scheme | **Blocker** (2.10) |
| Survivors | status 4 and `widowed` columns exist; Stage 7 is a TODO (lines 2556-2569); the dead are dropped at year end (line 3763); base-year pensioners all get `status = 2` (line 3910); Stage 14 hard-codes `pension_type = 1` (line 3699) | 70% of the old-age pension; 31,890 survivor pensions in 2024 | **Gap** (section 3) |
| Wage dynamics | estimated models loaded unconditionally: job hazards (lines 576-581), life-cycle wages (line 601) | no estimates | **Blocker** (2.8) |
| Default inputs | `Input/Defaults` holds only the MEX population, mortality, life expectancy and GDP files | MOZ versions exist in `Generic/Input/Defaults` | Copy (2.11) |

## 2. Functionality to add

Design rule: every new feature sits behind a switch whose default reproduces Mexico; a missing column or sheet means the old behaviour.

### 2.1 Closed workforce with a headcount target
- Switch `labor_market_mode`: 1 = current; 2 = closed. Mode 2 skips the hazard models, the anchor and the Markov chain (Stage 5) and sets `dens = 12`, `exiter = reentrant = 0`; wages, ageing and mortality continue.
- **Feasibility note:** Step 1.7 loads `job_exit_model` and `job_entry_model` unconditionally (lines 576-581) and Step 1.1 reads `affiliation_<country>...csv` (line 394). Neither exists for Mozambique, so both must sit inside `if labor_market_mode == 1`.
- Why not `emp_rate = 1`: the target is clamped to 0.9999 (line 2260) and hazards to 0.0001-0.9999 (lines 2270-2271), so people still churn and lose service months, and hiring is not controlled.
- New sheet `workforce` (by year): `target_mode` (1 growth rate, 2 headcount, 3 replacement ratio), `growth_rate`, `target_headcount`, `replacement_ratio`. In Stage 1, `hires = max(target(t) - actives at end of t-1, 0)` (modes 1-2) or `ratio x exits(t-1) + growth` (mode 3). Feasible: the stock at the start of Stage 1 is last year's survivors because retirees and the dead are dropped at the end of each year (lines 3750-3763).
- **Entrant profile (changed):** use the age, sex and salary decile of recent hires in the contributor microdata (starts 2021-2024) instead of the population x affiliation-rate file. Caveat: gender is imputed for 99% of the 2022-2023 recruits, so the entrant sex mix comes from the imputation.
- **Caveat on the base file:** matching the DGR age table lowers the share under 30 from 20.8% (microdata) to 13.5%. Recent recruits are under-represented in the base year and the hiring rule refills them. Check with `use_agegroup = 0` in the generator.

### 2.2 Retirement: add `retirement_rule = 3` (table lookup)
Rule 2 cannot carry the INPS rates. Its ages are clamped to 60-65, its cloglog form cannot give 0.14% at 50 rising to 90-100% at 60-65, and it has no year dimension. Proposal: `retirement_rule = 3` reads a table `gender, age, year, rate` once, joins it on `(gender, age, min(year, last year))`, and applies `retire_on_tax = runiform() < rate & retirement_age == 1 & status == 1 & pension_elig == 1` at the same place as rule 2 (line 3332). Ages above the last row use its rate. `15 - Pre-processing - Estimate retirement hazards from the pensioner database ...do` already names rule 3 and writes a table in this layout (`gender, age, retirement_prob_eligible`), but the main file has no rule-3 branch.

Also needed: `too_old_to_retire` (a local, 75, line 212) set to 65 for Mozambique. Otherwise members aged 65-75 with less than 15 years of service stay employed for up to ten more years. It should come from the `policy` sheet column of the same name, which is not read today.

### 2.3 Pensionable wage that changes with the retirement year
`ref_wage_n` and `ref_wage_type` from the `policy` sheet by year (current locals as default). The EWMA (line 3017) equals the last wage only when N = 1; exact 2- and 5-year and lifetime averages need the `bestwage*` columns or a running sum. Feasible without new data: the base file's `reference_wage` is the current wage, which is the right starting point for 2024-25 retirees.

### 2.4 DB formula mapping (verified) and service vintage
`accrual` row: `min_service_req = 15`, `standard_rate = 0.4286`, `late_bonus = 0.02857`, `accrual_max = 1`, `early_penalty = 0`. At 15 years this gives 42.9%, and at 35 years 100%, as the law requires. For the 2% reform on service from 2027 only, track service before and after the reform year and sum the tiers.

### 2.5 Pay periods
`policy.pay_periods` (default 12; Mozambique 13), used at line 3286 and in `1b` lines 447-449 (pension spending as % of GDP).

### 2.6 Contributions and balance
A `financing` sheet (`employee_rate, employer_rate_legal, employer_rate_paid, collection_rate, admin_cost_share`), computed after the run from the in-year affiliate reporting (contributors x mean wage per cell) and the pensioner reporting. Two data points now inform it:
- the 13-payment total reconciles (97% of reported employee contributions);
- 4.9% of staff pay no contribution, concentrated at 35+ years of service and age 60+. If INPS confirms a rule (for example, no contributions after 35 years of service), add `contrib_stop_service` and/or `contrib_stop_age`. A rule can be applied in the projection; a person-level flag cannot, because the synthetic file carries only the 18 model variables.

### 2.7 Scenarios
An optional `scenario` column on each sheet (base age 60, current-law age 65, government 7%, accrual 2%, lifetime average).

### 2.8 Wage dynamics without Mexican estimates
`lifecycle_model` blank means `relative_wage_growth = 100`. Step 1.8 (line 601) loads it unconditionally and Stage 5 restores it (line 2464), so both need the switch. Wage growth comes from a new `wage_growth_MOZ.csv` (`iso3, year, wage_growth, cpi, real_wage_growth, anchor`, the layout of the MEX file): inflation plus real wage growth from the policy note. Your test of a future-hire wage profile without the TSU adjustment changed little, so no special treatment is proposed.

### 2.9 Housekeeping
1. Auto-read every numeric column of the parameter sheets (the loaders list columns by name, e.g. lines 1084 and 1126).
2. Remove hard-codes: `pension_type`/`pension_id` at Stage 14 (lines 3699-3700); `too_old_to_retire` (2.2).
3. Degenerate density: with `los = loa`, `contribution_density = 1` for everyone and `xtile density_decile` (line 1320) puts everyone in decile 1. This runs, but the conditional density CDF is then trivial; with `labor_market_mode = 2` it is not used.

### 2.10 No DC scheme (new blocker)
`dc_year_start = 1997` (line 227) makes every new hire a DC member (lines 1925-1926), and `option_right = 1` (line 225) compares DB and DC pensions at retirement. For Mozambique: `dc_year_start = 9999`, `option_right = 0`, and a `dc_parameters_MOZ.xlsx` with the same sheets and zero rates, because the DC loader reads ten sheets unconditionally (lines 698-990). Better still, move `dc_year_start` and `option_right` to the parameter workbook so they are per country.

### 2.11 Default inputs for Mozambique (new)
`population_MOZ.csv`, `mortality_MOZ.csv`, `life_expectancy_MOZ.csv` and `gdp_MOZ.csv` exist in `Generic/Input/Defaults/...`. Copy them into `Mozambique/Input/Defaults/...` (the model reads from `homedir\Input\Defaults`, lines 167-170). No new processing is needed.

## 3. Survivor pensions (calibrated to the pensioner data, feasibility checked)

**What the data say** (`MOZ_2024_Pensioners.dta`, your revised prep):
- 31,890 survivor pensions, 77.5% to women, mean benefit 7,998 (old-age 17,132).
- New survivor pensions are about as numerous as new old-age pensions: 2,000-3,500 a year in 2019-2023, against 2,000-2,600. The 2024 figures are partial.
- New survivor pensions average 39% of new old-age pensions (60% of the old-age stock); the policy note uses 46.1%.
- Women's age when the survivor pension starts: median 49 (10th-90th percentile 31-72). Men: median 60, but this is inflated by your prep's fallback `yob = retire_year - 60`; 1,740 survivor pensions start at exactly 60.

**Implication for the design.** Survivor pensions per death are likely above 0.5 and perhaps above 1, with several beneficiaries (spouse and children) sharing 70% of the pension. So the parameters should be "survivor pensions per death" and "share of the pension per record", not one spouse per death:

| `survivor` sheet column | Meaning | Starting value |
|---|---|---|
| `surv_pct` | Total survivor benefit as a share of the deceased's pension | 0.70 (law) |
| `records_per_death` | Survivor pensions created per death of an active member or old-age pensioner (by sex of the deceased) | calibrate so new survivor pensions match about 2,500 a year in the first projection years |
| `pct_per_record` | Share of the deceased's pension paid to each record | calibrate so new survivor pensions average about 39-46% of new old-age pensions |
| `surv_age_dist` | Age of the survivor at the start (by survivor sex), drawn from the empirical distribution of new survivors in the pensioner file | from data (excluding the imputed age-60 heap) |
| `child_end_age` | End of payment for records starting under 25 | 18, or 25 if studying |

**Mechanics and where they go (verified):**
- **Pensioner deaths:** in the pensioner loop, Stage 2 sets `died_flag` (line 4000). The survivor records are written there to `survivors<yr>`, with weight = deceased's weight x `records_per_death`. Stage 1 of the next year appends them alongside `pensioners<yr>` (line 3962), and new IDs are assigned by the existing code (lines 3965-3967).
- **Active-member deaths:** in the affiliate loop, death is drawn in Stage 4 (line 2151). Stage 6 then sets `db_pension_benefit = 0` for the dead (lines 2524-2531), and the dead are dropped at line 3763. The survivor writer must therefore run before Stage 6 and compute the accrued pension from the formula (`reference_wage x min(standard_rate + late_bonus x (yos - 15), 1)` if `yos >= 15`, else no pension). This also matches the law: deaths with under 15 years of service give no survivor pension.
- **Status:** the pensioner stage gives every base-year pensioner `status = 2` (line 3910), so the 31,890 survivors are counted as retirees and `widowed` stays 0. Fix: `status = 4 if pension_type == 3`; new survivor records also get 4.
- **Children:** records starting under 25 carry an end age. In the pensioner loop's Stage 5 (line 4322), set `status = 99` when the age is above it.
- **Indexation and mortality:** reuse the pensioner loop as it is; mortality is by the survivor's own age and sex.
- **Mexico:** `survivor_mode = 0` (default) skips everything above; the random draws sit inside the switch so Mexico's random stream is unchanged.

**Pensioner file fixes needed before any of this:**
- rename `retire_year` to `startyear` (the pensioner loop uses `startyear`, lines 4000 and 4038);
- optionally, a pensioner generator that, like the contributor one, scales the file to the reported 2024 totals: 46,182 old-age, 33,826 survivors (data annex), or 80,008 in all. At 13 payments the file gives old-age MZN 9.62 billion (scaled: 10.29, reported 10.38) and survivors 3.32 billion (scaled: 3.52, reported 3.03). Survivor benefits would be 16% above the reported spending; worth checking with INPS (net vs gross value?).

## 4. Order of work
1. Blockers: 2.10 (no DC), 2.11 (defaults), 2.1 and 2.8 switches around the estimated models, pensioner `startyear`.
2. Civil base case: 2.1 workforce, 2.2 rule 3, 2.5 pay periods, 2.4 mapping.
3. Financing and scenarios: 2.6, 2.7.
4. Survivors: section 3, including the `status = 4` fix.
5. Reforms: 2.3 and the 2.4 tiers.

## 5. Keeping Mexico working (unchanged plan, one addition)
- Freeze a Mexico baseline from the current file (same seed, 1% sample) before any edit; run twice to confirm it reproduces; compare person-level and reporting outputs after each change; keep this as `Backtest/run_backtest.do`.
- Addition: the Mexican synthetic generator (`00 - Generate synthetic baseyear from aggregates.do`) is restored unchanged and kept separate from `00 - Generate synthetic baseyear from aggregates - MOZ.do`. Both produce the same 18 variables in the one-row-per-person layout, so the model reads either through `baseyear_data`.
- Mozambique check: compare with the INPS projections in `Results 7-27-25.xlsx` and `ResultsSept15_2025.xlsx`. Base-year service is now mostly observed, so differences in early retirements reflect the data, not imputation.

## 6. Open questions
1. Who pays no contribution (24,444 staff), and under which rule?
2. Survivor pensions: how many beneficiaries share one deceased's pension, and is the file's value net or gross? (Survivor spending in the file is 16% above the report.)
3. Can the Ministry supply gender for the 2022-2023 recruits? It drives the entrant profile.
4. Which age table is right for the base year: the DGR groups (13.5% under 30) or the microdata (20.8%)?
5. Survivor rate: 70% (pension-system note) or 75% (INPS assumptions)?
6. Early retirement with 35 years at any age: keep the age-50 approximation?
