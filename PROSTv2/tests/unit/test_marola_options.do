* Options folded in from Marola's edits (24 Nov 2026)
*
* ---- Option L: mortality at the age at the start of the year   program: prost_join_mortality
* Table: q(gender 1, age 59, 2029) = 0.010; q(1, 60, 2029) = 0.020; q(1, 59, 2030) = 0.011; q(1, 60, 2030) = 0.021.
* A man aged 60 in 2030: default (age reached, table of the year) 0.021; at the start of the year 0.010.
* A man aged 60 in 2029 (first year of the table): at the start of the year the table of 2029 (no 2028): 0.010.
	clear
	input byte gender int age int year_merge double mortality
	1 59 2029 0.010
	1 60 2029 0.020
	1 59 2030 0.011
	1 60 2030 0.021
	end
	prost_tempfile mortality_database
	save ${mortality_database}, replace
	global mortality_min_year 2029
	global mortality_max_year 2030
	foreach timing in 0 1 {
		global mortality_timing `timing'
		ut_people 2 gender age year
		replace gender = 1
		replace age = 60
		replace year = 2030 in 1
		replace year = 2029 in 2
		prost_join_mortality
		if `timing' == 0 {
			ut_check "L off: age 60 in 2030 -> q(60, 2030) = 0.021"   mortality[1] 0.021
			ut_check "L off: age 60 in 2029 -> q(60, 2029) = 0.020"   mortality[2] 0.020
		}
		else {
			ut_check "L on: age 60 in 2030 -> q(59, 2029) = 0.010"    mortality[1] 0.010
			ut_check "L on: age 60 in 2029 -> q(59, 2029) = 0.010"    mortality[2] 0.010
			ut_check "L on: age restored to 60"                       age[1] 60
		}
	}
	global mortality_timing 0

* ---- Option G: the guaranteed DC pension paid from the account until it is exhausted   program: prost_dc_guarantee
* A DC old-age pension of 1,000 a month awarded in 2030 (annuity below the minimum: top-up 400 a month at award),
* account 30,000; 12 payments a year; net return 5% a year; the pension is not indexed.
*   2030: balance 30,000 pays 12,000 -> state 0, balance 18,000
*   2031: 18,000 x 1.05 = 18,900 pays 12,000 -> state 0, balance 6,900
*   2032: 6,900 x 1.05 = 7,245 pays 7,245 -> state 4,755 (396.25 a month), balance 0
*   2033: state pays 12,000 (1,000 a month)
* With paid_when every_year (mode 1) the state pays the 400 a month from the start: 4,800 a year.
	global has_dc 1
	global db_pay_periods 12
	global dc_guar_stock 0
	global startyear 2030
	foreach y in 2030 2031 2032 2033 {
		global dc_net_return_`y' 0.05
	}
	foreach mode in 2 1 {
		global dc_guar_mode `mode'
		prost_dc_report_setup
		ut_people 1 status pension_benefit pension_class pension_type startyear gov_minpen_subsidy iacc weight
		generate str9 pensioner_source = "projected"
		replace status = 2
		replace pension_benefit = 1000
		replace pension_class = 2
		replace pension_type = 1
		replace startyear = 2030
		replace gov_minpen_subsidy = 400
		replace iacc = 30000
		replace weight = 1
		foreach y in 2030 2031 2032 2033 {
			prost_dc_guarantee `y'
			local st_`y' = gov_minpen_subsidy[1] * 12
		}
		postclose ${fin_dca}
		postclose ${fin_dcp}
		if `mode' == 2 {
			ut_check "G: 2030 state pays 0"              `st_2030' 0
			ut_check "G: 2031 state pays 0"              `st_2031' 0
			ut_check "G: 2032 state pays 4755"           `st_2032' 4755
			ut_check "G: 2033 state pays 12000"          `st_2033' 12000
			ut_check "G: balance exhausted"              dc_balance[1] 0
		}
		else {
			ut_check "every year: 2030 state pays 4800"  `st_2030' 4800
			ut_check "every year: 2033 state pays 4800"  `st_2033' 4800
		}
	}
	global has_dc
	global dc_guar_mode
