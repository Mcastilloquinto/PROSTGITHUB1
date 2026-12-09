/*******************************************************************************
Title: 			Estimate job entry and exit models on the OBSERVED transitions of the panel (Mexico)
Copy of:		Mexico/Code/00004 (itself a copy of Generic/04 - ... ANNUAL DATA VERY LOW.do; Generic stays read-only).
Date:			24 Nov 2026 (critique of Marola of 18 Nov 2026, folded into PROSTv2: docs/marola_fold_in.md)

Why: 00004 fits the entry and exit equations to rates built with the steady-state identity
(los / loa = in / (in + out)). Against the panel, the equations say that 26% of the people who did not
contribute in a year contribute the next year; the panel says 10% (Marola). Careers then mix too much.

What changes: the two hazards are fitted to the transitions observed in the panel, in the form the engine
uses them (PROSTv2 engine/sim/labour_market_and_wages.do: a 12-step monthly chain with constant hazards):
  entry: person-years whose previous year had no month contributed (dens_last = 0): outcome = any month this
         year. Under the chain P(no month in 12) = (1 - p_in)^12, so with a cloglog link
         P(any month) = 1 - exp(-exp(xb + ln 12)): the fitted constant less ln 12 gives the monthly hazard.
  exit:  person-years whose previous year had 12 months (dens_last = 12): outcome = fewer than 12 months this
         year; P(12 months) = (1 - p_out)^12 in the chain, the same transformation.
The constant of each saved model is reduced by ln 12 (program repost_cons below), so the engine's
`predict, xb' gives the monthly hazard as before. Same data, sample (20%, seed 1), years (last 10), lifetime
decile and covariates as 00004. The employment anchor of the engine still scales both hazards to the target.
Outputs (new names; 00004's models are not touched):
  Mexico/Inputs/Defaults/transitions/job_entry_model_MEX_10_PANEL.ster, job_exit_model_MEX_10_PANEL.ster
  Mexico/Outputs/MEX_transitions_panel_checks.csv  observed and predicted annual transition rates
*******************************************************************************/
	clear all
	set more off
	set seed 1
	local country = "MEX"

	local indir		 	= "C:\Users\Duncan\OneDrive\World Bank\Generic\Input"
	local transdir		= "C:\Users\Duncan\OneDrive\World Bank\Mexico\Inputs\Defaults\transitions"
	local outdir		= "C:\Users\Duncan\OneDrive\World Bank\Mexico\Outputs"
	local annual_data 	= "annual_`country'"
	local years_avg   = 10
	local minimum_age = 15
	local samplesize  = 20
	local job_entry_model 	= "job_entry_model_`country'_`years_avg'_PANEL"
	local job_exit_model 	= "job_exit_model_`country'_`years_avg'_PANEL"
	local old_entry = "job_entry_model_`country'_`years_avg'_LIFETIME_DECILE"
	local old_exit  = "job_exit_model_`country'_`years_avg'_LIFETIME_DECILE"
	local retage_earliest = 60
	local retage_male = 65
	local retage_female = 65
	local retcont_min = (500 / 52) * 12

