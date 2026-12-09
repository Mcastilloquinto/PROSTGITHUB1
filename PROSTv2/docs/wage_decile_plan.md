# Wage deciles: one decile within age and sex, kept for life

Written 19 Nov 2026 at the user's request, after an outside critique of how the model handles wages.
Sections 1-6 are the plan as first written. **Section 7 records the user's decisions and what was built
(W0-W3, 19 Nov 2026).**

## 1. The intended assumption

A new affiliate is given a wage decile **within their age and sex** and keeps it for life. All wages
then grow with the aggregate wage growth, adjusted for age, sex and decile, so a person who starts at
the median of their age stays at the median of their age. Career progression beyond that
(people moving between deciles) is not wanted.

## 2. What the model does today

There are two deciles in the data (Generic step 01):

| Variable | Ranking | Fixed for life? | Used by |
|---|---|---|---|
| `wage_decile_ref` | all affiliates together, all ages (relative wage in the last month of the panel) | yes | job entry and exit models (step 04, `i.wage_decile_ref`); the density draw for new affiliates; the engine's tables of sampled wages (decile x sex x age group); job categories (Mozambique) |
| `wage_decile` | the same number while working, 0 when not | yes | the life-cycle wage-growth model (step 05: `i.wage_decile#i.gender#i.age`, groups of sex x this decile) and the affiliate reports |
| `wage_decile_age_sex` | within age and sex, recomputed each year | no | **nothing** (it is in the files; the engine's comment saying the life-cycle model reads it is out of date) |

The entrant-wage table of step 05 ranks recent entrants **within their sex and five-year age group**.
So a new affiliate drawn at "decile 5" starts at the median wage of entrants of their age. From then on, the
engine reads the same number 5 as a **system-wide** decile: for job entry and exit, density, and wage growth.

The critique is correct. Checked on the Mexican base-year file (1% sample, contributors, weighted):

| Age | Median wage / average wage | System-wide decile of that median |
|---|---:|---:|
| 20 | 0.48 | 4 |
| 25 | 0.57 | 5 |
| 30 | 0.67 | 6 |
| 40 | 0.68 | 6 |
| 55 | 0.61 | 5 |

- The median contributor aged 20-21 is in system decile 4. At 54-56, **58%** of contributors are in a
  higher system decile, which is the critic's figure.
- Workers of 54-56 in system decile 4 earn **0.49** of the average wage, against **0.61** for the median
  55-year-old. A worker who is at the median at 20 and keeps "decile 4" therefore ends near 0.49 instead
  of 0.61. The critic gives about 0.40 for decile 5. The exact number depends on the growth profile, but
  the direction and size are the same.
- `wage_decile_age_sex` is missing for 61% of the base-year file: all the non-contributors.

By country:

| | Hazards use the decile | Wage growth uses the decile | Effect of the issue |
|---|---|---|---|
| Mexico (panel) | yes (system-wide) | yes (system-wide x sex x age) | full |
| Mozambique | yes (step 04 models with `i.wage_decile_ref`) | depends on the step 05 mode used (panel: yes; snapshot: no) | partial or full: to check |
| Albania (snapshot) | no (no wages in the histories, AM4) | no (sex x age only) | small: wages already keep their position within age; only the density draw and the sampled-wage table use the system decile |

## 3. What has to change, and why each piece

1. **One lifetime decile, ranked within age and sex.** It becomes a new variable, `wage_decile_life`. It
   is set once: in the base year from the person's wage relative to people of the same age and sex, and
   for a new affiliate by the uniform draw (1-10), which is then correct by construction.
2. **Wage growth that keeps a person at their rank.** The growth of decile d from age a to a+1 must be
   the growth of the d-th decile wage of the age profile (plus aggregate growth). Two ways:
   - **B (recommended): from the cross-section.** Growth(d, sex, a) = W_d(sex, a+1) / W_d(sex, a), where
     W_d is the mean wage of decile d among contributors of that age and sex in the base year, smoothed
     over age. A person at the median of their age stays at the median, which is exactly the assumption.
     It works for all three countries, including those with one month of wages.
   - **A: from the panel (Mexico only).** Regress each person's yearly wage growth on the
     within-age-and-sex decile **at the start of the year**, not at the end of the panel. Ranking people by their
     final wage and measuring their past growth over-states growth at the top and under-states it at the
     bottom (regression to the mean). It captures cohort effects but lets people drift off their rank.
     Kept as a check of B.
3. **Re-estimate job entry and exit with the lifetime decile** (Mexico step 04: `i.wage_decile_life` instead
   of `i.wage_decile_ref`). The engine predicts from whatever variables the stored model names. So once
   the variable exists, the old and new model files both work and need no switch.
4. **Engine tables keyed by the lifetime decile**: the table of sampled wages (decile x sex x age group;
   used for re-entrants with no wage history and when there is no entrant file), the density draw
   for new affiliates (P(density decile | wage decile), built in `setup/baseyear_affiliates.do`), and the
   join of the entrant-wage table. A scenario switch `wages.decile_basis: system | age_sex` chooses
   the key; `system` is today's behaviour, so the goldens can be kept until the user approves.
5. **System-wide deciles stay where they mean something:** job categories (Mozambique, shares by
   sex x pay decile of the Ministry file), and the reports (see choice 2).

## 4. Steps

| Step | Content | Files | Goldens |
|---|---|---|---|
| W0 | Diagnostic, no model change. A script that (a) reproduces section 2 for the Mexican, Mozambican and Albanian base-year files, and (b) follows the median entrant of age 20 in a golden run and reports their wage / average wage at 30, 40, 55. This gives the size of the problem in each country | `tools/one_off/wage_decile_diagnostic.py` | identical |
| W1 | Pre-processing, Mexico. Copies of Generic 01, 04, 05 in `Mexico\Code` (Generic stays read-only): `wage_decile_life` on the base-year file (contributors: wage within age and sex; non-contributors: the relative wage of the last month worked, ranked against people of the age and sex they had then); growth table by method B (and A as a check); entry and exit re-estimated; density table by the lifetime decile | `Mexico\Code`, `Mexico\Inputs` | identical (new files only) |
| W2 | Engine. Carry `wage_decile_life`; `wages.decile_basis` switch for the sampled-wage table, the density draw and the entrant join; a growth table by decile x sex x age read in place of the life-cycle regression when the scenario gives one; system-wide deciles for reports computed from each year's wages (choice 2) | `engine/setup/baseyear_affiliates.do`, `engine/sim/new_affiliates.do`, `engine/sim/labour_market_and_wages.do`, schema, compiler | identical with `system` |
| W3 | Tests and evaluation. Unit test: a person at the median of age 20 stays at the median of each age under method B. Mexico 0.1% variant with `age_sex` against the golden: wage by age and decile in 2030 and 2050 against the base-year cross-section; wage dispersion (P90/P10) over time; contributors by age; reference wage and pension at award | `tests/unit`, `scenarios/MEX/wage_tests/` | identical; variant reported |
| W4 | Mozambique and Albania: same steps where the diagnostic shows an effect. For Albania only the density draw and the sampled-wage table change | `Albania\Code`; Mozambique: see choice 3 | identical until approval |
| W5 | Switch the baselines to `age_sex` and re-base the goldens | `update_golden.py --reason` | **change, needs approval** |

Expected effect: older workers who started in the middle of their age earn more than today (Mexico: about
0.61 instead of about 0.49 of the average at 55 for the median entrant). Reference wages and pensions at
award rise for them, and the young earn about the same. The aggregate wage path does not change,
because the engine already rescales wages to the scenario's wage growth. But the rescaling then lowers
everyone's wage a little to offset the higher wages of older workers, so this has to be checked in W3.

## 5. Checks before switching (W3)

- Median entrant at 20 -> wage / average at 55 within a few points of the base-year median (Mexico 0.61).
- Within each age and sex, the simulated decile wages stay close to the base-year cross-section, grown
  with aggregate wages, over 2025-2050 (no drift of the age profile).
- P90/P10 of all wages stable over time (no spreading or squeezing caused by the method).
- Contributors by age and sex, and the share contributing, against the golden run: the re-estimated
  hazards should change them little.
- Spending / wage bill and the average replacement rate at award: reported, with the reason for any change.

## 6. Choices for the user

| # | Choice | Recommendation |
|---|---|---|
| 1 | Wage growth by method B (cross-section: everyone stays at their rank) or A (panel regression on the decile at the start of each year) | B, with A as a check for Mexico |
| 2 | Reports by wage decile: system-wide deciles of each year's wages (comparable across ages and years), or the lifetime decile | System-wide deciles of each year's wages, plus the lifetime decile as a new breakdown |
| 3 | Mozambique: the pre-processing scripts are in `Mozambique\`, which is read-only. Where should the copies go (e.g. `World Bank\Mozambique_Code` or `PROSTv2\preprocessing\MOZ`)? | Your call |
| 4 | Base-year non-contributors: rank by the wage they had when they last worked, against people of that age (Mexico panel); in Mozambique and Albania by the reference wage against contributors of their current age | As stated |

## 7. Decisions of 19 Nov 2026 and what was built

Decisions: (1) Mexico's wage growth from the longitudinal data, Mozambique's and Albania's from the
base-year wages at each age (changed for Mexico after the run comparison below: base-year wages in all three); (2) reports use system-wide deciles; (3) Mozambican scripts go in
`World Bank\Mozambique` (new files only); (4) non-contributors ranked as suggested; and **the same engine
rule for all three countries**, anchored on the economy-wide wage growth that the user gives.

**One engine rule** (`wages.growth_method: lifetime_decile_steps`, `engine/blocks/wage_steps.do`):

    wage(t) = wage(t-1) x (1 + economy-wide wage growth) x step(sex, age - 1, lifetime decile)

then the engine's existing rescaling makes the average wage grow by exactly the economy-wide rate of the macro
file. The table holds only steps relative to the average (1 = grows like the average), so it is a
derivative of the user's economy-wide growth and never changes the aggregate. A step is a ratio rather than
a share of the growth rate (the old rule was growth x relative factor). With a share, a year of zero
economy-wide growth would freeze every wage and remove the age profile. With a ratio, people still move along
their profile relative to each other, and the average still grows by exactly the user's rate.

- Lifetime decile (`wage_decile_life`): set once in the base year. Contributors: their wage, ranked among the
  contributors of the same sex aged a-2 to a+2. Non-contributors: their reference wage, ranked the same way at
  the age they last worked. New affiliates: the decile drawn for them (uniform 1-10), which is already a
  decile within sex and age group (the entrant-wage table is ranked that way). Kept for life.
- The density draw of new affiliates and the tables of sampled wages are keyed by the lifetime decile.
- Reports: `wage_decile` = system-wide decile of each year's wages (0 when not working).
- `wage_decile_ref` (the old system-wide decile) is still the variable the job entry and exit models read;
  re-estimating them on the lifetime decile is step W1b (not done).
- With `growth_method: lifecycle_model` (the default, kept by the two golden scenarios) nothing changes:
  both goldens identical.

Step tables (same columns `gender, age, decile, wage_step`):

| Country | Script | Method |
|---|---|---|
| Mexico | `Mexico\Code\00002 - MEX - Wage steps by lifetime decile from the panel.py` | Longitudinal data 1998-2020, years with 10 or more months. Each person's decile is fixed once, on their mean wage relative to the average over all their years, ranked within sex and year of birth; step = their relative wage in t+1 / in t; geometric mean by sex, age and decile; ages 15-60 |
| Mozambique | `Mozambique\11 - MOZ - Wage steps by lifetime decile (base-year wages).py` | step = mean wage of decile d at age a+1 / at age a, deciles within sex and ages a-2..a+2; ages 18-65 |
| Albania | `Albania\Code\00012 - ALB - Wage steps by lifetime decile (base-year wages).py` | the same code; ages 18-60 |

**Finding on the Mexican panel.** A first version ranked people every year on the previous year's wage.
It did not keep people at their rank: from 20 to 60 the relative wage of the lowest decile rose 25-40 times
and that of the highest fell, which is regression to the mean. With a decile fixed per person, ranks hold
and the steps fan out with age. But they are steeper than the cross-section. For the median worker, the wage
relative to the average multiplies by 2.4 (men) / 2.6 (women) from 20 to 55, while the median 55-year-old
earns only 1.3 / 1.2 times the median 20-year-old in the 2012 and 2020 cross-sections. Workers who keep
contributing full years have faster wage growth than the cross-section shows (selection of stayers, and
cohort differences). In the projection this steepens the age profile of wages over time; the run
comparison below measures it.

**Run comparison (W3, 19 Nov 2026; `tools/one_off/compare_wage_steps.py`, report `build/tests/wage_steps_comparison.md`).**
Mean wage of contributors aged 55-59 / mean wage of those aged 20-24, men (women in brackets). Each pair
uses the same settings (Mexico: the 0.1% golden scenario; Mozambique: the working baseline; Albania: runs
alb5 and alb6, both with disability on).

| Run | 2025 | 2035 | 2050 | 2075 |
|---|---:|---:|---:|---:|
| Mexico, old rule (golden) | 1.37 (1.29) | 1.54 (1.33) | 1.58 (1.41) | 1.42 (1.40) |
| Mexico, panel steps (00002) | 1.30 (1.23) | 1.10 (1.04) | 0.96 (0.92) | 1.07 (1.07) |
| Mexico, base-year steps (00003, check) | 1.37 (1.30) | 1.70 (1.46) | 1.66 (1.28) | 1.62 (1.44) |
| Mozambique, old rule | 3.18 (3.09) | 2.24 (2.50) | 2.10 (2.16) | 2.35 (2.28) |
| Mozambique, base-year steps | 3.11 (3.08) | 2.58 (2.61) | 2.30 (2.20) | 2.61 (2.35) |
| Albania, old rule | 0.77 (0.62) | 0.92 (0.69) | 1.09 (1.13) | 0.88 (0.93) |
| Albania, base-year steps | 0.68 (0.53) | 0.73 (0.56) | 0.83 (0.79) | 0.71 (0.66) |

Spending / wage bill in 2075: Mexico 23.8% (old), 23.9% (panel), 25.0% (base-year); Mozambique 19.7% / 19.2%;
Albania 32.8% / 31.2%.

- **The panel steps flatten Mexico's age profile** (55-59 / 20-24 falls from 1.30 to about 1.0). The panel
  gives large steps to young workers (stayers' wages grow fast). The engine then rescales every wage so that
  the average grows at the economy-wide rate, so workers whose steps are near 1 (older ages) lose ground every
  year. The panel steps are therefore not consistent with the base-year cross-section that the critique uses.
- **Base-year steps keep or steepen the profile** in all three countries. Mexico rises from 1.37 to about
  1.65. This measure is the mean wage by age, so it also moves with who keeps contributing. The job entry and
  exit models still read the system-wide decile (W1b not done), which changes the mix of deciles at older
  ages.
- These are means by age group from the reports; the median entrant's own path is not in the reports. A
  person-level check (follow the new affiliates of 2026 to 2061) needs the person-year file, which is off in
  these runs.

**Decided by the user on 19 Nov 2026, after this comparison: Mexico uses the base-year steps too**
(`Mexico\Code\00003`, `wage_steps_MEX_cross.csv`), so all three countries now use the same method as well as
the same engine rule. The panel steps (`00002`) are kept for comparison only.

Still to do: W1b (job entry and exit models re-estimated on the lifetime decile); a person-level check of the
median entrant's path (needs the person-year output); W5 (re-base the goldens on the new rule, with approval).

**W1b done (19 Nov 2026).** The Mexican job entry and exit models are re-estimated on the lifetime decile
(`Mexico\Code\00004`, a copy of Generic 04 with only the decile changed). Higher deciles within their age
leave less and come back less once they leave. A third of persons fall in decile 1: mostly people no longer
contributing, whose last wage was low for their age, as in the engine's base year. Run at 0.1% (golden
settings, base-year steps): the age profile drifts less than with the old models.

| 55-59 / 20-24 | 2025 | 2035 | 2050 | 2075 |
|---|---:|---:|---:|---:|
| Men, old models | 1.37 | 1.70 | 1.66 | 1.62 |
| Men, lifetime-decile models | 1.39 | 1.59 | 1.54 | 1.52 |
| Women, old models | 1.30 | 1.46 | 1.28 | 1.44 |
| Women, lifetime-decile models | 1.32 | 1.30 | 1.18 | 1.34 |

Contributors (29.2 against 29.2 million in 2075) and spending / wage bill (25.1% against 25.0% in 2075) barely
move. `scenarios/MEX/baseline.yaml` now uses the new models. Albania's models have no wage decile and
Mozambique's baseline has no entry or exit models, so neither needs re-estimating. Still to do: the
person-level check of the median entrant, and W5 (goldens).
