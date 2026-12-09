*===================================================================================================
* PROSTv2 engine module: blocks/maximum_pension_db.do
* Purpose : Block maximum_pension (DB).
* Inputs  : db_pension_max, db_maxpen_*
* Outputs : db_pension_maxpen
* Origin  : legacy engine lines 3625-3632, copied verbatim on 16 Nov 2026.
* Program : prost_maximum_pension_db. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_maximum_pension_db
program define prost_maximum_pension_db
		**********
		// Maximum pension amount
		// Note: This allows for maximum pension amounts to scale with age and years of contributions
		replace db_pension_maxpen = ${db_pension_max}
		replace db_pension_maxpen = db_pension_maxpen * (1 + (${db_maxpen_age_scale} * max(age - ${db_maxpen_age_threshold}, 0)))
		replace db_pension_maxpen = db_pension_maxpen * (1 + (${db_maxpen_yos_scale} * max(yos - ${db_maxpen_yos_threshold}, 0))) 
end
