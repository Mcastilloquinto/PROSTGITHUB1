/*==============================================================================
	00013 - MEX - Cap on the eligible 1973-law members from the award table
	Marola, 8 Dec 2026

	PURPOSE
	Writes the file of the key data.pensioners_in_affiliate_file.max_eligible_file of the projection engine: the
	largest number of 1973-law members, by base-year age and sex, who can meet the old-age conditions without having
	claimed yet at the start of the first projection year.

	WHY
	With the v3 base-year file (00009-00011, contributors counted in December) the model gives 20% more new 1973-law
	pensions in 2025 than the IMSS. The retirement rates of table B' (00012) are awards / members at risk, where the
	members at risk at age a are the people of the award file who start their pension at age a or later. The engine
	applies those rates to every eligible member, and the base-year file has about 1.5 times more eligible members at
	61-74 than the awards imply. In a steady state, the eligible members of an age who have not claimed yet are the
	members of one cohort who will claim at that age or later:
		max_eligible(age in the first projection year a, sex) = at_risk(a, sex) x awards of the base year / awards of
		the table at 60 or later
	The engine compares it with the eligible members of the cell, base-year age = a - 1, and removes the excess
	among the non-contributors who could already have claimed (engine/setup/pensioners_in_affiliates.do).

	SOURCES
	- Table B': Mexico/Inputs/Defaults/retirement/retirement_rates_MEX_pension_start_dates.csv (00012): retirees and
	  at_risk by sex and years from the normal age (65), from the start dates of the 1973-law pensions of 2015-2019.
	  at_risk at -5 (age 60) is the total of the awards at 60 or later: 642,888 men and 251,981 women (894,869).
	- Awards of 2024: IMSS, Memoria Estadistica 2024, table X.22: 248,086 cesantia en edad avanzada and 57,539 vejez,
	  305,625 in all.

	AGES
	Years from the normal age -4 to 10 (ages 61-75 in 2025, base-year ages 60-74). Age 60 in 2025 (-5) is left out:
	the members who reach the age that year are not a stock that waited. After 75 the engine retires everyone left.

	OUTPUT
	Mexico/Inputs/Defaults/retirement/max_eligible_MEX_base_age.csv: age (base-year age), gender (1 men, 2 women),
	max_eligible (people), years_from_retage, at_risk, scale.
==============================================================================*/

	clear all
	set more off

	local rootdir "C:/Users/WB542352/PROST2_Project-main"
	local retdir  "`rootdir'/Mexico/Inputs/Defaults/retirement"

	local awards_base  = 248086 + 57539		// IMSS awards of 2024, table X.22 (cesantia + vejez)
	local retage       = 65					// normal age of the table
	local k_min        = -4
	local k_max        = 10

	import delimited "`retdir'/retirement_rates_MEX_pension_start_dates.csv", clear asdouble
	keep if year == 2025

	// Awards of the table at 60 or later (at_risk at -5, both sexes)
	quietly summarize at_risk if years_from_retage == -5, meanonly
	local awards_table = r(sum)
	display as result "Awards of the table at 60 or later: " %12.0fc `awards_table' " | awards of 2024: " %12.0fc `awards_base'
	local scale = `awards_base' / `awards_table'

	keep if inrange(years_from_retage, `k_min', `k_max')
	generate double scale        = `scale'
	generate double max_eligible = at_risk * scale
	generate int    age          = `retage' + years_from_retage - 1	// base-year age
	keep  age gender max_eligible years_from_retage at_risk scale
	order age gender max_eligible years_from_retage at_risk scale
	sort  gender age

	// Totals by age group of the first projection year (base-year age + 1)
	generate int _age_next = age + 1
	generate str5 _grp = cond(_age_next <= 64, "61-64", cond(_age_next == 65, "65", cond(_age_next <= 69, "66-69", "70-75")))
	tabstat max_eligible if gender == 1, by(_grp) statistics(sum) format(%12.0fc)		// men
	tabstat max_eligible if gender == 2, by(_grp) statistics(sum) format(%12.0fc)		// women
	drop _age_next _grp

	export delimited using "`retdir'/max_eligible_MEX_base_age.csv", replace
	display as result "Written: `retdir'/max_eligible_MEX_base_age.csv"
