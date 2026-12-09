# Variable dictionary

Built by `tools/build_variable_dictionary.py` from the engine code, the golden output files and
`docs/variable_notes.csv` (the hand-written meanings: edit that file, then rerun the script).
Full table: `docs/variable_dictionary.csv` (320 variables; 65 still marked `TODO: describe`).

Codes: `status` 1 = alive and affiliated, 2 = retired, 3 = disabled, 4 = widowed, 99 = dead; `gender` 1 = male,
2 = female; `pension_class` 1 = DB, 2 = DC; `pension_type` 1 = old age, 3 = survivor; 99 / 999 = total rows.
Money is in local currency a month unless the unit says otherwise.

## Variables in the output files (269)

| variable | unit | meaning | created in | outputs |
|---|---|---|---|---|
| `admin_costs` | LCU a year | Administration costs (admin_share x revenue) | `report/financing.do:43` | financing |
| `admin_costs_pct_gdp` | percent of GDP | Administration costs | `input data or reporting step` | financing |
| `admin_share` | fraction | Administration costs as a share of contribution revenue (scenario) | `input data or reporting step` | financing |
| `affiliate_id` |  | Row number in the ANEXO A file (the file has no ID) | `input data or reporting step` | pensions |
| `affiliates` |  | Number of affilates | `setup/baseyear_affiliates.do:380` | affiliates (final year) |
| `age` | years | Age in the year | `input data or reporting step` | affiliates (final year); pensions; affiliate yearly totals; affiliate yearly breakdowns |
| `age_at_retirement` |  | TODO: describe | `input data or reporting step` | pensions |
| `age_died` | years | Age at death of the pensioner | `setup/baseyear_pensioners.do:72` | pensions |
| `age_gap` |  | Years until eligible for pension (on basis of age) | `setup/baseyear_affiliates.do:202` | affiliates (final year) |
| `age_grp` | years | Lower bound of the five-year age group (width set in engine/constants.do) | `programs/prost_survivors.do:132` | affiliates (final year); pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `age_grp_capped` |  | Age grouping, capped for older workers (where data is thin) | `setup/baseyear_affiliates.do:232` | affiliates (final year) |
| `age_m` |  | Topcode age at higher level of reliable support in lifecycle model | `setup/baseyear_affiliates.do:342` | affiliates (final year) |
| `age_merge` |  | For merging to transitions database (that has 3 groups in it) | `setup/baseyear_affiliates.do:218` | affiliates (final year) |
| `age_retired` |  | Record the age and wage at retirement | `sim/retirees_to_pensioners.do:32` | pensions |
| `average_wage` | LCU a month | Average wage of all contributors in the year (denominator of income_adequacy). In the pensioner yearly tables: weighted, over the records that have a value (before 6 Dec 2026: unweighted, over all records; Marola) | `report/pensioner_inyear.do` | affiliates (final year); pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `avg_age` | years | Average age (weighted) | `report/affiliate_inyear.do:214` | affiliate yearly totals |
| `avg_db_covered_wage` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `avg_dc_covered_wage` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `avg_pension` | LCU a month | Average pension of the people who receive a pension, weighted (records with a pension above zero; before 6 Dec 2026: sum over all records / number of records, lump-sum-only records included, unweighted) | `report/pensioner_inyear.do` | pensioner yearly totals; pensioner yearly breakdowns |
| `avg_lumpsum` | LCU | Average lump sum of the people paid one in the year (start year = year, lump sum above zero), weighted (Marola, 6 Dec 2026) | `report/pensioner_inyear.do` | pensioner yearly totals; pensioner yearly breakdowns |
| `avg_wage_ind` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `balance` | LCU a year | Revenue minus spending minus administration costs; the old-age pensions paid from the individual accounts (`dc_paid_accounts`) are left out (Marola, 6 Dec 2026; before, they were in) | `report/financing.do` | financing |
| `balance_pct_gdp` | percent of GDP | Balance | `input data or reporting step` | financing |
| `benefit_now` |  | Annual pension benefit if retiring now | `setup/baseyear_affiliates.do:329` | affiliates (final year) |
| `birthmonth` |  | Month someone was born (randomly assigned) | `setup/baseyear_affiliates.do:97` | affiliates (final year) |
| `contrib_employee` | LCU a year | Employee contributions | `report/financing.do:38` | financing |
| `contrib_employee_pct_gdp` | percent of GDP | Employee contributions | `input data or reporting step` | financing |
| `contrib_employer` | LCU a year | Employer contributions at the rate actually paid | `report/financing.do:39` | financing |
| `contrib_employer_legal` | LCU a year | Employer contributions at the legal rate | `report/financing.do:40` | financing |
| `contrib_employer_pct_gdp` | percent of GDP | Employer contributions actually paid | `input data or reporting step` | financing |
| `contrib_real_cum` |  | TODO: describe | `input data or reporting step` | affiliates (final year); pensions |
| `contrib_wage_bill` | LCU a year | Financing report: wages on which contributions are due | `input data or reporting step` | financing |
| `contribution_density` | share | Months of service divided by months of affiliation (los / loa) | `report/affiliate_inyear.do:218` | affiliates (final year); pensions; affiliate yearly totals; affiliate yearly breakdowns |
| `contributors` | person-years | Financing report: contributors in full-year equivalents | `input data or reporting step` | financing |
| `db_accrual_max` |  | Maximum accrual rate | `setup/baseyear_affiliates.do:277` | affiliates (final year) |
| `db_accrual_rate` |  | Annual accrual rate (not used in the replacement rate) | `setup/baseyear_affiliates.do:274` | affiliates (final year) |
| `db_annuity_factor` |  | Annuity factor for DB pension plan [current year] | `setup/baseyear_affiliates.do:272` | affiliates (final year) |
| `db_annuity_factor_next` |  | Annuity factor for DB pension plan when contributing for another year [expected, next year] | `setup/baseyear_affiliates.do:287` | affiliates (final year) |
| `db_covered_wage` |  | Covered wage used for DB pension benefit calculations. | `setup/baseyear_affiliates.do:290` | affiliates (final year) |
| `db_early_penalty` |  | Share of the pension lost per year of retirement before the normal age | `setup/baseyear_affiliates.do:278` | affiliates (final year) |
| `db_gov_pension` | LCU a month | Top-up that brings a DB pension to the minimum pension | `programs/prost_survivors.do:129` | affiliates (final year); pensions |
| `db_late_bonus` |  | Annual increment to the rate per year of service beyond the minimum requirement | `setup/baseyear_affiliates.do:279` | affiliates (final year) |
| `db_min_service_req` |  | Minimum service reqirement | `setup/baseyear_affiliates.do:276` | affiliates (final year) |
| `db_pension_benefit` | LCU a month | DB pension after the minimum and maximum; 0 if not eligible or not in the DB scheme | `programs/prost_survivors.do:119` | affiliates (final year); pensions |
| `db_pension_benefit_base` |  | Monthly pension benefit (before applying minmax) [current year] | `setup/baseyear_affiliates.do:270` | affiliates (final year) |
| `db_pension_benefit_base_next` |  | Monthly pension benefit (before applying minmax) [expected, next year] | `setup/baseyear_affiliates.do:285` | affiliates (final year) |
| `db_pension_benefit_next` |  | Monthly pension benefit [expected, next year] | `setup/baseyear_affiliates.do:286` | affiliates (final year) |
| `db_pension_elig` |  | Defined benefit - Overall eligibility [current year] | `setup/baseyear_affiliates.do:248` | affiliates (final year) |
| `db_pension_elig_age` |  | Defined benefit - Eligible on the basis of age [current year] | `setup/baseyear_affiliates.do:246` | affiliates (final year) |
| `db_pension_elig_age_next` |  | Defined benefit - Eligible on the basis of age [expected, next year] | `setup/baseyear_affiliates.do:251` | affiliates (final year) |
| `db_pension_elig_early` |  | Defined benefit - Early retirement restirctions [current year] | `setup/baseyear_affiliates.do:247` | affiliates (final year) |
| `db_pension_elig_early_next` |  | Defined benefit - Early retirement restirctions [expected, next year] | `setup/baseyear_affiliates.do:252` | affiliates (final year) |
| `db_pension_elig_mincont` |  | Defined benefit - Eligible on the basis of contributions [current year] | `setup/baseyear_affiliates.do:245` | affiliates (final year) |
| `db_pension_elig_mincont_next` |  | Defined benefit - Eligible on the basis of contributions [expected, next year] | `setup/baseyear_affiliates.do:250` | affiliates (final year) |
| `db_pension_elig_next` |  | Defined benefit - Overall eligibility [expected, next year] | `setup/baseyear_affiliates.do:253` | affiliates (final year) |
| `db_pension_maxpen` |  | Maximum pension amount | `setup/baseyear_affiliates.do:296` | affiliates (final year); pensions |
| `db_pension_minpen` |  | Minimum pension amount | `setup/baseyear_affiliates.do:295` | affiliates (final year); pensions |
| `db_replacement_rate` |  | Calculated pension replacement rate [current year] | `setup/baseyear_affiliates.do:269` | affiliates (final year); pensions |
| `db_replacement_rate_next` |  | Calculated pension replacement rate [expected, next year] | `setup/baseyear_affiliates.do:284` | affiliates (final year) |
| `db_standard_rate` |  | Basic rate of the wage group (rate at the minimum service requirement) | `setup/baseyear_affiliates.do:275` | affiliates (final year) |
| `db_years_early` | years | Years before the normal retirement age at retirement. In the pensioner yearly tables: weighted, over the records that have a value, zero included (before 6 Dec 2026: unweighted, over all records; Marola) | `report/pensioner_inyear.do` | affiliates (final year); pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `db_years_early_next` |  | Number of years before regular retirement age [expected, next year] | `setup/baseyear_affiliates.do:282` | affiliates (final year) |
| `db_years_late` | years | Years after the normal retirement age at retirement. In the pensioner yearly tables: weighted, over the records that have a value, zero included (before 6 Dec 2026: unweighted, over all records; Marola) | `report/pensioner_inyear.do` | affiliates (final year); pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `db_years_late_next` |  | Number of years after regular retirement age [expected, next year] | `setup/baseyear_affiliates.do:283` | affiliates (final year) |
| `dc_annuity` |  | Current value of DC annuity | `setup/baseyear_affiliates.do:322` | affiliates (final year) |
| `dc_annuity_factor` |  | Annuity factor for DC pension plan | `setup/baseyear_affiliates.do:320` | affiliates (final year); pensions |
| `dc_annuity_factor_next` |  | Annuity factor for DC pension plan when contributing for another year | `setup/baseyear_affiliates.do:321` | affiliates (final year) |
| `dc_contributions` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `dc_covered_wage` |  | Covered wage for DC pension plan | `setup/baseyear_affiliates.do:304` | affiliates (final year) |
| `dc_employee_ssc` |  | Employee pension contributions | `setup/baseyear_affiliates.do:310` | affiliates (final year) |
| `dc_employer_ssc` |  | Employer pension contributions | `setup/baseyear_affiliates.do:309` | affiliates (final year) |
| `dc_gov_pension` | LCU a month | Top-up that brings a DC pension to the minimum pension | `programs/prost_survivors.do:130` | affiliates (final year); pensions |
| `dc_government_ssc` |  | Government pension contributions | `setup/baseyear_affiliates.do:311` | affiliates (final year) |
| `dc_pension_benefit` | LCU a month | DC pension (annuity bought by the account) after the minimum and maximum; 0 if not eligible or not in the DC scheme | `programs/prost_survivors.do:120` | affiliates (final year); pensions |
| `dc_pension_elig` |  | Defined contribution - Overall eligibility | `setup/baseyear_affiliates.do:259` | affiliates (final year) |
| `dc_pension_elig_age` |  | Defined contribution - Eligible on the basis of age | `setup/baseyear_affiliates.do:257` | affiliates (final year) |
| `dc_pension_elig_early` |  | Defined contribution - Eligible based on early retirement rules | `setup/baseyear_affiliates.do:258` | affiliates (final year) |
| `dc_pension_elig_mincont` |  | Defined contribution - Eligible on the basis of contributions | `setup/baseyear_affiliates.do:255` | affiliates (final year) |
| `dc_pension_elig_minpen` |  | Defined contribution - Eligible on the basis of achieving minimum pension amount | `setup/baseyear_affiliates.do:256` | affiliates (final year) |
| `dc_pension_maxpen` |  | Maximum pension amount | `setup/baseyear_affiliates.do:319` | affiliates (final year); pensions |
| `dc_pension_minpen` |  | Minimum pension amount | `setup/baseyear_affiliates.do:318` | affiliates (final year); pensions |
| `dc_total_contrib` |  | Total pension contributions | `setup/baseyear_affiliates.do:312` | affiliates (final year) |
| `deathmonth` |  | Month person died (randomly assigned) | `setup/baseyear_affiliates.do:98` | affiliates (final year); pensions |
| `deathyear` |  | Year person died | `setup/baseyear_affiliates.do:94` | affiliates (final year); pensions |
| `debug_db_revalorization_rate` | fraction | Revaluation rate of past wages in the year (diagnostic) | `setup/baseyear_affiliates.do:344` | affiliates (final year); pensions |
| `debug_mpi_rate` | fraction | Minimum-pension index of the year (diagnostic) | `setup/baseyear_affiliates.do:345` | affiliates (final year); pensions |
| `debug_wage_growth_user` | fraction | Nominal wage growth of the year (diagnostic) | `setup/baseyear_affiliates.do:343` | affiliates (final year); pensions |
| `deceased` | persons | Deaths in the year (weighted) | `report/affiliate_inyear.do:68` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns; pensioner yearly totals; pensioner yearly breakdowns |
| `dens` | months | Months worked (with contributions) in the year; 0 to 12 | `input data or reporting step` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `density_decile` |  | 10 quantiles of contribution_density | `input data or reporting step` | affiliates (final year) |
| `died_flag` | flag | 1 = the pension ended by death in the year | `setup/baseyear_pensioners.do:91` | pensions |
| `disabled` | persons | Disability pensions (always 0: disability is not modelled) | `report/affiliate_inyear.do:66` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns; pensioner yearly totals; pensioner yearly breakdowns |
| `emp_rate` |  | TODO: describe | `load/labour_market.do:91` | affiliates (final year) |
| `employee_ssc_rate` |  | Effective employee pension contribution rate | `setup/baseyear_affiliates.do:308` | affiliates (final year) |
| `employer_ssc_rate` |  | Effective employer pension contribution rate | `setup/baseyear_affiliates.do:305` | affiliates (final year) |
| `employment` |  | Number of affiliates who are contributing ("working") | `setup/baseyear_affiliates.do:381` | affiliates (final year) |
| `employment_rate` |  | "Employment rate": Share of affiliates who are working | `report/affiliate_inyear.do:220` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `exiter` |  | Flag: 1 = exiting formal work (dens > 0 last year, dens == 0 this year) | `setup/baseyear_affiliates.do:220` | affiliates (final year) |
| `exiters` |  | Number of exiters | `setup/baseyear_affiliates.do:386` | affiliates (final year) |
| `exits_target` |  | Target number of exists (assuming inflows match outflows) | `setup/baseyear_affiliates.do:387` | affiliates (final year) |
| `expected_exits` |  | TODO: describe | `setup/baseyear_affiliates.do:391` | affiliates (final year) |
| `expected_reentrants` |  | TODO: describe | `setup/baseyear_affiliates.do:390` | affiliates (final year) |
| `flag_age_le24` |  | Person aged less than 24, raw data lists as an error | `input data or reporting step` | pensions |
| `flag_age_too_high` |  | Person aged more than 100 (improbable) | `input data or reporting step` | pensions |
| `flag_age_too_low` |  | Old age pensioner aged less than 50 (improbable) | `input data or reporting step` | pensions |
| `flag_benefit_imputed` |  | Zero- and low-benefit amounts replaced by the median | `input data or reporting step` | pensions |
| `flag_dob_default` |  | Raw birth date is a fill-in default (pattern A or B) | `input data or reporting step` | pensions |
| `flag_dob_imputed` |  | Birth year imputed from the age at pension start of a donor | `input data or reporting step` | pensions |
| `flag_old_age_early` |  | Old age pensioner started before they were 40 (inprobable) | `input data or reporting step` | pensions |
| `flag_start_before_birth` |  | Person retires before they are born | `input data or reporting step` | pensions |
| `gdp_lcu_billions` | LCU billions | Nominal GDP of the year | `report/financing.do:55` | financing |
| `gender` | code | 1 = male; 2 = female | `load/mortality_life_expectancy.do:24` | affiliates (final year); pensions; affiliate yearly totals; affiliate yearly breakdowns; pensioner yearly totals; pensioner yearly breakdowns |
| `gets_lumpsum` | flag | 1 = leaves with a lump sum and no pension | `programs/prost_survivors.do:127` | affiliates (final year); pensions |
| `gov_minpen_subsidy` | LCU a month | Minimum-pension top-up reported as a government subsidy (0 when the scheme pays the top-up) | `programs/prost_survivors.do:128` | pensions |
| `gov_subsidy` |  | Government subsidies | `setup/baseyear_affiliates.do:306` | affiliates (final year) |
| `government_pension_subsidy` | LCU a month | Sum of the minimum-pension top-ups reported as government subsidy (weighted) | `report/pensioner_inyear.do:74` | pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `government_ssc_rate` |  | Effective government pension contribution rate | `setup/baseyear_affiliates.do:307` | affiliates (final year) |
| `group` |  | Merging group (1 = age constrainted, 2 = service constrained, 3 = no hope) | `setup/baseyear_affiliates.do:217` | affiliates (final year) |
| `has_lumpsum` | persons | People who left with a lump sum (weighted) | `report/pensioner_inyear.do:73` | pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `has_min_pension` | persons | Pensions raised to the minimum pension (weighted) | `report/pensioner_inyear.do:72` | pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `hire_year` |  | Year of first affiliation (chart data) | `sim/retirees_to_pensioners.do:82` | pensions |
| `iacc` | LCU | Balance of the individual DC account (nominal) | `input data or reporting step` | affiliates (final year); pensions |
| `id` |  | Identifier of the affiliate (new affiliates continue the numbering) | `input data or reporting step` | affiliates (final year); pensions |
| `implicit_tax` |  | Implicit tax rate (Gruber-Wise: normalised by annual earnings) | `setup/baseyear_affiliates.do:331` | affiliates (final year) |
| `implied_retage` |  | Implied age that person would be eligible for retirement (if fully contributing) | `setup/baseyear_affiliates.do:216` | affiliates (final year) |
| `income_adequacy` | percent | Pension at award as a percentage of the average wage of the year. Set for pensions awarded in the projection (missing for base-year pensions, survivor pensions and lump sums). In the pensioner yearly tables: weighted, over the records with a value and a pension above zero (before 6 Dec 2026: unweighted, over all records; Marola) | `report/pensioner_inyear.do` | pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `inflow_rate` |  | Share of "unemployed" flowing into "employment" | `setup/baseyear_affiliates.do:399` | affiliates (final year) |
| `job_cat` |  | Job category (sheet job_categories: 1 other, 2 strategic career); imputed by ste | `input data or reporting step` | affiliates (final year) |
| `life_expectancy` | years | Remaining life expectancy at the current age (input table) | `input data or reporting step` | affiliates (final year); pensions |
| `loa` | months | Length of affiliation: months since first affiliation | `report/affiliate_inyear.do:216` | affiliates (final year); pensions; affiliate yearly totals; affiliate yearly breakdowns |
| `log_cod` |  | TODO: describe | `setup/baseyear_affiliates.do:394` | affiliates (final year) |
| `los` | months | Length of service: months with contributions so far | `report/affiliate_inyear.do:215` | affiliates (final year); pensions; affiliate yearly totals; affiliate yearly breakdowns |
| `los_gap` |  | Years until eligible for pension (on basis of service) | `setup/baseyear_affiliates.do:203` | affiliates (final year) |
| `los_post` |  | MOZ: service (months) in the accrual-reform period (policy accrual_reform_year) | `setup/baseyear_affiliates.do:196` | affiliates (final year) |
| `minimum_pension` | flag | 1 = the pension is raised to the minimum pension | `programs/prost_survivors.do:131` | affiliates (final year); pensions |
| `minpen_age_db` |  | Age component of minimum pension amount | `setup/baseyear_affiliates.do:292` | affiliates (final year) |
| `minpen_age_dc` |  | Age component of minimum pension amount | `setup/baseyear_affiliates.do:315` | affiliates (final year) |
| `minpen_wage_db` |  | Wage component of minimum pension amount | `setup/baseyear_affiliates.do:294` | affiliates (final year) |
| `minpen_wage_dc` |  | Wage component of minimum pension amount | `setup/baseyear_affiliates.do:317` | affiliates (final year) |
| `minpen_yos_db` |  | Service length (years) component of minimum pension amount | `setup/baseyear_affiliates.do:293` | affiliates (final year) |
| `minpen_yos_dc` |  | Service length (years) component of minimum pension amount | `setup/baseyear_affiliates.do:316` | affiliates (final year) |
| `months` |  | Beta-Binomial model: Number of months in year | `setup/baseyear_affiliates.do:224` | affiliates (final year) |
| `months_contributed_yr` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `mortality` | probability | Probability of dying in the year (input table by age sex and year) | `input data or reporting step` | affiliates (final year); pensions |
| `n_oldage` | pensions | Old-age pensions in payment | `input data or reporting step` | financing |
| `n_other` | pensions | Other pensions in payment | `input data or reporting step` | financing |
| `n_survivor` | pensions | Survivor pensions in payment | `input data or reporting step` | financing |
| `new_affiliate` |  | Flag: 1 = entering formal work for the first time | `setup/baseyear_affiliates.do:222` | affiliates (final year) |
| `new_affiliate_flag` |  | Flag for new affiliates | `setup/baseyear_affiliates.do:93` | affiliates (final year) |
| `new_affiliates` |  | Compute the affiliation rate (note: population is reported in units) | `load/new_affiliate_pool.do:31` | affiliates (final year) |
| `newly_retired` |  | TODO: describe | `report/pensioner_inyear.do:67` | pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `no_hope` |  | Indicator: person has no hope of being eligible for a pension | `setup/baseyear_affiliates.do:204` | affiliates (final year) |
| `num_affiliates` | persons | Affiliates alive in the year (weighted) | `report/affiliate_inyear.do:90` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `num_contributors` | person-years | Contributors in full-year equivalents: months worked / 12 (weighted) | `report/affiliate_inyear.do:91` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `num_exiters` | persons | Affiliates who stopped contributing in the year (weighted) | `report/affiliate_inyear.do:88` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `num_inactive` | person-years | Affiliates not contributing in full-year equivalents (weighted) | `report/affiliate_inyear.do:92` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `num_new_affiliates` | persons | New affiliates of the year (weighted) | `report/affiliate_inyear.do:69` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `num_reentrants` | persons | Affiliates who resumed contributing in the year (weighted) | `report/affiliate_inyear.do:89` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `outflow_rate` |  | Share of "employed" flowing into "unemployment" | `setup/baseyear_affiliates.do:400` | affiliates (final year) |
| `pay_periods` | number | Pension payments a year (e.g. 13 with a thirteenth payment) | `input data or reporting step` | financing |
| `pension_accrual` |  | Pension wealth Accrual = gain in pension wealth - foregone pension payment | `setup/baseyear_affiliates.do:330` | affiliates (final year) |
| `pension_age_award` |  | Age when the pension started (base-year pensioners: age in the base year) | `setup/baseyear_pensioners.do:78` | pensions |
| `pension_benefit` |  | Monthly pension benefit (MZN, net pensionable value) - imputed | `programs/prost_survivors.do:73` | pensions |
| `pension_benefit_award` |  | Monthly benefit at award (base-year pensioners: base-year amount) | `setup/baseyear_pensioners.do:77` | pensions |
| `pension_benefit_last` |  | Last monthly benefit paid (final year if still in payment) | `setup/baseyear_pensioners.do:79` | pensions |
| `pension_benefit_raw` |  | Raw Monthly pension benefit (MZN, net pensionable value) - unimputed | `input data or reporting step` | pensions |
| `pension_class` | code | Scheme of the person or pension: 1 = DB; 2 = DC | `programs/prost_survivors.do:123` | affiliates (final year); pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `pension_class_switch` |  | Option right: 1 = moved from DB (class 1) to DC (class 2) at retirement; 0 = no switch | `setup/baseyear_affiliates.do:337` | affiliates (final year); pensions |
| `pension_elig` |  | Eligible for a pension (DC or DB, depending on class) | `setup/baseyear_affiliates.do:332` | affiliates (final year) |
| `pension_end_reason` |  | Why the pension ended | `setup/baseyear_pensioners.do:81` | pensions |
| `pension_end_year` |  | Last year the pension was paid (missing = in payment at the end) | `setup/baseyear_pensioners.do:80` | pensions |
| `pension_gap` |  | Years until eligible for pension (on basis of service or age, whichever is binding) | `setup/baseyear_affiliates.do:215` | affiliates (final year) |
| `pension_id` |  | Pension type and class identifier | `programs/prost_survivors.do:125` | pensions |
| `pension_index` |  | Annual indexation parameter (user defined) | `setup/baseyear_pensioners.do:94` | pensions |
| `pension_lumpsum` |  | Lumpsum amount for those who retire with no pension eligibility | `setup/baseyear_affiliates.do:297` | affiliates (final year); pensions |
| `pension_type` | code | 1 = old-age pension; 3 = survivor pension | `programs/prost_survivors.do:124` | pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `pension_wealth` |  | Curently accumulated pension wealth | `setup/baseyear_affiliates.do:327` | affiliates (final year) |
| `pension_wealth_next` |  | Expected accumulated pension welath next year | `setup/baseyear_affiliates.do:328` | affiliates (final year) |
| `pensioner_id` |  | Identifier of the pension record | `setup/baseyear_pensioners.do:57` | pensions |
| `pensioner_source` | text | observed = base-year pensioner; projected = retired in the projection; survivor = survivor pension created by the model | `programs/prost_survivors.do:133` | pensions |
| `pindex_anchor` | percent | Anchor variable of the year (third component of the indexation rules) | `load/indexation_series.do:23` | affiliates (final year); pensions |
| `pindex_inflation` | percent | Inflation of the year (cpi of the macro assumptions) | `load/indexation_series.do:21` | affiliates (final year); pensions |
| `pindex_realwage` | percent | Real wage growth of the year | `load/indexation_series.do:22` | affiliates (final year); pensions |
| `population_total` |  | (sum) pop | `input data or reporting step` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `rate_ee` | fraction | Employee contribution rate | `input data or reporting step` | financing |
| `rate_er_legal` | fraction | Legal employer contribution rate | `input data or reporting step` | financing |
| `rate_er_paid` | fraction | Employer contribution rate actually paid (scenario) | `input data or reporting step` | financing |
| `reentrant` |  | Flag: 1 = reentering formal work (dens == 0 last year, dens > 0 this year) | `setup/baseyear_affiliates.do:221` | affiliates (final year) |
| `reentrants` |  | Number of re-entrants | `setup/baseyear_affiliates.do:384` | affiliates (final year) |
| `reentrants_target` |  | Target number of re-entrants (assuming inflows match outflows) | `setup/baseyear_affiliates.do:388` | affiliates (final year) |
| `reference_wage` | LCU a month | Reference wage of the DB formula (average of past wages by the rule of the spec). In the pensioner yearly tables: weighted, over the records that have a value (before 6 Dec 2026: unweighted, over all records; Marola) | `blocks/reference_wage.do:42` | affiliates (final year); pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `relative_wage_growth` |  | Linear prediction | `input data or reporting step` | affiliates (final year) |
| `replacement_rate` | percent | Pension at award as a percentage of the reference wage. Set for pensions awarded in the projection (missing for base-year pensions, survivor pensions and lump sums). In the pensioner yearly tables: weighted, over the records with a value and a pension above zero (before 6 Dec 2026: unweighted, over all records; Marola) | `report/pensioner_inyear.do` | pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `retage_max` | years | Retirement age of the person's job category | `sim/retirement.do:121` | affiliates (final year) |
| `retire_month` |  | Month retired | `setup/baseyear_affiliates.do:299` | affiliates (final year) |
| `retire_on_tax` |  | Decision rule for retiring (based on expected accrual of pension wealth; replaced by the retirement model if retirement_rule == 2) | `setup/baseyear_affiliates.do:333` | affiliates (final year) |
| `retire_prob` |  | Annual probability of retiring predicted by the retirement model (retirement_rule == 2) | `setup/baseyear_affiliates.do:334` | affiliates (final year) |
| `retire_year` |  | Year retired | `setup/baseyear_affiliates.do:298` | affiliates (final year); pensions |
| `retired` | persons | Affiliate tables: people retiring in the year. Pensioner tables: old-age pensions in payment (weighted) | `report/affiliate_inyear.do:65` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns; pensioner yearly totals; pensioner yearly breakdowns |
| `retirement_age` |  | Determine the earliest age at which people can retirement | `setup/baseyear_affiliates.do:205` | affiliates (final year) |
| `revenue` | LCU a year | Employee contributions plus employer contributions actually paid | `report/financing.do:41` | financing |
| `revenue_pct_gdp` | percent of GDP | Revenue | `input data or reporting step` | financing |
| `sample_pop` |  | Annual sample population count | `setup/baseyear_affiliates.do:379` | affiliates (final year) |
| `samplesize` | persons | Sum of the weights of the cell | `input data or reporting step` | affiliate yearly totals; affiliate yearly breakdowns |
| `service_gap` |  | For merging to transitions database (that has 3 groups in it) | `setup/baseyear_affiliates.do:219` | affiliates (final year) |
| `sex` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `sg_band` |  | Pension pull: band of the service still needed (0 = service met, 1 = up to 1 year ... 5 = more than 5 years) | `setup/baseyear_affiliates.do:208` | affiliates (final year) |
| `sg_years` |  | Pension pull: years of service still needed (capped at 5) | `setup/baseyear_affiliates.do:214` | affiliates (final year) |
| `sim_wage_growth` |  | Simulated wage_growth after adjusting for relative growth (age-sex-decile) | `setup/baseyear_affiliates.do:239` | affiliates (final year) |
| `source_id` |  | Record (id) in MOZ_2024_Pensioners.dta | `input data or reporting step` | pensions |
| `spell_length` |  | (max) spell_length | `input data or reporting step` | affiliates (final year) |
| `spend_death_grant` | LCU a year | Lump-sum death grants | `input data or reporting step` | financing |
| `spend_death_grant_pct_gdp` | percent of GDP | Death grants | `input data or reporting step` | financing |
| `spend_oldage` | LCU a year | Spending on old-age pensions | `input data or reporting step` | financing |
| `spend_oldage_pct_gdp` | percent of GDP | Spending on old-age pensions | `input data or reporting step` | financing |
| `spend_other` | LCU a year | Spending on other pensions | `input data or reporting step` | financing |
| `spend_survivor` | LCU a year | Spending on survivor pensions | `input data or reporting step` | financing |
| `spend_survivor_pct_gdp` | percent of GDP | Spending on survivor pensions | `input data or reporting step` | financing |
| `spending` | LCU a year | Total pension spending including death grants (pensions paid from the individual accounts included; with a second pillar, the first pillar only). With a funded DC class: spending = spending_db + spending_dc | `report/financing.do` | financing |
| `spending_db` | LCU a year | Spending less spending_dc: pensions of the DB class and death grants. Only with a funded DC class and no second pillar (Marola, 6 Dec 2026) | `report/financing.do` | financing |
| `spending_dc` | LCU a year | Pensions of the DC class (pension_class 2) in spending: old-age (paid from the accounts, dc_paid_accounts, and by the state, dc_paid_state) and disability. Only with a funded DC class and no second pillar (Marola, 6 Dec 2026) | `report/financing.do` | financing |
| `spending_pct_gdp` | percent of GDP | Total pension spending | `input data or reporting step` | financing |
| `start_year` |  | Year first affiliated with the pension system (base year - years of affiliation) | `setup/baseyear_affiliates.do:261` | affiliates (final year) |
| `startyear` |  | Year the pension started being paid (year of fixation) | `programs/prost_survivors.do:122` | pensions |
| `status` | code | 1 = alive and affiliated; 2 = retired; 3 = disabled (not modelled); 4 = widowed (survivor pension); 99 = dead | `programs/prost_survivors.do:126` | affiliates (final year); pensions |
| `surv_end_age` | years | Age at which a child's survivor pension ends | `programs/prost_survivors.do:84` | pensions |
| `surv_end_year` |  | Temporary pension for young spouses (age at the death below minage) | `programs/prost_survivors.do:105` | pensions |
| `target_employment_rate` |  | Report on targets | `report/affiliate_inyear.do:122` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `target_turnover_rate` |  | TODO: describe | `report/affiliate_inyear.do:123` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `transition_in` |  | TODO: describe | `setup/baseyear_affiliates.do:392` | affiliates (final year) |
| `transition_multiplier` |  | Symmetric multiplicative anchor adjustment (1 = none, as in baseyear) - transition_in * mult, transition_out / mult | `setup/baseyear_affiliates.do:389` | affiliates (final year) |
| `transition_out` |  | TODO: describe | `setup/baseyear_affiliates.do:393` | affiliates (final year) |
| `treasury_transfer` | LCU a year | Transfer needed to cover a negative balance (so without the pensions paid from the individual accounts, since 6 Dec 2026) | `report/financing.do` | financing |
| `treasury_transfer_pct_gdp` | percent of GDP | Treasury transfer | `input data or reporting step` | financing |
| `turnover_rate` |  | Share of people changing roles each year: (exiters + reentrants) / affiliates | `report/affiliate_inyear.do:222` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `turnover_target` |  | TODO: describe | `load/labour_market.do:92` | affiliates (final year) |
| `unemployment` |  | Number of affiliates who are not contributing ("not working") | `setup/baseyear_affiliates.do:383` | affiliates (final year) |
| `wage` | LCU a month | Covered monthly wage in the year | `report/affiliate_inyear.do:217` | affiliates (final year); pensions; affiliate yearly totals; affiliate yearly breakdowns |
| `wage_at_death` |  | Person's wage at death | `setup/baseyear_affiliates.do:95` | affiliates (final year) |
| `wage_bill` | LCU a year | Financing report: wages of the contributors | `input data or reporting step` | financing |
| `wage_change` |  | Flag: 1 = wage changed that period (for workers) | `setup/baseyear_affiliates.do:237` | affiliates (final year) |
| `wage_decile` |  | Assign wage decile randomly | `load/new_affiliate_pool.do:67` | affiliates (final year); pensions; affiliate yearly totals; affiliate yearly breakdowns |
| `wage_decile_age_sex` |  | Assign wage decile (within age and sex) to align with wage_decile | `load/new_affiliate_pool.do:69` | affiliates (final year) |
| `wage_decile_ref` |  | 10 quantiles of wage  | `input data or reporting step` | affiliates (final year); pensions |
| `wage_decile_ret` |  | 10 quantiles of wage_ref  | `report/pensioner_inyear.do:140` | pensions; pensioner yearly totals; pensioner yearly breakdowns |
| `wage_growth` |  | TODO: describe | `load/wage_growth.do:36` | affiliates (final year) |
| `wage_hist1` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `wage_hist2` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `wage_hist3` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `wage_hist4` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `wage_hist5` |  | TODO: describe | `input data or reporting step` | affiliates (final year) |
| `wage_max_decile` |  | (max) Monthly remuneration (MZN), definition set by wage_definition | `setup/baseyear_affiliates.do:236` | affiliates (final year) |
| `wage_mean_decile` |  | (mean) Monthly remuneration (MZN), definition set by wage_definition | `setup/baseyear_affiliates.do:233` | affiliates (final year) |
| `wage_min_decile` |  | (min) Monthly remuneration (MZN), definition set by wage_definition | `setup/baseyear_affiliates.do:235` | affiliates (final year) |
| `wage_ref` |  | Reference wage for those that lost their job (model assumed they come back to the same wage) | `setup/baseyear_affiliates.do:238` | affiliates (final year); pensions |
| `wage_retired` |  | Wage (or reference wage) at retirement | `sim/retirees_to_pensioners.do:33` | pensions |
| `wage_sd_decile` |  | (sd) Monthly remuneration (MZN), definition set by wage_definition | `setup/baseyear_affiliates.do:234` | affiliates (final year) |
| `weight` | persons | Number of people the row stands for (100 / sampling rate in percent) | `load/new_affiliate_pool.do:63` | affiliates (final year); pensions |
| `widowed` | persons | Survivor pensions in payment (weighted) | `report/affiliate_inyear.do:67` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns; pensioner yearly totals; pensioner yearly breakdowns |
| `work_full_year_prob` |  | Tobit-implied P(latent months worked >= 12) this year, calibrated to labour-market targets in Stage 5 | `setup/baseyear_affiliates.do:223` | affiliates (final year) |
| `working_age_total` |  | (sum) working_age | `input data or reporting step` | affiliates (final year); affiliate yearly totals; affiliate yearly breakdowns |
| `year` | year | Projection year of the row | `load/labour_market.do:90` | affiliates (final year); pensions; affiliate yearly totals; affiliate yearly breakdowns; pensioner yearly totals; pensioner yearly breakdowns; financing |
| `years_to_elig` |  | Pension pull: years until the person can retire (earliest age AND minimum service) | `setup/baseyear_affiliates.do:206` | affiliates (final year) |
| `yob` |  | Year of birth | `input data or reporting step` | affiliates (final year); pensions |
| `yos` |  | Length of service (in years) [current year] | `setup/baseyear_affiliates.do:266` | affiliates (final year) |
| `yos_next` |  | Length of service (in years) [expected, next year] | `setup/baseyear_affiliates.do:281` | affiliates (final year) |
| `yte_band` |  | Pension pull: band of years_to_elig (1 = up to 1 year ... 6 = more than 10 years) | `setup/baseyear_affiliates.do:207` | affiliates (final year) |
| `yte_p1` |  | Pension pull: piecewise-linear terms in years_to_elig (knots at 1, 3, 5, 10 years) | `setup/baseyear_affiliates.do:209` | affiliates (final year) |
| `yte_p2` |  | TODO: describe | `setup/baseyear_affiliates.do:210` | affiliates (final year) |
| `yte_p3` |  | TODO: describe | `setup/baseyear_affiliates.do:211` | affiliates (final year) |
| `yte_p4` |  | TODO: describe | `setup/baseyear_affiliates.do:212` | affiliates (final year) |
| `yte_p5` |  | TODO: describe | `setup/baseyear_affiliates.do:213` | affiliates (final year) |
