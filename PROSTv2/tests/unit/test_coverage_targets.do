* Block: employment target as contributors over the population   programs: prost_coverage_groups,
*        prost_coverage_population, prost_coverage_measure, prost_coverage_targets (blocks/coverage_targets.do)
* [Marola, 8 Dec 2026] labour_market.contributors_over_population
* Six affiliates, weight 100: men aged 25 (12 months), 50 (6 months) and 70 (12 months); women aged 30 (12 months),
* 40 (0) and 62 (0). Population aged 15-64: men 1,000 in 2025 and 1,200 in 2026; women 2,000 in both years.
* By sex:   men 250 contributors / 1,000 = 0.25; women 100 / 2,000 = 0.05 (measured in 2025, held after)
*           2026: men 0.25 x 1,200 / 300 affiliates = 1; women 0.05 x 2,000 / 300 = 1/3
* The anchor itself (prost_anchor_coverage) needs the hazards of a run and is not tested here.
	global lm_cov_by_sex       1
	global lm_cov_ages         ""
	global lm_cov_growth_1     0
	global lm_cov_growth_2     0
	global lm_cov_growth_until .
	global working_age_min     15
	global working_age_max     64
	global lm_cov_ready        0

	// Population by year, sex and age (the engine reads it from the population file)
	capture frame drop _lmcov_pop
	frame create _lmcov_pop
	frame _lmcov_pop {
		quietly set obs 9
		generate int year = 2025
		generate byte gender = 1
		generate int age = 30
		generate double pop = 0
		quietly {
			replace pop = 600  in 1
			replace age = 50   in 2
			replace pop = 400  in 2
			replace age = 70   in 3
			replace pop = 999  in 3
			replace gender = 2 in 4/5
			replace pop = 1500 in 4
			replace age = 62   in 5
			replace pop = 500  in 5
			replace year = 2026 in 6/9
			replace pop = 700  in 6
			replace age = 50   in 7
			replace pop = 500  in 7
			replace gender = 2 in 8/9
			replace pop = 1500 in 8
			replace age = 62   in 9
			replace pop = 500  in 9
		}
	}
	global lm_cov_pop_loaded  1
	global lm_cov_pop_maxyear 2026

	capture program drop ut_coverage_people
	program define ut_coverage_people
		ut_people 6 id gender age weight dens p_start
		quietly {
			replace id = _n
			replace weight = 100
			replace p_start = 0.5
			replace gender = 1 in 1/2
			replace gender = 2 in 3/5
			replace gender = 1 in 6
			replace age = 25 in 1
			replace age = 50 in 2
			replace age = 30 in 3
			replace age = 40 in 4
			replace age = 62 in 5
			replace age = 70 in 6
			replace dens = 0
			replace dens = 12 in 1
			replace dens = 6  in 2
			replace dens = 12 in 3
			replace dens = 12 in 6
		}
	end

	// By sex: the shares of the first year
	ut_coverage_people
	prost_coverage_measure 2025
	ut_check "C1 men: 250 contributors over 1,000"                 ${lm_cov_rate_1} 0.25
	ut_check "C2 women: 100 contributors over 2,000"               ${lm_cov_rate_2} 0.05
	ut_check "C3 the shares are held from the next year"           ${lm_cov_ready}+${lm_cov_year0} 2026

	// By sex: the targets of the next year
	prost_coverage_targets 2026
	ut_check "C4 men 2026: 0.25 x 1,200 / 300 affiliates"          lmcov_t[1] 1
	ut_check "C5 women 2026: 0.05 x 2,000 / 300 affiliates"        lmcov_t[3] 1/3
	ut_check "C6 overall target of the year"                       ${lm_cov_target_all} 2/3
	drop lmcov_g lmcov_t

	// A member left out of the labour market is not an affiliate of the group
	quietly generate byte lm_out = (_n == 5)
	prost_coverage_targets 2026
	ut_check "C7 women without the member left out: 100 / 200"     lmcov_t[3] 0.5
	ut_check "C8 the member left out has no target"                lmcov_t[5] .
	drop lmcov_g lmcov_t lm_out

	// Assumed change of the share: women 10% a year until 2027; population after its last year = last year
	global lm_cov_growth_2     0.10
	global lm_cov_growth_until 2027
	prost_coverage_targets 2028
	ut_check "C9 women 2028: 0.05 x 1.1^2 x 2,000 / 300"           lmcov_t[3] 0.05*1.21*2000/300
	ut_check "C10 men 2028: no change assumed"                     lmcov_t[1] 1
	drop lmcov_g lmcov_t
	global lm_cov_growth_2     0
	global lm_cov_growth_until .

	// By sex and age group (15-44, 45-64)
	global lm_cov_ages  "15 45"
	global lm_cov_ready 0
	ut_coverage_people
	prost_coverage_measure 2025
	ut_check "C11 men 45 and over: 150 contributors over 400"      ${lm_cov_rate_2} 0.375
	ut_check "C12 women under 45: 100 contributors over 1,500"     ${lm_cov_rate_3} 1/15
	ut_check "C13 women 45 and over: none over 500"                ${lm_cov_rate_4} 0
	prost_coverage_targets 2026
	ut_check "C14 men 45 and over 2026: 0.375 x 500 / 200"         lmcov_t[2] 0.9375
	ut_check "C15 women 45 and over 2026: target 0"                lmcov_t[5] 0
	drop lmcov_g lmcov_t

	// Not by sex: one share for everybody
	global lm_cov_by_sex 0
	global lm_cov_ages   ""
	global lm_cov_ready  0
	ut_coverage_people
	prost_coverage_measure 2025
	ut_check "C16 everybody: 350 contributors over 3,000"          ${lm_cov_rate_1} 350/3000

	capture frame drop _lmcov_pop
	global lm_cov_pop_loaded 0
	global lm_cov_ready      0
	global lm_cov_by_sex     1
