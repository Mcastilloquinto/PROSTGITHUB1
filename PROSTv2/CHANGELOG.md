# Changelog

There is no git repository (decision of 16 Nov 2026). Every completed step is recorded
here; a dated zip of the code is saved in `_snapshots/` at each checkpoint.

## Phase 1 — Building-block library, rule specs and modular engine

### 2026-11-16 — Step 1a/1b: block library, spec format, bridge prototype (⏸ checkpoint 1)
- Decisions recorded in `docs/open_questions.md` (scenario file separate from rules;
  one unit convention; no DC block when there is no DC plan; rule choices become
  parameters where they stay understandable).
- Installed Python packages `pyyaml` 6.0.3 and `jsonschema` 4.26.0 (user request).
- `docs/block_library.md`: 19 block types plus links and the custom escape hatch, with
  parameters, types, units, required/optional and whether the current engine computes
  them (E) or they are new (N).
- `schema/rules.schema.json`, `schema/scenario.schema.json` (JSON Schema 2020-12).
- Example: `rules/MOZ/rules.yaml` and `scenarios/MOZ/baseline.yaml` (Mozambique, values of
  the frozen workbook and engine header).
- `tools/prost_rules.py`: `validate` (schema + cross-checks, readable errors, list of
  TODO sources) and `compile` (YAML → long-format CSV in `build/params/`). Prototype: the
  table is a generic flattening; the mapping to engine modules comes in 1c/1d.
- The engine is unchanged. No golden file was touched.

### 2026-11-16 — Step 1c: full rule specs and the compiler to engine tables
- `rules/MEX/rules.yaml` (two schemes, `imss_db` and `imss_dc`, and the option right) and
  `scenarios/MEX/baseline.yaml`; `rules/MOZ/rules.yaml` and `scenarios/MOZ/baseline.yaml`
  completed. The Mexican spec was first written from the frozen workbooks by
  `tools/one_off/make_mex_spec_from_workbook.py` (audit trail; not to be rerun).
- `tools/engine_tables.py`: compiles a validated spec + scenario into the parameter tables
  the engine reads (`build/params/<scenario>/`: `settings.csv`, 8 DB tables, 10 DC tables).
  Rates are converted from fractions to the engine's percent with exact decimal
  arithmetic. Anything the engine cannot compute yet stops the compile with a message.
- `tests/test_compiled_vs_workbook.py`: 1,179 workbook cells compared with the compiled
  tables; all equal except the deliberate differences it lists (neutral DC tables for
  Mozambique, "no ceiling" written as blank, the reported-only `accrual_rate`, defaults
  for absent wage bands).
- Found: the two Mexican workbooks disagree on UMA for 2025 and 2026 (no effect on
  results; open question C16).

### 2026-11-16 — Step 1d: modular engine
- `run_model.do` (entry point) + 47 module files in `engine/` (`load/`, `setup/`, `sim/`,
  `blocks/`, `pens/`, `report/`, `programs/`), each with a header (purpose, inputs,
  outputs, origin). Code copied verbatim from the frozen script by
  `tools/one_off/split_legacy_engine.py` (audit trail; not to be rerun).
- Changed lines only: the header parameter block is replaced by `engine/load/load_scenario.do`
  (reads `settings.csv`); 18 `import excel` of the workbooks became `import delimited` of
  the compiled tables; three hard-wired sub-folders now come from the scenario.
- The engine no longer reads `db_parameters_*.xlsx` / `dc_parameters_*.xlsx` and contains
  no parameter block.
- `tools/run_scenario.ps1`: compile + run one scenario in batch mode.
- `tests/golden/compare_runs.py`: `--ignore-cols`; fixed a false difference on text
  columns with missing values.

### 2026-11-16 — Step 1e: comparison with the golden baselines
- **Mozambique: identical.** The four yearly reporting tables and the financing report
  are byte-identical; the pension-level and final-year affiliate files are identical in
  every column except 19 DC-only columns (`dc_*`, `avg_dc_covered_wage`). Cause: the
  legacy run read the Mexican DC workbook with zero rates, so those columns held Mexican
  placeholder values (e.g. a 2,622-peso guaranteed pension); the spec has no DC scheme
  and the columns now hold neutral values. No Mozambican result uses them.
- **Mexico: identical in every file and every column** (final-year affiliates 508,215
  rows × 186 columns, pensions 1,179,962 rows × 76 columns, all yearly tables and the
  pension CSV byte for byte). A first Mexico run was interrupted from outside at
  projection year 2091 (a Stata `--Break--`, not a model error) and was rerun.
- Reports: `build/runs/MOZ_golden_vs_golden.md`, `build/runs/MEX_golden_vs_golden.md`.
- Snapshot: `_snapshots/2026-11-16_checkpoint1e.zip`.

### 2026-11-17 — Step 1f: engine constants in one file (answer to E3)
- `engine/constants.do`: days per month for daily units, probability floor and ceiling, density
  and annuity floors, redraw limits, the search settings of the employment-rate multiplier,
  age-group width, histogram sample. The modules and the Mata functions use the names
  (`tools/one_off/move_constants.py`). Codes shared with the data and the charts script stay
  literal and are listed in the file.
- Regression: Mozambique identical to the golden. Mexico: see step 1i.

### 2026-11-17 — Finding: an input of the Mozambique golden was replaced
- `Mozambique/Input/Defaults/retirement/retirement_rates_MOZ.csv` (16 Nov, 15:43) and
  `db_parameters_MOZ.xlsx` changed after the golden run (detected with the checksums of
  `tests/golden/MANIFEST.md`). Reading the table in place gives different results from 2025.
- `tests/golden/MOZ_golden.yaml` and `tests/golden/MEX_golden.yaml`: the scenarios of the
  regression test. The Mozambique one reads `retirement_rates_MOZ_before_20261116.csv`
  (checksum equal to the manifest). `scenarios/MOZ/baseline.yaml` is now named `MOZ_baseline`
  and keeps reading the current table.
- `tests/test_compiled_vs_workbook.py` reads `db_parameters_MOZ_before_20261116.xlsx`. PASS.
- `tests/run_staged.ps1`: runs a scenario from a frozen copy of the engine in the background.
- Open questions F4 and F5.

### 2026-11-17 — Step 1g: modules are Stata programs (answer to E1)
- Each module file defines one program `prost_<file name>` (51; `prost_survivors_active` for
  `survivors_of_active_members.do`); the 22 modules of the yearly loops take the year as argument.
  `run_model.do` defines the programs once and calls them in the legacy order.
- Shared state is in global macros (480 names and name patterns), names private to a module stay
  local (174). Rule: local only if the name is used in one module and every use follows an
  assignment certain to have run in the same call. Record: `docs/conversion_to_programs.md`;
  tool: `tools/one_off/includes_to_programs.py` (audit trail).
- `engine/programs/prost_tempfile.do`: temporary files that live for the whole run (Stata deletes
  a `tempfile` when the program that declared it ends).
- `run_model.do` drops all global macros at the start of a run.
- The include version is kept in `_snapshots/2026-11-17_engine_include_version.zip`.
- Regression: Mozambique identical to the golden. Mexico: see step 1i.

### 2026-11-17 — Step 1h: rule choices switchable (answer to E2)
- Engine (`tools/one_off/rule_switches.py`) and compiler (`rule_switches_compiler.py`):
  - growth of each threshold after its last dated value by `fixed`, `prices`, `wages` or
    `minimum_pension_index` (program `prost_grow`): DB covered-wage floor and ceiling, minimum
    pension and its supplements, maximum pension, wage bands; the same for the DC scheme (no
    minimum-pension index there) and its contribution tiers. Bands and tiers are independent.
  - `adjustments.late`: `none` or `linear` (`increment_per_year`, `max_years`), applied after
    the maximum rate and the early reduction.
  - `survivors.starts` (year of death or year after, for pensioners and for active members) and
    `survivors.active_member_condition` (`min_service` or `none`).
  - `minimum_pension.top_up_paid_by`: `government` or `scheme` (only a government top-up is
    reported as a subsidy).
  - `funded_dc.payout.type`: `annuity` or `lump_sum`.
- Defaults when a key is absent: floor/ceiling, supplements and maximum pension `fixed`; DB
  minimum pension `minimum_pension_index`; DC minimum pension, bands and tiers `wages`.
  `rules/MEX/rules.yaml` gained `supplements_after_last_step: wages` (DC minimum pension) to
  keep today's behaviour. Setting `index_thresholds` is replaced by `grow_db_bands` and
  `grow_dc_tiers`.
- Still stopped by the compiler: `programmed_withdrawal`, `actuarial` early and late adjustments
  (open questions F1, F2).
- Changed on a path neither country uses: the wage of the DB minimum-pension wage steps grows by
  the rule of the minimum pension (F7).
- Regression: Mozambique identical to the golden. Mexico: see step 1i.
- Smoke test of the alternatives (`tests/switches/make_alternatives.py`, 8-year Mozambique and
  6-year Mexico runs with every switch flipped): all run; results move in the expected direction.
  This is not a check of the formulas; the unit tests of Phase 3 are.

### 2026-11-17 — Step 1i: Mexico checks of steps 1f–1h (1% sample, 2025–2104)
- Step 1f (constants): identical to the golden in every file and column.
- Step 1g (programs): identical to the golden in every file and column.
- Step 1h (switches): identical to the golden in every file and column.
- Reports: `build/stage/e3|e1|e2/MEX_vs_golden.md`. The 1% run was not repeated after step 1j;
  the 0.1% run is identical before and after it.

### 2026-11-17 — Step 1k: Mexico 0.1% golden (user decision)
- `tests/golden/MEX_golden01.yaml`, outputs `tests/golden/MEX01/`, inputs
  `tests/golden/inputs/MEX/` built by `tests/golden/make_MEX_0p1pct_inputs.do` (a seeded 10% of
  the rows of the 1% files, weights x 10). Checksums in `tests/golden/MANIFEST.md`.
- The 1% golden stays as the long check that links the engine to the legacy script.
- Kept for future diffs: `legacy/1 - PROSTv2 - Build projection database - MOZ (folded in
  2026-11-17).do`, the script version whose changes are in the engine.
- Snapshot: `_snapshots/2026-11-17_checkpoint1j.zip`.

### 2026-11-17 — Step 1j: changes of the working Mozambique script folded in (user request)
- Source: diff of `legacy/1 - PROSTv2 - Build projection database - MOZ.do` (frozen 16 Nov)
  against `Mozambique/1 - PROSTv2 - Build projection database - MOZ.do` of 16 Nov 16:27
  (158 lines added, 28 removed). Tool: `tools/one_off/fold_moz_changes_20261117.py`.
- Engine:
  - one macro-assumptions file (`macro.macro_file`: cpi, real_wage_growth, gdp_real_growth,
    gdp_lcu_billions, anchor); nominal wage growth is compounded by the engine; GDP levels are
    checked and filled; the run saves `1_PROSTv2-<name>-Macro-assumptions.csv`;
    `macro.gdp_shares` switches the GDP shares. The two-file form (`wage_growth_file`,
    `gdp_file`) is kept and is what Mexico and the goldens use (`schema/scenario.schema.json`:
    one form or the other).
  - closed workforce: rules `wap_share` and `pop_growth_mult` (priority target_headcount >
    wap_share > replacement_ratio > pop_growth_mult > workforce_growth) and a log line a year.
  - wage decile at retirement: rank-based when fewer than 10 people retire in a year (F6 closed).
  - the charts script receives the saved macro file.
  - Already in the frozen copy, so no engine change: job categories, the retirement-rate key fix.
- Rules and scenario: `rules/MOZ/rules.yaml` now has retirement age 65 from 2024 and the job
  categories from 2025 (it equals the current `db_parameters_MOZ.xlsx` cell for cell);
  `scenarios/MOZ/baseline.yaml` reads `macro_assumptions_MOZ.csv`.
- The goldens keep their own frozen rules: `tests/golden/rules_MOZ_golden.yaml`,
  `rules_MEX_golden.yaml` (F5 closed).
- **Check against the working script** (`tests/reference/build_reference_MOZ.py` builds a run of
  the current script with only the output folder, name and charts changed): the new engine on
  `scenarios/MOZ/baseline.yaml` gives **identical** files (10%, 2025–2100; 94,453 affiliates,
  326,823 pensions, yearly tables, financing and macro file byte for byte; DC-only columns left
  out). Report: `build/stage/fold/MOZ_baseline_vs_reference.md`.
- Regression after the fold-in: Mozambique golden identical.
- Not folded in: the Python charts script `1c - PROSTv2 - MOZ charts from run outputs.py` and
  pre-processing step 10 stay in `Mozambique/` (outside the scope agreed on 16 Nov).

### 2026-11-17 — Step 1l: golden inputs inside the project; lump-sum fix (user decisions)
- `tests/golden/freeze_inputs.py` copied every input of the Mozambique golden and of the Mexico
  0.1% golden into `tests/golden/inputs/MOZ` and `inputs/MEX` (6 MB) and pointed the two
  scenarios at them. The regression test no longer reads `Mozambique/Input` (F4 closed). The
  Mexico 1% golden still reads its inputs in place.
- **B1 fixed** (approved): the DB lump sum used the employee rate in percent and was 100 times
  too large (`engine/blocks/top_up_and_lump_sum.do`). The lump sum is off in both countries.
- Regression: Mozambique golden identical; Mexico 0.1% golden identical.
- Experiment for F10 (`tests/reference/make_macro_MEX.py`): Mexico on a single macro file, with
  real wage growth derived so that nominal wage growth is unchanged. **Not identical**: the
  numbers of pensions are the same, amounts differ (average pension −0.16% in 2050, subsidy
  +0.07%). Cause: the two-file form defines real wage growth as wage growth − cpi, the macro
  file as the compounded rate, and Mexico's minimum-pension index uses real wage growth. The
  two-file form therefore stays until the user decides (F10).

## Phase 2 — Knowledge layer

### 2026-11-17 — Step 2: documents
- `CLAUDE.md` (root): rules, layout, commands, how the engine is written, Stata traps, how to
  make a change, known limits.
- `docs/methodology.md`: what the model computes, block by block, with the formulas in the code.
- `docs/adding_a_country.md`: data, rules, scenario, first run, checks, new blocks, golden.
- `docs/variable_dictionary.md` and `.csv`, built by `tools/build_variable_dictionary.py` from
  the code, the golden outputs and the hand-written `docs/variable_notes.csv`: 316 variables,
  269 in the outputs, 61 still marked `TODO: describe` (the script never invents a meaning).
- Snapshot: `_snapshots/2026-11-17_checkpoint2.zip`.

## Changes that alter results (approved by the user on 17 Nov 2026)

Each change was run on both goldens on its own, so its effect is known. Reports: `build/stage/<tag>/`.

| Step | Change | Mozambique golden | Mexico 0.1% golden |
|---|---|---|---|
| A3 (`a3`) | No funded DC scheme: no DC table is compiled, the DC programs are skipped (`has_dc`; `engine/blocks/no_dc.do`). `prost_no_dc` keeps the months-contributed count and the ordering of rows by person that lived in the DC program. | identical | identical |
| B7 (`b78`) | DB minimum-pension steps tested as "positive and not missing", like the DC ones. | identical | identical |
| B8 (`b8`) | Every money column of the minimum- and maximum-pension tables has a unit column; the engine converts with it (`prost_to_currency`); a missing unit stops the run. Amounts no longer have to be in the currency. | identical | identical |
| B5 (`b5`) | `start_year` of base-year affiliates = base year − years of affiliation (was 0). | identical (the column is not in the regular outputs) | identical |
| B6 (`b6`) | Wage decile at retirement weighted (`xtile [aweight = weight]`; weighted rank below 10 retirees). | identical | identical |
| B2 (`b2`) | New affiliates get ids above every id ever used (`id_max`). | identical (no id was reused) | only `id` and `affiliate_id` differ: 1,652 duplicate ids among projected pensions before, 0 after |
| F10 (`f10`) | One macro-assumptions file for every country (`macro.macro_file`); the two-file form is removed from the engine, compiler and schema; `tools/make_macro_file.py` converts old files. Real wage growth is the compounded rate. | wages and pensions differ by rounding (1e-7); GDP shares now run to 2100 | same numbers of pensions; average pension −0.004% (2025), −0.16% (2050); top-up subsidy +0.05% to +0.07% |
| A1 | DC asset fee, flat fee and annuity discount rate moved from the rule spec to `finance.<scheme>` of the scenario. | — | compiled table byte-identical |

Also: the last literal age-group widths now use `age_group_width`; `tests/switches/make_alternatives.py` starts from the frozen golden rules; `scenarios/MEX/baseline.yaml` is named `MEX_baseline`.

### 2026-11-17 — New goldens
- `tests/golden/update_golden.py` is the only way a golden changes (checks the run, shows the
  differences, copies, logs checksums in `tests/golden/GOLDEN_LOG.md`).
