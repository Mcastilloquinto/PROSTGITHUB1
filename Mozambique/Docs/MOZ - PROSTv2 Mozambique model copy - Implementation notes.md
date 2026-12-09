# PROSTv2 for Mozambique: what was built and how it was checked

10 November 2026. Implements `MOZ - PROSTv2 generalisation - Design proposal.md` (civil scheme with survivors; no military), with the decisions you gave on the open questions.

## Files

| File | What it is |
|---|---|
| `1 - PROSTv2 - Build projection database - MOZ.do` | **Mozambique copy of the model.** Every change is tagged `MOZ:`; with Mexico's parameter values the new code is switched off |
| `1 - PROSTv2 - Build projection database.do` | Master copy. Only change: the closed-workforce option (`labor_market_mode`, default 1 = Mexico) |
| `1 - PROSTv2 - Build projection database - BASELINE.do` | Untouched copy of the master as of 3 November, for the Mexico backtest |
| `00 - Generate synthetic baseyear from aggregates - MOZ.do` | Mozambique base-year contributors (below) |
| `00 - Generate synthetic baseyear from aggregates.do` | Mexico generator, restored to its original logic |
| `03 - ...affiliation rates.do`, `05 - ...life cycle wage growth profiles.do` | Pre-processing steps, adapted (below) |
| `Input/db_parameters_MOZ.xlsx` | DB rules by year: `policy`, `accrual`, `min_pension`, `max_pension`, `indexation`, `wage_units`, `survivor`, `legend` |
| `Input/dc_parameters_MOZ.xlsx` | Mexican DC workbook with every rate set to 0 (no DC scheme; the model reads the sheets anyway) |
| `Input/wage_growth_MOZ.csv`, `Input/gdp_assumptions_MOZ.csv` | Inflation, real wage growth and GDP from the policy note |
| `Input/workforce_assumptions_MOZ.csv` | Workforce growth: half the population growth (1.51% in 2025 to 0.44% in 2080) |
| `Input/Defaults/retirement/retirement_rates_MOZ.csv` | INPS retirement rates by year, sex and age |
| `Input/Defaults/...` | MOZ population, mortality, life expectancy, GDP and historical population, copied from `Generic` |
| `Input/synthetic_affiliates_MOZ_100pct_sample_annualized.dta` | Base-year contributors for the model (`..._10pct_...` = 10% version for quick runs) |
| `Input/Defaults/lifecycle wages/lifecycle_wages_MOZ_cage.ster`, `Input/Defaults/affiliation/affiliation_MOZ_10_SYNTHETIC_DATA_10pct.csv` | Outputs of steps 05 and 03 |
| `09 - Pre-processing - Estimate survivor pension parameters.do` | New step: survivor claim rate from the pensioner and contributor stocks (below) |
| `Input/Defaults/survivors/survivor_parameters_MOZ.csv`, `..._by_year.csv` | Output of step 09, read by the model (`db_survivor_data`) |

## Parameter names
Every parameter of the DB scheme starts with `db_`, and every DC parameter with `dc_`:
- **Workbook sheets.** Columns are named without the prefix (the workbook already says DB or DC), and the loader adds it: column `retage_male` gives `db_retage_male_<year>`, then `db_retage_male` in the year's loop. That was already the rule in the master copy.
- **Length limit.** A Stata local name has at most 31 characters, so a column name can have at most 23 (`db_` + name + `_2024`). The employer rate actually paid is therefore the column `contrib_rate_er_paid` (local `db_contrib_rate_er_paid`).
- **Renamed in the MOZ copy:**

| Old | New | What it is |
|---|---|---|
| `ref_wage_n`, `ref_wage_m`, `ref_wage_type`, `ref_wage_max_n` | `db_ref_wage_n`, `db_ref_wage_m`, `db_ref_wage_type`, `db_ref_wage_max_n` | Pensionable wage. The year's N from the policy sheet is now `db_ref_wage_n_cur` |
| `survivor_mode` | `db_survivor_mode` | Survivor pensions on/off |
| `surv_*`, `spouse_age_gap`, `child_end_age` (sheet and locals) | sheet `surv_*`, `surv_spouse_gap`, `surv_child_end_age`; locals `db_surv_*` | Survivor rules |
| `alpha1`-`alpha3` (year locals) | `db_alpha1`-`db_alpha3` | Pension indexation |
| `pen_pay_periods` | `db_pay_periods` | Payments a year in the pensioner loop |
| `er_rate_paid` (column) | `contrib_rate_er_paid` | Employer rate actually paid |
| `option_right` | `dc_option_right` | DB members may take the DC pension |

- **Unchanged, because they apply to both schemes:** `retirement_rule` and the other retirement switches, `too_old_to_retire`, `max_eligibility_age`, `retire_no_hope`, `drop_zero_pensions`, `index_in_start_year` (it indexes DB and DC pensions) and `index_thresholds`.
- **Master copy.** Not renamed, so the Mexican set-up keeps working as is. The MOZ copy is meant to replace it after the Mexico backtest.

## Your decisions, and where they are implemented

| Decision | Implementation |
|---|---|
| Retirement age raised from 60 to 65 | `policy`: normal age 60 in 2024-25 (2021 law), 65 from 2026. Rates (rule 3): 2025 = 2021-law rates (90-98% at 60-64), from 2026 = April 2026 law rates at 60-64; 100% at 65; everyone still working leaves at 65 (`too_old_to_retire`) |
| Early retirement at any age with 35 years | `policy.early_service_years = 35`; eligibility and the "can retire" flag accept 35 years of service at any age. Before 65 there is no other route |
| No contributions after 35 years of service | `policy.contrib_stop_service = 35`; the financing report counts contributions only for months below 35 years of service |
| Survivor pensions are gross | Benefit values of the pensioner file are used as they are |
| 50% for a single survivor, 70% shared by several | `survivor` sheet: `surv_pct_single = 0.5`, `surv_pct_multi = 0.7` split equally among `surv_multi_n` survivors (spouse + children) |
| Imputed genders of the 2022-23 recruits | The contributor prep imputes them (`missing_treatment = 2`) and the generator keeps every record |
| Microdata age table | The generator no longer matches the DGR age table |

## The base-year contributors

`00 - Generate synthetic baseyear from aggregates - MOZ.do`:
- Every Ministry record (500,897) is kept with weight >= 1.
- The 25,749 workers without records are filled by draws (with replacement), following the INPS note:
  - Maputo city (3,070), Beira and Nampula (3,684) and public enterprises (3,350) come from the Ministry records;
  - 8 provincial capitals (5,704) come from Matola (709 usable records);
  - 13 non-capital cities (4,836) come from Dondo (357);
  - 29 villages (5,104) come from Boane (175);
  - 1 more from the Ministry records closes the gap to 526,646.
- The 2022 municipal records are moved to 2024:
  - **age:** recomputed for 2024;
  - **service:** to December 2024, with admission dates parsed from mixed formats;
  - **salary:** given the 2024 salary of the same rank among direct public workers (2022 `PS_Contributors.dta` against the 2024 Ministry file), floored at MZN 8,758.
- Output: 502,138 rows with weights 1-43, summing to 526,646. Every group matches its target exactly.
- The reported Table 5 and DGR tables are shown only for comparison. They cover the records with a known sex, so the full file differs (many young recruits at entry salaries).

