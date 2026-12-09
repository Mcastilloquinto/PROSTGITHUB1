* Second reference wage (survivors stage 2b, 19 Nov 2026): average of the last 500 weeks with contributions,
* revalued with prices (Mexico, LSS 1997 art. 141). 500 weeks = 500 / 52 x 12 = 115.3846 months.
* Programs: prost_rw2_setup, prost_rw2_update, prost_rw2_average (engine/blocks/reference_wage_weeks.do).
	global rw2_on 1
	global rw2_months = 500 / 52 * 12
	global rw2_reval 1
	global pindex_inflation 4
	global wage_growth_user 0.05

	ut_people 3 los reference_wage dens pension_class avg_db_covered_wage avg_dc_covered_wage
	replace pension_class = 1
	* A: 60 months of service, reference wage 10,000 -> five slots of 12 months at 10,000
	replace los = 60 in 1
	replace reference_wage = 10000 in 1
	* B: 200 months, reference wage 8,000 -> ten slots of 12 months (120) at 8,000
	replace los = 200 in 2
	replace reference_wage = 8000 in 2
	* C: no service yet
	replace los = 0 in 3
	quietly prost_rw2_setup
	ut_check "A base year: 10000"                          rw2_avg[1] 10000
	ut_check "A flagged as from the base file"             rw2_from_base[1] 1
	ut_check "B base year: 8000 (115.4 of 120 months)"     rw2_avg[2] 8000
	ut_check "C no service: none"                          rw2_avg[3] .

	* Next year: prices +4%. A works 12 months at 12,000: (12,000 x 12 + 10,400 x 60) / 72 = 10,666.667
	* B does not work: 8,000 x 1.04 = 8,320. C works 6 months at 5,000: 5,000
	replace dens = 12 in 1
	replace avg_db_covered_wage = 12000 in 1
	replace dens = 0 in 2
	replace dens = 6 in 3
	replace avg_db_covered_wage = 5000 in 3
	prost_rw2_update
	ut_check "A one year later: 10666.667"                 rw2_avg[1] (12000*12+10400*60)/72
	ut_check "B not working: revalued to 8320"             rw2_avg[2] 8320
	ut_check "C first months: 5000"                        rw2_avg[3] 5000

	* No revaluation; A works ten more years of 12 months at 2,000: the base-year months leave the average
	global rw2_reval 0
	replace avg_db_covered_wage = 2000 in 1
	forvalues y = 1/10 {
		quietly prost_rw2_update
	}
	ut_check "A after 10 more years: 2000"                 rw2_avg[1] 2000
	ut_check "A no longer from the base file"              rw2_from_base[1] 0
	global rw2_on 0
	global rw2_reval 1
