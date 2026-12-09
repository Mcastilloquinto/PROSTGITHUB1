*===================================================================================================
* PROSTv2 engine module: sim/new_affiliates.do
* Purpose : New affiliates of the year (all entrants, or hires up to the workforce target); scheme membership.
* Inputs  : affiliates<year>, wf_*, dc_year_start
* Outputs : new rows; id, pension_class, density_decile
* Origin  : legacy engine lines 2258-2382, copied verbatim on 16 Nov 2026.
* Program : prost_new_affiliates <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_new_affiliates
program define prost_new_affiliates
	args yr
		************************************************************************
		************************************************************************
		timer off 5
		timer on 6
		//	Stage 1 - Bring in the new affiliates
		//	Note: We start with the baseline observations and append the projected new affiliates
		display " "
		display "Adding new affiliates from ${affiliates`yr'}"
		global first_new = _N + 1					// First row of the new affiliates (they are appended at the end)
		if ${labor_market_mode} == 2 {
			//	Closed workforce: hires = target - workforce at the start of the year. The hires are a random draw (with
			//	replacement if needed) from this year's new-affiliate file, which gives their age, sex and wage-decile profile.
			quietly summarize weight if year == ${lastyear} & status == 1
			local wf_stock = r(sum)
			if `yr' == ${startyear} {
				global wf_level             = `wf_stock'		// The target path starts from the base-year workforce
				global wf_after_hires_last  = `wf_stock'		// No exits are known before the first projection year
			}
			if `yr' == ${startyear} {
				noisily display as text "Closed workforce: base-year workforce = " %12.0fc `wf_stock' " = " %6.3f 100 * `wf_stock' / ${wf_wap_pop_base} ///
					"% of the working-age population (the wap_share that keeps it constant)"
			}
			local wf_exits = max(${wf_after_hires_last} - `wf_stock', 0)	// Retirements and deaths during last year
			// The first rule given for the year: target_headcount, wap_share, replacement_ratio, pop_growth_mult, workforce_growth
			if !missing(${wf_target_`yr'}) {
				global wf_level = ${wf_target_`yr'}
				local wf_rule  = "target_headcount"
			}
			else if !missing(${wf_wap_`yr'}) {
				global wf_level = ${wf_wap_`yr'} / 100 * ${wf_wapn_`yr'}
				local wf_rule  = "wap_share " + string(${wf_wap_`yr'}, "%6.3f") + "% of " + string(${wf_wapn_`yr'}, "%12.0fc")
			}
			else if !missing(${wf_ratio_`yr'}) {
				global wf_level = `wf_stock' + ${wf_ratio_`yr'} * `wf_exits'
				local wf_rule  = "replacement_ratio"
			}
			else if !missing(${wf_popm_`yr'}) {
				global wf_level = ${wf_level} * (1 + ${wf_popm_`yr'} * ${wf_popg_`yr'} / 100)
				local wf_rule  = "pop_growth_mult " + string(${wf_popm_`yr'}, "%5.2f") + " x population growth " + string(${wf_popg_`yr'}, "%5.2f") + "%"
			}
			else {
				global wf_level = ${wf_level} * (1 + ${wf_growth_`yr'} / 100)
				local wf_rule  = "workforce_growth " + string(${wf_growth_`yr'}, "%5.2f") + "%"
			}
			noisily display as text "Closed workforce `yr': target = " %12.0fc ${wf_level} " (`wf_rule')"
			local wf_hires = max(${wf_level} - `wf_stock', 0)
			local w_new    = 100 / ${samplesize}						// Weight of a new affiliate (as in Step 1.1)
			local n_need   = round(`wf_hires' / `w_new')
			preserve
				use ${affiliates`yr'}, clear
				if _N == 0 & `n_need' > 0 {
					display as error "Closed workforce: no new-affiliate profile for `yr' (affiliation rates are all zero)"
					exit 459
				}
				if `n_need' > _N & _N > 0 {
					expand ceil(`n_need' / _N)
				}
				generate double _u_hire = runiform()
				sort _u_hire
				generate long _r_hire = _n
				drop if _r_hire > `n_need'
				drop _u_hire _r_hire
				prost_tempfile hires_yr
				save ${hires_yr}
			restore
			global wf_after_hires_last = `wf_stock' + `n_need' * `w_new'
			noisily display as text "Closed workforce `yr': start " %12.0fc `wf_stock' " | exits last year " %10.0fc `wf_exits' ///
				" | target " %12.0fc ${wf_level} " | hires " %10.0fc `n_need' * `w_new'
			append using ${hires_yr}
		}
		else {
			//	If not a closed workforce: Load in the generate affiliates
			//	(Switch of Marola, folded in 23 Nov 2026: labour_market.closed_group = a run without new entrants -
			//	short horizons, schemes closed to new members, the liabilities of today's members)
			if "${closed_group}" != "1" append using ${affiliates`yr'}
			// [Marola, 8 Dec 2026] NEW: labour_market.entry_within_population: new affiliates of a cell of age x sex enter
			// only up to the population of the cell not yet affiliated (program below). Off by default.
			if "${entry_cap}" == "1" & "${closed_group}" != "1" & _N >= ${first_new} prost_entry_within_population `yr'
		}
		global last_new = _N

		// Give new affiliates a new id number, above every id ever used. id_max is the highest id seen so far in the
		// run (people who retired or died have left the data, and the last row does not always hold the highest id:
		// without this a new affiliate could receive the id of someone who left).
		quietly summarize id in 1/${last_row}, meanonly
		if "${id_max}" == "" global id_max = r(max)
		if r(max) > ${id_max} & r(max) < . global id_max = r(max)
		local max_id = ${id_max}
		replace new_affiliate = 0
		if ${last_new} >= ${first_new} {
		replace new_affiliate_flag = `yr' if missing(id) in ${first_new}/${last_new}
		replace new_affiliate = 1		if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Flag for when someone becomes a new affiliate
		replace id = `max_id' + (_n - ${last_row}) if missing(id) in ${first_new}/${last_new}
		global id_max = `max_id' + (${last_new} - ${last_row})


		***************
		// Clean up the value for new affiliates
		// Note: new affiliates get a single row, tagged year == `yr', with these starting values
		// "last year" to reference (Stage 5 below defaults their *_last values to 0/missing).
		replace yob = year - age 				if new_affiliate_flag == `yr' in ${first_new}/${last_new}
		replace birthmonth = runiformint(1, 12) if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Unused in the annual model, kept for output-variable compatibility
		replace deathmonth = runiformint(1, 12) if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Unused in the annual model, kept for output-variable compatibility
		replace status = 1  	 				if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Everyone starts out alive
		replace wage_decile_ref = wage_decile  	if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Everyone is given a wage decile ot start
		// wage_growth_method 2: the drawn decile is the lifetime decile within sex and age (the entrant-wage table is ranked
		// within sex and age group), kept for life (blocks/wage_steps.do)
		if "${wage_growth_method}" == "2" replace wage_decile_life = wage_decile if new_affiliate_flag == `yr' in ${first_new}/${last_new}
		// Note: As new affiliated are created before we move the data forward, that start with zero values (which are then incremented later on)
		replace los = 6 		 				if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Length of service (months) - assume 6 months to start
		replace loa = 6 						if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Length of affiliation (months) - assume 6 months to start
		replace spell_length = 6				if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Duration in job or unemployment (months) - assume 6 months to start
		replace dens = 6						if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Placeholder: this year's months worked, drawn in Stage 5
		replace contribution_density = 1		if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Initial density is 1 until it is updated
		replace log_cod = 0 					if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Initial LN(density) is 0 until it is updated
		replace age_grp = floor(age / ${age_group_width}) * ${age_group_width}	if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Ensure that age group is populated
		replace months = 12						if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Ensure that number of months is populated
		// Note: density_decile is assigned below (conditional on wage_decile_ref, via the
		// baseyear-derived CDF), not here - see the block after pension-type assignment.


		***************
		// Assign to a pension type
		replace start_year = floor(max(`yr' - (loa / 12), 0))	if new_affiliate_flag == `yr' in ${first_new}/${last_new}
		// Limitation: the DB scheme is always the first scheme and the DC scheme the second
		// Assign pension type to DC if valid year
		replace pension_class = 2 				if new_affiliate_flag == `yr' & start_year >= ${dc_year_start} in ${first_new}/${last_new}	
		// Assign pension type to DB if valid year
		replace pension_class = 1 				if new_affiliate_flag == `yr' & start_year < ${dc_year_start} in ${first_new}/${last_new}		
		replace dc_pension_benefit = 0			if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// New affiliates start with no DC 
		replace iacc = 0	 					if new_affiliate_flag == `yr' in ${first_new}/${last_new}		// Initial invidual account balance


		
		***************
		// Assign density_decile by sampling from P(density_decile | wage_decile_ref), the
		// baseyear-derived conditional CDF built earlier (cdf_w_d locals) - rather than a
		// pure uniform assignment, since density and wage are correlated in the real
		// population. Draw ONE runiform() per person (u_decile) and compare it against the
		// cumulative thresholds in increasing order, stopping at the first d whose
		// threshold it clears (via the missing() guard) - this correctly implements
		// inverse-CDF sampling.
		generate double u_decile = runiform() in ${first_new}/${last_new}
		forvalues w = 1/10 {
			forvalues d = 1/10 {
				replace density_decile = `d' if missing(density_decile) & new_affiliate_flag == `yr' & ${wdec_key} == `w' & u_decile <= ${cdf_`w'_`d'} in ${first_new}/${last_new}
			} // end forvalues d
		} //  end forvalues w
		drop u_decile
		} // end if there are new affiliates
end


*---------------------------------------------------------------------------------------------------
* [Marola, 8 Dec 2026] NEW: prost_entry_within_population <year> (labour_market.entry_within_population).
* New affiliates = affiliation rate x population of the cell, whatever the cell's stock of affiliates: where the
* rates are high and affiliates stay affiliated for life (Mexico, men 41-49), affiliates reached 97-99% of the
* population and would pass it. Here the new rows of a cell of age x sex are kept up to the cell's room:
*     room = population of the year - affiliates alive at the start of the year who reach that age this year
* (in persons; rows weigh 100 / samplesize). The rows kept are a random draw within the cell; the number kept is
* room / weight, rounded at random (floor(room / weight + u), u uniform, one draw per cell). Pensioners who left the
* affiliate data are not subtracted (affiliation rates are close to zero at pension ages).
* Row order of the data is not changed (the draw is done in a frame and only the rows dropped change), so the
* draws of the later stages stay tied to the same people. Only called when the option is on.
*---------------------------------------------------------------------------------------------------
capture program drop prost_entry_within_population
program define prost_entry_within_population
	args yr
	local w_new  = 100 / ${samplesize}
	local yr_pop = min(`yr', ${population_max_year})
	capture frame drop _ecap_room
	capture frame drop _ecap_new

	// Room of each cell: population of the year - affiliates alive at the start of the year, at the age they reach
	frame put age gender weight if year == ${lastyear} & status == 1, into(_ecap_room)
	frame _ecap_room {
		quietly replace age = age + 1
		collapse (sum) stock = weight, by(age gender)
		prost_tempfile ecap_stock
		quietly save ${ecap_stock}
		// [Marola, 8 Dec 2026] CORRECTION: year must be loaded for the condition (run of 8 Dec: "year not found").
		// Was: use age gender pop if year == `yr_pop' using ${population_database}, clear
		use age gender pop year if year == `yr_pop' using ${population_database}, clear
		collapse (sum) pop, by(age gender)
		quietly merge 1:1 age gender using ${ecap_stock}, keep(1 3) nogenerate
		quietly replace stock = 0 if missing(stock)
		generate double room = max(pop - stock, 0)
	}

	// New rows of the year: random order within the cell, kept up to the room
	quietly generate long _ecap_row = _n
	quietly generate double _ecap_u = runiform() in ${first_new}/l
	frame put _ecap_row age gender _ecap_u in ${first_new}/l, into(_ecap_new)
	frame _ecap_new {
		quietly frlink m:1 age gender, frame(_ecap_room)
		quietly frget room = room, from(_ecap_room)
		quietly replace room = 0 if missing(room)
		sort age gender _ecap_u
		by age gender: generate long _k = _n
		by age gender: generate double _u_cell = runiform() if _n == 1
		by age gender: replace _u_cell = _u_cell[1]
		generate double _n_allow = floor(room / `w_new' + _u_cell)
		generate byte ecap_drop = (_k > _n_allow)
		quietly count
		local n_rows = r(N)
		quietly count if ecap_drop == 1
		local n_drop = r(N)
		by age gender: generate byte _capped = (_n == 1) * (_N > _n_allow[1])
		quietly count if _capped == 1
		local n_cells = r(N)
		keep _ecap_row ecap_drop
	}
	quietly frlink 1:1 _ecap_row, frame(_ecap_new) generate(_ecap_lnk)
	// [Marola, 8 Dec 2026] CORRECTION (run of 8 Dec 10:21: "_ecap_drop not found"): the flag is copied with the form
	// newvar = varname, as elsewhere in the engine, and without a leading underscore. Was:
	//	quietly frget _ecap_drop, from(_ecap_lnk)
	//	quietly drop if _ecap_drop == 1
	//	drop _ecap_row _ecap_u _ecap_lnk _ecap_drop
	quietly frget ecap_drop = ecap_drop, from(_ecap_lnk)
	quietly drop if ecap_drop == 1
	drop _ecap_row _ecap_u _ecap_lnk ecap_drop
	frame drop _ecap_new
	frame drop _ecap_room
	noisily display as text "New affiliates `yr' within the population (labour_market.entry_within_population): " ///
		%12.0fc `n_rows' * `w_new' " drawn, " %12.0fc `n_drop' * `w_new' " dropped in " `n_cells' " cells of age x sex where affiliates reach the population"
end
