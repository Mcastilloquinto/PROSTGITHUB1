/*******************************************************************************
Title  : Impute the job category (career group) of each affiliate
Country: Mozambique (public sector - Funcionarios e Agentes do Estado)
Date   : 12 November 2026

Why: the April 2026 retirement law sets the retirement age at 65 for most public servants and up to
70 for careers considered strategic (diplomats, university lecturers, doctors, researchers; AIM,
30 April 2026). The retirement age of each category is in the sheet job_categories of the DB
parameter workbook (65 or 70). The affiliate input (ANEXO A and the synthetic base-year files
made from it) has no career field, so the career group is imputed from pay, age and sex.

Source: the Ministry file "Informacao dos Funcionarios e Agentes do Estado-29.04.2025.xlsx"
(Data; 369,201 staff, April 2025) has, for each worker, the career (CARREIRA), pay
(REMUNERACAO), sex and birth date. The sheet career_map of the DB parameter workbook gives the job
category of each of its 247 careers (edit it there and rerun this file).

Method:
  1. Each worker of the Ministry file gets the job category of the career.
  2. Cells: sex x age band (under 30, 30-39, 40-49, 50-59, 60+) x pay band (20 bands of equal size
     of the Ministry file, i.e. ventiles). Pay bands are positions in the pay distribution, not
     amounts, because REMUNERACAO and the ANEXO A wage are not the same pay definition.
  3. The band limits in meticais come from the same ventiles of the ANEXO A wage (base year 2024).
  4. Shares of the categories in each cell; cells with fewer than min_cell_n workers use the
     shares of sex x pay band.
  4b. Shares by sex x pay decile (no age), for new affiliates in the engine.
  5. Each affiliate of the files in augment_files gets job_cat drawn from the shares of its cell
     (fixed seed). The files are overwritten; a copy of each is kept once as *_before_jobcat.dta.

Outputs:
  Input\Defaults\careers\job_category_shares_MOZ.csv  (gender, age_band, wage_band, wage_lo,
      wage_hi, n, pooled, p1 ... pK): the shares used for the base-year affiliates
  Input\Defaults\careers\job_category_shares_decile_MOZ.csv  (gender, wage_decile, n, p1 ... pK):
      read by the MOZ engine for affiliates without job_cat (new affiliates), by their wage decile
  job_cat added to the files in augment_files
  Input\Defaults\careers\job_category_MOZ_log.log
*******************************************************************************/

	clear all
	set more off
	version 17

	local country       = "MOZ"
	local root          = "C:\Users\Duncan\OneDrive\World Bank\Mozambique"
	local indir         = "`root'\Inputs"
	local rawfile       = "`root'\Data\Informacao dos Funcionarios e Agentes do Estado-29.04.2025.xlsx"
	local parfile       = "`indir'\db_parameters_MOZ.xlsx"
	local outdir        = "`indir'\Defaults\careers"
	local baseyear      = 2024
	local n_wage_bands  = 20
	local min_cell_n    = 30
	local refwage_file  = "MOZ_2024_Contributors_AnexoA.dta"		// sets the band limits in meticais
	local augment_files = "synthetic_affiliates_MOZ_10pct_sample_annualized.dta synthetic_affiliates_MOZ_100pct_sample_annualized.dta"
	local seed          = 20261112

	capture mkdir "`outdir'"
	capture log close s10
	log using "`outdir'\job_category_`country'_log.log", replace text name(s10)

********************************************************************************
//	1. Career map from the parameter workbook
********************************************************************************
	import excel using "`parfile'", sheet("career_map") firstrow clear allstring
	keep carreira job_cat
	destring job_cat, replace
	assert job_cat >= 1 & job_cat == int(job_cat) & !missing(job_cat)
	quietly summarize job_cat, meanonly
	local n_cat = r(max)
	duplicates report carreira
	tempfile cmap
	save `cmap'

	import excel using "`parfile'", sheet("job_categories") firstrow clear
	list, noobs clean

