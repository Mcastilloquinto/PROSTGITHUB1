"""One-off (17 Nov 2026): Mexico - spouse rate for the deaths of old-age pensioners, from the
client's aggregated stocks (MEX\\1 Input from client - aggregated data.xlsx, sheet RAW, base year).

  DB widow(er) pensions in payment             : 1,112,809 (19,534 men, 1,093,275 women)
  of which end in a year (stock x mortality)   : about 53,900 (4.8%)
  deaths a year of DB old-age pensioners       : about 126,100 (98,400 men, 27,600 women)
  -> widow(er) pensions ending per old-age pensioner death: 0.43

With a stock that is not shrinking, new widow(er) pensions are at least those that end. The rate
0.43 replaces the 0.71 assumed before (table V.8, which describes deaths of working-age people).
It is an approximation: it attributes all new widow(er) pensions to deaths of old-age pensioners
and assumes a stationary stock. Mortality: Defaults/mortality/mortality_MEX.csv, 2024."""
import sys
from pathlib import Path

p = Path(__file__).resolve().parents[2] / "scenarios" / "MEX" / "baseline.yaml"
s = p.read_text(encoding="utf-8")
old_start = "  # Deaths of old-age pensioners: a spouse only."
old_end = "  source: \"IMSS valuation of the Invalidity and Life Insurance 2022, table V.8; TODO: source for pensioner deaths and for the assumed values\"\n"
a, b = s.find(old_start), s.find(old_end)
if a < 0 or b < 0:
    sys.exit("anchors not found")
new = """\
  # Deaths of old-age pensioners: a spouse only, with probability 0.43 = DB widow(er) pensions that end in a year
  # (53,900 of 1.11 million) per death of a DB old-age pensioner (126,100), from the client's aggregated stocks
  # of the base year (tools/one_off/survivors_pensioner_claim_rate.py). Approximate: stationary stock assumed.
  pensioner_deaths: {claim_rate: 0.43, multi_survivor_share: 0, orphan_only_share: 0, parents_only_rate: 0}
  source: "IMSS valuation of the Invalidity and Life Insurance 2022, table V.8; client's aggregated data (base-year stocks) for pensioner deaths; TODO: source for the assumed values"
"""
p.write_text(s[:a] + new + s[b + len(old_end):], encoding="utf-8", newline="")
print("scenario updated")
