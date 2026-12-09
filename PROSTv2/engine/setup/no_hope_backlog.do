*===================================================================================================
* PROSTv2 engine module: setup/no_hope_backlog.do   [Marola, 8 Dec 2026]
* Purpose : Take out of the base-year affiliates the members who could no longer get a pension before the first
*           projection year (scenario key data.no_hope_backlog: remove).
*
* WHY
*   The engine sends out, with a lump sum where the rules give one and no pension, every member who is past the oldest
*   age of claim (too_old_to_retire) or, with retirement.leave_if_no_hope_of_pension, whose missing service is more
*   than the months left to that age. In later years these are the members who cross the line during the year. In the
*   first projection year they are also everyone who had crossed it before the base year and is still in the
*   affiliate file: a one-off backlog that is not a flow of that year. Mexico, run v3: 254 thousand lump sums in 2025
*   against 91 thousand in 2026 (IMSS: 83,223 pensions denied in 2021, the route by which members without the
*   service take their balance). In the data these members have usually taken their balance already (the affiliate
*   register is not cleaned) or will never claim.
*
* OPTION OFF (default: key absent, or keep)
*   Nothing happens.
*
* OPTION ON (remove)
*   In the base year, with the rules of the first projection year:
*     service missing = max(12 x minimum service of the person's scheme - los, 0) months (DB: the minimum service of the
*                       person's wage band; DC: the minimum service of the DC scheme);
*     taken out       = alive, service missing > 0, and age >= too_old_to_retire, or (when leave_if_no_hope_of_pension is
*                       on) service missing > (too_old_to_retire - age) x 12 months: the test of sim/retirement.do with
*                       the base-year age and service, so these members would leave in the first year whatever they
*                       contribute in it.
*   [Marola, 8 Dec 2026] With retirement.claim_without_service.after_oldest_age: keep (cws_keep), members past the
*   oldest age stay affiliated in the projection, so only the leave_if_no_hope_of_pension test can apply (and it does
*   not with claim_without_service on): nobody is taken out.
*   Contributors and non-contributors alike (the engine sends both out). Their balances leave the model with them
*   (shown in the table). Row order of the others does not change; no random number is drawn.
*   Output: <outdir>\1_PROSTv2-<scenario>-Base-no-hope-backlog.csv (age, sex, scheme class, removed, of them
*   contributors, account balances; weighted).
*
* Inputs  : affiliate data in memory (age, gender, pension_class, los, dens, reference_wage, iacc, weight, status);
*           settings nohope_backlog, retire_no_hope, startyear, db_policy_max_year, db_too_old_to_retire_<year>,
*           has_dc, dc_policy_max_year, dc_min_service_req_<year>; prost_pia_rules (setup/pensioners_in_affiliates.do)
*           for the DB minimum service by wage band
* Program : prost_no_hope_backlog   called by setup/baseyear_affiliates.do after prost_pensioners_in_affiliates
*===================================================================================================
capture program drop prost_no_hope_backlog
program define prost_no_hope_backlog
	if "${nohope_backlog}" != "1" exit

	// Rules of the first projection year: oldest age of claim, DB minimum service by wage band, DC minimum service
	local yp = min(${startyear}, ${db_policy_max_year})
	local too_old = ${db_too_old_to_retire_`yp'}
	capture confirm variable db_min_service_req
	if !_rc {
		display as error "prost_no_hope_backlog must run before db_min_service_req is created"
		exit 110
	}
	prost_pia_rules
	local dcreq = .
	if "${has_dc}" == "1" {
		local yd = min(${startyear}, ${dc_policy_max_year})
		local dcreq = ${dc_min_service_req_`yd'}
	}
	quietly {
		tempvar req gap out
		generate double `req' = cond(pension_class == 1, db_min_service_req, `dcreq')
		generate double `gap' = max(12 * `req' - los, 0) if !missing(`req')
		local alive ""
		capture confirm variable status
		if !_rc local alive "& status == 1"
		local nohope "0"
		// [Marola, 8 Dec 2026] CHANGE: with retirement.claim_without_service the engine does not apply the no-hope exit, so
		// only the members past the oldest age are a backlog. Original line:
		//	if "${retire_no_hope}" == "1" local nohope "`gap' > (`too_old' - age) * 12"
		if "${retire_no_hope}" == "1" & "${cws_on}" != "1" local nohope "`gap' > (`too_old' - age) * 12"
		// [Marola, 8 Dec 2026] CHANGE: with retirement.claim_without_service.after_oldest_age: keep (cws_keep) the members
		// past the oldest age stay affiliated in the projection, so they are not a backlog either. Original line:
		//	generate byte `out' = !missing(`gap') & `gap' > 0 & (age >= `too_old' | `nohope') `alive'
		local pastold "age >= `too_old'"
		if "${cws_on}" == "1" & "${cws_keep}" == "1" local pastold "0"
		generate byte `out' = !missing(`gap') & `gap' > 0 & (`pastold' | `nohope') `alive'

		// Table by age, sex and scheme class, and log
		preserve
			keep if `out'
			generate double removed = weight
			generate double removed_contributors = weight * (dens > 0 & !missing(dens))
			generate double removed_balances = weight * cond(missing(iacc), 0, iacc)
			if _N > 0 gcollapse (sum) removed removed_contributors removed_balances, by(age gender pension_class)
			else keep age gender pension_class removed removed_contributors removed_balances
			sort pension_class gender age
			summarize removed, meanonly
			local n_r = r(sum)
			summarize removed_contributors, meanonly
			local n_c = r(sum)
			summarize removed_balances, meanonly
			local n_b = r(sum)
			quietly export delimited using "${outdir}\1_PROSTv2-${simname}-Base-no-hope-backlog.csv", replace
		restore
		noisily display as text "Backlog without a pension taken out of the base year (data.no_hope_backlog, oldest age " `too_old' "): " ///
			%12.0fc `n_r' " members (" %10.0fc `n_c' " contributing) | account balances " %16.0fc `n_b'

		drop if `out'
		drop `req' `gap' `out' db_min_service_req
	}
end
