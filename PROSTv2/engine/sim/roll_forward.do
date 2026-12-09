*===================================================================================================
* PROSTv2 engine module: sim/roll_forward.do
* Purpose : Move every continuing affiliate to this year; keep last year's values.
* Inputs  : -
* Outputs : *_last variables; row order (new affiliates first)
* Origin  : legacy engine lines 2383-2439, copied verbatim on 16 Nov 2026.
* Program : prost_roll_forward <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_roll_forward
program define prost_roll_forward
	args yr
		************************************************************************
		************************************************************************
		timer off 6
		timer on 7
		//	Stage 2 - Project existing dataset forward
		// 	Project the last observation for each individual forward
		// 	Note: At this point we have new affiliates for the new year, but not yet the existing population
		// Note: each affiliate has one row per year. Last year's values are kept in *_last
		//	variables for Stage 5 and dropped once Stage 5 is done with them.

		//	Snapshot last year's ending values for continuing affiliates (new affiliates have no
		//	year == `lastyear' row - Stage 5 below fills in their defaults: no prior work, no prior wage)
		//	Note: done in place. Continuing affiliates are the rows tagged year == `lastyear'; the new affiliates (appended
		//	in Stage 1) are already tagged year == `yr'. The *_last variables are copied from the row itself (no snapshot file,
		//	no duplicated rows, no join), and the row is moved on to `yr'.

		//	Previous year's average wage (start year only; used in Stage 3)
		if `yr' == ${startyear} {
			quietly summarize wage if year == ${lastyear}
			// run.wage_average_over_months: the average over contributor-months (months worked as weights)
			if "${wage_by_months}" == "1" quietly summarize wage [aweight = dens] if year == ${lastyear} & dens > 0
			global old_wage = r(mean)
			} // if year == `startyear'

		//	Keep only this year's rows: the continuing affiliates and the new affiliates
		drop if year != ${lastyear} & year != `yr'

		//	Last year's ending values. New affiliates default to zero prior service/tenure/months worked; wage_last/wage_decile_last
		//	stay missing, correctly signalling "no prior wage" (Stage 5 samples them a fresh wage).
		capture drop dens_last los_last loa_last spell_last wage_last wage_decile_last
		generate byte _continuing = (year == ${lastyear})
		clonevar dens_last        = dens
		clonevar los_last         = los
		clonevar loa_last         = loa
		clonevar spell_last       = spell_length
		clonevar wage_last        = wage
		clonevar wage_decile_last = wage_decile
		replace wage_last        = . if !_continuing
		replace wage_decile_last = . if !_continuing
		replace dens_last  = 0 if missing(dens_last)  | !_continuing
		replace los_last   = 0 if missing(los_last)   | !_continuing
		replace loa_last   = 0 if missing(loa_last)   | !_continuing
		replace spell_last = 0 if missing(spell_last) | !_continuing
		replace year = `yr' if _continuing

		//	Row order: the new affiliates first, then the continuing affiliates, so that the random draws are tied to the same people each run
		if ${last_new} >= ${first_new} {
			sort _continuing, stable
			} // end if new affiliates
		drop _continuing
		capture drop expanded


		// Update the labour market assumptions
		global turnover_target = ${turnover_`yr'}
		global emp_rate_target = ${emp_rate_target_`yr'}		// Direct employment-rate level target (1 = 100%) for this year
		// labour_market.target_ramp (H1): from the base-year rate to the file's target in a straight line over lm_ramp_years
		if "${lm_ramp_years}" != "" & "${lm_ramp_years}" != "0" {
			global emp_rate_target = ${lm_base_emp_rate} + (${emp_rate_target} - ${lm_base_emp_rate}) * min((`yr' - ${baseyear}) / ${lm_ramp_years}, 1)
			noisily display as text "Employment target `yr' (ramp from " %5.3f ${lm_base_emp_rate} " over ${lm_ramp_years} years): " %5.3f ${emp_rate_target}
		}
		// [Marola, 8 Dec 2026] NEW: labour_market.target_hold_base_rate: the target is the base-year rate in every year
		// (it overrides the ramp and the assumptions file's rate; the turnover target is still the file's)
		if "${lm_hold_base}" == "1" {
			global emp_rate_target = ${lm_base_emp_rate}
			noisily display as text "Employment target `yr' (held at the base-year rate): " %5.3f ${emp_rate_target}
		}
end