## Model changes (Mozambique copy)

| Memo item | What the code does | Parameter |
|---|---|---|
| 2.1 Closed workforce | No job exits or re-entries; everyone works 12 months; each year hires bring the workforce to the target (growth path, a headcount, or a replacement ratio); hires have the age-sex-decile profile of step 03's entrants. The job-transition models are not loaded | `labor_market_mode = 2`, `workforce_assumptions_MOZ.csv` |
| 2.2 Retirement rates by year, sex and age | Rule 3: table lookup for eligible affiliates (ages under 50: none; above 65: the age-65 rate) | `retirement_rule = 3`, `retirement_rates_MOZ.csv` |
| 2.2 Forced exit age by year | Read from the `policy` sheet (65) instead of a fixed local | `too_old_to_retire` column |
| | Members who cannot reach 15 years are no longer retired early: they work to 65 and leave without a pension | `retire_no_hope = 0` |
| | Leaving without a pension or lump sum no longer creates a pensioner with a zero pension | `drop_zero_pensions = 1` |
| 2.3 Pensionable wage | Exact average of the last N annual wages, N from the `policy` sheet: 1 (2024-25), 2 (2026), 5 (2027+) | `ref_wage_type = 4`, `ref_wage_n` column |
| 2.4 DB formula | `accrual` row: 15/35 at 15 years + 1/35 per extra year, capped at 100%, no early penalty | `accrual` sheet |
| 2.4 Accrual reform by service period | Optional: service from a reform year accrues at a new rate (empty = none). Not used in the baseline and not yet tested | `accrual_reform_year`, `accrual_rate_post` |
| 2.5 Pay periods | 13 payments a year in the implicit tax and the financing report | `pay_periods` column |
| 2.6 Financing | New output `1_PROSTv2-<simname>-Financing.csv`, by year: contributors, wage bill, contributing wage bill, employee and employer contributions (legal 7% and paid 1.4% / 3.8% / 3%), pension spending by type, administration (2% of contributions), balance, Treasury transfer, all also in % of GDP | `contribution_rate_ee/er`, `er_rate_paid`, `admin_cost_share`, `gdp_fin_data` |
| 2.8 Wage growth by age | `lifecycle_wages_MOZ_cage` from the 2024 snapshot (step 05) | |
| 2.10 No DC scheme | `dc_year_start = 9999`, `option_right = 0`, zero-rate DC workbook | |
| 2.11 Default inputs | MOZ population, mortality, life expectancy, GDP copied | |
| 3 Survivors | Deaths of old-age pensioners (paid from the next year) and of active members with 15+ years (the pension accrued at death) create survivor pensions: probability `surv_claim_rate` (0.4); of those, `surv_multi_share` (0.3) leave `surv_multi_n` (2) survivors sharing 70%, the others one survivor at 50%. Spouse of the opposite sex, 5 years younger than a husband; children aged 0-17, paid until 18. Base-year survivors are counted as survivors (status 4) | `survivor_mode = 2`, `survivor` sheet |

Not implemented:
- **Scenarios:** the `scenario` column (2.7); use a copy of `db_parameters_MOZ.xlsx` per scenario instead.
- **Parameter loading:** automatic reading of every parameter column (2.9).
- **Pension starts:** the pensioner start-year lag.
- **Disability:** not modelled.

The survivor parameters are rough calibrations to the observed inflow (2,000-3,500 new survivor pensions a year); check them against INPS data.

## Fixes from the external code review (10 November 2026)
Applied to `Generic/1 - PROSTv2 - Build projection database - ANNUAL DATA VERY LOW.do`, the master and the MOZ copy. The originals are kept in the session scratchpad (`pre_review_fix`).

| # | Fix |
|---|---|
| 1 | Service gap after Stage 5 uses the variable `db_min_service_req` (the local did not exist, so the gap was 0 for every DB member) |
| 2 | DC maximum pension grows from itself, not from the DB maximum |
| 3 | DB annuity factor with a positive exponent (it was negative: -26.9 instead of 14.9 at 3% over 20 years) |
| 4 / 9 | New `dc_early_minpen_mult` (default 0): between the early and normal DC age only the minimum contributions are needed (Mexico, LSS art. 154); m > 0 also requires an annuity of at least m x the minimum pension (1.3 = art. 158) |
| 5 | Last year's average wage is taken after the aggregate adjustment (growth used to zigzag: 16% / 9% against a 13% target in the MOZ run) |
| 6 / 12 | The wage table for drawn wages is the base-year table on the full decile x sex x age-group grid, grown each year with wage growth. It used to be re-averaged from the values each person carried, which mixed age groups and left missing wages (97 in the MOZ 2080 file) |
| 7 | `yob = baseyear - age` when the data year is relabelled to the base year |
| 8 | New pensioners and survivor records get an age group in their first year |
| 10 | New affiliates are not aged in the year they enter (every hire was a year too old) |
| 11 | Base-year pensioners enter the loop at the first projection year and one year older, so they get that year's mortality at the right age (they ran a year behind for the whole projection) |
| 13 | Base-year `spell_length` on the step 04 definition: 0 for people not working, 0 after a partial year or in a first full year, and the base file's own value for full-year workers continuing a spell. The base value (run of months worked, from `01 - Generate baseyear dataset`) matches step 04: mean 95 against 91 months, close in every service band. The code had replaced it with total service (mean 158) |
| 14 | `00 - Convert synthetic baseyear from monthly to annual.do` (Generic and Mozambique): non-contributors are ranked by their reference wage instead of a value copied from the previous person. The model does not use `wage_decile_age_sex` from the base file, so projections are not affected; the annualized files were not regenerated |

Fixes 1, 3, 4, 5, 6/12, 10, 11 and 13 change the Mexican results, so the 3 November baseline no longer reproduces the master.

Checks after the fixes:
- **Generic file:** runs 2 years without errors. The other Generic build variants (`ANNUAL DATA.do`, `... v2.do`, `June 27.do`, the plain one) were not changed.
- **Mexico (master, 4 years):** runs without errors.
  - **Wage growth:** follows the target (2026: +5.3% against 5.35%; it was -7.5%).
  - **2025 retirements:** 780,000 instead of 549,000. That comes from fix 1: with `retire_no_hope = 1`, about 239,000 DB members aged 65-74 who cannot reach the minimum service now leave in 2025 with a lump sum, instead of waiting until 75. It is a one-off catch-up of the stock; later years are 548,000-671,000.
  - **Pensioner deaths:** 230,000 instead of 211,000 in 2025 (fix 11).
- **Mozambique (MOZ copy, 56 years, 10% file):** runs without errors.
  - **Wage growth:** equals the target every year; it used to swing between 9% and 16% around 13%.
  - **Missing wages:** none (97 before).
  - **Hires:** birth year is consistent with age.
  - **Old-age pensioners:** 199,700 in 2080 instead of 206,400 (fix 11).
  - **Balance:** -0.11% of GDP in 2030, -0.74% in 2050 and -0.39% in 2080 (was -0.10, -0.69 and -0.33). The wage bill had been slightly overstated by the zigzag.

