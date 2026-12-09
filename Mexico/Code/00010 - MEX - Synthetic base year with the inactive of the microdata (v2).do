/*******************************************************************************
Title:		Mexico: synthetic base year v2, with the affiliates without contributions taken from the microdata
Copy of:	Mozambique/Code/00 - Generate synthetic baseyear from aggregates.do (the generic generator of Duncan, not touched),
			made by Marola on 6 Dec 2026. Every change is marked "CHANGE n (Marola, 6 Dec 2026)" with the original line
			kept as a comment.
Why:		the synthetic base file had a spike of affiliates at age 60 (and 5.8 million inactive affiliates aged 60-74)
			that the microdata do not have. It came from the number of affiliates of 001-Data Aggregates.dta, which assumes
			a fixed share of inactive affiliates by age (90% from age 60). 00009 replaces that number with the inactive of
			the microdata; this file builds the base year with it and checks the result against the microdata.
Changes:
	1. Folders and names: the folders of Marola; 1% sample; reads "001-Data Aggregates - inactive from microdata.dta"
	   (from 00009); writes synthetic_affiliates_1pct_sample_v2.dta and synthetic_weights_1pct_sample_v2.dta, so the
	   files of the current baseline are not overwritten.
	2. Copies of a person (spread_copies = 1): where a cell needs more people than the microdata have, every person of
	   the cell is used once before anyone is used twice. In the original, after expand the copies of a person have the
	   same random number, so the final trim keeps both copies of the first persons and drops the rest: a cell that
	   needs 10% more people than it has used only about 55% of them, each twice. Tested on the base-year file: the
	   original uses 316 thousand of the 417 thousand microdata persons; with this change 406 thousand.
	   spread_copies = 0 gives the original result.
	3. Section 9 (new): the synthetic file against the microdata, by age and sex: affiliates, share without
	   contributions, copies of each microdata person, mean service and affiliation in the records, and the change of
	   the affiliates from one age to the next. Written to Mexico/Outputs/synthetic_vs_microdata_MEX_v2.csv
	   (aggregate figures only; means of cells with fewer than 5 people are not written). The cells to look at are
	   listed at the end of the log.
	4. (7 Dec 2026) Contributors counted in the month of the aggregates (contr_ref_month = 12, December). The aggregates
	   count the contributors of December (22.2 million, the IMSS figure). The generator gave that number to the
	   persons who contributed in ANY month of the data year, who contribute 9.8 months on average: the base year had
	   18.1 million contributors on average, against 22.1 million at IMSS, and 22.2 million persons with a
	   contribution in the year, against about 27 million (in the microdata, persons with a contribution in the year
	   are 1.24 times those contributing in December). With this change a contributor is a person who contributes in
	   December; the persons who contributed in other months only are in the other group and keep their months and
	   wages. Reads the aggregates of 00009 with the same change and writes the v3 files
	   (synthetic_affiliates_1pct_sample_v3.dta, synthetic_weights_1pct_sample_v3.dta,
	   synthetic_vs_microdata_MEX_v3.csv). contr_ref_month = 0 gives the v2 files of 6 Dec.
	   In the code, ever_contr = 1 now means that the person contributes in the reference month; any_contr = 1 means
	   that the person contributed in any month of the data year (what ever_contr meant before).
	   Section 3c (new): a cell with persons but no contributor in the reference month takes the contributors of the
	   nearest age, so that its contributor target is not lost (men aged 16: one person in the microdata).
	5. (8 Dec 2026) Section 3d (new, review item N5): a group of the pool (age x sex x contributor in the reference
	   month or not) with fewer than min_donors = 30 persons also takes the persons of the same sex and status of the
	   nearest ages until it has 30. In the microdata only men aged 16 (1 person) and 17 (14 persons, 5 contributors)
	   are below; women aged 16-17 have no persons and were already copied from age 18 (Section 3b). min_donors = 0
	   gives the file of 7 Dec. The output names do not change (v3).
	6. (8 Dec 2026) Class split from another source than the aggregates (local class_split_file; review item I5). The
	   share of the old scheme (class 1, DB) among the contributors of each base-year age is read from a file in the
	   data year of the split and moved by cohort (age in the file = base-year age - (base_year - data_year)); ages
	   outside the file take the nearest age. Within each cell the DB class still goes to the longest observed
	   affiliation. Non-contributors: column share_old_noncontr if the file has it, else share_old. The totals of
	   contrA and contrT of the aggregates are then not kept (shown on screen). Mexico: 00015 (IMSS insured workers by
	   law, December 2018). "" = the split of the aggregates, as before. With the file the outputs are v5.
Run:		after 00009. Then 00011 (conversion to annual) and the scenario
			scenarios/MEX/pia_tests/MEX_v3_rates_cons_pia_diag.yaml (v2: scenarios/MEX/baseline_v2_diag.yaml).
Original header follows.
*******************************************************************************/
/*******************************************************************************
Title:			Generate Synthetic Baseyear Dataset from Aggregate Targets
Description:	Samples individuals from baseyear microdata and rescales wages
				and individual account balances so that cell-level statistics
				(by age × gender) match the target aggregates:
				  - Number of affiliates       (numA)
				  - contrA: contributors in the DC scheme, by age × gender
				  - contrT: contributors in the DB scheme, by age × gender
				  Note: all base-year individuals are in the DC scheme; DB individuals are
				  re-labelled to match the DB target counts.
				  - Average monthly wage       (wage)
				  - Average individual account (iacc)
					Targets are rebased from the year of the data to the base year of the projection (see REBASING in Section 0).

Inputs:
  Input/baseyear_data_<country>.dta - Individual monthly microdata (12 obs/person)
  Input/001-Data Aggregates.dta  - Target aggregates by age × gender

Output:
  Output/synthetic_baseyear.dta  - Synthetic dataset matching aggregate targets

Requires: gtools  (ssc install gtools)
*******************************************************************************/

//	INITIALIZATION
	clear all
	pause on
	set trace off


