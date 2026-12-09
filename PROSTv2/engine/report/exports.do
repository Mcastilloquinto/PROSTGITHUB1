*===================================================================================================
* PROSTv2 engine module: report/exports.do
* Purpose : Pension-level file and the four yearly reporting tables.
* Inputs  : reporting tempfiles
* Outputs : Pensioners .csv/.dta; Inyear-*.csv
* Origin  : legacy engine lines 5139-5329, copied verbatim on 16 Nov 2026.
* Program : prost_exports. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_exports
program define prost_exports
timer on 26

***************
// Combine all years' pensioner in-year reporting into the final tempfiles used
// at export time below - a single combined append instead of re-reading/
// appending/re-saving the whole growing reporting file every year (see the
// restructuring note in pensioner Stage 4 above).
frame create apnd
frame apnd {
	foreach f of global pension_total_files_list {
		append using "`f'"
	}
	save ${inyear_pension_reporting_tot}, replace
	clear
	foreach f of global pension_breakdown_files_list {
		append using "`f'"
	}
	save ${inyear_pension_reporting}, replace
}
frame drop apnd

********************************************************************************
//	Final reporting on the pensioner database
	// Clean up tempvars before saving
	capture drop __00*
	// Pensions still in payment: the last benefit is the final-year amount
	replace pension_benefit_last = pension_benefit if status != 99 & missing(pension_end_year)
	label variable pension_benefit_award "Monthly benefit at award (base-year pensioners: base-year amount)"
	label variable pension_age_award     "Age when the pension started (base-year pensioners: age in the base year)"
	label variable pension_benefit_last  "Last monthly benefit paid (final year if still in payment)"
	label variable pension_end_year      "Last year the pension was paid (missing = in payment at the end)"
	label variable pension_end_reason    "Why the pension ended"

	// Export the data
	export delimited using "${outdir}\1_PROSTv2-${simname}-Pensioners-${startyear}-${endyear}.csv", replace	
	
	save "${outdir}\1_PROSTv2-${simname}-Pensioners-${startyear}-${endyear}.dta", replace	
	
	





********************************************************************************



		
********************************************************************************
//	Export in-year affiliate reporting	- TOTALS
	use ${inyear_affiliate_reporting_tot}, clear
	
	// Define labels to identify placeholders
	label define agetotal_LAB 999 "Total", modify	// MOZ: modify (the label may already exist in the input files)
	label define decile_LAB 99 	"Total", modify	// MOZ: modify (the label may already exist in the input files)
	label define gender_LAB ///
		 1 "Male"	/// 
		 2 "Female"	///
		99 "Total"	, modify	// MOZ: modify (the label may already exist in the input files)
	label define dens_LAB ///
		 1 "Active"	/// 
		 0 "Inactive"	///
		99 "Total"	, modify	// MOZ: modify (the label may already exist in the input files)
	
	// Add labels
	label values age			agetotal_LAB
	label values wage_decile 	decile_LAB
	label values gender 		gender_LAB
	label values dens 			dens_LAB

	
	// Order the data
	order year age gender wage_decile dens
	
	// Export dataset
	export delimited using "${outdir}\1_PROSTv2-${simname}-Inyear-Affiliate-Reporting-Totals.csv", replace
	
	
********************************************************************************
//	Export in-year affiliate reporting	- BREAKDOWNS
	use ${inyear_affiliate_reporting}, clear
	
	// Define labels to identify placeholders
	label define agetotal_LAB 999 "Total", modify	// MOZ: modify (the label may already exist in the input files)
	label define decile_LAB 99 	"Total"
	label define gender_LAB ///
		 1 "Male"	/// 
		 2 "Female"	///
		99 "Total"	, modify	// MOZ: modify (the label may already exist in the input files)
	capture label define dens_LAB ///
		 1 "Active"	/// 
		 0 "Inactive"	///
		99 "Total"	, add
	
	// Add labels
	label values age			agetotal_LAB
	label values wage_decile 	decile_LAB
	label values gender 		gender_LAB
	label values dens 			dens_LAB

	
	// Order the data
	order year age gender wage_decile dens
	
	// Export dataset
	export delimited using "${outdir}\1_PROSTv2-${simname}-Inyear-Affiliate-Reporting-Breakdowns.csv", replace
	

********************************************************************************
//	Export in-year pensioner reporting	

	// Open the dataset
	use ${inyear_pension_reporting_tot}, clear
	
	// Checks for common issues:
	assert !missing(year)          // Ensure every row has a year (missing year = broken accumulation)
	assert !missing(gender)        // Placeholder 99 should be present, but never truly missing
	assert pension_type != .       // All rows should have a pension type or the 999 placeholder
		
	// Define labels to identify placeholders
	label define age_LAB			999	"Total", modify	// MOZ: modify (the label may already exist in the input files)
	label define pension_type_LAB	999	"Total", modify	// MOZ: modify (the label may already exist in the input files)
	label define pension_class_LAB	999	"Total", modify	// MOZ: modify (the label may already exist in the input files)
	label define gender_LAB ///
		 1 "Male"	///
		 2 "Female"	///
		99 "Total"	, modify	// MOZ: modify (the label may already exist in the input files)
	label define wage_decile_ret_LAB ///
		99 "Total"	, modify	// MOZ: modify (the label may already exist in the input files)

	// Add labels
	label values gender 		gender_LAB
	label values pension_type 	pension_type_LAB
	label values pension_class	pension_class_LAB
	label values age_grp		age_LAB
	label values wage_decile_ret	wage_decile_ret_LAB

	// Order the data
	order year gender age_grp wage_decile_ret
	
	// Export dataset
	export delimited using "${outdir}\1_PROSTv2-${simname}-Inyear-Pensioner-Reporting-Totals.csv", replace
	
	
	
	
********************************************************************************
//	Export in-year pensioner reporting

	// Open the dataset
	use ${inyear_pension_reporting}, clear

	// Non-wage cross-sections have no wage_decile_ret — fill with Total placeholder
	capture replace wage_decile_ret = 99 if missing(wage_decile_ret)

	// Checks for common issues:
	assert !missing(year)          // Ensure every row has a year (missing year = broken accumulation)
	assert !missing(gender)        // Placeholder 99 should be present, but never truly missing
	assert pension_type != .       // All rows should have a pension type or the 999 placeholder

	// Define labels to identify placeholders
	label define age_LAB			999	"Total", modify	// MOZ: modify (the label may already exist in the input files)
	label define pension_type_LAB	999	"Total", modify	// MOZ: modify (the label may already exist in the input files)
	label define pension_class_LAB	999	"Total", modify	// MOZ: modify (the label may already exist in the input files)
	label define gender_LAB ///
		 1 "Male"	///
		 2 "Female"	///
		99 "Total"	, modify	// MOZ: modify (the label may already exist in the input files)
	label define wage_decile_ret_LAB ///
		99 "Total"	, modify	// MOZ: modify (the label may already exist in the input files)

	// Add labels
	label values gender 		gender_LAB
	label values pension_type 	pension_type_LAB
	label values pension_class	pension_class_LAB
	label values age_grp		age_LAB
	label values wage_decile_ret	wage_decile_ret_LAB

	// Order the data
	order year gender age_grp wage_decile_ret

	// Export dataset
	export delimited using "${outdir}\1_PROSTv2-${simname}-Inyear-Pensioner-Reporting-Breakdowns.csv", replace
	
	
********************************************************************************

*} // end quietly
end
