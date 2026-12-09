*===================================================================================================
* PROSTv2 engine module: load/labour_market.do
* Purpose : Labour-market assumptions (open market) or workforce path (closed workforce).
* Inputs  : labor_market_mode, lm_assumptions or workforce_data
* Outputs : tempfile labor_market_assumptions_data; turnover_<yr>, emp_rate_target_<yr>, wf_*_<yr>
* Origin  : legacy engine lines 687-758, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_labour_market. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_labour_market
program define prost_labour_market
//	STEP 1.6
//	Load the labour market assumptions into memory
//	Closed workforce (labor_market_mode = 2): the workforce target path instead
	if ${labor_market_mode} == 2 {
		cd "${indir}"
		capture confirm file "${workforce_data}"
		if _rc {
			display as error "labor_market_mode = 2 needs ${workforce_data} in ${indir}"
			exit 601
		}
		import delimited "${workforce_data}", clear
		foreach v in workforce_growth target_headcount replacement_ratio wap_share pop_growth_mult {
			capture confirm variable `v'
			if _rc generate double `v' = .
			capture confirm numeric variable `v'
			if _rc destring `v', replace force
		}
		quietly summarize year, meanonly
		local wf_file_last = r(max)
		global wf_growth_last = 0
		local wf_wap_last  = .
		local wf_popm_last = .
		forvalues yr = ${startyear}/${endyear} {
			global turnover_`yr'        = 0			// No job-to-job turnover
			global emp_rate_target_`yr' = 1			// Everybody affiliated works
			quietly summarize workforce_growth if year == `yr'
			if r(N) > 0 global wf_growth_last = r(mean)
			global wf_growth_`yr' = ${wf_growth_last}	// Carried forward after the last year of the file
			quietly summarize target_headcount if year == `yr'
			global wf_target_`yr' = r(mean)			// Missing if not given for the year
			if r(N) == 0 global wf_target_`yr' = .
			quietly summarize replacement_ratio if year == `yr'
			global wf_ratio_`yr' = r(mean)
			if r(N) == 0 global wf_ratio_`yr' = .
			// Share of the working-age population and multiple of total population growth; within the years of the
			// file a blank means "not used", after its last year the last values are carried forward
			quietly summarize wap_share if year == `yr'
			global wf_wap_`yr' = cond(r(N) > 0, r(mean), .)
			quietly summarize pop_growth_mult if year == `yr'
			global wf_popm_`yr' = cond(r(N) > 0, r(mean), .)
			if `yr' <= `wf_file_last' {
				local wf_wap_last  = ${wf_wap_`yr'}
				local wf_popm_last = ${wf_popm_`yr'}
			}
			else {
				global wf_wap_`yr'  = `wf_wap_last'
				global wf_popm_`yr' = `wf_popm_last'
			}
		}
		// Total and working-age population by year (population file), for wap_share and pop_growth_mult
		preserve
			use ${population_database}, clear
			capture confirm variable variable
			if _rc == 0 keep if variable == "population"
			collapse (sum) pop working_age, by(year)
			sort year
			quietly summarize year, meanonly
			local _pmin = r(min)
			local _pmax = r(max)
			forvalues _i = 1/`=_N' {
				local _y = year[`_i']
				global wf_pop_`_y' = pop[`_i']
				global wf_wap_pop_`_y' = working_age[`_i']
			}
		restore
		forvalues yr = ${startyear}/${endyear} {
			local _y  = min(max(`yr', `_pmin' + 1), `_pmax')
			global wf_popg_`yr' = 100 * (${wf_pop_`_y'} / ${wf_pop_`=`_y' - 1'} - 1)	// Growth of the total population (%)
			global wf_wapn_`yr' = ${wf_wap_pop_`_y'}									// Working-age population
		}
		local _y0 = min(max(${baseyear}, `_pmin'), `_pmax')
		global wf_wap_pop_base = ${wf_wap_pop_`_y0'}		// Working-age population of the base year
		noisily display as text "Closed workforce: working-age population (${working_age_min}-${working_age_max}) in ${baseyear} = " %12.0fc ${wf_wap_pop_base} ///
			"; total population = " %12.0fc ${wf_pop_`_y0'}
		//	Stand-in for the labour-market assumptions (merged in Step 2): everybody works, no turnover
		clear
		set obs `=${endyear} - ${baseyear} + 1'
		generate int year = ${baseyear} - 1 + _n
		generate double emp_rate = 1
		generate double turnover_target = 0
		prost_tempfile labor_market_assumptions_data
		save ${labor_market_assumptions_data}, replace
	}
	else {
	cd "${indir}"
	import delimited "${lm_assumptions}", clear
	prost_tempfile labor_market_assumptions_data
	save ${labor_market_assumptions_data}, replace
	
//	Save the yearly values as locals
//	When data is unavailable beyond its last year, carry forward the last known value
	global turnover_last = .
	global emp_rate_target_last = .
	forvalues yr = ${startyear}/${endyear} {
		quietly summarize turnover_target if year == `yr'
		if r(N) > 0 {
			global turnover_`yr' = r(mean)
			global turnover_last  = r(mean)
		}
		else {
			global turnover_`yr' = ${turnover_last}
		}
		// `emp_rate' is a direct employment-rate LEVEL target (1 = 100%), read fresh each year.
		quietly summarize emp_rate if year == `yr'
		if r(N) > 0 {
			global emp_rate_target_`yr' = r(mean)
			global emp_rate_target_last  = r(mean)
		}
		else {
			global emp_rate_target_`yr' = ${emp_rate_target_last}
		}
		}
	} // end if labor_market_mode
end