## Problems found in the master copy along the way
1. **Accrual year overwrites the policy year (fixed in the MOZ copy only).** The accrual-sheet loader stores its last year in the same local as the policy sheet (`db_policy_max_year`). With policy rows for 2024-27 and one accrual row, every year would use the 2024 policy (retirement age 60 forever). This is harmless for Mexico, where both sheets have 2024 only. The MOZ copy uses a separate `db_accrual_max_year`.
2. **Closed workforce needed a labour-market stand-in (fixed in both copies).** Step 2 always merges the labour-market assumptions, so `labor_market_mode = 2` now creates a stand-in (employment rate 1, no turnover).
3. **Label clashes (fixed in the MOZ copy).** `label define ..., add` fails when the input files already carry the label (the MOZ pensioner file has `gender_LAB`); the MOZ copy uses `modify`.
4. **Long local names.** Stata local names are limited to 31 characters, so the employer-rate column is `er_rate_paid`.

## Checks
- **Mexico backtest.** The master copy with the closed-workforce option (default mode 1) and the untouched baseline were run for 2 years on the Mexican 1% inputs with the same seed. All reporting CSVs are byte-identical and the person-level affiliate and pensioner files are identical. The stand-in added afterwards sits inside the mode-2 branch.
- **Mozambique, 3 years (10% file).** Runs end to end; outputs written.
  - **Contributors:** 531,020 (2025) -> 547,110 (2027), on the growth path.
  - **New retirees:** 20,350 in 2025 (2021-law rates, mostly aged 60-65), 230 in 2026 and 530 in 2027 (only 35-year early retirements, as people reach 65 later).
  - **Eligibility:** no retiree below the normal age with fewer than 35 years, and none with fewer than 15 years.
  - **New survivor pensions:** about 1,000 (2025, active deaths only), then 3,200 and 3,050 a year.
  - **Finances:** contributions MZN 19.5 billion (2025: employee 12.7, employer 6.9 at 3.8%); spending 25.5 billion (1.69% of GDP); deficit 0.42% of GDP. Spending roughly doubles in 2025 because the 2021-law rates retire most workers aged 60+ in that year.
- **Mozambique, 56 years (10% file, about 6 minutes).**
  - **First attempt:** stopped in 2071. In the closed workforce the wage kept for leavers (`wage_ref`) was never set, so once every retiree was a post-2025 hire the wage decile at retirement had no data. Fixed in both copies: in mode 2, `wage_ref` = the current wage each year. Mexico (mode 1) is unaffected.
  - **Second attempt:** runs to 2080.

| Year | Contributors | Old-age pensioners | Survivor pensions | Revenue % GDP | Spending % GDP | Balance % GDP |
|---|---|---|---|---|---|---|
| 2025 | 530,850 | 59,037 | 30,700 | 1.29 | 1.69 | -0.42 |
| 2030 | 570,440 | 47,224 | | | 1.30 | -0.14 |
| 2040 | 647,750 | 60,903 | | | 1.00 | -0.14 |
| 2050 | 719,830 | 132,225 | | 0.69 | 1.43 | -0.75 |
| 2060 | 784,930 | 203,857 | | | 1.31 | -0.71 |
| 2080 | 882,630 | 206,371 | | 0.37 | 0.72 | -0.37 |

  - **Retirements:** 20,290 in 2025 (2021-law rates), then few until about 2030 because most workers aged 60+ retired in 2025; 6,950 in 2040, 16,500 a year from 2050. From 2030, the median retirement age is 65; 44% retire earlier with 35 years of service; nobody retires with fewer than 15 years.
  - **New survivor pensions:** 3,200 a year in 2026-2030, rising to about 10,000 in 2080 as the pensioner stock grows.
  - **Share of GDP:** revenue and spending fall over time because GDP grows much faster than the public wage bill under the policy-note assumptions (real GDP growth of 10-12% in 2030-35 with LNG, 5% later, against 2-6% real wage growth and a workforce growing at 1.5% falling to 0.4%).
- **After the renaming and step 09 (10% file, 56 years).**
  - **Runs end to end.**
  - **Unchanged:** contributors, old-age pensioners and their spending are identical to the run above. The only change is the claim rate, 0.24 (estimated) instead of 0.4.
  - **Survivor pensions in payment:** 32,300 in 2030 and 59,900 in 2080, against 38,000 and 99,500 before.
  - **Balance:** -0.10% of GDP in 2030, -0.69% in 2050 and -0.33% in 2080.
  - **Inflow too low:** the new-survivor inflow is now below the 2,000-3,700 a year in the data. Step 09 counts deaths with the population mortality rates, and those probably overstate pensioner deaths. The claim rate is therefore a lower bound; check it against INPS data.
- **Step 09 (survivor parameters).**
  - **Data:** 2021-23 start years; 9,287 new survivor pensions against 29,700 deaths (23,900 pensioners, 5,900 active members), so 0.31 pensions per death.
  - **Claim rate:** 0.31 / (0.7 + 0.3 x 2) = 0.24.
  - **Multi-survivor share:** cannot be estimated from the amounts. Survivor pensions average 63% of the deceased's pension, above the 50% a single survivor gets, so the deceased with survivors had larger pensions than the average deceased. It stays at 0.3 from the sheet.
  - **Children:** only 0.1% of new survivor pensions go to children, against the sheet's assumption that 30% of deaths leave a spouse and a child. Consider `surv_multi_share` near 0, or one record per death.
  - **Spouse gap:** not identifiable (the raw estimate is 15 years), so the sheet's 5 is kept.
- **One survivor pension per death (user, 10 Nov).**
  - **Assumption:** each death gives one pension to the spouse, with or without children, never to children only. It pays 50% with one dependant and 70% with several.
  - **Workbook:** `surv_multi_n = 1`, so the model's multi-survivor record is one spouse pension at 70%.
  - **Step 09:** the mean survivor pension is 63% of the deceased's pension, so the share at 70% is (0.629 - 0.5) / 0.2 = 64%. The claim rate equals survivor pensions per death, 0.31.
  - **Sensitivity:** the share depends on the mix of deceased pensioners (pension about MZN 12,000) and deceased active members (accrued pension about 35,000).
  - **56-year run:** about the same number of survivor pensions as before (the previous parameters also gave 0.31 records per death), but survivor spending is about 45% higher (MZN 53.7 bn in 2050 instead of 36.9 bn). Pensions are now 70% for life instead of 35% shares, part of them to children until 18. Balance -0.79% of GDP in 2050 (was -0.74%).
  - **Simplification:** the 70% is kept for the spouse's life, even after the children reach 18.
- **Pensioner birth-date fix (user, 10 Nov).**
  - **Problem:** two fill-in rules in the raw file gave 4,919 pensioners default birth dates aged 80+. Rule A is the approval date minus exactly 29,930 days; rule B is 21 January of the fixation year minus 80.
  - **Fix:** `00001 - MOZ - Clean pensioner Data.do` now flags them (`flag_dob_default`) and imputes the age at pension start from valid records (`flag_dob_imputed`). Pensioners over 95 fall from 3,192 to 504.
  - **Step 09:** re-run with the 95 cap kept. Claim rate 0.46 (was 0.31); share at 70% 0.51 (was 0.64).
  - **Documentation:** all prep assumptions are in `MOZ - Base-year data preparation - Contributors and pensioners.md`.
  - **56-year run (10%):** 1,350 more old-age pensioners in 2025 (60,060 against 58,710), because fewer die in the first years. Survivor pensions in 2050: 64,200 (was 46,300). Survivor spending in 2050: MZN 73.6 bn (was 53.7 bn). Balance: -0.45% / -0.86% / -0.47% of GDP in 2025 / 2050 / 2080 (was -0.42% / -0.79% / -0.43%).
