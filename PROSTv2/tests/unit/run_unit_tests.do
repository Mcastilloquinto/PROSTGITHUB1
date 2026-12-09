*===================================================================================================
* Unit tests of the pension blocks: stylised individuals with hand-calculated results.
*   do tests/unit/run_unit_tests.do "<PROSTv2 folder>"
* Each test file builds a few people, sets the rule values (global macros) the block reads, calls
* the block's program, and compares the result with a value worked out by hand in the comments.
* Every check prints PASS or FAIL; the run ends with an error if any check failed, and writes
* build/unit/unit_results.txt. No scenario, no input data and no random numbers are needed
* (the survivor test sets its own seed for the children's ages, which it does not check).
*===================================================================================================
	args root
	clear all
	// CORRECTION [Marola, 6 Dec 2026]: no global macro of an earlier run may leak into the tests. A model run leaves its
	// settings in memory (after TST_rate, tier2_on = 1 stopped test_funded_dc with "tier2 not found"). -macro drop _all-
	// also drops the local macros of this file, so the argument is carried across in a scalar, as in run_model.do.
	scalar __ut_root = "`root'"
	macro drop _all
	local root = scalar(__ut_root)
	scalar drop __ut_root
	set type float
	local E "`root'/engine"
	foreach f in programs/prost_tempfile programs/mata_functions programs/prost_survivors load/rules_db ///
		blocks/early_routes blocks/flat_component blocks/eligibility_db blocks/insured_condition_db blocks/accrual blocks/minimum_pension_db blocks/maximum_pension_db blocks/benefit_db ///
		blocks/expected_benefit_next_year blocks/reference_wage blocks/top_up_and_lump_sum blocks/threshold_indexation ///
		blocks/funded_dc blocks/disability blocks/wage_steps blocks/reference_wage_weeks blocks/survivors_dc pens/update_stock ///
		sim/mortality blocks/dc_guarantee blocks/second_tier blocks/non_contributory report/pensioner_inyear report/financing report/diagnostics ///
		setup/pensioners_in_affiliates sim/new_affiliates setup/no_hope_backlog blocks/db_account_at_award sim/retirement blocks/unclaimed_accounts blocks/coverage_targets {
		run "`E'/`f'.do"
	}
	// [Marola, 8 Dec 2026] CHANGE: sim/new_affiliates (prost_entry_within_population), setup/no_hope_backlog,
	// blocks/db_account_at_award and sim/retirement (prost_claim_without_service) added, with their tests below. Original list ended with setup/pensioners_in_affiliates
	// [Marola, 8 Dec 2026] CHANGE: blocks/unclaimed_accounts added to the list above, with test_unclaimed_accounts below
	// [Marola, 8 Dec 2026] CHANGE: blocks/coverage_targets added to the list above, with test_coverage_targets below
	include "`E'/constants.do"
	run "`root'/tests/unit/helpers.do"
	global unit_n    = 0
	global unit_fail = 0
	global unit_failed ""

	// Self-test of the harness: a wrong value must be counted as a failure, a right one must not
	global unit_test "harness"
	ut_check "self-test: 1 against 2 must fail" 1 2
	if $unit_fail != 1 {
		display as error "the unit-test harness does not detect a wrong value"
		exit 9
	}
	ut_check "self-test: 0.1 + 0.2 against 0.3 must pass" 0.1+0.2 0.3
	if $unit_fail != 1 {
		display as error "the unit-test harness rejects a right value"
		exit 9
	}
	display as text "(the FAIL line above is the self-test of the harness)"
	global unit_n    = 0
	global unit_fail = 0
	global unit_failed ""

	foreach t in eligibility_db accrual minimum_pension_db maximum_pension_db benefit_db expected_benefit_next_year ///
		reference_wage top_up_and_lump_sum grow to_currency survivors update_stock funded_dc albania_formula disability wage_steps reference_wage_weeks survivors_dc marola_options multipillar pension_report diagnostics insured_condition pensioners_in_affiliates entry_within_population no_hope_backlog db_account_at_award claim_without_service unclaimed_accounts coverage_targets {
		display as text _n "=== test_`t'"
		global unit_test "`t'"
		do "`root'/tests/unit/test_`t'.do"
	}
	display as text _n "UNIT TESTS: " $unit_n " checks, " $unit_fail " failed"
	capture mkdir "`root'/build"
	capture mkdir "`root'/build/unit"
	tempname fh
	file open `fh' using "`root'/build/unit/unit_results.txt", write replace
	file write `fh' "checks $unit_n" _n "failed $unit_fail" _n
	file write `fh' `"$unit_failed"' _n
	file close `fh'
	// CORRECTION [Marola, 6 Dec 2026]: erase the temporary folder of the tests (two tests start one), so a model run in the
	// same Stata session does not find it
	capture prost_tempfile_clean
	if $unit_fail > 0 {
		display as error "FAILED: $unit_failed"
		exit 9
	}
