/*==============================================================================
	00014 - MEX - Disability incidence from the IMSS valuation
	Marola, 8 Dec 2026

	PURPOSE
	Writes the file of the scenario key disability_behaviour.incidence_file for the 1973-law disability pensions
	(invalidez, LSS 1973) of the projection engine (engine/blocks/disability.do): the yearly probability that a
	covered member of each sex and age becomes disabled. Rough calibration, decision of Marola (8 Dec 2026):
	switch disability on, without refining it now.

	SOURCE
	IMSS, Valuacion Actuarial del Seguro de Invalidez y Vida al 31 de diciembre de 2022, table V.6, "Probabilidades
	de salida de la actividad laboral a causa de una invalidez. Hombres y Mujeres para 2025-2122":
	https://imss.gob.mx/sites/all/statics/pdf/estadisticas/valuaciones/siv/va-siv-2022.pdf
	The values below were read at 13 ages from a text extraction of the PDF (8 Dec 2026) and are TO BE CHECKED
	against pages 51-53 of the printed table. The other ages are interpolated on the logarithm of the rate.
	The table gives the exits from active work, so the scenario covers contributors of the year only
	(rules: recent_contributions within the minimum service).

	CHECK OF THE LEVEL (8 Dec 2026)
	These rates applied to the 1973-law contributors of 2025 in the run MEX_v3_rates_cons_pia_diag (4.07 million
	aged 15-64) give 13,606 new disability pensions; the IMSS awarded 13,537 invalidity pensions of the 1973 law in
	2024 (Memoria Estadistica 2024, table X.22). No factor is applied.

	NOT INCLUDED
	Partial degree and care supplement (share_partial = share_care = 0); higher mortality of disability pensioners
	(the scenario gives no multiplier: they die with the population table).

	OUTPUT
	Mexico/Inputs/Defaults/disability/disability_incidence_MEX.csv: gender (1 men, 2 women), age (15-64), rate,
	share_partial, share_care.
==============================================================================*/

	clear all
	set more off

	local rootdir "C:/Users/WB542352/PROST2_Project-main"
	local outdir  "`rootdir'/Mexico/Inputs/Defaults/disability"
	capture mkdir "`outdir'"

	// Table V.6 at the ages read: age, men, women
	input int age double(men women)
		15	0.000099	0.000046
		20	0.000153	0.000094
		25	0.000243	0.000185
		30	0.000391	0.000347
		35	0.000640	0.000630
		40	0.001066	0.001098
		45	0.001807	0.001844
		50	0.003116	0.002980
		55	0.005463	0.004633
		58	0.004790	0.003553
		60	0.001409	0.001365
		62	0.001021	0.001844
		64	0.001143	0.002244
	end
	rename (men women) (rate1 rate2)
	reshape long rate, i(age) j(gender)
	generate double lrate = ln(rate)
	tempfile pts
	save `pts'

	// Every age 15-64, interpolated on the log of the rate between the ages read
	clear
	set obs 50
	generate int age = 14 + _n
	expand 2
	bysort age: generate byte gender = _n
	merge 1:1 age gender using `pts', nogenerate
	sort gender age
	by gender: ipolate lrate age, generate(lrate_i)
	replace rate = exp(lrate_i) if missing(rate)
	generate double share_partial = 0
	generate double share_care    = 0
	keep  gender age rate share_partial share_care
	order gender age rate share_partial share_care
	sort  gender age
	export delimited using "`outdir'/disability_incidence_MEX.csv", replace
	display as result "Written: `outdir'/disability_incidence_MEX.csv"