********************************************************************************
//	2. Ministry file: career, pay, sex, age
********************************************************************************
	import excel using "`rawfile'", sheet("Sheet1") firstrow clear allstring
	describe, short
	rename (CARREIRA REMUNERACAO GENERO DATA_DE_NASCIMENTO) (carreira pay gender_str birth_str)
	destring pay, replace force
	generate byte gender = 1 if gender_str == "Masculino"
	replace       gender = 2 if gender_str == "Feminino"
	generate int  yob = real(substr(birth_str, 7, 4))
	generate int  age = `baseyear' - yob

	merge m:1 carreira using `cmap', keep(master match)
	count if _merge == 1
	if r(N) > 0 {
		display as error "Careers of the Ministry file missing from the career_map sheet:"
		tab carreira if _merge == 1, missing
	}
	drop _merge

	count
	count if missing(gender, age, pay, job_cat) | !inrange(age, 15, 75) | pay <= 0
	display "Records not used (missing sex, birth date, pay or career, or age outside 15-75): " r(N)
	keep if !missing(gender, age, pay, job_cat) & inrange(age, 15, 75) & pay > 0

	generate byte age_band = 1 + (age >= 30) + (age >= 40) + (age >= 50) + (age >= 60)
	label define age_band_lbl 1 "<30" 2 "30-39" 3 "40-49" 4 "50-59" 5 "60+"
	label values age_band age_band_lbl
	xtile wage_band = pay, nquantiles(`n_wage_bands')

	display _n "Job category of the Ministry file (all records used):"
	tab job_cat
	tab age_band job_cat, row nofreq
	tab wage_band job_cat, row nofreq
	tabstat pay, by(wage_band) statistics(min p50 max) nototal format(%10.0fc)
	tempfile mini
	save `mini'

********************************************************************************
//	3. Band limits in meticais from the ANEXO A wage (same ventiles)
********************************************************************************
	use wage using "`indir'\\`refwage_file'", clear
	_pctile wage, nquantiles(`n_wage_bands')
	clear
	set obs `n_wage_bands'
	generate byte   wage_band = _n
	generate double wage_lo = 0
	generate double wage_hi = .
	forvalues b = 1/`=`n_wage_bands' - 1' {
		replace wage_hi = r(r`b') if wage_band == `b'
		replace wage_lo = r(r`b') if wage_band == `b' + 1
	}
	format wage_lo wage_hi %12.0fc
	list, noobs clean
	tempfile limits
	save `limits'

********************************************************************************
//	4. Shares by cell, with the sex x pay band shares for thin cells
********************************************************************************
	use `mini', clear
	generate byte one = 1
	collapse (count) n = one, by(gender age_band wage_band job_cat)
	reshape wide n, i(gender age_band wage_band) j(job_cat)
	fillin gender age_band wage_band
	drop _fillin
	forvalues k = 1/`n_cat' {
		capture confirm variable n`k'
		if _rc generate n`k' = 0
		replace n`k' = 0 if missing(n`k')
	}
	egen long n = rowtotal(n1-n`n_cat')
	forvalues k = 1/`n_cat' {
		bysort gender wage_band: egen double m`k' = total(n`k')
	}
	egen long m = rowtotal(m1-m`n_cat')
	forvalues k = 1/`n_cat' {
		generate double p`k' = cond(n >= `min_cell_n', n`k' / n, m`k' / m)
	}
	generate byte pooled = (n < `min_cell_n')
	count if pooled
	display "Cells with fewer than `min_cell_n' workers (sex x pay band shares used): " r(N) " of " _N
	merge m:1 wage_band using `limits', nogenerate assert(match)
	keep gender age_band wage_band wage_lo wage_hi n pooled p1-p`n_cat'
	order gender age_band wage_band wage_lo wage_hi n pooled p1-p`n_cat'
	sort gender age_band wage_band
	egen double _psum = rowtotal(p1-p`n_cat')
	assert abs(_psum - 1) < 1e-9
	drop _psum
	export delimited using "`outdir'\job_category_shares_`country'.csv", replace nolabel	// age_band as 1-5 (<30, 30-39, 40-49, 50-59, 60+)
	tempfile shares
	save `shares'

********************************************************************************
//	4b. Shares by sex x pay decile, for new affiliates in the engine (no age)
//	The engine draws a new affiliate's wage decile uniformly (1-10), so with these shares the new affiliates
//	have the same share of each category as the Ministry file, concentrated in the top deciles.
********************************************************************************
	use `mini', clear
	xtile wage_decile = pay, nquantiles(10)
	generate byte one = 1
	collapse (count) n = one, by(gender wage_decile job_cat)
	reshape wide n, i(gender wage_decile) j(job_cat)
	fillin gender wage_decile
	drop _fillin
	forvalues k = 1/`n_cat' {
		capture confirm variable n`k'
		if _rc generate n`k' = 0
		replace n`k' = 0 if missing(n`k')
	}
	egen long n = rowtotal(n1-n`n_cat')
	assert n > 0
	forvalues k = 1/`n_cat' {
		generate double p`k' = n`k' / n
	}
	keep gender wage_decile n p1-p`n_cat'
	order gender wage_decile n p1-p`n_cat'
	sort gender wage_decile
	display _n "Shares by sex and pay decile (new affiliates in the engine):"
	list, noobs clean
	export delimited using "`outdir'\job_category_shares_decile_`country'.csv", replace nolabel

********************************************************************************
//	5. Add job_cat to the affiliate input files
********************************************************************************
	set seed `seed'
	foreach f of local augment_files {
		capture confirm file "`indir'\\`f'"
		if _rc {
			display as text "Not found, skipped: `f'"
			continue
		}
		local bak = subinstr("`f'", ".dta", "_before_jobcat.dta", 1)
		capture confirm file "`indir'\\`bak'"
		if _rc copy "`indir'\\`f'" "`indir'\\`bak'"

		use "`indir'\\`f'", clear
		capture drop job_cat
		tempvar row u
		generate long `row' = _n
		generate byte age_band = 1 + (age >= 30) + (age >= 40) + (age >= 50) + (age >= 60)
		generate byte wage_band = 1
		// pay band from the meticais limits
		preserve
		use `limits', clear
		forvalues b = 2/`n_wage_bands' {
			local lo`b' = wage_lo[`b']
		}
		restore
		forvalues b = 2/`n_wage_bands' {
			replace wage_band = `b' if wage >= `lo`b''
		}
		merge m:1 gender age_band wage_band using `shares', keep(master match) keepusing(p1-p`n_cat')
		assert _merge == 3
		drop _merge
		sort `row'
		generate double `u' = runiform()
		tempvar cum
		generate double `cum' = 0
		generate byte job_cat = .
		forvalues k = 1/`n_cat' {
			quietly replace `cum' = `cum' + p`k'
			quietly replace job_cat = `k' if missing(job_cat) & `u' < `cum'
		}
		quietly replace job_cat = `n_cat' if missing(job_cat)
		label variable job_cat "Job category (sheet job_categories: 1 other, 2 strategic career); imputed by step 10"
		drop p1-p`n_cat' age_band wage_band `u' `cum' `row'
		sort id
		display _n "`f':"
		tab job_cat [fweight = weight]
		tab gender job_cat [fweight = weight], row nofreq
		save "`indir'\\`f'", replace
	}

	log close s10
