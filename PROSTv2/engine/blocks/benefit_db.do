*===================================================================================================
* PROSTv2 engine module: blocks/benefit_db.do
* Purpose : DB pension = reference wage x replacement rate (+ flat component), within the minimum and maximum.
*           minimum_pension.applied = before_early_reduction (db_minpen_before_early = 1): the minimum is the
*           floor of the unreduced pension, so an early pension is max(unreduced pension, minimum) x (1 - reduction),
*           which equals max(reduced pension, minimum x (1 - reduction)).
* Inputs  : reference_wage db_replacement_rate db_pension_elig
* Outputs : db_pension_benefit_base db_pension_benefit
* Origin  : legacy engine lines 3633-3643, copied verbatim on 16 Nov 2026.
* Program : prost_benefit_db. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_benefit_db
program define prost_benefit_db
		**********
		// Compute the pension benefit [current year]:
		// Pension_(base,i) = ReferenceWage_i ∑_(t=1)^(YearsofService(r))▒〖AccrualRate〗_i (t)
		replace db_pension_benefit_base = reference_wage * db_replacement_rate * db_pension_elig if pension_class == 1
		// Two-part pension: plus the flat component (accrual.flat_component)
		if "${db_flat_on}" == "1" replace db_pension_benefit_base = db_pension_benefit_base + db_flat_part * db_pension_elig if pension_class == 1
		
		//	Apply pension minimums and maximums
		local minpen "db_pension_minpen"
		if "${db_minpen_before_early}" == "1" local minpen "(db_pension_minpen * max(1 - db_years_early * db_early_penalty, 0))"
		replace db_pension_benefit = max(min(db_pension_benefit_base, db_pension_maxpen), `minpen') * db_pension_elig if pension_class == 1
		replace db_pension_benefit = 0 if pension_class != 1 						// No DB pension if not assigned to pension_class = 1 (DB pension type)
		replace db_pension_benefit = 0 if pension_class == 1 & db_pension_elig != 1 // No DB pension not eligible
end
