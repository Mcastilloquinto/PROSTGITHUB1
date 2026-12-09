/*******************************************************************************
WORLD BANK PROSTv2 PENSION ANALYSIS

Title:   Life-cycle wage profile and wages of new entrants for Albania (step C7 of the Albanian plan)
Country: Albania          Base year: 2022          Date: November 2026

Method: "Mozambique\05 - Pre-processing - Generate life cycle wage growth profiles.do",
data_mode = "snapshot" (one month of wages; no panel):
  1. A cubic age profile of log wages by sex, fitted on the June 2022 contributors (ages 18-65).
     Albanian change (AM5): only wages strictly between the minimum wage (32,000) and the ceiling
     (141,133): 27% of rows are at the minimum and would flatten the profile. The self-employed
     (urban and rural), whose base is the minimum wage, are left out of the fit.
  2. The growth from one age to the next, relative to aggregate wage growth G, normalised so that
     the workforce average is 100, fitted by sex on age (cubic) -> lifecycle_wages_ALB_cage.ster.
     G = 7% a year: the average nominal wage growth of the macro file 2023-2035 (7.4%), rounded.
  3. Entrant wages: the wages of recent entrants of the base-year file (affiliated for at most
     24 months, contributing), by sex x five-year age group x decile, with the pooling rules of the
     Mozambican script -> entrant_wages_ALB.csv.
Outputs: Albania/Inputs/Defaults/lifecycle wages/; log Albania/Outputs/ALB_lifecycle_wages.log
Seed: 20221
*******************************************************************************/
	clear all
	set more off
	local root      "C:\Users\Duncan\OneDrive\World Bank\Albania"
	local indir     "`root'\Inputs"
	local outdir    "`root'\Outputs"
	local lcdir     "`root'\Inputs\Defaults\lifecycle wages"
	capture mkdir "`lcdir'"
	capture log close
	log using "`outdir'\ALB_lifecycle_wages.log", replace text

	local min_wage   = 32000
	local ceiling    = 141133
	local G          = 0.07
	local min_age    = 15
	local max_reliable_age = 60
	local fit_min = 18
	local fit_max = 65

	// ---------------- 1-2. Life-cycle profile
	use age gender wage category using "`indir'\ALB_2022_Contributors_clean.dta", clear
	keep if category == 1 & wage > `min_wage' & wage < `ceiling' & inrange(age, `fit_min', `fit_max')
	generate double ln_w = ln(wage)
	regress ln_w i.gender##c.age##c.age##c.age
	tempfile people
	save `people'
	contract age gender, freq(n)
	tempfile counts
	save `counts'
	clear
	local n_ages = `max_reliable_age' + 1 - `min_age' + 1
	set obs `=2 * `n_ages''
	generate byte gender = 1 + (_n > `n_ages')
	bysort gender: generate int age = `min_age' - 1 + _n
	merge 1:1 age gender using `counts', keep(master match) nogenerate
	replace n = 0 if missing(n)
	generate int age_fit = min(max(age, `fit_min'), `fit_max' - 1)
	preserve
		replace age = age_fit
		predict double lnw0, xb
		replace age = age_fit + 1
		predict double lnw1, xb
		keep lnw0 lnw1
		generate long _row = _n
		tempfile fit
		save `fit'
	restore
	generate long _row = _n
	merge 1:1 _row using `fit', nogenerate
	generate double g = exp(lnw1 - lnw0) - 1
	quietly summarize g [aweight = n] if age <= `max_reliable_age'
	local g_mean = r(mean)
	generate double wage_growth_relative = 100 * (`G' + g) / (`G' + `g_mean')
	generate double age_m = min(age, `max_reliable_age')
	display as result "Workforce-average age effect " %6.3f 100 * `g_mean' "% a year"
	list gender age n g wage_growth_relative if mod(age, 5) == 0, noobs sepby(gender)
	regress wage_growth_relative i.gender##c.age_m##c.age_m##c.age_m [aweight = max(n, 1)]
	estimates save "`lcdir'\lifecycle_wages_ALB_cage", replace

	// ---------------- 3. Entrant wages (base-year file of 00004)
	set seed 20221
	use "`indir'\synthetic_affiliates_ALB_100pct_annualized.dta", clear
	generate int grp = min(max(floor(age / 5) * 5, 15), 60)
	preserve
		keep if dens > 0 & wage > 0 & !missing(wage)
		collapse (mean) wage_all = wage [aweight = weight], by(gender grp)
		tempfile all_mean
		save `all_mean'
	restore
	keep if loa <= 24 & dens > 0 & wage > 0 & !missing(wage, gender, age)
	keep gender age grp wage weight
	generate double _u = runiform()
	tempfile ent
	save `ent'
	display as result "Recent entrants (affiliated <= 24 months, contributing): " _N
	tempfile ent_out
	local first = 1
	forvalues g = 1/2 {
		forvalues a = 15(5)60 {
			use `ent', clear
			local src "sex x age group"
			quietly count if gender == `g' & grp == `a'
			if r(N) >= 100 keep if gender == `g' & grp == `a'
			else {
				quietly count if grp == `a'
				if r(N) >= 100 {
					keep if grp == `a'
					local src "both sexes"
				}
				else {
					local lo = `a'
					local n = 0
					while `n' < 100 & `lo' > 15 {
						local lo = `lo' - 5
						quietly count if gender == `g' & inrange(grp, `lo', `a')
						local n = r(N)
					}
					if `n' >= 100 {
						keep if gender == `g' & inrange(grp, `lo', `a')
						local src "same sex, ages `lo'-`=`a'+4'"
					}
					else local src "all entrants"
				}
			}
			sort wage _u
			quietly summarize weight
			generate double _cw = sum(weight) / r(sum)
			generate byte wage_decile = min(max(ceil(10 * _cw - 1e-9), 1), 10)
			collapse (mean) wage_mean = wage (sd) wage_sd = wage (min) wage_min = wage (max) wage_max = wage ///
				(count) n_records = wage [aweight = weight], by(wage_decile)
			tempfile cell
			save `cell'
			clear
			set obs 10
			generate byte wage_decile = _n
			merge 1:1 wage_decile using `cell', nogenerate
			foreach v in wage_mean wage_sd wage_min wage_max n_records {
				replace `v' = `v'[_n - 1] if missing(`v') & _n > 1
			}
			gsort -wage_decile
			foreach v in wage_mean wage_sd wage_min wage_max n_records {
				replace `v' = `v'[_n - 1] if missing(`v') & _n > 1
			}
			sort wage_decile
			replace wage_sd = 0 if missing(wage_sd)
			generate byte gender = `g'
			generate int age_grp = `a'
			generate str24 source = "`src'"
			if `first' == 0 append using `ent_out'
			save `ent_out', replace
			local first = 0
		}
	}
	use `ent_out', clear
	order gender age_grp wage_decile wage_mean wage_sd wage_min wage_max n_records source
	sort gender age_grp wage_decile
	export delimited using "`lcdir'\entrant_wages_ALB.csv", replace
	preserve
		collapse (mean) wage_entrant = wage_mean (first) source, by(gender age_grp)
		rename age_grp grp
		merge 1:1 gender grp using `all_mean', keep(master match) nogenerate
		generate ratio = wage_entrant / wage_all
		list gender grp wage_entrant wage_all ratio source, noobs sepby(gender)
	restore
	log close
