*===================================================================================================
* PROSTv2 engine module: load/indexation_series.do
* Purpose : Inflation, real wage growth and anchor series used by every indexation rule.
* Inputs  : macro_database (built by prost_wage_growth)
* Outputs : tempfile indexation_database; indexation_max_year
* Origin  : legacy engine lines 854-875, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_indexation_series. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_indexation_series
program define prost_indexation_series
//	STEP 1.9
//	Load the indexation assumptions into memory
//	Inflation, real wage growth and the anchor variable are all drawn from the macro assumptions (macro_data),
//	in percent a year:   pindex_inflation = cpi;   pindex_realwage = real_wage_growth;   pindex_anchor = anchor
//	
	// Real wage growth is the input rate of the macro file (nominal wage growth compounds cpi and real growth)
	use ${macro_database}, clear
	rename year year_merge
	generate double pindex_inflation = cpi
	generate double pindex_realwage  = real_wage_growth
	generate double pindex_anchor    = anchor
	keep year_merge pindex_inflation pindex_realwage pindex_anchor
	prost_tempfile indexation_database
	save ${indexation_database}, replace
	quietly summarize year_merge, meanonly
	global indexation_max_year = r(max)		// Last year with indexation data (for capping)
end
