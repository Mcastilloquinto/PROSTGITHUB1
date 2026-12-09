"""One-off (17 Nov 2026): section H of docs/open_questions.md after the user's answers on the Mexican survivors."""
import sys
from pathlib import Path

p = Path(__file__).resolve().parents[2] / "docs" / "open_questions.md"
s = p.read_text(encoding="utf-8")
start, end = "### H. Mexican survivor benefits", "### Sources and provenance still to be supplied"
a, b = s.find(start), s.find(end)
if a < 0 or b < 0:
    sys.exit("markers not found")
NEW = """### H. Mexican survivor benefits (stage 1 built on 17 Nov 2026; stages 2 and 3 not started)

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

**H1 — the labour-market issue, explained.** It is about how many affiliates the model has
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
| H6 | In the year of return after a long absence, the months worked count at once toward the 26 or 52 weeks, so a person can be covered up to a year early. | Accept. |
| H8 | Switching a rule on changes every later random draw, so two scenarios differ by noise as well as by the rule. The survivor block could draw the children's ages without advancing the run's stream; that would change the Mozambique golden once. | Your decision. |
| H9 | Heirs' lump sum (art. 302): when the survivor pension of a 1997 member is refused, the heirs receive the account balance. | Build with stage 2. |
| H10 | The base for a death in service under the 1973 law is the accrued pension without the age reduction; no floor at the minimum pension is applied before the shares. | Confirm. |
| H11 | The spouse's return to the full share waits for the youngest child's ordinary end age (16), not for a student's 25. | Accept, or say if students should be waited for. |
| H12 | The split at 50 uses the table's averages unchanged for younger deceased (0.94 orphans per death) although the table's average includes the older deceased who have none; younger deceased are therefore slightly understated. | Accept until there is data by age of the deceased. |

Closed on 17 Nov 2026:

| # | Item | Outcome |
|---|---|---|
| H2 | Too many orphans for the 1973 scheme. | Family settings split by age of the deceased (`survivor_behaviour.older_deaths`, from 50): a spouse or parents (aged 72 and over in table V.8), no children. New child pensions fell from about 63,000 to almost none a year. |
| H5 | What `spell_length` holds. | Confirmed in `Generic\\01 - Pre-processing - Generate baseyear dataset.do`: a spell is a run of months with the same status, so for a person not contributing it is the run of months not worked (within the data window, at most 282 months). The annual conversion keeps the maximum of the year. |
| H7 | Spouse kept the reduced share. | A spouse returns to the full share when the last child's pension ends (`surv_full_year`, `surv_full_factor`; applied by `prost_update_stock`). |
| — | Source for new survivor pensions. | The client's aggregated workbook has stocks only; it gave the benchmark above and the spouse rate for pensioner deaths (0.43 instead of the assumed 0.71). |

"""
p.write_text(s[:a] + NEW + s[b:], encoding="utf-8", newline="")
print("section H rewritten")
