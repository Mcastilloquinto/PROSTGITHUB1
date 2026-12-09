*===================================================================================================
* PROSTv2 engine module: blocks/year_params_dc.do
* Purpose : DC parameters in force this year (carry-forward; running indexed thresholds).
* Inputs  : dc_*_<year>
* Outputs : dc_* of the year
* Origin  : legacy engine lines 2058-2133, copied verbatim on 16 Nov 2026.
* Program : prost_year_params_dc <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_year_params_dc
program define prost_year_params_dc
	args yr


		
		************************************************************************
		************************************************************************
		timer on 4
		//	Stage 00 - Update DC policy parameters (with carry-forward to last available year)
		// 	Get the year of the most recent policy levels
		// 	Get the year of the most recent policy levels
		local yr_dc_policy = min(`yr', ${dc_policy_max_year})

		//	Core policy parameters
		global dc_retage_male          = ${dc_retage_male_`yr_dc_policy'}
		global dc_retage_female        = ${dc_retage_female_`yr_dc_policy'}
		global dc_retage_early_male    = ${dc_retage_early_male_`yr_dc_policy'}
		global dc_retage_early_female  = ${dc_retage_early_female_`yr_dc_policy'}
		global dc_min_service_req      = ${dc_min_service_req_`yr_dc_policy'}
	
		//	Min/max pension: reloaded from the compiled table while it has a row for the year;
		//	else keep the running value grown by MPI indexation at end of Stage 8.
		if `yr' <= ${dc_minpen_max_year} | `yr' == ${startyear} {
			local yr_dc_minpen           = min(`yr', ${dc_minpen_max_year})
			local yr_dc_maxpen           = min(`yr', ${dc_maxpen_max_year})
			
			// Minimum pension
			global dc_minpen_base          = ${dc_minpen_base_`yr_dc_minpen'}
			global dc_minpen_refwage       = ${dc_minpen_refwage_`yr_dc_minpen'}
			global dc_minpen_adj1          = ${dc_minpen_adj1_`yr_dc_minpen'}
			global dc_minpen_adj2          = ${dc_minpen_adj2_`yr_dc_minpen'}
			global dc_minpen_age           = ${dc_minpen_age_`yr_dc_minpen'}
			global dc_minpen_age_max       = ${dc_minpen_age_max_`yr_dc_minpen'}
			global dc_minpen_age_step      = ${dc_minpen_age_step_`yr_dc_minpen'}
			global dc_minpen_age_lvl       = ${dc_minpen_age_lvl_`yr_dc_minpen'}
			global dc_minpen_age_pct       = ${dc_minpen_age_pct_`yr_dc_minpen'}
			global dc_minpen_yos           = ${dc_minpen_yos_`yr_dc_minpen'}
			global dc_minpen_yos_max       = ${dc_minpen_yos_max_`yr_dc_minpen'}
			global dc_minpen_yos_step      = ${dc_minpen_yos_step_`yr_dc_minpen'}
			global dc_minpen_yos_lvl       = ${dc_minpen_yos_lvl_`yr_dc_minpen'}
			global dc_minpen_yos_pct       = ${dc_minpen_yos_pct_`yr_dc_minpen'}
			global dc_minpen_wage_step     = ${dc_minpen_wage_step_`yr_dc_minpen'}
			global dc_minpen_wage_lvl      = ${dc_minpen_wage_lvl_`yr_dc_minpen'}
			global dc_minpen_wage_pct      = ${dc_minpen_wage_pct_`yr_dc_minpen'}
			
			// Maximum pension
			// Limitation: the maximum pension is less flexible than the minimum pension
			global dc_pension_max          = ${dc_pension_max_`yr_dc_maxpen'}
			global dc_maxpen_age_threshold = ${dc_maxpen_age_threshold_`yr_dc_maxpen'}
			global dc_maxpen_age_scale     = ${dc_maxpen_age_scale_`yr_dc_maxpen'}
			global dc_maxpen_yos_threshold = ${dc_maxpen_yos_threshold_`yr_dc_maxpen'}
			global dc_maxpen_yos_scale     = ${dc_maxpen_yos_scale_`yr_dc_maxpen'}
			global dc_minpen_wage          = ${dc_minpen_adj1} * ${dc_minpen_refwage}
			global dc_minpen_wage_max      = ${dc_minpen_adj2} * ${dc_minpen_refwage}
		} // end if yr <= dc_minpen_max_year
		// else: dc_minpen_base / dc_minpen_refwage / dc_pension_max carry their
		//       cumulatively-indexed values from the prior year's update.


		// Flat proportional contribution rates and reference values 
		// Resolve year's flat parameters (carry forward if beyond data)
		local yr_dc      			= min(`yr', ${dc_contributions_max_year})
		global dc_ssc_ee  			= ${dc_employee_rate_`yr_dc'}
		global dc_ssc_er  			= ${dc_employer_rate_`yr_dc'}
		global dc_ssc_se  			= ${dc_selfemployed_rate_`yr_dc'}
		global dc_ssc_gov 			= ${dc_government_rate_`yr_dc'}
		
		//	Covered wages: reloaded from the compiled table while it has a row for the year;
		//	else keep the running value grown by MPI indexation at end of Stage 8.
		if `yr' <= ${dc_contributions_max_year} | `yr' == ${startyear} {
			global dc_covered_wage_max 	= ${dc_max_covered_`yr_dc'}
			global dc_covered_wage_min 	= ${dc_min_covered_`yr_dc'}	
		} // end if yr <= dc_contributions_max_year
end