- **Starting wages of new affiliates (user, 11 Nov; MOZ copy, master and Generic `ANNUAL DATA VERY LOW`).**
  - **Problem:** a new affiliate's decile is drawn uniformly (1-10), and the wage was drawn from that decile of ALL affiliates of the same sex and age group. Recent entrants are spread very unevenly over the stock's deciles (Mexico: almost none in decile 1, 1-3% in deciles 9-10), so entrants got the pay of the stock.
  - **Fix:**
    - Step 05 builds `entrant_wages_<country>.csv` in `Input/Defaults/lifecycle wages`. It holds the wages of recent entrants in the base-year file (affiliated 24 months or less, working) by sex x 5-year age group (15-60) x decile within the cell. Thin cells (under 100 records) borrow from both sexes, then from younger age groups. `run_lifecycle = 0` builds only this table.
    - The engine still draws the decile uniformly, but takes the wage from that decile of the entrant table (`entrant_wage_data`; "" = old behaviour). The table grows with the user's aggregate wage growth (`wstats_index`).
  - **Entrant wage against all workers of the same sex and age, base year:**
    - Mexico: 0.99 at ages 15-19, about 0.55 at 30-50.
    - Mozambique: about 1.0 at ages 20-29, 0.45-0.75 at 35+.
  - **Mexico (4 years):** entrants earn 56% of the average wage, against 76% before. Medians by decile are 7,200 to 24,200, against 6,500 to 49,500 before. Contributors, retirements and the average wage are unchanged: the engine rescales all wages to the target growth.
  - **Mozambique (56 years, 10%):**
    - Before, the age-wage profile flattened over time. Workers in their 20s and 60s both earned the average wage by 2080, against about 3 times as much for workers in their 60s in the base year.
    - Now the profile keeps its shape: 0.63 to 1.43 times the average wage by 2080.
    - Final wages, and so pensions, are higher: the average old-age pension stays at about 1.05 times the average wage (base year 1.02) instead of falling to 0.75.
    - Old-age spending is +27% in 2050 and +41% in 2080. Balance -1.30% / -0.83% of GDP in 2050 / 2080, against -0.86% / -0.47%.
- **Mortality tables by age reached (user, 11 Nov).**
  - **Problem:** WPP rates were built as deaths at completed age x / 1 January population at age x, a rate centred on exact age x + 0.5. The model and steps 07/09 look them up by age reached in the year (`year - yob`), whose mean exact age is x. So every rate was half a year too old.
  - **Fix:** in all three `Format ... Mortality Data.do` programs (Generic `Input/Defaults/mortality`, `mortality_obs`, `life-expectancy`), q(x, t) = 0.5 [D(x-1)/P(x-1) + D(x)/P(x)]. Ages 0-1 are unchanged. Averaging the rates was preferred to a 50/50 split of each square's deaths, which mixed cohort size into the rate (7-14% drops at 75-90 for MEX/MOZ).
  - **Tables regenerated:** all countries in Generic; MEX and MOZ copied to `Mozambique/Input/Defaults`. Old tables are backed up in the session scratchpad. Rates fall 2-4% at ages 30-50 and 4-5% at 60-95. Age 2 rises 15-30%, because the age-1 rate enters its average.
  - **Step 09:** claim rate 0.49 (was 0.46), share at 70% 0.48 (was 0.51).
  - **Mexico (4 years):** affiliate deaths -3 to -4%, pensioner deaths -1 to -6% a year, contributors +0.2% by 2028.
  - **Mozambique (56 years, 10%):** old-age pensioners in 2080 207,600 (was 201,300), survivors 92,600 (was 86,400). Balance -1.35% / -0.87% of GDP in 2050 / 2080 (was -1.30% / -0.83%).
  - **Steps 07/08 re-run (11 Nov):** the Mexico "AGE ONLY" pair in Generic (the one the Mexico engines use). The retirement probabilities change by at most 0.004%, because mortality only enters through the survival correction. The new `retirement_model_MEX_ANNUAL_DATA_VERY_LOW_AGE_ONLY.ster` is copied to `Mozambique/Input/Defaults/transitions`. The Mozambique-folder 07/08 are path copies without the Mexico inputs, and Mozambique uses the INPS rate table, so they were not run. Other 07/08 variants (covariates, pensioner database) were not re-run.
- **Retirement rule 3 by years from the retirement age; too old = 75 (user, 11 Nov).**
  - **Table:** `retirement_rates_MOZ.csv` is now keyed by `years_from_retage` (age minus the normal retirement age of the year and sex; 2025: 60, from 2026: 65) instead of age, so the rates move with the retirement age in a reform scenario. With the current ages each person gets the same rate as before. The engine still accepts a table by `age`.
  - **Eligibility:** the rates apply only to affiliates eligible for a pension (`pension_elig`, `retirement_age`), as before. Below 65 that means 35 years of service.
  - **Too old:** `too_old_to_retire` = 75 in every policy year (was 65), in the workbook and the legend. Affiliates without 15 years of service at 65 now keep working until they qualify or reach 75.
  - **56-year run (10%):** almost no change. 1,260 people aged 65-74 are still working in 2080 (690 of them with less than 15 years of service). Balance -1.34% / -0.87% of GDP in 2050 / 2080 (was -1.35% / -0.87%).
- **Survivor sheet holds only policy (user, 11 Nov).**
  - **Removed from the sheet:** `surv_claim_rate` and `surv_multi_share` (estimated by step 09, read from `survivor_parameters_MOZ.csv`), and `surv_multi_n` and `surv_spouse_gap` (now user inputs `db_surv_multi_n` = 1 and `db_surv_spouse_gap` = 5 in the engine). Overrides for the estimates: `db_surv_claim_rate_user`, `db_surv_multi_share_user` (blank = step 09). Other new user inputs: `db_surv_children` (2) and `db_surv_student_share` (0).
  - **New policy columns (blank = rule off):**
    - `surv_pct_child`: per-child share instead of the flat 70%.
    - `surv_family_cap`: cap on the family total, 1 = 100% of the deceased's pension.
    - `surv_spouse_min_age` / `surv_spouse_temp_years`: a temporary pension for spouses younger than the threshold at the death.
    - `surv_child_student_age`: end age for children in education.
    - `surv_grant_flag` / `surv_grant_months`: lump-sum death grant of N monthly pensions, in the new Financing column `spend_death_grant`.
  - **Mozambique values:** they keep the 50% / 70% rule: cap 1, all new rules off, child end age 18. Values for the cap, temporary pensions, students and the death grant need confirming with INPS.
  - **Step 09:** reads only the legal shares; `surv_multi_n` / `surv_children` are its own user inputs, written to the output; the engine warns if its values differ. It always writes the multi share (estimated, or `surv_multi_share_default`). Results unchanged: claim 0.486, share 0.475.
  - **Feature test (all rules on: per-child 20% x 2, cap 80%, spouses under 35 paid 5 years, 30% of children to 25, grant 3 months, 3 records per family):**
    - Records end on time: no child past its end age, no temporary spouse past its end year.
    - Death grants cost about 0.02-0.03% of GDP a year.
    - Survivor records double, because children are separate records, but spending rises only 6-12% under the cap.
