*===================================================================================================
* PROSTv2 engine module: setup/pensioners_in_affiliates.do   [Marola, 7 Dec 2026]
* Purpose : Take out of the base-year affiliates the people who are most likely already old-age pensioners of the DB
*           scheme (scenario key data.pensioners_in_affiliate_file).
*
* WHY
*   The base-year affiliates and the base-year pensioners usually come from two separate registers. If the affiliate
*   register is not cleaned of people who already receive a pension, those people are in the model twice: once in the
*   pensioner stock (they are paid a pension from the first year) and once as affiliates who already meet the age and
*   the service of the DB old-age pension, so the model retires them again in the first projection years. Mexico, IMSS,
*   1973 law: in the 2020 affiliate microdata the members aged 60-65 with no contribution in the year and 500 weeks or
*   more are about as many as the old-age pensioners of the same ages (685 against 719 thousand). The two files have
*   no common key, so the people cannot be matched one by one: the option removes a number of people per cell.
*
* OPTION OFF (default: key absent, or share = 0)
*   Nothing happens. The affiliate file is used as it is, and every result is the same as before this module existed.
*   Use it when the affiliate file has no pensioners in it (the register is cleaned) or when this is not known.
*
* OPTION ON (share > 0)
*   In the base year, in each cell of age x sex:
*     1. Candidates: DB members (pension_class 1), alive, with no contribution in the base year (dens == 0), who already
*        meet the conditions of the DB old-age pension with the rules of the first projection year (the normal age
*        with the minimum service, or an early-retirement route), and who could have claimed the pension at some point:
*          - they met the conditions when they stopped contributing (age then = age - months since the last
*            contribution / 12), or
*          - they stopped earlier but, with the conservation-of-rights rule (eligibility.insured_condition), they still
*            had the right when they reached the age; without that rule, everyone who meets the conditions could claim.
*        People who lost the right before they could claim are never removed: they cannot be pensioners.
*     2. Pensioners: old-age pensions (pension_type 1) of the DB scheme (pension_class 1) in the base-year pensioner file,
*        same age (base year) and sex.
*     3. Removed = the smaller of (candidates) and (share x pensioners), whole records. share is the part of the
*        pensioners assumed to be still in the affiliate file: 1 = all of them.
*     4. Who is removed first: the candidates who have been able to claim for the longest time (years since they first
*        met the conditions while having the right); ties at random.
*   The removed records are dropped from the affiliates. Nothing is added to the pensioners (they are already there).
*   Contributors do not change (only people with no contribution are removed). The number of affiliates falls, so the
*   base-year employment rate (start of labour_market.target_ramp when it starts from the base year) rises.
*   Not handled: pensioners who work and contribute (they are active in the affiliate file and are not removed).
*   Output: <outdir>\1_PROSTv2-<scenario>-Base-pensioners-in-affiliate-file.csv (age, sex, candidates, pensioners,
*   removed, candidates left; weighted people).
*
* [Marola, 8 Dec 2026] NEW: CAP ON THE ELIGIBLE (key max_eligible_file, optional)
*   File with columns age (base-year age), gender, max_eligible (people). After step 3, in each cell of the file:
*     eligible = DB members, alive, who meet the old-age conditions at their age of the first projection year (age + 1)
*                and have kept the right (the same test as for the candidates), contributors or not, not removed;
*     excess   = eligible - max_eligible, if positive;
*     further candidates are removed, in the order of step 4, while the cumulative weight is below the excess.
*   The cap can only remove candidates: if the eligible contributors alone pass max_eligible, the cell stays above it
*   (shown in the table). With share = 0 only the cap applies. The table gets four more columns: eligible (before the
*   cap), max_eligible, removed_cap, eligible_left. Without the file nothing changes.
* [Marola, 8 Dec 2026] NEW: max_eligible_by (setting pia_max_by). age (default): the cap of each cell, as above.
*   sex_total: for each sex the total excess over the cells of the file, max(sum eligible - sum max_eligible, 0), is
*   shared among the cells above their own cap in proportion to their excess, and removed in the same order. Use it
*   when the file gives the right total but the model has the eligible at other ages (Mexico, run v6: men 479,200
*   eligible against a cap of 479,202, but younger, so the cap by age removed 45,600 of them).
*
* Inputs  : affiliate data in memory (age, gender, pension_class, dens, los, spell_length, reference_wage, weight,
*           status); tempfile pensioners_database (age, gender, pension_type, pension_class, weight if presampled);
*           settings pia_share, startyear, db_policy_max_year, db_accrual_max_year, db_retage_*_<year>,
*           db_thresh_<b>_<year>, db_min_service_req_<b>_<year>, early-route tables, db_ic_*
* Outputs : fewer affiliate records; the csv above
* Programs: prost_pensioners_in_affiliates   called by setup/baseyear_affiliates.do right after the base-year data are
*                                            loaded and grown, before any total of the affiliates is computed
*           prost_pia_rules                  rules of the first projection year (ages, minimum service, routes)
*           prost_pia_remove                 candidates, order and removal (unit-tested on its own)
*===================================================================================================
capture program drop prost_pensioners_in_affiliates
program define prost_pensioners_in_affiliates
	// [Marola, 8 Dec 2026] CHANGE: the option also runs with share 0 when a max_eligible_file is given
	// Original lines:
	//	if "${pia_share}" == "" | "${pia_share}" == "." exit
	//	if ${pia_share} <= 0 exit
	if "${pia_share}" == "" | "${pia_share}" == "." global pia_share = 0
	if ${pia_share} <= 0 & "${pia_max_file}" == "" exit

	// Old-age DB pensioners of the base year by age and sex (weighted when the file was presampled)
	preserve
		use ${pensioners_database}, clear
		foreach v in age gender pension_type pension_class {
			capture confirm variable `v'
			if _rc {
				display as error "data.pensioners_in_affiliate_file: the pensioner file has no variable `v'"
				exit 111
			}
		}
		keep if pension_type == 1 & pension_class == 1
		capture confirm variable weight
		if ${presampled} == 1 & !_rc generate double pia_w = weight
		else generate double pia_w = 1
		gcollapse (sum) pia_pensioners = pia_w, by(age gender)
		prost_tempfile pia_pens
		save ${pia_pens}, replace
	restore

	// Rules of the first projection year: normal ages, minimum service of each person, early routes
	capture confirm variable db_min_service_req
	if !_rc {
		display as error "prost_pensioners_in_affiliates must run before db_min_service_req is created"
		exit 110
	}
	prost_pia_rules

	// [Marola, 8 Dec 2026] NEW: cap on the eligible by base-year age (max_eligible_file)
	local pia_max ""
	if "${pia_max_file}" != "" {
		preserve
			cd "${indir}"
			import delimited "${pia_max_file}", clear
			foreach v in age gender max_eligible {
				capture confirm numeric variable `v'
				if _rc {
					display as error "data.pensioners_in_affiliate_file.max_eligible_file: no numeric column `v' in ${pia_max_file}"
					exit 111
				}
			}
			keep age gender max_eligible
			isid age gender
			prost_tempfile pia_maxf
			save ${pia_maxf}, replace
		restore
		local pia_max "${pia_maxf}"
	}

	prost_pia_remove "${pia_pens}" "`pia_max'"

	// Table of the option
	preserve
		use ${pia_table}, clear
		quietly export delimited using "${outdir}\1_PROSTv2-${simname}-Base-pensioners-in-affiliate-file.csv", replace
	restore
	drop db_min_service_req
