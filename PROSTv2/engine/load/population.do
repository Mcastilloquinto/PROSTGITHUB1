*===================================================================================================
* PROSTv2 engine module: load/population.do
* Purpose : Population projection, extended past its last year; totals by year.
* Inputs  : population_data, working_age_min/max, endyear
* Outputs : tempfiles population_database, population_db_gender, population_db_total; population_max_year
* Origin  : legacy engine lines 428-527, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_population. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_population
program define prost_population
//	STEP 1.0
//	Load the population projections into memory	
	// Open the population projections
	cd "${popdir}"
	import delimited "${population_data}", clear
	
	// Reshape to long
 	greshape long y, i(iso3 location variable age sex) j(year) // gtools version of reshape [faster]
	rename y pop
	replace pop = 1000 * pop
	
	// Generate a gender variables
	capture drop gender
	generate gender = .
	replace  gender = 1 if sex == "male"
	replace  gender = 2 if sex == "female"
	
	// Generate working age population
	generate working_age = 0
	replace  working_age = pop if age >= ${working_age_min} & age <= ${working_age_max}

	
	// Save the population data
	prost_tempfile population_database
	save ${population_database}, replace
	quietly summarize year, meanonly
	global population_max_year = r(max)	// Last year with population data (for capping)
	

	***************
	// Extend the population data beyond the source horizon
	// Note: Extrapolate using the most recently observed year-on-year growth
	//       rate, by age and gender, so the age structure is preserved
	if ${endyear} > ${population_max_year} {

		local population_prior_year = ${population_max_year} - 1

		preserve
			// Growth rate of the last observed year, by age/gender cell
			keep if inrange(year, `population_prior_year', ${population_max_year})
			keep iso3 location variable age sex gender year pop working_age
			reshape wide pop working_age, i(iso3 location variable age sex gender) j(year)

			rename pop${population_max_year}          pop_last
			rename pop`population_prior_year'        pop_prior
			rename working_age${population_max_year}   wa_last
			rename working_age`population_prior_year' wa_prior

			// Guard against missing/zero bases (e.g. very old/young ages)
			generate pop_growth = (pop_last / pop_prior) - 1 if pop_prior > 0
			generate wa_growth  = (wa_last  / wa_prior)  - 1 if wa_prior  > 0
			replace  pop_growth = 0 if missing(pop_growth)
			replace  wa_growth  = 0 if missing(wa_growth)

			keep iso3 location variable age sex gender pop_last wa_last pop_growth wa_growth
			prost_tempfile pop_growth_rates
			save ${pop_growth_rates}, replace
		restore

		preserve
			// Compound that growth rate forward for every missing projection year
			use ${pop_growth_rates}, clear
			expand (${endyear} - ${population_max_year})
			bysort iso3 location variable age sex gender: generate _step = _n
			generate year = ${population_max_year} + _step

			generate pop         = pop_last * (1 + pop_growth)^_step
			generate working_age = wa_last  * (1 + wa_growth)^_step

			keep iso3 location variable age sex gender year pop working_age
			prost_tempfile population_extended
			save ${population_extended}, replace
		restore

		append using ${population_extended}

		// Re-save with the extended years included, and update the cap
		// so downstream code (e.g. the new-affiliate loop) stops truncating
		save ${population_database}, replace
		global population_max_year = ${endyear}
	} //  end if `endyear' > `population_max_year'
	
	

	***************
	// Collapse the data to get population totals
	collapse (sum) pop working_age, by(iso3 location variable year gender sex)
	
	// Save the population data -  by gender
	prost_tempfile population_db_gender
	save ${population_db_gender}, replace
	
	// Collapse the data to get population totals
	collapse (sum) pop working_age, by(iso3 location variable year)
	
	// Save the population data -  by total
	prost_tempfile population_db_total
	save ${population_db_total}, replace
end
