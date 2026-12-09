"""Replace a golden baseline with the outputs of a finished run. THE ONLY WAY a golden changes.

    python tests/golden/update_golden.py <scenario.yaml> <run folder> <golden folder name> --reason "<why>" [--yes]

Run it only when a change is MEANT to change results and the user has approved it. It
  1. checks that the run folder holds a complete run of the scenario (all output files);
  2. shows how the new outputs differ from the current golden (compare_runs.py) and asks for
     confirmation (skip with --yes);
  3. copies the outputs and the run log into tests/golden/<golden folder name>/;
  4. appends the date, the reason, and the checksum of every golden file to tests/golden/GOLDEN_LOG.md.
Nothing else in the project writes to the golden folders.
"""
import argparse
import datetime
import hashlib
import re
import shutil
import subprocess
import sys
from pathlib import Path

G = Path(__file__).resolve().parent
EXPECT = ["Affiliates-", "Financing.csv", "Inyear-Affiliate-Reporting-Breakdowns.csv", "Inyear-Affiliate-Reporting-Totals.csv",
          "Inyear-Pensioner-Reporting-Breakdowns.csv", "Inyear-Pensioner-Reporting-Totals.csv", "Macro-assumptions.csv",
          "Pensioners-", "Timing-Profile.txt"]


def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("scenario")
    ap.add_argument("run_folder")
    ap.add_argument("golden")
    ap.add_argument("--reason", required=True)
    ap.add_argument("--log", default="", help="Stata log of the run, to keep with the golden")
    ap.add_argument("--yes", action="store_true")
    a = ap.parse_args()
    name = re.search(r"^name:\s*(\S+)", Path(a.scenario).read_text(encoding="utf-8"), re.M).group(1)
    run = Path(a.run_folder)
    files = sorted(run.glob(f"1_PROSTv2-{name}-*"))
    missing = [e for e in EXPECT if not any(e in f.name for f in files)]
    if missing:
        sys.exit(f"{run}: not a complete run of {name}; missing {missing}")
    dest = G / a.golden
    if dest.exists() and any(dest.iterdir()):
        r = subprocess.run([sys.executable, str(G / "compare_runs.py"), str(dest), name, str(run), name], capture_output=True, text=True)
        print(r.stdout[:6000])
        if r.returncode == 0:
            print("The run is identical to the current golden: nothing to update.")
            return
    if not a.yes and input(f"Replace the golden in {dest} with this run? Type yes: ").strip().lower() != "yes":
        sys.exit("Not updated.")
    dest.mkdir(parents=True, exist_ok=True)
    for old in dest.glob("1_PROSTv2-*"):
        old.unlink()
    for f in files:
        shutil.copy2(f, dest / f.name)
    if a.log:
        shutil.copy2(a.log, dest / f"run_{name}.log")
    lines = ["", f"## {datetime.date.today().isoformat()} - {a.golden} ({name})", "", f"Reason: {a.reason}", "",
             f"Scenario: `{Path(a.scenario).as_posix()}`. Run folder: `{run.as_posix()}`.", "", "| file | bytes | SHA-256 |", "|---|---|---|"]
    for f in sorted(dest.iterdir()):
        lines.append(f"| `{a.golden}/{f.name}` | {f.stat().st_size:,} | `{sha(f)}` |")
    log = G / "GOLDEN_LOG.md"
    head = "# Golden baseline log\n\nEvery update of a golden baseline, written by `update_golden.py`. The first goldens (16 Nov 2026) are in `MANIFEST.md`.\n"
    log.write_text((log.read_text(encoding="utf-8") if log.exists() else head) + "\n".join(lines) + "\n", encoding="utf-8")
    print(f"golden {a.golden} updated: {len(files)} files; logged in {log.name}")


if __name__ == "__main__":
    main()
