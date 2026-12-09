# Mozambique public-sector contributors, ANEXO A data: preparation for PROSTv2

> **Superseded (10 Nov 2026):** see `MOZ - Base-year data preparation - Contributors and pensioners.md` for the current assumptions and cleaning steps.

Script: `00000 - MOZ - Clean and combine contributor Data - ANEXO A.do` (Stata 17+, run in Stata 19 MP on 10 November 2026; all 18 hard checks pass). The earlier script for the 369,201-row "Informacao dos Funcionarios..." extract is unchanged.
Input: `Input/RAW/Documento do ANEXO A_7413.xlsx`, 500,897 rows, 8 columns, no ID.

Outputs in `Input/`:

| File | Content |
|---|---|
| `MOZ_2024_Contributors_AnexoA.dta` | Model-ready base-year file: all 500,897 rows, 25 variables |
| `MOZ_2024_Contributors_AnexoA_full.dta` | Same rows with every flag, the raw dates and the pay components |
| `MOZ_2024_Contributors_AnexoA_QC_report.xlsx` | QC table (check, n, %, status) |
| `MOZ_2024_Contributors_AnexoA_prep_log.log` | Full Stata log |

## The file

| Field | Content | Problems |
|---|---|---|
| `DATA_NASCIMENTO` | birth date dd/mm/yyyy | 24,056 missing (4.8%); 510 with years 1-100; 733 outside 1945-2015; 1,230 aged over 70 in 2025 |
| `GENERO` | M / F | 141,415 blank (28.2%) |
| `DATA_INICIO_FUNCOES` | start of duties | 19,443 missing (3.9%); 40,148 on the Feb-May 2007 re-registration; 115 in January 2025; 106 later (to 2052) |
| `VENC_BASE` | base salary | 18 missing |
| `DIUTURNIDADE` | seniority supplement (10%, 20%, 30% or 40% of base) | |
| `AJUSTAMENTO` | no-loss top-up from the 2022 TSU pay and grading reform, so that nobody earned less after regrading; it grows with the base salary | 27,994 records (5.6%); 4,777 above their base salary |
| `SALDO_ACTUAL_PENSIONISTA`, `DESCONTO_APOSENTACAO_7` | 7% contribution due, and the amount deducted | deduction is zero for 24,444 records |

The report's "500,898 employees" is this file (500,897 rows plus the header). Records with birth date, sex and salary: 359,482 (report 359,243); also with a valid birth year and age up to 70: 358,012 (report 357,581).

## Wage

`wage` = base + seniority + adjustment: the salary used for both pensions and contributions (confirmed by the team; the 7% due equals 7% of this sum for 99.4% of records). Wages below the civil-service minimum of MZN 8,758 are set to it (207 records). `wage_excl_adjust` (base + seniority) is also exported, for wage profiles of future hires, who do not receive the adjustment. Mean wage 27,666; without the adjustment 26,667.

## No record is dropped: imputation (`missing_treatment = 2`, the default)

| Missing or implausible | Rows | Imputed from |
|---|---|---|
| Salary | 18 | 12 from the 7% deduction (`DESCONTO / 0.07`); 6 from a random donor who started in the same period |
| Birth date (missing, year outside 1945-2015, or over 70 in 2025) | 26,019 | if the start date is known: start date minus the entry age of a random donor in the same wage quintile (donors exclude the 2007 registration dates); otherwise the birth date of a random donor in the same wage quintile |
| Gender | 141,415 | a random donor in the same wage quintile x birth cohort |

Flags: `wage_imp`, `birth_imp`, `gender_imp`. Fixed seed, so the draws reproduce.

**No weights.** The file is one row per person. Scaling to the 526,646 positions of the INPS report (the 500,897 records plus 22,398 municipal and 3,350 public-enterprise workers) and sampling are done by `00 - Generate synthetic baseyear from aggregates - MOZ.do`, which matches the reported aggregates in `Input/MOZ_2024_Data_Aggregates.xlsx` and writes `synthetic_affiliates_MOZ_<pct>pct_sample_annualized.dta`.

