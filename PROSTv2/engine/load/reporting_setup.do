*===================================================================================================
* PROSTv2 engine module: load/reporting_setup.do
* Purpose : Empty reporting tempfiles and lists.
* Inputs  : -
* Outputs : tempfiles inyear_*; file lists
* Origin  : legacy engine lines 876-934, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_reporting_setup. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_reporting_setup
program define prost_reporting_setup
//	STEP 1.10
//	Create empty reporting files (for filling with data)
	
	
	**********
	// Reporting: make tempfile for inyear affiliate  - TOTALS
	prost_tempfile inyear_affiliate_reporting_tot
	preserve
		clear
		save ${inyear_affiliate_reporting_tot}, emptyok replace
	restore

	**********
	// Reporting: make tempfile for inyear affiliate reporting - BREAKDOWNS
	prost_tempfile inyear_affiliate_reporting
	preserve
		clear
		save ${inyear_affiliate_reporting}, emptyok replace
	restore

	**********
	// Reporting: running lists of each year's in-year reporting tempfiles (see
	// Stage 13 below) - combined into `inyear_affiliate_reporting_tot'/
	// `inyear_affiliate_reporting' with a single append AFTER the main loop ends,
	// instead of re-reading/appending/re-saving the whole growing file every year.
	global total_files_list = ""
	global breakdown_files_list = ""

	
	
	**********
	// Reporting: make tempfile for inyear pension reporting - TOTALS
	prost_tempfile inyear_pension_reporting_tot
	preserve
		clear
		save ${inyear_pension_reporting_tot}, emptyok replace
	restore
	
	**********
	// Reporting: make tempfile for inyear pension reporting - BREAKDOWNS
	prost_tempfile inyear_pension_reporting
	preserve
		clear
		save ${inyear_pension_reporting}, emptyok replace
	restore

	**********
	// Reporting: running lists of each year's pensioner in-year reporting
	// tempfiles (see pensioner Stage 4 below) - combined into
	// `inyear_pension_reporting_tot'/`inyear_pension_reporting' with a single
	// append after the pensioner loop ends.
	global pension_total_files_list = ""
	global pension_breakdown_files_list = ""
end
