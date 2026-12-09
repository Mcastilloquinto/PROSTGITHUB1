* Report: intermediate tables (run.outputs.diagnostics)   programs: report/diagnostics.do   [Marola, 6 Dec 2026]
* D1 prost_diag_rollup: total rows   D2 prost_diag_lag: value of last year, one year younger
* D3 prost_diag_affiliates: the sums of one year   D4 prost_diag_pensioners: the sums of one year
* D5 prost_diag_export: two years built so that every identity holds; the checks must find nothing outside, and the
*    life expectancy file is 0.1 year off at the last age (4 cells outside)
* D6 [Marola, 7 Dec 2026] blocks 3 to 7 (wages, accounts, pension amounts, flows, indicators): two years of a DC member
*    with an account, a new member above the DC ceiling and a DC retiree, a DB and a DC pension, and a Financing.csv
*    built by hand with the wage bill of the second year 1% off (flows_wages must find that year)
	if "${prost_tmp_dir}" == "" prost_tempfile_start
	global db_pay_periods 12
	global db_contrib_stop_service .
	global tier2_on
	global diagnostics 1
	global startyear 2030
	global endyear 2031
	global drop_zero_pensions 1
	global simname "UT_diag"
	global outdir "`c(tmpdir)'"

* D1 rollup: (a, b, x) = (1, 1, 1) (1, 2, 2) (2, 1, 4) -> 3 rows + a total by b (2) + b total by a (2) + both (1)
	ut_people 3 year a b x
	quietly {
		replace year = 2030
		replace a = 1 in 1/2
		replace a = 2 in 3
		replace b = 1 in 1
		replace b = 2 in 2
		replace b = 1 in 3
		replace x = 1 in 1
		replace x = 2 in 2
		replace x = 4 in 3
	}
	prost_diag_rollup, dims(a b) codes(99 99) sums(x)
	ut_check "D1 rows: 8"                    _N 8
	quietly summarize x if a == 99 & b == 99, meanonly
	ut_check "D1 total: 7"                   r(sum) 7
	quietly summarize x if a == 99 & b == 1, meanonly
	ut_check "D1 total over a, b = 1: 5"     r(sum) 5
	quietly summarize x if a == 1 & b == 99, meanonly
	ut_check "D1 total over b, a = 1: 3"     r(sum) 3

