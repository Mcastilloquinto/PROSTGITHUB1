/*******************************************************************************
Title: 			Estimate the survivor pension parameters (claim rate, multi-survivor share, spouse age gap)
Description:	For building PROST v2 pension model (Revised)

Purpose:
	Estimates the behavioural survivor parameters that the build script uses when
	db_survivor_mode = 2 ("1 - PROSTv2 - Build projection database - MOZ.do"):
		surv_claim_rate   probability that the death of an entitled member (old-age pensioner,
		                  or active member with the minimum service) leads to a survivor pension
		surv_multi_share  share of survivor pensions paid at surv_pct_multi (70%, several dependants) rather
		                  than surv_pct_single (50%, one dependant)
	The legal rules (surv_pct_single, surv_pct_multi, surv_pct_child, surv_family_cap) are read from
	the "survivor" sheet of the DB parameter workbook, which holds only policy. The record structure
	(surv_multi_n, surv_children) is a user input here and in the build script (keep them equal: the
	output records the values used, and the build script warns if they differ). The spouse age gap
	is a user input of the build script; the estimate below is only reported (spouse_gap_raw).

	Output (read by the build script through db_survivor_data):
		Input\Defaults\survivors\survivor_parameters_<country>.csv
	plus a table by year for checking:
		Input\Defaults\survivors\survivor_estimates_<country>_by_year.csv


The data problem:
	There is no link between a survivor pension and the person who died. We only have the
	stock of pensions in payment in the base year: old-age pensions and survivor pensions,
	each with sex, birth year, start year and amount; and the stock of contributors with
	sex, birth year, service and wage. The parameters are therefore estimated from flows
	rebuilt by year t (the same approach as step 07):

		new survivor pensions(t) = survivor pensions with start year t, alive in the base year, / f(t)
		deaths of pensioners(t)  = sum over old-age pensions started before t of  count / f(t) x q(age, sex, t)
		deaths of actives(t)     = sum over contributors with service >= minimum at t of  count / f(t) x q(age, sex, t)
		                           (+ the old-age pensioners who were still working at t, optional)

	f(t) = S(base year) / S(t) is the probability of surviving from year t to the base
	year (cohort survival from the observed mortality rates): someone alive in the base year
	stands for 1 / f(t) people at the start of year t, some of whom died in between.

	As in the model, a pensioner's death in year t gives a survivor pension from year t + 1
	(pen_death_lag = 1) and an active member's death a pension in year t (act_death_lag = 0).


Estimators:
	1. Records per death:  r = sum of new survivor pensions / sum of deaths, over the window.
	2. Share of survivor pensions paid at 70% (estimate_multi = 1), from the size of the pensions.
	   Baseline assumption (surv_multi_n = 1): each death gives ONE pension, to the spouse,
	   with or without children (never to children only). It pays p1 = surv_pct_single (50%)
	   with one dependant and pm = surv_pct_multi (70%) with several. With m = share at 70%
	   and B = pension of the deceased, the mean survivor pension is b = B x [(1 - m) p1 + m pm],
	   so with R = b / B:   m = (R - p1) / (pm - p1).
	   General case (n = surv_multi_n records when there are several survivors, sharing pm):
	       b = B x [(1 - m) p1 + m pm] / [(1 - m) + m n]
	   so  m = (p1 - R) / (R (n - 1) - (pm - p1)), which is the formula above when n = 1.
	   The estimate is kept only if it is within [0, 1].
	   p1 and pm are the shares after the family cap (surv_family_cap). Under the per-child rule
	   (surv_pct_child not blank) the family share is pm = pct_single + pct_child x surv_children.
	   B is the death-weighted mean pension of the deceased: the old-age pension for
	   pensioners and the pension accrued at death (accrual sheet) for active members.
	   estimate_multi = 0, or an estimate outside [0, 1], writes surv_multi_share_default instead.
	3. Claim rate: each claim gives (1 - m) + m n records (1 when n = 1), so
	       surv_claim_rate = r / [(1 - m) + m n]
	4. Sensitivity of m to the mix of deaths: the pension of a deceased pensioner averages
	   about MZN 12,000 and the pension accrued by a deceased active member about 35,000, so
	   B, and therefore m, depends on how many survivor pensions come from each. Pensioners'
	   deaths alone would give R above 0.7, active members' alone R below 0.5. The
	   estimate is only as good as the modelled mix (about 80% of deaths are pensioners').
	5. Spouse age gap: death-weighted mean age of the male deceased minus
	   the mean age of the adult female survivors at start, and the mean age of the adult
	   male survivors minus that of the female deceased, averaged with the number of
	   survivors as weights. This assumes the claim rate does not depend on the age of the
	   deceased; in practice the old deceased leave fewer eligible spouses, so the gap comes
	   out far too large. It is reported only (spouse_gap_raw); the build script uses its user
	   input db_surv_spouse_gap.

	The output always holds surv_claim_rate and surv_multi_share (multi_share_source says whether
	the share was estimated or is the default), and the surv_multi_n and surv_children assumed.


Identification limits (read before using the results):
	1. Survivor pensions of children end at surv_child_end_age, so children who started
	   before the base year and have since aged out are not in the stock. Their share
	   (reported by year) is understated for early start years.
	2. Start years come from the approval or fixation year and can lag the death.
	3. Deaths of disability pensioners and of members with less than the minimum service
	   are not counted; any survivor pensions they create raise the estimated claim rate.
	4. The multi-survivor share relies on the deceased in each year having the same mean
	   pension as the average of those modelled to die; treat it as a rough estimate.
	5. Ages above max_reliable_age in the pensioner file are capped, since the back-cast
	   multiplies them by 1 / f(t) at very high mortality. The pensioner prep now imputes the
	   two fill-in birth dates (patterns A and B), which leaves 504 pensioners above 95
	   (3,192 before). Most of those fit neither pattern but look doubtful too (median age
	   at approval 77, many 1 January birthdays). Without the cap they still raise the
	   2021 deaths by half (pensions per death 2021-23: 0.25 / 0.44 / 0.45, against
	   0.37 / 0.54 / 0.48 with the cap), so the cap is kept.
	   Results (Nov 2026): cap 95 -> claim 0.46, share at 70% 0.51; no cap -> 0.36, 0.91.
	   With the mortality tables by age reached (11 Nov 2026; rates 2-5% lower), cap 95 -> claim 0.49, share at 70% 0.48.
	6. The back-cast uses population mortality (the same rates as the model). The further a
	   year is from the base year, the more the restated deaths depend on those rates: with
	   a 2015-2023 window the survivor pensions per death rise from 0.09 to 0.37, which says
	   the back-cast overstates early deaths (pensioners probably live longer than the
	   population). Hence the short default window.
	7. The base year is a partial year (the pensioner file is for September): it is left
	   out of the window, and survival is taken to the start of the base year.

*******************************************************************************/

