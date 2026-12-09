*===================================================================================================
* PROSTv2 engine module: blocks/reference_wage.do
* Purpose : Block reference_wage: earnings base of the DB pension (five methods).
* Inputs  : db_ref_wage_type, db_ref_wage_n, avg_db_covered_wage
* Outputs : reference_wage, wage_hist*
* Origin  : legacy engine lines 3477-3531, copied verbatim on 16 Nov 2026.
* Program : prost_reference_wage. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_reference_wage
program define prost_reference_wage
		************************************************************************
		************************************************************************
		timer off 14
		timer on 15
		//	Stage 10 - Apply DB pension layers
		
		
	
		**********
		// Compute Reference Wages:
		// Limitation: the reference wages are not revalorized
		

		
		// Compute the reference wage
		// Note: This depends on the type of calculation
		// Note: We compute reference wages for DC plan members for comparability with DB plan members when computing replacement rates
		// 1 = Last N years before retirement: 
		if ${db_ref_wage_type} == 1 {
			// Increment the reference wage
			// Seed from current wage on first working year when reference_wage is still missing (missing * scalar = missing in Stata, so EWMA can never self-recover)
			replace reference_wage = avg_db_covered_wage if missing(reference_wage) & !missing(avg_db_covered_wage) & pension_class == 1	// Seed for DB pensioners
			replace reference_wage = avg_dc_covered_wage if missing(reference_wage) & !missing(avg_dc_covered_wage) & pension_class == 2	// Seed for DC pensioners
			replace reference_wage = reference_wage * ((${db_ref_wage_n} - 1)/ ${db_ref_wage_n}) + (1 / ${db_ref_wage_n}) * avg_db_covered_wage if !missing(avg_db_covered_wage) & pension_class == 1	// For DB pensioners
			replace reference_wage = reference_wage * ((${db_ref_wage_n} - 1)/ ${db_ref_wage_n}) + (1 / ${db_ref_wage_n}) * avg_dc_covered_wage if !missing(avg_dc_covered_wage) & pension_class == 2	// For DC pensioners
			} //end if `db_ref_wage_type' == 1
		// 2 = Best N years in the career: Highest N wages in the career
		else if ${db_ref_wage_type} == 2 {
			// Compare the lowest number 
			capture drop reference_wage
			egen reference_wage = rowmean(bestwage*)
			} //end if `db_ref_wage_type' == 2
		// 3 = Best N years within the last M years: Highest N wages within last M years before retirement
		// Note: This is the same as db_ref_wage_type = 2 above, but processed differently higher up
		else if ${db_ref_wage_type} == 3 {
			capture drop reference_wage
			egen reference_wage = rowmean(bestwage*)
			} //end if `db_ref_wage_type' == 3
		// MOZ: 4 = exact average of the last N annual wages; N = ref_wage_n of the policy sheet for this year
		else if ${db_ref_wage_type} == 4 {
			generate byte _worked = (!missing(avg_db_covered_wage) & pension_class == 1) | (!missing(avg_dc_covered_wage) & pension_class == 2)
			forvalues i = ${db_ref_wage_max_n}(-1)2 {
				replace wage_hist`i' = wage_hist`=`i' - 1' if _worked
			}
			replace wage_hist1 = avg_db_covered_wage if _worked & pension_class == 1
			replace wage_hist1 = avg_dc_covered_wage if _worked & pension_class == 2
			local n_ref = min(max(${db_ref_wage_n_cur}, 1), ${db_ref_wage_max_n})
			egen double _refw = rowmean(wage_hist1-wage_hist`n_ref')
			replace reference_wage = _refw if !missing(_refw)
			drop _refw _worked
			}
		// 5 = average of the whole career (lifetime_average): running average weighted by months of service.
		// Past wages are revalued in prost_annual_reference_values before this year's wage is added.
		else if ${db_ref_wage_type} == 5 {
			replace reference_wage = avg_db_covered_wage if (missing(reference_wage) | los - dens <= 0) & !missing(avg_db_covered_wage) & dens > 0 & pension_class == 1
			replace reference_wage = (reference_wage * (los - dens) + avg_db_covered_wage * dens) / los if !missing(avg_db_covered_wage) & dens > 0 & los - dens > 0 & pension_class == 1
			}
end
