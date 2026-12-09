"""One-off (17 Nov 2026): A3, second step. Skipping prost_funded_dc changed the Mozambican results:
that program also orders the rows by person (bysort) and counts the months contributed, which the
rest of the year depends on. prost_no_dc now does those two steps at the same place in the year."""
import sys
from pathlib import Path

p = Path(__file__).resolve().parents[2] / "run_model.do"
s = p.read_bytes().decode("utf-8")
PAIRS = [
    ("	if ${has_dc} == 1 prost_rules_dc\n", "	if ${has_dc} == 1 prost_rules_dc\n	if ${has_dc} == 0 prost_no_dc_setup\n"),
    ("		if ${has_dc} == 1 prost_year_params_dc `yr'\n		if ${has_dc} == 0 prost_no_dc\n", "		if ${has_dc} == 1 prost_year_params_dc `yr'\n"),
    ("		if ${has_dc} == 1 prost_funded_dc `yr'\n", "		if ${has_dc} == 1 prost_funded_dc `yr'\n		if ${has_dc} == 0 prost_no_dc\n"),
]
for old, new in PAIRS:
    if s.count(old) != 1:
        sys.exit(f"expected one match: {old!r}")
    s = s.replace(old, new)
p.write_bytes(s.encode("utf-8"))
print("run_model.do patched")
