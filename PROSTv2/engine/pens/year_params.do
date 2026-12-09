*===================================================================================================
* PROSTv2 engine module: pens/year_params.do
* Purpose : Indexation coefficients, payments a year and survivor rules in force this year.
* Inputs  : db_*_<year>
* Outputs : db_alpha*, db_pay_periods, db_surv_*
* Origin  : legacy engine lines 4611-4628, copied verbatim on 16 Nov 2026.
* Program : prost_year_params <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_year_params
program define prost_year_params
	args yr

		//	Resolve indexation coefficients for this year (carry-forward)
		local yr_db_index = min(`yr', ${db_index_max_year})
		global db_alpha1 = ${db_alpha1_`yr_db_index'}
		global db_alpha2 = ${db_alpha2_`yr_db_index'}
		global db_alpha3 = ${db_alpha3_`yr_db_index'}
		//	MOZ: payments a year and survivor parameters for this year
		local yr_pp = min(`yr', ${db_policy_max_year})
		global db_pay_periods = ${db_pay_periods_`yr_pp'}
		if ${db_survivor_mode} == 2 {
			local ys = min(`yr', ${db_surv_max_year})
			foreach v of global surv_sheet_vars {
				global db_`v' = ${db_`v'_`ys'}
			}
		}
end
