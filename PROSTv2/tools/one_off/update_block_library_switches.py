"""One-off (17 Nov 2026): bring docs/block_library.md in line with the rule switches of step 1h."""
from pathlib import Path

P = Path(__file__).resolve().parents[2] / "docs" / "block_library.md"
s = P.read_text(encoding="utf-8")
PAIRS = [
    ("| `payout.type` | enum | yes | `annuity` (E), `programmed_withdrawal` (N), `lump_sum` (N). |",
     "| `payout.type` | enum | yes | `annuity` (E), `lump_sum` (E: the whole account is paid at retirement, no pension), `programmed_withdrawal` (N). |"),
    ("| `supplements_after_last_step` | enum | no | Growth of the supplement amounts. |",
     "| `supplements_after_last_step` | enum | no (`fixed`) | Growth of the supplement amounts: `fixed`, `prices`, `wages`, `minimum_pension_index`. The wage that wage steps refer to (`by_wage.reference`) moves like the minimum pension itself (`after_last_step`). |"),
    ("| `top_up_paid_by` | enum | no (`government`) | Who finances the difference: `government` (reported as subsidy) or `scheme`. |",
     "| `top_up_paid_by` | enum | no (`government`) | Who finances the difference: `government` (reported as subsidy) or `scheme` (the pension is the same; no subsidy is reported). (E) |"),
    ("| `after_last_step` | enum | no | Growth after the last dated value. |",
     "| `after_last_step` | enum | no (`fixed`) | Growth after the last dated value: `fixed`, `prices`, `wages`, `minimum_pension_index`. |"),
    ("### 3.13 `adjustments` — early and late retirement (E for early linear; late N)",
     "### 3.13 `adjustments` — early and late retirement (E for linear; actuarial N)"),
    ("| `late.method` | enum | no (`none`) | `none` (E: no credit beyond extra service), `linear`, `actuarial` (N). |",
     "| `late.method` | enum | no (`none`) | `none` (E: no credit beyond extra service), `linear` (E: the replacement rate, after its maximum and any early reduction, is multiplied by 1 + increment x years late), `actuarial` (N). |"),
    ("| `late.increment_per_year` | number tv | if linear | Increase per year after the normal age. |",
     "| `late.increment_per_year` | number | if linear | Increase per year after the normal age (one value; not dated). |"),
    ("(E: fixed pair, now a parameter). |", "(E: either value for each). |"),
]
for old, new in PAIRS:
    assert s.count(old) == 1, old
    s = s.replace(old, new)
note = """
> **Growth rules (17 Nov 2026).** Every `*_after_last_step` key is read by the engine: `fixed`,
> `prices` (inflation of the year), `wages` (wage growth of the year) or `minimum_pension_index`
> (the DB scheme's index; not available in a funded scheme). A funded scheme's minimum pension
> defaults to `wages`.
"""
marker = "### 3.13 `adjustments`"
assert s.count(marker) == 1
s = s.replace(marker, note.lstrip("\n") + "\n" + marker)
P.write_text(s, encoding="utf-8", newline="")
print("block_library.md updated")
