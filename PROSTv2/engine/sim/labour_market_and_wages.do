*===================================================================================================
* PROSTv2 engine module: sim/labour_market_and_wages.do
* Purpose : Months worked (closed workforce or hazard models with employment anchor), service, wages.
* Inputs  : labour-market mode and models, wage tables, wage growth, life-cycle model
* Outputs : dens los loa spell_length wage wage_ref average_wage
* Origin  : legacy engine lines 2586-2967, copied verbatim on 16 Nov 2026.
* Program : prost_labour_market_and_wages <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_labour_market_and_wages
program define prost_labour_market_and_wages
	args yr
		************************************************************************
		************************************************************************
		timer off 9
		timer on 10
		//	Stage 5 - Merge in transitions and wage dynamics
		// 	Note: At this point, we have a new year of observations, but with the same wage as the previous year

		*******************
		// Wage distribution by decile, gender and age group for the wages drawn this year (new affiliates and
		// entrants without a wage): the base-year table grown with aggregate wage growth (wstats_index).
		// Before: the table was re-averaged each year from the values each person carried, which mixed the
		// age groups as people aged (all cells drifted to the entry cells) and left missing values in cells
		// with no carried values.
		replace age_grp_capped = min(age_grp, ${wage_stats_max_age_grp})
		capture drop wage_mean_decile wage_sd_decile wage_min_decile wage_max_decile
		join wage_mean_decile wage_sd_decile wage_min_decile wage_max_decile, ///
				from(${wage_stats}) by(${wdec_key} gender age_grp_capped) keep(1 3) nogenerate
		foreach v in wage_mean_decile wage_sd_decile wage_min_decile wage_max_decile {
			replace `v' = `v' * ${wstats_index}
		}
		// New affiliates of this year: the wage distribution of RECENT ENTRANTS in the base year (step 05), in the decile
		// drawn for them (uniform 1-10), by sex and age group, grown with aggregate wage growth like the table above
		if "${entrant_wage_data}" != "" {
			generate int ent_age_grp = min(max(floor(age / ${age_group_width}) * ${age_group_width}, ${ent_grp_min}), ${ent_grp_max}) if new_affiliate_flag == `yr'
			join ent_mean ent_sd ent_min ent_max, from(${entrant_stats}) by(gender ent_age_grp ${wdec_key}) keep(1 3) nogenerate
			foreach v in mean sd min max {
				replace wage_`v'_decile = ent_`v' * ${wstats_index} if new_affiliate_flag == `yr' & !missing(ent_`v')
			}
			drop ent_age_grp ent_mean ent_sd ent_min ent_max
		}
		// wages.female_wage_path: the wage tables (entrants, workers without a wage history) carry the path so far, so
		// that women who start after a change of the path keep it (fem_level = product of the past steps)
		if "${fem_level}" != "" {
			foreach v in wage_mean_decile wage_sd_decile wage_min_decile wage_max_decile {
				replace `v' = `v' * ${fem_level} if gender == 2
			}
		}

		
		*******************
		//	Closed workforce (labor_market_mode = 2): every affiliate works the whole year; no exits or re-entries
		//	other than retirement and death (Stage 6 sets dens = 0 for the newly dead). The hazard block below is skipped.
		if ${labor_market_mode} == 2 {
			replace dens = 12
			// [Marola, 8 Dec 2026] NEW: members kept past the oldest age without a pension (cws_keep) do not work
			if "${cws_keep}" == "1" replace dens = 0 if status == 1 & age > ${too_old_to_retire}
			global target_emp_rate = 1
			noisily display "Closed workforce: every affiliate contributes 12 months"
		}
		else {
		*******************
		//	Predict this year's months worked from the transition_in/transition_out
		//	hazard-rate models, then simulate a 12-step employment-status Markov
		//	chain in-memory (still one row per person-year - see file header note).
		//	Simulating month-to-month transitions makes staying in your current state
		//	the norm (transition_out/transition_in are typically well under 50%), so
		//	employment spells naturally clump instead of eroding toward the pooled mean
		//	over a long horizon.
		//	Separate capture-drop per variable, not one combined list: Stata's `drop
		//	varlist' fails ENTIRELY if ANY one listed variable doesn't exist yet (true
		//	on the very first Stage 5 call, when predict_xb_exit/predict_xb_entry have
		//	never been generated) - even wrapped in `capture', that silently no-ops the
		//	WHOLE command, including for transition_out/transition_in, which already
		//	exist (pre-declared before the loop) and then collide with the `generate'
		//	below.
		capture drop predict_xb_exit
		capture drop predict_xb_entry
		capture drop transition_out
		capture drop transition_in
		capture drop log_spell_length
		// log1p of spell_length: the estimation models use log_spell_length, not
		// spell_length, in both hazard equations - see "04 - Pre-processing - Estimate transition rates.do" for why. +1 avoids log(0)=missing
		// for the common spell_length==0 case (a brand-new spell).
		generate double log_spell_length = log(spell_length + 1)
		estimates restore job_exit_stored
		predict predict_xb_exit, xb
		generate transition_out = 1 - exp(-exp(predict_xb_exit))
		replace  transition_out = min(max(transition_out, ${prob_floor}), ${prob_ceiling}) // Add guardrails

		estimates restore job_entry_stored
		predict predict_xb_entry, xb
		generate transition_in = 1 - exp(-exp(predict_xb_entry))
		// Optional factor on the entry hazard by sex and age, before the anchor (labour_market.entry_hazard_factors)
		if "${entry_factor_data}" != "" {
			capture drop entry_factor
			join entry_factor, from(${entry_factors_db}) by(gender age) keep(1 3) nogenerate
			replace transition_in = transition_in * entry_factor if !missing(entry_factor)
			drop entry_factor
		}
		replace  transition_in = min(max(transition_in, ${prob_floor}), ${prob_ceiling}) // Add guardrails

		**********
		// Starting state (entering this year): existing affiliates start from an empirical
		// proxy for "were they working in the last observed month of last year" (dens_last /
		// 12); new affiliates (no last-year row) start from this year's own (pre-anchor)
		// steady-state probability, the natural no-information prior. Computed here, before the
		// anchor, because the anchor needs a population-level "current employment rate"
		// snapshot and the 12-step Markov simulation further below needs these same per-person
		// starting probabilities - one definition, used both places.
		generate double p_steadystate = transition_in / (transition_in + transition_out)
		generate double p_start = dens_last / 12
		replace p_start = p_steadystate if new_affiliate_flag == `yr'
		// [Marola, 8 Dec 2026] NEW: labour_market.first_year_start_state = reference_month: in the first projection year a
		// continuing affiliate starts the year employed if he contributed in the reference month of the base-year data
		// (base-file variable contr_ref, 0/1; Mexico: December, the month the aggregates count contributors in), not
		// with probability months / 12. Later years and new affiliates are as before. Off by default.
		if "${lm_start_ref}" == "1" & `yr' == ${startyear} {
			capture confirm numeric variable contr_ref
			if _rc {
				display as error "labour_market.first_year_start_state = reference_month needs the variable contr_ref (0/1) in the base-year file"
				exit 111
			}
			replace p_start = contr_ref if new_affiliate_flag != `yr' & !missing(contr_ref)
			quietly summarize p_start if new_affiliate_flag != `yr', meanonly
			noisily display as text "Start of `yr': continuing affiliates employed in the reference month of the base year: " %5.3f r(mean)
		}
		replace p_start = min(max(p_start, 0), 1)

		**********
		// Anchor: closes delta_employment using the EXACT closed-form solution of the 2-state
		// employment-status Markov chain run for 12 months with constant hazards.
		//
		// For a person with CONSTANT monthly hazards transition_in=p, transition_out=q over the
		// year (hazards are only re-estimated once per year - see note on spell_length further
		// up), starting from employment probability p_start, the EXACT probability of being
		// employed at month 12 is:
		//     P_year_end = p_ss + (p_start - p_ss) * r^12
		// where p_ss = p/(p+q) (the steady state) and r = 1-p-q (the persistence eigenvalue of
		// the 2-state chain). This is the same quantity the 12-step Markov simulation below
		// actually produces in expectation, so targeting it directly accounts for within-year
		// leakage automatically.
		//
		// SYMMETRIC MULTIPLICATIVE adjustment: a single shared multiplier is applied to BOTH
		// hazards at once - transition_in is scaled UP by the multiplier while transition_out is
		// scaled DOWN by the same multiplier (divided by it), rather than treating one hazard as
		// a primary lever and the other as a last resort. One parameter, found by bisecting over
		// log(multiplier) (not the raw multiplier, so that halving and doubling the hazards are
		// symmetric steps in the search). mult==1 leaves both hazards at their raw, unadjusted
		// levels; mult>1 raises employment (more entries, fewer exits), mult<1 lowers it.
		noisily display " "
		noisily display "Adjusting transition rates to match labour market path..."

		quietly count if status != 99
		global affiliates_now = r(N)

		// [Marola, 8 Dec 2026] NEW: members kept past the oldest age of claim without a pension
		// (retirement.claim_without_service.after_oldest_age: keep, setting cws_keep) take no part in the labour
		// market: lm_out = 1 leaves them out of the anchor (here and in blocks/employment_targets.do), and below they
		// get no month of work. They are alive affiliates (status 1) older than too_old_to_retire: the members who
		// reach that age this year still go through the year as before. Nothing changes when the option is off.
		capture drop lm_out
		quietly generate byte lm_out = 0
		if "${cws_keep}" == "1" quietly replace lm_out = 1 if status == 1 & age > ${too_old_to_retire}

		// [Marola, 8 Dec 2026] CHANGE: without the members left out (lm_out). Original line: quietly summarize p_start
		quietly summarize p_start if lm_out == 0
		local current_emp_rate = r(mean)

		global target_emp_rate = min(max(${emp_rate_target}, ${prob_floor}), ${prob_ceiling}) // Add guardrails

		// Bisect over log(multiplier): avg_share is monotonically INCREASING in the multiplier,
		// since raising transition_in and lowering transition_out both push employment up
		// together (no direction-dependent branching needed). 30 iterations over a log-range of
		// 20 gives precision of 20/2^30 =~ 2e-8, more than enough given the final hazards are
		// floored/capped at prob_floor-prob_ceiling regardless.
			// [Marola, 8 Dec 2026] NEW: labour_market.contributors_over_population (blocks/coverage_targets.do): from the second
			// projection year the target of each group is its contributors over the population, held at the share measured
			// in the first year. Original line (kept as the second branch):
			//	if "${lm_group_file}" != "" prost_anchor_groups `yr'
			if "${lm_cov_on}" == "1" & "${lm_cov_ready}" == "1" prost_anchor_coverage `yr'
			else if "${lm_group_file}" != "" prost_anchor_groups `yr'		// one multiplier per group (blocks/employment_targets.do)
			else {
			// [Marola, 8 Dec 2026] CHANGE: with cws_keep on, the anchor uses only the rows with lm_out == 0. Original
			// line (kept when the option is off):
			//	mata: anchor_search("p_start", "transition_in", "transition_out", ${target_emp_rate}, ${prob_floor}, ${prob_ceiling}, ${anchor_log_range}, ${anchor_max_iter}, ${anchor_tol})
			if "${cws_keep}" == "1" {
				tempvar lm_in
				quietly generate byte `lm_in' = lm_out == 0
				mata: anchor_search_sel("p_start", "transition_in", "transition_out", "`lm_in'", ${target_emp_rate}, ${prob_floor}, ${prob_ceiling}, ${anchor_log_range}, ${anchor_max_iter}, ${anchor_tol})
				drop `lm_in'
			}
			else {
			mata: anchor_search("p_start", "transition_in", "transition_out", ${target_emp_rate}, ${prob_floor}, ${prob_ceiling}, ${anchor_log_range}, ${anchor_max_iter}, ${anchor_tol})
			}
			replace transition_multiplier = exp(scalar(anchor_logmult))
			}

		replace transition_in  = min(max(transition_in  * transition_multiplier, ${prob_floor}), ${prob_ceiling})
		replace transition_out = min(max(transition_out / transition_multiplier, ${prob_floor}), ${prob_ceiling})
		// [Marola, 8 Dec 2026] NEW: the members left out (lm_out) start the year out of work and cannot enter work
		quietly replace transition_in = 0 if lm_out == 1
		quietly replace p_start       = 0 if lm_out == 1
		drop lm_out

		**********
		// Simulate employment status month-by-month for 12 months, using this year's (fixed,
		// now-anchored) hazard rates - spell_length (and hence transition_in/transition_out) is
		// only updated once per YEAR, matching how it's defined in the estimation data, so the
		// hazards don't change within a year, but the simulated employment STATE still evolves
		// stochastically month to month, which is what produces realistic within-year persistence.
		generate byte employed_state = (runiform() < p_start)
		generate byte months_worked_sim = 0
		// Generate the state_start tempvar ONCE and just replace it each month, instead of
		// generate+drop on every iteration - same snapshot semantics, far fewer
		// variable-table operations per year.
		tempvar state_start
		quietly generate byte `state_start' = .
		forvalues m = 1/12 {
			quietly replace months_worked_sim = months_worked_sim + employed_state
			// Snapshot the state entering this month, and have BOTH checks reference that
			// snapshot rather than `employed_state' directly - otherwise someone who exits on
			// the first replace becomes eligible for the second (entry) replace within the SAME
			// month, since both lines would otherwise read the just-updated employed_state,
			// making employed people stickier than the 2-state Markov chain is meant to simulate.
			quietly replace `state_start' = employed_state
			quietly replace employed_state = 0 if `state_start' == 1 & runiform() < transition_out
			quietly replace employed_state = 1 if `state_start' == 0 & runiform() < transition_in
		}
		quietly drop `state_start'

		replace dens = months_worked_sim				// Update this year's months worked

		**********
		// New affiliates cannot show dens==0 in their first year: becoming an affiliate happens
		// BECAUSE they took a job, so by construction they have between 1 and 12 months of
		// contributions that year. Rather than a flat floor or a hand-built decile-specific rule,
		// redraw the SAME 12-step simulation (this person's own p_start, transition_in,
		// transition_out) for anyone whose first draw came out to dens==0, repeating until
		// dens>=1. This is equivalent to drawing from the distribution conditional on dens>=1
		// using the person's own hazards, so it stays wage-decile/density-decile-aware for free.
		// Only ever touches new affiliates still at dens==0 this year - continuing affiliates
		// with a genuine dens==0 year are left alone (they are not at contribution_density==0
		// overall, since their los_last>0 already). Bounded retry count with a floor-of-1
		// fallback guards against the extremely rare case of never clearing dens>=1 within the
		// attempt budget.
		// The redraw only concerns the few new affiliates that came out with dens == 0: copy them to a small frame,
		// repeat the 12-step simulation there until dens >= 1 (as before, at most max_retries attempts, then a floor of 1),
		// and copy the result back. Looping over the whole dataset for every attempt was the most expensive part of the model.
		quietly count if new_affiliate_flag == `yr' & dens == 0
		if r(N) > 0 {
			capture frame drop redraw
			quietly generate long _rid_redraw = _n
			frame put _rid_redraw p_start transition_in transition_out dens if new_affiliate_flag == `yr' & dens == 0, into(redraw)
			frame redraw {
				quietly generate byte employed_state = .
				quietly generate byte months_worked_sim = 0
				quietly generate byte state_start = .
				forvalues attempt = 1/${max_retries} {
					quietly count if dens == 0
					if r(N) == 0 {
						continue, break
					}
					quietly replace employed_state    = (runiform() < p_start) if dens == 0
					quietly replace months_worked_sim = 0                      if dens == 0
					forvalues m = 1/12 {
						quietly replace months_worked_sim = months_worked_sim + employed_state if dens == 0
						quietly replace state_start = employed_state if dens == 0
						quietly replace employed_state = 0 if state_start == 1 & runiform() < transition_out & dens == 0
						quietly replace employed_state = 1 if state_start == 0 & runiform() < transition_in  & dens == 0
					}
					quietly replace dens = months_worked_sim if dens == 0
				}
				quietly replace dens = ${new_aff_min_months} if dens == 0		// Backstop (should be rare/never hit)
				keep _rid_redraw dens
			}
			quietly frlink 1:1 _rid_redraw, frame(redraw) generate(_lnk_redraw)
			quietly frget dens_redraw = dens, from(_lnk_redraw)
			quietly replace dens = dens_redraw if !missing(dens_redraw)
			drop _rid_redraw _lnk_redraw dens_redraw
			frame drop redraw
		}

		// The anchor targets the AVERAGE SHARE OF THE YEAR WORKED, not a year-end snapshot - so
		// the validation check below uses mean(dens)/12, the same quantity the bisection's
		// avg_share formula is built to predict, and the same quantity that directly determines
		// contribution_density.
		quietly summarize dens
		local achieved_avg_share = r(mean) / 12
		noisily display "Year-average employment rate: target=" %4.1f 100*${target_emp_rate} "%  achieved=" %4.1f 100*`achieved_avg_share' "%"
		// [Marola, 8 Dec 2026] NEW: contributors over the population by group: measured and stored in the first projection
		// year, shown against the share held in the later years (nothing when the option is off)
		if "${lm_cov_on}" == "1" prost_coverage_measure `yr'

		drop predict_xb_exit predict_xb_entry log_spell_length p_steadystate p_start employed_state months_worked_sim
		} // end if labor_market_mode


		*******************
		// Determine exit/reentry events, relative to last year's status - used for reporting
		// and for the wage-decile/spell_length updates below
		noisily display " "
		noisily display "Assigning wages to labour market entrants..."
		replace exiter    = (dens_last > 0 & dens == 0)
		replace reentrant = (dens_last == 0 & dens > 0)


		*******************
		// Update wage decile: 0 if not working at all this year; the person's reference decile
		// on reentry; otherwise carried forward from last year
		replace wage_decile = 0               if dens == 0
		replace wage_decile = wage_decile_ref if dens > 0 & reentrant == 1
		replace wage_decile = wage_decile_last if dens > 0 & reentrant == 0

		*******************
		// Update length of service (los, accrues by months actually worked), length of
		// affiliation (loa, accrues a full year regardless of work status), and contribution density
		replace los = los_last + dens	// Increment service by however many months were worked this year
		replace los_post = 0 if missing(los_post)
		if !missing(${db_accrual_reform_year}) {
			if `yr' >= ${db_accrual_reform_year} replace los_post = los_post + dens		// MOZ: service in the accrual-reform period
		}
		replace loa = loa_last + 12	// A full year of affiliation always elapses
		replace contribution_density = los / loa
		replace log_cod = log(max(contribution_density, ${density_log_floor}))

		// Update los-gap and pension-gap calculations
		replace los_gap = max(12 * db_min_service_req - los, 0) if pension_class == 1 // DB pension plan
		replace los_gap = max(12 * ${dc_min_service_req} - los, 0) if pension_class == 2 // DC pension plan
		replace pension_gap = max(age_gap, los_gap)

		*******************
		// Update spell_length: mirrors the "new spell" rule used to build this covariate in
		// "04 - Pre-processing - Estimate transition rates.do" - a partial year
		// (1-11 months) signals a mid-year transition and starts a new spell; so does
		// dens==loa (a brand-new affiliate's first, fully-worked year). A full year or a fully
		// idle year (for an existing spell) continues the current spell instead.
		//
		// A fresh spell starts at exactly 0, not at this year's dens, since the estimation
		// file's spell_length is LAGGED (excludes the current row's own dens). Continuing
		// spells use spell_last (the value carried into this year) plus this year's
		// now-realized dens, rather than the current spell_length variable, to avoid relying
		// on it not having been touched earlier in Stage 5.
		generate byte new_spell = (dens > 0 & dens < 12) | (dens == loa)
		replace spell_length = 0                   if new_spell
		replace spell_length = spell_last + dens   if !new_spell
		drop new_spell


		*******************
		// Assign wages
		// Exiters: capture their wage as wage_ref before losing it; no wage while not working
		replace wage_ref = wage_last if exiter == 1
		replace wage     = .         if dens == 0

		// Continuing workers: carry forward last year's wage (wage growth is applied below, annually)
		replace wage = wage_last if dens > 0 & reentrant == 0 & !missing(wage_last)

		// Reentrants: resume at the wage they left with, if known
		// Note: We give reentrants the same wage they left with so that we can assign wage penalties (in a later revision)
		replace wage = wage_ref if dens > 0 & reentrant == 1 & !missing(wage_ref)

		// New affiliates and reentrants/entrants with no wage history: sample a wage from the decile distribution
		// Note: bounded by the min and max of the decile
		replace wage = max(min(rnormal(wage_mean_decile, wage_sd_decile), wage_max_decile), wage_min_decile) if dens > 0 & missing(wage)
		// wages.rerank_entrants: the lifetime decile of this year's entrants from the wage they drew (blocks/wage_steps.do)
		prost_rerank_entrants `yr'

		*******************
		// Update the reference wage for re-entrants who didn't have a wage in the past
		tempvar wage_ref_update
		gegen `wage_ref_update' = max(wage_ref), by(id)
		replace wage_ref = `wage_ref_update' if missing(wage_ref)

		*******************
		// Drop the last year's-value reference columns joined in during Stage 2
		drop dens_last los_last loa_last spell_last wage_last wage_decile_last
			
			

		*******************		
		// Compute wage dynamics
		// Note: This is done annually and not monthly
			
		//	Merge in the wage growth database
		noisily display " "
		noisily display "Merging in the wage growth database..."
		capture drop wage_growth
		// Cap merge year so projection years beyond data use the last available growth rate
		capture drop year_merge
		generate year_merge = min(year, ${wage_growth_max_year})
		join wage_growth, from(${wage_growth_database}) by(year_merge) keep(1 3) nogenerate	// ftools version of merge [faster]
		drop year_merge
		
		// Get the user determined wage growth 
		// Note: this works as we only simulate one year at a time
		quietly summarize wage_growth 
		global wage_growth_user = r(mean) / 100
		replace debug_wage_growth_user = ${wage_growth_user}
			
		// wage_growth_method 2: one decile within sex and age for life, wage x (1 + aggregate growth) x step
		// (blocks/wage_steps.do); the life-cycle regression below is the old rule (method 1)
		if "${wage_growth_method}" == "2" prost_wage_steps
		else {
		//	Load in model parameters to compute relative wages
		//	Note: the model reads the variables it was estimated on: wage_decile (the system-wide decile, the same
		//	number as wage_decile_ref while working), gender and age_m (age capped at max_reliable_age)
		estimates restore lifecycle_stored
		
		// Compute maximum reliable age (so that older ages, where there are only a few observations do not skew results)
		replace age_m = min(age, ${max_reliable_age})

		
		// Predict relative wage
		capture drop relative_wage_growth
		predict relative_wage_growth if dens > 0, xb
		
		// Beyond the age range the model was estimated on, we have no evidence
		// for an age-specific growth differential. Topcoding age_m prevents the
		// cubic from being evaluated out of range, but it would otherwise still
		// apply whatever differential was fitted at the boundary indefinitely to
		// anyone who remains employed past that age. 
		replace relative_wage_growth = 100 if age > ${max_reliable_age} & !missing(relative_wage_growth)


		// Adjust global wage growth to reflect age-sex-decile profiles
		replace sim_wage_growth = wage_growth * relative_wage_growth / 100
	
		// Adjust wages
		replace wage     = wage     * (1 + (sim_wage_growth / 100))  if dens > 0
		}	// end of wage_growth_method 1

		**********
		// wages.female_wage_path (critique of Marola, 18 Nov 2026; folded in 24 Nov 2026): women's wages relative to men's,
		// as a multiple of the base-year gap (1 = the base-year gap). This year's step moves women's wages (and the wage
		// they return with) by the change of the path; the rescaling below keeps the average growth of the scenario.
		if "${fem_step_`yr'}" != "" {
			replace wage     = wage     * ${fem_step_`yr'} if gender == 2 & !missing(wage)
			replace wage_ref = wage_ref * ${fem_step_`yr'} if gender == 2 & !missing(wage_ref)
			if "${fem_level}" == "" global fem_level = 1
			global fem_level = ${fem_level} * ${fem_step_`yr'}
		}

		**********
		// Re-adjust wages to ensure that user-defined wage growth is obtained
		// Get the average wage of the sample (this year)
		quietly summarize wage
		// run.wage_average_over_months: the average over contributor-months (months worked as weights)
		if "${wage_by_months}" == "1" quietly summarize wage [aweight = dens] if dens > 0 & !missing(wage)
		local new_wage = r(mean)
		replace average_wage = `new_wage'

		// Compare to average wage of last year (defined earlier in the code)
		local wage_growth_obs = (`new_wage' / ${old_wage}) - 1

		// Compute aggregate adjustments
		global wage_adjustment = (1 + ${wage_growth_user}) / (1 + `wage_growth_obs')

		// Adjust wages to reflect user-defined aggregate wage growth
		// Note: For those not working, reference wages are grown by the economy-wide average
		replace wage     = wage     * ${wage_adjustment}
		replace wage_ref = wage_ref * (1 + ${wage_growth_user})
		// Closed workforce (labor_market_mode = 2): nobody leaves work before retiring, so the reference wage kept for
		// leavers is simply the current wage (used for the wage decile at retirement in Stage 14)
		if ${labor_market_mode} == 2 replace wage_ref = wage if !missing(wage)
		
		// Save the new wage as the old wage [we will use it for next year's wage adjustments]
		global old_wage = `new_wage' * ${wage_adjustment}	// the mean after the adjustment (before: the mean before it, which made growth zigzag)

		// wage_growth_method 2: the reports' wage decile is the system-wide decile of this year's wages
		if "${wage_growth_method}" == "2" prost_report_decile
end
