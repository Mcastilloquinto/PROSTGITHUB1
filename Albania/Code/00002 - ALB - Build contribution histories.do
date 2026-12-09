/*******************************************************************************
WORLD BANK PROSTv2 PENSION ANALYSIS

Title:   Build the contribution histories of old-age pensioners (step C2 of the Albanian plan)

Country: Albania
Date:    November 2026

Why
  The contributor file is one month (June 2022) and has no length of service. The only information
  on careers is in the old-age pensioner file: for 216,574 pensions, almost all awarded 2016-2022,
  SII recorded the months contributed before 1994 and in each year from 1995 to 2022. This script
  turns it into a person-year file. Later steps use it to
    - impute the service of today's contributors (C3),
    - estimate the affiliates who do not contribute (C3),
    - estimate the transition probabilities in and out of contributing (C6).

What the file is, and is not
  Everyone in it reached a pension: at least 15 years of service, alive at the award. Their attachment
  is above that of an average contributor. They were born about 1950-1962, so ages below about 33
  are not observed (1995 is the first year). No wages.

What this script does
  1. One row per pensioner and year, from 1995 to the year before the award (first_year to startyear - 1).
     The year of the award is left out: it is a part year. A blank cell is zero months.
  2. Months above 12 are set to 12 and counted.
  3. For each row: age, months contributed, service at the start of the year (months before 1994 plus
     the months of the earlier years), status (1 = contributed in the year), and the number of years in
     a row with the same status up to that year (spell_years; it starts in 1995, so it is censored).
  4. A table by gender and age of the share contributing and the mean months, for the data note.

Inputs
  Inputs/ALB_2022_OldAge_history_raw.dta      written by "00001 - ALB - Clean pensioner Data.do"
Outputs
  Inputs/ALB_contribution_histories.dta       one row per pensioner and year
  Outputs/ALB_contribution_histories_by_age.csv
  Outputs/ALB_contribution_histories.log

Requires: official Stata 17 or later
*******************************************************************************/

	clear all
	set more off
	version 17


// =============================================================================
//	SECTION 0: USER PARAMETERS
// =============================================================================

	local rootdir "C:\Users\Duncan\OneDrive\World Bank\Albania"
	local indir   "`rootdir'\Inputs"
	local outdir  "`rootdir'\Outputs"
	local outdata "ALB_contribution_histories"

	// First and last year of the months recorded by year
	local first_year = 1995
	local last_year  = 2022

	// Ages kept in the person-year file
	local min_age = 15
	local max_age = 75

	capture log close
	log using "`outdir'/`outdata'.log", replace text


// =============================================================================
//	SECTION 1: PERSON-YEAR FILE
// =============================================================================

	use "`indir'/ALB_2022_OldAge_history_raw.dta", clear
	display "Pensions with a history: " _N

	// Service implied by the history against the service the pension was paid on
	egen double months_from_1995 = rowtotal(months_`first_year'-months_`last_year')
	generate double los_history = months_from_1995 + cond(missing(months_pre1994), 0, months_pre1994)
	generate double los_gap = los_history - los
	display _newline "Service from the history minus service of the pension (months)"
	summarize los_gap, detail
	quietly count if abs(los_gap) <= 12 & !missing(los_gap)
	display "Within 12 months: " r(N) " of " _N

	rename id pension_id_number
	reshape long months_, i(pension_id_number) j(year)
	rename months_ months
	replace months = 0 if missing(months)
	quietly count if months > 12
	display "Person-years with more than 12 months (set to 12): " r(N)
	replace months = 12 if months > 12

	// Years from 1995 to the year before the award
	keep if year < startyear
	generate int age = year - yob
	keep if inrange(age, `min_age', `max_age')

	// Service at the start of the year, status and spell
	sort pension_id_number year
	by pension_id_number: generate double los_start = cond(missing(months_pre1994), 0, months_pre1994) + sum(months) - months
	generate byte status = (months > 0)
	by pension_id_number: generate int spell_years = 1 if _n == 1
	by pension_id_number: replace spell_years = cond(status == status[_n-1], spell_years[_n-1] + 1, 1) if _n > 1
	generate byte spell_censored = (spell_years == year - `first_year' + 1)
	by pension_id_number: generate byte status_next = status[_n+1]
	generate int years_to_award = startyear - year

	label variable pension_id_number      "Pension number in ALB_2022_Pensioners.dta (id)"
	label variable year                   "Calendar year"
	label variable age                    "Age in the year (year - birth year)"
	label variable months                 "Months contributed in the year (0-12)"
	label variable status                 "1 = contributed in the year"
	label variable status_next            "Status in the following year (missing in the last year)"
	label variable los_start              "Service at the start of the year (months)"
	label variable spell_years            "Years in a row with the same status, up to this year"
	label variable spell_censored         "1 = the spell started in or before `first_year' (length not known)"
	label variable years_to_award         "Years until the pension started"
	label variable months_pre1994         "Months contributed before 1994"
	label variable los                    "Service on which the pension was paid (months)"
	label variable los_history            "Service implied by the history (months)"

	keep pension_id_number gender yob startyear age_at_retirement urban pension_subtype year age months status status_next ///
		los_start spell_years spell_censored years_to_award months_pre1994 los los_history pension_benefit start_benefit
	order pension_id_number year age gender
	compress
	save "`indir'/`outdata'.dta", replace
	display "Person-years: " _N


// =============================================================================
//	SECTION 2: TABLE BY GENDER AND AGE
// =============================================================================

	generate double share_contributing = status
	generate double months_if_contributing = months if status == 1
	generate double los_start_years = los_start / 12
	generate long n = 1
	collapse (mean) share_contributing months months_if_contributing los_start_years (sum) n, by(gender age)
	label variable share_contributing     "Share of future pensioners who contributed in the year"
	label variable months                 "Mean months contributed in the year, all"
	label variable months_if_contributing "Mean months contributed in the year, those who contributed"
	label variable los_start_years        "Mean service at the start of the year (years)"
	label variable n                      "Person-years"
	format share_contributing months months_if_contributing los_start_years %9.3f
	export delimited using "`outdir'/`outdata'_by_age.csv", replace
	list if mod(age, 5) == 0, clean noobs

	log close
