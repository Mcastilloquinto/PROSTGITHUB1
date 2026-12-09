* Survivors of DC members (stages 2c-2d, 19 Nov 2026): capital sum of survivor records (prost_dc_capital).
*   capital = monthly pension x 12 x (1 - ((1 + g) / (1 + i))^n) / (i - g), the DC annuity formula
*   i = nominal rate 5%, g = pension growth 2%, n = life expectancy (life pensions), years to the end age
*   (children) or to the end year (temporary spouses)
	global dc_nominal_rate 0.05
	global dc_pension_growth 0.02
	global dc_af_spread 0.03
	global lifeexpect_max_year 2030
	capture prost_tempfile_start
	preserve
		clear
		input int year_merge int age byte gender double life_expectancy
		2025 40 2 40
		2025 10 1 66
		2025 30 2 50
		end
		prost_tempfile life_expect_database
		save ${life_expect_database}, replace
	restore
	ut_people 3 gender age pension_benefit surv_end_age surv_end_year startyear
	replace startyear = 2025
	* S1: widow of 40, 1,000 a month for life (life expectancy 40)
	replace gender = 2 in 1
	replace age = 40 in 1
	replace pension_benefit = 1000 in 1
	* S2: boy of 10, 300 a month to the end age 16: 6 years
	replace gender = 1 in 2
	replace age = 10 in 2
	replace pension_benefit = 300 in 2
	replace surv_end_age = 16 in 2
	* S3: widow of 30 with a temporary pension to 2030: 5 years
	replace gender = 2 in 3
	replace age = 30 in 3
	replace pension_benefit = 500 in 3
	replace surv_end_year = 2030 in 3
	prost_dc_capital
	ut_check "S1 life pension: 12,000 x a(40 years)"     dc_capital[1] 1000*12*(1-(1.02/1.05)^40)/0.03
	ut_check "S2 child to 16: 3,600 x a(6 years)"         dc_capital[2] 300*12*(1-(1.02/1.05)^6)/0.03
	ut_check "S3 temporary spouse: 6,000 x a(5 years)"    dc_capital[3] 500*12*(1-(1.02/1.05)^5)/0.03

* ---- Stage 3: survivor cover bought with the annuity (prost_dc_annuity_cover)
*   load = claim rate at a pensioner's death (0.43) x spouse share (0.9) x (a(LE spouse) - a(min(LE pensioner, LE spouse)))
*   C1: man of 65 (LE 18), wife 5 years younger, 60 (LE 26): load = 0.43 x 0.9 x (a(26) - a(18))
*   C2: woman of 65 (LE 22), husband 70 (LE 14): the spouse is expected to die first, a(14) - a(14) = 0 -> no load
	global dc_surv_pen_cover 1
	global db_surv_spouse_gap 5
	global db_survp_claim_rate 0.43
	global db_surv_claim_rate 0.67
	global surv_sheet_vars "surv_pct_single"
	global dcs_min_year 2025
	global dcs_max_year 2025
	global dcs_surv_pct_single_2025 0.9
	preserve
		clear
		input int year_merge int _sp_age byte _sp_gender double _sp_le
		2025 60 2 26
		2025 70 1 14
		end
		prost_tempfile life_expect_spouse_db
		save ${life_expect_spouse_db}, replace
	restore
	ut_people 2 gender age year pension_class life_expectancy dc_annuity_factor dc_annuity_factor_next
	replace year = 2025
	replace pension_class = 2
	replace gender = 1 in 1
	replace age = 65 in 1
	replace life_expectancy = 18 in 1
	replace gender = 2 in 2
	replace age = 65 in 2
	replace life_expectancy = 22 in 2
	replace dc_annuity_factor = 10
	replace dc_annuity_factor_next = 9.5
	prost_dc_annuity_cover 2025
	ut_check "C1 load 0.43 x 0.9 x (a(26) - a(18))"   dc_surv_load[1] 0.43*0.9*((1-(1.02/1.05)^26)-(1-(1.02/1.05)^18))/0.03
	ut_check "C1 annuity factor raised by the load"   dc_annuity_factor[1] 10+0.43*0.9*((1-(1.02/1.05)^26)-(1-(1.02/1.05)^18))/0.03
	ut_check "C2 spouse expected to die first: 0"     dc_surv_load[2] 0
	* A second year: the program runs again on the same data (dc_surv_load exists already); same load
	replace dc_annuity_factor = 10
	prost_dc_annuity_cover 2025
	ut_check "C1 second call: same load"               dc_surv_load[1] 0.43*0.9*((1-(1.02/1.05)^26)-(1-(1.02/1.05)^18))/0.03
	global dc_surv_pen_cover 0
	macro drop surv_sheet_vars
