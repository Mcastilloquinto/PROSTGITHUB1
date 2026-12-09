/*******************************************************************************
Title: 			Estimate transition rates from longitudinal data - pull option
Date edited:	October 9th, 2026 (PULL version)
Description:	For building PROST v2 pension model (Revised)

PENSION PULL VERSION:
	Estimates the same two hazards as "04 - Pre-processing - Estimate transition rates.do", with two changes
	that capture the "pension pull": people who are close to being able to retire try harder
	to keep contributing (or to get back into formal work) than people who are far from it.

	1. The estimation sample contains only person-years in which the person CANNOT yet retire
	   (below the earliest retirement age, or without enough contributions). For people who
	   CAN retire, the decision is "retire or keep contributing" and is handled by the
	   retirement model (07/08 - ... retirement ...), not by the labour-market hazards.
	   Estimating on everybody would mix retirement exits into the unemployment hazard.

	2. Distance to eligibility is added as a predictor in both hazards:
		years_to_elig = months until the person is BOTH old enough (earliest retirement age)
						AND has enough contributions (lagged service), divided by 12.
		yte_band      = banded years_to_elig (0-1, 1-2, 2-3, 3-5, 5-10, 10+ years)
	   The bands let the effect be non-linear: the pull should be strong in the last few
	   years and fade quickly further away.

	All service and eligibility measures here use the START-of-year contribution history
	(los - dens), which is what the projection knows when it predicts the hazards. The
	original models use end-of-year los, which includes the months worked in the year that
	is being predicted.

Note: Estimates two monthly hazard rates - job_exit (transition_out) and job_entry
	  (transition_in) - rather than predicting `dens' (months worked, 0-12) directly.
	  The build script ("1 - PROSTv2 - Build projection database.do", Stage 5) simulates a 12-step employment-status Markov chain from these
	  two hazards to produce each year's `dens', which reproduces within-year
	  persistence (an employed person tends to stay employed) without a full monthly
	  panel expansion.

Transition out model:
	glm transition_out_ind c.log_spell_length i.wage_decile_ref c.density_decile c.log_spell_length#c.density_decile c.age##c.age i.gender c.los_gap i.retirement_age i.no_hope if dens >= 10, family(binomial) link(cloglog) cluster(id)

Transition in model:
	glm transition_in_ind c.log_spell_length i.wage_decile_ref c.density_decile c.age##c.age i.gender c.log_cod c.los_gap i.retirement_age i.no_hope if dens <= 2, family(binomial) link(cloglog) cluster(id)

Note: `density_decile' is a person's career-long contribution density decile - their
	  permanent propensity to contribute. It enters as a CONTINUOUS term
	  (c.density_decile), not categorical, because the outcome-filtered estimation
	  samples (dens<=2 for entry, dens>=11 for exit) have near-zero support in some
	  deciles, which causes quasi-separation under a categorical specification.

Note: `c.log_spell_length#c.density_decile' lets the exit hazard's duration
	  dependence vary by reliability type - long-tenured people in high density
	  deciles become disproportionately stickier the longer they stay, which a
	  decile-blind duration term cannot represent.

Note: `log_spell_length' = log(spell_length+1), not a raw linear `spell_length'
	  term, so very long tenures (common over a multi-decade projection horizon but
	  rare in the estimation data) aren't extrapolated on an unbounded linear scale.
	  The +1 (log1p) avoids log(0)=missing for spell_length==0, the most common value
	  in both estimation samples.

Note: `transition_out_ind' is built as entry_pred * (1-cd)/cd rather than
	  entry_pred / (cd/(1-cd)), so contribution_density==1 (zero exit hazard)
	  evaluates to exactly 0 instead of a missing value from dividing by zero.

Note: wage_decile_ref enters the exit model as a level control only, with no
	  duration-slope interaction - density_decile is the sole driver of
	  duration-dependence heterogeneity (confirmed by holdout likelihood-ratio tests).

Note: This code uses gtools and ftools to speed up processing
Source: https://gtools.readthedocs.io/en/latest/
Source: https://github.com/sergiocorreia/ftools

Commands:
ssc install gtools
ssc install ftools


Note: Here we define deciles as the last known decile of the person as the decile
	  they had for their entire career.
	  That is, their most recent decile is their "true" decile.

	  Annual data is annual aggregate contributions per person for each year


*******************************************************************************/

//	INITIALIZATION
	clear all
	pause on
	set trace off

	set seed 1

//	Country iso3 code
	local country  = "MEX"

//	SET PARAMETERS, AND THE NAME OF FOLDER AND FILES OF THE EXERCISE:
	local rootdir = "C:\Users\Duncan\OneDrive\World Bank\Mozambique"	// Home folder of the model
	local indir		 	= "`rootdir'\Inputs"
	local rawdir 		= "`rootdir'\Inputs"	// Folder with the country microdata
	local transdir		= "`rootdir'\Inputs\Defaults\transitions"

