*===================================================================================================
* PROSTv2 engine module: report/charts.do
* Purpose : Chart data and call of the charts script.
* Inputs  : output_charts, chart_*
* Outputs : Charts/<scenario>/
* Origin  : legacy engine lines 5330-5372, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_charts. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
************************************************************************
capture program drop prost_charts
program define prost_charts
//	OUTPUT CHARTS: save the chart data and build the charts and the Excel files
if ${output_charts} == 1 {
	local chartdir = "${charts_dir}/${simname}"
	capture mkdir "${charts_dir}"
	capture mkdir "`chartdir'"
	preserve
		clear
		foreach f of global chart_stock_files {
			append using "`f'"
		}
		save "`chartdir'/chart_stock.dta", replace
		clear
		foreach f of global chart_newret_files {
			append using "`f'"
		}
		save "`chartdir'/chart_newret.dta", replace
		clear
		foreach f of global chart_exit_files {
			append using "`f'"
		}
		save "`chartdir'/chart_exits.dta", replace
		// Price index of the run (startyear = 1), for real values in the charts
		clear
		set obs `=${endyear} - ${startyear} + 1'
		generate int year = ${startyear} + _n - 1
		generate double price_index = .
		forvalues _y = ${startyear}/${endyear} {
			replace price_index = ${pidx_`_y'} if year == `_y'
		}
		save "`chartdir'/chart_prices.dta", replace
	restore
	local chart_pp = min(${startyear}, ${db_policy_max_year})
	// Retirement age by year (year:age pairs) for the population age groups of the charts
	local chart_retages ""
	forvalues y = ${baseyear}/${endyear} {
		local yp = min(`y', ${db_policy_max_year})
		if "${db_retage_male_`yp'}" != "" local chart_retages "`chart_retages' `y':${db_retage_male_`yp'}"
	}
	// GDP and cpi of the charts: the macro assumptions as used by the run
	local chart_macro "${outdir}/1_PROSTv2-${simname}-Macro-assumptions.csv"
	local chart_gdpfile = cond(${gdp_shares} == 1, "`chart_macro'", "")
	do "${chart_script}" "${outdir}" "${simname}" "`chartdir'" "`chart_gdpfile'" "${chart_label_db}" "${chart_label_dc}" "${chart_years}" "${chart_gdp_real_growth}" "`chart_macro'" "${chart_currency}" "${db_pay_periods_`chart_pp'}" "${popdir}/${population_data}" "`chart_retages'"
}
end