- **Synthetic pensioners (user, 11 Nov).**
  - **Generator:** `00 - Generate synthetic pensioners from aggregates.do` has a total-headcount mode (country MOZ). It samples `MOZ_2024_Pensioners.dta` to `target_total` (80,008, new sheet `pensioners` in `MOZ_2024_Data_Aggregates.xlsx`) with a systematic draw.
    - Every record gets floor or ceil of n/75,070 copies, so all records are in any sample of 75,070 rows or more (at 100%: 70,132 once, 4,938 twice).
    - Each row has weight 80,008 / n. Benefits are not rescaled: MZN 13.80 bn a year against 13.41 bn reported.
    - The Mexico cell mode now uses the same draw, which fixes the old expand-and-trim that could leave records out; the Mexico file was not regenerated.
  - **Engine:** the model now reads `synthetic_pensioners_MOZ_100pct_sample.dta`.
  - **56-year run:** pensioners +4.5% in 2025 (62,900 old-age, 33,400 survivors). Balance -0.51% of GDP in 2025 (was -0.45%), -0.25% in 2030 (was -0.21%). The difference has gone by 2050 (-1.34%) and 2080 (-0.86%).
- **Synthetic pensioners: spending target and one engine for all countries (user, 11 Nov).**
  - **Targets:** the generator reads targets into one long table: cells, `target_num`, `target_pen` (mean monthly benefit). There are two readers: `cells_dta` (MEX, age x sex x type) and `total_xlsx` (MOZ: `target_total`, `target_spending`, `pay_periods` on the `pensioners` sheet).
  - **Draw:** each cell gets n = target x fraction rows, weight target / n. A systematic draw runs over the records sorted by type, sex and benefit; with `cover_all` every record is kept when n >= its records.
  - **Benefits:** `benefit_method` "sample" (MOZ) tilts the draws on the log benefit so that the cell mean hits the target: the top-ups only when n >= records, the whole draw otherwise. `exact_spending` then removes the sampling error (factor 1.0002 at 100%, 0.9965 at 10%). "rescale" (MEX) rescales benefits to the cell means as before.
  - **Mexico 1% file replaced (user, 11 Nov):** `synthetic_pensioners_1pct_sample.dta` in both `Generic/Input` and `Mozambique/Input`; the old file is backed up in the session scratchpad. Same 46,455 rows, but the weights now sum to the target (4.61m) instead of 4.65m, because small cells are no longer counted at weight 100. The weights vary by cell; the engines keep them, since the affiliate file is pre-sampled.
    - Master (4 years): pensioners -31,600 in 2025 (5.39m), -6,000 in 2028; pension total -0.5% in 2025, -0.03% in 2028.
    - Generic (2 years): runs clean.
  - **Mozambique 56-year run:** 2025 spending MZN 26.36 bn (was 26.78 bn). Balance -0.48% / -0.21% / -1.33% / -0.86% of GDP in 2025 / 2030 / 2050 / 2080 (was -0.51% / -0.25% / -1.34% / -0.86%).
- **Full run (100% file, 56 years, 11 Nov):** `Output/1_PROSTv2-MOZ_Baseline-*` (39 minutes).
  - **Balance, % of GDP:**

    | 2025 | 2030 | 2035 | 2040 | 2050 | 2060 | 2070 | 2080 |
    |---|---|---|---|---|---|---|---|
    | -0.49 | -0.23 | -0.11 | -0.26 | -1.34 | -1.68 | -1.17 | -0.87 |

    The 10% runs are within 0.03 points.
  - **Pensions:** spending MZN 26.5 bn in 2025, peaking at 2.3% of GDP around 2060. Contributors grow from 531,000 to 883,000; old-age pensioners from 62,000 to 207,000.
  - **Sample size label:** the timing profile shows a sample size of 95.3%. It is inferred from the mean weight (1.049, which includes the municipal draws) and is only a label; the weights are used as they are.
- **New Mexico reference run (11 Nov):** the master with its own settings (80 years, 1% files), `Output/1_PROSTv2-MEX_Reference_20261111-*` (58 minutes). It includes all the changes since 3 November (review fixes, spell length, entrant wages, mortality by age reached, the AGE ONLY retirement model, the new pensioner file).
  - Affiliates 59.1m in 2025 and 52.3m in 2104.
  - Pensioners 5.38m in 2025 and 37.6m in 2104.
  - Use it in place of the 3 Nov BASELINE for future backtests.
 Expect roughly ten times the 10% run.

## Charts of the 100% baseline and diagnostics of ended pensions (11 November 2026)
- **Charts without a rerun:** the baseline was run with `output_charts = 0`, so the standard chart data (`chart_stock.dta`, `chart_newret.dta`) do not exist. `1c - PROSTv2 - MOZ charts from run outputs.py` draws the final charts from the saved outputs (Financing, the in-year reporting files and the pensioner file) into `Output/Charts/MOZ_Baseline`. It writes 11 charts as PNG, each with an Excel file of its data. Real values use the CPI in `Input/wage_growth_MOZ.csv` (2025 = 1).
- **Ended pensions kept for diagnostics:** the engine set `pension_benefit` to missing when a pension ended, so the saved pensioner file had no amount for anyone who died. Four new variables in the pensioner output:
  - `pension_benefit_award`: the first monthly benefit in the projection; for base-year pensioners, the base-year amount.
  - `pension_benefit_last`: the last monthly benefit paid; for pensions still in payment, the final-year amount.
  - `pension_end_year`: the last year paid; missing if still in payment.
  - `pension_end_reason`: 1 = death, 2 = child reached the end age, 3 = temporary spouse pension ended.
  The payment variables and all spending results are unchanged. The baseline outputs predate this change; it takes effect from the next run.

## Output charts for any country (12 November 2026)
- **Why:** `output_charts = 1` stopped with `variable pensions_millions2 not found`. The chart script assumed both a DB system (class 1) and a DC system (class 2), as in Mexico. Mozambique has only the DB system.
- **One chart script for every country:** `1b - PROSTv2 - Output charts.do` is the same file in Generic and Mozambique.
  - It draws only the systems and pension types present in the run.
  - Counts are shown in millions or thousands, depending on the size of the scheme.
  - Charts for features the run does not have are skipped with a message: minimum pension, government top-ups, lump sums, a single pension type, no Financing report, no population file, and chart data from older runs.
  - Annual amounts are monthly amounts times the payments a year.
  - A workbook that is open in Excel gives a warning instead of stopping the run.
  - Cells with fewer than 50 pensions or 100 contributors are left off the chart but kept in the Excel file.
- **Arguments:** the run's folders and name, GDP file, system labels, years of the age charts, real GDP growth after the GDP file, wage growth file (cpi), currency name, payments a year, population file, and the retirement age by year (year:age pairs).
  - The MOZ engine passes "MZN", the policy sheet's `pay_periods` (13), `gdp_assumptions_MOZ.csv`, 5% real growth after 2080, and the retirement ages (60, then 65 from 2026).
  - The three Mexico engines pass "pesos" and 12.

