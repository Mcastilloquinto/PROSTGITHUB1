# Mozambique civil pensioners: data preparation for PROSTv2

> **Superseded (10 Nov 2026):** see `MOZ - Base-year data preparation - Contributors and pensioners.md` for the current assumptions and cleaning steps.

Script: `00001 - MOZ - Clean pensioner Data.do` (Stata 17+; run in Stata 19 MP, all 17 hard checks pass)
Input: `Input/RAW/Dados Pensionistas (Set 2024)-29.04.2025.xlsx`, sheet `BASE DE DADOS` (75,070 rows: ID, sex, birth date, pension type, net pensionable value, approval date, fixation year)

Outputs in `Input/`:

| File | Content |
|---|---|
| `MOZ_2024_Pensioners.dta` | Model-ready base-year file, 75,070 rows, 16 variables |
| `MOZ_2024_Pensioners_full.dta` | Same rows with the raw fields and every flag |
| `MOZ_2024_Pensioners_QC_report.xlsx` | QC table (check, n, %, status) |
| `MOZ_2024_Pensioners_prep_log.log` | Full Stata log |

## Model variables

`id yob age gender pension_class pension_type pension_id pension_benefit startyear year weight`, plus repair flags `birth_imp birth_fix start_fix benefit_imputed age_100plus`.

- `gender` 1 male, 2 female. `age = 2024 - yob`.
- `pension_class = 1` (single DB scheme). `pension_type` 1 old-age, 2 disability, 3 survivor. `pension_id = pension_type` (same coding as the Mexico beneficiary script).
- `pension_benefit` is the monthly `VALOR LIQUIDO PENSIONAVEL` in MZN. The file has no gross pension.
- `startyear` is the fixation year (`ANO DE FIXACAO`), the year closest to the start of payment according to the file's own notes.
- `weight = 1` unless `target_pensioners` is set. The model creates `status`, `pensioner_id` and the DB/DC split itself.

## Mapping and assumptions

| Raw value | Treatment |
|---|---|
| `APOSENTACAO` (43,180) | old-age |
| `SOBREVIVENCIA` (31,627) | survivor |
| `SANGUE` (263; 73% women, born 1905-2001) | survivor by default (`sangue_type`). This is an assumption: I took it to be a death-in-service pension, so please confirm it |
| `feminino` in lower case (5 rows) | read as female |

No row is dropped.

## Repairs (all flagged)

| Problem | Rows | Treatment |
|---|---|---|
| Birth year with wrong century digits (0961, 1195, 1854, 1897..., 21 of them in an 8-character `yyyymmdd` text format) | 25 | 19 + last two digits (`birth_fix = 1`) |
| Birth year in the future (2065, 2067, 2081) | 3 | minus 100 (`birth_fix = 2`) |
| Year 1900 (the data owner's code for a missing date, "00/01/1900") or unrecoverable | 3 | birth date of a random donor of the same pension type x gender (`birth_imp = 1`, fixed seed) |
| Fixation year malformed ("018S", "9917", "2o12", 0, 5221) | 2,763 | pattern recovery 204 (`start_fix = 1`); approval-date year 1,235 (`= 2`); hot-deck by pension type 1,324 (`= 3`) |
| Benefit of zero | 617 | median of the same type x gender (`zero_treatment = 2`; 1 keeps zero) |

## Findings that need a decision

1. **2,076 pensioners aged 100 or more** (born 1901-1924, 2.8%). The data owner's control sheet calls most of these missing birth dates, but only 2 have the 1900 placeholder, and the counts rise smoothly to a heap at 1920. I kept them as reported (`old_treatment = 1`), because they are paid and the file's spending reconciles with the reported total only with them in. They die out in the first projection years. `old_treatment = 2` re-assigns them by hot-deck instead (tested, passes all checks).
2. **Headcount does not match the DGR data note.** The file has 75,070 pensioners, against 80,008 civil pensioners by province (93.8%) and 97,806 in the growth table (76.8%); the note's two figures disagree with each other. Weighting to 80,008 is one line (`target_pensioners`).
3. **Spending reconciles better.** The file's benefits times 13 payments come to MZN 12.93 billion a year, 96.5% of the 13.41 billion reported for 2024 (12 payments: 89.0%). This suggests 13 payments and a small undercount of people, and points to 80,008 rather than 97,806. Check whether pensioners really get 13 payments.
4. **Ages of 24 or less: 192 rows**, 34 of them old-age pensioners (certainly wrong). The data owner's own control sheet treats these as errors. Orphans make the survivor cases plausible, so they are flagged (`flag_age_le24`), not changed.
5. **2,071 old-age pensions fixed before age 40** and 8 whose start year is before the birth year: mostly the 100+ group; flagged.
6. **Birth dates on 1 January: 9,419 (12.5%)**, and 16 January is also heaped. Age uses the year only, so there is no effect on the model.
7. **Benefits:** median MZN 6,306 (old-age 8,023; survivor 4,134), maximum 1,048,808; 559 above 20 times the median are kept.
8. **Fixation year and approval year differ by more than 3 years in 9.6% of rows**, consistent with the file's note that many pensions migrated from other systems.

## How to run

Open the do-file in Stata and run it (no extra packages). Parameters are in Section 0. Headless: use PowerShell `Start-Process ... '/e','do','file.do'` from a folder holding a copy of the do-file, and do not name the script's own `log using` file after the do-file.
