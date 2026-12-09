/*******************************************************************************
Title:		Mexico: run the unit tests and every scenario of 6 Dec 2026, one after the other
Author:		Marola Castillo, 6 Dec 2026

What it does, in order:
  1. Unit tests of the engine (PROSTv2\tests\unit\run_unit_tests.do). If a check fails, nothing else runs.
  2. Compiles and runs each scenario of the list below, as steps 4 and 5 of 00000 with make_inputs = 0
     (the inputs of steps 1 to 3 must already be in Mexico\Inputs). A scenario that stops does not stop
     the others.
  3. Writes Mexico\Outputs\run_all_MEX_summary.txt: each step, its result and its minutes.
  4. Puts the yearly tables of every run (Financing, Affiliate Totals, Pensioner Totals and Breakdowns,
     Timing) and the summary in one file to send: Mexico\Outputs\MEX_all_runs_tables.zip.
     No person-level file (Affiliates-..., Pensioners-...) and no Affiliate Breakdowns go in it.

Time: about 90 minutes (MEX_baseline, 80 years, about 62).
Needs: the same as 00000 (Stata 18 or later with gtools and ftools; Python 3 through the command py).
*******************************************************************************/
	clear all
	set more off

	global PROST2_ROOT "C:\Users\WB542352\PROST2_Project-main"	// <- the folder that holds PROSTv2 and Mexico

	// The scenarios: the file inside PROSTv2 and its name (the line "name:" of the file), in the same order
	local files "scenarios/MEX/test5b.yaml scenarios/MEX/multipillar_tests/MEX_bienestar.yaml scenarios/MEX/multipillar_tests/TST_bands.yaml scenarios/MEX/multipillar_tests/TST_rate.yaml scenarios/MEX/multipillar_tests/TST_below.yaml scenarios/MEX/baseline.yaml"
	local names "MEX_test5b MEX_bienestar TST_bands TST_rate TST_below MEX_baseline"

	// Only local macros from here on: the unit tests and every run drop the global macros (macro drop _all)
	// and close the open files (clear all), so the summary is opened and closed at each write.
	local R "${PROST2_ROOT}"
	local P "`R'/PROSTv2"
	local O "`R'/Mexico/Outputs"
	local S "`O'/run_all_MEX_summary.txt"
	capture confirm file "`P'/run_model.do"
	if _rc {
		display as error "PROSTv2/run_model.do not found in `R': check the line global PROST2_ROOT"
		exit 601
	}
	capture mkdir "`O'"
	tempname sf
	file open `sf' using "`S'", write replace
	file write `sf' "Mexico: all runs, started `c(current_date)' `c(current_time)'" _n
	file close `sf'

********************************************************************************
//	1. UNIT TESTS
	local t0 = clock("`c(current_date)' `c(current_time)'", "DMYhms")
	capture noisily do "`P'/tests/unit/run_unit_tests.do" "`P'"
	local rc = _rc
	if `rc' == 1 exit 1					// Break pressed: stop here
	local mins = round((clock("`c(current_date)' `c(current_time)'", "DMYhms") - `t0') / 60000, 0.1)
	local res = cond(`rc' == 0, "passed", "FAILED (r(`rc')): see the FAIL lines; no scenario was run")
	file open `sf' using "`S'", write append
	file write `sf' "unit tests: `res', `mins' minutes" _n
	file close `sf'
	if `rc' {
		display as error "Unit tests failed: see the FAIL lines above. No scenario was run."
		exit 9
	}
	display as result "=== unit tests passed (`mins' minutes)"

********************************************************************************
//	2. THE SCENARIOS (steps 4 and 5 of 00000)
	local n : word count `names'
	local nfail = 0
	forvalues i = 1/`n' {
		local f : word `i' of `files'
		local s : word `i' of `names'
		local t0 = clock("`c(current_date)' `c(current_time)'", "DMYhms")
		display as result _n "=== `i' of `n': `s' (`f')"
		quietly cd "`P'"
		capture erase "`P'/build/params/`s'/settings.csv"
		shell py tools/prost_rules.py compile `f' > "`P'/build/compile_`s'.log" 2>&1
		capture confirm file "`P'/build/params/`s'/settings.csv"
		if _rc {
			type "`P'/build/compile_`s'.log"
			local rc = 601
			local res "DID NOT COMPILE: see PROSTv2/build/compile_`s'.log"
		}
		else {
			capture noisily do "`P'/run_model.do" "`P'" "`s'"
			local rc = _rc
			if `rc' == 1 exit 1			// Break pressed: stop here
			local res = cond(`rc' == 0, "ran", "STOPPED WITH ERROR r(`rc')")
		}
		if `rc' local ++nfail
		local mins = round((clock("`c(current_date)' `c(current_time)'", "DMYhms") - `t0') / 60000, 0.1)
		file open `sf' using "`S'", write append
		file write `sf' "`s': `res', `mins' minutes" _n
		file close `sf'
		display as result "=== `s': `res' (`mins' minutes)"
	}

********************************************************************************
//	3. SUMMARY AND THE FILE TO SEND
	file open `sf' using "`S'", write append
	file write `sf' "finished `c(current_date)' `c(current_time)': `nfail' of `n' scenarios did not run to the end" _n
	file close `sf'

	quietly cd "`O'"
	local zl ""
	foreach s of local names {
		foreach k in Financing.csv Inyear-Affiliate-Reporting-Totals.csv Inyear-Pensioner-Reporting-Totals.csv ///
			Inyear-Pensioner-Reporting-Breakdowns.csv Timing-Profile.txt {
			capture confirm file "1_PROSTv2-`s'-`k'"
			if _rc == 0 local zl `"`zl' "1_PROSTv2-`s'-`k'""'
		}
	}
	local zl `"`zl' "run_all_MEX_summary.txt""'
	capture erase "MEX_all_runs_tables.zip"
	zipfile `zl', saving("MEX_all_runs_tables.zip", replace)

	display as result _n "=== Summary (Mexico/Outputs/run_all_MEX_summary.txt):"
	type "`S'"
	display as result "File to send: Mexico/Outputs/MEX_all_runs_tables.zip"
	quietly cd "`P'"
