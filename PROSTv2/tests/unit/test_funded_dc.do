* Block: funded DC scheme   program: prost_funded_dc <year>
* Contributions by wage band, account, annuity, eligibility, minimum pension and top-up.
* Rules for 2030:
*   employer : 5% up to a wage of 10,000 and 8% above, plus a flat 2%      employee: flat 1%
*   government: flat 0.5% of the wage, plus 10 a month worked for wages up to 8,000
*   gross return 5%, asset fee 0.5% -> net return 4.5% (nominal); inflation 4%
*   annuity: real discount rate 3%, not indexed; minimum service 20 years; normal age 65, early age 60
*   minimum pension 1,000, no supplements; no maximum pension
	global dc_covered_wage_max 50000
	global dc_covered_wage_min 0
	foreach p in employer employee gov {
		global dc_`p'_max_year 2030
	}
	global grow_dc_tiers    2
	global dc_thr_scale_er  1
	global dc_thr_scale_ee  1
	global dc_thr_scale_gov 1
	global dc_employer_nbrackets_2030 2
	global dc_employer_thresh_1_2030  10000
	global dc_employer_rate_1_2030    5
	global dc_employer_thresh_2_2030  1e15
	global dc_employer_rate_2_2030    8
	global dc_ssc_er 2
	global dc_employee_nbrackets_2030 1
	global dc_employee_thresh_1_2030  1e15
	global dc_employee_rate_1_2030    0
	global dc_ssc_ee 1
	global dc_gov_nbrackets_2030 1
	global dc_gov_thresh_1_2030  8000
	global dc_gov_subsidy_1_2030 10
	global dc_ssc_gov 0.5
	global dc_performance_max_year 2030
	global dc_return_gross_2030    0.05
	global dc_fees_mer_2030        0.005
	global dc_fees_flat_2030       0
	global dc_annuity_rate_2030    0.03
	global dc_annuity_indexed_2030 0
	global dc_return_is_real       0
	global pindex_inflation        4
	global dc_min_service_req      20
	global dc_retage_male          65
	global dc_retage_female        65
	global dc_retage_early_male    60
	global dc_retage_early_female  60
	global dc_early_minpen_mult    0
	global dc_minpen_base          1000
	foreach k in age age_max age_step age_pct age_lvl yos yos_max yos_step yos_pct yos_lvl wage wage_max wage_step wage_pct wage_lvl {
		global dc_minpen_`k' 0
	}
	global dc_pension_max .
	global dc_maxpen_age_scale 0
	global dc_maxpen_age_threshold 0
	global dc_maxpen_yos_scale 0
	global dc_maxpen_yos_threshold 0

	ut_people 2 id year dens wage status pension_class age gender los yos reference_wage life_expectancy iacc ///
		dc_covered_wage employer_ssc_rate dc_employer_ssc gov_subsidy government_ssc_rate dc_government_ssc employee_ssc_rate dc_employee_ssc ///
		dc_total_contrib dc_annuity_factor dc_annuity_factor_next dc_annuity dc_pension_elig_mincont dc_pension_elig_minpen ///
		dc_pension_elig_early dc_pension_elig_age dc_pension_elig dc_pension_minpen dc_pension_maxpen dc_pension_benefit dc_gov_pension minimum_pension
	replace year = 2030
	replace status = 1
	replace pension_class = 2
	replace gender = 1
	* P1: wage 6,000, 12 months worked, account 100,000; 65 years old, 300 months (25 years) of service, life expectancy 20
	*   employer  : (5% + 2%) x 6000 x 12                 = 5040
	*   government: 10 x 12 + 0.5% x 6000 x 12 = 120 + 360 = 480
	*   employee  : 1% x 6000 x 12                        = 720
	*   total 6240 ; account (100000 + 6240) x 1.045      = 111020.8
	*   annuity factor: nominal rate 1.03 x 1.04 - 1 = 7.12%; (1 - 1.0712^-20) / 0.0712 = 10.496
	*   annuity 111020.8 / (12 x 10.496) = 881.5 a month ; below the minimum 1000 -> top-up 118.5, pension 1000
	replace id = 1 in 1
	replace wage = 6000 in 1
	replace dens = 12 in 1
	replace iacc = 100000 in 1
	replace age = 65 in 1
	replace los = 300 in 1
	replace yos = 25 in 1
	replace life_expectancy = 20 in 1
	* P2: did not work this year (0 months), account 50,000; 60 years old, 10 years of service
	*   no contributions ; account 50000 x 1.045 = 52250 ; service 10 < 20 -> not eligible, pension 0
	replace id = 2 in 2
	replace wage = 15000 in 2
	replace dens = 0 in 2
	replace iacc = 50000 in 2
	replace age = 60 in 2
	replace los = 120 in 2
	replace yos = 10 in 2
	replace life_expectancy = 24 in 2

	prost_funded_dc 2030
	sort id
	ut_check "P1 employer contributions 5040"     dc_employer_ssc[1] 5040
	ut_check "P1 government contributions 480"    dc_government_ssc[1] 480
	ut_check "P1 employee contributions 720"      dc_employee_ssc[1] 720
	ut_check "P1 total contributions 6240"        dc_total_contrib[1] 6240
	ut_check "P1 account 111020.8"                iacc[1] 111020.8
	ut_check "P1 annuity factor 10.496"           dc_annuity_factor[1] (1-(1/(1.03*1.04))^20)/(1.03*1.04-1)
	ut_check "P1 annuity factor is about 10.496"  dc_annuity_factor[1] 10.496 1e-3
	ut_check "P1 annuity 881.5"                   dc_annuity[1] 111020.8/(12*(1-(1/(1.03*1.04))^20)/(1.03*1.04-1))
	ut_check "P1 eligible"                        dc_pension_elig[1] 1
	ut_check "P1 minimum pension 1000"            dc_pension_minpen[1] 1000
	ut_check "P1 top-up = 1000 - annuity"         dc_gov_pension[1] 1000-111020.8/(12*(1-(1/(1.03*1.04))^20)/(1.03*1.04-1))
	ut_check "P1 pension raised to 1000"          dc_pension_benefit[1] 1000
	ut_check "P1 flagged as minimum pension"      minimum_pension[1] 1
	ut_check "P2 no contributions"                dc_total_contrib[2] 0
	ut_check "P2 account 52250"                   iacc[2] 52250
	ut_check "P2 not eligible (10 years < 20)"    dc_pension_elig[2] 0
	ut_check "P2 pension 0"                       dc_pension_benefit[2] 0

