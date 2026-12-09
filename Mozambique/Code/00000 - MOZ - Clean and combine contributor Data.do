/*******************************************************************************
WORLD BANK PROSTv2 PENSION ANALYSIS

Title: Clean and combine contributor datasets

Country : Mozambique (public sector - Funcionarios e Agentes do Estado)
Data Year : 2024 base year (payroll extract; latest admission 27 Dec 2024, file dated 29 April 2025)
Date: November 2026

Input :  Data/Informacao dos Funcionarios e Agentes do Estado-29.04.2025.xlsx
           ID, DATA_DE_NASCIMENTO, GENERO, DATA_DE_INGRESSO, CARREIRA, REMUNERACAO
Outputs: Input/MOZ_<baseyear>_Contributors.dta        Model-ready base-year file
         Input/MOZ_<baseyear>_Contributors_full.dta   All raw rows + repair/imputation flags
         Input/MOZ_<baseyear>_QC_report.xlsx          Quality-control tables
         Input/MOZ_<baseyear>_prep_log.log            Stata log
         (see "MOZ - Contributor data preparation - Documentation.md")

Notes:
 1. FOLLOWS THE INPS REPORT (data annex, policy note, Tables 5 and 7):
       - records need a valid birth date, sex and wage;
       - birth dates before 1945 or after 2015 are implausible -> dropped;
       - individuals above age 70 (age in 2025) are erroneous -> dropped;
       - dropped people are "allocated proportionally": the weight scales the kept
         records to the 526,646 positions;
       - wages below the civil-service minimum (MZN 8,758) are set to the minimum (Table 5
         lowest bracket); the report documents no other wage-outlier treatment.
    Dropped rows are saved in MOZ_<baseyear>_Contributors_dropped.dta. Set
    birth_treatment = 2 to repair / impute instead of dropping (no record lost).
 2. One row per civil servant (a payroll snapshot, no history). Everyone is therefore
    an ACTIVE contributor in the base year: status = 1, dens = 12.
 3. Model conventions (taken from the Mexico example file and the model code):
       gender 1 = male, 2 = female;  los, loa, dens are in MONTHS;
       age = baseyear - yob;  wage is MONTHLY, in local currency (MZN);
       pension_class 1 = DB, 2 = DC.
 4. BIRTH YEAR (birth_treatment = 2 only). Only the year field is corrupted (day and month
    are always valid). Systematic patterns repaired (birth_fix):
       1  "0085"  two-digit year with zero century      -> 1985
       2  "0985"  lost leading "1"                      -> 1985
       3  "0198"  digits shifted right, last digit lost -> decade 198x (mid-point 1985)
       4  "1885"  wrong century digits                  -> 1985
    Anything else (e.g. years 5-37, 419, 1100-1200) and any age above 70 is re-assigned
    a birth date drawn at random from valid records of the same gender and wage quintile
    (hot-deck, fixed seed): birth_imp = 1. Headcount, gender and wage are preserved.
 5. The admission date is NOT reliable for most records (admission before birth or at
    age < 18 for ~2/3 of rows; ~49% of rows share one of a few mass-registration
    dates, 38% fall in Feb-May 2007). Treatment (adm_type):
       0 = observed date, feasible and not heaped        -> used as is
       1 = feasible but heaped (registration date)       -> entry = earlier of the date and the imputed date
       2 = infeasible (before birth / entry age < 18)    -> imputed entry date
    Imputed entry age = median entry age of type-0 records, by gender x birth cohort.
 6. weight = target_contributors / rows kept: the file is scaled to the total number of
    positions (526,646 incl. municipalities and public enterprises).
 7. Every assumption is a parameter in Section 0.
*******************************************************************************/

	clear all
	set more off
	version 17


