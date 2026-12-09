*===================================================================================================
* PROSTv2 engine module: blocks/threshold_indexation.do
* Purpose : Block indexation: yearly growth of the running minimum pension, maximum pension, ceilings and wage bands.
* Inputs  : mpi coefficients, wage growth, index_thresholds
* Outputs : running db_* and dc_* thresholds for next year
* Origin  : legacy engine lines 3706-3754, copied verbatim on 16 Nov 2026.
* Program : prost_threshold_indexation <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
*---------------------------------------------------------------------------------------------------
* prost_grow <global macro> <rule>: one year of growth of a running threshold, by the rule the spec
* gives for it (after_last_step and similar keys): 0 = fixed, 1 = prices, 2 = wages,
* 3 = minimum-pension index of the DB scheme. Uses this year's rates.
* The DB contribution ceiling has one more rule (contribution_base.ceiling_after_last_step), handled
* below: 4 = the ceiling rises by the amount by which the floor rises.
*---------------------------------------------------------------------------------------------------
* Option A (Marola, folded in 23 Nov 2026): rule "c:<c1>:<c2>:<c3>" = growth (c1 x inflation + c2 x real wage
* growth + c3 x anchor) / 100, the form of the minimum-pension index, with this year's macro assumptions.
capture program drop prost_grow
program define prost_grow
	args name rule
	if substr("`rule'", 1, 2) == "c:" {
		tokenize "`rule'", parse(":")
		global `name' = ${`name'} * (1 + (`3' * ${pindex_inflation} + `5' * ${pindex_realwage} + `7' * ${pindex_anchor}) / 100)
		exit
	}
	if `rule' == 0 exit
	if `rule' == 1 global `name' = ${`name'} * (1 + ${pindex_inflation} / 100)
	if `rule' == 2 global `name' = ${`name'} * (1 + ${wage_growth_user})
	if `rule' == 3 global `name' = ${`name'} * (1 + ${mpi_rate})
end

*---------------------------------------------------------------------------------------------------
* prost_grow_covered_db: one year of growth of the floor and the ceiling of the DB contributory wage.
* The floor follows contribution_base.after_last_step (grow_db_covered). The ceiling follows the same
* rule unless the spec gives ceiling_after_last_step (grow_db_covered_max); 4 = the ceiling rises by
* the amount by which the floor rises.
*---------------------------------------------------------------------------------------------------
capture program drop prost_grow_covered_db
program define prost_grow_covered_db
	local grow_max ${grow_db_covered}
	if "${grow_db_covered_max}" != "" local grow_max ${grow_db_covered_max}
	tempname floor_before
	scalar `floor_before' = ${db_covered_wage_min}
	prost_grow db_covered_wage_min ${grow_db_covered}
	if "`grow_max'" == "4" global db_covered_wage_max = ${db_covered_wage_max} + ${db_covered_wage_min} - `floor_before'
	else prost_grow db_covered_wage_max `grow_max'
end

capture program drop prost_threshold_indexation
program define prost_threshold_indexation
	args yr
		************************************************************************
				

		**********
		// Defined Benefit
		// Index pension benefit amounts 
		// This includes: base pension, reference wage, minimum and maximum pensions
		
		// Minimum pension index rate 
		global mpi_rate = ( ${db_mpi_inflation_coeff} * ${pindex_inflation} ///
					     + ${db_mpi_realwage_coeff}  * ${pindex_realwage}  ///
					     + ${db_mpi_anchor_coeff}    * ${pindex_anchor}) / 100
		replace debug_mpi_rate = ${mpi_rate}

		// Update related pension amounts
		// Each running value grows by the rule its block of the spec gives (grow_*: see prost_grow above).
		// (while the table has a row for the year, the value is reloaded from the table at the start of the next year)
		// Minimum pension of NEW retirees, the wage its wage steps refer to, and its supplements
		prost_grow db_minpen_base     ${grow_db_minpen}
		prost_grow db_minpen_refwage  ${grow_db_minpen}
		prost_grow db_minpen_age_lvl  ${grow_db_minpen_supp}
		prost_grow db_minpen_yos_lvl  ${grow_db_minpen_supp}
		prost_grow db_minpen_wage_lvl ${grow_db_minpen_supp}
		global db_minpen_wage		= ${db_minpen_adj1} 		* ${db_minpen_refwage}	
		global db_minpen_wage_max	= ${db_minpen_adj2} 		* ${db_minpen_refwage}	 
		prost_grow db_pension_max      ${grow_db_maxpen}
		if "${db_flat_on}" == "1" prost_grow db_flat_amount ${grow_db_flat}
		prost_grow_covered_db
		// Wage groups of the DB formula (used with the reference wage of the next year): move after the last table year
		if `yr' >= ${db_accrual_max_year} prost_grow db_thr_scale ${grow_db_bands}
	
		
		
		**********
		// Defined Contribution
		// Index pension benefit amounts (rule of each block; a funded scheme has no minimum-pension index)
		// This includes: base pension, reference wage, minimum and maximum pensions

		// Update related pension amounts (only when there is a funded DC scheme)
		if ${has_dc} == 1 {
		prost_grow dc_minpen_base     ${grow_dc_minpen}
		prost_grow dc_minpen_refwage  ${grow_dc_minpen}
		global dc_minpen_wage          = ${dc_minpen_adj1} 	  * ${dc_minpen_refwage}
		global dc_minpen_wage_max      = ${dc_minpen_adj2}      * ${dc_minpen_refwage}
		prost_grow dc_minpen_age_lvl   ${grow_dc_minpen_supp}
		prost_grow dc_minpen_yos_lvl   ${grow_dc_minpen_supp}
		prost_grow dc_minpen_wage_lvl  ${grow_dc_minpen_supp}
		prost_grow dc_pension_max      ${grow_dc_maxpen}
		prost_grow dc_covered_wage_max ${grow_dc_covered}
		prost_grow dc_covered_wage_min ${grow_dc_covered}
		}
end
