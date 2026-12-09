*===================================================================================================
* PROSTv2 engine module: report/affiliate_inyear.do
* Purpose : Yearly affiliate aggregates (totals and 15 roll-ups) and the contribution side of the financing report.
* Inputs  : affiliate dataset
* Outputs : reporting tempfiles; post fin_aff
* Origin  : legacy engine lines 4022-4269, copied verbatim on 16 Nov 2026.
* Program : prost_affiliate_inyear <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_affiliate_inyear
program define prost_affiliate_inyear
	args yr
		************************************************************************
		************************************************************************
		timer off 16
		timer on 17
		//	Stage 13 - In-year reporting
		// MOZ: financing report - contributors and their annual wage bill (pay_periods payments a year). No contributions
		// after contrib_stop_service years of service (none if the policy column is empty)
		quietly {
			tempvar _cm _wb _cwb
			generate double `_cm' = dens
			if !missing(${db_contrib_stop_service}) replace `_cm' = max(min(dens, 12 * ${db_contrib_stop_service} - (los - dens)), 0)
			generate double `_wb'  = weight * wage * dens  * ${db_pay_periods} / 12 if dens > 0 & !missing(wage)
			generate double `_cwb' = weight * wage * `_cm' * ${db_pay_periods} / 12 if `_cm' > 0 & !missing(wage)
			// OPTION [Marola, 6 Dec 2026], off unless the rules have a second pillar (blocks/second_tier.do): the first pillar
			// takes its rates on the wage inside its own floor and ceiling
			prost_second_tier_wage_bill `_cwb' `_cm'
			// Chart data: contributions of each member over the projection, in startyear prices (employee + legal employer rate)
			capture confirm variable contrib_real_cum
			if _rc generate double contrib_real_cum = 0
			replace contrib_real_cum = 0 if missing(contrib_real_cum)
			local _yp = min(`yr', ${db_policy_max_year})
			replace contrib_real_cum = contrib_real_cum + wage * `_cm' * ${db_pay_periods} / 12 * (${db_contribution_rate_ee_`_yp'} + ${db_contribution_rate_er_`_yp'}) / 100 / ${pidx_`yr'} if `_cm' > 0 & !missing(wage)
			summarize weight if dens > 0, meanonly
			global fin_n = r(sum)
			summarize `_wb', meanonly
			global fin_wb = r(sum)
			summarize `_cwb', meanonly
			global fin_cwb = r(sum)
			drop `_cm' `_wb' `_cwb'
		}
		post ${fin_aff} (`yr') (${fin_n}) (${fin_wb}) (${fin_cwb})
		// 	Because each year's dataset is dropped once we move to the next, reporting is
		//	collected as we go: the finest-grain breakdown (age x gender x wage_decile x
		//	dens) is computed once, and the 15 coarser breakdowns + the grand total are
		//	derived from it (see CUBE TRICK below) instead of re-scanning the full
		//	person-level dataset 16 times. Each year's results are saved to their own
		//	tempfiles and only combined into `inyear_affiliate_reporting_tot'/
		//	`inyear_affiliate_reporting' once, after the main loop ends - instead of
		//	re-reading/appending/re-saving the whole growing reporting file every year.

		// Generate status totals
		capture drop  retired
		capture drop  disabled
		capture drop  widowed
		capture drop  deceased
		capture drop  num_new_affiliates
		capture drop  num_exiters
		capture drop  num_reentrants
		capture drop  num_affiliates
		capture drop  num_contributors
		capture drop  num_inactive
		capture drop  target_employment_rate
		capture drop  target_turnover_rate
		capture drop  population_total

		generate retired     		= weight * (status == 2)
		generate disabled    		= weight * (status == 3)
		generate widowed     		= weight * (status == 4)
		generate deceased    		= weight * (status == 99)
		generate num_new_affiliates = weight * new_affiliate



		***************
		// More detailed aggregates for these states, as they are not persistent.
		// Step 1: pre-generate indicators (gcollapse takes variable names, not expressions).
		// num_contributors/num_inactive are expressed as a share of the year (dens/12)
		// rather than a 0/1 flag, so they read as "average number of affiliates
		// contributing" once summed.
		tempvar _alive _contrib _inactive
		generate `_alive'    = (status != 99)
		generate `_contrib'  = (dens / 12)        * (status != 99)
		generate `_inactive' = ((12 - dens) / 12) * (status != 99)

		// Step 2-3: totals by id. There is one row per id, so the id-level totals are the row's own values
		// (collapsing by id and joining back is only needed if an id has several rows).
		capture gisid id
		if _rc == 0 {
			generate double num_exiters      = exiter
			generate double num_reentrants   = reentrant
			generate double num_affiliates   = `_alive'
			generate double num_contributors = `_contrib'
			generate double num_inactive     = `_inactive'
		}
		else {
			// Step 2: collapse to id-level totals in a single pass
			preserve
				gcollapse (sum) num_exiters=exiter     ///
								num_reentrants=reentrant  ///
								num_affiliates=`_alive'   ///
								num_contributors=`_contrib' ///
								num_inactive=`_inactive'  ///
						  , by(id)
				prost_tempfile id_agg_yr
				save ${id_agg_yr}, replace
			restore

			// Step 3: join back onto the full dataset (one row per id this year)
			join num_exiters num_reentrants num_affiliates num_contributors num_inactive, from(${id_agg_yr}) by(id) keep(1 3) nogenerate
		}

		// Step 4: apply weights and scaling
		// Note: no /12 here - there is only one row per id this year (not 12), and
		// num_contributors/num_inactive are already fraction-of-year scaled above.
		replace num_exiters      = weight * num_exiters
		replace num_reentrants   = weight * num_reentrants
		replace num_affiliates   = weight * num_affiliates
		replace num_contributors = weight * num_contributors
		replace num_inactive     = weight * num_inactive

		***************
		// Report on targets
		generate target_employment_rate = 100 * ${target_emp_rate}
		generate target_turnover_rate	= ${turnover_target}

		// Join in the total population data
		capture drop pop
		capture drop working_age
		capture drop population_total
		capture drop working_age_total
		join pop working_age, from(${population_db_total}) by(year) keep(1 3) nogenerate	// ftools version of merge [faster]
		rename pop population_total
		rename working_age working_age_total



		// Reporting locals
		// Note: `sumvars' uses the samplesize=weight rename, valid only for the
		// FIRST (finest-grain) gcollapse below, where `weight' still exists as its
		// own variable. `sumvars_rollup' is the post-rename equivalent (the
		// variable is already called `samplesize' in `finest_grain_yr'), used for
		// every subsequent rollup.
		local sumvars  		= "num_new_affiliates num_exiters num_reentrants num_affiliates num_contributors num_inactive retired disabled widowed deceased samplesize=weight"
		local sumvars_rollup = "num_new_affiliates num_exiters num_reentrants num_affiliates num_contributors num_inactive retired disabled widowed deceased samplesize"
		local meanvars 		= "los loa wage contribution_density"
		local var_order		= "year age gender wage_decile dens samplesize num_affiliates num_contributors num_inactive num_new_affiliates num_exiters num_reentrants retired disabled widowed deceased los loa wage contribution_density"


		***************
		// Compute the finest-grain breakdown (age x gender x wage_decile x dens) ONCE.
		// Carries sums of `meanvars' (renamed *_sum) plus a row count (n_obs) and an
		// age*n_obs helper (age_sum, for the grand total's avg_age), so every coarser
		// breakdown can recover the correct (unweighted, per-person) mean via sum/n_obs -
		// mathematically identical to computing `collapse (mean)' directly.
		// Note: done in a frame holding only the variables used (no preserve/restore of the whole dataset).
		frame put age gender wage_decile dens id weight num_new_affiliates num_exiters num_reentrants num_affiliates num_contributors num_inactive ///
			retired disabled widowed deceased los loa wage contribution_density population_total working_age_total ///
			target_employment_rate target_turnover_rate, into(rptf)
		frame rptf {
			gcollapse (sum) `sumvars' 									///
							 los_sum=los loa_sum=loa 						///
							 wage_sum=wage cod_sum=contribution_density	///
					  (count) n_obs=id										///
					  (mean)  population_total working_age_total 			///
							  target_employment_rate target_turnover_rate	///
					  , by(age gender wage_decile dens)
			generate double age_sum = age * n_obs

			local sumvars_plus_helpers = "`sumvars_rollup' los_sum loa_sum wage_sum cod_sum age_sum n_obs"

			// CUBE TRICK: all 15 rollups + the grand total computed via a SINGLE combined
			// gcollapse instead of 16 separate gcollapse+save cycles. Each rollup's
			// not-included dimensions are relabeled to the usual 99/999 placeholder before
			// stacking all 16 relabeled copies (15 rollups + the grand total, which is just
			// the "every dim placeholder" 16th combination) into one dataset; a single
			// gcollapse by (age gender wage_decile dens) then recovers every rollup's
			// numbers at once, since no two rollups (or the grand total) share the same
			// real-vs-placeholder pattern, so their rows can never collide in the final
			// grouped result.

			local rollup_1  = "age gender wage_decile dens"	// age, decile, gender, and contribution status
			local rollup_2  = "gender wage_decile age"			// age, gender, and wage decile
			local rollup_3  = "age wage_decile dens"			// decile, age, and contribution status
			local rollup_4  = "gender age dens"				// age, gender, and contribution status
			local rollup_5  = "gender wage_decile dens"		// decile, gender, and contribution status
			local rollup_6  = "age wage_decile"				// decile and age
			local rollup_7  = "gender age"						// age and gender
			local rollup_8  = "age dens"						// age and contribution density
			local rollup_9  = "gender wage_decile"				// decile and gender
			local rollup_10 = "wage_decile dens"				// decile and contribution status
			local rollup_11 = "gender dens"					// gender and contribution status
			local rollup_12 = "age"								// age
			local rollup_13 = "wage_decile"						// decile
			local rollup_14 = "gender"							// gender totals
			local rollup_15 = "dens"							// contribution status

			// All rollups and the grand total in memory: relabelled copies of the finest-grain table are stacked and collapsed once
			generate long _row = _n
			expand 16
			bysort _row: generate byte _c = _n
			forvalues r = 1/15 {
				if !strpos(" `rollup_`r'' ", " age ") replace age = 999 if _c == `r'
				if !strpos(" `rollup_`r'' ", " gender ") replace gender = 99 if _c == `r'
				if !strpos(" `rollup_`r'' ", " wage_decile ") replace wage_decile = 99 if _c == `r'
				if !strpos(" `rollup_`r'' ", " dens ") replace dens = 99 if _c == `r'
			}
			replace age = 999 if _c == 16
			replace gender = 99 if _c == 16
			replace wage_decile = 99 if _c == 16
			replace dens = 99 if _c == 16
			drop _row _c
			gcollapse (sum) `sumvars_plus_helpers' (mean) population_total working_age_total target_employment_rate target_turnover_rate, by(age gender wage_decile dens)

			generate year = `yr'
			generate avg_age              = age_sum / n_obs
			generate los                  = los_sum / n_obs
			generate loa                  = loa_sum / n_obs
			generate wage                 = wage_sum / n_obs
			generate contribution_density = cod_sum / n_obs
			// "Employment rate": Share of affiliates who are working
			generate employment_rate 	= 100 * num_contributors / num_affiliates
			// Share of people changing roles each year: (exiters + reentrants) / affiliates
			generate turnover_rate 	= 100 * (num_exiters + num_reentrants) / (num_affiliates * 12)
			drop los_sum loa_sum wage_sum cod_sum age_sum n_obs

			prost_tempfile cube_combined
			save ${cube_combined}, replace

			***************
			// Split the combined cube back into the two separate products the rest
			// of the pipeline expects: the 15-rollup BREAKDOWNS file (no avg_age,
			// matching the original per-rollup output exactly) and the single-row
			// grand TOTAL file (with avg_age) - same two destinations as before.
			use ${cube_combined}, clear
			keep if !(age == 999 & gender == 99 & wage_decile == 99 & dens == 99)
			drop avg_age
			order `var_order'
			prost_tempfile rpt_temp
			save ${rpt_temp}, replace
			global breakdown_files_list = "${breakdown_files_list} ${rpt_temp}"

			use ${cube_combined}, clear
			keep if (age == 999 & gender == 99 & wage_decile == 99 & dens == 99)
			order year age gender wage_decile dens  							///
			samplesize num_affiliates num_contributors num_inactive 			///
			num_new_affiliates num_exiters num_reentrants  						///
			retired disabled widowed deceased  									///
			avg_age los loa wage contribution_density 							///
			population_total working_age_total 							 		///
			target_employment_rate employment_rate								///
			target_turnover_rate turnover_rate
			prost_tempfile rpt_temp2
			save ${rpt_temp2}, replace
			global total_files_list = "${total_files_list} ${rpt_temp2}"
		} // end frame rptf
		frame drop rptf
				


		
		************************************************************************
end