// =============================================================================
//	SECTION 0: USER PARAMETERS
// =============================================================================

	// File locations
	local dataloc "C:\Users\Duncan\OneDrive\World Bank\Mozambique\Data"
	local indata  "Informacao dos Funcionarios e Agentes do Estado-29.04.2025.xlsx"
	local outloc  "C:\Users\Duncan\OneDrive\World Bank\Mozambique\Inputs"

	// Reference dates
	local baseyear   = 2024					// Model base year: age = baseyear - birth year
	local refdate    = mdy(12, 31, 2024)	// loa/los are measured up to here (latest admission is 27 Dec 2024)
	local outdata    "MOZ_`baseyear'_Contributors"

	// Rules of the INPS report (data annex + policy note)
	local birth_treatment = 1				// 1 = follow the report: drop implausible birth dates and ages above 70
											// 2 = alternative: repair / hot-deck them instead (no record lost)
	local min_birth_year  = 1945			// Report: birth dates before 1945 or after 2015 are implausible
	local max_birth_year  = 2015
	local report_age_year = 2025			// Report: age is measured in 2025 (Table 7: workers aged 60-70 as of 2025)
	local max_age         = 70				// Report: individuals above 70 are erroneous (re-allocated proportionally)
	local civil_min_wage  = 8758			// 2024 civil-service minimum wage (MZN/month); lowest bracket of Table 5
	local floor_to_min    = 1				// 1 = wages below the civil-service minimum are set to the minimum (not dropped)

	// Other assumptions (not in the report)
	local min_entry_age   = 18				// Admission before this age is treated as a data error
	local heap_threshold  = 1000			// An admission date shared by more than this many people is "heaped"
	local trust_heaped    = 0				// 1 = use feasible heaped admission dates as observed
	local min_cell_entry  = 30				// Min. trusted records in a gender x cohort cell to use its median entry age
	local seed            = 20241231		// Seed for the hot-deck draws (reproducible)

	// Scaling: total positions (INPS report) incl. municipal governments and public enterprises
	local target_contributors = 526646

	// Pension class: 1 = DB for admissions before dc_year_start, 2 = DC afterwards.
	// The public scheme is a single DB PAYG scheme (policy note), so no DC tier.
	local dc_year_start   = 9999

	// Checks against the raw file and the INPS report
	local expected_rows   = 369201			// Rows in the raw Excel file (hard check against truncated imports)
	local report_n_used   = 357581			// Records used in the INPS 2025 report (benchmark only)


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
		display as text "[`status'] `section' | `check': " as result %12.0fc `n' as text "  (" %5.1f `pct' "%)"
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


// =============================================================================
//	SECTION 1: IMPORT AND RENAME
// =============================================================================

	cd "`dataloc'"
	import excel "`indata'", sheet("Sheet1") firstrow clear allstring

	// The source header of the earnings column contains a trailing blank ("REMUNERACAO "),
	// so rename by position after checking the layout.
	ds
	local vars `r(varlist)'
	assert `: word count `vars'' == 6
	assert "`: word 1 of `vars''" == "ID"
	assert "`: word 2 of `vars''" == "DATA_DE_NASCIMENTO"
	assert "`: word 3 of `vars''" == "GENERO"
	assert "`: word 4 of `vars''" == "DATA_DE_INGRESSO"
	assert "`: word 5 of `vars''" == "CARREIRA"
	assert substr("`: word 6 of `vars''", 1, 11) == "REMUNERACAO"
	rename (`vars') (uid_str birth_str gender_str adm_str occupation earn_str)
	generate long rowid = _n						// Original row order (for reproducible draws)

	qcpost "1-Raw" "Rows in raw file" `=_N' `=_N' "INFO"
	if `=_N' != `expected_rows' {
		display as error "Row count differs from expected (`expected_rows')"
		qcpost "1-Raw" "Row count differs from expected_rows" `=_N' `expected_rows' "FAIL"
		global NFAIL = $NFAIL + 1
	}
	local n_raw = _N


