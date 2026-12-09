/*******************************************************************************
WORLD BANK PROSTv2 PENSION ANALYSIS

Title: Clean the public-sector contributor data (ANEXO A, Ministry of Public Administration)

Country : Mozambique (public sector - Funcionarios e Agentes do Estado)
Data Year : 2024 base year (payroll extract of April 2025)
Date: November 2026

Input :  Data/Documento do ANEXO A_7413.xlsx   (sheet "Sheet1", 500,897 rows, no ID)
           DATA_NASCIMENTO, GENERO (M / F / blank), DATA_INICIO_FUNCOES, VENC_BASE, DIUTURNIDADE,
           AJUSTAMENTO, SALDO_ACTUAL_PENSIONISTA, DESCONTO_APOSENTACAO_7
Outputs: Input/MOZ_<baseyear>_Contributors_AnexoA.dta          Model-ready base-year file
         Input/MOZ_<baseyear>_Contributors_AnexoA_full.dta     Kept rows with every flag and raw fields
         Input/MOZ_<baseyear>_Contributors_AnexoA_dropped.dta  Rows dropped (missing_treatment = 1)
         Input/MOZ_<baseyear>_Contributors_AnexoA_QC_report.xlsx
         Input/MOZ_<baseyear>_Contributors_AnexoA_prep_log.log

Replaces the earlier source ("Informacao dos Funcionarios e Agentes do Estado", 369,201 rows,
script "00000 - MOZ - Clean and combine contributor Data.do", which is left unchanged).

What the new file changes
 1. It is the full Ministry database that the INPS report describes (500,897 records; the report
    quotes 500,898). 28% have no gender, 5% no birth date, 4% no start date, 18 no salary.
    Records with birth date, sex and salary: 359,482 (report: 359,243).
 2. DATA_INICIO_FUNCOES is a usable start-of-service date: only 0.9% imply entry before age 18
    (the old admission date: 67%). Length of service is therefore mostly OBSERVED, not imputed.
 3. There are three pay components: VENC_BASE (base salary), DIUTURNIDADE (seniority supplement,
    10-40% of base) and AJUSTAMENTO (no-loss top-up from the 2022 TSU pay and grading reform, for
    workers whose new grade paid less than before). Their sum is the salary for pensions and
    contributions (confirmed by the team). DESCONTO_APOSENTACAO_7 is 7% of (VENC_BASE + DIUTURNIDADE +
    AJUSTAMENTO) for 95% of records and SALDO_ACTUAL_PENSIONISTA is 7% of that sum for 99.4%. The
    total also reproduces the wage distribution of the old file (mean 28,644 vs 28,785), so
    WAGE = total remuneration (wage_definition = 3). Option 1 = base salary only, 2 = base + seniority.
 4. There is no payroll ID and no career field: id = original row number.

Treatment of incomplete records (missing_treatment)
  2 (default) KEEP EVERYBODY: no record is dropped. Missing or implausible values are imputed from
     the observed records (flags wage_imp, birth_imp, gender_imp):
       salary (18 rows): from the 7% pension deduction (DESCONTO / 0.07, or SALDO / 0.07); otherwise
                 the salary of a random donor who started in the same period;
       birth date (missing, year outside 1945-2015, or age above 70 in 2025): if the start date is
                 known, start date minus the entry age of a random donor in the same wage quintile
                 (donors exclude the 2007 registration dates); otherwise the birth date of a random
                 donor in the same wage quintile;
       gender (28%): a random donor in the same wage quintile x birth cohort.
     Why not drop: the missing records are not random. Gender is missing for 99% of the 2022 and
     2023 recruitment cohorts, 64% of the lowest wage quintile and 61% of those who started before
     1990, against 10-12% for mid-career staff; dropping them makes the workforce older.
  1  FOLLOW THE INPS REPORT: drop records without a valid birth date, sex or salary, birth year
     outside 1945-2015, or age above 70 in 2025.

No weights: this file is one row per person. Scaling to the population of contributors (e.g. the
526,646 positions of the INPS report) and sampling are done by
"00 - Generate synthetic baseyear from aggregates - MOZ.do", which uses this file as its microdata pool.

AJUSTAMENTO grows with the base salary (it is not frozen in nominal terms), so the wage is the
plain sum of the three components and no separate indexation is needed.

Start date / length of service (always)
  An observed start date is used as is if it implies entry between age 18 and 65 and is not in the
  future. Otherwise (missing, before age 18, after 65, after the reference date) the entry date is
  imputed: birth date + median entry age of observed records of the same gender and birth cohort.

Model conventions: gender 1 = male, 2 = female; los, loa, dens in MONTHS; age = baseyear - yob;
wage monthly MZN; pension_class 1 = DB. Every assumption is a parameter in Section 0.
*******************************************************************************/

	clear all
	set more off
	version 17


