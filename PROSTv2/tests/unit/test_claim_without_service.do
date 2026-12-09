* Block: claims of members without the service   program: prost_claim_without_service (sim/retirement.do)
* [Marola, 8 Dec 2026] retirement.claim_without_service
* Rule: at risk = alive (status 1), not eligible (pension_elig != 1), at the earliest age of claim (retirement_age 1),
*       no contribution in the year (who: not_contributing); they leave (status 2) with probability rate(sex, age).
*       counts_file: rate = min(count / at risk, 1), set the first time and kept. Rates of 1 and 0 make the checks
*       independent of the seed.
* C1-C4 men 60, at risk (400 people)              -> counts 400 -> rate 1 -> all leave
* C5 men 60, eligible                             -> stays
* C6 men 60, contributes                          -> stays
* C7 men 59, below the age of claim               -> stays
* C8 women 61, at risk, no row in the counts file -> stays
* Counts file: men 60 = 400; men 62 = 50 (nobody at risk: not matched). Rates written: men 60 = 1, women 61 = 0
* C14-C20 [Marola, 8 Dec 2026] after_oldest_age: keep (cws_keep): ages above the last age of the file take its rate.
	capture prost_tempfile_start
	set seed 97531
	global indir    "`c(tmpdir)'"
	global outdir   "`c(tmpdir)'"
	global simname  "UT_cws"
	global cws_on   1
	global cws_mode 2
	global cws_who  1
	global cws_data "UT_cws_counts.csv"
	global cws_db   ""
	quietly {
		clear
		set obs 2
		generate gender = 1
		generate age = 60 in 1
		replace age = 62 in 2
		generate count = 400 in 1
		replace count = 50 in 2
		export delimited using "${indir}/${cws_data}", replace
	}

	capture program drop ut_cws_people
	program define ut_cws_people
		ut_people 8 id gender age status pension_elig retirement_age dens weight
		quietly {
			replace id = _n
			replace gender = 1
			replace age = 60
			replace status = 1
			replace pension_elig = 0
			replace retirement_age = 1
			replace dens = 0
			replace weight = 100
			replace pension_elig = 1 in 5
			replace dens = 12 in 6
			replace age = 59 in 7
			replace retirement_age = 0 in 7
			replace gender = 2 in 8
			replace age = 61 in 8
		}
	end

	ut_cws_people
	prost_claim_without_service 2025
	quietly count if inlist(id, 1, 2, 3, 4) & status == 2
	ut_check "C1-C4 men 60 at risk, rate 1: all leave"         r(N) 4
	quietly count if inlist(id, 5, 6, 7, 8) & status == 1
	ut_check "C5-C8 eligible, contributing, too young, no row: stay" r(N) 4
	preserve
		import delimited using "${outdir}\1_PROSTv2-${simname}-Base-claim-without-service-rates.csv", clear
		quietly summarize cws_rate if gender == 1 & age == 60
		local r60 = r(mean)
		quietly count
		local nrow = r(N)
	restore
	ut_check "C9 rate of men 60 written: 1"                    `r60' 1
	ut_check "C10 two rows: men 60 and women 61 (rate 0); men 62 had nobody at risk" `nrow' 2
	// Second year: the rates are kept (not calibrated again)
	ut_cws_people
	quietly replace pension_elig = 1 in 3/4
	prost_claim_without_service 2026
	quietly count if inlist(id, 1, 2) & status == 2
	ut_check "C11 second year, same rate: C1-C2 leave"         r(N) 2

	// Rates file with rate 0: nobody leaves
	quietly {
		clear
		set obs 1
		generate gender = 1
		generate age = 60
		generate rate = 0
		export delimited using "${indir}/UT_cws_rates.csv", replace
	}
	global cws_mode 1
	global cws_data "UT_cws_rates.csv"
	global cws_db   ""
	ut_cws_people
	prost_claim_without_service 2025
	quietly count if status == 2
	ut_check "C12 rates file, rate 0: nobody leaves"           r(N) 0

	// Option off: nothing happens
	global cws_on 0
	ut_cws_people
	prost_claim_without_service 2025
	quietly count if status == 2
	ut_check "C13 option off: nobody leaves"                   r(N) 0
	// [Marola, 8 Dec 2026] NEW: after_oldest_age: keep (cws_keep). Rates file: men 60 = 0, men 74 = 1, women 74 = 0.
	quietly {
		clear
		set obs 3
		generate gender = 1
		replace gender = 2 in 3
		generate age = 60 in 1
		replace age = 74 in 2/3
		generate rate = 0
		replace rate = 1 in 2
		export delimited using "${indir}/UT_cws_rates_keep.csv", replace
	}
	global cws_on   1
	global cws_mode 1
	global cws_data "UT_cws_rates_keep.csv"
	global cws_db   ""
	global cws_keep 1
	capture program drop ut_cws_old
	program define ut_cws_old
		ut_people 4 id gender age status pension_elig retirement_age dens weight
		quietly {
			replace id = _n
			replace gender = 1
			replace status = 1
			replace pension_elig = 0
			replace retirement_age = 1
			replace dens = 0
			replace weight = 100
			replace age = 80 in 1
			replace age = 70 in 2
			replace age = 80 in 3
			replace gender = 2 in 3
			replace age = 120 in 4
		}
	end
	ut_cws_old
	prost_claim_without_service 2025
	quietly count if id == 1 & status == 2
	ut_check "C14 keep: men 80 take the rate of men 74 (1) and leave" r(N) 1
	quietly count if id == 2 & status == 1
	ut_check "C15 keep: men 70, no row within the ages of the file: stays" r(N) 1
	quietly count if id == 3 & status == 1
	ut_check "C16 keep: women 80 take the rate of women 74 (0): stay" r(N) 1
	quietly count if id == 4 & status == 2
	ut_check "C17 keep: men 120, last age of the extension: leave" r(N) 1
	// Default (exit): ages above the file have no rate
	global cws_keep 0
	global cws_db   ""
	ut_cws_old
	prost_claim_without_service 2025
	quietly count if id == 1 & status == 1
	ut_check "C18 exit (default): men 80, no row: stay"        r(N) 1
	program drop ut_cws_old

	// [Marola, 8 Dec 2026] NEW: counts file with keep. Counts: men 60 = 400, men 74 = 100. At risk in the first year: 4 men
	// of 60, 1 man of 74, 1 man of 80 (no count): the cell of 80 is not calibrated (it would get rate 0) but takes the
	// rate of 74 (100 / 100 = 1); the rates file has no row for 80.
	quietly {
		clear
		set obs 2
		generate gender = 1
		generate age = 60 in 1
		replace age = 74 in 2
		generate count = 400 in 1
		replace count = 100 in 2
		export delimited using "${indir}/UT_cws_counts_keep.csv", replace
	}
	global cws_mode 2
	global cws_data "UT_cws_counts_keep.csv"
	global cws_db   ""
	global cws_keep 1
	ut_people 6 id gender age status pension_elig retirement_age dens weight
	quietly {
		replace id = _n
		replace gender = 1
		replace status = 1
		replace pension_elig = 0
		replace retirement_age = 1
		replace dens = 0
		replace weight = 100
		replace age = 60
		replace age = 74 in 5
		replace age = 80 in 6
	}
	prost_claim_without_service 2025
	quietly count if id == 6 & status == 2
	ut_check "C19 counts and keep: men 80 take the rate of 74 (1) and leave" r(N) 1
	preserve
		import delimited using "${outdir}\1_PROSTv2-${simname}-Base-claim-without-service-rates.csv", clear
		quietly count
		local nrow = r(N)
	restore
	ut_check "C20 rates written: men 60 and 74 only (no row for 80)" `nrow' 2

	program drop ut_cws_people
	// [Marola, 8 Dec 2026] CHANGE: cws_keep added. Previous line: macro drop indir outdir simname cws_on cws_mode cws_who cws_data cws_db cws_counts
	macro drop indir outdir simname cws_on cws_mode cws_who cws_data cws_db cws_counts cws_keep