* D2 lag: (year, age, v, s) = (2030, 10, 5, 1) (2030, 30, 9, 4) (2031, 11, 7, 2) (2031, 20, 1, 3); key g = 1.
*    2031 age 11: v_prev 5; 2031 age 20: v_prev 0 (nothing last year); 2030: v_prev missing (first year);
*    2031 age 31: added from 2030 age 30 with s = 0 and v_prev 9; the 2032 rows are dropped: 5 rows
	ut_people 4 year g age v s
	quietly {
		replace g = 1
		replace year = 2030 in 1/2
		replace year = 2031 in 3/4
		replace age = 10 in 1
		replace age = 30 in 2
		replace age = 11 in 3
		replace age = 20 in 4
		replace v = 5 in 1
		replace v = 9 in 2
		replace v = 7 in 3
		replace v = 1 in 4
		replace s = 1 in 1
		replace s = 4 in 2
		replace s = 2 in 3
		replace s = 3 in 4
	}
	prost_diag_lag, keys(g) vars(v) zero(s)
	ut_check "D2 rows: 5"                    _N 5
	quietly summarize v_prev if year == 2031 & age == 11, meanonly
	ut_check "D2 2031 age 11: v_prev 5"      r(sum) 5
	quietly summarize v_prev if year == 2031 & age == 20, meanonly
	ut_check "D2 2031 age 20: v_prev 0"      r(max) 0
	quietly count if year == 2030 & !missing(v_prev)
	ut_check "D2 first year: v_prev missing" r(N) 0
	quietly summarize s if year == 2031 & age == 31, meanonly
	local s31 = r(max)
	quietly summarize v_prev if year == 2031 & age == 31, meanonly
	ut_check "D2 2031 age 31: added, v_prev 9" r(max) 9
	ut_check "D2 2031 age 31: s set to 0"    `s31' 0

* D3 affiliates of 2030 (15 records; weight 100, R14 50):
*   R1-R10  men 40, contributing 12 months, wages 1,000 to 10,000, 10 and 20 years of service and affiliation, q 0.01, DC
*   R11     woman 64, retires (status 2) with a DC pension of 500, no month this year, eligible, exiter, q 0.02; she was DB
*           and took the DC pension under the option right (pension_class_switch 1): counted in DB (class at the start)
*   R12     woman 64, retires with a lump sum, 6 months at 3,000, at the retirement age but not eligible, q 0.02
*   R13     man 50, dies (status 99), q 0.5, DB
*   R14     man 20, new affiliate, no month, weight 50, q 0.001
*   R15     man 40, becomes disabled (status 3), 12 months at 500, 5 and 10 years, q 0.01, DB
* Sums: aff_total 1,450; aff_new 50; deaths 100; deaths_expected 100 x 0.65 + 50 x 0.001 = 65.05;
*   deaths_var 10,000 x 0.3981 + 2,500 x 0.000999 = 3,983.4975; retired 200 (pension 100, lump sum 100, from active 100,
*   from inactive 100); disabled 100; aff_end 1,050; alive 1,350; active 1,200; inactive 150; contrib_months 13,800;
*   exiters 100; eligible 100; retired_eligible 100; los_years 13,833.33; loa_years 27,666.67; wage_sum 5,850,000;
*   wage_n 1,200; decile 0 (no wage this year: R11, R13, R14) 250
	prost_diag_setup
	ut_people 15 age gender status dens wage weight los loa mortality pension_elig retirement_age gets_lumpsum db_pension_benefit ///
		dc_pension_benefit exiter reentrant new_affiliate pension_class pension_class_switch
	local c_age     "40 40 40 40 40 40 40 40 40 40 64 64 50 20 40"
	local c_gender  "1 1 1 1 1 1 1 1 1 1 2 2 1 1 1"
	local c_status  "1 1 1 1 1 1 1 1 1 1 2 2 99 1 3"
	local c_dens    "12 12 12 12 12 12 12 12 12 12 0 6 0 0 12"
	local c_wage    "1000 2000 3000 4000 5000 6000 7000 8000 9000 10000 . 3000 . . 500"
	local c_weight  "100 100 100 100 100 100 100 100 100 100 100 100 100 50 100"
	local c_los     "120 120 120 120 120 120 120 120 120 120 300 100 0 0 60"
	local c_loa     "240 240 240 240 240 240 240 240 240 240 400 400 0 0 120"
	local c_mortality "0.01 0.01 0.01 0.01 0.01 0.01 0.01 0.01 0.01 0.01 0.02 0.02 0.5 0.001 0.01"
	local c_pension_elig    "0 0 0 0 0 0 0 0 0 0 1 0 0 0 0"
	local c_retirement_age  "0 0 0 0 0 0 0 0 0 0 1 1 0 0 0"
	local c_gets_lumpsum    "0 0 0 0 0 0 0 0 0 0 0 1 0 0 0"
	local c_db_pension_benefit "0 0 0 0 0 0 0 0 0 0 0 0 0 0 0"
	local c_dc_pension_benefit "0 0 0 0 0 0 0 0 0 0 500 0 0 0 0"
	local c_exiter          "0 0 0 0 0 0 0 0 0 0 1 0 0 0 0"
	local c_reentrant       "0 0 0 0 0 0 0 0 0 0 0 0 0 0 0"
	local c_new_affiliate   "0 0 0 0 0 0 0 0 0 0 0 0 0 1 0"
	local c_pension_class   "2 2 2 2 2 2 2 2 2 2 2 2 1 2 1"
	local c_pension_class_switch "0 0 0 0 0 0 0 0 0 0 1 0 0 0 0"
	quietly foreach v in age gender status dens wage weight los loa mortality pension_elig retirement_age gets_lumpsum ///
		db_pension_benefit dc_pension_benefit exiter reentrant new_affiliate pension_class pension_class_switch {
		forvalues i = 1/15 {
			replace `v' = `: word `i' of `c_`v''' in `i'
		}
	}
	prost_diag_affiliates 2030
	ut_check "D3 the affiliate data is not changed: 15 rows" _N 15
	preserve
	quietly use "${diag_aff2030}", clear
	foreach v in n_records aff_total aff_new aff_continuing deaths deaths_expected deaths_var retired retired_pension retired_lumpsum ///
		retired_nothing retired_from_active retired_from_inactive retired_option_dc deaths_no_rate disabled aff_end alive active inactive contrib_months exiters ///
		reentrants eligible retired_eligible los_years loa_years wage_sum wage_n {
		quietly summarize `v', meanonly
		local s_`v' = r(sum)
	}
	ut_check "D3 n_records: 15"              `s_n_records' 15
	ut_check "D3 aff_total: 1450"            `s_aff_total' 1450
	ut_check "D3 aff_new: 50"                `s_aff_new' 50
	ut_check "D3 aff_continuing: 1400"       `s_aff_continuing' 1400
	ut_check "D3 deaths: 100"                `s_deaths' 100
	ut_check "D3 deaths_expected: 65.05"     `s_deaths_expected' 65.05
	ut_check "D3 deaths_var: 3983.4975"      `s_deaths_var' 3983.4975
	ut_check "D3 retired: 200"               `s_retired' 200
	ut_check "D3 retired_pension: 100"       `s_retired_pension' 100
	ut_check "D3 retired_lumpsum: 100"       `s_retired_lumpsum' 100
	ut_check "D3 retired_nothing: 0"         `s_retired_nothing' 0
	ut_check "D3 retired_from_active: 100"   `s_retired_from_active' 100
	ut_check "D3 retired_from_inactive: 100" `s_retired_from_inactive' 100
	ut_check "D3 retired_option_dc: 100"     `s_retired_option_dc' 100
	ut_check "D3 deaths_no_rate: 0"          `s_deaths_no_rate' 0
	ut_check "D3 disabled: 100"              `s_disabled' 100
	ut_check "D3 aff_end: 1050"              `s_aff_end' 1050
	ut_check "D3 alive: 1350"                `s_alive' 1350
	ut_check "D3 active: 1200"               `s_active' 1200
	ut_check "D3 inactive: 150"              `s_inactive' 150
	ut_check "D3 contrib_months: 13800"      `s_contrib_months' 13800
	ut_check "D3 exiters: 100"               `s_exiters' 100
	ut_check "D3 reentrants: 0"              `s_reentrants' 0
	ut_check "D3 eligible: 100"              `s_eligible' 100
	ut_check "D3 retired_eligible: 100"      `s_retired_eligible' 100
	ut_check "D3 los_years: 13833.333"       `s_los_years' 41500/3
	ut_check "D3 loa_years: 27666.667"       `s_loa_years' 83000/3
	ut_check "D3 wage_sum: 5850000"          `s_wage_sum' 5850000
	ut_check "D3 wage_n: 1200"               `s_wage_n' 1200
	* [Marola, 7 Dec 2026] block 3: wage bill = 100 x (1,000 + ... + 10,000) x 12 + 100 x 3,000 x 6 + 100 x 500 x 12
	foreach v in contributors_any wage_bill contrib_wage_bill {
		quietly summarize `v', meanonly
		local s_`v' = r(sum)
	}
	ut_check "D3 contributors_any: 1200"     `s_contributors_any' 1200
	ut_check "D3 wage_bill: 68400000"        `s_wage_bill' 68400000
	ut_check "D3 contrib_wage_bill: 68400000" `s_contrib_wage_bill' 68400000
	quietly summarize aff_total if wage_decile_year == 0, meanonly
	ut_check "D3 decile 0 (no wage): 250"    r(sum) 250
	quietly summarize aff_total if pension_class == 1, meanonly
	ut_check "D3 DB at the start of the year (R11, R13, R15): 300" r(sum) 300
	quietly summarize wage_decile_year if wage_decile_year > 0, meanonly
	local dmin = r(min)
	ut_check "D3 highest decile: 10"         r(max) 10
	ut_check "D3 lowest decile: 1"           `dmin' 1
	restore

	* affiliates of 2031: R1-R10 (41) and R14 (21) carried over, R16 a new man of 25 at 2,000; nobody leaves
	ut_people 12 age gender status dens wage weight los loa mortality pension_elig retirement_age gets_lumpsum db_pension_benefit ///
		dc_pension_benefit exiter reentrant new_affiliate pension_class
	local c_age     "41 41 41 41 41 41 41 41 41 41 21 25"
	local c_gender  "1 1 1 1 1 1 1 1 1 1 1 1"
	local c_status  "1 1 1 1 1 1 1 1 1 1 1 1"
	local c_dens    "12 12 12 12 12 12 12 12 12 12 0 12"
	local c_wage    "1000 2000 3000 4000 5000 6000 7000 8000 9000 10000 . 2000"
	local c_weight  "100 100 100 100 100 100 100 100 100 100 50 100"
	local c_los     "132 132 132 132 132 132 132 132 132 132 0 12"
	local c_loa     "252 252 252 252 252 252 252 252 252 252 12 12"
	local c_mortality "0.01 0.01 0.01 0.01 0.01 0.01 0.01 0.01 0.01 0.01 0.001 0.001"
	local c_new_affiliate "0 0 0 0 0 0 0 0 0 0 0 1"
	quietly {
		foreach v in age gender status dens wage weight los loa mortality new_affiliate {
			forvalues i = 1/12 {
				replace `v' = `: word `i' of `c_`v''' in `i'
			}
		}
		foreach v in pension_elig retirement_age gets_lumpsum db_pension_benefit dc_pension_benefit exiter reentrant {
			replace `v' = 0
		}
		replace pension_class = 2
	}
	prost_diag_affiliates 2031

