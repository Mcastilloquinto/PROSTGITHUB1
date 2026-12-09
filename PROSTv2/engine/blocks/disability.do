*===================================================================================================
* PROSTv2 engine module: blocks/disability.do
* Purpose : Block disability of the DB scheme (stage D1 of docs/disability_proposal.md, 19 Nov 2026).
*           A covered affiliate below the normal age becomes disabled with the incidence rate of their sex
*           and age (scenario disability_behaviour.incidence_file), leaves the affiliates (status 3) and
*           receives a disability pension (pension type 2), kept for life (user decision of 19 Nov 2026).
*           Pension: the old-age formula on the service to date, without the early-retirement reduction;
*             full degree: at least minimum share x contribution floor of the year;
*             condition not met (full degree): full x service / service needed, with the minimum service
*               of when_condition_not_met (pro_rata_service), else no pension;
*             partial degree: partial share x full, only when the condition is met (requires_condition);
*             with care: full or reduced + care share x last wage (wage of the year, else the reference wage).
*           Covered: pension_class 1 (DB), status 1, below the normal age, at least the minimum service
*           (the reduced pension's minimum, or the service needed when there is no reduced pension; the
*           young's service below below_age.age), and contributions shortly before onset: contributed this
*           year, or a period without contributions of at most (within_years - min_service) years, or the
*           waiver service of the year.
*           With the block off (dis_on != 1) nothing is drawn: no random number is used.
* Inputs  : compiled table db_disability.csv; settings dis_on, dis_incidence_data, dis_mort_mult, dis_mort_data
* Outputs : status 3, db_pension_benefit of the disabled; mortality of disability pensioners
* Programs: prost_load_disability          once: rule table into globals, incidence and mortality files
*           prost_disability <year>        draws and awards (affiliate loop, after the retirement step)
*           prost_disability_amount        pension of the rows with dis_degree (1 full, 2 partial, 3 full with care)
*           prost_disabled_mortality       pensioner loop: mortality x multiplier for pension type 2
*           Rule values come only from the compiled spec and scenario, never from this file.
*===================================================================================================
capture program drop prost_load_disability
program define prost_load_disability
	if "${dis_on}" != "1" exit
	//	Rule values by year
	import delimited using "${paramdir}/db_disability.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	// A column with no value (e.g. no waiver, no minimum) is read as text: make it a missing number
	foreach v of varlist _all {
		capture confirm numeric variable `v'
		if _rc {
			quietly replace `v' = "." if `v' == ""
			quietly destring `v', replace
		}
	}
	quietly summarize year, meanonly
	global dis_min_year = r(min)
	global dis_max_year = r(max)
	foreach v in req_share req_from_age req_years young_age young_years recent_years recent_window waiver_male waiver_female ///
		partial_share partial_needs_condition reduced_pro_rata reduced_min_years min_share_floor care_share {
		forvalues i = 1/`=_N' {
			local y = year[`i']
			global dis_`v'_`y' = `v'[`i']
		}
	}
	//	Incidence by sex and age
	cd "${indir}"
	import delimited using "${dis_incidence_data}", clear asdouble varnames(1) case(preserve)
	keep gender age rate share_partial share_care
	rename (rate share_partial share_care) (dis_rate dis_sh_partial dis_sh_care)
	isid gender age
	prost_tempfile dis_inc_db
	save ${dis_inc_db}, replace
	//	Mortality multiplier by sex and age (when the scenario gives a file)
	if "${dis_mort_data}" != "" {
		import delimited using "${dis_mort_data}", clear asdouble varnames(1) case(preserve)
		keep gender age multiplier
		rename multiplier dis_mult
		isid gender age
		prost_tempfile dis_mort_db
		save ${dis_mort_db}, replace
	}
	noisily display as text "Disability block on: rules ${dis_min_year}-${dis_max_year}, incidence ${dis_incidence_data}"
end

capture program drop prost_disability_year
program define prost_disability_year
	args yr
	local y = min(max(`yr', ${dis_min_year}), ${dis_max_year})
	foreach v in req_share req_from_age req_years young_age young_years recent_years recent_window waiver_male waiver_female ///
		partial_share partial_needs_condition reduced_pro_rata reduced_min_years min_share_floor care_share {
		global dis_`v' = ${dis_`v'_`y'}
	}
end

*	Pension of the rows with dis_degree (1 full, 2 partial, 3 full with care). Uses age gender los yos reference_wage
*	wage db_standard_rate db_late_bonus db_min_service_req db_accrual_max, the flat component (if on) and the
*	globals dis_* of the year and db_covered_wage_min. Creates dis_need (service needed, years), dis_met, dis_pension.
capture program drop prost_disability_amount
program define prost_disability_amount
	quietly {
		capture drop dis_need
		capture drop dis_met
		capture drop dis_pension
		// Service needed: the young's below below_age.age; else a share of the years since an age, plus a fixed period
		generate double dis_need = cond(age < ${dis_young_age}, ${dis_young_years}, max(${dis_req_share} * (age - ${dis_req_from_age}), 0) + ${dis_req_years})
		generate byte   dis_met  = (los / 12 >= dis_need - ${dis_eps}) if !missing(dis_degree)
		// Full pension: the old-age formula on the service to date (rate x service, from the compiled band), no age reduction
		tempvar full flat
		generate double `full' = reference_wage * min(max(db_standard_rate + db_late_bonus * (yos - db_min_service_req), 0), db_accrual_max) if !missing(dis_degree)
		if "${db_flat_on}" == "1" {
			prost_flat_part `flat' "yos" "0" "0" "0"
			replace `full' = `full' + `flat' if !missing(dis_degree)
		}
		generate double dis_pension = .
		// Full degree (1, 3): condition met -> at least the minimum; not met -> reduced pro rata, or nothing
		local floor = 0
		if !missing(${dis_min_share_floor}) local floor = ${dis_min_share_floor} * ${db_covered_wage_min}
		replace dis_pension = max(`full', `floor') if inlist(dis_degree, 1, 3) & dis_met == 1
		if ${dis_reduced_pro_rata} == 1 replace dis_pension = `full' * (los / 12) / dis_need ///
			if inlist(dis_degree, 1, 3) & dis_met == 0 & los / 12 >= ${dis_reduced_min_years} - ${dis_eps} & dis_need > 0
		// Partial degree (2)
		replace dis_pension = ${dis_partial_share} * `full' if dis_degree == 2 & (dis_met == 1 | ${dis_partial_needs_condition} == 0)
		// Care supplement (3): a share of the last wage
		replace dis_pension = dis_pension + ${dis_care_share} * cond(wage > 0 & !missing(wage), wage, reference_wage) if dis_degree == 3 & !missing(dis_pension)
	}
end

capture program drop prost_disability
program define prost_disability
	args yr
	if "${dis_on}" != "1" exit
	prost_disability_year `yr'
	// Age compared with the retirement ages: age, or age + date of birth within the year when an age is not a whole number
	local agex "age"
	if "${db_fractional_ages}" == "1" local agex "(age + age_frac)"
	quietly {
		tempvar cov recent u1 u2 waiver mincov
		// Minimum service to be covered: the reduced pension's minimum, else the service needed; the young's below their age
		generate double `mincov' = cond(${dis_reduced_pro_rata} == 1, ${dis_reduced_min_years}, max(${dis_req_share} * (age - ${dis_req_from_age}), 0) + ${dis_req_years})
		replace `mincov' = ${dis_young_years} if age < ${dis_young_age}
		generate double `waiver' = cond(gender == 1, ${dis_waiver_male}, ${dis_waiver_female})
		generate byte `recent' = 1
		// [Marola, 8 Dec 2026] CORRECTION: the test needs the months since the last contribution. spell_length is the length
		// of the last spell WORKED (labour_market_and_wages.do keeps it unchanged in an idle year, and the base year sets it
		// to 0 for those who did not contribute), so the test was true for every non-contributor with a short or no
		// spell. Now the months since the last contribution kept by the conservation-of-rights blocks are used when they
		// exist (oa_idle_months, eligibility.insured_condition; else surv_idle_months, survivors insured_within); without
		// them the old test is kept, so a run without those blocks gives the same results as before.
		// Original line:
		//	if ${dis_recent_window} > 0 replace `recent' = (dens > 0 & !missing(dens)) | (spell_length <= (${dis_recent_window} - ${dis_recent_years}) * 12) | (los / 12 >= `waiver' & !missing(`waiver'))
		tempvar idle
		generate double `idle' = spell_length
		capture confirm variable oa_idle_months
		if !_rc replace `idle' = oa_idle_months
		else {
			capture confirm variable surv_idle_months
			if !_rc replace `idle' = surv_idle_months
		}
		if ${dis_recent_window} > 0 replace `recent' = (dens > 0 & !missing(dens)) | (`idle' <= (${dis_recent_window} - ${dis_recent_years}) * 12) | (los / 12 >= `waiver' & !missing(`waiver'))
		generate byte `cov' = status == 1 & pension_class == 1 & `recent' == 1 & los / 12 >= `mincov' - ${dis_eps} & ///
			((gender == 1 & `agex' < ${db_retage_male}) | (gender == 2 & `agex' < ${db_retage_female}))
		capture drop dis_rate
		capture drop dis_sh_partial
		capture drop dis_sh_care
		join dis_rate dis_sh_partial dis_sh_care, from(${dis_inc_db}) by(gender age) keep(1 3) nogenerate
		generate double `u1' = runiform() if `cov' == 1
		generate double `u2' = runiform() if `cov' == 1
		capture drop dis_degree
		generate byte dis_degree = .
		replace dis_degree = 1 if `cov' == 1 & `u1' < dis_rate & !missing(dis_rate)
		replace dis_degree = 2 if dis_degree == 1 & `u2' < dis_sh_partial
		replace dis_degree = 3 if dis_degree == 1 & `u2' >= dis_sh_partial & `u2' < dis_sh_partial + dis_sh_care
		prost_disability_amount
		// The disabled with a pension leave the affiliates; those with none (partial degree without the period) stay
		replace status = 3 if !missing(dis_degree) & dis_pension > 0 & !missing(dis_pension)
		replace db_pension_benefit      = dis_pension if status == 3
		replace db_pension_benefit_base = dis_pension if status == 3
		replace dc_pension_benefit = 0 if status == 3
		replace db_gov_pension     = 0 if status == 3
		replace dc_gov_pension     = 0 if status == 3
		replace minimum_pension    = 0 if status == 3
		replace gets_lumpsum       = 0 if status == 3
		replace pension_lumpsum    = 0 if status == 3
		replace db_years_early     = 0 if status == 3
		replace db_years_late      = 0 if status == 3
		replace retire_year        = `yr' if status == 3
		replace retire_month       = 12   if status == 3
		summarize weight if `cov' == 1, meanonly
		local n_cov = r(sum)
		summarize weight if status == 3, meanonly
		local n_dis = r(sum)
		summarize dis_pension [aweight = weight] if status == 3, meanonly
		local m_dis = r(mean)
		summarize weight if status == 3 & dis_met == 0, meanonly
		local n_red = r(sum)
		drop dis_rate dis_sh_partial dis_sh_care dis_degree dis_need dis_met dis_pension
	}
	noisily display as text "Disability `yr': covered affiliates = " %12.0fc `n_cov' " | new disability pensions = " %10.0fc `n_dis' ///
		" (reduced: " %8.0fc `n_red' ") | mean pension = " %10.0fc `m_dis'
end

capture program drop prost_disabled_mortality
program define prost_disabled_mortality
	if "${dis_mort_data}" != "" {
		capture drop dis_mult
		join dis_mult, from(${dis_mort_db}) by(gender age) keep(1 3) nogenerate
		replace mortality = min(mortality * dis_mult, 1) if pension_type == 2 & !missing(dis_mult, mortality)
		drop dis_mult
	}
	else if ${dis_mort_mult} != 1 replace mortality = min(mortality * ${dis_mort_mult}, 1) if pension_type == 2 & !missing(mortality)
end
