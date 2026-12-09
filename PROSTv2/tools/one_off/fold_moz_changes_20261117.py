"""One-off (17 Nov 2026): fold into the engine the changes made to
Mozambique/1 - PROSTv2 - Build projection database - MOZ.do after it was frozen on 16 Nov 2026
(diff of the frozen copy in legacy/ against the script of 16 Nov 16:27):
  1. one macro-assumptions file (cpi, real wage growth, GDP, anchor) instead of the wage-growth and
     GDP files; nominal wage growth is compounded; a copy of what the run used is saved;
  2. closed workforce: two more rules (wap_share, pop_growth_mult) and a log line per year;
  3. wage decile at retirement: rank-based when fewer than 10 people retire in a year;
  4. GDP shares switch; the charts script receives the saved macro file.
The two-file form is kept (Mexico and the golden baselines use it): it applies when the scenario
gives no macro file. Each replacement must match exactly once. Audit trail only.
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def patch(path, pairs):
    p = ROOT / path
    raw = p.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    s = raw.replace("\r\n", "\n")
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit(f"{path}: expected exactly one match, found {s.count(old)}:\n{old[:100]}")
        s = s.replace(old, new)
    if crlf:
        s = s.replace("\n", "\r\n")
    p.write_bytes(s.encode("utf-8"))
    print("patched", path)


# ------------------------------------------------------------------ 1. macro assumptions
patch("engine/load/wage_growth.do", [
    ("""\
	cd "${wagegrowdir}"
	import delimited "${wage_grow_data}", clear
	rename year year_merge
""", """\
	cd "${wagegrowdir}"
	if "${macro_data}" == "" {
		// Two-file form: wage_grow_data (year, wage_growth, cpi, anchor; percent a year); GDP comes from gdp_fin_data
		import delimited "${wage_grow_data}", clear
	}
	else {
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
	}
	rename year year_merge
"""),
    ("* Inputs  : wage_grow_data\n", "* Inputs  : macro_data (one file of macro assumptions) or, if it is empty, wage_grow_data\n"),
    ("* Outputs : tempfile wage_growth_database; wage_growth_max_year; pidx_<year>\n",
     "* Outputs : tempfile wage_growth_database; wage_growth_max_year; pidx_<year>; with macro_data also macro_database,\n"
     "*           chart_gdp_real_growth and the file <outdir>/1_PROSTv2-<simname>-Macro-assumptions.csv\n"),
])
patch("engine/load/indexation_series.do", [
    ("""\
	cd "${wagegrowdir}"
	import delimited "${wage_grow_data}", clear
	rename year year_merge
	capture confirm variable anchor
	if _rc generate double anchor = 0
	replace anchor = 0 if missing(anchor)
	generate double pindex_inflation = cpi
	generate double pindex_realwage  = wage_growth - cpi
""", """\
	if "${macro_data}" == "" {
		// Two-file form: real wage growth = wage_growth - cpi
		cd "${wagegrowdir}"
		import delimited "${wage_grow_data}", clear
		rename year year_merge
		capture confirm variable anchor
		if _rc generate double anchor = 0
		replace anchor = 0 if missing(anchor)
		generate double pindex_inflation = cpi
		generate double pindex_realwage  = wage_growth - cpi
	}
	else {
		// Macro file: real wage growth is the input rate (nominal wage growth compounds cpi and real growth)
		use ${macro_database}, clear
		rename year year_merge
		generate double pindex_inflation = cpi
		generate double pindex_realwage  = real_wage_growth
	}
"""),
])

# ------------------------------------------------------------------ 2. workforce rules
patch("engine/load/labour_market.do", [
    ("""\
		foreach v in workforce_growth target_headcount replacement_ratio {
			capture confirm variable `v'
			if _rc generate double `v' = .
		}
		global wf_growth_last = 0
""", """\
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
"""),
    ("""\
			global wf_ratio_`yr' = r(mean)
			if r(N) == 0 global wf_ratio_`yr' = .
		}
