*===================================================================================================
* PROSTv2 - run one scenario
*
*   do run_model.do "<PROSTv2 folder>" "<scenario name>"
*
* Before running, compile the scenario (this validates the YAML and writes the parameter tables):
*   python tools/prost_rules.py compile scenarios/<ISO3>/<file>.yaml
*
* This file only orchestrates. Every rule and assumption comes from build/params/<scenario>/,
* compiled from rules/<ISO3>/rules.yaml and scenarios/<ISO3>/<file>.yaml. Do not set values here.
*
* Each module of engine/ is a Stata program (prost_<file name>); the modules of the yearly loops
* take the year as their argument. A program cannot see the local macros of another, so the state
* they share - the year-indexed parameters, the running values, the names of the temporary files -
* is held in GLOBAL macros (${name}); what a module only needs itself is a local macro (`name').
* All global macros are dropped at the start of a run.
*
* The order of the calls is the order of the random draws: moving a call changes every number
* after it.
*
* Requires: gtools and ftools (ssc install gtools; ssc install ftools). Written for StataNow 19.5.
* Status variable: 1 = alive and affiliated, 2 = retired, 3 = disabled, 4 = widowed, 99 = dead.
*===================================================================================================
	args root scenario
	if "`root'" == "" | "`scenario'" == "" {
		display as error "usage: do run_model.do <PROSTv2 folder> <scenario name>"
		exit 198
	}

//	INITIALIZATION
	clear all
	// No global macro of an earlier run may leak into this one. -macro drop _all- keeps Stata's own S_* macros
	// but also drops the local macros of this file, so the two arguments are carried across in scalars.
	scalar __prost_root     = "`root'"
	scalar __prost_scenario = "`scenario'"
	macro drop _all
	local root     = scalar(__prost_root)
	local scenario = scalar(__prost_scenario)
	scalar drop __prost_root __prost_scenario
	pause on
	set trace off
	timer on 1

	global paramdir "`root'/build/params/`scenario'"
	capture confirm file "${paramdir}/settings.csv"
	if _rc {
		display as error "${paramdir}/settings.csv not found: compile the scenario first (python tools/prost_rules.py compile ...)"
		exit 601
	}
	local E "`root'/engine"

//	Define the programs of the engine (one per module file)
	foreach f in programs/prost_tempfile programs/mata_functions programs/prost_survivors ///
		load/load_scenario load/presample_check load/population load/new_affiliate_pool load/wage_growth ///
		load/pensioners load/mortality_life_expectancy load/labour_market load/models_and_tables ///
		load/lifecycle_model load/indexation_series load/reporting_setup load/rules_dc load/rules_db ///
		setup/baseyear_affiliates setup/pensioners_in_affiliates setup/no_hope_backlog setup/baseyear_pensioners ///
		blocks/year_params_dc blocks/no_dc blocks/year_params_db blocks/survivors_of_active_members blocks/disability blocks/wage_steps blocks/reference_wage_weeks blocks/survivors_dc ///
		blocks/funded_dc blocks/reference_wage blocks/early_routes blocks/flat_component blocks/eligibility_db blocks/insured_condition_db blocks/accrual blocks/minimum_pension_db ///
		blocks/maximum_pension_db blocks/benefit_db blocks/expected_benefit_next_year ///
		blocks/threshold_indexation blocks/option_right blocks/top_up_and_lump_sum blocks/db_account_at_award blocks/unclaimed_accounts blocks/indexation_in_payment blocks/dc_guarantee blocks/employment_targets blocks/coverage_targets ///
		blocks/second_tier blocks/non_contributory ///
		sim/new_affiliates sim/roll_forward sim/age_and_eligibility_gaps sim/mortality ///
		sim/labour_market_and_wages sim/annual_reference_values sim/retirement sim/retirees_to_pensioners ///
		pens/year_params pens/append_new_pensions pens/mortality_and_survivors pens/update_stock ///
		report/affiliate_inyear report/affiliate_export report/pensioner_inyear report/financing ///
		report/exports report/charts report/timing report/diagnostics {
		run "`E'/`f'.do"
	}
	prost_tempfile_start

//	Scenario settings (seed, folders, files, switches)
	prost_load_scenario
	// Engine constants (numerical safeguards, unit conversions): the only place they are set
	include "`E'/constants.do"
	capture mkdir "${outdir}"

// 	Seed of the random-number generator (from the scenario)
	set seed ${seed}

