"""One-off (17 Nov 2026): F10 - build the macro files of Mexico and of the Mozambique golden from
their old wage-growth and GDP files (tools/make_macro_file.py) and point the scenarios at them."""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
G = ROOT / "tests" / "golden"
TOOL = str(ROOT / "tools" / "make_macro_file.py")


def make(iso, wg, gdp, out):
    out.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([sys.executable, TOOL, iso, str(wg), str(gdp) if gdp else "-", str(out)], check=True)


make("MEX", G / "inputs/MEX/wage_growth_MEX.csv", None, G / "inputs/MEX/macro_assumptions_MEX.csv")
make("MEX", G / "inputs/MEX/wage_growth_MEX.csv", None, ROOT / "inputs/MEX/macro_assumptions_MEX.csv")
make("MOZ", G / "inputs/MOZ/wage_growth_MOZ.csv", G / "inputs/MOZ/gdp_assumptions_MOZ.csv", G / "inputs/MOZ/macro_assumptions_MOZ_golden.csv")

MACRO = re.compile(r"(?m)^macro:\n(?:[ \t]+.*\n)+")
for path, macro_file, shares, note in [
    ("tests/golden/MOZ_golden.yaml", "macro_assumptions_MOZ_golden.csv", "true",
     "built from the wage-growth and GDP files of the first golden (tools/make_macro_file.py)"),
    ("tests/golden/MEX_golden01.yaml", "macro_assumptions_MEX.csv", "false", "built from wage_growth_MEX.csv (tools/make_macro_file.py)"),
    ("tests/golden/MEX_golden.yaml", "../../PROSTv2/inputs/MEX/macro_assumptions_MEX.csv", "false",
     "relative to input_folder; built from wage_growth_MEX.csv (tools/make_macro_file.py)"),
    ("scenarios/MEX/baseline.yaml", "../../PROSTv2/inputs/MEX/macro_assumptions_MEX.csv", "false",
     "relative to input_folder; built from wage_growth_MEX.csv (tools/make_macro_file.py). Copy it into the input folder to shorten this path."),
]:
    p = ROOT / path
    s = p.read_text(encoding="utf-8")
    new = f"macro:\n  # {note}\n  macro_file: {macro_file}\n  gdp_shares: {shares}\n"
    s2, n = MACRO.subn(new, s)
    if n != 1:
        sys.exit(f"{path}: macro block found {n} times")
    p.write_text(s2, encoding="utf-8")
    print("updated", path)
