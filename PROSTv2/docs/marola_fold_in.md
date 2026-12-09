# Marola's edits of 5-23 November 2026: how they are folded into PROSTv2

Source: `Generic\Marola edits` (read-only): the do-files marked `[for Duncan]` (`marked_places.csv`, 107 places) and
`PROST2_my_version_and_approach_2026-11-23_1239PM.docx`. Their base was Duncan's generic engine of 12 November
(`1 - PROSTv2 - Build projection database - ANNUAL DATA VERY LOW.do`). PROSTv2 was rebuilt from the same generation of
code as rule specs (`rules/<ISO3>/rules.yaml`), scenarios (`scenarios/<ISO3>/*.yaml`), a compiler
(`tools/engine_tables.py`) and an engine split into programs (`engine/`). So the edits were ported item by item, not
merged as a diff. Plan approved by Duncan on 23 Nov 2026; work done 23-24 Nov 2026.

**For future edits:** please make them in PROSTv2. A switch of the old engine (a global in the Parameters sheet) is a
key of the scenario file (run settings, behaviour) or of the rule spec (legal rules, with a `source`); the schema
(`schema/*.schema.json`) lists the keys, `docs/block_library.md` explains the rule keys. Every key below is off by
default, so the existing results do not change unless a scenario asks for it.

## Corrections

| # | What | In PROSTv2 |
|---|---|---|
| 1 | DB annuity factor: i - g keeps its sign | **Ported** (`engine/sim/retirement.do`); i = g gives T / (1 + i). Always on (a bug fix). The DC annuity factor has the same pattern (`max(i - g, 0.001)` in `blocks/funded_dc.do`), but its spread is the real annuity rate, positive in every scenario; left as it is |
| 2 | DC minimum-pension tests used last year's minimum | **Ported** (`blocks/funded_dc.do`: the eligibility block now follows the minimum of the year). Always on. No effect in Mexico while the balance test is off |
| 3 | DC early retirement: balance test against the minimum at a reference age | The multiple was already in PROSTv2 (`eligibility.min_annuity_multiple_of_minimum`, Mexico 0, as you concluded). **Ported** the reference age: `eligibility.min_annuity_reference_age` (art. 158: 60) |
| 4 | Script 07: eligible counted with the engine's rule | **Tested** (24 Nov, user request): `Mexico\Code\00006`-`00007`, model `*_C4.ster`, run m12. New Ley 73 pensions 609 thousand in 2025 and about 425 thousand a year after (without: 758 and about 500; IMSS: 305,625). Narrows the gap by about a third. **In the Mexican baseline and golden from 24 Nov 2026** (user decision; `docs/open_questions.md` M1) |
| 5 | Script 00: no second 2020-2024 adjustment of Dec 2024 aggregates | **Deferred**, as 4 |
| 6 | Base-year reference wage stopped at the ceiling | **Ported** as `data.cap_base_reference_wage` (scenario) |
| 7 | Script 03: joiners dated with the observed affiliation | **Deferred**, as 4 |
| 8 | Return wage apart from the pension base (`wage_reentry`) | **Ported**: an optional column `wage_reentry` of the base-year file is used when present |
| 9 | DB policy read at the last year of the policy sheet | **Already fixed** in PROSTv2 (`load/rules_db.do` keeps the accrual sheet's last year in its own global, from the Mozambican engine) |
| 10 | Entrant wage table on the scale of the base-year wages | **Ported** (`setup/baseyear_affiliates.do`). No effect while `base_wage_factor` = 1 |

## Options

| | What | In PROSTv2 |
|---|---|---|
| A | Indexation of each amount after its last row with coefficients | **Ported**: every growth rule (`after_last_step`, `bands_after_last_step`, `tiers_after_last_step`, `ceiling_after_last_step`) also takes `{coefficients: {inflation, real_wage, anchor}}` |
| B | Contributions in the report | **Ported** as `dc_*` columns of `Financing.csv` (user decision of 24 Nov 2026; first written as a file of its own, `DC-Financing.csv`): contributions of the DC class by payer, covered wage bill, contributors at the ceiling, and the payments of DC old-age pensions by payer) |
| C | Employment target by age group and year | **Ported** as `labour_market.targets_by_group` (a file by year, sex and/or age group; one anchor multiplier per group). It also gives the split by sex discussed on 18 Nov |
| D | Second retirement model for the DC class | **Not ported**: depends on correction 4 (deferred) |
| E, N | New survivor pensions, orphans | **Superseded**: PROSTv2 has a full survivor module (spouse, children, parents; deaths of members and pensioners; DC capital sums and insurers; calibrated per death to IMSS table V.8, the approach Sergiy asked for) |
| F | Share of the eligible who never claim | **Ported** as `retirement.never_claim_share` (and `never_claim_share_base`), with any retirement behaviour |
| G, G2 | State pays when the account runs out; base-year DC stock paid by the state | **Ported**: `minimum_pension.paid_when: account_exhausted` and `minimum_pension.stock_paid_by_government` of the funded scheme (`blocks/dc_guarantee.do`) |
| H | Affiliation rates by year | **Ported**: a column `year` in the affiliation file |
| I | Retirement table by year | **Already in PROSTv2** (`retirement.behaviour: rate_table`, keyed by year, sex and years from the retirement age) |
| J | Flat amount by years of service | **Already in PROSTv2** (`accrual.flat_component`, built for Albania) |
| L | Mortality at the age of the start of the year | **Ported** as `run.mortality_at_start_of_year` |
| M | Employment transitions off | **Already in PROSTv2** as `labour_market.mode: closed_workforce` (everybody contributes 12 months; hires to a workforce target). Difference: M keeps non-contributors at 0 |
| - | `no_new_affiliates` | **Ported** as `labour_market.closed_group` |
| - | `wage_by_months` | **Ported** as `run.wage_average_over_months` |
| - | `wage_stats_min_obs` | **Not ported**: PROSTv2 fills thin cells hierarchically (decile x sex x age, then decile x age, then age) and, with the lifetime-decile wage steps, entrants draw from the entrant table |
| - | dormant affiliates in the report | **Not ported** (needs a decision on the report layout) |
| - | `new_pension`, `loa`, `pension_end_year` in the outputs | **Already in PROSTv2** (`startyear`, `loa`, `pension_end_year`, `pension_age_award` are in the pensioner file) |
| - | configuration layer (00_master.do, Parameters sheet, step numbers, suffixes, `seed_projector`) | **Replaced** by the scenario file |

