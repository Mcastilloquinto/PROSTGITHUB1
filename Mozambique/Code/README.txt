PROST v2 - annual pension projection model (generic template)
==============================================================

What it does
  Projects the affiliates, new retirees and pensioners of a pension system year by year from a
  base-year population and writes in-year reporting files (and, optionally, charts).
  DB and DC rules come from Excel workbooks, so a reform is a new row in a table.

Requirements
  Stata 17 or later (frames, Mata), with:   ssc install gtools   and   ssc install ftools

How to run
  1. Open "1 - PROSTv2 - Build projection database.do" and set `homedir` (and `country`, `simname`,
     `baseyear`, `horizon`, `samplesize`, and the options) in the parameter section.
  2. Run the do-file. Outputs go to Output/ with the simulation name as a prefix.
  3. Set output_charts = 1 to build the charts at the end of the run
     ("1b - PROSTv2 - Output charts.do" can also be run on its own).

Folder structure
  1 - PROSTv2 - Build projection database.do    The model
  1b - PROSTv2 - Output charts.do               Charts and the Excel data behind them
  00-08 ... .do                                 Pre-processing: build the inputs below (see "Pre-processing")
  Input/                                        Inputs of the model
    synthetic_affiliates_1pct_sample_annualized.dta   Base-year affiliates (1% sample, weight = 100)
    synthetic_pensioners_1pct_sample.dta              Base-year pensioners
    wage_growth_<ISO3>.csv                            year, wage_growth, cpi, anchor (percent a year)
    labor_market_assumptions.csv                      turnover_target and emp_rate by year
    db_parameters_<ISO3>.xlsx, dc_parameters_<ISO3>.xlsx   Policy parameters (the "legend" sheet documents the columns)
    Defaults/
      population/        population_<ISO3>.csv           Population projection by age, sex and year
      mortality/         mortality_<ISO3>.csv            Mortality rates
      life-expectancy/   life_expectancy_<ISO3>.csv      Life expectancy by age
      affiliation/       affiliation_<ISO3>_10_SYNTHETIC_DATA_10pct.csv   Affiliation rate by age and gender
      transitions/       job_entry/job_exit models (.ster), retirement model (.ster)
      lifecycle wages/   lifecycle_wages_<ISO3>_cage.ster   Wage growth by age, gender and wage decile
      gdp/               gdp_<ISO3>.csv                  Only needed for the GDP-share charts
  Output/                                       Empty: the model writes its results here

The example data
  The inputs in this folder are the Mexico example (ISO3 code MEX, base year 2024, 1% synthetic
  sample). They show the format of every file. To run another country, replace the files, keep the
  naming pattern with the new ISO3 code, and change `country` in the parameter section.

Adapting to another country - checklist
  * country, baseyear, horizon                 parameter section of the model
  * dc_year_start                              first year of the DC scheme (affiliates entering earlier are DB)
  * db_parameters / dc_parameters workbooks    retirement ages, accrual, minimum and maximum pensions,
                                               indexation, contribution rates and brackets, wage units
  * wage_growth, labor_market_assumptions      macro assumptions
  * population, mortality, life expectancy     demographic inputs (e.g. UN WPP)
  * base-year affiliates and pensioners        observed, or synthetic from aggregates (scripts 00)
  * estimated models (.ster)                   re-estimated with scripts 04, 05, 08 on the country data
  * chart_label_db / chart_label_dc            names of the two systems in the charts

Pre-processing (needs country microdata or aggregates, which are not part of this folder)
  00 Generate synthetic baseyear / pensioners from aggregates   Rescale a microdata sample to match published aggregates
  00 Convert synthetic baseyear from monthly to annual          Annual rows for the model
  03 Generate affiliation rates                                 Entry rates by age and gender
  04 Estimate transition rates (and PULL version)               Monthly employment entry/exit hazards
  05 Generate life cycle wage growth profiles                   Wage growth by age, gender and decile
  07 Build retirement database, 08 Estimate retirement rates    Annual retirement probability of eligible affiliates
  The scripts set their folders at the top (`rootdir`).
  The base-year generator contains a pre-reform service credit for the DB class that is specific to
  the example country (reform_year); adapt or switch it off (pre97_credit = 0) for other countries.
