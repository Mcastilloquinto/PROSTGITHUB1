*===================================================================================================
* PROSTv2 engine module: blocks/eligibility_db.do
* Purpose : Block eligibility (DB): service, normal age, early-retirement routes.
* Inputs  : db_retage_*, db_min_service_req, routes of the year (blocks/early_routes.do)
* Outputs : db_pension_elig*, db_early_penalty of members who meet a route
* Origin  : legacy engine lines 3532-3554, copied verbatim on 16 Nov 2026.
* Program : prost_eligibility_db. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_eligibility_db
program define prost_eligibility_db
		**********
		// Determine DB pension eligibility [current year]:
		// Eligible for pension based on length of service
		replace db_pension_elig_mincont = ((los / 12) >= db_min_service_req)

		// Age compared with the retirement ages: age, or age + date of birth within the year when an age is not a whole number
		local agex "age"
		if "${db_fractional_ages}" == "1" local agex "(age + age_frac)"

		// Eligible for pension based on retirement age [current year]
		replace db_pension_elig_age = (`agex' >= ${db_retage_male})  if gender == 1
		replace db_pension_elig_age = (`agex' >= ${db_retage_female}) if gender == 2
		
		// Early retirement routes [current year] (blocks/early_routes.do): a route is met with its age, the
		// minimum service, and its own service if it asks for more
		tempvar rt_met rt_agemet rt_open rt_pen
		prost_early_routes "`agex'" "(los / 12)" `rt_met' `rt_agemet' `rt_open' `rt_pen'
		replace db_pension_elig_early = `rt_agemet' if inlist(gender, 1, 2)
		
		// Eligible for a pension: minimum service and the normal age, or an early route [current year]
		replace db_pension_elig = ((db_pension_elig_mincont & db_pension_elig_age) | `rt_met') if pension_class == 1
		// Reduction per year before the normal age: the lowest among the routes met
		replace db_early_penalty = `rt_pen' if !missing(`rt_pen')
end
