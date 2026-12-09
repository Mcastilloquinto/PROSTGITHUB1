# PROSTv2 — current architecture (Phase 0, before any restructuring)

Written 16 Nov 2026 from a full read of the frozen copies in `legacy/`. Nothing described
here has been changed. Line numbers refer to
`legacy/1 - PROSTv2 - Build projection database - MOZ.do` (5,440 lines) unless another
file is named.

## 1. What the model is

A dynamic microsimulation of one pension system. It takes a base-year file of affiliates
(one row per person) and a base-year file of pensions in payment, and projects both year
by year: entries, deaths, months worked, wages, pension rights, retirement, survivor
pensions, indexation. It writes person-level files and aggregate reporting tables.

One script does everything. The country is a file-name suffix (`MOZ`, `MEX`); there is no
country branch in the code. Behaviour is selected by about 40 switches and settings in
the header and by the two Excel workbooks.

## 2. Files

| File (in `Mozambique/`, frozen in `legacy/`) | Lines | Role |
|---|---|---|
| `1 - PROSTv2 - Build projection database - MOZ.do` | 5,440 | **The engine** (most general copy). Currently set for Mozambique. |
| `1 - PROSTv2 - Build projection database.do` | 4,751 | "Master copy": older engine without the MOZ extensions, set for Mexico. Used here only as the source of the Mexican settings and as a cross-check. |
| `1b - PROSTv2 - Output charts.do` | 1,864 | Charts 01–39 (png, gph, xlsx) from the outputs of a finished run. Called by the engine with 13 positional arguments, or run on its own. |
| `1 - ... - BASELINE.do` | — | Copy of the master from 3 Nov 2026; no longer reproduces Mexico. Not used. |
| `1c - PROSTv2 - MOZ charts from run outputs.py` | — | Stand-alone Python charts, hard-wired to an older run. Not used. |
| `00…`, `03`–`10` pre-processing scripts | — | Build the inputs (synthetic base year, affiliation rates, hazard models, life-cycle wages, retirement model, survivor parameters, job categories). **Out of scope**; they stay in `Mozambique/`. |

There are no `.ado` files. The engine defines in-line:

| Object | Lines | Role |
|---|---|---|
| Mata `anchor_eval`, `anchor_search` | 105–156 | Root finder (Illinois method) for the multiplier that makes the mean year-end employment probability hit the target (labour-market mode 1). Returns scalar `anchor_logmult`. |
| Mata `assign_brackets` | 162–179 | Gives each person the DB accrual parameters of the lowest wage bracket whose threshold is at or above the reference wage. |
| Program `prost_survivors` | 200–257 | Turns a file of deceased (gender, age, weight, `base_pension`) into survivor-pension records (spouse, children), using weights for probabilities. Draws children's age and sex at random. |

User-written packages required: **gtools** (`greshape`, `gcollapse`, `gegen`, `gisid`) and
**ftools** (`join`). Also used: frames, Mata, `postfile`.

## 3. Execution flow

