* Block: units   program: prost_to_currency <wage-unit file> <columns>
* Every amount is converted to local currency a month with the unit named in its <column>_unit.
* Units in 2024: CUR = 1 a month; UMA = 100 a day; ANN = 24,000 a year. A day is 30.4 days a month (engine constant).
	clear
	input int year str8 wage_unit_symbol double wage_unit_value str8 wage_unit_freq
	2024 "CUR" 1     "monthly"
	2024 "UMA" 100   "daily"
	2024 "ANN" 24000 "annual"
	end
	tempfile units
	save `units'

	clear
	input int year double a str8 a_unit double b str8 b_unit double c str8 c_unit double d str8 d_unit
	2024 2 "UMA" 0.5 "ANN" 38 "CUR" 7 "XXX"
	end
	prost_to_currency `units' a b c
	* a: 2 UMA      = 2 x 100 x 30.4      = 6080 a month
	* b: 0.5 ANN    = 0.5 x 24000 / 12    = 1000 a month
	* c: 38 in the currency               = 38
	ut_check "2 daily units: 6080"      a[1] 6080
	ut_check "half an annual unit: 1000" b[1] 1000
	ut_check "currency: 38"             c[1] 38
	* d is in a unit the table does not know: the run must stop (error 459), never read the amount as currency
	capture prost_to_currency `units' d
	local rc = _rc
	ut_check "unknown unit stops the run (459)" `rc' 459
	* a column without its unit column must stop too
	generate double e = 5
	capture prost_to_currency `units' e
	local rc = (_rc != 0)
	ut_check "missing unit column stops the run" `rc' 1
