*===================================================================================================
* PROSTv2 engine module: load/models_and_tables.do
* Purpose : Hazard models, retirement model or rate table, job categories.
* Inputs  : labor_market_mode, retirement_rule, job_cat_mode, compiled db_job_categories
* Outputs : stored estimates; tempfiles retire_rates_db, jc_shares; rr_*, jc_*
* Origin  : legacy engine lines 759-845, copied verbatim on 16 Nov 2026 (table reads changed to the compiled rule tables).
*===================================================================================================
* Program : prost_models_and_tables. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_models_and_tables
program define prost_models_and_tables
//	STEP 1.7
//	Load the labour market assumptions into memory
	cd "${transdir}"

	// Load the transition_in/transition_out hazard-rate models into memory (see
	// "04 - Pre-processing - Estimate transition rates.do"). Not used by a closed workforce (labor_market_mode = 2).
	if ${labor_market_mode} == 1 {
		estimates use "${job_exit_model}"
		estimates store job_exit_stored		// transition_out: monthly exit hazard

		estimates use "${job_entry_model}"
		estimates store job_entry_stored		// transition_in: monthly re-entry hazard

		// Models estimated on the lifetime decile within sex and age (wage_decile_life; Mexico\Code\00004) need the
		// variable that only wages.growth_method = lifetime_decile_steps creates: stop with a clear message otherwise
		foreach m in job_exit_stored job_entry_stored {
			estimates restore `m'
			local cn : colfullnames e(b)
			if strpos("`cn'", "wage_decile_life") & "${wage_growth_method}" != "2" {
				display as error "`m' reads wage_decile_life: set wages.growth_method: lifetime_decile_steps in the scenario"
				exit 198
			}
		}

		// Optional factors on the entry hazard by sex and age (labour_market.entry_hazard_factors, 18 Nov 2026):
		// file with columns gender, age, entry_factor; ages not listed keep factor 1
		if "${entry_factor_data}" != "" {
			cd "${indir}"
			import delimited "${entry_factor_data}", clear
			keep gender age entry_factor
			isid gender age
			prost_tempfile entry_factors_db
			save ${entry_factors_db}, replace
			cd "${transdir}"
		}
	}

	// Load the retirement model (annual probability that an eligible affiliate retires) - only if it is used
	// (see "08 - Pre-processing - Estimate retirement rates.do")
	if ${retirement_rule} == 2 {
		estimates use "${retirement_model}"
		estimates store retirement_stored
	}

	// MOZ: retirement rule 3 - table of annual retirement rates (year x gender x age)
	if ${retirement_rule} == 3 {
		cd "${indir}"
		import delimited "${retirement_rates_data}", clear
		// Key of the table: years from the normal retirement age of the year and sex (years_from_retage = age - retage),
		// so the rates move with the retirement age; a table by age (column age) is still accepted
		capture confirm variable years_from_retage
		global rr_by_retage = (_rc == 0)
		if ${rr_by_retage} rename years_from_retage rr_key
		else rename age rr_key
		keep year gender rr_key retirement_rate
		quietly summarize year, meanonly
		global rr_min_year = r(min)
		global rr_max_year = r(max)
		quietly summarize rr_key, meanonly
		global rr_max_key = r(max)
		// MOZ fix (12 Nov 2026): carry the last rate of each year and sex forward up to the largest key of the whole
		// table. Before, a year whose table ends below that key (2026+: ends at 0, 2025 goes to +5) had no rate for
		// keys above its own last one, so members who first qualify after the normal age did not retire until too_old_to_retire.
		bysort year gender (rr_key): generate byte _rr_last = (_n == _N)
		quietly count if _rr_last == 1 & rr_key < ${rr_max_key}
		if r(N) > 0 {
			expand ${rr_max_key} - rr_key + 1 if _rr_last == 1 & rr_key < ${rr_max_key}, generate(_rr_new)
			bysort year gender _rr_new (rr_key): replace rr_key = rr_key + _n if _rr_new == 1
			drop _rr_new
		}
		drop _rr_last
		isid year gender rr_key
		rename (year rr_key) (year_merge age_merge_rr)
		prost_tempfile retire_rates_db
		save ${retire_rates_db}, replace
	}

	// MOZ: job categories and their retirement age (compiled table db_job_categories), and the shares that
	// give new affiliates a category (step 10, by sex x wage decile)
	if ${job_cat_mode} == 1 {
		import delimited using "${paramdir}/db_job_categories.csv", clear asdouble varnames(1) case(preserve) encoding("utf-8")
		global n_job_cat = _N
		forvalues k = 1/${n_job_cat} {
			assert job_cat[`k'] == `k'
			global jc_retage_max_`k' = retage_max[`k']
		}
		quietly summarize from_year, meanonly
		global jc_from_year = r(min)
		noisily list, noobs clean
		import delimited using "${indir}/${job_cat_data}", clear
		global jc_pvars ""
		forvalues k = 1/${n_job_cat} {
			rename p`k' jc_p`k'
			global jc_pvars "${jc_pvars} jc_p`k'"
		}
		rename wage_decile wage_decile_ref
		keep gender wage_decile_ref ${jc_pvars}
		isid gender wage_decile_ref
		prost_tempfile jc_shares
		save ${jc_shares}, replace
	}

	// Unused alternative model specifications, kept for reference - not loaded.
end