## Points of 18 November

| Point | In PROSTv2 |
|---|---|
| Wage growth by age from base-year ratios; the age where it stops a parameter | **Done** (19 Nov): `wages.growth_method: lifetime_decile_steps`, steps by sex, age and lifetime decile from the base year, anchored on economy-wide growth; `max_reliable_age`, `pool_ages_from` |
| Wage decile within age and sex; models re-estimated | **Done** (19 Nov): lifetime decile within sex and age +-2; entry and exit models re-estimated (Mexico `Mexico\Code\00004`) |
| Decile of new affiliates: rank the drawn wage | **Ported** as `wages.rerank_entrants`. Weights for the drawn decile by age at entry: not done |
| Wages of new affiliates and inactive members as flows | Not done |
| Entry/exit equations against the panel (26% re-entry vs 10%) | **Open** - the largest modelling question left (see `docs/open_questions.md`) |
| Retirement at 75 | `retirement.claim_when_not_contributing` (the rule discussed) and `never_claim_share` (F); compared in the Mexican tests |
| Employment target by sex | `labour_market.targets_by_group` |
| Gender wage gap parameter with a path | **Ported** as `wages.female_wage_path` |
| Survivor pensions per death | **Done** |

## Test results (Mexico 0.1%, 80 years; `build/tests/marola_tests.md`)

Runs in `World Bank\Mexico\Outputs\mar_*`, scenarios `scenarios/MEX/marola_tests` (`tools/one_off/make_marola_tests.py`),
each the Mexican baseline at 0.1% with one change. Reference m0: spending 16.4% of the wage bill in 2025, 17.9% in
2050, 36.0% in 2100.

| Run | Change | Result |
|---|---|---|
| m1 | correction 6 (cap) | negligible (spending within 0.3 points) |
| m2 | G and G2 | the state pays the DC guaranteed pensions only after the accounts run out: 203 instead of 381 bn MXN in 2050, 5.2 instead of 9.6 trillion in 2100; 1.1 instead of 3.4 million pensions with a state payment in 2050. In 2030 it pays more (4.0 against 0.5 bn: the 59 thousand DC pensions of the base-year file). Scheme spending unchanged |
| m3 | L (mortality at start of year) | more pensioners (8.76 against 8.26 million in 2050); spending 19.1% (2050) and 37.2% (2100) |
| m4 | claim when not contributing | 2.4 million new Ley 73 pensions in 2025 (the eligible non-contributors of the base year all claim at once), then 0.75 million in 2026; spending 21.8% in 2025 |
| m5 | B' rate table | 1.13 million new pensions in 2025, 0.95 million in 2026; 43% of awards at 60 |
| m6 | B' + claim when not contributing | 2.6 million in 2025 |
| m7 | 10% never claim | 676 thousand new pensions in 2025; spending 32.2% in 2100 |
| m8 | targets by sex and age group (base-year age profile) | contributors aged 60+: 628 thousand in 2025 (reference 1.11 million; IMSS December 2024: 841 thousand, Marola), 872 thousand in 2050 (3.07 million); women's relative wage lower (composition) |
| m9 | entrants re-ranked | about half of the entrants move decile; spending 35.4% in 2100 |
| m10 | women's relative wage +10% by 2050 | women / men average wage 0.894 in 2050 and 0.936 in 2100 (reference 0.812, 0.851): exactly the path |
| m11 | entry and exit fitted to the panel (`Mexico\Code\00005`) | re-entry 10% a year as in the panel; contributors aged 60+ 577 thousand in 2025; spending 16.3% in 2050, 33.2% in 2100 |
| m12 | retirement model with correction 4 (`Mexico\Code\00006`-`00007`) | new Ley 73 pensions 609 thousand in 2025, 420-433 thousand a year in 2026-2030 (IMSS 2024: 305,625); 63% of awards at 66-74; spending 15.0% in 2030, 35.7% in 2100 |

**Retirement (the user's decision of 23 Nov 2026: decide after comparing).** No variant reproduces IMSS: 305,625 new
Ley 73 pensions in 2024. The model gives 758 thousand in 2025 and about 500 thousand a year after; the B' table more
(0.95-1.1 million); claiming when not contributing creates a backlog of 2.4-2.6 million in the first year. The pool of
eligible affiliates is too large, which is what Marola's correction 4 addresses (the model is estimated on a pool
2.2 times smaller than the engine's). Recommendation: take up M1 (correction 4) before choosing the retirement rule;
of the rules on today's inputs the uncapped model (m0) is the closest. Awards at 75 or later are already below 1%
with it (Marola measured 18% with the capped model).
