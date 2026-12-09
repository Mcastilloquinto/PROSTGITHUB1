# Golden baseline — manifest

Frozen 16 Nov 2026. **These files may only be replaced by a deliberate, manual step.**
No script updates them automatically.

## What the golden baseline is

| | Mozambique | Mexico |
|---|---|---|
| Engine | `legacy/1 - PROSTv2 - Build projection database - MOZ.do` (SHA-256 `DF539449…86C1`) | the same file |
| Do-file run | `tests/golden/run_baseline_MOZ.do` | `tests/golden/run_baseline_MEX.do` |
| Base data | 10% synthetic sample, base year 2024 | 1% synthetic sample, base year 2024 |
| Projection | 2025–2100 (76 years) | 2025–2104 (80 years) |
| Seed | `set seed 2` | `set seed 2` |
| Charts | off | off |
| Person-year file (`extended_output`) | off | off |
| Run time (other runs competing for the machine) | 679 s | 4,519 s |
| Errors in the log | none | none |
| Output folder | `tests/golden/MOZ` (0.29 GB) | `tests/golden/MEX` (1.3 GB) |

Software: StataNow 19.5 MP (Parallel Edition, 4-core licence), Windows 11, batch mode;
gtools and ftools as installed on this machine. The script has no `version` statement.

Data vintage: inputs are read in place from `Mozambique/Input`; their checksums on the
day of the run are listed below. If any input checksum changes, the golden baseline no
longer corresponds to the inputs and a difference in a regression run may come from the
data, not from the code.

## How it was run

```
python tests/golden/build_baseline_dofiles.py <scratch folder>
```

builds the do-files from the frozen engine (header locals only). Each do-file was then
copied to an empty working folder and run headless from PowerShell:

```
Start-Process "C:\Program Files\StataNow19\StataMP-64.exe" -ArgumentList '/e','do','run_baseline_MOZ.do' -WorkingDirectory <working folder>
```

The Stata log of each run is kept next to the outputs (`run_baseline_<C>.log`).

### Header locals changed from the legacy script

Mozambique (3 changes that matter; `extended_output` is unchanged at 0):

| line | local | legacy | baseline |
|---|---|---|---|
| 260 | `simname` | `"MOZ_Baseline_Charts"` | `"MOZ_golden"` |
| 266 | `outdir` | `` "`homedir'\Output" `` | `PROSTv2\tests\golden\MOZ` |
| 387 | `output_charts` | 1 | 0 |

Mexico (settings of the master copy applied to the same engine):

| line | local | legacy (MOZ) | baseline (MEX) |
|---|---|---|---|
| 260 | `simname` | `"MOZ_Baseline_Charts"` | `"MEX_golden"` |
| 261 | `country` | `"MOZ"` | `"MEX"` |
| 266 | `outdir` | `` "`homedir'\Output" `` | `PROSTv2\tests\golden\MEX` |
| 277 | `baseyear_data` | MOZ 10% file | `synthetic_affiliates_1pct_sample_annualized.dta` |
| 278 | `pensioners_data` | MOZ 10% file | `synthetic_pensioners_1pct_sample.dta` |
| 301 | `horizon` | 76 | 80 |
| 328 | `labor_market_mode` | 2 | 1 |
| 332 | `retirement_rule` | 3 | 2 |
| 343 | `job_cat_mode` | 1 | 0 |
| 348 | `dc_option_right` | 0 | 1 |
| 350 | `dc_year_start` | 9999 | 1997 |
| 366 | `db_ref_wage_type` | 4 | 1 |
| 371 | `db_survivor_mode` | 2 | 0 |
| 380 | `retire_no_hope` | 0 | 1 |
| 381 | `drop_zero_pensions` | 1 | 0 |
| 382 | `gdp_fin_data` | `gdp_assumptions_MOZ.csv` | `""` |
| 387 | `output_charts` | 1 | 0 |

## Test 1 — Is the model deterministic? Yes

The Mozambique baseline was run twice, independently. Every output file is identical
(CSV files byte for byte; `.dta` files cell for cell — a `.dta` file stores the time it
was saved, so its checksum always differs). Full table: `tests/golden/determinism_MOZ.md`.

**Regression tolerance that follows from this: zero.** A refactored engine must
reproduce every cell exactly. Any tolerance introduced later has to be justified case by
case and documented.