// =============================================================================
//	SECTION 0: USER PARAMETERS
// =============================================================================

	//	Final dataset size as a fraction of the full matched dataset.
	//	1.0 = keep everything; 0.1 = random 10% sample of the result.
	// CHANGE 1 (Marola, 6 Dec 2026): 1% sample, as the file of the Mexican baseline
	//   ORIGINAL: local sample_fraction = 0.10
	local sample_fraction = 0.01
	local sample_name = round(100 * `sample_fraction')

	//	Random seed for reproducibility
	local seed = 12345

	//	REBASING TO THE BASE YEAR OF THE PROJECTION
	//	The microdata and the aggregates are for `data_year' (wages, balances and benefits in `data_year' local currency). The projection
	//	starts from `base_year' and compares wages with minimum-wage based parameters (minimum pension, minimum-wage brackets) of its own years.
	//	rebase = 1: wages, the individual account balances (iacc) are moved from `data_year' to `base_year' with the cumulative growth rates in `wage_growth_file'
	//	            (wage_growth = nominal wage growth, cpi = inflation, both in %). 0 = leave the values in `data_year' local currency.
	local rebase           = 1
	local data_year        = 2020
	local base_year        = 2024
	local country          = "MEX"			// ISO3 code of the country
	local wage_growth_file = "wage_growth_`country'.csv"

	//	PRE-REFORM SERVICE CREDIT (DB class)
	//	The microdata record affiliation and service only from the reform date (left-censored), but the DB pension counts the whole career.
	//	pre97_credit = 1 imputes, for every person assigned to the DB class, the affiliation and service BEFORE the reform:
	//	  - DB class = affiliated before the reform. Within each age x gender cell the contrT contributors with the longest observed
	//	    affiliation (loa) are assigned to DB (those present at the start of the record are the most likely pre-reform affiliates), the
	//	    rest of the contributors to DC (DC). The number of DB and DC contributors in each cell is still contrA / contrT exactly.
	//	  - affiliation before the reform = age at the reform date less the age at first affiliation (random between the min and max below, by gender)
	//	  - service before the reform = that affiliation x the observed contribution density (los / loa) x pre97_density_mult
	//	    (1 = the density before the reform is the one observed since; > 1 = denser career before the reform), at most 100%
	//	The credit is added to los and loa of DB-class persons (the DC account balance is not changed). DC persons get no credit.
	local reform_year         = 1997	// Year of the DC reform: the microdata start in mid-year of this year
	local pre97_credit        = 1
	local pre97_start_min_m   = 16		// Age at first affiliation, men: minimum
	local pre97_start_max_m   = 26		// Age at first affiliation, men: maximum
	local pre97_start_min_f   = 17		// Age at first affiliation, women: minimum
	local pre97_start_max_f   = 28		// Age at first affiliation, women: maximum
	local pre97_density_mult  = 1.0

	// File locations
	// CHANGE 1 (Marola, 6 Dec 2026): folders of Marola
	//   ORIGINAL: local rootdir = "C:\Users\Duncan\OneDrive\World Bank\Mozambique"	// Home folder of the model
	//   ORIGINAL: local indir 		= "`rootdir'\Inputs"	// User inputs
	local rootdir "C:/Users/WB542352/PROST2_Project-main"	// Home folder of the model
	local indir   "`rootdir'/Mexico/Inputs"				// User inputs
	local outdir  "`rootdir'/Mexico/Outputs"			// CHANGE 3: table of Section 9

	//	File paths
	// CHANGE 1 (Marola, 6 Dec 2026): the aggregates with the inactive of the microdata (00009); new output names
	//   ORIGINAL: local aggregates_file "001-Data Aggregates.dta"
	//   ORIGINAL: local output_file     "synthetic_affiliates_`sample_name'pct_sample.dta"
	//   ORIGINAL: local weight_file     "synthetic_weights_`sample_name'pct_sample.dta"
	local baseyear_file   "baseyear_data_`country'.dta"
	// CHANGE 4 (Marola, 7 Dec 2026): month in which the contributors of the aggregates (contrA, contrT) are counted.
	// 12 = December (the IMSS count): a contributor is a person who contributes in that month. 0 = as before: a
	// contributor is a person who contributed in any month of the data year. The file names follow: v3 with the
	// reference month, v2 with 0.
	//   ORIGINAL: local aggregates_file "001-Data Aggregates - inactive from microdata.dta"
	//   ORIGINAL: local output_file     "synthetic_affiliates_`sample_name'pct_sample_v2.dta"
	//   ORIGINAL: local weight_file     "synthetic_weights_`sample_name'pct_sample_v2.dta"
	local contr_ref_month = 12
	if `contr_ref_month' == 0 {
		local vtag            "v2"
		local aggregates_file "001-Data Aggregates - inactive from microdata.dta"
	}
	else {
		local vtag            "v3"
		local aggregates_file "001-Data Aggregates - affiliates from microdata v3.dta"
	}
	// CHANGE 6 (Marola, 8 Dec 2026): class split by age from another source (file relative to indir; "" = the aggregates).
	// Format (any country): csv with data_year (one value), age (age in data_year), share_old (share of class 1 among the
	// contributors); optional gender (1/2; without it both sexes) and share_old_noncontr. Outputs: v5.
	local class_split_file "Defaults/class_split/class_split_MEX_2018.csv"
	if "`class_split_file'" != "" & `contr_ref_month' > 0 local vtag "v5"
	local output_file     "synthetic_affiliates_`sample_name'pct_sample_`vtag'.dta"
	local weight_file     "synthetic_weights_`sample_name'pct_sample_`vtag'.dta"

	// CHANGE 2 (Marola, 6 Dec 2026): 1 = every person of a cell is used once before anyone is used twice; 0 = original
	local spread_copies   = 1

	// CHANGE 3 (Marola, 6 Dec 2026): settings of the verification against the microdata (Section 9)
	//   ORIGINAL (changed by CHANGE 4): local check_file      "synthetic_vs_microdata_`country'_v2.csv"
	local check_file      "synthetic_vs_microdata_`country'_`vtag'.csv"
	local min_cell        = 5		// means of cells with fewer people are not written
	local min_persons_jump = 30		// the change from one age to the next is compared where both ages have this many people
	local max_copies_flag = 3		// cells where the microdata persons are used more than this many times on average
	local max_jump_gap    = 0.10	// cells where the change from the age before differs from the microdata by more than this

	// CHANGE 1: stop early if an input is missing
	foreach f in baseyear_file aggregates_file wage_growth_file {
		capture confirm file "`indir'/``f''"
		if _rc {
			display as error "Not found: `indir'/``f''"
			if "`f'" == "aggregates_file" display as error "Run 00009 first."
			if "`f'" == "wage_growth_file" display as error "Copy it to `indir' from the input folder used for the current synthetic file."
			exit 601
		}
	}
	capture mkdir "`outdir'"


	//	Create output folder if needed
	capture mkdir "Output"

	set seed `seed'

	//	Rebasing indices: cumulative growth between the year of the data and the base year
	local wage_index = 1
	local cpi_index  = 1
	if `rebase' == 1 {
		import delimited "`indir'/`wage_growth_file'", clear
		keep if iso3 == "`country'" & inrange(year, `data_year' + 1, `base_year')
		assert _N == `base_year' - `data_year'
		generate double ln_w = ln(1 + wage_growth / 100)
		generate double ln_c = ln(1 + cpi / 100)
		quietly summarize ln_w
		local wage_index = exp(r(sum))
		quietly summarize ln_c
		local cpi_index  = exp(r(sum))
		display as result "Rebasing `data_year' to `base_year': wage index = " %6.4f `wage_index' " | CPI index = " %6.4f `cpi_index'
		clear
	}


