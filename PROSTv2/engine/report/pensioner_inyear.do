*===================================================================================================
* PROSTv2 engine module: report/pensioner_inyear.do
* Purpose : Yearly pensioner aggregates (two cubes of roll-ups), spending side of the financing report, chart data.
* Inputs  : pensioner dataset
* Outputs : reporting tempfiles; post fin_pen
* Origin  : legacy engine lines 4772-5041, copied verbatim on 16 Nov 2026.
* Program : prost_pensioner_inyear <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_pensioner_inyear
program define prost_pensioner_inyear
	args yr
		************************************************************************
		************************************************************************
		timer off 23
		timer on 24
		// Stage 4: In-year reporting
		// MOZ: financing report - pensions paid this year (pay_periods payments)
		quietly {
			tempvar _sp _alive
			generate byte `_alive' = status != 99 & !missing(pension_benefit)
			generate double `_sp' = weight * pension_benefit * ${db_pay_periods} if `_alive'
			summarize weight if `_alive' & pension_type == 1, meanonly
			global fp_n1 = r(sum)
			summarize weight if `_alive' & pension_type == 3, meanonly
			global fp_n3 = r(sum)
			summarize weight if `_alive' & !inlist(pension_type, 1, 3), meanonly
			global fp_no = r(sum)
			summarize `_sp' if pension_type == 1, meanonly
			global fp_s1 = r(sum)
			// Survivor pensions: paid by the scheme (spend_survivor), or by private insurers from a capital sum
			// (survivors of members of a funded DC scheme, pension class 2; H16, user decision of 19 Nov 2026)
			summarize `_sp' if pension_type == 3 & pension_class != 2, meanonly
			global fp_s3 = r(sum)
			summarize `_sp' if pension_type == 3 & pension_class == 2, meanonly
			global fp_s3i = r(sum)
			summarize weight if `_alive' & pension_type == 3 & pension_class == 2, meanonly
			global fp_n3i = r(sum)
			summarize `_sp' if !inlist(pension_type, 1, 3), meanonly
			global fp_so = r(sum)
			// NEW [Marola, 6 Dec 2026]: the parts of the two sums above paid to pensions of the DC class (pension_class 2)
			summarize `_sp' if pension_type == 1 & pension_class == 2, meanonly
			global fp_s1dc = r(sum)
			summarize `_sp' if !inlist(pension_type, 1, 3) & pension_class == 2, meanonly
			global fp_sodc = r(sum)
			drop `_sp' `_alive'
		}
		// Original: post ${fin_pen} (`yr') (${fp_n1}) (${fp_n3}) (${fp_no}) (${fp_s1}) (${fp_s3}) (${fp_so}) (${fp_n3i}) (${fp_s3i})
		post ${fin_pen} (`yr') (${fp_n1}) (${fp_n3}) (${fp_no}) (${fp_s1}) (${fp_s3}) (${fp_so}) (${fp_n3i}) (${fp_s3i}) (${fp_s1dc}) (${fp_sodc})

		// 	Outputs to report on:
		//
		// 	Average Age of Disabled Beneficiaries (by year, by sex)
		// 	Total Number of Old Age Retirees (by year, by sex)
		// 	Total Number of Survivors (by year, by sex)
		// 	Total Number of Disabled Beneficiaries (by year, by sex)
		// 	Retirees (by age and sex, by year)
		// 	Survivors (by age and sex, by year)
		// 	Disabled Beneficiaries (by age and sex, by year)
		//
		//	Reporting is split into two "cubes" (16 non-wage combos of {gender,age_grp,
		//	pension_class,pension_type}, plus 16 wage-inclusive combos of the same 4
		//	dims with wage_decile_ret always included, on a differently-filtered
		//	sample). Each cube's finest grain is computed ONCE via gcollapse, and every
		//	coarser breakdown within that cube is derived from it (same CUBE TRICK
		//	approach as Stage 13). Means are reconstructed as sum/count, mathematically
		//	identical to `collapse (mean)'. Each year's files are saved to tempfiles
		//	and combined once after the main loop ends.

		// Generate status totals
		capture drop  newly_retired
		capture drop  retired
		capture drop  disabled
		capture drop  widowed
		capture drop  deceased
		capture drop  has_min_pension
		capture drop  has_lumpsum
		capture drop government_pension_subsidy
		generate newly_retired   			 = weight * (status == 2) * (startyear == `yr')
		generate retired  	 	 			 = weight * (status == 2)
		generate disabled    	 			 = weight * (status == 3)
		generate widowed     	 			 = weight * (status == 4)
		generate deceased    	 			 = weight * (died_flag)
		generate has_min_pension 			 = weight * minimum_pension    * (status !=99)
		generate has_lumpsum	 			 = weight * gets_lumpsum       * (status !=99)
		generate government_pension_subsidy	 = weight * gov_minpen_subsidy * (status !=99)


		// CORRECTION [Marola, 6 Dec 2026]: avg_pension is the average pension of the people who receive a pension, weighted:
		// sum of weight x pension / sum of weight, over the records with a pension above zero. Before, it was the sum of
		// pension_benefit over all the records / the number of records, so the records paid only a lump sum (pension
		// missing) pulled the average down (in the run MEX_baseline, 56% of the Ley 97 old-age records in 2104), and the
		// record weights (survivor records carry fractional weights) were ignored.
		// NEW [Marola, 6 Dec 2026]: avg_lumpsum = average lump sum of the people paid one this year (startyear = year,
		// pension_lumpsum above zero), weighted. A lump sum is paid once, at exit, so it is averaged only in that year.
		capture drop _avg_pen_w _avg_pen_n _avg_ls_w _avg_ls_n
		generate double _avg_pen_w = cond(pension_benefit > 0 & !missing(pension_benefit), weight * pension_benefit, 0)
		generate double _avg_pen_n = cond(pension_benefit > 0 & !missing(pension_benefit), weight, 0)
		capture confirm variable pension_lumpsum
		if _rc {
			generate double _avg_ls_w = 0
			generate double _avg_ls_n = 0
		}
		else {
			generate double _avg_ls_w = cond(startyear == `yr' & pension_lumpsum > 0 & !missing(pension_lumpsum), weight * pension_lumpsum, 0)
			generate double _avg_ls_n = cond(startyear == `yr' & pension_lumpsum > 0 & !missing(pension_lumpsum), weight, 0)
		}
		local avgparts "_avg_pen_w _avg_pen_n _avg_ls_w _avg_ls_n"
		// CORRECTION [Marola, 6 Dec 2026]: the other averages are also weighted, and taken only over the records that have
		// the value: sum of weight x value / sum of weight. Before, each was the sum of the variable over all the records /
		// the number of records, unweighted, so a record without the value entered with zero. Which records count:
		//   replacement_rate, income_adequacy  records with a value and a pension above zero (the two are set when the
		//                                      pension is awarded in the projection; missing for the pensions of the base-year
		//                                      file, the survivor pensions and the lump sums)
		//   db_years_early, db_years_late,     records with a value (zero is a value)
		//   average_wage, reference_wage
		foreach v in replacement_rate income_adequacy db_years_early db_years_late average_wage reference_wage {
			capture drop _avg_`v'_w _avg_`v'_n
			local cnd "!missing(`v')"
			if inlist("`v'", "replacement_rate", "income_adequacy") local cnd "`cnd' & pension_benefit > 0 & !missing(pension_benefit)"
			generate double _avg_`v'_w = cond(`cnd', weight * `v', 0)
			generate double _avg_`v'_n = cond(`cnd', weight, 0)
			local avgparts "`avgparts' _avg_`v'_w _avg_`v'_n"
		}

		local sumvars 	= "newly_retired retired disabled widowed deceased has_min_pension has_lumpsum government_pension_subsidy"
		// Unweighted per-person means; the *_sum versions (below) are the sums needed to rebuild
		// them at any rollup.
		// [Marola, 6 Dec 2026] The means reported are now the weighted ones built from the _avg_ parts (see above); the *_sum
		// variables are still computed and dropped.
		local meanvar_names = "avg_pension replacement_rate income_adequacy db_years_early db_years_late average_wage reference_wage"
		local meanvar_sources = "pension_benefit replacement_rate income_adequacy db_years_early db_years_late average_wage reference_wage"

		***************
		// Cube A (non-wage): finest grain = gender age_grp pension_class pension_type,
		// if status!=99.
		// Note: cubes are built in frames holding only the variables used (no preserve/restore of the whole dataset).
		local rptp_vars = "gender age_grp pension_class pension_type status wage_decile_ret year `sumvars' pension_benefit replacement_rate income_adequacy db_years_early db_years_late average_wage reference_wage `avgparts'"
		frame put `rptp_vars' if status != 99, into(rptp)
		frame rptp {
			gcollapse (sum) `sumvars' `avgparts'									///
							 avg_pension_sum=pension_benefit 						///
							 replacement_rate_sum=replacement_rate 				///
							 income_adequacy_sum=income_adequacy					///
							 db_years_early_sum=db_years_early						///
							 db_years_late_sum=db_years_late						///
							 average_wage_sum=average_wage							///
							 reference_wage_sum=reference_wage						///
					  (count) n_obs=year											///
					  if status != 99, by(gender age_grp pension_class pension_type)

			global sumvars_plus_sums = "`sumvars' `avgparts' avg_pension_sum replacement_rate_sum income_adequacy_sum db_years_early_sum db_years_late_sum average_wage_sum reference_wage_sum n_obs"

			// CUBE TRICK (same technique as Stage 13's affiliate reporting above): all 15
			// rollups + the grand total computed via a single combined gcollapse.

			local rollupA_1  = "gender age_grp pension_class pension_type"	// = pension_age_sex_class_type
			local rollupA_2  = "gender age_grp pension_class"					// = pension_age_sex_class
			local rollupA_3  = "gender age_grp pension_type"					// = pension_age_sex_type
			local rollupA_4  = "age_grp pension_class pension_type"			// = pension_age_class_type
			local rollupA_5  = "gender pension_class pension_type"			// = pension_sex_class_type
			local rollupA_6  = "gender age_grp"								// = pension_age_sex
			local rollupA_7  = "gender pension_class"							// = pension_sex_class
			local rollupA_8  = "gender pension_type"							// = pension_sex_type
			local rollupA_9  = "age_grp pension_class"							// = pension_age_class
			local rollupA_10 = "age_grp pension_type"							// = pension_age_type
			local rollupA_11 = "pension_class pension_type"					// = pension_class_type
			local rollupA_12 = "gender"										// = pension_sex
			local rollupA_13 = "age_grp"										// = pension_age
			local rollupA_14 = "pension_class"									// = pension_class
			local rollupA_15 = "pension_type"									// = pension_type

			// All rollups and the grand total in memory: relabelled copies of the finest-grain table are stacked and collapsed once
			generate long _row = _n
			expand 16
			bysort _row: generate byte _c = _n
			forvalues r = 1/15 {
				if !strpos(" `rollupA_`r'' ", " gender ") replace gender = 99 if _c == `r'
				if !strpos(" `rollupA_`r'' ", " age_grp ") replace age_grp = 999 if _c == `r'
				if !strpos(" `rollupA_`r'' ", " pension_class ") replace pension_class = 999 if _c == `r'
				if !strpos(" `rollupA_`r'' ", " pension_type ") replace pension_type = 999 if _c == `r'
			}
			replace gender = 99 if _c == 16
			replace age_grp = 999 if _c == 16
			replace pension_class = 999 if _c == 16
			replace pension_type = 999 if _c == 16
			drop _row _c
			gcollapse (sum) ${sumvars_plus_sums}, by(gender age_grp pension_class pension_type)

			generate year = `yr'
			generate wage_decile_ret = 99	// Totals placeholder - non-wage cube never has this
			// Original: generate avg_pension       = avg_pension_sum / n_obs
			generate avg_pension       = _avg_pen_w / _avg_pen_n
			generate avg_lumpsum       = _avg_ls_w / _avg_ls_n
			order avg_lumpsum, after(avg_pension)
			// Original (the six lines): generate replacement_rate  = replacement_rate_sum / n_obs, and the same for
			// income_adequacy, db_years_early, db_years_late, average_wage and reference_wage
			foreach v in replacement_rate income_adequacy db_years_early db_years_late average_wage reference_wage {
				generate `v' = _avg_`v'_w / _avg_`v'_n
			}
			drop avg_pension_sum replacement_rate_sum income_adequacy_sum db_years_early_sum db_years_late_sum average_wage_sum reference_wage_sum n_obs `avgparts'

			prost_tempfile cubeA_combined
			save ${cubeA_combined}, replace

			***************
			// Split: breakdowns (15 rollups) go to the running `breakdown_files' list,
			// the grand total (all 4 dims placeholder) goes straight to the separate
			// TOTALS accumulator - same two destinations as before.
			use ${cubeA_combined}, clear
			keep if !(gender == 99 & age_grp == 999 & pension_class == 999 & pension_type == 999)
			prost_tempfile rpt_temp
			save ${rpt_temp}, replace
			global breakdown_files = "${rpt_temp}"

			use ${cubeA_combined}, clear
			keep if (gender == 99 & age_grp == 999 & pension_class == 999 & pension_type == 999)
			prost_tempfile rpt_temp2
			save ${rpt_temp2}, replace
			global pension_total_files_list = "${pension_total_files_list} ${rpt_temp2}"
		} // end frame rptp
		frame drop rptp

		***************
		// Cube B (wage-inclusive): finest grain = wage_decile_ret gender age_grp
		// pension_class pension_type, if status!=99 & wage_decile_ret not missing.
		frame put `rptp_vars' if status != 99, into(rptp)
		frame rptp {
			gcollapse (sum) `sumvars' `avgparts'									///
							 avg_pension_sum=pension_benefit 						///
							 replacement_rate_sum=replacement_rate 				///
							 income_adequacy_sum=income_adequacy					///
							 db_years_early_sum=db_years_early						///
							 db_years_late_sum=db_years_late						///
							 average_wage_sum=average_wage							///
							 reference_wage_sum=reference_wage						///
					  (count) n_obs=year											///
					  if status != 99 & !missing(wage_decile_ret), by(wage_decile_ret gender age_grp pension_class pension_type)

			// CUBE TRICK (same technique as Cube A above): all 16 rollups computed via a
			// single combined gcollapse. wage_decile_ret is always real (never placeholder)
			// in this cube, so only gender/age_grp/pension_class/pension_type vary across
			// the 16 combinations - no separate grand total here, since Cube A already
			// provides the true non-wage-sliced grand total.

			local rollupB_1  = "wage_decile_ret"											// = pension_wage
			local rollupB_2  = "wage_decile_ret gender"									// = pension_wage_sex
			local rollupB_3  = "wage_decile_ret age_grp"									// = pension_wage_age
			local rollupB_4  = "wage_decile_ret pension_class"								// = pension_wage_class
			local rollupB_5  = "wage_decile_ret pension_type"								// = pension_wage_type
			local rollupB_6  = "wage_decile_ret gender age_grp"							// = pension_wage_sex_age
			local rollupB_7  = "wage_decile_ret gender pension_class"						// = pension_wage_sex_class
			local rollupB_8  = "wage_decile_ret gender pension_type"						// = pension_wage_sex_type
			local rollupB_9  = "wage_decile_ret age_grp pension_class"						// = pension_wage_age_class
			local rollupB_10 = "wage_decile_ret age_grp pension_type"						// = pension_wage_age_type
			local rollupB_11 = "wage_decile_ret pension_class pension_type"					// = pension_wage_class_type
			local rollupB_12 = "wage_decile_ret gender age_grp pension_class"				// = pension_wage_sex_age_class
			local rollupB_13 = "wage_decile_ret gender age_grp pension_type"				// = pension_wage_sex_age_type
			local rollupB_14 = "wage_decile_ret gender pension_class pension_type"			// = pension_wage_sex_class_type
			local rollupB_15 = "wage_decile_ret age_grp pension_class pension_type"			// = pension_wage_age_class_type
			local rollupB_16 = "wage_decile_ret gender age_grp pension_class pension_type"	// = pension_wage_sex_age_class_type

			// All rollups in memory: relabelled copies of the finest-grain table are stacked and collapsed once
			generate long _row = _n
			expand 16
			bysort _row: generate byte _c = _n
			forvalues r = 1/16 {
				if !strpos(" `rollupB_`r'' ", " gender ") replace gender = 99 if _c == `r'
				if !strpos(" `rollupB_`r'' ", " age_grp ") replace age_grp = 999 if _c == `r'
				if !strpos(" `rollupB_`r'' ", " pension_class ") replace pension_class = 999 if _c == `r'
				if !strpos(" `rollupB_`r'' ", " pension_type ") replace pension_type = 999 if _c == `r'
			}
			drop _row _c
			gcollapse (sum) ${sumvars_plus_sums}, by(wage_decile_ret gender age_grp pension_class pension_type)

			generate year = `yr'
			// Original: generate avg_pension       = avg_pension_sum / n_obs
			generate avg_pension       = _avg_pen_w / _avg_pen_n
			generate avg_lumpsum       = _avg_ls_w / _avg_ls_n
			order avg_lumpsum, after(avg_pension)
			// Original (the six lines): generate replacement_rate  = replacement_rate_sum / n_obs, and the same for
			// income_adequacy, db_years_early, db_years_late, average_wage and reference_wage
			foreach v in replacement_rate income_adequacy db_years_early db_years_late average_wage reference_wage {
				generate `v' = _avg_`v'_w / _avg_`v'_n
			}
			drop avg_pension_sum replacement_rate_sum income_adequacy_sum db_years_early_sum db_years_late_sum average_wage_sum reference_wage_sum n_obs `avgparts'

			prost_tempfile rpt_temp
			save ${rpt_temp}, replace
			global breakdown_files = "${breakdown_files} ${rpt_temp}"
		} // end frame rptp
		frame drop rptp

		global pension_breakdown_files_list = "${pension_breakdown_files_list} ${breakdown_files}"
		drop `avgparts'

		// Chart data (output_charts): compact aggregates of the pensioner stock, and the new retirees, of this year
		if ${output_charts} == 1 {
			frame put pension_class pension_type gender age wage_decile_ret pension_benefit gov_minpen_subsidy minimum_pension reference_wage weight startyear ///
				if status != 99 & died_flag != 1, into(chartf)
			frame chartf {
				quietly {
					generate double n          = weight
					generate double n_pay      = weight * (pension_benefit > 0 & !missing(pension_benefit))
					generate double ben_sum    = weight * pension_benefit if pension_benefit > 0 & !missing(pension_benefit)
					generate byte   has_sub    = (gov_minpen_subsidy > 0 & !missing(gov_minpen_subsidy))
					generate double sub_sum    = weight * gov_minpen_subsidy * has_sub
					generate double sub_n      = weight * has_sub
					generate double subpct_sum = weight * 100 * gov_minpen_subsidy / reference_wage if has_sub == 1 & reference_wage > 0 & !missing(reference_wage)
					generate double min_n      = weight * (minimum_pension == 1)
					generate byte   new_pension = (startyear >= ${startyear}) if !missing(startyear)		// 1 = awarded in the projection
					gcollapse (sum) n n_pay ben_sum sub_sum sub_n subpct_sum min_n, by(pension_class pension_type gender age wage_decile_ret new_pension)
					generate year = `yr'
					prost_tempfile chart_stock_`yr'
					save ${chart_stock_`yr'}, replace
				}
			}
			frame drop chartf
			global chart_stock_files = "${chart_stock_files} ${chart_stock_`yr'}"

			local jc_chartvars ""										// MOZ: job category of new retirees, when the run has one
			capture confirm variable job_cat
			if _rc == 0 local jc_chartvars "job_cat"
			frame put pension_class gender age_retired wage_decile_ret gets_lumpsum minimum_pension gov_minpen_subsidy pension_benefit los loa hire_year contrib_real_cum ///
				replacement_rate income_adequacy life_expectancy reference_wage average_wage weight `jc_chartvars' ///
				if status == 2 & startyear == `yr' & pension_type == 1, into(chartn)
			frame chartn {
				quietly generate year = `yr'
				prost_tempfile chart_newret_`yr'
				quietly save ${chart_newret_`yr'}, replace
			}
			frame drop chartn
			global chart_newret_files = "${chart_newret_files} ${chart_newret_`yr'}"
		}
end