Comparison tool: `python tests/golden/compare_runs.py <dirA> <simA> <dirB> <simB>`.
Because `.dta` checksums are not stable, regression checks must compare **contents**
(this tool), not the `.dta` checksums listed below.

## Test 2 — Does the engine reproduce Mexico? Yes

| Comparison | Result |
|---|---|
| Current master copy (Mexican settings as they stand, histograms off) vs your reference run of 11 Nov 2026 (`Mozambique/Output/1_PROSTv2-MEX_Reference_20261111-*`) | Identical in all 7 files |
| Engine (MOZ copy with the Mexican settings above) vs current master copy | Identical in every common file and column: final-year affiliates (508,215 rows, 184 columns), pensions (1,179,962 rows, 67 columns), the four yearly reporting tables (byte for byte) |

The engine adds columns the master does not have (`los_post`, `contrib_real_cum`,
`hire_year`, `surv_end_age`, `surv_end_year`, `pension_benefit_award`,
`pension_age_award`, `pension_benefit_last`, `pension_end_year`, `pension_end_reason`)
and a `Financing.csv` (for Mexico its revenue is zero because the DB contribution rates
in the Mexican workbook are zero; it is kept in the golden as produced). Full table:
`tests/golden/MEX_engine_vs_master.md`.

So the one engine, with parameters only, reproduces both countries. The Mexican golden
is the engine's run.

## What is not covered by the golden baseline

- The charts script (charts off).
- The person-year export (`extended_output = 1`): it must stay available in the
  restructured engine, but it needs more than 20 GB of memory at 10% × 76 years and is
  not part of the golden (decision of 16 Nov 2026).
- Code paths neither country uses: `pension_pull = 1`, `retirement_rule = 1`,
  `retirement_anchor = 1`, reference-wage types 2 and 3, DB lump sums
  (`lumpsum_flag = 1`), the per-child survivor rule, temporary spouse pensions, student
  pensions, death grants, the accrual reform, `index_in_start_year = 1`,
  `dc_early_minpen_mult > 0`, sampling inside the engine (inputs not pre-sampled),
  minimum-pension variation by age/service/wage in the DB scheme, maximum pensions.
  These will need unit tests in Phase 3 because no regression run exercises them.

## Checksums and headline figures

### MOZ — inputs read by the run (`Mozambique/Input`)

| file | bytes | modified | SHA-256 |
|---|---|---|---|
| `synthetic_affiliates_MOZ_10pct_sample_annualized.dta` | 2,174,942 | 2026-11-12 15:33 | `12cec6ecc45302b41536fc05c41e82f2270ca549525529d2e0f9bf3418819ec8` |
| `synthetic_pensioners_MOZ_10pct_sample.dta` | 407,143 | 2026-11-11 15:08 | `8cf94d9b95c11606704e6c636d97908d269b1383d1d8c8543093089e02647723` |
| `db_parameters_MOZ.xlsx` | 20,442 | 2026-11-12 15:24 | `cb69400bce51bdda86d578cf9e2c7cff12e8e6e38e1e256bbe16c09cdb8d74d0` |
| `dc_parameters_MOZ.xlsx` | 20,165 | 2026-11-10 12:01 | `21e06e69ac757a157817591c2863fe5d67d397b017cdc8f0450813712e3196eb` |
| `wage_growth_MOZ.csv` | 1,527 | 2026-11-10 12:01 | `025876a6f731994fa65150a6582344ee74597bc5257c54bf2f2d8f18041c77c0` |
| `workforce_assumptions_MOZ.csv` | 816 | 2026-11-10 12:01 | `f2d24f7ad490c7f784181c1b7de3645b723d7c90557c3fab8e0c3dad2c3f9051` |
| `gdp_assumptions_MOZ.csv` | 1,409 | 2026-11-10 12:01 | `5ba8fbed98f17999495f6dacf2246a8667bcc8fc98e4f1996ce8c9ed36a4ade0` |
| `Defaults/population/population_MOZ.csv` | 135,047 | 2026-02-25 11:59 | `d1d79229a636de1bd172d0fbcc858f89986c036cfd4e170ce4b273d209be492f` |
| `Defaults/affiliation/affiliation_MOZ_10_SYNTHETIC_DATA_10pct.csv` | 1,848 | 2026-11-10 11:57 | `faa52639a69bcc9fbd883afa757216cf5b1767374876dfe29970c2bf185853d7` |
| `Defaults/mortality/mortality_MOZ.csv` | 285,629 | 2026-11-11 11:43 | `0a41faf2a7e9807e080045f0baadffac01c4a266d25fd623bbb095c688704082` |
| `Defaults/life-expectancy/life_expectancy_MOZ.csv` | 151,897 | 2026-06-15 10:34 | `8836102e409cf38987bf08a884f04805dc562419f3ebdde7759ea0f223942d49` |
| `Defaults/retirement/retirement_rates_MOZ.csv` | 15,316 | 2026-11-11 12:33 | `bdbc347b314a3a2d3b67f2632b1f372b8e6041c769c2b8b28a051d2271f5901b` |
| `Defaults/careers/job_category_shares_decile_MOZ.csv` | 709 | 2026-11-12 15:33 | `6bb3b4aa0a9943cf69f14d54c88f0ab9bb348996f58bfb101be0fab81252fba9` |
| `Defaults/lifecycle wages/lifecycle_wages_MOZ_cage.ster` | 23,192 | 2026-11-10 11:55 | `90dde61d76baebb235d646243b2156814a7e82dd3587fbbbb55cad45a7048e66` |
| `Defaults/lifecycle wages/entrant_wages_MOZ.csv` | 13,985 | 2026-11-11 10:06 | `006a8247e525441f4baf323ed3ae2aacec6e720a35cc035bba383ba1822d98a9` |
| `Defaults/survivors/survivor_parameters_MOZ.csv` | 372 | 2026-11-11 13:48 | `db76ea369a14fc50cc60a52dabc1b188188cc5eab1f5975b3618f1512af2c8d4` |

