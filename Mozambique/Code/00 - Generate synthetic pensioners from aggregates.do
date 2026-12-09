/*******************************************************************************
Title:			Generate Synthetic Pensioner Dataset from Aggregate Targets
Description:	Samples individuals from pensioner microdata so that the synthetic file matches
				reported aggregates: the number of pensioners and, where reported, the pension
				spending (as a mean monthly benefit), in cells defined by the country.

ONE SAMPLING ENGINE, TARGETS BY COUNTRY (Section 0)
  The targets are read into one long table: cell variables, target_num (pensioners) and target_pen
  (mean monthly benefit; missing = no spending target). Two readers:
    target_source = "cells_dta"  (e.g. MEX): number and mean benefit by age x gender x pension type,
                   wide by pension type (numB-numG, penB-penG) in "001-Data Aggregates.dta":
                     1 = Old-age DB (B)  2 = Disability DB (C)  3 = Survivor DB (D)
                     4 = Old-age DC (E)  5 = Disability DC (F)  6 = Survivor DC (G)
    target_source = "total_xlsx" (e.g. MOZ): one cell. Sheet "pensioners" of the aggregates workbook,
                   items target_total (pensioners), target_spending (pension spending a year, local
                   currency; blank = none) and pay_periods (payments a year), so that
                   target_pen = target_spending / (pay_periods x target_total).
  A country with another layout only needs another reader that produces the same table.

SAMPLE SIZE AND WEIGHTS
  Each cell gets n = max(1, round(target_num x sample_fraction)) rows, each with weight target_num / n,
  so the weighted number of pensioners equals the target in every cell, whatever the fraction.

WHO IS DRAWN: expected copies e_i of each record of a cell, then a systematic draw with a random
  start over the records (sorted by pension type, sex and age, random order within): every record
  gets floor(e_i) or ceil(e_i) copies and the cell exactly n rows.
  - Coverage (cover_all = 1): when n >= the records of the cell, every record is kept once
    (e_i = 1 + extra_i) and only the n - records top-up draws are allocated; so every record of the
    file is in any sample at least as large as the file.
  - No spending target, or benefit_method = "rescale": the draws are spread evenly (extra_i equal).

HOW THE SPENDING TARGET IS MET (benefit_method)
  "sample"  (MOZ): benefits stay as recorded. The draws are tilted towards lower or higher benefits:
            extra_i proportional to exp(lambda x z_i), z_i = standardised ln(benefit), with lambda
            chosen (bisection) so that the expected mean benefit of the cell equals target_pen.
            Top-up (n >= records): only the n - records extra draws are tilted, and they must have
            the mean that brings the whole cell to target. Smaller sample (n < records): the whole
            draw is tilted, i.e. the target is scaled to the sample. If the required mean is outside
            the range of the cell's benefits, the draws stay even and the cell is reported.
            The systematic draw (over records sorted by benefit) hits the target up to sampling error,
            which is small at 100% (0.03% for MOZ) but larger for small samples (10%: about 1-4%);
            exact_spending = 1 removes it by rescaling the benefits of the cell by the remaining factor.
  "rescale" (MEX): even draws, then each cell's benefits are multiplied by target_pen / sample mean
            (relative dispersion unchanged), as in the original code.
  Note: tilting on the benefit changes the mix within a cell in the direction the spending target
  requires (e.g. more of the lower survivor pensions when the target mean is below the file's).

Cells with targets but no records (cells_dta) borrow the records of the nearest age (same gender and
pension type, else the other gender), as before. Records in cells without a target are dropped.

Inputs:  Input/<pensioners_file>, Input/<aggregates_file>, Input/wage_growth_<country>.csv (rebase only)
Output:  Input/<output_file>   (source_id = record of the pensioner file, id = new row id, weight)

Requires: official Stata 17 (Mata)
*******************************************************************************/

//	INITIALIZATION
	clear all
	pause on
	set trace off


