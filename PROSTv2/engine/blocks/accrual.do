*===================================================================================================
* PROSTv2 engine module: blocks/accrual.do
* Purpose : Blocks accrual and adjustments: replacement rate, cap, early-retirement reduction.
* Inputs  : db_standard_rate db_late_bonus db_accrual_max db_early_penalty, reform parameters
* Outputs : db_years_early db_years_late db_replacement_rate; db_flat_part (flat component, if the spec has one)
* Origin  : legacy engine lines 3555-3581, copied verbatim on 16 Nov 2026.
* Program : prost_accrual. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_accrual
program define prost_accrual
		**********
		// Determine pension benefit [current year]:
		
		// Age compared with the retirement ages: age, or age + date of birth within the year when an age is not a whole number
		local agex "age"
		if "${db_fractional_ages}" == "1" local agex "(age + age_frac)"

		// Years early (prior to retirement) [current year]
		replace db_years_early = max(${db_retage_male}   - `agex', 0) if gender == 1
		replace db_years_early = max(${db_retage_female} - `agex', 0) if gender == 2
		
		// Years late (after to retirement) [current year]
		replace db_years_late = max(`agex' - ${db_retage_male}  , 0) if gender == 1
		replace db_years_late = max(`agex' - ${db_retage_female}, 0) if gender == 2
		// Ages in months: whole years late only (a member who retires in the first year the age is reached is not late)
		if "${db_fractional_ages}" == "1" replace db_years_late = floor(db_years_late)
				

		**********
		// Pension replacement rate [current year]
		// Basic rate of the wage group + annual increment (db_late_bonus) x years of service beyond the minimum service requirement
		replace db_replacement_rate = db_standard_rate + db_late_bonus * max(yos - db_min_service_req, 0)
		// MOZ: accrual reform by service period - service before the reform year accrues late_bonus a year, service from it accrual_rate_post
		if !missing(${db_accrual_reform_year}) & !missing(${db_accrual_rate_post}) {
			replace db_replacement_rate = db_late_bonus * (yos - los_post / 12) + ${db_accrual_rate_post} * (los_post / 12) if yos >= db_min_service_req
		}
		replace db_replacement_rate = min(db_replacement_rate, db_accrual_max)						// Apply maximum
		// Retirement before the normal age: the pension is a share of the pension at the normal age (early_penalty = share lost per year)
		replace db_replacement_rate = db_replacement_rate * max(1 - db_years_early * db_early_penalty, 0)
		replace db_replacement_rate = max(db_replacement_rate, 0)
		// Retirement after the normal age (adjustments.late): no credit (0), or a linear increment for each year late (1)
		if ${db_late_method} == 1 replace db_replacement_rate = db_replacement_rate * (1 + ${db_late_increment} * min(db_years_late, ${db_late_max_years}))

		// Flat component of the pension (accrual.flat_component), with the same early and late adjustments
		if "${db_flat_on}" == "1" prost_flat_part db_flat_part "yos" "db_years_early" "db_early_penalty" "db_years_late"
end
