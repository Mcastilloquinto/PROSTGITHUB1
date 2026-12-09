* Block: pensioners still in the base-year affiliate file   programs: prost_pia_remove, prost_pensioners_in_affiliates
* [Marola, 7 Dec 2026]
* Rule: in each age x sex cell, DB members with no contribution who meet the old-age conditions and could have claimed
*       are removed, up to share x old-age DB pensioners of the cell (whole records of weight 100, each counted at its
*       middle), longest able to claim first. Minimum service 500 weeks = 9.6154 years; service (los) in months.
* A1-A12 one early route at 60 (normal age 65) with conservation of rights (window max(0.25 x service, 12 months));
* A13-A14 share 0.5; A15-A16 no route and no conservation rule; A17 option off.
* A18-A25 [Marola, 8 Dec 2026] cap on the eligible by base-year age (max_eligible_file), with share 1 and share 0.
* A26-A29 [Marola, 8 Dec 2026] cap on the total by sex (max_eligible_by: sex_total), share 0.
	capture prost_tempfile_start
	set seed 12345
	global pia_age_m        65
	global pia_age_f        65
	global db_n_routes      1
	global db_rt_agem_1     60
	global db_rt_agef_1     60
	global db_rt_svcm_1     .
	global db_rt_svcf_1     .
	global db_rt_red_1      0.25
	global db_rt_grp_1      0
	global db_ic_on         1
	global db_ic_share      0.25
	global db_ic_min_months 12

	// Old-age DB pensioners by age and sex: men 62 = 250, men 63 = 1000, men 66 = 100, women 62 = 0 (none at 61)
	quietly {
		clear
		set obs 4
		generate age = 62 in 1
		replace age = 63 in 2
		replace age = 66 in 3
		replace age = 62 in 4
		generate gender = 1
		replace gender = 2 in 4
		generate double pia_pensioners = 250 in 1
		replace pia_pensioners = 1000 in 2
		replace pia_pensioners = 100 in 3
		replace pia_pensioners = 0 in 4
		prost_tempfile ut_pia_pens
		save ${ut_pia_pens}, replace
	}

	capture program drop ut_pia_people
	program define ut_pia_people
		ut_people 11 id pension_class gender age los dens spell_length status weight db_min_service_req
		quietly {
			replace id = _n
			replace pension_class = 1
			replace gender = 1
			replace age = 62
			replace los = 240
			replace dens = 0
			replace status = 1
			replace weight = 100
			replace db_min_service_req = 500 / 52
			* P1: 62, 12 months out: stopped at 61 with the conditions               -> able to claim 1 year
			replace spell_length = 12 in 1
			* P2: 62, 18 months out: stopped at 60.5                                 -> 1.5 years
			replace spell_length = 18 in 2
			* P3: 62, 30 months out: stopped at 59.5, 6 months to 60 <= 60 (window)   -> right kept: since 60, 2 years
			replace spell_length = 30 in 3
			* P4: 62, 120 months out: stopped at 52, 96 months to 60 > 60            -> right lost: never removed
			replace spell_length = 120 in 4
			* P5: 62, contributes                                                     -> not a candidate
			replace dens = 12 in 5
			replace spell_length = 0 in 5
			* P6: 62, 5 years of service < 9.6                                        -> not a candidate
			replace los = 60 in 6
			replace spell_length = 12 in 6
			* P7: DC member (class 2)                                                 -> not a candidate
			replace pension_class = 2 in 7
			replace spell_length = 24 in 7
			* P8: man 63, 24 months out: stopped at 61                               -> candidate, removed (1000 pensioners)
			replace age = 63 in 8
			replace spell_length = 24 in 8
			* P9: man 63, 200 months out: stopped at 46.3, right lost                -> not removed although 1000 pensioners
			replace age = 63 in 9
			replace spell_length = 200 in 9
			* P10: woman 62, 12 months out                                            -> candidate, but no pensioners: kept
			replace gender = 2 in 10
			replace spell_length = 12 in 10
			* P11: man 61, 12 months out                                              -> candidate, cell not in the file: kept
			replace age = 61 in 11
			replace spell_length = 12 in 11
		}
	end

	// Share 1: men 62 target 250 = 2.5 records -> the two longest able to claim (P3, P2); P1 stays
	global pia_share 1
	ut_pia_people
	prost_pia_remove "${ut_pia_pens}"
	foreach k in 1 2 3 4 5 6 7 8 9 10 11 {
		quietly count if id == `k'
		local in`k' = r(N)
	}
	ut_check "A1 P1 able 1 year, third in line: kept"         `in1'  1
	ut_check "A2 P2 able 1.5 years: removed"                   `in2'  0
	ut_check "A3 P3 right kept to 60, able 2 years: removed"   `in3'  0
	ut_check "A4 P4 right lost before 60: kept"                `in4'  1
	ut_check "A5 P5 contributes: kept"                         `in5'  1
	ut_check "A6 P6 service short: kept"                       `in6'  1
	ut_check "A7 P7 DC member: kept"                           `in7'  1
	ut_check "A8 P8 man 63, 1000 pensioners: removed"          `in8'  0
	ut_check "A9 P9 man 63, right lost: kept"                  `in9'  1
	ut_check "A10 P10 woman 62, no pensioners: kept"           `in10' 1
	ut_check "A11 P11 man 61, cell not in the file: kept"      `in11' 1
	// The others keep their order and no variable of the block is left
	local ord = id[1] == 1 & id[2] == 4 & id[3] == 5 & id[4] == 6 & id[5] == 7 & id[6] == 9 & id[7] == 10 & id[8] == 11
	capture confirm variable pia_order
	local left = (_rc == 0)
	capture confirm variable pia_pensioners
	local left = `left' + (_rc == 0)
	ut_check "A12 order kept, no variable left"                `ord'+`left' 1

	// Share 0.5: men 62 target 125 = 1.25 records -> P3 only
	global pia_share 0.5
	ut_pia_people
	prost_pia_remove "${ut_pia_pens}"
	quietly count if id == 3
	ut_check "A13 share 0.5: P3 removed"                       r(N) 0
	quietly count if inlist(id, 1, 2)
	ut_check "A14 share 0.5: P1 and P2 kept"                   r(N) 2

	// No early route and no conservation rule: the normal age 65 only; everyone who meets it could claim
	global pia_share   1
	global db_n_routes 0
	global db_ic_on    0
	ut_pia_people
	quietly {
		* P1 becomes a man of 66 who stopped at 56 (10 years out): without the conservation rule he could claim at 65
		replace age = 66 in 1
		replace spell_length = 120 in 1
	}
	prost_pia_remove "${ut_pia_pens}"
	quietly count if id == 1
	ut_check "A15 no conservation rule, 66, stopped at 56: removed" r(N) 0
	quietly count if inlist(id, 2, 3)
	ut_check "A16 62, below the normal age 65: kept"           r(N) 2

	// Option off: nothing happens (the wrapper stops before reading any file)
	global pia_share 0
	ut_pia_people
	prost_pensioners_in_affiliates
	ut_check "A17 option off: all 11 records kept"             _N 11

	// [Marola, 8 Dec 2026] Cap on the eligible (second argument, key max_eligible_file): A18-A25. Early route at 60 with
	// conservation of rights again. Cap file: men 62 = 100, men 61 = 0 (no other cell).
	global db_n_routes 1
	global db_ic_on    1
	quietly {
		clear
		set obs 2
		generate age = 62 in 1
		replace age = 61 in 2
		generate gender = 1
		generate double max_eligible = 100 in 1
		replace max_eligible = 0 in 2
		prost_tempfile ut_pia_max
		save ${ut_pia_max}, replace
	}
	// Share 1 and the cap. Men 62: eligible = P1, P2, P3 (candidates) and P5 (contributor) = 400; the share removes P3 and
	// P2; 200 left against 100 -> excess 100 = one record counted at its middle -> P1. Men 61: cap 0 -> P11 removed.
	global pia_share 1
	ut_pia_people
	prost_pia_remove "${ut_pia_pens}" "${ut_pia_max}"
	foreach k in 1 2 3 5 8 10 11 {
		quietly count if id == `k'
		local in`k' = r(N)
	}
	ut_check "A18 share then cap: P1 removed by the cap"       `in1'  0
	ut_check "A19 share: P2 and P3 removed"                    `in2'+`in3' 0
	ut_check "A20 contributor P5 never removed"                `in5'  1
	ut_check "A21 men 61, cap 0: P11 removed"                  `in11' 0
	ut_check "A22 no cap: P8 removed by the share, P10 kept"   `in8'+`in10' 1
	preserve
		use ${pia_table}, clear
		quietly summarize removed_cap
		local rc = r(sum)
		quietly summarize eligible_left if age == 62 & gender == 1
		local el = r(sum)
	restore
	ut_check "A23 table: 200 removed by the cap, 100 eligible left at 62" (`rc'==200)+(`el'==100) 2

	// Share 0, the cap alone. Men 62: excess 400 - 100 = 300 -> the three candidates; P5 (contributor) stays at the cap
	global pia_share 0
	ut_pia_people
	prost_pia_remove "${ut_pia_pens}" "${ut_pia_max}"
	quietly count if inlist(id, 1, 2, 3)
	ut_check "A24 share 0, cap only: P1-P3 removed"            r(N) 0
	quietly count if inlist(id, 5, 8)
	ut_check "A25 share 0: P5 and P8 (no cap at 63) kept"      r(N) 2

	// [Marola, 8 Dec 2026] NEW: cap on the total by sex (pia_max_by sex_total), share 0. Eligible men: 62 = 400 (P1-P3,
	// P5), 61 = 100 (P11), 63 = 100 (P8). Cap file 1: men 62 = 100, 61 = 0, 63 = 500 -> totals 600 and 600: nothing
	// removed (by age the cap would remove P1-P3 and P11). Cap file 2: men 63 = 200 -> total excess 300, shared among
	// the cells above their cap (62: 300, 61: 100) -> 225 and 75 -> P3, P2 (longest able to claim first) and P11.
	global pia_max_by "sex_total"
	global pia_share 0
	quietly {
		clear
		set obs 3
		generate age = 62 in 1
		replace age = 61 in 2
		replace age = 63 in 3
		generate gender = 1
		generate double max_eligible = 100 in 1
		replace max_eligible = 0 in 2
		replace max_eligible = 500 in 3
		prost_tempfile ut_pia_max2
		save ${ut_pia_max2}, replace
	}
	ut_pia_people
	prost_pia_remove "${ut_pia_pens}" "${ut_pia_max2}"
	quietly count if inlist(id, 1, 2, 3, 11)
	ut_check "A26 sex_total, totals equal (600 and 600): P1-P3 and P11 kept" r(N) 4
	quietly {
		use ${ut_pia_max2}, clear
		replace max_eligible = 200 in 3
		save ${ut_pia_max2}, replace
	}
	ut_pia_people
	prost_pia_remove "${ut_pia_pens}" "${ut_pia_max2}"
	foreach k in 1 2 3 8 11 {
		quietly count if id == `k'
		local in`k' = r(N)
	}
	ut_check "A27 sex_total, excess 300: men 62 lose P3 and P2, keep P1" (`in3'==0)+(`in2'==0)+(`in1'==1) 3
	ut_check "A28 sex_total: men 61 lose P11; men 63 (below its cap) keep P8" (`in11'==0)+(`in8'==1) 2
	preserve
		use ${pia_table}, clear
		quietly summarize removed_cap
		local rc = r(sum)
	restore
	ut_check "A29 sex_total table: 300 removed by the cap"     `rc' 300
	macro drop pia_max_by

	program drop ut_pia_people
	// [Marola, 8 Dec 2026] CHANGE: ut_pia_max added. Original line: macro drop pia_* db_n_routes db_rt_* db_ic_* ut_pia_pens
	// [Marola, 8 Dec 2026] CHANGE: ut_pia_max2 added. Previous line: macro drop pia_* db_n_routes db_rt_* db_ic_* ut_pia_pens ut_pia_max
	macro drop pia_* db_n_routes db_rt_* db_ic_* ut_pia_pens ut_pia_max ut_pia_max2
