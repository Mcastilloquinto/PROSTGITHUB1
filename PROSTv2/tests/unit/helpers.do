*===================================================================================================
* Helpers of the unit tests.
*   ut_people <n> <variables>      : a new dataset of n people; every listed variable is missing
*   ut_check <label> <actual> <expected> [tolerance]
*                                  : actual and expected are expressions WITHOUT blanks, e.g.
*                                    ut_check "P1 rate" db_replacement_rate[1] 20/35
*                                    They must agree within a relative tolerance (default 1e-6:
*                                    the engine stores single precision). "." = missing expected.
*===================================================================================================
capture program drop ut_people
program define ut_people
	gettoken n 0 : 0
	clear
	quietly set obs `n'
	foreach v of local 0 {
		quietly generate double `v' = .
	}
end

capture program drop ut_check
program define ut_check
	args label actual expected tol
	if "`tol'" == "" local tol 1e-6
	global unit_n = $unit_n + 1
	local a = `actual'
	local e = `expected'
	local ok = (missing(`a') & missing(`e')) | (!missing(`a') & !missing(`e') & abs(`a' - `e') <= `tol' * max(1, abs(`e')))
	if `ok' {
		noisily display as text "  PASS  `label': " %14.6f `a'
	}
	else {
		noisily display as error "  FAIL  `label': got " %14.6f `a' ", expected " %14.6f `e'
		global unit_fail = $unit_fail + 1
		global unit_failed "$unit_failed [$unit_test: `label']"
	}
end
