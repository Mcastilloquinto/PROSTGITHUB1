/*==============================================================================
	00018 - MEX - Entry rates from the current base-year file
	Marola, 8 Dec 2026

	PURPOSE
	Builds the rates of first affiliation by sex and age (new affiliates of the year / population) that the
	projection engine uses to create new affiliates every year (scenario key data.affiliation_rates).

	WHY
	The file in use, affiliation_MEX_10_SYNTHETIC_DATA_10pct.csv, was built from the first synthetic base-year file
	(10 percent sample). The base-year file changed since: contributors counted in December, about 54.6 million
	affiliates in place of 44.7 million, and the split by law. The rates must come from the file the run uses.

	WHERE THE CODE COMES FROM
	Copy of the generic step "Mozambique/Code/03 - Pre-processing - Generate affiliation rates.do", so that the
	pre-processing of Mexico is in Mexico/Code. The calculation is the same. The changes are marked
	[Marola, 8 Dec 2026], with the original lines. The file in Mozambique/Code is not edited.

	METHOD (as in the generic step)
	Assumption: nobody joins for the first time from the earliest retirement age of the country (parameter
	earliest_retirement_age; Mexico 60). Those entries are counted and left out.
	Each affiliate of the base-year file joined in year - floor(loa / 12), at age - floor(loa / 12) (loa is the
	length of affiliation in months). The affiliates who joined in the last 10 years are counted by sex and age at
	entry, and divided by the population of that sex and age in the same years. Affiliates who joined in those
	years and already left the file (retired, died) are not counted.

	INPUT
	Mexico/Inputs/synthetic_affiliates_1pct_sample_v5_annualized.dta (from 00010 and 00011)
	Mexico/Inputs/Defaults/population_obs/population_historical_MEX.dta (year, gender, age, pop in thousands)

	OUTPUT
	Mexico/Inputs/Defaults/affiliation/affiliation_MEX_10_v5.csv (gender, age, affiliation_rate)
	The earlier file is kept. The checks at the end compare the two.

	FOR ANOTHER COUNTRY
	Change country, the folders, the two file names and earliest_retirement_age below.
==============================================================================*/

//	INITIALIZATION
	clear all
	set more off

//	Country iso3 code
	local country  = "MEX"

//	SET PARAMETERS, AND THE NAME OF FOLDER AND FILES OF THE EXERCISE:
	// [Marola, 8 Dec 2026] CHANGE: folders of this repository. Original lines:
	//	local rootdir = "C:\Users\Duncan\OneDrive\World Bank\Mozambique"
	//	local indir		 = "`rootdir'\Inputs"
	//	local histpopdir = "`rootdir'\Inputs\Defaults\population_obs"
	//	local affdir 	 = "`rootdir'\Inputs\Defaults\affiliation"
	local rootdir    "C:/Users/WB542352/PROST2_Project-main"
	local indir      "`rootdir'/Mexico/Inputs"
	local histpopdir "`indir'/Defaults/population_obs"
	local affdir     "`indir'/Defaults/affiliation"

//	Simulation parameters
	local years_avg 	= 10  	// Number of years of back data that are averaged to generate
	local minimum_age 	= 15	// Minimum age to consider (some young ages don't have a lot of data)
	// [Marola, 8 Dec 2026] NEW: no first affiliation from the earliest retirement age of the country. Each country sets
	// its own age here, as in its rules (Mexico: 60, retirement for cesantia; a missing value, ., means no limit).
	// It is an assumption. Without the limit the current base-year file of Mexico gives entries up to age 73 (sum of the
	// rates at 60-74: men 0.036, women 0.020; the earlier file had 0.004 and 0.002 and stopped at 61). They are 1997-law
	// members aged 60 and over with less than 10 years of observed affiliation. No outside figure of first
	// affiliations at these ages was found.
	local earliest_retirement_age = 60
	local maximum_age 	= `earliest_retirement_age' - 1		// oldest age of first affiliation

//	Name of input data
	// [Marola, 8 Dec 2026] CHANGE: the base-year file of the current runs. Original line:
	//	local baseyear_data  = "synthetic_affiliates_10pct_sample.dta"
	local baseyear_data  = "synthetic_affiliates_1pct_sample_v5_annualized.dta"
	local histpop_data   = "population_historical_`country'.dta"

//	Name of output data
	// [Marola, 8 Dec 2026] CHANGE: new name, so that the earlier file is kept. Original line:
	//	local affiliation_outdata = "affiliation_`country'_`years_avg'_SYNTHETIC_DATA_10pct"
	local affiliation_outdata = "affiliation_`country'_`years_avg'_v5"
	local affiliation_before  = "affiliation_`country'_`years_avg'_SYNTHETIC_DATA_10pct"

	// [Marola, 8 Dec 2026] NEW: stop with a clear message if an input is missing
	capture confirm file "`indir'/`baseyear_data'"
	if _rc {
		display as error "Base-year file not found: `indir'/`baseyear_data'. Run 00010 and 00011 first."
		exit 601
	}
	capture confirm file "`histpopdir'/`histpop_data'"
	if _rc {
		display as error "Historical population not found: `histpopdir'/`histpop_data'."
		display as error "Copy population_historical_`country'.dta (year, gender, age, pop in thousands) into that folder."
		exit 601
	}

