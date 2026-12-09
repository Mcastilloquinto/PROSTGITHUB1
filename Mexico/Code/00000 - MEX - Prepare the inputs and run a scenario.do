/*******************************************************************************
Title:		Mexico: prepare the inputs of PROSTv2 and run a scenario (first: the 5-year test)
Author:		Marola Castillo, 2 Dec 2026

Before running: copy the content of the earlier Input folder (PROSTGITHUB1\Input, with its Defaults
subfolders) into Mexico\Inputs. Set the line "global PROST2_ROOT" below.

What it does, in order:
  0. Checks the folders and the input files; lists the missing ones and stops.
  1. Writes macro_assumptions_MEX.csv (the macro file the engine reads) from wage_growth_MEX.csv and
     Defaults\gdp\gdp_MEX.csv. Real wage growth is the column real_wage_growth of the workbook.
     (Duncan's tools\make_macro_file.py derives it from wage_growth and cpi instead: 1.94% a year in
     place of 2% at 3% inflation.)
  2. Runs Duncan's 00006 and 00007 (retirement model with correction 4) and 00004 (entry and exit
     models with the lifetime wage decile). Only their folder lines were changed.
  3. Runs Duncan's 00003 (wage steps from base-year wages; Python, through -shell-).
  4. Compiles the scenario (Python, through -shell-) and checks that it compiled.
  5. Runs the scenario (PROSTv2\run_model.do). Outputs: Mexico\Outputs.

Steps 1 to 3 are needed once (make_inputs = 1); after that, make_inputs = 0 compiles and runs only.
Needs: Stata 18 or later with gtools and ftools; Python 3 with pyyaml, jsonschema and pandas (command py).
*******************************************************************************/
	clear all
	set more off

	global PROST2_ROOT "C:\Users\WB542352\PROST2_Project-main"	// <- the folder that holds PROSTv2 and Mexico
	//local scenario_file "scenarios/MEX/test5.yaml"		// the scenario, inside PROSTv2
	//local scenario_name "MEX_test5"						// the line "name:" of that file
	
	//local scenario_file "scenarios/MEX/pia_tests/MEX_v2_rates_cons_pia_diag.yaml"
	//local scenario_name "MEX_v2_rates_cons_pia_diag"
	
	local scenario_file "scenarios/MEX/v10_tests/MEX_v10_diag.yaml"
local scenario_name "MEX_v10_diag"
local make_inputs = 0
	
	//local scenario_file "scenarios/MEX/baseline_diag.yaml"
	//local scenario_name "MEX_baseline_diag"
	//local make_inputs = 0

	local R "${PROST2_ROOT}"
	local I "`R'/Mexico/Inputs"
	local C "`R'/Mexico/Code"
	local P "`R'/PROSTv2"

