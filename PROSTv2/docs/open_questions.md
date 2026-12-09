# Open questions — all countries (for review)

Combined on 19 Nov 2026 from `docs/open_questions.md` (Mozambique, Mexico, engine) and
`docs/open_questions_albania.md` (Albania), at the user's request. The item numbers are unchanged (A-I for
the engine, Mozambique and Mexico; AD, AI, AR, AM, AN for Albania; W for the wage plan), so the changelog and
the other documents still point to the right item. Part 1 is what needs an answer, grouped for review;
Part 2 is what is closed, with what was done; Part 3 is the record of the Albanian inactive-affiliate method.

Albanian rule for sources: Rule for sources (user, 18 November): the totals and details in
`Aggregate Data_active participants_22.05.2023.xlsx` and
`Aggregate Data_Pensioners & pension levels, formulas & taxation_23.05.2023.xlsx` are the source of
truth for the rules and the control totals. Where the rules note or the PFR differ, the workbooks win.

## Part 1 — Still open

### 1. Decisions waiting for you (short answers)

| # | Country | Question | My suggestion |
|---|---|---|---|
| W5 / goldens | MEX, MOZ, ALB | **Done 19 Nov 2026 (user decision):** the three goldens are re-based on the working baselines (`tests/golden/MOZ`, `MEX01`, and the new `ALB` at 1%); the Phase-1 golden scenarios are kept in `tests/golden/archive/phase1` for the migration test. Stage 3 of the Mexican survivors (below) is not in the Mexico golden (its frozen rules have no `pensioner_cover`) | Re-base Mexico again when you want stage 3 in it |
| AN7 | ALB | Real wage growth of PROST 15 (9.1% in 2023, 11.4% in 2024, about 4% to 2030, about 2% later) | Revisit (as decided on 18 Nov) |
| C11 | all | Reports use the working-age band 15-64; the charts use the retirement age for population groups | Your call |
| F8 | all | With a lump-sum DC payout, eligibility still uses the annuity the account could buy | Confirm or give the rule |
| B4 | MEX | "Is the DC annuity indexed" is read once, not by year | Fix when a country needs a dated value |
| F1, F2 | all | Programmed withdrawal; actuarial adjustments | Deferred by you (17 Nov) |

### 2. Wage growth (wage plan, `docs/wage_decile_plan.md`)

| # | Item | Status |
|---|---|---|
| W5 | Goldens on the new wage rule | See section 1 |

### 3. Mexico

#### H. Survivor benefits (stage 1 built 17 Nov 2026; stage 2 built 18-19 Nov 2026; stage 3 built 19 Nov 2026)

Evaluation run: the 0.1% scenario with `rules/MEX/rules.yaml` (Ley 73 survivors on) and the family
settings of `scenarios/MEX/baseline.yaml`, against the golden without survivors. The golden is not
re-based.

| | 2025 | 2026 | 2030 | 2040 | 2050 |
|---|---|---|---|---|---|
| Deaths of members of the 1973 scheme | 165,000 | 164,000 | 169,000 | | |
| of which covered (conservation of rights, restoration) | 67,000 | 73,000 | 76,000 | | |
| New survivor pensions to adults | 47,000 | 110,000 | 127,000 | 139,000 | 150,000 |
| New survivor pensions to children | 0 | 3,000 | 0 | 1,000 | 0 |
| Survivor pensions in payment | 1.16 million | 1.22 million | 1.50 million | 2.04 million | 2.14 million |
| Pension spending against the golden | +1.1% | +1.1% | +6.9% | +16.4% | +18.9% |

2025 has deaths in service only; pensions from the deaths of pensioners start the year after.
The two runs do not share their random numbers once the first survivor is created, so part of
each difference is sampling noise at 0.1%.

Benchmark from the client's aggregated data (base-year stocks): 1.11 million DB widow(er) pensions,
of which about 54,000 end in a year; about 126,000 DB old-age pensioners die in a year.

**Stage 2 (started 18 Nov 2026): deaths in service of members of the 1997 law.** Rules written in
`rules/MEX/rules.yaml`, scheme `imss_dc`, block `survivors`, switched **off** (the compiler stops if it
is switched on before the engine has it). Base = the invalidity pension the deceased would have had:
35% of the average wage of the last 500 weeks of contributions, revalued with prices, at least the
guaranteed pension (art. 141); shares, 150 weeks, conservation of rights and restoration as for the
1973 law. Steps:

| Step | Content | Status |
|---|---|---|
| 2a | Rules and schema (base as a share of a reference wage); compiler guard | done |
| 2b | Second reference wage: the last 500 weeks with contributions, kept as ten yearly slots (wage x months) revalued with prices; started at the base year from the reference wage and the service | done 19 Nov 2026 (`engine/blocks/reference_wage_weeks.do`, 9 unit checks; on only once 2c switches the block on) |
| 2c | Survivor tables for the DC scheme (the DB code made scheme-neutral) and the deaths of DC members in service: covered test, base, families (`prost_survivors` is already generic) | done 19 Nov 2026: `dc_survivor.csv` has the layout of `db_survivor.csv` (one compiler function, `survivor_table`); `engine/blocks/survivors_dc.do` uses the same family program and settings, and the same record of months since the last contribution |
| 2d | Financing: capital sum = value of the survivor pensions (annuity factors) less the account (an account above the capital sum raises the pensions by default, or is paid as a lump sum: H14), reported in the year of death as IMSS spending; the pensions themselves reported apart (decision "Both"); premium 2.5% of wages as revenue of the insurance; heirs' lump sum when no pension is due (art. 302, H9) | done 19 Nov 2026: capital sum by family with the DC annuity formula of the year; IMSS = capital less account; account above it raises the pensions (default); heirs' account when no pension is due; premium 2.5% of contributory wages. Reported in `Invalidity-Life-Insurance.csv` (not in `Financing.csv`) |
| 2e | Unit tests with hand-calculated families, the Mexico 0.1% run against the golden, report | unit test of the capital sum (3 checks); runs `scenarios/MEX/survivor_tests` (both blocks on, and the Ley 97 block off): results below |

**Stage 2 results (0.1%, 19 Nov 2026; `tools/one_off/survivors_stage2_report.py`, `build/tests/survivors_stage2.md`).**
`scenarios/MEX/survivor_tests/MEX_surv2_on.yaml` (the working baseline at 0.1%, both survivor blocks on) against
`MEX_surv2_off.yaml` (Ley 97 block off). Amounts in billions of pesos a year (nominal).

| Year | Deaths of Ley 97 members | Covered | Capital sums | Paid by IMSS | IMSS % wage bill | Premium % wage bill | Heirs' accounts | Survivor pensions off / on (m) | Spending % wage bill off / on |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 2025 | 113,000 | 53,000 | 59 | 52 | 0.80 | 2.40 | 4 | 1.10 / 1.19 | 12.93 / 12.98 |
| 2030 | 160,000 | 80,000 | 91 | 69 | 0.77 | 2.37 | 9 | 1.36 / 1.97 | 17.00 / 17.09 |
| 2040 | 210,000 | 120,000 | 229 | 119 | 0.77 | 2.37 | 51 | 1.79 / 3.55 | 20.98 / 21.82 |
| 2050 | 246,000 | 162,000 | 454 | 191 | 0.75 | 2.38 | 158 | 1.87 / 4.57 | 18.71 / 20.15 |
| 2075 | 134,000 | 93,000 | 969 | 207 | 0.26 | 2.40 | 505 | 0.11 / 3.43 | 26.77 / 29.08 |

- The premium (2.4% of the wage bill) is more than three times what IMSS pays for these survivor pensions
  (0.8% until 2050, falling as accounts grow); the rest of the premium pays invalidity pensions (disability stage
  D3, not built) and the insurance's other costs.
- Accounts above the capital sum appear from about 2050 (they raise the pensions; 17 bn in 2050).
- "Spending % wage bill" adds the Ley 97 survivor pensions, which insurers pay from the capital sums, to the
  pay-as-you-go spending (H16): it is not IMSS's cash flow.
- About half of the deaths of Ley 97 members are covered (minimum service and conservation of rights); the
  count depends on H1 (the share contributing in the projection).

