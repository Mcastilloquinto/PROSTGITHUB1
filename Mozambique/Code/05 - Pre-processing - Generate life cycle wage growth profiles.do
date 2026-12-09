/******************************************************************************* 
Title: 			Generate life-cycle wage growth profiles from longitudinal data
Description:	For building PROST v2 pension model (Revised)


Wage growth rates by sex, age, and wage decile

	
	
Note: This code uses gtools and ftools to speed up processing
Source: https://gtools.readthedocs.io/en/latest/
Source: https://github.com/sergiocorreia/ftools

Commands:
ssc install gtools
ssc install ftools

			
*******************************************************************************/	

//	INITIALIZATION
	clear all
	pause on
	set trace off

//	Country iso3 code
	local country  = "MEX"

//	SET PARAMETERS, AND THE NAME OF FOLDER AND FILES OF THE EXERCISE:
	local rootdir = "C:\Users\Duncan\OneDrive\World Bank\Mozambique"	// Home folder of the model
	local rawdir 		= "`rootdir'\Inputs"	// Folder with the country microdata
	local lifecycledir 	= "`rootdir'\Inputs\Defaults\lifecycle wages"

//	Simulation parameters
	local minimum_age = 15	// Minimum age to consider (some young ages don't have a lot of data)
	
//	Name of input data
	local long_data  = "2 Input from client - longitudinal microdata about affiliates.dta"
	
//	Name of output data
	local lifecycle_model = "lifecycle_wages_`country'_cage"
	
//	Parameters of the current pension system
//	We need these as we compute transition rates as a function of time to retirement
	local retcont_min = (750 / 52) * 12		// Minimum contribution threshold (in months)
	local early_retage = 60					// Earliest someone can retire
	
//  Topcode age at the edge of reliable data so the model is never asked to
//  extrapolate the cubic beyond where we actually observe wage growth
	local max_reliable_age = 60 // We choose the early retirement age so that the model is not affected by retirement decisions

//	DATA MODE
//	"panel"    = longitudinal microdata (wages of the same people over several years), as for Mexico (below).
//	"snapshot" = one cross-section of wages (e.g. Mozambique 2024). The age profile of log wages by sex in the snapshot is
//	             taken as the wage growth a worker gets from one year of age to the next, on top of aggregate wage growth.
//	             The output is the same estimates file (lifecycle_model), with the same dependent variable
//	             (wage_growth_relative, 100 = aggregate growth) and the variables the projection uses (gender, age_m),
//	             so the projection reads it unchanged. It has no wage-decile terms: every decile gets the age profile of its sex.
	local data_mode = "panel"
	local snapshot_data   = "MOZ_2024_Contributors_AnexoA.dta"	// One row per person: age, gender, wage
	local snapshot_wage   = "wage"						// Wage used for the profile ("wage_excl_adjust" = without the 2022 TSU adjustment)
	local snapshot_growth = 7.0							// Typical nominal aggregate wage growth (% a year) used to express the age effect
														// relative to aggregate growth: relative = 100 x (G + g(age)) / (G + mean g)
	local snapshot_min_age = 18							// Ages used to fit the profile
	local snapshot_max_age = 65



