"""One-off (17 Nov 2026), user decisions. RECORD ONLY - this file no longer runs anything.

B7 - the DB minimum-pension steps use the same test as the DC ones (> 0 and not missing):
     engine/blocks/minimum_pension_db.do, applied by the first run of this script.
B8 - every money column of the minimum- and maximum-pension tables carries a unit column and the
     engine always converts with it (program prost_to_currency in engine/load/rules_db.do, called
     for the DB and DC minimum- and maximum-pension tables). The engine edits were made by hand
     after the script stopped on a whitespace mismatch; the compiler edits are in
     b8_compiler_units.py.
Also the last literal age-group widths (baseyear_pensioners.do, labour_market_and_wages.do).
"""
