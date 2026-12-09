* Block: conservation of rights for the DB old-age pension   program: prost_db_insured_condition   [Marola, 7 Dec 2026]
* Rule: insured = contributed this year, or months since the last contribution <= max(0.25 x service, 12), and no new
*       service owed after a return (3-6 years out: 6 months; more than 6 years: 12 months). With kept_if_met_while_insured,
*       the right is kept for good once age and service are met while insured: this year, or the early age 60 was reached
*       within the limit after the last contribution ((60 - age at the last contribution) x 12 <= max(0.25 x service, 12);
*       age then = age - months since / 12). Minimum service 500 weeks = 9.6154 years. Service (los) in months.
* I1-I11 one year with every rule on; I12 kept_if_met_while_insured off; I13 the block off; I14 no restore steps;
* I15-I16 [Marola, 7 Dec 2026, correction] limit passed before the age / age reached within the limit, now passed.
	global db_ic_on          1
	global db_ic_share       0.25
	global db_ic_min_months  12
	global db_ic_keep_met    1
	global db_ic_restore_y1  3
	global db_ic_restore_m1  6
	global db_ic_restore_y2  6
	global db_ic_restore_m2  12
	global db_retage_male          65
	global db_retage_female        65
	global db_retage_early_male    60
	global db_retage_early_female  60

	ut_people 11 pension_class gender age los dens db_pension_elig db_min_service_req oa_idle_months oa_wait_months oa_acquired weight
	quietly {
		replace pension_class = 1
		replace gender = 1
		replace los = 200
		replace db_min_service_req = 500 / 52
		replace db_pension_elig = 1
		replace oa_wait_months = 0
		replace oa_acquired = 0
		replace weight = 100
		* I1: contributes (12 months), 62                         -> months since 0, insured, kept for good, eligible
		replace age = 62 in 1
		replace dens = 12 in 1
		replace oa_idle_months = 0 in 1
		* I2: inactive, 63, 24 months out last year -> 36 <= 50   -> insured; left at 63 - 3 = 60 with the service: kept
		replace age = 63 in 2
		replace dens = 0 in 2
		replace oa_idle_months = 24 in 2
		* I3: inactive, 62, 48 -> 60 > 50; left at 62 - 5 = 57    -> not insured now, but 60 reached 36 months after leaving
		*     (36 <= 50, still insured then): kept, eligible. [correction: first version expected not eligible, not kept]
		replace age = 62 in 3
		replace dens = 0 in 3
		replace oa_idle_months = 48 in 3
		* I4: 62, 84 -> 96 > 50; left at 54, 60 reached 72 > 50 months later; kept for good in an earlier year -> eligible
		replace age = 62 in 4
		replace dens = 0 in 4
		replace oa_idle_months = 84 in 4
		replace oa_acquired = 1 in 4
		* I5: woman, inactive, 66, 48 -> 60 > 50; left at 61       -> not insured, but met at the last contribution: eligible
		replace gender = 2 in 5
		replace age = 66 in 5
		replace dens = 0 in 5
		replace oa_idle_months = 48 in 5
		* I6: back after 4 years (48 months), 3 months this year   -> owes 6 - 3 = 3 months: not insured, not eligible
		replace age = 61 in 6
		replace dens = 3 in 6
		replace oa_idle_months = 48 in 6
		* I7: back after 7 years (84 months), 12 months this year  -> owes 12 - 12 = 0: insured, eligible, kept
		replace age = 64 in 7
		replace dens = 12 in 7
		replace oa_idle_months = 84 in 7
		* I8: DC member (class 2) out for 5 years                  -> the DB right is not touched (stays 1); counter + 12
		replace pension_class = 2 in 8
		replace age = 62 in 8
		replace dens = 0 in 8
		replace oa_idle_months = 48 in 8
		* I9: new affiliate (counters missing), inactive, 30       -> 12 months out, owes nothing, not kept, not eligible
		replace age = 30 in 9
		replace los = 10 in 9
		replace dens = 0 in 9
		replace db_pension_elig = 0 in 9
		replace oa_idle_months = . in 9
		replace oa_wait_months = . in 9
		replace oa_acquired = . in 9
		* I10: short service 24 months (window 12), 12 -> 24 > 12  -> not insured; service 2 < 9.6: not kept; not eligible
		replace age = 62 in 10
		replace los = 24 in 10
		replace dens = 0 in 10
		replace oa_idle_months = 12 in 10
		* I11: as I10 but 0 -> 12 <= 12 (the 12 months floor)      -> insured, eligible
		replace age = 62 in 11
		replace los = 24 in 11
		replace dens = 0 in 11
		replace oa_idle_months = 0 in 11
	}
	prost_db_insured_condition
	ut_check "I1 eligible"                db_pension_elig[1] 1
	ut_check "I1 months since"            oa_idle_months[1]  0
	ut_check "I1 kept for good"           oa_acquired[1]     1
	ut_check "I2 months since 36"         oa_idle_months[2]  36
	ut_check "I2 eligible"                db_pension_elig[2] 1
	ut_check "I2 kept for good"           oa_acquired[2]     1
	ut_check "I3 months since 60"         oa_idle_months[3]  60
	ut_check "I3 eligible (60 reached while insured)" db_pension_elig[3] 1
	ut_check "I3 kept for good"           oa_acquired[3]     1
	ut_check "I4 eligible (kept)"         db_pension_elig[4] 1
	ut_check "I5 eligible (met at exit)"  db_pension_elig[5] 1
	ut_check "I5 kept for good"           oa_acquired[5]     1
	ut_check "I6 months since 0"          oa_idle_months[6]  0
	ut_check "I6 owes 3 months"           oa_wait_months[6]  3
	ut_check "I6 not eligible"            db_pension_elig[6] 0
	ut_check "I7 owes 0"                  oa_wait_months[7]  0
	ut_check "I7 eligible"                db_pension_elig[7] 1
	ut_check "I7 kept for good"           oa_acquired[7]     1
	ut_check "I8 DC member untouched"     db_pension_elig[8] 1
	ut_check "I8 months since 60"         oa_idle_months[8]  60
	ut_check "I9 months since 12"         oa_idle_months[9]  12
	ut_check "I9 owes 0"                  oa_wait_months[9]  0
	ut_check "I9 not kept"                oa_acquired[9]     0
	ut_check "I9 still not eligible"      db_pension_elig[9] 0
	ut_check "I10 not eligible"           db_pension_elig[10] 0
	ut_check "I11 eligible (12 months)"   db_pension_elig[11] 1

	* I12: kept_if_met_while_insured off: the woman of I5 (left at 61, out 5 years) is not eligible and not kept
	global db_ic_keep_met 0
	ut_people 1 pension_class gender age los dens db_pension_elig db_min_service_req oa_idle_months oa_wait_months oa_acquired weight
	quietly {
		replace pension_class = 1
		replace gender = 2
		replace age = 66
		replace los = 200
		replace dens = 0
		replace db_pension_elig = 1
		replace db_min_service_req = 500 / 52
		replace oa_idle_months = 48
		replace oa_wait_months = 0
		replace oa_acquired = 0
		replace weight = 100
	}
	prost_db_insured_condition
	ut_check "I12 not eligible without keep" db_pension_elig[1] 0
	ut_check "I12 not kept"                  oa_acquired[1]     0

	* I13: the block off: the man of I3 stays eligible and his counter is not moved
	global db_ic_keep_met 1
	global db_ic_on 0
	quietly {
		replace gender = 1 in 1
		replace age = 62 in 1
		replace db_pension_elig = 1 in 1
		replace oa_idle_months = 48 in 1
	}
	prost_db_insured_condition
	ut_check "I13 off: eligible"          db_pension_elig[1] 1
	ut_check "I13 off: counter unchanged" oa_idle_months[1]  48

	* I14: no restore steps: back after 7 years with 3 months owes nothing -> insured, eligible
	global db_ic_on 1
	global db_ic_restore_y1 .
	global db_ic_restore_m1 .
	global db_ic_restore_y2 .
	global db_ic_restore_m2 .
	quietly {
		replace age = 64 in 1
		replace dens = 3 in 1
		replace db_pension_elig = 1 in 1
		replace oa_idle_months = 84 in 1
		replace oa_wait_months = 0 in 1
	}
	prost_db_insured_condition
	ut_check "I14 owes nothing"           oa_wait_months[1]  0
	ut_check "I14 eligible"               db_pension_elig[1] 1

	* I15: man 62, out 84 -> 96 months: left at 54, the limit (50 months) passed at 58, before 60 -> not insured, not kept
	* I16: man 66, out 84 -> 96 months: left at 58, 60 reached 24 <= 50 months later, limit passed since -> kept, eligible
	*      (the base-year case of the correction: the first version left him without the right)
	ut_people 2 pension_class gender age los dens db_pension_elig db_min_service_req oa_idle_months oa_wait_months oa_acquired weight
	quietly {
		replace pension_class = 1
		replace gender = 1
		replace los = 200
		replace dens = 0
		replace db_pension_elig = 1
		replace db_min_service_req = 500 / 52
		replace oa_idle_months = 84
		replace oa_wait_months = 0
		replace oa_acquired = 0
		replace weight = 100
		replace age = 62 in 1
		replace age = 66 in 2
	}
	prost_db_insured_condition
	ut_check "I15 not eligible (limit passed before 60)" db_pension_elig[1] 0
	ut_check "I15 not kept"                              oa_acquired[1]     0
	ut_check "I16 eligible (60 reached while insured)"   db_pension_elig[2] 1
	ut_check "I16 kept for good"                         oa_acquired[2]     1
	global db_ic_on 0
