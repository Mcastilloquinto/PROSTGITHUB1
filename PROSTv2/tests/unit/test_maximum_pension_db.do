* Block: maximum pension (DB)   program: prost_maximum_pension_db
* Formula: maximum x (1 + age rate x years above the age threshold) x (1 + service rate x years above the service threshold)
* Rules: 5,000; +2% a year of age above 65; +1% a year of service above 30.
	global db_pension_max          5000
	global db_maxpen_age_scale     0.02
	global db_maxpen_age_threshold 65
	global db_maxpen_yos_scale     0.01
	global db_maxpen_yos_threshold 30

	ut_people 2 age yos db_pension_maxpen
	* P1: 67, 32 years -> 5000 x (1 + 0.02 x 2) = 5200 ; x (1 + 0.01 x 2) = 5304
	replace age = 67 in 1
	replace yos = 32 in 1
	* P2: 60, 10 years -> 5000
	replace age = 60 in 2
	replace yos = 10 in 2
	prost_maximum_pension_db
	ut_check "P1 5304" db_pension_maxpen[1] 5304
	ut_check "P2 5000" db_pension_maxpen[2] 5000

	* No maximum pension in the rules: the amount is missing and so is the maximum (it then never binds)
	global db_pension_max .
	prost_maximum_pension_db
	ut_check "no maximum: missing" db_pension_maxpen[1] .
