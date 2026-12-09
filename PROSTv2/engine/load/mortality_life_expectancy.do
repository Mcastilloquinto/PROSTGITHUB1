*===================================================================================================
* PROSTv2 engine module: load/mortality_life_expectancy.do
* Purpose : Mortality rates and life expectancy.
* Inputs  : mortality_data, life_expect_data
* Outputs : tempfiles mortality_database, life_expect_database; *_max_year
* Origin  : legacy engine lines 631-686, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_mortality_life_expectancy. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_mortality_life_expectancy
program define prost_mortality_life_expectancy
//	STEP 1.4
	//	Load the mortality rates database into memory
	cd "${mortdir}"
	import delimited "${mortality_data}", clear
	
	// Reshape to long
	greshape long y, i(iso3 location variable age sex) j(year_merge) // gtools version of reshape [faster]
	rename y mortality
	
	// Generate a gender variables
	capture drop gender
	generate gender = .
	replace  gender = 1 if inlist(sex, "male", "Male")
	replace  gender = 2 if inlist(sex, "female", "Female")
	drop sex
	
	//	Save the mortalty data
	prost_tempfile mortality_database
	save ${mortality_database}, replace
	quietly summarize year, meanonly
	global mortality_max_year = r(max)		// Last year with mortality data (for capping)
	global mortality_min_year = r(min)		// First year (option L: the table of the year before)
	
	
	
	
********************************************************************************
//	STEP 1.5
	//	Load the life expectancy rates database into memory
	cd "${lifedir}"
	import delimited "${life_expect_data}", clear
	
	// Reshape to long
	greshape long y, i(iso3 country variable age sex) j(year_merge) // gtools version of reshape [faster]
	rename y life_expectancy
	
	// Generate a gender variables
	capture drop gender
	generate gender = .
	replace  gender = 1 if inlist(sex, "male", "Male")
	replace  gender = 2 if inlist(sex, "female", "Female")
	drop sex
	

	
	//	Save the mortalty data
	prost_tempfile life_expect_database
	save ${life_expect_database}, replace
	quietly summarize year, meanonly
	global lifeexpect_max_year = r(max)		// Last year with life expectancy data (for capping)
end
