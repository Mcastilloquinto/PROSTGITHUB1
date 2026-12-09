/*******************************************************************************
WORLD BANK PROSTv2 PENSION ANALYSIS

Title:   Clean and prepare the pensioner data (step C1 of the Albanian plan)

Country: Albania (compulsory scheme of the Social Insurance Institute, SII)
Data:    Pensions in payment in 2022. Base year of the model: 2022
Date:    November 2026

Inputs (copies of the SII workbooks made by "00 - ALB - Convert workbooks to csv.py")
  Inputs/RAW/old_age_beneficiaries.csv      573,878 old-age pensions, with the months contributed per year
  Inputs/RAW/disability_beneficiaries.csv    64,584 disability pensions
  Inputs/RAW/survivor_beneficiaries.csv      39,455 survivor pensions

What this script does (no record is dropped)
  1. Brings the three files to one layout, the one the model reads (as for Mozambique), plus the
     Albanian items: urban or rural, kind of pension, relation of a survivor to the deceased,
     length of service, compensations and supplementary pensions.
  2. Splits what a pensioner receives into three amounts:
        pension_benefit   the pension of the compulsory scheme (BASIC PENSION / CURRENT PENSION)
        compensations     other compensations paid by the state budget (Article 38 + 39, war veterans, ...)
        supplementary     supplementary pensions by law (8097, 10142, 10139, ...)
  3. Repairs impossible values by rule and flags every repair:
        benefit missing, zero or above max_benefit   -> median of the same type, gender and 5-year age group
        year of award missing or outside the range   -> birth year + median age at award of the same type and gender
        birth year outside the range                 -> award year - median age at award of the same type and gender
        service above max_service years              -> set to missing (not used by the model for pensions in payment)
  4. Lines with no identifier (the line of column totals at the end of the disability workbook) are
     counted and left out; they are not records.
  5. A survivor with no relation recorded is a child if the pension started by age 25, otherwise a spouse.

Outputs
  Inputs/ALB_2022_Pensioners.dta                 model-ready file, one row per pension
  Inputs/ALB_2022_OldAge_history_raw.dta         old-age pensions with the months contributed per year (for step C2)
  Outputs/ALB_2022_Pensioners_checks.csv         counts and means against the SII aggregates
  Outputs/ALB_2022_Pensioners.log

Requires: official Stata 17 or later
*******************************************************************************/

	clear all
	set more off
	version 17


// =============================================================================
//	SECTION 0: USER PARAMETERS
// =============================================================================

	local rootdir "C:\Users\Duncan\OneDrive\World Bank\Albania"
	local rawdir  "`rootdir'\Inputs\RAW"
	local indir   "`rootdir'\Inputs"
	local outdir  "`rootdir'\Outputs"
	local outdata "ALB_2022_Pensioners"

	local baseyear = 2022

	// Plausible ranges (a value outside is repaired and flagged)
	local min_birth_year = 1900
	local min_start_year = 1950
	// Monthly pension of the compulsory scheme above this amount (ALL) is an input error
	local max_benefit = 500000
	// Years of service above this are an input error
	local max_service = 60
	local max_age = 100

	capture log close
	log using "`outdir'/`outdata'.log", replace text

	tempname chk
	tempfile chkfile
	postfile `chk' str90 item double value str70 note using `chkfile'