* D4 pensions of 2030 (P6 dead in an earlier year: not counted):
*   P1 man 70, DB old-age since 2020, 1,000, q 0.03       P2 woman 68, DC old-age since 2025, lump sum only, q 0.02
*   P3 man 85, DB old-age since 2010, dies (last pension 2,000), q 0.1
*   P4 girl 17, DB survivor since 2028, 300, weight 50, ends at 18, q 0.001
*   P5a woman 64, new DC old-age, 500     P5b woman 64, new DC old-age, lump sum only     P5c man 40, new DB disability, 700
*   P7 woman 60, DB survivor since 2026, 400, ends in 2031, q 0.01     P8 man 50, start year 2031 (wrong), weight 10, 200
* Sums: stock_start 450; new 300; start_other 10; deaths 100 (with a pension 100); deaths_expected 3 + 2 + 10 + 0.05 + 1 = 16.05;
*   deaths_var 10,000 x 0.1486 + 2,500 x 0.000999 = 1,488.4975; alive_end 660; paid 460; lumpsum_only 200; ending 150
	ut_people 10 age gender year status weight pension_benefit mortality pension_benefit_last gets_lumpsum wage_decile_ret ///
		surv_end_age surv_end_year pension_class pension_type died_flag startyear
	local c_age      "70 68 85 17 64 64 40 60 50 80"
	local c_gender   "1 2 1 2 2 2 1 2 1 1"
	local c_status   "2 2 2 4 2 2 3 4 2 99"
	local c_weight   "100 100 100 50 100 100 100 100 10 100"
	local c_pension_benefit "1000 . . 300 500 . 700 400 200 ."
	local c_mortality "0.03 0.02 0.1 0.001 0.02 0.02 0.01 0.01 0.01 ."
	local c_pension_benefit_last ". . 2000 . . . . . . ."
	local c_gets_lumpsum   "0 1 0 0 0 1 0 0 0 0"
	local c_wage_decile_ret "3 5 . . 7 7 2 . . ."
	local c_surv_end_age   ". . . 18 . . . . . ."
	local c_surv_end_year  ". . . . . . . 2031 . ."
	local c_pension_class  "1 2 1 1 2 2 1 1 1 1"
	local c_pension_type   "1 1 1 3 1 1 2 3 1 1"
	local c_died_flag      "0 0 1 0 0 0 0 0 0 0"
	local c_startyear      "2020 2025 2010 2028 2030 2030 2030 2026 2031 2000"
	quietly {
		replace year = 2030
		foreach v in age gender status weight pension_benefit mortality pension_benefit_last gets_lumpsum wage_decile_ret ///
			surv_end_age surv_end_year pension_class pension_type died_flag startyear {
			forvalues i = 1/10 {
				replace `v' = `: word `i' of `c_`v''' in `i'
			}
		}
	}
	prost_diag_pensioners 2030
	preserve
	quietly use "${diag_pen2030}", clear
	foreach v in n_records stock_start new start_other deaths deaths_pension deaths_expected deaths_var alive_end paid lumpsum_only ending {
		quietly summarize `v', meanonly
		local s_`v' = r(sum)
	}
	ut_check "D4 n_records (not the dead): 9" `s_n_records' 9
	ut_check "D4 stock_start: 450"           `s_stock_start' 450
	ut_check "D4 new: 300"                   `s_new' 300
	ut_check "D4 start_other: 10"            `s_start_other' 10
	ut_check "D4 deaths: 100"                `s_deaths' 100
	ut_check "D4 deaths_pension: 100"        `s_deaths_pension' 100
	ut_check "D4 deaths_expected: 16.05"     `s_deaths_expected' 16.05
	ut_check "D4 deaths_var: 1488.4975"      `s_deaths_var' 1488.4975
	ut_check "D4 alive_end: 660"             `s_alive_end' 660
	ut_check "D4 paid: 460"                  `s_paid' 460
	ut_check "D4 lumpsum_only: 200"          `s_lumpsum_only' 200
	ut_check "D4 ending: 150"                `s_ending' 150
	quietly summarize alive_end if wage_decile_ret == 7, meanonly
	ut_check "D4 decile 7 at retirement: 200" r(sum) 200
	restore

