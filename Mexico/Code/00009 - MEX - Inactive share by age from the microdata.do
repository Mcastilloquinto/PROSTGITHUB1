*===================================================================================================
* Mexico: affiliates without contributions in the data year, by age and sex, taken from the base-year microdata
* (Marola, 6 Dec 2026; rule changed the same day, see "Rule"; CHANGE 2 of 7 Dec 2026, see below)
*
* Why : 001-Data Aggregates.dta sets the affiliates of each age and sex (numA) as contributors / (1 - share inactive),
*       with a fixed schedule of shares: 30% at 16-18 ... 65% at 56, 70% at 57, 75% at 58, 80% at 59 and 90% at 60-74.
*       The jump from 80% to 90% at 60 doubles the affiliates per contributor (5 to 10) and makes the spike at age 60 of
*       the synthetic base file; the 90% gives 5.8 million inactive affiliates aged 60-74. The microdata have no spike.
* Rule: the contributors stay those of the aggregates (contrA + contrT). The affiliates without contributions are those of
*       the microdata, scaled with one factor per sex:
*         numA_new = contributors of the aggregates + S x (persons - contributors in the microdata)
*         S = contributors of the aggregates / contributors in the microdata, ages scale_age_min to scale_age_max
*       A cell with fewer than min_persons people in the microdata (ages 66-74 and the youngest ages) keeps the ratio
*       numA_new / contributors of the nearest age that has them, same sex.
*       First version of this file (same day): numA_new = contributors / (1 - share inactive of the microdata). Tested on
*       the base-year file: it still left a dip at 60-61 and a bump at 62-63 that the microdata do not have, because the
*       contributors of the aggregates fall at 59-61 faster than those of the microdata and dividing by a small share of
*       contributors (17-25% at 62-65) multiplies that difference by 4 to 6. Adding the inactive instead keeps the age
*       profile of the microdata for the inactive; any jump left comes from the contributors of the aggregates.
* CHANGE 2 (Marola, 7 Dec 2026): the contributors and the non-contributors of the microdata are counted in the month
*       of the aggregates (local ref_month; 12 = December), not over the whole data year.
*       Why: the contributors of the aggregates (contrA + contrT, 22.2 million) are the IMSS count of December. The rule
*       of 6 Dec compared them with the persons of the microdata who contributed in ANY month of the year, and added
*       only the persons with NO contribution in the whole year. In the microdata 40% of the persons contribute in
*       December, 50% in at least one month of the year and 50% in none. So the persons who contributed in the year
*       but not in December were left out, and S was 1.22 times too low: 44.7 million affiliates, against about 54.6
*       million with this change (aggregates: 57.5 million). The shares typed in the aggregates up to age 55 are the
*       December shares of the microdata (not contributing: 0.52 and 0.52 at age 30, 0.64 and 0.63 at age 40); they
*       differ from the microdata only from age 56.
*       Rule now: numA_new = contributors of the aggregates + S x (persons - persons contributing in December)
*                 S = contributors of the aggregates / persons contributing in December, ages scale_age_min to max
*       ref_month = 0 gives the rule of 6 Dec and its file names. Changed lines keep the original as a comment.
* Reads : baseyear_data_MEX.dta (monthly, 12 rows per person, data year 2020) and 001-Data Aggregates.dta, both in the
*         input folder set below (local indir)
* Writes: Mexico/Outputs/inactive_share_by_age_MEX_v3.csv  aggregate table by age and sex: persons, contributors and
*                                                 non-contributors of the microdata in the reference month, their share
*                                                 in the microdata, in the aggregates and with the new numA, numA old
*                                                 and new, where the new numA comes from; and, for information, the
*                                                 persons with a contribution in any month and the share with none
*         the input folder: 001-Data Aggregates - affiliates from microdata v3.dta  the aggregates with numA_new; every
*                                                 other column as in 001-Data Aggregates.dta
*         (with ref_month = 0: inactive_share_by_age_MEX.csv and 001-Data Aggregates - inactive from microdata.dta)
*         001-Data Aggregates.dta is not changed. Shares of cells with fewer than 5 people are not written.
* Limit : the microdata start in 1997. People who stopped contributing before 1997 are not in them, so at high ages the
*         inactive are a lower bound. The microdata have nobody above 65: ages 66-74 keep the ratio of age 65.
* Next  : 00010 (synthetic base year with this file), 00011 (to annual), then the scenario
*         scenarios/MEX/pia_tests/MEX_v3_rates_cons_pia_diag.yaml.
*===================================================================================================
	clear all
	set more off

	local root          "C:/Users/WB542352/PROST2_Project-main"
	local indir         "`root'/Mexico/Inputs"			// folder with baseyear_data_MEX.dta and 001-Data Aggregates.dta
	local outdir        "`root'/Mexico/Outputs"
	local micro         "baseyear_data_MEX.dta"
	local aggr          "001-Data Aggregates.dta"
	* CHANGE 2 (Marola, 7 Dec 2026): month in which the contributors of the aggregates are counted (12 = December).
	* 0 = rule of 6 Dec (contributor = contributed in any month of the data year), with the file names of 6 Dec.
	*   ORIGINAL: local aggr_new      "001-Data Aggregates - inactive from microdata.dta"
	local ref_month     = 12
	if `ref_month' == 0 {
		local aggr_new  "001-Data Aggregates - inactive from microdata.dta"
		local table_out "inactive_share_by_age_MEX.csv"
	}
	else {
		local aggr_new  "001-Data Aggregates - affiliates from microdata v3.dta"
		local table_out "inactive_share_by_age_MEX_v3.csv"
	}
	local min_persons   = 30							// cells with fewer people take the ratio of the nearest age
	local scale_age_min = 25						// ages used for the scale factor S (as the retirement database, 00006)
	local scale_age_max = 54

	foreach f in micro aggr {
		capture confirm file "`indir'/``f''"
		if _rc {
			display as error "Not found: `indir'/``f''. Set the local indir to the folder that has it."
			exit 601
		}
	}
	capture mkdir "`outdir'"

	*** 1. Microdata: one row per person
	* CHANGE 2 (Marola, 7 Dec 2026): contributed = contributes in the reference month (ref_month > 0); contributed_any =
	* contributed in at least one month of the data year (what contributed was). inactive = persons not contributing in
	* the reference month; inactive_year = persons with no contribution in the year (for information).
	*   ORIGINAL: *** 1. Microdata: one row per person, contributed in at least one month of the data year
	*   ORIGINAL: bysort id: egen byte contributed = max(dens > 0 & !missing(dens))
	*   ORIGINAL: collapse (count) persons=id (sum) contributors=contributed, by(age gender)
	use id month age gender dens using "`indir'/`micro'", clear
	bysort id: egen byte contributed_any = max(dens > 0 & !missing(dens))
	if `ref_month' == 0 generate byte contributed = contributed_any
	else bysort id: egen byte contributed = max(dens > 0 & !missing(dens) & month == `ref_month')
	keep if month == 12
	collapse (count) persons=id (sum) contributors=contributed contributors_any=contributed_any, by(age gender)
	generate double inactive = persons - contributors
	generate double inactive_year = persons - contributors_any
	tempfile micro_cells
	save `micro_cells'

	*** 2. The aggregates and the microdata cells
	use "`indir'/`aggr'", clear
	generate double contr = contrA + contrT
	merge 1:1 age gender using `micro_cells', keep(1 3) nogenerate
	generate byte has_data = numA > 0 & !missing(numA) & persons >= `min_persons' & !missing(persons)

	*** 3. Scale factor S by sex: contributors of the aggregates / contributors of the microdata (in the reference month
	***    with CHANGE 2), ages scale_age_min-max
	generate byte _in_scale = has_data & inrange(age, `scale_age_min', `scale_age_max')
	bysort gender: egen double _c_aggr  = total(contr * _in_scale)
	bysort gender: egen double _c_micro = total(contributors * _in_scale)
	generate double scale = _c_aggr / _c_micro
	drop _in_scale _c_aggr _c_micro
	quietly count if missing(scale) | scale <= 0
	if r(N) > 0 {
		display as error "No scale factor for a sex: no cell with data at ages `scale_age_min'-`scale_age_max'."
		exit 459
	}

	*** 4. New numA: contributors of the aggregates + S x inactive of the microdata (with CHANGE 2: the persons not
	***    contributing in the reference month, which includes those who contributed in other months of the year)
	generate double numA_new = contr + scale * inactive if has_data
	generate str32 source = "microdata" if has_data

	*** 5. Cells with numA > 0 and no microdata (or fewer than min_persons people): ratio numA_new / contributors of
	***    the nearest age with data, same sex (the younger age if two are equally near)
	generate double _ratio = numA_new / contr if has_data & contr > 0
	generate long _row = _n
	preserve
		keep if has_data & !missing(_ratio)
		keep gender age _ratio
		rename (age _ratio) (donor_age donor_ratio)
		tempfile donors
		save `donors', emptyok
	restore
	preserve
		keep if !has_data & numA > 0 & !missing(numA)
		keep _row gender age
		joinby gender using `donors'
		generate _dist = abs(age - donor_age)
		bysort _row (_dist donor_age): keep if _n == 1
		keep _row donor_age donor_ratio
		tempfile nearest
		save `nearest', emptyok
	restore
	merge 1:1 _row using `nearest', nogenerate
	replace numA_new = contr * donor_ratio if !has_data & numA > 0 & !missing(numA) & !missing(donor_ratio)
	replace source   = "ratio of age " + string(donor_age) if !has_data & numA > 0 & !missing(numA) & !missing(donor_ratio)
	replace numA_new = numA if missing(numA_new)
	replace source   = "aggregates" if source == "" & numA > 0 & !missing(numA)
	replace source   = "no affiliates" if source == ""
	drop _ratio _row donor_age donor_ratio
	assert numA_new >= contr - 1e-6 if numA > 0 & !missing(numA)

	*** 6. Table to look at (aggregate figures only; shares of cells with fewer than 5 people are not written)
	generate double share_inactive_data = inactive / persons if persons >= 5 & !missing(persons)
	generate double share_inactive_aggr = cond(numA > 0, 1 - contr / numA, .)
	generate double share_inactive_new  = cond(numA_new > 0, 1 - contr / numA_new, .)
	* CHANGE 2 (Marola, 7 Dec 2026): two columns for information (persons with a contribution in any month of the year and
	* share with none), the reference month, and the file name of the table. contr (contributors of the aggregates) is
	* kept for the totals shown below and is not written to the table: before, it was dropped here and the two lines
	* that use it below read "contr" as the short name of "contributors" (the persons of the microdata), so the totals
	* of inactive affiliates aged 60-74 shown on screen were too high. Files were not affected.
	*   ORIGINAL: keep  age gender persons contributors inactive share_inactive_data share_inactive_aggr share_inactive_new numA numA_new scale source
	*   ORIGINAL: order age gender persons contributors inactive share_inactive_data share_inactive_aggr share_inactive_new numA numA_new scale source
	*   ORIGINAL: export delimited using "`outdir'/inactive_share_by_age_MEX.csv", replace
	generate double share_inactive_year_data = inactive_year / persons if persons >= 5 & !missing(persons)
	generate int ref_month = `ref_month'
	preserve
		keep if numA > 0 & !missing(numA)
		local cols age gender persons contributors inactive share_inactive_data share_inactive_aggr share_inactive_new numA numA_new scale source contributors_any share_inactive_year_data ref_month
		keep  `cols' contr
		order `cols'
		sort gender age
		export delimited `cols' using "`outdir'/`table_out'", replace
		display as text _n "Affiliates, ages 55-74: aggregates against the new rule"
		list gender age persons share_inactive_data share_inactive_aggr share_inactive_new numA numA_new source if inrange(age, 55, 74), ///
			sepby(gender) noobs abbreviate(20)
		generate double inact_old_60_74 = (numA - contr) * inrange(age, 60, 74)
		generate double inact_new_60_74 = (numA_new - contr) * inrange(age, 60, 74)
		* CHANGE 2 (Marola, 7 Dec 2026): contributors of the aggregates in the totals, and the persons with a contribution
		* in the year that the new numA implies (cells with microdata: contributors + S x those who contributed in other
		* months; other cells: contributors only, so the total is a lower bound)
		*   ORIGINAL: collapse (sum) numA numA_new inact_old_60_74 inact_new_60_74 (mean) scale, by(gender)
		generate double contr_aggr    = contr
		generate double active_in_year = contr + cond(source == "microdata", scale * (contributors_any - contributors), 0)
		collapse (sum) numA numA_new contr_aggr active_in_year inact_old_60_74 inact_new_60_74 (mean) scale, by(gender)
		display as text _n "Affiliates, all ages, and inactive affiliates aged 60-74: aggregates against the new rule"
		format numA numA_new contr_aggr active_in_year inact_old_60_74 inact_new_60_74 %14.0fc
		list, noobs abbreviate(20)
	restore

	*** 7. The new aggregates file (only numA changes)
	replace numA = numA_new
	* CHANGE 2 (Marola, 7 Dec 2026): the new columns are dropped too; file name of the table
	*   ORIGINAL: drop contr persons contributors inactive has_data scale numA_new source share_inactive_data share_inactive_aggr share_inactive_new
	*   ORIGINAL: display as result _n "Written: `indir'/`aggr_new' and `outdir'/inactive_share_by_age_MEX.csv"
	drop contr persons contributors inactive has_data scale numA_new source share_inactive_data share_inactive_aggr share_inactive_new ///
		contributors_any inactive_year share_inactive_year_data ref_month
	save "`indir'/`aggr_new'", replace
	display as result _n "Written: `indir'/`aggr_new' and `outdir'/`table_out'"
