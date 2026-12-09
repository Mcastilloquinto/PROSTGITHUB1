*===================================================================================================
* PROSTv2 engine module: setup/baseyear_affiliates.do
* Purpose : Base-year affiliates: sampling, starting values, placeholders, wage statistics.
* Inputs  : baseyear_database, labour-market and wage inputs
* Outputs : affiliate dataset in memory; cdf_<w>_<d>; tempfiles wage_stats, entrant_stats
* Origin  : legacy engine lines 1553-2037, copied verbatim on 16 Nov 2026.
*===================================================================================================
* Program : prost_baseyear_affiliates <year>. Shared state is in global macros; rule values come only
*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.
********************************************************************************
capture program drop prost_baseyear_affiliates
program define prost_baseyear_affiliates
timer off 2
timer on 3
// 	STEP 2
// 	Set-up the baseyear database
// 	Expected variables:
	// 	age 
	// 	gender 
	// 	id 
	// 	pension_class 
	// 	yob 
	// 	wage 
	// 	dens
	// 	year
	// 	loa
	// 	los 
	// 	iacc 
	// 	spell_length 
	// 	wage_decile_ref 
	// 	wage_decile 
	// 	wage_decile_age_sex 
	// 	status 
	// 	weight
	// reference_wage	= most recent wage (placeholder to pension refernece wages)