**Stage 3 (19 Nov 2026): survivor cover bought with the annuity.** Rule key `survivors.pensioner_cover:
bought_with_annuity` (`rules/MEX/rules.yaml`, `imss_dc`; LSS 1997 art. 159 IV). At retirement the DC annuity factor
is raised by the expected value of the spouse's pension after the pensioner's death (claim rate at a pensioner's
death x spouse share x the reversionary annuity, from life expectancies), so the annuity is smaller; when a DC
pensioner dies, survivor records with the DC block's shares and the pensioner-death family settings join the stock as
pension class 2 (paid by the insurer, `spend_survivor_insurer`). Engine: `prost_dc_annuity_cover` (called by
`blocks/funded_dc.do`), `pens/mortality_and_survivors.do`; 3 unit checks.

Run at 0.1% (working baseline with stage 3, run mexsurv3, against the run before stage 3, mexsurv2_on;
`tools/one_off/survivors_stage3_report.py`, `build/tests/survivors_stage3.md`):

| | 2030 | 2050 | 2075 | 2100 |
|---|---:|---:|---:|---:|
| Survivor pensions in payment, without / with (m) | 1.97 / 2.00 | 4.57 / 4.75 | 3.43 / 5.19 | 2.38 / 4.69 |
| Of which paid by insurers, with stage 3 (m) | 0.64 | 2.90 | 5.08 | 4.69 |
| Insurer-paid survivor pensions, % of the wage bill (with) | 0.34 | 1.87 | 4.44 | 5.74 |

DC old-age pensions at award are 1.4% (awards 2025-2035) to 3.3% (2050-2075) lower: the price of the cover. The
"without" run predates the public/insurer split of `Financing.csv`, so its `spending` still contains the Ley 97
survivor pensions; compare spending only between runs made after the split.

| # | Question | My suggestion |
|---|---|---|
| H20 | The cover is priced with life expectancies (annuities certain), not a joint-life table, and covers the spouse only (the Mexican family settings give no children at a pensioner's death). | Accept for now; a joint-life valuation needs the mortality table by age, which the engine has. |

Questions for stage 2, decided by the user on 19 Nov 2026:

| # | Question | Decision |
|---|---|---|
| H13 | Floor of the base: the guaranteed pension of the 2020 reform depends on age, weeks and wage. Which values for a death in service? | As suggested: the table at the deceased's age and weeks, as for an old-age claim |
| H14 | When the account exceeds the capital sum, the excess goes to the family (art. 120): pay it as a lump sum, or raise the pensions? | The family can choose. **Default: raise the pensions.** Rule key `survivors.excess_of_account: raise_pensions \| lump_sum` (default `raise_pensions`); the lump sum is the option |
| H15 | Base-year history for the 500 weeks: the files have no past wages. | As suggested: start the ten slots from the reference wage and the months of service of the base file; flagged in the run log |

**H1 — the labour-market issue, explained (decided 19 Nov 2026: the target is ramped over five years; results in Part 2).** It is about how many affiliates the model has
contributing, and who they are. It does not come from the survivor block.

| Share of affiliates | Base file (2024) | Projection (2027) |
|---|---|---|
| Contributing at some point in the year, all | 38% | 62% |
| ... members of the 1973 scheme | 23% | 58% |
| ... aged 60 and over | 10% | 65% |
| Full-year equivalents (months worked / 12), all | 31.5% | 45.8% |
| ... members of the 1973 scheme | 20% | 30% |
| ... aged 60 and over | 8% | 24% |

Two things happen in the first projection year. (1) The scenario's employment-rate target
(`emp_rate` = 0.453 in `labor_market_assumptions.csv`) is well above the 0.315 of the base file,
so the model adds about 45% more months of contributions at once. (2) It reaches the target by
scaling everybody's chance of starting to work by the same factor, so the extra months are spread
thinly over many people, including older people who had not contributed for years: among those
aged 60 and over the share contributing goes from 10% to 65%. For survivors this matters because a
person who contributes is covered: about 67,000 of the 165,000 deaths a year are covered, where the
base-year pattern would give far fewer. It also matters for old-age results (service accrues for
people who in fact had stopped contributing).
Questions for you: is 0.453 the right target for the share of affiliates contributing (the base
file says 0.315), and should the adjustment be allowed to pull long-inactive older affiliates back?

| # | Question | My suggestion |
|---|---|---|
| H3 | Deaths of old-age pensioners use a spouse rate of 0.43, derived from the stocks (widow pensions ending per pensioner death). It assumes a stationary stock and attributes all new widow pensions to pensioner deaths, so with deaths in service on top the model creates about 110,000 to 150,000 new adult survivor pensions a year against about 54,000 that end. | Fixing H1 will lower the part from deaths in service. A count of new widow(er) pensions a year under the 1973 law would settle the rate. |
| H4 | No direct external figure for new survivor pensions under the 1973 law (the IMSS valuation covers only those charged to the Invalidity and Life Insurance: 19,000 to 23,000 persons a year). | As H3. |
| H9 | Heirs' lump sum (art. 302): when the survivor pension of a 1997 member is refused, the heirs receive the account balance. | **Built (stage 2d, 19 Nov 2026)**: deceased not covered, and covered deceased who leave no family (probability 1 - claim rate - parents' rate); reported as `heirs_lump`. |
| H17 | Capital sum: children's and temporary spouses' pensions are valued as annuities certain to the end age / end year (no mortality before the end), and the spouse's return to the full share when the children's pensions end is not in the capital sum. | Small; accept, or value them with the mortality table. |
| H19 | Mozambique's step 09 estimated the survivor claim rate assuming one record per family; the model now uses three (the run log warns). The claim rate is a rate of families per death if the data rows are families. | Confirm that a row of the Mozambican survivor data is a family, or I re-run a copy of step 09 with three records in `World Bank\Mozambique`. |
| H12 | The split at 50 uses the table's averages unchanged for younger deceased (0.94 orphans per death) although the table's average includes the older deceased who have none; younger deceased are therefore slightly understated. | Accept until there is data by age of the deceased. |

Closed on 19 Nov 2026 (user's answers):

| # | Item | Outcome |
|---|---|---|
| H6 | Months worked in the year of return count at once toward the 26 or 52 weeks. | Accepted. |
| H16 | Ley 97 survivor pensions counted with the scheme's spending. | Built (user, 19 Nov 2026): `Financing.csv` splits survivor pensions into `spend_survivor` (paid by the scheme, in `spending`) and `spend_survivor_insurer` (paid by private insurers from capital sums, not in `spending`); the insurance's premium, capital sums, IMSS cost, excess, heirs' accounts and balance are the `siv_*` columns of `Financing.csv` (the separate report was dropped). |
| H18 | Floor of a death in service: the guaranteed pension at the deceased's age and service in the year of death. | Accepted (user, 19 Nov 2026). |
| H8 | Switching a survivor rule on moved every later random draw. | Built: the children's ages and sexes are drawn from a stream of their own (seeded from the run's seed, the year and a call counter) and the run's stream is restored afterwards (`engine/programs/prost_survivors.do`). Both goldens stayed identical: the Mozambique golden has one record per family (no child records) and the Mexico golden has its survivor block off, so neither drew a child's age. No re-base was needed. |
| H10 | Base for a death in service under the 1973 law: accrued pension without the age reduction, no floor before the shares. | Confirmed. |
| H11 | The spouse's return to the full share waits for the youngest child's ordinary end age (16), not a student's 25. | Accepted. |

Closed on 17 Nov 2026:

| # | Item | Outcome |
|---|---|---|
| H2 | Too many orphans for the 1973 scheme. | Family settings split by age of the deceased (`survivor_behaviour.older_deaths`, from 50): a spouse or parents (aged 72 and over in table V.8), no children. New child pensions fell from about 63,000 to almost none a year. |
| H5 | What `spell_length` holds. | Confirmed in `Generic\01 - Pre-processing - Generate baseyear dataset.do`: a spell is a run of months with the same status, so for a person not contributing it is the run of months not worked (within the data window, at most 282 months). The annual conversion keeps the maximum of the year. |
| H7 | Spouse kept the reduced share. | A spouse returns to the full share when the last child's pension ends (`surv_full_year`, `surv_full_factor`; applied by `prost_update_stock`). |
| — | Source for new survivor pensions. | The client's aggregated workbook has stocks only; it gave the benchmark above and the spouse rate for pensioner deaths (0.43 instead of the assumed 0.71). |

