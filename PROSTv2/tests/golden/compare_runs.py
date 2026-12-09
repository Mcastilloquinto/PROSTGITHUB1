"""Compare the output files of two model runs, file by file.

Usage:
    python compare_runs.py <dirA> <simnameA> <dirB> <simnameB> [--tol 0] [--out report.md]

Files are matched on the part of the name after "1_PROSTv2-<simname>-".
  .csv : byte comparison first; if the bytes differ, a numeric comparison.
  .dta : always a comparison of the contents (a .dta file stores the time it was saved,
         so two identical datasets never have the same checksum).
For each file the report gives rows, columns, columns only in one run, the number of
cells that differ and the largest absolute and relative difference.
Exit code 0 if every common file is identical within --tol (relative), 1 otherwise.
"""
import argparse
import hashlib
import sys
from pathlib import Path

import numpy as np
import pandas as pd

import fnmatch

IGNORE = []          # column-name patterns left out of the comparison (--ignore-cols)
CHUNK = 500_000
SKIP = ("Timing-Profile.txt",)


def sha256(path, block=1 << 20):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            b = f.read(block)
            if not b:
                break
            h.update(b)
    return h.hexdigest()


def chunks(path):
    if path.suffix == ".dta":
        with pd.read_stata(path, chunksize=CHUNK, convert_categoricals=False,
                           convert_dates=False, preserve_dtypes=True) as it:
            for c in it:
                yield c
    else:
        for c in pd.read_csv(path, chunksize=CHUNK, low_memory=False):
            yield c


