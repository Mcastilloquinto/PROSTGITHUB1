*===================================================================================================
* PROSTv2 engine module: setup/baseyear_pensioners.do
* Purpose : Base-year pensions: age, status, diagnostics variables.
* Inputs  : pensioners_database
* Outputs : pensioner dataset in memory
* Origin  : legacy engine lines 4504-4605, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_baseyear_pensioners. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_baseyear_pensioners
program define prost_baseyear_pensioners
//	Pensioners projection
//	After working through the affiliate database we save the pensioners by year
//	and merge it into the pension database to get the database of pensioners
//	We then project that forward

timer off 19
timer on 20
//	Load the baseyear pensioners database
//	Note: Contains the following variables:
//		- pension_benefit   [Monthly pension benefit]
//		- age 				[Age of recipient]
//		- gender 			[Gender of recipient, 1 = male, 2 = female]
//		- startyear 		[Year pension started being paid]
//		- pension_class 	[Class of pension (e.g., DB, DC, etc.)]
//		- pension_type 		[Type of pension (old-age, disability, surivior)]
//		- pension_id		[Pension unique ID number]
	use ${pensioners_database}, clear	

//	MOZ: the pensioner file names the start year retire_year
	capture confirm variable startyear
	if _rc {
		capture confirm variable retire_year
		if _rc == 0 rename retire_year startyear
	}

//	Sample a share of the baseyear individuals to be our projection database
//	
//	Skip if the synthetic data was already sampled externally (presampled == 1).
	if ${presampled} == 0 {
		sample ${samplesize}
		capture drop weight
		generate weight = 100 / ${samplesize}
	}
	// If pre-sampled: weight already exists in the data with the correct value; nothing to do.
	
//	Add in the year	
	capture drop year
	// The pensioner loop starts in the first projection year: age and year of that year (before: the base year,
	// so the base stock used last year's age and mortality table for the whole projection)
	generate year = ${startyear}
	replace age = age + 1
	
//	Add in a pensioner unique ID number
	capture drop pensioner_id
	generate pensioner_id = _n
	
//	Inlcude a pensioner source (observed / projected)
	generate pensioner_source = "observed"
	
//	Add in a status (in the base year it is all 2 = retired)
//	Disability and survivor pensions are not projected
	capture drop status
	generate status = 2 // 2 = retired
	if ${db_survivor_mode} >= 1 replace status = 4 if pension_type == 3		// MOZ: survivor pensions are counted as survivors (widowed)
	if "${dis_on}" == "1" replace status = 3 if pension_type == 2			// disability block on: disability pensions are counted as disabled
	capture generate double surv_end_age = .						// MOZ: age at which a child's survivor pension ends
	capture generate double surv_end_year = .						// MOZ: year in which a temporary spouse's pension ends
	
//	Add a variable of age at death (for calculating life expectancy)
	capture drop age_died
	generate age_died = .

//	Diagnostics kept for pensions that end (death, end age of a child, end of a temporary spouse pension):
//	pension_benefit is set to missing when a pension ends, so the amounts are kept in separate variables
	capture drop pension_benefit_award pension_age_award pension_benefit_last pension_end_year pension_end_reason
	generate double pension_benefit_award = pension_benefit		// First monthly benefit in the projection (base-year pensioners: the base-year amount)
	generate int    pension_age_award     = age					// Age when the pension starts (base-year pensioners: age in the base year)
	generate double pension_benefit_last  = .					// Last monthly benefit paid (for pensions in payment at the end: the final-year amount)
	generate int    pension_end_year      = .					// Last year the pension was paid (missing = in payment at the end of the projection)
	generate byte   pension_end_reason    = .					// 1 = death, 2 = child's survivor pension reached the end age, 3 = temporary spouse pension ended
	label define pension_end_lbl 1 "Death" 2 "Child reached end age" 3 "Temporary spouse pension ended", replace
	label values pension_end_reason pension_end_lbl

//	Generate an age group indicator
	capture drop age_grp
	generate age_grp = floor(age / ${age_group_width}) * ${age_group_width}
	
//	Add variable capturing if a person died this year
	capture drop died_flag
	generate died_flag = 0
	
//	Reporting placeholders
	generate pension_index = 0		// Annual indexation parameter (user defined)
	generate replacement_rate = .	// Income replacement rate (pension benefit / individual's pre-retirement wage)
	generate income_adequacy = .	// Income adequacy metric (pension benefit / average wage)

//	DC pension: initialise if not already present in the base-year pensioner file
//	(base-year observed pensioners may not have a dc_pension_benefit field; new retirees
//	from the affiliate loop do, having been set in Stage 9.5)
	capture generate dc_pension_benefit = 0
	replace  dc_pension_benefit = 0 if missing(dc_pension_benefit)
	replace  dc_pension_benefit = pension_benefit if pension_class == 2 	// 2 = DC plan
	
//	DB pension: initialise if not already present in the base-year pensioner file	
	capture generate db_pension_benefit = 0
	replace  db_pension_benefit = 0 if missing(db_pension_benefit)
	replace  db_pension_benefit = pension_benefit if pension_class == 1 	// 1 = DB plan
end
