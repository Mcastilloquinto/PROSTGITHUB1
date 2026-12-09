# Mozambique public-sector contributors: data preparation for PROSTv2

> **Superseded (10 Nov 2026):** see `MOZ - Base-year data preparation - Contributors and pensioners.md` for the current assumptions and cleaning steps.

Script: `00000 - MOZ - Clean and combine contributor Data.do` (run in Stata 19 MP; all 20 hard checks pass)
Input: `Input/RAW/Informacao dos Funcionarios e Agentes do Estado-29.04.2025.xlsx` (369,201 rows: ID, birth date, gender, admission date, career, monthly remuneration)

The cleaning follows the INPS report. Sources: the data annex (`Policy Rules/data annex.docx`), the policy note (`Mozambique Public Employees Pension System.docx`), the technical report (Tables 5 and 7) and the old PROST 1 script (`Prost1 Code/Do files/1_ala_individual records-actives_PS.do`).

Outputs in `Input/`:

| File | Content |
|---|---|
| `MOZ_2024_Contributors.dta` | Model-ready base-year file, 366,380 rows, 24 variables |
| `MOZ_2024_Contributors_full.dta` | Kept rows with every flag, raw birth year, entry dates |
| `MOZ_2024_Contributors_dropped.dta` | The 2,821 dropped rows with the reason (`excl`) |
| `MOZ_2024_Contributors_QC_report.xlsx` | QC table (check, n, %, status) |
| `MOZ_2024_Contributors_prep_log.log` | Full Stata log |

## What the report does, and what the script does

| Report rule | Source | Script (Section 0 parameter) | Result |
|---|---|---|---|
| Records need a valid birth date, sex and wage | Annex: "only 359,243 records contained birth dates, sex, and wage" | drop if missing (`excl` 1-3) | 0 dropped: every row has all three |
| Birth dates before 1945 or after 2015 are implausible | Annex: "1,662 individual records had birth dates earlier than 1945 or later than 2015" | drop (`min_birth_year`, `max_birth_year`) | 782 dropped |
| Individuals above age 70 are erroneous, "allocated proportionally to other age groups" | Annex, discussion of Table 7 | drop if age in 2025 is above 70 (`report_age_year`, `max_age`); the weight spreads them proportionally | 2,039 dropped |
| Scale the usable records to the total number of positions | Annex and policy note: 357,581 records scaled by 1.473 to 526,646 | `weight = 526,646 / rows kept` | weight 1.4374 (report 1.473) |
| Wages | Table 5's lowest bracket is the civil-service minimum of MZN 8,758 (about 3% of staff); no other treatment is documented | wages below 8,758 are set to 8,758, not dropped (`floor_to_min`) | 10,700 wages floored (10 of them below MZN 1,000) |
| Outliers in the top tail | The PROST 1 script has a commented-out cap at the 95th percentile (not applied) | no top-coding | max wage MZN 418,179 kept |

**Inferred, not stated.** The report does not say that sub-minimum wages are floored. I inferred it from Table 5: reproducing its bracket means with this file gives upper brackets within 0.2% (26,297 / 34,871 / 37,659 / 41,069 / 47,263 / 83,422 against 26,240 / 34,865 / 37,642 / 41,035 / 47,193 / 83,235) using birth years 1945-2015 and age up to 70 in 2025, which is the sample I keep. The lowest brackets only line up with a floor at the minimum. If you would rather keep the wages as reported, set `floor_to_min = 0`.

**Not reconciled.** The report used 357,581 records; the script keeps 366,380, which is 8,799 more (2.5%). The annex says that only 359,243 of the records had birth date, sex and wage, which is 9,958 fewer than the 369,201 rows in this file, and this file has none missing. I could not reproduce the 359,243 and 1,662 counts from the file (it has 782 birth years outside 1945-2015). Dropping wages below the minimum instead of flooring them would give about 357,800, but nothing in the report says to do that. Worth asking whoever prepared the report which version of the file was used. The annex also quotes an average wage of MZN 24,890 for all staff; this file has 28,785.

**Table 7 does not reproduce exactly.** My counts of workers aged 60-70 in 2025 are 5-30% off the report's table for some ages (e.g. men aged 65: 1,129 here against 916). I did not find a filter that reproduces it.

## Rows the script keeps although they look wrong

The report does not drop them, so neither does the script, but they are flagged:
- 14 people aged 9 to 17 in 2024 (birth years 2007-2015; `age_under18`). A flag, not a drop.
- 11,208 people aged 61 to 70, consistent with the report's remark that many work past retirement age.
- 9,840 birth dates on 1 January (probably a placeholder day and month; `birth_jan1`).
- 1,911 records with an identical profile (birth date, gender, admission date, career, wage; `dup_profile`). Many staff are genuinely hired together.

## Alternative: no record dropped (`birth_treatment = 2`)