********************************************************************************
// 	Open the cross-sectional microdata about affiliates - LOW DATA
	use "`indir'/`baseyear_data'", clear

//	Get the latest year of the dataset
	summarize year
	local latest_year = r(max)

//	Generate affiliation year
//	Note: We assume that our year data is end-of-year data [and so use floor]
	generate year_affiliated = year - floor(loa / 12)

//	Compute age affilated
	generate age_affiliated = max(age - floor(loa / 12), 0)

//	Keep only one observation per person
//	Monthly data: the December row. Annual data (one row per person, no month variable): every row.
	capture confirm variable month
	if _rc == 0 keep if month == 12

	// [Marola, 8 Dec 2026] NEW: one row per person is needed below
	isid id
	quietly summarize weight
	local affiliates_file = r(sum)

********************************************************************************

//	Affiliation rates
//	Keep only those people who newly join the system

//	Collapse the data
	collapse (sum) affiliates=weight, by(year_affiliated age_affiliated gender)
	rename year_affiliated year
	rename age_affiliated age

//  Keep only the most recent years
	keep if year > `latest_year'  - `years_avg'
	keep if age >= `minimum_age'
	// [Marola, 8 Dec 2026] NEW: entries above the oldest age are counted and left out
	quietly summarize affiliates if age > `maximum_age'
	local left_out = cond(r(N) > 0, r(sum), 0) / `years_avg'
	keep if age <= `maximum_age' | missing(`maximum_age')

//	Merge in historical population data (data is in '000s)
	// [Marola, 8 Dec 2026] CHANGE: the merge result is kept and checked. Original line:
	//	merge 1:1 year gender age using "`histpop_data'", keep(1 3) keepusing(pop) nogenerate
	merge 1:1 year gender age using "`histpopdir'/`histpop_data'", keep(1 3) keepusing(pop)
	quietly count if _merge == 1
	if r(N) > 0 {
		display as error "Cells of year x sex x age with new affiliates and no population: " r(N)
		tabulate year gender if _merge == 1
		exit 459
	}
	drop _merge

	// [Marola, 8 Dec 2026] NEW: new affiliates by year of entry, to read with the rates
	preserve
		collapse (sum) affiliates pop, by(year)
		generate share_of_pop = affiliates / (pop * 1000)
		format affiliates %12.0fc
		display as text _n "New affiliates by year of entry, ages `minimum_age'+ (still in the base-year file):"
		list year affiliates share_of_pop, noobs clean
	restore

//	Compute average affiliation rates
	collapse (sum) affiliates pop, by(age gender)
	generate affiliation_rate = affiliates / (pop * 1000)		// Rate of new affiliated joining the pension system

	// [Marola, 8 Dec 2026] NEW: totals for the checks; a rate above 1 is an error of the data
	quietly summarize affiliates
	local new_per_year = r(sum) / `years_avg'
	quietly count if affiliation_rate > 1 & !missing(affiliation_rate)
	if r(N) > 0 {
		display as error "Rates above 1: " r(N) " cells of sex x age"
		exit 459
	}
	drop affiliates pop

********************************************************************************
//	Save the dataset
//	Note: we save as a CSV so that users can adjust it
	export delimited "`affdir'/`affiliation_outdata'.csv", replace nolabel	// codes, not value labels (gender 1/2)

********************************************************************************
	// [Marola, 8 Dec 2026] NEW: checks
	display as result _n "Saved: `affdir'/`affiliation_outdata'.csv (" _N " rows)"
	display as text "Affiliates in the base-year file: " %12.0fc `affiliates_file'
	display as text "New affiliates a year, average of the last `years_avg' years: " %12.0fc `new_per_year'
	display as text "Left out, first affiliation above age `maximum_age', a year: " %12.0fc `left_out'

	// Sum of the rates over age: about the share of a cohort that ever joins (the run of 8 Dec 2026 had 1.78 million
	// new affiliates a year)
	preserve
		collapse (sum) sum_of_rates = affiliation_rate, by(gender)
		display as text _n "Sum of the rates over age, by sex (new file):"
		list, noobs clean
	restore

	// Earlier file against the new one, by sex and age group
	capture confirm file "`affdir'/`affiliation_before'.csv"
	if _rc == 0 {
		rename affiliation_rate rate_new
		tempfile new
		save `new'
		import delimited "`affdir'/`affiliation_before'.csv", clear
		rename affiliation_rate rate_before
		merge 1:1 gender age using `new', nogenerate
		replace rate_before = 0 if missing(rate_before)
		replace rate_new    = 0 if missing(rate_new)
		generate age_group = 5 * floor(age / 5)
		collapse (sum) rate_before rate_new, by(gender age_group)
		generate change_pct = 100 * (rate_new / rate_before - 1) if rate_before > 0
		format rate_before rate_new %7.4f
		format change_pct %6.1f
		display as text _n "Sum of the rates by sex and age group: earlier file and new file"
		list, noobs clean sepby(gender)
	}
	else display as text "Earlier file not found, no comparison: `affdir'/`affiliation_before'.csv"
