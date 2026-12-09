*===================================================================================================
* PROSTv2 engine module: sim/retirees_to_pensioners.do
* Purpose : New retirees become pension records; optional person-year copy; leavers dropped.
* Inputs  : extended_output, drop_zero_pensions, output_charts
* Outputs : tempfile pensioners<year>, affiliate_sim<year>
* Origin  : legacy engine lines 4270-4404, copied verbatim on 16 Nov 2026.
* Program : prost_retirees_to_pensioners <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_retirees_to_pensioners
program define prost_retirees_to_pensioners
	args yr
		************************************************************************
		timer off 17
		timer on 18
		//	Stage 14 - Save database of affiiates transitioning to be pension beneficiaries (i.e those retiring)
		// Carve off the pensioners into a storage location (for appending later on to the pensioners basecase)
		// Note: done in a frame holding only the retirees (no preserve/restore of the whole dataset)
		// Retirees (status 2) and, with the disability block on, the newly disabled (status 3)
		frame put * if inlist(status, 2, 3), into(penf)
		frame penf {
			//	Note: Needs to contain the following variables:
			//		- pension_benefit [Monthly pension benefit]
			//		- age 				[Age of recipient]
			//		- gender 			[Gender of recipient, 1 = male, 2 = female]
			//		- startyear 		[Year pension started being paid]
			//		- pension_class 	[Class of pension (e.g., 1=DB, 2=DC, etc.)]
			//		- pension_type 		[Type of pension (old-age, disability, surivior)]
			//		- pension_id		[Pension unique ID number]
			prost_tempfile pensioners`yr'

			// Record the age and wage at retirement
			generate age_retired = age
			generate wage_retired = wage_ref	// Wage (or reference wage) at retirement
			replace  wage_retired = wage if !missing(wage)	// Final update of referenc wage before retirement
			
			// Generate indicator of wage_decile at retirement
			// Weighted: each decile holds a tenth of the retirees the rows stand for (weight), not a tenth of the rows.
			// The deciles are those of the year's new retirees.
			// With fewer than 10 new retirees (small samples, e.g. 1%), xtile fails: the decile is then taken from the
			// weighted rank - the share of the retirees' weight below the person's wage, plus the person's own weight.
			// (No sort here: the order of the rows is the order of the pension records and of the later random draws.)
			quietly count if !missing(wage_ref)
			local _n_ret = r(N)
			if `_n_ret' >= 10 xtile wage_decile_ret = wage_ref [aweight = weight], nq(10)
			else {
				quietly summarize weight if !missing(wage_ref), meanonly
				local _w_ret = r(sum)
				generate byte wage_decile_ret = .
				forvalues _i = 1/`=_N' {
					if !missing(wage_ref[`_i']) {
						quietly summarize weight if wage_ref < wage_ref[`_i'], meanonly
						quietly replace wage_decile_ret = max(ceil(10 * (r(sum) + weight[`_i']) / `_w_ret'), 1) in `_i'
					}
				}
			}

			// Generate the pension-specific variables 
			generate startyear = `yr'
			// Old-age pensions, and disability pensions of the newly disabled (status 3; blocks/disability.do)
			generate pension_type = cond(status == 3, 2, 1) 	// Pension type = old-age (1), disability (2)
			generate pension_id = 1   	// Pension system unique ID
			rename id affiliate_id
			// Distinguish from base-year observed pensioners
			generate pensioner_source = "projected"   
			// Combine pension benefits into a single pension_benefit variable
			capture drop pension_benefit
			generate pension_benefit = db_pension_benefit + dc_pension_benefit
			replace  pension_benefit = . if gets_lumpsum == 1
			// Compute some pension statistics at time of retirement (replacement rate and income adequacy)
			generate replacement_rate = 100 * pension_benefit / reference_wage 	// Pension replacement rate 
			replace  replacement_rate = . if gets_lumpsum == 1
			generate income_adequacy  = 100 * pension_benefit /  average_wage		// Pensions are a share of average wage
			replace  income_adequacy = . if gets_lumpsum == 1
			


			// Compute the value of any government subsidies (minimum pension top ups)
			replace db_gov_pension = 0 if missing(db_gov_pension)
			replace dc_gov_pension = 0 if missing(dc_gov_pension)
			// minimum_pension.top_up_paid_by: only a top-up paid by the government is a subsidy (1 = government, 0 = scheme)
			generate gov_minpen_subsidy = db_gov_pension * ${db_topup_gov} + dc_gov_pension * ${dc_topup_gov}
			generate int hire_year = `yr' - floor(loa / 12)		// Year of first affiliation (chart data)
			capture confirm variable contrib_real_cum
			if _rc generate double contrib_real_cum = .
			// Keep only the key reporting variables
			keep age age_retired gender startyear pension_class pension_type hire_year contrib_real_cum ///
				 pension_id weight year affiliate_id yob loa los contribution_density iacc wage_decile wage_decile_ref status ///
				 reference_wage  average_wage db_years_early db_years_late db_replacement_rate ///
				 retire_year deathyear deathmonth ///
				 db_pension_benefit db_pension_minpen db_pension_maxpen db_gov_pension ///
				 dc_pension_benefit dc_pension_minpen dc_pension_maxpen dc_gov_pension dc_annuity_factor ///
				 pension_benefit gov_minpen_subsidy pension_lumpsum pensioner_source replacement_rate income_adequacy ///
				 minimum_pension life_expectancy wage wage_ref wage_retired gets_lumpsum pension_class_switch ///
				 debug_wage_growth_user debug_db_revalorization_rate debug_mpi_rate wage_decile_ret
			// MOZ: leaving with no pension and no lump sum does not create a pensioner
			if ${drop_zero_pensions} == 1 drop if (missing(pension_benefit) | pension_benefit <= 0) & gets_lumpsum != 1
			save ${pensioners`yr'}
			// MOZ: survivor pensions of the active members who died this year start with the new retirees
			// (paid from the year after the death: the records made last year join this year's new pensions)
			local ys = `yr' - ${surv_start_active}
			if "${has_surv_act_`ys'}" == "1" {
				append using ${surv_act`ys'}
				save ${pensioners`yr'}, replace
			}
			noisily display " "
			noisily display "Pensioners in `yr' saved to a separate file"
		} // end frame penf
		frame drop penf
	
		// Save in-year dataset for appending later (if extended_output flag is toggled)
		// Note: We compile these datasets on
		if ${extended_output} == 1 {
			// Save a copy of the existing database
			prost_tempfile affiliate_sim`yr'
			save ${affiliate_sim`yr'}, replace
			} // end if extended_output
		
		
		//	Cleanup variables that we will redefine 
		capture drop __00*	// Drop tempvars

		
		// Chart data (output_charts): how the members who leave this year leave, by hiring year
		// 1 = died before the minimum service, 2 = died with the minimum service, 3 = retired with a pension,
		// 4 = retired with a lump sum, 5 = retired with no pension and no lump sum
		if ${output_charts} == 1 {
			frame put gender loa los weight status db_pension_benefit dc_pension_benefit gets_lumpsum db_min_service_req ///
				if inlist(status, 2, 99), into(chartx)
			frame chartx {
				quietly {
					generate int  hire_year = `yr' - floor(loa / 12)
					generate byte vested    = (los / 12 >= db_min_service_req) if !missing(db_min_service_req)
					generate double _pen    = cond(missing(db_pension_benefit), 0, db_pension_benefit) + cond(missing(dc_pension_benefit), 0, dc_pension_benefit)
					generate byte outcome   = .
					replace outcome = 1 if status == 99 & vested != 1
					replace outcome = 2 if status == 99 & vested == 1
					replace outcome = 4 if status == 2 & gets_lumpsum == 1
					replace outcome = 3 if status == 2 & missing(outcome) & _pen > 0
					replace outcome = 5 if status == 2 & missing(outcome)
					generate year = `yr'
					gcollapse (sum) n = weight, by(year gender hire_year outcome)
					prost_tempfile chart_exit_`yr'
					save ${chart_exit_`yr'}, replace
				}
			}
			frame drop chartx
			global chart_exit_files = "${chart_exit_files} ${chart_exit_`yr'}"
		}

		// Drop pensioners (they are no longer affiliates)
		drop if inlist(status, 2, 3)

		// Drop people who have died
		// Once the disability/survivor stage is active, deceased affiliates must be accessible
		// to determine which survivors become widows/widowers. Replace the drop with:
		// preserve
		//     keep if status == 99
		//     tempfile deceased_affiliates`yr'
		//     save `deceased_affiliates`yr'', replace   // Available for survivor processing
		// restore
		// drop if status == 99   // Still drop from main simulation dataset
		// Alternatively, carry the deceased for one additional year with a flag, then drop them the
		// following year after survivor transitions have been applied.
		drop if status == 99
	

	
		timer off 18
end
