*===================================================================================================
* Build the 0.1% Mexican input files of the regression test from the 1% synthetic files.
*   do make_MEX_0p1pct_inputs.do "<Mozambique/Input folder>" "<PROSTv2/tests/golden/inputs/MEX folder>"
* A simple random 10% of the rows of each 1% file (fixed seed, rows first sorted on their id so the
* draw does not depend on the order of the file), with the weights multiplied by 10. The engine
* reads the sampling rate from the weights (100 / mean weight = 0.1).
* Run once; the two files it writes are part of the golden baseline (checksums in MANIFEST.md).
*===================================================================================================
	args indir outdir
	clear all
	set seed 20261117

	use "`indir'/synthetic_affiliates_1pct_sample_annualized.dta", clear
	isid id
	sort id
	sample 10
	replace weight = weight * 10
	sort id year
	compress
	save "`outdir'/synthetic_affiliates_MEX_0p1pct_sample_annualized.dta", replace
	summarize weight

	use "`indir'/synthetic_pensioners_1pct_sample.dta", clear
	sort id pension_id pension_type gender age source_id
	sample 10
	replace weight = weight * 10
	sort pension_type gender age source_id
	compress
	save "`outdir'/synthetic_pensioners_MEX_0p1pct_sample.dta", replace
	summarize weight