// =============================================================================
//	SECTION 0: USER PARAMETERS
// =============================================================================

	// File locations
	local dataloc "C:\Users\Duncan\OneDrive\World Bank\Mozambique\Data"
	local indata  "Documento do ANEXO A_7413.xlsx"
	local outloc  "C:\Users\Duncan\OneDrive\World Bank\Mozambique\Inputs"

	// Reference dates
	local baseyear   = 2024					// Model base year: age = baseyear - birth year
	local refdate    = mdy(12, 31, 2024)	// loa/los are measured up to here
	local outdata    "MOZ_`baseyear'_Contributors_AnexoA"

	// Treatment of incomplete / implausible records
	local missing_treatment = 2				// 2 = impute and keep every record (default); 1 = follow the INPS report (drop)
	local min_birth_year  = 1945			// Report: birth dates before 1945 or after 2015 are implausible
	local max_birth_year  = 2015
	local report_age_year = 2025			// Report: age is measured in 2025
	local max_age         = 70				// Report: individuals above 70 are erroneous
	local wage_definition = 3				// 1 = VENC_BASE; 2 = base + DIUTURNIDADE; 3 = base + DIUTURNIDADE + AJUSTAMENTO
	local civil_min_wage  = 8758			// 2024 civil-service minimum wage (MZN/month); lowest bracket of Table 5
	local floor_to_min    = 1				// 1 = wages below the minimum are set to the minimum (not dropped)

	// Start of service
	local min_entry_age   = 18				// Start before this age is treated as a data error
	local max_entry_age   = 65				// Start after this age is treated as a data error
	local heap_threshold  = 1000			// A start date shared by more than this many people is "heaped"
	local trust_heaped    = 1				// 1 = heaped dates are used if feasible (large hiring days are real); 0 = cap them
	local min_cell_entry  = 30				// Min. trusted records in a gender x cohort cell to use its median entry age
	local reg_start       = mdy(2, 1, 2007)	// Feb-May 2007: mass re-registration date, not a hiring date (median entry age 32
	local reg_end         = mdy(5, 31, 2007)	// against 26 in every other period) -> entry = earlier of this date and the imputed date
	local late_start_cutoff = mdy(1, 31, 2025)	// Start after the reference date up to here = hired after the base year (extract early 2025):
											// entry = reference date. Later start dates (2025-02 to 2052) are typing errors -> imputed
	local seed            = 20241231		// Seed for the hot-deck draws

	// The public scheme is a single DB PAYG scheme: no DC tier
	local dc_year_start   = 9999

	// Checks against the raw file and the INPS report (benchmarks only)
	local expected_rows   = 500897			// Rows in the raw Excel file
	local report_n_complete = 359243		// Report: records with birth date, sex and wage
	local report_n_used   = 357581			// Report: records used after dropping implausible birth years
	local report_emp_contrib = 11908969.63	// Employee contributions, direct administration 2024 (thousand MZN)


	capture log close _all
	log using "`outloc'/`outdata'_prep_log.log", text replace

	display "Run date: $S_DATE $S_TIME"

	// QC table (written to Excel at the end)
	tempname qc
	tempfile qcfile
	postfile `qc' str10 section str90 check double n double pct str6 status using "`qcfile'", replace
	global QC "`qc'"
	global NFAIL = 0

	capture program drop qcpost
	program define qcpost
		args section check n denom status
		local pct = cond(`denom' > 0, 100 * `n' / `denom', .)
		post $QC ("`section'") ("`check'") (`n') (`pct') ("`status'")
		display as text "[`status'] `section' | `check': " as result %14.0fc `n' as text "  (" %5.1f `pct' "%)"
	end

	// qcassert "description" "condition that must hold for every row"
	capture program drop qcassert
	program define qcassert
		args check cond
		quietly count if !(`cond')
		local n = r(N)
		local st = cond(`n' == 0, "PASS", "FAIL")
		if `n' > 0 global NFAIL = $NFAIL + 1
		qcpost "5-Final" "`check'" `n' `=_N' "`st'"
	end

	// hotdeck, need(0/1) donor(0/1) cell(group variable) take(variables)
	// Replaces `take' for rows with need == 1 by the values of a random donor (need == 0 and
	// donor == 1) from the same cell. Donors are used in turn (without replacement).
	capture program drop hotdeck
	program define hotdeck
		syntax, NEED(varname) DONOR(varname) CELL(varname) TAKE(varlist)
		tempfile donors sizes
		preserve
			keep if `need' == 0 & `donor' == 1
			generate double _hd_u = runiform()
			sort `cell' _hd_u
			by `cell': generate long _hd_k = _n
			by `cell': generate long _hd_nd = _N
			foreach v of local take {
				rename `v' _hd_`v'
			}
			keep `cell' _hd_k _hd_nd _hd_*
			save `donors'
			keep `cell' _hd_nd
			duplicates drop
			save `sizes'
		restore
		generate double _hd_u = runiform() if `need' == 1
		bysort `need' `cell' (_hd_u): generate long _hd_r = _n if `need' == 1
		merge m:1 `cell' using `sizes', keep(1 3) nogenerate
		generate long _hd_k = mod(_hd_r - 1, _hd_nd) + 1 if `need' == 1 & !missing(_hd_nd)
		merge m:1 `cell' _hd_k using `donors', keep(1 3) nogenerate
		foreach v of local take {
			replace `v' = _hd_`v' if `need' == 1 & !missing(_hd_`v')
		}
		drop _hd_*
		sort rowid
	end


// =============================================================================
//	SECTION 1: IMPORT AND RENAME
// =============================================================================

	cd "`dataloc'"
	import excel "`indata'", sheet("Sheet1") firstrow clear allstring

	ds
	local vars `r(varlist)'
	assert `: word count `vars'' == 8
	assert "`: word 1 of `vars''" == "DATA_NASCIMENTO"
	assert "`: word 2 of `vars''" == "GENERO"
	assert "`: word 3 of `vars''" == "DATA_INICIO_FUNCOES"
	assert "`: word 4 of `vars''" == "VENC_BASE"
	assert "`: word 5 of `vars''" == "DIUTURNIDADE"
	assert "`: word 6 of `vars''" == "AJUSTAMENTO"
	assert "`: word 7 of `vars''" == "SALDO_ACTUAL_PENSIONISTA"
	assert "`: word 8 of `vars''" == "DESCONTO_APOSENTACAO_7"
	rename (`vars') (birth_str gender_str start_str base_str diut_str ajust_str saldo_str desc_str)
	generate long rowid = _n						// Original row order (the file has no ID)

	qcpost "1-Raw" "Rows in raw file (report quotes 500,898)" `=_N' `=_N' "INFO"
	if `=_N' != `expected_rows' {
		display as error "Row count differs from expected (`expected_rows')"
		qcpost "1-Raw" "Row count differs from expected_rows" `=_N' `expected_rows' "FAIL"
		global NFAIL = $NFAIL + 1
	}
	local n_raw = _N


// =============================================================================
//	SECTION 2: PARSE RAW FIELDS
// =============================================================================

	// ---- Dates: dd/mm/yyyy. Day, month and YEAR are parsed separately because the year is the
	//      field that is sometimes corrupted (years 1-100 and 2052 occur).
	foreach d in birth start {
		replace `d'_str = strtrim(`d'_str)
		generate byte `d'_day   = real(substr(`d'_str, 1, 2))
		generate byte `d'_month = real(substr(`d'_str, 4, 2))
		generate int  `d'_year  = real(substr(`d'_str, 7, 4))
		generate byte `d'_fmt_ok = length(`d'_str) == 10 & inrange(`d'_day, 1, 31) & inrange(`d'_month, 1, 12) & !missing(`d'_year)
		generate long `d'_date = mdy(`d'_month, `d'_day, `d'_year) if `d'_fmt_ok & inrange(`d'_year, 1900, 2100)
		replace `d'_date = mdy(`d'_month, 28, `d'_year) if missing(`d'_date) & `d'_fmt_ok & inrange(`d'_year, 1900, 2100)
		format `d'_date %td
	}
	quietly count if birth_str == ""
	qcpost "2-Parse" "Birth date missing" `r(N)' `=_N' "INFO"
	quietly count if birth_str != "" & !birth_fmt_ok
	qcpost "2-Parse" "Birth date with invalid format" `r(N)' `=_N' "INFO"
	quietly count if birth_fmt_ok & missing(birth_date)
	qcpost "2-Parse" "Birth year before 1900 (corrupted, e.g. 0001-0100)" `r(N)' `=_N' "FLAG"
	quietly count if start_str == ""
	qcpost "2-Parse" "Start date missing" `r(N)' `=_N' "INFO"
	quietly count if start_str != "" & (!start_fmt_ok | missing(start_date))
	qcpost "2-Parse" "Start date unusable (format or year outside 1900-2100)" `r(N)' `=_N' "FLAG"

	// ---- Pay components (decimal comma) -------------------------------------------------
	foreach v in base diut ajust saldo desc {
		replace `v'_str = subinstr(strtrim(`v'_str), ",", ".", .)
		destring `v'_str, generate(`v') force
	}
	quietly count if missing(base)
	qcpost "2-Parse" "Missing base salary (VENC_BASE)" `r(N)' `=_N' "INFO"
	// AJUSTAMENTO is the no-loss top-up from the 2022 pay and grading reform (TSU): it keeps a worker's
	// pay at least at its pre-reform level. It is part of the salary for pensions and contributions.
	// It applies to workers graded in 2022, not to later hires (see wage_excl_adjust below).
	generate byte has_adjust = ajust > 0 & !missing(ajust)
	generate byte adj_gt_base = ajust > base & !missing(base) & has_adjust
	quietly count if has_adjust
	qcpost "2-Parse" "Records with a TSU no-loss adjustment (AJUSTAMENTO > 0)" `r(N)' `=_N' "INFO"
	quietly count if adj_gt_base
	qcpost "2-Parse" "  of which the adjustment exceeds the base salary" `r(N)' `=_N' "INFO"
	generate double pay_total = base + cond(missing(diut), 0, diut) + cond(missing(ajust), 0, ajust)
	generate double pay_base_diut = base + cond(missing(diut), 0, diut)

	// ---- Gender: model convention 1 = male, 2 = female ---------------------------------
	generate byte gender = .
	replace gender = 1 if upper(strtrim(gender_str)) == "M"
	replace gender = 2 if upper(strtrim(gender_str)) == "F"
	label define gender_lbl 1 "Male" 2 "Female"
	label values gender gender_lbl
	quietly count if missing(gender)
	qcpost "2-Parse" "Gender missing" `r(N)' `=_N' "INFO"
	quietly count if gender_str != "" & missing(gender)
	qcpost "2-Parse" "Gender label not M / F" `r(N)' `=_N' "INFO"

	// ---- What the 7% deduction is based on (informs wage_definition) ---------------------
	generate byte desc_eq_total = abs(desc - 0.07 * pay_total) < 0.02 & !missing(pay_total)
	generate byte saldo_eq_total = abs(saldo - 0.07 * pay_total) < 0.02 & !missing(pay_total)
	generate byte desc_eq_base = abs(desc - 0.07 * base) < 0.02 & !missing(base)
	quietly count if desc_eq_total
	qcpost "2-Parse" "DESCONTO_APOSENTACAO_7 = 7% of (base + seniority + adjustment)" `r(N)' `=_N' "INFO"
	quietly count if saldo_eq_total
	qcpost "2-Parse" "SALDO_ACTUAL_PENSIONISTA = 7% of (base + seniority + adjustment)" `r(N)' `=_N' "INFO"
	quietly count if desc_eq_base
	qcpost "2-Parse" "DESCONTO_APOSENTACAO_7 = 7% of base salary only" `r(N)' `=_N' "INFO"
	quietly count if desc == 0
	qcpost "2-Parse" "No pension deduction taken (DESCONTO = 0)" `r(N)' `=_N' "FLAG"

	// Employee contributions in the raw file against the DGR table (thousand MZN a year)
	quietly summarize desc
	local desc_sum = r(sum)
	qcpost "2-Parse" "Employee contributions, raw file x 13 payments (thousand MZN) vs DGR direct admin" `=round(`desc_sum' * 13 / 1000)' `=round(`report_emp_contrib')' "INFO"
	qcpost "2-Parse" "Employee contributions, raw file x 12 payments (thousand MZN) vs DGR direct admin" `=round(`desc_sum' * 12 / 1000)' `=round(`report_emp_contrib')' "INFO"

	drop birth_str gender_str start_str base_str diut_str ajust_str saldo_str desc_str


// =============================================================================
//	SECTION 3: INCOMPLETE AND IMPLAUSIBLE RECORDS
// =============================================================================

	sort rowid
	set seed `seed'
	generate double id = rowid										// No payroll ID in the file

	// ---- 3a. Wage --------------------------------------------------------------------------
	generate double wage_raw = cond(`wage_definition' == 1, base, cond(`wage_definition' == 2, pay_base_diut, pay_total))
	generate byte wage_ok = !missing(wage_raw) & wage_raw > 0
	generate double wage = wage_raw
	generate byte wage_floored = wage_ok & wage_raw < `civil_min_wage'
	quietly count if wage_floored
	qcpost "3-Report" "Wage below civil-service minimum (floored if floor_to_min = 1)" `r(N)' `=_N' "FLAG"
	quietly count if wage_ok & wage_raw < 1000
	qcpost "3-Report" "  of which below MZN 1,000 (almost certainly errors)" `r(N)' `=_N' "FLAG"
	replace wage = `civil_min_wage' if wage_floored & `floor_to_min' == 1

	// ---- 3b. Birth date -----------------------------------------------------------------------
	generate int age_report = `report_age_year' - birth_year
	generate byte birth_ok = birth_fmt_ok & !missing(birth_date)		// readable date
	generate byte bad_year = birth_fmt_ok & !inrange(birth_year, `min_birth_year', `max_birth_year')
	generate byte bad_age  = birth_fmt_ok & !bad_year & age_report > `max_age'
	generate byte birth_valid = birth_ok & !bad_year & !bad_age
	quietly count if bad_year
	qcpost "3-Report" "Birth year outside `min_birth_year'-`max_birth_year' (report: 1,662)" `r(N)' `=_N' "FLAG"
	quietly count if bad_age
	qcpost "3-Report" "Age above `max_age' in `report_age_year'" `r(N)' `=_N' "FLAG"

	// ---- 3c. Records without the three required fields -----------------------------------------
	quietly count if birth_fmt_ok & !missing(gender) & wage_ok
	qcpost "3-Report" "Records with birth date, sex and wage (report: `report_n_complete')" `r(N)' `n_raw' "INFO"
	quietly count if birth_valid & !missing(gender) & wage_ok
	qcpost "3-Report" "  of which birth year valid and age <= `max_age' (report: `report_n_used')" `r(N)' `n_raw' "INFO"

	generate byte excl = 0
	replace excl = 1 if !birth_fmt_ok															// no readable birth date
	replace excl = 2 if excl == 0 & missing(gender)											// no sex
	replace excl = 3 if excl == 0 & !wage_ok													// no wage
	replace excl = 4 if excl == 0 & (bad_year | !birth_ok)									// birth year outside 1945-2015
	replace excl = 5 if excl == 0 & bad_age													// older than 70 in 2025
	label define excl_lbl 0 "Kept" 1 "No valid birth date" 2 "No sex" 3 "No wage" ///
		4 "Birth year outside range" 5 "Age above 70 (2025)"
	label values excl excl_lbl
	if `missing_treatment' == 1 {
		forvalues e = 1/5 {
			quietly count if excl == `e'
			local lab : label excl_lbl `e'
			qcpost "3-Excl" "Dropped: `lab'" `r(N)' `n_raw' "EXCL"
		}
		quietly count if excl > 0
		local n_dropped = r(N)
		qcpost "3-Excl" "Dropped: total" `n_dropped' `n_raw' "EXCL"
		preserve
			keep if excl > 0
			keep rowid birth_date gender start_date base diut ajust desc saldo excl
			cd "`outloc'"
			save "`outdata'_dropped", replace
		restore
		drop if excl > 0
		generate byte birth_imp = 0
		generate byte gender_imp = 0
		generate byte wage_imp = 0
		gen long birthdate = birth_date
	}
	else {
		// ---- Impute and keep everybody ------------------------------------------------------
		local n_dropped = 0
		local eff_min_year = max(`min_birth_year', `report_age_year' - `max_age')		// valid birth years: 1955-2015

		// wage: 18 records without a salary.
		// (1) The 7% pension deduction implies the salary: wage = DESCONTO / 0.07 (or SALDO / 0.07).
		// (2) Otherwise the wage of a random donor who started in the same period.
		generate byte wage_imp = !wage_ok
		replace wage = .              if wage_imp
		replace wage = desc / 0.07    if wage_imp & desc > 0 & !missing(desc)
		replace wage = saldo / 0.07   if wage_imp & missing(wage) & saldo > 0 & !missing(saldo)
		quietly count if wage_imp & !missing(wage)
		qcpost "3-Report" "Wage imputed from the 7% pension deduction" `r(N)' `n_raw' "FLAG"
		generate byte start_band = cond(missing(start_year), 0, 1 + (start_year >= 2000) + (start_year >= 2010) + (start_year >= 2020))
		generate byte need_w = wage_imp & missing(wage)
		generate byte donor_w = wage_ok
		hotdeck, need(need_w) donor(donor_w) cell(start_band) take(wage)
		quietly count if need_w
		qcpost "3-Report" "Wage imputed from a donor with the same start period" `r(N)' `n_raw' "FLAG"
		replace wage = max(wage, `civil_min_wage') if wage_imp & `floor_to_min' == 1
		drop start_band need_w donor_w
		egen byte wq = xtile(wage), nq(5)

		// birth date: valid = readable, year in range, age <= max_age
		generate byte need_dob = !birth_valid
		generate long birthdate = birth_date if birth_valid
		generate byte start_valid = !missing(start_date) & start_date <= `refdate'
		// (a) start date known: birth date = start date - entry age of a donor in the same wage quintile
		generate double entry_age_obs = (start_date - birthdate) / 365.25 if !need_dob & start_valid
		generate byte donor_ea = !need_dob & start_valid & inrange(entry_age_obs, `min_entry_age', `max_entry_age') ///
			& !inrange(start_date, `reg_start', `reg_end')			// registration dates overstate entry age
		generate byte need_ea = need_dob & start_valid
		hotdeck, need(need_ea) donor(donor_ea) cell(wq) take(entry_age_obs)
		replace birthdate = start_date - round(entry_age_obs * 365.25) if need_ea & !missing(entry_age_obs)
		// a birth date that falls outside the valid years goes to the donor draw (b)
		generate byte need_bd = need_dob & (!start_valid | missing(birthdate) | !inrange(year(birthdate), `eff_min_year', `max_birth_year'))
		replace birthdate = . if need_bd
		generate byte donor_bd = !need_dob
		// (b) start date unknown: birth date of a donor in the same wage quintile
		hotdeck, need(need_bd) donor(donor_bd) cell(wq) take(birthdate)
		generate byte birth_imp = need_dob
		quietly count if birth_imp
		qcpost "3-Report" "Birth date imputed (missing, outside range or age > `max_age')" `r(N)' `n_raw' "FLAG"
		drop need_dob start_valid entry_age_obs donor_ea need_ea need_bd donor_bd
	}
	format birthdate %td
	replace birth_year = year(birthdate)

	// ---- 3d. Gender (imputation only when missing_treatment = 2) --------------------------------
	if `missing_treatment' == 2 {
		generate byte cohort = 1 + (birth_year > 1960) + (birth_year > 1970) + (birth_year > 1980) + (birth_year > 1990)
		generate int cell_g = 10 * wq + cohort
		generate byte gender_imp = missing(gender)
		generate byte donor_g = !gender_imp
		hotdeck, need(gender_imp) donor(donor_g) cell(cell_g) take(gender)
		quietly count if gender_imp
		qcpost "3-Report" "Gender imputed by hot-deck (wage quintile x birth cohort)" `r(N)' `n_raw' "FLAG"
		drop cohort cell_g donor_g wq
	}
	assert !missing(birthdate) & !missing(gender) & !missing(wage)
	sort rowid
	local n_kept = _N
	qcpost "3-Excl" "Rows kept" `n_kept' `n_raw' "INFO"
	qcpost "3-Excl" "Benchmark: records used in the INPS report (diff = rows kept - benchmark)" `=`n_kept' - `report_n_used'' `report_n_used' "INFO"

	// ---- 3e. Age and diagnostics -------------------------------------------------------------------
	generate age        = `baseyear' - birth_year							// Model convention (age = year - yob)
	generate age_exact  = (`refdate' - birthdate) / 365.25					// For entry-age checks only
	generate byte birth_jan1 = (day(birthdate) == 1 & month(birthdate) == 1) & !birth_imp
	generate byte age_over_retire = age > 60
	generate byte age_under18 = age < 18									// Kept (the report has no minimum age), flagged
	bysort birthdate gender start_date wage: generate byte dup_profile = (_N > 1)
	sort rowid

	// ---- 3f. Start-of-service diagnostics ----------------------------------------------------------
	generate adm_age = (start_date - birthdate) / 365.25
	generate byte adm_missing      = missing(start_date)
	generate byte adm_after_base   = start_date > `refdate' & start_date <= `late_start_cutoff' & !missing(start_date)
	generate byte adm_future       = start_date > `late_start_cutoff' & !missing(start_date)
	generate byte adm_before_birth = start_date < birthdate & !missing(start_date)
	generate byte adm_too_young    = adm_age < `min_entry_age' & !missing(adm_age)
	generate byte adm_too_old      = adm_age > `max_entry_age' & !missing(adm_age)
	generate byte adm_ok = !adm_missing & !adm_future & !adm_after_base & !adm_too_young & !adm_too_old
	bysort start_date: generate adm_date_n = _N
	sort rowid
	generate byte adm_heaped = adm_date_n > `heap_threshold' & !missing(start_date)
	generate byte adm_registration = inrange(start_date, `reg_start', `reg_end')
	generate byte contrib_zero = (desc == 0)						// No pension deduction taken

	foreach f in dup_profile birth_jan1 age_over_retire age_under18 adm_missing adm_future adm_before_birth ///
			adm_too_young adm_too_old adm_after_base adm_heaped adm_registration contrib_zero {
		quietly count if `f' == 1
		qcpost "3-Flags" "`f' (kept rows)" `r(N)' `=_N' "FLAG"
	}


// =============================================================================
//	SECTION 4: DERIVE MODEL VARIABLES
// =============================================================================

	// ---- Entry date -----------------------------------------------------------------------------
	// adm_type 0: feasible, not a registration date (and not heaped unless trusted) -> observed date
	//          1: feasible but a registration (Feb-May 2007) or untrusted heaped date -> earlier of observed and imputed date
	//          2: missing or infeasible                                              -> imputed date
	//          3: started after the base year (Jan 2025)                             -> entry = reference date
	// Imputed entry age = median age at start of the observed records in the same gender x
	// birth-cohort cell (gender median if the cell is small), capped at current age.
	generate byte adm_trusted = adm_ok & !adm_registration & (!adm_heaped | `trust_heaped' == 1)
	generate byte adm_type = cond(adm_trusted, 0, cond(adm_ok, 1, cond(adm_after_base, 3, 2)))
	label define admtype_lbl 0 "Observed" 1 "Registration / heaped (capped)" 2 "Missing / infeasible (imputed)" 3 "Started after base year"
	label values adm_type admtype_lbl
	forvalues t = 0/3 {
		quietly count if adm_type == `t'
		local lab : label admtype_lbl `t'
		qcpost "4-Derive" "Start date treatment: `lab'" `r(N)' `n_kept' "FLAG"
	}

	generate byte cohort = 1 + (birth_year > 1960) + (birth_year > 1970) + (birth_year > 1980) + (birth_year > 1990)
	egen double med_cell = median(adm_age) if adm_trusted, by(gender cohort)
	egen double med_cell_all = max(med_cell), by(gender cohort)
	egen double n_cell = count(adm_age) if adm_trusted, by(gender cohort)
	egen double n_cell_all = max(n_cell), by(gender cohort)
	egen double med_gender = median(adm_age) if adm_trusted, by(gender)
	egen double med_gender_all = max(med_gender), by(gender)
	generate double entry_age_imp = cond(n_cell_all >= `min_cell_entry' & !missing(n_cell_all), med_cell_all, med_gender_all)
	replace entry_age_imp = max(min(entry_age_imp, floor(age_exact)), `min_entry_age' - 1)	// never above current age
	foreach g in 1 2 {
		quietly summarize adm_age if adm_trusted & gender == `g', detail
		qcpost "4-Derive" "Median observed age at start of service, gender `g' (years x10)" `=round(10*r(p50))' 0 "INFO"
	}
	drop med_cell med_cell_all n_cell n_cell_all med_gender med_gender_all

	generate byte adm_imputed = (adm_type > 0)
	generate long entry_date = start_date
	generate long entry_imp  = min(birthdate + round(entry_age_imp * 365.25), `refdate')
	replace entry_date = entry_imp if adm_type == 2
	replace entry_date = min(start_date, entry_imp) if adm_type == 1
	replace entry_date = `refdate' if adm_type == 3
	quietly count if adm_type == 1 & entry_date < start_date
	qcpost "4-Derive" "  registration-date rows moved to an earlier imputed entry date" `r(N)' `n_kept' "FLAG"
	format entry_date entry_imp %td
	quietly count if adm_imputed
	qcpost "4-Derive" "Entry date imputed or capped (adm_imputed = 1)" `r(N)' `n_kept' "FLAG"

	// ---- Length of affiliation (months, inclusive of entry and reference months) -----------------
	generate int loa = (year(`refdate') - year(entry_date)) * 12 + (month(`refdate') - month(entry_date)) + 1
	replace loa = 1 if loa < 1

	// ---- Length of service: a payroll snapshot has no gaps ---------------------------------------
	generate int los = loa

	// ---- Contribution density in the base year -------------------------------------------------------
	generate byte dens = 12
	replace dens = min(12, 13 - month(entry_date)) if year(entry_date) == `baseyear'
	replace dens = min(dens, loa)

	// ---- Other model variables -----------------------------------------------------------------------------
	generate int yob = birth_year
	generate int year = `baseyear'
	generate double reference_wage = wage
	generate byte status = 1														// Active
	generate double iacc = 0														// No individual account balance observed
	generate int spell_length = los													// Recomputed by the model

	generate byte pension_class = 1
	replace pension_class = 2 if year(entry_date) >= `dc_year_start'
	label define pclass_lbl 1 "DB" 2 "DC"
	label values pension_class pclass_lbl

	// ---- Wage deciles ----------------------------------------------------------------------------------------
	xtile wage_decile_ref = wage, nq(10)
	generate byte wage_decile = wage_decile_ref
	bysort age gender: generate cell_n = _N
	egen byte wage_decile_age_sex = xtile(wage), nq(10) by(age gender)
	replace wage_decile_age_sex = wage_decile_ref if cell_n < 20					// Too few people for within-cell deciles
	quietly count if cell_n < 20
	qcpost "4-Derive" "Rows in age x gender cells < 20 (age-sex decile = overall decile)" `r(N)' `n_kept' "FLAG"
	drop cell_n
	sort rowid

	// ---- Variable types and labels ------------------------------------------------------------------------------
	recast byte wage_decile_ref wage_decile wage_decile_age_sex
	label variable id               "Row number in the ANEXO A file (the file has no ID)"
	label variable age              "Age = baseyear - year of birth"
	label variable gender           "1 = male, 2 = female"
	label variable yob              "Year of birth"
	label variable year             "Base year"
	label variable los              "Length of service (months)"
	label variable loa              "Length of affiliation (months)"
	label variable dens             "Months of contributions in base year"
	label variable wage             "Monthly remuneration (MZN), definition set by wage_definition"
	label variable reference_wage   "Reference wage (= latest wage)"
	label variable iacc             "Individual account balance"
	label variable status           "1 = active"
	label variable pension_class    "1 = DB, 2 = DC"
	label variable wage_decile_ref  "Wage decile (all contributors)"
	label variable wage_decile      "Wage decile (current year)"
	label variable wage_decile_age_sex "Wage decile within age and gender"
	label variable birth_imp        "1 = birth date imputed"
	label variable gender_imp       "1 = gender imputed"
	label variable wage_imp         "1 = wage imputed"
	label variable adm_imputed      "1 = entry date imputed or capped (start date missing or unusable)"
	label variable adm_heaped       "1 = start date shared by many people"
	label variable contrib_zero     "1 = no pension deduction taken in the payroll (DESCONTO = 0)"
	label variable wage_floored     "1 = wage below the civil-service minimum (set to the minimum if floor_to_min = 1)"


// =============================================================================
//	SECTION 5: QUALITY CHECKS ON THE FINAL FILE
// =============================================================================

	local rs = cond(_N + `n_dropped' == `n_raw', "PASS", "FAIL")
	if "`rs'" == "FAIL" global NFAIL = $NFAIL + 1
	qcpost "5-Final" "Rows kept + rows dropped = rows in raw file" `=_N + `n_dropped'' `n_raw' "`rs'"

	qcassert "ID is never missing"                                  "!missing(id)"
	qcassert "No required variable is missing" ///
		"!missing(age, gender, yob, year, wage, dens, loa, los, iacc, spell_length, wage_decile_ref, wage_decile, wage_decile_age_sex, status, pension_class)"
	bysort id: generate byte chk_dup = (_N > 1)
	qcassert "ID is unique"                                         "chk_dup == 0"
	drop chk_dup
	sort rowid
	qcassert "Gender is 1 or 2"                                     "inlist(gender, 1, 2)"
	qcassert "Birth year within [`min_birth_year', `max_birth_year']" "inrange(yob, `min_birth_year', `max_birth_year')"
	qcassert "Age in `report_age_year' not above `max_age' (report rule)" "`report_age_year' - yob <= `max_age'"
	qcassert "Birth date is a real date before the reference date"  "!missing(birthdate) & birthdate < `refdate'"
	qcassert "yob + age = base year"                                "yob + age == year"
	qcassert "Wage > 0 (and >= civil-service minimum if floor_to_min = 1)" "wage > 0 & (wage >= `civil_min_wage' | `floor_to_min' == 0 | wage_imp == 1)"
	qcassert "1 <= los <= loa"                                      "los >= 1 & los <= loa"
	qcassert "0 <= dens <= 12 and dens <= loa"                      "inrange(dens, 0, 12) & dens <= loa"
	qcassert "Wage deciles in 1..10"                                "inrange(wage_decile_ref, 1, 10) & inrange(wage_decile, 1, 10) & inrange(wage_decile_age_sex, 1, 10)"
	qcassert "Pension class is 1 or 2"                              "inlist(pension_class, 1, 2)"
	qcassert "Implied entry age >= 15 (legal minimum; rows under 18 in the base year exempt)" "age_exact - (loa - 1) / 12 >= 15 - 1/12 | age_under18 == 1"
	qcassert "Implied entry age not above current age"              "(loa - 1) / 12 <= age_exact + 1/12"
	qcassert "Entry not after the reference date"                   "entry_date <= `refdate'"
	qcassert "Observed (not imputed) entry age between `min_entry_age' and `max_entry_age'" "adm_imputed == 1 | inrange(adm_age, `min_entry_age', `max_entry_age')"


	// Distribution check: imputed records against the others (missing_treatment = 2)
	if `missing_treatment' == 2 {
		foreach v in age wage {
			quietly summarize `v' if birth_imp == 0 & gender_imp == 0
			qcpost "5-Final" "Mean `v', complete records (x100)" `=round(100*r(mean))' 0 "INFO"
			quietly summarize `v' if birth_imp == 1 | gender_imp == 1
			qcpost "5-Final" "Mean `v', imputed records (x100)" `=round(100*r(mean))' 0 "INFO"
		}
	}

	// Soft (informative) checks
	quietly count if adm_imputed
	qcpost "5-Final" "Share of rows with imputed entry date (high = weak service data)" `r(N)' `=_N' "INFO"
	quietly count if gender == 2
	qcpost "5-Final" "Female contributors" `r(N)' `=_N' "INFO"
	quietly summarize wage, detail
	local wp50 = r(p50)
	qcpost "5-Final" "Wage mean (MZN/month; report: ~24,890 for all staff)" `=round(r(mean))' 0 "INFO"
	qcpost "5-Final" "Wage p50 (MZN/month)" `=round(r(p50))' 0 "INFO"
	qcpost "5-Final" "Wage p99 (MZN/month)" `=round(r(p99))' 0 "INFO"
	qcpost "5-Final" "Wage max (MZN/month)" `=round(r(max))' 0 "INFO"
	quietly count if wage > 20 * `wp50'
	qcpost "5-Final" "Wage > 20 x median (outlier watch-list)" `r(N)' `=_N' "FLAG"
	quietly count if age > 60
	qcpost "5-Final" "Age 61-`max_age' (above usual retirement age; report Table 7)" `r(N)' `=_N' "INFO"
	quietly summarize los
	qcpost "5-Final" "Mean length of service (months)" `=round(r(mean))' 0 "INFO"

	// Distribution tables to the log
	display _newline "Age distribution by gender"
	tabulate age gender
	display _newline "Summary of model variables"
	summarize age gender yob year los loa dens wage reference_wage wage_decile_ref wage_decile wage_decile_age_sex pension_class, separator(0)
	display _newline "Mean los/loa and wage by age group"
	generate byte agegrp = floor(age / 5) * 5
	tabstat loa wage adm_imputed, by(agegrp) statistics(mean p50 n) columns(statistics)
	drop agegrp

	// ---- Save -------------------------------------------------------------------------------------------------------
	cd "`outloc'"
	compress
	save "`outdata'_full", replace

	// wage without the TSU adjustment (base + seniority, floored like wage): for wage profiles of future hires
	generate double wage_excl_adjust = max(pay_base_diut, cond(`floor_to_min' == 1, `civil_min_wage', 0))
	replace wage_excl_adjust = wage if wage_imp == 1
	label variable wage_excl_adjust "Monthly base + seniority (MZN), without the 2022 TSU no-loss adjustment"

	local modelvars id yob age gender pension_class year wage wage_excl_adjust reference_wage wage_decile_ref wage_decile ///
		wage_decile_age_sex los loa dens iacc spell_length status ///
		birth_imp gender_imp wage_imp wage_floored adm_imputed adm_heaped contrib_zero
	keep `modelvars'
	order `modelvars'
	compress
	save "`outdata'", replace

	// ---- QC report -----------------------------------------------------------------------------------------------------
	postclose `qc'
	preserve
		use "`qcfile'", clear
		export excel using "`outloc'/`outdata'_QC_report.xlsx", sheet("QC") firstrow(variables) replace
	restore

	display _newline as text "Hard-check failures: $NFAIL"
	log close
	if $NFAIL > 0 {
		display as error "Quality checks FAILED - see log"
		exit 9
	}


********************************************************************************
