*===================================================================================================
* PROSTv2 engine module: blocks/dc_guarantee.do
* Purpose : Funded DC scheme - who pays a pension below the guaranteed minimum, and the DC columns of
*           Financing.csv (dc_*; report/financing.do): contributions by payer and DC old-age pensions by payer.
* Origin  : options B, G and G2 of Marola (5 and 11 Nov 2026), folded into PROSTv2 on 23 Nov 2026.
* Rules   : minimum_pension.paid_when of the funded scheme
*             every_year (default)  the state pays the difference to the guaranteed pension from the first payment
*                                   (gov_minpen_subsidy at award, indexed with the pension) - as before;
*             account_exhausted     the pension is paid in full from the account (programmed withdrawal) while the
*                                   balance lasts; the state pays what the balance cannot (Mexico, LSS 97 art. 170-172).
*           minimum_pension.stock_paid_by_government: the DC old-age pensions of the base-year file are paid by the
*             state (guaranteed pensions whose accounts ran out before the base year).
* Programs: prost_dc_report_setup            once: postfiles of the DC report (only when has_dc)
*           prost_dc_contributions <year>    affiliate loop: contributions of the DC class by payer
*           prost_dc_guarantee <year>        pensioner loop: account balances of guaranteed pensions; payments by payer
* Settings: dc_guar_mode (1 every year, 2 account exhausted), dc_guar_stock (0/1), dc_net_return_<year>, db_pay_periods
*===================================================================================================
capture program drop prost_dc_report_setup
program define prost_dc_report_setup
	if ${has_dc} != 1 exit
	global fin_dca __prost_fin_dca
	global fin_dcp __prost_fin_dcp
	prost_tempfile fin_dca_file fin_dcp_file
	postfile ${fin_dca} int year double(dc_contributors dc_covered_wage_bill dc_contrib_employer dc_contrib_employee ///
		dc_contrib_government dc_cuota_social dc_contrib_total dc_at_ceiling) using ${fin_dca_file}, replace
	postfile ${fin_dcp} int year double(dc_n_oldage dc_paid_total dc_paid_accounts dc_paid_state dc_n_state ///
		dc_n_guarantee dc_balance_guarantee dc_balance_left_at_death dc_n_stock_state) using ${fin_dcp_file}, replace
end

