* Block: account of a DB member at the DB award   programs: prost_db_account_at_award, prost_db_account_financing
* [Marola, 8 Dec 2026] rules <db>.account_at_award: paid_to_member_share 0.32, rest to the government
* A1 DB, retires with the DB pension, balance 1,000, weight 100 -> member 320, government 680
* A2 DB, retires without a pension (not eligible), balance 500     -> nothing (gets the account as a lump sum elsewhere)
* A3 DC class (took the DC pension through the option right)      -> nothing
* A4 DB, still active, balance 800                                 -> nothing
* Yearly totals: 100 awards, 32,000 to the members, 68,000 to the government; balance of Financing + 68,000
	capture prost_tempfile_start
	global db_acct_award_on     1
	global db_acct_member_share 0.32
	global fin_dbacct_open      0
	ut_people 4 status pension_class db_pension_elig iacc weight
	quietly {
		replace weight = 100
		replace status = 2
		replace pension_class = 1
		replace db_pension_elig = 1
		replace iacc = 1000 in 1
		replace db_pension_elig = 0 in 2
		replace iacc = 500 in 2
		replace pension_class = 2 in 3
		replace iacc = 700 in 3
		replace status = 1 in 4
		replace iacc = 800 in 4
	}
	prost_db_account_at_award 2025
	ut_check "A1 member share of an award"                     db_acct_member[1] 320
	ut_check "A1 government share of an award"                 db_acct_gov[1]    680
	ut_check "A2-A4 nothing for the others"                    db_acct_member[2]+db_acct_member[3]+db_acct_member[4]+db_acct_gov[2]+db_acct_gov[3]+db_acct_gov[4] 0
	ut_check "A5 the account itself is not changed"            iacc[1] 1000
	// Financing: a report of one year with balance 0
	clear
	quietly set obs 1
	generate int year = 2025
	generate double balance = 0
	prost_db_account_financing
	ut_check "A6 awards of the year (weighted)"                db_acct_awards[1]        100
	ut_check "A7 paid to the members"                          db_acct_to_member[1]     32000
	ut_check "A8 to the government, added to balance"          balance[1]               68000
	// Rule off: nothing is made
	global db_acct_award_on 0
	ut_people 1 status pension_class db_pension_elig iacc weight
	prost_db_account_at_award 2025
	capture confirm variable db_acct_member
	local nomade = (_rc != 0)
	ut_check "A9 rule off: no variable made"                   `nomade' 1
	macro drop db_acct_award_on db_acct_member_share fin_dbacct_open fin_dbacct fin_dbacct_file
