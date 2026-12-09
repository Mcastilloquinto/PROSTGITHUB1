/*==============================================================================
	00016 - MEX - Pension claims refused by age from the 2021 denials
	Marola, 8 Dec 2026

	PURPOSE
	Writes the counts file of the scenario key retirement.claim_without_service.counts_file (engine/sim/retirement.do,
	program prost_claim_without_service; review item N8): pension claims refused in a year, by sex and age. The engine
	sets the yearly probability of each cell in the first projection year as count / members at risk (members not
	eligible, at the earliest age of claim, with no contribution in the year) and keeps it.

	WHY
	In the data the members without the weeks take their balance when they ask for the pension at 60-64 and are
	refused (67% of the 2021 denials at 60-64, none before 60). In run v3 the model sent them out only when they had no
	hope at all (51% of the 2026 lump sums at 65-69, 11% before 60).

	SOURCE
	December2021_negdas.dta (Marola, 8 Dec 2026; also sheet Negadas of SHCP_Tramites_2021_Tramites_de_Pensiones_por
	_regimen.xlsx): one row per pension request refused in 2021 (83,223; 99% for lack of weeks). Variables used: sexo
	(MASCULINO, FEMENINO) and edad. Individual data: keep the file on this machine only. The output has counts by sex
	and single age (smallest cell 198).

	AGES
	60-74 (80,373 refusals). 75 or more is left out: the engine sends everyone out at the oldest age (75).
	[Marola, 8 Dec 2026] CHANGE: from scenario MEX_v7_diag (after_oldest_age: keep) members without the weeks stay
	past 75 and claim at the rate of age 74, so the file still stops at 74 (2021: 2,850 refusals at 75 or more, 3.4%).
	Original line: the one above.

	OUTPUT
	Mexico/Inputs/Defaults/retirement/claims_refused_MEX_2021.csv: gender (1 men, 2 women), age, count.
==============================================================================*/

	clear all
	set more off

	local rootdir "C:/Users/WB542352/PROST2_Project-main"
	local srcfile "`rootdir'/Mexico/Data/December2021_negdas.dta"
	local outdir  "`rootdir'/Mexico/Inputs/Defaults/retirement"

	use sexo edad using "`srcfile'", clear
	generate byte gender = .
	replace gender = 1 if strtrim(sexo) == "MASCULINO"
	replace gender = 2 if strtrim(sexo) == "FEMENINO"
	assert !missing(gender)
	keep if inrange(edad, 60, 74)
	rename edad age
	contract gender age, freq(count)
	quietly summarize count
	assert r(min) >= 5
	display as result "Refused claims at 60-74: " %10.0fc r(sum)
	sort gender age
	export delimited gender age count using "`outdir'/claims_refused_MEX_2021.csv", replace
	display as result "Written: `outdir'/claims_refused_MEX_2021.csv"