### MOZ — golden files (`tests/golden/MOZ`)

| file | bytes | modified | SHA-256 |
|---|---|---|---|
| `MOZ/1_PROSTv2-MOZ_golden-Affiliates-2025-2100.dta` | 40,938,968 | 2026-11-16 11:54 | `3c2bb3f0c981bb2edcef2b4fc43720d8a5a50a3605d897e87da41d84143b97b9` |
| `MOZ/1_PROSTv2-MOZ_golden-Financing.csv` | 32,312 | 2026-11-16 11:57 | `5215f89f0101583174d07761d4c4760747504349fc2b7f2e5c28578a144aefce` |
| `MOZ/1_PROSTv2-MOZ_golden-Inyear-Affiliate-Reporting-Breakdowns.csv` | 38,981,776 | 2026-11-16 11:57 | `5c8e3607ab231652db6d8278871e9c077eba6e51cd97445886719b202124b5dd` |
| `MOZ/1_PROSTv2-MOZ_golden-Inyear-Affiliate-Reporting-Totals.csv` | 13,412 | 2026-11-16 11:57 | `1bf8fa0a7c66c0f1215d117d48c7071cd5495875f27b141399e7607b703abbc5` |
| `MOZ/1_PROSTv2-MOZ_golden-Inyear-Pensioner-Reporting-Breakdowns.csv` | 10,995,749 | 2026-11-16 11:57 | `db053e33b01b4f2d55f490554537d18caac81886a26e3ec4dd8eb550fb5a482d` |
| `MOZ/1_PROSTv2-MOZ_golden-Inyear-Pensioner-Reporting-Totals.csv` | 13,278 | 2026-11-16 11:57 | `3a54ef9d399ac956913a3a3e54c54a622c5a3004ef4f0968eddc74ceb153e1d0` |
| `MOZ/1_PROSTv2-MOZ_golden-Pensioners-2025-2100.csv` | 94,354,770 | 2026-11-16 11:57 | `9a9f92a6711fe56b283328f6245dc255e326d949174f0782f74faf3ac6b7a7dc` |
| `MOZ/1_PROSTv2-MOZ_golden-Pensioners-2025-2100.dta` | 116,055,000 | 2026-11-16 11:57 | `9f07394ca34303375e3498d90b6b3ec16ef4fdf864b9e56eafd28b9f089c7ae9` |
| `MOZ/1_PROSTv2-MOZ_golden-Timing-Profile.txt` | 1,799 | 2026-11-16 11:57 | `8a70c1abfc222eabd697424b3b4b8a36ab65c101ec8493b9c59cfb6598219966` |
| `MOZ/run_baseline_MOZ.log` | 2,160,409 | 2026-11-16 11:57 | `f1cd8050c240e474ce45b54f6b36a83af767489cd12598df394d3a60cdb2699b` |

### MOZ — headline figures