// =============================================================================
//	SECTION 2: PARSE RAW FIELDS
// =============================================================================

	// ID
	destring uid_str, generate(uid) force

	// Admission date: dd/mm/yyyy[ hh:mm:ss]
	generate long admission_date = daily(substr(strtrim(adm_str), 1, 10), "DMY")
	format admission_date %td

	// Birth date: parse day, month and YEAR separately, because the year field is the
	// one that is corrupted (see Section 3).
	generate byte   birth_day   = real(substr(strtrim(birth_str), 1, 2))
	generate byte   birth_month = real(substr(strtrim(birth_str), 4, 2))
	generate int    birth_year_raw = real(substr(strtrim(birth_str), 7, 4))
	generate byte   birth_fmt_ok = inrange(birth_day, 1, 31) & inrange(birth_month, 1, 12) & !missing(birth_year_raw) ///
		& length(strtrim(birth_str)) >= 10

	// Earnings (accept a decimal comma)
	replace earn_str = subinstr(strtrim(earn_str), ",", ".", .)
	destring earn_str, generate(earnings) force

	// Gender: model convention 1 = male, 2 = female
	generate byte gender = .
	replace gender = 1 if lower(strtrim(gender_str)) == "masculino"
	replace gender = 2 if lower(strtrim(gender_str)) == "feminino"
	label define gender_lbl 1 "Male" 2 "Female"
	label values gender gender_lbl

	// Occupation: the file mixes proper accents and corrupted characters (T?cnico /
	// Tecnico) for the same career. Strip every non-alphanumeric character to
	// build a key that is identical for both spellings.
	generate occ_key = lower(ustrregexra(occupation, "[^A-Za-z0-9]", ""))
	generate byte occ_encoding_issue = ustrregexm(occupation, "[^\x00-\x7F]")	// accents or corrupted characters
	egen occ_id = group(occ_key)

	quietly levelsof occupation
	local n_occ_raw = r(r)
	quietly levelsof occ_key
	local n_occ_key = r(r)
	qcpost "2-Parse" "Distinct careers (raw spelling)"            `n_occ_raw' `n_occ_raw' "INFO"
	qcpost "2-Parse" "Distinct careers after encoding repair"     `n_occ_key' `n_occ_raw' "INFO"
	quietly count if occ_encoding_issue
	qcpost "2-Parse" "Rows with non-ASCII characters in career (accents / corrupted)"   `r(N)' `=_N' "FLAG"
	quietly count if missing(uid)
	qcpost "2-Parse" "Missing / non-numeric ID"                    `r(N)' `=_N' "INFO"
	quietly count if !birth_fmt_ok
	qcpost "2-Parse" "Birth date with invalid day / month / format" `r(N)' `=_N' "INFO"
	quietly count if missing(admission_date)
	qcpost "2-Parse" "Unparseable admission date"                  `r(N)' `=_N' "INFO"
	quietly count if missing(gender)
	qcpost "2-Parse" "Unrecognised gender label"                   `r(N)' `=_N' "INFO"
	quietly count if missing(earnings)
	qcpost "2-Parse" "Missing / non-numeric earnings"              `r(N)' `=_N' "INFO"

	drop uid_str gender_str adm_str earn_str


