* Block: minimum pension (DB)   program: prost_minimum_pension_db
* Formula, applied in this order for age, service and wage:
*     minimum = minimum x (1 + share x steps) + amount x steps
* Rules: base 1,000.
*   age    : from 60 to 65, 1 step a year, +50 a step
*   service: from 20 to 25 years, 2 steps a year, +1% a step
*   wage   : steps of 1 for each multiple of 2,000 above 2,000, up to 10,000 (4 steps), +10% a step
	global db_minpen_base      1000
	global db_minpen_age       60
	global db_minpen_age_max   65
	global db_minpen_age_step  1
	global db_minpen_age_pct   0
	global db_minpen_age_lvl   50
	global db_minpen_yos       20
	global db_minpen_yos_max   25
	global db_minpen_yos_step  2
	global db_minpen_yos_pct   0.01
	global db_minpen_yos_lvl   0
	global db_minpen_wage      2000
	global db_minpen_wage_max  10000
	global db_minpen_wage_step 1
	global db_minpen_wage_pct  0.10
	global db_minpen_wage_lvl  0

	ut_people 3 age yos reference_wage db_pension_minpen
	* P1: 63, 22 years, reference wage 5,000
	*   age    : min(63 - 60, 5) = 3 steps            -> 1000 + 3 x 50          = 1150
	*   service: floor(min(22 - 20, 5) x 2) = 4 steps -> 1150 x (1 + 4 x 0.01)  = 1196
	*   wage   : floor((5000 - 2000) / 2000) = 1 step -> 1196 x (1 + 1 x 0.10)  = 1315.6
	replace age = 63 in 1
	replace yos = 22 in 1
	replace reference_wage = 5000 in 1
	* P2: 70, 40 years, 30,000: every supplement at its maximum
	*   age 5 steps -> 1250 ; service 10 steps -> 1250 x 1.10 = 1375 ; wage min(14, 4) = 4 steps -> 1375 x 1.40 = 1925
	replace age = 70 in 2
	replace yos = 40 in 2
	replace reference_wage = 30000 in 2
	* P3: 55, 10 years, 1,000: no supplement -> 1000
	replace age = 55 in 3
	replace yos = 10 in 3
	replace reference_wage = 1000 in 3

	prost_minimum_pension_db
	ut_check "P1 1315.6" db_pension_minpen[1] 1315.6
	ut_check "P2 1925"   db_pension_minpen[2] 1925
	ut_check "P3 1000"   db_pension_minpen[3] 1000

	* A missing number of steps switches the supplement off (B7: "positive and not missing").
	* P1 without the age supplement: 1000 -> x 1.04 = 1040 -> x 1.10 = 1144
	global db_minpen_age_step .
	prost_minimum_pension_db
	ut_check "P1 age steps missing: 1144" db_pension_minpen[1] 1144
	* Zero steps for service as well: 1000 x 1.10 = 1100
	global db_minpen_yos_step 0
	prost_minimum_pension_db
	ut_check "P1 age and service off: 1100" db_pension_minpen[1] 1100
