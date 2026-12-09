*===================================================================================================
* PROSTv2 engine module: blocks/flat_component.do
* Purpose : Three rule blocks added for Albania (18 Nov 2026), each switched on by the compiled spec:
*           1. accrual.flat_component: an amount added to the earnings-related part of the pension,
*              pension = reference wage x rate + amount x min(service / full service, cap);
*              early and late adjustments apply to it as to the earnings-related part.
*           2. indexation.decided_rates: increases of pensions in payment already decided, by year.
*           3. Retirement ages that are not whole years: a date of birth within the year (age_frac).
* Inputs  : compiled tables db_flat_component, db_flat_service, db_index_decided; settings db_flat_on,
*           grow_db_flat, db_fractional_ages
* Outputs : globals db_flat_* of the year; variable db_flat_part; variable age_frac
* Programs: prost_load_flat_component        once: the tables into globals
*           prost_year_flat_component <yr>   amount and full service in force this year
*           prost_flat_part <target> <service> <years early> <reduction> <years late>
*           prost_age_frac                   date of birth within the year for members who have none
*           Rule values come only from the compiled spec, never from this file.
*===================================================================================================
capture program drop prost_load_flat_component
program define prost_load_flat_component
	//	Decided increases of pensions in payment: one global per year (empty = the formula applies)
	import delimited using "${paramdir}/db_index_decided.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	global db_index_decided_years ""
	forvalues i = 1/`=_N' {
		local y = year[`i']
		global db_index_decided_`y' = rate[`i']
		global db_index_decided_years "${db_index_decided_years} `y'"
	}

	if "${db_flat_on}" != "1" exit
	//	Amount: one row per dated step (currency a month)
	import delimited using "${paramdir}/db_flat_component.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	quietly levelsof year, local(ys)
	global db_flat_years "`ys'"
	quietly summarize year, meanonly
	global db_flat_max_year = r(max)
	forvalues i = 1/`=_N' {
		local y = year[`i']
		global db_flat_amount_`y'   = flat_amount[`i']
		global db_flat_pro_rata_`y' = flat_pro_rata[`i']
		global db_flat_cap_`y'      = flat_cap[`i']
	}
	//	Service that gives the full amount: one row per year between its first and last step
	import delimited using "${paramdir}/db_flat_service.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	global db_flat_svc_min_year = .
	if _N > 0 {
		quietly summarize year, meanonly
		global db_flat_svc_min_year = r(min)
		global db_flat_svc_max_year = r(max)
		forvalues i = 1/`=_N' {
			local y = year[`i']
			global db_flat_full_m_`y' = full_after_male[`i']
			global db_flat_full_f_`y' = full_after_female[`i']
		}
	}
end

capture program drop prost_year_flat_component
program define prost_year_flat_component
	args yr
	if "${db_flat_on}" != "1" exit
	//	Amount: from the table up to its last step (the latest step at or before the year); afterwards the
	//	running value, grown at the end of each year by the rule of the spec (prost_threshold_indexation)
	if `yr' <= ${db_flat_max_year} | `yr' == ${startyear} {
		local src : word 1 of ${db_flat_years}
		foreach t of global db_flat_years {
			if `t' <= `yr' local src = `t'
		}
		global db_flat_amount   = ${db_flat_amount_`src'}
		global db_flat_pro_rata = ${db_flat_pro_rata_`src'}
		global db_flat_cap      = ${db_flat_cap_`src'}
	}
	if !missing(${db_flat_svc_min_year}) {
		local y = min(max(`yr', ${db_flat_svc_min_year}), ${db_flat_svc_max_year})
		global db_flat_full_m = ${db_flat_full_m_`y'}
		global db_flat_full_f = ${db_flat_full_f_`y'}
	}
end

*	prost_flat_part <target> <service in years> <years early> <reduction per year> <years late>
*	target = amount x share of service x early factor x late factor (the factors of blocks/accrual.do)
capture program drop prost_flat_part
program define prost_flat_part
	args target svc_x early_x pen_x late_x
	quietly {
		capture confirm variable `target'
		if _rc generate double `target' = .
		if ${db_flat_pro_rata} == 1 {
			replace `target' = ${db_flat_amount} * (`svc_x') / ${db_flat_full_m} if gender == 1
			replace `target' = ${db_flat_amount} * (`svc_x') / ${db_flat_full_f} if gender == 2
			if !missing(${db_flat_cap}) replace `target' = min(`target', ${db_flat_amount} * ${db_flat_cap}) if !missing(`target')
		}
		else replace `target' = ${db_flat_amount}
		replace `target' = `target' * max(1 - (`early_x') * (`pen_x'), 0)
		if ${db_late_method} == 1 replace `target' = `target' * (1 + ${db_late_increment} * min(`late_x', ${db_late_max_years}))
		replace `target' = max(`target', 0)
	}
end

*	Date of birth within the year, as the share of the year after the birthday (0 to 1): a member is
*	age + age_frac years old at the end of the year. Drawn once for each member; used only when a
*	retirement age is not a whole number (db_fractional_ages = 1), so other countries draw nothing.
capture program drop prost_age_frac
program define prost_age_frac
	if "${db_fractional_ages}" != "1" exit
	capture confirm variable age_frac
	if _rc generate float age_frac = .
	replace age_frac = runiform() if missing(age_frac)
end
