* Report: averages of the pension report, and the spending of the DC class   program: prost_pensioner_inyear <year>   [Marola, 6 Dec 2026]
* avg_pension = average pension of the people who receive one (weighted); avg_lumpsum = average lump sum of the people
* paid one this year (weighted); the other six averages: weighted, over the records that have the value (and, for
* replacement_rate and income_adequacy, a pension above zero). Records of 2030 (weight, pension, lump sum, start year):
*   R1 old-age    DC weight 100  pension 1,000                     started 2027
*   R2 old-age    DB weight  50  pension 3,000                     started 2028
*   R3 old-age    DC weight 100  no pension, lump sum 20,000       started 2030 (lump sum only)
*   R4 old-age    DC weight 100  pension 2,000, lump sum 5,000     started 2030
*   R5 old-age    DC weight 100  no pension, lump sum 99,999       started 2027 (lump sum of an earlier year: not averaged)
*   R6 survivor   DC weight 0.5  pension 600                       started 2029
*   R7 old-age    DC weight 100  pension 5,000, dead (status 99): not in the report
*   R8 disability DC weight  10  pension 400                       started 2029
* Totals: avg_pension = (100x1000 + 50x3000 + 100x2000 + 0.5x600 + 10x400) / (100 + 50 + 100 + 0.5 + 10) = 454,300 / 260.5
*         avg_lumpsum = (100x20000 + 100x5000) / 200 = 12,500
* By pension type: old-age avg_pension 450,000 / 250 = 1,800, avg_lumpsum 12,500 ; disability 400 ; survivors 600 ;
*         avg_lumpsum of disability and survivors: none (missing)
* The six other averages (values R1 R2 R3 R4 R5 R6 R8; "." = no value; R7 dead has values that must not count):
*   replacement_rate  40 70 . 55 80 . 30   R5 has a value but no pension: left out
*                     Totals (100x40 + 50x70 + 100x55 + 10x30) / 260 = 13,300 / 260 ; old-age 13,000 / 250 = 52
*                     (the formula before: (40 + 70 + 55 + 80 + 30) / 7 records = 39.29)
*   income_adequacy   20 60 . 30 90 . 10   Totals (2,000 + 3,000 + 3,000 + 100) / 260 = 8,100 / 260
*   db_years_early     2  0 1  0  3 .  .   Totals (200 + 0 + 100 + 0 + 300) / 450 = 600 / 450 (zero is a value)
*   db_years_late      0  4 0  1  0 .  .   Totals (0 + 200 + 0 + 100 + 0) / 450 = 300 / 450
*   average_wage      10,000 10,000 12,000 12,000 10,000 . 11,000    Totals 5,010,000 / 460
*   reference_wage     2,500  4,000  3,000  3,600  2,000 .  1,300    Totals 1,323,000 / 460
*   survivors: no value in any of the six: missing
* Spending posted for Financing.csv (12 payments): spend_oldage = 12 x 450,000 = 5,400,000 ; of the DC class (R1, R4)
*   12 x 300,000 = 3,600,000 ; spend_other = spend_other_dc = 12 x 4,000 = 48,000 ; the DC survivor (R6) goes to
*   spend_survivor_insurer = 12 x 300 = 3,600 and spend_survivor = 0
	if "${prost_tmp_dir}" == "" prost_tempfile_start
	global db_pay_periods 12
	global output_charts 0
	global startyear 2025
	global pension_total_files_list ""
	global pension_breakdown_files_list ""
	global fin_pen __ut_fin_pen
	capture postclose ${fin_pen}
	tempfile finpen
	postfile ${fin_pen} int year double(n_oldage n_survivor n_other spend_oldage spend_survivor spend_other n_survivor_insurer spend_survivor_insurer spend_oldage_dc spend_other_dc) using `finpen', replace
	ut_people 8 year gender age age_grp wage_decile_ret pension_class pension_type status startyear died_flag weight pension_benefit pension_lumpsum ///
		gets_lumpsum minimum_pension gov_minpen_subsidy replacement_rate income_adequacy db_years_early db_years_late average_wage reference_wage
	quietly {
		replace year = 2030
		replace gender = 1
		replace age = 70
		replace age_grp = 70
		replace wage_decile_ret = 5
		replace pension_class = 2
		replace pension_type = 1
		replace status = 2
		replace died_flag = 0
		replace weight = 100
		replace gets_lumpsum = 0
		replace minimum_pension = 0
		replace gov_minpen_subsidy = 0
		replace startyear = 2027 in 1
		replace pension_benefit = 1000 in 1
		replace pension_class = 1 in 2
		replace weight = 50 in 2
		replace startyear = 2028 in 2
		replace pension_benefit = 3000 in 2
		replace startyear = 2030 in 3
		replace pension_lumpsum = 20000 in 3
		replace gets_lumpsum = 1 in 3
		replace startyear = 2030 in 4
		replace pension_benefit = 2000 in 4
		replace pension_lumpsum = 5000 in 4
		replace startyear = 2027 in 5
		replace pension_lumpsum = 99999 in 5
		replace gets_lumpsum = 1 in 5
		replace pension_type = 3 in 6
		replace status = 4 in 6
		replace weight = 0.5 in 6
		replace startyear = 2029 in 6
		replace pension_benefit = 600 in 6
		replace status = 99 in 7
		replace died_flag = 1 in 7
		replace startyear = 2026 in 7
		replace pension_benefit = 5000 in 7
		replace pension_type = 2 in 8
		replace status = 3 in 8
		replace weight = 10 in 8
		replace startyear = 2029 in 8
		replace pension_benefit = 400 in 8
		* values of the six averages, R1 to R8 (R6 survivor: none)
		local rr  "40 70 . 55 80 . 99 30"
		local ia  "20 60 . 30 90 . 99 10"
		local ye  "2 0 1 0 3 . 99 ."
		local yl  "0 4 0 1 0 . 99 ."
		local aw  "10000 10000 12000 12000 10000 . 99 11000"
		local rw  "2500 4000 3000 3600 2000 . 99 1300"
		forvalues i = 1/8 {
			replace replacement_rate = `: word `i' of `rr'' in `i'
			replace income_adequacy  = `: word `i' of `ia'' in `i'
			replace db_years_early   = `: word `i' of `ye'' in `i'
			replace db_years_late    = `: word `i' of `yl'' in `i'
			replace average_wage     = `: word `i' of `aw'' in `i'
			replace reference_wage   = `: word `i' of `rw'' in `i'
		}
	}
	prost_pensioner_inyear 2030
	postclose ${fin_pen}
	* the helper sums do not stay in the pension data
	capture confirm variable _avg_pen_w
	local rc = _rc
	ut_check "helper sums dropped from the pension data"     `rc' 111
	capture confirm variable _avg_replacement_rate_w
	local rc = _rc
	ut_check "helper sums of the six averages dropped"       `rc' 111
	local tot : word 1 of ${pension_total_files_list}
	local brk : word 1 of ${pension_breakdown_files_list}
	preserve
	use "`tot'", clear
	ut_check "Totals avg_pension: 454300/260.5"              avg_pension[1] 454300/260.5
	ut_check "Totals avg_lumpsum: 12500"                     avg_lumpsum[1] 12500
	ut_check "Totals replacement_rate: 13300/260"            replacement_rate[1] 13300/260
	ut_check "Totals income_adequacy: 8100/260"              income_adequacy[1] 8100/260
	ut_check "Totals db_years_early: 600/450"                db_years_early[1] 600/450
	ut_check "Totals db_years_late: 300/450"                 db_years_late[1] 300/450
	ut_check "Totals average_wage: 5010000/460"              average_wage[1] 5010000/460
	ut_check "Totals reference_wage: 1323000/460"            reference_wage[1] 1323000/460
	restore
	preserve
	use "`brk'", clear
	quietly keep if gender == 99 & age_grp == 999 & pension_class == 999
	sort pension_type
	ut_check "Old-age avg_pension: 1800"                     avg_pension[1] 1800
	ut_check "Old-age avg_lumpsum: 12500"                    avg_lumpsum[1] 12500
	ut_check "Old-age replacement_rate: 52"                  replacement_rate[1] 52
	ut_check "Disability avg_pension: 400"                   avg_pension[2] 400
	ut_check "Disability: no lump sum, avg_lumpsum missing"  avg_lumpsum[2] .
	ut_check "Survivors avg_pension: 600"                    avg_pension[3] 600
	ut_check "Survivors: no lump sum, avg_lumpsum missing"   avg_lumpsum[3] .
	ut_check "Survivors: no reference wage, missing"         reference_wage[3] .
	restore
	preserve
	use "`finpen'", clear
	ut_check "spend_oldage: 5400000"                         spend_oldage[1] 5400000
	ut_check "spend_oldage_dc (R1, R4): 3600000"             spend_oldage_dc[1] 3600000
	ut_check "spend_other_dc (R8): 48000"                    spend_other_dc[1] 48000
	ut_check "spend_survivor_insurer (R6): 3600"             spend_survivor_insurer[1] 3600
	restore

