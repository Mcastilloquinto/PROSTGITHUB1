# PROSTv2 — instructions for AI assistants (and new contributors)

PROSTv2 is a pension microsimulation model in Stata. It projects, person by person and year by
year, the affiliates and pensioners of a country's pension schemes, and reports contributors,
pensions, spending and financing. Countries so far: Mozambique (MOZ, one DB scheme) and Mexico
(MEX, a DB and a funded DC scheme with an option right).

Read this file first. Then `docs/methodology.md` (what the model computes),
`docs/block_library.md` (what a rule spec can say), `docs/variable_dictionary.md`,
`docs/adding_a_country.md`, and `docs/open_questions.md` (what is undecided or suspect).

## Rules that are not negotiable

1. **Behaviour-preserving.** A change that is not meant to change results must leave the golden
   baselines identical (tolerance zero; the model is deterministic). A change that is meant to
   change results needs the user's approval, a `CHANGELOG.md` entry saying so, and a deliberate
   golden update.
2. **No rule value in a `.do` file.** Every pension rule is in `rules/<ISO3>/rules.yaml`, every
   assumption and run setting in `scenarios/<ISO3>/<name>.yaml`, each with a `source`
   (`TODO: source` is allowed and is listed by the compiler). Numbers that belong to the engine
   itself are in `engine/constants.do` and nowhere else.
3. **Deterministic.** One seed, from the scenario. The order of the program calls in
   `run_model.do` is the order of the random draws: moving, adding or removing a draw changes
   every number after it. Never add a `runiform()`, `sample`, or an unstable `sort` to an existing
   path without saying so.
4. **Never guess silently.** If something is ambiguous, ask, or record it in
   `docs/open_questions.md`. Suspected errors are recorded there and fixed only when the user says so.
5. **Small steps.** There is no git. Each step gets a `CHANGELOG.md` entry; each checkpoint a zip
   in `_snapshots/` (code and documents, no data).
6. **Run all tests before saying a change is done** (`powershell -File tests\run_all.ps1`), and report what they show.
7. **Do not edit** `../Mozambique/`, `../Generic/`, `legacy/`, or anything under `tests/golden/`
   except through the scripts made for it (or when the user asks). Mozambique has the same layout as Mexico and
   Albania since 24 Nov 2026: `Code`, `Data` (raw), `Docs`, `Inputs`, `Outputs`. The golden files change only when the user asks.

## Layout

| Path | What |
|---|---|
| `run_model.do` | Entry point. Defines the programs, then calls them in order. Orchestration only. |
| `engine/constants.do` | Engine constants (numerical safeguards, unit conversions). |
| `engine/load/` | Read the scenario settings, the data and the compiled rule tables. |
| `engine/setup/` | Build the base-year affiliates and pensioners. |
| `engine/sim/` | Yearly affiliate loop: entry, ageing, death, work and wages, retirement, exit to pension. |
| `engine/blocks/` | Pension rules: eligibility, reference wage, accrual, minimum and maximum, DC account, survivors, indexation, option right. |
| `engine/pens/` | Yearly loop over pensions in payment. |
| `engine/report/` | Yearly tables, financing report, exports, charts call, timing. |
| `engine/programs/` | Shared programs: `prost_survivors`, `prost_tempfile`, Mata functions. |
| `rules/<ISO3>/rules.yaml` | Legal rules of a country (schemes built from the block library). |
| `scenarios/<ISO3>/*.yaml` | Assumptions, data files and run settings of one run. |
| `schema/` | JSON Schemas of the two YAML formats. |
| `tools/prost_rules.py` | `validate` and `compile` (YAML → `build/params/<scenario>/*.csv`). |
| `tools/engine_tables.py` | The mapping from the spec to the tables and settings the engine reads. |
| `tools/one_off/` | Scripts that made past changes. Audit trail; do not rerun. |
| `tests/golden/` | Golden scenarios, frozen rules and inputs, golden outputs, `compare_runs.py`, `MANIFEST.md`. |
| `tests/reference/` | Cross-check against the working Mozambique script. |
| `tests/switches/` | Smoke test of the rule switches. |
| `legacy/` | Frozen copies of the original scripts. Read-only. |
| `docs/` | Documentation. `current_architecture.md` describes the legacy script line by line. |
| `build/` | Everything generated (compiled tables, runs). Safe to delete. |

## Commands

Python is `C:\Users\Duncan\AppData\Local\Python\pythoncore-3.14-64\python.exe` (pyyaml,
jsonschema, pandas, openpyxl). Stata is `C:\Program Files\StataNow19\StataMP-64.exe`; it is run
in batch mode from PowerShell (`Start-Process ... /e do file.do`), never from Git Bash and never
with `/?`. Do not stop a Stata process you did not start.

```
python tools\prost_rules.py validate rules\MOZ\rules.yaml
python tools\prost_rules.py compile  scenarios\MOZ\baseline.yaml
powershell -File tools\run_scenario.ps1 scenarios\MOZ\baseline.yaml          # compile + run, waits
powershell -File tests\run_staged.ps1  tests\golden\MOZ_golden.yaml <tag>    # background run from a frozen copy of the engine
python tests\golden\compare_runs.py tests\golden\MOZ MOZ_golden build\stage\<tag>\runs MOZ_golden
python tests\golden\compare_runs.py tests\golden\MEX MEX_golden01 build\stage\<tag>\runs MEX_golden01
python tests\test_compiled_vs_workbook.py
python tools\build_variable_dictionary.py
```

**Run all tests - required before saying any change is done:**

