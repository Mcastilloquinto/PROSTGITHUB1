"""One-off (17 Nov 2026): docs/block_library.md after the move of DC fees and the annuity discount rate to the scenario."""
from pathlib import Path

p = Path(__file__).resolve().parents[2] / "docs" / "block_library.md"
lines = p.read_text(encoding="utf-8").split("\n")
out, done = [], 0
for l in lines:
    t = l.rstrip("\r")
    if t.startswith("| `fees.asset_fee` |"):
        out.append("| (moved) | | | The asset fee, the flat fee and the annuity discount rate are assumptions, not legal rules: they are in the "
                   "scenario under `finance.<scheme id>` (`asset_fee`, `flat_fee`, `annuity_discount_rate`), next to `gross_return` (17 Nov 2026). |")
        done += 1
    elif t.startswith("| `fees.flat_fee` |") or t.startswith("| `payout.annuity_discount_rate` |"):
        done += 1
    else:
        out.append(l)
assert done == 3, done
p.write_text("\n".join(out), encoding="utf-8", newline="")
print("block_library.md updated")
