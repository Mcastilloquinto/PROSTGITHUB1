*===================================================================================================
* PROSTv2 engine module: sim/annual_reference_values.do
* Purpose : Valorisation of past wages, covered wages (block contribution_base), labour-market aggregates.
* Inputs  : revalorisation coefficients, covered-wage floor and ceiling
* Outputs : db_covered_wage dc_covered_wage avg_*_covered_wage; aggregates
* Origin  : legacy engine lines 3053-3227, copied verbatim on 16 Nov 2026.
* Program : prost_annual_reference_values <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_annual_reference_values
program define prost_annual_reference_values
	args yr
		************************************************************************
		************************************************************************
		timer off 11		// survivors of active members (timer 12 was the disability placeholder, moved after retirement on 19 Nov 2026)
		timer on 13
		//	Stage 8 - Index values and Compute annual reference values
		//	Note: we do this so that we can carry forward some summary statistics
		//  Note: At this point, all mortality, disabiity, and job transitions have been calculated
			
		// Update contribution density
		replace contribution_density = los / loa 
		replace log_cod = log(max(contribution_density, ${density_log_floor}))
		
		// Update years of service
		replace yos = los / 12	
		
		
		**********
		//	Index mean, sd, min, and max wages by decile, gender, and age
		global wstats_index = ${wstats_index} * (1 + ${wage_growth_user})	// growth of the wage table (applied in Stage 5 next year)

	
		**********
		//	Index previous reference values
		
		// Load in the annual assumed inflation
		// Cap merge year so projection years beyond data use the last available indexation values
		capture drop pindex_inflation pindex_realwage pindex_anchor
		capture drop year_merge
		generate year_merge = min(year, ${indexation_max_year})
		join pindex_inflation pindex_realwage pindex_anchor, from(${indexation_database}) by(year_merge) keep(1 3) nogenerate
		drop year_merge
		quietly summarize pindex_inflation
		global pindex_inflation = r(mean)
		quietly summarize pindex_realwage
		global pindex_realwage  = r(mean)
		quietly summarize pindex_anchor
		global pindex_anchor    = r(mean)


		// Compute revalorization rate
		global db_revalorization_rate = ( ${db_revalor_inflation_coeff} * ${pindex_inflation} ///
									   + ${db_revalor_realwage_coeff}  * ${pindex_realwage}  ///
							           + ${db_revalor_anchor_coeff}    * ${pindex_anchor}) / 100
		replace debug_db_revalorization_rate = ${db_revalorization_rate}
		
		// Update reference wages if type 1 (best of last x years) or 5 (average of the whole career)
		if ${db_ref_wage_type} == 1 | ${db_ref_wage_type} == 5 {
			replace reference_wage = reference_wage * (1 + ${db_revalorization_rate}) if pension_class == 1	// DB pensioners
			replace reference_wage = reference_wage * (1 + ${wage_growth_user})       if pension_class == 2	// DC pensioners
			} // end if statement
								
		// MOZ: reference wage type 4 - revalorise the wage history
		if ${db_ref_wage_type} == 4 {
			forvalues i = 1/${db_ref_wage_max_n} {
				replace wage_hist`i' = wage_hist`i' * (1 + ${db_revalorization_rate}) if pension_class == 1
				replace wage_hist`i' = wage_hist`i' * (1 + ${wage_growth_user})       if pension_class == 2
			}
		}

		// Update reference wages if type 2 or 3 (best x oy y years)
		if ${db_ref_wage_type} == 2 | ${db_ref_wage_type} == 3 {
			forvalues i = 1/${db_ref_wage_n} {
				replace bestwage`i' = bestwage`i' * (1 + ${db_revalorization_rate}) if pension_class == 1	// DB pensioners - indexed by policy parameters
				replace bestwage`i' = bestwage`i' * (1 + ${wage_growth_user})       if pension_class == 2	// DC pensioners - indexed by user defined wage growth
				} // end forvalues
			} // end if statement
		
		
		**********
		// Reference wage placeholders
		
		// Compute average wage for the year
		// Note: there is exactly one row per id at this point (Stage 3 already
		// dropped last year's leftover row), so this is just that row's own wage.
		capture drop  avg_wage_ind
		gegen  avg_wage_ind = mean(wage), by(id)

		// Determine covered wages
		replace db_covered_wage = max(min(wage, ${db_covered_wage_max}), ${db_covered_wage_min}) if dens > 0
		replace dc_covered_wage = max(min(wage, ${dc_covered_wage_max}), ${dc_covered_wage_min}) if dens > 0

		// Compute average covered wage across the year
		capture drop avg_db_covered_wage
		gegen avg_db_covered_wage = mean(db_covered_wage), by(id)

		// Compute average covered wage across the year
		capture drop avg_dc_covered_wage
		gegen avg_dc_covered_wage = mean(dc_covered_wage), by(id)
		// db_covered_wage/dc_covered_wage are only set (just above) for dens > 0; for a worker
		// inactive this year they still carry forward last year's value (from Stage 2's row
		// duplication), which would incorrectly drive the reference-wage EWMA (Step 2 below).
		// Null out the averages for anyone inactive this year so Step 2 is skipped for them.
		replace avg_dc_covered_wage = . if dens == 0
		replace avg_db_covered_wage = . if dens == 0
		
		

		// 	Here we update placeholder values that record the current best years of contributions
		//	Get the N highest wages
		if ${db_ref_wage_type} == 2 {
			// The Lowest wage of best N wages
			tempvar refwage_min
			gegen `refwage_min' = rowmin(bestwage*) 
			// Compare the lowest best wage to the current wage (replace if current wage is bigger)
			forvalues i = 1/${db_ref_wage_n} {
				replace bestwage`i' =  avg_db_covered_wage 	if  avg_db_covered_wage > bestwage`i' & bestwage`i' == `refwage_min' & pension_class == 1 // DB pensioners
				replace bestwage`i' =  avg_dc_covered_wage 	if  avg_dc_covered_wage > bestwage`i' & bestwage`i' == `refwage_min' & pension_class == 2 // DC pensioners
				} // end forvalues i
			} //end if `db_ref_wage_type' == 2
			
		//	Get the N highest wages of the M last years
		if ${db_ref_wage_type} == 3 {
			// Step 1: expire slots older than M years — clear BOTH wage and year
			forvalues i = 1/${db_ref_wage_n} {
				replace bestwage`i' = . if bestyear`i' < (`yr' - ${db_ref_wage_m})
				replace bestyear`i' = . if bestyear`i' < (`yr' - ${db_ref_wage_m})
				} // end forvalues i
			// Step 2: recompute minimum AFTER expiry (expired slots are now missing, rowmin ignores them)
			tempvar refwage_min
			gegen `refwage_min' = rowmin(bestwage*) 
			// Step 3: replace the weakest remaining slot if current wage beats it
			forvalues i = 1/${db_ref_wage_n} {
				replace bestwage`i' =  avg_db_covered_wage if  avg_db_covered_wage > `refwage_min' & bestwage`i' == `refwage_min' & pension_class == 1 // DB pensioners
				replace bestyear`i' = `yr'                 if  avg_db_covered_wage > `refwage_min' & bestwage`i' == `refwage_min' & pension_class == 1 // DB pensioners
				
				replace bestwage`i' =  avg_dc_covered_wage if  avg_dc_covered_wage > `refwage_min' & bestwage`i' == `refwage_min' & pension_class == 2 // DC pensioners
				replace bestyear`i' = `yr'                 if  avg_dc_covered_wage > `refwage_min' & bestwage`i' == `refwage_min' & pension_class == 2 // DC pensioners
				} // end forvalues i
			}  // end if `db_ref_wage_type' == 3
		**********	
		
		
		**********
		// Update variables for determining labour market conditions
		
		// Store the population and employment totals as well as the total flows
		tempvar samp
		tempvar emp
		tempvar reentrants
		tempvar affiliates
		tempvar new_affiliates
		tempvar exiters

		
		// Note: We use this method so that we can disaggregate results by gender-age-decile (if we want to)
		// Note: `samp'/`affiliates' count ROWS (one per person this year, not 12),
		// so they no longer need dividing by 12; `emp' sums dens, which is now months worked
		// (0-12) rather than a monthly 0/1 flag, so dividing that by 12 still gives the correct
		// average-employed-headcount.
		gegen `samp' 	  		= count(dens)  		  	//, by(wage_decile_ref)	// Population count
		gegen `emp'  	  		= sum(dens)    		   	//, by(wage_decile_ref) 	// Employment count
		gegen `reentrants'  	= sum(reentrant)      	//, by(wage_decile_ref)	// Number of re-entrants
		gegen `affiliates'		= sum(status!=99)		//, by(wage_decile_ref)	// Number of total affiliates
		gegen `new_affiliates'  = sum(new_affiliate)  	//, by(wage_decile_ref)	// Number of new affiliates
		gegen `exiters'  		= sum(exiter)  		  	//, by(wage_decile_ref)	// Number of exiters


		// This is mostly for reporting (and for adjusting transition rates)
		replace sample_pop 	 	= `samp' 							// Annual Population count
		replace affiliates 	 	= `affiliates' 						// Number of total affiliates
		replace employment      = `emp'	/ 12						// Number of affiliates who are contributing ("working")
		replace employment_rate = 100 * employment / affiliates 	// "Employment rate": Share of affiliates who are working
		replace unemployment    = affiliates - employment			// Number of affiliates who are not contributing ("not working")
		replace reentrants      = `reentrants'						// Number of re-entrants
		replace new_affiliates  = `new_affiliates'					// Number of new affiliates
		replace exiters 		= `exiters'							// Number of exiters

		// Compute inflow and outflow rates
		// Note: We do not include new_affiliates in the inflow rate as they do not come from the stock of non-contributing affilates
		replace inflow_rate   = 100 * reentrants / unemployment 					// Share of "unemployed" flowing into "employment"
		replace outflow_rate  = 100 * exiters / employment							// Share of "employed" flowing into "unemployment"
		replace turnover_rate = 100 * (exiters + reentrants) / (affiliates * 12)	// Share of people changing roles each year: (exiters + reentrants) / affiliates
end
