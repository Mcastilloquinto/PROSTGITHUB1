*===================================================================================================
* PROSTv2 engine module: blocks/indexation_in_payment.do
* Purpose : Block indexation: yearly increase of pensions in payment and of the top-up.
* Inputs  : db_alpha*, indexation series, index_in_start_year
* Outputs : pension_benefit db_pension_benefit dc_pension_benefit gov_minpen_subsidy
* Origin  : legacy engine lines 4721-4771, copied verbatim on 16 Nov 2026.
* Program : prost_indexation_in_payment <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_indexation_in_payment
program define prost_indexation_in_payment
	args yr
		************************************************************************
		************************************************************************
		timer off 22
		timer on 23
		// Stage 3: Index pension benefits and reference wages
		// After retirement, the pension evolves according to the indexation rule.
		// Pension_i (t) = Pension_i (t-1) * (1+PensionIndexationRate(t))
		// PensionIndexationRate(t) = α_1 * Inflation(t-1) + α_2 * RealWageGrowth(t-1) + α_3 * AnchorVariable(t)
		
		capture drop pindex_inflation pindex_realwage pindex_anchor
		// Cap merge year so projection years beyond data use the last available indexation values
		capture drop year_merge
		// Use the projection year, not the row-level year: new pensioners carry a year one behind the pensioner stock, and the average over rows would mix two years
		generate year_merge = min(`yr', ${indexation_max_year})
		join pindex_inflation pindex_realwage pindex_anchor, from(${indexation_database}) by(year_merge) keep(1 3) nogenerate
		drop year_merge
		quietly summarize pindex_inflation
		global pindex_inflation = r(mean)
		quietly summarize pindex_realwage
		global pindex_realwage  = r(mean)
		quietly summarize pindex_anchor
		global pindex_anchor    = r(mean)

		replace pension_index = ( ${db_alpha1} * ${pindex_inflation} 	///
								+ ${db_alpha2} * ${pindex_realwage} 		///
								+ ${db_alpha3} * ${pindex_anchor}) / 100
		// An increase already decided for this year replaces the formula (indexation.decided_rates)
		if "${db_index_decided_`yr'}" != "" replace pension_index = ${db_index_decided_`yr'}
		// A pension is first indexed in the year after it starts (unless index_in_start_year == 1)
		replace db_pension_benefit = db_pension_benefit * (1 + pension_index) if startyear < `yr' | ${index_in_start_year} == 1

		// DC pension indexation (applied only if dc_annuity_indexed == 1)
		if ${dc_annuity_indexed} {
			replace dc_pension_benefit = dc_pension_benefit * (1 + pension_index) if dc_pension_benefit > 0 & (startyear < `yr' | ${index_in_start_year} == 1)
		}

		// The top-up to the minimum pension (government subsidy) moves with the pension it tops up
		// (DC top-ups only if the DC pension is indexed)
		capture confirm variable gov_minpen_subsidy
		if _rc generate gov_minpen_subsidy = .
		capture confirm variable pension_class_switch
		if _rc generate byte pension_class_switch = 0
		replace pension_class_switch = 0 if missing(pension_class_switch)
		replace gov_minpen_subsidy = gov_minpen_subsidy * (1 + pension_index) 		///
			if !missing(gov_minpen_subsidy) & (startyear < `yr' | ${index_in_start_year} == 1) ///
			 & (pension_class == 1 | (pension_class == 2 & ${dc_annuity_indexed} == 1))
		
		//	Update the overall pension benefit
		replace pension_benefit = dc_pension_benefit + db_pension_benefit
		replace pension_benefit = . if gets_lumpsum == 1
end
