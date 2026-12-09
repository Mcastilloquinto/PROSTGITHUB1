/*******************************************************************************
WORLD BANK PROSTv2 PENSION ANALYSIS

Title:   Clean and combine the contributor data (step C0 of the Albanian plan)

Country: Albania (compulsory scheme of the Social Insurance Institute, SII)
Data:    June 2022 (one month). Base year of the model: 2022
Date:    November 2026

What the data are
  Data/2022/Contributors.csv           one row per JOB for which a contribution was declared in June 2022
                                       (employees and urban self-employed): SNN, gross and contributory
                                       wage, employee and employer contribution, sex, birth date.
  Inputs/RAW/rural_self_employed.csv   rural self-employed, June 2022 (copy of "self employed in rural.xlsx"
                                       made by "00 - ALB - Convert workbooks to csv.py").
  People who did not contribute in June 2022 are in neither file. They are imputed in step C3.
  The files have no length of service, no sector and no link to the pensioner files.

What this script does (nothing is dropped)
  1. One row per person: the jobs of a person are added up (wages and contributions).
  2. The contributory wage of a person is capped at the monthly ceiling (people with several jobs).
  3. Category of contributor, from the rates paid on the main job (the job with the highest wage):
        1 employee                 employee 9.5% + employer 15% (and every other mix of rates)
        2 urban self-employed      employee 0% + employer 23%
        3 rural self-employed, highland     4 rural self-employed, lowland   (rural file)
  4. Rows declared with a zero wage and no contribution are kept and flagged (wage_zero): the person
     is an affiliate who did not contribute in June.
     Rows declared with a zero wage that carry a contribution get an inferred wage (decision AD3 of
     18 Nov 2026), flagged wage_inferred. All 1,373 such rows carry exactly ALL 3,200, the own payment
     of a lowland rural self-employed person, so the wage is the minimum wage and the category is
     rural lowland. Any other amount would be divided by the total contribution rate and counted.
  5. Age = base year - year of birth, as in the other countries.
  Rural contributors pay on the minimum wage: their contributory wage is set to the minimum wage,
  their own payment and the state subsidy are kept apart.

Outputs
  Inputs/ALB_2022_Contributors_clean.dta              one row per person
  Outputs/ALB_2022_Contributors_clean_checks.csv      counts against the raw files and the aggregates
  Outputs/ALB_2022_Contributors_clean.log

Requires: official Stata 17 or later
*******************************************************************************/

	clear all
	set more off
	version 17


// =============================================================================
//	SECTION 0: USER PARAMETERS
// =============================================================================

	// File locations
	local rootdir "C:\Users\Duncan\OneDrive\World Bank\Albania"
	local datadir "`rootdir'\Data\2022"
	local indir   "`rootdir'\Inputs"
	local outdir  "`rootdir'\Outputs"
	local outdata "ALB_2022_Contributors_clean"

	// Base year and month of the data
	local baseyear  = 2022
	local datamonth = 6

	// Values of June 2022, used only to classify and check the records (the rules themselves are in rules/ALB/rules.yaml)
	// Monthly minimum wage (ALL)
	local min_wage = 32000
	// Monthly ceiling on the contributory wage (ALL): the most frequent top value of the file
	local ceiling  = 141133
	// Full monthly contribution of a self-employed person (23% of the minimum wage)
	local self_contribution = 7360

	// Rates that identify an urban self-employed record (employee share, employer share), with a tolerance
	local self_rate = 0.23
	local rate_tol  = 0.005

	// Own monthly payment of a rural self-employed person (ALL): highland, lowland. Used to recognise
	// zero-wage rows that carry a rural payment
	local rural_pay_high = 2450
	local rural_pay_low  = 3200
	// Total social insurance rate (employee + employer), used only to infer a wage from a contribution
	// when the amount is not a rural payment
	local total_rate = 0.245

	// Plausible ages in the base year
	local min_age = 15
	local max_age = 100

	capture log close
	log using "`outdir'/`outdata'.log", replace text

	tempname chk
	tempfile chkfile
	postfile `chk' str80 item double value str60 note using `chkfile'