//	Name of input data
	local annual_data 		 = "annual_`country'"
	local long_data  		 = "2 Input from client - longitudinal microdata about affiliates.dta"


//	Simulation parameters
	local years_avg   = 10  	// Number of years of back data to average over
	local minimum_age = 15		// Minimum age to consider (some young ages don't have a lot of data)
	local samplesize  = 20		// Sample size of the estimation data (100 is a full sample, 1 is a 1% sample) - [Only when testing]


//	Output model names
	local job_entry_model 	= "job_entry_model_`country'_`years_avg'_ANNUAL_DATA_VERY_LOW_PULL"	// transition_in hazard (monthly re-entry probability)
	local job_exit_model 	= "job_exit_model_`country'_`years_avg'_ANNUAL_DATA_VERY_LOW_PULL"		// transition_out hazard (monthly exit probability)



//	Parameters of the current pension system
//	We need these as we compute transition rates as a function of time to retirement
	local retage_earliest = 60				// Easliest possible retirement age - (Cesantía en Edad Avanzada)
	local retage_male = 65 					// Male retirement age
	local retage_female = 65				// Female retirement age
	local retcont_min = (500 / 52) * 12		// Minimum contribution threshold (in months): 500 weeks, as in the projection (db min_service_req)


********************************************************************************
// 	Open the longitudinal microdata about affiliates
	cd "`indir'"
	use "`annual_data'", clear


//	Get the latest year of the dataset
	summarize year
	local latest_year = r(max)
	local earliest_year = r(min)

// 	Sort the annual data into 5-year bands (to reduce noise)
	generate age = year - yob

//	Minor cleanup
	rename aux loa
	label variable loa "Length of affiliation (months)"


********************************************************************************