```
powershell -File tests\run_all.ps1                   # everything, about 20 minutes; exit code 0 = all passed
powershell -File tests\run_all.ps1 -SkipRegression   # about 1 minute; NOT a full test run
```

| Group | What it checks | A failure means |
|---|---|---|
| schema | Every spec and scenario validates and compiles; 19 deliberately broken ones are rejected (`tests\test_schema.py`). | The validator lets a wrong file through, or a project file is invalid. |
| migration | The compiled golden rules equal the original workbooks, cell by cell (`tests\test_compiled_vs_workbook.py`). | The compiler changed a rule value. |
| unit | 115 hand-calculated cases of the pension blocks (`tests\unit\`). The arithmetic is in the comments of each test. | A formula changed. |
| regression | The Mozambique (10%) and Mexico (0.1%) golden scenarios are run and compared with `tests\golden`. **Tolerance zero**: the model is deterministic, so every cell of every output file must be equal (`.dta` compared by content). | Results changed. If that was intended and approved, update the golden; if not, find the cause. |
| benchmarks | Model against external figures (`tests\benchmarks\benchmarks.yaml`). Targets are still `TODO`: the checks report the model's values and cannot fail until targets are entered. | The model is outside the tolerance of a target. |

Report the summary the runner prints. A change to a pension block needs a unit test with a
hand-calculated case; a new rule key needs a schema test (a broken value that must be rejected).
Blocks without unit tests (labour market and wages, retirement decision, new affiliates,
indexation in payment, reporting) are covered by the regression test only.

A golden changes only through `python tests\golden\update_golden.py ... --reason "..."`, and only
when the user has approved a change of results; every update is logged in
`tests\golden\GOLDEN_LOG.md`. The goldens tested are `tests\golden\MOZ`, `MEX` (Mexico 0.1%, scenario
`MEX_golden01`; the folder was `MEX01` until 24 Nov 2026) and `ALB`, each with a `Charts` folder.
`tests\golden\archive\MEX_legacy_equivalent_1pct` (Mexico 1%; the folder `MEX` until 24 Nov 2026) and `archive\MOZ_legacy_equivalent` are the runs that were identical to the
legacy script; `archive\MOZ_run2` is the second run of the determinism check. They are archives, not tests (the
results were changed on purpose on 17 Nov 2026).

If a regression run differs, first check the inputs: the goldens read `tests/golden/inputs/`,
with checksums in `tests/golden/MANIFEST.md`.

## How the engine is written

- Each module file defines one program `prost_<file name>`; modules of the yearly loops take the
  year as argument (`args yr`). `run_model.do` runs every module file once to define the
  programs, then calls them.
- **Global macros (`${name}`) hold everything shared between programs**: settings, the
  year-indexed rule values (`db_<parameter>_<year>`, `dc_<parameter>_<year>`), the values of the
  current year (`db_<parameter>`), running state, and the names of shared temporary files.
  **Local macros (`` `name' ``) are private to a program.** A new shared value must be a global;
  a scratch value must be a local. `docs/conversion_to_programs.md` lists every name.
- A temporary file that another program reads is declared with `prost_tempfile name` (it sets
  `${name}`), not `tempfile`: Stata deletes a `tempfile` when the program that declared it ends.
- Rule tables are compiled CSVs in the legacy workbook layout and units (rates in percent in the
  tables, fractions in the YAML). The compiler does the conversion with exact decimal arithmetic.
- A rule choice in the spec becomes a numeric switch in `settings.csv` (for example
  `grow_db_minpen`, `db_late_method`, `dc_payout`); `tools/engine_tables.py` is the only place
  that maps one to the other, and it stops with a message when the engine cannot do what the
  spec asks.

Stata traps met in this code:
- `local name value   // comment` puts the blanks (or quotes) into the macro. Put the comment on
  its own line.
- In a do-file (not inside a program) a loop header cannot contain `${name}`: Stata takes its
  brace for the opening brace of the loop. Copy the value to a local first.
- `macro drop _all` also drops the local macros of the do-file that calls it.
- `x * (1 + 0)` written back to a macro can change its last digit (the value is reformatted).
  `prost_grow` therefore does nothing for the rule `fixed`.
- `set type float` is on: new variables are single precision unless declared `double`.
- A `.dta` file stores the time it was saved: compare contents, not checksums.

## Making a change

1. Decide whether results should change. If not, the goldens must stay identical.
2. Rule or assumption → YAML (and the schema, block library and `engine_tables.py` if the key is
   new). Engine constant → `engine/constants.do`. Calculation → the block's program.
3. `validate`, `compile`, run the regression tests, compare.
4. `CHANGELOG.md` entry: what, why, test result. Open points → `docs/open_questions.md`.
5. When the user edits the working script in `../Mozambique/Code/`, diff it against the latest copy in
   `legacy/`, fold the changes in, and prove it with `tests/reference/build_reference_MOZ.py`
   (the engine on `scenarios/MOZ/baseline.yaml` must equal a run of that script).

## Known limits (see `docs/open_questions.md`)

- One earnings-related DB scheme and at most one funded DC scheme per country.
- Not in the engine yet: programmed withdrawal, actuarial early and late adjustments, disability,
  points and NDC schemes, means-tested and basic pensions (the block library lists them as N).
- Of the rule switches, the late-retirement credit, the DC lump-sum payout, the growth rules and the unit conversion
  have unit tests; the survivor start dates and the top-up payer have had a smoke test only (`tests\switches\`).
- A country with no funded DC scheme has no DC tables and skips the DC programs (`has_dc`); `prost_no_dc`
  keeps the ordering of rows that the later random draws depend on.
- Open items: `docs/open_questions.md`, Part 1.
