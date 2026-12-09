*===================================================================================================
* PROSTv2 engine module: blocks/top_up_and_lump_sum.do
* Purpose : Government top-up to the minimum pension; block lump_sum for members without pension rights.
* Inputs  : db_pension_minpen, db_lumpsum_flag, db_lumpsum_interest
* Outputs : db_gov_pension minimum_pension retire_year pension_lumpsum gets_lumpsum
* Origin  : legacy engine lines 3993-4021, copied verbatim on 16 Nov 2026.
* Program : prost_top_up_and_lump_sum <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_top_up_and_lump_sum
program define prost_top_up_and_lump_sum
	args yr
		// Update value for DB pension government subsidy
		// (minimum_pension.applied = before_early_reduction: the minimum of an early pension is reduced like the pension)
		local minpen "db_pension_minpen"
		if "${db_minpen_before_early}" == "1" local minpen "(db_pension_minpen * max(1 - db_years_early * db_early_penalty, 0))"
		replace db_gov_pension = max(`minpen' - db_pension_benefit_base, 0) if status == 2 & db_pension_elig & pension_class == 1
		
		// Register if person is eligible for the minimum DB pension
		replace minimum_pension = (db_gov_pension > 0) if status == 2 & db_pension_elig & pension_class == 1

		
		// Record the month and year of retirement
		// People retire at the end of the year
		replace retire_year  = `yr' if status == 2
		replace retire_month = 12   if status == 2  
		
		// Compute lump-sum amounts for those who retire but are not eligible
		
		
		*******************
		// Approximate calculation of lump-sum amounts
		// Ineligible retirees: withdraw balance as lump sum, no annuity
		replace dc_pension_benefit  = 0    if status == 2 & dc_pension_elig != 1
		replace db_pension_benefit  = 0    if status == 2 & db_pension_elig != 1
		replace pension_lumpsum = max(pension_lumpsum, iacc) if status == 2 & !dc_pension_elig & !db_pension_elig & iacc > 0

		// DB lump sum: employee contributions with interest (simplified): months of service x average covered wage x
		// employee rate (db_contribution_rate_ee is in percent) x (1 + interest)^years of service
		replace pension_lumpsum = los * avg_db_covered_wage * (${db_contribution_rate_ee} / 100) * (1 + ${db_lumpsum_interest})^yos if pension_class == 1 & ${db_lumpsum_flag} & !db_pension_elig & status == 2	// DB plan
		replace pension_lumpsum = iacc if pension_class == 2 & !dc_pension_elig & status == 2	// DC plan
		replace gets_lumpsum = (dc_pension_elig != 1 & db_pension_elig != 1 & pension_lumpsum > 0 & !missing(pension_lumpsum))
		// funded_dc.payout.type: 1 = annuity (the account buys a pension, computed in prost_funded_dc);
		// 3 = lump_sum (the whole account is paid out at retirement and there is no pension)
		if ${dc_payout} == 3 {
			replace pension_lumpsum    = iacc if pension_class == 2 & status == 2
			replace dc_pension_benefit = 0    if pension_class == 2 & status == 2
			replace dc_gov_pension     = 0    if pension_class == 2 & status == 2
			replace minimum_pension    = 0    if pension_class == 2 & status == 2
			replace gets_lumpsum       = 1    if pension_class == 2 & status == 2 & pension_lumpsum > 0 & !missing(pension_lumpsum)
		}
end
