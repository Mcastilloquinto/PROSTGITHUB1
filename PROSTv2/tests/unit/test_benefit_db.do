* Block: DB pension   program: prost_benefit_db
* Formula: pension = max(min(reference wage x rate, maximum), minimum) if eligible, else 0; 0 for DC members.
	ut_people 6 reference_wage db_replacement_rate db_pension_elig pension_class db_pension_benefit_base db_pension_maxpen db_pension_minpen db_pension_benefit
	replace pension_class = 1
	replace db_pension_elig = 1
	replace db_pension_maxpen = 8000
	replace db_pension_minpen = 1000
	* P1: 10,000 x 20/35 = 5714.2857 -> between 1000 and 8000 -> 5714.2857
	replace reference_wage = 10000 in 1
	replace db_replacement_rate = 20/35 in 1
	* P2: 1,000 x 0.5 = 500 -> raised to the minimum 1000
	replace reference_wage = 1000 in 2
	replace db_replacement_rate = 0.5 in 2
	* P3: 30,000 x 0.9 = 27000 -> cut to the maximum 8000
	replace reference_wage = 30000 in 3
	replace db_replacement_rate = 0.9 in 3
	* P4: not eligible -> 0 (and no minimum pension)
	replace reference_wage = 10000 in 4
	replace db_replacement_rate = 0.5 in 4
	replace db_pension_elig = 0 in 4
	* P5: DC member -> DB pension 0
	replace reference_wage = 10000 in 5
	replace db_replacement_rate = 0.5 in 5
	replace pension_class = 2 in 5
	* P6: no maximum (missing): 20,000 x 0.6 = 12000 stays 12000
	replace reference_wage = 20000 in 6
	replace db_replacement_rate = 0.6 in 6
	replace db_pension_maxpen = . in 6

	prost_benefit_db
	ut_check "P1 10000 x 20/35"            db_pension_benefit[1] 10000*20/35
	ut_check "P1 before minimum and maximum" db_pension_benefit_base[1] 10000*20/35
	ut_check "P2 raised to the minimum"    db_pension_benefit[2] 1000
	ut_check "P2 before the minimum: 500"  db_pension_benefit_base[2] 500
	ut_check "P3 cut to the maximum"       db_pension_benefit[3] 8000
	ut_check "P4 not eligible: 0"          db_pension_benefit[4] 0
	ut_check "P5 DC member: 0"             db_pension_benefit[5] 0
	ut_check "P6 no maximum: 12000"        db_pension_benefit[6] 12000
