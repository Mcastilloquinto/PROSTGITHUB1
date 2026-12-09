# Running the pre-processing steps (03, 04, 05, 07, 08) with Mozambique data

Proposal, 10 November 2026. Principle (your guidance): the Mozambique steps need not follow the Mexican method, but they must produce the same output files with the same variables.

## Status (10 November 2026, later)
| Step | Done | Output (same file and variables as Mexico) |
|---|---|---|
| 03 | Fix applied: annual files (no `month`) are read as one row per person; the CSV is written with numeric codes (`nolabel`). Run on the MOZ synthetic file | `Input/Defaults/affiliation/affiliation_MOZ_10_SYNTHETIC_DATA_10pct.csv` (gender, age, affiliation_rate) - used as the age-sex profile of new hires |
| 04 | Replaced by the closed-workforce option in the model (`labor_market_mode = 2`), which does not load the transition models | none needed |
| 05 | New `data_mode = "snapshot"`: age profile of log wages by sex from the 2024 snapshot, turned into wage growth relative to aggregate growth (100 = average) and fitted with the same variables the model uses (gender, age_m). Run for MOZ. **New (11 Nov 2026), all countries:** an entrant wage table built from recent entrants in the base-year file (affiliated 24 months or less, working), by sex x 5-year age group x decile. The model reads it for new affiliates' starting wages (`entrant_wage_data`). `run_lifecycle = 0` builds only this table | `Input/Defaults/lifecycle wages/lifecycle_wages_MOZ_cage.ster`; `entrant_wages_<country>.csv` |
| 07 / 08 | Not needed for the baseline: the model uses the INPS rate table (retirement rule 3). The proposal below remains the route to estimate Mozambique's own rates | - |
| 09 (new) | Survivor claim rate, estimated from the pensioner and contributor stocks: survivor pensions started in 2021-2023 / deaths of old-age pensioners and of members with 15+ years of service, rebuilt with observed mortality as in step 07. The multi-survivor share and spouse gap are tried as well, but they are kept from the sheet unless the estimate is usable | `Input/Defaults/survivors/survivor_parameters_MOZ.csv` (read by the model through `db_survivor_data`) |

**Is the changed step 03 still compatible with Mexico?** Yes. The month line keeps the December row when the file has a `month` variable, as before, and `nolabel` only matters if gender carries value labels. Run on the same Mexican synthetic file (`Generic/Input/synthetic_affiliates_10pct_sample.dta`, 10 years), the old and new code give byte-identical CSVs. The CSV in `Generic/Input/Defaults/affiliation` (June 2026) differs from both because it was built from an earlier version of that synthetic file (regenerated on 19 October). Both countries' files have the same columns (`gender, age, affiliation_rate`, gender 1 = male, 2 = female). The Mozambique file has fewer rows (98 against 120) because some ages have no recent hires; the model sets missing rates to 0, so no change is needed in either data set.

The original proposal follows.

## 1. Are the Mozambique copies the ANNUAL DATA VERY LOW versions?

The six scripts in the Mozambique folder are dated 3 November 2026; I did not copy them in this session. Compared line by line with the `Generic` folder (ignoring line endings):

| Mozambique script | Closest Generic version | Differences | ANNUAL DATA VERY LOW? |
|---|---|---|---|
| `04 - ... Estimate transition rates.do` | `04 - ... Estimate transitions rates - ANNUAL DATA VERY LOW.do` | 16 lines: title, folder paths, one comment | **Yes** |
| `04 - ... Estimate transition rates - PULL.do` | `04 - ... - ANNUAL DATA VERY LOW PULL.do` | 18 lines, same kind | **Yes** |
| `07 - ... Build retirement database.do` | `07 - ... - ANNUAL DATA VERY LOW - AGE ONLY.do` | 23 lines: title, `MEX` -> `<country>` in comments, paths | **Yes**, the AGE ONLY variant |
| `08 - ... Estimate retirement rates.do` | `08 - ... - ANNUAL DATA VERY LOW - AGE ONLY.do` | 15 lines, same kind | **Yes**, the AGE ONLY variant |
| `03 - ... Generate affiliation rates.do` | `03 - ... - LOW DATA.do` (41 lines; `SYNTHETIC DATA`: 69) | reads the synthetic cross-section, writes `..._SYNTHETIC_DATA_10pct` | **No ANNUAL DATA VERY LOW version of 03 exists** in Generic |
| `05 - ... Generate life cycle wage growth profiles.do` | `05 - ... profiles.do` | 9 lines: paths only | **No ANNUAL DATA VERY LOW version of 05 exists** |

