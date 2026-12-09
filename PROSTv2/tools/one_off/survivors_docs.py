"""One-off (17 Nov 2026): documentation of the generalised survivors block (block library, methodology)."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def between(path, start, end, new):
    p = ROOT / path
    s = p.read_text(encoding="utf-8")
    if s.count(start) != 1:
        sys.exit(f"{path}: start marker found {s.count(start)} times: {start!r}")
    a = s.find(start)
    b = s.find(end, a + len(start))
    if b < 0:
        sys.exit(f"{path}: end marker not found: {end!r}")
    p.write_text(s[:a] + new + s[b:], encoding="utf-8", newline="")
    print("updated", path)


between("docs/block_library.md", "### 3.17 `survivors`", "### 3.18 `disability`", """### 3.17 `survivors` — survivor benefits (E for a DB scheme; DC scheme N)

A block of the scheme the deceased belonged to. Beneficiaries are a list of classes; each has its
own share of the deceased's pension. Form of 17 Nov 2026 (the earlier fixed spouse-and-children
form is no longer accepted).

| Parameter | Type | Req. | Meaning |
|---|---|---|---|
| `enabled` | boolean | yes | |
| `on_death_of` | list | if enabled | `pensioner`, `active_member` (the engine needs both). |
| `active_member_condition` | enum or object | no (`scheme_min_service`) | What the deceased active member needed: `scheme_min_service` (the old-age minimum), `none`, or `{min_service: duration, insured_within: {share_of_service, min_months}}`. `insured_within` is the conservation of rights: the person contributed in the year of death, or stopped no longer ago than that share of the service, and at least `min_months`. |
| `base` | object | no | `for_pensioner: pension_in_payment`; `for_active_member: accrued_pension` (the scheme's formula at the date of death, no early reduction). A formula base (a share of a reference wage) is planned for the DC scheme (N). |
| `classes` | list | if enabled | One entry per class, below. A `spouse` class with a `share` and a `child` class with an `end_age` are required. |
| `family_share` | number tv | no | Flat rule: a spouse with children receives this total instead of the spouse share plus a share per child. |
| `family_cap` | number tv | no (no cap) | Ceiling on the sum of one family's shares; above it every share is reduced in proportion. |
| `death_grant.months` | number tv | no | Lump sum of that many monthly pensions, paid in the year of death. |
| `starts` | object | no | `after_pensioner_death` and `after_active_member_death`: `year_of_death` or `year_after_death`. |

Classes:

| Class | Keys | Meaning |
|---|---|---|
| `spouse` | `share`; `life_pension_from_age`, `temporary_years` | Share for a spouse (alone, or in a family under the per-child rule). A spouse younger than `life_pension_from_age` at the death is paid for `temporary_years` only. |
| `child` | `share`; `share_if_no_parent`; `end_age`; `student_end_age` | Share for each child; a higher share when no parent survives; paid to `end_age`, students to `student_end_age`. |
| `parent` | `share`; `only_if_no: [spouse, child]` | Share for each dependent parent, paid for life, only when there is no spouse and no child. |

Not in the model (decision of 17 Nov 2026): the end of a spouse's pension on remarriage and its
settlement; a final payment when a child's pension ends. Known simplification: when a child's
pension ends, a spouse whose share was reduced by the family cap keeps the reduced share.

Family structure is an assumption, in the scenario (`survivor_behaviour`): `claim_rate` (a death
leaves a spouse or children), `multi_survivor_share` (of those, a spouse with children),
`orphan_only_share` (children alone), `children_per_family`, `records_per_family`,
`parents_only_rate` and `parents_per_family`, `spouse_age_gap`, `parent_age_gap`, `student_share`;
and `pensioner_deaths` with other values of the four rates for the death of a pensioner.

""")

between("docs/methodology.md", "## 9. Survivors", "## 10. Pensions in payment", """## 9. Survivors (`blocks/survivors_of_active_members`, `pens/mortality_and_survivors`, program `prost_survivors`; spec `survivors`)

The survivor rules are those of the scheme the deceased belonged to. Today the engine creates
survivor pensions for the DB scheme (Mozambique; Mexico's 1973 law); the DC scheme is planned.

**Who.** A pensioner who dies; an active member who dies and meets `active_member_condition`: the
scheme's minimum service, none, or an own service requirement, optionally with the conservation of
rights (the person contributed in the year of death, or stopped no longer ago than a share of the
service and at least a number of months).

**Base.** The pension in payment (pensioner), or the pension accrued at death under the scheme's
formula, without the reduction for early retirement (active member).

**Families.** Nobody is drawn at random: each death creates survivor records whose weights are the
probabilities of the family types, set in the scenario:

| Family | Probability per death | Pension of each record |
|---|---|---|
| A spouse alone | claim rate x (1 - share with children - share of children alone) | spouse share |
| A spouse with children | claim rate x share with children | per-child rule: spouse share + child share x children; flat rule: `family_share` split equally |
| Children alone | claim rate x share of children alone | `share_if_no_parent` each |
| Parents alone | `parents_only_rate` | parent share each |

If the shares of a family add to more than `family_cap`, all are reduced in proportion. Pensioner
deaths can use their own rates (`pensioner_deaths`): old pensioners rarely leave children.

**Who they are.** Spouse: the other sex, `spouse_age_gap` years younger than a man (older than a
woman); a spouse below `life_pension_from_age` is paid for `temporary_years`. Children: an age
drawn evenly below `end_age`; paid to `end_age`, a share `student_share` of them to
`student_end_age`. Parents: `parent_age_gap` years older than the deceased, paid for life.

**Start.** The year of death or the year after, separately for pensioners' and active members'
deaths. A death grant of `death_grant.months` pensions can be paid.

Not modelled: remarriage, the final payment to an orphan, the return of a spouse to the full share
when the children's pensions end, survivors of disability pensioners, and survivor cover bought
from a DC account.

""")
print("done")
