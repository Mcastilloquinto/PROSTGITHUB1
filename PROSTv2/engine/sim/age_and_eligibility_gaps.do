*===================================================================================================
* PROSTv2 engine module: sim/age_and_eligibility_gaps.do
* Purpose : Age + 1; distance to retirement age and to minimum service; life expectancy.
* Inputs  : retirement ages, min service, early-retirement routes
* Outputs : age_gap los_gap pension_gap retirement_age group life_expectancy
* Origin  : legacy engine lines 2440-2558, copied verbatim on 16 Nov 2026.
* Program : prost_age_and_eligibility_gaps <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_age_and_eligibility_gaps
program define prost_age_and_eligibility_gaps
	args yr
		************************************************************************
		************************************************************************
		timer off 7
		timer on 8
		//	Stage 3 - Compute the variables that we need and then drop the previous year
		//	Note: We do this for computational reasons (otherwise this takes way too long to run)

		// Note: the previous year's average wage (start year only, `old_wage') is taken in Stage 2, and only the current year's
		// rows are left in memory (Stage 2 moves the rows to `yr' in place)

		
		// Update person's age
		// Note: everyone ages by one year at the start of the year, since there is
		// no monthly resolution any more. This must happen before age_gap/retirement_age/no_hope
		// below, since those (and the annual transition models in Stage 5) are covariates defined
		// on this year's age, matching how age is defined in the estimation data.
		replace age = age + 1 if status != 99 & new_affiliate_flag != `yr'	// Update age if person is not dead (new affiliates enter at their entry age)
		replace age_grp = floor(age / ${age_group_width}) * ${age_group_width}	// Age grouping


		************************************************************************
		************************************************************************
		// Compute some pension-rule-specific indicators (for determining which transition matrix to use)	
		// Months until reaching eligible retirement age
		prost_age_frac		// date of birth within the year (only when a retirement age is not a whole number)
		// Age compared with the retirement ages: age, or age + date of birth within the year when an age is not a whole number
		local agex "age"
		if "${db_fractional_ages}" == "1" local agex "(age + age_frac)"
		replace  age_gap = max(${db_retage_male}   - `agex', 0) * 12 if gender == 1 & pension_class == 1 // Male - DB pension
		replace  age_gap = max(${db_retage_female} - `agex', 0) * 12 if gender == 2 & pension_class == 1 // Female - DB pension
		replace  age_gap = max(${dc_retage_male}   - age, 0) * 12 if gender == 1 & pension_class == 2 // Male - DC pension
		replace  age_gap = max(${dc_retage_female} - age, 0) * 12 if gender == 2 & pension_class == 2 // Female - DC pension
		
		// Months of contributions requred to be eligible for an old-age pension
		replace los_gap = max(12 * db_min_service_req - los, 0) if pension_class == 1 // Defined-benefit pension
		replace los_gap = max(12 * ${dc_min_service_req} - los, 0) if pension_class == 2	// Define-contribution pension

		replace pension_gap = max(age_gap, los_gap)
		
		// Indicator: person has no hope of being eligible for a pension
		replace no_hope = (los_gap  >= age_gap)
		
		// Determine the earliest age at which people can take retirement
		// Note: This is using DB policy parameters, edit so that we use DC parameters for
		// DB: the normal age, or an early route whose age (and own service condition, if any) is reached
		tempvar rt_met rt_agemet rt_open rt_pen
		prost_early_routes "`agex'" "(los / 12)" `rt_met' `rt_agemet' `rt_open' `rt_pen'
		replace retirement_age = ((`agex' >= ${db_retage_male})   | `rt_open') if gender == 1 & pension_class == 1 // Male - DB pension
		replace retirement_age = ((`agex' >= ${db_retage_female}) | `rt_open') if gender == 2 & pension_class == 1 // Female - DB pension
		replace retirement_age = (age >= ${dc_retage_early_male})   if gender == 1 & pension_class == 2 // Male - DC pension
		replace retirement_age = (age >= ${dc_retage_early_female}) if gender == 2 & pension_class == 2 // Female - DC pension

		// Pension pull: years until the person can retire = months until BOTH the earliest retirement age
		// and the minimum service are reached (los_gap is based on start-of-year service here)
		if ${pension_pull} == 1 {
			prost_route_years_to_elig years_to_elig		// DB: the earliest of the normal age and the early routes with an age
			replace years_to_elig = max(max(${dc_retage_early_male}   - age, 0) * 12, los_gap) / 12 if gender == 1 & pension_class == 2
			replace years_to_elig = max(max(${dc_retage_early_female} - age, 0) * 12, los_gap) / 12 if gender == 2 & pension_class == 2

			// Bands (the models were estimated on people who cannot yet retire: eligible people take the nearest band, "up to 1 year")
			replace yte_band = 6
			replace yte_band = 5 if years_to_elig <= 10
			replace yte_band = 4 if years_to_elig <= 5
			replace yte_band = 3 if years_to_elig <= 3
			replace yte_band = 2 if years_to_elig <= 2
			replace yte_band = 1 if years_to_elig <= 1
			replace yte_band = 6 if missing(years_to_elig)

			// Bands of the service still needed (los_gap is in months)
			replace sg_band = 0
			replace sg_band = 1 if los_gap >   0 & los_gap <= 12
			replace sg_band = 2 if los_gap >  12 & los_gap <= 24
			replace sg_band = 3 if los_gap >  24 & los_gap <= 36
			replace sg_band = 4 if los_gap >  36 & los_gap <= 60
			replace sg_band = 5 if los_gap >  60 & !missing(los_gap)

			// Smooth (piecewise-linear) terms - the same definitions as in the estimation
			// ("04 - Pre-processing - Estimate transition rates - PULL.do")
			// People who can already retire have years_to_elig = 0, the nearest value with data
			replace yte_p1 = min(min(years_to_elig, 15), 1)
			replace yte_p2 = min(max(min(years_to_elig, 15) - 1, 0), 2)
			replace yte_p3 = min(max(min(years_to_elig, 15) - 3, 0), 2)
			replace yte_p4 = min(max(min(years_to_elig, 15) - 5, 0), 5)
			replace yte_p5 = max(min(years_to_elig, 15) - 10, 0)
			replace sg_years = min(los_gap / 12, 5)
			// Missing distance (should not happen): treat as far from eligibility
			replace yte_p1 = 1 if missing(years_to_elig)
			replace yte_p2 = 2 if missing(years_to_elig)
			replace yte_p3 = 2 if missing(years_to_elig)
			replace yte_p4 = 5 if missing(years_to_elig)
			replace yte_p5 = 5 if missing(years_to_elig)
			replace sg_years = 5 if missing(sg_years)
		}

		
		// Implied age that person would be eligible for retirement
		replace implied_retage = age + (los_gap / 12)
		
		// Update the merging group
		// Group 1 : Worker will accumulate enough service time before retirement
		// Group 2 : Worker will not accumulate enough service time before normal retirement, but can work longer and be eligible
		// Group 3 : Worker will not accumulate enough service time before normal retirement, and cannot reasonably work longer and be eligible
		replace group = 1 if age_gap >= los_gap												
		replace group = 2 if age_gap <  los_gap & implied_retage <= ${max_eligibility_age}	
		replace group = 3 if age_gap <  los_gap & implied_retage >  ${max_eligibility_age}	
		
		// Update the merge in variables (depending on which group a person is in)
		replace age_merge = .
		replace age_merge = age   if group == 1
		replace service_gap = .
		replace service_gap = ceil(los_gap / 12) if group == 2
		
		
		**********
		// Update in life expectancy data
		capture drop life_expectancy
		// Cap merge year so projection years beyond data use the last available life expectancy
		capture drop year_merge
		generate year_merge = min(year, ${lifeexpect_max_year})
		join life_expectancy, from(${life_expect_database}) by(year_merge age gender) keep(1 3) nogenerate	// ftools version of merge [faster]
		drop year_merge
end
