*===================================================================================================
* PROSTv2 engine module: blocks/funded_dc.do
* Purpose : Blocks contributions and funded_dc: contributions by wage band, account, annuity, DC eligibility, guaranteed minimum.
* Inputs  : dc_* of the year, life_expectancy
* Outputs : iacc dc_annuity dc_pension_elig dc_pension_minpen dc_pension_maxpen dc_pension_benefit dc_gov_pension
* Origin  : legacy engine lines 3228-3476, copied verbatim on 16 Nov 2026.
* Program : prost_funded_dc <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_funded_dc
program define prost_funded_dc
	args yr
		************************************************************************
		************************************************************************
		timer off 13
		timer on 14
		//	Stage 9 -  Update DC individual account balance (iacc)
		//	Done annually (once per year, after this year's transition is resolved).

		// Count months actively contributing this year
		// Note: dens IS this year's months contributed, and there is only one row
		// per id/year, so this now just copies dens onto that row (kept in this form since
		// Stage 11 downstream still references `months_contributed_yr').
		capture drop months_contributed_yr
		gegen months_contributed_yr = sum(dens), by(id year)


		// Covered wage: cap at the insurable ceiling
		replace dc_covered_wage = max(min(wage, ${dc_covered_wage_max}), ${dc_covered_wage_min}) if dens > 0
		// OPTION [Marola, 6 Dec 2026], off unless the rules use it (blocks/second_tier.do):
		// contribution_base.above = the base is the part of the wage between a level and the ceiling (a second pillar
		// on the wage above the first pillar's ceiling); links second_tier = only members of the second pillar contribute
		if "${dc_base_above_on}" == "1" replace dc_covered_wage = max(min(wage, ${dc_covered_wage_max}) - ${dc_covered_wage_above}, 0) if dens > 0
		// above: first_tier_ceiling = the base starts at the ceiling of the first pillar of the year, so the two bases meet exactly
		if "${dc_base_above_on}" == "2" replace dc_covered_wage = max(min(wage, ${dc_covered_wage_max}) - ${db_covered_wage_max}, 0) if dens > 0
		if "${tier2_on}" == "1" replace dc_covered_wage = 0 if tier2 != 1

		**********
		// 	Employer pension contribution rates by income bracket and year
		//	Iterate brackets from HIGHEST to LOWEST threshold so the final assignment
		//	is the lowest applicable bracket (highest threshold that worker's wage exceeds).
		// Brackets after the last year of their tables: move with wage growth (index_thresholds)
		// (contributions.tiers_after_last_step: fixed, prices or wages - see prost_grow)
		if `yr' > ${dc_employer_max_year} prost_grow dc_thr_scale_er  ${grow_dc_tiers}
		if `yr' > ${dc_employee_max_year} prost_grow dc_thr_scale_ee  ${grow_dc_tiers}
		if `yr' > ${dc_gov_max_year}      prost_grow dc_thr_scale_gov ${grow_dc_tiers}
		local yr_er   = min(`yr', ${dc_employer_max_year})
		local nb_er   = ${dc_employer_nbrackets_`yr_er'}
		replace employer_ssc_rate = 0
		forvalues b = `nb_er'(-1)1 {
			replace employer_ssc_rate = ${dc_employer_rate_`b'_`yr_er'} / 100 if wage <= ${dc_employer_thresh_`b'_`yr_er'} * ${dc_thr_scale_er} & dens > 0
			} // end forvalues b
		replace employer_ssc_rate = employer_ssc_rate + (${dc_ssc_er} / 100)  if dens > 0 // Add in the flat rate employer ssc

		// Compute employer contributions
		// Note: this is now the FULL YEAR's contribution (rate x wage x months
		// worked), since each row represents the whole year rather than a single month.
		replace dc_employer_ssc = 0
		replace dc_employer_ssc = dc_covered_wage * employer_ssc_rate * months_contributed_yr if dens > 0



		**********
		//  Government social security subsidies (if any)
		//	Iterate brackets from HIGHEST to LOWEST threshold so the final assignment
		//	is the lowest applicable bracket (highest threshold that worker's wage exceeds).
		// Limitation: the subsidy is a flat amount per bracket; proportional subsidies are not supported
		local yr_gov    = min(`yr', ${dc_gov_max_year})	// Latest year of policy parameters
		local nb_gov    = ${dc_gov_nbrackets_`yr_gov'}	// Number of brackets
		replace gov_subsidy = 0
		// Loop backwards through the brackets to get the contribution amount
		// Note: gov_subsidy is already annualized (x months_contributed_yr) here
		forvalues b = `nb_gov'(-1)1 {
			replace gov_subsidy = months_contributed_yr * ${dc_gov_subsidy_`b'_`yr_gov'} * ${dc_thr_scale_gov} if wage <= ${dc_gov_thresh_`b'_`yr_gov'} * ${dc_thr_scale_gov} & dens > 0
			} // end forvalues b
		// OPTION [Marola, 6 Dec 2026]: with a second pillar, no state subsidy to the account of a person who is not a member
		if "${tier2_on}" == "1" replace gov_subsidy = 0 if tier2 != 1

		// Compute government contributions
		replace government_ssc_rate = 0
		replace government_ssc_rate = ${dc_ssc_gov} / 100 if dens > 0
		replace dc_government_ssc = 0
		// Note: gov_subsidy is already an annual total (see above); only the
		// wage-proportional term needs multiplying by months_contributed_yr here.
		replace dc_government_ssc = gov_subsidy + (dc_covered_wage * government_ssc_rate * months_contributed_yr) if dens > 0




		*********
		//  Employee pension contribution rates by income bracket and year
		//	Iterate brackets from HIGHEST to LOWEST threshold so the final assignment
		//	is the lowest applicable bracket (highest threshold that worker's wage exceeds).
		local yr_ee   = min(`yr', ${dc_employee_max_year})
		local nb_ee   = ${dc_employee_nbrackets_`yr_ee'}
		replace employee_ssc_rate = 0
		forvalues b = `nb_ee'(-1)1 {
			replace employee_ssc_rate = ${dc_employee_rate_`b'_`yr_ee'} / 100 if wage <= ${dc_employee_thresh_`b'_`yr_ee'} * ${dc_thr_scale_ee} & dens > 0
			} // end forvalues b
		replace employee_ssc_rate = employee_ssc_rate + (${dc_ssc_ee} / 100) if dens > 0 // Add in the flat rate employer ssc

		// Compute employee contributions (full year, see employer note above)
		replace dc_employee_ssc = 0
		replace dc_employee_ssc = dc_covered_wage * employee_ssc_rate * months_contributed_yr if dens > 0

		
		
		*********
		//  Self-employed pension contribution rates by income bracket and year
		//	Iterate brackets from HIGHEST to LOWEST threshold so the final assignment
		//	is the lowest applicable bracket (highest threshold that worker's wage exceeds).
		// Not implemented: self-employed affiliates cannot be identified in the data
		
		
		*********
		//  Fund fees and performance assumptions [varies by year]
		local yr_perf   			= min(`yr', ${dc_performance_max_year})
		global dc_return_gross  		= ${dc_return_gross_`yr_perf'}		// In-year gross return
		global dc_fees_mer  			= ${dc_fees_mer_`yr_perf'}			// In year Management expenese ratio
		global dc_fees_flat  		= ${dc_fees_flat_`yr_perf'}			// In-year flat fees (if any)
		global dc_annuity_rate 		= ${dc_annuity_rate_`yr_perf'}		// Real discount rate used in annuity factor formula
		global dc_annuity_indexed 	= ${dc_annuity_indexed_`yr_perf'}	// 1 = index DC pension post-retirement; 0 = fixed nominal
		global dc_net_return 		= ${dc_return_gross} - ${dc_fees_mer}	// Annual net return
		// The account is in nominal units: if the return is real, convert it with the inflation of the year
		if ${dc_return_is_real} == 1 global dc_net_return = (1 + ${dc_net_return}) * (1 + ${pindex_inflation} / 100) - 1
		

		
		*********
		// Total annual DC contribution (employer, employee, and government subisdies [and possibly self-employed])
		replace dc_total_contrib = dc_employer_ssc + dc_employee_ssc + dc_government_ssc
		capture drop dc_contributions
		bysort id (year): generate dc_contributions = sum(dc_total_contrib)

		// Credit contributions and apply net investment return to iacc
		// Note: We accumulate contributions but only apply the annual growth at the end of the year.
		//		 This is an approximation that saves some compute time (by keeping the calculations out of the monthly loop).
		//   iacc(t) = [iacc(t-1) + dc_contrib(t)] x (1+r)
		replace iacc = (iacc + dc_contributions)  * (1 + ${dc_net_return}) if status != 99 // If not dead
		
		
		***************
		// Compute the Value of the Annuity
				
		// The account (iacc) is in nominal units, so the annuity is priced in nominal terms.
		// dc_annuity_rate is a REAL discount rate: convert it to a nominal rate with the assumed inflation of the year.
		// If the pension is not indexed (dc_annuity_indexed == 0) it is a level nominal annuity (growth 0).
		// If it is indexed, the payment grows at the pension indexation rate (CPI-only when alpha2 = alpha3 = 0).
		global dc_nominal_rate = (1 + ${dc_annuity_rate}) * (1 + ${pindex_inflation} / 100) - 1
		global dc_pension_growth = 0
		if ${dc_annuity_indexed} == 1 {
			global dc_pension_growth = (${db_alpha1} * ${pindex_inflation} + ${db_alpha2} * ${pindex_realwage} + ${db_alpha3} * ${pindex_anchor}) / 100
		}
		global dc_af_spread = max(${dc_nominal_rate} - ${dc_pension_growth}, ${annuity_min_spread})
		
		// Present-value annuity factor (growing annuity; reduces to the level annuity when growth = 0)
		replace dc_annuity_factor = (1 - ((1 + ${dc_pension_growth}) / (1 + ${dc_nominal_rate}))^(life_expectancy)) / ${dc_af_spread}
	
		// Present-value annuity factor for the next year (approximate: subtract 1)
		replace dc_annuity_factor_next = (1 - ((1 + ${dc_pension_growth}) / (1 + ${dc_nominal_rate}))^(life_expectancy - 1)) / ${dc_af_spread}

		// Survivors stage 3: the account also buys the survivor cover (pensioner_cover; nothing when it is off)
		if "${dc_surv_pen_cover}" == "1" prost_dc_annuity_cover `yr'

		// Compute expected pension benefit
		replace dc_annuity = iacc / (12 * dc_annuity_factor)

		
		***************
		//	Compute the minimum guarenteed pensions (minimum monthly amounts):
		//	Note: Minimum pension can differ by age, wage, and years of service (or it can be flat)
		replace dc_pension_minpen = ${dc_minpen_base}
		
		// Debugging
		di "step_age=${dc_minpen_age_step}  pct_age=${dc_minpen_age_pct}  lvl_age=${dc_minpen_age_lvl}"
		di "step_yos=${dc_minpen_yos_step}  pct_yos=${dc_minpen_yos_pct}  lvl_yos=${dc_minpen_yos_lvl}"
		di "step_wg=${dc_minpen_wage_step}  pct_wg=${dc_minpen_wage_pct}  lvl_wg=${dc_minpen_wage_lvl}"
		di "base=${dc_minpen_base}  wage_thresh=${dc_minpen_wage}"
		

	
		// Variation by age
		tempvar minpen_age_dc
		generate `minpen_age_dc' = 0
		if ${dc_minpen_age_step} > 0 & ${dc_minpen_age_step} < . {
			replace `minpen_age_dc' = min(max(age - ${dc_minpen_age}, 0), ${dc_minpen_age_max} - ${dc_minpen_age})
			replace `minpen_age_dc' = floor(`minpen_age_dc'  * ${dc_minpen_age_step})
		}
		replace dc_pension_minpen = dc_pension_minpen * (1 + (${dc_minpen_age_pct} * `minpen_age_dc')) + (`minpen_age_dc' * ${dc_minpen_age_lvl})

		// Variation by service time
		tempvar minpen_yos_dc
		generate `minpen_yos_dc' = 0
		if ${dc_minpen_yos_step} > 0 & ${dc_minpen_yos_step} < . {
			replace `minpen_yos_dc' = min(max(yos - ${dc_minpen_yos}, 0), ${dc_minpen_yos_max} - ${dc_minpen_yos})
			replace `minpen_yos_dc' = floor(`minpen_yos_dc' * ${dc_minpen_yos_step})
		}
		replace dc_pension_minpen = dc_pension_minpen * (1 + (${dc_minpen_yos_pct} * `minpen_yos_dc')) + (`minpen_yos_dc' * ${dc_minpen_yos_lvl})

		// Variation by wage
		tempvar minpen_wage_dc
		generate `minpen_wage_dc' = 0
		if ${dc_minpen_wage_step} > 0 & ${dc_minpen_wage_step} < . & ${dc_minpen_wage} > 0 & ${dc_minpen_wage} < . {
			replace `minpen_wage_dc' = min(max((reference_wage - ${dc_minpen_wage}) / ${dc_minpen_wage}, 0), (${dc_minpen_wage_max} - ${dc_minpen_wage}) / ${dc_minpen_wage})
			replace `minpen_wage_dc' = floor(`minpen_wage_dc' * ${dc_minpen_wage_step})
		}
		replace dc_pension_minpen = dc_pension_minpen * (1 + (${dc_minpen_wage_pct} * `minpen_wage_dc')) + (`minpen_wage_dc' * ${dc_minpen_wage_lvl})

		// Correction 3 (Marola, folded in 23 Nov 2026): the balance test of early retirement may compare the annuity with
		// the minimum pension at a reference age (Mexico LSS art. 158: 1.3 x the guaranteed pension at 60) instead of the
		// minimum at the person's own age. eligibility.min_annuity_reference_age; empty = the person's own age.
		tempvar minpen_test
		generate double `minpen_test' = dc_pension_minpen
		if "${dc_early_minpen_ref_age}" != "" {
			tempvar a_ref
			generate double `a_ref' = 0
			if ${dc_minpen_age_step} > 0 & ${dc_minpen_age_step} < . {
				replace `a_ref' = min(max(${dc_early_minpen_ref_age} - ${dc_minpen_age}, 0), ${dc_minpen_age_max} - ${dc_minpen_age})
				replace `a_ref' = floor(`a_ref' * ${dc_minpen_age_step})
			}
			replace `minpen_test' = ${dc_minpen_base} * (1 + (${dc_minpen_age_pct} * `a_ref')) + (`a_ref' * ${dc_minpen_age_lvl})
			replace `minpen_test' = `minpen_test' * (1 + (${dc_minpen_yos_pct} * `minpen_yos_dc')) + (`minpen_yos_dc' * ${dc_minpen_yos_lvl})
			replace `minpen_test' = `minpen_test' * (1 + (${dc_minpen_wage_pct} * `minpen_wage_dc')) + (`minpen_wage_dc' * ${dc_minpen_wage_lvl})
		}


		// Maximum pension amount
		// Note: This allows for maximum pension amounts to scale with age and years of contributions
		replace dc_pension_maxpen = ${dc_pension_max}
		replace dc_pension_maxpen = dc_pension_maxpen * (1 + (${dc_maxpen_age_scale} * max(age - ${dc_maxpen_age_threshold}, 0)))
		replace dc_pension_maxpen = dc_pension_maxpen * (1 + (${dc_maxpen_yos_scale} * max(yos - ${dc_maxpen_yos_threshold}, 0)))


		**********
		// Determine DC pension eligibility.
		// Correction 2 (Marola, 5 Nov 2026; folded in 23 Nov 2026): these tests used dc_pension_minpen before the minimum
		// of the year was computed (last year's; missing in the first projection year). They now follow it.
		// Eligible for pension based on length of service
		replace dc_pension_elig_mincont = ((los / 12) >= ${dc_min_service_req})

		// Eligible for pension on the basis of minimum pension amount
		// Rule of some systems: the account must buy at least the minimum pension to be eligible (not toggled)
		replace dc_pension_elig_minpen = (dc_annuity >= dc_pension_minpen)

		// Eligible for pension on the basis of age
		replace dc_pension_elig_early = (age >= ${dc_retage_early_male})   * (${dc_early_minpen_mult} == 0 | dc_annuity >= ${dc_early_minpen_mult} * `minpen_test')  if gender == 1
		replace dc_pension_elig_early = (age >= ${dc_retage_early_female}) * (${dc_early_minpen_mult} == 0 | dc_annuity >= ${dc_early_minpen_mult} * `minpen_test')  if gender == 2

		// Eligible for pension on the basis of age
		replace dc_pension_elig_age = (age >= ${dc_retage_male})   if gender == 1
		replace dc_pension_elig_age = (age >= ${dc_retage_female}) if gender == 2

		// Eligile for a pension if you meet all of the eligibility criteria
		replace dc_pension_elig = (dc_pension_elig_mincont & (dc_pension_elig_age | dc_pension_elig_early))	if pension_class == 2


		***************
		// 	Compute the Value of the DC Pension benefit
		//	Convert DC account balance to monthly annuity
		//
		//	Annuity factor (AF): PV of 1 unit paid annually for T years at rate r.
		//	  AF = (1-(1+r)^(-T))/r  [r>0]   AF = T  [r=0]
		//	T = remaining life expectancy  (gender-specific).
		//
		//	Minimum pension guarantee: eligible retirees below dc_min_pension
		//	receive that floor (government tops up the difference).
		//	Ineligible retirees receive their balance as a lump sum.
	
		// Monthly pension = total balance / (12 months x annuity factor)
		replace dc_pension_benefit = dc_annuity if iacc > 0 & dc_annuity_factor > 0 & pension_class == 2
		replace dc_pension_benefit = 0 if missing(dc_pension_benefit)
		
		// Determine any givernment subsidy
		replace dc_gov_pension = max(dc_pension_minpen - dc_pension_benefit, 0) if dc_pension_elig == 1 & pension_class == 2
		
		// Register if person is eligible for the minimum DC pension
		replace minimum_pension = (dc_gov_pension > 0) if dc_pension_elig == 1 & pension_class == 2

		
		// Apply minimum and maximum pension amounts
		replace dc_pension_benefit = max(min(dc_pension_benefit, dc_pension_maxpen), dc_pension_minpen) if dc_pension_elig == 1 & pension_class == 2
		
		// No DC pension if not in the DC pension scheme
		replace dc_pension_benefit = 0 if pension_class != 2 						// No DC pension if not assigned to pension_class = 2 (DC pension type)
		replace dc_pension_benefit = 0 if pension_class == 2 & dc_pension_elig != 1 // No DC pension not eligible
end