end

* Rules of the first projection year, read the same way as in blocks/year_params_db.do: normal retirement ages
* (globals pia_age_m, pia_age_f), the minimum service of each person's wage band (variable db_min_service_req, years)
* and the early-retirement routes in force (prost_year_early_routes)
capture program drop prost_pia_rules
program define prost_pia_rules
	local yp = min(${startyear}, ${db_policy_max_year})
	global pia_age_m = ${db_retage_male_`yp'}
	global pia_age_f = ${db_retage_female_`yp'}
	local ya = min(${startyear}, ${db_accrual_max_year})
	local nb = ${db_policy_nbrackets_`ya'}
	quietly generate double db_min_service_req = .
	mata: pia_thr  = J(1, `nb', .)
	mata: pia_vals = J(`nb', 1, .)
	forvalues b = 1/`nb' {
		mata: pia_thr[`b']     = ${db_thresh_`b'_`ya'} * ${db_thr_scale}
		mata: pia_vals[`b', 1] = ${db_min_service_req_`b'_`ya'}
	}
	mata: assign_brackets("reference_wage", "db_min_service_req", pia_thr, pia_vals)
	mata: mata drop pia_thr pia_vals
	prost_year_early_routes ${startyear}
end

*	prost_pia_remove <file of pensioners by age and sex (variables age gender pia_pensioners)> [<file of the cap (age gender
*	max_eligible)>]
*	Reads: the affiliate data in memory with db_min_service_req (years); globals pia_share, pia_age_m, pia_age_f,
*	db_n_routes and db_rt_*, db_ic_on, db_ic_share, db_ic_min_months. Drops the removed records and keeps the order of
*	the others. Writes the table by age and sex to the tempfile ${pia_table}.
*	[Marola, 8 Dec 2026] CHANGE: second argument (optional), the cap on the eligible. Original lines: args pensfile;
*	tempvar svc base_ok Ae idle age_stop ya cand T u negya cum rem one
capture program drop prost_pia_remove
program define prost_pia_remove
	args pensfile maxfile
	quietly {
		generate long pia_order = _n
		tempvar svc base_ok Ae idle age_stop ya cand T u negya cum rem one elig excess cum2 rem2 eleft
		generate double `svc' = los / 12
		generate byte `base_ok' = pension_class == 1 & !missing(db_min_service_req) & `svc' >= db_min_service_req

		// Earliest age at which the person can claim with the service he has: the normal age with the minimum service,
		// or the age of an early route that he meets (0 for a route with no age condition)
		generate double `Ae' = .
		replace `Ae' = ${pia_age_m} if `base_ok' & gender == 1
		replace `Ae' = ${pia_age_f} if `base_ok' & gender == 2
		if "${db_n_routes}" != "" {
			forvalues r = 1/${db_n_routes} {
				local grp ""
				if ${db_rt_grp_`r'} != 0 {
					capture confirm variable elig_group
					if _rc continue
					local grp "& elig_group == ${db_rt_grp_`r'}"
				}
				forvalues g = 1/2 {
					local s : word `g' of m f
					local A ${db_rt_age`s'_`r'}
					local S ${db_rt_svc`s'_`r'}
					if `A' == 999 continue
					local own ""
					if "`S'" != "." local own "& `svc' >= `S'"
					replace `Ae' = min(`Ae', `A') if gender == `g' & `base_ok' `own' `grp'
				}
			}
		}

		// Months since the last contribution (the base file's run of months not worked) and age at that time
		generate double `idle' = cond(dens > 0, 0, cond(missing(spell_length), 0, spell_length))
		generate double `age_stop' = age - `idle' / 12

		// Years during which the person could have claimed: since the last contribution if the conditions were met then;
		// otherwise since the earliest age, if the right was still there at that age (conservation of rights) or if
		// there is no conservation rule; missing if the right was lost before the age (cannot be a pensioner)
		generate double `ya' = .
		replace `ya' = `idle' / 12 if !missing(`Ae') & `age_stop' >= `Ae'
		if "${db_ic_on}" == "1" {
			replace `ya' = age - `Ae' if !missing(`Ae') & `age_stop' < `Ae' ///
				& (`Ae' - `age_stop') * 12 <= max(${db_ic_share} * los, ${db_ic_min_months})
		}
		else replace `ya' = age - `Ae' if !missing(`Ae') & `age_stop' < `Ae'

		// Candidates: DB, alive, no contribution in the base year, meet the conditions now, could have claimed
		local alive ""
		capture confirm variable status
		if !_rc local alive "& status == 1"
		generate byte `cand' = pension_class == 1 & dens == 0 & !missing(`Ae') & age >= `Ae' & !missing(`ya') `alive'

		// Pensioners of the same age and sex; target = share x pensioners
		merge m:1 age gender using "`pensfile'", keep(1 3) nogenerate keepusing(pia_pensioners)
		replace pia_pensioners = 0 if missing(pia_pensioners)
		generate double `T' = ${pia_share} * pia_pensioners
		// [Marola, 8 Dec 2026] NEW: the cap of the cell (merged here, before the sort that sets the order of removal)
		if "`maxfile'" != "" merge m:1 age gender using "`maxfile'", keep(1 3) nogenerate keepusing(max_eligible)

		// Order within the cell: longest able to claim first, ties at random; remove while the cumulative weight
		// (each record counted at its middle) is below the target
		generate double `u' = runiform() if `cand'
		generate double `negya' = -`ya' if `cand'
		sort age gender `cand' `negya' `u' pia_order
		generate double `cum' = .
		by age gender: replace `cum' = sum(weight * `cand')
		generate byte `rem' = `cand' & (`cum' - weight / 2 < `T')

		// [Marola, 8 Dec 2026] NEW: cap on the eligible (second argument). Eligible = DB, alive, meet the conditions at
		// the age of the first projection year and kept the right (same test as the candidates, contributors included).
		// While the eligible not removed are above max_eligible, further candidates are removed in the same order.
		generate byte `rem2' = 0
		if "`maxfile'" != "" {
			generate byte `elig' = pension_class == 1 & !missing(`Ae') & age + 1 >= `Ae' & !missing(`ya') `alive'
			by age gender: generate double `eleft' = sum(weight * `elig' * !`rem')
			by age gender: replace `eleft' = `eleft'[_N]
			generate double `excess' = max(`eleft' - max_eligible, 0) if !missing(max_eligible)
			replace `excess' = 0 if missing(`excess')
			// [Marola, 8 Dec 2026] NEW: cap on the total by sex (max_eligible_by: sex_total, setting pia_max_by). For
			// each sex, over the cells of the file: total excess = max(eligible - cap, 0), shared among the cells above
			// their own cap in proportion to their excess. The cells' ages only say where to remove; a cell below its cap
			// does not offset another unless the totals do. Same order of removal as by age. Default (age): unchanged.
			if "${pia_max_by}" == "sex_total" {
				tempvar first
				tempname te tm tx
				by age gender: generate byte `first' = _n == 1 & !missing(max_eligible)
				levelsof gender if `first', local(pia_genders)
				foreach g of local pia_genders {
					summarize `eleft' if `first' & gender == `g', meanonly
					scalar `te' = r(sum)
					summarize max_eligible if `first' & gender == `g', meanonly
					scalar `tm' = r(sum)
					summarize `excess' if `first' & gender == `g', meanonly
					scalar `tx' = r(sum)
					if scalar(`tx') > 0 replace `excess' = `excess' * max(scalar(`te') - scalar(`tm'), 0) / scalar(`tx') if gender == `g'
				}
				drop `first'
			}
			generate double `cum2' = .
			by age gender: replace `cum2' = sum(weight * `cand' * !`rem')
			replace `rem2' = `cand' & !`rem' & (`cum2' - weight / 2 < `excess')
		}

		// Table by age and sex, and log
		preserve
			generate double cand_w = weight * `cand'
			generate double removed_w = weight * `rem'
			// [Marola, 8 Dec 2026] CHANGE: with the cap, four more columns. Original lines: the gcollapse and the keep
			// below without the cap's variables, and order age gender candidates pensioners removed candidates_left
			if "`maxfile'" != "" {
				generate double elig_w = weight * `elig' * !`rem'
				generate double removed_cap_w = weight * `rem2'
				gcollapse (sum) candidates = cand_w removed = removed_w eligible = elig_w removed_cap = removed_cap_w ///
					(max) pensioners = pia_pensioners max_eligible, by(age gender)
				keep if candidates > 0 | pensioners > 0 | !missing(max_eligible)
				generate double candidates_left = candidates - removed - removed_cap
				generate double eligible_left = eligible - removed_cap
				order age gender candidates pensioners removed candidates_left eligible max_eligible removed_cap eligible_left
			}
			else {
				gcollapse (sum) candidates = cand_w removed = removed_w (max) pensioners = pia_pensioners, by(age gender)
				keep if candidates > 0 | pensioners > 0
				generate double candidates_left = candidates - removed
				order age gender candidates pensioners removed candidates_left
			}
			sort gender age
			summarize candidates, meanonly
			local n_c = r(sum)
			summarize removed, meanonly
			local n_r = r(sum)
			summarize pensioners if candidates > 0, meanonly
			local n_p = r(sum)
			if "`maxfile'" != "" {
				summarize removed_cap, meanonly
				local n_rc = r(sum)
				summarize eligible if !missing(max_eligible), meanonly
				local n_e = r(sum)
				summarize max_eligible, meanonly
				local n_m = r(sum)
				summarize eligible_left if !missing(max_eligible), meanonly
				local n_el = r(sum)
			}
			prost_tempfile pia_table
			save ${pia_table}, replace
		restore
		noisily display as text "Pensioners in the affiliate file (share ${pia_share}): candidates = " %12.0fc `n_c' ///
			" | pensioners of their ages = " %12.0fc `n_p' " | removed = " %12.0fc `n_r'
		if "`maxfile'" != "" {
			// [Marola, 8 Dec 2026] CHANGE: the log names the mode of the cap. Original line: as below with "Cap on the eligible (${pia_max_file}), ages in the file"
			local pia_by "${pia_max_by}"
			if "`pia_by'" == "" local pia_by "age"
			noisily display as text "Cap on the eligible (${pia_max_file}, by `pia_by'), ages in the file: eligible = " %12.0fc `n_e' ///
				" | cap = " %12.0fc `n_m' " | removed = " %12.0fc `n_rc' " | eligible left = " %12.0fc `n_el'
		}

		// [Marola, 8 Dec 2026] CHANGE: also drops the records removed by the cap, and its variables. Original lines:
		//	drop if `rem'
		//	sort pia_order
		//	drop pia_order pia_pensioners `svc' `base_ok' `Ae' `idle' `age_stop' `ya' `cand' `T' `u' `negya' `cum' `rem'
		drop if `rem' | `rem2'
		sort pia_order
		drop pia_order pia_pensioners `svc' `base_ok' `Ae' `idle' `age_stop' `ya' `cand' `T' `u' `negya' `cum' `rem' `rem2'
		if "`maxfile'" != "" drop max_eligible `elig' `eleft' `excess' `cum2'
	}
end
