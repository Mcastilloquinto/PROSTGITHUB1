*===================================================================================================
* PROSTv2 engine module: load/presample_check.do
* Purpose : Load the base-year affiliates; detect pre-sampled data and the implied sample size.
* Inputs  : indir, baseyear_data, samplesize
* Outputs : tempfile baseyear_database; presampled, samplesize
* Origin  : legacy engine lines 402-427, copied verbatim on 16 Nov 2026.
* Program : prost_presample_check. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
*===================================================================================================
capture program drop prost_presample_check
program define prost_presample_check
timer on 2
// STEP 0.1 - Detect pre-sampling
//	If the input data was already sampled externally (e.g. synthetic data built at 1%),
//	a [weight] variable with values > 1 will exist in the baseyear file. In that case:
//	    - skip the sample command in Step 2 and the pensioner load to avoid double-sampling
//	    - override samplesize so that new affiliates (Step 1.1) receive the matching weight
//	If weight does not exist or equals 1, proceed with the default sample + generate weight logic

	//	Load the baseyear data into memory
	cd "${indir}"
	use "${baseyear_data}", clear
	prost_tempfile baseyear_database
	save ${baseyear_database}, replace	

	// Check to see if the data is presampled
	global presampled = 0
	capture confirm variable weight
	if _rc == 0 {
		summarize weight, meanonly
		if r(mean) > 1 {
			global presampled = 1
			global samplesize = 100 / r(mean)	// infer implied sampling rate from weight
		} // end if r(mean) loop
	} // end if _rc
	noisily display "Pre-sampling detected: ${presampled}  |  Effective samplesize: ${samplesize}"
end
