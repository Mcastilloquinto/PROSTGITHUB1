*===================================================================================================
* PROSTv2 engine module: report/affiliate_export.do
* Purpose : Combine yearly reporting; save the final-year affiliates; histograms; person-year export.
* Inputs  : reporting lists, extended_output
* Outputs : Affiliates .dta, EXTENDED-OUTPUT .dta
* Origin  : legacy engine lines 4406-4503, copied verbatim on 16 Nov 2026.
* Program : prost_affiliate_export. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_affiliate_export
program define prost_affiliate_export
	****************************************************************************
	****************************************************************************
	****************************************************************************
	****************************************************************************
	****************************************************************************
timer on 19

***************
// Combine all 24 years' in-year reporting into the final tempfiles used at
// export time below - a single combined append instead of re-reading/
// appending/re-saving the whole growing reporting file every year (see the
// restructuring note in Stage 13 above).
frame create apnd
frame apnd {
	foreach f of global total_files_list {
		append using "`f'"
	}
	save ${inyear_affiliate_reporting_tot}, replace
	clear
	foreach f of global breakdown_files_list {
		append using "`f'"
	}
	save ${inyear_affiliate_reporting}, replace
}
frame drop apnd

//	Compress the dataset (for size constraints)
	compress, nocoalesce

********************************************************************************
//	Final reporting on the affiliate database
	// Clean up tempvars before saving
	capture drop __00*
	
	// Move all the annual wage variables to the back
	
	
	// Export the data (.dta only - smaller and reads back without type-inference)
	save "${outdir}\1_PROSTv2-${simname}-Affiliates-${startyear}-${endyear}.dta", replace



	// [Sanity check: Output histograms of contribution density by decile]
	// Save histogram to compare with simulated density in the last year
	if ${histograms} == 1 {
		local histogram_outdir = "${outdir}"

		// Note: drawn in a frame with only the variables used, on at most `hist_max_obs' observations (every k-th row, no random draws)
		frame put contribution_density new_affiliate_flag wage_decile_ref, into(histf)
		frame histf {
		if _N > ${hist_max_obs} keep if mod(_n, ceil(_N / ${hist_max_obs})) == 0
		histogram contribution_density, name(cod_lastyear, replace) yscale(range(0 5))
		graph combine cod_baseyear cod_lastyear, name(aggregate, replace) ycommon
		graph export "`histogram_outdir'/${simname}-hist-aggregate.jpg", name(aggregate) replace

		histogram contribution_density if !missing(new_affiliate_flag), name(cod_lastyear_new, replace) yscale(range(0 5))
		graph combine cod_baseyear cod_lastyear_new, name(aggregate_new, replace) ycommon
		graph export "`histogram_outdir'/${simname}-hist-aggregate_new.jpg", name(aggregate_new) replace

		histogram contribution_density, by(wage_decile_ref) name(cod_by_decile_lastyear, replace) yscale(range(0 15))
		graph combine cod_by_decile_baseyear cod_by_decile_lastyear, name(by_decile, replace) ycommon
		graph export "`histogram_outdir'/${simname}-hist-by_decile.jpg", name(by_decile) replace

		histogram contribution_density if !missing(new_affiliate_flag), by(wage_decile_ref) name(cod_by_decile_lastyear_new, replace) yscale(range(0 15))
		graph combine cod_by_decile_baseyear cod_by_decile_lastyear_new, name(by_decile_new, replace) ycommon
		graph export "`histogram_outdir'/${simname}-hist-by_decile_new.jpg", name(by_decile_new) replace
		} // end frame histf
		frame drop histf

		} // end if histograms

	
	
	
********************************************************************************
//	Export EXTENDED OUTPUT in-year affiliate reporting
	if ${extended_output} == 1 {
		// Open the database
		use ${extended_output_data}, clear

		// Append it to the extended output database 
		forvalues yr = ${startyear}/${endyear} {
			append using ${affiliate_sim`yr'}
			}
		
		// Clean up tempvars before saving
		capture drop __00*
		
		// Export dataset
		save "${outdir}\1_PROSTv2-${simname}-EXTENDED-OUTPUT.dta", replace
		} // end if extended_output
end