//	INITIALIZATION
	clear all
	set more off

//	Country iso3 code
	local country  = "MOZ"

//	FOLDERS
	local rootdir 	= "C:\Users\Duncan\OneDrive\World Bank\Mozambique"	// Home folder of the model
	local indir		= "`rootdir'\Inputs"
	local mortdir 	= "`rootdir'\Inputs\Defaults\mortality_obs"
	local survdir 	= "`rootdir'\Inputs\Defaults\survivors"

//	INPUT FILES
	local pensioners_data 	= "MOZ_2024_Pensioners.dta"								// Pensions in payment (pension_type 1 = old-age, 3 = survivor)
	local affiliates_data	= "synthetic_affiliates_MOZ_100pct_sample_annualized.dta"	// Contributors in the base year (weight, los in months, wage)
	local mortality_data 	= "mortality_obs_`country'.csv"							// Observed mortality rates (wide by year)
	local db_parameters_data = "db_parameters_`country'.xlsx"						// Sheets "survivor" (legal rules) and "accrual"

//	PARAMETERS
	local baseyear 			= 2024		// Year of the stock data
	local est_start 		= 2021		// Window of start years of the survivor pensions used in the estimates. Keep it short: the
									// back-cast of deaths grows with the distance to the base year (see the table by year)
	local est_end 			= 2023		// (the base year is partial: leave it out)
	local min_service 		= 15		// Minimum service (years) for a survivor pension on the death of an active member
	local pen_death_lag 	= 1			// Years between the death of a pensioner and the start of the survivor pension (model: 1)
	local act_death_lag 	= 0			// Same for the death of an active member (model: 0)
	local include_later_retirees = 1	// 1 = old-age pensioners who started after t count as active members at t...
	local ret_service_assumed = 30		// ...if they had the minimum service at t, assuming this service at retirement
	local estimate_multi 	= 1			// 1 = estimate surv_multi_share from the pension amounts (kept only if within [0, 1]); 0 = default below
	local surv_multi_share_default = 0.3	// Used when the share is not estimated (or the estimate is outside [0, 1])
	local surv_multi_n 		= 1			// User input, as in the build script: records per family with several survivors (1 = one pension to the spouse)
	local surv_children 	= 2			// User input, as in the build script: children per family (per-child rule only)
	local adult_age 		= 18		// Survivors at least this old at start are treated as spouses (age gap)
	local max_reliable_age 	= 95		// Pensioners older than this in the base year are taken to be this old (ages above it are
									// doubtful birth dates; at mortality rates of 45-65% a year they would dominate the back-cast)

