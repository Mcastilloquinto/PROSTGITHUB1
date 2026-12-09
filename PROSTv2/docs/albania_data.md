# Albania: the data and how they are prepared

Status at 18 November 2026: stage 1 of the Albanian plan is complete (cleaning, contribution
histories, macro-economic and demographic inputs).
The plan is in `CHANGELOG.md`, section "Albania"; the open points and the decisions are in
`docs/open_questions_albania.md`.

## Folders

| Folder | Content | Rule |
|---|---|---|
| `Albania\Data\2022`, `Albania\Docs` | Files received from SII, rules note, PFR, PROST 15 baseline | Read-only |
| `Albania\Code` | Pre-processing scripts | |
| `Albania\Inputs` | Files the model and the later steps read; `RAW\` holds csv copies of the workbooks | |
| `Albania\Outputs` | Logs and check tables | |

## What SII provided

| File | Content | Rows |
|---|---|---|
| `Contributors.csv` | Jobs with a contribution declared in **June 2022** (employees and urban self-employed): sex, birth date, gross and contributory wage, employee and employer contribution | 662,667 jobs, 656,123 persons |
| `self employed in rural.xlsx` | Rural self-employed, June 2022, highland or lowland | 25,731 rows, 25,624 persons |
| `Supplementary Scheme_Contributors_12.2022.xlsx` | Contributors to the supplementary schemes, December 2022 | 27,661 |
| `Old Age Beneficiaries.xlsx` | Old-age pensions in payment, with months contributed per year for recent awards | 573,878 |
| `DISABLED (1).xlsx` | Disability pensions in payment | 64,584 |
| `SURVIVOR (1).xlsx` | Survivor pensions in payment, with the relation to the deceased | 39,455 |
| Supplementary beneficiary workbooks (4) | Supplementary pensions by law | not used yet |
| Two aggregate workbooks, `Migracioni.xlsx` | Totals 2018–2022, rules, migration | controls |

Not in the data: affiliates who did not contribute in June 2022; length of service of contributors;
wages of any other month; an identifier shared by contributors and pensioners.

## Scripts (run in this order)

| Script in `Albania\Code` | Output | What it does |
|---|---|---|
| `00 - ALB - Convert workbooks to csv.py` | `Inputs\RAW\*.csv` | Copies the sheets to csv unchanged (the old-age workbook is 280 MB; if it is open in Excel the values are read from Excel) |
| `00000 - ALB - Clean and combine contributor Data.do` | `Inputs\ALB_2022_Contributors_clean.dta` | One row per person; category of contributor; ceiling; flags. Nothing dropped |
| `00001 - ALB - Clean pensioner Data.do` | `Inputs\ALB_2022_Pensioners.dta`, `Inputs\ALB_2022_OldAge_history_raw.dta` | Three pension files in the model's layout; pension split into scheme pension, compensations and supplementary; repairs flagged |
| `00002 - ALB - Build contribution histories.do` | `Inputs\ALB_contribution_histories.dta` | One row per pensioner and year 1995 to the year before the award |
| `00003 - ALB - Build macro and demographic inputs.py` | `Inputs\macro_assumptions_ALB.csv`, `Inputs\Defaults\...` | Population, mortality, life expectancy and inflation from PROST 15; GDP from the Generic defaults (IMF) then PROST 15 growth; real wage growth from PROST 15 |
| `00004 - ALB - Build base-year affiliates.py` | `Inputs\synthetic_affiliates_ALB_{100,1}pct_annualized.dta`, `Inputs\Defaults\affiliation\affiliation_ALB.csv`, `Inputs\labor_market_assumptions_ALB.csv` | Base-year affiliates (C3): June contributors, people who contributed in 2022 but not in June, inactive people who will retire; service from donor histories; mothers' group; affiliation rates (C5); employment target |
| `00005 - ALB - Build base-year pensioners.py` | `Inputs\synthetic_pensioners_ALB_{100,1}pct.dta` | Pensions in payment (C4), weights to the SII totals, end age of child pensions |
| `00006 - ALB - Estimate transition rates.do` | `Inputs\Defaults\transitions\job_{entry,exit}_model_ALB.ster` | Monthly hazards in and out of contributing (C6), on the histories |
| `00007 - ALB - Life-cycle wages and entrant wages.do` | `Inputs\Defaults\lifecycle wages\...` | Age profile of wages and wages of new entrants (C7) |
| `00008 - ALB - Retirement rates and survivor parameters.py` | `Inputs\Defaults\retirement\retirement_rates_ALB.csv`, `Inputs\Defaults\survivors\survivor_parameters_ALB.csv` | Retirement rates by years from the normal age (C8); survivor claim rate and family shares (C10) |
| `00009 - ALB - Entry hazard factors by age.py` | `Inputs\Defaults\transitions\entry_hazard_factors_ALB.csv` | Factors on the entry hazard by sex and age, 45-64 (AN19, option a); used only by the test variant `scenarios/ALB/an19_tests/ALB_an19a.yaml` |
| `00011 - ALB - Disability incidence.py` | `Inputs\Defaults\disability\disability_incidence_ALB.csv` | Annual chance of a disability pension for a covered affiliate, by sex and age (awards 2016-2022 / covered affiliates 2022); shares partial and with care (stage D1) |
| `00013 - ALB - Lifetime wage decile of the contribution histories.py` | `Inputs\ALB_history_lifetime_decile.dta` | Career reference wage backed out of the starting pension of each history (rank of the pension per year of service within sex and award year; pensions at the minimum at the bottom): lifetime wage decile of the histories |
| `00014 - ALB - Estimate transition rates (lifetime decile).do` | `Inputs\Defaults\transitions\job_{entry,exit}_model_ALB_LIFETIME_DECILE.ster` | Copy of 00006 with the lifetime decile in both models (used by the baseline since 19 Nov 2026); run after 00013 |
| `00012 - ALB - Wage steps by lifetime decile (base-year wages).py` | `Inputs\Defaults\lifecycle wages\wage_steps_ALB.csv` | Wage steps by sex, age and lifetime decile within sex and age (docs/wage_decile_plan.md); run after 00004 |
| `00010 - ALB - Cohort fertility from UN WPP.py` | `Inputs\Defaults\fertility\cohort_fertility_ALB.csv` | Completed fertility by year of birth, 1935-2051 (UN WPP 2024, medium variant). Read by 00004 for the share of women in the mothers' route; run 00010 before 00004 |

Each Stata script writes a log and a check table to `Albania\Outputs`. Run headless from PowerShell
with a working directory other than `Outputs` (Stata's own batch log has the name of the do-file).

## Contributors (June 2022)

| | Number |
|---|---|
| Persons in the cleaned file | 681,747 |
| Employees | 587,491 |
| Urban self-employed (0% + 23% on the main job) | 67,283 |
| Rural self-employed, highland / lowland | 7,020 / 19,953 |
| With a contributory wage in June | 664,509 |
| Jobs declared with a zero wage | 18,811 |
| of which with a contribution: wage inferred (`wage_inferred`) | 1,373 |
| of which with no contribution: kept as affiliates not contributing in June (`wage_zero`) | 17,438 jobs, 17,238 persons |
| With more than one job (wages added) | 6,504 |
| Capped at the ceiling of 141,133 after adding jobs | 6,130 |
| Employees and urban self-employed exactly on the minimum wage of 32,000 | 175,243 |
| Aged 65 or over | 13,622 |

Zero-wage jobs with a contribution (decision of 18 November 2026): all 1,373 carry exactly ALL
3,200, the own payment of a lowland rural self-employed person (1,319 in the employer column, 54 in
the employee column). They receive the minimum wage as contributory wage, the category rural
lowland and a state subsidy of 4,160. 27 of them also have a waged job, which stays their main job.

Mean contributory wage of employees and urban self-employed: ALL 52,932 a month. Contributions of
the month (persons, employers and the rural subsidy, all branches): ALL 8,421 million, or 101,052
million over twelve months, against the reported revenue of 103,269 million in 2022 (98%).

Against the aggregates: SII counts 686,756 employees and 62,070 rural self-employed on average over
2022, the PFR 716,427 contributors. The June files hold 656,123 and 25,624. The model reproduces the
June count for a month and the SII yearly figures for the year (decision of 18 November 2026).

The identifier of the supplementary contributor file has the same form as the SNN but matches only
347 of 27,557 persons in the June file, so the supplementary law is not attached yet (last stage).

## Pensioners (2022)

| Type | File | SII aggregate | Mean scheme pension | SII mean | Yearly scheme pension | SII spending |
|---|---|---|---|---|---|---|
| Old age | 573,878 | 572,736 | 17,017 | 16,970 | 117,186 million | 109,705 million |
| Disability | 64,584 | 67,167 | 16,728 | 16,507 | 12,964 million | 12,394 million |
| Survivors | 39,455 | 47,020 | 9,241 | 8,616 | 4,375 million | 4,361 million |

Twelve times the December pensions is above the spending of the year because pensions were raised
during 2022 and the number of pensioners grew. Compensations paid by the state budget add ALL 8,615
million a year and supplementary pensions 2,480 million; both are kept in their own columns.

Pensions that started in 2022: old age 30,619 (SII reports 35,288 new), disability 1,584 (2,541),
survivors 1,265 (1,745). The files seem to have been drawn before all awards of 2022 were entered.

Kinds of old-age pension: full 421,375; partial 105,922; mothers with many children 37,179; early or
reduced 4,678; other 4,724. Survivors: spouses 30,581 plus those set from age; children 8,304;
parents and others 241. The share paid is 100% for 16,332, 50% for 19,062, 75% for 1,600 and 25% for
2,423. A row is a family: 100% is a spouse with two children, 75% a spouse with one child (user,
18 November 2026). Step C10 has to split these rows so that the children's part ends on time.

Repairs (every one flagged, no record dropped): year of award outside 1950–2022 for 407 rows; birth
year for 1; service above 60 years set to missing for 73; a compensation above ALL 500,000 set to
zero for 1; relation of a survivor missing for 329 (child if the pension started by age 25, else
spouse). The disability workbook ends with a line of column totals, which is not a record.

## Contribution histories

216,574 old-age pensions carry the months contributed before 1994 and in each year 1995–2022: 97–98%
of the awards of 2016–2022 and about 10% of those of 2014–2015. The person-year file has 5,204,471
rows (1995 to the year before the award). The service implied by the history is within 12 months of
the service the pension was paid on for 195,441 pensions (median difference 7 months).

Share of future pensioners contributing in a year, and their service at the start of the year:

| Age | Men: share | Men: service (years) | Women: share | Women: service (years) |
|---|---|---|---|---|
| 40 | 63% | 19.2 | 63% | 17.5 |
| 45 | 61% | 22.7 | 57% | 20.4 |
| 50 | 57% | 25.6 | 50% | 23.1 |
| 55 | 47% | 28.1 | 43% | 25.3 |
| 60 | 40% | 30.1 | 43% | 26.6 |

Those who contribute do so for about 11.4 months of the year. So even among people who reach a
pension, 40 to 60% do not contribute in a given year after age 40: the affiliates missing from the
June file are a large group. Limits: everyone in the file reached a pension; they were born about
1950 to 1962; ages below about 35 are hardly observed; there are no wages.

## Macro-economic and demographic inputs

Sources (user decisions of 18 November 2026): the default files of `Generic\Input\Defaults` wherever
they cover the series; the PROST 15 baseline of 1 March 2025 for what they do not hold and for the
population, mortality and life expectancy (census 2023 base); years beyond both are extrapolated. Written by `00003 - ALB - Build macro and demographic inputs.py` in
the layouts of the Mozambican files.

| File in `Albania\Inputs` | Years | Taken from |
|---|---|---|
| `Defaults\population\population_ALB.csv` | 2022–2101 | PROST 15 projection (census 2023 base) 2022–2080. 2081–2101: the 2080 value by age and sex × the default (UN) projection of the year ÷ its 2080 value |
| `Defaults\mortality\mortality_ALB.csv` | 2022–2100 | PROST 15 (input workbook, sheet `MortalityRates`) |
| `Defaults\life-expectancy\life_expectancy_ALB.csv` | 2022–2100 | PROST 15 (sheets `Full_LE_M`, `Full_LE_F`) to 2080; 2081–2100: the 2080 value times the ratio of the life expectancy computed from the PROST 15 mortality rates of the year to that of 2080 |
| `macro_assumptions_ALB.csv`: inflation | 2019–2100 | 2019–2021: defaults (observed). 2022–2080: PROST 15; the 2080 value afterwards (AN10) |
| real GDP growth and nominal GDP | 2019–2100 | Defaults (IMF WEO October 2026) to 2031; PROST 15 growth 2032–2080; the 2080 growth held afterwards. Nominal GDP after 2031 = previous year × (1 + real growth) × (1 + inflation) |
| real wage growth | 2019–2100 | 2019–2021: SII average contributory wage and inflation. 2022–2080: PROST 15 ("productivity growth of the minimum wage worker"). After 2080: the 2080 value held. **To be revisited** |

| Check | Value |
|---|---|
| Population 2022 / 2050 / 2080 / 2100 | 2.405 / 1.715 / 1.145 / 0.861 million |
| The default (UN) projection, not used, 2024 / 2050 / 2080 / 2100 | 2.802 / 2.251 / 1.596 / 1.193 million: 19%, 31%, 39% and 39% higher |
| People aged 65 or over per 100 aged 15–64, 2022 / 2050 / 2080 / 2100 | 29 / 66 / 74 / 74 |
| Life expectancy at 65, men, 2022 / 2050 / 2080 / 2100 | 17.0 / 20.7 / 23.5 / 25.4 years (default UN series 2050 / 2080 / 2100: 21.0 / 23.9 / 25.5) |
| Life expectancy at 65, women, 2022 / 2050 / 2080 / 2100 | 18.9 / 21.9 / 24.7 / 26.4 years (default UN series: 22.2 / 25.1 / 27.0) |
| Inflation / real wage growth / real GDP growth, 2023 | 4.8% / 9.1% / 4.0% |
| The same, 2030 | 3.0% / 4.1% / 3.2% |
| The same, 2080 and after | 3.0% / 2.3% / 1.0% |
| GDP 2022 / 2031 | ALL 2,151 / 3,825 billion |

Points to know (also in `docs/open_questions_albania.md`):

- **Population.** The census-based projection of PROST 15 is used (user decision, AN9): 2.40 million
  people in 2022, against 2.83 million in the UN series, which had not yet taken in emigration.
  Mortality and life expectancy are also those of PROST 15 (AN18), so population and deaths rest
  on the same assumptions.
- Real wage growth is high in the first years (9.1% in 2023, 11.4% in 2024) and is to be revisited.
- Inflation is that of PROST 15 (AN10): 2.0% in the long run (3.0% in the defaults).
- Fertility and migration are not separate files: the engine reads the population projection.

## Base-year files and behaviour (stage 3)

Scenario `scenarios/ALB/baseline.yaml` (1% sample, 2023-2100). Each script states its method in its header;
checks in `Albania\Outputs\ALB_baseyear_affiliates_checks.csv`, `ALB_baseyear_pensioners_checks.csv`,
`ALB_retirement_survivor_checks.csv`, `ALB_transitions.log`, `ALB_lifecycle_wages.log`.

### Affiliates (00004)

| Group | Persons | Months in 2022 | Service (years) | Mean age |
|---|---:|---:|---:|---:|
| June contributors | 664,509 | 11.7 | 20.0 | 41.3 |
| Declared in June with no wage (contributed in other months) | 17,238 | 5.2 | 10.0 | 37.0 |
| Contributed in 2022, not in June (to the SII yearly totals 686,756 + 62,070) | 67,079 | 5.2 | 15.7 | 45.1 |
| Did not contribute in 2022, will retire | 265,527 | 0 | 15.7 | 54.2 |
| **Total** | **1,014,353** | | | |

- People who contributed in 2022: 748,826 (the SII total). Mean service at 55-64: 26.7 years (men),
  23.9 (women); new old-age pensions of 2022 had 27 years.
- Service: from a donor of the same sex and age among the pensioners' histories; the career runs
  from the donor's age of entry, with service before 1995 only for the years the person was old enough
  then, and the donor's density since 1995 afterwards.
- Inactive people who will retire: 141,876 men and 123,651 women (127,920 and 105,317 at ages 45-64).
- Mothers' group (route of Art. 93): 3.4% of women (1.15% of the old-age awards to women 2016-2022
  were of this kind; 34% of women aged 55 have 30 years of service). To calibrate against the run.
- Affiliation rates: rise of the share affiliated from one age to the next, ages 15-40; about 25,900
  new affiliates a year at the 2022 population.
- Employment target: 67.7% of the affiliates' months are contributed (2022), held.

### Pensioners (00005)

Weights to the SII totals (572,736 / 67,167 / 47,020). Pensions at the end-2022 level: ALL 135,650
million a year (SII spending 2022: 126,807 million; pensions rose during 2022, AD8). Child survivor
pensions end at 18 (25 for those aged 18-24); 537 child pensions of people aged 25 or more stay for life.

### Behaviour (00006-00008)

- Transitions: the Generic annual-data method on the histories, without the wage decile (no wages).
- Wages: cubic age profile on June employees between the minimum wage and the ceiling; entrant
  wages from people affiliated for at most two years.
- Retirement rates (share of the eligible who retire, by years from the normal age): men 99% at the
  normal age, then 42%, 27%, 28% a year; women 87% at the age, 83% the year after; mothers' route
  47%, 40%, 25% at 6, 5, 4 years before the age; the early route below 1% a year.
- Survivors: claim rate 5.8% of the deaths of pensioners and of affiliates with 15 years (1,745
  awards in 2022); 18% of awards go to more than one person; 31% to children only.