#### I. Retirements piled up at 75 (found 18 Nov 2026; decided 19 Nov 2026: model without a cap)

In the Mexico golden run (0.1%), 29.5% of the projected old-age pensions with an amount start at 75,
the age at which everyone still affiliated is retired. Cause: the retirement model is applied with the
age held at 65 above 65 (`model_age_range: {min: 60, max: 65}`), so an eligible affiliate retires
with 6.7% (men) or 5.7% (women) a year from 65 to 74, whether contributing or not. Three fixes were
tested separately at 0.1% (scenarios `scenarios/MEX/retirement_tests/`, comparison
`tools/one_off/compare_mex_retirement_tests.py`, report `build/tests/mex_retirement_tests.md`):

| | Golden | A: model's own age curve to 75 | B: rates from the pensioner database | C: non-contributors claim at once |
|---|---:|---:|---:|---:|
| Share of awards at 75 | 29.5% | 0.9% | 2.9% | 20.6% |
| Share at 60 | 21.4% | 21.0% | 32.9% | 26.8% |
| Share at 70–74 | 10.9% | 32.6% | 6.9% | 10.1% |
| Mean age at award | 67.2 | 65.9 | 63.3 | 65.8 |
| Old-age pensioners 2030 (million) | 4.87 | 5.49 | 7.20 | 5.99 |
| Spending / wage bill 2030 | 13.6% | 15.2% | 20.1% | 16.0% |
| Spending / wage bill 2100 | 35.3% | 34.5% | 34.5% | 34.9% |

- A moves the pile-up to 70–72: the model's quadratic in age was estimated on ages 60–65 only, and
  rises to 67% a year at 71.
- B uses the hazards of Generic step 15 (39% at 60, 30–34% at 65 and after; key by age). Nearly
  everyone retires by the early seventies, as in the pensioner file; many more pensioners early on.
- C alone removes only a third of the pile-up: most people reaching 75 still contribute in the model.
- Engine: new scenario key `retirement.claim_when_not_contributing` (setting `retire_if_inactive`,
  default off; goldens unchanged).

**Comparison with the PROST 1 model of Mexico** (user request of 18 Nov 2026;
`PROST 1 input and master files\MEX\I_Mexico_IMSS_Base_DB.xlsx`, base year 2020). PROST 1 is a cohort
model with no retirement probabilities: retirement age 65 for both sexes (sheet General), and the
age pattern of retirement comes from the base-year stock of old-age pensioners by age (sheet Pension).
The rise of the share of the population drawing an old-age pension from one age to the next gives the
age at award it implies (cross-section, so cohort differences add noise above 70):

| Share of awards | PROST 1 (implied) | Golden | A | B | C |
|---|---:|---:|---:|---:|---:|
| at 60 | 28.3% | 21.4% | 21.0% | 32.9% | 26.8% |
| 61-64 | 46.9% | 23.0% | 21.8% | 36.0% | 28.6% |
| 65 | 6.3% | 3.6% | 3.2% | 7.3% | 3.0% |
| 66-69 | 12.7% | 11.7% | 20.5% | 14.0% | 11.0% |
| 70-74 | 3.4% | 10.9% | 32.6% | 6.9% | 10.1% |
| 75 and over | 2.4% | 29.5% | 0.9% | 2.9% | 20.6% |
| Mean age at award | 62.9 | 67.2 | 65.9 | 63.3 | 65.8 |

Contributors at each age relative to those at 55 (PROSTv2 runs: 2026; PROST 1: men, 2020):

| Age | 60 | 62 | 65 | 68 | 70 | 74 |
|---|---:|---:|---:|---:|---:|---:|
| PROST 1 | 0.51 | 0.31 | 0.14 | 0.07 | 0.04 | 0.02 |
| Golden | 0.71 | 0.69 | 0.47 | 0.16 | 0.13 | 0.06 |
| B | 0.74 | 0.57 | 0.38 | 0.11 | 0.09 | 0.04 |

- PROST 1 has no pile-up at 75; three quarters of its awards are at 60-64. Fix B is the closest on
  every line (B is built from the same kind of data: the pensioner stock). A puts a third of awards at
  70-74, which neither PROST 1 nor the pensioner file shows; C keeps a fifth at 75.
- In both PROSTv2 runs too many people still contribute after 60 (at 62, 0.57-0.69 of the number at
  55 against 0.31 in PROST 1). Part of the high spending of B in 2030 (20.1% of the wage bill) is the
  flow of the stock of eligible people of 60-74 retiring in the first years at the database rates;
  PROST 1 starts from a stock in which they have already retired.
- My suggestion: B as the Mexican baseline, then check its first years against the awards of
  2025-2026 if the client has them.

**Comparison with the raw pensioner file** (user request of 19 Nov 2026). Source:
`MEX\_IMSS Documents\Data_received in 2022\BM_IMSS_PENS73_2020_V2.txt`, the 1973-law pensions in
payment in 2020. Old-age pensions are `Tipo_pension` 1 (cesantía and vejez): 2,465,328 of them. The
age at award is the exact age from `Fecha_nacimiento` to `Fecha_inicio_pension`. These shares are for
the 894,915 awards of 2015-2019. Awards of 2010-2014 and of 2020 alone give the same shares, within
3 points.

| Share of awards | Raw file 2015-2019 | PROST 1 (implied) | Golden | A | B | C |
|---|---:|---:|---:|---:|---:|---:|
| at 60 | 50.9% | 28.3% | 21.4% | 21.0% | 32.9% | 26.8% |
| 61-64 | 29.8% | 46.9% | 23.0% | 21.8% | 36.0% | 28.6% |
| 65 | 6.8% | 6.3% | 3.6% | 3.2% | 7.3% | 3.0% |
| 66-69 | 8.3% | 12.7% | 11.7% | 20.5% | 14.0% | 11.0% |
| 70-74 | 3.1% | 3.4% | 10.9% | 32.6% | 6.9% | 10.1% |
| 75 and over | 1.1% | 2.4% | 29.5% | 0.9% | 2.9% | 20.6% |
| Mean age at award | 62.4 | 62.9 | 67.2 | 65.9 | 63.3 | 65.8 |

Retirement rates implied by the raw file. These are hazards: awards at age a divided by awards at a
or later, for the awards of 2015-2019, the same definition as Generic step 15.

| Age | 60 | 61 | 62 | 63 | 64 | 65 | 66-69 | 70-74 | 75-79 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Men, raw file (exact dates) | 0.50 | 0.23 | 0.20 | 0.18 | 0.20 | 0.34 | 0.22-0.25 | 0.23-0.24 | 0.26-0.27 |
| Men, B (`retirement_rates_MEX_pensioner_db.csv`) | 0.39 | 0.28 | 0.21 | 0.19 | 0.18 | 0.31 | 0.31 (held) | 0.31 | 0.31 |
| Women, raw file | 0.52 | 0.26 | 0.23 | 0.21 | 0.23 | 0.37 | 0.26-0.28 | 0.24-0.27 | 0.26-0.29 |
| Women, B | 0.39 | 0.31 | 0.25 | 0.23 | 0.21 | 0.34 | 0.34 (held) | 0.34 | 0.34 |

- In the raw file half of all old-age awards are at 60, and only 1% are at 75 or later. Every model
  run has fewer awards at 60: B is closest, with 33%.
- **B's rate at 60 is too low (0.39 against 0.50–0.52).** Step 15 works from `pensioners_MEX.dta`,
  which keeps only the age in 2020 and the year of award. So it estimates the age at award as
  age − (2020 − year of award), which can be one year off either way. It then drops the ages it puts
  below 60, so some of the awards at 60 are lost or moved to 61. The exact dates in the raw file
  avoid this.
- Above 65, B holds its rate at 65 (0.31–0.34). The raw file gives 0.22–0.27 at 66–79.
- The projected shares also depend on who is eligible at each age, not only on the rates. With more
  of the eligible people still contributing at 60–64 than in PROST 1 (table above), even the raw
  rates will put fewer awards at 60 than the raw file has.
