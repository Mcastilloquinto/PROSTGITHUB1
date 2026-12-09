"""Copy the input files of a golden scenario into tests/golden/inputs/<ISO3>/ and point the scenario
at the copies, so that the regression test does not depend on files outside the project
(decision of 17 Nov 2026, after an input in Mozambique/Input was replaced under the golden).

    python tests/golden/freeze_inputs.py tests/golden/MOZ_golden.yaml [more scenarios]

For each scenario: compile it, take every file named in its settings (relative to the input folder;
estimation results get their .ster), copy it keeping its sub-folder, rewrite `input_folder` (and
file names that pointed outside the input folder), and list the copies with their checksums.
Run once per golden; afterwards the scenario reads only tests/golden/inputs.
"""
import csv
import hashlib
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SKIP_KEYS = {"simname", "country", "indir", "outdir", "charts_dir", "chart_script", "chart_label_db",
             "chart_label_dc", "chart_years", "chart_currency"}


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def main():
    for scen in sys.argv[1:]:
        scen = (ROOT / scen).resolve() if not Path(scen).is_absolute() else Path(scen)
        subprocess.run([sys.executable, str(ROOT / "tools" / "prost_rules.py"), "compile", str(scen)],
                       check=True, stdout=subprocess.DEVNULL)
        text = scen.read_text(encoding="utf-8")
        name = re.search(r"^name:\s*(\S+)", text, re.M).group(1)
        iso = re.search(r"^country:\s*(\S+)", text, re.M).group(1)
        rows = list(csv.DictReader(open(ROOT / "build" / "params" / name / "settings.csv", encoding="utf-8")))
        S = {r["key"]: r["value"] for r in rows}
        indir = Path(S["indir"])
        dest = ROOT / "tests" / "golden" / "inputs" / iso
        print(f"\n{name}: inputs -> {dest}")
        for r in rows:
            v = r["value"]
            if r["type"] != "str" or not v or r["key"] in SKIP_KEYS:
                continue
            for cand in (indir / v, indir / (v + ".ster")):
                if cand.is_file():
                    src = cand.resolve()
                    try:
                        rel = src.relative_to(indir.resolve())
                    except ValueError:                       # a file outside the input folder: keep its name only
                        rel = Path(src.name)
                        text = text.replace(v, src.name)
                    out = dest / rel
                    out.parent.mkdir(parents=True, exist_ok=True)
                    if out.resolve() != src:
                        shutil.copy2(src, out)
                    print(f"  {r['key']:24s} {str(rel):70s} {out.stat().st_size:>12,}  {sha(out)}")
                    break
            else:
                sys.exit(f"{name}: {r['key']} = {v}: no such file under {indir}")
        new, n = re.subn(r"(?m)^(\s*input_folder:\s*).*$", rf'\1"tests/golden/inputs/{iso}"      # frozen copies (freeze_inputs.py)', text)
        if n != 1:
            sys.exit(f"{scen.name}: input_folder line not found")
        scen.write_text(new, encoding="utf-8")
        subprocess.run([sys.executable, str(ROOT / "tools" / "prost_rules.py"), "compile", str(scen)],
                       check=True, stdout=subprocess.DEVNULL)
        print(f"  {scen.name} now reads tests/golden/inputs/{iso}")


if __name__ == "__main__":
    main()