*---------------------------------------------------------------------------------------------------
* Affiliate loop, after prost_funded_dc: the contributions of the year (annual amounts per person, weighted)
*---------------------------------------------------------------------------------------------------
capture program drop prost_dc_contributions
program define prost_dc_contributions
	args yr
	if ${has_dc} != 1 exit
	global dc_net_return_`yr' = ${dc_net_return}		// the pensioner loop runs after the affiliate loop
	quietly {
		tempvar on
		generate byte `on' = pension_class == 2 & dens > 0 & !missing(dc_total_contrib)
		// OPTION [Marola, 6 Dec 2026]: with a second pillar (links second_tier) everybody is in class 1; the dc_ contribution
		// columns are then those of the members of the second pillar who contribute to their account
		if "${tier2_on}" == "1" replace `on' = tier2 == 1 & dens > 0 & !missing(dc_total_contrib) & dc_total_contrib > 0
		local list ""
		local i = 0
		foreach v in weight dc_covered_wage dc_employer_ssc dc_employee_ssc dc_government_ssc gov_subsidy dc_total_contrib ceiling {
			local ++i
			tempvar w
			tempname s`i'
			if "`v'" == "weight" generate double `w' = weight if `on'
			else if "`v'" == "dc_covered_wage" generate double `w' = weight * dc_covered_wage * dens if `on'
			// CORRECTION [Marola, 6 Dec 2026]: the count of members at the ceiling compares the wage with the ceiling. The base
			// (dc_covered_wage) is stored with 7 digits (set type float) and the ceiling is a global with all its digits, so
			// base >= ceiling was false for everybody whenever the ceiling rounds up in 7 digits: 0 in 34 of the 80 years of the
			// run MEX_baseline of 6 Dec 2026, about 1.2 million in the others. Report column only; no amount changes.
			// Original: else if "`v'" == "ceiling" generate double `w' = weight if `on' & dc_covered_wage >= ${dc_covered_wage_max} & !missing(${dc_covered_wage_max})
			else if "`v'" == "ceiling" generate double `w' = weight if `on' & wage >= ${dc_covered_wage_max} & !missing(wage) & !missing(${dc_covered_wage_max})
			else generate double `w' = weight * `v' if `on'
			// (with contribution_base.above the same count holds: the line of package 2 for that case is no longer needed)
			summarize `w', meanonly
			scalar `s`i'' = r(sum)
			local list "`list' (`s`i'')"
			drop `w'
		}
		drop `on'
	}
	post ${fin_dca} (`yr') `list'
end

*---------------------------------------------------------------------------------------------------
* Pensioner loop, after prost_indexation_in_payment: the year's payments of DC old-age pensions by payer
*---------------------------------------------------------------------------------------------------
capture program drop prost_dc_guarantee
program define prost_dc_guarantee
	args yr
	if ${has_dc} != 1 exit
	quietly {
		capture confirm variable dc_guar
		if _rc {
			generate byte dc_guar = 0
			generate double dc_balance = 0
			generate byte dc_stock_state = 0
		}
		capture confirm variable iacc
		if _rc generate double iacc = .
		replace dc_guar = 0 if missing(dc_guar)
		replace dc_balance = 0 if missing(dc_balance)
		replace dc_stock_state = 0 if missing(dc_stock_state)
		tempvar alive pay acc state
		generate byte `alive' = status != 99 & !missing(pension_benefit) & pension_benefit > 0
		// Option G2: the DC old-age pensions of the base-year file are paid by the state
		if ${dc_guar_stock} == 1 & `yr' == ${startyear} {
			replace dc_stock_state = 1 if pensioner_source == "observed" & pension_class == 2 & pension_type == 1
			replace gov_minpen_subsidy = pension_benefit if dc_stock_state == 1
		}
		if ${dc_guar_stock} == 1 replace gov_minpen_subsidy = pension_benefit if dc_stock_state == 1
		// Option G: the guaranteed pensions that start this year enter with the balance of the account (iacc, with the
		// return of the year); the balances carried from before earn the net return of the year
		if ${dc_guar_mode} == 2 {
			replace dc_balance = dc_balance * (1 + ${dc_net_return_`yr'}) if dc_guar == 1 & startyear < `yr'
			replace dc_guar = 1 if startyear == `yr' & pension_class == 2 & pension_type == 1 & pensioner_source == "projected" ///
				& gov_minpen_subsidy > 0 & !missing(gov_minpen_subsidy) & dc_guar == 0
			replace dc_balance = max(iacc, 0) if dc_guar == 1 & startyear == `yr' & !missing(iacc)
		}
		generate double `pay'   = cond(`alive', pension_benefit * ${db_pay_periods}, 0)
		generate double `acc'   = `pay' - gov_minpen_subsidy * ${db_pay_periods}
		replace `acc' = `pay' if missing(gov_minpen_subsidy)
		if ${dc_guar_mode} == 2 {
			// The balance pays the whole pension while it lasts; the state pays what it cannot. Nothing is paid in the
			// year of death: the balance left leaves the system (heirs)
			replace `acc' = min(dc_balance, `pay') if dc_guar == 1
			replace dc_balance = dc_balance - `acc' if dc_guar == 1
			replace gov_minpen_subsidy = (`pay' - `acc') / ${db_pay_periods} if dc_guar == 1 & `alive'
		}
		generate double `state' = `pay' - `acc'
		local sel "pension_class == 2 & pension_type == 1"
		local list ""
		local i = 0
		foreach e in "weight * `alive'" "weight * `pay'" "weight * `acc'" "weight * `state'" "weight * (`state' > 0) * `alive'" ///
					"weight * dc_guar * `alive'" "weight * dc_balance * dc_guar * `alive'" "weight * dc_balance * dc_guar * (status == 99)" ///
					"weight * dc_stock_state * `alive'" {
			local ++i
			tempvar w
			tempname s`i'
			generate double `w' = `e' if `sel'
			summarize `w', meanonly
			scalar `s`i'' = r(sum)
			local list "`list' (`s`i'')"
			drop `w'
		}
		replace dc_balance = 0 if status == 99
		drop `alive' `pay' `acc' `state'
	}
	post ${fin_dcp} (`yr') `list'
end
