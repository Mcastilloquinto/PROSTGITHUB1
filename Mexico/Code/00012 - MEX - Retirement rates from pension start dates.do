*===================================================================================================
* Mexico: retirement rates of the eligible from the exact start dates of the 1973-law old-age pensions (table B')
* (Marola, 6 Dec 2026)
*
* What : the same method and output as "00001 - MEX - Retirement rates from pension start dates.py" (Duncan, option
*        B' of 19 Nov 2026), in Stata. For each sex and single age at award a = 60 ... 79:
*          rate(a) = old-age awards at age a / old-age awards at age a or later
*        over the awards of 2015-2019 (a synthetic cohort in which everyone retires eventually). The age at award is
*        exact: start date of the pension minus date of birth, in whole years. The table is keyed by years from the
*        normal retirement age (65): years_from_retage = a - 65, so the rates move with the retirement age of the rules
*        (engine/sim/retirement.do, rule 3); the engine holds the last rate (age 79) for later keys.
* Reads : BM_IMSS_PENS73_2020_V2.txt (IMSS, 1973-law pensions in payment in 2020; Tipo_pension 1 = cesantia en edad
*         avanzada y vejez). Set the local src below to where the file is.
* Writes: Mexico/Inputs/Defaults/retirement/retirement_rates_MEX_pension_start_dates.csv
*           year, gender (1 men, 2 women), years_from_retage, retirement_rate, retirees, at_risk  (aggregate figures)
* Used by: scenarios with retirement.behaviour: rate_table (for example scenarios/MEX/baseline_v2_rates_diag.yaml)
*===================================================================================================
	clear all
	set more off

	local root        "C:/Users/WB542352/PROST2_Project-main"
	local src         "`root'/Mexico/Inputs/BM_IMSS_PENS73_2020_V2.txt"	// <- where the IMSS file is
	local outdir      "`root'/Mexico/Inputs/Defaults/retirement"
	local out         "retirement_rates_MEX_pension_start_dates.csv"
	local award_first = 2015			// awards of these years
	local award_last  = 2019
	local normal_age  = 65				// Ley 73, art. 138 (vejez at 65; cesantia from 60): key 0 of the table
	local min_age     = 60
	local max_age     = 79
	local table_year  = 2025			// first projection year; the engine uses the table for every year

	capture confirm file "`src'"
	if _rc {
		display as error "Not found: `src'. Set the local src to the folder that has BM_IMSS_PENS73_2020_V2.txt."
		exit 601
	}
	capture mkdir "`outdir'"

	*** 1. Old-age pensions: exact age at the start of the pension
	import delimited using "`src'", varnames(1) stringcols(_all) colrange(2:5) clear
	keep if tipo_pension == "1"
	display as text "Old-age pensions: " _N
	generate double birth = date(fecha_nacimiento, "DMY")
	generate double start = date(fecha_inicio_pension, "DMY")
	quietly count if missing(birth) | missing(start)
	display as text "Unreadable dates: " r(N)
	generate int age = year(start) - year(birth) - (month(start) < month(birth) | (month(start) == month(birth) & day(start) < day(birth))) ///
		if !missing(birth, start)
	generate byte gender = cond(genero == "M", 1, cond(genero == "F", 2, .))
	generate int award_year = year(start)
	keep if inrange(award_year, `award_first', `award_last') & age >= `min_age' & !missing(age) & !missing(gender)
	display as text "Awards `award_first'-`award_last' at `min_age' or over: " _N

	*** 2. Awards by sex and age, and the awards at that age or later
	contract gender age, freq(retirees)
	generate int _negage = -age
	sort gender _negage
	by gender: generate long at_risk = sum(retirees)
	drop _negage
	keep if inrange(age, `min_age', `max_age')
	quietly count
	if r(N) != 2 * (`max_age' - `min_age' + 1) {
		display as error "Some sex x age cells between `min_age' and `max_age' have no award: check the file."
		exit 459
	}

	*** 3. The table
	generate int year = `table_year'
	generate int years_from_retage = age - `normal_age'
	generate double retirement_rate = round(retirees / at_risk, 0.000001)
	sort gender age
	list gender age retirees at_risk retirement_rate, sepby(gender) noobs
	keep  year gender years_from_retage retirement_rate retirees at_risk
	order year gender years_from_retage retirement_rate retirees at_risk
	format retirement_rate %8.6f
	format retirees at_risk %12.0f
	export delimited using "`outdir'/`out'", datafmt replace
	display as result _n "Written: `outdir'/`out'"