* Financing.csv: spending of the DB and DC classes; balance without the pensions paid from the accounts
*   program: prost_financing_by_class   [Marola, 6 Dec 2026]
*   2030: spend_oldage 1000 of which DC class 400 (accounts 300, state 100) ; DC disability 20 ; spending 1,300 ;
*   revenue 500 ; balance = 500 - (1,300 - 300) - 0 = -500 (Duncan's formula: -800) ; treasury_transfer 500
	global has_dc 1
	global tier2_on
	ut_people 1 year spending spend_oldage_dc spend_other_dc dc_paid_accounts revenue
	quietly {
		replace year = 2030
		replace spending = 1300
		replace spend_oldage_dc = 400
		replace spend_other_dc = 20
		replace dc_paid_accounts = 300
		replace revenue = 500
	}
	prost_financing_by_class
	ut_check "F1 spending_dc: 420"                           spending_dc[1] 420
	ut_check "F1 spending_db: 880"                           spending_db[1] 880
	ut_check "F1 balance without the accounts: -500"         revenue[1]-(spending[1]-_acc_paid[1]) -500
	capture confirm variable spend_oldage_dc
	local rc = _rc
	ut_check "F1 spend_oldage_dc not left in the report"     `rc' 111
	* no DC class: no new columns, nothing out of balance
	global has_dc 0
	ut_people 1 year spending spend_oldage_dc spend_other_dc revenue
	quietly replace spending = 1300
	prost_financing_by_class
	capture confirm variable spending_dc
	local rc = _rc
	ut_check "F2 no DC class: no spending_dc column"         `rc' 111
	ut_check "F2 no DC class: nothing taken out of balance"  _acc_paid[1] 0
	* second pillar: spending is already that of the first pillar; no new columns, nothing out of balance
	global has_dc 1
	global tier2_on 1
	ut_people 1 year spending spend_oldage_dc spend_other_dc dc_paid_accounts revenue
	quietly replace dc_paid_accounts = 300
	prost_financing_by_class
	capture confirm variable spending_dc
	local rc = _rc
	ut_check "F3 second pillar: no spending_dc column"       `rc' 111
	ut_check "F3 second pillar: nothing taken out of balance" _acc_paid[1] 0
	global has_dc
	global tier2_on
