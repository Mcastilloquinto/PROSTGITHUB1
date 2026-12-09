* Blocks added for Albania (18 Nov 2026): two-part pension (accrual.flat_component), early routes with
* their own service and reduction, retirement ages in months, career-average reference wage.
* Programs: prost_eligibility_db, prost_accrual, prost_benefit_db, prost_expected_benefit_next_year,
*           prost_reference_wage, prost_route_years_to_elig, prost_flat_part.
*
* Rules of 2022 (rules/ALB/rules.yaml):
*   pension = basic amount + increment
*     basic amount = social pension 8,588 x service / 37 years 8 months (37.6667), not capped (AR1)
*     increment    = 1% x service x reference wage     (compiled as 15% at 15 years + 1% a further year)
*   minimum pension = social pension 8,588, floor of the unreduced pension (the early reduction comes after it)
*   normal age 65 (men), 61 years 4 months (women); minimum service 15 years
*   route: three years before the normal age with 37.6667 years of service, 7.2% lost per year (0.6% a month)
*   late: 6% more per year (0.5% a month)
	global db_retage_male         65
	global db_retage_female       61.333333333333336
	global db_n_routes   1
	global db_rt_agem_1  62
	global db_rt_agef_1  58.333333333333336
	global db_rt_svcm_1  37.666666666666664
	global db_rt_svcf_1  37.666666666666664
	global db_rt_red_1   0.072
	global db_rt_grp_1   0
	global db_flat_on        1
	global db_flat_amount    8588
	global db_flat_pro_rata  1
	global db_flat_cap       .
	global db_minpen_before_early 0
	global db_flat_full_m    37.666666666666664
	global db_flat_full_f    37.666666666666664
	global db_late_method     1
	global db_late_increment  0.06
	global db_late_max_years  .
	global db_accrual_reform_year .
	global db_accrual_rate_post   .
	global db_fractional_ages 0

	ut_people 7 age gender los yos yos_next los_post pension_class reference_wage db_min_service_req db_standard_rate db_late_bonus db_accrual_max db_early_penalty ///
		db_pension_elig_mincont db_pension_elig_age db_pension_elig_early db_pension_elig db_years_early db_years_late db_replacement_rate ///
		db_pension_benefit_base db_pension_benefit db_pension_maxpen db_pension_minpen ///
		db_pension_elig_mincont_next db_pension_elig_age_next db_pension_elig_early_next db_pension_elig_next db_years_early_next db_years_late_next ///
		db_replacement_rate_next db_pension_benefit_base_next db_pension_benefit_next
	replace pension_class = 1
	replace db_min_service_req = 15
	replace db_standard_rate = 0.15
	replace db_late_bonus = 0.01
	replace db_accrual_max = 1e15
	replace db_early_penalty = 0.072
	replace db_pension_minpen = 8588
	replace los_post = 0
	replace gender = 1
	* P1: man, 65, 40 years, reference wage 50,000
	*     basic amount 8,588 x 40 / 37.6667 = 9,120 ; increment 0.40 x 50,000 = 20,000 ; pension 29,120
	replace age = 65 in 1
	replace yos = 40 in 1
	replace reference_wage = 50000 in 1
	* P2: man, 65, 25 years, reference wage 40,000
	*     basic amount 8,588 x 25 / 37.6667 = 5,700 ; increment 0.25 x 40,000 = 10,000 ; pension 15,700
	replace age = 65 in 2
	replace yos = 25 in 2
	replace reference_wage = 40000 in 2
	* P3: man, 65, 15 years, reference wage 32,000
	*     basic amount 8,588 x 15 / 37.6667 = 3,420 ; increment 0.15 x 32,000 = 4,800 ; 8,220 -> minimum pension 8,588
	replace age = 65 in 3
	replace yos = 15 in 3
	replace reference_wage = 32000 in 3
	* P4: man, 63, 38 years, reference wage 60,000: route met (62 with 37.6667 years); two years early -> x (1 - 2 x 0.072) = 0.856
	*     basic amount 8,588 x 38 / 37.6667 = 8,664 ; x 0.856 = 7,416.384 ; increment 0.38 x 0.856 x 60,000 = 19,516.8 ; pension 26,933.184
	replace age = 63 in 4
	replace yos = 38 in 4
	replace reference_wage = 60000 in 4
	* P5: man, 67, 40 years, reference wage 50,000: two years late -> x 1.12
	*     basic amount 9,120 x 1.12 = 10,214.4 ; increment 0.40 x 1.12 x 50,000 = 22,400 ; pension 32,614.4
	replace age = 67 in 5
	replace yos = 40 in 5
	replace reference_wage = 50000 in 5
	* P6: man, 63, 30 years: below the normal age and 30 < 37.6667 years -> no route -> not eligible, pension 0
	replace age = 63 in 6
	replace yos = 30 in 6
	replace reference_wage = 50000 in 6
	* P7: man, 64, 14 years: next year 65 with 15 years -> eligible next year
	*     next year: basic amount 3,420 ; increment 0.15 x 32,000 = 4,800 ; 8,220 -> minimum 8,588
	replace age = 64 in 7
	replace yos = 14 in 7
	replace reference_wage = 32000 in 7
	replace los = yos * 12
	replace yos_next = yos + 1

	prost_eligibility_db
	prost_accrual
	prost_benefit_db
	ut_check "P1 basic amount 9120 (not capped)"         db_flat_part[1] 9120
	ut_check "P1 pension 29120"                          db_pension_benefit[1] 29120
	ut_check "P2 basic amount 5700"                      db_flat_part[2] 5700
	ut_check "P2 pension 15700"                          db_pension_benefit[2] 15700
	ut_check "P3 basic amount 3420"                      db_flat_part[3] 3420
	ut_check "P3 before the minimum 8220"                db_pension_benefit_base[3] 8220
	ut_check "P3 raised to the social pension"           db_pension_benefit[3] 8588
	ut_check "P4 eligible by the long-service route"     db_pension_elig[4] 1
	ut_check "P4 basic amount 7416.384"                  db_flat_part[4] 7416.384
	ut_check "P4 rate 0.38 x 0.856"                      db_replacement_rate[4] 0.38*0.856
	ut_check "P4 pension 26933.184"                      db_pension_benefit[4] 26933.184
	ut_check "P5 basic amount 10214.4"                   db_flat_part[5] 10214.4
	ut_check "P5 pension 32614.4"                        db_pension_benefit[5] 32614.4
	ut_check "P6 not eligible (30 years, age 63)"        db_pension_elig[6] 0
	ut_check "P6 pension 0"                              db_pension_benefit[6] 0
	ut_check "P7 not eligible this year"                 db_pension_elig[7] 0

	prost_expected_benefit_next_year
	ut_check "P7 eligible next year"                     db_pension_elig_next[7] 1
	ut_check "P7 next year before the minimum 8220"      db_pension_benefit_base_next[7] 8220
	ut_check "P7 next year 8588"                         db_pension_benefit_next[7] 8588
	* P4 next year: 64 with 39 years, one year early -> x 0.928 ; basic amount 8,588 x 39 / 37.6667 = 8,892 ;
	*     8,892 x 0.928 + 0.39 x 0.928 x 60,000 = 8,251.776 + 21,715.2
	ut_check "P4 next year 29966.976"                    db_pension_benefit_next[4] 29966.976

	* ---- Minimum pension and early retirement (minimum_pension.applied). Not a case of the real rules (the
	*      full pension of an early retiree is far above the social pension): the minimum is raised to test the order.
	*      P4 unreduced: 8,664 + 0.38 x 60,000 = 31,464 ; two years early -> x 0.856
	* Minimum 35,000 applied last (switch off): max(26,933.184, 35,000) = 35,000
	replace db_pension_minpen = 35000 in 4
	prost_benefit_db
	ut_check "P4 minimum applied last: 35000"            db_pension_benefit[4] 35000
	* Minimum before the reduction: max(31,464, 35,000) x 0.856 = 29,960
	global db_minpen_before_early 1
	prost_benefit_db
	ut_check "P4 minimum, then reduction: 29960"         db_pension_benefit[4] 29960
	* Minimum 30,000 below the unreduced pension: no effect, 26,933.184
	replace db_pension_minpen = 30000 in 4
	prost_benefit_db
	ut_check "P4 minimum below the full pension"         db_pension_benefit[4] 26933.184
	* P3 (normal age, not early) is still raised to 8,588
	ut_check "P3 at the normal age: still 8588"          db_pension_benefit[3] 8588
	* Next year (one year early, unreduced 8,892 + 0.39 x 60,000 = 32,292): max(32,292, 35,000) x 0.928 = 32,480
	replace db_pension_minpen = 35000 in 4
	prost_expected_benefit_next_year
	ut_check "P4 next year, minimum then reduction"      db_pension_benefit_next[4] 32480
	replace db_pension_minpen = 8588 in 4
	global db_minpen_before_early 0

	* ---- Years until retirement is possible (prost_route_years_to_elig); los_gap = months missing for 15 years
	generate double los_gap = max(180 - los, 0)
	generate double years_to_elig = .
	* P6: 63 with 30 years: normal age in 2 years; the route needs 7.6667 more years of service -> 2
	* P4: 63 with 38 years: route open -> 0
	* P7: 64 with 14 years: age in 1 year, service in 1 year -> 1
	prost_route_years_to_elig years_to_elig
	ut_check "P6 two years to the normal age"            years_to_elig[6] 2
	ut_check "P4 can retire now"                         years_to_elig[4] 0
	ut_check "P7 one year"                               years_to_elig[7] 1
	* A man of 60 with 36 years: normal age in 5 years; route: age 62 in 2 years, service 37.6667 in 1.6667 years -> 2
	replace age = 60 in 6
	replace yos = 36 in 6
	replace los = 432 in 6
	replace los_gap = 0 in 6
	prost_route_years_to_elig years_to_elig
	ut_check "Route opens before the normal age: 2"      years_to_elig[6] 2

	* ---- Retirement ages in months: women, normal age 61 years 4 months
	*      age_frac = share of the year after the birthday; a woman is age + age_frac at the end of the year
	global db_fractional_ages 1
	generate float age_frac = .
	replace gender = 2
	replace yos = 20
	replace los = 240
	replace reference_wage = 40000
	* W1: 61, born early in the year (age_frac 0.5): 61.5 >= 61.3333 -> eligible; not late (floor(0.1667) = 0)
	*     basic amount 8,588 x 20 / 37.6667 = 4,560 ; increment 0.20 x 40,000 = 8,000 ; pension 12,560
	replace age = 61 in 1
	replace age_frac = 0.5 in 1
	* W2: 61, born late in the year (age_frac 0.2): 61.2 < 61.3333 -> not eligible this year
	replace age = 61 in 2
	replace age_frac = 0.2 in 2
	* W3: 62, age_frac 0.2: 62.2 >= 61.3333 -> eligible; 0.8667 year after the age -> not a whole year late
	replace age = 62 in 3
	replace age_frac = 0.2 in 3
	* W4: 63, age_frac 0.5: 63.5 - 61.3333 = 2.1667 -> 2 whole years late -> x 1.12 ; 12,560 x 1.12 = 14,067.2
	replace age = 63 in 4
	replace age_frac = 0.5 in 4
	replace age_frac = 0.5 in 5/7
	prost_eligibility_db
	prost_accrual
	prost_benefit_db
	ut_check "W1 eligible at 61.5"                       db_pension_elig[1] 1
	ut_check "W1 not late"                               db_years_late[1] 0
	ut_check "W1 pension 12560"                          db_pension_benefit[1] 12560
	ut_check "W2 not eligible at 61.2"                   db_pension_elig[2] 0
	ut_check "W3 eligible at 62.2"                       db_pension_elig[3] 1
	ut_check "W3 pension 12560 (not late)"               db_pension_benefit[3] 12560
	ut_check "W4 two whole years late"                   db_years_late[4] 2
	ut_check "W4 pension 14067.2"                        db_pension_benefit[4] 14067.2
	global db_fractional_ages 0
	global db_flat_on 0
	global db_n_routes 0

	* ---- Career-average reference wage (type 5): running average weighted by months of service
	global db_ref_wage_type 5
	ut_people 4 pension_class avg_db_covered_wage avg_dc_covered_wage reference_wage los dens
	replace pension_class = 1
	* R1: average 30,000 over 120 months; this year 12 months at 52,000 -> (30,000 x 120 + 52,000 x 12) / 132 = 32,000
	replace reference_wage = 30000 in 1
	replace los = 132 in 1
	replace dens = 12 in 1
	replace avg_db_covered_wage = 52000 in 1
	* R2: same person, 6 months worked -> (30,000 x 120 + 52,000 x 6) / 126 = 31,047.619
	replace reference_wage = 30000 in 2
	replace los = 126 in 2
	replace dens = 6 in 2
	replace avg_db_covered_wage = 52000 in 2
	* R3: did not work this year -> unchanged
	replace reference_wage = 30000 in 3
	replace los = 120 in 3
	replace dens = 0 in 3
	* R4: first year of work, 9 months at 35,000 -> 35,000
	replace los = 9 in 4
	replace dens = 9 in 4
	replace avg_db_covered_wage = 35000 in 4
	prost_reference_wage
	ut_check "R1 career average 32000"                   reference_wage[1] 32000
	ut_check "R2 six months: 31047.619"                  reference_wage[2] (30000*120+52000*6)/126
	ut_check "R3 no work: unchanged"                     reference_wage[3] 30000
	ut_check "R4 first year: 35000"                      reference_wage[4] 35000