//	Project the database
//	Open the baseyear microdata
	use "${baseyear_database}", clear

	// MOZ: job category of the base-year affiliates (step 10); affiliates without one get it drawn in the retirement stage
	if ${job_cat_mode} == 1 {
		capture confirm variable job_cat
		if _rc generate byte job_cat = .
		quietly count if !missing(job_cat)
		noisily display as text "Job category: " r(N) " of " _N " base-year affiliates have job_cat in the input file; the others get one drawn from the step 10 shares by sex x wage decile"
	}


	**********
	// 	We need to sample people, but they have multiple observations in the base dataset
	//	
	//	Skip if the synthetic data was already sampled externally (presampled == 1):
	//	in that case weight already exists with the correct value and re-sampling would be wrong.
	if ${presampled} == 0 {
		preserve
			prost_tempfile sample_merge
			keep id
			duplicates drop
			sample ${samplesize}
			generate sampled = 1
			save ${sample_merge}
		restore

		//	Merge the sample back into the dataset to determine who to keep
		join sampled, from(${sample_merge}) by(id) keep(1 3) nogenerate // ftools version of merge [faster]
		keep if sampled == 1
		drop sampled

		// Generate a sampling weight
		generate weight = 100 / ${samplesize}
	} // end if presampled == 0
	// If pre-sampled: weight already exists in the data with the correct value; nothing to do.

	
	
	**********
	//	Grow the last year of the affiliate database to the base year
	replace year = ${baseyear}
	replace yob = ${baseyear} - age		// birth year consistent with the base year (the data can be labelled with an earlier year)
	replace wage = wage * ${wage_adjustment}
	// run.wage_average_over_months (Marola, 10 Nov 2026; folded in 24 Nov 2026): the wage of the aggregates is the average
	// across insured jobs in a month, which weights each person by the months worked; the synthetic generator matched it
	// with the average per person, so the average across contributor-months came out higher (Mexico: 8%). Wages and
	// reference wages (and the entrant-wage table, below) are scaled by sex so that the average weighted by months equals
	// the average per person; the yearly growth of the scenario then applies to the average over contributor-months.
	if "${wage_by_months}" == "1" {
		forvalues g = 1/2 {
			quietly summarize wage [aweight = weight] if gender == `g' & dens > 0 & !missing(wage), meanonly
			local per_person = r(mean)
			tempvar wd
			quietly generate double `wd' = weight * dens if gender == `g' & dens > 0 & !missing(wage)
			quietly summarize wage [aweight = `wd'], meanonly
			local per_month = r(mean)
			drop `wd'
			global wbm_factor_`g' = `per_person' / `per_month'
			replace wage = wage * ${wbm_factor_`g'} if gender == `g'
			replace reference_wage = reference_wage * ${wbm_factor_`g'} if gender == `g'
			noisily display as text "Wages over contributor-months, sex `g': factor " %8.5f ${wbm_factor_`g'}
		}
	}
	// Correction 6 (Marola, 11 Nov 2026; folded in 23 Nov 2026; scenario data.cap_base_reference_wage): the engine caps
	// every projected wage at the contribution ceiling before it enters the reference wage, but the base-year reference
	// wage comes from the synthetic file, whose wages were moved to the base year and scaled to the aggregates, so
	// people at the ceiling in the data end up above it. With the switch on it is stopped at the ceiling of the first
	// year of the policy tables in force (base year if the table has it) of the person's class. wage and wage_ref
	// (earnings) do not change.
	if "${cap_base_refwage}" == "1" {
		foreach c in db dc {
			local cls = cond("`c'" == "db", 1, 2)
			local cap ""
			if "${`c'_max_covered_${baseyear}}" != "" local cap ${`c'_max_covered_${baseyear}}
			else if "${`c'_max_covered_${startyear}}" != "" local cap ${`c'_max_covered_${startyear}}
			if "`cap'" != "" & "`cap'" != "." {
				quietly count if pension_class == `cls' & reference_wage > `cap' & !missing(reference_wage)
				noisily display as text "Base-year reference wage above the `c' ceiling (`cap'): " r(N) " records capped (correction 6)"
				replace reference_wage = `cap' if pension_class == `cls' & reference_wage > `cap' & !missing(reference_wage)
			}
		}
	}
	// Guard: sparse age-gender cells in the 00 file can produce missing iacc
	// for non-contributors (0 * missing_scale = missing). Correct to zero.
	replace iacc = 0 if missing(iacc)

	// [Marola, 7 Dec 2026] data.pensioners_in_affiliate_file (setup/pensioners_in_affiliates.do): take out the members
	// with no contribution who most likely already receive a DB old-age pension (affiliate register not cleaned of
	// pensioners). Off by default: nothing happens. Here, before any total of the affiliates is computed.
	prost_pensioners_in_affiliates
	// [Marola, 8 Dec 2026] NEW: data.no_hope_backlog (setup/no_hope_backlog.do): take out the members who could no longer
	// get a pension before the first projection year (backlog of the first year). Off by default: nothing happens.
	prost_no_hope_backlog
	

	
	
	
	
	**********
	//	Define some reporting variables
	generate new_affiliate_flag   = .			// Flag for new affiliates
	generate deathyear  		  = .			// Year person died
	generate wage_at_death 		  = .			// Person's wage at death
	generate contribution_density = los / loa	// Contribution density
	generate birthmonth = runiformint(1, 12)	// Month someone was born (randomly assigned)
	generate deathmonth = runiformint(1, 12) 	// Month person died (randomly assigned)

	**********
	// Starting spell_length (months worked in the current spell at the start of the first projection year), on the
	// definition of step 04: a spell restarts after a partial year and at the first full year (dens == loa), and only
	// months WORKED count.
	//  - Worked the whole year, continuing spell: keep the base file's spell_length. It is the run of months worked up to
	//    the end of the year (01 - Generate baseyear dataset), which matches step 04 (MEX 2020, full-year workers: mean 95
	//    against 91 months, close in every band of service). los (total service) would be 1.6-2 times too long.
	//  - Partial year or first full year: a new spell starts, so 0.
	//  - Not working: 0 (step 04 counts months worked; the base file's value here is the run of months NOT worked).
	// Employment rate of the base year (mean months contributed / 12, the measure of the labour-market step), the start
	// of labour_market.target_ramp (H1) unless the scenario gives the starting rate
	// [Marola, 8 Dec 2026] CHANGE: also computed when labour_market.target_hold_base_rate is on (the target of every
	// projection year is then this rate). It is the rate after the records taken out above (data.pensioners_in_affiliate_file).
	// Original lines:
	//	if "${lm_ramp_years}" != "" & "${lm_ramp_years}" != "0" {
	//		if missing(${lm_ramp_from}) {
	//			quietly summarize dens, meanonly
	//			global lm_base_emp_rate = r(mean) / 12
	//		}
	//		else global lm_base_emp_rate = ${lm_ramp_from}
	//		noisily display as text "Employment target ramp: from " %5.3f ${lm_base_emp_rate} " in ${baseyear} to the assumptions file over ${lm_ramp_years} years"
	//	}
	if ("${lm_ramp_years}" != "" & "${lm_ramp_years}" != "0") | "${lm_hold_base}" == "1" {
		if missing(${lm_ramp_from}) | "${lm_hold_base}" == "1" {
			quietly summarize dens, meanonly
			global lm_base_emp_rate = r(mean) / 12
		}
		else global lm_base_emp_rate = ${lm_ramp_from}
		if "${lm_hold_base}" == "1" noisily display as text "Employment target held at the base-year rate: " %5.3f ${lm_base_emp_rate} " in every projection year (labour_market.target_hold_base_rate)"
		else noisily display as text "Employment target ramp: from " %5.3f ${lm_base_emp_rate} " in ${baseyear} to the assumptions file over ${lm_ramp_years} years"
	}

	// Lifetime wage decile within sex and age (wage_growth_method 2; blocks/wage_steps.do). Before spell_length is
	// reset below: for a non-contributor it is still the run of months without contributions
	prost_lifetime_decile
	// Key of the decile tables below (density draw, sampled wages): the lifetime decile with method 2
	global wdec_key "wage_decile_ref"
	if "${wage_growth_method}" == "2" global wdec_key "wage_decile_life"

	// Conservation of survivor rights (survivors.active_member_condition.insured_within): months since the last
	// contribution at the end of the base year = the base file's run of months not worked, kept here before it is set to 0
	if ${surv_track_idle} == 1 {
		generate surv_idle_months = cond(dens > 0, 0, cond(missing(spell_length), 0, spell_length))
		generate surv_wait_months = 0
	}
	// [Marola, 7 Dec 2026] Conservation of rights for the DB old-age pension (eligibility.insured_condition;
	// blocks/insured_condition_db.do): the same months since the last contribution, kept in counters of their own
	if "${db_ic_on}" == "1" {
		generate double oa_idle_months = cond(dens > 0, 0, cond(missing(spell_length), 0, spell_length))
		generate double oa_wait_months = 0
		generate byte   oa_acquired    = 0
	}
	generate byte new_spell_baseyear = (dens > 0 & dens < 12) | (dens == loa)
	replace spell_length = 0 if new_spell_baseyear | dens == 0
	replace spell_length = los if missing(spell_length) & dens == 12	// fallback if the base file has no value
	drop new_spell_baseyear


	**********
	// 	Compute the density decile for each person
	//	This represents a person's permanent propensity to be an active contributor
	xtile density_decile = contribution_density, nq(10)

	// Step 2: Build conditional CDF — P(density_decile_ref <= d | wage_decile_ref = w)
	//         Stored as 100 locals (cdf_w_d); used in Part B to sample new affiliates
	preserve
		keep if status == 1 & !missing(density_decile) & !missing(${wdec_key})
		gcollapse (count) n = density_decile, by(${wdec_key} density_decile)
		gegen n_wage = sum(n), by(${wdec_key})
		generate prop = n / n_wage
		bysort ${wdec_key} (density_decile): generate cum_prop = sum(prop)

		forvalues w = 1/10 {
			local prev = 0
			forvalues d = 1/10 {
				quietly summarize cum_prop ///
					if ${wdec_key} == `w' & density_decile == `d'
				if r(N) > 0 {
					global cdf_`w'_`d' = r(mean)
					local prev         = ${cdf_`w'_`d'}
				}
				else {
					global cdf_`w'_`d' = `prev'    // carry forward if cell is empty
				}
			}
			global cdf_`w'_10 = 1    // guarantee CDF reaches 1
		}
	restore
		

		**********
	// [Sanity check: Output histograms of contribution density by decile]
	// Save histogram to compare with simulated density in the last year
	if ${histograms} == 1 {
		// Note: drawn in a frame with only the variables used, on at most `hist_max_obs' observations (every k-th row, no random draws)
		frame put contribution_density wage_decile_ref, into(histf)
		frame histf {
			if _N > ${hist_max_obs} keep if mod(_n, ceil(_N / ${hist_max_obs})) == 0
			histogram contribution_density, name(cod_baseyear, replace) yscale(range(0 5))
			histogram contribution_density, by(wage_decile_ref) name(cod_by_decile_baseyear, replace) yscale(range(0 15))
			} // end frame histf
		frame drop histf
		} // end if histograms
	
	**********
	// Placeholder: Affiliate's pension reference wage (starts as their wage)
	// Note: We now read in reference wage from longitudinal data because we need values for people who did not work in the base year
	
	//	Placeholder: The N best years of earnings
	// 	2 = Best N years in the career: Highest N wages in the career
	if ${db_ref_wage_type} == 2   {
		forvalues i = 1/${db_ref_wage_n} {
			generate bestwage`i' = 0
			} // end forvalues i
		} // end if `db_ref_wage_type' == 2 
		
	//	Placeholder: The N best years of earnings and the year of the best wage
	// 	3 = Best N years within the last M years: Highest N wages within last M years before retirement
	if  ${db_ref_wage_type} == 3  {
		forvalues i = 1/${db_ref_wage_n} {
			generate bestwage`i' = 0
			generate bestyear`i' = 0
			} // end forvalues i
		} // end if `db_ref_wage_type' == 3

	//	MOZ: reference wage type 4 - history of annual wages (wage_hist1 = latest)
	if ${db_ref_wage_type} == 4 {
		forvalues i = 1/${db_ref_wage_max_n} {
			generate double wage_hist`i' = .
		}
		replace wage_hist1 = reference_wage
	}
	//	MOZ: service (months) in the accrual-reform period (policy accrual_reform_year)
	generate double los_post = 0
		
			

			**********
	// Placeholder: Variables for determining transition rates
	generate age_gap 		= .			// Years until eligible for pension (on basis of age)
	generate los_gap 		= .			// Years until eligible for pension (on basis of service)
	generate no_hope 		= .			// Indicator: person has no hope of being eligible for a pension
	generate retirement_age = .			//	Determine the earliest age at which people can retirement
	generate years_to_elig 	= .			// Pension pull: years until the person can retire (earliest age AND minimum service)
	generate byte yte_band 	= .			// Pension pull: band of years_to_elig (1 = up to 1 year ... 6 = more than 10 years)
	generate byte sg_band 	= .			// Pension pull: band of the service still needed (0 = service met, 1 = up to 1 year ... 5 = more than 5 years)
	generate double yte_p1	= .			// Pension pull: piecewise-linear terms in years_to_elig (knots at 1, 3, 5, 10 years)
	generate double yte_p2	= .
	generate double yte_p3	= .
	generate double yte_p4	= .
	generate double yte_p5	= .
	generate double sg_years = .		// Pension pull: years of service still needed (capped at 5)
	generate pension_gap 	= .			// Years until eligible for pension (on basis of service or age, whichever is binding)
	generate implied_retage = .			// Implied age that person would be eligible for retirement (if fully contributing)
	generate group 			= .			// Merging group (1 = age constrainted, 2 = service constrained, 3 = no hope)
	generate age_merge 		= .			// For merging to transitions database (that has 3 groups in it) 
	generate service_gap 	= .			// For merging to transitions database (that has 3 groups in it) 
	generate exiter 		= .			// Flag: 1 = exiting formal work (dens > 0 last year, dens == 0 this year)
	generate reentrant 		= .			// Flag: 1 = reentering formal work (dens == 0 last year, dens > 0 this year)
	generate new_affiliate 	= .			// Flag: 1 = entering formal work for the first time
	generate work_full_year_prob = .	// Tobit-implied P(latent months worked >= 12) this year, calibrated to labour-market targets in Stage 5 
	generate months 		= 12		// Beta-Binomial model: Number of months in year


	

	**********
	// Placeholder: Wage distribution variables
	generate age_grp		  = floor(age / ${age_group_width}) * ${age_group_width} 	// 5-year age grouping
	generate age_grp_capped   = min(age_grp, ${wage_stats_max_age_grp}) // Age grouping, capped for older workers (where data is thin)
	generate wage_mean_decile = .					// Mean by decile
	generate wage_sd_decile   = .					// Standard deviation by decile
	generate wage_min_decile  = . 					// Minimum by decile
	generate wage_max_decile  = .					// Maximum by decile
	generate wage_change	  = .					// Flag: 1 = wage changed that period (for workers)
	generate wage_ref		  = reference_wage		// Reference wage for those that lost their job (model assumed they come back to the same wage)
	// Correction 8 (Marola, 12 Nov 2026; folded in 23 Nov 2026): reference_wage is the wage base of the pension formula.
	// It equals the wage a person returns to work with only when the base is an average of recent wages (Mexico: the
	// last 5 years); where it covers the whole career it is far below the current wage. If the base-year file has
	// wage_reentry, the return wage comes from it (scaled like the wage); otherwise nothing changes.
	capture confirm variable wage_reentry, exact
	if !_rc {
		replace wage_ref = wage_reentry * ${wage_adjustment} if !missing(wage_reentry)
		if "${wage_by_months}" == "1" {
			forvalues g = 1/2 {
				replace wage_ref = wage_ref * ${wbm_factor_`g'} if gender == `g' & !missing(wage_reentry)
			}
		}
		noisily display as text "Return wage: wage_reentry of the base-year file (correction 8)"
	}
	generate sim_wage_growth  = .					// Simulated wage_growth after adjusting for relative growth (age-sex-decile) 
	generate average_wage     = .					// Economy-wide average wage
	
	
	**********
	//	Placeholders: Pension eligibilty [current year]
	generate db_pension_elig_mincont = 0		// Defined benefit - Eligible on the basis of contributions [current year]
	generate db_pension_elig_age     = 0		// Defined benefit - Eligible on the basis of age [current year]
	generate db_pension_elig_early   = 0 		// Defined benefit - Early retirement restirctions [current year]
	generate db_pension_elig		 = 0 		// Defined benefit - Overall eligibility [current year]
	
	generate db_pension_elig_mincont_next 	= 0		// Defined benefit - Eligible on the basis of contributions [expected, next year]
	generate db_pension_elig_age_next     	= 0		// Defined benefit - Eligible on the basis of age [expected, next year]
	generate db_pension_elig_early_next   	= 0 	// Defined benefit - Early retirement restirctions [expected, next year]
	generate db_pension_elig_next		 	= 0 	// Defined benefit - Overall eligibility [expected, next year]
	
	generate dc_pension_elig_mincont = 0 		// Defined contribution - Eligible on the basis of contributions
	generate dc_pension_elig_minpen	 = 0 		// Defined contribution - Eligible on the basis of achieving minimum pension amount
	generate dc_pension_elig_age	 = 0 		// Defined contribution - Eligible on the basis of age
	generate dc_pension_elig_early	 = 0 		// Defined contribution - Eligible based on early retirement rules
	generate dc_pension_elig		 = 0 		// Defined contribution - Overall eligibility
	
	generate start_year			  	 = floor(max(${baseyear} - (loa / 12), 0)) // Year first affiliated with the pension system (base year - years of affiliation)
	
	
	**********
	// Placeholder: DB Pension plan
	generate yos 					= .		// Length of service (in years) [current year]
	generate db_years_early 		= .		// Number of years before regular retirement age [current year]
	generate db_years_late 			= .		// Number of years after regular retirement age [current year]
	generate db_replacement_rate	= .		// Calculated pension replacement rate [current year]
	generate db_pension_benefit_base = .	// Monthly pension benefit (before applying minmax) [current year]
	generate db_pension_benefit		= .		// Monthly pension benefit [current year]
	generate db_annuity_factor		= .		// Annuity factor for DB pension plan [current year]
	
	generate db_accrual_rate 		= .		// Annual accrual rate (not used in the replacement rate)
	generate db_standard_rate 		= .		// Basic rate of the wage group (rate at the minimum service requirement)
	generate db_min_service_req 	= .		// Minimum service reqirement
	generate db_accrual_max 		= .		// Maximum accrual rate
	generate db_early_penalty		= .		// Share of the pension lost per year of retirement before the normal age
	generate db_late_bonus 			= .		// Annual increment to the rate per year of service beyond the minimum requirement
	
	generate yos_next 						= .		// Length of service (in years) [expected, next year]
	generate db_years_early_next			= .		// Number of years before regular retirement age [expected, next year]
	generate db_years_late_next 			= .		// Number of years after regular retirement age [expected, next year]
	generate db_replacement_rate_next		= .		// Calculated pension replacement rate [expected, next year]
	generate db_pension_benefit_base_next 	= .		// Monthly pension benefit (before applying minmax) [expected, next year]
	generate db_pension_benefit_next		= .		// Monthly pension benefit [expected, next year]
	generate db_annuity_factor_next 		= .		// Annuity factor for DB pension plan when contributing for another year [expected, next year]

	
	generate db_covered_wage		= .		// Covered wage used for DB pension benefit calculations.
	generate db_gov_pension			= .		// Amount of any government subsidies to DB pensioners
	generate minpen_age_db			= .		// Age component of minimum pension amount
	generate minpen_yos_db 			= .		// Service length (years) component of minimum pension amount
	generate minpen_wage_db			= .		// Wage component of minimum pension amount
	generate db_pension_minpen		= . 	// Minimum pension amount
	generate db_pension_maxpen		= .		// Maximum pension amount
	generate pension_lumpsum		= .		// Lumpsum amount for those who retire with no pension eligibility
	generate retire_year			= .		// Year retired
	generate retire_month			= .		// Month retired
	
	
	**********
	// Placeholder: DC Pension plan
	generate dc_covered_wage 		= .		// Covered wage for DC pension plan
	generate employer_ssc_rate 		= .		// Effective employer pension contribution rate
	generate gov_subsidy 			= .		// Government subsidies
	generate government_ssc_rate 	= .		// Effective government pension contribution rate
	generate employee_ssc_rate 		= .		// Effective employee pension contribution rate
	generate dc_employer_ssc 		= .		// Employer pension contributions
	generate dc_employee_ssc 		= .		// Employee pension contributions
	generate dc_government_ssc 		= .		// Government pension contributions
	generate dc_total_contrib 		= .		// Total pension contributions
	generate dc_pension_benefit		= .		// Monthly DC pension annuity (set at retirement in Stage 9.5)
	generate dc_gov_pension			= .		// Amount of any government subsidies to DC pensioners
	generate minpen_age_dc			= .		// Age component of minimum pension amount
	generate minpen_yos_dc 			= .		// Service length (years) component of minimum pension amount
	generate minpen_wage_dc			= .		// Wage component of minimum pension amount
	generate dc_pension_minpen		= . 	// Minimum pension amount
	generate dc_pension_maxpen		= .		// Maximum pension amount
	generate dc_annuity_factor		= .		// Annuity factor for DC pension plan
	generate dc_annuity_factor_next = .		// Annuity factor for DC pension plan when contributing for another year
	generate dc_annuity				= .		// Current value of DC annuity
	
	
	**********
	// Placeholder: Retirement decision
	generate pension_wealth			= .		// Curently accumulated pension wealth
	generate pension_wealth_next	= .		// Expected accumulated pension welath next year
	generate benefit_now			= .		// Annual pension benefit if retiring now
	generate pension_accrual		= .		// Pension wealth Accrual = gain in pension wealth - foregone pension payment
	generate implicit_tax			= .		// Implicit tax rate (Gruber-Wise: normalised by annual earnings)
	generate pension_elig			= . 	// Eligible for a pension (DC or DB, depending on class)
	generate retire_on_tax			= .		// Decision rule for retiring (based on expected accrual of pension wealth; replaced by the retirement model if retirement_rule == 2)
	generate retire_prob			= .		// Annual probability of retiring predicted by the retirement model (retirement_rule == 2)
	generate minimum_pension		= .		// Flag: person recieves minimum pension
	generate gets_lumpsum			= .		// Flag: Person gets a lumpsum pension and is not eligible
	generate byte pension_class_switch = 0	// Option right: 1 = moved from DB (class 1) to DC (class 2) at retirement; 0 = no switch
	
	
	**********
	// Placeholder: Growth rate merging and debugging
	generate age_m = min(age, ${max_reliable_age})	// Topcode age at higher level of reliable support in lifecycle model
	generate debug_wage_growth_user = .	
	generate debug_db_revalorization_rate = .
	generate debug_mpi_rate = .

	

	**********
	// Update variables for determining labour market conditions
	
	// Merge in the labour market assumptions
	capture drop turnover_target
	capture drop emp_rate
	join emp_rate turnover_target, from(${labor_market_assumptions_data}) by(year) keep(1 3) nogenerate	// ftools version of merge [faster]
	global turnover_target = turnover_target		// Easier to have these as locals than as variables [only works if we only have one year in the DB]



	// Store the population and employment totals as well as the total flows
	tempvar samp
	tempvar emp
	tempvar reentrants
	tempvar affiliates
	tempvar new_affiliates
	tempvar exiters

	
	// Note: We use this method do that we can disaggregate results by gender-age-decile (if we want to)
	gegen `samp' 	  		= count(dens)  		  	// Sample population count
	gegen `emp'  	  		= sum(dens)    		   	// Employment count
	gegen `reentrants'  	= sum(reentrant)      	// Number of re-entrants
	gegen `affiliates'		= sum(status!=99)		// Number of total affilates
	gegen `new_affiliates'  = sum(new_affiliate)  	// Number of new affiliates
	gegen `exiters'  		= sum(exiter)  		  	// Number of exiters

	
	// This is mostly for reporting (and for adjusting transition rates)
	generate sample_pop 	 	= `samp' 							// Annual sample population count
	generate affiliates			= `affiliates' 						// Number of affilates
	generate employment      	= `emp'	/ 12						// Number of affiliates who are contributing ("working")
	generate employment_rate 	= 100 * employment / affiliates		// "Employment rate": Share of affiliates who are working
	generate unemployment    	= affiliates - employment			// Number of affiliates who are not contributing ("not working")
	generate reentrants      	= `reentrants'						// Number of re-entrants
	generate new_affiliates  	= `new_affiliates'					// Number of new affiliates
	generate exiters 		 	= `exiters'							// Number of exiters
	generate exits_target 	 	= (${turnover_target}/ 100) * affiliates / 2 // Target number of exists (assuming inflows match outflows)	
	generate reentrants_target 	= exits_target 						// Target number of re-entrants (assuming inflows match outflows)
	generate double transition_multiplier = 1							// Symmetric multiplicative anchor adjustment (1 = none, as in baseyear) - transition_in * mult, transition_out / mult
	generate expected_reentrants = .
	generate expected_exits 	= .
	generate transition_in 		= .
	generate transition_out 	= .
	generate log_cod 			= log(max(contribution_density, ${density_log_floor}))


	// Compute inflow and outflow rates
	// Note: We do not include new_affiliates in the inflow rate as they do not come from the stock of non-contributing affilates
	generate inflow_rate   = 100 * reentrants / unemployment 					// Share of "unemployed" flowing into "employment"
	generate outflow_rate  = 100 * exiters / employment							// Share of "employed" flowing into "unemployment"
	generate turnover_rate = 100 * (exiters + reentrants) / (affiliates * 12)	// Share of people changing roles each year: (exiters + reentrants) / affiliates
 

 *******************
	// Store the mean and sd of wages by decile, age and gender in the baseyear.
	// Then sample to give the wages to new entrants.
	// Note: Cells can be empty or have n=1 (sd undefined) -> fall back to
	//       coarser aggregation levels so no row ends up missing.
	
	// Cap the age band for wage stats: pool everyone >= retirement age into
	// one cell so old-age wage sampling isn't based on thin/empty support
	replace age_grp_capped = min(age_grp, ${wage_stats_max_age_grp})
	
	// Collapse by decile gender and age group
	preserve
		gcollapse (mean) wage_mean_decile=wage (sd) wage_sd_decile=wage ///
				  (min)  wage_min_decile=wage  (max) wage_max_decile=wage ///
				  (count) wage_n_decile=wage ///
				  , by(${wdec_key} gender age_grp_capped)
		prost_tempfile stats_dga
		save ${stats_dga}, replace
	restore
	
	// Collapse by decile and age group
	preserve
		gcollapse (mean) wage_mean_da=wage (sd) wage_sd_da=wage ///
				  (min)  wage_min_da=wage  (max) wage_max_da=wage ///
				  (count) wage_n_da=wage ///
				  , by(${wdec_key} age_grp_capped)
		prost_tempfile stats_da
		save ${stats_da}, replace
	restore
	
	// Collapse by age group
	preserve
		gcollapse (mean) wage_mean_a=wage (sd) wage_sd_a=wage ///
				  (min)  wage_min_a=wage  (max) wage_max_a=wage ///
				  (count) wage_n_a=wage ///
				  , by(age_grp_capped)
		prost_tempfile stats_a
		save ${stats_a}, replace
	restore
	
	// Combine all of the collapses together
	preserve
		use ${stats_dga}, clear
		// Every decile x gender x age-group cell gets a row (empty cells are filled from the coarser levels below)
		fillin ${wdec_key} gender age_grp_capped
		drop _fillin
		join wage_mean_da wage_sd_da wage_min_da wage_max_da, from(${stats_da}) by(${wdec_key} age_grp_capped) nogenerate
		join wage_mean_a  wage_sd_a  wage_min_a  wage_max_a,  from(${stats_a})  by(age_grp_capped)                 nogenerate
		
		// Back-fill: coarser level covers (a) empty cells, and (b) sd undefined at n=1
		replace wage_mean_decile = wage_mean_da if missing(wage_mean_decile)
		replace wage_mean_decile = wage_mean_a  if missing(wage_mean_decile)
		replace wage_sd_decile   = wage_sd_da   if missing(wage_sd_decile) | wage_sd_decile == 0
		replace wage_sd_decile   = wage_sd_a    if missing(wage_sd_decile) | wage_sd_decile == 0
		replace wage_min_decile  = wage_min_da  if missing(wage_min_decile) | wage_min_decile == wage_mean_decile
		replace wage_min_decile  = wage_min_a   if missing(wage_min_decile) | wage_min_decile == wage_mean_decile
		replace wage_max_decile  = wage_max_da  if missing(wage_max_decile) | wage_max_decile == wage_mean_decile
		replace wage_max_decile  = wage_max_a   if missing(wage_max_decile) | wage_max_decile == wage_mean_decile

		drop wage_mean_da wage_sd_da wage_min_da wage_max_da ///
			 wage_mean_a  wage_sd_a  wage_min_a  wage_max_a  wage_n_decile
			 
		prost_tempfile wage_stats
		save ${wage_stats}, replace
	restore
	
	
	// Drop old values and join the new ones back onto the full dataset
	capture drop wage_mean_decile wage_sd_decile wage_min_decile wage_max_decile
	join wage_mean_decile wage_sd_decile wage_min_decile wage_max_decile, from(${wage_stats}) by(${wdec_key} gender age_grp_capped) keep(1 3) nogenerate
	global wstats_index = 1		// Growth of the base-year wage table since the base year (see Stage 5)

	// Starting wages of new affiliates (step 05): recent entrants' wages by sex x 5-year age group x decile, base-year level
	if "${entrant_wage_data}" != "" {
		preserve
			import delimited using "${lifecycledir}/${entrant_wage_data}", clear
			keep gender age_grp wage_decile wage_mean wage_sd wage_min wage_max
			rename (age_grp wage_decile wage_mean wage_sd wage_min wage_max) (ent_age_grp ${wdec_key} ent_mean ent_sd ent_min ent_max)
			// Correction 10 (Marola, 12 Nov 2026; folded in 24 Nov 2026): the table is in the money of the base-year file,
			// whose wages were multiplied by wage_adjustment (run.base_wage_factor) and, with wage_average_over_months, by the
			// factor of each sex; put it on the same scale (no effect with factor 1 and the option off)
			foreach v in ent_mean ent_sd ent_min ent_max {
				replace `v' = `v' * ${wage_adjustment}
				if "${wage_by_months}" == "1" {
					replace `v' = `v' * ${wbm_factor_1} if gender == 1
					replace `v' = `v' * ${wbm_factor_2} if gender == 2
				}
			}
			quietly summarize ent_age_grp
			global ent_grp_min = r(min)
			global ent_grp_max = r(max)
			prost_tempfile entrant_stats
			save ${entrant_stats}
		restore
	}


	**********
	// Reporting: make tempfile for EXTENDED OUTPUT inyear affiliate reporting
	if ${extended_output} == 1 {
		prost_tempfile extended_output_data
		// Start by saving the baseyear
		save ${extended_output_data}, emptyok replace
		} // end if extedned _output
end