| Lines | Step | What it does |
|---|---|---|
| 90–99 | Init | `clear all`, `set seed 2`. |
| 185–188 | Speed | `set type float`; `set processors` to the maximum. |
| 259–396 | **Parameter block** | Simulation name, country, folders, input file names, model names, horizon, switches, behavioural settings, chart settings (see the parameter inventory). |
| 402–426 | 0.1 | Load base-year affiliates; if `weight` exists with mean > 1 the file is treated as pre-sampled and `samplesize` is replaced by `100 / mean(weight)`. |
| 429–526 | 1.0 | Population projections (wide → long, ×1000); extended beyond the last year with the last observed growth rate by age and sex; totals by year. |
| 529–594 | 1.1 | Pool of new affiliates for each year = affiliation rate × population by age and sex, sampled systematically with a random start; wage decile drawn uniformly 1–10. **Random.** |
| 598–616 | 1.2 | Wage growth, CPI; price index (`pidx_<year>`, start year = 1). |
| 621–626 | 1.3 | Base-year pensions in payment. |
| 632–680 | 1.4, 1.5 | Mortality and life expectancy (wide → long). |
| 688–755 | 1.6 | Mode 2: workforce path (`wf_growth_`, `wf_target_`, `wf_ratio_<year>`). Mode 1: turnover and employment-rate targets by year. Carry-forward after the last year. |
| 760–837 | 1.7 | Mode 1: job entry/exit hazard models (`.ster`). Rule 2: retirement model. Rule 3: retirement-rate table (last rate carried forward to the largest key). Job categories and their shares. |
| 847–873 | 1.8, 1.9 | Life-cycle wage model; indexation series (inflation, real wage growth, anchor). |
| 877–929 | 1.10 | Empty reporting tempfiles and lists. |
| 936–1272 | 1.11 | **DC workbook**: 10 sheets read into year-indexed (and bracket-indexed) locals. |
| 1274–1551 | 1.12 | **DB workbook**: 7 sheets read into year-indexed locals; survivor behaviour from step 09; postfiles of the financing report. |
| 1556–2035 | 2 | Base-year set-up: sampling if not pre-sampled; birth/death months (random); starting spell length; density deciles and the conditional CDF P(density decile \| wage decile); about 130 placeholder variables; labour-market aggregates; wage statistics by decile × sex × age group; entrant wage table. |
| 2051–4405 | **Affiliate loop** | One pass per projection year (stages below). |
| 4411–4495 | Post-loop | Combine reporting; save Affiliates `.dta` (last year only); histograms; extended output (all years). |
| 4505–4601 | Pensioner set-up | Base-year pensions aged one year; status 2 (4 for survivors); diagnostics variables. |
| 4608–5081 | **Pensioner loop** | One pass per projection year (stages below). |
| 5083–5137 | Financing | Contributions, spending, administration, balance, Treasury transfer, % of GDP. |
| 5141–5322 | Exports | Pensioners `.csv`/`.dta`; four in-year reporting CSVs. |
| 5331–5370 | Charts | Chart data files, then `do` of script 1b. |
| 5380–5439 | Timing | Timing-profile text file. |

### Affiliate loop, per year

| Stage | Lines | What it does | Random draws |
|---|---|---|---|
| 00 | 2064–2128 | Resolve DC parameters for the year (carry-forward; minimum/maximum pension and covered wages reloaded only while the sheet has the year, otherwise the running indexed value). | |
| 0 | 2138–2253 | Same for DB; survivor rules; indexation coefficients; wage-bracket accrual parameters assigned to each person (`assign_brackets`). | |
| 1 | 2262–2376 | New affiliates. Mode 2: hires = target workforce − current workforce, drawn from the year's pool. Mode 1: the whole pool. New ids, starting values, pension class (DC if first year ≥ `dc_year_start`), density decile. | `runiform` (hire order, density decile), `runiformint` (birth, death month) |
| 2 | 2387–2436 | Move last year's rows to this year in place; keep `*_last` copies; new affiliates sorted first (`sort _continuing, stable`). | |
| 3 | 2444–2556 | Age + 1; months to retirement age and to minimum service; early-retirement flag; pension-pull covariates; life expectancy. | |
| 4 | 2563–2582 | Death: `mortality > runiform()`. | `runiform` |
| 5 | 2590–2959 | Wage table for draws; months worked (mode 2: 12; mode 1: hazards → anchor multiplier → 12-step Markov chain, redraw for new affiliates with 0 months); exits/re-entries; service, affiliation, density, spell length; wages (carry, resume, or draw from the decile table); life-cycle relative growth; rescale so the mean wage grows at the user rate. | `runiform` (chain), `rnormal` (wage draw) |
| 6 | 2972–3022 | Survivor pensions of active members who died with the minimum service (mode 2); death grant; housekeeping of the dead. | `runiformint` in `prost_survivors` |
| 7 | 3034–3047 | Disability: not implemented (comments only). | |
| 8 | 3057–3224 | Revalorisation rate; reference-wage bookkeeping (types 1–4); covered wages; labour-market aggregates. | |
| 9 | 3232–3473 | DC: contributions by bracket (employer, employee, government subsidy), account balance, annuity factor, DC eligibility, minimum/maximum pension, DC benefit. | |
| 10 | 3481–3750 | DB: reference wage; eligibility; years early/late; replacement rate; minimum/maximum pension; benefit now and expected next year; indexation of the running thresholds (minimum pension, ceilings, bracket scale). | |
| 11 | 3759–4018 | Retirement: annuity factors, pension wealth, implicit tax; rule 1/2/3; job-category retirement age; optional anchor; forced retirement at `too_old_to_retire`; "no hope" exit; option right (DB vs DC); government top-up; lump sums. | `runiform` (rule 2, rule 3, job category, anchor) |
| 13 | 4026–4264 | Financing post (contributors, wage bill, contributory wage bill); reporting cube (age × gender × decile × months worked, 15 roll-ups + total). | |
| 14 | 4273–4400 | New retirees (status 2) saved as `pensioners<year>` with survivor records appended; optional extended output and chart data; retirees and dead dropped. | |