- New Mozambique golden (10%, 2025–2100) and Mexico 0.1% golden (2025–2104) from the runs of step
  F10. The first Mozambique golden (identical to the legacy script) is kept in
  `tests/golden/archive/MOZ_legacy_equivalent`; the Mexico 1% golden in `tests/golden/MEX` is now
  an archive, not a test (G2 in the open questions).
- Confirmation on the final code: Mozambique golden identical (no column left out any more),
  Mexico 0.1% golden identical, and the engine on `scenarios/MOZ/baseline.yaml` still identical to
  the run of the working Mozambique script.
- Smoke test of the switches rerun on the final code: both alternative runs complete.
- `docs/open_questions.md` rewritten: what is still open, and what was closed and how.

## Phase 3 — Test layer

### 2026-11-17 — Step 3: tests and the one-command runner
- `tests/run_all.ps1`: runs every test group and exits with 1 if any fails (`-SkipRegression`
  leaves out the two model runs and says so in the summary).
- `tests/unit/`: 115 checks in 12 files, one per block (eligibility, accrual and adjustments,
  minimum pension, maximum pension, DB pension, pension next year, reference wage, top-up and
  lump sums, threshold growth, unit conversion, survivors, funded DC). Each case is a stylised
  person with the arithmetic in the comments. The harness tests itself first (a wrong value must
  be counted as a failure).
- `tests/test_schema.py`: 8 valid files must be accepted; 19 deliberately broken specs and
  scenarios must be rejected with a message naming the problem.
- Regression: both goldens are run and compared at **zero tolerance** (documented in the runner
  and in `CLAUDE.md`); goldens change only through `tests/golden/update_golden.py`.
- `tests/benchmarks/benchmarks.yaml` and `tests/test_benchmarks.py`: 13 checks of the model
  against external figures; every target is `TODO`, so they report the model's value and cannot
  fail yet.
- `CLAUDE.md`: "run all tests" is `powershell -File tests\run_all.ps1`, required before a change
  is called done.
- Full run on the final code: schema PASS, migration PASS, unit PASS, regression PASS (both
  goldens identical, 545 s), benchmarks PASS (no targets). Exit code 0.
- Checked that the runner fails: with one benchmark target set to a wrong value it printed
  `benchmarks FAIL` and returned exit code 1; restored afterwards.
- Not unit-tested (regression only): labour market and wages, the retirement decision, new
  affiliates, indexation in payment, reporting; of the rule switches, the survivor start dates
  and the top-up payer (smoke test only).
- Snapshot: `_snapshots/2026-11-17_checkpoint3.zip`.

### 2026-11-17 — Build folder cleaned (user request)
- `build/` (16 GB of test runs) was emptied. The comparison reports this changelog refers to as
  `build/stage/<tag>/...md`, `build/runs/...md` and `build/tests/...` were first copied to
  `docs/regression_reports_2026-11-17/` (file names start with the tag, e.g. `f10__MOZ_f10_vs_b2.md`).
- Left behind: two small prototype files in `build/params` (`MOZ_golden_rules.csv`,
  `MOZ_golden_scenario.csv`) that another process holds open. They are not used.
- Everything in `build/` is regenerated by compiling and running; `tests\run_all.ps1` rebuilds
  what it needs.

## Mexican survivor benefits (plan approved 17 Nov 2026)

Source: IMSS, actuarial valuation of the Invalidity and Life Insurance at 31 Dec 2022
(`MEX\_IMSS Documents\va-siv-2022.pdf`), and the user's notes on articles 150, 151 and 302 of the law.
Plan: four stages (0 restructure; 1 Ley 73; 2 Ley 97 deaths in service; 3 survivor cover in the
DC annuity). Decisions: survivors are a block of the DB scheme and of the DC scheme; no remarriage
rule and no final orphan payment; family structure by simple settings; the family ceiling is 100%;
the rules follow the deceased's scheme.

### 2026-11-17 — Stage 0: survivors as a list of beneficiary classes (no change in results)
- `schema/rules.schema.json`, `tools/engine_tables.py`: the `survivors` block has `classes`
  (spouse, child, parent) with their own shares, `family_share`, `family_cap`, `base`, and an
  `active_member_condition` that can be the scheme's minimum service, none, or an own duration.
  The old form is rejected. `rules/MOZ/rules.yaml` and the golden copy rewritten in the new form
  (same values; compiled survivor table unchanged in its existing columns).
- `engine/programs/prost_survivors.do`: two more family types, children alone and parents alone,
  with weights from the scenario (`orphan_only_share`, `parents_only_rate`, `parents_per_family`,
  `parent_age_gap`); with these at 0 it is the earlier program.
- `tests/test_compiled_vs_workbook.py` compiles the golden scenarios itself (it had relied on files
  left in `build/`, which failed after the clean-up) and uses the Mexico 0.1% scenario.
- Full test run: all groups pass; both goldens identical.

### 2026-11-17 — Stage 1: Ley 73 survivors for Mexico (working spec; the golden is NOT re-based yet)
- `rules/MEX/rules.yaml`, scheme `imss_db`: widow(er) 90%, each child 20% (30% without a parent),
  parents 20% each when alone, ceiling 100%, children to 16 (students to 25), base = pension in
  payment or accrued, 150 weeks of service.
- Conservation of rights (art. 182 of the 1973 law, art. 150 of the 1997 law) and restoration on
  return (art. 151), from the user: `active_member_condition.insured_within` and
  `restored_after_return`. The engine tracks the months since the last contribution
  (`surv_idle_months`, started from the base file's run of months not worked, which the set-up
  used to discard) and the new contributions still needed after a long absence
  (`surv_wait_months`). A log line a year gives the deaths, those contributing and those covered.
- `scenarios/MEX/baseline.yaml`: family settings from table V.8 of the valuation
  (`tools/calibrate_survivor_settings_MEX.py`, `docs/mexico_survivor_calibration.md`): 0.67
  spouses, 0.94 orphans and 0.20 parents per death in service. Separate settings for the deaths
  of pensioners (`survivor_behaviour.pensioner_deaths`: a spouse only, 0.71, no source yet).
- Survivors of a pensioner are created for the DB scheme only (`pension_class != 2`).
- Tests: 22 new unit checks of the family types (137 in all), 4 new schema checks (31 in all).
- Evaluation run (`tests/reference/compare_survivors_MEX.py`, 0.1% sample): see
  `docs/open_questions.md` section H for the results and what is not yet plausible.
- Not done: stages 2 and 3; re-basing the Mexico golden (needs the user's approval).

### 2026-11-17 — Stage 1, continued: user's answers on the first results
- **Spouse returns to the full share** when the children's pensions end (`prost_survivors` records
  `surv_full_year` and `surv_full_factor` on a spouse whose share was reduced; `prost_update_stock`
  applies the factor once). Only for families of several records; Mozambique unchanged.
- **Family settings by age of the deceased** (`survivor_behaviour.older_deaths`): for Mexico, from
  age 50, a spouse or parents and no children under 16 (parents: those aged 72 and over in table
  V.8, 0.0271 per death). The engine builds the survivors of the two age groups separately.
- **Spouse rate for the deaths of old-age pensioners: 0.43** (was 0.71, assumed), from the stocks
  in the client's aggregated data (`MEX\1 Input from client - aggregated data.xlsx`, read through
  the open Excel session, values only): widow(er) pensions that end in a year per death of a DB
  old-age pensioner. The workbook has stocks, not new pensions.
- **`spell_length` confirmed** as the run of months not worked for people not contributing
  (`Generic\01 - Pre-processing - Generate baseyear dataset.do`).
- **Labour-market issue documented with numbers** (open question H1): the share of affiliates
  contributing in a year goes from 38% in the base file to 62% in the projection, and from 10% to
  65% among those aged 60 and over.
- Tests: 154 unit checks (new: `test_update_stock.do`, spouse step-up in `test_survivors.do`).
- Evaluation run: `docs/open_questions.md`, section H. Golden not re-based.

## Albania (plan approved 18 Nov 2026)

Plan: rules in seven stages (1 data; 2 rules with no engine change plus the two-part formula, the
career-average wage, month-stepped retirement ages and one early-retirement rule set
`early_routes`; 3 synthetic base year, transitions, wages and a first run; 4 contributor
categories and the rural subsidy; 6 supplementary schemes and compensations; 7 golden).
Decisions of 18 Nov 2026: base year 2022; supplementary schemes last; disability and the social
pension left out for now (disability pensions in payment stay in the stock); survivor rules as
given (spouse 50% from 55 for a widow and 60 for a widower, or while caring for a child under 8;
one orphan 50%, two or more 25% each up to 50%; other dependants 25%); pre-processing code in
`Albania\Code`, model inputs in `Albania\Inputs`, results in `Albania\Outputs`; the affiliates who
do not contribute are imputed from the pensioners' contribution histories and the number of
contributors (approach still to be discussed).

### 2026-11-18 — Stage 1, part 1: cleaning and contribution histories
- No engine, rule or test file changed. New: `docs/albania_data.md`.
- `Albania\Code\00 - ALB - Convert workbooks to csv.py`: csv copies of the SII workbooks.
- `Albania\Code\00000 - ALB - Clean and combine contributor Data.do`: 681,747 persons (588,839
  employees, 67,284 urban self-employed, 25,624 rural self-employed); a year of their
  contributions is 98% of the reported revenue of 2022.
- `Albania\Code\00001 - ALB - Clean pensioner Data.do`: 677,917 pensions in the model's layout
  (old age 573,878; disability 64,584; survivors 39,455), with compensations and supplementary
  pensions in their own columns; repairs flagged, no record dropped.
- `Albania\Code\00002 - ALB - Build contribution histories.do`: 5,204,471 person-years for 216,574
  old-age pensioners (awards of 2016–2022).
- Finding: `Contributors.csv` is one month (June 2022), not a panel; the pensioner histories are the
  only longitudinal data. Among future pensioners, 40 to 60% do not contribute in a given year
  after age 40.
- Not done yet in stage 1: macro-economic and demographic inputs (step C12).

### 2026-11-18 — Open questions for Albania
- New `docs/open_questions_albania.md`: data (AD1–AD13), inactive affiliates (AI1–AI6), rules
  (AR1–AR17), model and scope (AM1–AM7), the decisions closed on 18 Nov, and the method for the
  number of inactive affiliates. `docs/open_questions.md` points to it.
- First estimate of the inactive affiliates who will retire, near retirement only (not in any model
  file): about 107,000 men aged 55–64 and 92,000 women aged 51–60, or 1.4 per June contributor of
  those ages. The base-year imputation itself is step C3 and is not done.

### 2026-11-18 — Albania: the user's answers to the open questions
- `docs/open_questions_albania.md` rewritten: 11 points still open (AD2, AD5, AD11, AR1, AR12 and
  six new ones, AN1–AN6); the rest closed with the outcome and its source. The two SII aggregate
  workbooks are the source of truth for the rules and the control totals.
- Changes to the plan: a minimum pension equal to the social pension (AR7); no ceiling on new
  pensions; survivor shares with a ceiling of 50% for the children and 100% for the family, a file
  row being a family; an early route for mothers with many children (55, 30 years, no reduction);
  supplementary schemes left out (A9 not built); a dated list of decided indexation rates, to be
  added in stage 2 (the engine has weights only).
- `Albania\Code\00000 - ALB - Clean and combine contributor Data.do`: the 1,373 zero-wage jobs
  that carry a contribution get an inferred wage (new flag `wage_inferred`). All carry exactly ALL
  3,200, the lowland rural payment, so: minimum wage, category rural lowland, subsidy 4,160. Rerun:
  664,509 persons with a wage in June (was 663,163); rural lowland 19,953 (was 18,604); 17,238
  persons with no wage and no contribution stay as affiliates not contributing; contributions of
  the year 101,052 million (98% of reported revenue). `docs/albania_data.md` updated.
- Not rerun: the engine tests (no engine, rule or test file changed). No snapshot zip yet for the
  Albanian steps.

### 2026-11-18 — Stage 1, part 2: macro-economic and demographic inputs (C12)
- New `Albania\Code\00003 - ALB - Build macro and demographic inputs.py`. It writes, in the layouts
  of the Mozambican files: `Inputs\Defaults\population\population_ALB.csv`,
  `Inputs\Defaults\mortality\mortality_ALB.csv`,
  `Inputs\Defaults\life-expectancy\life_expectancy_ALB.csv` (all 2022–2080, ages 0–100, by sex) and
  `Inputs\macro_assumptions_ALB.csv` (2019–2080); checks in
  `Outputs\ALB_macro_demographic_checks.csv`.
- Source: the PROST 15 baseline of 1 March 2025 (decision AM7). Population and life expectancy are
  its results, mortality and the macro series its inputs; 2019–2021 come from the IMF extract in
  the workbook and the SII average contributory wage.
- Checks: population 2.405 million in 2022, 1.145 million in 2080; life expectancy at 65
  recomputed from the mortality file equals the PROST 15 figure (17.0 men, 18.9 women).
- New open points AN7–AN9: the wage growth and 2022 inflation of PROST 15, the 2080 end of the
  series, INSTAT net migration against the UN series. Stage 1 is complete.
- No engine, rule or test file changed; the files are not yet read by any scenario (stage 3).
- Snapshot: `_snapshots/2026-11-18_albania_stage1.zip` (PROSTv2 files below 2 MB and the four
  scripts of `Albania\Code`).

### 2026-11-18 — C12 redone: defaults first, PROST 15 second (user decision)
- `Albania\Code\00003 - ALB - Build macro and demographic inputs.py` rewritten. Population,
  mortality, life expectancy, inflation and GDP now come from `Generic\Input\Defaults` (read
  only); real wage growth stays that of PROST 15 (to be revisited), as does real GDP growth for
  2032-2080; later years hold the last value. Life expectancy of 2022-2023 is derived from the
  observed mortality rates. The four files in `Albania\Inputs` were replaced: population 2022-2101,
  mortality and life expectancy 2022-2100, macro 2019-2100.
- Finding recorded as AN9: the default (UN) population is 2.83 million in 2022 against 2.40
  million in the 2023 census used by PROST 15 (18% higher; 39% higher by 2080).
- AN8 (horizon 2080) closed; AN10 new (long-run inflation 3.0% against 2.0% in PROST 15).

