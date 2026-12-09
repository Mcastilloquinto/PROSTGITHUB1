* Wage growth by lifetime decile within sex and age (blocks/wage_steps.do; docs/wage_decile_plan.md, 19 Nov 2026).
*   wage(t) = wage(t-1) x (1 + economy-wide wage growth) x step(sex, age - 1, lifetime decile); step 1 outside the table
*   lifetime decile in the base year: wage (contributors) or reference wage (non-contributors, at the age they
*   last worked) ranked on the cut points of the contributors of the same sex aged a-2 .. a+2
	global wage_growth_method 2
	capture prost_tempfile_start

	* ---- Steps. Table: men, age 30 -> 31: decile 5 step 1.02, decile 1 step 1.00
	preserve
		clear
		input byte gender int age_step byte wage_decile_life double wage_step
		1 30 5 1.02
		1 30 1 1.00
		end
		prost_tempfile wage_steps_db
		save ${wage_steps_db}, replace
	restore
	ut_people 4 gender age wage dens wage_decile_life wage_growth sim_wage_growth
	replace gender = 1
	replace wage = 10000
	replace dens = 12
	replace wage_growth = 3
	* S1: 31, decile 5: 10,000 x 1.03 x 1.02 = 10,506
	replace age = 31 in 1
	replace wage_decile_life = 5 in 1
	* S2: 31, decile 1: 10,000 x 1.03 x 1.00 = 10,300
	replace age = 31 in 2
	replace wage_decile_life = 1 in 2
	* S3: 70, not in the table: step 1 -> 10,300
	replace age = 70 in 3
	replace wage_decile_life = 5 in 3
	* S4: not working: unchanged
	replace age = 31 in 4
	replace wage_decile_life = 5 in 4
	replace dens = 0 in 4
	prost_wage_steps
	ut_check "S1 decile 5 at 31: 10506"            wage[1] 10506
	ut_check "S2 decile 1 at 31: 10300"            wage[2] 10300
	ut_check "S3 no step at 70: 10300"             wage[3] 10300
	ut_check "S4 not working: unchanged"           wage[4] 10000

	* ---- Lifetime decile. 20 men of 30 contributing, wages 1..20 (cut points 2.5, 4.5 ... 18.5);
	*      one man of 35 not contributing for 60 months (ranked at 30) with a reference wage of 10.5
	ut_people 21 gender age dens wage reference_wage weight spell_length wage_decile_ref
	replace gender = 1
	replace weight = 1
	replace age = 30
	replace dens = 12
	replace wage = _n
	replace reference_wage = _n
	replace spell_length = 0
	replace wage_decile_ref = 9
	replace age = 35 in 21
	replace dens = 0 in 21
	replace wage = . in 21
	replace reference_wage = 10.5 in 21
	replace spell_length = 60 in 21
	quietly prost_lifetime_decile
	ut_check "L1 lowest wage: decile 1"            wage_decile_life[1] 1
	ut_check "L2 wage 10: decile 5"                wage_decile_life[10] 5
	ut_check "L3 wage 11: decile 6"                wage_decile_life[11] 6
	ut_check "L4 highest wage: decile 10"          wage_decile_life[20] 10
	ut_check "L5 non-contributor, 10.5 at 30: 6"   wage_decile_life[21] 6

	* ---- Report decile: system-wide deciles of this year's wages, 0 when not working
	generate double wage_decile = .
	replace dens = 12 in 21
	replace wage = 21 in 21
	prost_report_decile
	ut_check "R1 lowest of 21 wages: decile 1"     wage_decile[1] 1
	ut_check "R2 highest: decile 10"               wage_decile[21] 10
	replace dens = 0 in 5
	prost_report_decile
	ut_check "R3 not working: 0"                   wage_decile[5] 0
	global wage_growth_method 1