- Updated suggestion: **B′**. This is B with the rates of the raw file: exact ages, by single age
  from 60 to 79, held after 79. It is a new rate file and needs no engine change. I would test it at
  0.1% before you decide.

**Built on 19 Nov 2026 (user decision): the model option without a cap, and B′ for the rate-table
option.** B′ = rates from the exact start dates (`Mexico\Code\00001`,
`retirement_rates_MEX_pension_start_dates.csv`), keyed by years from the normal retirement age, so a
change of the retirement age in the rules moves the rates with it. Runs at 0.1% (golden settings otherwise):

| Share of awards | Raw file 2015-2019 | Golden | A, no cap | B | B′ |
|---|---:|---:|---:|---:|---:|
| at 60 | 50.9% | 21.4% | 21.0% | 32.9% | 43.1% |
| 61-64 | 29.8% | 23.0% | 21.8% | 36.0% | 27.4% |
| 65 | 6.8% | 3.6% | 3.2% | 7.3% | 7.7% |
| 66-69 | 8.3% | 11.7% | 20.5% | 14.0% | 10.8% |
| 70-74 | 3.1% | 10.9% | 32.6% | 6.9% | 6.9% |
| 75 | 1.1% | 29.5% | 0.9% | 2.9% | 4.0% |
| Mean age at award | 62.4 | 67.2 | 65.9 | 63.3 | 63.2 |
| Spending / wage bill 2030 | | 13.6% | 15.2% | 20.1% | 19.9% |
| Spending / wage bill 2100 | | 35.3% | 34.5% | 34.5% | 34.1% |

- "No cap" equals A: everyone still affiliated retires at 75 (the mandatory age), so the model is never
  used above 75 anyway.
- B′ is the closest to the raw file on every line; the remaining gap at 60 (43% against 51%) comes from who
  is eligible at 60 in the model (more people still contributing at 60-64 than in the data, see above).
- The working baseline `scenarios/MEX/baseline.yaml` uses the model option without a cap; B′ is the
  table option (commented in the scenario). The golden scenario keeps the cap at 65.

**Decided by the user on 19 Nov 2026: the Mexican baseline uses the model without a cap**
(`scenarios/MEX/baseline.yaml`, `model_age_range: {min: 60}`); B′ stays available as the rate-table option.
Still to decide: re-basing the Mexico golden on it (approval and `update_golden.py`).

### 4. Albania

