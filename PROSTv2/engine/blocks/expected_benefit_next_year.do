*===================================================================================================
* PROSTv2 engine module: blocks/expected_benefit_next_year.do
* Purpose : DB pension expected if the member works one more year (used by the retirement decision).
* Inputs  : same as the DB blocks
* Outputs : *_next variables
* Origin  : legacy engine lines 3644-3705, copied verbatim on 16 Nov 2026.
* Program : prost_expected_benefit_next_year. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_expected_benefit_next_year
program define prost_expected_benefit_next_year
		************************************************************************
		// Expected pension value next year
		
		********** 
		// Years of service [expected, next year]
		replace yos_next = yos + 1

		
		**********
		// Determine DB pension eligibility [expected, next year]:
		
		// Eligible for pension based on length of service [expected, next year]
		replace db_pension_elig_mincont_next = (yos_next >= db_min_service_req)

		// Age compared with the retirement ages: age, or age + date of birth within the year when an age is not a whole number
		local agex "age"
		if "${db_fractional_ages}" == "1" local agex "(age + age_frac)"

		// Eligible for pension based on retirement age [expected, next year]
		replace db_pension_elig_age_next = ((`agex' + 1) >= ${db_retage_male})  if gender == 1
		replace db_pension_elig_age_next = ((`agex' + 1) >= ${db_retage_female}) if gender == 2
		
		// Early retirement routes [expected, next year]
		tempvar rt_met rt_agemet rt_open rt_pen
		prost_early_routes "(`agex' + 1)" "yos_next" `rt_met' `rt_agemet' `rt_open' `rt_pen'
		replace db_pension_elig_early_next = `rt_agemet' if inlist(gender, 1, 2)
		
		// Eligible for a pension: minimum service and the normal age, or an early route [expected, next year]
		replace db_pension_elig_next = ((db_pension_elig_mincont_next & db_pension_elig_age_next) | `rt_met')
		// Reduction per year before the normal age next year: that of the routes met next year, else this year's
		replace `rt_pen' = db_early_penalty if missing(`rt_pen')
		
		
		**********
		// Determine pension benefit [expected, next year]:

		// Years early (prior to retirement) [expected, next year]
		replace db_years_early_next = max(${db_retage_male}   - (`agex' + 1), 0) if gender == 1
		replace db_years_early_next = max(${db_retage_female} - (`agex' + 1), 0) if gender == 2
		
		// Years late (after to retirement) [expected, next year]
		replace db_years_late_next = max((`agex' + 1) - ${db_retage_male}  , 0) if gender == 1
		replace db_years_late_next = max((`agex' + 1) - ${db_retage_female}, 0) if gender == 2
		if "${db_fractional_ages}" == "1" replace db_years_late_next = floor(db_years_late_next)
		
		
		// Pension replacement rate [current year]
		replace db_replacement_rate_next = db_standard_rate + db_late_bonus * max(yos_next - db_min_service_req, 0)
		if !missing(${db_accrual_reform_year}) & !missing(${db_accrual_rate_post}) {
			replace db_replacement_rate_next = db_late_bonus * (yos - los_post / 12) + ${db_accrual_rate_post} * (los_post / 12 + 1) if yos_next >= db_min_service_req
		}
		replace db_replacement_rate_next = min(db_replacement_rate_next, db_accrual_max)
		replace db_replacement_rate_next = db_replacement_rate_next * max(1 - db_years_early_next * `rt_pen', 0)
		replace db_replacement_rate_next = max(db_replacement_rate_next, 0)
		if ${db_late_method} == 1 replace db_replacement_rate_next = db_replacement_rate_next * (1 + ${db_late_increment} * min(db_years_late_next, ${db_late_max_years}))
		
		
		**********
		// Compute the pension benefit [expected, next year]:
		// Pension_(base,i) = ReferenceWage_i ∑_(t=1)^(YearsofService(r))▒〖AccrualRate〗_i (t)
		replace db_pension_benefit_base_next = reference_wage * db_replacement_rate_next * db_pension_elig_next if pension_class == 1
		// Two-part pension: plus the flat component next year
		if "${db_flat_on}" == "1" {
			tempvar flat_next
			prost_flat_part `flat_next' "yos_next" "db_years_early_next" "`rt_pen'" "db_years_late_next"
			replace db_pension_benefit_base_next = db_pension_benefit_base_next + `flat_next' * db_pension_elig_next if pension_class == 1
		}
		
		//	Apply pension minimums and maximums
		// (minimum_pension.applied = before_early_reduction: see blocks/benefit_db.do)
		local minpen "db_pension_minpen"
		if "${db_minpen_before_early}" == "1" local minpen "(db_pension_minpen * max(1 - db_years_early_next * `rt_pen', 0))"
		replace db_pension_benefit_next = max(min(db_pension_benefit_base_next, db_pension_maxpen), `minpen') * db_pension_elig_next
		replace db_pension_benefit_next = 0 if pension_class != 1 								// No DB pension if not assigned to pension_class = 1 (DB pension type)
		replace db_pension_benefit_next = 0 if pension_class == 1 & db_pension_elig_next != 1 	// No DB pension not eligible
end