(There is no Stage 12.)

### Pensioner loop, per year

| Stage | Lines | What it does | Random draws |
|---|---|---|---|
| — | 4608–4625 | Indexation coefficients, payments a year and survivor rules for the year. | |
| 1 | 4632–4652 | Append this year's new pensioners and last year's pending survivor records; ids; benefit at award. | |
| 2 | 4663–4717 | Death (not in the first year of a pension); survivor pensions of deceased old-age pensioners, paid from next year; death grant. | `runiform`; `runiformint` in `prost_survivors` |
| 3 | 4725–4768 | Indexation: `(α1·CPI + α2·real wage + α3·anchor)/100`, from the year after the pension starts. | |
| 4 | 4776–5037 | Financing post; reporting cubes A (sex × age group × class × type) and B (the same by wage decile at retirement); chart data. | |
| 5 | 5054–5076 | Age + 1, year + 1; deaths become status 99; children's and temporary spouses' pensions end. | |

## 4. Data read

All inputs are under `Mozambique/Input` (`indir`). Names contain the country code.

| Line | File (Mozambique settings) | Content | Used when |
|---|---|---|---|
| 412 | `synthetic_affiliates_MOZ_10pct_sample_annualized.dta` | Base-year affiliates | always |
| 624 | `synthetic_pensioners_MOZ_10pct_sample.dta` | Base-year pensions | always |
| 433 | `Defaults/population/population_<C>.csv` | Population by age, sex, year (thousands) | always |
| 535 | `Defaults/affiliation/affiliation_<C>_10_SYNTHETIC_DATA_10pct.csv` | Share of the population that affiliates, by age and sex | always |
| 601, 861 | `wage_growth_<C>.csv` | `wage_growth`, `cpi`, `anchor` (% a year) | always |
| 635, 661 | `Defaults/mortality/mortality_<C>.csv`, `Defaults/life-expectancy/life_expectancy_<C>.csv` | By age, sex, year | always |
| 698 | `workforce_assumptions_<C>.csv` | `workforce_growth`, `target_headcount`, `replacement_ratio` | mode 2 |
| 728 | `labor_market_assumptions.csv` | `turnover_target`, `emp_rate` | mode 1 |
| 767–777 | `Defaults/transitions/job_exit_model_…ster`, `job_entry_model_…ster`, `retirement_model_…ster` | Estimated models | mode 1; rule 2 |
| 784 | `Defaults/retirement/retirement_rates_<C>.csv` | Rate by year, sex, years from retirement age | rule 3 |
| 817 | `db_parameters_<C>.xlsx`, sheet `job_categories` | Retirement age by job category | `job_cat_mode = 1` |
| 826 | `Defaults/careers/job_category_shares_decile_<C>.csv` | Category shares by sex × decile | `job_cat_mode = 1` |
| 850 | `Defaults/lifecycle wages/lifecycle_wages_<C>_cage.ster` | Relative wage growth model | always |
| 947–1239 | `dc_parameters_<C>.xlsx` | Sheets `wage_units`, `policy`, `min_pension`, `max_pension`, `contributions`, `employer`, `government_subsidy`, `employee`, `self_employed`, `performance` | always (even with no DC scheme) |
| 1297–1491 | `db_parameters_<C>.xlsx` | Sheets `wage_units`, `policy`, `accrual`, `min_pension`, `max_pension`, `indexation`, `survivor` | always (`survivor`: mode 2) |
| 1522 | `Defaults/survivors/survivor_parameters_<C>.csv` | Claim rate, multi-survivor share (step 09) | survivor mode 2 |
| 2014 | `Defaults/lifecycle wages/entrant_wages_<C>.csv` | Starting wages by sex × age group × decile | if named |
| 5120 | `gdp_assumptions_<C>.csv` | Nominal GDP | if named |

