"""Cross-check against the working Mozambique script.

Builds a do-file from the CURRENT Mozambique/Code/1 - PROSTv2 - Build projection database - MOZ.do
(not the frozen copy) with only run settings changed (output folder, name, charts off), so that
its outputs can be compared with a run of the restructured engine on scenarios/MOZ/baseline.yaml.
Use it whenever that script has been edited and the changes were folded into the engine.

    python tests/reference/build_reference_MOZ.py
    -> build/reference/run_reference_MOZ.do ; outputs in build/reference/runs (simname MOZ_reference)
Nothing in Mozambique/ is modified.
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tests" / "golden"))
from build_baseline_dofiles import patch, q  # noqa: E402

SRC = ROOT.parent / "Mozambique" / "Code" / "1 - PROSTv2 - Build projection database - MOZ.do"
OUT = ROOT / "build" / "reference"
(OUT / "runs").mkdir(parents=True, exist_ok=True)
rep = patch(SRC, OUT / "run_reference_MOZ.do", {
    "simname": q("MOZ_reference"),
    "outdir": q(str(OUT / "runs")),
    "extended_output": "0",
    "output_charts": "0",
})
for line, name, old, new in rep:
    print(f"  line {line}: {name}: {old} -> {new}")
