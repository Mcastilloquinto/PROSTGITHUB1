/*******************************************************************************
WORLD BANK PROSTv2 PENSION ANALYSIS

Title: Clean and prepare the pensioner data

Country : Mozambique (civil pensioners paid by INPS)
Data Year : 2024 base year (payment file, reference month August / September 2024)
Date: November 2026

Input :  Data/Dados Pensionistas (Set 2024)-29.04.2025.xlsx   (sheet "BASE DE DADOS")
           ID, SEXO, DATA DE NACIMENTO, TIPO DE PENSAO, VALOR LIQUIDO PENSIONAVEL,
           DATA DO VISTO, ANO DE FIXACAO
Outputs: Input/MOZ_2024_Pensioners.dta            Model-ready base-year pensioner file



*******************************************************************************/

	clear all
	set more off
	version 17


// =============================================================================
//	SECTION 0: USER PARAMETERS
// =============================================================================

	// File locations
	local dataloc "C:\Users\Duncan\OneDrive\World Bank\Mozambique\Data"
	local indata  "Dados Pensionistas (Set 2024)-29.04.2025.xlsx"
	local insheet "BASE DE DADOS"
	local outloc  "C:\Users\Duncan\OneDrive\World Bank\Mozambique\Inputs"

	// Reference dates
	local refdate    = mdy(12, 31, 2024)
	local outdata    "MOZ_2024_Pensioners"


	// Treatments
	scalar max_age    		= 100
	scalar min_benefit_flag = 100			// Positive benefits below this amount (MZN / month) are flagged


	// Key years
	scalar baseyear   		= 2024			// Model base year: age = baseyear - birth year
	scalar min_birth_year   = 1915			// Birth year of oldest recorded person in Mozambique (in 2025)
	scalar min_start_year   = 1970			// Earliest plausib;e year in the dataset

	// Default (placeholder) birth dates - see "Default birth dates" in Section 2
	scalar dob_default_treat = 2			// 1 = keep the recorded birth date (flag only), 2 = impute the age at which the pension started
	scalar dob_gap_A         = 29930		// Pattern A: birth date = DATA DO VISTO - 29,930 days (82 x 365)
	scalar dob_gap_B         = 80			// Pattern B: born 21 January of (ANO DE FIXACAO - 80), with no DATA DO VISTO
	scalar dob_donor_max_age = 90			// Donors: age at pension start up to 90 and age in the base year <= max_age...
	scalar dob_donor_min_oa  = 40			// ...and, for old-age pensions, at least 40 (earlier starts are flagged as improbable below)
	scalar dob_min_donors    = 30			// A start-period cell with fewer donors falls back to pension type x gender
	scalar dob_seed          = 20241231		// Random seed of the hot-deck





// =============================================================================
//	SECTION 1: IMPORT AND RENAME
// =============================================================================

	cd "`dataloc'"
	import excel "`indata'", sheet("`insheet'") firstrow clear
	capture drop H I J K L M N