* Corrections 2 and 3 (Marola, folded in 23 Nov 2026): early retirement at 62 with the balance test
*   annuity >= 1.3 x minimum pension. Minimum pension 1000 rising 2% a year of age from 60 (to 70):
*   at 62 it is 1040 (test 1352); at the reference age 60 it is 1000 (test 1300).
*   The minimum pension enters the year MISSING (first projection year): the test must use this year's value.
*   P3: annuity 1320 a month -> eligible only with the reference age 60.  P4: annuity 1400 -> eligible in both cases.
	global dc_early_minpen_mult 1.3
	global dc_minpen_age     60
	global dc_minpen_age_max 70
	global dc_minpen_age_step 1
	global dc_minpen_age_pct 0.02
	local af = (1-(1/(1.03*1.04))^20)/(1.03*1.04-1)
	foreach ra in "" 60 {
		global dc_early_minpen_ref_age `ra'
		ut_people 2 id year dens wage status pension_class age gender los yos reference_wage life_expectancy iacc ///
			dc_covered_wage employer_ssc_rate dc_employer_ssc gov_subsidy government_ssc_rate dc_government_ssc employee_ssc_rate dc_employee_ssc ///
			dc_total_contrib dc_annuity_factor dc_annuity_factor_next dc_annuity dc_pension_elig_mincont dc_pension_elig_minpen ///
			dc_pension_elig_early dc_pension_elig_age dc_pension_elig dc_pension_minpen dc_pension_maxpen dc_pension_benefit dc_gov_pension minimum_pension
		replace year = 2030
		replace status = 1
		replace pension_class = 2
		replace gender = 1
		replace id = _n
		replace wage = 6000
		replace dens = 0
		replace age = 62
		replace los = 300
		replace yos = 25
		replace life_expectancy = 20
		replace dc_pension_minpen = .
		replace iacc = 1320 * 12 * `af' / 1.045 in 1
		replace iacc = 1400 * 12 * `af' / 1.045 in 2
		prost_funded_dc 2030
		sort id
		ut_check "C2: minimum pension at 62 = 1040 (ref age '`ra'')"   dc_pension_minpen[1] 1040
		ut_check "C3: P3 annuity 1320 (ref age '`ra'')"                 dc_annuity[1] 1320 1e-6
		ut_check "C3: P3 early-eligible only with ref age 60 ('`ra'')" dc_pension_elig[1] `=("`ra'" == "60")'
		ut_check "C2: P4 early-eligible in the first year ('`ra'')"    dc_pension_elig[2] 1
	}
	global dc_early_minpen_ref_age ""
	global dc_early_minpen_mult 0
	foreach k in age age_max age_step age_pct {
		global dc_minpen_`k' 0
	}
