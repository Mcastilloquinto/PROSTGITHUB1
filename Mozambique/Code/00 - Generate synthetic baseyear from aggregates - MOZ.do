/*******************************************************************************
Title:			Generate Synthetic Baseyear Dataset from Aggregate Targets - MOZAMBIQUE
Description:	Builds the base-year contributor file for Mozambique's public-sector pension
				scheme (526,646 contributors) from:
				  - the Ministry of Public Administration records (ANEXO A, 500,897 people):
				    EVERY record is kept, with a weight of at least 1;
				  - the 2022 municipal records of Matola (713), Dondo (372) and Boane (176),
				    brought forward to 2024 (ages, service and salaries);
				  - draws from these files for the workers with no individual records
				    (municipal governments and public enterprises), following the INPS approach.
				Counterpart of "00 - Generate synthetic baseyear from aggregates.do" (Mexico): same
				kind of inputs (person-level microdata + a file of aggregates) and the same output
				(the one-row-per-person file the PROST model reads, with the same 18 variables).

Who fills which group (sheet fill_groups of the aggregates workbook)
  Maputo city municipal (3,070), Beira and Nampula municipal (3,684), public enterprises (3,350)
                                         <- random Ministry records (their weight rises above 1)
  8 provincial capitals (5,704)          <- random Matola records
  13 non-capital cities (4,836)          <- random Dondo records
  29 villages (5,104)                    <- random Boane records
  any rounding gap to 526,646            <- random Ministry records
  Draws are with replacement; a record's weight is 1 (Ministry) plus the number of times it is drawn.
  Nothing is re-weighted to match other tables: the reported tables are only compared (Section 6).

2022 municipal records brought to 2024
  age      = 2024 - year of birth (Boane: from the reported current age, which is more consistent
             than its birth dates); records older than max_age in 2025 are not used (report rule)
  service  = months from the admission date to 31 December 2024 (admission dates parsed from the
             mixed formats; fallbacks: admission year, or birth year + age at admission). Entry ages
             outside 18-65 get the median entry age of the same file.
  salary   = 2022 gross salary mapped to 2024 by quantile: its rank among the 2022 direct public
             workers (PS_Contributors.dta, gross monthly salary) is given the 2024 salary of the same
             rank in the Ministry file (base + seniority + adjustment). This carries the 2022 pay
             reform and two years of growth. wage_update = "factor" uses one growth factor instead.
             Salaries are floored at the 2024 civil-service minimum (8,758).

Inputs:
  Input/MOZ_2024_Contributors_AnexoA.dta                    Ministry records, one row per person, no weights
  Input/MOZ_2024_Data_Aggregates.xlsx                       target total, fill groups, reported tables
  Data/2022 Data/Matola_Contributors.dta, DONDO_Contributors.dta, BOANE_Contributors.dta
  Data/2022 Data/PS_Contributors.dta                   2022 direct public workers (salary mapping)

Outputs (Input folder):
  synthetic_affiliates_MOZ_<pct>pct_sample_annualized.dta     the file the model reads (baseyear_data)
  synthetic_weights_MOZ_<pct>pct_sample.dta                   weight of each source record
  synthetic_affiliates_MOZ_<pct>pct_sample_targets_check.xlsx groups and reported tables against the file

Requires: nothing beyond official Stata 17
*******************************************************************************/

//	INITIALIZATION
	clear all
	pause on
	set trace off
	version 17


