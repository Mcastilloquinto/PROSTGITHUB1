*===================================================================================================
* PROSTv2 engine module: load/new_affiliate_pool.do
* Purpose : Pool of potential new affiliates for every year (random).
* Inputs  : affiliation_data, population, samplesize
* Outputs : tempfiles affiliates<year>
* Origin  : legacy engine lines 528-596, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_new_affiliate_pool. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_new_affiliate_pool
program define prost_new_affiliate_pool
//	STEP 1.1
//	Build the new affiliate database
// 	Note: Affiliates are generated RANDOMLY (stochastic process)

	// Import and save the affilation data
	cd "${affdir}"
	import delimited "${affiliation_data}", clear
	// Option H (Marola, 12 Nov 2026; folded in 23 Nov 2026): the file may give the rates by year (column year), for
	// countries where entry into the scheme is an assumption by year (e.g. the cohorts of a PROST 15 run). A year after
	// the last one of the file keeps the last one; a year before the first one has no new affiliates.
	// Without the column: one rate per age and sex for every year (as before).
	local aff_by_year = 0
	capture confirm variable year
	if !_rc {
		local aff_by_year = 1
		rename year aff_year
		quietly summarize aff_year
		local aff_last = r(max)
		noisily display as text "Affiliation rates by year: " r(min) "-" r(max) " (option H)"
	}
	prost_tempfile affiliation_rate
	save ${affiliation_rate}, replace

	// Open the population projections
	use ${population_database}, clear

	// Merge in the affiliation rates
	if `aff_by_year' {
		generate int aff_year = min(year, `aff_last')
		join affiliation_rate, from(${affiliation_rate}) by(age gender aff_year) keep(1 3) nogenerate
		drop aff_year
	}
	else join affiliation_rate, from(${affiliation_rate}) by(age gender) keep(1 3) nogenerate	// ftools version of merge [faster]
	replace affiliation_rate = 0 if missing(affiliation_rate) // Rates for the young and old are likely not provided
	
	// Compute the affiliation rate (note: population is reported in units)
	generate new_affiliates = round(affiliation_rate * pop, 1)
	keep if new_affiliates > 0
	
	// Save the joined affiliate database
	prost_tempfile affiliates_compact
	save ${affiliates_compact}, replace	
	
	
	// Generate a new database of affiliates for each year (to be appended later on)
	// Note: When projection year exceeds population data, reuse the last available year's rates
	forvalues yr = ${baseyear}/${endyear} {
		// load only the small slice of affiliates that we need
		local yr_cap = min(`yr', ${population_max_year})
		use ${affiliates_compact}, clear   
		keep if year == `yr_cap'
		
		// Restore the actual projection year label
		replace year = `yr'		
		
			// Only take a sample of the affiliates
			// The sample is drawn BEFORE expanding (expanding to the whole population of new affiliates, about two million rows a year,
			// and sampling afterwards was the main cost of the initialization): the number of sampled affiliates of each age x gender
			// cell is new_affiliates x samplesize / 100, rounded systematically with a random start (unbiased, and the total is exact).
			generate double expected_n = new_affiliates * ${samplesize} / 100
			generate double cum_n      = sum(expected_n)
			local u_start = runiform()
			generate long sampled_n    = floor(cum_n + `u_start') - floor(cum_n - expected_n + `u_start')
			drop if sampled_n < 1		// (expand keeps one copy of an observation whose count is below 1)
			expand sampled_n
			drop expected_n cum_n sampled_n

			// Generate a sampling weight
			generate weight = 100 / ${samplesize}
		
		// Determine the person's starting deciles
		// Assign wage decile randomly
		generate wage_decile = runiformint(1, 10)
		// Assign wage decile (within age and sex) to align with wage_decile
		generate wage_decile_age_sex = wage_decile
			
		// Cleanup
		keep age sex gender year wage_decile wage_decile_age_sex weight

		// Save the dataset
		prost_tempfile affiliates`yr'
		save ${affiliates`yr'}, replace
		display "Generated ${affiliates`yr'}"
		} // end forvalues yr
end
