*===================================================================================================
* PROSTv2 engine module: load/rules_db.do
* Purpose : DB rules (policy, accrual, minimum, maximum, indexation, survivors): compiled tables -> year-indexed parameters.
* Inputs  : build/params/<scenario>/db_*.csv; survivor estimates
* Outputs : db_<param>_<year>, db_<param>_<band>_<year>, db_*_max_year; financing postfiles
* Origin  : legacy engine lines 1273-1552, copied verbatim on 16 Nov 2026 (table reads changed to the compiled rule tables).
*===================================================================================================
* Program : prost_rules_db. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
*---------------------------------------------------------------------------------------------------
* prost_to_currency <wage-unit file> <column> [<column> ...]
* Converts money columns of a rule table in memory to local currency a month. Each column <c> must
* come with a column <c>_unit naming its unit (the currency or a reference amount); the value of
* the unit for the row's year is taken from the wage-unit file. A missing unit column or an unknown
* unit stops the run: no amount is ever read without its unit.
*---------------------------------------------------------------------------------------------------
capture program drop prost_to_currency
program define prost_to_currency
	gettoken units 0 : 0
	foreach c of local 0 {
		confirm variable `c'_unit
		rename `c'_unit wage_unit_symbol
		merge m:1 year wage_unit_symbol using "`units'", keep(1 3) keepusing(wage_unit_value wage_unit_freq) generate(_unit_found)
		quietly count if _unit_found != 3 & !missing(`c')
		if r(N) > 0 {
			display as error "`c': unit not found in the wage-unit table for " r(N) " rows"
			list year `c' wage_unit_symbol if _unit_found != 3 & !missing(`c'), noobs clean
			exit 459
		}
		replace wage_unit_value = wage_unit_value * ${days_per_month} if wage_unit_freq == "daily"
		replace wage_unit_value = wage_unit_value / 12 if wage_unit_freq == "annual"
		replace `c' = wage_unit_value * `c'
		drop wage_unit_symbol wage_unit_value wage_unit_freq _unit_found
	}
end