| year | affiliates | contributors | new affiliates | newly retired | old-age and other pensions (status 2) | survivor pensions (status 4) | average pension (monthly) |
|---|---|---|---|---|---|---|---|
| 2025 | 531,000 | 531,000 | 7,950 | 20,400 | 66,139 | 35,310 | 20,092.17 |
| 2050 | 720,160 | 720,160 | 28,480 | 16,670 | 139,430 | 72,258 | 166,642.84 |
| 2100 | 965,190 | 965,190 | 30,100 | 20,470 | 351,870 | 115,216 | 6,665,449.50 |

| year | revenue | spending | balance | balance, % of GDP |
|---|---|---|---|---|
| 2025 | 19,517,621,080 | 26,413,549,807 | -7,286,281,149 | -0.483 |
| 2050 | 219,247,482,347 | 613,883,189,650 | -399,020,656,950 | -1.285 |
| 2100 | 11,458,661,442,081 | 51,971,870,533,031 | -40,742,382,319,791 | nan |

### MEX — inputs read by the run (`Mozambique/Input`)

| file | bytes | modified | SHA-256 |
|---|---|---|---|
| `synthetic_affiliates_1pct_sample_annualized.dta` | 27,649,133 | 2026-10-19 23:49 | `09e45bf6af97c01ee1db067cce237059e5afdf264ef7b99759f298cec44243d1` |
| `synthetic_pensioners_1pct_sample.dta` | 1,311,489 | 2026-11-11 15:35 | `85954947793617fb15d4fc6984a501b2385a6ba71dc45ad31b8ad4d65bd10a52` |
| `db_parameters_MEX.xlsx` | 23,555 | 2026-10-19 15:12 | `6ffa17607f2bd189c1f796d634c6a845e62f5a37337f8919f6aab10da7150f9e` |
| `dc_parameters_MEX.xlsx` | 20,342 | 2026-10-19 15:19 | `5a74694faff8f80e782ac246a0089786afc2619eebc8734a1f6e8aacebcafaee` |
| `wage_growth_MEX.csv` | 2,637 | 2026-10-20 14:29 | `6a7ac6bfe541e9c95e03f753d0fa2302a0d6fb7f2d415f5dd728b8e83f1acbc0` |
| `labor_market_assumptions.csv` | 6,426 | 2026-10-20 14:22 | `469ae27370fe788db87a7cd4ac2e5a369336d15544d6ed60c24a50938bd30427` |
| `Defaults/population/population_MEX.csv` | 145,736 | 2026-02-25 11:59 | `700e609b37430bf7692effabca9dccf645d7b4bfcdb2c3864b6b3b4b3428ed8c` |
| `Defaults/affiliation/affiliation_MEX_10_SYNTHETIC_DATA_10pct.csv` | 2,158 | 2026-06-19 11:16 | `bcac5a48ae44ca2305068521d80fec697dabf203a32f216faaf4fdb4d7e6d4f1` |
| `Defaults/mortality/mortality_MEX.csv` | 284,943 | 2026-11-11 11:43 | `ae53d8763e4308fe1f2d7458aae9028664ad848a118d7ccb9cb212241df199ec` |
| `Defaults/life-expectancy/life_expectancy_MEX.csv` | 152,978 | 2026-06-15 10:34 | `12b878257d7d527170e4ac941d99f03bdf25263217553cdedd348d61b7bf69a0` |
| `Defaults/transitions/job_entry_model_MEX_10_ANNUAL_DATA_VERY_LOW.ster` | 45,044 | 2026-10-19 15:03 | `23077fd869f207150b7c3bf4d7ebdc77a37cd2c969fae0fadf5f099133ff5c33` |
| `Defaults/transitions/job_exit_model_MEX_10_ANNUAL_DATA_VERY_LOW.ster` | 45,315 | 2026-10-19 15:04 | `507296e56c7e2ea2cbcfe0eb88284f6ed4177d2217677ae5ee3f2d8a6374c080` |
| `Defaults/transitions/retirement_model_MEX_ANNUAL_DATA_VERY_LOW_AGE_ONLY.ster` | 32,344 | 2026-11-11 12:00 | `3de671387a7b733bdb9ce57cb4e2340f94966e027a77cff06f64246b75360f83` |
| `Defaults/lifecycle wages/lifecycle_wages_MEX_cage.ster` | 149,833 | 2026-07-03 14:28 | `bfe5d166ca27addf00844ebec6f1f188ec572f8c0ac4b758345fe31f7ca791ab` |
| `Defaults/lifecycle wages/entrant_wages_MEX.csv` | 13,528 | 2026-11-11 10:06 | `ad7ec42fffebff4bf6221b0484cf262156a76afea5b2750ec4d8e14a5965fada` |

