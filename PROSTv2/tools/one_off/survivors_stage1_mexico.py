"""One-off (17 Nov 2026): survivors, stage 1 - Ley 73 survivor pensions for Mexico (working spec
and scenario; the golden copies under tests/golden are NOT touched: the golden is re-based only
with the user's approval). Also: the survivors of a pensioner are created for the DB scheme only
(a DC pensioner's survivor cover is stage 3). Audit trail only."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def edit(path, pairs):
    p = ROOT / path
    raw = p.read_bytes().decode("utf-8")
    crlf = "\r\n" in raw
    s = raw.replace("\r\n", "\n")
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit(f"{path}: expected one match, found {s.count(old)}: {old[:90]!r}")
        s = s.replace(old, new)
    if crlf:
        s = s.replace("\n", "\r\n")
    p.write_bytes(s.encode("utf-8"))
    print("patched", path)


edit("rules/MEX/rules.yaml", [
    ("  survivors: {enabled: false, source: 'TODO: survivor pensions are not modelled for Mexico'}\n", """\
  # Survivors of members and pensioners of the 1973 scheme (transition generation), paid year by year
  # by the Federal Government. Shares as in Cuadro 1 of the IMSS valuation of the Invalidity and Life
  # Insurance at 31 Dec 2022. Not modelled, by decision of 17 Nov 2026: the end of a widow's pension on
  # remarriage (with its settlement) and the final payment to an orphan.
  survivors:
    enabled: true
    on_death_of: [pensioner, active_member]
    active_member_condition: {min_service: {weeks: 150}}
    base: {for_pensioner: pension_in_payment, for_active_member: accrued_pension}
    family_cap: 1                      # the family's pensions together: at most the deceased's pension
    classes:
    - class: spouse
      share: 0.9
    - class: child
      share: 0.2
      share_if_no_parent: 0.3
      end_age: 16
      student_end_age: 25
    - class: parent
      share: 0.2
      only_if_no: [spouse, child]
    starts: {after_pensioner_death: year_after_death, after_active_member_death: year_of_death}
    source: 'TODO: articles of the 1973 law (the shares are those of arts. 127-137 of the 1997 law, IMSS valuation 2022, Cuadro 1)'
"""),
])

BEHAVIOUR = """\
survivor_behaviour:
  # Deaths in service: from table V.8 of the IMSS valuation 2022 (tools/calibrate_survivor_settings_MEX.py,
  # docs/mexico_survivor_calibration.md): 0.67 spouses, 0.94 orphans and 0.20 parents per death.
  claim_rate: 0.6702
  multi_survivor_share: 0.7
  records_per_family: 3            # a spouse and two child records
  children_per_family: 2           # assumed
  orphan_only_share: 0             # assumed: the table does not separate orphans without a parent
  parents_only_rate: 0.1995
  parents_per_family: 1            # assumed
  parent_age_gap: 25               # assumed
  spouse_age_gap: 5                # assumed
  student_share: 0.33
  # Deaths of old-age pensioners: a spouse only. No source in the IMSS documents: the spouse rate of
  # table V.8 weighted by the sex of the old-age pensioners (74% men) is used until a source is found.
  pensioner_deaths: {claim_rate: 0.71, multi_survivor_share: 0, orphan_only_share: 0, parents_only_rate: 0}
  source: "IMSS valuation of the Invalidity and Life Insurance 2022, table V.8; TODO: source for pensioner deaths and for the assumed values"

"""
edit("scenarios/MEX/baseline.yaml", [("finance:\n", BEHAVIOUR + "finance:\n")])
edit("engine/pens/mortality_and_survivors.do", [
    ("				keep if died_flag == 1 & pension_type == 1 & pension_benefit > 0 & !missing(pension_benefit)\n",
     "				// (pensioners of the DB scheme: the survivor cover of a DC pensioner is bought from the account and is not modelled yet)\n"
     "				keep if died_flag == 1 & pension_type == 1 & pension_benefit > 0 & !missing(pension_benefit) & pension_class != 2\n"),
])
print("done")
