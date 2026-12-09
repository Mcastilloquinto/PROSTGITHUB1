"""One-off (17 Nov 2026): turn the `include` modules of the engine into Stata programs.

A Stata program cannot see the local macros of its caller, so everything that is shared between
modules (the year-indexed parameters, the running state, shared temporary files) moves from local
macros to global macros; what a module only uses itself stays local. The decision is made by this
script, name by name, and written to a report:

  local  : the name is used in one module only AND every use comes after an assignment that is
           certain to have run in the same call (so no value is carried from one year to the next);
           loop variables; temporary variables and files used only inside the module.
  global : everything else.

Usage:  python includes_to_programs.py analyse            (report only)
        python includes_to_programs.py convert <out_dir>  (write the converted modules)
Audit trail: after the conversion the programs are the source; do not rerun.
"""
import re
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ENG = ROOT / "engine"
SKIP = {"programs/mata_functions.do", "programs/prost_survivors.do"}
UNWRAPPED = {"constants.do"}
NAMECH = set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_")
# decisions taken by hand after reading the report (name -> 'global' | 'local')
FORCE = {"affiliates": "local"}     # a temporary variable; the dynamic name affiliates<year> is a different thing
PROG = {"blocks/survivors_of_active_members.do": "prost_survivors_active"}   # program names: at most 32 characters


# ------------------------------------------------------------------ lexing
def split_comment(line):
    """(code, comment). Comment = whole line if it starts with *, else from // or ///."""
    s = line.lstrip()
    if s.startswith("*"):
        return "", line
    i, quotes = 0, 0
    while i < len(line) - 1:
        c = line[i]
        if c == '"':
            quotes += 1
        if c == "/" and line[i + 1] == "/" and quotes % 2 == 0 and (i == 0 or line[i - 1] in " \t"):
            return line[:i], line[i:]
        i += 1
    return line, ""


class Mac:
    def __init__(self):
        self.parts = []          # str | Mac

    def template(self):
        return "".join(p if isinstance(p, str) else "*" for p in self.parts)

    def special(self):
        t = self.template().lstrip()
        return t.startswith(("=", ":", "++", "--", "macval(", "."))


def parse(code):
    """Parse a code line into a list of str | Mac. Returns (parts, ok)."""
    root = Mac()
    stack = [root]           # Mac objects, or the string "Q" for an open compound quote
    quote_marks = []
    i, n = 0, len(code)
    cur = root

    def emit(txt):
        if cur.parts and isinstance(cur.parts[-1], str):
            cur.parts[-1] += txt
        else:
            cur.parts.append(txt)

    while i < n:
        c = code[i]
        if c == "`" and i + 1 < n and code[i + 1] == '"':
            emit('`"')
            quote_marks.append(len(stack))
            i += 2
            continue
        if c == '"' and i + 1 < n and code[i + 1] == "'" and quote_marks and quote_marks[-1] == len(stack):
            emit("\"'")
            quote_marks.pop()
            i += 2
            continue
        if c == "\\" and i + 1 < n and code[i + 1] == "'" and len(stack) > 1:
            i += 1               # `name\' : the backslash is dropped
            continue
        if c == "`":
            m = Mac()
            cur.parts.append(m)
            stack.append(m)
            cur = m
            i += 1
            continue
        if c == "'" and len(stack) > 1:
            stack.pop()
            cur = stack[-1]
            i += 1
            continue
        emit(c)
        i += 1
    return root.parts, len(stack) == 1


def walk(parts):
    for p in parts:
        if isinstance(p, Mac):
            yield from walk(p.parts)
            yield p


def name_token(code, pos):
    """Macro-name token starting at pos: name characters and balanced `...' groups."""
    i, depth, n = pos, 0, len(code)
    while i < n:
        c = code[i]
        if c == "`":
            depth += 1
        elif c == "'" and depth:
            depth -= 1
        elif c == "\\" and depth and i + 1 < n and code[i + 1] == "'":
            pass
        elif depth == 0 and c not in NAMECH:
            break
        i += 1
    return code[pos:i]


def templ(token):
    parts, _ = parse(token)
    return "".join(p if isinstance(p, str) else "*" for p in parts)


RE_LOCAL = re.compile(r"(?<![\w.])local\b")
RE_TEMP = re.compile(r"(?<![\w.`])(tempvar|tempfile|tempname)\s+(.*)$")
RE_FOREACH = re.compile(r"(?<![\w.])foreach\s+(\w+)\s+(in|of)\b")
RE_FORVAL = re.compile(r"(?<![\w.])forvalues\s+(\w+)\s*=")
RE_ARGS = re.compile(r"^\s*args\s+(.*)$")