This was the earlier version of the script and is still available. Birth-year errors are diagnosed as follows; this is the evidence if you want to repair them rather than drop them:
- Only the year field is corrupted; day and month are valid in all rows.
- Distinct patterns: `0085` (two-digit year, 26 rows), `0985` (lost leading "1", 24), `0198` (digits shifted, 12), `1885` (wrong century digits, 52). These are repaired. 237 rows with years 5-37 follow no rule.
- The errors cluster in the file (last tenth of IDs: 0.83% against about 0.05% before) and sit in low-grade careers (Agente de servico, Auxiliar, Operario) and among men.
- The rest, and ages above 70, get the birth date of a random donor of the same gender and wage quintile (fixed seed).
- Tested: runs clean with 0 failed checks and keeps all 369,201 rows.

## Derived variables

- `yob`, `age = 2024 - yob`, `year = 2024`, `gender` (1 male, 2 female), `id` (payroll ID, unique), `status = 1`.
- `wage = reference_wage` (monthly MZN; paid 13 times a year, a model parameter). `wage_floored` flags the 10,700 floored wages.
- `pension_class = 1` for everyone (single DB PAYG scheme); `iacc = 0`; `spell_length = los` (the model recomputes it).
- `wage_decile_ref` (overall), `wage_decile = wage_decile_ref`, `wage_decile_age_sex` (within age x gender; cells under 20 people use the overall decile, 16 rows).
- `dens = 12` (everyone is on payroll all year); someone who entered in 2024 gets the months from the entry month to December.
- `loa` = months from `entry_date` to 31 Dec 2024; `los = loa` (a payroll snapshot has no gaps), so contribution density is 1, as in the policy note.
- `weight = 526,646 / 366,380 = 1.4374`.
- Career names: accents and corrupted characters merged, 247 labels into 242 (`occ_id`).

## Base year

Base year is 2024. The latest admission date is 27 Dec 2024, so the extract came after that date. The age used by the report's drop rule is the 2025 age; the model's `age` uses 2024. Change `baseyear`, `refdate` and `report_age_year` to move the year.

## The admission date problem

`entry_date` drives `los` and `loa`, so the vesting test (15 years) and the benefit (1/35 per year). The report did not clean this (the policy note says only a few records have an entry date at all). In this file:

| Check | Rows | Share |
|---|---|---|
| Admission before birth | 82,502 | 22.5% |
| Admission at age under 18 (includes the above) | 245,598 | 67.0% |
| Date shared by more than 1,000 people ("heaped") | 179,586 | 49.0% |
| Feasible and not heaped (used as is) | 34,550 | 9.4% |

38% of rows are admitted between February and May 2007, including people born after 2000: a registration date, not a hiring date. Treatment (`adm_type`): 0, observed (34,550 rows, used as is); 1, heaped (86,232, entry is the earlier of the registered date and the imputed date); 2, infeasible (245,598, imputed). Imputed entry age is the median of observed records in the same gender x birth cohort (about 23.7 for men and 22.8 for women), never above current age. `adm_imputed = 1` for 331,830 rows (90.6%).

**This is the main weakness.** Service length is mostly model-based. Ask INPS/CEDSIF for true career-start dates and cross-check with length of service in the 2024 pensioner file. The cohort medians come from only 9.4% of rows and are biased towards later entry for older cohorts.

## Quality checks (Section 5; log and QC workbook)

Hard checks (the script stops with error 9 if any fails; all 20 pass): rows kept + dropped = raw rows; ID present and unique; no required variable missing; gender 1/2; birth year within 1945-2015; age in 2025 not above 70; real birth date before the reference date; `yob + age = year`; wage positive and at least the minimum when floored; 1 <= `los` <= `loa`; 0 <= `dens` <= 12 and <= `loa`; deciles within 1-10; `pension_class` 1/2; implied entry age at least 15 (rows under 18 exempt) and not above current age; entry date not after 31 Dec 2024; observed entry ages at least 18; weights sum to 526,646 and are constant.

Information and flags: counts per drop reason, per flag and per admission treatment; wage mean, median, p99, maximum; one wage above 20 times the median (kept); benchmark difference against the report's 357,581; comparison of imputed and other records (alternative mode).

## How to run

Open the do-file in Stata (17 or later, no extra packages) and run it; every assumption is in Section 0. Headless from a script: use PowerShell, not Git Bash.

```powershell
Start-Process 'C:\Program Files\StataNow19\StataMP-64.exe' -ArgumentList '/e','do','moz_prep.do' -WorkingDirectory <folder holding a copy of the do-file> -Wait
```

## Open questions

1. Which version of the file produced the report's 359,243 and 357,581? The count here is 8,799 higher.
2. Should wages below MZN 8,758 be floored (inferred from Table 5) or kept as reported (`floor_to_min = 0`)?
3. Is `REMUNERACAO` the base salary or total remuneration? The report calls Table 5 "Monthly Base Salary".
4. Real career-start dates (see above).