// =============================================================================
//	SECTION 3: REPAIR / IMPUTE (nothing is dropped)
// =============================================================================

	sort rowid
	set seed `seed'

	// ---- 3a. ID: keep the payroll ID; duplicates / missing get a new unique ID ----
	quietly summarize uid
	local maxid = r(max)
	bysort uid (rowid): generate byte id_issue = (_n > 1 | missing(uid))
	sort rowid
	generate double id = uid
	replace id = `maxid' + rowid if id_issue
	quietly count if id_issue
	qcpost "3-Repair" "ID missing or duplicated (new ID assigned)" `r(N)' `=_N' "FLAG"

	// ---- 3b. Wage: floor at the civil-service minimum -------------------------------
	// The report's wage table (Table 5) starts at the civil-service minimum of MZN 8,758 and
	// puts about 3% of staff in that bracket: wages below it are treated as the minimum,
	// not dropped. The report documents no other wage-outlier treatment (no top-coding).
	generate double wage = earnings
	generate byte wage_floored = (earnings < `civil_min_wage') & !missing(earnings)
	quietly count if wage_floored
	qcpost "3-Report" "Wage below civil-service minimum (floored to minimum if floor_to_min = 1)" `r(N)' `=_N' "FLAG"
	quietly count if earnings < 1000
	qcpost "3-Report" "  of which below MZN 1,000 (almost certainly errors)" `r(N)' `=_N' "FLAG"
	replace wage = `civil_min_wage' if wage_floored & `floor_to_min' == 1

	// ---- 3c. Birth year -----------------------------------------------------------------
	// birth_treatment 1 (report): records with a birth year outside 1945-2015 are dropped, and
	//                  records above 70 (age in 2025) are dropped as erroneous; the remaining
	//                  records are re-weighted so the dropped people are spread proportionally.
	// birth_treatment 2 (alternative): systematic year errors are repaired and everything else
	//                  gets a hot-deck birth date from a donor of the same gender and wage
	//                  quintile (no record lost).
	generate int  birth_year = birth_year_raw
	generate byte birth_fix = 0
	if `birth_treatment' == 2 {
		replace birth_fix = 1 if inrange(birth_year_raw, 77, 99)		// 0085 -> 1985
		replace birth_year = 1900 + birth_year_raw if birth_fix == 1
		replace birth_fix = 2 if inrange(birth_year_raw, 900, 999)		// 0985 -> 1985
		replace birth_year = 1000 + birth_year_raw if birth_fix == 2
		replace birth_fix = 3 if inrange(birth_year_raw, 191, 199)		// 0198 -> 198x (decade mid-point)
		replace birth_year = birth_year_raw * 10 + 5 if birth_fix == 3
		replace birth_fix = 4 if inrange(birth_year_raw, 1000, 1899)	// 1885 -> 1985
		replace birth_year = 1900 + mod(birth_year_raw, 100) if birth_fix == 4
	}
	label define fix_lbl 0 "No repair" 1 "yy -> 19yy" 2 "9yy -> 19yy" 3 "19d -> 19d5" 4 "1[0-8]yy -> 19yy"
	label values birth_fix fix_lbl
	forvalues t = 1/4 {
		quietly count if birth_fix == `t'
		local lab : label fix_lbl `t'
		qcpost "3-Report" "Birth year repaired (birth_treatment = 2): `lab'" `r(N)' `=_N' "FLAG"
	}

	generate int  age_report = `report_age_year' - birth_year				// Age used by the report (2025)
	generate byte bad_year   = birth_fmt_ok & !inrange(birth_year, `min_birth_year', `max_birth_year')
	generate byte bad_age    = birth_fmt_ok & !bad_year & age_report > `max_age'
	generate byte age_under18 = birth_fmt_ok & !bad_year & (`baseyear' - birth_year) < 18	// Kept (report has no minimum age), flagged
	generate byte birth_imp  = (`birth_treatment' == 2) & (bad_year | bad_age)

	// ---- 3d. Records dropped by the report's rules ------------------------------------
	generate byte excl = 0
	replace excl = 1 if !birth_fmt_ok										// no valid birth date
	replace excl = 2 if excl == 0 & missing(gender)							// no sex
	replace excl = 3 if excl == 0 & (missing(earnings) | earnings <= 0)		// no wage
	replace excl = 4 if excl == 0 & bad_year & `birth_treatment' == 1		// birth year outside 1945-2015
	replace excl = 5 if excl == 0 & bad_age  & `birth_treatment' == 1		// older than 70 in 2025
	label define excl_lbl 0 "Kept" 1 "No valid birth date" 2 "No sex" 3 "No wage" ///
		4 "Birth year outside 1945-2015" 5 "Age above 70 (2025)"
	label values excl excl_lbl
	forvalues e = 1/5 {
		quietly count if excl == `e'
		local lab : label excl_lbl `e'
		qcpost "3-Excl" "Dropped: `lab'" `r(N)' `n_raw' "EXCL"
	}
	quietly count if excl > 0
	local n_dropped = r(N)
	qcpost "3-Excl" "Dropped: total" `n_dropped' `n_raw' "EXCL"
	quietly count if birth_imp
	qcpost "3-Report" "Birth date re-assigned by hot-deck (birth_treatment = 2)" `r(N)' `n_raw' "FLAG"
	quietly count if age_under18 & excl == 0
	qcpost "3-Report" "Kept but under 18 in the base year (report has no minimum age)" `r(N)' `n_raw' "FLAG"

	// Birth date from the (repaired) year and the observed day/month.
	// Day 29-31 that does not exist in that month falls back to the 28th.
	generate long birthdate = mdy(birth_month, birth_day, birth_year) if birth_fmt_ok & !birth_imp
	replace birthdate = mdy(birth_month, 28, birth_year) if missing(birthdate) & birth_fmt_ok & !birth_imp
	format birthdate %td

	// Save the dropped records, then remove them
	preserve
		keep if excl > 0
		keep rowid uid birth_str occupation admission_date earnings gender excl
		cd "`outloc'"
		save "`outdata'_dropped", replace
	restore
	drop if excl > 0
	local n_kept = _N
	qcpost "3-Excl" "Rows kept" `n_kept' `n_raw' "INFO"
	qcpost "3-Excl" "Benchmark: records used in the INPS report (diff = rows kept - benchmark)" `=`n_kept' - `report_n_used'' `report_n_used' "INFO"

	// ---- 3e. Hot-deck (birth_treatment = 2 only) -------------------------------------
	if `birth_treatment' == 2 {
		// Donors are matched on gender AND wage quintile: the errors are concentrated in
		// low-grade careers, so matching on wage keeps the age-wage relationship.
		egen byte wq = xtile(wage), nq(5)
		generate long donor_k = .
		foreach g in 1 2 {
			forvalues q = 1/5 {
				quietly count if gender == `g' & wq == `q' & !birth_imp
				local nd = r(N)
				if `nd' == 0 {
					display as error "No donors for gender `g', wage quintile `q'"
					exit 459
				}
				replace donor_k = 1 + floor(runiform() * `nd') if birth_imp & gender == `g' & wq == `q'
			}
		}
		preserve
			keep if !birth_imp
			drop donor_k
			sort gender wq rowid
			by gender wq: generate long donor_k = _n
			rename birthdate d_birthdate
			keep gender wq donor_k d_birthdate
			tempfile donors
			save `donors'
		restore
		merge m:1 gender wq donor_k using `donors', keepusing(d_birthdate) keep(1 3) nogenerate
		replace birthdate = d_birthdate if birth_imp
		drop d_birthdate donor_k wq
		replace birth_year = year(birthdate)
	}
	assert !missing(birthdate)
	sort rowid

	// ---- 3f. Age and admission diagnostics (after the birth date is final) -----------
	generate age        = `baseyear' - birth_year							// Model convention (age = year - yob)
	generate age_exact  = (`refdate' - birthdate) / 365.25					// For admission-age checks only
	generate byte birth_jan1 = (day(birthdate) == 1 & month(birthdate) == 1) & !birth_imp	// Heaping on 1 Jan: day/month probably unknown
	generate byte age_over_retire = age > 60

	// Duplicate profiles (flag only: many staff are genuinely hired together)
	bysort birthdate gender admission_date occ_key wage: generate byte dup_profile = (_N > 1)
	sort rowid

	generate adm_age = (admission_date - birthdate) / 365.25
	generate byte adm_missing = missing(admission_date)
	generate byte adm_future  = admission_date > `refdate' & !missing(admission_date)
	generate byte adm_before_birth = admission_date < birthdate & !missing(admission_date)
	generate byte adm_too_young    = adm_age < `min_entry_age' & !missing(adm_age)
	generate byte adm_ok = !adm_missing & !adm_future & !adm_too_young
	bysort admission_date: generate adm_date_n = _N
	sort rowid
	generate byte adm_heaped = adm_date_n > `heap_threshold' & !missing(admission_date)

	foreach f in dup_profile birth_jan1 age_over_retire age_under18 adm_missing adm_future adm_before_birth adm_too_young adm_heaped {
		quietly count if `f' == 1
		qcpost "3-Flags" "`f' (kept rows)" `r(N)' `=_N' "FLAG"
	}


