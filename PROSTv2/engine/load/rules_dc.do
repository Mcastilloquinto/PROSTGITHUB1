*===================================================================================================
* PROSTv2 engine module: load/rules_dc.do
* Purpose : Funded DC rules: compiled tables -> year-indexed parameters.
* Inputs  : build/params/<scenario>/dc_*.csv
* Outputs : dc_<param>_<year>, dc_<group>_<param>_<band>_<year>, dc_*_max_year
* Origin  : legacy engine lines 935-1272, copied verbatim on 16 Nov 2026 (table reads changed to the compiled rule tables).
*===================================================================================================
* Program : prost_rules_dc. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_rules_dc
program define prost_rules_dc
//	STEP 1.11
//	Load DC contribution parameters into memory
//
//	The compiled DC tables (build/params/<scenario>/dc_*.csv) are read once before the main loop.
//	All rates are pre-stored as year- and bracket-indexed locals to avoid
//	repeated file reads inside the projection loop.


	********************
	// 	Import any Wage Units
	cd "${indir}"
	import delimited using "${paramdir}/dc_wage_units.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	prost_tempfile dc_wageunits_db
	save ${dc_wageunits_db}, replace
	
	
	********************
	//	Core policy parameters
	cd "${indir}"
	import delimited using "${paramdir}/dc_policy.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	
	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global dc_policy_max_year = r(max)
	
	// Save the policy parameters for each year as locals
	quietly levelsof year, local(dc_policy_yrs)
	global dc_policy_yrs `"`dc_policy_yrs'"'
	foreach dc_yr of global dc_policy_yrs {
		// Save each monthly income threshold as a local
		foreach v in retage_male retage_female 				///
					 retage_early_male retage_early_female 	///
					 min_service_req  {
			quietly summarize `v' if year == `dc_yr', meanonly
			global dc_`v'_`dc_yr' = r(mean)
			di "Variable `v' for year `dc_yr': ${`v'_`dc_yr'}"
		} // end foreach v
	} // end foreach dc_yr
	

	********************
	//	Minimum pension parameters
	cd "${indir}"
	import delimited using "${paramdir}/dc_min_pension.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	// Every amount to local currency a month, with the unit given for it (prost_to_currency is defined in load/rules_db.do)
	prost_to_currency ${dc_wageunits_db} minpen_base minpen_refwage minpen_age_lvl minpen_yos_lvl minpen_wage_lvl
	
	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global dc_minpen_max_year = r(max)

	// Save each monthly income threshold as a local
	quietly levelsof year, local(dc_minpen_yrs)
	global dc_minpen_yrs `"`dc_minpen_yrs'"'
	foreach dc_yr of global dc_minpen_yrs {
		foreach v in minpen_base minpen_refwage minpen_adj1 minpen_adj2 					///
				 minpen_age minpen_age_max minpen_age_step minpen_age_lvl minpen_age_pct 	///
				 minpen_yos minpen_yos_max minpen_yos_step minpen_yos_lvl minpen_yos_pct 	///
				 minpen_wage_step minpen_wage_lvl minpen_wage_pct  {
			quietly summarize `v' if year == `dc_yr', meanonly
			global dc_`v'_`dc_yr' = r(mean)
			di "Variable `v' for year `dc_yr': ${`v'_`dc_yr'}"
		} // end foreach v
	} // end foreach dc_yr
	

	********************
	//	Maximum pension parameters
	cd "${indir}"
	import delimited using "${paramdir}/dc_max_pension.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	prost_to_currency ${dc_wageunits_db} pension_max
	
	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global dc_maxpen_max_year = r(max)
	
	// Save each monthly income threshold as a local
	quietly levelsof year, local(dc_minpen_yrs)
	global dc_minpen_yrs `"`dc_minpen_yrs'"'
	foreach dc_yr of global dc_minpen_yrs {
		foreach v in  pension_max maxpen_age_threshold maxpen_age_scale ///
					  maxpen_yos_threshold maxpen_yos_scale {
			quietly summarize `v' if year == `dc_yr', meanonly
			global dc_`v'_`dc_yr' = r(mean)
			di "Variable `v' for year `dc_yr': ${`v'_`dc_yr'}"
		} // end foreach v
	} // end foreach dc_yr



	********************
	// 	Flat proportional contribution rates and reference values 
	cd "${indir}"
	import delimited using "${paramdir}/dc_contributions.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")

	
	// Merge in the wage units
	merge m:1 year wage_unit_symbol using ${dc_wageunits_db}, keep(1 3) nogenerate
	
	//	Convert wage units to monthly values
	replace wage_unit_value = wage_unit_value * ${days_per_month} if wage_unit_freq == "daily"
	replace wage_unit_value = wage_unit_value / 12   if wage_unit_freq == "annual"
	
	// Compute the minimum and maximum covered wage thresholds in monthly local currency units
	generate min_covered = wage_unit_value * covered_wage_floor
	generate max_covered = wage_unit_value * covered_wage_ceiling

	// Save as a tempfile
	prost_tempfile dc_contributions_db
	save ${dc_contributions_db}, replace
	
	// Save the policy parameters for each year as locals
	quietly summarize year, meanonly
	global dc_contributions_max_year = r(max)
	quietly levelsof year, local(dc_yrs)
	foreach dc_yr of local dc_yrs {
		foreach v in employee_rate employer_rate selfemployed_rate ///
		             government_rate min_covered max_covered {
			quietly summarize `v' if year == `dc_yr', meanonly
			global dc_`v'_`dc_yr' = r(mean)
			di "Variable `v' for year `dc_yr': ${dc_`v'_`dc_yr'}"
		} // end foreach v 
	} // end foreach dc_yr


	********************
	// 	Employer pension contribution rates by income bracket and year 
	//	Brackets are pre-stored with their wage thresholds
	cd "${indir}"
	import delimited using "${paramdir}/dc_employer.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	
	// Merge in the wage units
	merge m:1 year wage_unit_symbol using ${dc_wageunits_db}, keep(1 3) nogenerate
	
	//	Convert wage units to monthly values
	replace wage_unit_value = wage_unit_value * ${days_per_month} if wage_unit_freq == "daily"
	replace wage_unit_value = wage_unit_value / 12   if wage_unit_freq == "annual"
	
	// Compute bracket thresholds in monthly local currency units
	generate thresh = wage_unit_value * wage_upper
	
	// Minor cleanup
	rename employer_rate rate
	
	// Save as a tempfile
	prost_tempfile dc_employer_db
	save ${dc_employer_db}, replace

	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global dc_employer_max_year = r(max)
	
	// Save the policy parameters for each year as locals
	quietly levelsof year, local(dc_employer_yrs)
	global dc_employer_yrs `"`dc_employer_yrs'"'
	foreach dc_yr of global dc_employer_yrs {
		// Get the number of brackets
		quietly summarize bracket if year == `dc_yr', meanonly
		global dc_employer_nbrackets_`dc_yr' = r(max)
		// Save each monthly income threshold as a local
		forvalues b = 1/${dc_employer_nbrackets_`dc_yr'} {
			foreach v in thresh rate {
				quietly summarize `v' if year == `dc_yr' & bracket == `b', meanonly
				global dc_employer_`v'_`b'_`dc_yr' = r(mean)
				di "Variable `v' for year `dc_yr' and bracket `b': ${dc_employer_`v'_`b'_`dc_yr'}"
			} // end foreach v
		} // end forvalues b
	} // end foreach dc_yr 

	
	********************
	// Government social security subsidies (if any) 
	cd "${indir}"
	import delimited using "${paramdir}/dc_government_subsidy.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	
	// Merge in the wage units
	merge m:1 year wage_unit_symbol using ${dc_wageunits_db}, keep(1 3) nogenerate
	
	//	Convert wage units to monthly values
	replace wage_unit_value = wage_unit_value * ${days_per_month} if wage_unit_freq == "daily"
	replace wage_unit_value = wage_unit_value / 12   if wage_unit_freq == "annual"
	
	// Convert subsidies to monthly values
	replace subsidy_lcu = subsidy_lcu * ${days_per_month} if frequency == "daily"
	replace subsidy_lcu = subsidy_lcu / 12   if frequency == "annual"	

	// Compute bracket thresholds in monthly local currency units
	generate thresh = wage_unit_value * wage_upper
	
	// Minor cleanup
	rename subsidy_lcu subsidy
	
	// Save as a tempfile	
	prost_tempfile dc_government_db
	save ${dc_government_db}, replace
	
	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global dc_gov_max_year = r(max)
	di "Max year: ${dc_gov_max_year}"
	
	// Save the policy parameters for each year as locals
	quietly levelsof year, local(dc_gov_yrs)
	global dc_gov_yrs `"`dc_gov_yrs'"'
	foreach dc_yr of global dc_gov_yrs {
		// Get the number of brackets
		quietly summarize bracket if year == `dc_yr', meanonly
		global dc_gov_nbrackets_`dc_yr' = r(max)
		// Save each monthly income threshold as a local
		forvalues b = 1/${dc_gov_nbrackets_`dc_yr'} {
			foreach v in thresh subsidy {
				quietly summarize `v' if year == `dc_yr' & bracket == `b', meanonly
				global dc_gov_`v'_`b'_`dc_yr' = r(mean)
				di "Variable `v' for year `dc_yr' and bracket `b': ${dc_gov_`v'_`b'_`dc_yr'}"
			} // end foreach v
		} // end forvalue b
	} // end foreach dc_yr



	********************
	//  Employee pension contribution rates by income bracket and year 
	//	Brackets are pre-stored with their wage thresholds
	cd "${indir}"
	import delimited using "${paramdir}/dc_employee.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	
	// Merge in the wage units
	merge m:1 year wage_unit_symbol using ${dc_wageunits_db}, keep(1 3) nogenerate
	
	//	Convert wage units to monthly values
	replace wage_unit_value = wage_unit_value * ${days_per_month} if wage_unit_freq == "daily"
	replace wage_unit_value = wage_unit_value / 12   if wage_unit_freq == "annual"
	
	// Compute bracket thresholds in monthly local currency units
	generate thresh = wage_unit_value * wage_upper
	
	// Minor cleanup
	rename employee_rate rate
	
	// Save as a tempfile
	prost_tempfile dc_employee_db
	save ${dc_employee_db}, replace

	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global dc_employee_max_year = r(max)
	
	// Save the policy parameters for each year as locals
	quietly levelsof year, local(dc_employee_yrs)
	global dc_employee_yrs `"`dc_employee_yrs'"'
	foreach dc_yr of global dc_employee_yrs {
		// Get the number of brackets
		quietly summarize bracket if year == `dc_yr', meanonly
		global dc_employee_nbrackets_`dc_yr' = r(max)
		// Save each monthly income threshold as a local
		forvalues b = 1/${dc_employee_nbrackets_`dc_yr'} {
			foreach v in thresh rate {
				quietly summarize `v' if year == `dc_yr' & bracket == `b', meanonly
				global dc_employee_`v'_`b'_`dc_yr' = r(mean)
				di "Variable `v' for year `dc_yr' and bracket `b': ${dc_employee_`v'_`b'_`dc_yr'}"
			} // end foreach v
		} // end forvalues b
	} // end foreach dc_yr 
	
	
	********************
	// 	Self-employed pension contribution rates by income bracket and year 
	//	Brackets are pre-stored with their wage thresholds
	cd "${indir}"
	import delimited using "${paramdir}/dc_self_employed.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	
	// Merge in the wage units
	merge m:1 year wage_unit_symbol using ${dc_wageunits_db}, keep(1 3) nogenerate
	
	//	Convert wage units to monthly values
	replace wage_unit_value = wage_unit_value * ${days_per_month} if wage_unit_freq == "daily"
	replace wage_unit_value = wage_unit_value / 12   if wage_unit_freq == "annual"
	
	// Compute bracket thresholds in monthly local currency units
	generate thresh = wage_unit_value * wage_upper
	
	// Minor cleanup
	rename selfemp_rate rate
	
	// Save as a tempfile
	prost_tempfile dc_selfemp_db
	save ${dc_selfemp_db}, replace

	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global dc_selfemp_max_year = r(max)
	
	// Save the policy parameters for each year as locals
	quietly levelsof year, local(dc_selfemp_yrs)
	global dc_selfemp_yrs `"`dc_selfemp_yrs'"'
	foreach dc_yr of global dc_selfemp_yrs {
		// Get the number of brackets
		quietly summarize bracket if year == `dc_yr', meanonly
		global dc_selfemp_nbrackets_`dc_yr' = r(max)
		// Save each monthly income threshold as a local
		forvalues b = 1/${dc_selfemp_nbrackets_`dc_yr'} {
			foreach v in thresh rate {
				quietly summarize `v' if year == `dc_yr' & bracket == `b', meanonly
				global dc_selfemp_`v'_`b'_`dc_yr' = r(mean)
				di "Variable `v' for year `dc_yr' and bracket `b': ${dc_selfemp_`v'_`b'_`dc_yr'}"
			} // end foreach v
		} // end forvalues b
	} // end foreach dc_yr 
	
	
	********************
	// 	Fund fees and performance assumptions [varies by year]
	cd "${indir}"
	import delimited using "${paramdir}/dc_performance.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	
	//	Convert wage units to monthly values
	replace dc_fees_flat = dc_fees_flat * ${days_per_month} if fees_frequency == "daily"
	replace dc_fees_flat = dc_fees_flat / 12   if fees_frequency == "annual"

	
	// Save as a tempfile
	prost_tempfile dc_performance_db
	save ${dc_performance_db}, replace

	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global dc_performance_max_year = r(max)
	
	// Save the policy parameters for each year as locals
	quietly levelsof year, local(dc_performance_yrs)
	global dc_performance_yrs `"`dc_performance_yrs'"'
	foreach dc_yr of global dc_performance_yrs {
		// Save each monthly income threshold as a local
		foreach v in dc_return_gross dc_fees_mer dc_fees_flat ///
					 dc_annuity_rate dc_annuity_indexed {
			quietly summarize `v' if year == `dc_yr', meanonly
			global `v'_`dc_yr' = r(mean)
			di "Variable `v' for year `dc_yr': ${`v'_`dc_yr'}"
		} // end foreach v
	} // end foreach dc_yr 
end
