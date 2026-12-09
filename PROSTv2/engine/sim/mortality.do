*===================================================================================================
* PROSTv2 engine module: sim/mortality.do
* Purpose : Deaths of affiliates (random).
* Inputs  : mortality_database
* Outputs : status = 99
* Origin  : legacy engine lines 2559-2585, copied verbatim on 16 Nov 2026.
* Program : prost_mortality. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
*---------------------------------------------------------------------------------------------------
* prost_join_mortality: the death probability of each row for this year (variable mortality), for affiliates and
* pensioners. Years beyond the table use its last year.
* Option L (Marola, 12 Nov 2026; folded in 23 Nov 2026; scenario run.mortality_at_start_of_year): the age the person
* had at the start of the year and the table of the year before - the meaning of q in a life table (a person aged x
* dies before reaching x + 1) and what PROST 15 does. Default: the age reached in the year and the table of the year.
*---------------------------------------------------------------------------------------------------
capture program drop prost_join_mortality
program define prost_join_mortality
	capture drop year_merge
	if "${mortality_timing}" == "1" {
		generate year_merge = min(max(year - 1, ${mortality_min_year}), ${mortality_max_year})
		rename age _age_keep
		generate age = max(_age_keep - 1, 0)
		join mortality, from(${mortality_database}) by(gender age year_merge) keep(1 3) nogenerate
		drop age
		rename _age_keep age
	}
	else {
		generate year_merge = min(year, ${mortality_max_year})
		join mortality, from(${mortality_database}) by(gender age year_merge) keep(1 3) nogenerate	// ftools version of merge [faster]
	}
	drop year_merge
end

capture program drop prost_mortality
program define prost_mortality
		************************************************************************
		************************************************************************
		timer off 8
		timer on 9
		//	Stage 4 - Determine mortality
		
		// 	Merge in mortality data
		noisily display " "
		noisily display "Merging in mortality rates..."
		capture drop mortality
		// Cap merge year so projection years beyond data use the last available rates
		prost_join_mortality

		// Dead people don't have a mortality rate
		replace mortality = . if status == 99

		// Sample probability of dying
		// Note: applied directly as a single annual draw (no deathmonth timing needed,
		// since there is no monthly resolution). Housekeeping (deathyear, wage_at_death, zeroing
		// dens/benefits for the newly dead) is handled just below in Stage 6, unchanged.
		replace status = 99 if mortality > runiform()
end