| No. | Chart | Data |
|---|---|---|
| 01 | Affiliates, active affiliates and pensioners | Run outputs, chart data |
| 02 | Active affiliates as a share of the working-age population | Run outputs |
| 03 | Old-age pensions in payment by system | Chart data |
| 04 | Old-age pensions by age, gender and system, selected years | Chart data |
| 05 | Average old-age pension by system | Chart data |
| 06 | New retirees by age and system (all, and at the minimum pension) | Chart data |
| 07, 08 | Share of new retirees at the minimum pension, by wage decile; by age and gender | Chart data (minimum pension only) |
| 09 | Total pension payments by system | Chart data |
| 10 | Old-age expenditure by component, % of GDP (only with more than one component) | Chart data, GDP |
| 11, 12 | Government top-ups: per recipient by wage quintile and gender; share and size by wage decile | Chart data (top-ups only) |
| 13 | Share retiring with a lump sum | Chart data (lump sums only) |
| 14 | Retirement outcomes by wage decile | Chart data |
| 15 | Total old-age spending, % of GDP | Chart data, GDP |
| 16 | Average replacement rate of new retirees | Chart data |
| 17 | Pensions in payment by type (old-age, disability, survivor) | Chart data |
| 18 | Spending by type, % of GDP | Chart data, GDP |
| 19 | Average pension by type: nominal, and % of the average contributor wage | Chart data, run outputs |
| 20 | Pensions in payment by age and type, selected years | Chart data |
| 21 | Distribution of new affiliates by age and gender (Report 2025) | Affiliate breakdowns |
| 22 | Population growth: total, and 15-64 (Report 2025) | Population input file |
| 23 | Dependency ratios: old-age and support ratio (left axis), total (right axis) (Report 2025) | Population input file |
| 24 | Population of the country by age group: 0-14, 15-64, 65+ (Report 2025) | Population input file |
| 25 | Length of service by age and gender: contributors; new retirees at retirement (Report 2025) | Affiliate breakdowns, chart data |
| 26 | Average salary of contributors by age and gender (Report 2025) | Affiliate breakdowns |
| 27 | Average old-age pension by age and gender, first and last year, single ages from 50; bar width = share of pensioners (Report 2025) | Chart data |
| 28 | Average survivor pension by age and gender, first and last year, 5-year groups; bar width = share of pensioners (Report 2025) | Chart data |
| 29 | Contributors, beneficiaries, and beneficiaries per contributor (Report 2025) | Run outputs, chart data |
| 30 | Surplus/deficit, % of GDP (Report 2025) | Financing report |
| 31 | Government cost: employer contributions + Treasury transfer, % of GDP (Report 2025) | Financing report |
| 32 | New old-age pensions by year and hiring cohort | Chart data: hiring year |
| 33 | Distribution of the replacement rate of new pensions: percentiles, share at 100% | Chart data |
| 34 | Expected lifetime pension per unit of lifetime contributions, by hiring cohort and gender (members hired in the projection) | Chart data: lifetime contributions, price index |
| 35 | How members leave the active population, by hiring cohort and gender | `chart_exits.dta` |
| 36 | How long survivor pensions last, by age at the start (Kaplan-Meier) | Saved pensioner file |
| 37 | Old-age spending by wage decile at retirement, selected years | Chart data |
| 38 | Pensions in payment in the base year against pensions awarded in the projection | Chart data: award period |
| 39 | Pensions in payment as a share of the population: all pensions / population; old-age pensions / population 65+ | Chart data, population input file |

- **Data the MOZ engine now saves for these charts (12 Nov 2026):**
  - `chart_newret.dta`: `los`, `loa`, `hire_year` and `contrib_real_cum` for each new retiree. `contrib_real_cum` is the member's contributions over the projection at the employee + legal employer rate, in 2025 prices, on the same base as the Financing report.
  - `chart_stock.dta`: `new_pension`, set to 1 for pensions awarded in the projection.
  - `chart_exits.dta`: deaths and retirements of active members by year, gender, hiring year and outcome. The outcomes are died before the minimum service, died with it, retired with a pension, with a lump sum, or with nothing.
  - `chart_prices.dta`: the price index of the run (2025 = 1, from the cpi of the wage growth file).
  - Pensioner output: `pension_age_award`, the age when each pension starts.
  - Charts 32, 34, 35 and 38 need a run made from 12 Nov 2026. Chart 25's retiree panel also needs one.
  - The Mexico engines only save `los` for new retirees. Charts 32, 34, 35 and 38 are skipped for Mexico until those fields are added there.
- **Tests:**
  - `MOZ_T13`, a 10% 76-year run with the new engine (scratchpad), draws every chart that applies to Mozambique. Charts 07, 08 and 11–13 do not apply.
  - The Mexico 1% chart data draws 01–31 and 33, 36 and 37.
  - The chart folders `MOZ_Baseline_Charts` and `MOZ_Baseline_Charts10` were rebuilt under the new numbering, and the old-numbered files were removed. Charts 32, 34, 35 and 38 will appear after the next run.

## Chart revisions (12 November 2026, second round)
- **Every chart title now gives its period** (`y0`-`y1`, the year shown, or the years of the Financing report).
  - Chart 14 says it pools the new retirees of the whole projection.
  - Its lifetime pension now uses the payments a year (pension × payments × life expectancy / (12 × average monthly wage)), with the axis label "Multiples of the annual economy-average wage".
  - Its left-panel legend is stacked so it is no longer cut off.
- **Population charts (22-24, 39):**
  - One fixed age group for all years: the long-run normal retirement age (65), giving 0-14, 15-64 and 65+.
  - Before, the groups followed the retirement age of each year (60 in 2024-2025, then 65), which made the ratios jump in 2026.
  - The titles name the country, and a note says this is the country's population, not the public service.
- **Chart 23 axes** now follow the layout of the Report 2025 chart: old-age dependency and the support ratio on the left axis, total dependency on the right. The report's legend says "(right axis)" for old-age dependency, but its chart data put that series on the left axis.
- **Chart 34** draws only cohorts hired at least 40 years before the end of the projection. For later cohorts, only members with short careers (late joiners) have retired by the end, which pulls the ratio down.
- **Bug in retirement rule 3 (fixed 12 November 2026):**
  - The engine capped the "years from the retirement age" key at the largest key anywhere in the table. That is +5, from the 2025 rows; from 2026 the table ends at 0.
  - Members who first qualify after 65 got keys +1 to +5, which had no rate after 2025, so they did not retire until `too_old_to_retire` (75). These are late joiners (hired at 50-60) who reach 15 years of service after 65: about 0.4% of new pensions.
  - Fix: when the table is loaded, the last rate of each year and sex is carried forward up to the largest key of the table. From 2026 that rate is 100% at 65, so these members retire in the year they qualify.
  - Test (10% run, new old-age pensions 2027-2100): the share awarded at 75 falls from 0.44% to 0.01%. These pensions are now awarded at 66-74. Old-age spending is 0.03-0.04 points of GDP higher in 2030-2040, because these pensions start earlier (10% runs, so part of the difference is sampling noise).

