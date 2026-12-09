*===================================================================================================
* PROSTv2 engine module: blocks/coverage_targets.do
* [Marola, 8 Dec 2026] NEW
* Purpose : Employment target given as contributors over the POPULATION (labour_market.contributors_over_population).
*           Without this option the target is a share of the affiliates (the share of the year worked), so the
*           contributors follow the number of affiliates: when a generation with more affiliates replaces one with
*           fewer, contributors over the population rise without anybody having assumed it (run MEX_v9_diag: women
*           from 20.6% of the population aged 15-64 in 2025 to 26.3% in 2060; men flat at 31%).
*           With the option, the contributors of each group (full-time equivalents: months worked / 12) are a share
*           of the population of the group. The share is the one the engine measures in the first projection year
*           (hold: first_year) and it changes only by an explicit assumption (yearly_change). The affiliates and
*           their individual hazards are as before: each group gets its own anchor multiplier, as with
*           labour_market.targets_by_group.
* Groups  : by sex (by_sex, default true) and by age group (age_groups: first age of each group; an age below the
*           second group is in the first one). Population of a group: its ages within the working ages of the
*           scenario (data.working_age); the first group starts at the youngest working age and the last one ends
*           at the oldest working age.
* Settings: lm_cov_on (0/1), lm_cov_by_sex (0/1), lm_cov_ages (list of first ages, may be empty),
*           lm_cov_growth_1, lm_cov_growth_2 (yearly change of the share: sex 1, sex 2; 0 when absent),
*           lm_cov_growth_until (last year of the change; "." = no end); working_age_min, working_age_max;
*           tempfile population_database (year, gender, age, pop)
* Programs: prost_coverage_groups               group of each row (lmcov_g)
*           prost_coverage_population <year>     population of each group (globals lm_cov_pop_<g>)
*           prost_coverage_measure <year>        after the labour-market step: contributors over population of
*                                                each group; the first year they become the shares to hold
*           prost_coverage_targets <year>        target share of the year worked of each group (lmcov_t)
*                                                = share x population / affiliates of the group
*           prost_anchor_coverage <year>         the anchor multiplier of each group (replaces the single anchor)
* Limits  : the weights of the affiliates of a group are taken as equal (the anchor averages rows); a target above
*           prob_ceiling or below prob_floor is cut there (the log shows the target asked for).
*===================================================================================================

* State of the option, reset every time the engine is loaded
global lm_cov_ready      0
global lm_cov_pop_loaded 0

capture program drop prost_coverage_population_load
program define prost_coverage_population_load
	// Population by year, sex and age, once, in a frame of its own
	if "${lm_cov_pop_loaded}" == "1" exit
	capture frame drop _lmcov_pop
	frame create _lmcov_pop
	frame _lmcov_pop {
		quietly use ${population_database}, clear
		capture confirm variable variable
		if _rc == 0 quietly keep if variable == "population"
		quietly keep if !missing(gender) & !missing(age) & !missing(pop)
		keep year gender age pop
		quietly summarize year, meanonly
		global lm_cov_pop_maxyear = r(max)
	}
	global lm_cov_pop_loaded 1
end

