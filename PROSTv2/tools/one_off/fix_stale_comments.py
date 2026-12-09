"""One-off (17 Nov 2026): comments that still spoke of the Excel workbooks. Comments only."""
from pathlib import Path

E = Path(__file__).resolve().parents[2] / "engine"
EDITS = {
    "load/models_and_tables.do": [("(sheet job_categories of the DB workbook)", "(compiled table db_job_categories)")],
    "load/rules_db.do": [("One Excel workbook (`db_parameters_data') is imported once before the main loop.",
                          "The compiled DB tables (build/params/<scenario>/db_*.csv) are read once before the main loop.")],
    "load/rules_dc.do": [("One Excel workbook is imported once before the main loop.",
                          "The compiled DC tables (build/params/<scenario>/dc_*.csv) are read once before the main loop.")],
    "blocks/year_params_dc.do": [("override from Excel when within data range", "reloaded from the compiled table while it has a row for the year")],
    "blocks/year_params_db.do": [("override from Excel when within data range", "reloaded from the compiled table while it has a row for the year")],
}
for rel, pairs in EDITS.items():
    p = E / rel
    s = p.read_bytes().decode("utf-8")
    for old, new in pairs:
        assert old in s, (rel, old)
        s = s.replace(old, new)
    p.write_bytes(s.encode("utf-8"))
    print("comments updated:", rel)