//	ENTRANT WAGES: starting wages of new affiliates in the projection
//	The projection draws a new affiliate's wage decile uniformly (1-10). The wage is then drawn from THAT decile of the
//	wage distribution of RECENT ENTRANTS in the base-year file (affiliated for at most entrant_max_loa months and working
//	in the base year), by sex and 5-year age group. The projection grows the table with the user's aggregate wage growth.
//	Why: before, new affiliates drew from the wages of ALL affiliates of their decile, sex and age group. The deciles rank
//	the whole stock (including people who no longer contribute), and recent entrants are spread very unevenly over them
//	(Mexico 2020: almost none in decile 1, 1-3% in deciles 9-10), so a uniform decile gave entrants the pay of the stock.
//	Output: entrant_out in lifecycledir, one row per sex x age group x decile: mean, sd, min and max wage (base-year MZN /
//	MXN), number of records, and the cell the values come from (source).
	local run_lifecycle     = 1				// 1 = also estimate the life-cycle wage growth profile below; 0 = only the entrant table
	local entrant_wages     = 1				// 1 = build the entrant wage table
	local entrant_base_dir  = "`rootdir'/Inputs"
	local entrant_base_data = cond("`country'" == "MOZ", "synthetic_affiliates_MOZ_100pct_sample_annualized.dta", "synthetic_affiliates_1pct_sample_annualized.dta")	// The base-year file the projection reads (baseyear_data)
	local entrant_max_loa   = 24			// Recent entrant: affiliated for at most this many months
	local entrant_min_grp   = 15			// Youngest age group (younger entrants are pooled into it)
	local entrant_max_grp   = 60			// Oldest age group (older entrants are pooled into it)
	local entrant_min_n     = 100			// Minimum records in a cell. Thinner cells use (1) both sexes of the age group, then
											// (2) the same sex pooled with younger age groups, (3) all entrants
	local entrant_seed      = 20240101		// Random order of equal wages (so that every decile has records)
	local entrant_out       = "entrant_wages_`country'.csv"

	if `entrant_wages' == 1 {
		set seed `entrant_seed'
		use "`entrant_base_dir'/`entrant_base_data'", clear
		capture confirm variable weight
		if _rc generate weight = 1
		generate int grp = min(max(floor(age / 5) * 5, `entrant_min_grp'), `entrant_max_grp')
		// Mean wage of all working affiliates by sex x age group (for the comparison printed below)
		preserve
			keep if dens > 0 & wage > 0 & !missing(wage)
			collapse (mean) wage_all = wage [aweight = weight], by(gender grp)
			tempfile all_mean
			save `all_mean'
		restore
		keep if loa <= `entrant_max_loa' & dens > 0 & wage > 0 & !missing(wage, gender, age)
		keep gender age grp wage weight
		generate double _u = runiform()
		tempfile ent
		save `ent'
		display as result "Recent entrants (affiliated <= `entrant_max_loa' months, working): " _N " records"

		tempfile ent_out
		local first = 1
		forvalues g = 1/2 {
			forvalues a = `entrant_min_grp'(5)`entrant_max_grp' {
				use `ent', clear
				local src "sex x age group"
				quietly count if gender == `g' & grp == `a'
				if r(N) >= `entrant_min_n' {
					keep if gender == `g' & grp == `a'
				}
				else {
					quietly count if grp == `a'
					if r(N) >= `entrant_min_n' {
						keep if grp == `a'
						local src "both sexes"
					}
					else {
						local lo = `a'
						local n = 0
						while `n' < `entrant_min_n' & `lo' > `entrant_min_grp' {
							local lo = `lo' - 5
							quietly count if gender == `g' & inrange(grp, `lo', `a')
							local n = r(N)
						}
						if `n' >= `entrant_min_n' {
							keep if gender == `g' & inrange(grp, `lo', `a')
							local src "same sex, ages `lo'-`=`a'+4'"
						}
						else {
							local src "all entrants"
						}
					}
				}
				// Deciles of the cell: weighted rank, equal wages in random order
				sort wage _u
				quietly summarize weight
				generate double _cw = sum(weight) / r(sum)
				generate byte wage_decile = min(max(ceil(10 * _cw - 1e-9), 1), 10)
				collapse (mean) wage_mean = wage (sd) wage_sd = wage (min) wage_min = wage (max) wage_max = wage ///
					(count) n_records = wage [aweight = weight], by(wage_decile)
				// Every decile gets a row (a decile left empty by large weights takes the next lower, else higher, one)
				tempfile cell
				save `cell'
				clear
				set obs 10
				generate byte wage_decile = _n
				merge 1:1 wage_decile using `cell', nogenerate
				foreach v in wage_mean wage_sd wage_min wage_max n_records {
					replace `v' = `v'[_n - 1] if missing(`v') & _n > 1
				}
				gsort -wage_decile
				foreach v in wage_mean wage_sd wage_min wage_max n_records {
					replace `v' = `v'[_n - 1] if missing(`v') & _n > 1
				}
				sort wage_decile
				replace wage_sd = 0 if missing(wage_sd)
				generate byte gender = `g'
				generate int age_grp = `a'
				generate str24 source = "`src'"
				if `first' == 0 append using `ent_out'
				save `ent_out', replace
				local first = 0
			}
		}
		use `ent_out', clear
		order gender age_grp wage_decile wage_mean wage_sd wage_min wage_max n_records source
		sort gender age_grp wage_decile
		cd "`lifecycledir'"
		export delimited using "`entrant_out'", replace
		display as result "Saved `entrant_out'"

		// Comparison: mean entrant wage (uniform over deciles) against the mean wage of all working affiliates
		preserve
			collapse (mean) wage_entrant = wage_mean (first) source, by(gender age_grp)
			rename age_grp grp
			merge 1:1 gender grp using `all_mean', keep(master match) nogenerate
			generate ratio = wage_entrant / wage_all
			format wage_entrant wage_all %12.0fc
			format ratio %5.2f
			list gender grp wage_entrant wage_all ratio source, noobs sepby(gender)
		restore
	}
	if `run_lifecycle' == 0 exit

	if "`data_mode'" == "snapshot" {
		cd "`rawdir'"
		use age gender `snapshot_wage' using "`snapshot_data'", clear
		rename `snapshot_wage' w
		keep if inrange(age, `snapshot_min_age', `snapshot_max_age') & w > 0 & !missing(w, gender)
		generate double ln_w = ln(w)

		//	Smooth age profile of log wages by sex (cubic in age, by sex)
		regress ln_w i.gender##c.age##c.age##c.age
		tempfile people
		save `people'

		//	Grid of ages and sexes, with the number of people at each age (weights of the fit below)
		contract age gender, freq(n)
		tempfile counts
		save `counts'
		clear
		local n_ages = `max_reliable_age' + 1 - `minimum_age' + 1
		set obs `=2 * `n_ages''
		generate byte gender = 1 + (_n > `n_ages')
		bysort gender: generate int age = `minimum_age' - 1 + _n
		merge 1:1 age gender using `counts', keep(master match) nogenerate
		replace n = 0 if missing(n)

		//	Age effect: growth of the fitted wage from this age to the next (profile clamped to the fitted range)
		generate int age_fit = min(max(age, `snapshot_min_age'), `snapshot_max_age' - 1)
		preserve
			replace age = age_fit
			predict double lnw0, xb
			replace age = age_fit + 1
			predict double lnw1, xb
			keep lnw0 lnw1
			generate long _row = _n
			tempfile fit
			save `fit'
		restore
		generate long _row = _n
		merge 1:1 _row using `fit', nogenerate
		generate double g = exp(lnw1 - lnw0) - 1				// Annual wage growth from one more year of age

		//	Relative to aggregate wage growth, normalised so the workforce average is 100
		quietly summarize g [aweight = n] if age <= `max_reliable_age'
		local g_mean = r(mean)
		local G = `snapshot_growth' / 100
		generate double wage_growth_relative = 100 * (`G' + g) / (`G' + `g_mean')
		generate double age_m = min(age, `max_reliable_age')

		display as result _n "Snapshot age profile: workforce-average age effect " %6.3f 100 * `g_mean' "% a year; G = `snapshot_growth'%"
		list gender age n g wage_growth_relative if mod(age, 5) == 0, noobs sepby(gender)

		//	Same form as the panel estimates, without wage deciles
		regress wage_growth_relative i.gender##c.age_m##c.age_m##c.age_m [aweight = max(n, 1)]

		cd "`lifecycledir'"
		estimates save "`lifecycle_model'", replace
		display as result "Saved `lifecycle_model' (snapshot age profile)"
		exit
	}

	