capture program drop repost_cons
program define repost_cons, eclass
	args shift
	tempname b
	matrix `b' = e(b)
	local j = colnumb(`b', "_cons")
	matrix `b'[1, `j'] = `b'[1, `j'] + `shift'
	ereturn repost b = `b'
end

	cd "`indir'"
	use "`annual_data'", clear
	summarize year
	local latest_year = r(max)
	generate age = year - yob
	rename aux loa

	preserve
		tempfile sample_merge
		keep id
		duplicates drop
		sample `samplesize'
		generate sampled = 1
		save `sample_merge'
	restore
	join sampled, from(`sample_merge') by(id) keep(1 3) nogenerate
	keep if sampled == 1
	drop sampled

	sort id year
	generate byte new_spell = 1 if _n == 1 | id != id[_n-1]
	replace  new_spell = (dens[_n-1] < 12 & dens[_n-1] > 0 | dens[_n-1] == loa[_n-1]) if id == id[_n-1]
	generate spell_id = sum(new_spell)
	bysort id spell_id: generate spell_length = sum(dens) - dens
	generate log_spell_length = log(spell_length + 1)
	generate contribution_density = los / loa
	generate log_cod = log(max(contribution_density, 0.001))
	generate cod_rand = contribution_density + runiform()/10000
	xtile density_decile = cod_rand, nq(10)
	generate age_gap = 0
	replace  age_gap = max(`retage_male'   - age, 0) * 12 if gender == 1
	replace  age_gap = max(`retage_female' - age, 0) * 12 if gender == 2
	generate los_gap = max(`retcont_min' - los, 0)
	generate no_hope = (los_gap  >= age_gap)
	generate retirement_age = (age >= `retage_earliest')

	reg wage c.contribution_density i.gender c.age##c.age
	predict wage_pred
	generate imputed_wage = wage
	sort id year
	by id: carryforward imputed_wage, replace
	replace  imputed_wage = wage_pred if missing(imputed_wage)
	bysort year: egen mean_wage_yr = mean(imputed_wage)
	generate wage_relative_mean = imputed_wage / mean_wage_yr
	sort id year
	by id: carryforward wage_relative_mean, replace
	generate int wage_age = age if !missing(wage)
	sort id year
	by id: carryforward wage_age, replace
	replace wage_age = age if missing(wage_age)
	tempname cuts
	frame create `cuts' byte gender int rank_age double(c1 c2 c3 c4 c5 c6 c7 c8 c9)
	quietly summarize age if year == `latest_year' & dens > 0 & !missing(wage), meanonly
	local amin = r(min)
	local amax = r(max)
	forvalues g = 1/2 {
		forvalues a = `amin'/`amax' {
			quietly count if year == `latest_year' & dens > 0 & !missing(wage) & gender == `g' & inrange(age, `a' - 2, `a' + 2)
			if r(N) >= 10 {
				_pctile wage_relative_mean if year == `latest_year' & dens > 0 & !missing(wage) & gender == `g' & inrange(age, `a' - 2, `a' + 2), nquantiles(10)
				frame post `cuts' (`g') (`a') (r(r1)) (r(r2)) (r(r3)) (r(r4)) (r(r5)) (r(r6)) (r(r7)) (r(r8)) (r(r9))
			}
		}
	}
	frame `cuts' {
		quietly summarize rank_age, meanonly
		local kmin = r(min)
		local kmax = r(max)
		tempfile cutfile
		save `cutfile'
	}
	frame drop `cuts'
	generate int rank_age = min(max(wage_age, `kmin'), `kmax') if year == `latest_year'
	join c1 c2 c3 c4 c5 c6 c7 c8 c9, from(`cutfile') by(gender rank_age) keep(1 3) nogenerate
	generate byte wage_decile_life_last = 1 if year == `latest_year' & !missing(wage_relative_mean, c1)
	forvalues k = 1/9 {
		replace wage_decile_life_last = wage_decile_life_last + (wage_relative_mean >= c`k') if !missing(wage_decile_life_last)
	}
	bysort id: egen wage_decile_life = max(wage_decile_life_last)
	drop wage_decile_life_last c1-c9 rank_age wage_age

	// Previous year of the same person (consecutive years only)
	sort id year
	generate dens_last = dens[_n-1] if id == id[_n-1] & year == year[_n-1] + 1
	keep if year > `latest_year' - `years_avg'
	keep if age >= `minimum_age'

	********************************************************************************
	// Observed transitions, and what the steady-state models of 00004 predict for the same person-years
	generate byte any_month = (dens > 0) if dens_last == 0
	generate byte left = (dens < 12) if dens_last == 12
	cd "`transdir'"
	estimates use "`old_entry'"
	predict double xb_old_in, xb
	estimates use "`old_exit'"
	predict double xb_old_out, xb
	generate double p_old_in  = 1 - (1 - (1 - exp(-exp(xb_old_in))))^12
	generate double p_old_out = 1 - (1 - (1 - exp(-exp(xb_old_out))))^12

	// Entry hazard on the observed transitions
	glm any_month c.log_spell_length i.wage_decile_life c.density_decile c.age##c.age i.gender c.log_cod c.los_gap i.retirement_age i.no_hope ///
		if dens_last == 0, family(binomial) link(cloglog) cluster(id)
	predict double p_new_in if dens_last == 0, mu
	repost_cons `=-ln(12)'
	estimates save "`job_entry_model'", replace

	// Exit hazard on the observed transitions
	glm left c.log_spell_length i.wage_decile_life c.density_decile c.log_spell_length#c.density_decile c.age##c.age i.gender c.los_gap i.retirement_age i.no_hope ///
		if dens_last == 12, family(binomial) link(cloglog) cluster(id)
	predict double p_new_out if dens_last == 12, mu
	repost_cons `=-ln(12)'
	estimates save "`job_exit_model'", replace

	// Checks: annual rates, observed against the old (steady-state) and new (panel) models, by age group
	generate int age_grp = min(floor(age / 10) * 10, 70)
	preserve
		collapse (mean) obs_entry = any_month old_entry = p_old_in new_entry = p_new_in (count) n_entry = any_month if dens_last == 0, by(age_grp)
		tempfile e
		save `e'
	restore
	preserve
		collapse (mean) obs_exit = left old_exit = p_old_out new_exit = p_new_out (count) n_exit = left if dens_last == 12, by(age_grp)
		merge 1:1 age_grp using `e', nogenerate
		tempfile x
		save `x'
	restore
	summarize any_month p_old_in p_new_in if dens_last == 0
	summarize left p_old_out p_new_out if dens_last == 12
	use `x', clear
	list, noobs
	export delimited using "`outdir'\MEX_transitions_panel_checks.csv", replace
