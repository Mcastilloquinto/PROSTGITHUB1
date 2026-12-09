/*******************************************************************************
WORLD BANK PROSTv2 PENSION ANALYSIS

Title:   Transition rates in and out of contributing for Albania, WITH the lifetime wage decile
         (copy of 00006, 19 Nov 2026; user request: back out the reference wage of the histories)
Country: Albania          Base year: 2022          Date: November 2026

Method: as "Generic\04 - Pre-processing - Estimate transitions rates - ANNUAL DATA VERY LOW.do"
(annual months contributed per person -> two monthly hazards, job exit and job entry, through the
steady-state identity density = in / (in + out)), on the Albanian contribution histories
(ALB_contribution_histories.dta, step 00002). Changes for Albania:
  - The histories have no wages; the lifetime wage decile comes from step 00013 (the rank of the
    starting pension per year of service within sex and award year = the rank of the backed-out
    reference wage). It enters both models as i.wage_decile_life, as in the Mexican models
    (Mexico\Code\00004). Histories without a decile (early or other pensions, 0.9%) are dropped.
  - Every year 1995-2021 is used, not the last ten: the histories cover ages 28-75, and the last ten
    years only ages 45 and over.
  - Affiliation (loa) and service (los) at the end of each year on the definitions of the base-year
    file (00004): affiliation from the age of entry (the first contribution, or the start implied by
    the months before 1994), service = months before 1994 + months since.
  - Pension gaps on the 2022 rules: 15 years of service (180 months); normal age 65 (men) and
    61 years 4 months (women).
  - Cells for the exit rate: gender x age x lifetime decile.
Known bias: everyone in the histories reached a pension, so attachment is above average. The
labour-market anchor of the projection sets the share contributing each year.

Output: Albania/Inputs/Defaults/transitions/job_entry_model_ALB_LIFETIME_DECILE.ster, job_exit_model_ALB_LIFETIME_DECILE.ster
        (read the variable wage_decile_life: use with wages.growth_method = lifetime_decile_steps)
Log:    Albania/Outputs/ALB_transitions.log
Seed:   2022
*******************************************************************************/
	clear all
	set more off
	set seed 2022
	local root     "C:\Users\Duncan\OneDrive\World Bank\Albania"
	local indir    "`root'\Inputs"
	local outdir   "`root'\Outputs"
	local transdir "`root'\Inputs\Defaults\transitions"
	capture mkdir "`root'\Inputs\Defaults"
	capture mkdir "`transdir'"
	capture log close
	log using "`outdir'\ALB_transitions_lifetime_decile.log", replace text

	local retcont_min   = 180			// 15 years of service (months)
	local retage_male   = 65
	local retage_female = 736 / 12		// 61 years 4 months (2022)
	local sample_share  = 25			// percent of pensioners used (speed); the models have few parameters

	use pension_id_number year age gender months months_pre1994 yob los_start using "`indir'\ALB_contribution_histories.dta", clear
	rename pension_id_number id
	rename months dens
	// Sample of persons
	preserve
		keep id
		duplicates drop
		sample `sample_share'
		tempfile s
		save `s'
	restore
	merge m:1 id using `s', keep(match) nogenerate
	// Lifetime wage decile (step 00013)
	rename id pension_id_number
	merge m:1 pension_id_number using "`indir'\ALB_history_lifetime_decile.dta", keep(match) keepusing(wage_decile_life) nogenerate
	rename pension_id_number id
	sort id year

	// Service and affiliation at the end of the year (definitions of 00004)
	generate los = los_start + dens
	bysort id: egen first_year = min(cond(dens > 0, year, .))
	generate double entry = cond(months_pre1994 > 0, max(yob + 16, 1995 - months_pre1994 / 12), first_year)
	generate loa = max(round(12 * (year + 1 - entry)), los)
	replace  loa = 12 if missing(loa) | loa == 0
	drop if los == 0

	// Spells (as in the Generic script): a new spell after a partial year or at the first full year
	generate byte new_spell = 1 if _n == 1 | id != id[_n - 1]
	replace  new_spell = (dens[_n - 1] < 12 & dens[_n - 1] > 0 | dens[_n - 1] == loa[_n - 1]) if id == id[_n - 1]
	generate spell_id = sum(new_spell)
	bysort id spell_id (year): generate spell_length = sum(dens) - dens
	generate log_spell_length = log(spell_length + 1)

	generate contribution_density = los / loa
	generate log_cod = log(max(contribution_density, 0.001))
	generate double cod_rand = contribution_density + runiform() / 10000
	xtile density_decile = cod_rand, nq(10)

	generate age_gap = max(cond(gender == 1, `retage_male', `retage_female') - age, 0) * 12
	generate los_gap = max(`retcont_min' - los, 0)
	generate no_hope = (los_gap >= age_gap)
	generate retirement_age = (age >= cond(gender == 1, `retage_male', `retage_female'))

	// Exit rate by cell (partial years per month worked), entry rate from the steady-state identity
	generate did_transition = (dens > 0 & dens < 12)
	bysort gender age wage_decile_life: egen transitions = total(did_transition)
	bysort gender age wage_decile_life: egen months_worked = total(dens)
	generate transition_out = transitions / months_worked
	generate transition_in_ind = min(transition_out * (contribution_density / (1 - contribution_density)), 1)

	summarize dens contribution_density transition_out transition_in_ind
	tabstat dens contribution_density transition_out, by(age) stat(mean) nototal

	glm transition_in_ind c.log_spell_length i.wage_decile_life c.density_decile c.age##c.age i.gender c.log_cod c.los_gap i.retirement_age i.no_hope ///
		if dens <= 2, family(binomial) link(cloglog) cluster(id)
	predict double entry_pred
	estimates save "`transdir'\job_entry_model_ALB_LIFETIME_DECILE", replace

	generate transition_out_ind = entry_pred * (1 - contribution_density) / contribution_density
	glm transition_out_ind c.log_spell_length i.wage_decile_life c.density_decile c.log_spell_length#c.density_decile c.age##c.age i.gender c.los_gap i.retirement_age i.no_hope ///
		if dens >= 10, family(binomial) link(cloglog) cluster(id)
	predict double exit_pred
	estimates save "`transdir'\job_exit_model_ALB_LIFETIME_DECILE", replace

	// Implied steady-state share contributing by age (check)
	generate double p_ss = entry_pred / (entry_pred + exit_pred)
	tabstat entry_pred exit_pred p_ss dens, by(age) stat(mean) nototal
	log close
