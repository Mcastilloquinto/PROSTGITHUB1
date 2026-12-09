*===================================================================================================
* PROSTv2 engine module: blocks/year_params_db.do
* Purpose : DB parameters in force this year; wage-band accrual parameters assigned to each person.
* Inputs  : db_*_<year>
* Outputs : db_* of the year; db_accrual_rate db_standard_rate db_min_service_req db_accrual_max db_early_penalty db_late_bonus
* Origin  : legacy engine lines 2134-2257, copied verbatim on 16 Nov 2026.
* Program : prost_year_params_db <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_year_params_db
program define prost_year_params_db
	args yr
		************************************************************************
		************************************************************************
		timer off 4
		timer on 5
		//	Stage 0 - Update DB policy parameters (with carry-forward to last available year)
		// 	Get the year of the most recent policy levels
		local yr_db_policy = min(`yr', ${db_policy_max_year})

		//	Core policy parameters
		global db_retage_male          = ${db_retage_male_`yr_db_policy'}
		global db_retage_female        = ${db_retage_female_`yr_db_policy'}
		global db_retage_early_male    = ${db_retage_early_male_`yr_db_policy'}
		global db_retage_early_female  = ${db_retage_early_female_`yr_db_policy'}
		global db_lumpsum_flag         = ${db_lumpsum_flag_`yr_db_policy'}
		global db_lumpsum_interest     = ${db_lumpsum_interest_rate_`yr_db_policy'}
		global db_discount_rate        = ${db_discount_rate_`yr_db_policy'}
		global db_contribution_rate_ee = ${db_contribution_rate_ee_`yr_db_policy'}
		global db_contribution_rate_er = ${db_contribution_rate_er_`yr_db_policy'}
		//	MOZ: further policy columns
		global db_pay_periods          = ${db_pay_periods_`yr_db_policy'}
		global db_early_service_years  = ${db_early_service_years_`yr_db_policy'}
		global db_contrib_stop_service = ${db_contrib_stop_service_`yr_db_policy'}
		global db_ref_wage_n_cur       = ${db_ref_wage_n_`yr_db_policy'}
		global db_accrual_reform_year  = ${db_accrual_reform_year_`yr_db_policy'}
		global db_accrual_rate_post    = ${db_accrual_rate_post_`yr_db_policy'}
		global too_old_to_retire       = ${db_too_old_to_retire_`yr_db_policy'}
		prost_year_early_routes `yr'		// early-retirement routes in force this year
		prost_year_flat_component `yr'		// flat component of the pension, if the spec has one
		if ${db_survivor_mode} == 2 {
			local ys = min(`yr', ${db_surv_max_year})
			foreach v of global surv_sheet_vars {
				global db_`v' = ${db_`v'_`ys'}
			}
		}
		
		//	Covered wages: reloaded from the compiled table up to the last year for which the spec dates a floor
		//	or a ceiling (db_covered_max_year; the last year of the policy table if the setting is absent);
		//	afterwards the running value, grown at the end of each year by the rule of the spec.
		local yr_covered ${db_policy_max_year}
		if "${db_covered_max_year}" != "" local yr_covered = min(${db_covered_max_year}, ${db_policy_max_year})
		if `yr' <= `yr_covered' | `yr' == ${startyear} {
			global db_covered_wage_max 	  = ${db_max_covered_`yr_db_policy'}
			global db_covered_wage_min 	  = ${db_min_covered_`yr_db_policy'}
		} // end if yr <= yr_covered

		//	Min/max pension: reloaded from the compiled table while it has a row for the year;
		//	else keep the running value grown by MPI indexation at end of Stage 8.
		if `yr' <= ${db_minpen_max_year} | `yr' == ${startyear} {
			local yr_db_minpen           = min(`yr', ${db_minpen_max_year})
			local yr_db_maxpen           = min(`yr', ${db_maxpen_max_year})
			
			// Minimum pension
			global db_minpen_base          = ${db_minpen_base_`yr_db_minpen'}
			global db_minpen_refwage       = ${db_minpen_refwage_`yr_db_minpen'}
			global db_minpen_adj1          = ${db_minpen_adj1_`yr_db_minpen'}
			global db_minpen_adj2          = ${db_minpen_adj2_`yr_db_minpen'}
			global db_minpen_age           = ${db_minpen_age_`yr_db_minpen'}
			global db_minpen_age_max       = ${db_minpen_age_max_`yr_db_minpen'}
			global db_minpen_age_step      = ${db_minpen_age_step_`yr_db_minpen'}
			global db_minpen_age_lvl       = ${db_minpen_age_lvl_`yr_db_minpen'}
			global db_minpen_age_pct       = ${db_minpen_age_pct_`yr_db_minpen'}
			global db_minpen_yos           = ${db_minpen_yos_`yr_db_minpen'}
			global db_minpen_yos_max       = ${db_minpen_yos_max_`yr_db_minpen'}
			global db_minpen_yos_step      = ${db_minpen_yos_step_`yr_db_minpen'}
			global db_minpen_yos_lvl       = ${db_minpen_yos_lvl_`yr_db_minpen'}
			global db_minpen_yos_pct       = ${db_minpen_yos_pct_`yr_db_minpen'}
			global db_minpen_wage_step     = ${db_minpen_wage_step_`yr_db_minpen'}
			global db_minpen_wage_lvl      = ${db_minpen_wage_lvl_`yr_db_minpen'}
			global db_minpen_wage_pct      = ${db_minpen_wage_pct_`yr_db_minpen'}
			global db_minpen_index_wage    = ${db_minpen_index_wage_`yr_db_minpen'}
			
			// Maximum pension
			// Limitation: the maximum pension is less flexible than the minimum pension
			global db_pension_max          = ${db_pension_max_`yr_db_maxpen'}
			global db_maxpen_age_threshold = ${db_maxpen_age_threshold_`yr_db_maxpen'}
			global db_maxpen_age_scale     = ${db_maxpen_age_scale_`yr_db_maxpen'}
			global db_maxpen_yos_threshold = ${db_maxpen_yos_threshold_`yr_db_maxpen'}
			global db_maxpen_yos_scale     = ${db_maxpen_yos_scale_`yr_db_maxpen'}
			global db_minpen_wage          = ${db_minpen_adj1} * ${db_minpen_refwage}
			global db_minpen_wage_max      = ${db_minpen_adj2} * ${db_minpen_refwage}
		} // end if yr <= db_minpen_max_year
		// else: db_minpen_base / db_minpen_refwage / db_pension_max carry their
		//       cumulatively-indexed values from the prior year's update.

		//	Indexation and revalorization coefficients
		local yr_db_index  = min(`yr', ${db_index_max_year})
				
		global db_alpha1                    = ${db_alpha1_`yr_db_index'}
		global db_alpha2                    = ${db_alpha2_`yr_db_index'}
		global db_alpha3                    = ${db_alpha3_`yr_db_index'}
		global db_revalor_inflation_coeff   = ${db_revalor_inflation_coeff_`yr_db_index'}
		global db_revalor_realwage_coeff    = ${db_revalor_realwage_coeff_`yr_db_index'}
		global db_revalor_anchor_coeff      = ${db_revalor_anchor_coeff_`yr_db_index'}
		global db_mpi_inflation_coeff 	   = ${db_mpi_inflation_coeff_`yr_db_index'}
		global db_mpi_realwage_coeff  	   = ${db_mpi_realwage_coeff_`yr_db_index'}
		global db_mpi_anchor_coeff    	   = ${db_mpi_anchor_coeff_`yr_db_index'}
		
		di "yr_db_index : `yr_db_index'"
		di "db_revalor_inflation_coeff : ${db_revalor_inflation_coeff}"
		di "db_revalor_realwage_coeff : ${db_revalor_realwage_coeff}"
		di "db_revalor_anchor_coeff : ${db_revalor_anchor_coeff}"
		di "db_mpi_inflation_coeff : ${db_mpi_inflation_coeff}"
		di "db_mpi_realwage_coeff : ${db_mpi_realwage_coeff}"
		di "db_mpi_anchor_coeff : ${db_mpi_anchor_coeff}"
		
		**********
		// 	Assign wage-specific DB pension parameters
		//	Iterate brackets from HIGHEST to LOWEST threshold so the final assignment
		//	is the lowest applicable bracket (highest threshold that worker's wage exceeds).
		local yr_pol   = min(`yr', ${db_accrual_max_year})	// MOZ: last year of the accrual table
		local nb_er   = ${db_policy_nbrackets_`yr_pol'}
		
		// Loop over the brackets to assign the right values
		// Note: The parameters are assigned to EVERYONE with a reference wage, not only to those who worked
		// last year (dens > 0). Otherwise people who were not working in the base year (most older affiliates in the
		// synthetic data) have no minimum service requirement, fail the eligibility test, and cannot retire in the first
		// projection year - they then all become eligible in the second year (spike in retirements).
		// Note: done in one pass over the data in Mata (assign_brackets) rather than 6 replaces per bracket
		mata: bk_thr  = J(1, `nb_er', .)
		mata: bk_vals = J(`nb_er', 6, .)
		forvalues b = 1/`nb_er' {
			mata: bk_thr[`b'] = ${db_thresh_`b'_`yr_pol'} * ${db_thr_scale}
			mata: bk_vals[`b', .] = (${db_accrual_rate_`b'_`yr_pol'}, ${db_standard_rate_`b'_`yr_pol'}, ${db_min_service_req_`b'_`yr_pol'}, ${db_accrual_max_`b'_`yr_pol'}, ${db_early_penalty_`b'_`yr_pol'}, ${db_late_bonus_`b'_`yr_pol'})
			} // end forvalues b
		mata: assign_brackets("reference_wage", "db_accrual_rate db_standard_rate db_min_service_req db_accrual_max db_early_penalty db_late_bonus", bk_thr, bk_vals)
end
