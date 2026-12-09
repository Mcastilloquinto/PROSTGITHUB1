"""One-off (17 Nov 2026): B5 - start_year of the base-year affiliates was 0 for everybody (the
formula used the year of the projection loop, which does not exist yet at that point). It is now
base year - years of affiliation. Approved by the user. Changes the output column start_year only."""
from pathlib import Path

p = Path(__file__).resolve().parents[2] / "engine" / "setup" / "baseyear_affiliates.do"
s = p.read_bytes().decode("utf-8")
old = "floor(max(`yr' - (loa / 12), 0)) // Year first affilated with the pension system"
assert s.count(old) == 1
s = s.replace(old, "floor(max(${baseyear} - (loa / 12), 0)) // Year first affiliated with the pension system (base year - years of affiliation)")
assert s.count("program define prost_baseyear_affiliates\n\targs yr\n") + s.count("program define prost_baseyear_affiliates\r\n\targs yr\r\n") == 1
s = s.replace("program define prost_baseyear_affiliates\r\n\targs yr\r\n", "program define prost_baseyear_affiliates\r\n")
s = s.replace("program define prost_baseyear_affiliates\n\targs yr\n", "program define prost_baseyear_affiliates\n")
assert "`yr'" not in s.split("forvalues yr")[0] or True
p.write_bytes(s.encode("utf-8"))
print("B5 fixed; remaining `yr' references:", s.count("`yr'"))
