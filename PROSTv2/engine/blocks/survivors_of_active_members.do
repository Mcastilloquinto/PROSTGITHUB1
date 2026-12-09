*===================================================================================================
* PROSTv2 engine module: blocks/survivors_of_active_members.do
* Purpose : Block survivors: pensions for the survivors of active members who die with the minimum service.
* Inputs  : db_surv_*, deceased affiliates
* Outputs : tempfile surv_act<year>; death-grant post
* Origin  : legacy engine lines 2968-3029, copied verbatim on 16 Nov 2026.
* Program : prost_survivors_active <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_survivors_active
program define prost_survivors_active
	args yr
		************************************************************************
		************************************************************************
		timer off 10
		timer on 11
		//	Stage 6 - Determine mortality
		
// 		// 	Merge in mortality data  
// 		noisily display " "
// 		noisily display "Merging in mortality rates..."
// 		capture drop mortality
// 		join mortality, from(`mortality_database') by(gender age year) keep(1 3) nogenerate	// ftools version of merge [faster]
//		
// 		// Dead people don't have a mortality rate
// 		replace mortality = . if status == 99
//		
// 		// Sample probability of dying
// 		tempvar randnum_mortality
// 		generate `randnum_mortality' = runiform()
//		
// 		// Assign mortality randomly
// 		replace status = 99 if mortality > runiform() // Status 99 means dead
		
		// MOZ: survivor pensions from the deaths of active members with the minimum service (db_survivor_mode = 2).
		// The pension the shares apply to is the one accrued at death (reference wage x replacement rate for the service).
		global has_surv_act_`yr' = 0
		// Conservation of rights (active_member_condition.insured_within): months since the person last contributed.
		// 0 in a year with contributions, otherwise 12 more each year. The starting value is the run of months not worked
		// in the base data (set in setup/baseyear_affiliates.do); new affiliates start at 0.
		if ${db_survivor_mode} == 2 {
			if !missing(${db_surv_keep_share}) {
				capture confirm variable surv_idle_months
				if _rc {
					generate surv_idle_months = cond(dens > 0, 0, cond(missing(spell_length), 12, spell_length + 12))
					generate surv_wait_months = 0
				}
				else {
					// Return after a long absence (restored_after_return): months of new contributions still needed before
					// the earlier service counts again. Set from the absence that ends this year, then reduced by the months
					// worked this year. With no such rule the two thresholds are missing and nothing is set.
					replace surv_wait_months = 0 if missing(surv_wait_months)
					replace surv_wait_months = ${db_surv_restore_m2} if dens > 0 & !missing(surv_idle_months) & surv_idle_months > ${db_surv_restore_y2} * 12
					replace surv_wait_months = max(surv_wait_months, ${db_surv_restore_m1}) if dens > 0 & !missing(surv_idle_months) & surv_idle_months > ${db_surv_restore_y1} * 12 & !(surv_idle_months > ${db_surv_restore_y2} * 12)
					replace surv_wait_months = max(surv_wait_months - dens, 0) if dens > 0
					replace surv_idle_months = cond(dens > 0, 0, cond(missing(surv_idle_months), 12, surv_idle_months + 12))
				}
			}
		}
		if ${db_survivor_mode} == 2 {
			preserve
				// Log: deaths of the year among the members of the DB scheme, and how many are still covered
				if !missing(${db_surv_keep_share}) {
					quietly summarize weight if status == 99 & !missing(mortality) & pension_class == 1, meanonly
					local n_dead = r(sum)
					quietly summarize weight if status == 99 & !missing(mortality) & pension_class == 1 & dens > 0, meanonly
					local n_contrib = r(sum)
					quietly summarize weight if status == 99 & !missing(mortality) & pension_class == 1 & !(surv_idle_months > max(${db_surv_keep_share} * los, ${db_surv_keep_min_months}) | surv_wait_months > 0), meanonly
					noisily display as text "Survivors `yr': deaths of DB members = " %10.0fc `n_dead' " | contributing this year = " %10.0fc `n_contrib' " | within the conservation of rights = " %10.0fc r(sum)
				}
				// Not covered: out of the system for longer than the conservation period, or back from a long absence without
				// the new contributions that restore the earlier service
				if !missing(${db_surv_keep_share}) drop if surv_idle_months > max(${db_surv_keep_share} * los, ${db_surv_keep_min_months}) | surv_wait_months > 0
				keep if status == 99 & !missing(mortality) & pension_class == 1 & !missing(reference_wage, db_standard_rate) & (${surv_active_min_service} == 0 | (los / 12) >= cond(missing(${db_surv_min_service}), db_min_service_req, ${db_surv_min_service}))	// survivors.active_member_condition: none, the scheme's minimum service, or the block's own
				if _N > 0 {
					generate double base_pension = reference_wage * min(db_standard_rate + db_late_bonus * max(los / 12 - db_min_service_req, 0), db_accrual_max)
					// Two-part pension: plus the flat component for the service at death (no early or late adjustment)
					if "${db_flat_on}" == "1" {
						tempvar flat_dead
						prost_flat_part `flat_dead' "(los / 12)" "0" "0" "0"
						replace base_pension = base_pension + `flat_dead'
					}
					keep gender age weight base_pension
					// Lump-sum death grant (surv_grant_flag): surv_grant_months x the monthly pension accrued at death, paid this year
					if ${db_surv_grant_flag} == 1 & ${db_surv_grant_months} > 0 {
						quietly summarize base_pension [aweight = weight], meanonly
						post ${fin_grant} (`yr') (r(sum_w) * r(mean) * ${db_surv_grant_months})
					}
					// survivors.starts.after_active_member_death: paid from the year of death (0) or from the year after (1)
					local lag = ${surv_start_active}
					// Family settings by age of the deceased (survivor_behaviour.older_deaths): the same for everybody, or other
					// settings from an age (older people rarely leave children). The two groups are built separately.
					if missing(${db_survo_from_age}) {
						prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim(${db_surv_claim_rate}) multi(${db_surv_multi_share}) nrec(${db_surv_multi_n}) ///
							pct1(${db_surv_pct_single}) pctm(${db_surv_pct_multi}) pctchild(${db_surv_pct_child}) nchild(${db_surv_children}) ///
							cap(${db_surv_family_cap}) gap(${db_surv_spouse_gap}) childend(${db_surv_child_end_age}) ///
							studend(${db_surv_child_student_age}) studshare(${db_surv_student_share}) minage(${db_surv_spouse_min_age}) ///
							tempyears(${db_surv_spouse_temp_years}) ageshift(`lag') ///
							orphan(${db_surv_orphan_share}) pctorphan(${db_surv_pct_orphan}) parent(${db_surv_parent_rate}) nparent(${db_surv_parents}) pctparent(${db_surv_pct_parent}) pargap(${db_surv_parent_gap})
					}
					else {
						tempfile dead young
						save `dead'
						local have_young = 0
						keep if age < ${db_survo_from_age}
						if _N > 0 {
							prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim(${db_surv_claim_rate}) multi(${db_surv_multi_share}) nrec(${db_surv_multi_n}) ///
								pct1(${db_surv_pct_single}) pctm(${db_surv_pct_multi}) pctchild(${db_surv_pct_child}) nchild(${db_surv_children}) ///
								cap(${db_surv_family_cap}) gap(${db_surv_spouse_gap}) childend(${db_surv_child_end_age}) ///
								studend(${db_surv_child_student_age}) studshare(${db_surv_student_share}) minage(${db_surv_spouse_min_age}) ///
								tempyears(${db_surv_spouse_temp_years}) ageshift(`lag') ///
								orphan(${db_surv_orphan_share}) pctorphan(${db_surv_pct_orphan}) parent(${db_surv_parent_rate}) nparent(${db_surv_parents}) pctparent(${db_surv_pct_parent}) pargap(${db_surv_parent_gap})
							save `young'
							local have_young = 1
						}
						use `dead', clear
						keep if age >= ${db_survo_from_age}
						if _N > 0 {
							local o_claim = cond(missing(${db_survo_claim_rate}),   ${db_surv_claim_rate},   ${db_survo_claim_rate})
							local o_multi = cond(missing(${db_survo_multi_share}),  ${db_surv_multi_share},  ${db_survo_multi_share})
							local o_orph  = cond(missing(${db_survo_orphan_share}), ${db_surv_orphan_share}, ${db_survo_orphan_share})
							local o_par   = cond(missing(${db_survo_parent_rate}),  ${db_surv_parent_rate},  ${db_survo_parent_rate})
							prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim(`o_claim') multi(`o_multi') nrec(${db_surv_multi_n}) ///
								pct1(${db_surv_pct_single}) pctm(${db_surv_pct_multi}) pctchild(${db_surv_pct_child}) nchild(${db_surv_children}) ///
								cap(${db_surv_family_cap}) gap(${db_surv_spouse_gap}) childend(${db_surv_child_end_age}) ///
								studend(${db_surv_child_student_age}) studshare(${db_surv_student_share}) minage(${db_surv_spouse_min_age}) ///
								tempyears(${db_surv_spouse_temp_years}) ageshift(`lag') ///
								orphan(`o_orph') pctorphan(${db_surv_pct_orphan}) parent(`o_par') nparent(${db_surv_parents}) pctparent(${db_surv_pct_parent}) pargap(${db_surv_parent_gap})
							if `have_young' append using `young'
						}
						else use `young', clear
					}
					prost_tempfile surv_act`yr'
					save ${surv_act`yr'}
					global has_surv_act_`yr' = 1
				}
			restore
		}

		// Housekeeping for when people die
		replace deathyear = `yr'	 	if status == 99 & !missing(mortality)	// Record year died
		replace wage_at_death = wage 	if status == 99 & !missing(mortality)
		replace wage = . 			 	if status == 99
		replace db_pension_benefit = 0  if status == 99                         // Stop paying pension
		replace dc_pension_benefit = 0  if status == 99                         // Stop paying pension
		replace dens               = 0  if status == 99                         // Not contributing
end
