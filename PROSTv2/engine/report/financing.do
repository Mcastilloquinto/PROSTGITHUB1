*===================================================================================================
* PROSTv2 engine module: report/financing.do
* Purpose : Financing report: contributions, spending, administration, balance, share of GDP.
* Inputs  : postfiles, db rates, macro_database (GDP), gdp_shares
* Outputs : Financing.csv
* Origin  : legacy engine lines 5082-5138, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_financing. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_financing
program define prost_financing
//	MOZ: FINANCING REPORT - contributions, pension spending, administration and balance by year (MZN a year, and % of GDP)
	postclose ${fin_aff}
	postclose ${fin_pen}
	postclose ${fin_grant}
	// Invalidity and Life Insurance (survivors of DC members, blocks/survivors_dc.do): its own columns, zero when the
	// block is off (user decision of 19 Nov 2026: in Financing.csv, not in a report of its own)
	local siv_vars "premium deaths_dc covered_dc capital_sums imss_cost excess_raised excess_lump heirs_lump new_pensions_annual"
	if "${dc_survivor_mode}" == "2" postclose ${fin_siv}
	preserve
		use ${fin_grant_file}, clear
		if _N > 0 collapse (sum) spend_death_grant, by(year)		// (empty when there is no death grant)
		prost_tempfile fin_grant_sum
		save ${fin_grant_sum}
		use ${fin_aff_file}, clear
		merge 1:1 year using ${fin_pen_file}, nogenerate
		merge 1:1 year using ${fin_grant_sum}, keep(1 3) nogenerate
		replace spend_death_grant = 0 if missing(spend_death_grant)
		if "${dc_survivor_mode}" == "2" {
			merge 1:1 year using ${fin_siv_file}, keep(1 3) nogenerate
			foreach v of local siv_vars {
				rename `v' siv_`v'
			}
		}
		else {
			foreach v of local siv_vars {
				generate double siv_`v' = 0
			}
		}
		foreach v of local siv_vars {
			replace siv_`v' = 0 if missing(siv_`v')
		}
		// Balance of the insurance: premium less what it pays (capital sums less the accounts)
		generate double siv_balance = siv_premium - siv_imss_cost
		// Funded DC class (blocks/dc_guarantee.do; options B, G and G2 of Marola; user decision of 24 Nov 2026: in
		// Financing.csv, not in a report of its own): contributions of the DC class by payer and the payments of DC
		// old-age pensions by payer. Only for schemes with a funded DC class (no dc_* columns otherwise).
		local dc_cols ""
		if ${has_dc} == 1 {
			postclose ${fin_dca}
			postclose ${fin_dcp}
			merge 1:1 year using ${fin_dca_file}, keep(1 3) nogenerate
			merge 1:1 year using ${fin_dcp_file}, keep(1 3) nogenerate
			local dc_cols "dc_contributors dc_covered_wage_bill dc_contrib_employer dc_contrib_employee dc_contrib_government dc_cuota_social dc_contrib_total dc_at_ceiling dc_n_oldage dc_paid_total dc_paid_accounts dc_paid_state dc_n_state dc_n_guarantee dc_balance_guarantee dc_balance_left_at_death dc_n_stock_state"
			foreach v of local dc_cols {
				replace `v' = 0 if missing(`v')
			}
		}
		foreach v in pay_periods rate_ee rate_er_legal rate_er_paid admin_share {
			generate double `v' = .
		}
		quietly levelsof year, local(fin_yrs)
		foreach y of local fin_yrs {
			local yp = min(`y', ${db_policy_max_year})
			replace pay_periods   = ${db_pay_periods_`yp'}                    if year == `y'
			replace rate_ee       = ${db_contribution_rate_ee_`yp'} / 100      if year == `y'
			replace rate_er_legal = ${db_contribution_rate_er_`yp'} / 100      if year == `y'
			replace rate_er_paid  = ${db_contrib_rate_er_paid_`yp'} / 100 if year == `y'
			replace admin_share   = ${db_admin_cost_share_`yp'} / 100          if year == `y'
		}
		generate double contrib_employee       = contrib_wage_bill * rate_ee
		generate double contrib_employer       = contrib_wage_bill * rate_er_paid
		generate double contrib_employer_legal = contrib_wage_bill * rate_er_legal
		generate double revenue                = contrib_employee + contrib_employer
		generate double spending               = spend_oldage + spend_survivor + spend_other + spend_death_grant
		// Multi-pillar [Marola, 6 Dec 2026]; each program exits at once when its rule is not used:
		prost_second_tier_financing			// first pillar apart from the accounts (revenue, spending, new columns)
		prost_non_contributory_financing	// columns of the non-contributory pension (not in spending)
		prost_financing_by_class			// [Marola, 6 Dec 2026] spending_db, spending_dc; _acc_paid (below)
		generate double admin_costs            = admin_share * revenue
		// CORRECTION [Marola, 6 Dec 2026]: the old-age pensions paid from the individual accounts (_acc_paid =
		// dc_paid_accounts; 0 without a funded DC class, and with a second pillar, where spending is already that of the
		// first pillar) are not paid by the scheme or by the Treasury, so balance and treasury_transfer leave them out.
		// spending keeps them (spending = spending_db + spending_dc). In MEX_baseline (6 Dec 2026) they were 32.1 of the
		// 33.4% of the wage bill of spending in 2104. The part of the guaranteed pension paid by the state
		// (dc_paid_state) stays in balance.
		// Original: generate double balance                = revenue - spending - admin_costs
		generate double balance                = revenue - (spending - _acc_paid) - admin_costs
		drop _acc_paid
		// [Marola, 8 Dec 2026] NEW: rules <db>.account_at_award (blocks/db_account_at_award.do): columns db_acct_awards,
		// db_acct_to_member, db_acct_to_government; the transfer to the government is added to balance. Nothing when off.
		prost_db_account_financing
		// [Marola, 8 Dec 2026] NEW: claim_without_service.unclaimed_from_age (blocks/unclaimed_accounts.do): columns
		// unclaimed_accounts, unclaimed_to_fund, unclaimed_to_member. balance does not change. Nothing when off.
		prost_unclaimed_financing
		generate double treasury_transfer      = max(-balance, 0)
		prost_tempfile fin_tmp
		save ${fin_tmp}
		// GDP of the macro assumptions, when the scenario asks for GDP shares (gdp_shares)
		if ${gdp_shares} == 1 {
			use year gdp_lcu_billions using ${macro_database}, clear
			merge 1:1 year using ${fin_tmp}, keep(2 3) nogenerate
		}
		else {
			use ${fin_tmp}, clear
			generate double gdp_lcu_billions = .
		}
		foreach v in revenue contrib_employee contrib_employer spending spend_oldage spend_survivor spend_death_grant admin_costs balance treasury_transfer {
			generate double `v'_pct_gdp = 100 * `v' / (gdp_lcu_billions * 1e9)
		}
		foreach v in siv_premium siv_imss_cost spend_survivor_insurer {
			generate double `v'_pct_gdp = 100 * `v' / (gdp_lcu_billions * 1e9)
		}
		if ${has_dc} == 1 {
			foreach v in dc_contrib_total dc_contrib_government dc_paid_accounts dc_paid_state {
				generate double `v'_pct_gdp = 100 * `v' / (gdp_lcu_billions * 1e9)
			}
		}
		// [Marola, 6 Dec 2026] spending_db and spending_dc (only with a funded DC class and no second pillar)
		capture confirm variable spending_dc
		if _rc == 0 {
			foreach v in spending_db spending_dc {
				generate double `v'_pct_gdp = 100 * `v' / (gdp_lcu_billions * 1e9)
			}
		}
		prost_non_contributory_gdp			// [Marola, 6 Dec 2026] nothing when the rules have no non-contributory pension
		// spend_survivor: survivor pensions paid by the scheme (in spending); spend_survivor_insurer: paid by private
		// insurers from capital sums (not in spending; their cost to the insurance is siv_imss_cost)
		order year contributors n_oldage n_survivor n_survivor_insurer n_other wage_bill contrib_wage_bill pay_periods rate_ee rate_er_legal rate_er_paid ///
			contrib_employee contrib_employer contrib_employer_legal revenue spend_oldage spend_survivor spend_other spend_death_grant spending ///
			admin_costs balance treasury_transfer spend_survivor_insurer ///
			siv_premium siv_deaths_dc siv_covered_dc siv_capital_sums siv_imss_cost siv_excess_raised siv_excess_lump siv_heirs_lump ///
			siv_new_pensions_annual siv_balance `dc_cols' gdp_lcu_billions
		capture order spending_db spending_dc, after(spending)		// [Marola, 6 Dec 2026] when there is a DC class
		sort year
		export delimited using "${outdir}\1_PROSTv2-${simname}-Financing.csv", replace
		noisily list year contributors n_oldage n_survivor revenue spending balance balance_pct_gdp, noobs abbreviate(14)
	restore
end

*---------------------------------------------------------------------------------------------------
* NEW [Marola, 6 Dec 2026]: spending of the DB and DC classes, and the old-age pensions paid from the individual
* accounts. Called inside prost_financing with the report in memory, after spending. The two columns are made only for
* a scheme with a funded DC class and no second pillar (with a second pillar, spending is already that of the first
* pillar: blocks/second_tier.do). Nothing changes for a scheme without a DC class.
*   spending_dc  pensions of the DC class (pension_class 2) in spending: old-age (dc_paid_accounts + dc_paid_state)
*                and disability. Survivors of DC members are paid by insurers (spend_survivor_insurer), not in spending.
*   spending_db  the rest of spending: pensions of the DB class and the death grants
*   _acc_paid    old-age pensions paid from the accounts (dc_paid_accounts), taken out of balance; not reported
*---------------------------------------------------------------------------------------------------
capture program drop prost_financing_by_class
program define prost_financing_by_class
	quietly {
		generate double _acc_paid = 0
		if ${has_dc} == 1 & "${tier2_on}" != "1" {
			generate double spending_dc = spend_oldage_dc + spend_other_dc
			generate double spending_db = spending - spending_dc
			replace _acc_paid = dc_paid_accounts
		}
		drop spend_oldage_dc spend_other_dc
	}
end