********************************************************************************
//	0. FOLDERS AND INPUT FILES
	capture confirm file "`P'/run_model.do"
	if _rc {
		display as error "PROSTv2/run_model.do not found in `R': check the line global PROST2_ROOT"
		exit 601
	}
	foreach d in "`R'/Mexico/Outputs" "`I'/Defaults" "`I'/Defaults/transitions" "`I'/Defaults/retirement" ///
		"`I'/Defaults/lifecycle wages" "`P'/build" {
		capture mkdir "`d'"
	}

	local missing = 0
	foreach f in "synthetic_affiliates_1pct_sample_annualized.dta" "synthetic_pensioners_1pct_sample.dta" ///
		"Defaults/population/population_MEX.csv" "Defaults/mortality/mortality_MEX.csv" ///
		"Defaults/life-expectancy/life_expectancy_MEX.csv" "labor_market_assumptions.csv" ///
		"Defaults/lifecycle wages/lifecycle_wages_MEX_cage.ster" "Defaults/lifecycle wages/entrant_wages_MEX.csv" {
		capture confirm file "`I'/`f'"
		if _rc {
			display as error "missing in Mexico/Inputs: `f'"
			local missing = `missing' + 1
		}
	}
	if `make_inputs' == 1 {
		// read by steps 1 to 3 only
		foreach f in "wage_growth_MEX.csv" "annual_MEX.dta" "pensioners_MEX.dta" "001-Data Aggregates.dta" ///
			"Defaults/mortality_obs/mortality_obs_MEX.csv" {
			capture confirm file "`I'/`f'"
			if _rc {
				display as error "missing in Mexico/Inputs: `f'"
				local missing = `missing' + 1
			}
		}
	}
	// Affiliation rates: the scenario reads the file of the 10% sample. When only the file of the 1% sample
	// is there (the earlier runs of step09), it is copied under the name the scenario reads.
	local aff "Defaults/affiliation/affiliation_MEX_10_SYNTHETIC_DATA_10pct.csv"
	capture confirm file "`I'/`aff'"
	if _rc {
		capture confirm file "`I'/Defaults/affiliation/affiliation_MEX_10_SYNTHETIC_DATA_1pct.csv"
		if _rc == 0 {
			copy "`I'/Defaults/affiliation/affiliation_MEX_10_SYNTHETIC_DATA_1pct.csv" "`I'/`aff'"
			display as text "NOTE: affiliation rates of the 1% sample copied as `aff'"
		}
		else {
			display as error "missing in Mexico/Inputs: `aff'"
			local missing = `missing' + 1
		}
	}
	if `missing' > 0 {
		display as error "`missing' input file(s) missing: copy them into Mexico/Inputs and run again"
		exit 601
	}
	display as result "0. Input files: all there"

	if `make_inputs' == 1 {
********************************************************************************
//	1. MACRO ASSUMPTIONS FILE
		import delimited "`I'/wage_growth_MEX.csv", clear varnames(1)
		capture confirm variable real_wage_growth
		if _rc {
			// a file with wage_growth and cpi only: real growth derived as in Duncan's make_macro_file.py
			generate double real_wage_growth = 100 * ((1 + wage_growth / 100) / (1 + cpi / 100) - 1)
			display as text "NOTE: wage_growth_MEX.csv has no column real_wage_growth: derived from wage_growth and cpi"
		}
		foreach v in year cpi real_wage_growth {
			confirm numeric variable `v'
		}
		capture confirm variable anchor
		if _rc generate double anchor = 0
		keep year cpi real_wage_growth anchor
		tempfile wg
		save `wg'
		capture confirm file "`I'/Defaults/gdp/gdp_MEX.csv"
		if _rc == 0 {
			import delimited "`I'/Defaults/gdp/gdp_MEX.csv", clear varnames(1)
			keep year gdp
			merge 1:1 year using `wg', nogenerate
		}
		else {
			use `wg', clear
			generate double gdp = .
			display as text "NOTE: no Defaults/gdp/gdp_MEX.csv: the results as a share of GDP will be empty"
		}
		keep if !missing(cpi, real_wage_growth)
		sort year
		generate double gdp_lcu_billions = gdp / 1e9
		generate double gdp_real_growth = 100 * (gdp_lcu_billions / gdp_lcu_billions[_n - 1] / (1 + cpi / 100) - 1) ///
			if year == year[_n - 1] + 1
		replace anchor = 0 if missing(anchor)
		generate str3 iso3 = "MEX"
		keep iso3 year cpi real_wage_growth gdp_real_growth gdp_lcu_billions anchor
		order iso3 year cpi real_wage_growth gdp_real_growth gdp_lcu_billions anchor
		export delimited using "`I'/macro_assumptions_MEX.csv", replace
		display as result "1. macro_assumptions_MEX.csv written (" _N " years)"

********************************************************************************
//	2. DUNCAN'S STATA PRE-PROCESSING (retirement with correction 4; entry and exit with the lifetime decile)
		foreach f in "Defaults/transitions/retirement_model_MEX_ANNUAL_DATA_VERY_LOW_AGE_ONLY_C4.ster" ///
			"Defaults/transitions/job_entry_model_MEX_10_LIFETIME_DECILE.ster" ///
			"Defaults/transitions/job_exit_model_MEX_10_LIFETIME_DECILE.ster" {
			capture erase "`I'/`f'"
		}
		do "`C'/00006 - MEX - Retirement database with the engine's eligibility rule (correction 4).do"
		do "`C'/00007 - MEX - Retirement model with the engine's eligibility rule (correction 4).do"
		do "`C'/00004 - MEX - Estimate job entry and exit models (lifetime decile).do"
		foreach f in "Defaults/transitions/retirement_model_MEX_ANNUAL_DATA_VERY_LOW_AGE_ONLY_C4.ster" ///
			"Defaults/transitions/job_entry_model_MEX_10_LIFETIME_DECILE.ster" ///
			"Defaults/transitions/job_exit_model_MEX_10_LIFETIME_DECILE.ster" {
			confirm file "`I'/`f'"
		}
		display as result "2. Retirement, entry and exit models written"

********************************************************************************
//	3. DUNCAN'S PYTHON PRE-PROCESSING (wage steps from base-year wages)
		local steps "`I'/Defaults/lifecycle wages/wage_steps_MEX_cross.csv"
		capture erase "`steps'"
		quietly cd "`P'"
		shell py "`C'/00003 - MEX - Wage steps by lifetime decile (base-year wages).py" > "`P'/build/python_00003.log" 2>&1
		type "`P'/build/python_00003.log"
		capture confirm file "`steps'"
		if _rc {
			display as error "00003 did not write wage_steps_MEX_cross.csv: see the messages above"
			exit 601
		}
		display as result "3. Wage steps written"
	}

********************************************************************************
//	4. COMPILE THE SCENARIO
	quietly cd "`P'"
	capture erase "`P'/build/params/`scenario_name'/settings.csv"
	shell py tools/prost_rules.py compile `scenario_file' > "`P'/build/compile_`scenario_name'.log" 2>&1
	type "`P'/build/compile_`scenario_name'.log"
	capture confirm file "`P'/build/params/`scenario_name'/settings.csv"
	if _rc {
		display as error "The scenario did not compile: see the messages above"
		exit 601
	}
	display as result "4. Scenario `scenario_name' compiled"

********************************************************************************
//	5. RUN
	do "`P'/run_model.do" "`P'" "`scenario_name'"