Variables expected in the affiliate file (listed at 1556–1576): `id age gender yob
pension_class wage dens year loa los iacc spell_length wage_decile wage_decile_ref
wage_decile_age_sex status weight reference_wage`, optionally `job_cat`. Pensioner file:
`pension_benefit age gender startyear` (or `retire_year`) `pension_class pension_type
pension_id weight`.

## 5. Data written (`outdir`, prefix `1_PROSTv2-<simname>-`)

| Line | File | Content |
|---|---|---|
| 4444 | `Affiliates-<start>-<end>.dta` | Person-level affiliates still in the system at the end of the **last** year |
| 4495 | `EXTENDED-OUTPUT.dta` | Person-year affiliates, every year (`extended_output = 1`) |
| 5173, 5175 | `Pensioners-<start>-<end>.csv`, `.dta` | One row per pension ever in payment: award and last benefit, start and end year, end reason |
| 5215, 5245 | `Inyear-Affiliate-Reporting-Totals.csv`, `-Breakdowns.csv` | Yearly aggregates and 15 roll-ups |
| 5281, 5322 | `Inyear-Pensioner-Reporting-Totals.csv`, `-Breakdowns.csv` | Yearly aggregates and 31 roll-ups |
| 5135 | `Financing.csv` | Revenue, spending, balance, % of GDP |
| 5341–5360 | `Charts/<simname>/chart_*.dta` | Chart data (`output_charts = 1`) |
| 5425 | `Timing-Profile.txt` | Seconds by section |
| 4459–4471 | `<simname>-hist-*.jpg` | Density histograms (`histograms = 1`) |

The script writes no log of its own.

## 6. State carried across sections

There are **no globals** in the engine (script 1b uses `cx_*` globals). Everything is a
local of the single do-file, which is why it cannot yet be split into separate programs
without a parameter-passing design.

| Family | Created | Used | Note |
|---|---|---|---|
| `db_<param>_<year>`, `db_<param>_<bracket>_<year>` | 1337–1482 | Stage 0, pensioner loop, financing, charts | One local per parameter per sheet year |
| `dc_<param>_<year>`, `dc_<sheet>_<param>_<bracket>_<year>` | 961–1264 | Stage 00, Stage 9 | Same |
| `db_*_max_year`, `dc_*_max_year` | each sheet | carry-forward (`min(yr, max_year)`) | One per sheet |
| Running values `db_minpen_base`, `db_pension_max`, `db_covered_wage_max/min`, `db_thr_scale`, `dc_minpen_*`, `dc_pension_max`, `dc_covered_wage_*`, `dc_thr_scale_*` | Stage 00/0 | Stages 9–11 | **Indexed in place at the end of Stage 10**; reloaded from the sheet only while the sheet has the year |
| `wstats_index`, `old_wage` | 2009, 2402 | Stage 5, 8 | Running wage index and last mean wage |
| `wf_level`, `wf_after_hires_last` | Stage 1 | Stage 1 next year | Closed-workforce path |
| `turnover_<yr>`, `emp_rate_target_<yr>`, `wf_*_<yr>` | 1.6 | Stage 1, 2, 5 | |
| `rr_*`, `jc_*`, `cdf_<w>_<d>`, `ent_grp_min/max`, `pidx_<yr>` | 1.2, 1.7, 2 | Stages 1, 11, 13 | |
| `has_surv_act_<yr>`, `surv_pen_pending` | Stage 6; pensioner Stage 2 | Stage 14; pensioner Stage 1 | Survivor hand-over |
| Tempfiles `affiliates<yr>`, `pensioners<yr>`, `surv_act<yr>`, `surv_pen<yr>`, reporting lists | 1.1, Stage 14, 6 | later loops | The affiliate loop hands its retirees to the pensioner loop through `pensioners<yr>` |
| Postfiles `fin_aff`, `fin_pen`, `fin_grant` | 1547–1551 | Stage 13, pensioner Stage 4, 6 | Financing report |
| `dc_annuity_indexed`, `dc_net_return` etc. | Stage 9 | **pensioner loop (4751)** | Leaks from the last affiliate-loop year (see fragile spots) |