********************************************************************************
// 	Open the longitudinal microdata about affiliates
	cd "`rawdir'"
	use "`long_data'",clear
	
			
//	Get the latest year of the dataset
	summarize year
	local latest_year = r(max)

	
// 	Sort the annual data into 5-year bands (to reduce noise)
	generate age = year - yob
	*replace  age = floor(age / 5) * 5 + 2	// Lower bound on 5-year age bands
	
	
//	Set upt the data as a time series
	generate date = ym(year, month)
	xtset id date

	
********************************************************************************
//	Build wage growth profiles by age-gender-wage_decile
********************************************************************************

//	Build a wage growth index from your own data (mean wage each year)
	bysort year: egen mean_wage_yr = mean(wage)			// Average wage in each year
	generate wage_relative_mean = wage / mean_wage_yr   // Compute the wage relative to the mean 
	sort id date										// Sort the data
	carryforward wage_relative_mean, replace			// Carry the latest non-missing data forward
	
	
// 	Deciles (using faster gtools) [Compute using relative wages, so we don't need to index]
	gquantiles wage_decile_ref_last = wage_relative_mean if year == `latest_year' & month==12 , xtile nquantiles(10) by(year) 
	bysort id: egen wage_decile_ref = max(wage_decile_ref_last)
	drop wage_decile_ref_last
	
//	Compute a reference wage decile (for those people who are not working currently)
	generate wage_decile = wage_decile_ref
	
//	Fill in observed wage_decile with 0 when not working formally
	replace  wage_decile = 0 if dens == 0 // Unemployed or working informally

	
	
********************************************************************************
//  Compute some pension-rule-specific indicators (for determining which transition matrix to use)	

//  Months of contributions requred to be eligible for an old-age pension
	generate los_gap = max(`retcont_min' - los, 0)
	