// =============================================================================
//	SECTION 0: USER PARAMETERS
// =============================================================================

	//	Final dataset size as a fraction of the population of contributors.
	//	1.0 (default) = every Ministry record is in the file with weight >= 1, municipal records with
	//	the number of times they are drawn. < 1 = systematic sample of that fraction (weight 1/fraction;
	//	then not every Ministry record is kept).
	local sample_fraction = 1
	local sample_name = round(100 * `sample_fraction')

	//	Random seed for reproducibility
	local seed = 12345

	local country    = "MOZ"
	local base_year  = 2024
	local muni_year  = 2022				// Year of the municipal records

	//	Rules (same as the contributor preparation)
	local report_age_year = 2025			// Age above max_age in this year = erroneous record (INPS report)
	local max_age         = 70
	local min_entry_age   = 18
	local max_entry_age   = 65
	local civil_min_wage  = 8758			// 2024 civil-service minimum wage (MZN/month)

	//	Salary update 2022 -> 2024 for the municipal records
	local wage_update = "quantile"			// "quantile" = rank-to-rank mapping on the direct public workers; "factor" = one factor
	local wage_factor = 1.36				// used if wage_update = "factor" (median 2024 / median 2022 of the direct public workers)

	// File locations
	local rootdir = "C:\Users\Duncan\OneDrive\World Bank\Mozambique"	// Home folder of the model
	local indir   = "`rootdir'\Inputs"									// User inputs
	local munidir = "`rootdir'\Data\2022 Data"						// 2022 municipal and direct-worker files

	//	File paths
	local baseyear_file   "MOZ_`base_year'_Contributors_AnexoA.dta"
	local aggregates_file "MOZ_`base_year'_Data_Aggregates.xlsx"
	local ps2022_file     "PS_Contributors.dta"
	local output_file     "synthetic_affiliates_`country'_`sample_name'pct_sample_annualized.dta"
	local weight_file     "synthetic_weights_`country'_`sample_name'pct_sample.dta"
	local check_file      "synthetic_affiliates_`country'_`sample_name'pct_sample_targets_check.xlsx"

	set seed `seed'

	//	Convert a date variable to a daily date whatever its storage (%td, %tc, or string handled elsewhere)
	capture program drop to_daily
	program define to_daily
		args v
		local f : format `v'
		if strpos("`f'", "%tc") | strpos("`f'", "%tC") {
			replace `v' = dofc(`v')
		}
		format `v' %td
	end


// =============================================================================
//	SECTION 1: TARGETS
// =============================================================================

	cd "`indir'"
	import excel using "`aggregates_file'", sheet("total") firstrow clear
	quietly summarize value if item == "target_total", meanonly
	local target_total = r(mean)
	assert `target_total' > 0 & !missing(`target_total')

	import excel using "`aggregates_file'", sheet("fill_groups") firstrow clear
	keep group label count donor
	drop if missing(group)
	replace donor = strupper(strtrim(donor))
	assert inlist(donor, "MINISTRY", "MATOLA", "DONDO", "BOANE")
	sort group
	local n_groups = _N
	local fill_total = 0
	forvalues g = 1/`n_groups' {
		local g_label_`g' = label[`g']
		local g_count_`g' = count[`g']
		local g_donor_`g' = donor[`g']
		local fill_total = `fill_total' + count[`g']
	}
	tempfile groups
	save `groups'


// =============================================================================
//	SECTION 2: MINISTRY RECORDS (all kept, weight 1)
// =============================================================================

	use "`baseyear_file'", clear
	capture drop weight
	isid id
	keep id yob age gender pension_class year wage reference_wage los loa dens iacc spell_length status
	generate str8 source = "MINISTRY"
	local n_main = _N

	//	2024 salary percentiles of the Ministry file (for the salary mapping), 0.5% steps
	_pctile wage, nq(200)
	forvalues k = 1/199 {
		local q24_`k' = r(r`k')
	}
	quietly summarize wage, detail
	local q24_0   = r(min)
	local q24_200 = r(max)
	local med24   = r(p50)

	tempfile main
	save `main'


// =============================================================================
//	SECTION 3: 2022 MUNICIPAL RECORDS BROUGHT TO 2024
// =============================================================================

	//	--- 3a. Direct public workers 2022: salary ranks -----------------------------
	cd "`munidir'"
	use "`ps2022_file'", clear
	ds
	local v : word 7 of `r(varlist)'							// SALARIO BRUTO MENSAL (gross monthly salary)
	rename `v' w22
	keep if w22 > 0 & !missing(w22)
	quietly summarize w22, detail
	local med22 = r(p50)
	local n_ps  = _N
	keep w22
	generate byte _ps = 1
	tempfile ps22
	save `ps22'
	display as result "2022 direct public workers: " %9.0fc `n_ps' " salaries, median " %9.0fc `med22' ///
		" | 2024 Ministry median " %9.0fc `med24' " (ratio " %5.3f `med24' / `med22' ")"

	//	--- 3b. Matola (15 variables; dates are text in mixed formats) ----------------------
	use "Matola_Contributors.dta", clear
	ds
	assert `: word count `r(varlist)'' == 15
	rename (`r(varlist)') (nr sexo dob_s byear bi nuit adm_s adm_year adm_age age22 tsf w22 wproj wproja reserve)
	foreach d in dob adm {
		generate byte _lead = substr(`d'_s, 1, 1) == " "				// leading blank = m/d/yyyy export
		generate str20 _s = strtrim(`d'_s)
		generate long _dmy = daily(_s, "DMY")
		generate long _mdy = daily(_s, "MDY")
		generate long `d'_date = cond(_lead & !missing(_mdy), _mdy, cond(!missing(_dmy), _dmy, _mdy))
		drop _lead _s _dmy _mdy
	}
	replace dob_date = mdy(7, 1, byear) if (missing(dob_date) | year(dob_date) != byear) & !missing(byear)
	replace dob_date = mdy(7, 1, `muni_year' - age22) if missing(dob_date) & !missing(age22)
	replace adm_date = mdy(7, 1, adm_year) if (missing(adm_date) | year(adm_date) != adm_year) & !missing(adm_year)
	generate str8 source = "MATOLA"
	keep source sexo dob_date adm_date w22
	tempfile matola
	save `matola'

	//	--- 3c. Dondo (16 variables; dates are dates) ---------------------------------------
	use "DONDO_Contributors.dta", clear
	ds
	assert `: word count `r(varlist)'' == 16
	rename (`r(varlist)') (nr sexo dob_date bi nuit adm_date adm_age age22 ts_done w22 w22_annual tsf wproj wproja reserve surv)
	to_daily dob_date
	to_daily adm_date
	generate str8 source = "DONDO"
	keep source sexo dob_date adm_date w22
	tempfile dondo
	save `dondo'

	//	--- 3d. Boane (10 variables; admission dates unusable, age at admission reported) ----
	//	The birth dates disagree with the reported current age for a third of the records (by up to
	//	7 years, and some birth dates imply children), so age comes from the current age (2022) and the
	//	admission year from the year of birth + age at admission.
	use "BOANE_Contributors.dta", clear
	ds
	assert `: word count `r(varlist)'' == 10
	rename (`r(varlist)') (nr sexo dob_raw bi nuit adm_s adm_age age22 w22 career)
	generate long dob_date = mdy(7, 1, `muni_year' - age22)
	replace dob_date = mdy(month(dofc(dob_raw)), min(day(dofc(dob_raw)), 28), `muni_year' - age22) if strpos("`: format dob_raw'", "%tc") & !missing(dob_raw)
	replace dob_date = mdy(month(dob_raw), min(day(dob_raw), 28), `muni_year' - age22) if !strpos("`: format dob_raw'", "%tc") & !missing(dob_raw)
	generate long adm_date = mdy(7, 1, `muni_year' - age22 + adm_age)
	generate str8 source = "BOANE"
	keep source sexo dob_date adm_date w22
	append using `matola'
	append using `dondo'
	format dob_date adm_date %td

	//	--- 3e. Common treatment --------------------------------------------------------------
	generate long mid = _n
	generate byte gender = cond(strupper(strtrim(sexo)) == "M", 1, cond(strupper(strtrim(sexo)) == "F", 2, .))
	//	Missing gender (2 records): the female share of the same file
	bysort source: egen double _fsh = mean(gender == 2) if !missing(gender)
	bysort source (_fsh): replace _fsh = _fsh[1]
	replace gender = cond(runiform() < _fsh, 2, 1) if missing(gender)
	drop _fsh sexo
	sort mid

	generate int yob = year(dob_date)
	generate int age = `base_year' - yob
	count if `report_age_year' - yob > `max_age' | missing(yob)
	display as text "Municipal records not used (age above `max_age' in `report_age_year', or no birth year): " r(N)
	drop if `report_age_year' - yob > `max_age' | missing(yob)

	//	Entry date: feasible = entry age within limits and before the 2022 extract
	generate double adm_age_obs = (adm_date - dob_date) / 365.25
	generate byte adm_ok = inrange(adm_age_obs, `min_entry_age', `max_entry_age') & adm_date <= mdy(12, 31, `muni_year')
	bysort source: egen double _med_entry = median(cond(adm_ok, adm_age_obs, .))
	generate byte adm_imputed = !adm_ok
	replace adm_date = dob_date + round(min(_med_entry, `base_year' - yob - 1) * 365.25) if adm_imputed
	drop _med_entry
	tabulate source adm_imputed

	generate int loa = (`base_year' - year(adm_date)) * 12 + (12 - month(adm_date)) + 1
	replace loa = 1 if loa < 1
	generate int los = loa
	generate byte dens = 12
	generate double iacc = 0
	generate byte status = 1
	generate byte pension_class = 1
	generate int year = `base_year'
	generate int spell_length = los

	//	Salary 2022 -> 2024
	if "`wage_update'" == "quantile" {
		//	rank among the 2022 direct public workers (share of them earning at most this salary)
		preserve
			keep mid w22
			append using `ps22'
			replace _ps = 0 if missing(_ps)
			sort w22 _ps							// direct workers first among ties
			generate double _cum = sum(_ps == 1)
			keep if _ps == 0
			generate double p = _cum / `n_ps'
			keep mid p
			tempfile ranks
			save `ranks'
		restore
		merge 1:1 mid using `ranks', nogenerate assert(match)
		//	2024 salary at the same rank (linear interpolation between 0.5% points)
		generate double _k = min(max(p * 200, 0), 200)
		generate int _k0 = floor(_k)
		generate int _k1 = ceil(_k)
		generate double _w0 = .
		generate double _w1 = .
		forvalues k = 0/200 {
			replace _w0 = `q24_`k'' if _k0 == `k'
			replace _w1 = `q24_`k'' if _k1 == `k'
		}
		generate double wage = _w0 + (_k - _k0) * (_w1 - _w0)
		drop _k _k0 _k1 _w0 _w1
	}
	else {
		generate double wage = w22 * `wage_factor'
		generate double p = .
	}
	replace wage = max(wage, `civil_min_wage')
	generate double reference_wage = wage

	display as result _n "=== Municipal records brought to 2024 ==="
	tabstat age los w22 wage, by(source) statistics(n mean p50) columns(statistics) format(%9.1f)

	keep mid source yob age gender pension_class year wage reference_wage los loa dens iacc spell_length status
	tempfile muni
	save `muni'


// =============================================================================
//	SECTION 4: DRAWS FOR THE GROUPS WITHOUT RECORDS
// =============================================================================

	//	Donor pools, indexed 1..N within each source
	use `main', clear
	append using `muni'
	replace id = 1000000 + mid if missing(id)					// municipal records get ids above the Ministry range
	drop mid
	isid id
	generate double w = (source == "MINISTRY")					// every Ministry record counts once
	bysort source (id): generate long _k = _n
	bysort source (id): generate long _nsrc = _N

	//	The rounding gap to the target total is drawn from the Ministry records
	local gap = `target_total' - `n_main' - `fill_total'
	assert `gap' >= 0
	local n_groups_all = `n_groups' + (`gap' > 0)
	if `gap' > 0 {
		local g_label_`n_groups_all' = "Gap to the target total"
		local g_count_`n_groups_all' = `gap'
		local g_donor_`n_groups_all' = "MINISTRY"
	}

	forvalues g = 1/`n_groups_all' {
		local src = "`g_donor_`g''"
		quietly count if source == "`src'"
		local npool = r(N)
		assert `npool' > 0
		preserve
			clear
			set obs `g_count_`g''
			generate long _k = runiformint(1, `npool')
			contract _k, freq(_draws)
			generate str8 source = "`src'"
			tempfile draws
			save `draws'
		restore
		merge 1:1 source _k using `draws', keep(master match) nogenerate
		replace w = w + _draws if !missing(_draws)
		generate double w_g`g' = cond(missing(_draws), 0, _draws)		// weight from this group (for the checks)
		drop _draws
		display as text "Group `g' (`g_label_`g''): " %9.0fc `g_count_`g'' " drawn from " %9.0fc `npool' " `src' records"
	}
	drop _k _nsrc

	//	Municipal records never drawn do not enter the file
	drop if w == 0
	assert w >= 1
	quietly summarize w
	assert abs(r(sum) - `target_total') < 0.5
	display as result "Population represented: " %12.0fc r(sum) "   target: " %12.0fc `target_total'


// =============================================================================
//	SECTION 5: SYNTHETIC FILE
// =============================================================================

	//	Weights of the source records (counterpart of the Mexican weight file)
	preserve
		keep id source w
		rename w weight
		sort id
		save "`indir'/`weight_file'", replace
	restore

	if `sample_fraction' < 1 {
		//	Systematic sample with a random start along records ordered by source and id
		generate double _e = w * `sample_fraction'
		sort source id
		generate double _cum = sum(_e)
		local u0 = runiform()
		generate long _copies = floor(_cum + `u0') - floor(_cum - _e + `u0')
		keep if _copies > 0
		expand _copies
		generate double weight = 1 / `sample_fraction'
		drop _e _cum _copies
	}
	else {
		generate double weight = w
	}

	sort source id
	generate long new_id = _n
	tempfile synth
	save `synth'

	//	Wage deciles on the synthetic population
	xtile wage_decile_ref = wage [fweight = round(weight)], nq(10)
	generate wage_decile = wage_decile_ref if dens > 0
	bysort age gender: generate _ncell = _N
	egen wage_decile_age_sex = xtile(wage), nq(10) by(age gender)
	replace wage_decile_age_sex = wage_decile_ref if _ncell < 20		// too few people for within-cell deciles
	drop _ncell

	label define pension_classLAB 1 "DB" 2 "DC", replace
	label values pension_class pension_classLAB
	label values gender										// numeric codes only, as in the Mexican file

	preserve
		replace id = new_id
		keep age gender id pension_class yob year wage_decile_ref los loa iacc status spell_length ///
			dens weight wage reference_wage wage_decile wage_decile_age_sex
		order age gender id pension_class yob year wage_decile_ref los loa iacc status spell_length ///
			dens weight wage reference_wage wage_decile wage_decile_age_sex
		assert !missing(age, gender, id, pension_class, yob, year, wage_decile_ref, los, loa, iacc, status, ///
			spell_length, dens, weight, wage, reference_wage, wage_decile_age_sex)
		isid id
		sort id
		compress
		save "`indir'/`output_file'", replace
		quietly summarize weight
		display as result _n "Synthetic dataset saved to: `output_file'" _n ///
			"Rows: " %10.0fc _N "   represented (sum of weights): " %12.0fc r(sum) "   target: " %12.0fc `target_total'
	restore


// =============================================================================
//	SECTION 6: VERIFICATION
// =============================================================================

	tempfile check

	//	(a) Groups: drawn weight against the target count, and the Ministry records themselves
	preserve
		clear
		local rows = `n_groups_all' + 2
		set obs `rows'
		generate str20 table = "Groups"
		generate str60 cell = ""
		generate double target = .
		generate double synthetic = .
		tempfile grp
		save `grp'
	restore
	preserve
		quietly count if source == "MINISTRY"
		local nm = r(N)
		quietly summarize weight
		local tw = r(sum)
		forvalues g = 1/`n_groups_all' {
			quietly summarize w_g`g'
			local s_`g' = r(sum)
		}
		use `grp', clear
		replace cell = "Ministry records (each counted once)" in 1
		replace target = `n_main' in 1
		replace synthetic = `nm' in 1
		forvalues g = 1/`n_groups_all' {
			replace cell = "`g_label_`g'' (`g_donor_`g'')" in `=`g' + 1'
			replace target = `g_count_`g'' in `=`g' + 1'
			replace synthetic = `s_`g'' in `=`g' + 1'
		}
		replace cell = "Total" in `rows'
		replace target = `target_total' in `rows'
		replace synthetic = `tw' in `rows'
		save `check', replace
	restore

	//	(b) Reported tables (information only - nothing is matched to them)
	import excel using "`indir'/`aggregates_file'", sheet("sex_wage") firstrow clear
	keep bracket wage_upper men women
	drop if missing(bracket)
	sort bracket
	local n_wbr = _N
	forvalues b = 1/`n_wbr' {
		local wup_`b' = wage_upper[`b']
	}
	rename (men women) (count1 count2)
	reshape long count, i(bracket) j(gender)
	quietly summarize count
	generate double target = count * `target_total' / r(sum)
	generate str60 cell = string(gender) + " / bracket " + string(bracket)
	generate str20 table = "Sex x salary (T5)"
	keep table cell target gender bracket
	tempfile t5
	save `t5'

	import excel using "`indir'/`aggregates_file'", sheet("sex_agegroup") firstrow clear
	keep group age_from age_to men women
	drop if missing(group)
	sort group
	local n_agr = _N
	forvalues g = 1/`n_agr' {
		local afrom_`g' = age_from[`g']
		local ato_`g'   = age_to[`g']
	}
	rename (men women) (count1 count2)
	reshape long count, i(group) j(gender)
	quietly summarize count
	generate double target = count * `target_total' / r(sum)
	generate str60 cell = string(gender) + " / age group " + string(group)
	generate str20 table = "Sex x age (DGR)"
	keep table cell target gender group
	tempfile dgr
	save `dgr'

	use `synth', clear
	generate byte bracket = .
	forvalues b = 1/`=`n_wbr' - 1' {
		replace bracket = `b' if missing(bracket) & wage <= `wup_`b''
	}
	replace bracket = `n_wbr' if missing(bracket)
	generate byte group = .
	forvalues g = 1/`n_agr' {
		replace group = `g' if inrange(age, `afrom_`g'', `ato_`g'')
	}
	replace group = 1 if missing(group) & age < `afrom_1'
	preserve
		collapse (sum) synthetic = weight, by(gender bracket)
		merge 1:1 gender bracket using `t5', nogenerate
		keep table cell target synthetic
		append using `check'
		save `check', replace
	restore
	preserve
		collapse (sum) synthetic = weight, by(gender group)
		merge 1:1 gender group using `dgr', nogenerate
		keep table cell target synthetic
		append using `check'
		save `check', replace
	restore

	//	(c) Population profile by source
	display as result _n "=== Population represented, by source ==="
	tabstat weight, by(source) statistics(n sum) format(%12.0fc)
	foreach v in age wage los {
		quietly summarize `v' [aweight = weight]
		display as text "Weighted mean `v': " %10.1f r(mean)
	}
	quietly summarize weight if gender == 2
	local wf = r(sum)
	quietly summarize weight
	display as text "Female share: " %6.4f `wf' / r(sum)

	use `check', clear
	replace synthetic = 0 if missing(synthetic)
	generate double diff_pct = 100 * (synthetic - target) / target
	order table cell target synthetic diff_pct
	display as result _n "=== VERIFICATION (groups must match; reported tables are information only) ==="
	list table cell target synthetic diff_pct, noobs sepby(table) abbreviate(20) string(60)
	export excel using "`indir'/`check_file'", sheet("check") firstrow(variables) replace