// 	There is too much data for the model to run in a reasonable time during testing
// 	We need to sample people, but they have multiple observations in the base dataset
//	
	preserve
		tempfile sample_merge
		keep id
		duplicates drop
		sample `samplesize'
		generate sampled = 1
		save `sample_merge'
	restore

	//	Merge the sample back into the dataset to determine who to keep
	join sampled, from(`sample_merge') by(id) keep(1 3) nogenerate // ftools version of merge [faster]
	keep if sampled == 1
	drop sampled

********************************************************************************
//	Compute spells of unemployment and job tenure

//	Set up time series data
	sort id year


//	Identify the start of a new spell (status change or new person)
//	Uses only LAST year's (already-realized) dens/loa - using this row's own
//	not-yet-realized dens would be tautological.
	generate byte new_spell = 1 if _n == 1 | id != id[_n-1]
	replace  new_spell = (dens[_n-1] < 12 & dens[_n-1] > 0 | dens[_n-1] == loa[_n-1]) if id == id[_n-1]


//	Identify the number of new spells that are obsered
//	Create a unique ID for every single spell in the dataset
	generate spell_id = sum(new_spell)

//	Calculate the length of every spell, AS OF THE START of the current year (lagged,
//	excluding the current row's own `dens') - must match what the build script feeds
//	in as a pre-determined covariate at simulation time.
	bysort id spell_id: generate spell_length = sum(dens) - dens		// Lagged time-in-spell (as of start of year)


//  log1p of spell duration - avoids log(0)=missing for spell_length==0, the most
//	common value in both estimation samples.
	generate log_spell_length = log(spell_length + 1)

//	Compute contribution density
	generate contribution_density = los / loa

//	Compute log of contribution density
	generate log_cod = log(max(contribution_density, 0.001))

// 	Compute the density decile for each person
//	This represents a person's permanent propensity to contribute
	generate cod_rand = contribution_density + runiform()/10000	// Add a bit of noise to split ties
	xtile density_decile = cod_rand, nq(10)


********************************************************************************
// Compute some pension-rule-specific indicators (for incusion into the model)

// 	Months until reaching eligible retirement age
	generate age_gap = 0
	replace  age_gap = max(`retage_male'   - age, 0) * 12 if gender == 1 // Male
	replace  age_gap = max(`retage_female' - age, 0) * 12 if gender == 2 // Female

//	Contributions at the START of the year (what the projection knows when it predicts the hazards)
	generate los_start = los - dens

// 	Months of contributions requred to be eligible for an old-age pension
//	[PULL version: uses start-of-year contributions]
	generate los_gap = max(`retcont_min' - los_start, 0)

// 	As both age_gap and los_gap must be filled, we take the max for the model
	generate pension_gap = max(age_gap, los_gap)

//	Indicator: person has no hope of being eligible for a pension
	generate no_hope = (los_gap  >= age_gap)

//	Determine the earliest age at which people can retirement
	generate retirement_age = (age >= `retage_earliest')

//	PENSION PULL: distance to eligibility (earliest retirement age AND minimum contributions)
	generate age_gap_early  = max(`retage_earliest' - age, 0) * 12
	generate pension_gap_early = max(age_gap_early, los_gap)
	generate years_to_elig  = pension_gap_early / 12
	generate byte can_retire = (pension_gap_early == 0)

//	Bands of years to eligibility: 1 = (0,1], 2 = (1,2], 3 = (2,3], 4 = (3,5], 5 = (5,10], 6 = more than 10
//	(People who can retire have years_to_elig = 0 and are not in the estimation sample)
	generate byte yte_band = .
	replace yte_band = 1 if years_to_elig >  0 & years_to_elig <= 1
	replace yte_band = 2 if years_to_elig >  1 & years_to_elig <= 2
	replace yte_band = 3 if years_to_elig >  2 & years_to_elig <= 3
	replace yte_band = 4 if years_to_elig >  3 & years_to_elig <= 5
	replace yte_band = 5 if years_to_elig >  5 & years_to_elig <= 10
	replace yte_band = 6 if years_to_elig > 10 & !missing(years_to_elig)
	replace yte_band = 0 if can_retire == 1
	label define yte_lbl 0 "can retire" 1 "0-1 yrs" 2 "1-2 yrs" 3 "2-3 yrs" 4 "3-5 yrs" 5 "5-10 yrs" 6 "10+ yrs"
	label values yte_band yte_lbl

//	Bands of the SERVICE still needed (years of contributions): the incentive to keep contributing is
//	only there if contributing brings the pension closer. 0 = minimum service already met.
	generate byte sg_band = 0
	replace sg_band = 1 if los_gap >   0 & los_gap <= 12
	replace sg_band = 2 if los_gap >  12 & los_gap <= 24
	replace sg_band = 3 if los_gap >  24 & los_gap <= 36
	replace sg_band = 4 if los_gap >  36 & los_gap <= 60
	replace sg_band = 5 if los_gap >  60
	label define sg_lbl 0 "service met" 1 "0-1 yrs" 2 "1-2 yrs" 3 "2-3 yrs" 4 "3-5 yrs" 5 "5+ yrs"
	label values sg_band sg_lbl

//	SMOOTH version of the same idea: piecewise-linear terms in years to eligibility (continuous at the knots,
//	so there are no jumps in the hazard when a person moves from one band to the next).
//	The effect of each year of distance is allowed to change at 1, 3, 5 and 10 years; distance is capped at 15.
//	Note: the same terms are computed in the projection ("1 - PROSTv2 - Build projection database ...").
	generate double yte_cap = min(years_to_elig, 15)
	generate double yte_p1 = min(yte_cap, 1)
	generate double yte_p2 = min(max(yte_cap - 1, 0), 2)
	generate double yte_p3 = min(max(yte_cap - 3, 0), 2)
	generate double yte_p4 = min(max(yte_cap - 5, 0), 5)
	generate double yte_p5 = max(yte_cap - 10, 0)
//	Years of service still needed (capped at 5): the incentive to contribute is only there if contributing brings the pension closer
	generate double sg_years = min(los_gap / 12, 5)


********************************************************************************
//	Impute wages for those who are not working
//	Note: The heckman selection model does not work well here, so we keep a regular regression
	reg wage c.contribution_density i.gender c.age##c.age
	predict wage_pred
	generate imputed_wage = wage
	sort id year										// Sort the data
	by id: carryforward imputed_wage, replace			// Carry the latest non-missing data forward
	replace  imputed_wage = wage_pred if missing(imputed_wage)


//	Build a wage growth index from your own data (mean wage each year)
	bysort year: egen mean_wage_yr = mean(imputed_wage)				// Average wage in each year
	generate wage_relative_mean = imputed_wage / mean_wage_yr   	// Compute the wage relative to the mean
	sort id year													// Sort the data
	by id: carryforward wage_relative_mean, replace					// Carry the latest non-missing data forward

//  Deciles (using faster gtools) [Compute using relative wages, so we don't need to index]
	gquantiles wage_decile_ref_last = wage_relative_mean if year == `latest_year'  , xtile nquantiles(10) by(year)

	bysort id: egen wage_decile_ref = max(wage_decile_ref_last)
	drop wage_decile_ref_last


//	Compute a reference wage decile (for those people who are not working currently)
	generate wage_decile = wage_decile_ref

//	Fill in observed wage_decile with 0 when not working formally
	replace  wage_decile = 0 if dens ==0 // Unemployed or working informally


// 	Pre-processing (drop data and compute wage deciles)
	// Keep only the most recent years
	// Note: We do this only after getting a person's wage_decile_ref
	keep if year > `latest_year'  - `years_avg'
	keep if age >= `minimum_age'


********************************************************************************
//	Compute transition rates
// 	Note: As we cannot estimate transition rates directly then we need to compute
//	aggregate transition rates from contribution density (steady-state identity)
//	Steady state employment rate:  los / loa = λ_in / (λ_in + λ_out)

//	First, get the average transition_out rate for those in work by wage decile, gender and age
//	We do this by looking at the number of workers with less than 12 contributions in the current year
//	We compare this with the number of active months were worked within each cohort
//	[PULL version: only person-years in which the person cannot yet retire - the others are retiring, not unemployed]
	generate did_transition = (dens > 0 & dens < 12)
	generate byte not_retirable = (can_retire == 0)
	bysort wage_decile_ref gender age: egen transitions = total(did_transition * not_retirable) // Number of transitions E -> U
	bysort wage_decile_ref gender age: egen months_worked = total(dens * not_retirable) 		// Number of months worked
	generate transition_out = transitions / months_worked

//	Then we compute transition_in rates based on the steady state employment rate equation:
	generate adjustment = (contribution_density / (1 - contribution_density))
	generate transition_in_ind = transition_out * (contribution_density / (1 - contribution_density))
	replace  transition_in_ind = min(transition_in_ind, 1)	// Put a cap on transition_in_ind

//	Get the average contribution density by wage decile, age, and gender
	bysort wage_decile_ref gender age: egen transition_in = mean(transition_in_ind)


********************************************************************************
//	Estimating spell-dependent transition rates
//	GLM with a cloglog link, since the target is a fractional [0,1] rate, not a
//	binary 0/1 outcome. See the file header note for why density_decile enters as
//	a continuous (not categorical) term.

//	Pension pull specifications (all on person-years in which the person cannot yet retire):
//	  0 = no pull terms (baseline)
//	  1 = + bands of years until eligible (earliest age AND minimum service)
//	  2 = + bands of service still needed (0 = service already met)
//	  3 = both
//	  4 = smooth: piecewise-linear years to eligibility + years of service still needed (no jumps between bands)
	local pull_spec = 4		// Specification saved (and used for the exit-model dependent variable)

	local entry_rhs = "c.log_spell_length i.wage_decile_ref c.density_decile c.age##c.age i.gender c.log_cod c.los_gap i.retirement_age i.no_hope"
	local exit_rhs  = "c.log_spell_length i.wage_decile_ref c.density_decile c.log_spell_length#c.density_decile c.age##c.age i.gender c.los_gap i.retirement_age i.no_hope"
	local pull_0 = ""
	local pull_1 = "ib6.yte_band"
	local pull_2 = "i.sg_band"
	local pull_3 = "ib6.yte_band i.sg_band"
	local pull_4 = "c.yte_p1 c.yte_p2 c.yte_p3 c.yte_p4 c.yte_p5 c.sg_years"

//	Focus on those with low in-year density as an approximation of those currently out of work
	forvalues m = 0/4 {
		display _newline as text "ENTRY MODEL - pull specification `m'"
		glm transition_in_ind `entry_rhs' `pull_`m'' if dens <= 2 & can_retire == 0, family(binomial) link(cloglog) cluster(id)
		estimates store entry_`m'
	}
	estimates stats entry_0 entry_1 entry_2 entry_3 entry_4

	estimates restore entry_`pull_spec'
	predict entry_annual_data_very_low_pull
	cd "`transdir'"
	estimates save "`job_entry_model'", replace

//	Update our transition out_rates
// 	Focus on those with high in-year density as an approximation of those currently in work.
//	Built as entry_pred * (1-cd)/cd (not entry_pred / (cd/(1-cd))) so that
//	contribution_density==1 evaluates to exactly 0 (zero exit hazard) instead of a
//	missing value from dividing by zero.
	generate transition_out_ind = entry_annual_data_very_low_pull * (1 - contribution_density) / contribution_density
	replace  transition_out_ind = min(transition_out_ind, 1)		// Put a cap on transition_out_ind (as for transition_in_ind)
	forvalues m = 0/4 {
		display _newline as text "EXIT MODEL - pull specification `m'"
		glm transition_out_ind `exit_rhs' `pull_`m'' if dens >= 10 & can_retire == 0, family(binomial) link(cloglog) cluster(id)
		estimates store exit_`m'
	}
	estimates stats exit_0 exit_1 exit_2 exit_3 exit_4

	estimates restore exit_`pull_spec'
	predict exit_annual_data_very_low_pull
	cd "`transdir'"
	estimates save "`job_exit_model'", replace


********************************************************************************