### 2026-11-18 — Albania stage 2, step 1: early retirement as a list of routes (A4)
- New block `eligibility.early_routes` (+ `eligibility.groups`): each route has an age (or none), a
  service (or the scheme's minimum only), a reduction per year or month, and the people it is open
  to. A member may retire early when any route is met; the lowest reduction of the routes met applies.
- The older keys `early_age` and `early_with_service` stay valid: the compiler turns them into
  routes. The category key `early_before_normal_only_with_service` is accepted and has no effect
  (it describes what the engine does for a category with a higher normal age).
- Compiler (`tools/engine_tables.py`): new table `db_early_routes`; the columns `retage_early_*` and
  `early_service_years` of `db_policy` are now summaries of the routes. Every other compiled table
  of both golden scenarios is unchanged (compared file by file).
- Engine: new `engine/blocks/early_routes.do`; `eligibility_db`, `expected_benefit_next_year` and
  `age_and_eligibility_gaps` test the routes instead of `db_retage_early_*` and
  `db_early_service_years`.
- Tests: full suite passed; both goldens identical (Mozambique 10%, Mexico 0.1%).

### 2026-11-18 — Albania stage 2, step 2: two-part pension, career average, ages in months (A1-A3)
- A1 `accrual.form: linear` (`rate_per_year`, `max_rate`), compiled as one band of the existing
  formula; `accrual.flat_component` (amount, growth rule, pro rata by service, `full_after`, `cap`).
  Engine: `engine/blocks/flat_component.do`; the flat part is added in `benefit_db`,
  `expected_benefit_next_year` and the accrued pension of active members who die.
- A2 `reference_wage.method: lifetime_average` (engine type 5): running average weighted by months
  of service, revalued each year by `valorization`.
- A3 A retirement age that is not a whole number switches on `db_fractional_ages`: each member gets
  a date of birth within the year (`age_frac`, one random draw per member) and `age + age_frac` is
  compared with the ages; late retirement is counted in whole years. Countries with whole ages draw
  nothing and run the same code as before.
- `indexation.decided_rates`: increases of pensions in payment already decided, by year (user
  request). Tables `db_flat_component`, `db_flat_service`, `db_index_decided`; settings
  `db_flat_on`, `grow_db_flat`, `db_fractional_ages`.
- New `rules/ALB/rules.yaml`: ages and insurance periods of the SII table 2022-2056, the two early
  routes, basic amount + 1% a year of the career-average wage, minimum pension = social pension,
  indexation to prices with 8.6% decided for 2023, survivor classes (what the engine can express
  today; see AN13). `tests/unit/ALB_rules_check.yaml` compiles it with stand-in data files.
- Tests added: `tests/unit/test_albania_formula.do` (pensions worked out by hand for 15, 25 and 40
  years, early, late, the minimum, ages in months, the career average), route cases in
  `test_eligibility_db.do`, four broken-spec cases in `tests/test_schema.py`.
- Documents: `docs/block_library.md` (3.3, 3.4, 3.5, 3.13, 3.15, 6); `docs/open_questions_albania.md`
  (AN11-AN15).
- Tests: full suite passed (schema 37 checks, migration identical, unit 199 checks, benchmarks
  without targets); both goldens identical. Snapshot: `_snapshots/2026-11-18_albania_stage2.zip`.
- Not done in stage 2: the survivor rules that need engine work (AN13); the group of mothers with
  many children on the affiliate file (AN14); no Albanian scenario can run before stage 3.

### 2026-11-18 — Albania: second round of answers (ceiling, basic amount, minimum pension, population)
User's answers: AR1, AR12, AN1, AN5, AN9, AN11, AN12, AN15 closed (`docs/open_questions_albania.md`, Part 2).
- **Population (AN9)**: `Albania\Code\00003 - ALB - Build macro and demographic inputs.py` now takes the
  census-based projection of PROST 15 (sheets PP_M, PP_F; 2.405 million in 2022) in place of the default
  UN series. 2081–2101: the 2080 value by age and sex moved by the change of the UN projection (AN18).
  Mortality, life expectancy and the macro file are unchanged. `population_ALB.csv` rewritten.
- **Contribution ceiling (AN15)**, `rules/ALB/rules.yaml`: dated floor (minimum wage) and ceiling 2022,
  2023, 2024, 2026; 2023 is the average of the twelve months (AN16); the minimum wage after 2022 is
  derived from the ceilings (AN16, to confirm). New key `contribution_base.ceiling_after_last_step`
  with the value `same_amount_as_floor` (schema, compiler setting `grow_db_covered_max`, program
  `prost_grow_covered_db` in `engine/blocks/threshold_indexation.do`).
- **Engine correction found on the way**: floor and ceiling were reloaded from the policy table up to
  its last year, which for Albania is 2056 (the retirement-age steps), so they would not have grown
  before 2057. They are now reloaded up to the last year for which the spec dates a floor or a ceiling
  (new setting `db_covered_max_year`, `engine/blocks/year_params_db.do`). No effect on Mozambique
  (no ceiling, floor 0, rule fixed) or Mexico (policy table of one year): goldens identical.
- **Basic amount not capped (AR1)**: `flat_component.cap: null`. 40 years in 2022: 9,120, not 8,588.
- **Minimum pension before the early reduction (AN5)**: new key `minimum_pension.applied`
  (`last` by default, `before_early_reduction` for Albania); setting `db_minpen_before_early`, read by
  `blocks/benefit_db.do`, `blocks/expected_benefit_next_year.do` and `blocks/top_up_and_lump_sum.do`.
  A late pension keeps the floor applied last (AN17).
- Tests: `tests/unit/test_albania_formula.do` (uncapped basic amount; minimum before and after the
  reduction), `tests/unit/test_grow.do` (floor and ceiling), `tests/test_schema.py` (two broken specs).
- Documents: `docs/open_questions_albania.md` (AN16–AN18 new), `docs/albania_data.md`,
  `docs/block_library.md` (3.1, 3.10).
- Full run of `tests\run_all.ps1`: ALL TESTS PASSED (schema 39, unit 209, migration identical, Mozambique and Mexico goldens identical, benchmarks without targets). Snapshot: `_snapshots/2026-11-18_albania_answers2.zip`.

### 2026-11-18 — Albania: AN16–AN18 closed; mortality and life expectancy from PROST 15
- User confirmed the minimum wages of AN16 and the floor after the late increase (AN17); no change to the spec.
- AN18: `Albania\Code\00003 - ALB - Build macro and demographic inputs.py` now writes the PROST 15 mortality
  rates (input workbook, sheet MortalityRates, 2022–2100) and life expectancy (Full_LE_M/F to 2080, extended
  to 2100 with the change of the life expectancy computed from those rates) in place of the default UN
  series. Life expectancy at 65 in 2050: 20.7 men / 21.9 women (UN 21.0 / 22.2). Input files only; no engine change.
- Documents: `docs/open_questions_albania.md`, `docs/albania_data.md`.

### 2026-11-18 — Albania stage 3: base-year files, behaviour and the first run
- User answers: AD2, AD5, AD11, AN2, AN6 closed; AN10 inflation from PROST 15 (00003 changed).
- New scripts in `Albania\Code`: `00004` base-year affiliates and affiliation rates (C3, C5); `00005`
  pensioners (C4); `00006` transition models (C6); `00007` life-cycle and entrant wages (C7); `00008`
  retirement rates by year and years from the normal age, with the mothers' route placed by age, and
  survivor parameters (C8, C10). Inputs in `Albania\Inputs`, checks in `Albania\Outputs`.
- `scenarios/ALB/baseline.yaml` (1%, 2023-2100); added to `tests/test_schema.py` with the three Mexican
  test scenarios (43 checks). No engine change.
- First runs: `build/stage/alb1` (mothers' rates on fixed keys: almost no mothers retired) and
  `build/stage/alb2` (fixed). Comparison `tools/one_off/compare_alb_run.py`; report
  `Albania\Outputs\ALB_first_run_vs_benchmarks.md`. Findings AN19-AN22 in `docs/open_questions_albania.md`:
  awards fall to about half of today's level (calibration needed), disability not awarded, spending of 2023
  above PROST 15, mothers' share a little high.
- Not done in stage 3: the survivor engine extensions (AN13); contributor categories are stage 4.
- Tests: schema 43, unit 209, migration identical (no engine change since the full run of the Mexican step, in which both goldens were identical). Snapshot: `_snapshots/2026-11-18_albania_stage3.zip` (code, specs, scenarios, documents, Albania\Code).

## Mexico: retirements at 75 (user question, 18 Nov 2026)

### 2026-11-18 — Three retirement fixes tested (no golden changed)
- Cause found: the retirement model is used with the age held at 65 for older ages, so eligible
  affiliates retire with a constant 6–7% a year to 74; 29.5% of the projected old-age pensions start at 75.
- New scenario key `retirement.claim_when_not_contributing` (schema; compiler setting `retire_if_inactive`;
  `engine/sim/retirement.do`): eligible affiliates with no months worked in the year claim at once. Default off.
- Test scenarios `scenarios/MEX/retirement_tests/MEX_ret_{A_curve,B_table,C_inactive}.yaml` (copies of
  the 0.1% golden scenario with one change each) and the rate table `retirement_rates_MEX_pensioner_db.csv`
  (hazards of Generic step 15). Runs in `build/stage/mexret_*`; comparison
  `tools/one_off/compare_mex_retirement_tests.py`. Results in `docs/open_questions.md`, section I.

### 2026-11-18 — Comparison with the PROST 1 model of Mexico (user request)
- `PROST 1 input and master files\MEX\I_Mexico_IMSS_Base_DB.xlsx` (read only): retirement age 65; the
  base-year stock of old-age pensioners by age implies 28% of awards at 60, 47% at 61-64, 2% at 75 or
  over, mean age 62.9. Fix B is the closest. Table in `docs/open_questions.md`, section I. No code change.

## Answers of 18 Nov 2026 (B3, B9/E5, C1, C3, G1-G3)

### 2026-11-18 — Open questions closed; Mexican files moved to World Bank\Mexico
- C3: `tools/engine_tables.py` derives `max_eligibility_age` from the rules' `eligibility.mandatory_age`;
  the scenario key is accepted only if equal (or when the rules have no mandatory age), else the compile
  stops. Removed from `scenarios/MOZ/baseline.yaml`, `scenarios/MEX/baseline.yaml` and the Mexican test
  scenarios. Goldens unchanged (75 = 75). New schema test.
- C1: `scenarios/MOZ/baseline.yaml` `wages.max_reliable_age` 65 (golden scenario keeps 60).
- G1: Mexican inputs copied into `World Bank\Mexico\Inputs` (from `Mozambique\Input`, untouched, and
  `PROSTv2\inputs\MEX`); `scenarios/MEX/` reads them and writes to `World Bank\Mexico\Outputs`.
  `tests/run_staged.ps1` has a new `-OutDir` option. Goldens keep their frozen inputs.
- B3, G3 confirmed; B9/E5 kept; G2: archive deleted after Phase 3 is accepted. `docs/open_questions.md` updated.

## Albania, fourth round (18 Nov 2026)

### 2026-11-18 — AN19 option (a), AN21, AN22; disability proposal
- Engine: optional factors on the monthly entry hazard by sex and age, before the employment anchor
  (`labour_market.entry_hazard_factors`; setting `entry_factor_data`; `engine/load/models_and_tables.do`,
  `engine/sim/labour_market_and_wages.do`). No file, no change: goldens unaffected.
- `Albania\Code\00009 - ALB - Entry hazard factors by age.py` (new) and the test variant
  `scenarios/ALB/an19_tests/ALB_an19a.yaml`. Run alb4 against alb3: almost no effect on awards; the run
  already contributes more at 45-54 than the histories. AN19 stays open with options (d) and (b).
- AN21: `rules/ALB/rules.yaml` decided rates: 2023 = 0, 2024 = 8.6% (user's spending series 2021-2024;
  source `user_2026_11_18_c`). Spending 2023: 139,168 million (actual 138,465); 2024: 155,097 (152,908).
- AN22: `00004` gives the mothers' group by year of birth: 2.3% to those born 1964 or before, falling
  10.7% a year of birth (cohort trend of the mothers' pensions). Mothers' route 0.5% of women's awards
  2023-2045. Route label and source updated.
- Runs alb3 (baseline) and alb4 (option a) written to `Albania\Outputs\runs` (`-OutDir`).
- AN20: `docs/disability_proposal.md` (one disability block for the three countries; stages D0-D3).
- `docs/albania_data.md`: two paths repaired (escape characters) and script 00009 listed.

## Mexican survivor benefits, stage 2 (started 18 Nov 2026)

### 2026-11-18 — Step 2a: Ley 97 rules written, switched off
- `rules/MEX/rules.yaml`, scheme `imss_dc`: survivors block (150 weeks, conservation and restoration,
  base = 35% of the revalued 500-week average wage with the guaranteed pension as floor, shares 90/20/30/20,
  family ceiling 100%), `enabled: false`.
- Schema: `survivors.base.for_active_member` may be `{share_of_reference_wage: {rate, weeks, revaluation}, minimum}`.
- Compiler: a DC survivors block switched on stops the compile (it was ignored before). New schema test.
- Plan of steps 2b-2e and questions H13-H15 in `docs/open_questions.md`, section H.
- Full test run after all changes of 18 Nov (fourth round): schema 46, unit 209, migration, regression
  (both goldens identical), benchmarks: all pass. Snapshot `_snapshots/2026-11-18_answers4_survivors2a.zip`.

## Fifth round of answers (19 Nov 2026)

### 2026-11-19 — Mothers' route from UN fertility; Mexican retirement against the raw file; H13-H15; disability answers
- AN22: new `Albania\Code\00010 - ALB - Cohort fertility from UN WPP.py` (completed fertility by year of
  birth, UN WPP 2024 medium variant, from `Generic\Input\Defaults\fertility`, read only). `00004` now
  sets the mothers' share for women born after 1964 by the cohort's chance of six or more children
  (binomial, n = 27 fitted on cohorts 1940-1960) instead of a trend in year of birth: 1.7% (born 1970),
  0.4% (1980), 0.27% (1990), 0.14% (2000 on). `Albania\Inputs` rebuilt (other variables unchanged).
- Mexico, section I: retirement ages in the raw 1973-law file (`BM_IMSS_PENS73_2020_V2.txt`, exact
  dates, awards 2015-2019): 51% at 60, mean 62.4. Compared with PROST 1, the golden, A, B and C in
  `docs/open_questions.md`; B's rate at 60 is understated by its approximate ages; suggestion B′.
- H13, H15 as suggested; H14: new rule key `survivors.excess_of_account` (`raise_pensions` by default,
  or `lump_sum`), schema and `rules/MEX/rules.yaml` (block still off).
- `docs/disability_proposal.md` revised: Mozambique (INPS) left out, since its base data have no
  disability pensions; no switch at the normal age and no recovery; disabled mortality as one number
  or a table; question 1 reworded.

### 2026-11-19 — Mexico retirement options; disability stage D1 (Albania) — partly done, paused by the user
- Mexico: `retirement.model_age_range.max` optional (no cap; compiler `NO_AGE_CAP`); `scenarios/MEX/baseline.yaml`
  uncapped. B′: `Mexico\Code\00001` (rates from the exact start dates, keyed by years from the normal age,
  ages 60-79) -> `Mexico\Inputs\Defaults\retirement\retirement_rates_MEX_pension_start_dates.csv`. Test runs
  `Mexico\Outputs\mexret_A_nocap`, `mexret_Bp_table` (0.1%); their comparison table is not written yet.
- Disability (DB schemes): rules schema block, scenario `disability_behaviour` (incidence file; mortality
  multiplier as a number or a table), compiler table `db_disability.csv` and `dis_*` settings (a DC block
  switched on stops the compile), engine `blocks/disability.do` (draw after the retirement step, amount,
  mortality of pension type 2), `retirees_to_pensioners` (status 3 -> pension type 2), base-year type 2 ->
  status 3 and survivors from type-2 deaths only when the block is on. `rules/ALB/rules.yaml`: Arts. 35-39/1
  as given by the user (source `user_2026_11_19`). `Albania\Code\00011` incidence (2,114 expected awards a
  year against 2,128). Unit test `test_disability.do` (12 checks). Run alb5: 2,100-3,900 awards a year, half
  or more of them reduced (to look into). Open: AN23 (net vs gross minimum wage), AN24 (disabled mortality).

### 2026-11-19 — Wage growth by a lifetime decile within sex and age (wage plan W0-W3)
- Critique checked on the Mexican base year: the median contributor of 20-21 is in system decile 4; 58% of
  those aged 54-56 are in a higher one; decile 4 at 54-56 earns 0.49 of the average, the median 55-year-old 0.61.
- `docs/wage_decile_plan.md`: plan, user decisions (Mexico from the longitudinal data, Mozambique and Albania
  from the base-year wages; system-wide deciles in reports; Mozambican scripts in `World Bank\Mozambique`;
  one engine rule for all countries anchored on the economy-wide wage growth).
- Engine: `wages.growth_method: lifetime_decile_steps` + `step_table` (schema, compiler `wage_growth_method`,
  `wage_step_data`); `engine/blocks/wage_steps.do` (lifetime decile in the base year, yearly step
  wage x (1 + economy-wide growth) x step, report decile); decile tables keyed by `${wdec_key}`; new
  affiliates' drawn decile is their lifetime decile. Default `lifecycle_model`: goldens unchanged.
- Step tables: `Mexico\Code\00002` (panel; decile fixed per person), `Mexico\Code\00003` (base-year wages,
  check), `Mozambique\11 - MOZ - Wage steps by lifetime decile (base-year wages).py` (new file),
  `Albania\Code\00012`. Working baselines of the three countries switched to the new rule.
- Runs mexwage1/2, mozwage0/1, alb5/6: the panel steps flatten Mexico's age profile (55-59 / 20-24 from 1.30
  to about 1.0); base-year steps keep or steepen it. Open: Mexico's steps (docs/wage_decile_plan.md, section 7);
  W1b (job entry and exit models on the lifetime decile) not done.
- Tests: unit `test_wage_steps.do` (12 checks), schema mutation (steps without a table). Full run: schema 50,
  unit 233, migration, regression (both goldens identical), benchmarks: all pass. Snapshot
  `_snapshots/2026-11-19_wage_steps_disability_d1.zip`.
- User decision after the comparison: Mexico uses the base-year steps as well (`Mexico\Code\00003`,
  `wage_steps_MEX_cross.csv`) in `scenarios/MEX/baseline.yaml`; the panel steps (00002) are kept for comparison.

### 2026-11-19 — Paused work resumed: Mexican retirement table, disability docs, survivors stage 2b; W1b
- Mexico retirement (section I of `docs/open_questions.md`): "no cap" equals A (everyone affiliated retires at 75);
  B′ is the closest to the raw file (43% of awards at 60 against 51%, mean age 63.2 against 62.4). Choice of the
  baseline option still open.
- Albania disability: the share of reduced pensions in the run (half or more) matches the data: 59% of the 2016-2022
  awards have recorded service below 3/4 of the years since 20 (labelled "FULL DISABILITY" in the SII file; their
  median pension 32% lower). High awards in 2023-2025 come from more covered affiliates in the engine than in the
  base file (939,000 against 788,000). Docs: `disability_proposal.md` section 6, `block_library.md` 3.18,
  `open_questions_albania.md` AN20, AN23-AN25, `albania_data.md` (00011, 00012).
- Survivors stage 2b: `engine/blocks/reference_wage_weeks.do` (average of the last N weeks with contributions,
  ten yearly slots revalued by prices or wages; base year from the reference wage and the service, H15, flagged);
  compiler settings `rw2_on`, `rw2_months`, `rw2_reval`, on only when a switched-on survivors block uses
  `share_of_reference_wage` (none yet: goldens unaffected); unit test `test_reference_wage_weeks.do` (9 checks).
- W1b: `Mexico\Code\00004 - MEX - Estimate job entry and exit models (lifetime decile).do` (copy of Generic 04
  with the lifetime decile within sex and age instead of the system-wide decile; same data, sample, seed, terms) ->
  `Mexico\Inputs\Defaults\transitions\job_{entry,exit}_model_MEX_10_LIFETIME_DECILE.ster`. Higher deciles leave
  and re-enter less (monotone). Engine guard: a model that reads `wage_decile_life` stops a run that does not use
  `lifetime_decile_steps`. Run mexwage3 against mexwage2 (0.1%): 55-59 / 20-24 for men 1.52-1.59 against
  1.62-1.70 with the old models (base year 1.37); contributors and spending almost unchanged.
  `scenarios/MEX/baseline.yaml` now uses the new models.
- Full test run: schema 50, unit 242, migration, regression (both goldens identical), benchmarks: all pass.
  Snapshot `_snapshots/2026-11-19_entry_exit_survivors2b.zip`.

### 2026-11-19 — User's answers (H6, H8, H10, H11; Mexico no cap); Albanian lifetime decile; one open-questions document
- Mexican baseline: retirement model without a cap (already in `scenarios/MEX/baseline.yaml`); recorded in section I.
- H6, H10, H11 closed as accepted/confirmed. H8 built: in `engine/programs/prost_survivors.do` the children's ages and
  sexes come from a random stream of their own (seed from the run's seed, the year and a call counter) and the run's
  stream is restored. Both goldens identical (neither draws a child's age): no re-base needed.
- Albania: `Albania\Code\00013` backs the career reference wage out of the starting pensions of the 214,691
  contribution histories (rank of the pension per year of service within sex and award year; the 28,481 pensions at
  the minimum ranked at the bottom) -> lifetime decile; `00014` (copy of 00006) re-estimates the entry and exit models
  with it -> `job_*_model_ALB_LIFETIME_DECILE.ster`, now in `scenarios/ALB/baseline.yaml`. Pattern by decile not
  monotone (AN26). Run alb7 against alb6: contributors unchanged, spending / wage bill 31.5% against 31.2% in 2075.
- `docs/open_questions.md` now holds all countries (open items grouped for review; all closed items kept);
  `docs/open_questions_albania.md` is a pointer to it.

### 2026-11-19 — One survivor structure in every country; Mexican survivors stages 2c-2e
- Survivors (user decision): one record for the spouse and one for each child in every country.
  `scenarios/MOZ/baseline.yaml`, `scenarios/ALB/baseline.yaml` (and the AN19 variant): `records_per_family` 1 -> 3, as
  Mexico. The family claim rates stay rates of families per death. Effect: children's pensions now end at the end age and
  the spouse's share returns to that of a spouse alone (Mozambique 70% -> 50%; Albania 100% -> 50% plus 25% a child).
  Mozambique (mozsurv3 against mozwage1): survivor records 109,800 against 68,300 in 2050; survivor spending 1-3% lower;
  spending / wage bill within 0.13 points. Albania (alb8 against alb7): records 31,800 against 25,600 in 2050; spending
  within 2%. The golden scenarios keep one record until the goldens are re-based.
- Stage 2c: `tools/engine_tables.py` `survivor_table()` builds `db_survivor.csv` and `dc_survivor.csv` with the same
  layout; settings `dc_survivor_mode`, `dc_surv_rate`, `dc_surv_floor`, `dc_surv_excess`, `dc_surv_premium`,
  `dc_surv_heirs`; guards (DB block on, same conservation of rights and start rules). `engine/blocks/survivors_dc.do`:
  deaths in service of DC members after the account and annuity values of the year; base 35% of the 500-week wage
  (stage 2b), at least the guaranteed pension; families from `prost_survivors` (new option `keepvars`, unused by the DB
  scheme); records of pension class 2 join the year's survivor file.
- Stage 2d: capital sum by family (DC annuity formula: life annuity, or to the end age / end year); IMSS = capital less
  account; excess raises the pensions (default) or is a lump sum; heirs' account when no pension is due (art. 302);
  premium 2.5% of contributory wages. Report `...-Invalidity-Life-Insurance.csv` (only when the block is on; not in
  `Financing.csv`). `rules/MEX/rules.yaml`: `imss_dc.survivors` on, with `financing` (schema).
- Stage 2e: unit test `test_survivors_dc.do` (capital sums, 3 checks); schema mutation now checks the financing method;
  0.1% runs `scenarios/MEX/survivor_tests/MEX_surv2_on.yaml` and `MEX_surv2_off.yaml` (Ley 97 block off).
  Results in `docs/open_questions.md` section H (IMSS pays 0.8% of the wage bill to 2050; premium 2.4%); new open
  points H16-H19. Full test run: schema 50, unit 245, migration, regression (both goldens identical), benchmarks:
  all pass. Snapshot `_snapshots/2026-11-19_survivors2_one_structure.zip`.

### 2026-11-19 — Financing.csv with the insurance; public/insurer split (H16); goldens re-based (MOZ, MEX, new ALB); survivors stage 3
- `report/financing.do`: the Invalidity and Life Insurance figures are `siv_*` columns of `Financing.csv` (premium,
  deaths and covered deaths of DC members, capital sums, IMSS cost, excess raised / paid, heirs' accounts, annual amount
  awarded, balance = premium - IMSS cost); zero when the block is off; the separate report is dropped (user decision).
- H16: `spend_survivor` = survivor pensions paid by the scheme (in `spending`); new `spend_survivor_insurer` and
  `n_survivor_insurer` = pensions of DC members' survivors paid by private insurers (not in `spending`).
  `report/pensioner_inyear.do`, `load/rules_db.do`. H18 accepted.
- Goldens (user decision): the golden scenarios are now the working baselines at the golden sample sizes
  (`tests/golden/MOZ_golden.yaml` 10%, `MEX_golden01.yaml` 0.1%, new `ALB_golden.yaml` 1%), with frozen copies of the
  current rules (`rules_*_golden.yaml`) and inputs frozen by `freeze_inputs.py` (`tests/golden/inputs/ALB` new). Re-based
  with `update_golden.py` (GOLDEN_LOG.md). The regression test runs all three. The Phase-1 golden scenarios and rules are
  kept in `tests/golden/archive/phase1/` for the migration test (`test_compiled_vs_workbook.py` repointed; it passes).
  Schema mutation for wage steps adjusted to the new golden scenario.
- Stage 3: rule key `survivors.pensioner_cover: bought_with_annuity` (schema; `rules/MEX/rules.yaml`), setting
  `dc_surv_pen_cover`. `prost_dc_annuity_cover` (in `blocks/survivors_dc.do`, called by `blocks/funded_dc.do`) raises the
  DC annuity factor by the expected reversionary pension of the spouse; `pens/mortality_and_survivors.do` creates the
  survivor records of DC pensioners who die (DC shares, pensioner-death family settings; pension class 2, insurer-paid).
  3 unit checks. The Mexico golden does not include stage 3 (its frozen rules have no `pensioner_cover`). Open: H20.
- Bug found by the first stage-3 run and fixed: a `capture drop` of several variables dropped none when one was absent
  (`dc_surv_load` then existed in the second year); one drop per variable, and a unit check of a second call (4 checks).
- Run mexsurv3 (0.1%) against mexsurv2_on: DC pensions at award 1.4-3.3% lower (cost of the cover); survivor pensions
  4.75 against 4.57 million in 2050, 4.69 against 2.38 in 2100, insurer-paid 1.87% of the wage bill in 2050. Report
  `tools/one_off/survivors_stage3_report.py`; results in `docs/open_questions.md` section H.
- Full test run: schema 50, unit 249, migration, regression (MOZ, MEX and ALB goldens identical), benchmarks: all pass.
  Snapshot `_snapshots/2026-11-19_goldens_rebased_survivors3.zip`.

### 2026-11-19 — Seventh round: wage check, H1 ramp, AN26 contributor deciles, AN4, AN23, C12 and other answers
- W-check: `scenarios/MEX/wage_tests/MEX_wcheck.yaml` (person-year output) and `tools/one_off/wage_check_median_entrant.py`:
  the median entrant earns 0.61 of the average wage at 55 (men; base-year median 0.57, 2060 median 0.61).
- H1: scenario key `labour_market.target_ramp` (schema, compiler `lm_ramp_years`, `lm_ramp_from`; engine
  `setup/baseyear_affiliates.do` measures the base-year rate, `sim/roll_forward.do` ramps the target).
  `scenarios/MEX/baseline.yaml`: from the base-year rate (0.315) to 0.453 over five years. Run h1ramp
  (`tools/one_off/h1_ramp_report.py`): 60+ contributing 15% in 2025 instead of 28%; the same from 2029.
- AN26: `Albania\Code\00013` places the backed-out reference wages on the June 2022 contributors' deciles (relative
  positions; see `docs/open_questions.md`); models re-estimated with `00014` (old ones kept as `*_RANK.ster`). Run alb9.
- AN23: `net_of_contributions` (schema, compiler) on the disability floor and care supplement; Albania 0.112.
- AN4 closed (children 25% each, family at most 100%; no children's ceiling); AN13 reworded. AN24, AN25 accepted;
  F3 kept; F7 confirmed; C12: `surv_no_cap` = 9 in `engine/constants.do`.
- Full test run: schema 50, unit 249, migration, regression (three goldens identical), benchmarks: all pass.
  Snapshot `_snapshots/2026-11-19_answers7_wcheck_h1.zip`.

### 2026-11-20/23 — AN26 revisited: implied wages by award year, pooled deciles, density imputation
- `Albania\Code\00013` third version (user request of 19 Nov 2026; details in `docs/open_questions.md`, AN26 revised):
  implied reference wage by award year 2016-2022 (that year's full period and minimum), in 2022 terms with the SII
  average wage; compared with the contributors (`Albania\Outputs\ALB_implied_wage_by_award_year.csv`); pensioners
  above the minimum ranked on the pooled affiliate + pensioner wages; pensioners at the minimum imputed from their
  career density (percentile mapping, capped at the highest wage consistent with the minimum). Previous version and
  models kept (`*_RELATIVE`). `00014` re-estimated. Run alb10 against alb9: spending / wage bill 0.2-0.5 points lower.
- `tests/run_staged.ps1` fails when `-OutDir` is absolute (it is joined to the PROSTv2 folder): the 19 Nov alb10 attempt
  left a file `build/stage/alb10` and robocopy retried for days. Use a relative `-OutDir` (as the Mexican runs do).

## Marola's edits folded in (plan approved 23 Nov 2026; `docs/marola_fold_in.md`)

### 2026-11-23/24 — Corrections, options and points of 18 November
- Corrections (always on): 1 DB annuity factor keeps the sign of i - g (`sim/retirement.do`); 2 the DC eligibility
  tests follow the minimum pension of the year (`blocks/funded_dc.do`); 10 the entrant-wage table on the scale of the
  base-year wages (`setup/baseyear_affiliates.do`; no effect with base_wage_factor 1). 9 was already fixed.
- New keys (all off by default): rules `eligibility.min_annuity_reference_age` (correction 3),
  `minimum_pension.paid_when: account_exhausted` and `stock_paid_by_government` (G, G2; `blocks/dc_guarantee.do`),
  growth rules with `coefficients` (A); scenario `data.cap_base_reference_wage` (correction 6), `run.mortality_at_start_of_year`
  (L), `run.wage_average_over_months`, `labour_market.closed_group`, `labour_market.targets_by_group` (C and the split by
  sex; `blocks/employment_targets.do`, Mata `anchor_search_sel`), `retirement.never_claim_share` and `never_claim_share_base`
  (F), `wages.rerank_entrants`, `wages.female_wage_path`; a column `year` in the affiliation file (H) and `wage_reentry`
  in the base-year file (correction 8) are used when present.
- New output `DC-Financing.csv` (B) for schemes with a funded DC class: DC contributions by payer, covered wage bill,
  contributors at the ceiling, DC old-age pensions paid from accounts and by the state.
- `Mexico\Code\00005`: entry and exit hazards fitted to the observed panel transitions (cloglog with the engine's
  12-month form; constant less ln 12). Re-entry after a year without contributions: panel 10.3%, steady-state models
  of 00004 19.2% (35% at 60+, panel 4.3%), panel models 10.3%; exit after a full year: 15.8%, 21.0%, 15.7%
  (`Mexico\Outputs\MEX_transitions_panel_checks.csv`). Models `*_PANEL.ster`; not in the baseline.
- Deferred by the user: Mexican pre-processing corrections 4, 5, 7, December contributors, DB class rule
  (`docs/open_questions.md` M1-M4).
- Tests: unit 272 (corrections 2 and 3, coefficient growth, mortality timing, DC guarantee), schema 51. Regression:
  ALB identical; MOZ and MEX differ only in the affiliate database columns of corrections 1 and 2 (db_annuity_factor,
  pension wealth, implicit tax, dc_pension_elig_minpen); every report file identical. Goldens NOT re-based (needs
  the user's approval).
- Mexican test runs (0.1%, `scenarios/MEX/marola_tests`, `tools/one_off/marola_tests_report.py`,
  `build/tests/marola_tests.md`): results in `docs/marola_fold_in.md`. G halves the state's payments for DC guaranteed pensions
  (203 against 381 bn MXN in 2050); no retirement rule reproduces IMSS's 305,625 new pensions (model 758 thousand in
  2025, about 500 thousand after; B' table 0.95-1.1 million): the eligible pool is too large (M1).
- Fix found by test m10: the gender-gap path is also applied to the wage tables of entrants (fem_level), otherwise
  women entering after a change of the path did not keep it.
- Full test run on the final code (before the m10 fix, which only acts when the option is on): schema 51, unit 272,
  migration pass; regression ALB identical, MOZ and MEX as above (plus the new file DC-Financing.csv and three new
  pensioner columns dc_guar, dc_balance, dc_stock_state in Mexico).
  Snapshot `_snapshots/2026-11-24_marola_fold_in.zip`.

### 2026-11-24 — DC report folded into Financing.csv (user request)
- The DC columns (option B and the payers of G/G2) are now `dc_*` columns of `Financing.csv`, after the `siv_*`
  columns, with `dc_contrib_total`, `dc_contrib_government`, `dc_paid_accounts` and `dc_paid_state` also as % of GDP;
  only for schemes with a funded DC class (Mozambique and Albania unchanged). `DC-Financing.csv` is no longer written
  (`report/financing.do` merges the postfiles of `blocks/dc_guarantee.do`; `prost_dc_financing` removed).
  `tools/one_off/marola_tests_report.py` reads the new columns, or the old file for earlier runs.
- Tests: schema 51, unit 272; Mexican smoke run (3 years, every option on, `mar_smoke2`): no error, the 17 dc_*
  columns present, 2025 values equal to the old file.

### 2026-11-24 — Correction 4 (M1) tested (user request)
- `Mexico\Code\00006` and `00007`: copies of Generic 07/08 with Marola's correction 4 (eligible = 500 weeks counting the
  pre-1997 service imputed as in the synthetic generator). Eligible person-years 2.26 times the original; rates 20-35%
  lower. Model `Mexico\Inputs\Defaults\transitions\retirement_model_MEX_ANNUAL_DATA_VERY_LOW_AGE_ONLY_C4.ster`.
- Run mar_m12_c4 (0.1%, `scenarios/MEX/marola_tests/MEX_m12_c4.yaml`): new Ley 73 old-age pensions 609 thousand in 2025
  and 420-433 thousand a year in 2026-2030, against 758 and 467-511 without the correction and 305,625 at IMSS (2024).
  The correction narrows the gap by about a third; awards move to older ages (63% at 66-74). Not in the baseline.

### 2026-11-24 — Correction 4 in the Mexican baseline; MOZ and MEX goldens re-based (user decision)
- `scenarios/MEX/baseline.yaml`: retirement model `retirement_model_MEX_ANNUAL_DATA_VERY_LOW_AGE_ONLY_C4.ster`
  (Marola's correction 4, `Mexico\Code\00006`-`00007`).
- Mozambican golden re-based for corrections 1 and 2 (only the affiliate database columns db_annuity_factor, pension
  wealth and implicit tax change; every report file identical).
- Mexican golden re-based on the working baseline (as on 19 Nov): `tests/golden/MEX_golden01.yaml` now has the H1
  employment ramp and the correction-4 model; `tests/golden/rules_MEX_golden.yaml` is a fresh copy of
  `rules/MEX/rules.yaml` (Ley 97 pensioner survivor cover, stage 3); the frozen inputs gained only the C4 model. Outputs
  now include the dc_* columns of Financing.csv. Spending / wage bill 15.9% in 2025 (golden before: 12.9%, without the
  ramp), 15.0% in 2030 (16.8%), 17.7% in 2050 (18.5%), 35.7% in 2100 (37.0%). Entries in `tests/golden/GOLDEN_LOG.md`.
- Full test run: schema, migration, unit 272, regression (MOZ, MEX and ALB identical to the goldens), benchmarks: all
  pass. Snapshot `_snapshots/2026-11-24_c4_baseline_goldens_rebased.zip`.

### 2026-11-24 — Charts of the goldens, run interface, compiler fix for schedules with gaps, git (user requests)
- Charts of the golden runs: `scenarios/golden_charts/*_charts.yaml` (copies of the three golden scenarios with
  `outputs.charts: true`, written by `tools/one_off/make_golden_chart_scenarios.py`). Charts moved (user request) to
  `tests/golden/MOZ/Charts`, `tests/golden/MEX/Charts`, `tests/golden/ALB/Charts` (37, 40 and 39 charts, with their
  Excel data). `update_golden.py` replaces only the `1_PROSTv2-*` files: after a re-base, re-run the chart scenarios
  and replace these folders. Archived (user request): `tests/golden/MEX` (the 1% run identical to the legacy script) is
  now `tests/golden/archive/MEX_legacy_equivalent_1pct`, and `tests/golden/MOZ_run2` (determinism check) is
  `tests/golden/archive/MOZ_run2`. The user then renamed `tests/golden/MEX01` to `tests/golden/MEX` (ISO3 names for all three goldens); `run_all.ps1`, `benchmarks.yaml`, CLAUDE.md and three tools updated. Older notes, reports and GOLDEN_LOG entries still name the old paths. All nine output files of each run are identical to the goldens (the chart output draws no
  random numbers). `tests/run_staged.ps1` now also points `charts_dir` at the run's output folder.
- Run interface `interface/` (user decisions: a browser page on localhost; scenario settings and the main policy
  rules): `server.py` (Python standard library + PyYAML; listens on 127.0.0.1 only), `static/` page, `Start PROSTv2
  interface.bat`, README. Edits are saved as new files in `scenarios/<COUNTRY>/user/` (the scenario, and a copy of the
  rules when policy values change, each with a header listing the changes); Check runs `prost_rules.py compile`; runs
  go through `run_staged.ps1`; results page with the Financing series and the charts.
- Compiler fix (`tools/engine_tables.py`, `sheet_years`): tables now have a row for every year from the first to the
  last step. A schedule with a gap (normal age 65 from 2024, 66 from 2030, made in the interface) left 2025-2029
  without a row and the run stopped with r(198) in the first year. The compiled tables of the three goldens are
  byte-identical. New check in `tests/test_schema.py`. The interface test scenario (normal age
  66 from 2030, 5% never claim; 0.1%) then ran to 2104 with 40 charts. Full test run after the golden folders were
  renamed and archived: ALL TESTS PASSED (schema, migration, unit 272, regression MOZ/MEX/ALB identical, benchmarks).
  Snapshot `_snapshots/2026-11-24_interface_git_charts.zip` (the 326 files of the repository).
- Git (user request): one repository at the World Bank folder (`..\.gitignore`, `..\README.md`) holding code only:
  PROSTv2 (without build, snapshots, inputs, golden outputs and frozen test inputs, user scenarios), `Mexico\Code`,
  `Albania\Code`, the Mozambican scripts and notes. No data, results or documents. Generic is left out (user decision).
  First commit 917a672 (local; not pushed). Supersedes the "no git" decision of 16 Nov. The GitHub repository is now
  private (user).
- `World Bank\Mozambique` reorganised like Mexico and Albania (user request): `Code` (the scripts and README.txt; the
  PROST 1 code in `Code\Prost1`), `Data` (raw data, was `Input\RAW`), `Docs` (the notes and `Policy Rules`), `Inputs`
  (was `Input`), `Outputs` (was `Output`). The path blocks of the 21 scripts were updated (`\Input` → `\Inputs`,
  `\Input\RAW` → `\Data`, chart script under `\Code`); all 61 folders and files they name exist. PROSTv2:
  `scenarios/MOZ/baseline.yaml` and `wage_tests/MOZ_old_wages.yaml` read `../Mozambique/Inputs`;
  `tests/test_compiled_vs_workbook.py`, `tests/reference/build_reference_MOZ.py` and `tests/golden/build_manifest.py`
  point at the new folders; CLAUDE.md and `docs/adding_a_country.md` describe the layout. Git: `Mozambique/Code`
  (without Prost1) and `Mozambique/Docs/*.md` are tracked; git sees the moves as renames. Older notes and logs still
  name the old paths. Tests: schema, migration, unit and benchmarks pass (the regression uses the frozen inputs and
  does not read the Mozambique folder).

## Mexican rules checked against the law (Marola, 6 Dec 2026)

### 2026-12-06 — Corrections 11 to 14 in `rules/MEX/rules.yaml`
Each place is marked `CORRECTION <n> [Marola, 6 Dec 2026]` with the value it had. Sources: decree of 16 Dec 2020
(Diario Oficial), articles 168 and 170 and second and fourth transitory articles; official note on the reform
(`Nota_Reforma_de_Pensiones_VFF.pdf`) for the tables; published amounts of the guaranteed pension for 2025 and 2026.
- **Correction 11.** `contributions.government.rate` 0.00225 → 0. The contribution of the State of 0.225% of wages
  (article 168, fraction III) was repealed and ended on 31 Dec 2022. In a 5-year run of the baseline it was 8.7 billion
  pesos in 2025 and 14.9 billion in 2029.
- **Correction 12.** Employer rate of 2030 for wages above 4 UMA: 0.11857 → 0.11875. The other 71 rates of 2023-2031
  agree with the second transitory article.
- **Correction 13.** Cuota social: one table a year from 2023 to 2031 instead of the table of 2023 alone. The law
  updates the amounts every quarter with the INPC; each year's amount is the amount of 2023 × UMA of the year / UMA of
  2023 (first band: 11.72 pesos a day in 2025, 12.16 in 2026; published for 2026: 12.26). Before, the amounts and
  their wage bands grew with wages from the first projection year. After 2031 they still follow
  `tiers_after_last_step` (wages), as the employer bands: not changed.
- **Correction 14.** Guaranteed pension (article 170). Amounts in UMA instead of pesos of the decree read as pesos of
  2024 (base 0.992806 monthly UMA = 3,414.56 pesos in 2025, official); step for age 0.014182 UMA a year; step for
  service 0.035458 UMA for 25 weeks (was 187 pesos for half a year, which is the whole increase for age: the top of
  the table was 10,300 pesos of the decree instead of 8,241); the service steps start at the minimum weeks of the year
  (850 in 2025 to 1,000 from 2031; was 20 years); wage groups on the UMA of the year (was the UMA of 2024 growing with
  wages); `after_last_step` and `supplements_after_last_step` prices (was wages; the law says INPC).
- New rule key, off by default: `minimum_pension.by_service.relative_to_min_service` (`tools/engine_tables.py`,
  `schema/rules.schema.json`, `docs/block_library.md`): `from` and `to` are years above the minimum service of the
  scheme in each year. No engine file changed: the engine already reads the table year by year.
- Checked: (1) the formula of `blocks/funded_dc.do` with the compiled table against the 330 amounts of the law for
  each year 2025-2031 (2,310 amounts): largest difference 0.018%; 2025: 3,414.71 to 10,731.97 (official 3,414.56 to
  10,732.00); 2026: 3,540.57 to 11,127.51 (official 3,540.56 to 11,128.01); service steps equal to the law for every
  whole month of service; (2) compiled tables of Mozambique and Albania identical before and after; for Mexico only
  `dc_contributions`, `dc_employer`, `dc_government_subsidy`, `dc_min_pension` and two lines of `settings` change
  (`grow_dc_minpen`, `grow_dc_minpen_supp`: 2 → 1); (3) `tests/test_schema.py`: the same result before and after.
- Not changed: the frozen copies `tests/golden/rules_MEX_golden.yaml` and
  `scenarios/MEX/marola_tests/rules_MEX_guarantee.yaml` keep the old values.
- Not run in Stata yet. Still approximate: the wage group uses the reference wage of the engine (the law: the average
  wage of the whole career updated with the INPC).

## Multi-pillar systems in the engine (Marola, 6 Dec 2026)

### 2026-12-06 — Second pillar paid together with the first; non-contributory pension; lump sum below the minimum
General options of the engine, off unless the rules use them. Marked `OPTION [Marola, 6 Dec 2026]` where an existing
file was edited. No country file changed: the examples are hypothetical test rules on the Mexican synthetic base.
- **Second pillar** (`links: - {type: second_tier, first, second, split, contributions, minimum_on, db_accrual_factor}`).
  The funded scheme is a second pillar whose pension is paid together with the pension of the DB scheme. Everybody is
  in the first pillar (`pension_class` 1), which decides ages, minimum service, reference wage and retirement; the
  members of the second pillar (`tier2` = 1) also contribute to an account and receive its pension on top.
  - `split: by_wage_band`: the first pillar takes its rates on the wage inside its own floor and ceiling; the second
    pillar on the part of the wage between a level and its own ceiling (new key `contribution_base.above` of the funded
    scheme), with its own rates.
  - `split: by_rate`: both take their rates on the same wage; first-pillar pension of a member = pension ×
    [1 − (1 − `db_accrual_factor`) × service in the second pillar ÷ service]. `contributions: carve_out` (the second
    pillar's contributions come out of the first pillar's revenue) or `add_on`.
  - Members: the `membership` block of the funded scheme (`first_contribution_from` or `birth_from`; everybody when it
    has none); the columns `second_tier` and `los_second_tier` of the base-year file decide when the file has them.
  - `minimum_on: total` (the first pillar's minimum tops up the two pensions together) or `first_tier`.
  - A member who leaves without a first-pillar pension gets the account as a lump sum.
- **Lump sum below the minimum** (`funded_dc.payout.below_minimum: lump_sum`, with `below_minimum_multiple`): when the
  pension the account buys is below the minimum pension the account is paid in one sum and there is no pension from
  it. Default `top_up` (as before). Works for a second pillar and for a funded scheme that stands alone.
- **Non-contributory pension** (scheme `type: basic`, switch `basic.paid_to`): `everyone` = the population of the age;
  `no_pension` = the population of the age less the people of the age with a pension; `{pension_below: amount}` = the
  population of the age less the people of the age with a pension at or above the amount. Cost = number × amount ×
  payments a year, in its own columns of Financing.csv, outside the balance of the scheme.
- Files. New: `engine/blocks/second_tier.do`, `engine/blocks/non_contributory.do`, `tests/unit/test_multipillar.do`,
  `scenarios/MEX/multipillar_tests/` (three hypothetical rule files and scenarios `TST_bands`, `TST_rate`, `TST_below`).
  Edited: `run_model.do` (load list and 13 calls), `engine/blocks/funded_dc.do` (base above a level; only members
  contribute), `engine/blocks/dc_guarantee.do` (the `dc_` contribution columns are those of the members),
  `engine/report/affiliate_inyear.do` (contribution wage bill of the first pillar), `engine/report/financing.do`
  (new columns), `tools/engine_tables.py`, `tools/prost_rules.py`, `schema/rules.schema.json`,
  `tests/unit/run_unit_tests.do`, `docs/block_library.md`, `docs/methodology.md`.
- New columns of Financing.csv, only when the options are on: `spend_oldage_accounts`, `spend_oldage_first_pillar`,
  `revenue_carve_out` (with a second pillar `revenue` and `spending` are those of the first pillar); `nc_population`,
  `nc_with_pension`, `nc_n`, `nc_amount`, `nc_spend`, `nc_spend_pct_gdp`.
- Checked without Stata: (1) compiled tables of Mozambique and Albania identical to the code before any change, and
  of 15 Mexican scenarios identical to the tables after corrections 11-14 (no new setting is written when the rules do
  not use the options, and every new line of the engine is behind one of those settings); (2) 21 wrong rule files are
  refused by the compiler with a message; (3) the three test scenarios compile; (4) 52 of the 94 expected values of the
  unit test (the formulas of sections D to I) recomputed outside Stata; (5) braces, macro quotes and program
  names of the new and edited do-files.
- Run in Stata by Marola on 6 Dec 2026: unit tests `UNIT TESTS: 366 checks, 0 failed` (94 in `test_multipillar`); scenario
  `TST_bands` from start to end (283 seconds, 1% synthetic sample, 2025-2029). Checked on its outputs: in each of the
  30,447 new old-age records the pension is the first pillar plus the account; no account pension below the minimum
  (20,839 accounts paid in one sum, 731 pensions from accounts); every lump sum equals the account; the top-up on the
  total matches the formula; revenue = 10% of the first pillar's base and second-pillar contributions = 10% of its
  base in every year (the two bases did not meet: see the next entry); old-age spending = first pillar + accounts; number and cost of the
  non-contributory pension match the formula in every year. `TST_rate` and `TST_below` not run yet.
- Corrected after that run: the column `dc_at_ceiling` with `contribution_base.above` was 0 in 2025 (the base is stored
  with 7 digits and was compared with the ceiling less the level); the count now compares the wage with the ceiling
  (`engine/blocks/dc_guarantee.do`). No amount was affected.
- Known limits: no records by person of the non-contributory pension (number and cost only; `coverage: members` is
  refused); a person with two pension records is counted twice among the people with a pension; survivors and
  disability of the second pillar are not modelled (a pension to survivors is a share of the whole pension); the
  retirement model does not see the account of a member; a special early route with its own reduction is not followed
  in the minimum of the pension expected next year; lump sums are in the person files, not in Financing.csv (as
  before); one DB and one funded scheme; no moves between pillars during the career other than through the columns of
  the base-year file.
- Found while doing this, not changed: without a second pillar the contribution wage bill of the financing report
  takes the whole wage, not the wage capped at the ceiling of the DB scheme (`engine/report/affiliate_inyear.do`).

### 2026-12-06 — Mexico with the law: the non-contributory old-age pension of article 4 of the Constitution
- `scenarios/MEX/multipillar_tests/rules_MEX_bienestar.yaml`: `rules/MEX/rules.yaml` (with corrections 11 to 14), unchanged,
  plus one scheme of `type: basic`: Pension para el Bienestar de las Personas Adultas Mayores. Law: article 4 of the
  Constitution (Diario Oficial, 2 Dec 2024): every person older than 65; universal (`paid_to: everyone`). Amount per
  payment, six payments a year (`payment.periods_per_year: 6`): 6,000 pesos in 2024, 6,200 in 2025, 6,400 in 2026
  (operating rules of each year). Assumption, marked in the file: prices after 2026 (the Constitution only says that
  the budget cannot fall in real terms).
- `scenarios/MEX/multipillar_tests/MEX_bienestar.yaml`: the run settings of `test5b.yaml` with those rules.
- Checked here: the compiled tables are those of `MEX_test5b` plus `nc_pension.csv` and seven `nc_` settings, so every
  result other than the `nc_` columns of Financing.csv must equal `MEX_test5b`.
- Not in the rules, and in the law since 1 May 2024: the complement of the Fondo de Pensiones para el Bienestar (Ley 97
  old-age pensions from age 65, up to the average wage of the last year with a cap of 16,777.68 pesos in 2024). The
  engine has no rule for it yet.

### 2026-12-06 — The two contribution bases of a split by wage band meet exactly; `TST_rate` run in Stata
- Found by comparing the runs `TST_bands` and `TST_rate`: in `TST_bands` the first pillar's ceiling was 5 UMA of 2024
  (16,502.64 pesos a month in 2025; the DB ceiling is reloaded only in the years its list dates, then grows by its
  own rule) and the second pillar started at 5 UMA of each year (17,197.28 in 2025). The wage between the two paid to
  neither pillar, and the two values drifted apart afterwards. The rules of the test, not the formulas, were wrong.
- New value of `contribution_base.above`: `first_tier_ceiling` (only with `links: second_tier`, `split: by_wage_band`).
  The engine takes the ceiling of the first pillar of the year as the level where the second pillar's base starts
  (`dc_base_above_on` = 2; `engine/blocks/funded_dc.do`), so first-pillar base + second-pillar base = the wage up to the
  second pillar's ceiling for every person and year. An amount is still accepted (`dc_base_above_on` = 1).
- `TST_bands` and `TST_below` now use it (`scenarios/MEX/multipillar_tests/`). `tests/unit/test_multipillar.do`: 7 new
  checks (D6). `tools/engine_tables.py`, `schema/rules.schema.json`, `docs/block_library.md`. The compiler refuses the
  new value without the link, with `split: by_rate`, or when the first pillar has no ceiling (24 wrong rule files
  refused in all).
- `TST_rate` run in Stata by Marola (352 seconds). Checked on its outputs: first-pillar pension of the members (first
  contribution from 1997) = 0.6 x the formula pension in each of the 280 awards of 2029, 1.0 for the 4,069 others; the
  account pension = account / (12 x annuity factor), members only; pension = first pillar + account in the 22,777
  records; minimum on the first pillar; revenue = first-pillar contributions less the carve-out (the second pillar's
  employee and employer contributions) in every year; old-age spending = first pillar + accounts; non-contributory
  pension paid to everybody of the age.
- Wrong figure given before, corrected: "4.6% of the wage bill above 25 UMA" in `TST_bands` included the gap between
  the two bases. In `TST_rate` 4.0% of the wage bill of 2025 is above the first pillar's ceiling (25 UMA of 2024,
  82,513 pesos a month).

### 2026-12-06 — `TST_below` run in Stata; three corrections found by running
- `TST_below` run by Marola with the new rules (140 seconds). Checked on its outputs:
  - affiliate file of 2029 (352,929 contributors): first-pillar base + second-pillar base = the wage up to the second
    pillar's ceiling for every person (largest difference 0.008 pesos, the 7-digit storage); the second pillar's base
    is positive only above the first pillar's ceiling (20,301 pesos a month in 2029); contributions = 5% + 5% of the base;
  - Financing: the two bases together are 96.6% of the wage bill in 2025 (95.4% in the first `TST_bands`, with the gap);
    `dc_at_ceiling` 852,300 in 2025 (0 before the correction of the count);
  - pensioner file: pension = first pillar + account in the 22,777 records; every one of the 4,349 awards of 2029 has
    an account pension (no lump-sum switch in this test); minimum on the first pillar alone;
  - non-contributory pension (`pension_below: 1 UMA`): population of the age less the people with a pension at or above
    the amount; in 2025, 76,640 people with a pension below 1 UMA receive it besides the 7.04 million without pension.
- Correction: service inside the second pillar of a new affiliate. It was started at the 6 months the engine gives at
  entry, but the engine does not keep them (service after the first year = months worked), so `los_tier2` was 6 months
  above `los` for every new affiliate (89,089 records of the 2029 file). It now starts at zero
  (`engine/blocks/second_tier.do`, `tests/unit/test_multipillar.do` check B2). No pension changed: the share of service
  inside the pillar is capped at 1.
- Correction: `tests/unit/run_unit_tests.do` drops every global macro at the start, as `run_model.do` does. After a model
  run with a second pillar in the same Stata session, `tier2_on` = 1 stopped `test_funded_dc` ("tier2 not found").
- Correction: `engine/programs/prost_tempfile.do`. Stata gives the same temporary name again in the same session; when
  the folder of an earlier run or of the unit tests was still there, the run stopped with r(693). The next free folder
  name is used. The unit tests erase their folder at the end.

### 2026-12-06 — Full Mexican run (`MEX_baseline`, 80 years) on the changed engine
- Run by Marola: 2025-2104, 1% sample, 3,692 seconds, no error. Notes: `MEX_baseline` outputs checked against the
  Financing, Affiliate and Pensioner files.
- Correction: `dc_at_ceiling` (Financing.csv) was 0 in 34 of the 80 years and about 1.2 million in the others. The
  base is stored with 7 digits and was compared with the ceiling with all its digits. The count now compares the
  wage with the ceiling in every case (`engine/blocks/dc_guarantee.do`). Report column only.
- Correction (Marola, 6 Dec 2026): `avg_pension` of the Pensioner Totals and Breakdowns is the average pension of the
  people who receive a pension, weighted. Before: sum of the pension over all the records / number of records, so the
  records paid only a lump sum entered with zero (56% of the Ley 97 old-age records in 2104) and the record weights were
  ignored (survivor records carry fractional weights). New column `avg_lumpsum`: average lump sum of the people paid one
  in the year, weighted (`engine/report/pensioner_inyear.do`; `tests/unit/test_pension_report.do`, 7 checks;
  `docs/variable_dictionary.md`). The other averages of those files (replacement_rate, income_adequacy, ...) are still
  unweighted means over all the records.
- Found, not changed (decision of Marola): `spending`, `balance` and `treasury_transfer` of Financing.csv include the
  old-age pensions paid from the individual accounts (`dc_paid_accounts`). In this run they are 0.1% of the wage
  bill in 2025 and 32.1% in 2104, of a total `spending` of 33.4%; without them spending is 13.4% of the wage bill in
  2025 and 1.3% in 2104. Survivor pensions of account holders are already outside (`spend_survivor_insurer`).

## Phase 0 — Understand and protect


### 2026-12-06 — Financing by DB and DC class; the pensions paid from the accounts out of balance; weighted averages
Decisions of Marola, 6 Dec 2026, after the rerun of `MEX_baseline` (update 8: only `avg_pension`, `avg_lumpsum` and
`dc_at_ceiling` changed against the first run).
- New columns of Financing.csv, `spending_db` and `spending_dc` (with their `_pct_gdp`), only with a funded DC class
  and no second pillar: spending = spending_db + spending_dc. spending_dc = pensions of the DC class in spending (old-age
  and disability). The pension loop posts two more sums for this (`spend_oldage_dc`, `spend_other_dc`;
  `engine/load/rules_db.do`, `engine/report/pensioner_inyear.do`); they are used and dropped in
  `prost_financing_by_class` (`engine/report/financing.do`).
- Correction: `balance` and `treasury_transfer` leave out the old-age pensions paid from the individual accounts
  (`dc_paid_accounts`): balance = revenue - (spending - dc_paid_accounts) - admin_costs. The part of the guaranteed
  pension paid by the state stays in. `spending` is unchanged. In `MEX_baseline` this takes 32.1% of the wage bill
  out of the Treasury transfer in 2104. Without a DC class, and with a second pillar (where spending was already that
  of the first pillar), nothing changes.
- Correction: `replacement_rate`, `income_adequacy`, `db_years_early`, `db_years_late`, `average_wage` and
  `reference_wage` of the Pensioner Totals and Breakdowns are weighted means over the records that have the value
  (replacement_rate and income_adequacy: also a pension above zero). Before: unweighted, the sum over all records /
  the number of records, so the base-year pensions, survivor pensions and lump sums (no value) entered with zero.
- `tests/unit/test_pension_report.do`: 30 checks (was 7); the runner loads `report/financing`. Expected unit-test
  total: 403 checks.

### 2026-12-06 — Intermediate tables (diagnostics): people of the country and of the scheme
Decision of Marola, 6 Dec 2026: intermediate results by year, sex, single age, wage decile, pension class and type, in the
order of the PROST modules, to check that the projection is computed right before adding aggregates. Description:
`docs/diagnostics.md`.
- New module `engine/report/diagnostics.do`, called from `run_model.do` (setup, one call in each yearly loop, export at
  the end). Off unless the scenario sets `run.outputs.diagnostics: true` (schema and compiler: `diagnostics` in
  settings.csv, 0 by default). Off, every program exits at once; on, the projection does not change (a copy of the
  data in a frame, no random draws, the order of the rows untouched).
- Tables `Diag-1-Population`, `Diag-2A` to `2E` (affiliates by age, by decile, by age group and decile; pensions by age
  and by decile at retirement) and `Diag-0-Checks` (flow identities of affiliates and pensions, deaths against the
  mortality rates, coverage, new pensions against those who left the affiliates, life expectancy against the mortality
  rates).
- `scenarios/MEX/baseline_diag.yaml`: the Mexican baseline with the switch on (same seed and horizon).
- Found while building it, not changed: `samplesize` of the affiliate report is the sum of the weights, not the number
  of records; `num_inactive` is years of inactivity (weight x months without contribution / 12), not people; the
  affiliate averages (`los`, `loa`, `wage`, `contribution_density`) are unweighted means over all records
  (`report/affiliate_inyear.do`); `population_total` of the affiliate breakdowns is the country total of the year in
  every row.
- `tests/unit/test_diagnostics.do`: 74 checks. Expected unit-test total: 477 checks.
- After the first run (`MEX_baseline_diag`, 80 years, 6 Dec 2026): (1) the affiliate tables use the class at the start of
  the year, since the option right moves DB retirees who take the DC pension to DC before the report (96 records broke
  the carry-over check by class, net zero at each age), with the new column `retired_option_dc`; (2) the deaths checks
  look only at cells where at least 5 deaths of records are expected (one death of a record of weight 100 at an age of
  low mortality gave z = 4.7); (3) new column `deaths_no_rate`: the mortality table ends at 100, a person aged 101 has
  no rate and dies for sure in the draw (10,100 pensioner deaths in 2025, 129,800 in 2100). No check: Marola does not
  need mortality above 100.

### 2026-12-07 — Conservation of rights for the DB old-age pension (option, off by default)
Decision of Marola, 7 Dec 2026, after the runs with the v2 Mexican base year: about two thirds of the new 1973-law
pensions came from members with no contribution in the year. Mexico, 1973 law, art. 182-183.
- New rule key `eligibility.insured_condition` of a DB scheme (schema and compiler): `insured_within`
  (`share_of_service`, `min_months`), `kept_if_met_while_insured` (true/false), `restored_after_return` (one or two
  steps). Absent = no condition, as before. Settings `db_ic_on`, `db_ic_share`, `db_ic_min_months`, `db_ic_keep_met`,
  `db_ic_restore_y1`, `db_ic_restore_m1`, `db_ic_restore_y2`, `db_ic_restore_m2` (`db_ic_on = 0` when absent). A funded
  DC scheme with the key is refused.
- New module `engine/blocks/insured_condition_db.do` (program `prost_db_insured_condition`), called once a year right
  after `prost_eligibility_db`. A DB member keeps the right to the pension while insured: contributed this year, or
  months since the last contribution <= max(share x service, min months), and no new service owed after a return
  from a long absence. With `kept_if_met_while_insured`, the right is kept for good once the age and the service are
  met while insured, or were met at the last contribution (age then = age - months since / 12, at least the earliest
  pension age of the scheme). Otherwise `db_pension_elig` is set to 0 for that year. Counters `oa_idle_months`,
  `oa_wait_months`, `oa_acquired`; the first value of the months since the last contribution is the base file's run
  of months not worked (`setup/baseyear_affiliates.do`), as for the survivors. The log prints, each year, the DB
  members with the age and service and those without the right.
- Not changed: the pension expected next year (`expected_benefit_next_year`, used by `behaviour: when_eligible`) does
  not apply the condition; "no hope of a pension" (`leave_if_no_hope_of_pension`) looks at age and service only.
- Every scenario of the repository compiles to the same tables as before (33 scenarios; settings differ only by the
  new keys, all off).
- Test copy: `scenarios/MEX/conservation_tests/rules_MEX_conservation.yaml` (the Mexican rules plus the block:
  a quarter of the service, at least 12 months, kept if met while insured, 26 weeks after 3 years out, 52 after 6) and
  `scenarios/MEX/conservation_tests/MEX_v2_rates_cons_diag.yaml` (v2 base year, table B', diagnostics on). The main
  Mexican rules are not changed.
- `tests/unit/test_insured_condition.do`: 32 checks. Expected unit-test total: 509 checks.
### 2026-12-07 — Pensioners still in the base-year affiliate file (option, off by default)
Decision of Marola, 7 Dec 2026, after the run MEX_v2_rates_cons_diag (B' and conservation of rights: 467 thousand new
1973-law pensions in 2025 against 306 thousand awarded by IMSS in 2024). In the 2020 affiliate microdata, members aged
60-65 with no contribution and 500 weeks or more are about as many as the old-age pensioners of the same ages (685
against 719 thousand): most are probably already pensioned and still in the affiliate register, so the model counts
them twice (pensioner stock, and affiliates who retire again). The two files have no common key.
- New scenario key `data.pensioners_in_affiliate_file: {share: 0-1}` (schema and compiler). Setting `pia_share`
  (0 when absent = off).
- New module `engine/setup/pensioners_in_affiliates.do` (programs `prost_pensioners_in_affiliates`, `prost_pia_rules`,
  `prost_pia_remove`), called in `setup/baseyear_affiliates.do` right after the base-year data are loaded and grown,
  before any total of the affiliates. In each age x sex cell of the base year: candidates = DB members with no
  contribution in the base year who meet the old-age conditions with the rules of the first projection year (normal
  age with the minimum service, or an early route) and could have claimed (conditions met at the last contribution, or
  right still there at the earliest age under `eligibility.insured_condition`; everyone without that rule); removed =
  min(candidates, share x old-age DB pensioners of the cell in the pensioner file), longest able to claim first, ties
  at random. Writes `1_PROSTv2-<scenario>-Base-pensioners-in-affiliate-file.csv`. The header of the module explains
  the option on and off.
- Not handled: pensioners who work and contribute (active in the affiliate file).
- Every scenario of the repository compiles to the same tables as before except the new setting (`pia_share,0`); the
  new Mexican test scenario has 1. Engine: with `pia_share` 0 or absent the program exits at once (same results).
- Unit tests: `tests/unit/test_pensioners_in_affiliates.do`, 17 checks (A1-A17).
- Test scenario: `scenarios/MEX/pia_tests/MEX_v2_rates_cons_pia_diag.yaml` (MEX_v2_rates_cons_diag plus share 1).
  Expected from a Python mirror of the rule on the v2 base file: of 1.61 million inactive DB members aged 60-74 who
  meet the age and the service, 1.27 million could have claimed, 1.18 million are removed (60-64: 0.48; 65-69: 0.49;
  70-74: 0.21), 0.09 million candidates stay (mostly at 60: the aggregates have no old-age pensioners at 60).

### 2026-12-07 — Correction to the conservation of rights (kept for good)
Found in the review of the run MEX_v2_rates_cons_pia_diag; correction of the option added the same day (Marola).
- `engine/blocks/insured_condition_db.do`: with `kept_if_met_while_insured`, the right is now kept for good when the
  earliest pension age was reached while still insured at any time since the last contribution:
  (earliest age - age at the last contribution) x 12 <= max(share x service, min months), with the service and no new
  service owed. The first version kept it only when the age had been reached at the last contribution itself, so a
  member who stopped before the age, reached it within the limit and whose limit had passed by the base year lost the
  right (Mexican v2 base file: about 176 thousand inactive DB members aged 60-74). The original condition is kept as a
  comment. In the projection years the yearly check already caught these cases; the difference is the base-year stock.
- With `data.pensioners_in_affiliate_file` on (share 1), almost all of them are removed from the affiliates (about 3
  thousand stay), so that run changes little; runs with the conservation of rights and without that option change more.
- Unit tests (`tests/unit/test_insured_condition.do`): I3 now expects eligible and kept (60 reached 36 months after
  leaving, limit 50; the first version expected not eligible), I4 changed to a member whose limit passed before 60, new
  I15 (limit passed before 60: not eligible) and I16 (the base-year case: eligible, kept). 36 checks (32 before); suite
  530.

### 2026-12-07 — Intermediate tables, blocks 3 to 7 (money and indicators)
Request of Marola (all the stages; on 6 Dec only blocks 1 and 2 were built). Same switch (`run.outputs.diagnostics`),
same rules (sums and `n_records`, total rows, the projection does not change).
- `engine/report/diagnostics.do`: the yearly sums now carry the money of each record (`prost_diag_aff_money`,
  `prost_diag_pen_money`); new program `prost_diag_dc_start` keeps the account balances right before `prost_funded_dc`
  (frame, id and iacc only; `run_model.do` calls it there when the scheme has a funded DC class); new
  `prost_diag_money_export`, called by `prost_diag_export`. New files: 3A and 3B wages (by age; by decile of the year),
  4 accounts (by age), 5A and 5B pension amounts (by age; by decile at retirement), 6 flows (with the columns of
  Financing.csv), 7 indicators (dependency, benefit ratio, coverage, replacement rate of the new pensions, and the IMF
  decomposition of old-age spending over the wage bill). Tables 2A to 2E unchanged.
- New checks: `accounts_accumulation`, `accounts_carry`, `pension_amounts_flow` (DB), `flows_wages`,
  `flows_contributions`, `flows_spending` (only when Financing.csv is in the outputs folder), `indicators_decomposition`.
- Not covered: second-pillar contribution base in `flows_wages` (left out of the check when `tier2_on`); the payers of
  the DC pensions (`dc_paid_*`) and the death grant are shown from Financing.csv only.
- Unit tests (`tests/unit/test_diagnostics.do`): D3 wage bill (3 checks), D5 two more checks and 12 checks written,
  new D6 (23 checks); 102 checks in the file; suite 558.
- `docs/diagnostics.md` describes the new tables and checks.

### 2026-12-07 — Correction to block 3: members at the DC ceiling
Found in the run MEX_v2_rates_cons_pia_diag of 7 Dec (Diag-0: flows_contributions 80 of 80 years outside, largest
relative difference 0.155; all the other new checks passed). `dc_at_ceiling` of the diagnostics compared wages with
`${dc_covered_wage_max}` at the time of the report, after `prost_threshold_indexation` had grown it for next year, so it
counted 12% to 16% fewer members than Financing.csv. `prost_diag_dc_start` now keeps the year's ceiling
(`diag_dc_ceil_<year>`), and `prost_diag_aff_money` uses it (original lines kept as comments). Unit test D6: the ceiling
is raised to 7,000 after `prost_diag_dc_start 2030`, so the old code makes flows_contributions fail. Checks in the file
and suite unchanged (102; 558).

### 2026-12-07 — Correction 15: UMA of 2027-2031 on the inflation of the macro file
Check of the SM and UMA series against the macro assumptions of the Mexican runs (`wage_growth_MEX.csv`: inflation
3.349% in 2026 and 3% from 2027, real wages 2%, so wages 5%; the run MEX_v2_rates_cons_pia_diag shows average wages
growing 4.7% to 5.0% a year).
- **SM: not changed** (decision of Marola, 7 Dec 2026). 6% a year in 2027-2031 is 3% real, one point above wages; after
  2031 each amount in SM grows with wages, so the ratio of the SM to the average wage stays constant. A path to 2.5
  basic baskets in 2030 (about 9.6% a year with this inflation) was discussed and not adopted. The source, TODO
  before, is now `sm_series`.
- **UMA: corrected.** 2027-2031 were 120.38, 124.59, 128.95, 133.46, 138.13 (2.6%, then 3.5% a year). The law updates
  the UMA with the INPC of the year before, so they are now 121.24, 124.88, 128.63, 132.49, 136.46 (UMA of the year
  before x (1 + inflation of the year before), rounded to the cent). 2023-2026 are the official values (2026: 117.31,
  DOF of 9 Jan 2026). Source `uma_series`.
- The cuota social amounts of 2027-2031 (correction 13: amount of 2023 x UMA of the year / UMA of 2023) are recomputed
  with the new UMA; each changed line keeps the old value as `# was`.
- Files: `rules/MEX/rules.yaml` and `scenarios/MEX/conservation_tests/rules_MEX_conservation.yaml` (the rules of the
  conservation and pia runs). Not changed: the test copies in `survivor_tests`, `multipillar_tests`, `marola_tests` and
  `tests/golden`.
- Checked: both files valid; compiled tables of MEX_v2_rates_cons_pia_diag before and after: only `db_wage_units`,
  `dc_wage_units`, `dc_government_subsidy` and the long listing change; `tests/test_schema.py` gives the same result
  before and after. No engine file changed; the Stata unit tests do not read these files.
- Left as it is, to note: after 2031 the amounts in UMA follow their own rules. The guaranteed pension grows with
  prices (the law), but the contribution ceiling (25 UMA), the wage bands of the employer rates and the cuota social
  grow with wages, so they go from 3% a year in 2031 to 5% from 2032.

### 2026-12-07 — Mexico: contributors of the base year counted in December (v3 base-year file)
Question of Marola on the run MEX_v2_rates_cons_pia_diag: how can there be so few inactive affiliates? Checked against
the microdata (2020, 416,869 persons), the client's aggregates and outside sources (Banco de México, CONSAR, IMSS).
- **What was wrong.** The aggregates count the contributors of December (22.2 million, the IMSS figure of insured
  jobs). The generator gave that number to the persons who contributed in ANY month of the data year
  (`ever_contr = max(dens)`), who contribute 9.8 months on average. In the microdata 40.3% of the persons contribute in
  December, 49.9% in at least one month and 50.1% in none; persons with a contribution in the year are 1.24 times
  those contributing in December. So the base year had 18.1 million contributors on average (IMSS: about 22.1 million)
  and 22.2 million persons with a contribution in the year (about 27 million). This is open question M4
  (`contributors_are_december`), deferred until now.
- **The v2 file made it worse.** `Mexico/Code/00009` (6 Dec) replaced the non-contributor shares of the aggregates with
  the share of persons with no contribution in the whole year, and scaled with the persons who contributed in any
  month: 44.7 million affiliates. The shares typed in the aggregates are the December shares of the microdata from
  age 20 to 55 (not contributing: 0.52 and 0.52 at age 30, 0.64 and 0.63 at age 40, 0.62 and 0.63 at age 55); they
  differ from the microdata only from age 56 (0.65 to 0.90, the spike at 60).
- **Change (Mexican copies only; the generic generator is not touched).**
  - `Mexico/Code/00009`: local `ref_month = 12`. Contributors and non-contributors of the microdata are counted in
    December. numA = contributors of the aggregates + S x persons not contributing in December, S = contributors of
    the aggregates / persons contributing in December, ages 25-54, by sex. Writes
    `001-Data Aggregates - affiliates from microdata v3.dta` and `inactive_share_by_age_MEX_v3.csv`. Also: the
    contributors of the aggregates are kept for the totals shown on screen (before, `contr` was read there as the short
    name of `contributors`, the persons of the microdata; no file was affected).
  - `Mexico/Code/00010`: local `contr_ref_month = 12`. A contributor is a person who contributes in December; the
    persons who contributed in other months only are in the other group and keep their months and wages. The mean
    wage that is scaled to the target is that of the contributors. Only the clones made for cells without
    non-contributors have their months set to 0. New Section 3c: a cell with persons but no contributor in December
    takes the contributors of the nearest age (men aged 16: one person in the microdata). Verification and Section 9
    count the contributors in December; five columns added to the table (`synthetic_vs_microdata_MEX_v3.csv`).
  - `Mexico/Code/00011`: converts the v3 file and shows its totals.
  - `ref_month = 0` and `contr_ref_month = 0` give the files of 6 Dec (v2). Every changed line keeps the original as a
    comment.
  - New scenario `scenarios/MEX/pia_tests/MEX_v3_rates_cons_pia_diag.yaml`: as MEX_v2_rates_cons_pia_diag with the v3
    file. Compiled tables: only the name, the description and the affiliates file differ.
- **Expected from the Stata run** (replica of 00009 and 00010 at the person level in Python, on the same microdata):
  S = 117.22 (men) and 135.58 (women); affiliates 54.6 million (men 30.51, women 24.09); contributing in December
  22.20 million; with a contribution in the year about 27.2 million; none in the year about 27.4 million (50%);
  average contributors about 22.3 million; employment rate of the base year about 0.409 (v2: 0.405 of 44.7 million).
  545,956 records, 416,608 of the 416,869 microdata persons used, no clones. DB class 11.2 million, DC class 43.3
  million.
- **Not changed.** The engine, the affiliation rates and the employment target (0.453; it equals the share of the year
  contributed by the persons of the panel in 2015 and 2016). No Stata was run here: the do-files were checked by
  reading and with the replica.
- **Known and left.** Ages 16-17: the aggregates have about 150 thousand contributors and the microdata 15 persons, so a
  few persons are copied many times (men aged 17: 14 persons for 1,012 records). The numbers use the 2020 pattern
  of months (a pandemic year); with the December share of 2019 (43.7%) the affiliates would be about 51 million.

### 2026-12-08 — Update 22: options for the points of the Mexican review (all off by default) and scenario v4
Points of the project note "Mexico baseline: scoreboard of the review" (7-8 Dec 2026) after the run MEX_v3_rates_cons_pia_diag. Every new
option is generic and off by default; with it off a run gives the same results as before (checked on the compiled
tables of MEX_v3_rates_cons_pia_diag, MEX_baseline, ALB_baseline and MOZ_old_wages: only the new settings rows with
their default values differ, plus the survivors' start of the Mexican rules below). Every changed line keeps the
original as a comment.
- **labour_market.target_hold_base_rate** (I1/N2): the employment target of every year is the rate of the base-year file
  (mean months / 12, after the records taken out). `setup/baseyear_affiliates.do` computes the rate also when the option
  is on; `sim/roll_forward.do` uses it as the target (it overrides the ramp; the turnover target is still the file's).
- **labour_market.entry_within_population** (N1): new program `prost_entry_within_population` in
  `sim/new_affiliates.do`. New rows of a cell of age x sex are kept up to population - affiliates alive at the start of
  the year who reach that age; the number kept is floor(room / weight + u) with one draw per cell; the rows kept are a
  random draw within the cell. The draw is done in frames: the order of the data does not change and only new rows are
  dropped. Open mode only. Pensioners who left the affiliate data are not subtracted. Unit test
  `tests/unit/test_entry_within_population.do` (E1-E7).
- **labour_market.first_year_start_state: reference_month** (C1): in the first projection year a continuing affiliate
  starts the year employed if he contributed in the reference month of the base-year data (base-file variable
  `contr_ref`, 0/1; the run stops if it is missing). `sim/labour_market_and_wages.do`.
- **data.pensioners_in_affiliate_file.max_eligible_file** (N7): optional cap on the eligible DB members of a cell of
  base-year age x sex (columns age, gender, max_eligible). Eligible = DB, alive, meet the old-age conditions at their
  age of the first projection year and kept the right (contributors included). After the removal by share, further
  candidates are removed in the same order while the eligible left are above the cap; contributors are never removed.
  The option also runs with share 0 when the file is given. The table of the option gets four columns (eligible,
  max_eligible, removed_cap, eligible_left) only when the file is given. `setup/pensioners_in_affiliates.do`; unit
  tests A18-A25.
- **survivor_behaviour.dc_in_service_factor** (I4): factor on the claim and parents' rates (also those of
  older_deaths) of the DC survivor pensions of deaths in service, and on the probability that a pension is due (the
  rest of the deaths leave the account to the heirs). `blocks/survivors_dc.do`. With 1 the rates are passed as read.
- **Correction, `blocks/disability.do`**: the recent-contribution test read `spell_length` as the months since the last
  contribution, but it is the length of the last spell WORKED (kept in an idle year; 0 in the base year for those who
  did not contribute), so every non-contributor with a short or no spell was covered. It now uses the months since the
  last contribution kept by the conservation-of-rights blocks (`oa_idle_months`, else `surv_idle_months`); without
  those blocks the old test is kept (Albania and Mozambique: no change). A proper counter for every run is still to do.
- **Mexican rules, `rules/MEX/rules.yaml`** (C1): survivors of a pensioner start in the year of death in both schemes
  (`after_pensioner_death: year_of_death`, was `year_after_death`; the engine does not pay the deceased in the year of
  death, so the family received nothing that year). The copy `scenarios/MEX/conservation_tests/rules_MEX_conservation.yaml`
  is kept as it was, so the v2 and v3 runs can be repeated.
- **New rules `scenarios/MEX/v4_tests/rules_MEX_v4.yaml`**: the conservation copy plus the survivors' start above and
  the 1973-law disability pensions on (C4, rough calibration, decision of Marola of 8 Dec 2026): 150 weeks (art. 131),
  the old-age amount of art. 167 with no reduction, contributors of the year only. Not modelled: the minimum pension
  (the engine's disability minimum is a share of the contribution floor, 0 in Mexico), the care and family supplements,
  the higher mortality of disability pensioners, the 1997-law disability pensions (stage D3).
- **New scenario `scenarios/MEX/v4_tests/MEX_v4_diag.yaml`**: v3 with the options above (target held, entry within the
  population, cap file, start from December, DC factor 0.25, disability on). Compiles.
- **Mexican do-files**: `00010` change 5 (Section 3d, N5: a group of the pool with fewer than 30 persons also takes the
  persons of the nearest ages; only men aged 16 and 17 in the microdata); `00011` change 4 (variable `contr_ref`,
  December contributor); new `00013` (cap file from table B': at_risk x 305,625 / 894,869, base-year ages 60-74;
  writes `Defaults/retirement/max_eligible_MEX_base_age.csv`); new `00014` (incidence of the IMSS valuation 2022,
  table V.6, read at 13 ages and interpolated on the log; writes `Defaults/disability/disability_incidence_MEX.csv`;
  the values are to be checked against the printed table).

### 2026-12-08 — Update 23: law split by cohort, accounts of DB members at the award, backlog of the base year (all off by default) and scenario v5
Decisions of Marola (8 Dec 2026): solutions that work for any country, in the engine where possible and in the
pre-processing otherwise. With the new options off, the compiled tables of MEX_v3_rates_cons_pia_diag, MEX_baseline,
ALB_baseline and MOZ_old_wages differ only by three new settings rows at their defaults. Every changed line keeps the
original as a comment.
- **data.no_hope_backlog: remove** (C1): new module `setup/no_hope_backlog.do` (program `prost_no_hope_backlog`, called
  by `setup/baseyear_affiliates.do` after the pensioner removal). With the rules of the first projection year it takes
  out the members who could no longer get a pension before it: alive, service missing > 0, and age >= the oldest age
  of claim, or (with leave_if_no_hope_of_pension) service missing > months left to that age. These are the members the
  engine would send out in the first year whatever they contribute. Writes `Base-no-hope-backlog.csv` (age, sex, class,
  removed, of them contributing, balances). No random number. Unit test `test_no_hope_backlog.do` (B1-B13).
- **Rules `<db scheme>.account_at_award`** (I3; `paid_to_member_share`, `rest_to: government`, `source`): new block
  `blocks/db_account_at_award.do`. For members awarded the DB old-age pension (still DB after the option right,
  balance > 0): `db_acct_member` = share x balance, `db_acct_gov` = the rest. Not in `pension_lumpsum` (kept for those
  who leave without a pension). Yearly totals in Financing.csv (`db_acct_awards`, `db_acct_to_member`,
  `db_acct_to_government`); the transfer to the government is added to `balance`. `run_model.do` loads the block and
  calls it after `prost_top_up_and_lump_sum`; `report/financing.do` calls `prost_db_account_financing` after balance.
  Unit test `test_db_account_at_award.do` (A1-A9).
- **Pre-processing, class split by cohort** (I5): `Mexico/Code/00010` change 6, local `class_split_file`. The share of
  class 1 among the contributors of each cell comes from a file in the year of its data, moved by cohort to the base
  year; the DB class still goes to the longest observed affiliation; non-contributors take `share_old_noncontr` or
  `share_old`. Outputs v5. New `00015` builds the Mexican file from the IMSS insured workers by law of December 2018
  (`Desagregacion_activos_97_73.xlsx`; 5-year groups, interpolated between midpoints):
  `Inputs/Defaults/class_split/class_split_MEX_2018.csv`. `00011` change 5 converts the v5 file. Expected with the
  aggregates of v3: class-1 contributors 4.05 million against 3.33 million with the aggregates (about 40.5 against 33.3 thousand in the 1% sample shown on screen) (share
  at 55-59: 0.76 against 0.94; 60-64: 0.74 against 0.99; 45-49: 0.43 against 0.08).
- **Validator** (`tools/prost_rules.py`): `data.no_hope_backlog` is not a file; `data.pensioners_in_affiliate_file.
  max_eligible_file` is now checked to exist.
- **Schemas**: `scenario.schema.json` (`data.no_hope_backlog`), `rules.schema.json` (`account_at_award`).
- **New rules `scenarios/MEX/v5_tests/rules_MEX_v5.yaml`** (v4 rules + `imss_db.account_at_award`: 0.324 to the member,
  source `shcp_requests_2021`) and **scenario `scenarios/MEX/v5_tests/MEX_v5_diag.yaml`** (v4 + v5 base file +
  `no_hope_backlog: remove`). Compiles.
- `docs/adding_a_country.md`: table of the optional files and switches for registers that are not clean.

### 2026-12-08 — Update 24: claims of members without the service (off by default) and scenario v6
Decision of Marola (8 Dec 2026): one run with everything, so the Mexican rates are set by the engine in the first
projection year instead of from an earlier run. With the option off, the compiled tables of the existing scenarios
differ only by four new settings rows at their defaults; Diag-2A has two more columns for every run with diagnostics.
- **retirement.claim_without_service** (N8): new program `prost_claim_without_service` in `sim/retirement.do`, called
  at the end of `prost_retirement`. Members not eligible (lacking the service) at the earliest age of claim of their
  scheme (`retirement_age`), with no contribution in the year (`who: not_contributing`, default), leave with their
  balance with a yearly probability by sex and age: `rates_file` (gender, age, rate) or `counts_file` (gender, age,
  count; in the first projection year rate = min(count / members at risk, 1), kept for later years and written to
  `Base-claim-without-service-rates.csv`). Random draws only for the members at risk and only when on. With the option
  on, `leave_if_no_hope_of_pension` is not applied (nobody leaves with the balance before the earliest age of claim);
  the oldest age still sends everyone out; `setup/no_hope_backlog.do` then counts only the members past the oldest
  age. Unit test `test_claim_without_service.do` (C1-C13); the runner loads `sim/retirement`.
- **Diagnostics** (`report/diagnostics.do`): Diag-2A columns `claim_risk` (alive, at the age of claim, not eligible, no
  contribution in the year) and `claim_left` (those of them who left).
- Schema, compiler settings (`cws_on`, `cws_data`, `cws_mode`, `cws_who`) and validator (the file is checked).
- `Mexico/Code/00016` (new): counts of the pension claims refused in 2021 by sex and age 60-74 (`December2021_negdas.dta`;
  80,373; smallest cell 198): `Inputs/Defaults/retirement/claims_refused_MEX_2021.csv`.
- **Scenario `scenarios/MEX/v6_tests/MEX_v6_diag.yaml`**: v5 plus `claim_without_service` with the 2021 counts. Compiles.
  The comment of MEX_v5_diag on the 83,223 refusals now says SHCP file (it said IMSS).
- `docs/adding_a_country.md`: row for the new option.
- **Correction (first run of MEX_v6_diag, 8 Dec 10:18: "year not found", r(111), first projection year, stage 1)**:
  `prost_entry_within_population` loaded the population file with `use age gender pop if year == ...`, which does not
  load `year`, the variable of the condition. Now `year` is in the list.
- **Correction (second run, 10:21: "_ecap_drop not found")**: the drop flag is copied back from the frame with
  `frget ecap_drop = ecap_drop, from(...)` (the form used elsewhere in the engine) and without a leading underscore.

### 2026-12-08 — Update 25: decisions on run v6 (all off by default) and scenario v7

Decisions of Marola (8 Dec 2026, 13:10) on the review of run MEX_v6_diag. Every option is off by default; other
countries do not change.

- **Cap on the eligible by total and sex** (`setup/pensioners_in_affiliates.do`): scenario key
  `data.pensioners_in_affiliate_file.max_eligible_by` (`age`, default; `sex_total`). With `sex_total`, for each sex the
  total excess over the cells of the cap file, max(eligible - cap, 0), is shared among the cells above their own cap in
  proportion to their excess and removed in the same order as before. Run v6: men had 479,200 eligible against a cap of
  479,202, but younger, so the cap by age removed 45,600 men aged 60-61; women 243,500 against 161,507. Replicated on the
  v6 table: men 0 removed, women 33,000 (as in v6). Unit tests A26-A29.
- **Members without the service past the oldest age** (`sim/retirement.do`, `sim/labour_market_and_wages.do`,
  `blocks/employment_targets.do`, `setup/no_hope_backlog.do`): scenario key
  `retirement.claim_without_service.after_oldest_age` (`exit`, default; `keep`). With `keep`, members not eligible
  for a pension stay affiliated past `too_old_to_retire` with their balance; they claim it each year at the rate of the
  last age of the claims file, by sex, up to age 120 (in the counts mode, cells above that age are not calibrated and
  not written to `Base-claim-without-service-rates.csv`); they take no part in the labour market (`lm_out`: out of the
  employment anchor, also with group targets, no month of work); `no_hope_backlog: remove` does not take them out.
  Eligible members still leave at the oldest age. Run v6: 33 thousand left at 75 in 2025 and 75 thousand in 2030 (29%
  and 41% of the lump sums) against 3.4% of the 2021 refusals at 75 or more. Unit tests C14-C20, B14-B15.
- **Diag-0 coverage tolerance** (`report/diagnostics.do`): `run.outputs.diagnostics_coverage_tolerance` (default 0):
  the coverage check fails above 1 + the tolerance. Run v6: 6 cells up to 1.0011 (records of weight 100).
- Schema, compiler settings (`pia_max_by`, `cws_keep`, `diag_cov_tol`). MOZ and ALB baselines compile with the defaults
  (`age`, 0, 0).
- **GDP of Mexico** (pre-processing): `Mexico/Inputs/Defaults/gdp/gdp_MEX.csv` (GDP of 2024 at current prices, INEGI,
  33,506,847 million pesos; real growth of the IMF World Economic Outlook October 2026 for 2025-2031: 0.5, 1.5, 1.8,
  2.2, 2.1, 2.1, 2.1; 2.0% a year after 2031, the default of the generic pipeline) and `Mexico/Code/00017`, which fills
  the GDP columns of `macro_assumptions_MEX.csv` (copy kept as `macro_assumptions_MEX_before_gdp.csv`). The engine
  fills the later levels with the real growth and the cpi of the same file. `Mexico/Code/00016`: comment on ages 75+.
- **Scenario `scenarios/MEX/v7_tests/MEX_v7_diag.yaml`**: v6 plus `max_eligible_by: sex_total`,
  `after_oldest_age: keep`, `diagnostics_coverage_tolerance: 0.005` and `gdp_shares: true`. Compiles.
- Written as assumptions, no change in the model (decisions of 8 Dec 2026): one mortality table for everybody, as in
  PROST 15 (run v6: 142 thousand deaths of 1973-law old-age pensioners against about 75 thousand implied by IMSS data,
  1973-law survivor pensions 109 thousand against 72.7 thousand in 2025); 1973-law disability as a rough calibration
  (17.0, 14.0, 14.6, 13.5 thousand in 2025-2028 against 13,537); the minimum-pension flag of the diagnostics only for
  new awards (a limitation of the diagnostics); partial withdrawals for unemployment not modelled (30.7 bn pesos in
  2024).
- Written as assumptions on 8 Dec 2026, 13:36 (decisions of Marola: no patches for Mexico): new 1997-law old-age
  pensions 29.6 thousand in 2025 against about 42 thousand (CONSAR), -30%; the 1997-law class aged 60 has 5.6 years of
  service on average because the base-year file takes 2020 microdata for 2024 ages and gives that class the shortest
  observed affiliation. Entry and exit hazards of the steady-state models (Mexico/Code 00004): re-entry of 19-25% of
  the inactive a year against 10% in the panel (Mexico/Code 00005; 35% against 4.3% at 60+); the panel models are not
  used. Balance per 1973-law award about 498 thousand pesos in 2025, from the client's balances (aggregates of
  December 2024); the 2021 SHCP figure moved to 2025 gives 370-433 thousand.
  Contributors aged 60+ in 2025: 880 thousand (months / 12) against 841 thousand IMSS jobs in December 2024; no IMSS
  figure for 2025 (estimate with the 2022-2024 growth: about 860 thousand, +2%).
- Run MEX_v7_diag (8 Dec 2026): Diag-0 17 of 17; GDP shares filled (1973-law spending 1.83% of GDP in 2025, peak
  3.05% in 2038). Written as assumptions (decisions of Marola, 16:20): new 1973-law old-age pensions -17% in 2025 and
  -9% in 2026-2030 against IMSS 2024 (all at 60-64; 65+ within 5%); members without the weeks keep their account after 75
  (2.08 million affiliates alive aged 75+ in 2050; 18.5% of the lump sums at 75+ in 2050). Lump sums closed as calibrated
  (claims at 60-74 set to the 2021 refusals by construction).
- Written as assumption (decision of Marola, 8 Dec 2026, 16:39): 1997-law disability and survivor pensions of the
  base year, 17,100 and 35,000 in the pensioner file against 6,369 and 25,641 in the client's aggregates (December
  2024); excess about 1.8 bn pesos in 2025, 0.3% of spending. The pensioner file is used as it is.
- Closed on evidence: contributors 2025, 23.09 million against the 2025 average of IMSS month-end jobs, 22.49 million
  (+2.7%); ages 16-17 of the base-year file drawn from at least 168 persons (`synthetic_vs_microdata_MEX_v5.csv`).
- `docs/adding_a_country.md`: rows for the new keys.
- Entry rates and wage steps of Mexico from the current base-year file (8 Dec 2026, 17:00; no engine change):
  `Mexico/Code/00018` (copy of the generic step `Mozambique/Code/03`, with the folders of this repository, the v5
  base-year file, checks and a new output name, `affiliation_MEX_10_v5.csv`); `Mexico/Code/00003` reads the v5
  base-year file and writes `wage_steps_MEX_cross_v5.csv`. The earlier files are kept. Scenario
  `scenarios/MEX/v8_tests/MEX_v8_diag.yaml`: v7 with the two new files. Not run yet.
  Result of 00018 on the v5 file (8 Dec 2026, 17:08): sum of the rates over age 0.905 for men and 0.778 for women
  (earlier file 0.899 and 0.776); ages 15-19 -8.5% and -13.5%; ages 20-54 within -2% to +13%. Written as assumption
  (decision of Marola, 17:09): no first affiliation from the earliest retirement age of the country (`earliest_retirement_age` in 00018, set
  by country; Mexico 60); without it the v5 file
  gives rates up to age 73 (men 0.036, women 0.020 at 60-74).
- Unit tests corrected (8 Dec 2026, 17:20; the engine is not changed). First full run of the unit tests since updates
  22-25: 9 checks failed, all from the set-up of two tests. `test_no_hope_backlog.do`: the wage-band threshold of the
  test was 0, but a threshold is the upper limit of the band, so no DB member got a minimum service (B2, B4, B5,
  B9-B12, B14); now missing (one band for everybody). `test_entry_within_population.do`: E7 checked the frames with
  a command that does not exist; now `confirm frame`.

### 2026-12-08 — Update 26: accounts nobody claims (off by default) and scenario v9

Why. Actuarial review of run v7 (8 Dec 2026): with
`after_oldest_age: keep` (update 25) the members without the weeks kept their account for ever. 9.7 million members
aged 60 and over were waiting in 2050, affiliates were 45% of the population aged 65-74, and the average age at the
lump sum rose from 63.6 (2025) to 72.1 (2100). The claim rates themselves follow the data (83,223 refusals in 2021
against about 2 million members at risk). What was wrong is what happened to those who do not claim.

- New block `engine/blocks/unclaimed_accounts.do` (programs `prost_unclaimed_flag`, `prost_unclaimed_accounts`,
  `prost_unclaimed_financing`). Scenario keys `retirement.claim_without_service.unclaimed_from_age` (an age) and
  `unclaimed_balance_to` (`member`, the default, or `fund`). Members who are not eligible for a pension, have reached
  that age and did not contribute in the year leave the affiliates, after the claims of the year. With `fund` their
  balance is not paid to them: it is reported in Financing.csv (`unclaimed_accounts`, `unclaimed_to_fund`,
  `unclaimed_to_member`) and the balance of the scheme does not change. Claims made later against the fund are not
  modelled. Off when the age is absent: no variable is made and existing scenarios do not change.
- `engine/sim/retirement.do`: `prost_unclaimed_flag` called after `prost_claim_without_service`.
  `run_model.do`: the block is loaded, and `prost_unclaimed_accounts` runs after `prost_db_account_at_award`.
  `engine/report/financing.do`: `prost_unclaimed_financing` after `prost_db_account_financing`.
- Diag-2A, 2B, 2C: new column `unclaimed_out` (members who left this way). `retired_lumpsum` includes them, so the
  lump sums paid to members are `retired_lumpsum - unclaimed_out` when the balance goes to the fund. In Diag-5A the
  lump sums (`lumpsum_n`, `lumpsum_sum`) leave them out, because their lump sum is 0.
- `tools/engine_tables.py`: settings `cws_unclaimed_age`, `cws_unclaimed_to`. `schema/scenario.schema.json`: the two keys.
- Unit tests: `tests/unit/test_unclaimed_accounts.do` (U1-U14), added to `run_unit_tests.do`. Written without Stata:
  run the unit tests before the scenario.
- Scenario `scenarios/MEX/v9_tests/MEX_v9_diag.yaml`: v8 with `unclaimed_from_age: 70`, `unclaimed_balance_to: fund`,
  without `after_oldest_age: keep`, and `horizon: 36` (2025-2060). Mexico: decree of 1 May 2024 (Fondo de Pensiones
  para el Bienestar), balances of inactive accounts of IMSS workers aged 70 or more go to the fund; the Afores
  transferred 24.2 bn pesos by July 2024 (IMSS and ISSSTE accounts). The pension complement of the fund is not
  modelled. In 2025 the run transfers the stock of members aged 70-74 at risk in the base-year file (about 229
  thousand in run v7), a one-off to compare with that figure.
- `scenarios/MEX/v8_tests/MEX_v8_diag_2060.yaml`: v8 with horizon 36 (not needed once v9 is run).
- Not in this update: the split by law (280 thousand 1973-law members under 43), disability under both laws, the
  table of retirement by decile, and the doubtful items of the review.
- Evidence: note of 8 Dec 2026 on the unclaimed accounts (project documents).

### 2026-11-16 — Step 0.1: folder and frozen legacy copies
- Created `PROSTv2/` (`legacy/`, `docs/`, `tests/golden/`).
- Copied, unchanged, into `legacy/` (SHA-256 checked against the originals in `Mozambique/`):
  - `1 - PROSTv2 - Build projection database - MOZ.do` — `DF539449C2EF69166832034755A6BFED23FEE93C0207C0FD1A5B41DD8A4E86C1`
  - `1 - PROSTv2 - Build projection database.do` — `0297E123DFFB9FFAB723D535B64D1832DED85C9C7C577EE6E6DBDC25D8029729`
  - `1b - PROSTv2 - Output charts.do` — `C80E24AC2903288441B80F463BC53940990D543AA2614848E879FE61D7333F50`
- Nothing in `Mozambique/` or `Generic/` was edited.

### 2026-11-16 — Step 0.2: baseline do-files
- `tests/golden/build_baseline_dofiles.py` builds each baseline do-file from the frozen
  engine by changing header locals only; every change is written into the do-file as a
  comment (`BASELINE RUN SETTING (legacy value: …)`).
- `tests/golden/run_baseline_MOZ.do`: `simname`, `outdir`, `output_charts = 0`. Checked in
  the code that `output_charts` and `extended_output` draw no random numbers and do not
  sort the main data (they only copy data into frames or tempfiles).
- First attempt with `extended_output = 1` (person-year file) was stopped: the append of
  the 76 yearly files needed more than 20 GB of memory per run. **Decision (user, 16 Nov
  2026): no person-year file in the golden baseline.** The golden is the yearly reported
  aggregates plus the pension-level and final-year affiliate files. The option to export
  the person-year file (`extended_output`) must be kept in the restructured engine.
- `tests/golden/run_baseline_MEX.do`: the same engine with the Mexican settings of the
  master copy (18 header locals; listed in the manifest). Person-year output is off for
  Mexico (the file would exceed 10 GB at 80 years).

### 2026-11-16 — Step 0.3: documentation
- `docs/current_architecture.md`, `docs/parameter_inventory.csv`, `docs/open_questions.md`.

### 2026-11-16 — Step 0.4: golden baseline
- Golden outputs frozen in `tests/golden/MOZ` (10%, 2025–2100) and `tests/golden/MEX`
  (1%, 2025–2104). No errors in either log.
- Determinism: two independent Mozambique runs are identical in every file → regression
  tolerance is zero.
- Mexico: the current master copy reproduces the 11 Nov reference exactly, and the engine
  (MOZ copy with Mexican settings) reproduces the master exactly in all common files and
  columns. The Mexican golden is the engine's run.
- See `tests/golden/MANIFEST.md` (run commands, changed locals, comparisons, checksums of
  inputs and outputs, headline figures, what the golden does not cover).
- Snapshot: `_snapshots/2026-11-16_checkpoint0.zip` (code and documents, no data).
- Left behind: an empty folder `tests/golden/MOZ_run2` that OneDrive would not let me
  delete; it can be removed by hand.
- `tests/golden/compare_runs.py`: file-by-file comparison of two runs.

### 2026-12-08 — Update 27 (Mexico v10: the minimum for results that make sense; one new option, off by default)

Decision of Marola of 8 Dec 2026 after the review of run MEX_v9_diag: a member who retires takes everything; without the
right to a pension the balance is paid as a lump sum; affiliates and contributors stay stable over time, and a change of
the share of the population that contributes is an assumption of the user, not a result of the base-year file.

- New option `labour_market.contributors_over_population` (`engine/blocks/coverage_targets.do`; off by default, existing
  scenarios unchanged). The employment target of each group of sex and age is its contributors (months worked / 12) over
  the population of the group, held at the share measured in the first projection year; `yearly_change` states an
  assumed change. Before, the target was only a share of the affiliates, so the contributors followed the number of
  affiliates of each generation (run v9: women from 20.6% of the population aged 15-64 in 2025 to 26.3% in 2060).
  - `engine/sim/labour_market_and_wages.do`: the anchor by group from the second projection year
    (`prost_anchor_coverage`) and the measure after the labour-market step (`prost_coverage_measure`), both marked.
  - `run_model.do`: block loaded. `tools/engine_tables.py`: settings `lm_cov_*`. `schema/scenario.schema.json`: the key.
  - `tests/unit/test_coverage_targets.do` (C1 to C16: the shares, the targets, a member left out, the assumed change,
    age groups, one group for everybody), added to `run_unit_tests.do`. The anchor itself is not unit-tested.
- `scenarios/MEX/v10_tests/MEX_v10_diag.yaml`: v9 with four changes, marked [v10].
  - Members without the weeks take the balance when they retire (Ley del Seguro Social, arts. 154 and 162), at the
    retirement rates of the eligible members by sex and age (`retirement.claim_without_service.rates_file`, written by
    `Mexico/Code/00019`); the few who have not claimed at 70 are paid at 70 (`unclaimed_balance_to: member`).
  - Base-year file v6 (`Mexico/Code/00020`): the 1973-law members who were under 15 in 1997 moved to the 1997 law.
  - Rules `scenarios/MEX/v10_tests/rules_MEX_v10.yaml`: the v5 rules with the guaranteed pension paid from the account
    first and by the Federal Government when it runs out (`paid_when: account_exhausted`,
    `stock_paid_by_government: true`; arts. 171 and 172). The option existed since 23 Nov 2026 and was off.
  - Contributors over the population by sex and age group (15-29, 30-44, 45-59, 60-64) held at the shares of 2025.
- Not changed, on purpose: the amount of the 1973-law pensions (average wage of 250 weeks without revaluation, wage
  groups in minimum wages, factor 1.11, family supplements, yearly bonus), the growth of the UMA bands after 2031,
  invalidity under the 1997 law, the mortality of pensioners, the return of the accounts.
