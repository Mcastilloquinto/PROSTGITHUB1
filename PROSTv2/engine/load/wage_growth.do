*===================================================================================================
* PROSTv2 engine module: load/wage_growth.do
* Purpose : Wage growth and CPI; price index of the run.
* Inputs  : macro_data (the file of macro assumptions)
* Outputs : tempfile wage_growth_database; wage_growth_max_year; pidx_<year>; with macro_data also macro_database,
*           chart_gdp_real_growth and the file <outdir>/1_PROSTv2-<simname>-Macro-assumptions.csv
* Origin  : legacy engine lines 597-619, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_wage_growth. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_wage_growth
program define prost_wage_growth
//	STEP 1.2
//	Load the wage growth projections into memory
	cd "${wagegrowdir}"
	//	One file of macro assumptions (macro_data), percent a year: cpi, real_wage_growth, gdp_real_growth, anchor; and
	//	gdp_lcu_billions (current prices). Nominal wage growth = (1 + cpi) x (1 + real_wage_growth) - 1 (computed). Check: GDP
	//	grows by (1 + gdp_real_growth) x (1 + cpi) a year. Missing GDP after the first year with a level, and years after the
	//	last row up to the end of the projection, are filled with the growth rates (the last row's rates after the last row).
	import delimited "${macro_data}", clear
	foreach v in year cpi real_wage_growth gdp_real_growth gdp_lcu_billions {
		capture confirm numeric variable `v'
		if _rc {
			display as error "${macro_data}: column `v' is missing or not numeric"
			exit 198
		}
	}
	// Nominal wage growth is not an input: the engine compounds the two rates, as for GDP:
	// wage_growth = 100 x [(1 + cpi/100) x (1 + real_wage_growth/100) - 1]. A wage_growth column in the file is ignored.
	capture confirm variable wage_growth
	if _rc == 0 {
		noisily display as text "${macro_data}: the column wage_growth is ignored; wage growth = (1 + cpi) x (1 + real_wage_growth) - 1"
		drop wage_growth
	}
	generate double wage_growth = 100 * ((1 + cpi / 100) * (1 + real_wage_growth / 100) - 1)
	capture confirm variable anchor
	if _rc generate double anchor = 0
	replace anchor = 0 if missing(anchor)
	isid year
	sort year
	assert !missing(cpi, real_wage_growth)
	// Extend to the end of the projection with the last row's rates
	quietly summarize year, meanonly
	local macro_last_year = r(max)
	if `macro_last_year' < ${endyear} {
		local _n0 = _N
		quietly expand ${endyear} - `macro_last_year' + 1 in `_n0'
		quietly replace year = `macro_last_year' + (_n - `_n0') if _n > `_n0'
		quietly replace gdp_lcu_billions = . if _n > `_n0'
		sort year
		noisily display as text "${macro_data} ends in `macro_last_year': years to ${endyear} use its last growth rates"
	}
	// GDP: check the levels against the growth rates, and fill the missing levels from them
	generate double _gdp_fill = gdp_lcu_billions[_n - 1] * (1 + gdp_real_growth / 100) * (1 + cpi / 100) if _n > 1
	quietly count if !missing(gdp_lcu_billions, _gdp_fill) & abs(gdp_lcu_billions / _gdp_fill - 1) > 0.0005
	if r(N) > 0 {
		display as error "${macro_data}: GDP levels inconsistent with gdp_real_growth and cpi (more than 0.05%) in " r(N) " years; the levels are used"
		list year gdp_lcu_billions _gdp_fill gdp_real_growth cpi if !missing(gdp_lcu_billions, _gdp_fill) & abs(gdp_lcu_billions / _gdp_fill - 1) > 0.0005, noobs clean
	}
	drop _gdp_fill
	forvalues i = 2/`=_N' {
		if missing(gdp_lcu_billions[`i']) & !missing(gdp_lcu_billions[`i' - 1], gdp_real_growth[`i']) {
			quietly replace gdp_lcu_billions = gdp_lcu_billions[`i' - 1] * (1 + gdp_real_growth[`i'] / 100) * (1 + cpi[`i'] / 100) in `i'
		}
	}
	// Real GDP growth after the last year, for the charts: the rate of the last projection year
	quietly summarize gdp_real_growth if year == ${endyear}, meanonly
	global chart_gdp_real_growth = r(mean)
	prost_tempfile macro_database
	save ${macro_database}, replace
	export delimited year cpi real_wage_growth wage_growth gdp_real_growth gdp_lcu_billions anchor ///
		using "${outdir}/1_PROSTv2-${simname}-Macro-assumptions.csv", replace
	noisily display as text "Macro assumptions used by the run saved as 1_PROSTv2-${simname}-Macro-assumptions.csv"
	rename year year_merge
	prost_tempfile wage_growth_database
	save ${wage_growth_database}, replace
	quietly summarize year_merge, meanonly
	global wage_growth_max_year = r(max)		// Last year with wage growth data (for capping)
	//	MOZ: price index for the real (startyear prices) values of the chart data: cpi of the wage growth file (percent),
	//	the last year carried forward
	quietly summarize cpi if year_merge == ${wage_growth_max_year}, meanonly
	local _cpi_last = r(mean)
	global pidx_${startyear} = 1
	forvalues _y = `=${startyear} + 1'/${endyear} {
		quietly summarize cpi if year_merge == `_y', meanonly
		local _c = cond(r(N) > 0, r(mean), `_cpi_last')
		global pidx_`_y' = ${pidx_`=`_y' - 1'} * (1 + `_c' / 100)
	}
end