capture program drop prost_rules_db
program define prost_rules_db
//	STEP 1.12
//	Load DB policy parameters into memory
//
//	The compiled DB tables (build/params/<scenario>/db_*.csv) are read once before the main loop.
//	All policy parameters are pre-stored as year-indexed locals so that Stage 8
//	and the annual loop can resolve time-varying values without repeated file reads.
//
//	Six sheets:
//	  policy      - core benefit formula parameters (retirement ages, accrual, etc.)
//	  accrual     - accrual rate policy, varying by wage (ir applicable)
//	  min_pension - minimum pension floor and scaling parameters
//	  max_pension - maximum pension floor and scaling parameters
//	  indexation  - post-retirement and MPI indexation coefficients (alpha, revalor)
//	  wage_units  - Description of any wage units used (by year)
//
//	Carry-forward rule: years beyond the last data row use that row's values.
//	Add a new row to model a policy reform without changing any Stata code.



	********************
	// 	Import any Wage Units
	cd "${indir}"
	import delimited using "${paramdir}/db_wage_units.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	prost_tempfile db_wageunits_db
	save ${db_wageunits_db}, replace
	

	********************
	// Core policy parameters
	cd "${indir}"
	import delimited using "${paramdir}/db_policy.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	//	MOZ: optional columns (absent = behaviour of the master copy)
	foreach v in pay_periods early_service_years contrib_stop_service ref_wage_n contrib_rate_er_paid admin_cost_share ///
				 accrual_reform_year accrual_rate_post too_old_to_retire {
		capture confirm variable `v'
		if _rc generate double `v' = .
	}
	replace pay_periods = 12 if missing(pay_periods)
	replace ref_wage_n = ${db_ref_wage_n} if missing(ref_wage_n)
	replace contrib_rate_er_paid = contribution_rate_er if missing(contrib_rate_er_paid)
	replace admin_cost_share = 0 if missing(admin_cost_share)
	replace too_old_to_retire = ${too_old_to_retire} if missing(too_old_to_retire)
	
	
	**********
	// Merge in the wage units for covered wage
	rename covered_wage_unit_symbol wage_unit_symbol
	merge m:1 year wage_unit_symbol using ${db_wageunits_db}, keep(1 3) nogenerate
	
	//	Convert wage units to monthly values
	replace wage_unit_value = wage_unit_value * ${days_per_month} if wage_unit_freq == "daily"
	replace wage_unit_value = wage_unit_value / 12   if wage_unit_freq == "annual"
	
	// Compute the minimum and maximum covered wage thresholds in monthly local currency units
	generate min_covered = wage_unit_value * covered_wage_floor
	generate max_covered = wage_unit_value * covered_wage_ceiling
	
	**********
	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global db_policy_max_year = r(max)
	
	// Save the policy parameters for each year as locals
	quietly levelsof year, local(db_policy_yrs)
	global db_policy_yrs `"`db_policy_yrs'"'
	foreach db_yr of global db_policy_yrs {
		// Save each monthly income threshold as a local
		foreach v in retage_male retage_female 								 ///
					 retage_early_male retage_early_female					 /// 
					 lumpsum_flag lumpsum_interest_rate 				 	 ///
					 discount_rate contribution_rate_ee contribution_rate_er ///
					 pay_periods early_service_years contrib_stop_service 	 ///
					 ref_wage_n contrib_rate_er_paid admin_cost_share 		 ///
					 accrual_reform_year accrual_rate_post too_old_to_retire ///
					 min_covered max_covered {
			quietly summarize `v' if year == `db_yr', meanonly
			global db_`v'_`db_yr' = r(mean)
			di "Variable `v' for year `db_yr': ${`v'_`db_yr'}"
		} // end foreach v
	} // end foreach db_yr
	
	
	********************
	// Accrual rate policy parameters
	cd "${indir}"
	import delimited using "${paramdir}/db_accrual.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	
	
	
	**********
	// Merge in the wage units for reference wage
	rename ref_wage_unit_symbol wage_unit_symbol
	merge m:1 year wage_unit_symbol using ${db_wageunits_db}, keep(1 3) nogenerate
	
	//	Convert wage units to monthly values
	replace wage_unit_value = wage_unit_value * ${days_per_month} if wage_unit_freq == "daily"
	replace wage_unit_value = wage_unit_value / 12   if wage_unit_freq == "annual"

	
	// Compute the minimum and maximum covered wage thresholds in monthly local currency units
	generate thresh = wage_unit_value * ref_wage_upper
	
	**********
	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global db_accrual_max_year = r(max)	// MOZ: own local - the master copy reuses db_policy_max_year here, overwriting the last year of the policy sheet
	
	// Save the policy parameters for each year as locals
	quietly levelsof year, local(db_policy_yrs)
	global db_policy_yrs `"`db_policy_yrs'"'
	foreach db_yr of global db_policy_yrs {
		// Get the number of brackets
		quietly summarize bracket if year == `db_yr', meanonly
		global db_policy_nbrackets_`db_yr' = r(max)
		// Save each monthly income threshold as a local
		forvalues b = 1/${db_policy_nbrackets_`db_yr'} {
			foreach v in min_service_req accrual_rate accrual_max ///
						 standard_rate early_penalty late_bonus thresh {
				quietly summarize `v' if year == `db_yr' & bracket == `b', meanonly
				global db_`v'_`b'_`db_yr' = r(mean)
				di "Variable `v' for year `db_yr' and bracket `b': ${db_`v'_`b'_`db_yr'}"
			} // end foreach v
		} // end forvalues b	
	} // end foreach db_yr
	
	

	********************
	// Minimum pension parameters
	cd "${indir}"
	import delimited using "${paramdir}/db_min_pension.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	
	**********
	// Every amount to local currency a month, with the unit given for it
	prost_to_currency ${db_wageunits_db} minpen_base minpen_refwage minpen_age_lvl minpen_yos_lvl minpen_wage_lvl
	
	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global db_minpen_max_year = r(max)

	// Optional column: 1 = after the last year of the sheet the minimum for new retirees grows with nominal wage growth
	// (the minimum is tied to a wage unit); 0 or no column = it grows with the minimum-pension index
	capture confirm variable minpen_index_wage
	if _rc generate minpen_index_wage = 0
	replace minpen_index_wage = 0 if missing(minpen_index_wage)

	// Save each monthly income threshold as a local
	quietly levelsof year, local(db_minpen_yrs)
	global db_minpen_yrs `"`db_minpen_yrs'"'
	foreach db_yr of global db_minpen_yrs {
		foreach v in minpen_base minpen_refwage minpen_adj1 minpen_adj2 minpen_index_wage 	///
				 minpen_age minpen_age_max minpen_age_step minpen_age_lvl minpen_age_pct 	///
				 minpen_yos minpen_yos_max minpen_yos_step minpen_yos_lvl minpen_yos_pct 	///
				 minpen_wage_step minpen_wage_lvl minpen_wage_pct  {
			quietly summarize `v' if year == `db_yr', meanonly
			global db_`v'_`db_yr' = r(mean)
			di "Variable `v' for year `db_yr': ${`v'_`db_yr'}"
		} // end foreach v
	} // end foreach db_yr
	

	********************
	//	Maximum pension parameters
	cd "${indir}"
	import delimited using "${paramdir}/db_max_pension.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	prost_to_currency ${db_wageunits_db} pension_max
	
	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global db_maxpen_max_year = r(max)
	
	// Save each monthly income threshold as a local
	quietly levelsof year, local(db_maxpen_yrs)
	global db_maxpen_yrs `"`db_maxpen_yrs'"'
	foreach db_yr of global db_maxpen_yrs {
		foreach v in  pension_max maxpen_age_threshold maxpen_age_scale ///
					  maxpen_yos_threshold maxpen_yos_scale {
			quietly summarize `v' if year == `db_yr', meanonly
			global db_`v'_`db_yr' = r(mean)
			di "Variable `v' for year `db_yr': ${`v'_`db_yr'}"
		} // end foreach v
	} // end foreach db_yr
	

	********************
	//	Indexation and revalorization coefficients
	cd "${indir}"
	import delimited using "${paramdir}/db_indexation.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	
	// Determine the latest year of policy parameters
	quietly summarize year, meanonly
	global db_index_max_year = r(max)
	
	// Save each monthly income threshold as a local
	quietly levelsof year, local(db_index_yrs)
	global db_index_yrs `"`db_index_yrs'"'
	foreach db_yr of global db_index_yrs {
		foreach v in alpha1 alpha2 alpha3 												///
				 revalor_inflation_coeff revalor_realwage_coeff revalor_anchor_coeff 	///
				 mpi_inflation_coeff mpi_realwage_coeff mpi_anchor_coeff {
			quietly summarize `v' if year == `db_yr', meanonly
			global db_`v'_`db_yr' = r(mean)
			di "Variable `v' for year `db_yr': ${`v'_`db_yr'}"
		} // end foreach v
	} // end foreach db_yr

	********************
	//	Survivor pension parameters (db_survivor_mode = 2)
	//	Legal rules: sheet "survivor", one row per year, carried forward. A blank cell means the rule does not apply.
	//	Behaviour: claim rate and multi-survivor share from step 09 (or the _user values), the rest from the user inputs above.
	global surv_sheet_vars = "surv_pct_single surv_pct_multi surv_pct_child surv_family_cap surv_spouse_min_age surv_spouse_temp_years surv_child_end_age surv_child_student_age surv_grant_flag surv_grant_months surv_pct_orphan surv_pct_parent surv_min_service surv_keep_share surv_keep_min_months surv_restore_y1 surv_restore_m1 surv_restore_y2 surv_restore_m2"
	if ${db_survivor_mode} == 2 {
		cd "${indir}"
		import delimited using "${paramdir}/db_survivor.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
		foreach v of global surv_sheet_vars {
			capture confirm variable `v'
			if _rc generate double `v' = .
		}
		quietly summarize year, meanonly
		global db_surv_max_year = r(max)
		quietly levelsof year, local(surv_yrs)
		foreach s_yr of local surv_yrs {
			foreach v of global surv_sheet_vars {
				quietly summarize `v' if year == `s_yr', meanonly
				global db_`v'_`s_yr' = r(mean)
			}
			// Blank = rule not applied
			if missing(${db_surv_pct_child_`s_yr'})         global db_surv_pct_child_`s_yr' = -1						// flat rule (surv_pct_multi)
			if missing(${db_surv_family_cap_`s_yr'})        global db_surv_family_cap_`s_yr' = ${surv_no_cap}		// no cap (constants.do)
			if missing(${db_surv_spouse_min_age_`s_yr'})    global db_surv_spouse_min_age_`s_yr' = 0					// life pension for every spouse
			if missing(${db_surv_spouse_temp_years_`s_yr'}) global db_surv_spouse_temp_years_`s_yr' = 0
			if missing(${db_surv_child_student_age_`s_yr'}) global db_surv_child_student_age_`s_yr' = ${db_surv_child_end_age_`s_yr'}
			if missing(${db_surv_grant_flag_`s_yr'})        global db_surv_grant_flag_`s_yr' = 0
			if missing(${db_surv_grant_months_`s_yr'})      global db_surv_grant_months_`s_yr' = 0
			if missing(${db_surv_pct_orphan_`s_yr'})        global db_surv_pct_orphan_`s_yr' = -1					// children alone: the per-child share
			if missing(${db_surv_pct_parent_`s_yr'})        global db_surv_pct_parent_`s_yr' = 0						// no pension for parents
			// (surv_min_service stays missing = the scheme's own minimum service)
		}
		//	Estimated behaviour (step 09)
		global db_surv_claim_rate  = ${db_surv_claim_rate_user}
		global db_surv_multi_share = ${db_surv_multi_share_user}
		if "${db_survivor_data}" != "" & (missing(${db_surv_claim_rate}) | missing(${db_surv_multi_share})) {
			capture confirm file "${survdir}/${db_survivor_data}"
			if _rc {
				display as error "db_survivor_data: ${survdir}/${db_survivor_data} not found (run step 09, or set db_surv_claim_rate_user and db_surv_multi_share_user)"
				exit 601
			}
			import delimited using "${survdir}/${db_survivor_data}", clear
			foreach v in surv_claim_rate surv_multi_share {
				if missing(${db_`v'}) {
					quietly summarize `v', meanonly
					global db_`v' = r(mean)
					display as text "Survivor parameter `v' from ${db_survivor_data}: ${db_`v'}"
				}
			}
			// The estimate depends on the record structure assumed in step 09
			foreach v in surv_multi_n surv_children {
				capture confirm variable `v'
				if _rc == 0 {
					quietly summarize `v', meanonly
					if r(mean) != ${db_`v'} display as error "Warning: step 09 assumed `v' = " r(mean) ", the model uses ${db_`v'}; re-run step 09 with the same value"
				}
			}
		}
		if missing(${db_surv_claim_rate}) | missing(${db_surv_multi_share}) {
			display as error "Survivor claim rate or multi-survivor share missing: run step 09 or set the _user values"
			exit 198
		}
	}

	********************
	//	Financing report - one row per year from the affiliate loop (contributions) and the pensioner loop (spending)
	global fin_aff __prost_fin_aff
	global fin_pen __prost_fin_pen
	global fin_grant __prost_fin_grant
	prost_tempfile fin_aff_file fin_pen_file fin_grant_file
	postfile ${fin_grant} int year double spend_death_grant using ${fin_grant_file}, replace	// MOZ: lump-sum death grants
	postfile ${fin_aff} int year double(contributors wage_bill contrib_wage_bill) using ${fin_aff_file}, replace
	// NEW [Marola, 6 Dec 2026]: spend_oldage_dc and spend_other_dc, the parts of spend_oldage and spend_other paid to
	// pensions of the DC class (pension_class 2), for spending_db and spending_dc of Financing.csv (report/financing.do).
	// Original: postfile ${fin_pen} int year double(n_oldage n_survivor n_other spend_oldage spend_survivor spend_other n_survivor_insurer spend_survivor_insurer) using ${fin_pen_file}, replace
	postfile ${fin_pen} int year double(n_oldage n_survivor n_other spend_oldage spend_survivor spend_other n_survivor_insurer spend_survivor_insurer spend_oldage_dc spend_other_dc) using ${fin_pen_file}, replace

	********************
	//	Early-retirement routes (blocks/early_routes.do)
	prost_load_early_routes
	//	Flat component of the pension and decided indexation rates (blocks/flat_component.do)
	prost_load_flat_component
end
