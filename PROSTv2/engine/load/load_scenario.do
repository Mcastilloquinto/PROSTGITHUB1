*===================================================================================================
* PROSTv2 engine module: load/load_scenario.do
* Purpose : Run settings and switches of the scenario -> global macros of the engine.
* Inputs  : `paramdir'/settings.csv (key, value, type), written by tools/prost_rules.py compile
*           from scenarios/<ISO3>/<name>.yaml and rules/<ISO3>/rules.yaml.
* Outputs : one global macro per key (names listed in tools/engine_tables.py, function settings),
*           plus the derived startyear, endyear and the input sub-folders.
* Replaces: the parameter block of the legacy script (lines 259-396). No value is set here.
* Program : prost_load_scenario. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_load_scenario
program define prost_load_scenario
	import delimited using "${paramdir}/settings.csv", clear varnames(1) stringcols(_all) encoding("utf-8")
	local _nset = _N
	forvalues _i = 1/`_nset' {
		local _k = key[`_i']
		local _v = value[`_i']
		local _t = type[`_i']
		if "`_t'" == "num" {
			global `_k' = `_v'
		}
		else {
			global `_k' "`_v'"
		}
	}
	clear

//	Derived from the settings
	global startyear = ${baseyear} + 1		// First year of the projection
	global endyear = ${baseyear} + ${horizon}	// Last year of the projection

//	Every input is named relative to the input folder of the scenario
	foreach _d in popdir mortdir lifedir affdir transdir wagegrowdir lifecycledir survdir {
		global `_d' "${indir}"
	}
end
