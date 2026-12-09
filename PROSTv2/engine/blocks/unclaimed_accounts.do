*===================================================================================================
* PROSTv2 engine module: blocks/unclaimed_accounts.do   [Marola, 8 Dec 2026]
* Purpose : Accounts that nobody claims (scenario key retirement.claim_without_service.unclaimed_from_age).
*
* WHY
*   Members who reach the earliest age of claim without the service for a pension can take their balance
*   (retirement.claim_without_service). In the data few do each year (Mexico: 83,223 pensions refused in 2021 against
*   about 2 million members at risk in the base-year file). The others cannot stay affiliated for ever with a balance
*   (run v7 of Mexico, after_oldest_age: keep: 9.7 million members aged 60 and over waiting in 2050; average age at the
*   lump sum 72 in 2100), and paying all of them a lump sum at the oldest age is not what the data show either (run
*   v6: 29 to 41 percent of the lump sums at 75 against 3.4 percent of the 2021 refusals at 75 and over).
*   Many countries have a rule for accounts that nobody claims. Mexico (decree of 1 May 2024, Fondo de Pensiones para el
*   Bienestar): the balances of inactive accounts of IMSS workers aged 70 or more are transferred to a public fund; the
*   right to claim them does not lapse.
*
* OPTION OFF (default: key absent)
*   Nothing happens, no variable is made.
*
* OPTION ON (needs retirement.claim_without_service)
*   prost_unclaimed_flag, inside prost_retirement after the claims of the year: members who are not eligible for a
*   pension, have reached unclaimed_from_age and did not contribute in the year leave the affiliates (status 2,
*   unclaimed = 1). Members of that age who still contribute stay; they leave as everybody at the oldest age.
*   prost_unclaimed_accounts, after prost_top_up_and_lump_sum: of the flagged members, those who leave without a pension
*   (the option right can still give one) are the unclaimed accounts of the year. With unclaimed_balance_to: fund their
*   lump sum is set to 0 (the balance goes to the fund, not to the member), so they are not counted in the lump sums
*   paid; with member (default) the lump sum is paid to them at that age. Yearly totals go to Financing.csv:
*   unclaimed_accounts (weighted members), unclaimed_to_fund, unclaimed_to_member. The fund is not part of the balance of
*   the scheme: balance and treasury_transfer do not change. Claims made later against the fund are not modelled.
*   Diag-2A: column unclaimed_out (members who left this way); retired_lumpsum includes them, so the lump sums paid to
*   members are retired_lumpsum - unclaimed_out when the balance goes to the fund.
*
* Inputs  : status pension_elig age dens weight pension_lumpsum db_pension_elig dc_pension_elig; settings cws_on,
*           cws_unclaimed_age, cws_unclaimed_to
* Outputs : unclaimed (affiliate data); pension_lumpsum of the unclaimed accounts (fund: 0); postfile of the yearly totals
* Programs: prost_unclaimed_flag <year>        called by prost_retirement (sim/retirement.do)
*           prost_unclaimed_accounts <year>    affiliate loop, after prost_db_account_at_award (run_model.do)
*           prost_unclaimed_financing          inside prost_financing, after prost_db_account_financing
*===================================================================================================
capture program drop prost_unclaimed_flag
program define prost_unclaimed_flag
	args yr
	if "${cws_on}" != "1" exit
	if "${cws_unclaimed_age}" == "" | "${cws_unclaimed_age}" == "." exit
	quietly {
		capture confirm variable unclaimed
		if _rc generate byte unclaimed = 0
		replace unclaimed = 0
		replace unclaimed = 1 if status == 1 & pension_elig != 1 & age >= ${cws_unclaimed_age} & !missing(age) & !(dens > 0 & !missing(dens))
		replace status = 2 if unclaimed == 1
	}
end

capture program drop prost_unclaimed_accounts
program define prost_unclaimed_accounts
	args yr
	if "${cws_on}" != "1" exit
	if "${cws_unclaimed_age}" == "" | "${cws_unclaimed_age}" == "." exit
	// Postfile of the yearly totals, opened at the first year of the run
	if "${fin_unclaimed_open}" != "1" {
		global fin_unclaimed __prost_fin_unclaimed
		capture postclose ${fin_unclaimed}
		prost_tempfile fin_unclaimed_file
		postfile ${fin_unclaimed} int year double(unclaimed_accounts unclaimed_to_fund unclaimed_to_member) using ${fin_unclaimed_file}, replace
		global fin_unclaimed_open 1
	}
	local to_fund = ("${cws_unclaimed_to}" == "fund")
	quietly {
		capture confirm variable unclaimed
		if _rc generate byte unclaimed = 0
		// Flagged members who leave without a pension. A flagged member who gets a pension after all (option right) is not
		// an unclaimed account.
		replace unclaimed = 0 if !(unclaimed == 1 & status == 2 & db_pension_elig != 1 & dc_pension_elig != 1)
		tempvar w1 w2
		generate double `w1' = weight * (unclaimed == 1)
		generate double `w2' = weight * (unclaimed == 1) * cond(missing(pension_lumpsum), 0, pension_lumpsum)
		summarize `w1', meanonly
		local n_u = r(sum)
		summarize `w2', meanonly
		local s_u = r(sum)
		drop `w1' `w2'
		if `to_fund' replace pension_lumpsum = 0 if unclaimed == 1
	}
	post ${fin_unclaimed} (`yr') (`n_u') (`to_fund' * `s_u') ((1 - `to_fund') * `s_u')
	local where "paid to the members"
	if `to_fund' local where "to the fund"
	noisily display as text "Unclaimed accounts `yr' (claim_without_service.unclaimed_from_age ${cws_unclaimed_age}): " %10.0fc `n_u' " members | balances " ///
		%16.0fc `s_u' " `where'"
end

capture program drop prost_unclaimed_financing
program define prost_unclaimed_financing
	if "${cws_on}" != "1" exit
	if "${fin_unclaimed_open}" != "1" exit
	postclose ${fin_unclaimed}
	global fin_unclaimed_open 0
	quietly {
		merge 1:1 year using ${fin_unclaimed_file}, keep(1 3) nogenerate
		foreach v in unclaimed_accounts unclaimed_to_fund unclaimed_to_member {
			replace `v' = 0 if missing(`v')
		}
	}
end
