*===================================================================================================
* PROSTv2 engine module: blocks/no_dc.do
* Purpose : A country with no funded DC scheme (has_dc = 0). The DC tables are not compiled and the
*           DC programs (prost_rules_dc, prost_year_params_dc, prost_funded_dc, the DC part of
*           prost_threshold_indexation) are not run. The two programs here keep what the general
*           code still needs, so that nobody is treated as a DC member and the DC columns of the
*           outputs stay empty (0 or missing).
* Programs: prost_no_dc_setup   once, in place of prost_rules_dc: neutral values of the DC globals
*                               read outside the DC programs (retirement ages and minimum service
*                               never reached, no floor or ceiling, no return, no indexed annuity)
*           prost_no_dc         every year, in place of prost_funded_dc: the two steps of that
*                               program that are not about the DC scheme - the months contributed
*                               in the year, and the ordering of the rows by person (bysort), on
*                               which the order of the later random draws depends - and a DC
*                               pension of 0
*===================================================================================================
capture program drop prost_no_dc_setup
program define prost_no_dc_setup
	foreach g in dc_retage_male dc_retage_female dc_retage_early_male dc_retage_early_female dc_min_service_req dc_covered_wage_max {
		global `g' .
	}
	global dc_covered_wage_min 0
	global dc_net_return 0
	global dc_annuity_indexed 0
end

capture program drop prost_no_dc
program define prost_no_dc
	capture drop months_contributed_yr
	gegen months_contributed_yr = sum(dens), by(id year)
	capture drop dc_contributions
	bysort id (year): generate dc_contributions = sum(dc_total_contrib)
	replace dc_pension_benefit = 0
	// DC columns whose name does not start with dc_: neutral value 0, as before
	foreach v in employer_ssc_rate employee_ssc_rate government_ssc_rate gov_subsidy {
		replace `v' = 0
	}
end
