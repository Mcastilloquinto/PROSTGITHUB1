# Mozambique PROSTv2: base-year data preparation (contributors and pensioners)

This document records every assumption and cleaning step used to build the 2024 base-year files of the Mozambique public-sector pension model, and why each was made. It replaces the three separate notes (`MOZ - Contributor data preparation - Documentation.md`, `MOZ - Contributor data preparation (ANEXO A) - Documentation.md` and `MOZ - Pensioner data preparation - Documentation.md`), which describe earlier versions of the scripts.

Last updated: 10 November 2026.

## 1. Overview

| Step | Script | Input | Output (in `Input/`) |
|---|---|---|---|
| Contributors: clean the Ministry records | `00000 - MOZ - Clean and combine contributor Data - ANEXO A.do` | `RAW/Documento do ANEXO A_7413.xlsx` (500,897 rows) | `MOZ_2024_Contributors_AnexoA.dta` (+ `_full`, `_QC_report.xlsx`, `_prep_log.log`) |
| Contributors: scale to the whole scheme | `00 - Generate synthetic baseyear from aggregates - MOZ.do` | the file above, `MOZ_2024_Data_Aggregates.xlsx`, the 2022 municipal files | `synthetic_affiliates_MOZ_<pct>pct_sample_annualized.dta` (the file the model reads) |
| Pensioners | `00001 - MOZ - Clean pensioner Data.do` | `RAW/Dados Pensionistas (Set 2024)-29.04.2025.xlsx`, sheet `BASE DE DADOS` (75,070 rows) | `MOZ_2024_Pensioners.dta` |

### Principles that apply to both files

1. **Base year 2024.** The contributor extract is from early 2025 (latest start date 27 December 2024, plus 115 January 2025 starts). The pensioner file is the September 2024 payroll. Age is always `2024 - year of birth`.
   *Why:* the latest complete year in both files. It is also the year of the DGR spending and contributions totals used as checks.
2. **No record is dropped.** Missing or implausible values are imputed from the observed records, and every imputation has a flag.
   *Why:* the incomplete records are not random (see 2.3). Dropping them changes the age and pay structure, and therefore the projected costs. This is the user's decision of 10 November 2026; it overrides the INPS report's drops, which remain available as an option for contributors (`missing_treatment = 1`).
3. **Every rule is a parameter in Section 0** of each script, with a fixed random seed, so the draws reproduce and a rule can be switched off without touching the logic.
4. **Model conventions** (the same as the Mexico files): gender 1 = male, 2 = female; service in months; wages and pensions monthly, in MZN; `pension_class = 1` (one DB PAYG scheme, no DC tier).

## 2. Contributors

### 2.1 Source