def line_defs(code):
    """List of (kind, template, start, end) found on a code line; kind in
    def / incdef / oflocal / optdef / tempvar / tempfile / tempname / loop / args."""
    out = []
    for m in RE_LOCAL.finditer(code):
        before = code[:m.start()].rstrip()
        after = code[m.end():]
        if before.endswith(" of") or before.endswith("\tof"):
            tok = name_token(code, m.end() + len(after) - len(after.lstrip()))
            out.append(("oflocal", templ(tok), m.start(), m.end()))
        elif after.startswith("("):
            tok = name_token(code, m.end() + 1)
            out.append(("optdef", templ(tok), m.start(), m.end()))
        else:
            k = m.end() + len(after) - len(after.lstrip())
            kind = "def"
            if code[k:k + 2] in ("++", "--"):
                kind, k = "incdef", k + 2
            tok = name_token(code, k)
            if tok:
                out.append((kind, templ(tok), m.start(), m.end()))
    m = RE_TEMP.search(code)
    if m:
        pos = m.start(2)
        for t in re.finditer(r"\S+", m.group(2)):
            out.append((m.group(1), templ(t.group(0)), m.start(), pos + t.end()))
    for rx in (RE_FOREACH, RE_FORVAL):
        m = rx.search(code)
        if m:
            out.append(("loop", m.group(1), m.start(), m.end()))
    m = RE_ARGS.match(code)
    if m:
        for t in m.group(1).split():
            out.append(("args", t, 0, 0))
    return out


# ------------------------------------------------------------------ analysis
class Module:
    def __init__(self, rel, path):
        self.rel, self.path = rel, path
        self.lines = path.read_text(encoding="utf-8").split("\n")
        self.events = []          # (lineno, kind, template, chain)


def module_list():
    run = (ROOT / "run_model.do").read_text(encoding="utf-8")
    rels = []
    for m in re.finditer(r'include "`E\'/([^"]+)"', run):
        if m.group(1) not in rels:
            rels.append(m.group(1))
    mods = [Module("run_model.do", ROOT / "run_model.do")]
    mods += [Module(r, ENG / r) for r in rels if r not in SKIP]
    return mods


def scan(mod):
    chain, nextid, bad = (), [0], []
    for ln, line in enumerate(mod.lines, 1):
        code, _ = split_comment(line)
        if not code.strip():
            continue
        if code.strip().startswith("}"):
            chain = chain[:-1]
        parts, ok = parse(code)
        if not ok:
            bad.append(ln)
        for mac in walk(parts):
            if not mac.special():
                mod.events.append((ln, "ref", mac.template(), chain))
        opens = code.rstrip().endswith("{")
        inner = chain + (f"{mod.rel}#{nextid[0] + 1}",) if opens else chain
        for kind, t, _, _ in line_defs(code):
            mod.events.append((ln, kind, t, inner if kind == "loop" else chain))
        if opens:
            nextid[0] += 1
            chain = inner
    return bad


def rx(t):
    return re.compile("^" + ".*".join(re.escape(x) for x in t.split("*")) + "$")


def broad(t):
    return len(t.replace("*", "")) < 3


