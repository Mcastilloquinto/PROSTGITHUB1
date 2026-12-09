* Disability block (stage D1, 19 Nov 2026): prost_disability_amount, Albanian rules of 2022 (rules/ALB/rules.yaml):
*   service needed = 3/4 x (age - 20) years; below 20: 12 months (Art. 35)
*   full pension = old-age formula without reduction: social pension 8,588 x service / 37.6667 (= 228 a year)
*                  + 1% x service x reference wage; at least 75% x contribution floor 32,000 = 24,000 (Art. 36)
*   period not met, full degree: full x service / service needed, with at least 12 months (Art. 37/1)
*   partial: 50% of the full pension, only with the period (Art. 37); care: + 15% of the last wage (Art. 38)
*   degrees: 1 full, 2 partial, 3 full with care
	global dis_young_age 20
	global dis_young_years 1
	global dis_req_share 0.75
	global dis_req_from_age 20
	global dis_req_years 0
	global dis_partial_share 0.5
	global dis_partial_needs_condition 1
	global dis_reduced_pro_rata 1
	global dis_reduced_min_years 1
	global dis_min_share_floor 0.75
	global dis_care_share 0.15
	global db_covered_wage_min 32000
	global db_flat_on        1
	global db_flat_amount    8588
	global db_flat_pro_rata  1
	global db_flat_cap       .
	global db_flat_full_m    37.666666666666664
	global db_flat_full_f    37.666666666666664
	global db_late_method     1
	global db_late_increment  0.06
	global db_late_max_years  .

	ut_people 8 age gender los yos reference_wage wage db_standard_rate db_late_bonus db_min_service_req db_accrual_max dis_degree
	replace gender = 1
	replace db_standard_rate = 0.15
	replace db_late_bonus = 0.01
	replace db_min_service_req = 15
	replace db_accrual_max = 1e15
	replace age = 50
	replace dis_degree = 1
	* D1: 25 years (needed 22.5): full = 0.25 x 50,000 + 25 x 228 = 18,200 -> minimum 24,000
	replace yos = 25 in 1
	replace reference_wage = 50000 in 1
	* D2: 30 years, reference wage 80,000: 24,000 + 6,840 = 30,840 (above the minimum)
	replace yos = 30 in 2
	replace reference_wage = 80000 in 2
	* D3: 15 years < 22.5: reduced, (7,500 + 3,420) x 15 / 22.5 = 7,280 (no minimum)
	replace yos = 15 in 3
	replace reference_wage = 50000 in 3
	* D4: as D3, partial degree: period not met -> no pension
	replace yos = 15 in 4
	replace reference_wage = 50000 in 4
	replace dis_degree = 2 in 4
	* D5: as D2, partial: 0.5 x 30,840 = 15,420
	replace yos = 30 in 5
	replace reference_wage = 80000 in 5
	replace dis_degree = 2 in 5
	* D6: as D2, with care, last wage 90,000: 30,840 + 13,500 = 44,340
	replace yos = 30 in 6
	replace reference_wage = 80000 in 6
	replace wage = 90000 in 6
	replace dis_degree = 3 in 6
	* D7: aged 19 with 18 months (the young need 12): 40,000 x (0.15 + 0.01 x (1.5 - 15)) + 342 = 942 -> 24,000
	replace age = 19 in 7
	replace yos = 1.5 in 7
	replace reference_wage = 40000 in 7
	* D8: 6 months at 50: below the 12 months of the reduced pension -> no pension
	replace yos = 0.5 in 8
	replace reference_wage = 50000 in 8
	replace los = yos * 12

	prost_disability_amount
	ut_check "D1 service needed 22.5"                  dis_need[1] 22.5
	ut_check "D1 period met"                           dis_met[1] 1
	ut_check "D1 raised to 75% of the floor: 24000"    dis_pension[1] 24000
	ut_check "D2 full pension 30840"                   dis_pension[2] 30840
	ut_check "D3 period not met"                       dis_met[3] 0
	ut_check "D3 reduced pension 7280"                 dis_pension[3] 7280
	ut_check "D4 partial without the period: none"     dis_pension[4] .
	ut_check "D5 partial 15420"                        dis_pension[5] 15420
	ut_check "D6 with care 44340"                      dis_pension[6] 44340
	ut_check "D7 young: 12 months needed"              dis_need[7] 1
	ut_check "D7 young: minimum 24000"                 dis_pension[7] 24000
	ut_check "D8 six months: none"                     dis_pension[8] .
	global db_flat_on 0