//	SPEED SETTINGS
	// Uses float variables rather than double - less space than double (increases speed)
	set type float
	// Ensure that all processores are being used
	local max_processors = c(processors_max)
	set processors `max_processors'

//	Years of the projection, as local macros: in a do-file a loop header cannot contain ${name}
//	(Stata takes its brace for the brace that opens the loop)
	local first_year = ${startyear}
	local last_year  = ${endyear}

//	Starting state of the engine (not parameters)
	global dc_thr_scale_er  = 1		// Running scale of the wage-band limits (1 = as in the tables)
	global dc_thr_scale_ee  = 1
	global dc_thr_scale_gov = 1
	global db_thr_scale     = 1

********************************************************************************
//	LOAD: data, assumptions and rules
	prost_presample_check
	prost_population
	prost_new_affiliate_pool
	prost_wage_growth
	prost_pensioners
	prost_mortality_life_expectancy
	prost_labour_market
	prost_models_and_tables
	prost_lifecycle_model
	prost_indexation_series
	prost_reporting_setup
	prost_diag_setup				// [Marola, 6 Dec 2026] intermediate tables (run.outputs.diagnostics; nothing when off)
	// A country with no funded DC scheme (has_dc = 0) has no DC tables and skips the DC stages
	if ${has_dc} == 1 prost_rules_dc
	if ${has_dc} == 0 prost_no_dc_setup
	prost_rules_db
	prost_load_disability			// disability block of the DB scheme (nothing when it is off)
	prost_load_dc_survivors			// survivors of DC members who die in service (nothing when off)
	prost_dc_report_setup			// dc_* columns of Financing.csv (only with a funded DC scheme)
	// Multi-pillar [Marola, 6 Dec 2026]: second pillar paid together with the first (blocks/second_tier.do) and
	// non-contributory pension (blocks/non_contributory.do). Each program exits at once when its rule is not used.
	prost_load_second_tier
	prost_load_non_contributory

********************************************************************************
//	SET UP the base-year affiliates
	prost_baseyear_affiliates
	prost_rw2_setup					// second reference wage from the base file (H15; nothing when off)
	prost_second_tier_setup			// members of the second pillar (nothing when off)

********************************************************************************
//	SIMULATE the affiliates, year by year
timer off 3
	forvalues yr = `first_year'/`last_year' {

		// Save the last row of the dataset for later (when adding new ID numbers)
		global last_row = _N

		// Record the previous year
		global lastyear = `yr' - 1

		if ${has_dc} == 1 prost_year_params_dc `yr'
		prost_second_tier_year            `yr'	// wage level where the second pillar's base starts (nothing when off)
		prost_year_params_db              `yr'
		prost_new_affiliates              `yr'
		prost_second_tier_entrants        `yr'	// new affiliates: members of the second pillar (nothing when off)
		prost_roll_forward                `yr'
		prost_age_and_eligibility_gaps    `yr'
		prost_mortality
		prost_labour_market_and_wages     `yr'
		prost_second_tier_service				// service inside the second pillar (nothing when off)
		prost_survivors_active            `yr'
		prost_annual_reference_values     `yr'
		if ${has_dc} == 1 prost_diag_dc_start `yr'	// [Marola, 7 Dec 2026] account balances before the year, for the diagnostics (nothing when off)
		if ${has_dc} == 1 prost_funded_dc `yr'
		if ${has_dc} == 1 prost_dc_contributions `yr'	// DC contributions by payer (Financing.csv, dc_*)
		if ${has_dc} == 0 prost_no_dc
		prost_reference_wage
		prost_rw2_update				// second reference wage, last N weeks (survivors stage 2b; nothing when off)
		prost_survivors_active_dc         `yr'	// survivors of DC members who died this year (stages 2c-2d; nothing when off)
		prost_eligibility_db
		prost_db_insured_condition				// [Marola, 7 Dec 2026] conservation of rights for the DB old-age pension (nothing when off)
		prost_accrual
		prost_minimum_pension_db
		prost_maximum_pension_db
		prost_benefit_db
		prost_second_tier_db					// first-pillar pension of second-pillar members (nothing when off)
		prost_expected_benefit_next_year
		prost_second_tier_db next				// the same for the pension expected next year (nothing when off)
		prost_threshold_indexation        `yr'
		prost_second_tier_index           `yr'	// (nothing when off)
		prost_non_contributory_amount     `yr'	// amount of the non-contributory pension of the year (nothing when off)
		prost_retirement                  `yr'
		prost_option_right                `yr'
		prost_top_up_and_lump_sum         `yr'
		prost_db_account_at_award         `yr'	// [Marola, 8 Dec 2026] account of DB members at the award (nothing when off)
		prost_unclaimed_accounts          `yr'	// [Marola, 8 Dec 2026] accounts nobody claims: totals, and the balance to the fund (nothing when off)
		prost_second_tier_pay             `yr'	// pension from the account, top-up on the total, lump sums (nothing when off)
		prost_disability                  `yr'	// draws only when the disability block is on
		prost_affiliate_inyear            `yr'
		prost_diag_affiliates             `yr'	// [Marola, 6 Dec 2026] intermediate tables (nothing when off)
		prost_retirees_to_pensioners      `yr'
	} // end forvalues yr

********************************************************************************
//	OUTPUT of the affiliate side
	prost_affiliate_export

********************************************************************************
//	SIMULATE the pensions in payment, year by year
	prost_baseyear_pensioners
timer off 20
	forvalues yr = `first_year'/`last_year' {
		// Save the last row of the dataset for later (when adding new ID numbers)
		global last_pensioner_row = _N

		prost_year_params                 `yr'
		prost_append_new_pensions         `yr'
		prost_mortality_and_survivors     `yr'
		prost_indexation_in_payment       `yr'
		prost_dc_guarantee                `yr'	// who pays DC pensions below the guarantee (nothing without a DC scheme)
		prost_second_tier_report          `yr'	// pensions paid from accounts (nothing when off)
		prost_non_contributory            `yr'	// number and spending of the non-contributory pension (nothing when off)
		prost_pensioner_inyear            `yr'
		prost_diag_pensioners             `yr'	// [Marola, 6 Dec 2026] intermediate tables (nothing when off)
		prost_update_stock                `yr'
		} // end forvalues yr

********************************************************************************
//	AGGREGATE and OUTPUT
	prost_financing					// includes the Invalidity and Life Insurance (siv_*) and funded DC (dc_*) columns
	prost_exports
	prost_charts
	prost_timing
	prost_diag_export				// [Marola, 6 Dec 2026] writes the intermediate tables Diag-*.csv (nothing when off)
	prost_tempfile_clean