The AGE ONLY variants of 07/08 match what the model loads (`retirement_model_<country>_ANNUAL_DATA_VERY_LOW_AGE_ONLY`, line 196 of the build script). `Generic/15 - ... Estimate retirement hazards from the pensioner database - ANNUAL DATA VERY LOW.do`, the pensioner-only alternative for a rule-3 table, is not in the Mozambique folder.

## 2. What Mozambique has, and what the steps need

| Data | Mozambique |
|---|---|
| Contributors | One cross-section (early 2025 extract, base year 2024): birth date, sex, start date, salary; no ID, no history, no exits |
| Synthetic base file | `synthetic_affiliates_MOZ_10pct_sample_annualized.dta`: 52,664 persons, weight 10, year 2024 |
| Pensioners | One stock (September 2024): age, sex, type, benefit, start year (`retire_year`) |
| Defaults | `mortality_obs_MOZ.csv`, `population_historical_MOZ.dta`, `population_MOZ.csv`, `mortality_MOZ.csv`, `life_expectancy_MOZ.csv`, `gdp_MOZ.csv` exist in `Generic/Input/Defaults/...`; copy them to `Mozambique/Input/Defaults/...` |

There is no panel, so nothing can be estimated from observed transitions between years. But the public workforce has (almost) no exits other than retirement and death, so a person employed in 2024 was employed in every year since their start date. That lets the cross-section be turned into a backward panel of "stayers", which is what steps 03 and 07 need.

## 3. Step by step

### 03 Affiliation rates -> entrant profile (feasible, small changes)
The Mozambique copy already works from a cross-section: year of affiliation = year - floor(loa/12), age at affiliation, averaged over the last `years_avg` years, divided by historical population.
- Input: `synthetic_affiliates_MOZ_10pct_sample_annualized.dta` (`weight` = 10 is used as the count).
- Change needed: the script does `keep if month == 12`; the annual file has no `month`. Make it `capture keep if month == 12`.
- Copy `population_historical_MOZ.dta` into `Input/Defaults/population_obs`.
- `country = "MOZ"`, `years_avg = 5` (recent hiring; the 2007 registration and imputed dates matter less).
- Use: in the closed-workforce mode the number of hires comes from the headcount target; this file gives their **age and sex shape**.
- Caveats: only people still employed are seen (small bias for a public workforce); gender of the 2022-2023 recruits is imputed; and the DGR age matching in the synthetic file under-weights young recruits. Running it on `MOZ_2024_Contributors_AnexoA.dta` (full microdata, weight 1, scaled afterwards) avoids the last point.

### 04 Transition (entry/exit) hazards (not estimable; two options)
The script estimates entry and exit hazards from annual months worked (`dens`) varying over years. Mozambique has `dens = 12` for everybody and no exits, so there is nothing to estimate.
- **Preferred:** `labor_market_mode = 2` in the build script (closed workforce), which skips Stage 5's hazards and does not load these models (design memo 2.1).
- **Interim, no change to the build script:** save intercept-only cloglog models under the expected names `job_exit_model_MOZ_10_ANNUAL_DATA_VERY_LOW` and `job_entry_model_MOZ_10_ANNUAL_DATA_VERY_LOW`. Exit near 0, entry near 1, fitted on a small artificial dataset with the same outcome names, so `predict, xb` returns a constant. Then set `emp_rate` to 1 in a MOZ labour-market file. The hazards are floored at 0.0001 a month (about 0.1% a year), so there is a little artificial churn; acceptable as a stopgap.

