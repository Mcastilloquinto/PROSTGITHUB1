/*******************************************************************************
Title:		Mexico: the v2 synthetic base year (00010) from monthly to annual
Copy of:	Mozambique/Code/00 - Convert synthetic baseyear from monthly to annual.do (the generic file of Duncan, not
			touched), made by Marola on 6 Dec 2026. Changes, marked "CHANGE n (Marola, 6 Dec 2026)" with the original
			line kept as a comment:
	1. Folders of Marola; reads synthetic_affiliates_1pct_sample_v2.dta (00010) and writes
	   synthetic_affiliates_1pct_sample_v2_annualized.dta, the file of scenarios/MEX/baseline_v2_diag.yaml. The files of
	   the current baseline are not overwritten.
	2. Shows the employment rate of the base year (mean months contributed / 12), the start of the employment target
	   ramp of the scenario (labour_market.target_ramp). With the current file it is 0.315.
	3. (7 Dec 2026) Converts the v3 file (00010 with contr_ref_month = 12: contributors counted in December) and writes
	   synthetic_affiliates_1pct_sample_v3_annualized.dta, the file of
	   scenarios/MEX/pia_tests/MEX_v3_rates_cons_pia_diag.yaml. Shows the totals of the file: affiliates, persons with
	   a contribution in the year and average contributors of the year. Set the local vtag to v2 to convert the v2
	   file again.
	4. (8 Dec 2026) Keeps contr_ref = 1 if the person contributes in December (the reference month of the aggregates and
	   of 00010), for the engine option labour_market.first_year_start_state: reference_month (scenario v4): in 2025
	   a person starts the year employed if he contributed in December 2024. Shows the December contributors.
	5. (8 Dec 2026) Converts the v5 file (00010 change 6, class split by age from 00015). Set vtag to v3 for the v3
	   file.
Original header follows.
*******************************************************************************/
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
	// CHANGE 1 (Marola, 6 Dec 2026): folders of Marola and the v2 file
	//   ORIGINAL: local rootdir = "C:\Users\Duncan\OneDrive\World Bank\Mozambique"	// Home folder of the model
	//   ORIGINAL: local indir 		= "`rootdir'\Inputs"	// User inputs
	//   ORIGINAL: local synthetic_data  "synthetic_affiliates_1pct_sample"
	local rootdir "C:/Users/WB542352/PROST2_Project-main"	// Home folder of the model
	local indir   "`rootdir'/Mexico/Inputs"				// User inputs

	//	File paths
	// CHANGE 3 (Marola, 7 Dec 2026): the v3 file; "v2" converts the v2 file of 6 Dec
	//   ORIGINAL: local synthetic_data  "synthetic_affiliates_1pct_sample_v2"
	// CHANGE 5 (Marola, 8 Dec 2026): the v5 file (00010 with the class split of 00015, change 6), for the scenario
	// MEX_v5_diag. "v3" converts the v3 file (scenario MEX_v4_diag). ORIGINAL: local vtag "v3"
	local vtag            "v5"
	local synthetic_data  "synthetic_affiliates_1pct_sample_`vtag'"
	capture confirm file "`indir'/`synthetic_data'.dta"
	if _rc {
		display as error "Not found: `indir'/`synthetic_data'.dta. Run 00010 first."
		exit 601
	}




// =============================================================================
//	SECTION 1: AGGREGATE THE MONTHLY DATA INTO ANNUAL ROWS
// =============================================================================

	// Open the dataset
	cd "`indir'"
	use "`synthetic_data'.dta", clear
	
	// CHANGE 4 (Marola, 8 Dec 2026): contributes in the reference month (December). The variable is new; the other
	// variables of the file do not change. ORIGINAL: the collapse below without contr_ref
	local contr_ref_month = 12
	generate byte contr_ref = (dens > 0 & !missing(dens) & month == `contr_ref_month')

	// Collapse the dataset
	collapse (max) los loa iacc status spell_length contr_ref ///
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

	// CHANGE 2 (Marola, 6 Dec 2026): employment rate of the base year, as the engine computes the start of the target ramp
	// (engine/setup/baseyear_affiliates.do: mean of dens / 12 over all affiliates)
	quietly summarize dens, meanonly
	display as result _n "Saved: `indir'/`synthetic_data'_annualized.dta (" _N " records)"
	display as result "Employment rate of the base year (mean months contributed / 12): " %5.3f r(mean) / 12

	// CHANGE 3 (Marola, 7 Dec 2026): totals of the file, to compare with the IMSS figures (the file is already saved)
	generate double _w_active = weight * (dens > 0)
	generate double _w_months = weight * dens / 12
	quietly summarize weight
	local n_affiliates = r(sum)
	quietly summarize _w_active
	local n_active = r(sum)
	quietly summarize _w_months
	local n_average = r(sum)
	drop _w_active _w_months
	display as result "Affiliates: " %14.0fc `n_affiliates' " | with a contribution in the year: " %14.0fc `n_active' ///
		" | average contributors of the year (months / 12): " %14.0fc `n_average'
	// CHANGE 4 (Marola, 8 Dec 2026): contributors in December (contr_ref), the start of 2025 with the v4 scenario
	generate double _w_ref = weight * contr_ref
	quietly summarize _w_ref
	display as result "Contributors in December (contr_ref): " %14.0fc r(sum) " | share of the affiliates: " %5.3f r(sum) / `n_affiliates'
	drop _w_ref
	