## 7. Randomness and determinism

- One `set seed 2` (line 99). No `version`, no `set sortseed`, no `set rng`: results
  depend on the defaults of the Stata release.
- Draws: `runiformint` 226–227, 583, 1638–1639, 2331–2332; `runiform` 572, 2298, 2369,
  2582, 2723, 2738–2739, 2776–2782, 3838, 3852, 3894, 3923, 4677; `rnormal` 2874;
  `sample` 1601, 4534 (only if the input is not pre-sampled).
- Every draw depends on the **row order** and on **how many draws came before**. Row
  order is fixed each year by `sort _continuing, stable` (2428) and `bysort id (year)`
  (3340); `join` (ftools) and `gegen`/`gcollapse` (gtools) are assumed to keep the order.
- Consequence for the restructuring: moving a stage, adding or removing a draw, changing
  a sort or the number of rows at a draw changes every later number. A behaviour-preserving
  refactor has to keep the order of the draws exactly. The result of the two-run
  determinism test is in `tests/golden/MANIFEST.md`.
- `set type float`: variables created without a type are single precision (about 7
  digits). Sums of money over many people are therefore sensitive to the order of
  addition; multi-threaded `gcollapse` sums may differ in the last digits.

## 8. Hard-coded parameters

The full list is in `docs/parameter_inventory.csv` (one row per parameter, with file,
line, Mozambican and Mexican value, meaning, kind and proposed home). Summary:

- **Header block (259–396):** 84 inventory rows — file names, run settings, model switches,
  behavioural assumptions and a few rule values (e.g. `dc_year_start`, `too_old_to_retire`,
  `db_ref_wage_type`, survivor structure).
- **Workbooks:** DB 9 sheets (7 read by the engine, plus `job_categories` and
  `career_map`), DC 10 sheets; 69 inventory rows covering about 130 columns. These are
  already out of the code but have no schema, no units and (for Mozambique) no source
  column.
- **Literals inside the code:** 40 inventory rows — unit conversions (`30.4` days a month, `/12`),
  clamps (`0.0001`, `0.9999`, `0.001`), starting values of new affiliates (6 months),
  defaults for blank survivor cells (`-1`, `9`, `0`), reporting placeholders (`99`, `999`),
  status and pension-type codes, the implicit-tax threshold (0), the retry limit (20), the
  pension-pull knots (1, 3, 5, 10, 15 years), the population scale (1000).
- **Rule choices that are code, not parameters:** which index moves each running
  threshold (DB minimum pension: MPI or wages; DB ceilings: MPI; DC everything: wages),
  the DB formula `standard_rate + late_bonus × years beyond minimum`, the early-retirement
  reduction, the option right, the lump-sum formula, the survivor share rules.

## 9. Bugs and fragile spots (recorded, not fixed)

Numbered for reference in `docs/open_questions.md`. "Latent" = no effect on the current
Mozambique or Mexico runs.

**Possible errors in results**

1. **Lump-sum formula uses the rate in percent (4016).** `db_contribution_rate_ee` is 7
   (percent) in the sheet and is divided by 100 everywhere else (4040, 5103) but not here,
   so a DB lump sum would be 100 times too large. Latent: `lumpsum_flag = 0` in both
   workbooks.
2. **Ids can be reused (2318).** New ids start from `id[last row]`, assumed to be the
   highest id. If that person retired or died last year the next new affiliate gets an id
   already used, so `affiliate_id` in the pensioner file and `id` in the extended output
   may not be unique over the whole run.
3. **Survivor pensions and first-year mortality (4681).** Pensions are not exposed to
   death in their start year because new retirees "already faced mortality as
   affiliates". Survivor records never did. Probably intended (payment starts at the
   start of the year) but not stated.
4. **`dc_annuity_indexed` in the pensioner loop (4751, 4764)** is whatever the affiliate
   loop left from its final year (2100), not the value of the pensioner-loop year. Same
   answer today because the sheet has one row.
5. **`start_year` of base-year affiliates (1796)** is computed with the loop macro `yr`
   before the loop exists; it evaluates to 0 for everyone. Only new affiliates get a real
   value (2350). The variable is in the outputs.
6. **Wage decile at retirement (4294)** is an unweighted `xtile` within each year's
   retirees, so decile cut-offs differ by year and ignore weights; survivor records have
   none.