def compare_tables(pa, pb, tol):
    res = dict(rows_a=0, rows_b=0, cols=0, only_a=[], only_b=[], ncell=0,
               max_abs=0.0, max_rel=0.0, worst="", ncols_diff=0, note="")
    diffcols = {}
    ia, ib = chunks(pa), chunks(pb)
    first = True
    while True:
        a = next(ia, None)
        b = next(ib, None)
        if a is None and b is None:
            break
        if a is None or b is None:
            res["rows_a"] += 0 if a is None else len(a)
            res["rows_b"] += 0 if b is None else len(b)
            for rest, key in ((ia, "rows_a"), (ib, "rows_b")):
                for c in rest:
                    res[key] += len(c)
            res["note"] = "different number of rows"
            break
        res["rows_a"] += len(a)
        res["rows_b"] += len(b)
        if first:
            res["only_a"] = [c for c in a.columns if c not in b.columns]
            res["only_b"] = [c for c in b.columns if c not in a.columns]
            common = [c for c in a.columns if c in b.columns and not any(fnmatch.fnmatch(c, p) for p in IGNORE)]
            res["ignored"] = [c for c in a.columns if c in b.columns and c not in common]
            res["cols"] = len(common)
            first = False
        if len(a) != len(b):
            res["note"] = "different number of rows"
            continue
        for c in common:
            x, y = a[c], b[c]
            if pd.api.types.is_numeric_dtype(x) and pd.api.types.is_numeric_dtype(y):
                xv = x.to_numpy(dtype="float64", na_value=np.nan)
                yv = y.to_numpy(dtype="float64", na_value=np.nan)
                nx, ny = np.isnan(xv), np.isnan(yv)
                bad = nx != ny
                d = np.abs(xv - yv)
                d[nx | ny] = 0.0
                scale = np.maximum(np.abs(xv), np.abs(yv))
                scale[nx | ny] = 1.0
                rel = np.divide(d, scale, out=np.zeros_like(d), where=scale > 0)
                differ = bad | (rel > tol)
                n = int(differ.sum())
                if n:
                    diffcols[c] = diffcols.get(c, 0) + n
                    res["ncell"] += n
                if d.size and d.max() > res["max_abs"]:
                    res["max_abs"] = float(d.max())
                if rel.size and rel.max() > res["max_rel"]:
                    res["max_rel"] = float(rel.max())
                    res["worst"] = c
                if bad.any() and not res["worst"]:
                    res["worst"] = c
            else:
                differ = x.astype(object).where(x.notna(), "").astype(str).to_numpy() != y.astype(object).where(y.notna(), "").astype(str).to_numpy()
                n = int(differ.sum())
                if n:
                    diffcols[c] = diffcols.get(c, 0) + n
                    res["ncell"] += n
    res["ncols_diff"] = len(diffcols)
    res["diffcols"] = sorted(diffcols.items(), key=lambda kv: -kv[1])[:8]
    return res


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dirA")
    ap.add_argument("simA")
    ap.add_argument("dirB")
    ap.add_argument("simB")
    ap.add_argument("--tol", type=float, default=0.0)
    ap.add_argument("--out", default="")
    ap.add_argument("--skip", default="", help="comma-separated suffixes to skip")
    ap.add_argument("--ignore-cols", default="", help="comma-separated column-name patterns (e.g. dc_*) left out of the comparison; they are listed in the report")
    args = ap.parse_args()
    IGNORE.extend(p for p in args.ignore_cols.split(",") if p)

    def files(d, sim):
        pre = f"1_PROSTv2-{sim}-"
        return {p.name[len(pre):]: p for p in Path(d).glob(pre + "*") if p.is_file()}

    fa, fb = files(args.dirA, args.simA), files(args.dirB, args.simB)
    skip = SKIP + tuple(s for s in args.skip.split(",") if s)
    lines = [f"# Run comparison", "",
             f"- A: `{args.dirA}` ({args.simA})", f"- B: `{args.dirB}` ({args.simB})",
             f"- relative tolerance: {args.tol:g}", "",
             "| file | rows A | rows B | common cols | only in A | only in B | cells differing | max abs diff | max rel diff | result |",
             "|---|---|---|---|---|---|---|---|---|---|"]
    ok = True
    details = []
    for key in sorted(set(fa) | set(fb)):
        if key.endswith(skip):
            continue
        if key not in fa or key not in fb:
            lines.append(f"| {key} | {'-' if key not in fa else 'yes'} | {'-' if key not in fb else 'yes'} | | | | | | | only in one run |")
            continue
        pa, pb = fa[key], fb[key]
        if pa.suffix != ".dta" and pa.stat().st_size == pb.stat().st_size and sha256(pa) == sha256(pb):
            lines.append(f"| {key} | | | | | | 0 | 0 | 0 | **identical (bytes)** |")
            continue
        r = compare_tables(pa, pb, args.tol)
        same = r["ncell"] == 0 and r["rows_a"] == r["rows_b"] and not r["note"]
        ok = ok and same
        verdict = "**identical (contents)**" if same else ("DIFFERENT" + (": " + r["note"] if r["note"] else ""))
        lines.append(f"| {key} | {r['rows_a']:,} | {r['rows_b']:,} | {r['cols']} | {len(r['only_a'])} | {len(r['only_b'])} | "
                     f"{r['ncell']:,} | {r['max_abs']:.6g} | {r['max_rel']:.3g} | {verdict} |")
        if r["only_a"] or r["only_b"] or not same or r.get("ignored"):
            details.append(f"\n**{key}**")
            if r.get("ignored"):
                details.append(f"- left out of the comparison (--ignore-cols): {', '.join(r['ignored'])}")
            if r["only_a"]:
                details.append(f"- only in A: {', '.join(r['only_a'])}")
            if r["only_b"]:
                details.append(f"- only in B: {', '.join(r['only_b'])}")
            if r.get("diffcols"):
                details.append("- columns with most differing cells: " + ", ".join(f"{c} ({n:,})" for c, n in r["diffcols"]))
            if r["worst"]:
                details.append(f"- largest relative difference in: {r['worst']}")
    text = "\n".join(lines + [""] + details) + "\n"
    print(text)
    if args.out:
        Path(args.out).write_text(text, encoding="utf-8")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
