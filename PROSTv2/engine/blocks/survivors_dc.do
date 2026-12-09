*===================================================================================================
* PROSTv2 engine module: blocks/survivors_dc.do
* Purpose : Survivors of members of a funded DC scheme who die in service (Mexico, LSS 1997: Invalidity and Life
*           Insurance). Survivors stages 2c and 2d, 19 Nov 2026 (docs/open_questions.md, section H).
*           The same structure as the DB scheme (blocks/survivors_of_active_members.do): the rule table has the same
*           layout (dc_survivor.csv), the families come from the same program (prost_survivors) with the scenario's
*           family settings, and the covered test uses the same record of months since the last contribution.
*           Differences of the scheme:
*             base   = rate x the second reference wage (last N weeks, blocks/reference_wage_weeks.do), at least the
*                      guaranteed pension of the deceased's age and service (dc_pension_minpen; H13);
*             paid by an insurer from a capital sum: capital = sum over the family's records of pension x 12 x the
*                      annuity factor of the DC scheme (life annuity at the survivor's age; temporary annuity to the
*                      end age for children and temporary spouses), at the DC annuity rates of the year;
*             IMSS pays the capital sum less the deceased's account (art. 159), reported in the year of death;
*             an account above the capital sum raises the family's pensions (default) or is paid as a lump sum (H14);
*             when no pension is due (not covered, or no family), the heirs receive the account (art. 302, H9);
*             premium: a share of the contributory wages of all contributors, revenue of the insurance.
*           Expected values: a death gives each family with its probability (prost_survivors weights), so for each
*           deceased d with weight W: P = probability that a pension is due (claim rate + parents' rate), capital of
*           a family C = (sum of the records' weight x capital) / (W x P), account A:
*             IMSS: W x P x max(C - A, 0); excess: W x P x max(A - C, 0); heirs: W x (1 - P) x A.
*           The survivor pensions themselves join the pension stock as pension class 2 (DC) and type 3, so they are
*           in the pensioner reports; the capital sums, premium and lump sums are the siv_* columns of Financing.csv
*           (report/financing.do; user decision of 19 Nov 2026). The pensions are spend_survivor_insurer there.
*           Not covered here: deaths of DC pensioners (survivor cover bought with the annuity, stage 3).
* Programs: prost_load_dc_survivors       once: rule table into globals; report postfile
*           prost_year_dc_survivors <yr>  rule values of the year
*           prost_survivors_active_dc <yr> deaths in service of DC members, premium, financing
*           prost_dc_capital               capital sum of survivor records (also used by the unit test)
*===================================================================================================
capture program drop prost_load_dc_survivors
program define prost_load_dc_survivors
	if "${dc_survivor_mode}" != "2" exit
	import delimited using "${paramdir}/dc_survivor.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
	foreach v of global surv_sheet_vars {
		capture confirm variable `v'
		if _rc generate double `v' = .
	}
	quietly summarize year, meanonly
	global dcs_max_year = r(max)
	global dcs_min_year = r(min)
	quietly levelsof year, local(ys)
	foreach y of local ys {
		foreach v of global surv_sheet_vars {
			quietly summarize `v' if year == `y', meanonly
			global dcs_`v'_`y' = r(mean)
		}
		// Blank = rule not applied (the defaults of the DB loader, load/rules_db.do)
		if missing(${dcs_surv_pct_child_`y'})         global dcs_surv_pct_child_`y' = -1
		if missing(${dcs_surv_family_cap_`y'})        global dcs_surv_family_cap_`y' = ${surv_no_cap}
		if missing(${dcs_surv_spouse_min_age_`y'})    global dcs_surv_spouse_min_age_`y' = 0
		if missing(${dcs_surv_spouse_temp_years_`y'}) global dcs_surv_spouse_temp_years_`y' = 0
		if missing(${dcs_surv_child_student_age_`y'}) global dcs_surv_child_student_age_`y' = ${dcs_surv_child_end_age_`y'}
		if missing(${dcs_surv_pct_orphan_`y'})        global dcs_surv_pct_orphan_`y' = -1
		if missing(${dcs_surv_pct_parent_`y'})        global dcs_surv_pct_parent_`y' = 0
	}
	global fin_siv __prost_fin_siv
	prost_tempfile fin_siv_file
	postfile ${fin_siv} int year double(premium deaths_dc covered_dc capital_sums imss_cost excess_raised excess_lump heirs_lump new_pensions_annual) using ${fin_siv_file}, replace
	noisily display as text "Survivors of DC members: deaths in service (stages 2c-2d)"
	// Stage 3: life expectancy keyed for a spouse (age and sex of the spouse), for the survivor cover of annuities
	if "${dc_surv_pen_cover}" == "1" {
		preserve
			use ${life_expect_database}, clear
			rename (age gender life_expectancy) (_sp_age _sp_gender _sp_le)
			prost_tempfile life_expect_spouse_db
			save ${life_expect_spouse_db}, replace
		restore
		noisily display as text "Survivors of DC pensioners: the annuity is bought with survivor cover (stage 3)"
	}
	else noisily display as text "Survivors of DC pensioners: no cover (pensioner_cover not in the rules)"
end

capture program drop prost_year_dc_survivors
program define prost_year_dc_survivors
	args yr
	local y = min(max(`yr', ${dcs_min_year}), ${dcs_max_year})
	foreach v of global surv_sheet_vars {
		global dcs_`v' = ${dcs_`v'_`y'}
	}
end

*	Capital sum of survivor records in memory: capital = pension_benefit x 12 x annuity factor.
*	Needs gender age pension_benefit surv_end_age surv_end_year startyear and the globals dc_nominal_rate,
*	dc_pension_growth, dc_af_spread (blocks/funded_dc.do) and life_expect_database. Creates dc_capital.
capture program drop prost_dc_capital
program define prost_dc_capital
	quietly {
		tempvar ym n
		capture drop life_expectancy
		generate int `ym' = min(startyear, ${lifeexpect_max_year})
		rename `ym' year_merge
		join life_expectancy, from(${life_expect_database}) by(year_merge age gender) keep(1 3) nogenerate
		drop year_merge
		// Years paid: to the end age (children), to the end year (temporary spouses), else for life
		generate double `n' = life_expectancy
		replace `n' = max(surv_end_age - age, 0)       if !missing(surv_end_age)
		replace `n' = max(surv_end_year - startyear, 0) if !missing(surv_end_year)
		capture drop dc_capital
		generate double dc_capital = pension_benefit * 12 * (1 - ((1 + ${dc_pension_growth}) / (1 + ${dc_nominal_rate}))^(`n')) / ${dc_af_spread}
		drop life_expectancy
	}
end

capture program drop prost_survivors_active_dc
program define prost_survivors_active_dc
	args yr
	if "${dc_survivor_mode}" != "2" exit
	prost_year_dc_survivors `yr'
	quietly {
		// Premium of the insurance: a share of the contributory wages of all contributors (months x monthly wage)
		tempvar cw
		generate double `cw' = cond(pension_class == 2, avg_dc_covered_wage, avg_db_covered_wage) * dens if dens > 0 & status != 99
		summarize `cw' [aweight = weight], meanonly
		local premium = r(sum_w) * r(mean) * ${dc_surv_premium}
		if missing(`premium') local premium = 0
		drop `cw'
	}
	local has_dc_surv = 0
	local n_dead = 0
	local n_cov = 0
	local cap_all = 0
	local imss = 0
	local ex_raise = 0
	local ex_lump = 0
	local heirs = 0
	local pens = 0
	preserve
		quietly {
			keep if status == 99 & deathyear == `yr' & pension_class == 2
			summarize weight, meanonly
			local n_dead = r(sum)
			if _N > 0 {
				// Covered: the minimum service, and within the conservation of rights (the record kept by the DB block)
				generate byte dc_cov = (los / 12 >= ${dcs_surv_min_service} - ${dis_eps}) & !missing(rw2_avg)
				if !missing(${dcs_surv_keep_share}) replace dc_cov = 0 if surv_idle_months > max(${dcs_surv_keep_share} * los, ${dcs_surv_keep_min_months}) | surv_wait_months > 0
				// Heirs of the deceased who are not covered receive the account (art. 302)
				summarize iacc [aweight = weight] if dc_cov == 0, meanonly
				if r(N) > 0 & ${dc_surv_heirs} == 1 local heirs = r(sum_w) * r(mean)
				keep if dc_cov == 1
				summarize weight, meanonly
				local n_cov = r(sum)
			}
			if _N > 0 {
				// Base: rate x the last-N-weeks wage, at least the guaranteed pension (H13)
				generate double base_pension = ${dc_surv_rate} * rw2_avg
				if ${dc_surv_floor} == 1 replace base_pension = max(base_pension, dc_pension_minpen) if !missing(dc_pension_minpen)
				generate long dc_dead = _n
				generate double dead_w = weight
				generate double dead_iacc = cond(missing(iacc), 0, iacc)
				// Probability that a pension is due (claim rate + parents' rate; other values from the age of older_deaths)
				// [Marola, 8 Dec 2026] CHANGE: times survivor_behaviour.dc_in_service_factor (fdc; 1 when absent), here and in
				// the claim and parents' rates given to prost_survivors below. Original lines:
				//	generate double dead_p = ${db_surv_claim_rate} + ${db_surv_parent_rate}
				//	replace dead_p = `o_claim' + `o_par' if age >= ${db_survo_from_age}
				local fdc = 1
				if "${dcs_surv_factor}" != "" & "${dcs_surv_factor}" != "." local fdc = ${dcs_surv_factor}
				// (with fdc = 1 the rates are passed as read, so that results are the same as before to the last digit)
				local c_claim "${db_surv_claim_rate}"
				local c_par   "${db_surv_parent_rate}"
				if `fdc' != 1 {
					local c_claim = `fdc' * ${db_surv_claim_rate}
					local c_par   = `fdc' * ${db_surv_parent_rate}
				}
				generate double dead_p = `c_claim' + `c_par'
				if !missing(${db_survo_from_age}) {
					local o_claim = cond(missing(${db_survo_claim_rate}), ${db_surv_claim_rate}, ${db_survo_claim_rate})
					local o_par   = cond(missing(${db_survo_parent_rate}), ${db_surv_parent_rate}, ${db_survo_parent_rate})
					replace dead_p = `fdc' * (`o_claim' + `o_par') if age >= ${db_survo_from_age}
				}
				replace dead_p = min(dead_p, 1)
				// Heirs of covered deceased who leave no pension (art. 302)
				summarize dead_iacc [aweight = weight], meanonly
				generate double _h = weight * (1 - dead_p) * dead_iacc
				summarize _h, meanonly
				if ${dc_surv_heirs} == 1 local heirs = `heirs' + r(sum)
				drop _h
				keep gender age weight base_pension dc_dead dead_w dead_iacc dead_p
				local lag = ${surv_start_active}
				local kv "dc_dead dead_w dead_iacc dead_p"
				tempfile dead young
				save `dead'
				local have_young = 0
				if !missing(${db_survo_from_age}) keep if age < ${db_survo_from_age}
				if _N > 0 {
					// [Marola, 8 Dec 2026] CHANGE: claim(`c_claim') and parent(`c_par'), the rates times fdc. Original:
					// claim(${db_surv_claim_rate}) ... parent(${db_surv_parent_rate})
					prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim(`c_claim') multi(${db_surv_multi_share}) nrec(${db_surv_multi_n}) ///
						pct1(${dcs_surv_pct_single}) pctm(${dcs_surv_pct_multi}) pctchild(${dcs_surv_pct_child}) nchild(${db_surv_children}) ///
						cap(${dcs_surv_family_cap}) gap(${db_surv_spouse_gap}) childend(${dcs_surv_child_end_age}) ///
						studend(${dcs_surv_child_student_age}) studshare(${db_surv_student_share}) minage(${dcs_surv_spouse_min_age}) ///
						tempyears(${dcs_surv_spouse_temp_years}) ageshift(`lag') ///
						orphan(${db_surv_orphan_share}) pctorphan(${dcs_surv_pct_orphan}) parent(`c_par') nparent(${db_surv_parents}) pctparent(${dcs_surv_pct_parent}) pargap(${db_surv_parent_gap}) ///
						keepvars(`kv')
					save `young'
					local have_young = 1
				}
				if !missing(${db_survo_from_age}) {
					use `dead', clear
					keep if age >= ${db_survo_from_age}
					if _N > 0 {
						local o_claim = cond(missing(${db_survo_claim_rate}),   ${db_surv_claim_rate},   ${db_survo_claim_rate})
						local o_multi = cond(missing(${db_survo_multi_share}),  ${db_surv_multi_share},  ${db_survo_multi_share})
						local o_orph  = cond(missing(${db_survo_orphan_share}), ${db_surv_orphan_share}, ${db_survo_orphan_share})
						local o_par   = cond(missing(${db_survo_parent_rate}),  ${db_surv_parent_rate},  ${db_survo_parent_rate})
						// [Marola, 8 Dec 2026] CHANGE: the claim and parents' rates of older deaths times fdc (were o_claim, o_par as read)
						if `fdc' != 1 {
							local o_claim = `fdc' * `o_claim'
							local o_par   = `fdc' * `o_par'
						}
						prost_survivors, year(`=`yr' + `lag'') start(`=`yr' + `lag'') claim(`o_claim') multi(`o_multi') nrec(${db_surv_multi_n}) ///
							pct1(${dcs_surv_pct_single}) pctm(${dcs_surv_pct_multi}) pctchild(${dcs_surv_pct_child}) nchild(${db_surv_children}) ///
							cap(${dcs_surv_family_cap}) gap(${db_surv_spouse_gap}) childend(${dcs_surv_child_end_age}) ///
							studend(${dcs_surv_child_student_age}) studshare(${db_surv_student_share}) minage(${dcs_surv_spouse_min_age}) ///
							tempyears(${dcs_surv_spouse_temp_years}) ageshift(`lag') ///
							orphan(`o_orph') pctorphan(${dcs_surv_pct_orphan}) parent(`o_par') nparent(${db_surv_parents}) pctparent(${dcs_surv_pct_parent}) pargap(${db_surv_parent_gap}) ///
							keepvars(`kv')
						if `have_young' append using `young'
						local have_young = 1
					}
					else if `have_young' use `young', clear
				}
				if `have_young' & _N > 0 {
					// Capital sum of each record, then by family (deceased)
					prost_dc_capital
					bysort dc_dead: egen double _cap_d = total(weight * dc_capital)
					generate double _fam_cap = _cap_d / (dead_w * dead_p)			// capital of one family
					generate double _ratio = cond(_fam_cap > 0, dead_iacc / _fam_cap, 0)
					bysort dc_dead: generate byte _first = (_n == 1)
					summarize _cap_d if _first, meanonly
					local cap_all = r(sum)
					generate double _imss = dead_w * dead_p * max(_fam_cap - dead_iacc, 0) if _first
					summarize _imss, meanonly
					local imss = r(sum)
					generate double _ex = dead_w * dead_p * max(dead_iacc - _fam_cap, 0) if _first
					summarize _ex, meanonly
					if ${dc_surv_excess} == 1 {
						local ex_raise = r(sum)
						// The account above the capital sum buys higher pensions for the whole family (H14 default)
						replace pension_benefit = pension_benefit * _ratio if _ratio > 1
					}
					else local ex_lump = r(sum)
					generate double _pa = weight * pension_benefit * 12
					summarize _pa, meanonly
					local pens = r(sum)
					drop _cap_d _fam_cap _ratio _first _imss _ex _pa dc_capital dc_dead dead_w dead_iacc dead_p
					// Pensions of the DC scheme, paid by the insurer
					replace pension_class = 2
					replace dc_pension_benefit = pension_benefit
					replace db_pension_benefit = 0
					// Join the survivor records of the year (DB deaths in service) or start the file
					if "${has_surv_act_`yr'}" == "1" {
						append using ${surv_act`yr'}
						save ${surv_act`yr'}, replace
					}
					else {
						prost_tempfile surv_act`yr'
						save ${surv_act`yr'}
						global has_surv_act_`yr' = 1
					}
					local has_dc_surv = 1
				}
			}
		}
	restore
	post ${fin_siv} (`yr') (`premium') (`n_dead') (`n_cov') (`cap_all') (`imss') (`ex_raise') (`ex_lump') (`heirs') (`pens')
	noisily display as text "Survivors of DC members `yr': deaths = " %10.0fc `n_dead' " | covered = " %10.0fc `n_cov' ///
		" | capital sums = " %16.0fc `cap_all' " | IMSS (capital less account) = " %16.0fc `imss' " | heirs = " %16.0fc `heirs'
end

*	Stage 3 (19 Nov 2026): survivor cover bought with the annuity (pensioner_cover: bought_with_annuity; LSS 1997
*	art. 159 IV). The account pays for the annuity and for the pension of the spouse who outlives the pensioner,
*	so the annuity factor is raised by the expected value of that reversionary pension:
*	  load = claim rate at a pensioner's death x spouse share x max(a(LE spouse) - a(min(LE pensioner, LE spouse)), 0)
*	  a(n) = (1 - ((1 + g) / (1 + i))^n) / (i - g), the DC annuity formula of the year (blocks/funded_dc.do)
*	The spouse is the opposite sex, spouse_age_gap years younger than a man (older than a woman), as in the family
*	settings. Joint lives are approximated with life expectancies (annuities certain), not a joint-life table;
*	children are not covered at a pensioner's death (the Mexican family settings for pensioner deaths have none).
*	Called by blocks/funded_dc.do after the annuity factors and before the annuity. Creates dc_surv_load.
capture program drop prost_dc_annuity_cover
program define prost_dc_annuity_cover
	if "${dc_surv_pen_cover}" != "1" exit
	args yr
	prost_year_dc_survivors `yr'
	quietly {
		// One variable per drop: a drop of several fails as a whole when one of them does not exist
		foreach v in _sp_age _sp_gender _sp_le dc_surv_load year_merge {
			capture drop `v'
		}
		generate int _sp_age = cond(gender == 1, age - ${db_surv_spouse_gap}, age + ${db_surv_spouse_gap})
		generate byte _sp_gender = 3 - gender
		generate int year_merge = min(year, ${lifeexpect_max_year})
		join _sp_le, from(${life_expect_spouse_db}) by(year_merge _sp_age _sp_gender) keep(1 3) nogenerate
		drop year_merge
		local p = cond(missing(${db_survp_claim_rate}), ${db_surv_claim_rate}, ${db_survp_claim_rate})
		local q = ((1 + ${dc_pension_growth}) / (1 + ${dc_nominal_rate}))
		generate double dc_surv_load = `p' * ${dcs_surv_pct_single} * ///
			max((1 - `q'^_sp_le) / ${dc_af_spread} - (1 - `q'^min(life_expectancy, _sp_le)) / ${dc_af_spread}, 0) if pension_class == 2 & !missing(_sp_le)
		replace dc_surv_load = 0 if missing(dc_surv_load)
		replace dc_annuity_factor      = dc_annuity_factor      + dc_surv_load
		replace dc_annuity_factor_next = dc_annuity_factor_next + dc_surv_load
		drop _sp_age _sp_gender _sp_le
	}
end