7. **DB minimum-pension steps (3598, 3607, 3616)** are tested with `!= 0`; the DC ones
   with `> 0 & < .` (3411). A blank DB cell would run the block with a missing step.
8. **Unit columns that are never read.** `minpen_refwage_unit`, `minpen_age_lvl_unit`,
   `minpen_yos_lvl_unit`, `minpen_wage_lvl_unit` exist in the sheets but only
   `minpen_base` is converted with a wage unit. The DB `min_pension` sheet also has
   `minpen_yos_lvl_unit` twice (the second should be `minpen_wage_lvl_unit`).
9. **`accrual_rate` (accrual sheet) is loaded and assigned but never used** in the
   replacement rate (1809 comment).
10. **Rates are in mixed units.** Contribution rates, α and revalorisation coefficients,
    wage growth and CPI are in percent or shares-of-percent; accrual, discount rate, DC
    return, survivor shares are fractions. Nothing checks this.

**Fragile code**

11. No `version` statement; depends on StataNow 19.5 defaults (RNG, sort).
12. `summarize year` after the variable was renamed `year_merge` (651, 679): works only
    through variable-name abbreviation.
13. The maximum pension is "no cap" because the cell holds the text `.`, which imports as
    a string column, gives a missing local and makes `min(x, .)` return x.
14. Loop macros reused for a different sheet: `dc_minpen_yrs` for the maximum pension
    (1008), `db_policy_yrs` for the accrual sheet (1382). The accrual and policy sheets
    must therefore have compatible years; the master copy also overwrote
    `db_policy_max_year` here (fixed in the MOZ copy, 1379).
15. `local wage_adjustment` (header: factor on base-year wages) is reused inside the loop
    for the yearly aggregate rescaling (2948).
16. `local turnover_target = turnover_target` (1891) takes the first row.
17. Thresholds after the last sheet year: DB bracket scale moves when `yr >= max year`
    (3731), DC scales when `yr > max year` (3252–3254). Deliberate (next year's reference
    wage) but easy to break.
18. Starting values of new affiliates (`los = loa = spell = dens = 6`, 2336–2339) are
    overwritten in Stage 5 and have no effect; they look like parameters.
19. `max_reliable_age = 60` ("set it to the early retirement age") and
    `retmodel_min_age/max_age = 60/65` are tied by hand to the Mexican ages; Mozambique
    now retires at 65.
20. `samplesize = 1` in the header is silently replaced by the value implied by the
    weights (10 for the 10% file).
21. `label define decile_LAB 99 "Total"` without `modify` (5224) fails if the label is
    already in memory.
22. Call to script 1b with 13 positional arguments (5369).
23. `cd` is used for every read; mixed `\` and `/`; one absolute path (264).
24. `pause on` with no `pause`; a commented-out `*} // end quietly` (5327); debug
    `display` lines with the wrong macro name (970, 1351) print blanks.
25. The DC workbook must exist and be read even when there is no DC scheme (Mozambique
    uses the Mexican workbook with zero rates).
26. Disability (status 3) is declared everywhere but not implemented.

**Input pipeline (outside the scope, but it affects the baseline)**

27. Step 10 rewrites the synthetic affiliate files in place (adds `job_cat`).
28. Pre-processing scripts 03, 04, 05, 07, 08 in `Mozambique/` still say
    `country = "MEX"`; how the MOZ defaults were produced is not recorded in one place.
29. `Defaults/transitions` has Mexican models only: switching Mozambique to labour-market
    mode 1 or retirement rule 2 fails with "file not found".
30. The script as it stands (12 Nov 15:32) and `db_parameters_MOZ.xlsx` (15:24) are newer
    than the last recorded run (12 Nov 11:15): the current version had not been run before
    this baseline.

## 10. Charts script (1b)

Reads the four in-year CSVs, `Financing.csv`, `chart_stock/newret/exits/prices.dta`, the
GDP, wage-growth and population files; writes `NN_name.png/.gph/.xlsx` for charts 01–39.
Hard-coded there: the palette, the default real GDP growth (2), default payments a year
(12), default retirement age for population groups (65), chart sizes. It contains no
pension rules. It is not exercised by the golden baseline (charts are off).