//	OUTPUT FILES
	local out_params 	= "survivor_parameters_`country'.csv"
	local out_by_year 	= "survivor_estimates_`country'_by_year.csv"

	local first_year = `est_start' - max(`pen_death_lag', `act_death_lag')


********************************************************************************
//	Legal rules and accrual formula from the DB parameter workbook (latest year)
	cd "`indir'"
	import excel using "`db_parameters_data'", sheet("survivor") firstrow clear
	quietly summarize year, meanonly
	keep if year == r(max)
	foreach v in surv_pct_single surv_pct_multi surv_pct_child surv_family_cap {
		capture confirm variable `v'
		if _rc generate double `v' = .
		quietly summarize `v', meanonly
		local `v' = r(mean)
	}
	if missing(`surv_family_cap') local surv_family_cap = 9		// blank = no cap
	// Shares of the deceased's pension after the family cap: one survivor (p1), a family with several (pm)
	local p1 = min(`surv_pct_single', `surv_family_cap')
	if missing(`surv_pct_child') local pm = min(`surv_pct_multi', `surv_family_cap')
	else local pm = min(`surv_pct_single' + `surv_pct_child' * `surv_children', `surv_family_cap')
	display as text "Legal rules: one survivor " `p1' ", several " `pm' " in " `surv_multi_n' " record(s)"

	import excel using "`db_parameters_data'", sheet("accrual") firstrow clear
	quietly summarize year, meanonly
	keep if year == r(max) & bracket == 1
	foreach v in standard_rate late_bonus accrual_max {
		quietly summarize `v', meanonly
		local `v' = r(mean)
	}


********************************************************************************
//	Observed mortality rates: one row per sex x age x year
	cd "`mortdir'"
	import delimited "`mortality_data'", clear
	generate byte gender = .
	replace gender = 1 if sex == "male"
	replace gender = 2 if sex == "female"
	keep gender age y*
	reshape long y, i(gender age) j(year)
	rename y q
	quietly summarize age, meanonly
	local mort_max_age = r(max)
	quietly summarize year, meanonly
	local mort_max_year = r(max)
	rename (age year) (age_m year_m)
	tempfile mort
	save `mort'

//	Adds q (mortality in year t) and f (survival from the start of t to the start of the base year)
//	to cells with gender, yob and one row per year t (cell identifier: cell)
	capture program drop add_survival
	program define add_survival
		syntax, mort(string) maxage(integer) maxyear(integer) baseyear(integer)
		generate int age_t = year - yob
		generate int age_m = min(max(age_t, 0), `maxage')
		generate int year_m = min(year, `maxyear')
		merge m:1 gender age_m year_m using `mort', keep(1 3) nogenerate
		replace q = 0 if missing(q)
		// f(t) = product of (1 - q) over the years t .. base year - 1
		gsort cell -year
		by cell: generate double _lnS = sum(ln(1 - q) * (year < `baseyear'))
		generate double f = exp(_lnS)
		drop _lnS age_m year_m
		sort cell year
	end


********************************************************************************
//	1. New survivor pensions by start year
	cd "`indir'"
	use "`pensioners_data'", clear
	capture rename retire_year startyear
	keep if pension_type == 3 & !missing(yob, startyear, gender)
	replace yob = max(yob, `baseyear' - `max_reliable_age')
	generate double ben = pension_benefit * weight
	generate byte adult = (startyear - yob >= `adult_age')
	collapse (sum) n = weight ben, by(gender yob startyear adult)
	generate long cell = _n
	generate int nyrs = `baseyear' - startyear + 1
	keep if nyrs >= 1
	expand nyrs
	bysort cell: generate int year = startyear + _n - 1
	add_survival, mort(`mort') maxage(`mort_max_age') maxyear(`mort_max_year') baseyear(`baseyear')
	keep if year == startyear
	generate double R      = n / f								// new survivor pensions in t (restated for later deaths)
	generate double R_ben  = ben / f
	generate double R_ch   = R * (adult == 0)
	generate double R_f_ad = R * (adult == 1 & gender == 2)
	generate double R_m_ad = R * (adult == 1 & gender == 1)
	generate double A_f_ad = R_f_ad * age_t
	generate double A_m_ad = R_m_ad * age_t
	collapse (sum) R R_ben R_ch R_f_ad R_m_ad A_f_ad A_m_ad, by(year)
	tempfile surv
	save `surv'


********************************************************************************
//	2. Deaths of old-age pensioners (and of those still working who retire later)
	cd "`indir'"
	use "`pensioners_data'", clear
	capture rename retire_year startyear
	keep if pension_type == 1 & pension_benefit > 0 & !missing(pension_benefit, yob, startyear, gender)
	replace yob = max(yob, `baseyear' - `max_reliable_age')
	generate double ben = pension_benefit * weight
	collapse (sum) n = weight ben, by(gender yob startyear)
	generate long cell = _n
	generate int nyrs = `baseyear' - `first_year' + 1
	expand nyrs
	bysort cell: generate int year = `first_year' + _n - 1
	add_survival, mort(`mort') maxage(`mort_max_age') maxyear(`mort_max_year') baseyear(`baseyear')
	// Exposure as a pensioner: the full year after the start year, half of the start year
	generate double expo_pen = (year > startyear) + 0.5 * (year == startyear)
	// Exposure as an active member with the minimum service: years before the start year (and half of it)
	generate double expo_act = 0
	if `include_later_retirees' == 1 {
		replace expo_act = (year < startyear) + 0.5 * (year == startyear) if (startyear - year) <= (`ret_service_assumed' - `min_service')
	}
	generate double D       = n / f * q * expo_pen
	generate double D_ben   = ben / f * q * expo_pen
	generate double D_age   = D * age_t
	generate double Dl      = n / f * q * expo_act						// deaths while still working
	generate double Dl_ben  = ben / f * q * expo_act					// their pension is a proxy of the accrued one
	generate double Dl_age  = Dl * age_t
	foreach v in D D_age Dl Dl_age {
		generate double `v'_m = `v' * (gender == 1)
		generate double `v'_f = `v' * (gender == 2)
	}
	collapse (sum) D D_ben D_m D_f D_age_m D_age_f Dl Dl_ben Dl_m Dl_f Dl_age_m Dl_age_f, by(year)
	tempfile pen_deaths
	save `pen_deaths'


********************************************************************************
//	3. Deaths of active members with the minimum service
	cd "`indir'"
	use "`affiliates_data'", clear
	keep if !missing(yob, gender, los, wage)
	generate int svc = floor(los / 12)								// completed years of service at the end of the base year
	generate double wbill = wage * weight
	collapse (sum) n = weight wbill, by(gender yob svc)
	generate long cell = _n
	generate int nyrs = `baseyear' - `first_year' + 1
	expand nyrs
	bysort cell: generate int year = `first_year' + _n - 1
	add_survival, mort(`mort') maxage(`mort_max_age') maxyear(`mort_max_year') baseyear(`baseyear')
	generate int svc_t = svc - (`baseyear' - year)
	keep if svc_t >= `min_service'
	// Pension accrued at death: wage x (standard rate + late bonus x years above the minimum), capped
	generate double rr = min(`standard_rate' + `late_bonus' * (svc_t - `min_service'), `accrual_max')
	generate double Da      = n / f * q
	generate double Da_ben  = wbill / f * q * rr
	generate double Da_age  = Da * age_t
	foreach v in Da Da_age {
		generate double `v'_m = `v' * (gender == 1)
		generate double `v'_f = `v' * (gender == 2)
	}
	collapse (sum) Da Da_ben Da_m Da_f Da_age_m Da_age_f, by(year)
	tempfile act_deaths
	save `act_deaths'


********************************************************************************
//	4. Combine by start year of the survivor pension
	use `surv', clear
	keep if inrange(year, `est_start', `est_end')

	// Deaths of pensioners pen_death_lag years before
	generate int year_d = year - `pen_death_lag'
	preserve
		use `pen_deaths', clear
		keep year D D_ben D_m D_f D_age_m D_age_f
		rename year year_d
		tempfile pd
		save `pd'
	restore
	merge 1:1 year_d using `pd', keep(1 3) nogenerate
	drop year_d

	// Deaths of active members act_death_lag years before (contributors and later retirees)
	generate int year_d = year - `act_death_lag'
	preserve
		use `act_deaths', clear
		merge 1:1 year using `pen_deaths', keepusing(Dl Dl_ben Dl_m Dl_f Dl_age_m Dl_age_f) keep(1 3) nogenerate
		foreach v in Dl Dl_ben Dl_m Dl_f Dl_age_m Dl_age_f {
			replace `v' = 0 if missing(`v')
		}
		replace Da     = Da     + Dl
		replace Da_ben = Da_ben + Dl_ben
		replace Da_m   = Da_m   + Dl_m
		replace Da_f   = Da_f   + Dl_f
		replace Da_age_m = Da_age_m + Dl_age_m
		replace Da_age_f = Da_age_f + Dl_age_f
		keep year Da Da_ben Da_m Da_f Da_age_m Da_age_f
		rename year year_d
		tempfile ad
		save `ad'
	restore
	merge 1:1 year_d using `ad', keep(1 3) nogenerate
	drop year_d

	foreach v of varlist D* {
		replace `v' = 0 if missing(`v')
	}

	// Year by year (for checking)
	generate double deaths            = D + Da
	generate double records_per_death = R / deaths
	generate double child_share       = R_ch / R
	generate double female_share_adult = R_f_ad / (R_f_ad + R_m_ad)
	generate double benefit_ratio     = (R_ben / R) / ((D_ben + Da_ben) / deaths)


********************************************************************************
//	5. Estimates over the window
	foreach v in R R_ben R_ch R_f_ad R_m_ad A_f_ad A_m_ad D D_ben D_m D_f D_age_m D_age_f Da Da_ben Da_m Da_f Da_age_m Da_age_f {
		quietly summarize `v', meanonly
		local s_`v' = r(sum)
	}
	local deaths = `s_D' + `s_Da'
	local r_rec  = `s_R' / `deaths'

	// Multi-survivor share from the size of the survivor pensions
	local b_surv = `s_R_ben' / `s_R'
	local b_dec  = (`s_D_ben' + `s_Da_ben') / `deaths'
	local Rratio = `b_surv' / `b_dec'
	local nn = `surv_multi_n'
	local m_raw = (`p1' - `Rratio') / (`Rratio' * (`nn' - 1) - (`pm' - `p1'))
	local m = `surv_multi_share_default'
	local m_note = "default (estimate_multi = 0)"
	if `estimate_multi' == 1 {
		if inrange(`m_raw', 0, 1) {
			local m = `m_raw'
			local m_note = "estimated"
		}
		else local m_note = "default: the estimate is outside [0, 1]"
	}

	// Claim rate
	local claim = `r_rec' / ((1 - `m') + `m' * `nn')

	// Spouse age gap
	local age_dec_m = (`s_D_age_m' + `s_Da_age_m') / (`s_D_m' + `s_Da_m')
	local age_dec_f = (`s_D_age_f' + `s_Da_age_f') / (`s_D_f' + `s_Da_f')
	local age_sv_f  = `s_A_f_ad' / `s_R_f_ad'
	local age_sv_m  = `s_A_m_ad' / `s_R_m_ad'
	local gap_f = `age_dec_m' - (`age_sv_f' - `pen_death_lag' * `s_D' / `deaths')	// age of the widow at the death
	local gap_m = (`age_sv_m' - `pen_death_lag' * `s_D' / `deaths') - `age_dec_f'
	local gap = (`gap_f' * `s_R_f_ad' + `gap_m' * `s_R_m_ad') / (`s_R_f_ad' + `s_R_m_ad')

	display as text _n "SURVIVOR PARAMETERS, start years `est_start'-`est_end'"
	display as text "  New survivor pensions (restated)         " %12.0fc `s_R'
	display as text "  Deaths of entitled members               " %12.0fc `deaths' "  (pensioners " %10.0fc `s_D' ", active " %10.0fc `s_Da' ")"
	display as text "  Survivor pensions per death              " %8.4f `r_rec'
	display as text "  Mean survivor pension / pension of the deceased " %8.4f `Rratio' "  (survivor " %10.0fc `b_surv' ", deceased " %10.0fc `b_dec' ")"
	display as text "  Share paid at 70% (raw, used)            " %8.4f `m_raw' "  " %8.4f `m'
	display as text "  Claim rate                               " %8.4f `claim'
	display as text "  Children among new survivor pensions     " %8.4f `s_R_ch' / `s_R'
	display as text "  Women among adult survivors              " %8.4f `s_R_f_ad' / (`s_R_f_ad' + `s_R_m_ad') "  (men among the deceased " %6.4f (`s_D_m' + `s_Da_m') / `deaths' ")"
	display as text "  Mean age: male deceased " %5.1f `age_dec_m' ", female deceased " %5.1f `age_dec_f' ", widows " %5.1f `age_sv_f' ", widowers " %5.1f `age_sv_m'
	display as text "  Spouse age gap (widows, widowers, mean)  " %6.2f `gap_f' "  " %6.2f `gap_m' "  " %6.2f `gap' "  (reported only: the gap is a user input of the build script)"
	display as text "  Share paid at 70% used: `m_note'"


********************************************************************************
//	6. Save
	capture mkdir "`survdir'"
	cd "`survdir'"
	export delimited year R deaths D Da records_per_death child_share female_share_adult benefit_ratio ///
		using "`out_by_year'", replace

	clear
	set obs 1
	generate int    year             = `est_end'
	generate double surv_claim_rate  = `claim'
	generate double surv_multi_share = `m'
	generate str40  multi_share_source = "`m_note'"
	generate int    surv_multi_n     = `surv_multi_n'
	generate double surv_children    = `surv_children'
	generate double spouse_gap_raw   = `gap'
	generate double records_per_death = `r_rec'
	generate double multi_share_used = `m'
	generate double multi_share_raw  = `m_raw'
	generate double benefit_ratio    = `Rratio'
	generate double child_share      = `s_R_ch' / `s_R'
	generate int    window_start     = `est_start'
	generate int    window_end       = `est_end'
	export delimited using "`out_params'", replace
	list, clean noobs
