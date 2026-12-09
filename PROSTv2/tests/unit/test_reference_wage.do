* Block: reference wage   program: prost_reference_wage
* Method final_average (type 4): exact average of the last N annual covered wages.
* Method moving_average (type 1): reference = reference x (N - 1)/N + this year's wage / N.

* ---- final_average, N = 3 this year, at most 5 years kept
	global db_ref_wage_type  4
	global db_ref_wage_max_n 5
	global db_ref_wage_n_cur 3
	ut_people 3 pension_class avg_db_covered_wage avg_dc_covered_wage reference_wage wage_hist1 wage_hist2 wage_hist3 wage_hist4 wage_hist5
	replace pension_class = 1
	* P1: past wages 100, 90, 80, 70, 60 (most recent first); this year 110
	*     history becomes 110, 100, 90, 80, 70 ; average of the last 3 = (110 + 100 + 90) / 3 = 100
	replace wage_hist1 = 100 in 1
	replace wage_hist2 = 90  in 1
	replace wage_hist3 = 80  in 1
	replace wage_hist4 = 70  in 1
	replace wage_hist5 = 60  in 1
	replace avg_db_covered_wage = 110 in 1
	* P2: same past wages, did not work this year (no covered wage): history unchanged; (100 + 90 + 80) / 3 = 90
	replace wage_hist1 = 100 in 2
	replace wage_hist2 = 90  in 2
	replace wage_hist3 = 80  in 2
	replace wage_hist4 = 70  in 2
	replace wage_hist5 = 60  in 2
	* P3: first year of work, wage 50: the average of the one wage there is = 50
	replace avg_db_covered_wage = 50 in 3
	prost_reference_wage
	ut_check "P1 average of 110, 100, 90 = 100" reference_wage[1] 100
	ut_check "P1 oldest wage kept is 70"         wage_hist5[1] 70
	ut_check "P2 no work: (100+90+80)/3 = 90"    reference_wage[2] 90
	ut_check "P3 first wage: 50"                 reference_wage[3] 50
	* N = 5: P1 history is now 110, 110, 100, 90, 80 after a second year at 110 -> (110+110+100+90+80)/5 = 98
	global db_ref_wage_n_cur 5
	prost_reference_wage
	ut_check "P1 second year, N = 5: 98"         reference_wage[1] 98

* ---- moving_average, N = 5
	global db_ref_wage_type 1
	global db_ref_wage_n    5
	ut_people 2 pension_class avg_db_covered_wage avg_dc_covered_wage reference_wage
	replace pension_class = 1
	* P1: reference 100, wage 150 -> 100 x 4/5 + 150/5 = 80 + 30 = 110
	replace reference_wage = 100 in 1
	replace avg_db_covered_wage = 150 in 1
	* P2: no reference yet, wage 200 -> starts at 200, then 200 x 4/5 + 200/5 = 200
	replace avg_db_covered_wage = 200 in 2
	prost_reference_wage
	ut_check "moving average: 110"          reference_wage[1] 110
	ut_check "moving average, first year: 200" reference_wage[2] 200