// =============================================================================
//	SECTION 1: BUILD INDIVIDUAL-LEVEL POOL FROM BASEYEAR
// =============================================================================

	// Open the dataset
	cd "`indir'"
	use "`baseyear_file'", clear


	//	Individual-level summaries (constant within person)
	// CHANGE 4 (Marola, 7 Dec 2026): any_contr = 1 if contributed in any month of the data year (what ever_contr was);
	// ever_contr = 1 if the person contributes in the reference month (contr_ref_month > 0), equal to any_contr with 0.
	//   ORIGINAL: bysort id: egen ever_contr       = max(dens)                    // 1 if contributed any month
	bysort id: egen any_contr        = max(dens)                    // 1 if contributed any month
	if `contr_ref_month' == 0 generate ever_contr = any_contr
	else bysort id: egen ever_contr  = max(dens * (month == `contr_ref_month'))	// 1 if contributes in the reference month
	bysort id: egen avg_wage_ind     = mean(wage)  		            // mean wage while contributing
	bysort id: egen iacc_dec_ind     = max(iacc * (month == 12))    // December balance

	// Compute the person's reference wage
	// Note: this is capped by observed min and max wages for working individuals
	summ avg_wage_ind
	local avg_wage = r(mean)
	local min_wage = r(min)
	local max_wage = r(max)
	generate reference_wage = max(min(wage_relative_mean * `avg_wage', `max_wage'), `min_wage')
	replace  reference_wage = wage if !missing(wage)



	preserve
		//	Drop age and gender from the monthly file — these individual constants
		//	will come from sampled_indiv via joinby, which is necessary so that
		//	individuals imputed for missing cells carry the correct target age
		drop age gender

		//	Save full monthly data (we will join back to this later)
		sort id month
		tempfile monthly_full
		save `monthly_full'
	restore

	//	One observation per individual for the sampling step
	keep if month == 12
	rename (loa los) (loa_dec los_dec)			// affiliation and service at the end of the data year (used for the DB/DC assignment and the pre-reform credit)
	//   ORIGINAL (changed by CHANGE 4): keep id age gender ever_contr avg_wage_ind iacc_dec_ind reference_wage loa_dec los_dec
	keep id age gender ever_contr any_contr avg_wage_ind iacc_dec_ind reference_wage loa_dec los_dec

	tempfile indiv_pool
	save `indiv_pool'

	// CHANGE 3 (Marola, 6 Dec 2026): microdata cells and persons, for the verification against the microdata (Section 9),
	// kept before Section 3b adds the copies for the ages without microdata
	local n_micro = _N
	preserve
		// CHANGE 4 (Marola, 7 Dec 2026): micro_any = contributed in any month; micro_contr = contributor as the generator
		// defines it (reference month with contr_ref_month > 0)
		//   ORIGINAL: keep id age gender ever_contr
		//   ORIGINAL: rename (id age ever_contr) (micro_id micro_age micro_contr)
		keep id age gender ever_contr any_contr
		rename (id age ever_contr any_contr) (micro_id micro_age micro_contr micro_any)
		tempfile micro_ids
		save `micro_ids'
	restore
	preserve
		// CHANGE 4 (Marola, 7 Dec 2026): micro_contributors stays the persons with a contribution in any month;
		// micro_contributors_ref = persons contributing in the reference month
		//   ORIGINAL: collapse (count) micro_persons=id (sum) micro_contributors=ever_contr (mean) micro_los=los_dec micro_loa=loa_dec, by(age gender)
		collapse (count) micro_persons=id (sum) micro_contributors=any_contr micro_contributors_ref=ever_contr	///
				 (mean) micro_los=los_dec micro_loa=loa_dec, by(age gender)
		tempfile micro_cells
		save `micro_cells'
	restore

// =============================================================================
//	SECTION 2: COMPUTE CURRENT CELL STATISTICS FROM BASEYEAR
// =============================================================================

	//	Current counts and means by cell
	collapse (count) current_affiliates   = id            ///
			 (sum)   current_contributors = ever_contr   ///
			 (mean)  current_wage         = avg_wage_ind  ///
			 (mean)  current_iacc         = iacc_dec_ind, ///
			 by(age gender)

	tempfile cur_agg
	save `cur_agg'



// =============================================================================
//	SECTION 3: LOAD TARGET AGGREGATES
// =============================================================================

	cd "`indir'"
	use "`aggregates_file'", clear

	//	Keep contrA and contrT separately — both are matched from the baseyear pool
	//  contrT individuals are synthetically re-labelled
	keep age gender numA contrA contrT wage iacc
	rename (numA contrA contrT wage iacc) ///
		   (target_affiliates target_contrA target_contrT target_wage target_iacc)

	//	Drop cells with no target affiliates
	drop if missing(target_affiliates) | target_affiliates == 0

	//	Apply sample fraction up-front so all downstream expand/sampling
	//	steps work on the reduced target counts (much faster than building
	//	the full dataset and sampling at the end)
	if `sample_fraction' < 1 {
		replace target_affiliates = max(1, round(target_affiliates * `sample_fraction'))
		replace target_contrA     = max(0, round(target_contrA     * `sample_fraction'))
		replace target_contrT     = max(0, round(target_contrT     * `sample_fraction'))
		replace target_contrA     = min(target_contrA, target_affiliates)
		replace target_contrT     = min(target_contrT, target_affiliates - target_contrA)
	}

	//	Rebase the wage and account balance targets to the base year (the account balance is moved with wages, which keeps the
	//	ratio of balance to wage of the data year)
	replace target_wage = target_wage * `wage_index'
	replace target_iacc = target_iacc * `wage_index'

	generate target_contributors = target_contrA + target_contrT

	tempfile targets
	save `targets'


// =============================================================================
//	SECTION 3b: AUGMENT POOL FOR TARGET CELLS MISSING FROM BASEYEAR
// =============================================================================
//	Some target cells (e.g. ages >65, young females) have no observations in
//	the baseyear. For each such cell we find the nearest available age within
//	the same gender and copy those individuals into the pool, re-labelling
//	them with the target age. If a gender has no data at all, we fall back to
//	the nearest age in the opposite gender.

	//	Record which (age, gender) cells exist in the pool
	use `indiv_pool', clear
	keep age gender
	duplicates drop
	tempfile pool_cells
	save `pool_cells'

	//	Identify target cells absent from the pool
	use `targets', clear
	merge 1:1 age gender using `pool_cells', keep(master) nogenerate
	keep age gender
	count
	local n_missing = r(N)

	if `n_missing' > 0 {

		rename age target_age

		//	--- Pass 1: nearest age, same gender ---
		joinby gender using `pool_cells'
		generate _diff = abs(target_age - age)
		bysort target_age gender (_diff age): keep if _n == 1
		rename age donor_age
		//	gender variable = target gender = donor gender (same-gender match)
		tempfile donor_same
		save `donor_same'

		//	--- Pass 2: fallback for any target_age/gender still unmatched ---
		//	(occurs only when an entire gender is absent from the pool;
		//	in that case borrow from the nearest age across both genders)
		use `targets', clear
		merge 1:1 age gender using `pool_cells', keep(master) nogenerate
		keep age gender
		rename age target_age
		merge 1:1 target_age gender using `donor_same', keep(master) nogenerate
		count
		if r(N) > 0 {
			//	Rename pool variables to avoid name conflicts in cross-join
			preserve
				use `pool_cells', clear
				rename (age gender) (donor_age donor_gender)
				tempfile pool_all
				save `pool_all'
			restore
			cross using `pool_all'
			generate _diff = abs(target_age - donor_age)
			bysort target_age gender (_diff donor_age): keep if _n == 1
			drop _diff donor_gender
			append using `donor_same'
			save `donor_same', replace
		}

		//	--- Pull donor individuals and re-label with target age ---
		use `donor_same', clear
		//	donor_age and gender identify the pool rows to copy
		rename (donor_age gender) (age gender)
		joinby age gender using `indiv_pool'

		//	Overwrite age with the target age
		drop age
		rename target_age age

		//	Append imputed individuals to the pool
		append using `indiv_pool'
		save `indiv_pool', replace
	}