### MEX — golden files (`tests/golden/MEX`)

| file | bytes | modified | SHA-256 |
|---|---|---|---|
| `MEX/1_PROSTv2-MEX_golden-Affiliates-2025-2104.dta` | 232,386,274 | 2026-11-16 12:12 | `e2c570b7cee2b88bc673ca59c663cd31a292013fd524dd7a2d603b1288960f36` |
| `MEX/1_PROSTv2-MEX_golden-Financing.csv` | 19,282 | 2026-11-16 12:19 | `9986d278fef602d230356d214831bb69178f9d409292febabb0c76153a6b8688` |
| `MEX/1_PROSTv2-MEX_golden-Inyear-Affiliate-Reporting-Breakdowns.csv` | 369,973,283 | 2026-11-16 12:21 | `bac6d0ac73b75e343444033737e0522c3687d809055961b17803288026359e46` |
| `MEX/1_PROSTv2-MEX_golden-Inyear-Affiliate-Reporting-Totals.csv` | 19,683 | 2026-11-16 12:20 | `41df187ff7bac3e47b3997f4db756db87deff38432a46ad8c834440af0ea0670` |
| `MEX/1_PROSTv2-MEX_golden-Inyear-Pensioner-Reporting-Breakdowns.csv` | 20,450,684 | 2026-11-16 12:21 | `9a9afdd14f34a6c94bab434de9a6b4ead065988d3d11e7c476376958ac257a24` |
| `MEX/1_PROSTv2-MEX_golden-Inyear-Pensioner-Reporting-Totals.csv` | 15,203 | 2026-11-16 12:21 | `396931f6cbd4d314e76c7ea18a5fdf139a59520dd5ad2ff72ae045959964f9dc` |
| `MEX/1_PROSTv2-MEX_golden-Pensioners-2025-2104.csv` | 414,505,952 | 2026-11-16 12:20 | `cdcf6b8f44868f1239948119625bebf04c40619560368df2fae9c0f6f78813cb` |
| `MEX/1_PROSTv2-MEX_golden-Pensioners-2025-2104.dta` | 377,650,453 | 2026-11-16 12:20 | `54f5844de7f71d6e2d3f2763ba4a9371a50ab5ce9eacdc7f2a14cd3c29034be1` |
| `MEX/1_PROSTv2-MEX_golden-Timing-Profile.txt` | 1,798 | 2026-11-16 12:21 | `98b224eb5b7a364e8040850977271f54f688d90f14587f6618cfb03ccd0339c3` |
| `MEX/run_baseline_MEX.log` | 2,180,441 | 2026-11-16 12:21 | `fa6686a2a4b0642cce93d14558c18fc22035ecedfa08d696fc4e677372ade75f` |

### MEX — headline figures

| year | affiliates | contributors | new affiliates | newly retired | old-age and other pensions (status 2) | survivor pensions (status 4) | average pension (monthly) |
|---|---|---|---|---|---|---|---|
| 2025 | 59,090,900 | 27,007,075 | 1,845,700 | 765,900 | 5,379,885 | 0 | 12,369.78 |
| 2050 | 68,925,400 | 31,346,242 | 1,697,500 | 1,336,000 | 22,793,754 | 0 | 14,085.23 |
| 2104 | 52,259,300 | 23,775,942 | 1,141,000 | 1,437,800 | 37,589,200 | 0 | 228,629.44 |

| year | revenue | spending | balance | balance, % of GDP |
|---|---|---|---|---|
| 2025 | 0 | 800,455,260,834 | -800,455,260,834 | nan |
| 2050 | 0 | 3,852,025,543,397 | -3,852,025,543,397 | nan |
| 2104 | 0 | 103,127,970,512,142 | -103,127,970,512,142 | nan |


## Mexico 0.1% golden (added 17 Nov 2026; routine regression test)

