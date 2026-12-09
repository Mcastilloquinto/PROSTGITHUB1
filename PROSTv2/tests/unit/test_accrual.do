* Block: accrual and adjustments   program: prost_accrual
* Formula: rate = base + increment x max(service - minimum service, 0); capped at the maximum;
*          x max(1 - years early x reduction, 0); x (1 + late increment x min(years late, max years)) if linear.
	global db_retage_male         65
	global db_retage_female       60
	global db_accrual_reform_year .
	global db_accrual_rate_post   .
	global db_late_method         0
	global db_late_increment      0
	global db_late_max_years      .

	ut_people 5 age gender yos los_post db_years_early db_years_late db_replacement_rate db_standard_rate db_late_bonus db_min_service_req db_accrual_max db_early_penalty
	* P1-P3: Mozambique: base 15/35 at 15 years, 1/35 for each further year, maximum 100%, no early reduction
	replace db_standard_rate   = 15/35 in 1/3
	replace db_late_bonus      = 1/35  in 1/3
	replace db_min_service_req = 15    in 1/3
	replace db_accrual_max     = 1     in 1/3
	replace db_early_penalty   = 0     in 1/3
	replace gender = 1 in 1/3
	replace age    = 65 in 1/3
	replace los_post = 60 in 1/3
	* P1: 20 years -> 15/35 + (20 - 15) x 1/35 = 20/35 = 0.571429
	replace yos = 20 in 1
	* P2: 40 years -> 15/35 + 25/35 = 40/35 = 1.142857 -> capped at 1
	replace yos = 40 in 2
	* P3: 10 years (below the minimum) -> 15/35 + 0 = 0.428571 (eligibility is decided elsewhere)
	replace yos = 10 in 3
	* P4, P5: base 50% at 20 years, 1% a further year, maximum 80%, 5% lost per year early
	replace db_standard_rate   = 0.50 in 4/5
	replace db_late_bonus      = 0.01 in 4/5
	replace db_min_service_req = 20   in 4/5
	replace db_accrual_max     = 0.80 in 4/5
	replace db_early_penalty   = 0.05 in 4/5
	replace yos = 25 in 4/5
	replace los_post = 0 in 4/5
	* P4: man, 62 = 3 years early -> (0.50 + 5 x 0.01) = 0.55 ; x (1 - 3 x 0.05) = 0.55 x 0.85 = 0.4675
	replace gender = 1 in 4
	replace age    = 62 in 4
	* P5: woman, 63 = 3 years late (normal age 60) -> 0.55, no reduction, no credit for late retirement = 0.55
	replace gender = 2 in 5
	replace age    = 63 in 5

	prost_accrual
	ut_check "P1 20 years: 20/35"                 db_replacement_rate[1] 20/35
	ut_check "P2 40 years: capped at 1"           db_replacement_rate[2] 1
	ut_check "P3 10 years: base 15/35"            db_replacement_rate[3] 15/35
	ut_check "P4 3 years early: 0.4675"           db_replacement_rate[4] 0.4675
	ut_check "P4 years early = 3"                 db_years_early[4] 3
	ut_check "P5 late, no credit: 0.55"           db_replacement_rate[5] 0.55
	ut_check "P5 years late = 3"                  db_years_late[5] 3

	* Late retirement, linear: 4% a year, at most 2 years. P5: 0.55 x (1 + 0.04 x min(3, 2)) = 0.55 x 1.08 = 0.594
	* P4 (early, 0 years late): unchanged 0.4675. P2: 1 x (1 + 0) = 1.
	global db_late_method    1
	global db_late_increment 0.04
	global db_late_max_years 2
	prost_accrual
	ut_check "P5 late credit, capped at 2 years: 0.594" db_replacement_rate[5] 0.594
	ut_check "P4 unchanged by the late credit"           db_replacement_rate[4] 0.4675
	* No limit on the years: 0.55 x (1 + 0.04 x 3) = 0.55 x 1.12 = 0.616
	global db_late_max_years .
	prost_accrual
	ut_check "P5 late credit, no limit: 0.616"           db_replacement_rate[5] 0.616
	global db_late_method 0

	* Service-period reform: service before the reform accrues the old increment, service from it 2% a year.
	* P1: 20 years, of which 60 months = 5 years after the reform:
	*     (20 - 5) x 1/35 + 5 x 0.02 = 15/35 + 0.10 = 0.528571
	global db_accrual_reform_year 2026
	global db_accrual_rate_post   0.02
	prost_accrual
	ut_check "P1 reform: 15/35 + 0.10"            db_replacement_rate[1] 15/35+0.10
	* P3 (10 years, below the minimum service): the reform formula does not apply -> 15/35
	ut_check "P3 reform not applied below minimum service" db_replacement_rate[3] 15/35
	global db_accrual_reform_year .
	global db_accrual_rate_post   .