// =============================================================================
//	SECTION 3c (CHANGE 4, Marola, 7 Dec 2026): CELLS OF THE POOL WITHOUT A CONTRIBUTOR
// =============================================================================
//	A cell can have persons but none who contributes in the reference month (in the Mexican microdata: men aged 16,
//	one person). Step 4a would then sample no contributor for it and the contributors of its target would be lost.
//	The contributors of the nearest age that has them, same gender, are copied into the cell with its age, as
//	Section 3b does for the cells without persons. Only with contr_ref_month > 0: with 0 the file is that of 6 Dec.
	if `contr_ref_month' > 0 {
		use `indiv_pool', clear
		keep if ever_contr == 1
		keep age gender
		duplicates drop
		tempfile contr_cells
		save `contr_cells'

		use `targets', clear
		keep if target_contributors > 0
		merge 1:1 age gender using `contr_cells', keep(master) nogenerate
		keep age gender
		quietly count
		local n_nocontr = r(N)
		display as text "Cells with a contributor target and no contributor in the pool: `n_nocontr'"
		if `n_nocontr' > 0 {
			list age gender, noobs
			rename age target_age
			joinby gender using `contr_cells'
			generate _diff = abs(target_age - age)
			bysort target_age gender (_diff age): keep if _n == 1
			drop _diff
			joinby age gender using `indiv_pool'
			keep if ever_contr == 1
			drop age
			rename target_age age
			append using `indiv_pool'
			save `indiv_pool', replace
		}
	}


// =============================================================================
//	SECTION 3d (CHANGE 5, Marola, 8 Dec 2026): GROUPS OF THE POOL WITH FEW PERSONS (review item N5)
// =============================================================================
//	Step 4a draws the contributors and the non-contributors of a cell from the persons of the pool in that group. A
//	group with very few persons gives the same few careers hundreds of times (men aged 16: 1 person; men aged 17: 14
//	persons, 5 of them contributors). Such a group takes, in addition, the persons of the same sex and status of the
//	nearest ages (the nearest first; ties: the younger) until it has min_donors persons, re-labelled with its age, as
//	Sections 3b and 3c do. Only groups that the targets need are looked at. min_donors = 0 gives the file of 7 Dec.
	local min_donors = 30
	if `min_donors' > 0 {
		use `indiv_pool', clear
		contract age gender ever_contr, freq(_n_grp)
		tempfile grp_n
		save `grp_n'

		use `targets', clear
		generate byte _need1 = target_contributors > 0
		generate byte _need0 = (target_affiliates - target_contributors) > 0
		keep age gender _need0 _need1
		reshape long _need, i(age gender) j(ever_contr)
		keep if _need == 1
		drop _need
		merge 1:1 age gender ever_contr using `grp_n', keep(master match) nogenerate
		replace _n_grp = 0 if missing(_n_grp)
		keep if _n_grp < `min_donors'
		quietly count
		local n_small = r(N)
		display as text "Groups of the pool with fewer than `min_donors' persons: `n_small'"
		if `n_small' > 0 {
			list age gender ever_contr _n_grp, noobs
			rename (age _n_grp) (target_age _n_own)
			joinby gender ever_contr using `grp_n'
			drop if age == target_age
			generate _diff = abs(target_age - age)
			sort target_age gender ever_contr _diff age
			by target_age gender ever_contr: generate double _cum = _n_own + sum(_n_grp)
			by target_age gender ever_contr: keep if _cum - _n_grp < `min_donors'
			display as text "Donor ages added:"
			list target_age gender ever_contr age _n_grp, noobs sepby(target_age gender ever_contr)
			keep target_age gender ever_contr age
			joinby age gender ever_contr using `indiv_pool'
			drop age
			rename target_age age
			append using `indiv_pool'
			save `indiv_pool', replace
		}
	}