// =============================================================================
//	SECTION 0: USER PARAMETERS
// =============================================================================

	local country = "MOZ"			// ISO3 code; the country block below sets the files and methods

	//	Final dataset size as a fraction of the reported number of pensioners (1 = one row per pensioner)
	local sample_fraction = 1
	local sample_name = round(100 * `sample_fraction')

	//	Random seed for reproducibility
	local seed = 12345

	//	File locations
	local rootdir = "C:\Users\Duncan\OneDrive\World Bank\Mozambique"	// Home folder of the model
	local indir = "`rootdir'\Inputs"

	//	General defaults (a country block overrides them)
	local cover_all      = 1			// 1 = when a cell's sample is at least its records, every record is kept at least once
	local exact_spending = 1			// "sample" method: 1 = remove the sampling error of the spending by a small rescale of benefits
	local base_year      = 2024
	local rebase         = 0			// 1 = move benefits from data_year to base_year with CPI (target_pen) - see below
	local data_year      = `base_year'

	if "`country'" == "MEX" {
		local target_source   = "cells_dta"
		local cellvars        = "age gender pension_id"
		local benefit_method  = "rescale"
		local pensioners_file = "pensioners_MEX.dta"
		local aggregates_file = "001-Data Aggregates.dta"
		local output_file     = "synthetic_pensioners_`sample_name'pct_sample.dta"
		local keep_vars       = "age gender pension_id pension_benefit startyear pension_class pension_type"	// "" = all
		//	The microdata and the aggregates are for data_year; rebase = 1 moves the target benefits to base_year
		//	with the cumulative CPI of wage_growth_<country>.csv (pensions in payment are indexed with prices)
		local rebase          = 1
		local data_year       = 2020
	}
	else if "`country'" == "MOZ" {
		local target_source   = "total_xlsx"
		local cellvars        = ""			// one cell: the whole file
		local benefit_method  = "sample"
		local pensioners_file = "MOZ_`base_year'_Pensioners.dta"			// From "00001 - MOZ - Clean pensioner Data.do"
		local aggregates_file = "MOZ_`base_year'_Data_Aggregates.xlsx"	// Sheet "pensioners": target_total, target_spending, pay_periods
		local output_file     = "synthetic_pensioners_MOZ_`sample_name'pct_sample.dta"
		local keep_vars       = ""			// all variables of the pensioner file
	}
	else {
		display as error "No settings for country `country' in Section 0"
		exit 198
	}
	local wage_growth_file = "wage_growth_`country'.csv"

	set seed `seed'


// =============================================================================
//	MATA: tilted allocation of the draws within each cell
// =============================================================================
//	Rows sorted by cell. For each cell: N records, n rows wanted (nv), target mean benefit (mv, missing = none).
//	Fills ev with the expected copies of each record. tilt = 0: even allocation.
mata:
void prost_alloc(string scalar cellv, string scalar bv, string scalar nv, string scalar mv, string scalar ev,
                 real scalar cover, real scalar tilt)
{
	real colvector c, b, nt, mt, e, bb, z, w, ee
	real scalar i, j, N, n0, m0, base, extra, target, lo, hi, lam, it, mz, sz, m, n_inf, n_tilt
	st_view(c = ., ., cellv)
	st_view(b = ., ., bv)
	st_view(nt = ., ., nv)
	st_view(mt = ., ., mv)
	st_view(e = ., ., ev)
	n_inf = 0
	n_tilt = 0
	i = 1
	while (i <= rows(c)) {
		j = i
		while (j < rows(c)) {
			if (c[j + 1] != c[i]) break
			j++
		}
		N  = j - i + 1
		n0 = nt[i]
		m0 = mt[i]
		bb = b[|i \ j|]
		if (cover & n0 >= N) {
			base   = 1
			extra  = n0 - N
			target = (extra > 0 ? (m0 * n0 - sum(bb)) / extra : .)
		}
		else {
			base   = 0
			extra  = n0
			target = m0
		}
		ee = J(N, 1, base + extra / N)
		if (tilt & extra > 0 & m0 < .) {
			if (target > min(bb) & target < max(bb)) {
				z  = ln(rowmax((bb, J(N, 1, 1e-6))))
				mz = mean(z)
				sz = sqrt(variance(z))
				if (sz > 0) z = (z :- mz) / sz
				lo = -50
				hi = 50
				for (it = 1; it <= 200; it++) {
					lam = (lo + hi) / 2
					w = exp(lam * z :- max(lam * z))
					m = sum(w :* bb) / sum(w)
					if (m < target) lo = lam
					else hi = lam
				}
				w  = exp(lam * z :- max(lam * z))
				ee = base :+ extra * w / sum(w)
				n_tilt++
			}
			else n_inf++
		}
		e[|i \ j|] = ee
		i = j + 1
	}
	st_numscalar("prost_n_tilt", n_tilt)
	st_numscalar("prost_n_inf", n_inf)
}
end


// =============================================================================
//	SECTION 1: REBASING INDEX (cells_dta countries whose data year differs from the base year)
// =============================================================================
	local cpi_index = 1
	if `rebase' == 1 {
		import delimited "`indir'/`wage_growth_file'", clear
		keep if iso3 == "`country'" & inrange(year, `data_year' + 1, `base_year')
		assert _N == `base_year' - `data_year'
		generate double ln_c = ln(1 + cpi / 100)
		quietly summarize ln_c
		local cpi_index = exp(r(sum))
		display as result "Rebasing `data_year' to `base_year': CPI index = " %6.4f `cpi_index'
		clear
	}


// =============================================================================
//	SECTION 2: TARGETS -> one long table (cell variables, target_num, target_pen)
// =============================================================================
	cd "`indir'"
	if "`target_source'" == "cells_dta" {
		use "`aggregates_file'", clear
		rename (numB penB numC penC numD penD numE penE numF penF numG penG) ///
			   (num1 pen1 num2 pen2 num3 pen3 num4 pen4 num5 pen5 num6 pen6)
		keep age gender num1 pen1 num2 pen2 num3 pen3 num4 pen4 num5 pen5 num6 pen6
		reshape long num pen, i(age gender) j(pension_id)
		rename (num pen) (target_num target_pen)
		replace target_pen = target_pen * `cpi_index'
		drop if missing(target_num) | target_num == 0
	}
	else if "`target_source'" == "total_xlsx" {
		import excel using "`aggregates_file'", sheet("pensioners") firstrow clear
		foreach it in target_total target_spending pay_periods {
			quietly summarize value if item == "`it'", meanonly
			local `it' = r(mean)
		}
		assert `target_total' > 0 & !missing(`target_total')
		clear
		set obs 1
		generate double target_num = `target_total'
		generate double target_pen = `target_spending' / (`pay_periods' * `target_total')	// missing if no spending target
		local pay_periods_chk = `pay_periods'
	}
	if "`cellvars'" == "" {
		generate byte _cell1 = 1
		local cellvars "_cell1"
	}
	generate double n_target = max(1, round(target_num * `sample_fraction'))
	tempfile targets
	save `targets'
	quietly summarize target_num, meanonly
	local tot_target_num = r(sum)
	generate double _sp = target_num * target_pen
	quietly summarize _sp, meanonly
	local tot_target_ben = cond(r(N) > 0, r(sum), .)
	display as result "Targets: " _N " cell(s), " %12.0fc `tot_target_num' " pensioners, monthly benefits " %16.0fc `tot_target_ben'


// =============================================================================
//	SECTION 3: POOL OF RECORDS
// =============================================================================
	use "`pensioners_file'", clear
	capture confirm variable pension_id
	if _rc != 0 {
		generate pension_id = .
		foreach t in B C D E F G {
			local k = strpos("BCDEFG", "`t'")
			replace pension_id = `k' if type == "`t'"
		}
	}
	capture drop source_id
	capture confirm variable id
	if _rc == 0 rename id source_id
	else generate long source_id = _n
	if "`keep_vars'" != "" keep source_id `keep_vars'
	capture drop weight
	if "`cellvars'" == "_cell1" generate byte _cell1 = 1
	foreach v of local cellvars {
		drop if missing(`v')
	}
	local n_file = _N
	tempfile indiv_pool
	save `indiv_pool'

	//	Cells with a target but no records (cells_dta: age x gender x pension type): borrow the records of the
	//	nearest age, same gender and pension type, else the other gender, re-labelled with the target age
	if "`cellvars'" == "age gender pension_id" {
		keep age gender pension_id
		duplicates drop
		tempfile pool_cells
		save `pool_cells'
		use `targets', clear
		merge 1:1 age gender pension_id using `pool_cells', keep(master) nogenerate
		keep age gender pension_id
		if _N > 0 {
			rename age target_age
			tempfile missing_cells
			save `missing_cells'
			joinby gender pension_id using `pool_cells'
			generate _diff = abs(target_age - age)
			bysort target_age gender pension_id (_diff age): keep if _n == 1
			rename age donor_age
			generate byte donor_gender = gender
			tempfile donors
			save `donors'
			use `missing_cells', clear
			merge 1:1 target_age gender pension_id using `donors', keep(master) nogenerate
			if _N > 0 {
				rename gender target_gender
				joinby pension_id using `pool_cells'
				generate _diff = abs(target_age - age)
				bysort target_age target_gender pension_id (_diff age): keep if _n == 1
				rename (age gender target_gender) (donor_age donor_gender gender)
				keep target_age gender pension_id donor_age donor_gender
				append using `donors'
				save `donors', replace
			}
			use `donors', clear
			keep target_age gender pension_id donor_age donor_gender
			rename (gender donor_age donor_gender) (target_gender age gender)
			joinby age gender pension_id using `indiv_pool'
			replace age = target_age
			replace gender = target_gender
			drop target_age target_gender
			display as text "Records borrowed for cells without data: " _N
			append using `indiv_pool'
			save `indiv_pool', replace
		}
	}


// =============================================================================
//	SECTION 4: DRAW
// =============================================================================
	use `indiv_pool', clear
	merge m:1 `cellvars' using `targets', keep(match) nogenerate
	display as text "Records in cells with a target: " _N " of " `n_file'

	//	Sort: cell, then pension type, sex and benefit (implicit stratification: every sample spans the benefit
	//	range evenly, which keeps the sampling error of the spending small), random order among equal benefits
	egen long _cell = group(`cellvars')
	generate double _u = runiform()
	generate double _bsamp = pension_benefit
	replace _bsamp = 0 if missing(_bsamp)
	sort _cell pension_type gender _bsamp _u

	//	Expected copies of each record
	generate double _e = .
	local tilt = ("`benefit_method'" == "sample")
	mata: prost_alloc("_cell", "_bsamp", "n_target", "target_pen", "_e", `cover_all', `tilt')
	if `tilt' display as result "Spending target met by tilting the draws in " prost_n_tilt " cell(s); not reachable by sampling in " prost_n_inf " cell(s)"

	//	Systematic draw with a random start per cell: floor(e) or ceil(e) copies, exactly n_target rows per cell
	by _cell: generate double _cum = sum(_e)
	by _cell: generate double _u0 = runiform() if _n == 1
	by _cell: replace _u0 = _u0[1]
	generate long _copies = floor(_cum + _u0) - floor(_cum - _e + _u0)
	drop if _copies < 1
	expand _copies
	drop _u _e _bsamp _cum _u0 _copies

	//	Benefits: rescale to the cell's target mean ("rescale")
	if "`benefit_method'" == "rescale" {
		bysort _cell: egen double _samp_pen = mean(pension_benefit)
		replace pension_benefit = pension_benefit * target_pen / _samp_pen if !missing(target_pen) & _samp_pen > 0
		drop _samp_pen
	}

	//	Weights: the weighted count of every cell equals its target
	bysort _cell: generate double weight = target_num / _N

	//	Exact spending ("sample", exact_spending = 1): the draw meets the target up to sampling error; the remaining
	//	difference is removed by a small rescale of the benefits of the cell (factor reported)
	if "`benefit_method'" == "sample" & `exact_spending' == 1 {
		bysort _cell: egen double _sb = total(weight * pension_benefit)
		generate double _fac = target_pen * target_num / _sb if !missing(target_pen) & _sb > 0
		quietly summarize _fac [aweight = weight]
		display as result "Exact spending: benefits rescaled by a factor of " %8.5f r(min) " to " %8.5f r(max)
		replace pension_benefit = pension_benefit * _fac if !missing(_fac)
		drop _sb _fac
	}


// =============================================================================
//	SECTION 5: CHECKS AND SAVE
// =============================================================================
	//	Coverage: every record of a cell whose sample is at least its number of records is in the sample
	preserve
		bysort _cell source_id: keep if _n == 1
		bysort _cell: generate long _n_distinct = _N
		keep _cell _n_distinct
		duplicates drop
		tempfile distinct
		save `distinct'
	restore
	preserve
		use `indiv_pool', clear
		merge m:1 `cellvars' using `targets', keep(match) nogenerate
		egen long _cell = group(`cellvars')
		bysort _cell: generate long _n_records = _N
		keep _cell _n_records n_target
		duplicates drop
		merge 1:1 _cell using `distinct', nogenerate
		count if n_target >= _n_records & _n_distinct < _n_records
		local n_uncovered = r(N)
		count if n_target >= _n_records
		local n_full = r(N)
	restore
	display as result "Cells with a sample at least their records: `n_full'; of these not fully covered: `n_uncovered'"
	if `cover_all' == 1 assert `n_uncovered' == 0

	//	Totals against the targets
	generate double _ben = weight * pension_benefit
	quietly summarize weight, meanonly
	local syn_num = r(sum)
	quietly summarize _ben, meanonly
	local syn_ben = r(sum)
	drop _ben
	quietly duplicates report source_id
	display as result _n "=== SYNTHETIC PENSIONERS (`country', `benefit_method') ==="
	display as result "Rows " %10.0fc _N " | distinct records " %10.0fc r(unique_value) " of " %10.0fc `n_file' " in the file"
	display as result "Pensioners (weighted) " %14.0fc `syn_num' "  target " %14.0fc `tot_target_num'
	display as result "Monthly benefits      " %14.0fc `syn_ben' "  target " %14.0fc `tot_target_ben' "  (" %6.2f 100 * (`syn_ben' / `tot_target_ben' - 1) "%)"
	if "`target_source'" == "total_xlsx" display as result "Spending a year (" `pay_periods_chk' " payments): " %16.0fc `syn_ben' * `pay_periods_chk'
	tabulate pension_type [aweight = weight]

	//	Per-cell check (cells_dta): differences from the targets in %
	if "`cellvars'" != "_cell1" {
		preserve
			collapse (sum) syn_num = weight (mean) syn_pen = pension_benefit [aweight = weight], by(`cellvars' target_num target_pen)
			generate diff_num_pct = 100 * (syn_num - target_num) / target_num
			generate diff_pen_pct = 100 * (syn_pen - target_pen) / target_pen
			summarize diff_num_pct diff_pen_pct
		restore
	}

	//	Save
	drop _cell target_num target_pen n_target
	capture drop _cell1
	sort pension_type gender age source_id
	generate long id = _n
	order id source_id
	label variable source_id "Record (id) in `pensioners_file'"
	label variable weight    "Pensioners represented by the row (cell target / rows of the cell)"
	compress
	cd "`indir'"
	save "`output_file'", replace
	display as result "Saved `output_file'"
