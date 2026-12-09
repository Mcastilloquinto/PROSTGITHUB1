* Block: new affiliates within the population   program: prost_entry_within_population (sim/new_affiliates.do)
* [Marola, 8 Dec 2026] labour_market.entry_within_population
* Rule: the new rows of a cell of age x sex are kept up to room = population of the year - affiliates alive at the start
*       of the year who reach that age (rows weigh 100 / samplesize). The number kept is floor(room / weight + u), u
*       uniform: with room a whole number of rows it does not depend on u, so the checks below do not depend on the seed.
*       Rows of the data keep their order; only new rows are dropped.
* Population 2025: men 30 = 1,000; women 30 = 1,000; men 40 = 500; no row for men 50.
* Continuing (year 2024): men 29 alive 5 x 100 (+ 1 dead, not counted); men 39 alive 6 x 100.
* New (year 2025): men 30 8 rows (room 500 -> 5 kept); women 30 4 rows (room 1,000 -> 4); men 40 3 rows
* (room 500 - 600 < 0 -> 0); men 50 2 rows (no population -> 0).
	capture prost_tempfile_start
	set seed 2468
	global samplesize          1
	global lastyear            2024
	global population_max_year 2100
	quietly {
		clear
		set obs 3
		generate int year = 2025
		generate int age = 30
		replace age = 40 in 3
		generate byte gender = 1
		replace gender = 2 in 2
		generate double pop = 1000
		replace pop = 500 in 3
		prost_tempfile ut_ecap_pop
		save ${ut_ecap_pop}, replace
	}
	global population_database "${ut_ecap_pop}"

	ut_people 30 rid year age gender status weight
	quietly {
		replace rid = _n
		replace weight = 100
		replace status = 1
		* rows 1-12: continuing affiliates of 2024
		replace year = 2024 in 1/12
		replace gender = 1 in 1/12
		replace age = 29 in 1/6
		replace status = 99 in 6
		replace age = 39 in 7/12
		* rows 13-30: new affiliates of 2025
		replace year = 2025 in 13/30
		replace gender = 1 in 13/30
		replace age = 30 in 13/20
		replace age = 30 in 21/24
		replace gender = 2 in 21/24
		replace age = 40 in 25/27
		replace age = 50 in 28/29
		* row 30: a second women's cell of the population file is not needed; make it men 30 too (9 rows in all)
		replace age = 30 in 30
	}
	global first_new = 13
	prost_entry_within_population 2025

	quietly count if year == 2025 & gender == 1 & age == 30
	ut_check "E1 men 30: 9 new rows, room 500 -> 5 kept"            r(N) 5
	quietly count if year == 2025 & gender == 2 & age == 30
	ut_check "E2 women 30: 4 new rows, room 1,000 -> all kept"       r(N) 4
	quietly count if year == 2025 & gender == 1 & age == 40
	ut_check "E3 men 40: stock 600 above the population 500 -> 0"   r(N) 0
	quietly count if year == 2025 & gender == 1 & age == 50
	ut_check "E4 men 50: no population row -> 0"                    r(N) 0
	quietly count if year == 2024
	ut_check "E5 continuing rows (the dead one included) kept"      r(N) 12
	local ord = 1
	forvalues i = 2/`=_N' {
		if rid[`i'] <= rid[`i' - 1] local ord = 0
	}
	ut_check "E6 order of the rows kept"                           `ord' 1
	local left = 0
	foreach v in _ecap_row _ecap_u _ecap_lnk ecap_drop {
		capture confirm variable `v'
		if !_rc local left = `left' + 1
	}
	// [Marola, 8 Dec 2026] CORRECTION (unit tests of 8 Dec, 17:16: E7 failed): the check of a frame is -confirm frame-.
	// Original lines: capture frame describe _ecap_new / capture frame describe _ecap_room
	capture confirm frame _ecap_new
	if !_rc local left = `left' + 1
	capture confirm frame _ecap_room
	if !_rc local left = `left' + 1
	ut_check "E7 no variable or frame of the block left"           `left' 0
	macro drop samplesize lastyear population_max_year population_database first_new ut_ecap_pop