// =============================================================================
//	SECTION 4: SAMPLE INDIVIDUALS TO MATCH TARGET AFFILIATE COUNTS
// =============================================================================

	use `indiv_pool', clear

	//	Attach targets and current aggregates to every individual in the pool.
	//	cur_agg uses keep(match master) so that cells imputed in Section 3b
	//	(absent from the original baseyear) are retained with missing current_*
	//	values — those variables are informational only and not used in Step 4a.
	merge m:1 age gender using `targets', keep(match) nogenerate
	merge m:1 age gender using `cur_agg', keep(match master) nogenerate

	//	---------------------------------------------------------------------
	//	Step 4a: Sample contributors and non-contributors separately so that
	//	promoted/demoted status changes are avoided and every contributor
	//	has a valid avg_wage_ind.
	//	---------------------------------------------------------------------

	generate target_noncontr = target_affiliates - target_contributors


	//	--- Sample contributors from the contributor pool ---
	preserve
		keep if ever_contr == 1

		//	(1) Random shuffle + sample down
		generate _u = runiform()
		sort age gender _u
		by age gender: keep if _n <= target_contributors

		//	(2) Expand up where target > pool size
		bysort age gender: generate _cell_n = _N
		generate _rep = max(ceil(target_contributors / max(_cell_n, 1)), 1)
		if `spread_copies' == 1 generate long _row = _n		// CHANGE 2: identifies the person, to number its copies
		expand _rep
		drop _rep _cell_n

		//	(3) Final trim to exactly target_contributors per cell
		// CHANGE 2 (Marola, 6 Dec 2026): with spread_copies = 1 all first copies come before any second copy, so the trim
		// keeps every person once and repeats a random set of them; in the original the copies of a person have the same
		// _u and sit together, so the trim keeps both copies of the first persons and drops the others.
		//   ORIGINAL: sort age gender _u
		if `spread_copies' == 1 {
			bysort _row: generate long _copy = _n
			sort age gender _copy _u
			drop _row _copy
		}
		else sort age gender _u
		by age gender: keep if _n <= target_contributors
		drop _u

		tempfile sampled_contr
		save `sampled_contr'
	restore


	//	--- Sample non-contributors from the non-contributor pool ---
	//	For cells where the pool has no non-contributors, clone contributors from
	//	the same cell and re-label them so those cells can still hit their targets.
	bysort age gender: egen _has_noncontr = max(ever_contr == 0)
	generate _need_synthetic = (target_noncontr > 0 & _has_noncontr == 0 & ever_contr == 1)

	preserve
		keep if _need_synthetic == 1
		replace ever_contr   = 0
		replace avg_wage_ind = .
		replace iacc_dec_ind = 0
		generate byte cloned_nc = 1		// CHANGE 4 (Marola, 7 Dec 2026): marks these clones; their months are set to 0 in Section 5
		tempfile synthetic_noncontr
		save `synthetic_noncontr', emptyok
	restore

	keep if ever_contr == 0
	keep if target_noncontr > 0

	append using `synthetic_noncontr'

	if _N > 0 {

		//	(1) Random shuffle + sample down
		generate _u = runiform()
		sort age gender _u
		by age gender: keep if _n <= target_noncontr

		//	(2) Expand up where target > pool size
		bysort age gender: generate _cell_n = _N
		generate _rep = max(ceil(target_noncontr / max(_cell_n, 1)), 1)
		if `spread_copies' == 1 generate long _row = _n		// CHANGE 2: identifies the person, to number its copies
		expand _rep
		drop _rep _cell_n

		//	(3) Final trim to exactly target_noncontr per cell
		// CHANGE 2 (Marola, 6 Dec 2026): as for the contributors above
		//   ORIGINAL: sort age gender _u
		if `spread_copies' == 1 {
			bysort _row: generate long _copy = _n
			sort age gender _copy _u
			drop _row _copy
		}
		else sort age gender _u
		by age gender: keep if _n <= target_noncontr
		drop _u

	}

	drop _has_noncontr _need_synthetic

	//	Reassemble both groups and assign synthetic IDs
	append using `sampled_contr'
	// CHANGE 4 (Marola, 7 Dec 2026): cloned_nc = 0 for everyone who is not a clone made above
	capture confirm variable cloned_nc, exact
	if _rc generate byte cloned_nc = 0
	replace cloned_nc = 0 if missing(cloned_nc)
	generate new_id = _n


	//	---------------------------------------------------------------------
	//	Step 4b: Rescale wages and iacc so that each cohort mean matches the
	//	target. A single cell-level multiplier is applied to every individual
	//	in the cell, preserving the relative distribution of wages and balances
	//	within the cohort while shifting the mean to the target value.
	//
	//	  scaled_wage_i = wage_i × (target_mean / sample_mean)
	//
	//	After this step: mean(scaled_wage) = target_wage  ✓
	//	                 relative dispersion is unchanged  ✓
	//	---------------------------------------------------------------------
	// CHANGE 4 (Marola, 7 Dec 2026): mean over the contributors only. With contr_ref_month > 0 the other group has persons
	// with a wage (they contributed in other months of the year); the target wage is that of the contributors.
	// With contr_ref_month = 0 the result is the original one.
	//   ORIGINAL: bysort age gender: egen _samp_wage = mean(avg_wage_ind)    // missing for non-contributors → contributor mean ✓
	generate double _wage_of_contr = avg_wage_ind if ever_contr == 1 | `contr_ref_month' == 0
	bysort age gender: egen _samp_wage = mean(_wage_of_contr)
	drop _wage_of_contr

	//	Compute iacc sample mean over contributors only.
	//	Non-contributors (including synthetic ones) have iacc_dec_ind = 0, which
	//	would dilute the mean and inflate _scale_iacc if included.
	generate _iacc_contr = iacc_dec_ind if ever_contr == 1
	bysort age gender: egen _samp_iacc = mean(_iacc_contr)
	drop _iacc_contr

	generate _scale_wage = target_wage / _samp_wage
	generate _scale_iacc = target_iacc / _samp_iacc
	// Sparse cells (no contributors sampled) produce missing scale factors.
	// Set them to 1 so non-contributors keep their original value (zero iacc, original reference_wage)
	// rather than propagating missing through multiplication.
	replace _scale_wage = 1 if missing(_scale_wage)
	replace _scale_iacc = 1 if missing(_scale_iacc)

	replace avg_wage_ind     = avg_wage_ind     * _scale_wage if ever_contr == 1
	replace reference_wage   = reference_wage   * _scale_wage if ever_contr == 0
	replace iacc_dec_ind     = iacc_dec_ind     * _scale_iacc

	drop _samp_wage _samp_iacc


	//	---------------------------------------------------------------------
	//	Step 4c: Assign DB/DC pension class within each group.
	//	ever_contr is already correct from the split sampling — no reassignment.
	//	pre97_credit = 1: the DB class goes to the persons with the longest observed affiliation (loa) in the
	//	                  age x gender x contributor cell (ties broken at random), the DC class (DC) to the rest.
	//	pre97_credit = 0: random assignment, as before.
	//	In both cases the number of DB and DC persons in each cell is target_contrT and target_contrA:
	//	  Among contributors: target_contrT -> DB, target_contrA -> DC.
	//	  Among non-contributors: DB / DC in proportion to the contrT / contrA shares.
	//	---------------------------------------------------------------------
	generate _u2 = runiform()
	generate double _score = cond(`pre97_credit' == 1, -loa_dec, 0)
	replace  _score = 0 if missing(_score)
	sort age gender ever_contr _score _u2
	by age gender ever_contr: generate _rank = _n
	by age gender ever_contr: generate _ncell = _N

	generate _cA = round(target_contrA)
	generate _cT = round(target_contrT)

	// CHANGE 6 (Marola, 8 Dec 2026): with class_split_file, the DB number of each cell comes from the file: contributors
	// round(contributors of the cell x share_old), the rest DC; non-contributors with share_old_noncontr (below).
	// The ranks above are kept (the merge reorders the rows, but every variable used below is already computed).
	if "`class_split_file'" != "" {
		preserve
			import delimited using "`indir'/`class_split_file'", clear asdouble
			foreach v in data_year age share_old {
				capture confirm numeric variable `v'
				if _rc {
					display as error "class_split_file: no numeric column `v' in `class_split_file'"
					exit 111
				}
			}
			quietly summarize data_year
			if r(min) != r(max) {
				display as error "class_split_file: one data_year only"
				exit 198
			}
			local cs_year = r(min)
			capture confirm variable share_old_noncontr
			if _rc generate double share_old_noncontr = share_old
			capture confirm variable gender
			if _rc {
				expand 2
				bysort age: generate byte gender = _n
			}
			// Base-year age of the same cohort
			generate int cs_age = age + (`base_year' - `cs_year')
			keep cs_age gender share_old share_old_noncontr
			tempfile cs_rows
			save `cs_rows'
			// Every cell of the targets: the nearest age of the file (ties: the younger)
			use `targets', clear
			keep age gender
			joinby gender using `cs_rows'
			generate _d = abs(age - cs_age)
			bysort age gender (_d cs_age): keep if _n == 1
			rename (share_old share_old_noncontr) (_cs_old _cs_old_nc)
			keep age gender _cs_old _cs_old_nc
			tempfile cs_cell
			save `cs_cell'
		restore
		quietly merge m:1 age gender using `cs_cell', keep(master match) nogenerate
		display as text "Class split: data year `cs_year' moved to `base_year' by cohort (`class_split_file')"
		replace _cT = round(_ncell * _cs_old)  if ever_contr == 1 & !missing(_cs_old)
		replace _cA = _ncell - _cT             if ever_contr == 1 & !missing(_cs_old)
	}

	//	Contributors: DB first (longest observed affiliation), then DC
	generate pension_class = .
	replace pension_class = 1 if ever_contr == 1 & _rank <= _cT                       // DB
	replace pension_class = 2 if ever_contr == 1 & _rank >  _cT & _rank <= _cT + _cA // DC

	//	Non-contributors: DB / DC in proportion to the contrT share of the cell (same ordering)
	generate _db_share = target_contrT / target_contributors
	replace  _db_share = 0 if missing(_db_share)
	// CHANGE 6 (Marola, 8 Dec 2026): share of the file for the non-contributors
	if "`class_split_file'" != "" replace _db_share = _cs_old_nc if !missing(_cs_old_nc)
	replace pension_class = 1 if ever_contr == 0 & _rank <= round(_ncell * _db_share)   // DB
	replace pension_class = 2 if ever_contr == 0 & _rank >  round(_ncell * _db_share)   // DC

	label define pension_classLAB 1 "DB" 2 "DC"
	label values pension_class pension_classLAB

	// CHANGE 6 (Marola, 8 Dec 2026): contributors of each class before and after the file, on screen
	if "`class_split_file'" != "" {
		preserve
			keep if ever_contr == 1
			bysort age gender: keep if _n == 1
			generate double _db_agg  = round(target_contrT)
			generate double _db_file = _cT
			collapse (sum) _db_agg _db_file
			display as result "Class split (contributors in the sample, class 1): aggregates " %12.0fc _db_agg[1] " | file " %12.0fc _db_file[1]
		restore
		drop _cs_old _cs_old_nc
	}
	drop _u2 _score _rank _ncell _cA _cT _db_share target_noncontr


	//	---------------------------------------------------------------------
	//	Step 4c-bis: Pre-reform affiliation and service credit of the DB class
	//	  affiliation before the reform (months) = (age at the reform date - age at first affiliation) x 12
	//	  service before the reform (months)     = affiliation x min(1, observed density x pre97_density_mult)
	//	Age is the age in the data year; the reform date is (data_year - reform_year + 0.5) years earlier.
	//	---------------------------------------------------------------------
	generate double los_pre97 = 0
	generate double loa_pre97 = 0
	if `pre97_credit' == 1 {
		generate double _age97   = age - (`data_year' - `reform_year') - 0.5
		generate double _start   = cond(gender == 1,					///
				`pre97_start_min_m' + (`pre97_start_max_m' - `pre97_start_min_m') * runiform(),	///
				`pre97_start_min_f' + (`pre97_start_max_f' - `pre97_start_min_f') * runiform())
		generate double _dens    = cond(loa_dec > 0, min(los_dec / loa_dec, 1), 0)
		replace  _dens = 0 if missing(_dens)
		replace  loa_pre97 = round(12 * max(_age97 - _start, 0))			if pension_class == 1
		replace  los_pre97 = round(loa_pre97 * min(1, _dens * `pre97_density_mult'))	if pension_class == 1
		drop _age97 _start _dens
	}
	drop loa_dec los_dec


	//	---------------------------------------------------------------------
	//	Step 4d: Keep the per-individual scaling factors alongside the
	//	original id so we can apply them to the monthly data.
	//	---------------------------------------------------------------------
	//   ORIGINAL (changed by CHANGE 4, cloned_nc added): keep new_id id age gender pension_class ever_contr
	keep new_id id age gender pension_class ever_contr cloned_nc                ///
		 avg_wage_ind iacc_dec_ind reference_wage                              ///
		 _scale_wage _scale_iacc target_wage target_iacc los_pre97 loa_pre97      ///
		 current_affiliates current_contributors current_wage current_iacc       ///
		 target_affiliates target_contrA target_contrT target_contributors

	tempfile sampled_indiv
	save `sampled_indiv'


// =============================================================================
//	SECTION 5: EXPAND BACK TO MONTHLY STRUCTURE
// =============================================================================

	//	Join each sampled individual to their 12 monthly observations.
	//	Individuals sampled with replacement (clones) get new_id but share
	//	the original monthly record pattern.
	use `sampled_indiv', clear

	//	Bring in the monthly data via the original id
	joinby id using `monthly_full'

	//	Apply wage rescaling to monthly wages (contributors only)
	replace wage           = wage           * _scale_wage if dens == 1
	// 	Also scale up reference wages (contributors only — non-contributors were
	//	already scaled once in Section 4b; scaling here again would double-apply it)
	replace reference_wage = reference_wage * _scale_wage if ever_contr == 1

	// Cap reference wages to be not more than the average of the wage of working individuals for people of retirement age
	capture drop avg_wage_age
	bysort age : egen avg_wage_age   = mean(wage)
	replace reference_wage = avg_wage_age if reference_wage > avg_wage_age & age > 65
	drop avg_wage_age


	//	Non-contributors: no contributions in any month and wage must be missing
	//	(synthetic non-contributors are clones of contributors whose monthly rows carry dens = 1; without this they would
	//	be counted as contributors in the verification below, and the contrA / contrT totals would not match)
	// CHANGE 4 (Marola, 7 Dec 2026): with contr_ref_month > 0 only the clones are set to 0; the other persons of the
	// group keep the months they contributed in the year (none of them in the reference month)
	//   ORIGINAL: replace dens = 0 if ever_contr == 0
	if `contr_ref_month' == 0 replace dens = 0 if ever_contr == 0
	else replace dens = 0 if cloned_nc == 1
	replace wage = . if dens == 0

	//	Apply iacc rescaling to every month's balance
	replace iacc = iacc * _scale_iacc

	drop _scale_wage _scale_iacc
	//	pension_class from sampled_indiv is broadcast to all 12 monthly rows by joinby
	//	(it was dropped from monthly_full in Section 1, so no variable conflict)

	// Save the weights for each sampled individual - for use in the transition rate models
	preserve
		cd "`indir'"
		keep if month ==12
		collapse (count) weight=new_id, by(id)
		save "`weight_file'", replace
	restore


	// CHANGE 3 (Marola, 6 Dec 2026): link from each synthetic person to the microdata person it copies (Section 9)
	preserve
		bysort new_id: keep if _n == 1
		keep new_id id
		rename (new_id id) (id micro_id)
		tempfile link
		save `link'
	restore

	//	Replace the individual id with the new synthetic id
	replace id = new_id
	drop new_id


// =============================================================================
//	SECTION 7: FINAL CLEANUP AND SAVE
// =============================================================================

	//	Drop temporary merge variables carried from aggregates
	capture drop target_affiliates target_contrA target_contrT target_contributors target_wage target_iacc
	capture drop current_affiliates current_contributors current_wage current_iacc

	//	Generate a weight term
	generate weight = 1 / `sample_fraction'

	// Cap individual accounts as a hypothetical maximum (country-specific)
	// Some people in the data have very large IACCs (about 1% of obs)
	replace iacc = min(iacc, los * reference_wage * 0.20)

	//	Add the pre-reform affiliation and service credit (DB class only). This is done after the cap above, because the
	//	account balance only reflects the contributions since the reform.
	replace los = los + los_pre97
	replace loa = loa + loa_pre97

	//	Sort and save
	sort id month
	compress
	keep age gender id pension_class yob wage dens year month loa los iacc ///
		 spell_length wage_decile_ref wage_decile wage_decile_age_sex ///
		 status weight reference_wage los_pre97 loa_pre97
	cd "`indir'"
	save "`output_file'", replace

	display as result _n ///
		"Synthetic dataset saved to: `output_file'" _n ///
		"Observations: " _N _n ///
		"Individuals:  " _N / 12


// =============================================================================
//	SECTION 8: VERIFICATION — compare synthetic aggregates to targets
// =============================================================================

	//	Compute synthetic aggregates
	//	Wage and iacc are computed over contributors only to match how target_wage
	//	and target_iacc are defined in the admin data. Non-contributors now carry
	//	a reference wage in the wage field and iacc = 0, so including them would
	//	make synthetic means incomparable to the contributor-only targets.
	// CHANGE 4 (Marola, 7 Dec 2026): with contr_ref_month > 0 the contributors compared with the targets are those of the
	// reference month, and the mean wage is taken over them
	//   ORIGINAL: bysort id: egen _ever_contr = max(dens)
	//   ORIGINAL: bysort id: egen _contrA     = max(dens * (pension_class == 2))
	//   ORIGINAL: bysort id: egen _contrT     = max(dens * (pension_class == 1))
	generate byte _in_ref = cond(`contr_ref_month' == 0, 1, month == `contr_ref_month')
	bysort id: egen _ever_contr = max(dens * _in_ref)
	bysort id: egen _contrA     = max(dens * _in_ref * (pension_class == 2))
	bysort id: egen _contrT     = max(dens * _in_ref * (pension_class == 1))
	drop _in_ref
	generate     _wage_contr    = wage if dens == 1
	bysort id: egen _avg_wage   = mean(_wage_contr)
	if `contr_ref_month' != 0 replace _avg_wage = . if _ever_contr == 0		// CHANGE 4: mean wage of the contributors only
	bysort id: egen _iacc_dec   = max(iacc * (month == 12))   // December balance regardless of dens
	replace      _iacc_dec      = . if _ever_contr == 0        // exclude non-contributors from mean
	drop _wage_contr
	keep if month == 12

	//	Pre-reform credit: only DB-class persons have one, and the DB / DC counts above are unchanged
	assert los_pre97 == 0 & loa_pre97 == 0 if pension_class == 2
	display as result _n "=== PRE-REFORM SERVICE CREDIT (years), DB-class persons by age group ==="
	preserve
		keep if pension_class == 1
		generate agegrp = recode(age, 29, 39, 49, 54, 59, 64, 120)
		generate credit_yrs = los_pre97 / 12
		generate loa_pre_yrs = loa_pre97 / 12
		tabstat credit_yrs loa_pre_yrs, by(agegrp) statistics(n mean p50 p90) columns(statistics)
	restore

	collapse (count) synthetic_affiliates = id           ///
			 (sum)   synthetic_contrA     = _contrA      ///
			 (sum)   synthetic_contrT     = _contrT      ///
			 (mean)  synthetic_wage       = _avg_wage    ///
			 (mean)  synthetic_iacc       = _iacc_dec,   ///
			 by(age gender)

	//	Merge back the targets for comparison
	merge 1:1 age gender using `targets', keep(match master) nogenerate

	//	Display differences as % of target
	generate diff_aff_pct    = 100 * (synthetic_affiliates - target_affiliates) / target_affiliates
	generate diff_contrA_pct = 100 * (synthetic_contrA     - target_contrA)     / target_contrA
	generate diff_contrT_pct = 100 * (synthetic_contrT     - target_contrT)     / target_contrT
	generate diff_wage_pct   = 100 * (synthetic_wage       - target_wage)       / target_wage
	generate diff_iacc_pct   = 100 * (synthetic_iacc       - target_iacc)       / target_iacc

	display as result _n "=== VERIFICATION: mean absolute % deviation from targets ==="
	summarize diff_aff_pct diff_contrA_pct diff_contrT_pct diff_wage_pct diff_iacc_pct, format

	//	Flag cells with >1% deviation
	list age gender diff_aff_pct diff_contrA_pct diff_contrT_pct diff_wage_pct diff_iacc_pct ///
		if abs(diff_wage_pct) > 1 | abs(diff_iacc_pct) > 1, noobs


// =============================================================================
//	SECTION 9 (CHANGE 3, Marola, 6 Dec 2026): THE SYNTHETIC FILE AGAINST THE MICRODATA
// =============================================================================
//	By age and sex: affiliates and their share without contributions, how many times each microdata person is used,
//	mean service and affiliation in the records (without the credit for service before the reform, which the microdata
//	do not have), and the change of the affiliates from the age before, in the synthetic file and in the microdata.
//	Ages without microdata (copies of the nearest age, Section 3b) say so in the column source.

	cd "`indir'"
	use id month age gender dens los loa los_pre97 loa_pre97 using "`output_file'", clear
	bysort id: egen byte syn_contr = max(dens > 0 & !missing(dens))
	// CHANGE 4 (Marola, 7 Dec 2026): contributes in the reference month (any month with contr_ref_month = 0), and the
	// months contributed in the year
	bysort id: egen byte syn_contr_ref = max(dens > 0 & !missing(dens) & (month == `contr_ref_month' | `contr_ref_month' == 0))
	bysort id: egen double syn_months  = total(dens)
	keep if month == 12
	merge 1:1 id using `link', keep(1 3)
	assert _merge == 3
	drop _merge
	merge m:1 micro_id using `micro_ids', keep(1 3)
	assert _merge == 3
	drop _merge
	generate double los_data = los - los_pre97		// service in the records (the credit for service before the reform is not in the microdata)
	generate double loa_data = loa - loa_pre97
	generate byte cloned_contr = micro_contr == 1 & syn_contr == 0	// non-contributors cloned from contributors (cells without non-contributors)
	bysort micro_id: generate byte _first_any = _n == 1
	quietly count if _first_any
	local used_total = r(N)
	bysort age gender micro_id: generate byte _first = _n == 1
	bysort age gender micro_id: generate long _ncopies = _N
	//   ORIGINAL (changed by CHANGE 4, two sums added): collapse (count) syn_records=id (sum) syn_contributors=syn_contr unique_persons=_first cloned_contr
	collapse (count) syn_records=id (sum) syn_contributors=syn_contr unique_persons=_first cloned_contr	///
			 syn_contributors_ref=syn_contr_ref syn_months											///
			 (max) max_copies=_ncopies (mean) syn_los=los_data syn_loa=loa_data						///
			 (min) donor_age_min=micro_age (max) donor_age_max=micro_age, by(age gender)

	merge 1:1 age gender using `micro_cells', keep(1 3) nogenerate
	generate double syn_affiliates       = syn_records / `sample_fraction'
	generate double syn_share_inactive   = 1 - syn_contributors / syn_records
	generate double micro_share_inactive = 1 - micro_contributors / micro_persons if micro_persons >= `min_cell' & !missing(micro_persons)
	// CHANGE 4 (Marola, 7 Dec 2026): share not contributing in the reference month, synthetic file and microdata, and
	// the average number of contributors of the year (months contributed / 12, weighted)
	generate double syn_share_not_ref    = 1 - syn_contributors_ref / syn_records
	generate double micro_share_not_ref  = 1 - micro_contributors_ref / micro_persons if micro_persons >= `min_cell' & !missing(micro_persons)
	replace micro_contributors_ref = . if micro_persons < `min_cell' | missing(micro_persons)
	generate double syn_avg_contributors = syn_months / 12 / `sample_fraction'
	generate double copies               = syn_records / unique_persons
	generate byte   from_microdata       = donor_age_min == age & donor_age_max == age
	generate double pool_used            = unique_persons / micro_persons if from_microdata
	generate str24  source               = "microdata" if from_microdata
	replace source = "copies of age " + string(donor_age_min) if !from_microdata & donor_age_min == donor_age_max
	replace source = "copies of ages " + string(donor_age_min) + "-" + string(donor_age_max) if !from_microdata & donor_age_min != donor_age_max

	//	Means of cells with fewer than min_cell people are not written
	replace micro_los = . if micro_persons < `min_cell' | missing(micro_persons)
	replace micro_loa = . if micro_persons < `min_cell' | missing(micro_persons)
	replace syn_los   = . if unique_persons < `min_cell'
	replace syn_loa   = . if unique_persons < `min_cell'

	//	Change of the affiliates from the age before (compared where both ages have min_persons_jump people in the microdata)
	sort gender age
	by gender: generate double change_syn   = syn_affiliates / syn_affiliates[_n-1] - 1 if age == age[_n-1] + 1
	by gender: generate double change_micro = micro_persons / micro_persons[_n-1] - 1 if age == age[_n-1] + 1	///
		& !missing(micro_persons) & !missing(micro_persons[_n-1])											///
		& micro_persons >= `min_persons_jump' & micro_persons[_n-1] >= `min_persons_jump'
	generate double change_gap = change_syn - change_micro
	generate byte flag_copies  = copies > `max_copies_flag' & !missing(copies)
	generate byte flag_jump    = abs(change_gap) > `max_jump_gap' & !missing(change_gap)

	//   ORIGINAL (changed by CHANGE 4, five columns added at the end): ... change_syn change_micro change_gap flag_copies flag_jump
	local cols age gender source syn_records syn_affiliates syn_contributors syn_share_inactive micro_persons			///
		micro_contributors micro_share_inactive unique_persons pool_used copies max_copies cloned_contr				///
		syn_los micro_los syn_loa micro_loa change_syn change_micro change_gap flag_copies flag_jump					///
		syn_contributors_ref syn_share_not_ref micro_contributors_ref micro_share_not_ref syn_avg_contributors
	keep  `cols'
	order `cols'
	export delimited using "`outdir'/`check_file'", replace

	format syn_affiliates %12.0fc
	format syn_share_inactive micro_share_inactive change_syn change_micro change_gap syn_share_not_ref micro_share_not_ref %6.3f
	format copies pool_used %5.2f
	display as result _n "=== SECTION 9: THE SYNTHETIC FILE AGAINST THE MICRODATA (`outdir'/`check_file') ==="
	display as text "Microdata persons used at least once: `used_total' of `n_micro'"
	display as text _n "Affiliates and share without contributions, ages 55-74"
	list gender age source syn_affiliates syn_share_inactive micro_share_inactive copies change_syn change_micro	///
		if inrange(age, 55, 74), sepby(gender) noobs abbreviate(16)
	// CHANGE 4 (Marola, 7 Dec 2026): the share not contributing in the reference month, every fifth age
	display as text _n "Share not contributing in the reference month (month `contr_ref_month'; 0 = any month), synthetic file and microdata"
	list gender age syn_affiliates syn_share_not_ref micro_share_not_ref syn_share_inactive micro_share_inactive	///
		if mod(age, 5) == 0, sepby(gender) noobs abbreviate(20)
	display as text _n "Cells to look at: copies above `max_copies_flag', or a change from the age before that differs from the microdata by more than " ///
		%3.0f 100 * `max_jump_gap' " points"
	list gender age source syn_records micro_persons copies change_syn change_micro change_gap if flag_copies | flag_jump, ///
		noobs abbreviate(16)
	generate double syn_contributors_w = syn_contributors / `sample_fraction'
	// CHANGE 4 (Marola, 7 Dec 2026): the totals also show the contributors of the reference month and the average
	// contributors of the year, to compare with the IMSS figures (jobs at the end of December; average of the year)
	//   ORIGINAL: collapse (sum) syn_affiliates syn_contributors_w, by(gender)
	//   ORIGINAL: format syn_affiliates syn_contributors_w %14.0fc
	//   ORIGINAL: format share_inactive %6.3f
	//   ORIGINAL: list, noobs abbreviate(16)
	generate double syn_contr_ref_w = syn_contributors_ref / `sample_fraction'
	collapse (sum) syn_affiliates syn_contributors_w syn_contr_ref_w syn_avg_contributors, by(gender)
	generate double share_inactive  = 1 - syn_contributors_w / syn_affiliates
	generate double employment_rate = syn_avg_contributors / syn_affiliates
	format syn_affiliates syn_contributors_w syn_contr_ref_w syn_avg_contributors %14.0fc
	format share_inactive employment_rate %6.3f
	display as text _n "Affiliates of the synthetic file, all ages"
	display as text "syn_contributors_w = with a contribution in the year; syn_contr_ref_w = contributing in the reference month;"
	display as text "syn_avg_contributors = months contributed / 12; share_inactive = no contribution in the year"
	list, noobs abbreviate(24)
