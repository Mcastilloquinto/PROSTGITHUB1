*===================================================================================================
* PROSTv2 engine module: blocks/insured_condition_db.do   [Marola, 7 Dec 2026]
* Purpose : Conservation of rights for the old-age pension of the DB scheme (eligibility.insured_condition of the
*           rules; nothing when the key is absent). Mexico, 1973 law: art. 182 (the rights last a quarter of the time
*           contributed after the last contribution, at least 12 months) and art. 183 (return after an absence: up to
*           3 years the earlier weeks count at once; 3 to 6 years after 26 new weeks; more than 6 years after 52).
*           A DB member keeps the right to the pension while insured:
*             - contributed this year, or stopped no longer ago than db_ic_share x service and at least
*               db_ic_min_months; and
*             - owes no new service after a return from a long absence (restored_after_return).
*           With kept_if_met_while_insured (db_ic_keep_met = 1) the right is kept for good once the age and the service
*           of the pension are met while insured: this year, or at any time since the last contribution, that is, the
*           earliest pension age of the scheme for the sex was reached before the months since the last contribution
*           passed the limit (age at the last contribution = age - months since then / 12; service unchanged since).
*           [Marola, 7 Dec 2026, correction] The first version kept the right only when the age had been reached at the
*           last contribution itself; a member who stopped before the age, reached it while still insured and whose
*           limit had passed by the base year lost the right, which the 1973 law does not do.
* Inputs  : dens (months contributed this year), los, age, gender, pension_class, db_pension_elig (from
*           prost_eligibility_db), db_min_service_req; settings db_ic_*, db_retage_*, db_retage_early_*
* Outputs : oa_idle_months  months since the last contribution at the end of the year (0 in a year with contributions)
*           oa_wait_months  months of new contributions still needed before the earlier service counts again
*           oa_acquired     1 = the right is kept for good
*           db_pension_elig set to 0 for DB members without the right
*           The counters are first set in setup/baseyear_affiliates.do (base file's run of months not worked); new
*           affiliates start without months since a contribution.
* Program : prost_db_insured_condition, called once a year right after prost_eligibility_db (run_model.do).
*===================================================================================================
capture program drop prost_db_insured_condition
program define prost_db_insured_condition
	if "${db_ic_on}" != "1" exit
	foreach g in db_ic_restore_y1 db_ic_restore_m1 db_ic_restore_y2 db_ic_restore_m2 {
		if "${`g'}" == "" global `g' = .
	}
	// Earliest pension age of the scheme, by sex (the early age when there is one)
	local ea_m = ${db_retage_male}
	local ea_f = ${db_retage_female}
	if "${db_retage_early_male}" != ""   & "${db_retage_early_male}" != "."   local ea_m = min(${db_retage_early_male}, `ea_m')
	if "${db_retage_early_female}" != "" & "${db_retage_early_female}" != "." local ea_f = min(${db_retage_early_female}, `ea_f')
	quietly {
		capture confirm variable oa_idle_months
		if _rc generate double oa_idle_months = .
		capture confirm variable oa_wait_months
		if _rc generate double oa_wait_months = 0
		capture confirm variable oa_acquired
		if _rc generate byte oa_acquired = 0
		replace oa_wait_months = 0 if missing(oa_wait_months)
		replace oa_acquired    = 0 if missing(oa_acquired)

		// Return after a long absence: the new service owed is set from the absence that ends this year (months since the
		// last contribution at the end of last year), then reduced by the months contributed this year
		replace oa_wait_months = ${db_ic_restore_m2} if dens > 0 & !missing(oa_idle_months) & oa_idle_months > ${db_ic_restore_y2} * 12
		replace oa_wait_months = max(oa_wait_months, ${db_ic_restore_m1}) if dens > 0 & !missing(oa_idle_months) ///
			& oa_idle_months > ${db_ic_restore_y1} * 12 & !(oa_idle_months > ${db_ic_restore_y2} * 12)
		replace oa_wait_months = max(oa_wait_months - dens, 0) if dens > 0
		replace oa_idle_months = cond(dens > 0, 0, cond(missing(oa_idle_months), 12, oa_idle_months + 12))

		// Insured this year
		tempvar ins met
		generate byte `ins' = (oa_idle_months <= max(${db_ic_share} * los, ${db_ic_min_months})) & oa_wait_months == 0

		// Kept for good: age and service met while insured this year, or at any time since the last contribution
		// (the earliest pension age reached within max(share x service, min months) of the last contribution)
		// [Marola, 7 Dec 2026, correction] Original condition, kept for reference (age reached at the last contribution only):
		//	replace `met' = dens == 0 & oa_wait_months == 0 & (los / 12) >= db_min_service_req & !missing(db_min_service_req)
		//		& ((gender == 1 & age - oa_idle_months / 12 >= `ea_m') | (gender == 2 & age - oa_idle_months / 12 >= `ea_f'))
		generate byte `met' = 0
		if "${db_ic_keep_met}" == "1" {
			tempvar win
			generate double `win' = max(${db_ic_share} * los, ${db_ic_min_months})
			replace `met' = dens == 0 & oa_wait_months == 0 & (los / 12) >= db_min_service_req & !missing(db_min_service_req) ///
				& ((gender == 1 & age >= `ea_m' & (`ea_m' - (age - oa_idle_months / 12)) * 12 <= `win') ///
				 | (gender == 2 & age >= `ea_f' & (`ea_f' - (age - oa_idle_months / 12)) * 12 <= `win'))
			replace oa_acquired = 1 if pension_class == 1 & ((db_pension_elig == 1 & `ins') | `met')
			drop `win'
		}

		// Log: DB members who meet the age and the service, and those of them without the right this year
		summarize weight if pension_class == 1 & db_pension_elig == 1, meanonly
		local n_elig = r(sum)
		summarize weight if pension_class == 1 & db_pension_elig == 1 & !`ins' & oa_acquired != 1, meanonly
		local n_lost = r(sum)
		noisily display as text "Insured condition: DB members with the age and service = " %12.0fc `n_elig' ///
			" | without the right (not insured) = " %12.0fc `n_lost'

		// No right: not insured and not kept for good
		replace db_pension_elig = 0 if pension_class == 1 & db_pension_elig == 1 & !`ins' & oa_acquired != 1
		drop `ins' `met'
	}
end
