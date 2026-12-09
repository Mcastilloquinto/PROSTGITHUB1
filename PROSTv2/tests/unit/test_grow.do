* Block: growth of a threshold after its last dated value   program: prost_grow <global> <rule>
* Rules: 0 fixed, 1 prices, 2 wages, 3 minimum-pension index.
* Year: inflation 5% (stored in percent), wage growth 8% and minimum-pension index 3% (stored as fractions).
	global pindex_inflation 5
	global wage_growth_user 0.08
	global mpi_rate         0.03

	global ut_x 100
	prost_grow ut_x 0
	ut_check "fixed: 100"                 ${ut_x} 100
	* prices: 100 x 1.05 = 105
	prost_grow ut_x 1
	ut_check "prices: 105"                ${ut_x} 105
	* wages: 105 x 1.08 = 113.4
	prost_grow ut_x 2
	ut_check "wages: 113.4"               ${ut_x} 113.4
	* minimum-pension index: 113.4 x 1.03 = 116.802
	prost_grow ut_x 3
	ut_check "minimum-pension index: 116.802" ${ut_x} 116.802
	* a missing amount (no ceiling) stays missing
	global ut_y .
	prost_grow ut_y 2
	ut_check "missing stays missing"      ${ut_y} .
* Option A: coefficients. Real wage growth 2.857%, anchor 1%.
*   c:1:0.5:0  -> (5 + 0.5 x 2.857) / 100 = 6.4285%: 100 -> 106.4285
*   c:0:0:2    -> 2 x 1 / 100 = 2%: 106.4285 -> 108.55707
	global pindex_realwage 2.857
	global pindex_anchor   1
	global ut_x 100
	prost_grow ut_x c:1:0.5:0
	ut_check "coefficients 1, 0.5, 0: 106.4285"     ${ut_x} 106.4285
	prost_grow ut_x c:0:0:2
	ut_check "coefficients 0, 0, 2: 108.55707"      ${ut_x} 106.4285*1.02
* The ceiling with coefficients (prices x 1 = 5%): 186,416 x 1.05
	global db_covered_wage_min 50000
	global db_covered_wage_max 186416
	global grow_db_covered     2
	global grow_db_covered_max c:1:0:0
	prost_grow_covered_db
	ut_check "ceiling with coefficients: 195736.8"  ${db_covered_wage_max} 195736.8
	global grow_db_covered_max

* ---- Floor and ceiling of the DB contributory wage   program: prost_grow_covered_db
* Floor 50,000 and ceiling 186,416; wages grow 8%.
* Same rule for both (no ceiling rule given): floor 54,000 ; ceiling 186,416 x 1.08 = 201,329.28
	global db_covered_wage_min 50000
	global db_covered_wage_max 186416
	global grow_db_covered     2
	global grow_db_covered_max
	prost_grow_covered_db
	ut_check "floor with wages: 54000"            ${db_covered_wage_min} 54000
	ut_check "ceiling with wages: 201329.28"      ${db_covered_wage_max} 201329.28
* Ceiling rises by the amount of the floor (rule 4): floor 50,000 -> 54,000 (+4,000) ; ceiling 186,416 + 4,000 = 190,416
	global db_covered_wage_min 50000
	global db_covered_wage_max 186416
	global grow_db_covered_max 4
	prost_grow_covered_db
	ut_check "floor with wages: 54000"            ${db_covered_wage_min} 54000
	ut_check "ceiling + 4000: 190416"             ${db_covered_wage_max} 190416
* Ceiling with its own rule (prices 5%), floor with wages: 186,416 x 1.05 = 195,736.8
	global db_covered_wage_min 50000
	global db_covered_wage_max 186416
	global grow_db_covered_max 1
	prost_grow_covered_db
	ut_check "ceiling with prices: 195736.8"      ${db_covered_wage_max} 195736.8
	global grow_db_covered_max
