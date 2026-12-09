* Block: accounts nobody claims   programs: prost_unclaimed_flag, prost_unclaimed_accounts, prost_unclaimed_financing
*        (blocks/unclaimed_accounts.do)
* [Marola, 8 Dec 2026] retirement.claim_without_service.unclaimed_from_age 70, unclaimed_balance_to fund
* Rule: alive, not eligible for a pension, aged 70 or more, no contribution in the year -> leaves (status 2, unclaimed 1).
* U1 70, not eligible, no contribution                 -> leaves; balance 5,000 x weight 100 to the fund, lump sum 0
* U2 69, not eligible, no contribution                 -> stays (below the age)
* U3 72, not eligible, contributes 6 months            -> stays
* U4 71, eligible, no contribution                     -> stays (retires with a pension by the usual rules)
* U5 74, not eligible, dead this year                  -> stays dead
* U6 73, not eligible, no contribution; gets a pension after all (option right) -> leaves, not an unclaimed account
	capture prost_tempfile_start
	global cws_on             1
	global cws_unclaimed_age  70
	global cws_unclaimed_to   "fund"
	global fin_unclaimed_open 0

	capture program drop ut_unclaimed_people
	program define ut_unclaimed_people
		ut_people 6 id status pension_elig age dens weight pension_lumpsum db_pension_elig dc_pension_elig
		quietly {
			replace id = _n
			replace status = 1
			replace pension_elig = 0
			replace dens = 0
			replace weight = 100
			replace db_pension_elig = 0
			replace dc_pension_elig = 0
			replace pension_lumpsum = 0
			replace age = 70 in 1
			replace age = 69 in 2
			replace age = 72 in 3
			replace dens = 6 in 3
			replace age = 71 in 4
			replace pension_elig = 1 in 4
			replace age = 74 in 5
			replace status = 99 in 5
			replace age = 73 in 6
		}
	end

	// The flag
	ut_unclaimed_people
	prost_unclaimed_flag 2025
	ut_check "U1 70, not eligible, no contribution: leaves"        status[1]+unclaimed[1] 3
	ut_check "U2 69: stays"                                         status[2]+unclaimed[2] 1
	ut_check "U3 72, contributes: stays"                            status[3]+unclaimed[3] 1
	ut_check "U4 71, eligible: stays"                               status[4]+unclaimed[4] 1
	ut_check "U5 dead: stays dead"                                  status[5]+unclaimed[5] 99
	ut_check "U6 73, not eligible, no contribution: leaves"        status[6]+unclaimed[6] 3

	// The accounts: U1 leaves without a pension, balance 5,000; U6 gets a pension through another route
	quietly {
		replace pension_lumpsum = 5000 in 1
		replace dc_pension_elig = 1 in 6
	}
	prost_unclaimed_accounts 2025
	ut_check "U7 fund: the lump sum of U1 is not paid to the member" pension_lumpsum[1] 0
	ut_check "U8 U1 is an unclaimed account, U6 is not"             unclaimed[1]+10*unclaimed[6] 1
	clear
	quietly set obs 1
	generate int year = 2025
	generate double balance = 0
	prost_unclaimed_financing
	ut_check "U9 unclaimed accounts of the year (weighted)"         unclaimed_accounts[1] 100
	ut_check "U10 balances to the fund"                             unclaimed_to_fund[1] 500000
	ut_check "U11 nothing paid to the members; balance unchanged"   unclaimed_to_member[1]+balance[1] 0

	// Balance to the member: the lump sum is paid at that age
	global cws_unclaimed_to "member"
	ut_unclaimed_people
	prost_unclaimed_flag 2025
	quietly replace pension_lumpsum = 5000 in 1
	prost_unclaimed_accounts 2025
	ut_check "U12 member: the lump sum of U1 is kept"               pension_lumpsum[1] 5000
	clear
	quietly set obs 1
	generate int year = 2025
	prost_unclaimed_financing
	ut_check "U13 member: 500,000 paid to the members, 0 to the fund" unclaimed_to_member[1]+10*unclaimed_to_fund[1] 500000

	// Option off: nothing happens, no variable is made
	global cws_unclaimed_age "."
	ut_unclaimed_people
	prost_unclaimed_flag 2025
	prost_unclaimed_accounts 2025
	capture confirm variable unclaimed
	local nomade = (_rc != 0)
	quietly count if status == 2
	ut_check "U14 option off: no variable made, nobody leaves"      `nomade'+r(N) 1
	program drop ut_unclaimed_people
	macro drop cws_on cws_unclaimed_age cws_unclaimed_to fin_unclaimed_open fin_unclaimed fin_unclaimed_file