def classify(mods):
    lit = defaultdict(lambda: dict(mods=set(), kinds=set(), dominated=True, open=set()))
    dyn_defs, dyn_refs = set(), set()        # (template, module)
    for mod in mods:
        seen = defaultdict(list)             # literal name -> chains of defs so far
        for ln, kind, t, chain in mod.events:
            if "*" in t:
                (dyn_refs if kind in ("ref", "oflocal") else dyn_defs).add((t, mod.rel))
                continue
            info = lit[t]
            info["mods"].add(mod.rel)
            if kind in ("ref", "oflocal", "incdef"):
                if not any(chain[:len(d)] == d for d in seen[t]):
                    info["dominated"] = False
                    info["open"].add(mod.rel)
            if kind not in ("ref", "oflocal"):
                info["kinds"].add(kind)
                seen[t].append(chain)
    status, why = {}, {}
    for n, info in lit.items():
        if n in FORCE:
            status[n], why[n] = FORCE[n], "decided by hand"
        elif info["kinds"] & {"loop", "args"}:
            status[n], why[n] = "local", "loop variable or argument"
        elif "tempfile" in info["kinds"] or "tempname" in info["kinds"]:
            status[n], why[n] = "global", "temporary file or handle: must outlive the program that creates it"
        elif not info["kinds"]:
            status[n], why[n] = "global", "never assigned by name (set elsewhere or dynamically)"
        elif not info["dominated"]:
            status[n], why[n] = "global", ("read in a module that does not assign it first" if len(info["mods"]) > 1 else "may carry a value from an earlier call")
        else:
            status[n], why[n] = "local", "private"
    tstatus = {}
    for t, m in dyn_defs:
        tstatus[t] = "global"
    changed = True
    while changed:
        changed = False
        for t, m in sorted(dyn_defs | dyn_refs):
            if broad(t):
                tstatus.setdefault(t, FORCE.get(t, "global"))
                continue
            r = rx(t)
            hits = [n for n in lit if r.match(n) and not (lit[n]["kinds"] & {"loop", "args"})]
            is_def = (t, m) in dyn_defs
            other_dyn = any(d != t and not broad(d) and (rx(d).match(t.replace("*", "X")) or r.match(d.replace("*", "X")))
                            for d, _ in dyn_defs)
            if t in FORCE:
                want = FORCE[t]
            elif is_def or other_dyn or t in {d for d, _ in dyn_defs} or not hits or any(status[n] == "global" for n in hits):
                want = "global"
            else:
                want = "local"
            if tstatus.get(t) != want and not (tstatus.get(t) == "global" and want == "local"):
                tstatus[t] = want
                changed = True
            if tstatus.get(t) == "global":
                for n in hits:
                    if status[n] != "global" and n not in FORCE:
                        status[n], why[n] = "global", f"matched by the dynamic name {t}"
                        changed = True
    return lit, status, why, tstatus, dyn_defs, dyn_refs


def is_global(t, status, tstatus):
    if "*" in t:
        return tstatus.get(t, "global") == "global"
    return status.get(t, "global") == "global"


# ------------------------------------------------------------------ conversion
def render(parts, status, tstatus):
    out = []
    for p in parts:
        if isinstance(p, str):
            out.append(p)
        else:
            inner = render(p.parts, status, tstatus)
            if p.special() or not is_global(p.template(), status, tstatus):
                out.append("`" + inner + "'")
            else:
                out.append("${" + inner + "}")
    return "".join(out)


def convert_line(line, status, tstatus, flags, where):
    code, comment = split_comment(line)
    if not code.strip():
        return [line]
    defs = line_defs(code)
    extra = []
    indent = re.match(r"\s*", code).group(0)
    # keyword edits, right to left so that positions stay valid
    edits = []
    temp = [d for d in defs if d[0] in ("tempvar", "tempfile", "tempname")]
    for kind, t, a, b in defs:
        g = is_global(t, status, tstatus)
        if kind == "def" and g:
            edits.append((a, b, "global"))
        elif kind == "incdef" and g:
            flags.append(f"{where}: local ++/-- on a global name {t}")
        elif kind == "oflocal" and g:
            edits.append((a, b, "global"))
        elif kind == "optdef" and g:
            extra.append(f'{indent}global {t} `"`{t}\'"\'')
    if temp:
        kind = temp[0][0]
        start = temp[0][2]
        head = code[:start]
        toks = code[start:].split()[1:]
        keep = [k for k in toks if not is_global(templ(k), status, tstatus)]
        share = [k for k in toks if is_global(templ(k), status, tstatus)]
        new = []
        if keep:
            new.append(f"{head}{kind} {' '.join(keep)}")
        if share:
            if kind == "tempfile":
                new.append(f"{head}prost_tempfile {' '.join(share)}")
            elif kind == "tempname":
                for k in share:
                    new.append(f"{head}global {k} __prost_{k}")
            else:
                flags.append(f"{where}: temporary variable shared between modules: {' '.join(share)}")
                new.append(f"{head}{kind} {' '.join(share)}")
        res = []
        for i, s in enumerate(new):
            parts, _ = parse(s)
            res.append(render(parts, status, tstatus) + (comment if i == len(new) - 1 else ""))
        return res
    for a, b, word in sorted(edits, reverse=True):
        code = code[:a] + word + code[b:]
    parts, ok = parse(code)
    if not ok:
        flags.append(f"{where}: unbalanced macro quotes")
    return [render(parts, status, tstatus) + comment] + extra


