* Block: backlog without a pension in the base-year file   program: prost_no_hope_backlog (setup/no_hope_backlog.do)
* [Marola, 8 Dec 2026] data.no_hope_backlog: remove
* Rule (rules of the first projection year): service missing = max(12 x minimum service - los, 0) months; taken out if
*       alive, service missing > 0 and (age >= oldest age 75, or service missing > (75 - age) x 12 when
*       leave_if_no_hope_of_pension is on). DB minimum 500 weeks = 115.38 months; DC minimum 850 weeks = 196.15 months.
* B1 DB 70, 60 months: missing 55.4 < 60 left           -> kept
* B2 DB 72, 60 months: missing 55.4 > 36 left           -> out (balance 5,000)
* B3 DB 76, 120 months: nothing missing (eligible)      -> kept
* B4 DB 76, 100 months: missing 15.4, past 75           -> out
* B5 DB 72, 60 months, contributes                      -> out (contributors too)
* B6 DC 62, 60 months: missing 136.2 < 156 left         -> kept
* B7 DC 66, 60 months: missing 136.2 > 108 left         -> out
* B8 DB 72, 60 months, dead                             -> kept (alive only)
* B14-B15 [Marola, 8 Dec 2026] with retirement.claim_without_service (cws_on), and with after_oldest_age: keep (cws_keep)
	capture prost_tempfile_start
	global startyear                 2025
	global db_policy_max_year        2025
	global db_accrual_max_year       2025
	global db_too_old_to_retire_2025 75
	global db_retage_male_2025       65
	global db_retage_female_2025     65
	global db_policy_nbrackets_2025  1
	// [Marola, 8 Dec 2026] CORRECTION (unit tests of 8 Dec, 17:16: B2, B4, B5, B9-B12 and B14 failed): the threshold of a wage
	// band is its upper limit (assign_brackets: reference wage <= threshold), so one band for everybody has a missing
	// threshold. With 0 no DB member got a minimum service and none was taken out. The engine was not changed.
	// Original line: global db_thresh_1_2025          0
	global db_thresh_1_2025          .
	global db_thr_scale              1
	global db_min_service_req_1_2025 = 500 / 52
	global db_n_routes               0
	global has_dc                    1
	global dc_policy_max_year        2025
	global dc_min_service_req_2025   = 850 / 52
	global outdir                    "`c(tmpdir)'"
	global simname                   "UT_backlog"

	capture program drop ut_backlog_people
	program define ut_backlog_people
		ut_people 8 id pension_class gender age los dens status weight reference_wage iacc
		quietly {
			replace id = _n
			replace pension_class = 1
			replace gender = 1
			replace dens = 0
			replace status = 1
			replace weight = 100
			replace reference_wage = 1000
			replace iacc = 0
			replace age = 70 in 1
			replace los = 60 in 1
			replace age = 72 in 2
			replace los = 60 in 2
			replace iacc = 5000 in 2
			replace age = 76 in 3
			replace los = 120 in 3
			replace age = 76 in 4
			replace los = 100 in 4
			replace age = 72 in 5
			replace los = 60 in 5
			replace dens = 12 in 5
			replace pension_class = 2 in 6/7
			replace age = 62 in 6
			replace los = 60 in 6
			replace age = 66 in 7
			replace los = 60 in 7
			replace age = 72 in 8
			replace los = 60 in 8
			replace status = 99 in 8
		}
	end

	// Option on, leave_if_no_hope_of_pension on
	global nohope_backlog 1
	global retire_no_hope 1
	ut_backlog_people
	prost_no_hope_backlog
	foreach k in 1 2 3 4 5 6 7 8 {
		quietly count if id == `k'
		local in`k' = r(N)
	}
	ut_check "B1 DB 70, can still make it: kept"               `in1' 1
	ut_check "B2 DB 72, no hope: out"                          `in2' 0
	ut_check "B3 DB 76, eligible: kept"                        `in3' 1
	ut_check "B4 DB 76, not eligible: out"                     `in4' 0
	ut_check "B5 DB 72, no hope, contributing: out"            `in5' 0
	ut_check "B6 DC 62, can still make it: kept"               `in6' 1
	ut_check "B7 DC 66, no hope: out"                          `in7' 0
	ut_check "B8 dead: kept"                                   `in8' 1
	local ord = id[1] == 1 & id[2] == 3 & id[3] == 6 & id[4] == 8
	capture confirm variable db_min_service_req
	local left = (_rc == 0)
	ut_check "B9 order kept, no variable left"                 `ord'+`left' 1
	preserve
		import delimited using "${outdir}\1_PROSTv2-${simname}-Base-no-hope-backlog.csv", clear
		quietly summarize removed
		local r1 = r(sum)
		quietly summarize removed_contributors
		local r2 = r(sum)
		quietly summarize removed_balances
		local r3 = r(sum)
	restore
	ut_check "B10 table: 400 out, 100 contributing, balances 500,000" (`r1'==400)+(`r2'==100)+(`r3'==500000) 3

	// leave_if_no_hope_of_pension off: only those past the oldest age without the service (B4)
	global retire_no_hope 0
	ut_backlog_people
	prost_no_hope_backlog
	quietly count if id == 4
	ut_check "B11 no-hope rule off: B4 out"                    r(N) 0
	ut_check "B12 no-hope rule off: the other 7 kept"          _N 7

	// [Marola, 8 Dec 2026] NEW: with claim_without_service on, the no-hope rule is not applied: only B4 (past 75) is out;
	// with after_oldest_age: keep (cws_keep) nobody is out
	global retire_no_hope 1
	global cws_on   1
	global cws_keep 0
	ut_backlog_people
	prost_no_hope_backlog
	quietly count if id == 4
	local b4 = r(N)
	ut_check "B14 claims on, exit at 75: only B4 out"          (`b4'==0)+(_N==7) 2
	global cws_keep 1
	ut_backlog_people
	prost_no_hope_backlog
	ut_check "B15 claims on, keep past 75: all 8 kept"         _N 8
	macro drop cws_on cws_keep

	// Option off: nothing happens
	global nohope_backlog 0
	ut_backlog_people
	prost_no_hope_backlog
	ut_check "B13 option off: all 8 kept"                      _N 8
	program drop ut_backlog_people
	macro drop startyear db_policy_max_year db_accrual_max_year db_too_old_to_retire_2025 db_retage_male_2025 db_retage_female_2025 ///
		db_policy_nbrackets_2025 db_thresh_1_2025 db_thr_scale db_min_service_req_1_2025 db_n_routes has_dc dc_policy_max_year ///
		dc_min_service_req_2025 outdir simname nohope_backlog retire_no_hope pia_age_m pia_age_f
