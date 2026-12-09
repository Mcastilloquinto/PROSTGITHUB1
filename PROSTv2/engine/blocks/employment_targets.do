*===================================================================================================
* PROSTv2 engine module: blocks/employment_targets.do
* Purpose : Employment targets by group (labour_market.targets_by_group): one anchor multiplier per group of sex
*           and/or age group, each matching the target of its group, instead of one multiplier for everybody.
* Origin  : option C of Marola (10 Nov 2026: with one multiplier the contributors aged 60+ in Mexico went from 0.5
*           million in the base year to 2.6 million in 2025, against 841 thousand at IMSS in December 2024) and the
*           split by sex discussed on 18 Nov 2026; folded into PROSTv2 on 24 Nov 2026.
* File    : csv in the input folder, columns year, emp_rate (share of the year worked, 0-1) and, optionally, gender
*           (1/2) and age_grp (first age of the group). An age below the first group or above the last one uses that
*           group; a year without rows keeps the values of the last year that has them (the first year's before it).
*           Groups with no row keep the overall target of the assumptions file. With this file the target_ramp of
*           the scenario is not applied (the file gives the path).
* Program : prost_anchor_groups <year> (Stage 5, replaces the single anchor search when the file is given)
*===================================================================================================
capture program drop prost_anchor_groups
program define prost_anchor_groups
	args yr
	if "${tgrp_db}" == "" {
		preserve
			cd "${indir}"
			import delimited using "${lm_group_file}", clear varnames(1)
			capture confirm variable gender
			if _rc generate byte gender = 0
			capture confirm variable age_grp
			if _rc generate int age_grp = 0
			keep year gender age_grp emp_rate
			rename (year gender age_grp emp_rate) (tgrp_year tgrp_sex tgrp_age tgrp_rate)
			isid tgrp_year tgrp_sex tgrp_age
			quietly levelsof tgrp_age, local(ages)
			quietly levelsof tgrp_year, local(years)
			quietly summarize tgrp_sex, meanonly
			global tgrp_by_sex = (r(max) > 0)
			global tgrp_ages "`ages'"
			global tgrp_years "`years'"
			prost_tempfile tgrp_db
			save ${tgrp_db}
		restore
		noisily display as text "Employment targets by group from ${lm_group_file}: ages ${tgrp_ages}; by sex = ${tgrp_by_sex}"
	}
	// Year of the file, sex and age group of each row
	local ty : word 1 of ${tgrp_years}
	foreach y of global tgrp_years {
		if `y' <= `yr' local ty = `y'
	}
	quietly {
		capture drop tgrp_year tgrp_sex tgrp_age
		generate int tgrp_year = `ty'
		generate byte tgrp_sex = cond(${tgrp_by_sex}, gender, 0)
		local a1 : word 1 of ${tgrp_ages}
		generate int tgrp_age = `a1'
		foreach a of global tgrp_ages {
			replace tgrp_age = `a' if age >= `a'
		}
		join tgrp_rate, from(${tgrp_db}) by(tgrp_year tgrp_sex tgrp_age) keep(1 3) nogenerate
		tempvar gid sel
		// [Marola, 8 Dec 2026] CHANGE: rows left out of the labour market (lm_out == 1, sim/labour_market_and_wages.do,
		// retirement.claim_without_service.after_oldest_age: keep) are in no group. Original line:
		//	egen `gid' = group(tgrp_sex tgrp_age) if !missing(tgrp_rate)
		local xout ""
		capture confirm variable lm_out
		if !_rc local xout "& lm_out != 1"
		egen `gid' = group(tgrp_sex tgrp_age) if !missing(tgrp_rate) `xout'
		summarize `gid', meanonly
		local ng = r(max)
		if missing(`ng') local ng = 0
		generate byte `sel' = 0
	}
	forvalues g = 1/`ng' {
		quietly {
			replace `sel' = (`gid' == `g')
			summarize tgrp_rate if `sel', meanonly
			local t = min(max(r(mean), ${prob_floor}), ${prob_ceiling})
			summarize tgrp_sex if `sel', meanonly
			local gs = r(mean)
			summarize tgrp_age if `sel', meanonly
			local ga = r(mean)
		}
		mata: anchor_search_sel("p_start", "transition_in", "transition_out", "`sel'", `t', ${prob_floor}, ${prob_ceiling}, ${anchor_log_range}, ${anchor_max_iter}, ${anchor_tol})
		quietly replace transition_multiplier = exp(scalar(anchor_logmult)) if `sel'
		noisily display as text "  employment target `yr', sex " `gs' ", ages from " `ga' ": " %6.4f `t' " | multiplier " %8.4f exp(scalar(anchor_logmult))
	}
	// Rows of groups without a target: the overall target of the assumptions file
	// [Marola, 8 Dec 2026] CHANGE: without the rows left out (lm_out). Original line: quietly replace `sel' = missing(tgrp_rate)
	quietly replace `sel' = missing(tgrp_rate) `xout'
	quietly count if `sel'
	if r(N) > 0 {
		mata: anchor_search_sel("p_start", "transition_in", "transition_out", "`sel'", ${target_tgrp_rate}, ${prob_floor}, ${prob_ceiling}, ${anchor_log_range}, ${anchor_max_iter}, ${anchor_tol})
		quietly replace transition_multiplier = exp(scalar(anchor_logmult)) if `sel'
	}
	drop tgrp_year tgrp_sex tgrp_age tgrp_rate
end