// =============================================================================
//	SECTION 4: DERIVE MODEL VARIABLES
// =============================================================================

	// ---- Entry date -------------------------------------------------------------
	// adm_type 0: feasible, not heaped      -> observed date
	//          1: feasible but heaped       -> earlier of observed (registration) date and imputed date
	//          2: infeasible                -> imputed date
	// Imputed entry age = median age at admission of type-0 records in the same
	// gender x birth-cohort cell (gender median if the cell is small), capped at current age.
	generate byte adm_trusted = adm_ok & (!adm_heaped | `trust_heaped' == 1)
	generate byte adm_type = cond(adm_trusted, 0, cond(adm_ok, 1, 2))
	label define admtype_lbl 0 "Observed" 1 "Heaped (capped)" 2 "Infeasible (imputed)"
	label values adm_type admtype_lbl
	forvalues t = 0/2 {
		quietly count if adm_type == `t'
		local lab : label admtype_lbl `t'
		qcpost "4-Derive" "Admission date treatment: `lab'" `r(N)' `n_kept' "FLAG"
	}

	generate byte cohort = 1 + (birth_year > 1960) + (birth_year > 1970) + (birth_year > 1980) + (birth_year > 1990)
	egen double med_cell = median(adm_age) if adm_trusted, by(gender cohort)
	egen double med_cell_all = max(med_cell), by(gender cohort)
	egen double n_cell = count(adm_age) if adm_trusted, by(gender cohort)
	egen double n_cell_all = max(n_cell), by(gender cohort)
	egen double med_gender = median(adm_age) if adm_trusted, by(gender)
	egen double med_gender_all = max(med_gender), by(gender)
	generate double entry_age_imp = cond(n_cell_all >= `min_cell_entry' & !missing(n_cell_all), med_cell_all, med_gender_all)
	replace entry_age_imp = max(min(entry_age_imp, floor(age_exact)), `min_entry_age' - 1) // never above current age
	foreach g in 1 2 {
		quietly summarize adm_age if adm_trusted & gender == `g', detail
		qcpost "4-Derive" "Median trusted age at admission, gender `g' (years x10)" `=round(10*r(p50))' 0 "INFO"
	}
	drop med_cell med_cell_all n_cell n_cell_all med_gender med_gender_all

	generate byte adm_imputed = (adm_type > 0)								// Entry date not purely observed
	generate long entry_date = admission_date
	generate long entry_imp  = min(birthdate + round(entry_age_imp * 365.25), `refdate')
	replace entry_date = entry_imp if adm_type == 2
	replace entry_date = min(admission_date, entry_imp) if adm_type == 1
	format entry_date entry_imp %td
	quietly count if adm_imputed
	qcpost "4-Derive" "Entry date imputed or capped (adm_imputed = 1)" `r(N)' `n_kept' "FLAG"

	// ---- Length of affiliation (months, inclusive of entry and reference months) ----
	generate int loa = (year(`refdate') - year(entry_date)) * 12 + (month(`refdate') - month(entry_date)) + 1
	replace loa = 1 if loa < 1

	// ---- Length of service (months of contributions) ---------------------------
	// A payroll snapshot has no gaps: every month since entry is a month of service.
	generate int los = loa

	// ---- Contribution density in the base year: months of contributions in baseyear --
	generate byte dens = 12
	replace dens = min(12, 13 - month(entry_date)) if year(entry_date) == `baseyear'
	replace dens = min(dens, loa)

	// ---- Other model variables --------------------------------------------------
	generate int yob = birth_year
	generate int year = `baseyear'
	generate double reference_wage = wage
	generate byte status = 1									// Active
	generate double weight = `target_contributors' / `n_kept'	// Scales the file to total positions
	generate double iacc = 0									// No individual account balance observed
	generate int spell_length = los								// Recomputed by the model from dens, los and loa

	generate byte pension_class = 1
	replace pension_class = 2 if year(entry_date) >= `dc_year_start'
	label define pclass_lbl 1 "DB" 2 "DC"
	label values pension_class pclass_lbl

	// ---- Wage deciles ---------------------------------------------------------
	xtile wage_decile_ref = wage, nq(10)
	generate byte wage_decile = wage_decile_ref
	bysort age gender: generate cell_n = _N
	egen byte wage_decile_age_sex = xtile(wage), nq(10) by(age gender)
	replace wage_decile_age_sex = wage_decile_ref if cell_n < 20		// Too few people for within-cell deciles
	quietly count if cell_n < 20
	qcpost "4-Derive" "Rows in age x gender cells < 20 (age-sex decile = overall decile)" `r(N)' `n_kept' "FLAG"
	drop cell_n
	sort rowid

	// ---- Variable types and labels ------------------------------------------------
	recast byte wage_decile_ref wage_decile wage_decile_age_sex
	label variable id               "Unique ID (payroll)"
	label variable age              "Age = baseyear - year of birth"
	label variable gender           "1 = male, 2 = female"
	label variable yob              "Year of birth"
	label variable year             "Base year"
	label variable los              "Length of service (months)"
	label variable loa              "Length of affiliation (months)"
	label variable dens             "Months of contributions in base year"
	label variable wage             "Monthly gross remuneration (MZN)"
	label variable reference_wage   "Reference wage (= latest wage)"
	label variable iacc             "Individual account balance"
	label variable status           "1 = active"
	label variable pension_class    "1 = DB, 2 = DC"
	label variable wage_decile_ref  "Wage decile (all contributors)"
	label variable wage_decile      "Wage decile (current year)"
	label variable wage_decile_age_sex "Wage decile within age and gender"
	label variable birth_fix        "Systematic birth-year repair applied"
	label variable birth_imp        "1 = birth date re-assigned (hot-deck)"
	label variable adm_imputed      "1 = entry date imputed or capped (admission date unusable)"
	label variable adm_heaped       "1 = admission date shared by many people (registration date?)"
	label variable wage_floored     "1 = wage below the civil-service minimum (set to the minimum if floor_to_min = 1)"


// =============================================================================
//	SECTION 5: QUALITY CHECKS ON THE FINAL FILE
// =============================================================================

	// Nothing was dropped
	local rs = cond(_N + `n_dropped' == `n_raw', "PASS", "FAIL")
	if "`rs'" == "FAIL" global NFAIL = $NFAIL + 1
	qcpost "5-Final" "Rows kept + rows dropped = rows in raw file" `=_N + `n_dropped'' `n_raw' "`rs'"

	qcassert "ID is never missing"                                  "!missing(id)"
	qcassert "No required variable is missing" ///
		"!missing(age, gender, yob, year, wage, dens, loa, los, iacc, spell_length, wage_decile_ref, wage_decile, wage_decile_age_sex, status, weight, pension_class)"
	bysort id: generate byte chk_dup = (_N > 1)
	qcassert "ID is unique"                                         "chk_dup == 0"
	drop chk_dup
	sort rowid
	qcassert "Gender is 1 or 2"                                     "inlist(gender, 1, 2)"
	qcassert "Birth year within [`min_birth_year', `max_birth_year']" "inrange(yob, `min_birth_year', `max_birth_year')"
	qcassert "Age in `report_age_year' not above `max_age' (report rule)" "`report_age_year' - yob <= `max_age'"
	qcassert "Birth date is a real date before the reference date"  "!missing(birthdate) & birthdate < `refdate'"
	qcassert "yob + age = base year"                                "yob + age == year"
	qcassert "Wage > 0 (and >= civil-service minimum if floor_to_min = 1)" "wage > 0 & (wage >= `civil_min_wage' | `floor_to_min' == 0)"
	qcassert "1 <= los <= loa"                                      "los >= 1 & los <= loa"
	qcassert "0 <= dens <= 12 and dens <= loa"                      "inrange(dens, 0, 12) & dens <= loa"
	qcassert "Wage deciles in 1..10"                                "inrange(wage_decile_ref, 1, 10) & inrange(wage_decile, 1, 10) & inrange(wage_decile_age_sex, 1, 10)"
	qcassert "Pension class is 1 or 2"                              "inlist(pension_class, 1, 2)"
	qcassert "Implied entry age >= 15 (legal minimum; rows under 18 in the base year exempt)" "age_exact - (loa - 1) / 12 >= 15 - 1/12 | age_under18 == 1"
	qcassert "Implied entry age not above current age"              "(loa - 1) / 12 <= age_exact + 1/12"
	qcassert "Entry not after the reference date"                   "entry_date <= `refdate'"
	qcassert "Observed (not imputed) entry age >= `min_entry_age'"  "adm_imputed == 1 | adm_age >= `min_entry_age'"

	quietly summarize weight
	local wsum = r(sum)
	local wst = cond(abs(`wsum' - `target_contributors') < 1, "PASS", "FAIL")
	if "`wst'" == "FAIL" global NFAIL = $NFAIL + 1
	qcpost "5-Final" "Sum of weights = target contributors" `=round(`wsum')' `target_contributors' "`wst'"
	qcassert "Weight > 0 and identical for all rows"        "weight > 0 & weight == weight[1]"

	// Distribution check: the repair must not distort the age structure.
	// Compare mean age, female share and mean wage of imputed vs other records.
	foreach v in age wage {
		quietly summarize `v' if birth_imp == 0
		local m0 = r(mean)
		quietly summarize `v' if birth_imp == 1
		local m1 = r(mean)
		qcpost "5-Final" "Mean `v': birth_imp==0 (x100)" `=round(100*`m0')' 0 "INFO"
		qcpost "5-Final" "Mean `v': birth_imp==1 (x100)" `=round(100*`m1')' 0 "INFO"
	}

	// Soft (informative) checks
	quietly count if adm_imputed
	qcpost "5-Final" "Share of rows with imputed entry date (high = weak service data)" `r(N)' `=_N' "INFO"
	quietly count if gender == 2
	qcpost "5-Final" "Female contributors" `r(N)' `=_N' "INFO"
	quietly summarize wage, detail
	local wp50 = r(p50)
	local wp99 = r(p99)
	local wmax = r(max)
	local wmean = r(mean)
	qcpost "5-Final" "Wage mean (MZN/month; report: ~24,890 for all staff)" `=round(`wmean')' 0 "INFO"
	qcpost "5-Final" "Wage p50 (MZN/month)" `=round(`wp50')' 0 "INFO"
	qcpost "5-Final" "Wage p99 (MZN/month)" `=round(`wp99')' 0 "INFO"
	qcpost "5-Final" "Wage max (MZN/month)" `=round(`wmax')' 0 "INFO"
	quietly count if wage > 20 * `wp50'
	qcpost "5-Final" "Wage > 20 x median (outlier watch-list)" `r(N)' `=_N' "FLAG"
	quietly count if age > 60
	qcpost "5-Final" "Age 61-`max_age' (above usual retirement age; report Table 7)" `r(N)' `=_N' "INFO"

	// Distribution tables to the log
	display _newline "Birth-year repair by type"
	tabulate birth_fix birth_imp, missing
	display _newline "Age distribution by gender"
	tabulate age gender
	display _newline "Summary of model variables"
	summarize age gender yob year los loa dens wage reference_wage wage_decile_ref wage_decile wage_decile_age_sex pension_class, separator(0)
	display _newline "Mean los/loa and wage by age group"
	generate byte agegrp = floor(age / 5) * 5
	tabstat loa wage adm_imputed birth_imp, by(agegrp) statistics(mean p50 n) columns(statistics)
	drop agegrp

	// ---- Save -----------------------------------------------------------------
	cd "`outloc'"
	compress
	save "`outdata'_full", replace

	local modelvars id yob age gender pension_class year wage reference_wage wage_decile_ref wage_decile ///
		wage_decile_age_sex los loa dens iacc spell_length status weight ///
		birth_imp birth_fix wage_floored adm_imputed adm_heaped occ_id
	keep `modelvars'
	order `modelvars'
	compress
	save "`outdata'", replace

	// ---- QC report --------------------------------------------------------------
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
