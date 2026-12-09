"""Build the Phase 0 baseline do-files from the frozen legacy scripts.

Each baseline do-file is the legacy script with ONLY the header locals listed below
changed (run settings, never model code). Every change is checked: the local must be
defined exactly once in the header block, otherwise the build stops.

Usage:  python build_baseline_dofiles.py <scratch_dir>
  <scratch_dir> receives the two check runs that are not golden files
  (second MOZ run for the determinism check, current master copy with Mexican settings).
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]            # PROSTv2/
LEGACY = ROOT / "legacy"
GOLDEN = ROOT / "tests" / "golden"
ENGINE = LEGACY / "1 - PROSTv2 - Build projection database - MOZ.do"
MASTER = LEGACY / "1 - PROSTv2 - Build projection database.do"
HEADER_LINES = 400                                    # the parameter block ends before this line


def q(s):
    return '"' + s + '"'


def patch(src: Path, dst: Path, changes: dict):
    lines = src.read_bytes().decode("latin-1").split("\n")
    report = []
    for name, value in changes.items():
        pat = re.compile(r"^(\s*local\s+" + re.escape(name) + r"\s*=\s*)(.*?)(\s*(//.*)?\r?)$")
        hits = [i for i in range(HEADER_LINES) if pat.match(lines[i])]
        if len(hits) != 1:
            raise SystemExit(f"{src.name}: local {name} found {len(hits)} times in the header")
        i = hits[0]
        m = pat.match(lines[i])
        old = m.group(2).strip()
        cr = "\r" if lines[i].endswith("\r") else ""
        lines[i] = f"{m.group(1)}{value}\t// BASELINE RUN SETTING (legacy value: {old}){cr}"
        report.append((i + 1, name, old, value))
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_bytes("\n".join(lines).encode("latin-1"))
    return report


def main():
    scratch = Path(sys.argv[1])
    out = {}

    # --- Mozambique golden: script as it stands; charts off.
    # extended_output stays 0: with it on, the run needs more than 20 GB of memory to append
    # the 76 person-year files (tried 16 Nov 2026, stopped after 30 minutes of swapping).
    moz = {
        "simname": q("MOZ_golden"),
        "outdir": q(str(GOLDEN / "MOZ")),
        "extended_output": "0",
        "output_charts": "0",
    }
    out["run_baseline_MOZ.do"] = patch(ENGINE, GOLDEN / "run_baseline_MOZ.do", moz)

    # --- Second, identical MOZ run (determinism check; not a golden file)
    moz2 = dict(moz, outdir=q(str(scratch / "MOZ_run2")))
    out["run_baseline_MOZ_run2.do"] = patch(ENGINE, scratch / "run_baseline_MOZ_run2.do", moz2)

    # --- Mexico golden: the SAME engine (MOZ copy) with the settings of the master copy
    mex = {
        "simname": q("MEX_golden"),
        "country": q("MEX"),
        "outdir": q(str(GOLDEN / "MEX")),
        "baseyear_data": q("synthetic_affiliates_1pct_sample_annualized.dta"),
        "pensioners_data": q("synthetic_pensioners_1pct_sample.dta"),
        "horizon": "80",
        "extended_output": "0",          # person-year file would be > 10 GB at 80 years
        "labor_market_mode": "1",
        "retirement_rule": "2",
        "job_cat_mode": "0",
        "dc_option_right": "1",
        "dc_year_start": "1997",
        "db_ref_wage_type": "1",
        "db_survivor_mode": "0",
        "retire_no_hope": "1",
        "drop_zero_pensions": "0",
        "gdp_fin_data": q(""),
        "output_charts": "0",
    }
    out["run_baseline_MEX.do"] = patch(ENGINE, GOLDEN / "run_baseline_MEX.do", mex)

    # --- Current master copy, Mexican settings as they stand (check run; not a golden file)
    master = {
        "simname": q("MEX_master"),
        "outdir": q(str(scratch / "MEX_master")),
        "histograms": "0",
    }
    out["run_check_MEX_master.do"] = patch(MASTER, scratch / "run_check_MEX_master.do", master)

    for f, rep in out.items():
        print(f)
        for line, name, old, new in rep:
            print(f"  line {line}: {name}: {old} -> {new}")


if __name__ == "__main__":
    main()