// =============================================================================
//	SECTION 1: OLD-AGE PENSIONS
// =============================================================================

	import delimited using "`rawdir'\old_age_beneficiaries.csv", varnames(nonames) rowrange(2) stringcols(_all) ///
		encoding("utf-8") bindquote(strict) clear
	post `chk' ("Old-age file: rows") (_N) ("SII aggregate 2022: 572,736")

	rename (v2 v3 v4 v5 v6 v7) (source_id subtype_text urban_text sex birth_text start_text)
	generate double los_years = real(v11)
	replace los_years = real(v9) + real(v10) / 12 if missing(los_years) & !missing(real(v9))
	generate double start_benefit   = real(v12)
	generate double pension_benefit = real(v13)
	// Compensations: the general column and the seven named ones, and the martyrs' supplement (DESHMORI)
	generate double compensations = 0
	foreach v in v14 v15 v16 v17 v18 v19 v20 v21 v32 {
		replace compensations = compensations + real(`v') if !missing(real(`v'))
	}
	// Supplementary pensions by law (Laws 8097, 8087, 8661, 10142, 9128, 9361, 10139, 150/2014, 29/2019 twice)
	generate double supplementary = 0
	foreach v in v22 v23 v24 v25 v26 v27 v28 v29 v30 v31 {
		replace supplementary = supplementary + real(`v') if !missing(real(`v'))
	}
	generate double suppl_8097  = real(v22)
	generate double suppl_10142 = real(v25)
	generate double suppl_10139 = real(v28)
	generate birthdate = date(birth_text, "YMD")
	generate startdate = date(start_text, "YMD")
	generate int startyear_raw = real(v8)

	// Months contributed: before 1994, each year 1995-2022, and the service and last year derived from them
	generate double months_pre1994 = real(v33)
	forvalues y = 1995/2022 {
		local k = `y' - 1995 + 34
		generate byte months_`y' = real(v`k')
	}
	generate double los_years_history = real(v62)
	generate int last_contribution_year = real(v63)
	generate byte has_history = !missing(last_contribution_year)

	generate byte pension_type = 1
	generate byte survivor_class = 0
	generate str40 relation_text = ""
	drop v*
	tempfile oldage
	save `oldage'


// =============================================================================
//	SECTION 2: DISABILITY PENSIONS
// =============================================================================

	import delimited using "`rawdir'\disability_beneficiaries.csv", varnames(nonames) rowrange(2) stringcols(_all) ///
		encoding("utf-8") bindquote(strict) clear
	// A line with no identifier is not a pension: the workbook ends with a line of column totals
	quietly count if strtrim(v2) == ""
	post `chk' ("Disability file: lines with no identifier (column totals), left out") (r(N)) ("")
	drop if strtrim(v2) == ""
	post `chk' ("Disability file: rows") (_N) ("SII aggregate 2022: 67,167")

	rename (v2 v3 v4 v5 v6 v7) (source_id subtype_text urban_text sex birth_text start_text)
	generate double los_years = real(v8) + cond(missing(real(v9)), 0, real(v9)) / 12
	generate double start_benefit   = real(v10)
	generate double pension_benefit = real(v12)
	generate double compensations   = cond(missing(real(v13)), 0, real(v13))
	generate double supplementary   = cond(missing(real(v14)), 0, real(v14))
	generate birthdate = date(birth_text, "MDY")
	generate startdate = date(start_text, "MDY")
	generate int startyear_raw = year(startdate)
	generate byte pension_type = 2
	generate byte survivor_class = 0
	generate str40 relation_text = ""
	generate byte has_history = 0
	drop v*
	tempfile disability
	save `disability'


// =============================================================================
//	SECTION 3: SURVIVOR PENSIONS
// =============================================================================

	import delimited using "`rawdir'\survivor_beneficiaries.csv", varnames(nonames) rowrange(2) stringcols(_all) ///
		encoding("utf-8") bindquote(strict) clear
	post `chk' ("Survivor file: rows") (_N) ("SII aggregate 2022: 47,020")

	rename (v2 v3 v4 v5 v6 v7 v8) (source_id subtype_text relation_text urban_text sex birth_text start_text)
	// Service of the deceased
	generate double los_years = real(v9) + cond(missing(real(v10)), 0, real(v10)) / 12
	generate double start_benefit   = real(v11)
	generate double pension_benefit = real(v13)
	generate double compensations   = cond(missing(real(v14)), 0, real(v14))
	generate double supplementary   = cond(missing(real(v15)), 0, real(v15))
	generate birthdate = date(birth_text, "MDY")
	generate startdate = date(start_text, "MDY")
	generate int startyear_raw = year(startdate)
	generate byte pension_type = 3
	// Relation to the deceased: 1 spouse, 2 child, 3 parent or other dependant
	generate byte survivor_class = 3
	replace survivor_class = 1 if inlist(strtrim(relation_text), "Widow", "Widower")
	replace survivor_class = 2 if inlist(strtrim(relation_text), "Daughter", "Son", "Grandchild")
	// No relation recorded: a child if the pension started before age child_max_age, otherwise a spouse
	local child_max_age = 25
	generate byte flag_relation_imputed = (strtrim(relation_text) == "")
	replace survivor_class = cond(year(startdate) - year(birthdate) <= `child_max_age', 2, 1) if flag_relation_imputed == 1
	quietly count if flag_relation_imputed == 1
	post `chk' ("Survivor file: rows with no relation (class set from the age at award)") (r(N)) ("")
	generate byte has_history = 0
	drop v*

	append using `disability'
	append using `oldage'


// =============================================================================
//	SECTION 4: COMMON VARIABLES, REPAIRS AND FLAGS
// =============================================================================

	generate byte gender = cond(upper(strtrim(sex)) == "M", 1, cond(upper(strtrim(sex)) == "F", 2, .))
	generate byte urban  = cond(upper(strtrim(urban_text)) == "U", 1, cond(upper(strtrim(urban_text)) == "R", 0, .))
	format birthdate startdate %td
	generate int yob = year(birthdate)
	generate int startyear = startyear_raw
	replace startyear = year(startdate) if missing(startyear) & !missing(startdate)

	// ---- Birth year and year of award ------------------------------------------------------------------------------
	generate byte flag_yob_imputed   = (missing(yob) | yob < `min_birth_year' | yob > `baseyear')
	generate byte flag_start_imputed = (missing(startyear) | startyear < `min_start_year' | startyear > `baseyear')
	generate int age_at_award = startyear - yob if flag_yob_imputed == 0 & flag_start_imputed == 0
	bysort pension_type survivor_class gender: egen double med_age_award = median(age_at_award)
	replace startyear = min(`baseyear', yob + round(med_age_award)) if flag_start_imputed == 1 & flag_yob_imputed == 0
	replace yob = startyear - round(med_age_award) if flag_yob_imputed == 1 & flag_start_imputed == 0
	// Both unusable: the median birth year of the type and gender, and the median age at award
	bysort pension_type survivor_class gender: egen double med_yob = median(cond(flag_yob_imputed == 0, yob, .))
	replace yob = round(med_yob) if flag_yob_imputed == 1 & flag_start_imputed == 1
	replace startyear = min(`baseyear', yob + round(med_age_award)) if flag_yob_imputed == 1 & flag_start_imputed == 1
	drop age_at_award med_age_award med_yob

	generate int age = `baseyear' - yob
	generate int age_at_retirement = startyear - yob

	// ---- Benefit ----------------------------------------------------------------------------------------------------
	generate double pension_benefit_raw = pension_benefit
	generate byte flag_benefit_imputed = (missing(pension_benefit) | pension_benefit <= 0 | pension_benefit > `max_benefit')
	generate int age5 = floor(age / 5) * 5
	bysort pension_type survivor_class gender age5: egen double med_benefit = median(cond(flag_benefit_imputed == 0, pension_benefit, .))
	bysort pension_type gender: egen double med_benefit2 = median(cond(flag_benefit_imputed == 0, pension_benefit, .))
	replace pension_benefit = cond(missing(med_benefit), med_benefit2, med_benefit) if flag_benefit_imputed == 1
	drop age5 med_benefit med_benefit2
	// Compensations and supplementary pensions above the same limit are input errors as well
	generate byte flag_extra_capped = (compensations > `max_benefit' | supplementary > `max_benefit')
	replace compensations = 0 if compensations > `max_benefit'
	replace supplementary = 0 if supplementary > `max_benefit'

	// ---- Service ----------------------------------------------------------------------------------------------------
	generate byte flag_service_invalid = (los_years > `max_service' & !missing(los_years))
	replace los_years = . if flag_service_invalid == 1
	generate int los = round(los_years * 12)

	// ---- Kind of pension --------------------------------------------------------------------------------------------
	// 1 full, 2 partial, 3 mothers with many children, 4 early or reduced, 5 other (old-age and disability);
	// survivors: the share of the deceased's pension that is paid
	generate str60 st = lower(strtrim(subtype_text))
	generate byte pension_subtype = 5
	replace pension_subtype = 1 if strpos(st, "full") > 0
	replace pension_subtype = 2 if strpos(st, "partial") > 0
	replace pension_subtype = 3 if strpos(st, "mother") > 0
	replace pension_subtype = 4 if strpos(st, "early") > 0 | strpos(st, "reduc") > 0
	generate double survivor_share = .
	replace survivor_share = 1.00 if pension_type == 3 & strpos(st, "full") > 0
	replace survivor_share = 0.75 if pension_type == 3 & strpos(st, "75%") > 0
	replace survivor_share = 0.50 if pension_type == 3 & strpos(st, "50%") > 0
	replace survivor_share = 0.25 if pension_type == 3 & strpos(st, "25%") > 0
	drop st

	// ---- Model variables --------------------------------------------------------------------------------------------
	replace flag_relation_imputed = 0 if missing(flag_relation_imputed)
	label variable flag_relation_imputed "Survivor with no relation recorded: class set from the age at award"
	generate int year = `baseyear'
	generate byte pension_class = 1
	generate byte pension_id = pension_type
	generate double weight = 1
	generate byte flag_age_too_low  = (age < 40 & pension_type == 1)
	generate byte flag_age_too_high = (age > `max_age')
	generate byte flag_old_age_early = (pension_type == 1 & age_at_retirement < 40)
	generate byte flag_start_before_birth = (age_at_retirement < 0)

	sort pension_type source_id, stable
	generate long id = _n

	label define pension_type 1 "Old age" 2 "Disability" 3 "Survivor"
	label values pension_type pension_type
	label define survivor_class 0 "Own right" 1 "Spouse" 2 "Child" 3 "Parent or other dependant"
	label values survivor_class survivor_class
	label define pension_subtype 1 "Full" 2 "Partial" 3 "Mothers with many children" 4 "Early or reduced" 5 "Other"
	label values pension_subtype pension_subtype
	label define gender 1 "Male" 2 "Female"
	label values gender gender

	label variable id                      "Pension number (order of type and source identifier)"
	label variable source_id               "Identifier in the SII file (PFILE_CODE)"
	label variable gender                  "Gender (1 = male, 2 = female)"
	label variable yob                     "Year of birth (repaired)"
	label variable age                     "Age in the base year (base year - birth year)"
	label variable year                    "Base year"
	label variable startyear               "Year the pension started (repaired)"
	label variable age_at_retirement       "Age when the pension started"
	label variable pension_class           "Class of pension (1 = DB)"
	label variable pension_type            "Type of pension (old-age, disability, survivor)"
	label variable pension_id              "Pension type and class identifier"
	label variable pension_subtype         "Kind of pension in the SII file"
	label variable subtype_text            "Kind of pension, text of the SII file"
	label variable survivor_class          "Relation of a survivor to the deceased"
	label variable relation_text           "Relation of a survivor, text of the SII file"
	label variable survivor_share          "Survivor pension as a share of the deceased's pension (SII file)"
	label variable urban                   "1 = urban, 0 = rural"
	label variable pension_benefit         "Monthly pension of the compulsory scheme (ALL) - repaired"
	label variable pension_benefit_raw     "Monthly pension of the compulsory scheme (ALL) - as in the file"
	label variable start_benefit           "Monthly pension when it started (ALL, as in the file)"
	label variable compensations           "Monthly compensations paid by the state budget (ALL)"
	label variable supplementary           "Monthly supplementary pensions by law (ALL)"
	label variable suppl_8097              "Monthly supplementary pension, Law 8097 (ALL; old-age file)"
	label variable suppl_10142             "Monthly supplementary pension, Law 10142 (ALL; old-age file)"
	label variable suppl_10139             "Monthly supplementary pension, Law 10139 (ALL; old-age file)"
	label variable los                     "Length of service (months); of the deceased for a survivor"
	label variable has_history             "1 = months contributed per year 1995-2022 are recorded"
	label variable weight                  "Sampling weight"
	label variable flag_benefit_imputed    "Benefit missing, zero or above the limit: median of type, gender and age group"
	label variable flag_extra_capped       "Compensations or supplementary pension above the limit: set to zero"
	label variable flag_yob_imputed        "Birth year missing or outside the range: imputed"
	label variable flag_start_imputed      "Year of award missing or outside the range: imputed"
	label variable flag_service_invalid    "Service above `max_service' years: set to missing"
	label variable flag_age_too_low        "Old-age pensioner younger than 40"
	label variable flag_age_too_high       "Older than `max_age'"
	label variable flag_old_age_early      "Old-age pension started before age 40"
	label variable flag_start_before_birth "Pension started before the birth year"


// =============================================================================
//	SECTION 5: CHECKS AND SAVE
// =============================================================================

	post `chk' ("Final file: pensions") (_N) ("SII aggregate 2022: 686,923")
	forvalues t = 1/3 {
		quietly count if pension_type == `t'
		post `chk' ("Pensions of type `t' (`: label pension_type `t'')") (r(N)) ("")
		quietly count if pension_type == `t' & gender == 2
		post `chk' ("... women") (r(N)) ("")
		quietly summarize pension_benefit if pension_type == `t'
		post `chk' ("... mean monthly pension of the scheme (ALL)") (r(mean)) ("SII 2022: old age 16,970; invalidity 16,507; survivors 8,616")
		post `chk' ("... yearly spending on the scheme pension (ALL million)") (r(sum) * 12 / 1e6) ("SII 2022: 109,705; 12,394; 4,361")
		quietly summarize compensations if pension_type == `t'
		post `chk' ("... yearly compensations (ALL million)") (r(sum) * 12 / 1e6) ("")
		quietly summarize supplementary if pension_type == `t'
		post `chk' ("... yearly supplementary pensions (ALL million)") (r(sum) * 12 / 1e6) ("")
		quietly count if pension_type == `t' & startyear == `baseyear'
		post `chk' ("... started in `baseyear'") (r(N)) ("SII 2022 new: 35,288; 2,541; 1,745")
	}
	foreach f in flag_benefit_imputed flag_extra_capped flag_yob_imputed flag_start_imputed flag_service_invalid ///
		flag_age_too_low flag_age_too_high flag_old_age_early flag_start_before_birth {
		quietly count if `f' == 1
		post `chk' ("Rows with `f'") (r(N)) ("")
	}
	quietly count if missing(gender)
	post `chk' ("Gender missing") (r(N)) ("expected 0")
	quietly count if missing(urban)
	post `chk' ("Urban or rural missing") (r(N)) ("")
	quietly count if has_history == 1
	post `chk' ("Old-age pensions with a contribution history") (r(N)) ("")

	display _newline "Type by kind of pension"
	tabulate pension_subtype pension_type, missing
	display _newline "Survivors: relation by share paid"
	tabulate survivor_class survivor_share if pension_type == 3, missing
	display _newline "Benefit by type"
	tabstat pension_benefit compensations supplementary, by(pension_type) statistics(n mean p50 max) columns(statistics)

	// The old-age pensions with their contribution history, for step C2
	preserve
		keep if pension_type == 1 & has_history == 1
		keep id source_id gender yob startyear age_at_retirement urban pension_subtype los los_years_history ///
			last_contribution_year months_pre1994 months_1995-months_2022 pension_benefit start_benefit
		compress
		save "`indir'/ALB_2022_OldAge_history_raw.dta", replace
	restore

	local modelvars id source_id gender pension_type pension_class pension_id pension_subtype subtype_text ///
		survivor_class relation_text survivor_share urban pension_benefit pension_benefit_raw start_benefit ///
		compensations supplementary suppl_8097 suppl_10142 suppl_10139 yob startyear age age_at_retirement year los ///
		has_history weight flag_relation_imputed flag_benefit_imputed flag_extra_capped flag_yob_imputed flag_start_imputed ///
		flag_service_invalid flag_age_too_low flag_age_too_high flag_old_age_early flag_start_before_birth
	keep `modelvars'
	order `modelvars'
	compress
	save "`indir'/`outdata'.dta", replace

	postclose `chk'
	use `chkfile', clear
	format value %15.1f
	export delimited using "`outdir'/`outdata'_checks.csv", replace
	list, clean noobs

	log close
