*===================================================================================================
* PROSTv2 engine module: blocks/db_account_at_award.do   [Marola, 8 Dec 2026]
* Purpose : Individual account of a DB member at the award of the DB old-age pension (rules <db scheme>.account_at_award).
*
* WHY
*   In schemes with a transition generation the DB members also hold an individual account (Mexico: the 1973-law
*   members have Afore accounts since 1997). Without a rule the engine leaves the account of a DB pensioner unused:
*   the balance disappears from the model (Mexico, run v3: about 160 bn pesos in 2025). The law says where it goes
*   (Mexico, 2021 requests of the 1973-law pensions, SHCP: the member gets back retiro 97 and SAR 92, 32% of the
*   balance of retiro, cesantia y vejez; cuota social and cesantia y vejez go to the Federal Government, which pays
*   the 1973-law pensions).
*
* RULE OFF (default: key absent)
*   Nothing happens, no variable is made.
*
* RULE ON
*   For each member awarded the DB old-age pension this year (status 2, still DB after the option right, DB-eligible,
*   balance > 0): db_acct_member = paid_to_member_share x iacc (a lump sum to the member) and db_acct_gov = the rest
*   (to the government). Members who take the DC pension through the option right, or who leave without a pension, are
*   not touched (their account buys the DC pension, or is paid to them as a lump sum by blocks/top_up_and_lump_sum.do).
*   The lump sums of this rule are NOT in pension_lumpsum (that variable is for members leaving without a pension).
*   Yearly totals go to Financing.csv: db_acct_awards (weighted members), db_acct_to_member, db_acct_to_government;
*   db_acct_to_government is added to balance (a resource of the government, which pays the DB pensions).
*
* Inputs  : status pension_class db_pension_elig iacc weight; settings db_acct_award_on, db_acct_member_share
* Outputs : db_acct_member db_acct_gov (affiliate data, this year's retirees); postfile of the yearly totals
* Programs: prost_db_account_at_award <year>   affiliate loop, after prost_top_up_and_lump_sum (run_model.do)
*           prost_db_account_financing         inside prost_financing, after balance
*===================================================================================================
capture program drop prost_db_account_at_award
program define prost_db_account_at_award
	args yr
	if "${db_acct_award_on}" != "1" exit
	// Postfile of the yearly totals, opened at the first year of the run
	if "${fin_dbacct_open}" != "1" {
		global fin_dbacct __prost_fin_dbacct
		capture postclose ${fin_dbacct}
		prost_tempfile fin_dbacct_file
		postfile ${fin_dbacct} int year double(db_acct_awards db_acct_to_member db_acct_to_government) using ${fin_dbacct_file}, replace
		global fin_dbacct_open 1
	}
	quietly {
		capture confirm variable db_acct_member
		if _rc generate double db_acct_member = .
		capture confirm variable db_acct_gov
		if _rc generate double db_acct_gov = .
		replace db_acct_member = 0
		replace db_acct_gov    = 0
		tempvar aw
		generate byte `aw' = status == 2 & pension_class == 1 & db_pension_elig == 1 & iacc > 0 & !missing(iacc)
		replace db_acct_member = ${db_acct_member_share} * iacc       if `aw'
		replace db_acct_gov    = (1 - ${db_acct_member_share}) * iacc if `aw'
		tempvar w1 w2 w3
		generate double `w1' = weight * `aw'
		generate double `w2' = weight * db_acct_member
		generate double `w3' = weight * db_acct_gov
		summarize `w1', meanonly
		local n_aw = r(sum)
		summarize `w2', meanonly
		local s_m = r(sum)
		summarize `w3', meanonly
		local s_g = r(sum)
		drop `aw' `w1' `w2' `w3'
	}
	post ${fin_dbacct} (`yr') (`n_aw') (`s_m') (`s_g')
	noisily display as text "Accounts of DB members at the award `yr' (account_at_award): " %10.0fc `n_aw' " awards | to the members " ///
		%16.0fc `s_m' " | to the government " %16.0fc `s_g'
end

capture program drop prost_db_account_financing
program define prost_db_account_financing
	if "${db_acct_award_on}" != "1" exit
	if "${fin_dbacct_open}" != "1" exit
	postclose ${fin_dbacct}
	global fin_dbacct_open 0
	quietly {
		merge 1:1 year using ${fin_dbacct_file}, keep(1 3) nogenerate
		foreach v in db_acct_awards db_acct_to_member db_acct_to_government {
			replace `v' = 0 if missing(`v')
		}
		replace balance = balance + db_acct_to_government
	}
end
