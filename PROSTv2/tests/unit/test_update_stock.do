* Block: yearly update of the pensions in payment   program: prost_update_stock <year>
* Age + 1, year + 1; a child's pension ends at its end age; a temporary pension ends in its end year;
* a spouse whose share was reduced because of the children returns to the full share.
	ut_people 4 age age_grp year status died_flag pension_benefit db_pension_benefit pension_benefit_last pension_end_year pension_end_reason ///
		surv_end_age surv_end_year surv_full_year surv_full_factor
	replace year = 2031
	replace status = 4
	replace died_flag = 0
	* P1: spouse, 40, paid 692.308 (0.9 / 1.3 of 1000) because of two children; the last child's pension ends when the
	*     stock reaches 2033, and the spouse then gets 692.308 x 1.3 = 900
	replace age = 40 in 1
	replace pension_benefit = 1000*0.9/1.3 in 1
	replace db_pension_benefit = 1000*0.9/1.3 in 1
	replace surv_full_year = 2033 in 1
	replace surv_full_factor = 1.3 in 1
	* P2: child, 14, pension 153.846, ends at 16
	replace age = 14 in 2
	replace pension_benefit = 153.846 in 2
	replace db_pension_benefit = 153.846 in 2
	replace surv_end_age = 16 in 2
	* P3: young spouse with a temporary pension to 2032
	replace age = 30 in 3
	replace pension_benefit = 500 in 3
	replace db_pension_benefit = 500 in 3
	replace surv_end_year = 2032 in 3
	* P4: a pensioner who died this year
	replace age = 80 in 4
	replace status = 2 in 4
	replace died_flag = 1 in 4
	replace pension_benefit = 2000 in 4
	replace db_pension_benefit = 2000 in 4

	* End of 2031: the stock moves to 2032
	prost_update_stock 2031
	ut_check "2032: year advanced"                       year[1] 2032
	ut_check "2032: spouse is 41"                        age[1] 41
	ut_check "2032: spouse still on the reduced share"   pension_benefit[1] 1000*0.9/1.3
	ut_check "2032: child is 15, still paid"             pension_benefit[2] 153.846
	ut_check "2032: temporary pension ended"             pension_benefit[3] .
	ut_check "2032: temporary pension: status 99"        status[3] 99
	ut_check "2032: end reason 3 (temporary)"            pension_end_reason[3] 3
	ut_check "2032: the dead pensioner has status 99"    status[4] 99
	* End of 2032: the stock moves to 2033; the child reaches 16 and its pension ends; the spouse returns to 900
	prost_update_stock 2032
	ut_check "2033: child's pension ended at 16"         pension_benefit[2] .
	ut_check "2033: end reason 2 (age)"                  pension_end_reason[2] 2
	ut_check "2033: spouse back to the full share 900"   pension_benefit[1] 900
	ut_check "2033: DB part as well"                     db_pension_benefit[1] 900
	* End of 2033: the factor must not be applied twice
	prost_update_stock 2033
	ut_check "2034: spouse still 900 (applied once)"     pension_benefit[1] 900