// =============================================================================
//	SECTION 2: PARSE RAW FIELDS
// =============================================================================

	// ---- ID -----------------------------------------------------------------
	rename ID id

	// ---- Gender (1 = male, 2 = female) --------------------------------------------
	generate byte gender = .
	replace gender = 1 if SEXO == "Masculino"
	replace gender = 2 if inlist(SEXO, "feminino", "Feminino")
	tab gender, miss

	// ---- Pension type -------------------------------------------------------------
	// Note: We count Sangue as survivor pensions becasue there are only a few 
	// of them, but they are a special type of pensions granted when a military 
	// member, police officer, or civil servant dies or becomes permanently 
	// disabled in the line of duty. They can have different pension rules than
	// other survivor pensions, but we ignore that for now.
	generate byte pension_type = .
	replace pension_type = 1 if inlist(TIPODEPENSÃO, "APOSENTAÇÃO")				//  (old-age pensions)
	replace pension_type = 3 if inlist(TIPODEPENSÃO, "SANGUE", "SOBREVIVÊNCIA")	//  (survivor pensions)
	

	// ---- Benefit -------------------------------------------------------------------
	generate double pension_benefit = VALORLIQUIDOPENSIONAVEL
	
	// Generate benefit flags
	generate byte benefit_zero = (missing(pension_benefit) | pension_benefit <= 0)
	generate byte benefit_low = (pension_benefit > 0 & pension_benefit < min_benefit_flag)

	// Impute pension benefits for very low values
	generate double pension_benefit_raw = pension_benefit
	egen double _med = median(cond(pension_benefit > 0, pension_benefit, .)), by(pension_type gender)
	generate byte flag_benefit_imputed = (benefit_zero == 1 | benefit_low == 1)
	replace pension_benefit = _med if flag_benefit_imputed == 1
	drop _med



	// ---- Birth date ----------------------------------------------------------------
	// Conert birthdate strings to dates
	generate birthdate = date(DATADENACIMENTO, "MDY")
	generate yob = year(birthdate)
	replace  yob = yob - 100 if yob > baseyear

	
	// ---- Start year of pension (DATA DO VISTO) -----------------------
	// Some years are entered as MDYY, with the last two characters being the year 
	// So we only use the last two characters to determine retrement year
	generate startyear = real(substr(ANODEFIXAÇÃO, 3, 2))
	replace  startyear = 2000 + startyear if startyear >= 0 & startyear <= 24 // Retired in the 2000s
	replace  startyear = 1900 + startyear if startyear >= 72 & startyear <= 99 // Retired in the 1900s
	// Take retirement year from the DATA DO VISTO if values don't make sense
	generate year_visto = floor(year(DATADOVISTO))
	replace startyear = year_visto if startyear < min_start_year // Retired before pension was available (impossible)
	replace startyear = year_visto if startyear > baseyear // Retired after present year (impossible)
	replace startyear = year_visto if year_visto != 1899 & year_visto > yob // Shows a valid year
	replace startyear = year_visto if startyear <= yob   // retire year starts before birth
	// Impute retirement year based on a if missing or garbled
	replace  startyear = min(yob + 60, baseyear) if (missing(startyear) | startyear == 1899) & pension_type == 1 // old-age pension
	// For the final missing retirement years, impute based on the average retirement year for similarly-age pensioners (mostly survivors)
	bysort yob: egen startyear_avg = mean(startyear)
	replace startyear = floor(startyear_avg) if startyear == 1899	// The final missing data
	drop startyear_avg


	// ---- Default birth dates ---------------------------------------------------------
	// Two fill-in rules in the raw file put about 4,900 pensioners at age 80+ (and most of the
	// pensioners aged 95+). Neither can be a real birth date:
	//   A: birth date = DATA DO VISTO - exactly 29,930 days (3,879 records). 29,930 = 82 x 365:
	//      "age 82 at approval", computed with 365-day years (valid old-age records: median 58).
	//   B: born on 21 January of (ANO DE FIXACAO - 80), and no DATA DO VISTO (1,040 records,
	//      all old-age). This is 1 January of the fixation year - 29,200 days (80 x 365): "age 80
	//      at fixation" with 365-day years. The 20 leap days in 80 years move 1 Jan to 21 Jan.
	// Both are treated as missing birth dates. The age at which the pension started is drawn
	// from a valid record of the same pension type x gender x 5-year start period (hot-deck),
	// and yob = startyear - that age. Donors: recorded birth date from 1915, age at start up to
	// 90 (old-age: at least 40), age in the base year up to 100. The start year itself is kept (it comes from DATA DO
	// VISTO for A and ANO DE FIXACAO for B, both independent of the birth date).
	generate byte flag_dob_default = 0
	replace flag_dob_default = 1 if !missing(birthdate) & DATADOVISTO - birthdate == dob_gap_A
	replace flag_dob_default = 2 if !missing(birthdate) & year_visto == 1899 & month(birthdate) == 1 & day(birthdate) == 21 ///
		& year(birthdate) == real(ANODEFIXAÇÃO) - dob_gap_B
	tab flag_dob_default pension_type, miss

	generate byte flag_dob_imputed = 0
	if dob_default_treat == 2 {
		set seed `=dob_seed'
		generate int  _sp    = floor(startyear / 5) * 5
		generate int  _astart = startyear - yob
		generate byte _donor = flag_dob_default == 0 & !missing(birthdate) & yob >= min_birth_year ///
			& inrange(_astart, cond(pension_type == 1, dob_donor_min_oa, 0), dob_donor_max_age) & baseyear - yob <= max_age
		generate double _u = runiform()
		generate int _imp = .

		// Level 1: type x gender x start period; level 2: type x gender
		local cell1 pension_type gender _sp
		local cell2 pension_type gender
		forvalues lev = 1/2 {
			preserve
				keep if _donor
				sort `cell`lev'' _u
				by `cell`lev'': generate long _k = _n
				keep `cell`lev'' _k _astart
				rename _astart _astart_donor
				tempfile donors
				save `donors'
			restore
			bysort `cell`lev'': egen long _nd = total(_donor)
			generate long _k = ceil(runiform() * _nd) if flag_dob_default > 0 & missing(_imp) ///
				& _nd >= cond(`lev' == 1, dob_min_donors, 1)
			merge m:1 `cell`lev'' _k using `donors', keep(1 3) nogenerate
			replace _imp = _astart_donor if !missing(_k) & missing(_imp)
			drop _nd _k _astart_donor
		}
		count if flag_dob_default > 0 & missing(_imp)
		replace flag_dob_imputed = 1 if flag_dob_default > 0 & !missing(_imp)
		replace yob       = startyear - _imp if flag_dob_imputed == 1
		replace birthdate = .               if flag_dob_imputed == 1	// Keeps them out of the averages below
		drop _sp _astart _donor _u _imp
	}
	sort id

	
	// ---- Age ----------------------------------------------------------------
	// Some birthdays are garbled (about 20), so we give them the average birthdays of those who retired in the same year
	// Note: We need to do this after we fix the startyear
	generate birthdate_adj = birthdate
	replace  birthdate_adj = . if yob < min_birth_year
	
	bysort startyear pension_type: egen birthdate_avg = mean(birthdate_adj) 
	generate yob_avg = year(birthdate_avg)
	replace yob = yob_avg if missing(yob) | yob < min_birth_year
	drop birthdate_avg yob_avg
	
	// Final scan for missing birth years
	replace  yob = startyear - 60 if missing(yob) 

	// Generate age
	generate age = baseyear - yob
	
	// Generate age flags	
	generate flag_age_too_low = (age < 50 & pension_type == 1)
	generate flag_age_too_high = (age > 100)
	
	