//  Drop those older workers who have enough contributions to retire 
//  (so they are not biasing our estimates of wage growth for retirement-age workers) 
	drop if los_gap == 0 & age >= `early_retage'
	
********************************************************************************
	
//  Collapse the data	
	collapse (count) obs=wage (mean) wage_relative_mean wage mean_wage_yr, by(wage_decile yob gender year)

//  Define cohorts
	egen cohort = group(yob gender wage_decile)

//  Drop those who are not working
	drop if missing(wage)
	
//  Set up the time series 
	xtset cohort year

//  Get last year's wages
	generate wage_growth_cohort = 100 * (wage - l.wage) / l.wage
	generate wage_growth_global = 100 * (mean_wage_yr - l.mean_wage_yr) / l.mean_wage_yr
	
//  Compute relational wage growth (compared with annual wage growth)
	generate wage_growth_relative = 100 * wage_growth_cohort / wage_growth_global
	
//  Define age
	generate age = year - yob
	keep if age >= `minimum_age'
	
//  Make include flag (trim extreme values)
	summarize wage_growth_relative
	local wgr_mean = r(mean)
	local wgr_sd = r(sd)
	capture drop reg_include_flag
	generate reg_include_flag = (wage_growth_relative > (`wgr_mean' - 3 * `wgr_sd') & wage_growth_relative < `wgr_mean' + 3 * `wgr_sd')
	
//	Generate reliable age (so older ages are not estimates outside of their support)
	generate age_m = min(age, `max_reliable_age')

	
//  Compute the regression model 
	*regress wage_growth_relative i.wage_decile_age_sex i.gender i.age if reg_include_flag // No interactions	
	*regress wage_growth_relative i.wage_decile#i.gender#i.age if reg_include_flag // Full interactions
	*regress wage_growth_relative i.wage_decile##i.gender##c.age##c.age##c.age if reg_include_flag // Full interactions - continuous age
	regress wage_growth_relative i.wage_decile##i.gender##c.age_m##c.age_m##c.age_m if reg_include_flag // Full interactions - continuous age

	*regress wage_growth_relative i.wage_decile##i.gender##c.age_m##c.age_m if reg_include_flag // Full interactions - continuous age


	
// 	Save the estimates for use in the model
	cd "`lifecycledir'"
	estimates save "`lifecycle_model'", replace

********************************************************************************

	
