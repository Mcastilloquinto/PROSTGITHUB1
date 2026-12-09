/*==============================================================================
	00017 - MEX - Add GDP to the macro assumptions
	Marola, 8 Dec 2026

	PURPOSE
	Fills the two GDP columns of the macro assumptions file (gdp_real_growth, gdp_lcu_billions), so that the
	Financing report gives shares of GDP (scenario key macro.gdp_shares: true; engine/report/financing.do). Every
	other column of the file stays as it is.

	WHY
	macro_assumptions_MEX.csv was built from wage_growth_MEX.csv with no GDP file, so every Mexico run had
	gdp_shares: false and the GDP columns of Financing.csv were empty (review of run v6, 8 Dec 2026). Decision of
	Marola (8 Dec 2026): GDP from public sources, in the one file of macro assumptions.

	SOURCE (Mexico/Inputs/Defaults/gdp/gdp_MEX.csv, column source)
	2024 level: INEGI, national accounts 2024, GDP at market prices 33,506,847 million current pesos.
	Real growth 2025-2031: IMF, World Economic Outlook October 2026 (0.5, 1.5, 1.8, 2.2, 2.1, 2.1, 2.1 percent).
	After 2031: 2.0 percent a year to the end of the file (default of the generic pipeline after the WEO horizon).

	HOW THE ENGINE USES IT (engine/load/wage_growth.do)
	Only the 2024 level is given. The engine fills each later year as
	GDP(t) = GDP(t - 1) x (1 + gdp_real_growth(t) / 100) x (1 + cpi(t) / 100), with the cpi of this same file, so
	nominal GDP moves with the prices of the run. Years after the last row of the file take the rates of that row.

	FOR ANOTHER COUNTRY
	Change country and the folder names below, and write Defaults/gdp/gdp_<ISO3>.csv with the columns year,
	gdp_lcu_billions (one year at least), gdp_real_growth (percent) and source. The last growth rate of the GDP file
	is kept for the later years of the macro file.

	OUTPUT
	Mexico/Inputs/macro_assumptions_MEX.csv with the GDP columns filled. The first time, a copy of the file as it was
	is kept as macro_assumptions_MEX_before_gdp.csv.
==============================================================================*/

	clear all
	set more off

	local rootdir   "C:/Users/WB542352/PROST2_Project-main"
	local country   "MEX"
	local indir     "`rootdir'/Mexico/Inputs"
	local gdpfile   "`indir'/Defaults/gdp/gdp_`country'.csv"
	local macrofile "`indir'/macro_assumptions_`country'.csv"
	local backup    "`indir'/macro_assumptions_`country'_before_gdp.csv"

	* 1. GDP assumptions: the level(s) and the real growth by year
	import delimited using "`gdpfile'", clear varnames(1) asdouble
	keep year gdp_lcu_billions gdp_real_growth
	isid year
	rename gdp_lcu_billions new_gdp_level
	rename gdp_real_growth  new_gdp_growth
	quietly count if !missing(new_gdp_level)
	assert r(N) >= 1
	quietly summarize year, meanonly
	local gdp_last = r(max)
	quietly summarize new_gdp_growth if year == `gdp_last', meanonly
	local g_last = r(mean)
	assert !missing(`g_last')
	quietly summarize year if !missing(new_gdp_level), meanonly
	local first_level = r(min)
	tempfile gdp
	quietly save `gdp'

	* 2. Macro file: copy kept once, then the two GDP columns replaced
	capture confirm file "`backup'"
	if _rc copy "`macrofile'" "`backup'"
	import delimited using "`macrofile'", clear varnames(1) asdouble
	foreach v in year cpi real_wage_growth {
		confirm numeric variable `v'
	}
	isid year
	* Columns that came in empty may not be numeric: rebuild them
	foreach v in gdp_real_growth gdp_lcu_billions {
		capture confirm numeric variable `v'
		if _rc {
			capture drop `v'
			generate double `v' = .
		}
	}
	quietly count if year == `first_level'
	assert r(N) == 1
	merge 1:1 year using `gdp', keep(1 3) nogenerate
	replace gdp_lcu_billions = new_gdp_level
	replace gdp_real_growth  = new_gdp_growth
	replace gdp_real_growth  = `g_last' if year > `gdp_last'
	drop new_gdp_level new_gdp_growth

	* 3. Check: GDP as the engine fills it, a few years
	sort year
	generate double gdp_check = gdp_lcu_billions
	quietly replace gdp_check = gdp_check[_n - 1] * (1 + gdp_real_growth / 100) * (1 + cpi / 100) ///
		if missing(gdp_check) & year > `first_level'
	list year cpi gdp_real_growth gdp_lcu_billions gdp_check ///
		if inlist(year, 2024, 2025, 2026, 2027, 2031, 2032, 2050, 2075, 2100), noobs clean
	drop gdp_check

	* 4. Save (same columns and order as tools/make_macro_file.py, then any other column)
	local first ""
	foreach v in iso3 year cpi real_wage_growth gdp_real_growth gdp_lcu_billions anchor {
		capture confirm variable `v'
		if !_rc local first "`first' `v'"
	}
	order `first'
	export delimited using "`macrofile'", replace
	display as result "Written: `macrofile' (GDP of `first_level' and real growth to `gdp_last', then `g_last'% a year)"