// =============================================================================
//	SECTION 1: EMPLOYEES AND URBAN SELF-EMPLOYED (Contributors.csv)
// =============================================================================

	import delimited using "`datadir'\Contributors.csv", varnames(nonames) rowrange(2) stringcols(3 8) clear
	rename (v1 v2 v3 v4 v5 v6 v7 v8 v9 v10 v11) ///
		(tax_year tax_month snn gross_wage wage contrib_employee contrib_employer sex yob mob dob)
	local n_raw = _N
	post `chk' ("Contributors.csv: rows (jobs)") (`n_raw') ("")

	// The file must be one month
	quietly count if tax_year != `baseyear' | tax_month != `datamonth'
	post `chk' ("Contributors.csv: rows not of `baseyear'-`datamonth'") (r(N)) ("expected 0")

	replace snn = upper(strtrim(snn))
	generate byte gender = cond(upper(strtrim(sex)) == "M", 1, cond(upper(strtrim(sex)) == "F", 2, .))
	generate birthdate = mdy(mob, dob, yob)
	format birthdate %td

	// Kind of job, from the rates paid: 1 employee, 2 urban self-employed, 3 / 4 rural self-employed
	generate double rate_employee = contrib_employee / wage if wage > 0
	generate double rate_employer = contrib_employer / wage if wage > 0
	generate byte job_cat = 1
	replace job_cat = 2 if wage > 0 & rate_employee < `rate_tol' & abs(rate_employer - `self_rate') < `rate_tol'
	quietly count if job_cat == 2
	post `chk' ("Jobs of urban self-employed (0% + 23%)") (r(N)) ("")
	quietly count if wage == 0
	post `chk' ("Jobs declared with a zero wage") (r(N)) ("")

	// Zero-wage jobs that carry a contribution: the wage is inferred (decision AD3 of 18 Nov 2026)
	generate double paid = contrib_employee + contrib_employer
	generate byte job_inferred = (wage == 0 & paid > 0)
	generate double job_subsidy = 0
	quietly count if job_inferred == 1
	post `chk' ("Zero-wage jobs that carry a contribution (wage inferred)") (r(N)) ("")
	quietly count if job_inferred == 1 & paid == `rural_pay_low'
	post `chk' ("  of which a lowland rural payment of `rural_pay_low' (wage = minimum wage)") (r(N)) ("category 4")
	quietly count if job_inferred == 1 & paid == `rural_pay_high'
	post `chk' ("  of which a highland rural payment of `rural_pay_high' (wage = minimum wage)") (r(N)) ("category 3")
	quietly count if job_inferred == 1 & !inlist(paid, `rural_pay_low', `rural_pay_high')
	post `chk' ("  of which another amount (wage = contribution / `total_rate')") (r(N)) ("expected 0")
	replace job_cat = 4 if job_inferred == 1 & paid == `rural_pay_low'
	replace job_cat = 3 if job_inferred == 1 & paid == `rural_pay_high'
	replace job_subsidy = `self_contribution' - paid if job_inferred == 1 & inlist(job_cat, 3, 4)
	replace wage = `min_wage' if job_inferred == 1 & inlist(job_cat, 3, 4)
	replace wage = paid / `total_rate' if job_inferred == 1 & job_cat == 1
	replace gross_wage = wage if job_inferred == 1
	quietly count if wage == 0
	post `chk' ("Jobs with a zero wage and no contribution") (r(N)) ("kept, flagged: affiliates not contributing in June")
	quietly count if wage > 0 & wage < `min_wage'
	post `chk' ("Jobs with a wage below the minimum wage (part of a month)") (r(N)) ("kept as declared")
	quietly count if wage > `ceiling'
	post `chk' ("Jobs with a wage above the ceiling of `ceiling'") (r(N)) ("")

	// One row per person. The main job is the one with the highest contributory wage.
	sort snn wage gross_wage, stable
	by snn: generate int n_jobs = _N
	by snn: generate byte main_cat = job_cat[_N]
	by snn: generate byte any_wage = (wage[_N] > 0)
	by snn: egen byte chk_gender = sd(gender)
	by snn: egen double chk_birth = sd(birthdate)
	quietly count if (chk_gender > 0 & !missing(chk_gender)) | (chk_birth > 0 & !missing(chk_birth))
	post `chk' ("Rows of persons whose sex or birth date differs between jobs") (r(N)) ("expected 0")

	collapse (sum) gross_wage wage contrib_employee contrib_employer state_subsidy = job_subsidy ///
		(max) wage_inferred = job_inferred ///
		(first) gender birthdate yob n_jobs main_cat any_wage, by(snn)
	local n_persons = _N
	post `chk' ("Contributors.csv: persons") (`n_persons') ("")
	quietly count if n_jobs > 1
	post `chk' ("Persons with more than one job") (r(N)) ("")

	generate byte category = main_cat
	generate byte wage_zero = (any_wage == 0)
	generate str8 source = "sii"
	drop main_cat any_wage


// =============================================================================
//	SECTION 2: RURAL SELF-EMPLOYED
// =============================================================================

	preserve
		import delimited using "`indir'\RAW\rural_self_employed.csv", varnames(nonames) rowrange(2) stringcols(_all) clear
		rename (v1 v2 v3 v4 v5 v6 v7 v8 v9) ///
			(tax_year tax_month rural_id birth_text sex zone paid_text minwage_text full_text)
		local n_rural_raw = _N
		post `chk' ("Rural file: rows") (`n_rural_raw') ("")

		generate byte gender = cond(upper(strtrim(sex)) == "M", 1, cond(upper(strtrim(sex)) == "F", 2, .))
		generate birthdate = date(substr(birth_text, 1, 10), "YMD")
		format birthdate %td
		generate int yob = year(birthdate)
		generate double contrib_employee = real(paid_text)
		generate byte category = cond(upper(strtrim(zone)) == "H", 3, cond(upper(strtrim(zone)) == "L", 4, .))
		quietly count if missing(category)
		post `chk' ("Rural file: rows with a zone other than H or L") (r(N)) ("expected 0")

		// One row per person: a person listed twice is one contributor
		sort rural_id contrib_employee, stable
		by rural_id: generate int n_jobs = _N
		by rural_id: keep if _n == _N
		post `chk' ("Rural file: persons") (_N) ("")

		// The contributory wage of a self-employed person is the minimum wage; the state pays the rest of the contribution
		generate double wage = `min_wage'
		generate double gross_wage = `min_wage'
		generate double contrib_employer = 0
		generate double state_subsidy = `self_contribution' - contrib_employee
		generate byte wage_zero = 0
		generate byte wage_inferred = 0
		generate str20 snn = "RURAL" + rural_id
		generate str8 source = "rural"
		keep snn gross_wage wage contrib_employee contrib_employer state_subsidy gender birthdate yob n_jobs category wage_zero wage_inferred source
		tempfile rural
		save `rural'
	restore
	append using `rural'


// =============================================================================
//	SECTION 3: MODEL VARIABLES AND FLAGS
// =============================================================================

	// Ceiling: a person with several jobs can be above it; the excess earns no pension rights
	generate byte wage_capped = (wage > `ceiling')
	generate double wage_uncapped = wage
	replace wage = `ceiling' if wage > `ceiling'
	quietly count if wage_capped == 1
	post `chk' ("Persons whose summed contributory wage was capped at the ceiling") (r(N)) ("")

	generate int year = `baseyear'
	generate int age = `baseyear' - yob
	generate byte flag_age_low  = (age < `min_age')
	generate byte flag_age_high = (age > `max_age')
	generate byte flag_birth_missing = missing(birthdate)
	generate byte contributed_month = (wage_zero == 0)
	generate byte pension_class = 1

	// A stable person number: order of the source and of the identifier
	sort source snn, stable
	generate long id = _n

	label define category 1 "Employee" 2 "Urban self-employed" 3 "Rural self-employed, highland" 4 "Rural self-employed, lowland"
	label values category category
	label define gender 1 "Male" 2 "Female"
	label values gender gender

	label variable id                 "Person number (order of source and identifier)"
	label variable snn                "Identifier in the source file (SNN; RURAL + id for the rural file)"
	label variable source             "Source file: sii (Contributors.csv) or rural"
	label variable year               "Base year"
	label variable yob                "Year of birth"
	label variable birthdate          "Date of birth"
	label variable age                "Age in the base year (base year - year of birth)"
	label variable gender             "Gender (1 = male, 2 = female)"
	label variable category           "Category of contributor"
	label variable n_jobs             "Rows of the person in the source file (jobs)"
	label variable gross_wage         "Gross monthly wage, all jobs (ALL)"
	label variable wage               "Contributory monthly wage, all jobs, capped at the ceiling (ALL)"
	label variable wage_uncapped      "Contributory monthly wage, all jobs, before the ceiling (ALL)"
	label variable contrib_employee   "Contribution paid by the person in the month (ALL)"
	label variable contrib_employer   "Contribution paid by the employer in the month (ALL)"
	label variable state_subsidy      "Contribution paid by the state for a rural self-employed person (ALL)"
	label variable wage_zero          "1 = declared with a zero wage and no contribution in the month"
	label variable wage_inferred      "1 = declared with a zero wage but a contribution: wage inferred"
	label variable wage_capped        "1 = summed wage above the ceiling, capped"
	label variable contributed_month  "1 = has a contributory wage in the month"
	label variable pension_class      "Class of pension (1 = DB)"
	label variable flag_age_low       "1 = younger than `min_age' in the base year"
	label variable flag_age_high      "1 = older than `max_age' in the base year"
	label variable flag_birth_missing "1 = no valid birth date"


// =============================================================================
//	SECTION 4: CHECKS AND SAVE
// =============================================================================

	post `chk' ("Final file: persons") (_N) ("SII persons + rural persons")
	forvalues c = 1/4 {
		quietly count if category == `c'
		post `chk' ("Persons in category `c' (`: label category `c'')") (r(N)) ("")
	}
	quietly count if contributed_month == 1
	post `chk' ("Persons with a contributory wage in June 2022") (r(N)) ("aggregates: 686,756 SII employees a year; 716,427 PFR")
	quietly count if wage_zero == 1
	post `chk' ("Persons with a zero wage and no contribution (affiliates not contributing in June)") (r(N)) ("")
	quietly count if wage_inferred == 1
	post `chk' ("Persons with an inferred wage") (r(N)) ("")
	quietly count if gender == 2
	post `chk' ("Women") (r(N)) ("")
	quietly count if missing(gender)
	post `chk' ("Gender missing") (r(N)) ("expected 0")
	quietly count if flag_birth_missing == 1
	post `chk' ("Birth date missing or invalid") (r(N)) ("expected 0")
	quietly count if flag_age_low == 1 | flag_age_high == 1
	post `chk' ("Age outside `min_age'-`max_age'") (r(N)) ("flagged, kept")
	quietly count if age >= 65
	post `chk' ("Aged 65 or over") (r(N)) ("contributors past the retirement age")
	quietly summarize wage if contributed_month == 1 & inlist(category, 1, 2)
	post `chk' ("Mean contributory wage, employees and urban self-employed (ALL a month)") (r(mean)) ("")
	quietly count if wage == `min_wage' & inlist(category, 1, 2)
	post `chk' ("Employees and urban self-employed exactly on the minimum wage") (r(N)) ("")
	quietly summarize wage if contributed_month == 1
	post `chk' ("Monthly contributory wage bill (ALL million)") (r(sum) / 1e6) ("")
	quietly summarize contrib_employee
	local ce = r(sum)
	quietly summarize contrib_employer
	local cr = r(sum)
	quietly summarize state_subsidy
	post `chk' ("Monthly contributions: persons + employers + state subsidy (ALL million)") ((`ce' + `cr' + r(sum)) / 1e6) ("all branches, 24.5%")

	local modelvars id snn source year yob birthdate age gender category n_jobs gross_wage wage wage_uncapped ///
		contrib_employee contrib_employer state_subsidy contributed_month wage_zero wage_inferred wage_capped pension_class ///
		flag_age_low flag_age_high flag_birth_missing
	keep `modelvars'
	order `modelvars'
	compress
	save "`indir'\\`outdata'.dta", replace

	display _newline "Category by gender"
	tabulate category gender, missing
	display _newline "Wage by category"
	tabstat wage, by(category) statistics(n mean p50 min max) columns(statistics)

	postclose `chk'
	use `chkfile', clear
	format value %15.1f
	export delimited using "`outdir'\\`outdata'_checks.csv", replace
	list, clean noobs

	log close