| # | Question | What is known | Used until answered |
|---|---|---|---|
| AN3 | Category I of the SII age table (2022: women 59y6m with 35 years, men 64y6m): who is in it and how many | Not identifiable in the contributor file. Men reach the general age in 2023, women in 2032 | Everyone is on the general rule (categories II and III, which are equal from 2014) |
| AN13 | Survivor rules not yet expressible: the widower's age of 60, the pension while caring for a child under 8, 50% for a single orphan alone (the model's families have two children on average, so orphans alone get 25% each = 50%) | Spouse 50% from 55, child 25% each (18, 25 if studying), parent 25%, family at most 100%; no ceiling on the children together (AN4, user 19 Nov 2026) | Engine work in a survivor step for Albania |
| AN19 | New old-age pensions fall from 38,200 (2023) to 23,000 (2030) and 14,500-21,000 a year after 2040; the old-age stock falls to 382,000 in 2050 (PROST 15: 601,000). Mean service at award rises from 30 to 34 years (SII 2022: 27): people with short careers do not reach 15 years | **Option (a) tried (user, 18 Nov 2026), little effect.** Engine: optional factors on the entry hazard by sex and age (`labour_market.entry_hazard_factors`). Factors from `Albania\Code\00009` (odds ratio of the share of the year contributed, histories against run, ages 45-64): men 0.62 / 0.87 / 0.89 / 1.42, women 0.47 / 0.64 / 0.99 / 1.60 for 45-49 ... 60-64. The run already had a higher share contributing at 45-54 than the histories (0.54-0.70 against 0.45-0.57) and a similar one at 55-64; return rates to contributing are 6-15% a year in the run against 4-7% in the histories. Run alb4 against alb3: new pensions 2030 23,400 / 24,800, 2040 15,500 / 14,200; old-age stock 2050 384,000 / 381,000. So the return to contributing is not the cause. Remaining causes: (1) too few new affiliates: 25,900 a year, from the rise of coverage by age, which leaves out everyone who joined and left (I3); (2) the inactive people under 50 have little service (2-6 years at 40-49) | Next: (b) give the inactive people under 50 the service of their donors at that age; (d) affiliation rates that include those who join and leave (calibrated so that the awards of 2030-2040 follow the cohorts' coverage); (c) retirement anchor as a last resort. I would do (d), then (b). `scenarios/ALB/baseline.yaml` keeps no factors; the variant is `scenarios/ALB/an19_tests/ALB_an19a.yaml` |
| AN20 | Disability | **Built (stage D1, 19 Nov 2026)**: `docs/disability_proposal.md`, section 6. Awards in 2023-2025 are 2,900-3,900 a year against about 2,130 in the data, because the engine counts more covered affiliates than the base-year file (939,000 against 788,000; same cause as AN19). The share of reduced pensions (half or more) matches the data (59%) | |

### 5. Mozambique

| # | Item | Status |
|---|---|---|
| — | Disability (INPS) | Left out: the base data have no disability pensions (user, 19 Nov 2026) |
| C1 | `max_reliable_age` 65 in the working baseline; the golden keeps 60 | Re-base with the goldens (section 1) |

### 6. Sources and provenance still to be supplied

| # | Item |
|---|---|
| C4 | 30.4 days a month for daily units (`engine/constants.do`). |
| C6 | Mozambique: the 8,758 MZN civil-service minimum wage (`reference_amounts.MW`), and whether it changes after 2024. It is not used by any threshold today. |
| C7 | Discount rates (Mozambique 0.035, Mexico 0.03); Mexico DC return 0.05, asset fee 0.005, annuity discount rate 0.035. |
| C8 | Mozambique: employer rate actually paid (1.4%, 3.8%, 3%) and administration cost share (2%). |
| C9 | Survivor structure: spouse age gap 5, children per family 2, records per family 1. |
| C10 | `retirement.anchor.share_of_eligible` 0.125 (anchor is off). |
| C14 | How the Mozambican defaults (affiliation rates, life-cycle model, entrant wages) were produced: the pre-processing scripts 03-08 still say `country = "MEX"`. |
| D | Law and article for every rule marked `TODO: source` in the rule specs. `python tools\prost_rules.py compile <scenario>` lists them. |

### M — Marola's edits (folded in 23-24 Nov 2026; `docs/marola_fold_in.md`)

| # | Country | Question | What we know | Proposal / decision needed |
|---|---|---|---|---|
| M1 | MEX | Correction 4 of Marola (script 07): count the eligible of the retirement model with the engine's rule (500 weeks, service before 1997 imputed), not 750 weeks since 1997. | The engine's pool was 2.2 times script 07's; the model gave 604 thousand new pensions in 2025 against 305,625 granted by IMSS in 2024. PROSTv2 has the uncapped model and the B' table instead. | **Tested 24 Nov 2026 (user request):** `Mexico\Code\00006`-`00007` (copies of Generic 07/08 with correction 4; pre-1997 service imputed with the generator's settings: first affiliation 16-26 men, 17-28 women, density x 1). Eligible person-years 50,952 against 22,572 (2.26 times); retirement rates 20-35% lower at each age (men at 60: 0.198 against 0.247). Run m12 (0.1%): new Ley 73 old-age pensions 609 thousand in 2025 (758 without the correction), 420-433 thousand a year in 2026-2030 (467-511 without), against 305,625 at IMSS in 2024: about 40% too many still. Awards move older: 63% at 66-74 (54% without; the raw file has 43-51% at 60). **It narrows the gap by about a third, it does not close it.** **In the Mexican baseline and golden from 24 Nov 2026 (user decision).** The remaining gap (about 425 against 306 thousand a year) is still open. |
| M2 | MEX | Correction 5 (script 00): the aggregates are of December 2024, so the 2020-2024 adjustment (wages, balances; pensions +26% with the CPI) should not be applied again. | Switches `rebase_wage`, `rebase_iacc`, `rebase_pensions` in Marola's copy; she kept the wage adjustment until the wage column of the aggregates is settled (daily wage of 2024 x 21 days). | **Deferred (as M1).** Would change the base-year wages, balances and pensions, and so every Mexican result; the Mexican golden would be re-based. |
| M3 | MEX | Correction 7 (script 03): date joiners with the affiliation observed in the records (loa - loa_pre97). | Joiners aged 50-54 were 46% too few, 55-59 70%, 60+ 97% (48 thousand a year, 2.7% of new affiliates). | **Deferred (as M1).** |
| M4 | MEX | `contributors_are_december` and `db_class_rule` (script 00). | December contributors: the aggregates count December, the generator counted anyone who contributed in the year (monthly average 18.1 million against 22.1 million at IMSS). DB class: the longest affiliation gets the DB class, so the DC class of older ages has no service; `since_start` gives it to those present since the start of the records. | **Deferred (as M1).** **7 Dec 2026 (Marola):** the December count is now in the Mexican copies `Mexico\Code\00009`-`00011` (`ref_month = 12`, `contr_ref_month = 12`; v3 base-year file, scenario `MEX_v3_rates_cons_pia_diag`): in the microdata, persons with a contribution in the year are 1.24 times those contributing in December. The generic generator is not touched; proposal: the same option there, off by default. `db_class_rule` is still open. **8 Dec 2026:** the IMSS split of the insured by law and age at Dec 2018 (file `Desagregacion_activos_97_73.xlsx` of Marola) shows the client's aggregates give almost all contributors aged 55 or more to the 1973 law: same cohort, 1973-law share 73% at 55-59 in 2018 against 99% at 62-66 in the model in 2025, 53% at 40-44 against 15% at 47-51. Proposal: split the contributors by law in `00010` with the 2018 shares by cohort. **Done in update 23** (`00010` change 6, `00015`; scenario MEX_v5_diag). |
| M5 | MEX | Entry and exit equations are fitted to steady-state rates; the panel gives 10% re-entry a year, the equations 26% (Marola; Asta: "something is not anchored right"). | `Mexico\Code\00005` (24 Nov 2026) fits both hazards to the observed transitions of the panel in the engine's 12-month form; see the results in the Closed part or the CHANGELOG. | Decide whether the Mexican baseline uses the panel models (run mar_m11_panel). |
| M6 | MEX | Retirement: which rule for the baseline (the user's decision of 23 Nov 2026: decide after comparing). | Runs m0 (model), m4 (model + claim when not contributing), m5 (B' table), m6 (B' + claim), m7 (model + 10% never claim): `build/tests/marola_tests.md`. | User's choice. |
| M7 | MEX | Targets by sex and age group (option C): which targets? | The test file (`Mexico\Inputs\labor_market_targets_by_group_MEX.csv`) keeps the base-year age profile and follows the H1 ramp: an ASSUMPTION; IMSS contributors by age (Marola quotes 841 thousand aged 60+ in December 2024) are not in the folders. | Provide IMSS contributors by sex and age group, or accept the base-year profile. |
| M8 | all | Not ported: dormant affiliates in the report, `wage_stats_min_obs`, a second retirement model for the DC class (D), wage flows of new and inactive members, weights for the entrants' drawn decile by age at entry. | See `docs/marola_fold_in.md`. | Ask if wanted. |

## Part 2 — Closed

### Engine, Mozambique and Mexico

### Closed on 23 Nov 2026

| # | Item | Outcome |
|---|---|---|
| AN26 (revised) | Lifetime wage decile of the Albanian histories. | **User request of 19 Nov 2026**, done 20-23 Nov. `Albania\Code\00013` (third version; the previous one kept as `Albania\Outputs\00013_previous_version_relative_positions.py.txt`, its output as `ALB_history_lifetime_decile_RELATIVE.dta`, its models as `*_LIFETIME_DECILE_RELATIVE.ster`). (1) Implied reference wage backed out for each award year 2016-2022 with that year's full period of Art. 92 (SII table: 428 months in 2016 ... 452 in 2022) and that year's social pension, taken as the minimum of the year's awards (6,858 in 2016 ... 8,102 in 2022); brought to 2022 with the SII average contributory wage (2018-2022 from the workbook; 2016-2017 at the 2018-2020 average growth, 3.9% a year: ASSUMPTION). Medians not at the minimum, 2022 terms: men 35,788 (2016 awards) falling to 29,937 (2022 awards), women 34,105 to 28,288; June 2022 contributors aged 40-59: men 40,000, women 39,500 (`Albania\Outputs\ALB_implied_wage_by_award_year.csv`). Pensioners' implied wages are 10-30% below contributors' wages, less for older awards (the revaluation index may be generous). (2) Pensioners not at the minimum: deciles from the POOLED wages of the base-year affiliates aged 40-59 of the same sex (observed June wages and the wages imputed in `00004`) and these pensioners' implied wages. (3) Pensioners at the minimum (26,015; 12-25% of each year's awards): wage imputed from their contribution density = service / months from age 20 to the award (the density from the 1995+ history is 0 for 72% of the men at the minimum, whose service is mostly before 1994): the density percentile among all pensioners of the same sex gives the wage at the same percentile of the implied wages above the minimum, capped at the highest wage consistent with a pension at the minimum (2,793 capped). Tried first and rejected: a random donor of the same density decile (within a low-density cell only high earners clear the minimum, so the women at the minimum came out with a higher median wage, 32,165, than the women above it, 31,470). Result: every pensioner at the minimum in decile 1; overall decile 1 38.5%, 2 16.2%, 3 none, 4 0.2%, 5 12.8%, 6 12.4%, 7 8.7%, 8 7.4%, 9 3.3%, 10 0.6% (the pooled cut points 2-4 are all at the minimum wage, 32,000). Entry and exit models re-estimated (`00014`). Run alb10 against alb9 (both 1%): spending / wage bill 0.2-0.5 points lower (27.96% against 28.20% in 2023; 19.41% against 19.74% in 2050), contributors 1-2% higher. Awards before 2016 (1% of the histories) are left without a decile. |

### Closed on 19 Nov 2026 (seventh round of answers)

| # | Item | Outcome |
|---|---|---|
| W-check | Does an entrant at the median of their age stay at the median? | **Yes.** Run `scenarios/MEX/wage_tests/MEX_wcheck.yaml` (Mexico 0.1%, person-year output; `tools/one_off/wage_check_median_entrant.py`, `build/tests/wage_check_median_entrant.md`): entrants of 2025-2026 aged 20-21 in lifetime deciles 5-6 (133 in the sample) earn, as a share of the average wage, men 0.50 at 20, 0.65 at 30, 0.66 at 40, 0.61 at 55 (base-year medians of those ages 0.47, 0.69, 0.65, 0.57; 2060 medians 0.50, 0.69, 0.78, 0.61); women 0.47, 0.62, 0.62, 0.55 (base year 0.45, 0.61, 0.60, 0.56). The critique's target (about 0.61 at 55 instead of about 0.49) is met. Small sample: single ages vary by a few points. |
| H1 | Employment target 0.453 against 0.315 in the base file. | **Built (user):** new scenario key `labour_market.target_ramp: {from: base_year, years: 5}` (engine: base-year rate measured as the labour-market step measures it; straight line to the file's target). In `scenarios/MEX/baseline.yaml`. Run h1ramp against mexsurv3 (0.1%, `tools/one_off/h1_ramp_report.py`): target 34.3%, 37.0%, 39.8%, 42.5%, 45.3% in 2025-2029, reached within half a point; affiliates aged 60+ contributing 15% in 2025 (28% without the ramp), the same from 2029; contributors 28.9 against 34.5 million in 2025, the same from 2030; spending / wage bill 16.4% against 12.9% in 2025 (smaller wage bill), within half a point from 2029. The goldens do not have the ramp. |
| AN4 | Survivors: children. | User: a child 25% with a spouse; children alone 25% each (2 children 50%, 3 children 75%), up to the family maximum of 100%; no 50% ceiling on the children. The spec already gives 25% a child and no children's ceiling; one orphan alone at 50% stays in AN13. |
| AN23 | Net amounts of the disability floor and care supplement. | User: net = gross less 11.2% social security contributions. New key `net_of_contributions` (schema) on `disability.minimum` and `disability.care_supplement`; `rules/ALB/rules.yaml` 0.112: floor 66.6% of the gross minimum wage, care 13.32% of the gross wage. |
| AN24 | Disabled mortality. | Accepted: population mortality (multiplier 1) for now. |
| AN25 | Child supplement of disability pensions. | Accepted: written, not simulated. |
| AN26 | Lifetime wage decile of the Albanian histories. | User: the pensioners are survivors of their cohorts, so use the contributors' wages for the decile boundaries. `Albania\Code\00013` revised: reference wage backed out in full for the awards of 2022 (SP = the minimum of the year, 8,102; full period 452 months), awards of 2016-2021 mapped to the 2022 distribution by rank; then placed on the June 2022 contributors' deciles (same sex, ages 40-59). Levels could not be compared directly (a career-average wage, median 27,865 ALL, is below today's minimum wage of 32,000: 70% fell in decile 1), so relative positions are used (each value / the median of its group). Result: decile 1 23% (pensions at the minimum), deciles 5-6 45%, 8-10 10%; deciles 2-3 empty (the contributors' cut points 1-3 are all at the minimum wage). Models re-estimated (`00014`; previous ones kept as `*_LIFETIME_DECILE_RANK.ster`); pattern still not monotone. Run alb9 against alb8: spending / wage bill within 0.2 points, age profile within a few hundredths. Limit: a pure level difference between pensioners and contributors cannot be identified, and career averages are less dispersed than single-year wages. |
| C12 | Blank family cap. | Confirmed: 9 = no cap; named `surv_no_cap` in `engine/constants.do` (results unchanged). |
| F3 | Accrual form `linear`. | Kept (used by Albania). |
| F7 | DB minimum-pension wage steps. | Confirmed. |


| # | Item | Outcome |
|---|---|---|
| C13 | Disability (status 3) in the reports but not modelled | Closed 19 Nov 2026: disability is modelled for DB schemes (Albania); the columns fill when the block is on |
| AN14 | Mothers with many children: no affiliate carried the group | Closed 18 Nov 2026: assigned in `Albania\Code\00004` (share by year of birth, linked to UN cohort fertility on 19 Nov) |

### Decisions

| Date | Decision |
|---|---|
| 16 Nov 2026 | No git; changelog plus dated zip snapshots. |
| 16 Nov 2026 | Scope: engine and charts script; pre-processing stays in `Mozambique/`. |
| 16 Nov 2026 | No person-year file in the golden; the export option is kept. |
| 16 Nov 2026 | A1: assumptions in a scenario file, separate from the rules. A2: one unit convention (fractions). A4: rule choices become parameters. |
| 17 Nov 2026 | Mexican UMA: 113.14 (2025), 117.31 (2026). |
| 17 Nov 2026 | Modules are Stata programs; every rule choice switchable; constants in one file; DC-only columns kept with neutral values. |
| 17 Nov 2026 | The Mexico golden uses a 0.1% sample. |
| 17 Nov 2026 | Golden inputs are frozen inside the project. |
| 17 Nov 2026 | One macro file for every country; the two-file form is dropped; the small change in Mexican results is accepted. |
| 17 Nov 2026 | Fix B1, B2, B5, B6, B7, B8; implement A3; A1 confirmed. Defer F1 and F2. |
| 18 Nov 2026 | B3, G3 confirmed; B9/E5 kept; C1 = 65; C3 derived; G1 Mexican files in `World Bank\Mexico`; G2 deleted after Phase 3. Survivors stage 2 started. |

### Items

| # | Item | Outcome |
|---|---|---|
| A1 | Assumptions separate from legal rules. | Done (scenario files). On 17 Nov the DC asset fee, flat fee and annuity discount rate were also moved from the rule spec to `finance.<scheme>` of the scenario: they are market values, not law. |
| A2 | One unit convention. | Done: fractions in the YAML; the compiler converts. |
| A3 | No DC stages without a DC scheme. | Done 17 Nov: no DC table is compiled and the DC programs are skipped (`has_dc`). `prost_no_dc` keeps the two general steps that lived in the DC program (months contributed; the ordering of rows by person, on which the random draws depend). Results unchanged. |
| A4 | Rule choices as parameters. | Done (steps 1h): growth rules, late credit, survivor dates and condition, top-up payer, DC payout. |
| A5 | Which run is the Mexican truth. | The three were identical (16 Nov). |
| B1 | DB lump sum 100 times too large. | Fixed 17 Nov. No effect on results (lump sum off). |
| B2 | A new affiliate could receive the id of someone who left. | Fixed 17 Nov: ids continue from the highest id ever used. Mexico 0.1%: 1,652 duplicate ids among projected pensions before, 0 after; no other number changed. Mozambique had none. |
| B5 | `start_year` 0 for base-year affiliates. | Fixed 17 Nov: base year − years of affiliation. Not in any regular output file (person-year export only). |
| B6 | Wage decile at retirement unweighted. | Fixed 17 Nov: weighted. No change in either golden (all retirees of a run carry the same weight). The deciles are still those of each year's retirees. |
| B7 | Different tests for the minimum-pension steps in DB and DC. | Fixed 17 Nov: both use "positive and not missing". Results unchanged. |
| B8 | Unit columns not read. | Fixed 17 Nov: every money column of the minimum- and maximum-pension tables has a unit column and the engine converts with it (`prost_to_currency`); a missing unit stops the run. Results unchanged. |
| B3 | Survivor pension not exposed to death in its first year. | Confirmed by the user (18 Nov 2026): intended. No change. |
| B9 / E5 | `db_accrual_rate` reported but not used by the formula. | Kept (user, 18 Nov 2026): it may be used for other countries. |
| C1 | `wages.max_reliable_age` for Mozambique. | 65 (user, 18 Nov 2026), in `scenarios/MOZ/baseline.yaml`. The golden scenario keeps 60 until the Mozambique golden is re-based (needs approval). |
| C3 | `retirement.max_eligibility_age` and `eligibility.mandatory_age`. | The same value (user, 18 Nov 2026): the compiler derives the first from the second; the scenario key is accepted only if equal, or when the rules have no mandatory age (Albania). Removed from the Mozambican and Mexican scenarios. Goldens unchanged (both 75). |
| G1 | Where the Mexican inputs and outputs live. | `World Bank\Mexico\Inputs` and `World Bank\Mexico\Outputs` (user, 18 Nov 2026). The Mexican inputs were copied there from `Mozambique\Input` (left untouched) and `PROSTv2\inputs\MEX`; `scenarios/MEX/` points to them; `tests/run_staged.ps1 -OutDir ..\Mexico\Outputs` writes a run there. The golden runs keep their frozen inputs. |
| G2 | The archived Mexico 1% golden of the legacy script (1.3 GB). | Keep until Phase 3 is accepted, then delete (user, 18 Nov 2026). To delete on that acceptance. |
| G3 | Weighted wage decile with fewer than 10 retirees. | Confirmed by the user (18 Nov 2026). |
| C2 | Mexican model age range in the Mozambican header. | Closed by the restructuring: it is `retirement.model_age_range` of the scenario, absent from the Mozambican one and unused under a rate table. |
| C5 | Mexican minimum service in weeks ÷ 52. | Closed: the spec holds weeks (`min_service: {weeks: 500}`). |
| C15 | Which version to freeze. | Superseded: the goldens were re-based on 17 Nov after your changes. |
| C16 | UMA 2025 and 2026. | Closed: your values are in the spec. |
| E1–E4 | Phase 1 design points. | Done as you answered (programs, switches, constants, DC columns). |
| F4 | Inputs drifting under the golden. | Closed: frozen in `tests/golden/inputs`. |
| F5 | Your rule changes of 16 Nov. | Closed: in `rules/MOZ/rules.yaml`; the engine equals your script on your settings. |
| F6 | Fewer than 10 retirees. | Closed: weighted-rank fallback. |
| F9 | Exactly 9 retirees. | Closed with B6. |
| F10 | One macro file. | Done 17 Nov. Mexico: same numbers of pensions; average pension −0.16% in 2050. Mozambique: differences of rounding size (1e-7), and GDP shares now run to 2100 (the old GDP file stopped in 2080). |

### Albania

### Fifth round (user's request of 19 November 2026)

| Item | Outcome |
|---|---|
| AN22 (fertility) | The user asked whether the UN fertility projections in `Generic\Input\Defaults\fertility` help with the mothers' route. They do. New step `Albania\Code\00010` computes each cohort's completed fertility from the UN WPP 2024 single-age rates for 1950-2100, medium variant (`Albania\Inputs\Defaults\fertility\cohort_fertility_ALB.csv`): 4.80 children for women born 1940, 2.96 for 1960, 2.70 for 1964, 1.83 for 1980 and 1.47 from 2000. The share of mothers' pensions among women's old-age pensions (cohorts 1940-1960: 22.6% to 3.7%) follows the share of women with six or more children: modelled as binomial(n, CTFR / n), with n = 27 fitted, the sum of squares (logs) is 0.13, against 0.27 for the old trend in year of birth. `00004` now scales the 1964 share (2.3%, unchanged) by that ratio: 1.7% for women born 1970 (was 1.2%), 0.8% for 1975, 0.4% for 1980 (unchanged), 0.27% for 1990 (was 0.1%), 0.14% from 2000 (was close to zero). Women born 1968-1990, who reach 55 in 2023-2045: 0.86% in the group, against 0.67% before. Expected effect: the route's share of women's awards in 2023-2045 rises from about 0.54% to about 0.7%. This is scaled from run alb3, not from a new run: at 1% the route has too few cases to measure the change. Remaining limit: fertility of all women, not of affiliated women |

### Fourth round (user's answers of 18 November 2026)

| Item | Outcome |
|---|---|
| AN21 | User data: core mandatory pension spending (old age, disability, survivors) 121,441 / 126,807 / 138,465 / 152,908 million ALL in 2021-2024. The base-year pensions x 12 give 134,316 million; the 2023 spending is that level held all year, so the 8.6% decided for 2023 first shows in 2024 (+10.4%). Spec: decided rates 2023 = 0, 2024 = 8.6%, prices from 2025 (`rules/ALB/rules.yaml`, source `user_2026_11_18_c`). Run alb3: 2023 139,168 (+0.5%), 2024 155,097 (+1.4%). Still open: 2022 spending (126,807) is 5.6% below the base-year level, so part of the 2022 increase was paid only in part of 2022; this does not affect the projection |
| AN22 | User: mothers of six or more children, all older than 8, may retire at 55 with 30 years of insurance (rule unchanged; label and source updated; no reduction, as the description gives none). The share of women in the group now falls by year of birth: 2.3% for those born 1964 or before (calibrated: the first run gave 1.7% of awards for 1.15%), then -10.7% a year of birth, the trend of the mothers' pensions among women's pensions for cohorts 1945-1960 (18.4% to 3.7%), i.e. falling fertility: 1.2% (born 1970), 0.4% (1980), 0.1% (1990); **replaced on 19 Nov 2026 by the link to the UN cohort fertility (fifth round)**. Run alb3: 0.54% of women's awards 2023-2045, 1.4% in 2023 |

### Decisions before the first version

| Item | Outcome |
|---|---|
| Base year | 2022 |
| Is `Contributors.csv` a panel? | No: every row is June 2022, and only people for whom a contribution was declared are in it |
| Source of longitudinal information | The months contributed per year of old-age pensioners |
| Disability pensions | Left out for now; pensions in payment stay in the stock |
| Social pension | Left out for now (it also goes to people who were never affiliates) |
| Early retirement | One rule set, `eligibility.early_routes` |
| Where things live | Code in `Albania\Code`, model inputs in `Albania\Inputs`, results in `Albania\Outputs` |

### Data

| # | Outcome |
|---|---|
| AD1 | Two targets. People contributing in a month: the June count, 664,509. People contributing at some time in 2022: the SII yearly figures, 686,756 employees and urban self-employed plus 62,070 rural = 748,826 |
| AD3 | **Done.** The 1,373 zero-wage jobs that carry a contribution receive an inferred wage (see AN1) and are flagged `wage_inferred`. The 17,438 zero-wage jobs with no contribution (17,238 persons with no other job) stay as affiliates not contributing in June |
| AD4 | A wage below the minimum wage is part of a month worked; kept as declared |
| AD6 | Weights are raised to the reported totals (old age 572,736, invalidity 67,167, survivors 47,020): source of truth. A row of the survivor file is a family (AR8) |
| AD7 | The reported new pensions (old age 35,288, invalidity 2,541, survivors 1,745) are the benchmarks; the awards of 2022 in the files are treated as incomplete when retirement rates are estimated |
| AD8 | The file gives the level of pensions at the end of 2022; the spending of 2022 (109,705 million for old age) is lower because pensions were raised during the year. Stated with the benchmarks |
| AD9 | Supplementary law attached by matching on sex, birth date and wage. Not needed while the supplementary schemes are left out (AR16) |
| AD10 | Contributors past the retirement age are treated as not yet retired |
| AD12 | The 7 months of difference between the service of the history and the service of the pension is accepted |
| AD13 | Pensions started before 40 and pensioners over 100 are kept and flagged; the oldest leave through mortality |

### Inactive affiliates (method in Part 3)

| # | Outcome |
|---|---|
| AI1 | Method accepted: people who will retire = recent awards; inactive = those people × (1 − share contributing at that age) |
| AI2 | The first estimate (about 1.4 inactive future pensioners per contributor near retirement) is accepted as the starting point |
| AI3 | Younger cohorts: the ratio of the older ages is held by sex, and falls with age below 40 in line with the share contributing. The alternatives are sensitivity runs |
| AI4 | Inactive people who will never retire are left out of the base year; one scenario parameter adds them for a sensitivity run |
| AI5 | The share contributing uses the years from 2012 only; no further adjustment |
| AI6 | People who contributed in 2022 but not in June: yearly total ÷ June count = 748,826 ÷ 664,509 = 1.127, about 84,000 persons |

### Rules

| # | Outcome | Source |
|---|---|---|
| AR2 | Required period for the basic amount: the "working period" of the SII table by year and sex (37 years 8 months in 2022, 40 years from 2029 for the general categories) | Workbook, sheet 3 |
| AR3 | Women's retirement age in 2022: 61 years 4 months, rising 2 months a year to 67 in 2056. Men 65, then 1 month a year from 2033 to 67 in 2056 | Workbook, sheet 3 |
| AR4 | Past wages are revalued each 1 January by the ratio of the average contribution of the last year to that of the year before. With a constant rate this is the growth of the average contributory wage | Workbook, sheet 3 |
| AR5 | Wages before 1994 use reference wages set by decree; not reproduced, they are inside the imputed base-year reference wage | Workbook, sheet 3 |
| AR6 | No ceiling on new pensions | User |
| AR7 | Minimum pension: no contributory old-age pension below the social pension. **Changes the plan**: the spec gets a `minimum_pension` block whose amount is the social pension | User |
| AR8 | A survivor pension of 100% is a spouse with two children, 75% a spouse with one child. Survivor pensions are capped at 100% | User |
| AR9 | 50% is the ceiling for the children together; the family ceiling is 100% | User |
| AR10 | Spouses who qualify only because they are unable to work are not modelled | |
| AR11 | Mothers with many children (Law 7703, Article 93, as amended by Law 104/2014): six or more children raised past age 8, age 55 (50 before 2015), 30 years of insurance; full pension by the standard formula, no reduction; optional. An early route for women: `from_age: 55, min_service: 30, reduction: none`. With less than 30 years: the normal age, partial pension | User (text of 18 November) |
| AR13 | Urban self-employed may choose a higher base; the declared base is kept. New self-employed enter on the minimum wage | User |
| AR14 | Rural subsidy 4,910 (highland) and 4,160 (lowland); the shares of the full contribution (67% and 57%) are kept when the minimum wage moves | |
| AR15 | Insured by the state budget (35,741) and voluntary insured (6,904) are left out; known gap | |
| AR16 | Supplementary schemes are left out for now (step A9 is not built). Supplementary pensions in payment stay in their own columns | User |
| AR17 | Indexation: decided rates for past years (2022: 9.5%, 2023: 8.6%), prices afterwards. The user can enter another set of rates by year. The engine has weights on prices and wages today, not rates by year: a dated list of decided rates is added in stage 2 | User |

Contribution rates (workbook, Law 10070): pension branch 21.6% (employer 12.79, employee 8.81) of
a social insurance rate of 24.5% (15 + 9.5); self-employed 23%. Late pension +0.5% a month; early
pension up to three years before the age with 35 to 40 years, −0.6% a month, permanent.

### Model and scope

| # | Outcome |
|---|---|
| AM1 | A retirement age in months is applied as the share of the cohort reaching the age in the year; checked against the engine in stage 2 |
| AM2 | Disability left out: the understatement of spending is recorded in the methodology and revisited after the first run |
| AM3 | The social pension amount moves with prices |
| AM4 | Transition probabilities have no wage term; an imputed decile from the starting pension is tested |
| AM5 | The age profile of wages is fitted on wages between the minimum wage and the ceiling |
| AM6 | Compensations and supplementary pensions in payment are reported separately, as state budget |
| AM7 | Superseded on 18 November: macro-economic and demographic inputs come from `Generic\Input\Defaults` where they cover the series, from PROST 15 otherwise (real wage growth; real GDP growth after 2031), and are extrapolated after 2080. **Done** (step C12) |
| AN8 | Horizon: closed. The default series run to 2100, so a run to 2100 is possible |

### Second round of answers (18 November 2026)

| # | Outcome | Source |
|---|---|---|
| AR1 | The basic amount is **not capped**: with more service than the period of Article 92 it is above the social pension (40 years in 2022: 8,588 × 40 ÷ 37.67 = 9,120) | User |
| AR12 | Early retirement of miners, oil and metallurgy workers is left out for now | User |
| AN1 | The 1,373 zero-wage jobs carrying a contribution of ALL 3,200 are rural lowland self-employed: wage = minimum wage, state subsidy 4,160 | User |
| AN5 | Minimum pension. Article 32(4): the total pension cannot be below the social pension; it applies to every pension from 15 years of insurance. Article 31/1: the reduced pension is the full pension, floor included, less 0.6% a month. So the floor is applied **before** the early reduction and there is no second floor after it. In the spec: `minimum_pension.applied: before_early_reduction`. No practical effect: an early pension needs a full insurance period | User (text on Articles 31/1 and 32) |
| AN9 | Population: the census-based projection of PROST 15 (2.405 million in 2022), not the default UN series (2.834 million). Years after 2080: AN18 | User |
| AN11 | Early pension: the route asks for the insurance period of the SII table of the year (37 years 8 months in 2022, 39 years in 2026, 40 from 2029). Confirmed | User |
| AN12 | Contribution rate: the pension branch, 21.6%. Confirmed | User |
| AN15 | Contribution ceiling: 114,671 in 2020; 132,313 in 2021; 141,133 in 2022; 149,954 from January 2023; 176,416 from 1 April 2023 to the end of 2025; 186,416 in 2026. To 2025 it rose at the rate of the minimum wage; from 2026 it rises by the same amount as the minimum wage. In the spec: dated ceilings and `ceiling_after_last_step: same_amount_as_floor`. The year 2023: AN16 | User |
| AN16 | Minimum wage: 32,000 in 2022; 34,000 to March and 40,000 from April 2023 (38,500 for the year); 40,000 in 2024–2025; 50,000 in 2026. The ceiling of 2023 is the average of its twelve months, 169,800.5. Confirmed | User |
| AN17 | The social-pension floor applies after the increase for late retirement (applied last). Confirmed | User |
| AN18 | Mortality and life expectancy: those of PROST 15 (input workbook sheet `MortalityRates`, 2022–2100; output sheets `Full_LE_M` and `Full_LE_F`, 2022–2080, extended to 2100 with the change of the life expectancy computed from the PROST 15 mortality rates). Population after 2080: the 2080 value moved by the change of the default (UN) projection | User |

### Third round of answers (18 November 2026)

| # | Outcome | Source |
|---|---|---|
| AD2 | Rural self-employed: the target is the SII total for 2022, 62,070 persons contributing at some time in the year (26,973 paid in June) | User |
| AD5 | The 27,564 jobs at unusual rates are classified as employees; wages kept as declared | User |
| AD11 | No full file of insured persons is available now; the imputations stand | User |
| AN2 | Mothers with many children: the share of women on this route is calibrated from the awards of this kind by year in the pensioner file | User |
| AN6 | The 2026 supplement of ALL 1,800 for mothers is not modelled | User |
| AN10 | Inflation: PROST 15 from 2022 (4.0% in 2022, 5.4% in 2023, 3.0% in 2030, 2.0% from about 2045), its 2080 value afterwards. Note: the PROST 15 figure for 2022 (4.0%) is below the observed 6.7%; only growth after the base year moves the model | User |

## Part 3 — Albania: how the number of inactive affiliates is obtained

Method accepted on 18 November 2026. **It is not yet applied**: the inactive persons are created
in step C3 of the plan. The table below is a first estimate for the ages close to retirement.

### Why it has to be estimated

The base-year file must hold every person who may still contribute or claim a pension. The SII
files hold the people for whom a contribution was declared in June 2022, and 17,238 people declared
with no wage and no contribution. The others are in no file. They are many: among people who later
reached a pension, 37% did not contribute in a given year at age 40 and about 60% at age 60.

### Three groups

| Group | Who | How the number is obtained |
|---|---|---|
| I1 | Contributed in 2022, but not in June | Yearly total ÷ June count = 748,826 ÷ 664,509 = 1.127: about 84,000 persons. The 17,238 zero-wage persons are observed members |
| I2 | Did not contribute in 2022, will retire | Steps 1 to 4 below |
| I3 | Did not contribute in 2022, will never retire | Not identified by the data; left out, one scenario parameter for a sensitivity run |

### The estimate of I2, step by step

1. **Share contributing, p(a).** From the contribution histories (`ALB_contribution_histories.dta`):
   for each sex and age a, the share of future pensioners who contributed in the year. Only the
   years from 2012 are used.
2. **People who will retire, R.** For cohorts close to retirement: the old-age pensions awarded in
   2019–2021, per year, from the pensioner file: 17,963 men and 15,989 women (SII reports 18,268 and
   17,020 for 2022). This assumes that the cohorts now aged 50 to 64 will retire in the same numbers
   as those just before them.
3. **Split.** Of the R people of an age, R × p(a) contribute and R × (1 − p(a)) do not. The second
   number is the inactive affiliates with pension prospects at that age.
4. **Check against the contributors.** R × p(a) should not be above the contributors seen in June,
   C(a). The difference C(a) − R × p(a) is the contributors who will not retire.
5. **Younger ages.** The ratio of inactive future pensioners to contributors of the older ages is
   held by sex, and falls with age below 40 in line with the share contributing.

### First estimate (not in any model file; computed before the 1,346 persons of AD3 were added)

| | Men, ages 55–64 | Women, ages 51–60 |
|---|---|---|
| Contributors in June, C | 72,892 | 64,675 |
| Share contributing, p (at 55 and 60) | 0.42 and 0.40 | 0.41 and 0.43 |
| Future pensioners contributing, R × p | 72,929 | 67,737 |
| **Inactive future pensioners, R × (1 − p)** | **106,707** | **92,153** |
| Contributors who will not retire, 1 − R × p ÷ C | 0% | −5% |

At these ages nearly every current contributor goes on to a pension (the negative value for women
means that the method slightly overstates R × p, or that the cohorts are smaller than those just
retired), and there are about 1.4 inactive future pensioners for each contributor.

### What is not done

- No correction for deaths between the age and retirement, and none for the size of the cohort.
- The inactive persons have not been created: step C3 gives each a donor history from the
  pensioner file (service, years since the last contribution) and a reference wage.
- I3 is not estimated.