""", """\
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
"""),
])
patch("engine/sim/new_affiliates.do", [
    ("""\
			local wf_exits = max(${wf_after_hires_last} - `wf_stock', 0)	// Retirements and deaths during last year
			if !missing(${wf_target_`yr'}) {
				global wf_level = ${wf_target_`yr'}
			}
			else if !missing(${wf_ratio_`yr'}) {
				global wf_level = `wf_stock' + ${wf_ratio_`yr'} * `wf_exits'
			}
			else {
				global wf_level = ${wf_level} * (1 + ${wf_growth_`yr'} / 100)
			}
""", """\
			if `yr' == ${startyear} {
				noisily display as text "Closed workforce: base-year workforce = " %12.0fc `wf_stock' " = " %6.3f 100 * `wf_stock' / ${wf_wap_pop_base} ///
					"% of the working-age population (the wap_share that keeps it constant)"
			}
			local wf_exits = max(${wf_after_hires_last} - `wf_stock', 0)	// Retirements and deaths during last year
			// The first rule given for the year: target_headcount, wap_share, replacement_ratio, pop_growth_mult, workforce_growth
			if !missing(${wf_target_`yr'}) {
				global wf_level = ${wf_target_`yr'}
				local wf_rule  = "target_headcount"
			}
			else if !missing(${wf_wap_`yr'}) {
				global wf_level = ${wf_wap_`yr'} / 100 * ${wf_wapn_`yr'}
				local wf_rule  = "wap_share " + string(${wf_wap_`yr'}, "%6.3f") + "% of " + string(${wf_wapn_`yr'}, "%12.0fc")
			}
			else if !missing(${wf_ratio_`yr'}) {
				global wf_level = `wf_stock' + ${wf_ratio_`yr'} * `wf_exits'
				local wf_rule  = "replacement_ratio"
			}
			else if !missing(${wf_popm_`yr'}) {
				global wf_level = ${wf_level} * (1 + ${wf_popm_`yr'} * ${wf_popg_`yr'} / 100)
				local wf_rule  = "pop_growth_mult " + string(${wf_popm_`yr'}, "%5.2f") + " x population growth " + string(${wf_popg_`yr'}, "%5.2f") + "%"
			}
			else {
				global wf_level = ${wf_level} * (1 + ${wf_growth_`yr'} / 100)
				local wf_rule  = "workforce_growth " + string(${wf_growth_`yr'}, "%5.2f") + "%"
			}
			noisily display as text "Closed workforce `yr': target = " %12.0fc ${wf_level} " (`wf_rule')"
"""),
])

# ------------------------------------------------------------------ 3. wage decile at retirement
patch("engine/sim/retirees_to_pensioners.do", [
    ("""\
			xtile wage_decile_ret = wage_ref, nq(10)
""", """\
			// With fewer than 10 new retirees (small samples, e.g. 1%), xtile fails: use the rank instead
			quietly count if !missing(wage_ref)
			local _n_ret = r(N)
			if `_n_ret' >= 10 xtile wage_decile_ret = wage_ref, nq(10)
			else {
				tempvar _rk_ret
				quietly egen double `_rk_ret' = rank(wage_ref) if !missing(wage_ref), track
				generate byte wage_decile_ret = ceil(10 * `_rk_ret' / `_n_ret') if !missing(wage_ref)
				drop `_rk_ret'
			}
"""),
])

# ------------------------------------------------------------------ 4. GDP shares and charts
patch("engine/report/financing.do", [
    ("""\
		capture confirm file "${indir}/${gdp_fin_data}"
		if _rc == 0 & "${gdp_fin_data}" != "" {
			import delimited "${indir}/${gdp_fin_data}", clear
			keep year gdp_lcu_billions
			merge 1:1 year using ${fin_tmp}, keep(2 3) nogenerate
		}
""", """\
		// GDP: of the macro file when the scenario has one and asks for GDP shares (gdp_shares); else of the GDP file, if any
		local gdp_src = 0
		if "${macro_data}" != "" & ${gdp_shares} == 1 local gdp_src = 2
		if "${macro_data}" == "" {
			capture confirm file "${indir}/${gdp_fin_data}"
			if _rc == 0 & "${gdp_fin_data}" != "" local gdp_src = 1
		}
		if `gdp_src' == 1 {
			import delimited "${indir}/${gdp_fin_data}", clear
			keep year gdp_lcu_billions
			merge 1:1 year using ${fin_tmp}, keep(2 3) nogenerate
		}
		else if `gdp_src' == 2 {
			use year gdp_lcu_billions using ${macro_database}, clear
			merge 1:1 year using ${fin_tmp}, keep(2 3) nogenerate
		}
"""),
])
patch("engine/report/charts.do", [
    ("""\
	do "${chart_script}" "${outdir}" "${simname}" "`chartdir'" "${indir}/${gdp_data}" """, """\
	// GDP and cpi of the charts: the macro assumptions as used by the run when the scenario has a macro file
	local chart_gdpfile "${indir}/${gdp_data}"
	local chart_macro   "${wagegrowdir}/${wage_grow_data}"
	if "${macro_data}" != "" {
		local chart_macro "${outdir}/1_PROSTv2-${simname}-Macro-assumptions.csv"
		local chart_gdpfile = cond(${gdp_shares} == 1, "`chart_macro'", "")
	}
	do "${chart_script}" "${outdir}" "${simname}" "`chartdir'" "`chart_gdpfile'" """),
    (""""${chart_gdp_real_growth}" "${wagegrowdir}/${wage_grow_data}" """, """"${chart_gdp_real_growth}" "`chart_macro'" """),
])

# ------------------------------------------------------------------ compiler and schema
patch("tools/engine_tables.py", [
    ("""("wage_grow_data", mac["wage_growth_file"], "str"),""",
     """("wage_grow_data", mac.get("wage_growth_file") or "", "str"),
        ("macro_data", mac.get("macro_file") or "", "str"), ("gdp_shares", int(mac.get("gdp_shares", True)), "num"),"""),
])
patch("schema/scenario.schema.json", [
    ("""      "type": "object", "additionalProperties": false, "required": ["wage_growth_file"],
      "properties": {
        "wage_growth_file": { "$ref": "#/$defs/file" },""",
     """      "type": "object", "additionalProperties": false,
      "description": "Either macro_file (one file: year, cpi, real_wage_growth, gdp_real_growth, gdp_lcu_billions, anchor; nominal wage growth is compounded by the engine) or wage_growth_file (year, wage_growth, cpi, anchor) with an optional gdp_file.",
      "oneOf": [ { "required": ["macro_file"], "not": { "anyOf": [ { "required": ["wage_growth_file"] }, { "required": ["gdp_file"] } ] } },
                 { "required": ["wage_growth_file"], "not": { "required": ["macro_file"] } } ],
      "properties": {
        "macro_file": { "$ref": "#/$defs/file" },
        "gdp_shares": { "type": "boolean", "description": "With macro_file: report financing and charts as shares of its GDP (default true)" },
        "wage_growth_file": { "$ref": "#/$defs/file" },"""),
])
print("done")