- Decision (user, 17 Nov 2026): the Mexico golden run uses a 0.1% sample. The 1% golden above stays as the link to the legacy engine (a long check).
- Scenario: `tests/golden/MEX_golden01.yaml` (settings of `MEX_golden.yaml`; rules `tests/golden/rules_MEX_golden.yaml`). Outputs: `tests/golden/MEX01/`.
- Inputs: `tests/golden/inputs/MEX/` built by `make_MEX_0p1pct_inputs.do` (a seeded 10% of the rows of the two 1% files, weights x 10); every other input is read from `Mozambique/Input` as for the 1% golden.
- Produced by the restructured engine (programs, after step 1j), not by the legacy script. The same scenario run on the engine of step 1h gives identical files (`build/stage/fold/MEX01_fold_vs_prefold.md`).
- Run: `powershell -File tests\run_staged.ps1 tests\golden\MEX_golden01.yaml <tag>`; compare with `python tests\golden\compare_runs.py tests\golden\MEX01 MEX_golden01 <run folder> MEX_golden01`.
- Rows: 50,851 final-year affiliates; 117,949 pensions. Run time about 20 minutes with seven other runs on the machine.

| file | bytes | SHA-256 |
|---|---|---|
| `inputs/MEX/synthetic_affiliates_MEX_0p1pct_sample_annualized.dta` | 2,095,949 | `08a013f623a89b3b1e93e4e2fd91fcb772b076472dd05c9409710830c2ef040c` |
| `inputs/MEX/synthetic_pensioners_MEX_0p1pct_sample.dta` | 140,837 | `b4bd6b08d657f0221343bcec85fda140777bf13dffb18b61b085b640cf67e01e` |
| `MEX01/1_PROSTv2-MEX_golden01-Affiliates-2025-2104.dta` | 23,421,777 | `fbe13a7ff0012d4f215947b90552aa17a39b41e0c764b2740b1827cd8f866bc6` |
| `MEX01/1_PROSTv2-MEX_golden01-Financing.csv` | 18,491 | `ece57d6d57187d683317398f2e7382d4b914527fcd559ddfc0daf7163e896836` |
| `MEX01/1_PROSTv2-MEX_golden01-Inyear-Affiliate-Reporting-Breakdowns.csv` | 287,943,549 | `8bdc91f805bda010f302c74a2a89ad7492651653c68ccfad8eea7fbc4887e6c5` |
| `MEX01/1_PROSTv2-MEX_golden01-Inyear-Affiliate-Reporting-Totals.csv` | 19,676 | `90ea0b5cf4f32f4ba17ec1911ba6343d4dd6d0cbdb6f23056778969929863ec1` |
| `MEX01/1_PROSTv2-MEX_golden01-Inyear-Pensioner-Reporting-Breakdowns.csv` | 18,003,207 | `37c7fbed6a89f558d5a8fdf81ed89f04448cf1807a2966e45b972ad1ab2d7a25` |
| `MEX01/1_PROSTv2-MEX_golden01-Inyear-Pensioner-Reporting-Totals.csv` | 14,929 | `969650f285dd75f8c0155fb0ae3efd2e9774554d9fb4c0f4550891b344555b44` |
| `MEX01/1_PROSTv2-MEX_golden01-Pensioners-2025-2104.csv` | 41,442,761 | `35fa0554896c11ead14848f9aa805aeef17899f2b6400b9f3dffd5d4f0f63603` |
| `MEX01/1_PROSTv2-MEX_golden01-Pensioners-2025-2104.dta` | 37,806,293 | `56f89bf57e79c6f2f1c8a34d2bdb329a040bc5669a2b990bfed872996defa592` |
| `MEX01/1_PROSTv2-MEX_golden01-Timing-Profile.txt` | 1,801 | `b56e9b960fb449d9531bfd940318e3fd8d43ca6edc4055fba1d477af3107956c` |
| `MEX01/run_MEX_golden01.log` | 1,808,372 | `df07c3ec463b2cd6c98149773d37130b6e2f2394240846677abb764a1fafd3e0` |

## Frozen inputs (17 Nov 2026)

The Mozambique golden and the Mexico 0.1% golden read `tests/golden/inputs/<ISO3>/` (copied by `freeze_inputs.py`; the files are byte copies of those listed above, with `retirement_rates_MOZ_before_20261116.csv` standing for the retirement table of the golden run). The Mexico 1% golden still reads `Mozambique/Input`.

## Goldens re-based on 17 Nov 2026

The Mozambique and Mexico 0.1% goldens were replaced after user-approved changes of results; their checksums and the reason are in `GOLDEN_LOG.md`. The tables above describe the first goldens: `archive/MOZ_legacy_equivalent` and `MEX` (1%), kept as the record that the restructured engine reproduced the legacy script exactly.