* D5 export: the pensions of 2030 without P8, and those of 2031 (P1 71, P2 69, P5a and P5b 65, P5c 41 carried over;
*    P3 dead, P4 and P7 ended; nothing new). Population 2030-2031, both sexes, ages 0-2, 1,000 each; mortality
*    0.1, 0.2, 0.5; life expectancy from the rates: l = 1, 0.9, 0.72; L = 0.95, 0.81, 0.72 / 0.5 = 1.44; e = 3.2, 2.5,
*    2.0. The life expectancy file says 3.2, 2.5 and 2.1: 4 cells (age 2, two sexes, two years) 0.1 year outside.
	global diag_pen_files ""
	quietly drop in 9
	prost_diag_pensioners 2030
	ut_people 6 age gender year status weight pension_benefit mortality pension_benefit_last gets_lumpsum wage_decile_ret ///
		surv_end_age surv_end_year pension_class pension_type died_flag startyear
	local c_age      "71 69 65 65 41 86"
	local c_gender   "1 2 2 2 1 1"
	local c_status   "2 2 2 2 3 99"
	local c_weight   "100 100 100 100 100 100"
	local c_pension_benefit "1000 . 500 . 700 ."
	local c_mortality "0.03 0.02 0.02 0.02 0.01 ."
	local c_gets_lumpsum   "0 1 0 1 0 0"
	local c_wage_decile_ret "3 5 7 7 2 ."
	local c_pension_class  "1 2 2 2 1 1"
	local c_pension_type   "1 1 1 1 2 1"
	local c_startyear      "2020 2025 2030 2030 2030 2010"
	quietly {
		replace year = 2031
		replace died_flag = 0
		foreach v in age gender status weight pension_benefit mortality gets_lumpsum wage_decile_ret pension_class pension_type startyear {
			forvalues i = 1/6 {
				replace `v' = `: word `i' of `c_`v''' in `i'
			}
		}
	}
	prost_diag_pensioners 2031
	* input files of block 1
	tempfile popf mortf lef
	ut_people 12 year gender age pop
	quietly {
		replace year   = 2030 in 1/6
		replace year   = 2031 in 7/12
		replace gender = 1 in 1/3
		replace gender = 2 in 4/6
		replace gender = 1 in 7/9
		replace gender = 2 in 10/12
		replace age    = mod(_n - 1, 3)
		replace pop    = 1000
	}
	quietly save `popf'
	quietly rename year year_merge
	quietly generate double mortality = cond(age == 0, 0.1, cond(age == 1, 0.2, 0.5))
	quietly drop pop
	quietly save `mortf'
	quietly generate double life_expectancy = cond(age == 0, 3.2, cond(age == 1, 2.5, 2.1))
	quietly drop mortality
	quietly save `lef'
	global population_database   "`popf'"
	global mortality_database    "`mortf'"
	global life_expect_database  "`lef'"
	global mortality_max_year  2031
	global mortality_min_year  2030
	global lifeexpect_max_year 2031
	prost_diag_export
	preserve
	quietly use ${diag_pop_tab}, clear
	quietly summarize life_exp_from_q if year == 2030 & gender == 1 & age == 0, meanonly
	ut_check "D5 life expectancy at 0: 3.2"  r(max) 3.2
	quietly summarize life_exp_from_q if year == 2031 & gender == 2 & age == 1, meanonly
	ut_check "D5 life expectancy at 1: 2.5"  r(max) 2.5
	quietly summarize life_exp_from_q if year == 2030 & gender == 2 & age == 2, meanonly
	ut_check "D5 life expectancy at 2: 2.0"  r(max) 2
	quietly summarize population if year == 2031 & gender == 99 & age == 999, meanonly
	ut_check "D5 population total 2031: 6000" r(max) 6000
	quietly use ${diag_chk_file}, clear
	foreach c in life_expectancy affiliates_flow affiliates_deaths_year coverage affiliates_deaths_age pensions_flow ///
		pensions_deaths_year pensions_start_year pensions_deaths_age new_pensions {
		quietly summarize n_outside if check == "`c'", meanonly
		local o_`c' = r(max)
		quietly summarize n_cells if check == "`c'", meanonly
		local n_`c' = r(max)
	}
	* [Marola, 7 Dec 2026] 12: the ten of blocks 1 and 2, pension_amounts_flow and indicators_decomposition (no accounts kept,
	* no Financing.csv: blocks 4 and 6 post nothing)
	* Original: ut_check "D5 checks written: 10"                  _N 10
	ut_check "D5 checks written: 12"                  _N 12
	quietly summarize n_outside if check == "pension_amounts_flow", meanonly
	ut_check "D5 DB pension amounts carried: none outside" r(max) 0
	quietly summarize n_cells if check == "pension_amounts_flow", meanonly
	ut_check "D5 DB pension amounts: cells checked"   (r(max)>0) 1
	ut_check "D5 life expectancy: 12 cells"           `n_life_expectancy' 12
	ut_check "D5 life expectancy: 4 outside"          `o_life_expectancy' 4
	ut_check "D5 affiliates flow: none outside"       `o_affiliates_flow' 0
	ut_check "D5 affiliates deaths by year: none"     `o_affiliates_deaths_year' 0
	ut_check "D5 affiliates deaths by age: none"      `o_affiliates_deaths_age' 0
	ut_check "D5 pensions flow: none outside"         `o_pensions_flow' 0
	ut_check "D5 pensions deaths by year: none"       `o_pensions_deaths_year' 0
	ut_check "D5 pensions deaths by age: none"        `o_pensions_deaths_age' 0
	ut_check "D5 pensions start year: none"           `o_pensions_start_year' 0
	ut_check "D5 new pensions = those who left: none" `o_new_pensions' 0
	ut_check "D5 affiliates flow: cells checked"      (`n_affiliates_flow'>0) 1
	ut_check "D5 pensions flow: cells checked"        (`n_pensions_flow'>0) 1
	restore
	foreach t in 0-Checks 1-Population 2A-Affiliates-by-age 2B-Affiliates-by-decile 2C-Affiliates-by-age-group-and-decile 2D-Pensions-by-age 2E-Pensions-by-decile ///
		3A-Wages-by-age 3B-Wages-by-decile 5A-Pension-amounts-by-age 5B-Pension-amounts-by-decile 6-Flows 7-Indicators {
		capture erase "${outdir}\1_PROSTv2-${simname}-Diag-`t'.csv"
	}

* D6 [Marola, 7 Dec 2026] blocks 3 to 7. DB rates 2% (employee) and 3% (employer); DC ceiling 5,000; net return 5% in
*    2030 and 10% in 2031; men, weight 100, DC class.
*    2030  A1 40, 12 months at 3,000, contributions 1,000 + 500 + 200 (100 of it cuota social) = 1,700; account 10,000
*          before, (10,000 + 1,700) x 1.05 = 12,285 after
*          A2 41, new, 6 months at 6,000 (base 5,000: at the ceiling), contributions 600 + 300 = 900; account 0 -> 945
*          A3 64, retires with a DC pension of 300, no month; account 50,000 -> 52,500
*    2031  A1 41, as in 2030: 12,285 -> (12,285 + 1,700) x 1.1 = 15,383.5; A2 42, no month: 945 -> 1,039.5
*    Pensions  Q1 DB old-age, 70 in 2030, 1,000 after an increase of 4% (1,000 / 1.04 before), 1,050 in 2031 (5%);
*              Q2 DC old-age (not indexed), new in 2030 at 64, 300, reference wage 2,000
*    Population ages 0-80, 1,000 at each age and sex: 15-64 = 100,000 and 65+ = 32,000 (both sexes)
*    Financing.csv: the numbers of these records, with the wage bill of 2031 1% off
	global startyear 2030
	global endyear 2031
	global drop_zero_pensions 1
	global simname "UT_diag6"
	global outdir "`c(tmpdir)'"
	global db_policy_max_year 2031
	global db_contribution_rate_ee_2030 2
	global db_contribution_rate_ee_2031 2
	global db_contrib_rate_er_paid_2030 3
	global db_contrib_rate_er_paid_2031 3
	global dc_covered_wage_max 5000
	global dc_annuity_indexed 0
	global dc_net_return_2030 0.05
	global dc_net_return_2031 0.10
	prost_diag_setup
	local av "id age gender status dens wage weight los loa mortality pension_elig retirement_age gets_lumpsum db_pension_benefit dc_pension_benefit exiter reentrant new_affiliate pension_class pension_class_switch dc_covered_wage dc_employer_ssc dc_employee_ssc dc_government_ssc gov_subsidy dc_total_contrib iacc"
	ut_people 3 `av'
	local c_id      "1 2 3"
	local c_age     "40 41 64"
	local c_status  "1 1 2"
	local c_dens    "12 6 0"
	local c_wage    "3000 6000 ."
	local c_los     "120 60 300"
	local c_loa     "240 60 400"
	local c_pension_elig   "0 0 1"
	local c_retirement_age "0 0 1"
	local c_dc_pension_benefit "0 0 300"
	local c_new_affiliate  "0 1 0"
	local c_dc_covered_wage "3000 5000 ."
	local c_dc_employer_ssc "1000 600 0"
	local c_dc_employee_ssc "500 300 0"
	local c_dc_government_ssc "200 0 0"
	local c_gov_subsidy    "100 0 0"
	local c_dc_total_contrib "1700 900 0"
	local c_iacc           "10000 0 50000"
	quietly {
		foreach v in id age status dens wage los loa pension_elig retirement_age dc_pension_benefit new_affiliate dc_covered_wage dc_employer_ssc ///
			dc_employee_ssc dc_government_ssc gov_subsidy dc_total_contrib iacc {
			forvalues i = 1/3 {
				replace `v' = `: word `i' of `c_`v''' in `i'
			}
		}
		replace gender = 1
		replace weight = 100
		replace mortality = 0.01
		foreach v in gets_lumpsum db_pension_benefit exiter reentrant pension_class_switch {
			replace `v' = 0
		}
		replace pension_class = 2
	}
	prost_diag_dc_start 2030
	* [Marola, 7 Dec 2026, correction] the ceiling grows for next year before the diagnostics (prost_threshold_indexation):
	* A2 must still count at the 2030 ceiling of 5,000 (flows_contributions: dc_at_ceiling = 100 in Financing.csv)
	global dc_covered_wage_max 7000
	quietly replace iacc = 12285 in 1
	quietly replace iacc = 945 in 2
	quietly replace iacc = 52500 in 3
	prost_diag_affiliates 2030
	ut_check "D6 the account balances are not changed"  iacc[1] 12285
	ut_people 2 `av'
	local c_id      "1 2"
	local c_age     "41 42"
	local c_dens    "12 0"
	local c_wage    "3000 ."
	local c_los     "132 60"
	local c_loa     "252 72"
	local c_dc_covered_wage "3000 ."
	local c_dc_employer_ssc "1000 0"
	local c_dc_employee_ssc "500 0"
	local c_dc_government_ssc "200 0"
	local c_gov_subsidy    "100 0"
	local c_dc_total_contrib "1700 0"
	local c_iacc           "12285 945"
	quietly {
		foreach v in id age dens wage los loa dc_covered_wage dc_employer_ssc dc_employee_ssc dc_government_ssc gov_subsidy dc_total_contrib iacc {
			forvalues i = 1/2 {
				replace `v' = `: word `i' of `c_`v''' in `i'
			}
		}
		replace gender = 1
		replace status = 1
		replace weight = 100
		replace mortality = 0.01
		foreach v in pension_elig retirement_age gets_lumpsum db_pension_benefit dc_pension_benefit exiter reentrant new_affiliate pension_class_switch {
			replace `v' = 0
		}
		replace pension_class = 2
	}
	prost_diag_dc_start 2031
	quietly replace iacc = 15383.5 in 1
	quietly replace iacc = 1039.5 in 2
	prost_diag_affiliates 2031
	* pensions
	local pv "age gender year status weight pension_benefit mortality pension_benefit_last gets_lumpsum wage_decile_ret surv_end_age surv_end_year pension_class pension_type died_flag startyear db_pension_benefit dc_pension_benefit pension_index reference_wage"
	forvalues y = 2030/2031 {
		ut_people 2 `pv'
		quietly {
			replace year = `y'
			replace gender = 1
			replace status = 2
			replace weight = 100
			replace mortality = 0.01
			replace gets_lumpsum = 0
			replace died_flag = 0
			replace pension_type = 1
			replace age = 70 + (`y' - 2030) in 1
			replace pension_class = 1 in 1
			replace startyear = 2020 in 1
			replace db_pension_benefit = cond(`y' == 2030, 1000, 1050) in 1
			replace dc_pension_benefit = 0 in 1
			replace pension_index = cond(`y' == 2030, 0.04, 0.05)
			replace age = 64 + (`y' - 2030) in 2
			replace pension_class = 2 in 2
			replace startyear = 2030 in 2
			replace db_pension_benefit = 0 in 2
			replace dc_pension_benefit = 300 in 2
			replace reference_wage = 2000 in 2
			replace wage_decile_ret = 5 in 2
			replace pension_benefit = db_pension_benefit + dc_pension_benefit
		}
		prost_diag_pensioners `y'
	}
	* input files of block 1: ages 0-80
	tempfile popf6 mortf6 lef6
	quietly {
		clear
		set obs 324
		generate year   = 2030 + (_n > 162)
		generate gender = 1 + (mod(_n - 1, 162) >= 81)
		generate age    = mod(_n - 1, 81)
		generate pop    = 1000
		save `popf6'
		rename year year_merge
		generate double mortality = 0.01
		drop pop
		save `mortf6'
		generate double life_expectancy = 10
		drop mortality
		save `lef6'
	}
	global population_database   "`popf6'"
	global mortality_database    "`mortf6'"
	global life_expect_database  "`lef6'"
	global mortality_max_year  2031
	global mortality_min_year  2030
	global lifeexpect_max_year 2031
	* Financing.csv by hand
	quietly {
		clear
		set obs 2
		generate int year = 2029 + _n
		generate double contributors           = cond(year == 2030, 200, 100)
		generate double wage_bill              = cond(year == 2030, 7200000, 3636000)
		generate double contrib_wage_bill      = cond(year == 2030, 7200000, 3600000)
		generate double contrib_employee       = cond(year == 2030, 144000, 72000)
		generate double contrib_employer       = cond(year == 2030, 216000, 108000)
		generate double n_oldage               = 200
		generate double n_survivor             = 0
		generate double n_other                = 0
		generate double spend_oldage           = cond(year == 2030, 1560000, 1620000)
		generate double spend_survivor         = 0
		generate double spend_survivor_insurer = 0
		generate double spend_other            = 0
		generate double dc_contributors        = cond(year == 2030, 200, 100)
		generate double dc_covered_wage_bill   = cond(year == 2030, 6600000, 3600000)
		generate double dc_contrib_employer    = cond(year == 2030, 160000, 100000)
		generate double dc_contrib_employee    = cond(year == 2030, 80000, 50000)
		generate double dc_contrib_government  = 20000
		generate double dc_cuota_social        = 10000
		generate double dc_contrib_total       = cond(year == 2030, 260000, 170000)
		generate double dc_at_ceiling          = cond(year == 2030, 100, 0)
		export delimited using "${outdir}\1_PROSTv2-${simname}-Financing.csv", replace
	}
	prost_diag_export
	preserve
	quietly use ${diag_chk_file}, clear
	foreach c in accounts_accumulation accounts_carry pension_amounts_flow flows_wages flows_contributions flows_spending indicators_decomposition {
		quietly summarize n_outside if check == "`c'", meanonly
		local o_`c' = r(max)
		quietly summarize n_cells if check == "`c'", meanonly
		local n_`c' = r(max)
	}
	ut_check "D6 checks written: 17"                     _N 17
	ut_check "D6 accounts accumulation: none outside"   `o_accounts_accumulation' 0
	ut_check "D6 accounts accumulation: cells checked"  (`n_accounts_accumulation'>0) 1
	ut_check "D6 accounts carried: none outside"        `o_accounts_carry' 0
	ut_check "D6 accounts carried: cells checked"       (`n_accounts_carry'>0) 1
	ut_check "D6 DB pension amounts: none outside"      `o_pension_amounts_flow' 0
	ut_check "D6 DB pension amounts: cells checked"     (`n_pension_amounts_flow'>0) 1
	ut_check "D6 flows wages: 2 years"                  `n_flows_wages' 2
	ut_check "D6 flows wages: 2031 (1% off) outside"    `o_flows_wages' 1
	ut_check "D6 flows contributions: none outside"     `o_flows_contributions' 0
	ut_check "D6 flows spending: none outside"          `o_flows_spending' 0
	ut_check "D6 decomposition: none outside"           `o_indicators_decomposition' 0
	ut_check "D6 decomposition: cells checked"          (`n_indicators_decomposition'>0) 1
	quietly import delimited using "${outdir}\1_PROSTv2-${simname}-Diag-3A-Wages-by-age.csv", clear varnames(1)
	quietly summarize wage_bill if year == 2030 & gender == "Total" & age == "Total" & pension_class == "Total", meanonly
	ut_check "D6 3A wage bill 2030: 7200000"            r(max) 7200000
	quietly summarize db_contrib_er if year == 2031 & gender == "Total" & age == "Total" & pension_class == "Total", meanonly
	ut_check "D6 3A DB employer contributions 2031: 108000" r(max) 108000
	quietly import delimited using "${outdir}\1_PROSTv2-${simname}-Diag-4-Accounts-by-age.csv", clear varnames(1)
	quietly summarize acc_return if year == 2030 & gender == "Total" & age == "Total" & pension_class == "Total", meanonly
	ut_check "D6 4 return 2030: 100 x (585 + 45 + 2,500)" r(max) 313000
	quietly summarize iacc_carry if year == 2031 & gender == "Total" & age == "Total" & pension_class == "Total", meanonly
	ut_check "D6 4 balances carried 2031: 1,642,300"    r(max) 1642300
	quietly import delimited using "${outdir}\1_PROSTv2-${simname}-Diag-5A-Pension-amounts-by-age.csv", clear varnames(1)
	quietly summarize replacement_rate_new if year == 2030 & gender == "Total" & age == "Total" & pension_class == "Total" & pension_type == "Old-age", meanonly
	ut_check "D6 5A replacement rate of the new: 300 / 2,000" r(max) 0.15
	quietly summarize amt_stock_pre if year == 2031 & gender == "Total" & age == "Total" & pension_class == "DB" & pension_type == "Old-age", meanonly
	ut_check "D6 5A DB before the increase 2031: 100 x 1,000" r(max) 100000
	quietly import delimited using "${outdir}\1_PROSTv2-${simname}-Diag-7-Indicators.csv", clear varnames(1)
	quietly keep if year == 2030 & gender == "Total" & pension_class == "Total"
	ut_check "D6 7 system dependency 2030: 200 / 150"   system_dependency_all[1] 4/3
	ut_check "D6 7 old-age spending / wage bill: 1.56 / 7.2" spending_wage_bill_oa[1] 1.56/7.2
	ut_check "D6 7 old-age dependency: 32,000 / 100,000" old_age_dependency[1] 0.32
	restore
	foreach t in 0-Checks 1-Population 2A-Affiliates-by-age 2B-Affiliates-by-decile 2C-Affiliates-by-age-group-and-decile 2D-Pensions-by-age 2E-Pensions-by-decile ///
		3A-Wages-by-age 3B-Wages-by-decile 4-Accounts-by-age 5A-Pension-amounts-by-age 5B-Pension-amounts-by-decile 6-Flows 7-Indicators {
		capture erase "${outdir}\1_PROSTv2-${simname}-Diag-`t'.csv"
	}
	capture erase "${outdir}\1_PROSTv2-${simname}-Financing.csv"
	foreach g in diagnostics startyear endyear drop_zero_pensions simname outdir population_database mortality_database life_expect_database ///
		mortality_max_year mortality_min_year lifeexpect_max_year diag_aff_files diag_pen_files diag_acc_on db_pay_periods db_contrib_stop_service ///
		db_policy_max_year db_contribution_rate_ee_2030 db_contribution_rate_ee_2031 db_contrib_rate_er_paid_2030 db_contrib_rate_er_paid_2031 ///
		dc_covered_wage_max dc_annuity_indexed dc_net_return_2030 dc_net_return_2031 diag_dc_ceil_2030 diag_dc_ceil_2031 {
		global `g'
	}