## Retirement age by job category: 65, and 70 for strategic careers (12 November 2026)
- **Rule:** the law passed on 29 April 2026 sets the retirement age at 65 for most public servants. It allows 70 for "careers considered strategic, such as diplomats, university lecturers, doctors, and researchers" ([AIM, 30 April 2026](https://aimnews.org/2026/04/30/parliament-raises-mandatory-retirement-age/)).
  - The article gives no conditions and no entry-into-force date. Magistrates are not mentioned and are kept at 65.
  - An earlier version with yearly extension probabilities (`ext_stay_rate`) and a third category at 75 was replaced on the same day.
- **Parameters (`db_parameters_MOZ.xlsx`):**
  - Sheet `job_categories`: `job_cat`, `job_cat_label`, `retage_max` (the retirement age of the category) and `from_year` (2026). The values are 1 other careers 65, 2 strategic careers 70.
  - Sheet `career_map` gives the category of each of the 247 careers of the Ministry file. 14 careers are strategic, 8,041 staff (2.2%):
    - doctors and dentists ("Médico", "Medicina");
    - university staff ("Docente Universitário", "Assistente Universitário");
    - scientific research;
    - diplomats.
  - Edit the sheet and rerun step 10 to change the list.
  - The workbook before these sheets is kept as `db_parameters_MOZ_backup_20261112.xlsx`.
- **Step 10, `10 - Pre-processing - Impute job category.do`:**
  - **Source:** the Ministry file `Input\RAW\Informacao dos Funcionarios e Agentes do Estado-29.04.2025.xlsx`, which gives career, pay, sex and birth date for 369,201 staff.
  - **Base-year affiliates:** `job_cat` is drawn by sex x age band (<30, 30-39, 40-49, 50-59, 60+) x pay ventile.
    - The ventile limits in meticais come from the ANEXO A wage, because REMUNERACAO is a different pay definition.
    - The files are `synthetic_affiliates_MOZ_10pct_sample_annualized.dta` and `..._100pct_...` (fixed seed); 2.2% of affiliates are strategic.
    - The files before the change are kept as `*_before_jobcat.dta`. If the synthetic files are rebuilt, rerun step 10.
  - **New affiliates (user, 12 Nov 2026):** shares by sex x pay decile, with no age, in `Input\Defaults\careers\job_category_shares_decile_MOZ.csv`.
    - Strategic careers are almost all in the top decile: 18.2% of men and 18.9% of women there, 2.2% in decile 9 and less below.
    - New affiliates draw their decile uniformly, so on average 2.2% of them are strategic.
  - The sex x age x pay table is also saved (`job_category_shares_MOZ.csv`) as a record of the base-year draw.
- **Engine (`job_cat_mode = 1`; 0 = everyone has the normal age of the policy sheet):**
  - **Category:** each affiliate has `job_cat`. New affiliates get one drawn from the sex x decile shares, by their `wage_decile_ref`.
  - **Retirement age:** each year `retage_max` is set from the category. From 2026 the affiliate's own retirement age is the higher of the normal age and `retage_max`.
  - **Rate table:** the retirement-rate table is read from the affiliate's own retirement age (key = age - own retirement age). A strategic-career member therefore:
    - retires before 70 only with 35 years of service (`early_service_years`), at the table's early rates;
    - does not retire on age between 65 and 70;
    - retires at 70 if eligible for a pension.
  - **Others:** members not yet eligible still leave at `too_old_to_retire` (75).
  - **Log:** the log prints the strategic-career affiliates working at or above 65 each year.
- **Test (10%, bug fix included; against the same engine with 65 for everyone):**
  - **Working past 65:** strategic-career affiliates working at 65 or over number 80 in 2030, 510 in 2040, 920 in 2050 and 1,180 in 2099.
  - **Share of affiliates:** strategic careers are 2.4% of active affiliates in 2100, when every affiliate was hired in the projection. That is a little above 2.2%, because these members stay longer.
  - **Age at award** (new old-age pensions 2027-2100): 0.6% at age 70 (against 0.05%) and 1.2% at 66-69 (against 0.3%). The mean age at award is 63.72 against 63.65.
  - **Spending:** old-age spending is 0.04-0.06 points of GDP lower in 2030-2050 (1.69% against 1.75% in 2050), and the balance is 0.03-0.05 points better.
  - **Caveat:** these are high-wage careers, so the effect on spending is larger than their share of pensions. But the 10% runs differ in their random draws, so part of the gap is sampling noise; a 100% run will give a cleaner estimate.
- **Public data on occupation by pay:**
  - The salary table (Lei 5/2022 and Decreto 31/2022: 21 levels of 8,758 to 165,758 MZN) gives pay by level but not the careers at each level, so it cannot place a worker in a career.
  - The Ministry file links career and pay directly and is used instead.

## One file of macro assumptions (16 November 2026)
- **New input `Input/macro_assumptions_MOZ.csv`.** It replaces `wage_growth_MOZ.csv` and `gdp_assumptions_MOZ.csv` in the MOZ engine.
  - Columns: `iso3, year, cpi, real_wage_growth, wage_growth, gdp_real_growth, gdp_lcu_billions, anchor`, all in percent a year except GDP. GDP is in billions of meticais at current prices.
  - Years: 2020-2100.
  - The two old files are left unchanged. The PROSTv2 restructure's golden tests read them and check their checksums.
- **Where the two files conflicted:**
  - **Inflation:** cpi was in both files. The values were the same, but they could drift apart; it is now one column.
  - **End year:** both ended in 2080, but the projection runs to 2100.
    - The Financing report had no GDP shares after 2080.
    - The wage growth held its 2080 values.
    - The chart script grew GDP with its own setting (5% real growth plus the wage file's cpi).
    - The new file runs to 2100 with the 2080 rates: cpi 5.5, real wages 2.0, real GDP 5.0, the same as each part assumed before.
  - **GDP levels and growth rates:** the old GDP file gave both, so they could disagree; they agree today. The engine now checks them (0.05% tolerance) and fills any missing level from the growth rates.
- **Engine (MOZ copy):**
  - The local `macro_data` names the file. It is read once and checked:
    - `wage_growth` must equal `cpi + real_wage_growth`, the engine's convention; otherwise the run stops.
    - The GDP levels must follow the growth rates; otherwise there is a warning.
    - Years after the last row up to the end of the projection get the last row's rates.
  - The file feeds wages, indexation (`pindex_*`), the price index of the chart data, and the GDP of the Financing report and the charts.
  - The values used by the run are saved as `Output/1_PROSTv2-<simname>-Macro-assumptions.csv`. The chart script reads that copy for GDP and cpi.
  - `gdp_shares = 1` turns the GDP shares on (0 = off). The chart setting `chart_gdp_real_growth` is now taken from the file.
  - `1c - PROSTv2 - MOZ charts from run outputs.py` reads the run's copy, or the input file.
- **Test (10%, against the previous run with the same settings):** every output through 2080 is identical. The Financing report now has GDP shares to 2100: old-age spending is 1.00% of GDP in 2090 and 0.88% in 2100.
- **Not changed, a decision for the team: the growth assumptions themselves.**
  - Real GDP grows 10-12% a year in 2030-2035 and 5% from 2040, while real wages grow 2.0-2.5% from 2041. Together with the workforce growth of 1-1.5% a year, the public wage bill falls from 12.8% of GDP in 2025 to 8.3% in 2050 and 2.5% in 2100.
  - This is why contributions fall as a share of GDP. It is not a modelling error; but if the wage bill should stay closer to a constant share of GDP, `real_wage_growth` or `gdp_real_growth` needs changing in this one file.
- **Update (16 November 2026, later):**
  - **`wage_growth` is no longer an input.** The engine computes it and ignores the column if a file still has one. The run's saved copy still shows it.
  - **`real_wage_growth` now equals `gdp_real_growth` from 2024** (user decision). 2020-2023 have no GDP growth and keep 0. The file before the change is kept in the session scratchpad as `macro_assumptions_MOZ_before_20261116.csv`.
  - **Compounding (user, 16 Nov 2026):** nominal wage growth = (1 + cpi) x (1 + real_wage_growth) - 1, the same rule as nominal GDP. Real wage growth for indexation (`pindex_realwage`) is the input rate.
    - With real wages equal to real GDP growth, wages per worker now grow exactly with GDP: 20.85% nominal in 2030, 10.775% from 2041.
    - The first version added the two rates (19.9% in 2030, 10.5% from 2041).
  - **Engine fix for small samples:** the wage decile at retirement (`xtile`) failed when a year had fewer than 10 new retirees (2026 in a 1% run). Such years now use the rank. With 10 or more retirees nothing changes.
  - **1% test files** for quicker test runs: `synthetic_affiliates_MOZ_1pct_sample_annualized.dta` (with `job_cat`) and `synthetic_pensioners_MOZ_1pct_sample.dta`, made with the two "00 - Generate synthetic ..." scripts at `sample_fraction` 0.01.
  - **Effect (1% runs, same seed; old assumptions -> real wages = real GDP):**

    | % of GDP | 2025 | 2050 | 2100 |
    |---|---|---|---|
    | Public wage bill | 12.7 -> 12.9 | 8.2 -> 16.0 | 2.5 -> 19.0 |
    | Contributions | 1.27 -> 1.30 | 0.70 -> 1.36 | 0.22 -> 1.68 |
    | Old-age spending | 1.53 -> 1.54 | 1.64 -> 2.70 | 0.87 -> 5.02 |
    | Balance | -0.53 -> -0.52 | -1.25 -> -1.78 | -0.77 -> -3.93 |

    The wage bill now grows faster than GDP because the workforce also grows by 1-1.5% a year. Pensions are set on these higher wages, so spending rises more than contributions after 2040. The balance is better than before up to about 2040 and worse after.
  - **Effect of compounding instead of adding** (1% runs, adding -> compounding):

    | % of GDP | 2050 | 2100 |
    |---|---|---|
    | Wage bill | 16.0 -> 17.5 | 19.0 -> 23.5 |
    | Contributions | 1.36 -> 1.48 | 1.68 -> 2.08 |
    | Old-age spending | 2.70 -> 2.89 | 5.02 -> 6.06 |
    | Balance | -1.78 -> -1.87 | -3.93 -> -4.69 |

    2025 is unchanged.

## Workforce linked to the population (16 November 2026)
- **Two new optional columns in the workforce file** (`workforce_data`, closed workforce `labor_market_mode = 2`):
  - `wap_share`: the workforce as a percentage of the working-age population, ages `working_age_min`-`working_age_max` (15-64), from the population file. The base-year share is **2.934%** (526,700 / 17.95 million in 2024); the log prints it.
  - `pop_growth_mult`: the workforce grows by this multiple of the growth of the total population (1 = the same growth).
- **Rule used each year:** the first one given for the year, in this order:
  1. `target_headcount`
  2. `wap_share`
  3. `replacement_ratio`
  4. `pop_growth_mult`
  5. `workforce_growth`
- **Blanks and the end of the file:**
  - Within the years of the file, a blank means the rule is not used.
  - After its last year, `workforce_growth`, `wap_share` and `pop_growth_mult` are carried forward; levels and ratios are not.
  - A one-row file, such as `2025,,,,2.934,`, therefore applies the share to every year.
- **Engine log:** the population totals come from the population file (already extended to the end of the projection). The log prints each year's target and the rule that set it.
- **Input file not changed:** `workforce_assumptions_MOZ.csv` keeps only `workforce_growth`, so the baseline is unchanged. The PROSTv2 restructure's golden tests check that file's checksum, so to use the new rules, add the columns to a copy of it and point `workforce_data` at the copy. The engine treats missing columns as blank.
- **Test (1%, real wages = real GDP, compounding):**
  - With no new columns, the outputs are identical to the previous run.
  - Contributors and the share of GDP under each rule:

    | | 2050 | 2100 |
    |---|---|---|
    | Contributors, current file (0.4-1.5% a year) | 719,000 | 965,000 |
    | Contributors, `wap_share` 2.934 | 1,136,000 | 2,015,000 |
    | Contributors, `pop_growth_mult` 1 | 965,000 | 1,601,000 |
    | Old-age spending % of GDP (current / wap / pop) | 2.89 / 3.30 / 3.11 | 6.06 / 11.84 / 9.32 |
    | Balance % of GDP (current / wap / pop) | -1.87 / -1.33 / -1.54 | -4.69 / -8.87 / -6.96 |

  - The working-age population grows faster than the total (3.6% a year in 2025, 2.4% in 2050), so the `wap_share` rule gives the largest workforce.

## Retirement age 65 from the base year (16 November 2026)
- **Why:** with the 2021 age of 60 applied in 2025, the 2025 rate table (90-100% from 60) retired 20,400 staff in 2025. That is 45% of the old-age pensioners in payment, against 2,000-3,900 awards a year in 2013-2023 (pensioner file). Only 240 followed in 2026.
  - About 21,200 contributors (4.2%) are aged 60 or more in 2025: the 2021 age was not enforced. The Ministry career file (April 2025) shows the same ages, so this is not a data error in ANEXO A.
  - Data issues are concentrated in this group, but they do not drive the spike:
    - 12.9% have imputed birth dates (4.8% for others), including raw ages above 70.
    - 35.8% have imputed start dates.
    - 48% have no pension deduction. Of these, 2,826 have fewer than 35 years of service, so the no-contribution-after-35-years rule does not explain them; worth checking with INPS.
- **Change (user):** the April 2026 law is applied from the base year.
  - `db_parameters_MOZ.xlsx`, sheet `policy`: 2024 and 2025 now have `retage_male/female` and `retage_early_male/female` = 65 (were 60). The legend is updated.
  - `Defaults/retirement/retirement_rates_MOZ.csv`: the 2025 rows (keyed for age 60) are replaced by the 2026 rows (keyed for 65, 100% at 65).
  - Originals: `db_parameters_MOZ_before_20261116.xlsx` and `retirement_rates_MOZ_before_20261116.csv`. Both files are pinned by checksum in the PROSTv2 golden manifest; the originals reproduce the golden baseline.
- **Test (1%, before -> after):**
  - New old-age pensions in 2025: 20,400 -> 7,900. The 7,900 are mostly the over-65 backlog (5,200 aged 65-70, at 100%) plus 1,600 aged 61-64 with 35 years of service.
  - Then 2,800-3,700 a year in 2026-2030 (was 400-1,600), in line with history.
  - Old-age pensioners: 63,100 -> 50,200 in 2025.
  - Old-age spending: 1.54% -> 1.00% of GDP in 2025, 1.12% -> 1.07% in 2030. Long-run figures are close: 2.98% against 2.89% in 2050.
- **Still open:**
  - The over-65 backlog still retires in 2025. Calibrate the 2025 rates at keys 0 and above if it should be spread out.
  - Strategic careers: `from_year` in the `job_categories` sheet is now 2025 (was 2026, user 16 Nov 2026), so strategic staff aged 65-69 in 2025 keep working to 70.
