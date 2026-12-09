* Block: eligibility (earnings-related DB)   program: prost_eligibility_db
* Rule under test: eligible = minimum service AND the normal age, OR an early-retirement route
*                  (blocks/early_routes.do: an age or none, the minimum service, its own service if any).
* Rules: normal age 65 (men) / 60 (women); minimum service 15 years;
*        route 1 = early age 60 / 55, no service condition of its own, no reduction.
	global db_retage_male         65
	global db_retage_female       60
	global db_n_routes   1
	global db_rt_agem_1  60
	global db_rt_agef_1  55
	global db_rt_svcm_1  .
	global db_rt_svcf_1  .
	global db_rt_red_1   0
	global db_rt_grp_1   0

	ut_people 6 age gender los db_min_service_req pension_class db_pension_elig_mincont db_pension_elig_age db_pension_elig_early db_pension_elig db_early_penalty
	replace db_min_service_req = 15
	replace pension_class = 1
	* P1: man, 66, 240 months = 20 years of service  -> service 20 >= 15, age 66 >= 65          -> eligible
	replace age = 66  in 1
	replace gender = 1 in 1
	replace los = 240 in 1
	* P2: man, 62, 20 years  -> below the normal age (65) but at or above the early age (60)    -> eligible
	replace age = 62  in 2
	replace gender = 1 in 2
	replace los = 240 in 2
	* P3: man, 58, 20 years  -> below both ages                                                 -> not eligible
	replace age = 58  in 3
	replace gender = 1 in 3
	replace los = 240 in 3
	* P4: woman, 61, 120 months = 10 years  -> age 61 >= 60 but service 10 < 15                  -> not eligible
	replace age = 61  in 4
	replace gender = 2 in 4
	replace los = 120 in 4
	* P5: man, 50, 432 months = 36 years  -> below both ages; no early-with-service rule yet    -> not eligible
	replace age = 50  in 5
	replace gender = 1 in 5
	replace los = 432 in 5
	* P6: a DC member (pension_class 2): the DB block does not decide for him                  -> left missing
	replace age = 70  in 6
	replace gender = 1 in 6
	replace los = 240 in 6
	replace pension_class = 2 in 6

	prost_eligibility_db
	ut_check "P1 eligible (age and service)"        db_pension_elig[1] 1
	ut_check "P1 service condition"                 db_pension_elig_mincont[1] 1
	ut_check "P2 eligible (early age)"              db_pension_elig[2] 1
	ut_check "P2 normal-age condition is 0"         db_pension_elig_age[2] 0
	ut_check "P3 not eligible (too young)"          db_pension_elig[3] 0
	ut_check "P4 not eligible (10 years < 15)"      db_pension_elig[4] 0
	ut_check "P5 not eligible without the 35-year rule" db_pension_elig[5] 0
	ut_check "P6 DC member left missing"            db_pension_elig[6] .

	* Add route 2 = 35 years of service at any age: P5 has 36 years >= 35 -> eligible; P3 (20 years) still not
	global db_n_routes   2
	global db_rt_agem_2  0
	global db_rt_agef_2  0
	global db_rt_svcm_2  35
	global db_rt_svcf_2  35
	global db_rt_red_2   0
	global db_rt_grp_2   0
	prost_eligibility_db
	ut_check "P5 eligible with 36 years (35-year rule)" db_pension_elig[5] 1
	ut_check "P3 still not eligible (20 years < 35)"    db_pension_elig[3] 0

	* Routes with their own service and reduction (the Albanian form):
	*   route 1 = from 62 (men) / 58.33 (women) with 35 years, 7.2% lost per year
	*   route 2 = women only, from 55 with 30 years, no reduction
	*   route 3 = open to group 1 only, from 50; the data have no variable elig_group -> open to nobody
	global db_n_routes   3
	global db_rt_agem_1  62
	global db_rt_agef_1  58.33333333333333
	global db_rt_svcm_1  35
	global db_rt_svcf_1  35
	global db_rt_red_1   0.072
	global db_rt_agem_2  999
	global db_rt_agef_2  55
	global db_rt_svcm_2  .
	global db_rt_svcf_2  30
	global db_rt_red_2   0
	global db_rt_agem_3  50
	global db_rt_agef_3  50
	global db_rt_svcm_3  .
	global db_rt_svcf_3  .
	global db_rt_red_3   0.01
	global db_rt_grp_3   1
	replace db_early_penalty = 0.5
	* P1 man 66, 20 years: normal age                          -> eligible; no route met, the reduction stays 0.5 (not used: he is not early)
	* P2 man 62, 20 years: route 1 asks 35 years               -> not eligible
	* P3 man 58, 20 years                                      -> not eligible (route 3 is for a group nobody is in)
	* P4 woman 61, 10 years: normal age but 10 < 15            -> not eligible
	* P5 man 50, 36 years: route 1 from 62                     -> not eligible
	replace age = 63 in 5
	* P5 now 63 with 36 years: route 1 met                     -> eligible, reduction 0.072
	replace gender = 2 in 3
	replace age = 56 in 3
	replace los = 372 in 3
	* P3 now a woman of 56 with 31 years: route 2 (55, 30 years) -> eligible, reduction 0; route 1 not met (below 58.33, 31 < 35)
	prost_eligibility_db
	ut_check "Routes: P1 eligible at the normal age"            db_pension_elig[1] 1
	ut_check "Routes: P1 reduction untouched"                   db_early_penalty[1] 0.5
	ut_check "Routes: P2 not eligible (20 years < 35)"          db_pension_elig[2] 0
	ut_check "Routes: P5 eligible at 63 with 36 years"          db_pension_elig[5] 1
	ut_check "Routes: P5 reduction 7.2% a year"                 db_early_penalty[5] 0.072
	ut_check "Routes: P3 woman eligible at 56 with 31 years"    db_pension_elig[3] 1
	ut_check "Routes: P3 no reduction (women's route)"          db_early_penalty[3] 0
	replace gender = 1 in 3
	prost_eligibility_db
	ut_check "Routes: the women's route is closed to a man"     db_pension_elig[3] 0
	* A woman of 59 with 36 years meets both routes: the lower reduction (0) applies
	replace gender = 2 in 3
	replace age = 59 in 3
	replace los = 432 in 3
	replace db_early_penalty = 0.5 in 3
	prost_eligibility_db
	ut_check "Routes: two routes met, lowest reduction"         db_early_penalty[3] 0
	global db_n_routes 0
