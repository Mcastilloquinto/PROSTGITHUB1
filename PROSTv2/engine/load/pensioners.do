*===================================================================================================
* PROSTv2 engine module: load/pensioners.do
* Purpose : Base-year pensions in payment.
* Inputs  : pensioners_data
* Outputs : tempfile pensioners_database
* Origin  : legacy engine lines 620-630, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_pensioners. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_pensioners
program define prost_pensioners
//	STEP 1.3
//	Load the pensioners database into memory
	cd "${indir}"
	use "${pensioners_data}", clear
	prost_tempfile pensioners_database
	save ${pensioners_database}, replace	

//	Pension types: pension_type = 1 is an old-age pension (disability and survivor pensions are reserved)
end