// =============================================================================
//	SECTION 3: DERIVE MODEL VARIABLES
// =============================================================================

	generate year = baseyear								// The year vintage of the data
	generate byte pension_class = 1							// Single DB PAYG scheme
	generate byte pension_id    = pension_type				// Pension type x class: 1 old-age DB, 2 disability DB, 3 survivor DB
	generate weight = 1										// Pension weight
	generate int age_at_retirement = startyear - yob		// Age when the pension was fixed

	// Flags only (no treatment)
	generate byte flag_old_age_early = (pension_type == 1 & age_at_retirement < 40)
	generate byte flag_start_before_birth = (age_at_retirement < 0)
	generate byte flag_age_le24 = (age <= 24)				// Raw data calls ages <= 24 an error


	// Labels
	label define gender_LAB 1 "Male" 2 "Female"
	label values gender gender_LAB
	label define pension_class_LAB 1 "DB" 2 "DC"
	label values pension_class pension_class_LAB
	label define pension_type_LAB 1 "Old-age" 2 "Disability" 3 "Survivor"
	label values pension_type pension_type_LAB
	label define pension_id_LAB 1 "Old-age - DB" 2 "Disability - DB" 3 "Survivor - DB" 4 "Old-age - DC" 5 "Disability - DC" 6 "Survivor - DC"
	label values pension_id pension_id_LAB

	label variable id               		"Pensioner ID (row number in the payment file)"
	label variable yob              		"Year of birth (repaired)"
	label variable age              		"Age in the base year (base year - birth year)"
	label variable gender           		"Gender (1 = male, 2 = female)"
	label variable year             		"Base year"
	label variable startyear        		"Year the pension started being paid (year of fixation)"
	label variable pension_class    		"Class of pension (DB or DC)"
	label variable pension_type     		"Type of pension (old-age, disability, survivor)"
	label variable pension_id       		"Pension type and class identifier"
	label variable pension_benefit  		"Monthly pension benefit (MZN, net pensionable value) - imputed"
	label variable pension_benefit_raw  	"Raw Monthly pension benefit (MZN, net pensionable value) - unimputed"
	label variable weight           		"Sampling weight"
	label variable flag_benefit_imputed  	"Zero- and low-benefit amounts replaced by the median"
	label variable flag_old_age_early  		"Old age pensioner started before they were 40 (inprobable)"
	label variable flag_start_before_birth  "Person retires before they are born"
	label variable flag_age_le24  			"Person aged less than 24, raw data lists as an error"
	label variable flag_age_too_low  		"Old age pensioner aged less than 50 (improbable)"
	label variable flag_age_too_high  		"Person aged more than 100 (improbable)"
	label define dob_default_LAB 0 "Recorded" 1 "A: visto - 29,930 days" 2 "B: 21 Jan of fixation year - 80"
	label values flag_dob_default dob_default_LAB
	label variable flag_dob_default  		"Raw birth date is a fill-in default (pattern A or B)"
	label variable flag_dob_imputed  		"Birth year imputed from the age at pension start of a donor"


	
	
// =============================================================================
//	SECTION 4: Save the database
// =============================================================================

	// Save the dataset
	cd "`outloc'"
	compress

	local modelvars  id gender pension_type  pension_class pension_id pension_benefit ///
			pension_benefit_raw flag_benefit_imputed yob startyear age ///
			flag_age_too_low flag_age_too_high age_at_retirement ///
			flag_old_age_early flag_start_before_birth flag_age_le24 ///
			flag_dob_default flag_dob_imputed weight
	keep `modelvars'
	order `modelvars'
	compress
	save "`outdata'", replace




********************************************************************************
