*===================================================================================================
* PROSTv2 engine module: pens/mortality_and_survivors.do
* Purpose : Deaths of pensioners (random); block survivors for deceased old-age pensioners.
* Inputs  : mortality_database, db_surv_*
* Outputs : died_flag; tempfile surv_pen<year>; death-grant post
* Origin  : legacy engine lines 4659-4720, copied verbatim on 16 Nov 2026.
* Program : prost_mortality_and_survivors <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_mortality_and_survivors
program define prost_mortality_and_survivors
	args yr
		************************************************************************
		************************************************************************
		timer off 21
		timer on 22
		// Stage 2: Apply mortality rates

		// 	Merge in mortality data
		noisily display " "
		noisily display "Merging in mortality rates..."
		capture drop mortality
		// Cap merge year so projection years beyond data use the last available rates
		prost_join_mortality
		// Disability block on: mortality of disability pensioners x the scenario's multiplier (one number, or by sex and age)
		if "${dis_on}" == "1" prost_disabled_mortality

		// Sample probability of dying
		tempvar randnum_mortality
		generate `randnum_mortality' = runiform()
		
		// Assign mortality
		// New pensioners (startyear == this year) already faced this year's mortality as affiliates (Stage 2 of the affiliate loop)
		replace died_flag = 1 		if mortality > `randnum_mortality' & status != 99 & startyear < `yr'
		replace deathyear = `yr'	if died_flag == 1 // Record year died

		// Survivor pensions from the deaths of old-age pensioners (db_survivor_mode = 2), paid from next year
		if ${db_survivor_mode} == 2 {
			local has_surv_pen = 0
			preserve
				// (pensioners of the DB scheme here; DC pensioners whose annuity included survivor cover: stage 3, below)
				// (with the disability block on, the deaths of disability pensioners also leave survivors: docs/disability_proposal.md)
				local surv_types "1"
				if "${dis_on}" == "1" local surv_types "1, 2"
				keep if died_flag == 1 & inlist(pension_type, `surv_types') & pension_benefit > 0 & !missing(pension_benefit) & pension_class != 2
				if _N > 0 {
					generate double base_pension = pension_benefit
					keep gender age weight base_pension
					// Lump-sum death grant (surv_grant_flag): surv_grant_months x the deceased's monthly pension, paid this year
					if ${db_surv_grant_flag} == 1 & ${db_surv_grant_months} > 0 {
						quietly summarize base_pension [aweight = weight], meanonly
						post ${fin_grant} (`yr') (r(sum_w) * r(mean) * ${db_surv_grant_months})
					}
					// survivors.starts.after_pensioner_death: paid from the year after the death (1) or from the year of death (0)
					local lag = ${surv_start_pensioner}
					// Family settings for the death of a pensioner, when the scenario gives them (pensioner_deaths); else the general ones
					local p_claim = cond(missing(${db_survp_claim_rate}),   ${db_surv_claim_rate},   ${db_survp_claim_rate})
					local p_multi = cond(missing(${db_survp_multi_share}),  ${db_surv_multi_share},  ${db_survp_multi_share})
					local p_orph  = cond(missing(${db_survp_orphan_share}), ${db_surv_orphan_share}, ${db_survp_orphan_share})
					local p_par   = cond(missing(${db_survp_parent_rate}),  ${db_surv_parent_rate},  ${db_survp_parent_rate})
					prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim(`p_claim') multi(`p_multi') nrec(${db_surv_multi_n}) ///
						pct1(${db_surv_pct_single}) pctm(${db_surv_pct_multi}) pctchild(${db_surv_pct_child}) nchild(${db_surv_children}) ///
						cap(${db_surv_family_cap}) gap(${db_surv_spouse_gap}) childend(${db_surv_child_end_age}) ///
						studend(${db_surv_child_student_age}) studshare(${db_surv_student_share}) minage(${db_surv_spouse_min_age}) ///
						tempyears(${db_surv_spouse_temp_years}) ageshift(`lag') ///
						orphan(`p_orph') pctorphan(${db_surv_pct_orphan}) parent(`p_par') nparent(${db_surv_parents}) pctparent(${db_surv_pct_parent}) pargap(${db_surv_parent_gap})
					prost_tempfile surv_pen`yr'
					save ${surv_pen`yr'}
					local has_surv_pen = 1
				}
			restore
			// Survivors stage 3 (19 Nov 2026): deaths of DC old-age pensioners whose annuity was bought with survivor cover
			// (pensioner_cover). The shares of the DC scheme's block, the family settings for a pensioner's death; the
			// pensions are paid by the insurer (pension class 2)
			if "${dc_surv_pen_cover}" == "1" {
				prost_year_dc_survivors `yr'
				preserve
					keep if died_flag == 1 & pension_type == 1 & pension_class == 2 & pension_benefit > 0 & !missing(pension_benefit)
					if _N > 0 {
						generate double base_pension = pension_benefit
						keep gender age weight base_pension
						local lag = ${surv_start_pensioner}
						local p_claim = cond(missing(${db_survp_claim_rate}),   ${db_surv_claim_rate},   ${db_survp_claim_rate})
						local p_multi = cond(missing(${db_survp_multi_share}),  ${db_surv_multi_share},  ${db_survp_multi_share})
						local p_orph  = cond(missing(${db_survp_orphan_share}), ${db_surv_orphan_share}, ${db_survp_orphan_share})
						local p_par   = cond(missing(${db_survp_parent_rate}),  ${db_surv_parent_rate},  ${db_survp_parent_rate})
						prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim(`p_claim') multi(`p_multi') nrec(${db_surv_multi_n}) ///
							pct1(${dcs_surv_pct_single}) pctm(${dcs_surv_pct_multi}) pctchild(${dcs_surv_pct_child}) nchild(${db_surv_children}) ///
							cap(${dcs_surv_family_cap}) gap(${db_surv_spouse_gap}) childend(${dcs_surv_child_end_age}) ///
							studend(${dcs_surv_child_student_age}) studshare(${db_surv_student_share}) minage(${dcs_surv_spouse_min_age}) ///
							tempyears(${dcs_surv_spouse_temp_years}) ageshift(`lag') ///
							orphan(`p_orph') pctorphan(${dcs_surv_pct_orphan}) parent(`p_par') nparent(${db_surv_parents}) pctparent(${dcs_surv_pct_parent}) pargap(${db_surv_parent_gap})
						replace pension_class = 2
						replace dc_pension_benefit = pension_benefit
						replace db_pension_benefit = 0
						if `has_surv_pen' == 1 {
							append using ${surv_pen`yr'}
							save ${surv_pen`yr'}, replace
						}
						else {
							prost_tempfile surv_pen`yr'
							save ${surv_pen`yr'}
							local has_surv_pen = 1
						}
					}
				restore
			}
			if `has_surv_pen' == 1 & ${surv_start_pensioner} == 1 global surv_pen_pending "${surv_pen`yr'}"
			if `has_surv_pen' == 1 & ${surv_start_pensioner} == 0 {
				// Paid from the year of death: the survivor records join the stock now (they are not exposed to death this year)
				local n_before = _N
				append using ${surv_pen`yr'}
				replace pension_age_award     = age             if missing(pension_benefit_award) & status != 99
				replace pension_benefit_award = pension_benefit if missing(pension_benefit_award) & status != 99
				summarize pensioner_id, meanonly
				replace pensioner_id = r(max) + (_n - `n_before') if missing(pensioner_id)
				replace died_flag = 0 if missing(died_flag)
			}
		}
		
		// Housekeeping for dead people (the last benefit is kept for diagnostics)
		replace pension_benefit_last = pension_benefit if died_flag == 1
		replace pension_end_year     = `yr'            if died_flag == 1
		replace pension_end_reason   = 1               if died_flag == 1
		replace db_pension_benefit 	= . if died_flag == 1
		replace dc_pension_benefit 	= . if died_flag == 1
		replace pension_benefit 	= . if died_flag == 1
		replace age_died = age 		    if died_flag == 1
end
