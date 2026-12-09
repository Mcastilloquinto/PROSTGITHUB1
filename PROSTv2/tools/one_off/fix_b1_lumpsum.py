"""One-off (17 Nov 2026): B1 - the DB lump sum used the employee contribution rate in percent
(7 instead of 0.07), so it was 100 times too large. Approved by the user on 17 Nov 2026.
No effect on either golden (the lump sum is switched off in Mozambique and Mexico)."""
from pathlib import Path

p = Path(__file__).resolve().parents[2] / "engine" / "blocks" / "top_up_and_lump_sum.do"
s = p.read_bytes().decode("utf-8")
old = "replace pension_lumpsum = los * avg_db_covered_wage * ${db_contribution_rate_ee} * (1 + ${db_lumpsum_interest})^yos"
new = "replace pension_lumpsum = los * avg_db_covered_wage * (${db_contribution_rate_ee} / 100) * (1 + ${db_lumpsum_interest})^yos"
assert s.count(old) == 1
s = s.replace(old, new)
old2 = "		// DB lump sum: contributions with interest (simplified)"
assert s.count(old2) == 1
s = s.replace(old2, "		// DB lump sum: employee contributions with interest (simplified): months of service x average covered wage x\n"
                    "		// employee rate (db_contribution_rate_ee is in percent) x (1 + interest)^years of service")
p.write_bytes(s.encode("utf-8"))
print("B1 fixed")
