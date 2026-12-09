/*==============================================================================
	00015 - MEX - Class split by age from the IMSS insured workers by law
	Marola, 8 Dec 2026

	PURPOSE
	Writes the class-split file read by 00010 (change 6, local class_split_file; review item I5): the share of the old
	scheme (class 1, DB; in Mexico the 1973-law transition generation) among the contributors of each age, in the year
	of the data. 00010 moves it to the base year by cohort.

	FILE FORMAT (the same for any country)
	csv with columns data_year (one value), age (age in data_year), share_old (0-1). Optional: gender (1 men, 2 women;
	without it the share is used for both sexes) and share_old_noncontr (share among the non-contributors; without it
	share_old is used).

	WHY
	The client's aggregates (contrA, contrT) put almost every contributor aged 55 or more in the 1973 law. The IMSS
	split of December 2018, same cohort: 1973-law share 73% at 55-59 in 2018 against 99% at 62-66 in the model in 2025;
	63% at 60-64 against 100% at 67-71; 53% at 40-44 against 15% at 47-51. The model gave almost no 1997-law pensions
	(about 5 thousand in 2025, against 29,720 granted in 2021, SHCP file of 2021 requests).

	SOURCE
	Desagregacion_activos_97_73.xlsx (Marola, 8 Dec 2026), sheet Entrega: "Trabajadores asegurados al cierre de
	diciembre 2018", titulares, by 5-year age group: Generacion AFORE Ley 97 (column C) and Generacion Transicion Ley 73
	(column D), 20,079,365 in all. Rows 7-19: 15-19 to 75 or more (the group under 15, 325 persons, is left out).
	The same shares by group are in Number_of_Switchers_Schemes.xlsx (sheet IMSS) for each sex, so one share is used
	for both sexes.

	METHOD
	share_old of a group = Ley 73 / (Ley 97 + Ley 73). Single ages 15-100: linear interpolation between the group
	midpoints (17, 22, ..., 77); below 17 and above 77 the share of the end group.
	Limitation: membership is fixed by the date of first contribution, so a cohort keeps its law; but the 1973-law
	contributors of 60 or more retire faster than the 1997-law ones, so the share of a cohort among contributors falls
	with time at those ages. 00010 applies the 2018 share of the cohort without that correction.

	OUTPUT
	Mexico/Inputs/Defaults/class_split/class_split_MEX_2018.csv
==============================================================================*/

	clear all
	set more off

	local rootdir "C:/Users/WB542352/PROST2_Project-main"
	local srcfile "`rootdir'/Mexico/Data/Desagregacion_activos_97_73.xlsx"
	local outdir  "`rootdir'/Mexico/Inputs/Defaults/class_split"
	capture mkdir "`outdir'"
	local data_year = 2018

	import excel using "`srcfile'", sheet("Entrega") cellrange(B7:D19) clear
	rename (B C D) (group ley97 ley73)
	assert _N == 13
	assert strpos(group[1], "15") > 0 & strpos(group[13], "75") > 0
	generate int    mid       = 17 + 5 * (_n - 1)
	generate double share_old = ley73 / (ley97 + ley73)
	list group ley97 ley73 share_old, noobs
	keep mid share_old
	rename mid age
	tempfile groups
	save `groups'

	clear
	set obs 86
	generate int age = 14 + _n				// 15-100
	merge 1:1 age using `groups', nogenerate
	ipolate share_old age, generate(_s)
	quietly summarize age if !missing(share_old)
	local amin = r(min)
	local amax = r(max)
	quietly summarize share_old if age == `amin', meanonly
	replace _s = r(mean) if age < `amin'
	quietly summarize share_old if age == `amax', meanonly
	replace _s = r(mean) if age > `amax'
	replace share_old = round(_s, 0.000001)
	drop _s
	generate int data_year = `data_year'
	order data_year age share_old
	export delimited using "`outdir'/class_split_MEX_2018.csv", replace
	display as result "Written: `outdir'/class_split_MEX_2018.csv"