capture program drop prost_coverage_groups
program define prost_coverage_groups
	// lmcov_g = (sex - 1) x number of age groups + age group; sex 1 for everybody when the groups are not by sex
	quietly {
		capture drop lmcov_g
		capture drop lmcov_k
		generate int lmcov_k = 1
		local k = 0
		foreach a of global lm_cov_ages {
			local ++k
			if `k' > 1 replace lmcov_k = `k' if age >= `a' & !missing(age)
		}
		local nk = max(`k', 1)
		global lm_cov_nk = `nk'
		if "${lm_cov_by_sex}" == "1" {
			global lm_cov_ns = 2
			generate int lmcov_g = (gender - 1) * `nk' + lmcov_k if inlist(gender, 1, 2)
		}
		else {
			global lm_cov_ns = 1
			generate int lmcov_g = lmcov_k
		}
		drop lmcov_k
	}
end

capture program drop prost_coverage_population
program define prost_coverage_population
	args yr
	prost_coverage_population_load
	local py = min(`yr', ${lm_cov_pop_maxyear})
	local nk = ${lm_cov_nk}
	forvalues s = 1/${lm_cov_ns} {
		forvalues k = 1/`nk' {
			// Ages of the group within the working ages
			local lo = ${working_age_min}
			local hi = ${working_age_max}
			if `k' > 1 {
				local lo : word `k' of ${lm_cov_ages}
			}
			if `k' < `nk' {
				local k1 = `k' + 1
				local nx : word `k1' of ${lm_cov_ages}
				local hi = `nx' - 1
			}
			local g = (`s' - 1) * `nk' + `k'
			local sexcond ""
			if "${lm_cov_by_sex}" == "1" local sexcond "& gender == `s'"
			frame _lmcov_pop: quietly summarize pop if year == `py' & age >= `lo' & age <= `hi' `sexcond', meanonly
			global lm_cov_pop_`g' = r(sum)
			global lm_cov_lo_`g'  = `lo'
			global lm_cov_hi_`g'  = `hi'
		}
	}
end

capture program drop prost_coverage_measure
program define prost_coverage_measure
	args yr
	// Contributors (weight x months worked / 12) over the population of each group in the year just simulated.
	// The first time, these are the shares held in the later years.
	prost_coverage_groups
	prost_coverage_population `yr'
	local ng = ${lm_cov_ns} * ${lm_cov_nk}
	tempvar fte
	quietly generate double `fte' = weight * dens / 12 if !missing(dens) & !missing(weight)
	local first = ("${lm_cov_ready}" != "1")
	if `first' noisily display as text "Contributors over the population, measured in `yr' and held from `=`yr' + 1' (labour_market.contributors_over_population):"
	else       noisily display as text "Contributors over the population in `yr' (achieved | share held x assumed change):"
	forvalues g = 1/`ng' {
		quietly summarize `fte' if lmcov_g == `g', meanonly
		local c = r(sum)
		local rate = .
		if ${lm_cov_pop_`g'} > 0 local rate = `c' / ${lm_cov_pop_`g'}
		local s = cond("${lm_cov_by_sex}" == "1", ceil(`g' / ${lm_cov_nk}), 0)
		if `first' {
			global lm_cov_rate_`g' = `rate'
			noisily display as text "  sex `s', ages ${lm_cov_lo_`g'}-${lm_cov_hi_`g'}: contributors " %12.0fc `c' " / population " %12.0fc ${lm_cov_pop_`g'} " = " %6.4f `rate'
		}
		else {
			local want = .
			if "${lm_cov_want_`g'}" != "" local want = ${lm_cov_want_`g'}
			noisily display as text "  sex `s', ages ${lm_cov_lo_`g'}-${lm_cov_hi_`g'}: " %6.4f `rate' " | " %6.4f `want'
		}
	}
	if `first' {
		global lm_cov_year0 = `yr'
		global lm_cov_ready 1
	}
	drop lmcov_g
end

capture program drop prost_coverage_targets
program define prost_coverage_targets
	args yr
	// lmcov_t: target share of the year worked of the rows of each group
	//          = share held x (1 + yearly change) ^ years x population of the group / affiliates of the group
	prost_coverage_groups
	prost_coverage_population `yr'
	local ng = ${lm_cov_ns} * ${lm_cov_nk}
	local until = `yr'
	if "${lm_cov_growth_until}" != "" & "${lm_cov_growth_until}" != "." local until = min(`yr', ${lm_cov_growth_until})
	local years = max(`until' - ${lm_cov_year0}, 0)
	tempvar w
	quietly {
		capture drop lmcov_t
		generate double lmcov_t = .
		generate double `w' = weight if !missing(p_start) & !missing(weight)
		capture confirm variable lm_out
		if !_rc replace `w' = . if lm_out == 1
	}
	local sumfte = 0
	local sumaff = 0
	forvalues g = 1/`ng' {
		local s = cond("${lm_cov_by_sex}" == "1", ceil(`g' / ${lm_cov_nk}), 1)
		local gr = 0
		if "${lm_cov_growth_`s'}" != "" & "${lm_cov_growth_`s'}" != "." local gr = ${lm_cov_growth_`s'}
		quietly summarize `w' if lmcov_g == `g', meanonly
		local A = r(sum)
		global lm_cov_target_`g' = .
		global lm_cov_want_`g'   = .
		if `A' > 0 & !missing(${lm_cov_rate_`g'}) {
			local want = ${lm_cov_rate_`g'} * (1 + `gr')^`years'
			local t = `want' * ${lm_cov_pop_`g'} / `A'
			quietly replace lmcov_t = `t' if lmcov_g == `g' & !missing(`w')
			global lm_cov_target_`g' = `t'
			global lm_cov_want_`g'   = `want'
			local sumfte = `sumfte' + min(`t', 1) * `A'
			local sumaff = `sumaff' + `A'
		}
	}
	// Overall target of the year, for the log and the reporting tables
	if `sumaff' > 0 global lm_cov_target_all = `sumfte' / `sumaff'
	else            global lm_cov_target_all = .
end

capture program drop prost_anchor_coverage
program define prost_anchor_coverage
	args yr
	prost_coverage_targets `yr'
	local ng = ${lm_cov_ns} * ${lm_cov_nk}
	tempvar sel
	quietly generate byte `sel' = 0
	noisily display as text "Employment targets `yr' from contributors over the population (share of the year worked of the affiliates of each group):"
	forvalues g = 1/`ng' {
		if !missing(${lm_cov_target_`g'}) {
			local t = min(max(${lm_cov_target_`g'}, ${prob_floor}), ${prob_ceiling})
			quietly replace `sel' = (lmcov_g == `g' & !missing(lmcov_t))
			mata: anchor_search_sel("p_start", "transition_in", "transition_out", "`sel'", `t', ${prob_floor}, ${prob_ceiling}, ${anchor_log_range}, ${anchor_max_iter}, ${anchor_tol})
			quietly replace transition_multiplier = exp(scalar(anchor_logmult)) if `sel'
			local s = cond("${lm_cov_by_sex}" == "1", ceil(`g' / ${lm_cov_nk}), 0)
			noisily display as text "  sex `s', ages ${lm_cov_lo_`g'}-${lm_cov_hi_`g'}: target " %6.4f ${lm_cov_target_`g'} " (used " %6.4f `t' ") | multiplier " %8.4f exp(scalar(anchor_logmult))
		}
	}
	if !missing(${lm_cov_target_all}) global target_emp_rate = min(max(${lm_cov_target_all}, ${prob_floor}), ${prob_ceiling})
	drop lmcov_g lmcov_t
end
