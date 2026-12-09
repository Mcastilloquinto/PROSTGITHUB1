*===================================================================================================
* PROSTv2 engine module: blocks/minimum_pension_db.do
* Purpose : Block minimum_pension (DB): base amount and supplements by age, service, wage.
* Inputs  : db_minpen_*
* Outputs : db_pension_minpen
* Origin  : legacy engine lines 3582-3624, copied verbatim on 16 Nov 2026.
* Program : prost_minimum_pension_db. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_minimum_pension_db
program define prost_minimum_pension_db
		**********
		//	Compute the minimum guarenteed pensions (minimum monthly amounts):
		//	Note: Minimum pension can differ by age, wage, and years of service (or the can be flat)
		//	Note: Some of the values are indexed earlier in the code
		//	A supplement applies only when its number of steps is positive and not missing (same test as the DC scheme)
		replace db_pension_minpen = ${db_minpen_base}

		// Debugging
		di "step_age=${db_minpen_age_step}  pct_age=${db_minpen_age_pct}  lvl_age=${db_minpen_age_lvl}"
		di "step_yos=${db_minpen_yos_step}  pct_yos=${db_minpen_yos_pct}  lvl_yos=${db_minpen_yos_lvl}"
		di "step_wg=${db_minpen_wage_step}  pct_wg=${db_minpen_wage_pct}  lvl_wg=${db_minpen_wage_lvl}"
		di "base=${db_minpen_base}  wage_thresh=${db_minpen_wage}"


		// Variation by age
		tempvar minpen_age_db
		generate `minpen_age_db' = 0
		if ${db_minpen_age_step} > 0 & ${db_minpen_age_step} < . {
			replace `minpen_age_db' = min(max(age - ${db_minpen_age}, 0), ${db_minpen_age_max} - ${db_minpen_age})
			replace `minpen_age_db' = floor(`minpen_age_db' * ${db_minpen_age_step}) 
		}
		replace db_pension_minpen = db_pension_minpen * (1 + (${db_minpen_age_pct} * `minpen_age_db')) + (`minpen_age_db' * ${db_minpen_age_lvl})

		// Variation by service time
		tempvar minpen_yos_db
		generate `minpen_yos_db' = 0
		if ${db_minpen_yos_step} > 0 & ${db_minpen_yos_step} < . {
			replace `minpen_yos_db' = min(max(yos - ${db_minpen_yos}, 0), ${db_minpen_yos_max} - ${db_minpen_yos})
			replace `minpen_yos_db' = floor(`minpen_yos_db' * ${db_minpen_yos_step}) 
		}
		replace db_pension_minpen = db_pension_minpen * (1 + (${db_minpen_yos_pct} * `minpen_yos_db')) + (`minpen_yos_db' * ${db_minpen_yos_lvl})

		// Variation by wage
		tempvar minpen_wage_db
		generate `minpen_wage_db' = 0
		if ${db_minpen_wage_step} > 0 & ${db_minpen_wage_step} < . & ${db_minpen_wage} > 0 & ${db_minpen_wage} < . {
			replace `minpen_wage_db' = min(max((reference_wage - ${db_minpen_wage}) / ${db_minpen_wage}, 0), (${db_minpen_wage_max} - ${db_minpen_wage}) / ${db_minpen_wage})
			replace `minpen_wage_db' = floor(`minpen_wage_db' * ${db_minpen_wage_step})
		}
		replace db_pension_minpen = db_pension_minpen * (1 + (${db_minpen_wage_pct} * `minpen_wage_db')) + (`minpen_wage_db' * ${db_minpen_wage_lvl})
end
