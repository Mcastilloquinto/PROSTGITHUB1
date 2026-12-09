/*******************************************************************************
Title:			Convert Synthetic Baseyear Dataset from Monthly to Annual
Description:	Takes already generate synthetic monthly datasets and converts 
				them to annual 

Inputs:
  Synthetic datasets

Output:
  Output/synthetic_baseyear_annual.dta  - Annual versions of Synthetic dataset

Requires: gtools  (ssc install gtools)
*******************************************************************************/

//	INITIALIZATION
	clear all
	pause on
	set trace off


// =============================================================================
//	SECTION 0: USER PARAMETERS  
// =============================================================================
	
	// File locations
	local rootdir = "C:\Users\Duncan\OneDrive\World Bank\Mozambique"	// Home folder of the model
	local indir 		= "`rootdir'\Inputs"	// User inputs

	//	File paths
	local synthetic_data  "synthetic_affiliates_1pct_sample"




// =============================================================================
//	SECTION 1: AGGREGATE THE MONTHLY DATA INTO ANNUAL ROWS
// =============================================================================

	// Open the dataset
	cd "`indir'"
	use "`synthetic_data'.dta", clear
	
	// Collapse the dataset
	collapse (max) los loa iacc status spell_length  ///
			 (sum) dens ///
			 (mean) weight wage reference_wage, ///
			 by(year gender id age yob pension_class wage_decile_ref)
	
	// Replace wage deciles
	generate wage_decile = wage_decile_ref if dens > 0 
	
	//  We need to rebuild the wage deciles by age and sex after aggregating (it varies throught the year)
	//	Build a wage growth index from your own data (mean wage each year)
	bysort year: egen mean_wage_yr = mean(wage)							// Average wage in each year
	generate wage_relative_mean = wage / mean_wage_yr     				// Compute the wage relative to the mean
	// People who did not contribute this year have no wage: place them with their reference wage (their last wage).
	// Before: carryforward without by(id) copied the value of the previous PERSON in the file (one row per person),
	// and the non-contributors, who come first, got none (no wage_decile_age_sex for 61% of the file).
	replace wage_relative_mean = reference_wage / mean_wage_yr if missing(wage_relative_mean)
	
	//  Compute the wage deciles within age and gender
	display "Computing wage deciles within age and gender..."
	gquantiles wage_decile_age_sex = wage_relative_mean , xtile nquantiles(10) by(year age gender) // Deciles (using faster gtools)
	drop wage_relative_mean mean_wage_yr

	
	// Save the dataset
	save "`synthetic_data'_annualized.dta", replace
	
