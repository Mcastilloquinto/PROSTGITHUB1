*===================================================================================================
* PROSTv2 engine module: report/diagnostics.do   NEW [Marola, 6 Dec 2026]
* Purpose : Intermediate results to check the projection, in the order of the PROST modules: people of the country
*           (block 1), people of the scheme (block 2), and [Marola, 7 Dec 2026] money: wages (block 3), individual
*           accounts (block 4), pension amounts (block 5), flows against Financing.csv (block 6) and the aggregate
*           indicators (block 7). Off unless the scenario sets run.outputs.diagnostics: true; with it off every program
*           here exits at once. With it on, nothing in the projection changes: the programs read the data in a copy (a
*           frame), draw no random numbers and do not change the order of the rows.
* Inputs  : affiliate data (each year, after prost_affiliate_inyear; for block 4 also the account balances right before
*           prost_funded_dc, kept by prost_diag_dc_start), pension data (each year, after prost_pensioner_inyear),
*           population_database, mortality_database, life_expect_database, Financing.csv of the run (block 6)
* Outputs : in the outputs folder, 1_PROSTv2-<scenario>-Diag-*.csv:
*           Diag-0-Checks              one row per check: cells checked, cells outside the tolerance, largest value
*           Diag-1-Population          year x sex x age: population, mortality rate of the table, life expectancy
*                                      computed from the mortality rates and life expectancy of the input file
*           Diag-2A-Affiliates-by-age      year x sex x age x pension class
*           Diag-2B-Affiliates-by-decile   year x sex x wage decile of the year x pension class
*           Diag-2C-Affiliates-by-age-group-and-decile   year x sex x 5-year age group x decile x pension class
*           Diag-2D-Pensions-by-age        year x sex x age x pension class x pension type
*           Diag-2E-Pensions-by-decile     year x sex x decile at retirement x pension class x pension type
*           [Marola, 7 Dec 2026] blocks 3 to 7 (prost_diag_money_export):
*           Diag-3A-Wages-by-age           year x sex x age x pension class
*           Diag-3B-Wages-by-decile        year x sex x wage decile of the year x pension class
*           Diag-4-Accounts-by-age         year x sex x age x pension class (with a funded DC scheme)
*           Diag-5A-Pension-amounts-by-age      year x sex x age x pension class x pension type
*           Diag-5B-Pension-amounts-by-decile   year x sex x decile at retirement x pension class x pension type
*           Diag-6-Flows                   year x sex, with the columns of Financing.csv (fin_*)
*           Diag-7-Indicators              year x sex x pension class
* Rules   : every table keeps sums (weighted numbers of people, weighted amounts) and the number of records, so any
*           total is a sum of rows; the rates are computed from the sums. Total rows: sex, class, type and decile 99,
*           age 999. n_records is the number of records of the sample behind a cell (a cell with few records is noise;
*           do not show cells with fewer than 5 records in a deliverable).
* Program : prost_diag_setup, prost_diag_affiliates <year>, prost_diag_pensioners <year>, prost_diag_export;
*           [Marola, 7 Dec 2026] prost_diag_dc_start <year> (before prost_funded_dc), prost_diag_aff_money,
*           prost_diag_pen_money, prost_diag_money_export (called by prost_diag_export).
*===================================================================================================
*
* DEFINITIONS (affiliates: the data of the year after the retirement and disability draws, before the retirees leave)
*   n_records         records of the sample
*   aff_total         affiliates in the year: carried over from last year (aff_continuing) + new (aff_new). Includes
*                     those who die, retire or become disabled during the year
*   deaths            died in the year (status 99); deaths_expected = sum of weight x mortality rate used by the draw
*                     (a missing rate, age beyond the table, counts as 1, as in the draw); deaths_var = sum of
*                     weight^2 x q x (1 - q), for deaths_z = (deaths - deaths_expected) / sqrt(deaths_var)
*   retired           retired in the year (status 2): with a pension (retired_pension), with a lump sum only
*                     (retired_lumpsum), with neither (retired_nothing); and by whether they contributed in the year
*                     (retired_from_active: at least one month; retired_from_inactive: none)
*   retired_option_dc retired DB members who took the DC pension under the option right; they stay in the DB class in
*                     these tables (the class at the start of the year)
*   deaths_no_rate    deaths of people above the last age of the mortality table (no rate: the draw makes them certain)
*   disabled          became disabled in the year (status 3)
*   aff_end           still affiliates at the end of the year (status 1): the people carried over next year
*   alive             affiliates alive at the end of the year (aff_total - deaths): active (at least one month
*                     contributed in the year) + inactive (none)
*   contrib_months    months contributed (alive); contributors in full-year equivalents = contrib_months / 12;
*                     density of the year = contrib_months / (12 x alive)
*   exiters, reentrants   stopped / started contributing this year (as in the affiliate report)
*   eligible          alive affiliates who meet the pension conditions and the retirement age (pension_elig and
*                     retirement_age); retired_eligible: those of them who retired this year
*   claim_risk        [Marola, 8 Dec 2026] alive affiliates at the earliest age of claim who are NOT eligible (they lack the
*                     service) and did not contribute in the year (status 1 or 2): the members at risk of
*                     retirement.claim_without_service; claim_left: those of them who left this year (status 2: claims
*                     refused, the oldest age, or no hope)
*   los_years, loa_years  years of contributions and of affiliation (alive): career density = los_years / loa_years
*   wage_sum, wage_n  monthly wage and number of the active: average wage of the active = wage_sum / wage_n
*   pension_class     the class at the start of the year (before the option right)
*   wage_decile_year  decile of the wage of the year among the active (all ages, both sexes, weighted); 0 = no wage
*                     this year. Not the engine's wage_decile, which is a rank within sex and age
* IDENTITY 2A: aff_continuing(t, age x) = aff_end(t - 1, age x - 1) (aff_end_prev; diff_flow = the difference)
*
* DEFINITIONS (pensions: the pension data of the year after deaths and indexation, before the year-end update)
*   stock_start       pensions in payment at the start of the year (started before this year, alive at the start)
*   new               pensions that start this year (new retirees, new disabled, survivor pensions)
*   deaths            pensions of people who died this year; deaths_pension: of them, those who were paid a pension
*                     (not a lump sum only); deaths_expected, deaths_var as for the affiliates (only the stock at the
*                     start is exposed: the new ones faced this year's mortality as affiliates)
*   deaths_no_rate    deaths above the last age of the mortality table (no rate: the draw makes them certain)
*   alive_end         records alive at the end of the year (stock_start - deaths + new)
*   paid              alive_end paid a pension this year; lumpsum_only: alive_end with a lump sum and no pension
*   ending            survivor pensions that end at the year-end update (end age of a child, end of a temporary
*                     pension of a young spouse)
*   start_other       records with no start year or a start year after this year (should be 0)
*   wage_decile_ret   decile of the reference wage among the year's new retirees, fixed after (0 = none: base-year
*                     pensions and survivor pensions)
* IDENTITY 2D: stock_start(t, age x) = alive_end(t - 1, age x - 1) - ending(t - 1, age x - 1) (expected_start;
*              diff_flow = the difference)
*===================================================================================================

capture program drop prost_diag_setup
program define prost_diag_setup
	global diag_aff_files ""
	global diag_pen_files ""
	global diag_acc_on ""
	capture macro drop diag_acc_on_*
	capture macro drop diag_dc_ceil_*
	prost_diag_lists
	if "${diagnostics}" != "1" exit
	noisily display as text "Diagnostics on (run.outputs.diagnostics): intermediate tables Diag-*.csv"
end