`Documento do ANEXO A_7413.xlsx` is the Ministry of Public Administration database that the INPS report describes: 500,897 rows (the report's "500,898 employees" includes the header). It has eight columns and no person ID.

| Field | Content | Problems |
|---|---|---|
| `DATA_NASCIMENTO` | birth date | 24,056 missing (4.8%); 510 with years 1-100; 733 outside 1945-2015; 1,230 aged over 70 in 2025 |
| `GENERO` | M / F | 141,415 blank (28.2%) |
| `DATA_INICIO_FUNCOES` | start of duties | 19,443 missing (3.9%); 40,148 in the February-May 2007 re-registration; 115 in January 2025; 106 later (up to 2052) |
| `VENC_BASE` | base salary | 18 missing |
| `DIUTURNIDADE` | seniority supplement (10-40% of base) | |
| `AJUSTAMENTO` | no-loss top-up from the 2022 TSU pay and grading reform | 27,994 records; 4,777 above their base salary |
| `SALDO_ACTUAL_PENSIONISTA`, `DESCONTO_APOSENTACAO_7` | 7% contribution due, and the amount deducted | deduction is zero for 24,444 records |

**Why this file and not the earlier extract.** The earlier extract (`Informacao dos Funcionarios e Agentes do Estado`, 369,201 rows) had an unusable admission date: 67% implied entry before age 18 and 49% sat on dates shared by more than 1,000 people, so length of service had to be imputed for 91% of records. In ANEXO A only 0.9% of start dates imply entry before 18, so service is mostly observed. The ANEXO A file also has the three pay components and the contribution actually deducted. The old script (`00000 - MOZ - Clean and combine contributor Data.do`) is kept unchanged but no longer feeds the model.

### 2.2 Wage

| Step | Rule | Rows | Why |
|---|---|---|---|
| Definition | `wage = VENC_BASE + DIUTURNIDADE + AJUSTAMENTO` (`wage_definition = 3`) | all | The team confirmed that this sum is the salary for both pensions and contributions. The data agree: the 7% due equals 7% of this sum for 99.4% of records. |
| Adjustment grows with base pay | no separate indexation of `AJUSTAMENTO` | 27,994 | The TSU top-up is not frozen in nominal terms, so the plain sum is the salary. |
| Wage for future hires | `wage_excl_adjust` (base + seniority) is also exported | all | New hires do not receive the 2022 top-up, so it must not be in their wage profiles. |
| Missing salary | `DESCONTO / 0.07` (or `SALDO / 0.07`) | 12 | The deduction is exactly 7% of the salary, so it gives the salary directly. |
| Missing salary and no deduction | salary of a random donor who started in the same period (before 2000, 2000s, 2010s, 2020s) | 6 | Pay rises with career stage. |
| Below the civil-service minimum | set to MZN 8,758 (`floor_to_min = 1`) | 207 | 8,758 is the 2024 minimum. The INPS report's Table 5 only reproduces with a floor (inferred, not stated in the report). |
| Top tail | kept; no top-coding | | Nothing in the report or the old PROST 1 script applies a cap. |

Mean wage: MZN 27,666 (26,667 without the adjustment).

### 2.3 Birth date and gender

| Step | Rule | Rows | Why |
|---|---|---|---|
| Parsing | day, month and year read separately from `dd/mm/yyyy`; an invalid day becomes the 28th | | The year is the field that gets corrupted (years 1-100, 2052). Reading parts separately keeps the usable ones. |
| Valid birth date | readable, year 1945-2015, and age in 2025 not above 70 | | These are the INPS report's plausibility rules. |
| Invalid birth date, start date known | birth date = start date minus the entry age of a random donor in the same wage quintile; donors exclude the 2007 re-registration dates | about 26,000 in total, with the next row | Entry age is the most stable quantity in the file. Re-registration dates overstate entry age (see 2.4). |
| Invalid birth date, start date unknown or out of range | birth date of a random donor in the same wage quintile | | Wage quintile is the best remaining predictor of age. |
| Missing gender | gender of a random donor in the same wage quintile x birth cohort (before 1960, 1960s, 1970s, 1980s, 1990+) | 141,415 | Women's share differs by age and pay grade. |

Totals: 26,019 birth dates imputed (`birth_imp`) and 141,415 genders imputed (`gender_imp`). Imputed genders are 48.8% women, against 45.9% of the observed ones; 46.7% overall.

**Why impute rather than drop.** Gender is missing for 99% of the 2022 and 2023 recruitment cohorts (for example 12,333 of the 12,418 people hired on 26 May 2023). It is also missing for 64% of the lowest wage quintile and 61% of those who started before 1990, against 10-12% for mid-career staff. Dropping these records, as the INPS report did, leaves an older workforce: 14.7% under 30, against 20.8% with everybody kept. The imputed records are younger (mean age 34.7 against 39.3) and lower paid (MZN 25,214 against 28,645). The user decided to keep the imputed genders of the 2022-23 recruits.

### 2.4 Start of service and length of service

| Treatment (`adm_type`) | Rule | Rows | Why |
|---|---|---|---|
| 0 Observed | start date used if entry age is 18-65, it is not a re-registration date, and it is not in the future | 435,273 (86.9%) | |
| 1 February-May 2007 | entry = the earlier of the 2007 date and the imputed date | 40,115 (24,253 moved earlier) | Entry age on these dates has a median of 32.1, against 25-26 in every other period. That is a re-registration, not a hiring date. Taking the earlier date keeps people whose true start was in 2007. |
| 2 Missing or infeasible (entry before 18, after 65, or after January 2025) | entry = birth date + median observed entry age of the same gender x birth cohort (25.4 years overall); gender median if the cell has fewer than 30 records; never above current age | 25,394 | The cohort median keeps the entry-age pattern of each generation. |
| 3 January 2025 | entry = 31 December 2024 | 115 | Hired just after the base year; the extract is from early 2025. |

- **Large hiring days** (up to 15,176 people on one day in 2019, 2022 and 2023) are used as observed (`trust_heaped = 1`). Their entry ages are normal, and these were real mass recruitments.
- **Derived variables:**
  - `loa` = months from the entry month to December 2024.
  - `los = loa`, because a payroll snapshot shows no gaps in service.
  - `dens = 12`; 2024 starters get the months from their entry month.

  Mean service is 12.3 years.
- **Why it matters:** service drives the 15-year vesting test and the accrual of 1/35 per year.

### 2.5 Other derived variables

- `id` is the row number, because the file has no ID.
- `status = 1` and `iacc = 0` (no individual accounts).
- `pension_class = 1`.
- `reference_wage = wage`.
- Deciles:
  - `wage_decile_ref`: overall wage decile.
  - `wage_decile`: equal to `wage_decile_ref`.
  - `wage_decile_age_sex`: decile within age x gender, falling back to the overall decile in cells of fewer than 20.
- `spell_length` starts at `los`. The model resets it in the base year: 0 for anyone who started a spell in 2024, and the base value otherwise.

### 2.6 Flags kept for information (no treatment)

| Flag | Rows | Note |
|---|---|---|
| `contrib_zero`: no 7% deduction taken | 24,444 | 38% of those aged 60+ and 65% of those with 35+ years of service, against 2% of the rest. This fits the user's rule that contributions stop after 35 years of service, which is now applied in the model. |
| `dup_profile`: same birth date, gender, start date and wage as another row | 27,679 | Mostly the large recruitment cohorts on a common starting salary. With 12,000 people born over about 15 years, shared birth dates are expected (the count matches chance). Without an ID, true duplicates cannot be found, so nothing is removed. |
| Adjustment above base salary | 4,777 | Pre-reform pay more than double the new base; kept as reported. |
| `birth_jan1`, `age_under18`, `age_over_retire` | | Kept. Age uses the year only. |

### 2.7 Checks

- **Contributions:** the deductions in the file, times 13 payments, give MZN 11.57 bn. That is 97.2% of the 11.91 bn the DGR reports for direct administration in 2024 (with 12 payments: 89.7%).
- **Report counts:** records with birth date, sex and salary number 359,482 (report: 359,243). Adding a valid birth year and age up to 70 gives 358,012 (report: 357,581).
- **Hard checks:** 18, all passing. They cover:
  - every raw row is kept;
  - no required value is missing;
  - valid ranges for birth year, age, wage, deciles and `pension_class`;
  - `1 <= los <= loa` and `0 <= dens <= 12`;
  - entry age of at least 15 and not above current age;
  - no entry after 31 December 2024.

### 2.8 From the Ministry file to all 526,646 contributors

`00 - Generate synthetic baseyear from aggregates - MOZ.do` builds the file the model reads. The ANEXO A prep applies no weights; this script does the scaling.

| Group (sheet `fill_groups`) | Workers | Filled with | Why |
|---|---|---|---|
| Ministry records | 500,897 | every record kept, weight at least 1 | These are the observed people. |
| Maputo city, Beira and Nampula municipal; public enterprises | 3,070 + 3,684 + 3,350 | random Ministry records | No individual data; the INPS report also proxies them with central-government staff. |
| 8 provincial capitals | 5,704 | random Matola records (2022) | The closest available municipal profile. |
| 13 non-capital cities | 4,836 | random Dondo records (2022) | Same reason. |
| 29 villages | 5,104 | random Boane records (2022) | Same reason. |
| Rounding gap to 526,646 | | random Ministry records | |

- **Draws:** with replacement. A record's weight is 1 (Ministry) plus the number of times it is drawn. Nothing is re-weighted to other tables; the reported tables are only compared (targets check workbook).
- **2022 municipal records brought to 2024:**
  - age = 2024 - year of birth. Boane uses its reported current age, which is more consistent than its birth dates.
  - Records over 70 in 2025 are not used.
  - Service runs to December 2024. Entry ages outside 18-65 get the file's median.
- **Municipal salaries brought to 2024:** a quantile mapping. A 2022 salary's rank among the 2022 direct public workers gets the 2024 Ministry salary of the same rank, then the minimum floor is applied.
  *Why:* this carries both the 2022 pay reform and two years of growth. A single factor (1.36) is the alternative (`wage_update = "factor"`).

## 3. Pensioners

### 3.1 Source

`Dados Pensionistas (Set 2024)-29.04.2025.xlsx`, sheet `BASE DE DADOS`: 75,070 civil pensioners paid by INPS. Fields: ID, sex, birth date, pension type, monthly net pensionable value, approval date by the Administrative Court (`DATA DO VISTO`), and fixation year (`ANO DE FIXACAO`). Missing approval dates are stored as 1899.

### 3.2 Records and types

| Step | Rule | Rows | Why |
|---|---|---|---|
| Records | none dropped; `weight = 1` in the prep file | 75,070 | Same principle as for contributors. Scaling to the reported total is a separate step (3.9). |
| Gender | `Masculino` → 1; `Feminino`/`feminino` → 2 | 35,502 men, 39,568 women | Lower-case spelling variants. |
| Pension type | `APOSENTACAO` → old-age (1); `SOBREVIVENCIA` and `SANGUE` → survivor (3) | 43,180 old-age, 31,890 survivor (263 of them SANGUE) | SANGUE ("blood") pensions are granted when a soldier, police officer or civil servant dies or is permanently disabled on duty. They are few and are treated like other survivor pensions; their own rules are ignored for now. |

### 3.3 Benefit

| Step | Rule | Rows | Why |
|---|---|---|---|
| Amount | `pension_benefit` = monthly `VALOR LIQUIDO PENSIONAVEL`; the raw value is kept in `pension_benefit_raw` | | The file has no gross pension. The user confirmed survivor amounts are gross. |
| Zero or missing, or below MZN 100 | median benefit of the same pension type x gender (`flag_benefit_imputed`) | 617 (all zero) | A paid pensioner with no benefit is a recording gap. The median keeps total spending realistic. |

Median benefit: MZN 8,023 (old-age) and 4,134 (survivor). The total times 13 payments is MZN 12.93 bn, 96.5% of the MZN 13.41 bn reported for 2024.

### 3.4 Start year of the pension (`startyear`)

Applied in order:

| Step | Rule | Rows changed | Why |
|---|---|---|---|
| 1 | Two-digit year from characters 3-4 of `ANO DE FIXACAO`: 00-24 → 20xx, 72-99 → 19xx | 74,732 parsed | Some entries are written as `MMYY` or carry letters (`018S`); the last two digits are the year. |
| 2 | Use the year of `DATA DO VISTO` if the parsed year is before 1970 or after 2024 | 16 + 322 | There were no pensions before 1970, and a start after the base year is impossible. |
| 3 | Use the year of `DATA DO VISTO` whenever it is valid (not 1899) and after the birth year | 14,220 | The approval date is a full date field and less error-prone than the typed fixation year. |
| 4 | Use the year of `DATA DO VISTO` if the start year is not after the birth year | 13 | A pension cannot start before birth. |
| 5 | Old-age pensions still missing: birth year + 60 (at most 2024) | 127 | 60 was the normal retirement age. |
| 6 | Remaining missing: mean start year of pensioners born in the same year | 102 | Mostly survivors, for whom no age rule applies. |

### 3.5 Birth date and age

| Step | Rule | Rows | Why |
|---|---|---|---|
| Parsing | `DATA DE NACIMENTO` read as month/day/year | 20 unreadable | |
| Future birth years | minus 100 | 3 | Two-digit century errors (2065 → 1965). |
| **Default birth dates (pattern A)** | birth date = `DATA DO VISTO` minus exactly 29,930 days → treated as missing and imputed (`flag_dob_default = 1`) | 3,879 (2,227 old-age, 1,652 survivor) | See 3.6. |
| **Default birth dates (pattern B)** | born 21 January of (`ANO DE FIXACAO` - 80) with no `DATA DO VISTO` → treated as missing and imputed (`flag_dob_default = 2`) | 1,040 (all old-age) | See 3.6. |
| Imputation of A and B | age at pension start of a random valid record in the same pension type x gender x 5-year start period (fallback: type x gender, 4 records); `yob = startyear -` that age (`flag_dob_imputed`) | 4,919 | See 3.6. |
| Birth year before 1915, or unreadable | year of the mean birth date of pensioners with the same start year and type; if still missing, start year - 60 | 50 + 2 | The oldest living Mozambican was born in 1915, so earlier years are errors. |
| Age | `age = 2024 - yob` | | Model convention. |

### 3.6 Why the default birth dates are replaced

Before this fix, 3,192 pensioners were older than 95 and 2,068 older than 100. Most of their birth dates follow one of two mechanical rules.

- **Pattern A (3,879 records).** The birth date is the approval date minus exactly 29,930 days.
  - Real data cannot put thousands of people the same number of days apart.
  - 29,930 = 82 × 365. Someone filled the birth date with "age 82 at approval", counting years of 365 days.
  - Valid old-age records have a median age at approval of 58.
  - None of these records is aged 80 or less.
- **Pattern B (1,040 records, all old-age).**
  - Every one is born on 21 January (0.15% of other birthdays), exactly 80 years before the fixation year, and none has an approval date.
  - The birth date is exactly 29,200 days (80 × 365) before 1 January of the fixation year: "age 80 at fixation", again with 365-day years.
  - 80 calendar years contain 20 leap days. Subtracting 80 × 365 days from 1 January therefore lands on 21 January, every time.
- **Origin:** both rules are the same kind of fill-in, an assumed age converted to days. The two use different anchors (approval date or fixation year) and different ages (82 or 80), so they probably come from two separate batches or system migrations. B is the batch without approval dates.
- **Coverage:** together the two patterns explain 1,628 of the 2,009 old-age pensioners over 95, and 966 of the 1,170 survivors over 95.

**Why impute the age at start rather than the birth date.** The start year comes from the approval date (A) or the fixation year (B). Neither depends on the birth date, so it is kept. The age at which the pension started has a stable distribution by type, sex and period, so drawing it from valid records gives a plausible age today.

Donors:
- have a recorded birth date from 1915 onwards;
- were at most 90 when the pension started, and at least 40 for old-age pensions (earlier starts are flagged as improbable in the file itself);
- are at most 100 in 2024.

**Effect.**

| | Before | After |
|---|---|---|
| Pensioners aged over 95 | 3,192 | 504 |
| Pensioners aged 100 and over | about 2,070 | 204 |
| Mean age | 65.7 | 64.1 |
| Median age at start, imputed old-age records | 82 (A) / 80 (B) | 57 / 59 (valid records: 58) |
| Median age at start, imputed survivor records | 82 | 47 (valid records: 49) |

**Why it matters.** At ages over 95, mortality is 30-65% a year. The fill-in dates therefore produced a wave of spurious deaths in the first projection years. They also distorted step 09, which back-casts deaths from the pensioner stock (see 3.8).

**Still doubtful.** About 500 pensioners over 95 fit neither pattern. Their median age at approval is 77 and 26% have 1 January birthdays. They are kept as recorded, because no rule identifies them.

### 3.7 Flags (no treatment)

| Flag | Rows | Note |
|---|---|---|
| `flag_age_too_low`: old-age pensioner under 50 | 1,396 | |
| `flag_old_age_early`: old-age pension started before 40 | 2,390 | Some may be migrated military or special-regime pensions. |
| `flag_age_le24`: age 24 or less | 197 | The data owner's control sheet treats these as errors. Orphan survivors make some plausible. |
| `flag_age_too_high`: over 100 | 157 | Unexplained birth dates, see above. |
| `flag_start_before_birth` | 6 | |

**Other oddities in the raw file:**
- Fixation years such as `018S`, `019S`, `518S`, `618A`, `118A`, 0 and 9318. Steps 1-2 of 3.4 handle them.
- 9.6% of rows have an approval year more than 3 years from the fixation year. This is consistent with the file's note that many pensions migrated from other systems.

### 3.8 Consequences for the survivor parameters (step 09)

`09 - Pre-processing - Estimate survivor pension parameters.do` estimates the survivor claim rate from new survivor pensions in 2021-23 divided by the deaths back-cast from the stock. Those deaths depend heavily on the ages of the oldest pensioners. After the birth-date fix:

| | Claim rate | Share paid at 70% | Pensions per death 2021 / 2022 / 2023 |
|---|---|---|---|
| Before the fix (ages capped at 95) | 0.31 | 0.64 | 0.23 / 0.37 / 0.37 |
| After the fix, no age cap | 0.36 | 0.91 | 0.25 / 0.44 / 0.45 |
| After the fix, ages capped at 95 | 0.46 | 0.51 | 0.37 / 0.54 / 0.48 |
| **Same, with mortality by age reached (11 Nov 2026, used)** | **0.49** | **0.48** | **0.40 / 0.57 / 0.50** |

The cap at 95 is kept. Without it, the remaining doubtful over-95s still raise the 2021 deaths by half, and pensions per death are much less stable across years.

### 3.9 From the pensioner file to the reported totals (synthetic pensioners)

`00 - Generate synthetic pensioners from aggregates.do` (country MOZ) builds the file the model reads, `synthetic_pensioners_MOZ_<pct>pct_sample.dta`.

**Targets:** the `pensioners` sheet of `MOZ_2024_Data_Aggregates.xlsx` holds three values:
- `target_total`: 80,008 civil pensioners by province (DGR note).
- `target_spending`: MZN 13.41 bn a year.
- `pay_periods`: 13 payments a year.

Together they give a target mean monthly benefit of MZN 12,893. The file's own mean is MZN 13,252.

**Rows and weights:** the file is sampled to n = 80,008 x `sample_fraction` rows, each with weight 80,008 / n.

**Every record is kept when n >= 75,070.** Each record is kept once, and only the 4,938 top-up draws are chosen. The top-ups favour lower benefits (an exponential tilt on the log benefit), so that the whole file reaches the spending target: they need a mean of about MZN 7,400.

**Smaller samples (n < 75,070):** the whole draw is tilted to the target mean, so the spending target scales with the sample.

**The draw:** a systematic draw with a random start runs over the records sorted by pension type, sex and benefit. The remaining sampling error is removed by a small rescale of the benefits (`exact_spending = 1`):
- 100%: factor 1.0002 (70,132 records once, 4,938 twice).
- 10%: 8,001 rows, factor 0.9965.

**Result:** spending is MZN 13.41 bn exactly, against 13.80 bn without the spending target. The shares of the pension types are kept: survivors are 43.0% of the weighted total, against 42.5% in the file. Tilting on the benefit shifts the mix slightly towards the lower survivor pensions.

**`source_id`** keeps the record's id in `MOZ_2024_Pensioners.dta`.

**Step 09** still estimates on the unscaled file.

The same script runs Mexico (country MEX). There the targets are counts and mean benefits by age x sex x pension type, and benefits are rescaled to each cell's mean (`benefit_method = "rescale"`). Another country only needs a reader for its targets (Section 2).

## 4. Open questions for INPS / the Ministry

1. **Contributions:** why no deduction is taken for 24,444 contributors. Is it 35 years of service, or being past retirement age?
2. **Start dates:** is `DATA_INICIO_FUNCOES` the start of public service or of the current post?
3. **Gender:** can the Ministry supply gender for the 2022-2023 recruitment cohorts? It is the largest imputation.
4. **Pensioner birth dates:** what are the true birth dates of the pensioners with fill-in dates (patterns A and B), and of the roughly 500 aged over 95?
5. **Pensioner headcount:** which figure is right: 75,070 (this file), 80,008 or 97,806 (DGR note)? And are pensions paid 13 times a year?
6. **SANGUE pensions:** what are their rules, and should they be modelled separately?

## 5. How to run

1. Run the contributor prep (ANEXO A), then the synthetic generator, then the pensioner prep, then the pre-processing steps (03-09), then the model.
2. Run each do-file in Stata 17 or later; no extra packages are needed.
3. Close the raw Excel files first, because Stata cannot read a workbook that is open in Excel.
4. To run headless, use PowerShell:

```powershell
Start-Process 'C:\Program Files\StataNow19\StataMP-64.exe' -ArgumentList '/e','do','<file>.do' -WorkingDirectory <folder> -Wait
```