**Why not drop.** The incomplete records are not random. Gender is missing for 99% of the 2022 and 2023 recruitment cohorts (for example 12,333 of the 12,418 people hired on 26 May 2023), 64% of the lowest wage quintile and 61% of those who started before 1990, against 10-12% for mid-career staff. Dropping them, as the INPS report did, leaves an older workforce: 14.7% under 30, against 20.8% with everybody kept. Imputed records are younger (mean age 34.7 against 39.3) and lower paid (25,214 against 28,645). `missing_treatment = 1` reproduces the report's drops.

Imputed women: 48.8% of the imputed genders, against 45.9% of the observed ones; overall 46.7% women.

## Start of service, length of service

| Start date treatment (`adm_type`) | Rows | Entry date used |
|---|---|---|
| 0 Observed: entry at age 18-65, not a registration date, not in the future | 435,273 (86.9%) | the start date |
| 1 Feb-May 2007 re-registration | 40,115 | the earlier of the 2007 date and the imputed date (24,253 moved earlier) |
| 2 Missing or infeasible (before 18, after 65, after January 2025) | 25,394 | birth date + median observed entry age of the same gender and birth cohort (25.4 years) |
| 3 Started in January 2025 (hired after the base year; the extract dates from early 2025) | 115 | 31 December 2024 |

Why the 2007 window: people with a Feb-May 2007 start date entered at a median age of 32.1 (10th-90th percentile 24-44), against 25-26 in every other period, so the date is a re-registration, not a hiring date. The large hiring days of 2019, 2022 and 2023 (up to 15,176 people on one day) have normal entry ages and are used as observed.

`loa` = months from the entry month to December 2024; `los = loa` (a payroll snapshot has no gaps); `dens = 12`, or months from the entry month for 2024 starters. Mean length of service: 12.3 years.

## Contributions (informative)

- Raw `DESCONTO_APOSENTACAO_7` x 13 payments = MZN 11.57 billion, 97.2% of the 11.91 billion the DGR reports for direct administration in 2024 (x 12: 89.7%).
- **No deduction is taken for 24,444 records** (`contrib_zero`), concentrated among older and long-serving staff: 38% of those aged 60 and over, and 65% of those with 35 or more years of service, against 2% of the rest. They may stop contributing at 35 years of service or past retirement age. The model counts everyone as contributing; use `contrib_zero` in the revenue calculation, or confirm the rule with INPS.

## Not errors (checked)

- **Identical records.** 27,679 rows share birth date, gender, start date and wage with another row. Almost all are in the large recruitment cohorts at a common starting salary: in a cohort of 12,000 born over about 15 years, shared birth dates are expected (the number of distinct birth dates matches what chance predicts). Nothing is removed. Without an employee ID, true duplicates cannot be identified.
- **Large adjustments.** An adjustment above the base salary (4,777 records) means the pre-reform pay was more than double the new base; kept as reported.

## Quality checks (18 hard checks, all pass)

Rows kept = raw rows; ID present and unique; no required variable missing; gender 1/2; birth year within 1945-2015; age in 2025 not above 70; birth date a real date before the reference date; `yob + age = year`; wage positive and at least the minimum; `1 <= los <= loa`; `0 <= dens <= 12`; deciles 1-10; pension class 1/2; implied entry age at least 15 and not above current age; entry date not after 31 December 2024; observed entry ages between 18 and 65 (18 checks).

## Model variables

`id` (row number; the file has no ID), `yob`, `age = 2024 - yob`, `gender`, `pension_class = 1`, `year`, `wage`, `wage_excl_adjust`, `reference_wage = wage`, `wage_decile_ref`, `wage_decile`, `wage_decile_age_sex`, `los`, `loa`, `dens`, `iacc = 0`, `spell_length = los`, `status = 1`, and the flags `birth_imp`, `gender_imp`, `wage_imp`, `wage_floored`, `adm_imputed`, `adm_heaped`, `contrib_zero`.

## How to run

Open the do-file in Stata (17+, no extra packages); parameters are in Section 0. Close the Excel file first: Stata cannot read it while it is open. Headless: PowerShell `Start-Process ... '/e','do','file.do'` from a folder holding a copy of the do-file.

## Open questions

1. Why is no deduction taken for 24,444 records (35 years of service? past retirement age?), and should the model stop their contributions?
2. Is `DATA_INICIO_FUNCOES` the start of public service or of the current post?
3. Can the Ministry supply gender for the 2022-2023 recruitment cohorts? It is the largest imputation.