def prog_name(rel):
    return PROG.get(rel, "prost_" + Path(rel).stem)


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "analyse"
    mods = module_list()
    bad = {m.rel: scan(m) for m in mods}
    lit, status, why, tstatus, dyn_defs, dyn_refs = classify(mods)
    rep = ["# Conversion of the include modules to programs: what became global, what stayed local", ""]
    rep.append(f"- literal names: {len(status)}; global {sum(v == 'global' for v in status.values())}, local {sum(v == 'local' for v in status.values())}")
    rep.append(f"- dynamic names (built from other macros): {len(tstatus)}; global {sum(v == 'global' for v in tstatus.values())}")
    rep += ["", "## Lines the parser could not balance", ""]
    rep += [f"- {r}: lines {b}" for r, b in bad.items() if b] or ["- none"]
    rep += ["", "## Dynamic names", "", "| name | status | assigned in | read in |", "|---|---|---|---|"]
    for t in sorted(tstatus):
        rep.append(f"| `{t}` | {tstatus[t]}{' (broad)' if broad(t) else ''} | {', '.join(sorted(m for d, m in dyn_defs if d == t))} | {', '.join(sorted(m for d, m in dyn_refs if d == t))} |")
    rep += ["", "## Loop variables, arguments and temporary objects seen in more than one module", ""]
    for n, info in sorted(lit.items()):
        if (info["kinds"] & {"loop", "args", "tempvar"}) and info["open"]:
            rep.append(f"- `{n}`: {sorted(info['kinds'])}, {status[n]}, read without a prior assignment in {sorted(info['open'])}")
    rep += ["", "## Special expansions and broad dynamic names (checked by hand)", ""]
    for mod in mods:
        for ln, line in enumerate(mod.lines, 1):
            code, _ = split_comment(line)
            for mac in walk(parse(code)[0]):
                t = mac.template()
                if (mac.special() and not t.lstrip().startswith("=")) or (not mac.special() and "*" in t and broad(t)):
                    rep.append(f"- {mod.rel}:{ln}: `{code.strip()}`")
                    break
    rep += ["", "## Names per module", ""]
    for mod in mods:
        names = sorted({t for _, _, t, _ in mod.events if "*" not in t})
        g = [n for n in names if status[n] == "global"]
        l = [n for n in names if status[n] == "local"]
        carried = [n for n in g if why[n].startswith("may carry")]
        rep.append(f"### {mod.rel}\n- global ({len(g)}): {' '.join(g)}\n- local ({len(l)}): {' '.join(l)}"
                   + (f"\n- global only because a value may be carried over: {' '.join(carried)}" if carried else "") + "\n")
    flags = []
    if mode == "convert":
        out = Path(sys.argv[2])
        for mod in mods:
            where = mod.rel
            new = []
            for ln, line in enumerate(mod.lines, 1):
                new += convert_line(line, status, tstatus, flags, f"{where}:{ln}")
            if mod.rel == "run_model.do":
                dest = out / "run_model.converted.do"
            else:
                dest = out / "engine" / mod.rel
                if mod.rel not in UNWRAPPED:
                    k = 0
                    while k < len(new) and new[k].startswith("*"):
                        k += 1
                    head = [h.replace("local macro", "global macro") for h in new[:k]
                            if not h.startswith(("* Included by run_model.do", "* rule spec and scenario (build/params"))]
                    closing = head.pop() if head and set(head[-1]) <= set("*=") else "*" + "=" * 99
                    uses_yr = any(t == "yr" and kind == "ref" for _, kind, t, _ in mod.events) and \
                        not any(t == "yr" and kind in ("loop", "def") for _, kind, t, _ in mod.events)
                    p = prog_name(mod.rel)
                    head += [f"* Program : {p}{' <year>' if uses_yr else ''}. Shared state is in global macros; rule values come only",
                             "*           from the compiled spec and scenario (build/params/<scenario>/), never from this file.",
                             closing, f"capture program drop {p}", f"program define {p}"]
                    if uses_yr:
                        head.append("\targs yr")
                    body = new[k:]
                    while body and not body[-1].strip():
                        body.pop()
                    new = head + body + ["end", ""]
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_text("\n".join(new), encoding="utf-8", newline="")
        rep += ["", "## Flags raised while converting", ""] + ([f"- {f}" for f in flags] or ["- none"])
    target = (Path(sys.argv[2]) if mode == "convert" else ROOT / "build") / "conversion_report.md"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text("\n".join(rep) + "\n", encoding="utf-8")
    print(f"report: {target}; flags: {len(flags)}")


if __name__ == "__main__":
    main()
