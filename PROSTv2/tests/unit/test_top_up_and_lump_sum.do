* Block: top-up and lump sums at retirement   program: prost_top_up_and_lump_sum <year>
* Rules: employee rate 7% (stored in percent), lump sum of a DB member who is not eligible =
*        months of service x average covered wage x employee rate x (1 + interest)^years of service; interest 3%.
	global db_contribution_rate_ee 7
	global db_lumpsum_interest     0.03
	global db_lumpsum_flag         1
	global dc_payout               1

	ut_people 5 status pension_class db_pension_elig dc_pension_elig db_pension_minpen db_pension_benefit_base db_pension_benefit dc_pension_benefit ///
		db_gov_pension dc_gov_pension minimum_pension retire_year retire_month pension_lumpsum iacc los yos avg_db_covered_wage gets_lumpsum
	replace status = 2
	replace db_pension_elig = 0
	replace dc_pension_elig = 0
	replace pension_lumpsum = 0
	replace iacc = 0
	replace db_pension_benefit = 0
	replace dc_pension_benefit = 0
	* P1: DB retiree, eligible; pension before the minimum 800, minimum 1000 -> top-up 200, flagged; no lump sum
	replace pension_class = 1 in 1
	replace db_pension_elig = 1 in 1
	replace db_pension_minpen = 1000 in 1
	replace db_pension_benefit_base = 800 in 1
	replace db_pension_benefit = 1000 in 1
	* P2: DB retiree, not eligible; 120 months of service (10 years), average covered wage 1000
	*     lump sum = 120 x 1000 x 0.07 x 1.03^10 = 8400 x 1.343916 = 11288.90   (before the fix of B1: 100 times more)
	replace pension_class = 1 in 2
	replace los = 120 in 2
	replace yos = 10 in 2
	replace avg_db_covered_wage = 1000 in 2
	replace db_pension_minpen = 1000 in 2
	replace db_pension_benefit_base = 0 in 2
	* P3: DC retiree, not eligible, account 50,000 -> the account is paid as a lump sum
	replace pension_class = 2 in 3
	replace iacc = 50000 in 3
	* P4: still working (status 1): nothing happens
	replace status = 1 in 4
	replace pension_class = 1 in 4
	* P5: DC retiree, eligible, annuity 400, account 80,000 -> keeps the annuity (payout = annuity)
	replace pension_class = 2 in 5
	replace dc_pension_elig = 1 in 5
	replace dc_pension_benefit = 400 in 5
	replace iacc = 80000 in 5

	prost_top_up_and_lump_sum 2030
	ut_check "P1 top-up 200"                    db_gov_pension[1] 200
	ut_check "P1 flagged as minimum pension"    minimum_pension[1] 1
	ut_check "P1 no lump sum"                   gets_lumpsum[1] 0
	ut_check "P1 retirement year"               retire_year[1] 2030
	ut_check "P2 DB lump sum 11288.90"          pension_lumpsum[2] 120*1000*0.07*1.03^10
	ut_check "P2 gets a lump sum"               gets_lumpsum[2] 1
	ut_check "P3 DC account as lump sum"        pension_lumpsum[3] 50000
	ut_check "P3 gets a lump sum"               gets_lumpsum[3] 1
	ut_check "P4 still working: no year"        retire_year[4] .
	ut_check "P5 keeps the annuity 400"         dc_pension_benefit[5] 400
	ut_check "P5 no lump sum"                   gets_lumpsum[5] 0

	* DC payout = lump_sum (3): P5's whole account is paid out and there is no pension
	global dc_payout 3
	prost_top_up_and_lump_sum 2030
	ut_check "P5 lump-sum payout: 80000"        pension_lumpsum[5] 80000
	ut_check "P5 lump-sum payout: no pension"   dc_pension_benefit[5] 0
	ut_check "P5 lump-sum payout: flagged"      gets_lumpsum[5] 1
	ut_check "P1 (DB) unchanged by the DC payout" db_gov_pension[1] 200
	global dc_payout 1
