* Block: pension if retiring one year later   program: prost_expected_benefit_next_year
* Same rules as the current-year blocks, with age + 1 and service + 1.
* Rules: normal age 65, early age 60 (men); minimum service 20; base 50%, +1% a further year, maximum 80%,
*        5% lost per year early; no minimum, no maximum pension.
	global db_retage_male         65
	global db_retage_female       60
	global db_n_routes   1
	global db_rt_agem_1  60
	global db_rt_agef_1  55
	global db_rt_svcm_1  .
	global db_rt_svcf_1  .
	global db_rt_red_1   0.05
	global db_rt_grp_1   0
	global db_accrual_reform_year .
	global db_accrual_rate_post   .
	global db_late_method         0
	global db_late_increment      0
	global db_late_max_years      .

	ut_people 2 age gender yos yos_next los_post pension_class reference_wage db_min_service_req db_standard_rate db_late_bonus db_accrual_max db_early_penalty ///
		db_pension_elig_mincont_next db_pension_elig_age_next db_pension_elig_early_next db_pension_elig_next db_years_early_next db_years_late_next ///
		db_replacement_rate_next db_pension_benefit_base_next db_pension_benefit_next db_pension_maxpen db_pension_minpen
	replace gender = 1
	replace pension_class = 1
	replace reference_wage = 10000
	replace db_min_service_req = 20
	replace db_standard_rate = 0.50
	replace db_late_bonus = 0.01
	replace db_accrual_max = 0.80
	replace db_early_penalty = 0.05
	replace db_pension_minpen = 0
	* P1: 64 with 19 years. Next year: 65 with 20 years -> eligible; rate 0.50 + 0 = 0.50; pension 10000 x 0.50 = 5000
	replace age = 64 in 1
	replace yos = 19 in 1
	* P2: 61 with 25 years. Next year: 62 with 26 years -> eligible on the early age, 3 years early;
	*     rate (0.50 + 6 x 0.01) x (1 - 3 x 0.05) = 0.56 x 0.85 = 0.476; pension 4760
	replace age = 61 in 2
	replace yos = 25 in 2

	prost_expected_benefit_next_year
	ut_check "P1 service next year = 20"      yos_next[1] 20
	ut_check "P1 eligible next year"          db_pension_elig_next[1] 1
	ut_check "P1 pension next year 5000"      db_pension_benefit_next[1] 5000
	ut_check "P2 years early next year = 3"   db_years_early_next[2] 3
	ut_check "P2 rate next year 0.476"        db_replacement_rate_next[2] 0.476
	ut_check "P2 pension next year 4760"      db_pension_benefit_next[2] 4760
	global db_n_routes 0