### 05 Life-cycle wage growth (not estimable as designed; two options)
The script needs individual wages over time. Mozambique has one year.
- **Preferred (simple):** no life-cycle model, `relative_wage_growth = 100` (design memo 2.8). Everyone's wage grows at the aggregate rate.
- **Alternative (cross-sectional profile):** a `05 - MOZ` variant that takes the 2024 wage by single age x sex x wage decile and treats the slope between adjacent ages as the age effect. It expresses that slope relative to the average slope and fits the same regression form (`i.wage_decile##i.gender##c.age_m##c.age_m##c.age_m`) so the saved estimates plug into the build script unchanged (`lifecycle_wages_MOZ_cage`). The build script rescales all wages each year to the aggregate wage growth (lines 2490-2510), so the profile only redistributes growth across ages. Caveats: cohort effects (the 2022 TSU regrading flattened the scale); the seniority supplement (`DIUTURNIDADE`, in steps of 10% of base) is the clearest observed age-related growth and could instead be modelled directly.

### 07 + 08 Retirement database and model (feasible, recommended)
07 (AGE ONLY) rebuilds, by sex x birth year x year, the eligible population and the number of new old-age pensioners, corrected for mortality; 08 fits the cloglog GLM and saves `retirement_model_<country>_ANNUAL_DATA_VERY_LOW_AGE_ONLY`. Both data sources exist:
- **Retirees:** `MOZ_2024_Pensioners.dta` has old-age pensions with age and start year. Rename `retire_year` to `startyear`; `pension_type` and `pension_class` already carry the labels "Old-age" and "DB" that 07 decodes.
- **Stayers:** 07 expects `annual_MOZ` with `id gender yob year dens los` over several years. Build it from the 2024 cross-section by expanding each person backwards to their start year (rows for 2015-2024, `los` reduced by 12 per year, `dens = 12`): with no exits other than retirement and death, this is exactly what an annual panel of stayers would show.
- **Parameters:** `retage_earliest = 50` (the model's early age; or 55 if the very small rates at 50-54 make the fit unstable), `retage_male = retage_female = 60`, `retcont_min = 180` months (15 years).
- **Scaling:** 07 calibrates the sample to `001-Data Aggregates` (numA); for Mozambique use `calibrate_scale = 0` with `manual_scale = 10` on the synthetic file (or 1 on the full microdata scaled to 526,646 / 500,897).
- **Mortality:** `mortality_obs_MOZ.csv` (copy into `Input/Defaults/mortality_obs`).
- **08:** run as is. The `i.age_at_normal` term (age 60 and over) captures the jump at the mandatory age.
- **In the build script:** keep `retirement_rule = 2`, set `retmodel_min_age = 50` (the existing local, line 218) and `retmodel_max_age = 65`. This gives a Mozambique-estimated retirement model without writing rule 3. Rule 3 is still needed for the INPS scenario tables (rates that change by year, and the 2026 age-65 law).
- Caveats: start years in the pensioner file come from the fixation year or the approval date (your prep uses the approval year when valid) and lag the real retirement date; 2024 is a partial year (188 old-age starts by September) and should be left out (`years_avg` from 2015-2023); entry dates for 13% of contributors are imputed, which affects who is "eligible" in earlier years.

## 4. Order
1. Copy the MOZ default files; rename `retire_year` to `startyear` in the pensioner file.
2. 07 + 08 (retirement): biggest effect, data available.
3. 03 (entrant profile).
4. 04 and 05: switches in the build script (preferred) or the stopgaps above.