*---------------------------------------------------------------------------------------------------
* prost_diag_affiliates <year>: sums of the affiliate data of the year by age x sex x pension class x decile
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_affiliates
program define prost_diag_affiliates
	args yr
	if "${diagnostics}" != "1" exit
	quietly {
		// [Marola, 7 Dec 2026] blocks 3 and 4: id, reference_wage, the DC contribution variables, iacc and tier2 added
		// Original: local optv "mortality pension_elig retirement_age gets_lumpsum db_pension_benefit dc_pension_benefit exiter reentrant new_affiliate pension_class pension_class_switch"
		local optv "mortality pension_elig retirement_age gets_lumpsum db_pension_benefit dc_pension_benefit exiter reentrant new_affiliate pension_class pension_class_switch id reference_wage dc_covered_wage dc_employer_ssc dc_employee_ssc dc_government_ssc gov_subsidy dc_total_contrib iacc tier2 unclaimed"
		// [Marola, 8 Dec 2026] CHANGE: unclaimed added at the end of the list above (blocks/unclaimed_accounts.do)
		local have ""
		foreach v of local optv {
			capture confirm variable `v'
			if _rc == 0 local have "`have' `v'"
		}
		capture frame drop diagf
		frame put age gender status dens wage weight los loa `have', into(diagf)
		frame diagf {
			foreach v of local optv {
				capture confirm variable `v'
				if _rc generate double `v' = .
			}
			replace pension_class = 0 if missing(pension_class)
			// The class at the start of the year. The option right (blocks/option_right.do) moves DB retirees who prefer the
			// DC pension to class 2 before this report; they are kept in the class they had (DB) and counted in
			// retired_option_dc. (Found in MEX_baseline_diag, 6 Dec 2026: without this, 96 records broke the carry-over
			// identity by class, DB minus and DC plus at the same ages.)
			replace pension_class = 1 if pension_class_switch == 1 & status == 2 & pension_class == 2
			tempvar pen q act alv ret elg
			generate double `pen' = cond(missing(db_pension_benefit), 0, db_pension_benefit) + cond(missing(dc_pension_benefit), 0, dc_pension_benefit)
			generate double `q'   = cond(missing(mortality), 1, mortality)
			generate byte   `alv' = (status != 99)
			generate byte   `ret' = (status == 2)
			generate byte   `act' = (`alv' & dens > 0 & !missing(dens) & wage > 0 & !missing(wage))
			generate byte   `elg' = (pension_elig == 1 & retirement_age == 1)
			// Decile of the wage of the year among the active (all ages, both sexes, weighted); 0 = no wage this year
			count if `act'
			if r(N) >= 10 xtile wage_decile_year = wage if `act' [aweight = weight], nq(10)
			else generate wage_decile_year = 1 if `act'
			replace wage_decile_year = 0 if missing(wage_decile_year)
			generate double n_records             = 1
			generate double aff_total             = weight
			generate double aff_new               = weight * (new_affiliate == 1)
			generate double aff_continuing        = weight * (new_affiliate != 1)
			generate double deaths                = weight * (status == 99)
			generate double deaths_expected       = weight * `q'
			generate double deaths_var            = weight^2 * `q' * (1 - `q')
			generate double retired               = weight * `ret'
			generate double retired_pension       = weight * (`ret' & gets_lumpsum != 1 & `pen' > 0)
			generate double retired_lumpsum       = weight * (`ret' & gets_lumpsum == 1)
			generate double retired_nothing       = weight * (`ret' & gets_lumpsum != 1 & !(`pen' > 0))
			generate double retired_from_active   = weight * (`ret' & dens > 0 & !missing(dens))
			generate double retired_from_inactive = weight * (`ret' & !(dens > 0 & !missing(dens)))
			generate double retired_option_dc     = weight * (`ret' & pension_class_switch == 1)
			generate double deaths_no_rate        = weight * (status == 99 & missing(mortality))
			generate double disabled              = weight * (status == 3)
			generate double aff_end               = weight * (status == 1)
			generate double alive                 = weight * `alv'
			generate double active                = weight * (`alv' & dens > 0 & !missing(dens))
			generate double inactive              = weight * (`alv' & !(dens > 0 & !missing(dens)))
			generate double contrib_months        = weight * cond(`alv' & !missing(dens), dens, 0)
			generate double exiters               = weight * (exiter == 1)
			generate double reentrants            = weight * (reentrant == 1)
			generate double eligible              = weight * (`alv' & `elg')
			generate double retired_eligible      = weight * (`ret' & `elg')
			// [Marola, 8 Dec 2026] NEW: members at risk of a claim without the service, and those of them who left
			generate double claim_risk            = weight * (`alv' & inlist(status, 1, 2) & pension_elig != 1 & retirement_age == 1 & !(dens > 0 & !missing(dens)))
			generate double claim_left            = weight * (`ret' & pension_elig != 1 & retirement_age == 1 & !(dens > 0 & !missing(dens)))
			// [Marola, 8 Dec 2026] NEW: members who left as unclaimed accounts (claim_without_service.unclaimed_from_age); 0 when off
			generate double unclaimed_out         = weight * (`ret' & unclaimed == 1)
			generate double los_years             = weight * cond(`alv' & !missing(los), los / 12, 0)
			generate double loa_years             = weight * cond(`alv' & !missing(loa), loa / 12, 0)
			generate double wage_sum              = weight * cond(`act', wage, 0)
			generate double wage_n                = weight * `act'
			prost_diag_aff_money `yr' `alv'
			// Original: gcollapse (sum) ${diag_aff_sums}, by(age gender pension_class wage_decile_year)
			gcollapse (sum) ${diag_aff_sums} ${diag_aff_money}, by(age gender pension_class wage_decile_year)
			generate int year = `yr'
			prost_tempfile diag_aff`yr'
			save ${diag_aff`yr'}, replace
		}
		frame drop diagf
		capture frame drop diag_dcs
		global diag_aff_files "${diag_aff_files} ${diag_aff`yr'}"
	}
end

*---------------------------------------------------------------------------------------------------
* prost_diag_pensioners <year>: sums of the pension data of the year by age x sex x class x type x decile at retirement
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_pensioners
program define prost_diag_pensioners
	args yr
	if "${diagnostics}" != "1" exit
	quietly {
		// [Marola, 7 Dec 2026] block 5: the pension components, the index, lump sums, top-ups, reference wage and the
		// survivor share factor added
		// Original: local optv "mortality pension_benefit_last gets_lumpsum wage_decile_ret surv_end_age surv_end_year pension_class pension_type died_flag startyear"
		local optv "mortality pension_benefit_last gets_lumpsum wage_decile_ret surv_end_age surv_end_year pension_class pension_type died_flag startyear db_pension_benefit dc_pension_benefit pension_index pension_lumpsum gov_minpen_subsidy minimum_pension reference_wage surv_full_year surv_full_factor"
		// Without the two components (test data), the whole pension is taken as indexed with pension_index
		local nocomp = 0
		capture confirm variable db_pension_benefit
		if _rc local nocomp = 1
		local have ""
		foreach v of local optv {
			capture confirm variable `v'
			if _rc == 0 local have "`have' `v'"
		}
		capture frame drop diagp
		frame put age gender year status weight pension_benefit `have' if status != 99, into(diagp)
		frame diagp {
			foreach v of local optv {
				capture confirm variable `v'
				if _rc generate double `v' = .
			}
			replace pension_class   = 0 if missing(pension_class)
			replace pension_type    = 0 if missing(pension_type)
			replace wage_decile_ret = 0 if missing(wage_decile_ret)
			tempvar ex live q
			generate byte   `ex'   = (startyear < `yr' & !missing(startyear))
			generate byte   `live' = (died_flag != 1)
			generate double `q'    = cond(missing(mortality), 1, mortality)
			generate double n_records       = 1
			generate double stock_start     = weight * `ex'
			generate double new             = weight * (startyear == `yr')
			generate double start_other     = weight * (missing(startyear) | startyear > `yr')
			generate double deaths          = weight * (died_flag == 1 & `ex')
			generate double deaths_pension  = weight * (died_flag == 1 & `ex' & pension_benefit_last > 0 & !missing(pension_benefit_last))
			generate double deaths_expected = weight * `q' * `ex'
			generate double deaths_var      = weight^2 * `q' * (1 - `q') * `ex'
			generate double deaths_no_rate  = weight * (died_flag == 1 & `ex' & missing(mortality))
			generate double alive_end       = weight * `live'
			generate double paid            = weight * (`live' & pension_benefit > 0 & !missing(pension_benefit))
			generate double lumpsum_only    = weight * (`live' & gets_lumpsum == 1 & !(pension_benefit > 0 & !missing(pension_benefit)))
			// As at the year-end update (pens/update_stock.do): age and year + 1, then the end age and the end year
			generate double ending          = weight * (`live' & ((!missing(surv_end_age) & age + 1 >= surv_end_age) | (!missing(surv_end_year) & year + 1 >= surv_end_year)))
			prost_diag_pen_money `yr' `ex' `live' `nocomp'
			// Original: gcollapse (sum) ${diag_pen_sums}, by(age gender pension_class pension_type wage_decile_ret)
			gcollapse (sum) ${diag_pen_sums} ${diag_pen_money}, by(age gender pension_class pension_type wage_decile_ret)
			generate int year = `yr'
			prost_tempfile diag_pen`yr'
			save ${diag_pen`yr'}, replace
		}
		frame drop diagp
		global diag_pen_files "${diag_pen_files} ${diag_pen`yr'}"
	}
end

*---------------------------------------------------------------------------------------------------
* prost_diag_dc_start <year>   [Marola, 7 Dec 2026] block 4: the account balance of each affiliate before the year's
* contributions and return (called right before prost_funded_dc). Kept in the frame diag_dcs (id, iacc) until
* prost_diag_affiliates links it; the affiliate data are not changed.
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_dc_start
program define prost_diag_dc_start
	args yr
	if "${diagnostics}" != "1" exit
	capture confirm variable id
	if _rc exit
	capture confirm variable iacc
	if _rc exit
	capture frame drop diag_dcs
	frame put id iacc, into(diag_dcs)
	global diag_acc_on 1
	global diag_acc_on_`yr' 1
	// [Marola, 7 Dec 2026, correction] The DC ceiling of the year, as prost_dc_contributions uses it (Financing
	// dc_at_ceiling): prost_threshold_indexation grows ${dc_covered_wage_max} for next year before the diagnostics run
	global diag_dc_ceil_`yr' "${dc_covered_wage_max}"
end

*---------------------------------------------------------------------------------------------------
* prost_diag_aff_money <year> <alive>   [Marola, 7 Dec 2026] blocks 3 and 4: the money sums of each affiliate record,
* in the frame diagf of prost_diag_affiliates (one variable per name in ${diag_aff_money}). <alive> is the indicator of
* the records alive at the end of the year. The formulas are those of the engine:
*   wage_bill, contrib_wage_bill, contributors_any    as in report/affiliate_inyear.do (Financing: wage_bill,
*                       contrib_wage_bill, contributors): weight x wage x months x pay_periods / 12; the contribution
*                       base stops after contrib_stop_service years of service
*   db_contrib_ee, db_contrib_er   contrib_wage_bill x the DB rates of the year (Financing: contrib_employee,
*                       contrib_employer = contrib_wage_bill x rate_ee, x rate_er_paid)
*   ref_wage_sum, ref_wage_n       reference wage of the alive affiliates who have one
*   dc_*                as in blocks/dc_guarantee.do, prost_dc_contributions (Financing dc_*): members of the DC class
*                       (class at the start of the year) who contribute; with a second pillar, its members
*   iacc_start, iacc_start_new, iacc_start_cont   account balance before the year's contributions and return (frame
*                       diag_dcs): all, new affiliates, carried over
*   acc_start_alive, acc_contrib (_er, _ee, _gov), acc_end_alive, acc_expected_end   the records alive at the end of the
*                       year: balance before, contributions of the year (dc_total_contrib and its three parts), balance
*                       after, and (before + contributions) x (1 + net return of the year), as in blocks/funded_dc.do
*   iacc_deaths, iacc_retired, iacc_disabled, iacc_carry   balance after the year of those who died (not updated),
*                       retired, became disabled, and are still affiliated (carried to next year)
* Without the frame diag_dcs (no DC scheme, or diagnostics turned on after the start) the account sums are those of a
* zero balance before the year.
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_aff_money
program define prost_diag_aff_money
	args yr alv
	local pp 12
	if "${db_pay_periods}" != "" local pp = ${db_pay_periods}
	local yp = `yr'
	if "${db_policy_max_year}" != "" local yp = min(`yr', ${db_policy_max_year})
	local r_ee 0
	local r_er 0
	if "${db_contribution_rate_ee_`yp'}" != "" local r_ee = ${db_contribution_rate_ee_`yp'} / 100
	if "${db_contrib_rate_er_paid_`yp'}" != "" local r_er = ${db_contrib_rate_er_paid_`yp'} / 100
	tempvar cm on is ie ic
	// Block 3: wages and the contributions they carry
	generate double `cm' = dens
	if "${db_contrib_stop_service}" != "" & "${db_contrib_stop_service}" != "." replace `cm' = max(min(dens, 12 * ${db_contrib_stop_service} - (los - dens)), 0)
	generate double contributors_any  = weight * (dens > 0)
	generate double wage_bill         = cond(dens > 0 & !missing(wage), weight * wage * dens * `pp' / 12, 0)
	generate double contrib_wage_bill = cond(`cm' > 0 & !missing(wage), weight * wage * `cm' * `pp' / 12, 0)
	generate double db_contrib_ee     = contrib_wage_bill * `r_ee'
	generate double db_contrib_er     = contrib_wage_bill * `r_er'
	generate double ref_wage_sum      = cond(`alv' & reference_wage > 0 & !missing(reference_wage), weight * reference_wage, 0)
	generate double ref_wage_n        = weight * (`alv' & reference_wage > 0 & !missing(reference_wage))
	generate byte `on' = pension_class == 2 & dens > 0 & !missing(dc_total_contrib)
	if "${tier2_on}" == "1" replace `on' = tier2 == 1 & dens > 0 & !missing(dc_total_contrib) & dc_total_contrib > 0
	// [Marola, 7 Dec 2026, correction] the ceiling kept by prost_diag_dc_start (the year's ceiling); the current global only
	// when it was not kept. Original (gave next year's ceiling, grown by prost_threshold_indexation; MEX run of 7 Dec:
	// dc_at_ceiling 12% to 16% below Financing every year):
	//	local ceil "."
	//	if "${dc_covered_wage_max}" != "" local ceil "${dc_covered_wage_max}"
	local ceil "."
	if "${dc_covered_wage_max}" != "" local ceil "${dc_covered_wage_max}"
	if "${diag_dc_ceil_`yr'}" != "" local ceil "${diag_dc_ceil_`yr'}"
	generate double dc_contributors      = weight * `on'
	generate double dc_covered_wage_bill = cond(`on', weight * dc_covered_wage * dens, 0)
	generate double dc_contrib_er        = cond(`on', weight * dc_employer_ssc, 0)
	generate double dc_contrib_ee        = cond(`on', weight * dc_employee_ssc, 0)
	generate double dc_contrib_gov       = cond(`on', weight * dc_government_ssc, 0)
	generate double dc_cuota_social      = cond(`on', weight * gov_subsidy, 0)
	generate double dc_contrib_total     = cond(`on', weight * dc_total_contrib, 0)
	generate double dc_at_ceiling        = weight * (`on' & wage >= `ceil' & !missing(wage) & !missing(`ceil'))
	// Block 4: individual accounts
	capture drop iacc_s
	if "${diag_acc_on_`yr'}" == "1" {
		capture confirm variable id
		if _rc == 0 {
			capture frlink m:1 id, frame(diag_dcs) generate(_diag_lnk)
			if _rc == 0 {
				frget iacc_s = iacc, from(_diag_lnk)
				drop _diag_lnk
			}
			else noisily display as error "Diagnostics: the account balances of `yr' could not be linked by id (block 4 of that year left at zero)"
		}
	}
	capture confirm variable iacc_s
	if _rc generate double iacc_s = .
	local rr 0
	if "${dc_net_return_`yr'}" != "" local rr = ${dc_net_return_`yr'}
	generate double `is' = cond(missing(iacc_s), 0, iacc_s)
	generate double `ie' = cond(missing(iacc), 0, iacc)
	generate double `ic' = cond(missing(dc_total_contrib), 0, dc_total_contrib)
	generate double iacc_start       = weight * `is'
	generate double iacc_start_new   = weight * `is' * (new_affiliate == 1)
	generate double iacc_start_cont  = weight * `is' * (new_affiliate != 1)
	generate double acc_start_alive  = weight * `is' * `alv'
	generate double acc_contrib      = weight * `ic' * `alv'
	generate double acc_contrib_er   = weight * cond(missing(dc_employer_ssc), 0, dc_employer_ssc) * `alv'
	generate double acc_contrib_ee   = weight * cond(missing(dc_employee_ssc), 0, dc_employee_ssc) * `alv'
	generate double acc_contrib_gov  = weight * cond(missing(dc_government_ssc), 0, dc_government_ssc) * `alv'
	generate double acc_end_alive    = weight * `ie' * `alv'
	generate double acc_expected_end = weight * (`is' + `ic') * (1 + `rr') * `alv'
	generate double iacc_deaths      = weight * `ie' * (status == 99)
	generate double iacc_retired     = weight * `ie' * (status == 2)
	generate double iacc_disabled    = weight * `ie' * (status == 3)
	generate double iacc_carry       = weight * `ie' * (status == 1)
	drop `cm' `on' `is' `ie' `ic' iacc_s
end

*---------------------------------------------------------------------------------------------------
* prost_diag_pen_money <year> <exposed> <alive> <nocomp>   [Marola, 7 Dec 2026] block 5: the money sums of each pension
* record, in the frame diagp of prost_diag_pensioners (one variable per name in ${diag_pen_money}). <exposed>: in
* payment before this year; <alive>: alive at the end of the year; <nocomp> = 1 when the data have no db/dc components.
*   n_paid_fin, spending   as in report/pensioner_inyear.do (Financing n_* and spend_*): records alive with a pension
*                       (pension_benefit not missing; status 99 excluded); spending = weight x pension x pay_periods
*   benefit_sum, benefit_n         monthly pension of the records paid a pension above zero
*   new_benefit_sum, new_benefit_n, new_benefit_annual   the same for the pensions that start this year (annual: x
*                       pay_periods)
*   new_ref_benefit_sum, new_ref_wage_sum, new_ref_wage_n   new pensions with a reference wage: pension and reference
*                       wage (replacement rate of the new pensions = new_ref_benefit_sum / new_ref_wage_sum)
*   lumpsum_sum, lumpsum_n         lump sums paid this year (pensions that start this year with pension_lumpsum > 0)
*   topup_spending, topup_n        top-up to the minimum paid by the state (gov_minpen_subsidy x pay_periods) and the
*                       records with the minimum pension (has_min_pension of the pensioner report)
*   amt_stock_pre       monthly pensions in payment before this year, alive, before this year's indexation: the DB part
*                       / (1 + pension_index) + the DC part / (1 + pension_index if dc_annuity_indexed, else 1)
*   amt_died_last       last monthly pension of those in payment who died this year (before indexation)
*   amt_carry           monthly pensions carried to next year: alive, not ending at the year-end update, times the
*                       survivor share factor applied at that update (surv_full_factor)
* IDENTITY 5A: amt_stock_pre(t, age x) + amt_died_last(t, age x) = amt_carry(t - 1, age x - 1)
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_pen_money
program define prost_diag_pen_money
	args yr ex live nocomp
	local pp 12
	if "${db_pay_periods}" != "" local pp = ${db_pay_periods}
	local dcx 0
	if "${dc_annuity_indexed}" == "1" local dcx 1
	tempvar idb idc ff pos nw nr
	generate double `idb' = cond(missing(pension_index), 0, pension_index)
	generate double `idc' = `idb' * `dcx'
	generate byte   `pos' = pension_benefit > 0 & !missing(pension_benefit)
	generate byte   `nw'  = startyear == `yr' & `pos'
	generate byte   `nr'  = `nw' & reference_wage > 0 & !missing(reference_wage)
	generate double n_paid_fin          = weight * !missing(pension_benefit)
	generate double spending            = cond(!missing(pension_benefit), weight * pension_benefit * `pp', 0)
	generate double benefit_sum         = cond(`pos', weight * pension_benefit, 0)
	generate double benefit_n           = weight * `pos'
	generate double new_benefit_sum     = cond(`nw', weight * pension_benefit, 0)
	generate double new_benefit_n       = weight * `nw'
	generate double new_benefit_annual  = cond(`nw', weight * pension_benefit * `pp', 0)
	generate double new_ref_benefit_sum = cond(`nr', weight * pension_benefit, 0)
	generate double new_ref_wage_sum    = cond(`nr', weight * reference_wage, 0)
	generate double new_ref_wage_n      = weight * `nr'
	generate double lumpsum_sum         = cond(startyear == `yr' & pension_lumpsum > 0 & !missing(pension_lumpsum), weight * pension_lumpsum, 0)
	generate double lumpsum_n           = weight * (startyear == `yr' & pension_lumpsum > 0 & !missing(pension_lumpsum))
	generate double topup_spending      = cond(gov_minpen_subsidy > 0 & !missing(gov_minpen_subsidy), weight * gov_minpen_subsidy * `pp', 0)
	generate double topup_n             = weight * (minimum_pension == 1)
	if `nocomp' == 1 generate double amt_stock_pre = cond(`ex' & `live' & !missing(pension_benefit), weight * pension_benefit / (1 + `idb'), 0)
	else generate double amt_stock_pre = cond(`ex' & `live' & !missing(pension_benefit), ///
		weight * (cond(missing(db_pension_benefit), 0, db_pension_benefit) / (1 + `idb') + cond(missing(dc_pension_benefit), 0, dc_pension_benefit) / (1 + `idc')), 0)
	generate double amt_died_last       = cond(died_flag == 1 & `ex' & !missing(pension_benefit_last), weight * pension_benefit_last, 0)
	generate double `ff' = cond(!missing(surv_full_year, surv_full_factor) & year + 1 >= surv_full_year, surv_full_factor, 1)
	generate double amt_carry           = cond(`live' & !missing(pension_benefit) & !((!missing(surv_end_age) & age + 1 >= surv_end_age) | (!missing(surv_end_year) & year + 1 >= surv_end_year)), ///
		weight * pension_benefit * `ff', 0)
	drop `idb' `idc' `ff' `pos' `nw' `nr'
end

*---------------------------------------------------------------------------------------------------
* prost_diag_lists: the sums kept in the yearly files (one list for each side; the programs above make exactly these
* variables). Set when this file is loaded and again by prost_diag_setup.
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_lists
program define prost_diag_lists
	// [Marola, 8 Dec 2026] CHANGE: claim_risk and claim_left added at the end. Original line:
	//	global diag_aff_sums "n_records aff_total aff_new aff_continuing deaths deaths_expected deaths_var retired retired_pension retired_lumpsum retired_nothing retired_from_active retired_from_inactive retired_option_dc deaths_no_rate disabled aff_end alive active inactive contrib_months exiters reentrants eligible retired_eligible los_years loa_years wage_sum wage_n"
	// [Marola, 8 Dec 2026] CHANGE: unclaimed_out added at the end. Previous line ended with claim_risk claim_left
	global diag_aff_sums "n_records aff_total aff_new aff_continuing deaths deaths_expected deaths_var retired retired_pension retired_lumpsum retired_nothing retired_from_active retired_from_inactive retired_option_dc deaths_no_rate disabled aff_end alive active inactive contrib_months exiters reentrants eligible retired_eligible los_years loa_years wage_sum wage_n claim_risk claim_left unclaimed_out"
	global diag_pen_sums "n_records stock_start new start_other deaths deaths_pension deaths_expected deaths_var deaths_no_rate alive_end paid lumpsum_only ending"
	// [Marola, 7 Dec 2026] blocks 3 to 5: money
	global diag_aff_money "contributors_any wage_bill contrib_wage_bill db_contrib_ee db_contrib_er ref_wage_sum ref_wage_n dc_contributors dc_covered_wage_bill dc_contrib_er dc_contrib_ee dc_contrib_gov dc_cuota_social dc_contrib_total dc_at_ceiling iacc_start iacc_start_new iacc_start_cont acc_start_alive acc_contrib acc_contrib_er acc_contrib_ee acc_contrib_gov acc_end_alive acc_expected_end iacc_deaths iacc_retired iacc_disabled iacc_carry"
	global diag_pen_money "n_paid_fin spending benefit_sum benefit_n new_benefit_sum new_benefit_n new_benefit_annual new_ref_benefit_sum new_ref_wage_sum new_ref_wage_n lumpsum_sum lumpsum_n topup_spending topup_n amt_stock_pre amt_died_last amt_carry"
end
prost_diag_lists

*---------------------------------------------------------------------------------------------------
* prost_diag_rollup, dims() codes() sums(): adds the total rows. For every subset of the dimensions in dims(), the
* sums over the others, with each summed dimension set to its total code (codes(), in the order of dims()). The data in
* memory: year, the dimensions, the sums (other variables are left missing in the total rows).
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_rollup
program define prost_diag_rollup
	syntax , dims(string) codes(string) sums(string)
	local k : word count `dims'
	tempfile base acc
	quietly save `base'
	quietly save `acc'
	local last = 2^`k' - 1
	forvalues m = 1/`last' {
		quietly use `base', clear
		local keepdims ""
		local i = 0
		foreach d of local dims {
			local ++i
			if mod(floor(`m' / 2^(`i' - 1)), 2) == 0 local keepdims "`keepdims' `d'"
		}
		quietly gcollapse (sum) `sums', by(year `keepdims')
		local i = 0
		foreach d of local dims {
			local ++i
			if mod(floor(`m' / 2^(`i' - 1)), 2) == 1 {
				local c : word `i' of `codes'
				quietly generate `d' = `c'
			}
		}
		quietly append using `acc'
		quietly save `acc', replace
	}
	quietly use `acc', clear
end

*---------------------------------------------------------------------------------------------------
* prost_diag_lag, keys() vars() zero(): adds <var>_prev = the value of the cell of last year and one year younger
* (same keys; a total age, 999, stays 999). Cells there last year and not this year are added with the sums in zero()
* set to 0; from the second year on, a cell with nothing last year has <var>_prev = 0.
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_lag
program define prost_diag_lag
	syntax , keys(string) vars(string) zero(string)
	tempfile cur lag
	quietly save `cur'
	keep year age `keys' `vars'
	quietly replace year = year + 1
	quietly replace age  = age + 1 if age != 999
	foreach v of local vars {
		rename `v' `v'_prev
	}
	quietly save `lag'
	quietly use `cur', clear
	quietly merge 1:1 year age `keys' using `lag', generate(_lagm)
	quietly drop if year > ${endyear}
	foreach v of local zero {
		quietly replace `v' = 0 if _lagm == 2
	}
	foreach v of local vars {
		quietly replace `v'_prev = 0 if missing(`v'_prev) & year > ${startyear}
	}
	drop _lagm
end

*---------------------------------------------------------------------------------------------------
* prost_diag_check, name() what() sel() val() lim() tol(): posts one row of Diag-0-Checks. The cells are those of the
* data in memory where sel() is true and val() is not missing; a cell is outside when abs(val()) > lim(). tol() is the
* tolerance written in the row (lim() is the same thing as an expression of each cell).
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_check
program define prost_diag_check
	syntax , name(string) what(string) sel(string) val(string) lim(string) tol(string)
	tempvar s v a l
	quietly generate byte   `s' = (`sel')
	quietly generate double `v' = (`val') if `s'
	quietly generate double `a' = abs(`v')
	quietly generate double `l' = (`lim') if `s'
	quietly count if `s' & !missing(`v')
	local n = r(N)
	quietly count if `s' & !missing(`v') & `a' > `l'
	local nf = r(N)
	quietly summarize `a' if `s', meanonly
	local mx = cond(`n' > 0, r(max), .)
	post diag_chk ("`name'") ("`what'") (`n') (`nf') (`mx') ("`tol'")
	drop `s' `v' `a' `l'
end

*---------------------------------------------------------------------------------------------------
* prost_diag_labels: value labels of the dimensions (defined again before each export: -use- drops them)
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_labels
program define prost_diag_labels
	label define diag_sex   1 "Male" 2 "Female" 99 "Total", replace
	label define diag_class 0 "None" 1 "DB" 2 "DC" 99 "Total", replace
	label define diag_type  0 "None" 1 "Old-age" 2 "Disability" 3 "Survivor" 99 "Total", replace
	label define diag_dec   0 "None" 99 "Total", replace
	label define diag_age   999 "Total", replace
	capture label values gender           diag_sex
	capture label values pension_class    diag_class
	capture label values pension_type     diag_type
	capture label values wage_decile_year diag_dec
	capture label values wage_decile_ret  diag_dec
	capture label values age              diag_age
end

*---------------------------------------------------------------------------------------------------
* prost_diag_population: block 1. Population of the scenario's population file, mortality rate of the mortality table
* (the table of the year; years after the table use its last year, as the engine does) and life expectancy: computed
* from the mortality rates (l(x+1) = l(x) x (1 - q(x)); L(x) = (l(x) + l(x+1)) / 2; at the last age of the table
* L = l / q; e(x) = sum of L from x on / l(x)) and as in the life expectancy file. Leaves the table in memory and in
* ${diag_pop_tab}.
* Note: with run.mortality_at_start_of_year the engine uses the rate of age x - 1 in the table of year t - 1 for a
* person aged x in year t; this table shows the rates as they are in the file.
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_population
program define prost_diag_population
	quietly {
		tempfile mq le
		use gender age year_merge mortality using ${mortality_database}, clear
		gcollapse (mean) mortality, by(gender age year_merge)
		save `mq'
		use gender age year_merge life_expectancy using ${life_expect_database}, clear
		gcollapse (mean) life_expectancy, by(gender age year_merge)
		save `le'
		use year gender age pop using ${population_database}, clear
		keep if inrange(year, ${startyear}, ${endyear})
		gcollapse (sum) population=pop, by(year gender age)
		generate year_merge = max(min(year, ${mortality_max_year}), ${mortality_min_year})
		merge m:1 gender age year_merge using `mq', keep(1 3) nogenerate
		replace year_merge = min(year, ${lifeexpect_max_year})
		merge m:1 gender age year_merge using `le', keep(1 3) nogenerate
		drop year_merge
		rename mortality       mortality_q
		rename life_expectancy life_exp_input
		// Life expectancy from the mortality rates of the year
		sort year gender age
		by year gender: generate double _l = 1 if _n == 1
		by year gender: replace _l = _l[_n - 1] * (1 - mortality_q[_n - 1]) if _n > 1
		by year gender: generate double _L = (_l + _l[_n + 1]) / 2 if _n < _N
		by year gender: replace _L = _l / mortality_q if _n == _N & mortality_q > 0 & !missing(mortality_q)
		by year gender: egen double _tot = total(_L)
		by year gender: generate double _cum = sum(_L)
		generate double life_exp_from_q = (_tot - _cum + _L) / _l
		generate double life_exp_diff   = life_exp_from_q - life_exp_input
		drop _l _L _tot _cum
		prost_diag_rollup, dims(gender age) codes(99 999) sums(population)
		sort year gender age
		order year gender age population mortality_q life_exp_from_q life_exp_input life_exp_diff
		prost_tempfile diag_pop_tab
		save ${diag_pop_tab}, replace
	}
end

*---------------------------------------------------------------------------------------------------
* prost_diag_aff_rates: rates of the affiliate tables, from the sums
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_aff_rates
program define prost_diag_aff_rates
	quietly {
		generate double contributors_fte      = contrib_months / 12
		generate double density_year          = contrib_months / (12 * alive)
		generate double career_density        = los_years / loa_years
		generate double wage_avg_active       = wage_sum / wage_n
		generate double death_rate            = deaths / aff_total
		generate double death_rate_expected   = deaths_expected / aff_total
		generate double deaths_z              = (deaths - deaths_expected) / sqrt(deaths_var)
		generate double retirement_rate_elig  = retired_eligible / eligible
		generate double share_retired_inactive = retired_from_inactive / retired
	}
end

*---------------------------------------------------------------------------------------------------
* prost_diag_pen_rates: rates of the pension tables, from the sums
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_pen_rates
program define prost_diag_pen_rates
	quietly {
		generate double death_rate          = deaths / stock_start
		generate double death_rate_expected = deaths_expected / stock_start
		generate double deaths_z            = (deaths - deaths_expected) / sqrt(deaths_var)
		generate double share_paid          = paid / alive_end
		generate double share_lumpsum_only  = lumpsum_only / alive_end
	}
end

*---------------------------------------------------------------------------------------------------
* prost_diag_money_export <file stem> <affiliate yearly sums> <pension yearly sums>   [Marola, 7 Dec 2026]
* Blocks 3 to 7, written by prost_diag_export after blocks 1 and 2 (it posts its checks to the same Diag-0-Checks):
*   Diag-3A-Wages-by-age             year x sex x pension class x age
*   Diag-3B-Wages-by-decile          year x sex x pension class x wage decile of the year
*   Diag-4-Accounts-by-age           year x sex x pension class x age (only when the account balances were kept: a
*                                    funded DC scheme)
*   Diag-5A-Pension-amounts-by-age   year x sex x pension class x pension type x age
*   Diag-5B-Pension-amounts-by-decile   year x sex x pension class x pension type x decile at retirement
*   Diag-6-Flows                     year x sex: wage bill, contributions by payer, spending by type; with the columns of
*                                    Financing.csv (fin_*) in the rows of both sexes
*   Diag-7-Indicators                year x sex x pension class: dependency, benefit ratio, coverage, replacement rate of
*                                    the new pensions and the decomposition of old-age spending over the wage bill
* Checks posted: accounts_accumulation, accounts_carry (block 4, when it is written), pension_amounts_flow (block 5),
* flows_wages, flows_contributions, flows_spending (block 6, when Financing.csv is in the outputs folder),
* indicators_decomposition (block 7).
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_money_export
program define prost_diag_money_export
	args out affall penall
	local w3 "contributors_any wage_bill contrib_wage_bill db_contrib_ee db_contrib_er ref_wage_sum ref_wage_n dc_contributors dc_covered_wage_bill dc_contrib_er dc_contrib_ee dc_contrib_gov dc_cuota_social dc_contrib_total dc_at_ceiling"
	local w3p "n_records alive active contrib_months wage_sum wage_n"
	local w4 "iacc_start iacc_start_new iacc_start_cont acc_start_alive acc_contrib acc_contrib_er acc_contrib_ee acc_contrib_gov acc_end_alive acc_expected_end iacc_deaths iacc_retired iacc_disabled iacc_carry"
	local p5 "n_paid_fin spending benefit_sum benefit_n new_benefit_sum new_benefit_n new_benefit_annual new_ref_benefit_sum new_ref_wage_sum new_ref_wage_n lumpsum_sum lumpsum_n topup_spending topup_n amt_stock_pre amt_died_last amt_carry"
	local p5p "n_records stock_start new paid"
	tempfile w3a p5a fin
	local have_w3 = 0
	local have_p5 = 0

	*** Block 3: wages
	if "`affall'" != "" {
		capture confirm file "`affall'"
		if _rc == 0 {
			local have_w3 = 1
			// 3A: year x sex x pension class x age
			quietly use "`affall'", clear
			quietly gcollapse (sum) `w3p' `w3' `w4', by(year gender age pension_class)
			prost_diag_rollup, dims(gender age pension_class) codes(99 999 99) sums(`w3p' `w3' `w4')
			quietly save `w3a'
			drop `w4'
			prost_diag_wage_rates
			order year gender pension_class age `w3p' `w3'
			sort year gender pension_class age
			prost_diag_labels
			quietly export delimited using "`out'-3A-Wages-by-age.csv", replace
			// 3B: year x sex x pension class x wage decile of the year
			quietly use "`affall'", clear
			quietly gcollapse (sum) `w3p' `w3', by(year gender wage_decile_year pension_class)
			prost_diag_rollup, dims(gender wage_decile_year pension_class) codes(99 99 99) sums(`w3p' `w3')
			prost_diag_wage_rates
			order year gender pension_class wage_decile_year `w3p' `w3'
			sort year gender pension_class wage_decile_year
			prost_diag_labels
			quietly export delimited using "`out'-3B-Wages-by-decile.csv", replace

			*** Block 4: individual accounts (only when the balances before the year were kept)
			if "${diag_acc_on}" == "1" {
				quietly use `w3a', clear
				keep year gender age pension_class n_records `w4'
				prost_diag_lag, keys(gender pension_class) vars(iacc_carry) zero(n_records `w4')
				quietly {
					generate double acc_return     = acc_end_alive - acc_start_alive - acc_contrib
					generate double acc_return_rate = acc_return / (acc_start_alive + acc_contrib)
					generate double diff_acc       = acc_end_alive - acc_expected_end
					generate double diff_carry     = iacc_start_cont - iacc_carry_prev
				}
				order year gender pension_class age n_records `w4' acc_return acc_return_rate diff_acc iacc_carry_prev diff_carry
				sort year gender pension_class age
				prost_diag_check, name("accounts_accumulation") what("Account balances after the year minus (balance before + contributions) x (1 + net return), alive affiliates (cells: year x sex x age x class)") ///
					sel("gender != 99 & age != 999 & pension_class != 99") val("diff_acc") lim("1e-6 * max(1, abs(acc_end_alive))") tol("1e-6 relative")
				prost_diag_check, name("accounts_carry") what("Balances before the year of the affiliates carried over minus the balances carried at the end of last year, one year younger (cells: year x sex x age x class, from the second year)") ///
					sel("gender != 99 & age != 999 & pension_class != 99 & year > ${startyear}") val("diff_carry") lim("1e-6 * max(1, abs(iacc_start_cont))") tol("1e-6 relative")
				prost_diag_labels
				quietly export delimited using "`out'-4-Accounts-by-age.csv", replace
			}
		}
	}

	*** Block 5: pension amounts
	if "`penall'" != "" {
		capture confirm file "`penall'"
		if _rc == 0 {
			local have_p5 = 1
			// 5A: year x sex x pension class x pension type x age
			quietly use "`penall'", clear
			quietly gcollapse (sum) `p5p' `p5', by(year gender age pension_class pension_type)
			prost_diag_rollup, dims(gender age pension_class pension_type) codes(99 999 99 99) sums(`p5p' `p5')
			prost_diag_lag, keys(gender pension_class pension_type) vars(amt_carry) zero(`p5p' `p5')
			quietly generate double diff_amt = amt_stock_pre + amt_died_last - amt_carry_prev
			prost_diag_pen_amount_rates
			order year gender pension_class pension_type age `p5p' `p5' amt_carry_prev diff_amt
			sort year gender pension_class pension_type age
			quietly save `p5a'
			prost_diag_check, name("pension_amounts_flow") what("DB pensions in payment before indexation + last pensions of those who died - pensions carried at the end of last year, one year younger (monthly amounts; cells: year x sex x age x type, DB, from the second year)") ///
				sel("gender != 99 & age != 999 & pension_class == 1 & pension_type != 99 & year > ${startyear}") val("diff_amt") lim("1e-6 * max(1, abs(amt_carry_prev))") tol("1e-6 relative")
			prost_diag_labels
			quietly export delimited using "`out'-5A-Pension-amounts-by-age.csv", replace
			// 5B: year x sex x pension class x pension type x decile at retirement
			quietly use "`penall'", clear
			quietly gcollapse (sum) `p5p' `p5', by(year gender wage_decile_ret pension_class pension_type)
			prost_diag_rollup, dims(gender wage_decile_ret pension_class pension_type) codes(99 99 99 99) sums(`p5p' `p5')
			prost_diag_pen_amount_rates
			order year gender pension_class pension_type wage_decile_ret `p5p' `p5'
			sort year gender pension_class pension_type wage_decile_ret
			prost_diag_labels
			quietly export delimited using "`out'-5B-Pension-amounts-by-decile.csv", replace
		}
	}
	if `have_w3' == 0 | `have_p5' == 0 exit

	*** Block 6: flows (year x sex)
	quietly {
		// spending and pensions by type, as Financing.csv splits them
		use `p5a', clear
		keep if age == 999 & pension_class != 99 & pension_type != 99
		generate double spend_oldage           = spending   * (pension_type == 1)
		generate double spend_survivor         = spending   * (pension_type == 3 & pension_class != 2)
		generate double spend_survivor_insurer = spending   * (pension_type == 3 & pension_class == 2)
		generate double spend_other            = spending   * !inlist(pension_type, 1, 3)
		generate double n_oldage               = n_paid_fin * (pension_type == 1)
		generate double n_survivor             = n_paid_fin * (pension_type == 3)
		generate double n_other                = n_paid_fin * !inlist(pension_type, 1, 3)
		generate double spending_db            = spending   * (pension_class == 1)
		generate double spending_dc            = spending   * (pension_class == 2)
		gcollapse (sum) spend_oldage spend_survivor spend_survivor_insurer spend_other n_oldage n_survivor n_other spending_db spending_dc ///
			topup_spending lumpsum_sum, by(year gender)
		generate double spend_pensions = spend_oldage + spend_survivor + spend_survivor_insurer + spend_other
		tempfile sp
		save `sp'
		use `w3a', clear
		keep if age == 999 & pension_class == 99
		keep year gender contributors_any contrib_months wage_bill contrib_wage_bill db_contrib_ee db_contrib_er dc_contributors dc_covered_wage_bill ///
			dc_contrib_er dc_contrib_ee dc_contrib_gov dc_cuota_social dc_contrib_total dc_at_ceiling
		merge 1:1 year gender using `sp', nogenerate
		generate double revenue_db = db_contrib_ee + db_contrib_er
		generate double balance_db = revenue_db - spend_pensions
	}
	// Financing.csv of the run (written before this program), in the rows of both sexes
	local finf "${outdir}\1_PROSTv2-${simname}-Financing.csv"
	local have_fin = 0
	capture confirm file "`finf'"
	if _rc == 0 {
		preserve
			quietly import delimited using "`finf'", clear varnames(1) case(preserve)
			local fcols ""
			foreach v in contributors wage_bill contrib_wage_bill contrib_employee contrib_employer n_oldage n_survivor n_other spend_oldage spend_survivor ///
				spend_survivor_insurer spend_other spend_death_grant spending revenue balance dc_contributors dc_covered_wage_bill dc_contrib_employer ///
				dc_contrib_employee dc_contrib_government dc_cuota_social dc_contrib_total dc_at_ceiling gdp_lcu_billions {
				capture confirm numeric variable `v'
				if _rc == 0 local fcols "`fcols' `v'"
			}
			keep year `fcols'
			foreach v of local fcols {
				rename `v' fin_`v'
			}
			quietly generate int gender = 99
			quietly save `fin'
		restore
		quietly merge 1:1 year gender using `fin', keep(1 3) nogenerate
		local have_fin = 1
	}
	if `have_fin' == 1 {
		quietly {
			// One check row per family: the largest relative difference of its columns in each year (both sexes)
			generate double _w = 0
			local pairs "contributors_any:contributors wage_bill:wage_bill"
			if "${tier2_on}" != "1" local pairs "`pairs' contrib_wage_bill:contrib_wage_bill"
			foreach pr of local pairs {
				gettoken a b : pr, parse(":")
				local b = subinstr("`b'", ":", "", 1)
				capture confirm variable fin_`b'
				if _rc == 0 replace _w = max(_w, abs(`a' - fin_`b') / max(1, abs(fin_`b'))) if gender == 99
			}
			generate double _c = 0
			local pairs "db_contrib_ee:contrib_employee db_contrib_er:contrib_employer dc_contributors:dc_contributors dc_covered_wage_bill:dc_covered_wage_bill dc_contrib_er:dc_contrib_employer dc_contrib_ee:dc_contrib_employee dc_contrib_gov:dc_contrib_government dc_cuota_social:dc_cuota_social dc_contrib_total:dc_contrib_total dc_at_ceiling:dc_at_ceiling"
			foreach pr of local pairs {
				gettoken a b : pr, parse(":")
				local b = subinstr("`b'", ":", "", 1)
				capture confirm variable fin_`b'
				if _rc == 0 replace _c = max(_c, abs(`a' - fin_`b') / max(1, abs(fin_`b'))) if gender == 99
			}
			generate double _s = 0
			foreach b in spend_oldage spend_survivor spend_survivor_insurer spend_other n_oldage n_survivor n_other {
				capture confirm variable fin_`b'
				if _rc == 0 replace _s = max(_s, abs(`b' - fin_`b') / max(1, abs(fin_`b'))) if gender == 99
			}
		}
		prost_diag_check, name("flows_wages") what("Contributors, wage bill and contribution wage bill of these tables against Financing.csv: largest relative difference (cells: year)") ///
			sel("gender == 99") val("_w") lim("1e-6") tol("1e-6 relative")
		prost_diag_check, name("flows_contributions") what("DB contributions (employee, employer) and the DC columns (dc_*) of these tables against Financing.csv: largest relative difference (cells: year)") ///
			sel("gender == 99") val("_c") lim("1e-6") tol("1e-6 relative")
		prost_diag_check, name("flows_spending") what("Pensions paid (n_*) and spending by type (spend_*) of these tables against Financing.csv: largest relative difference (cells: year)") ///
			sel("gender == 99") val("_s") lim("1e-6") tol("1e-6 relative")
		drop _w _c _s
	}
	order year gender
	sort year gender
	prost_diag_labels
	quietly export delimited using "`out'-6-Flows.csv", replace
	tempfile fl
	quietly save `fl'

	*** Block 7: indicators (year x sex x pension class)
	quietly {
		// population 15-64 and 65+ (population file)
		use ${diag_pop_tab}, clear
		keep if age != 999
		generate double pop_15_64  = population * inrange(age, 15, 64)
		generate double pop_65plus = population * (age >= 65)
		gcollapse (sum) pop_15_64 pop_65plus, by(year gender)
		tempfile pp
		save `pp'
		// pensions: all types and old age
		use `p5a', clear
		keep if age == 999 & inlist(pension_class, 1, 2, 99) & inlist(pension_type, 1, 99)
		keep year gender pension_class pension_type n_paid_fin spending new_benefit_annual new_benefit_n new_ref_benefit_sum new_ref_wage_sum
		reshape wide n_paid_fin spending new_benefit_annual new_benefit_n new_ref_benefit_sum new_ref_wage_sum, i(year gender pension_class) j(pension_type)
		foreach v in n_paid_fin spending new_benefit_annual new_benefit_n new_ref_benefit_sum new_ref_wage_sum {
			capture confirm variable `v'99
			if _rc generate double `v'99 = 0
			capture confirm variable `v'1
			if _rc generate double `v'1 = 0
			rename `v'99 `v'_all
			rename `v'1  `v'_oa
		}
		tempfile pi
		save `pi'
		// affiliates
		use `w3a', clear
		keep if age == 999 & inlist(pension_class, 1, 2, 99)
		keep year gender pension_class alive active contrib_months wage_bill db_contrib_ee db_contrib_er dc_contrib_total
		merge 1:1 year gender pension_class using `pi', nogenerate
		merge m:1 year gender using `pp', keep(1 3) nogenerate
		foreach v in alive active contrib_months wage_bill db_contrib_ee db_contrib_er dc_contrib_total n_paid_fin_all spending_all n_paid_fin_oa spending_oa ///
			new_benefit_annual_oa new_benefit_n_oa new_ref_benefit_sum_oa new_ref_wage_sum_oa {
			replace `v' = 0 if missing(`v')
		}
		generate double contributors_fte           = contrib_months / 12
		generate double avg_wage_annual            = wage_bill / contributors_fte
		generate double employment_rate_15_64      = contributors_fte / pop_15_64
		generate double system_dependency_all      = n_paid_fin_all / contributors_fte
		generate double avg_pension_annual_all     = spending_all / n_paid_fin_all
		generate double benefit_ratio_all          = avg_pension_annual_all / avg_wage_annual
		generate double spending_wage_bill_all     = spending_all / wage_bill
		generate double contributions_wage_bill    = (db_contrib_ee + db_contrib_er + dc_contrib_total) / wage_bill
		// Old age: spending / wage bill = benefit ratio x coverage at 65+ x old-age dependency x 1 / employment rate
		generate double benefit_ratio_oa           = (spending_oa / n_paid_fin_oa) / avg_wage_annual
		generate double coverage_oa_65plus         = n_paid_fin_oa / pop_65plus
		generate double old_age_dependency         = pop_65plus / pop_15_64
		generate double inverse_employment_rate    = pop_15_64 / contributors_fte
		generate double spending_wage_bill_oa      = spending_oa / wage_bill
		generate double decomposition_product      = benefit_ratio_oa * coverage_oa_65plus * old_age_dependency * inverse_employment_rate
		generate double decomposition_diff         = decomposition_product - spending_wage_bill_oa
		generate double replacement_rate_new_oa    = new_ref_benefit_sum_oa / new_ref_wage_sum_oa
		generate double new_pension_to_avg_wage_oa = (new_benefit_annual_oa / new_benefit_n_oa) / avg_wage_annual
	}
	// GDP (Financing.csv, when the run has it): spending and wage bill as % of GDP, in the rows of both sexes and classes
	if `have_fin' == 1 & strpos(" `fcols' ", " gdp_lcu_billions ") {
		quietly merge m:1 year gender using `fin', keepusing(fin_gdp_lcu_billions) keep(1 3) nogenerate
		quietly generate double spending_all_pct_gdp = 100 * spending_all / (fin_gdp_lcu_billions * 1e9)
		quietly generate double wage_bill_pct_gdp    = 100 * wage_bill / (fin_gdp_lcu_billions * 1e9)
	}
	prost_diag_check, name("indicators_decomposition") what("Old-age spending / wage bill minus benefit ratio x coverage 65+ x old-age dependency x 1 / employment rate (cells: year x sex x class)") ///
		sel("1") val("decomposition_diff") lim("1e-9 * max(1, abs(spending_wage_bill_oa))") tol("1e-9 relative")
	order year gender pension_class
	sort year gender pension_class
	prost_diag_labels
	quietly export delimited using "`out'-7-Indicators.csv", replace
end

*---------------------------------------------------------------------------------------------------
* prost_diag_wage_rates: rates of the wage tables (block 3), from the sums
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_wage_rates
program define prost_diag_wage_rates
	quietly {
		generate double contributors_fte        = contrib_months / 12
		generate double wage_avg_active         = wage_sum / wage_n
		generate double wage_bill_per_fte       = wage_bill / contributors_fte
		generate double ref_wage_avg            = ref_wage_sum / ref_wage_n
		generate double contribution_rate_db    = (db_contrib_ee + db_contrib_er) / contrib_wage_bill
		generate double contribution_rate_dc    = dc_contrib_total / dc_covered_wage_bill
		generate double share_dc_at_ceiling     = dc_at_ceiling / dc_contributors
	}
end

*---------------------------------------------------------------------------------------------------
* prost_diag_pen_amount_rates: rates of the pension amount tables (block 5), from the sums
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_pen_amount_rates
program define prost_diag_pen_amount_rates
	quietly {
		generate double avg_pension             = benefit_sum / benefit_n
		generate double avg_new_pension         = new_benefit_sum / new_benefit_n
		generate double replacement_rate_new    = new_ref_benefit_sum / new_ref_wage_sum
		generate double avg_lumpsum             = lumpsum_sum / lumpsum_n
		generate double topup_per_person        = topup_spending / topup_n
	}
end

*---------------------------------------------------------------------------------------------------
* prost_diag_export: builds and writes the tables and the checks (after the two yearly loops)
*---------------------------------------------------------------------------------------------------
capture program drop prost_diag_export
program define prost_diag_export
	if "${diagnostics}" != "1" exit
	noisily display as text "Diagnostics: writing the tables Diag-*.csv..."
	local out "${outdir}\1_PROSTv2-${simname}-Diag"
	local afs "${diag_aff_sums}"
	local pns "${diag_pen_sums}"
	capture postclose diag_chk
	prost_tempfile diag_chk_file
	postfile diag_chk str24 check str244 what double(n_cells n_outside max_abs) str24 tolerance using ${diag_chk_file}, replace

	*** Block 1: people of the country
	prost_diag_population
	prost_diag_check, name("life_expectancy") what("Life expectancy from the mortality rates minus the life expectancy file, years (cells: year x sex x age)") ///
		sel("gender != 99 & age != 999") val("life_exp_diff") lim("0.01") tol("0.01 years")
	prost_diag_labels
	quietly export delimited using "`out'-1-Population.csv", replace

	*** Block 2: people of the scheme - affiliates
	quietly {
		clear
		foreach f of global diag_aff_files {
			append using "`f'"
		}
	}
	quietly count
	if r(N) > 0 {
		tempfile affall aff2a
		quietly save `affall'
		// 2A: year x sex x age x pension class
		quietly gcollapse (sum) `afs', by(year gender age pension_class)
		prost_diag_rollup, dims(gender age pension_class) codes(99 999 99) sums(`afs')
		prost_diag_lag, keys(gender pension_class) vars(aff_end) zero(`afs')
		quietly generate double diff_flow = aff_continuing - aff_end_prev
		quietly merge m:1 year gender age using ${diag_pop_tab}, keepusing(population) keep(1 3) nogenerate
		prost_diag_aff_rates
		quietly generate double coverage_affiliates = alive / population
		quietly generate double coverage_active     = active / population
		order year gender pension_class age `afs' aff_end_prev diff_flow population
		sort year gender pension_class age
		quietly save `aff2a'
		prost_diag_check, name("affiliates_flow") what("Affiliates carried over minus those still affiliated at the end of last year, one year younger (cells: year x sex x age x class, from the second year)") ///
			sel("gender != 99 & age != 999 & pension_class != 99 & year > ${startyear}") val("diff_flow") lim("1e-6 * max(1, abs(aff_continuing))") tol("1e-6 relative")
		prost_diag_check, name("affiliates_deaths_year") what("Deaths of affiliates: (deaths - expected) / standard deviation (cells: year x sex, all ages)") ///
			sel("gender != 99 & age == 999 & pension_class == 99 & deaths_var > 0 & deaths_expected^2 / deaths_var >= 5") val("deaths_z") lim("4") tol("4 (5+ records expected)")
		// [Marola, 8 Dec 2026] CHANGE: limit 1 + outputs.diagnostics_coverage_tolerance (setting diag_cov_tol; 0 when absent),
		// for sampling noise of weighted records. Original lines:
		//	prost_diag_check, name("coverage") what("Affiliates alive / population of the population file (cells: year x sex x age); outside: above 1") ///
		//		sel("gender != 99 & age != 999 & pension_class == 99") val("coverage_affiliates") lim("1") tol("1")
		local cov_tol 0
		if "${diag_cov_tol}" != "" & "${diag_cov_tol}" != "." local cov_tol ${diag_cov_tol}
		local cov_lim = 1 + `cov_tol'
		prost_diag_check, name("coverage") what("Affiliates alive / population of the population file (cells: year x sex x age); outside: above `cov_lim' (1 + tolerance)") ///
			sel("gender != 99 & age != 999 & pension_class == 99") val("coverage_affiliates") lim("`cov_lim'") tol("`cov_lim'")
		preserve
			quietly keep if gender != 99 & age != 999 & pension_class == 99
			quietly gcollapse (sum) deaths deaths_expected deaths_var, by(gender age)
			quietly generate double deaths_z = (deaths - deaths_expected) / sqrt(deaths_var)
			prost_diag_check, name("affiliates_deaths_age") what("Deaths of affiliates: (deaths - expected) / standard deviation (cells: sex x age, all years)") ///
				sel("deaths_var > 0 & deaths_expected^2 / deaths_var >= 5") val("deaths_z") lim("4") tol("4 (5+ records expected)")
		restore
		prost_diag_labels
		quietly export delimited using "`out'-2A-Affiliates-by-age.csv", replace

		// 2B: year x sex x wage decile of the year x pension class
		quietly use `affall', clear
		quietly gcollapse (sum) `afs', by(year gender wage_decile_year pension_class)
		prost_diag_rollup, dims(gender wage_decile_year pension_class) codes(99 99 99) sums(`afs')
		prost_diag_aff_rates
		order year gender pension_class wage_decile_year `afs'
		sort year gender pension_class wage_decile_year
		prost_diag_labels
		quietly export delimited using "`out'-2B-Affiliates-by-decile.csv", replace

		// 2C: year x sex x 5-year age group x wage decile of the year x pension class (totals over sex and class only)
		quietly use `affall', clear
		quietly generate int age_grp = floor(age / 5) * 5
		quietly gcollapse (sum) `afs', by(year gender age_grp wage_decile_year pension_class)
		prost_diag_rollup, dims(gender pension_class) codes(99 99) sums(`afs')
		prost_diag_aff_rates
		order year gender pension_class age_grp wage_decile_year `afs'
		sort year gender pension_class age_grp wage_decile_year
		prost_diag_labels
		quietly export delimited using "`out'-2C-Affiliates-by-age-group-and-decile.csv", replace
	}

	*** Block 2: people of the scheme - pensions
	quietly {
		clear
		foreach f of global diag_pen_files {
			append using "`f'"
		}
	}
	quietly count
	if r(N) > 0 {
		tempfile penall pen2d
		quietly save `penall'
		// 2D: year x sex x age x pension class x pension type
		quietly gcollapse (sum) `pns', by(year gender age pension_class pension_type)
		prost_diag_rollup, dims(gender age pension_class pension_type) codes(99 999 99 99) sums(`pns')
		prost_diag_lag, keys(gender pension_class pension_type) vars(alive_end ending) zero(`pns')
		quietly generate double expected_start = alive_end_prev - ending_prev
		quietly generate double diff_flow      = stock_start - expected_start
		prost_diag_pen_rates
		order year gender pension_class pension_type age `pns' alive_end_prev ending_prev expected_start diff_flow
		sort year gender pension_class pension_type age
		quietly save `pen2d'
		prost_diag_check, name("pensions_flow") what("Pensions at the start of the year minus those alive at the end of last year, one year younger, less those ended (cells: year x sex x age x class x type, from the second year)") ///
			sel("gender != 99 & age != 999 & pension_class != 99 & pension_type != 99 & year > ${startyear}") val("diff_flow") lim("1e-6 * max(1, abs(stock_start))") tol("1e-6 relative")
		prost_diag_check, name("pensions_deaths_year") what("Deaths of pensioners: (deaths - expected) / standard deviation (cells: year x sex, all ages, classes and types)") ///
			sel("gender != 99 & age == 999 & pension_class == 99 & pension_type == 99 & deaths_var > 0 & deaths_expected^2 / deaths_var >= 5") val("deaths_z") lim("4") tol("4 (5+ records expected)")
		prost_diag_check, name("pensions_start_year") what("Pension records with no start year or a start year after the year (cells: year)") ///
			sel("gender == 99 & age == 999 & pension_class == 99 & pension_type == 99") val("start_other") lim("0") tol("0")
		preserve
			quietly keep if gender != 99 & age != 999 & pension_class == 99 & pension_type == 99
			quietly gcollapse (sum) deaths deaths_expected deaths_var, by(gender age)
			quietly generate double deaths_z = (deaths - deaths_expected) / sqrt(deaths_var)
			prost_diag_check, name("pensions_deaths_age") what("Deaths of pensioners: (deaths - expected) / standard deviation (cells: sex x age, all years)") ///
				sel("deaths_var > 0 & deaths_expected^2 / deaths_var >= 5") val("deaths_z") lim("4") tol("4 (5+ records expected)")
		restore
		prost_diag_labels
		quietly export delimited using "`out'-2D-Pensions-by-age.csv", replace

		// New pensions: those who left the affiliates with a pension or a lump sum (or with nothing, when the scenario
		// keeps zero pensions) and the new disabled = new old-age and disability pensions (cells: year x sex x age, all classes)
		capture confirm file `aff2a'
		if _rc == 0 {
			quietly use `pen2d', clear
			quietly keep if gender != 99 & age != 999 & pension_class == 99 & inlist(pension_type, 1, 2)
			quietly gcollapse (sum) new, by(year gender age)
			tempfile pnew
			quietly save `pnew'
			quietly use `aff2a', clear
			quietly keep if gender != 99 & age != 999 & pension_class == 99
			quietly generate double to_pension = retired_pension + retired_lumpsum + disabled + (${drop_zero_pensions} != 1) * retired_nothing
			quietly keep year gender age to_pension
			quietly merge 1:1 year gender age using `pnew', nogenerate
			quietly replace to_pension = 0 if missing(to_pension)
			quietly replace new = 0 if missing(new)
			quietly generate double diff_new = new - to_pension
			prost_diag_check, name("new_pensions") what("New old-age and disability pensions minus affiliates who left with a pension or lump sum and new disabled (cells: year x sex x age)") ///
				sel("1") val("diff_new") lim("1e-6 * max(1, abs(new))") tol("1e-6 relative")
		}

		// 2E: year x sex x decile at retirement x pension class x pension type
		quietly use `penall', clear
		quietly gcollapse (sum) `pns', by(year gender wage_decile_ret pension_class pension_type)
		prost_diag_rollup, dims(gender wage_decile_ret pension_class pension_type) codes(99 99 99 99) sums(`pns')
		prost_diag_pen_rates
		order year gender pension_class pension_type wage_decile_ret `pns'
		sort year gender pension_class pension_type wage_decile_ret
		prost_diag_labels
		quietly export delimited using "`out'-2E-Pensions-by-decile.csv", replace
	}

	*** [Marola, 7 Dec 2026] Blocks 3 to 7: money (wages, accounts, pension amounts, flows) and the aggregate indicators
	prost_diag_money_export "`out'" "`affall'" "`penall'"

	*** Checks
	postclose diag_chk
	quietly use ${diag_chk_file}, clear
	quietly export delimited using "`out'-0-Checks.csv", replace
	noisily list check n_cells n_outside max_abs tolerance, noobs abbreviate(24) clean
	clear
	capture macro drop diag_acc_on_*
	capture macro drop diag_dc_ceil_*
end
