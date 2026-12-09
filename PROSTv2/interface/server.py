"""PROSTv2 run interface: a small local web server (Python standard library only, plus PyYAML and jsonschema,
which the model's tools already need). Users pick a scenario, change its settings and the main policy rules,
check them with the model's own validator, save them as a new scenario and start a run, without editing YAML.

    python interface/server.py            # opens http://localhost:8765 in the browser
    python interface/server.py --port 9000 --no-browser

Everything happens on this machine: the server listens on 127.0.0.1 only.

What it writes (it never changes an existing scenario, rules file, golden or input):
  scenarios/<COUNTRY>/user/<name>.yaml         the scenario saved from the page
  scenarios/<COUNTRY>/user/rules_<name>.yaml   a copy of the rules, only when policy values were changed
  build/interface/check/                       temporary copies for the Check button
  build/interface/runs.json                    the list of runs started from the page
  interface/settings.json                      the Stata program on this machine
Runs go through tests/run_staged.ps1 (a frozen copy of the engine, in the background); outputs go to the
scenario's output folder (Mexico and Albania: their Outputs folders) or build/stage/<tag>/runs.
"""
import argparse
import csv
import datetime as dt
import json
import mimetypes
import re
import subprocess
import sys
import threading
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

import yaml

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
STATIC = HERE / "static"
WORK = ROOT / "build" / "interface"
RUNS_FILE = WORK / "runs.json"
SETTINGS_FILE = HERE / "settings.json"
WB = ROOT.parent                                   # World Bank folder: outputs of Mexico and Albania live there
NAME_RE = re.compile(r"^[A-Za-z0-9_]+$")
LOCK = threading.Lock()


# ---------------------------------------------------------------- helpers
class Dumper(yaml.SafeDumper):
    """Block style, keeps the key order, short lists of scalars on one line."""


def _repr_list(dumper, data):
    flow = len(data) <= 12 and all(not isinstance(x, (dict, list)) for x in data)
    return dumper.represent_sequence("tag:yaml.org,2002:seq", data, flow_style=flow)


def _repr_dict(dumper, data):
    flow = len(data) <= 4 and all(not isinstance(x, (dict, list)) for x in data.values()) and "source" not in data
    return dumper.represent_mapping("tag:yaml.org,2002:map", data.items(), flow_style=flow)


Dumper.add_representer(list, _repr_list)
Dumper.add_representer(dict, _repr_dict)


def dump(doc):
    return yaml.dump(doc, Dumper=Dumper, allow_unicode=True, sort_keys=False, width=200)


def rel(p):
    return Path(p).resolve().relative_to(ROOT).as_posix()


def load_yaml(p):
    return yaml.safe_load(Path(p).read_text(encoding="utf-8"))


def find_stata():
    pats = ["Stata*/StataMP-64.exe", "Stata*/StataSE-64.exe", "Stata*/StataBE-64.exe", "Stata*/Stata-64.exe"]
    for base in (Path(r"C:\Program Files"), Path(r"C:\Program Files (x86)")):
        for pat in pats:
            hits = sorted(base.glob(pat), reverse=True)
            if hits:
                return str(hits[0])
    return ""


def settings():
    s = {}
    if SETTINGS_FILE.exists():
        try:
            s = json.loads(SETTINGS_FILE.read_text(encoding="utf-8"))
        except ValueError:
            s = {}
    if not s.get("stata"):
        s["stata"] = find_stata()
    return s


def diff(a, b, path=""):
    """Paths whose values differ between two YAML trees (for the record of what the user changed)."""
    if isinstance(a, dict) and isinstance(b, dict):
        out = []
        for k in list(a) + [k for k in b if k not in a]:
            out += diff(a.get(k, "<absent>"), b.get(k, "<absent>"), f"{path}.{k}" if path else str(k))
        return out
    if isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
        out = []
        for i, (x, y) in enumerate(zip(a, b)):
            out += diff(x, y, f"{path}[{i}]")
        return out
    return [] if a == b else [f"{path}: {json.dumps(a, ensure_ascii=False)} -> {json.dumps(b, ensure_ascii=False)}"]


def run_tool(args, timeout=300):
    p = subprocess.run([sys.executable, str(ROOT / "tools" / "prost_rules.py")] + args, cwd=ROOT,
                       capture_output=True, text=True, timeout=timeout)
    return p.returncode, (p.stdout + p.stderr).strip()


def write_pair(folder, name, scenario, rules, rules_changed, base_rules_path, base_scenario_path):
    """Write the scenario (and the rules copy when the rules changed) into folder; returns the scenario path."""
    folder.mkdir(parents=True, exist_ok=True)
    sc = json.loads(json.dumps(scenario))
    sc["name"] = name
    today = dt.date.today().isoformat()
    if rules_changed:
        rp = folder / f"rules_{name}.yaml"
        changes = diff(load_yaml(ROOT / base_rules_path), rules)
        head = (f"# Copy of {base_rules_path} with policy values changed in the PROSTv2 interface on {today}.\n"
                f"# The values below are a user's scenario, not the law. Changed:\n"
                + "".join(f"#   {c}\n" for c in changes) + "\n")
        rp.write_text(head + dump(rules), encoding="utf-8")
        sc["rules"] = rel(rp)
    else:
        sc["rules"] = base_rules_path
    sp = folder / f"{name}.yaml"
    changes = diff(load_yaml(ROOT / base_scenario_path), sc) if base_scenario_path else []
    head = (f"# Scenario saved from the PROSTv2 interface on {today}, starting from {base_scenario_path}.\n"
            + ("# Changed:\n" + "".join(f"#   {c}\n" for c in changes) if changes else "") + "\n")
    sp.write_text(head + dump(sc), encoding="utf-8")
    return sp


def out_dir_for(scenario):
    """Output folder for run_staged.ps1 (relative to PROSTv2): the scenario's own folder when it is outside build/."""
    f = ((scenario.get("run") or {}).get("outputs") or {}).get("folder", "")
    if f and not f.replace("\\", "/").startswith("build"):
        return f.replace("/", "\\")
    # Mexican and Albanian outputs belong in their own Outputs folders (user decisions of 18 Nov 2026)
    return {"MEX": r"..\Mexico\Outputs", "ALB": r"..\Albania\Outputs\runs"}.get(scenario.get("country"), "")


def pid_alive(pid):
    p = subprocess.run(["tasklist", "/FI", f"PID eq {pid}", "/NH"], capture_output=True, text=True)
    return str(pid) in p.stdout


def load_runs():
    if RUNS_FILE.exists():
        try:
            return json.loads(RUNS_FILE.read_text(encoding="utf-8"))
        except ValueError:
            return []
    return []


def save_runs(runs):
    WORK.mkdir(parents=True, exist_ok=True)
    RUNS_FILE.write_text(json.dumps(runs, indent=1), encoding="utf-8")


def run_status(r):
    log = Path(r["log"])
    text = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
    out = Path(r["outputs"])
    done = (out / f"1_PROSTv2-{r['name']}-Timing-Profile.txt").exists()
    err = re.findall(r"^r\(\d+\);", text, flags=re.M)
    alive = pid_alive(r["pid"]) if not done and not err else False
    years = re.findall(r"Pensioners in (\d{4}) saved", text)          # the engine's line at the end of each year
    status = "finished" if done else ("failed" if err else ("running" if alive else "stopped"))
    tail = "\n".join(text.splitlines()[-25:])
    return {**r, "status": status, "last_year": years[-1] if years else "", "tail": tail}


def financing(outputs, name):
    p = Path(outputs) / f"1_PROSTv2-{name}-Financing.csv"
    if not p.exists():
        return None
    with open(p, newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))

    def num(x):
        try:
            return float(x)
        except (TypeError, ValueError):
            return None
    keep = ["contributors", "n_oldage", "n_survivor", "wage_bill", "revenue", "spending", "balance",
            "spending_pct_gdp", "revenue_pct_gdp", "balance_pct_gdp", "dc_paid_state_pct_gdp"]
    res = []
    for r in rows:
        d = {"year": int(float(r["year"]))}
        for k in keep:
            if k in r:
                d[k] = num(r[k])
        wb, sp = num(r.get("wage_bill")), num(r.get("spending"))
        d["spending_pct_wage_bill"] = 100 * sp / wb if wb and sp is not None else None
        res.append(d)
    return res


def allowed_file(p):
    p = Path(p).resolve()
    roots = [ROOT, WB / "Mexico" / "Outputs", WB / "Albania" / "Outputs"]
    return any(str(p).lower().startswith(str(r.resolve()).lower()) for r in roots) and p.is_file()


# ---------------------------------------------------------------- API
def api_scenarios(q):
    out = []
    for p in sorted((ROOT / "scenarios").rglob("*.yaml")):
        try:
            d = load_yaml(p)
        except yaml.YAMLError:
            continue
        if isinstance(d, dict) and "scenario_version" in d:
            out.append({"path": rel(p), "name": d.get("name", ""), "country": d.get("country", ""),
                        "description": d.get("description", ""), "user": "/user/" in rel(p)})
    for p in sorted((ROOT / "tests" / "golden").glob("*_golden*.yaml")):
        d = load_yaml(p)
        if isinstance(d, dict) and "scenario_version" in d:
            out.append({"path": rel(p), "name": d.get("name", ""), "country": d.get("country", ""),
                        "description": "Golden (regression) scenario: " + d.get("description", ""), "user": False})
    return out


def api_load(q):
    path = q["path"][0]
    sc = load_yaml(ROOT / path)
    rules = load_yaml(ROOT / sc["rules"])
    files = []
    inp = (ROOT / sc["data"]["input_folder"]).resolve()
    if inp.is_dir():
        for f in inp.rglob("*"):
            if f.is_file() and f.suffix.lower() in (".csv", ".dta", ".ster", ".xlsx"):
                files.append(f.relative_to(inp).as_posix())
    return {"path": path, "scenario": sc, "rules": rules, "rules_path": sc["rules"], "input_files": sorted(files)}


def api_schema(q):
    return {"scenario": json.loads((ROOT / "schema" / "scenario.schema.json").read_text(encoding="utf-8"))}


def api_check(body):
    name = body["name"]
    if not NAME_RE.match(name):
        return {"ok": False, "output": "The name may contain only letters, digits and _ (it is the prefix of the output files)."}
    folder = WORK / "check"
    sp = write_pair(folder, name, body["scenario"], body["rules"], body["rules_changed"], body["rules_path"], body["base_path"])
    code, text = run_tool(["compile", str(sp)])
    return {"ok": code == 0, "output": text.replace(str(ROOT) + "\\", "")}


def api_save(body):
    name = body["name"]
    if not NAME_RE.match(name):
        return {"ok": False, "output": "The name may contain only letters, digits and _."}
    country = body["scenario"]["country"]
    folder = ROOT / "scenarios" / country / "user"
    target = folder / f"{name}.yaml"
    if target.exists() and not body.get("overwrite"):
        return {"ok": False, "exists": True, "output": f"{rel(target)} already exists."}
    clash = [s for s in api_scenarios({}) if s["name"] == name and s["path"] != rel(target)]
    if clash:
        return {"ok": False, "output": f"The name {name} is used by {clash[0]['path']}; choose another (the name is the prefix of the outputs)."}
    sp = write_pair(folder, name, body["scenario"], body["rules"], body["rules_changed"], body["rules_path"], body["base_path"])
    code, text = run_tool(["compile", str(sp)])
    return {"ok": code == 0, "path": rel(sp), "output": text.replace(str(ROOT) + "\\", "")}


def api_run(body):
    path = body["path"]
    sc = load_yaml(ROOT / path)
    st = settings()
    if not st.get("stata") or not Path(st["stata"]).exists():
        return {"ok": False, "output": "Stata was not found. Give the path of StataMP-64.exe (or SE/BE) under Settings."}
    tag = body.get("tag") or f"{sc['name']}_{dt.datetime.now():%Y%m%d_%H%M}"
    if not NAME_RE.match(tag):
        return {"ok": False, "output": "The run tag may contain only letters, digits and _."}
    args = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(ROOT / "tests" / "run_staged.ps1"),
            str(ROOT / path), tag, "-Python", sys.executable, "-Stata", st["stata"]]
    od = out_dir_for(sc)
    if od:
        args += ["-OutDir", od]
    p = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, timeout=600)
    m = re.search(r"PID (\d+); log (.+?); outputs (.+)$", p.stdout.strip(), flags=re.M)
    if not m:
        return {"ok": False, "output": (p.stdout + p.stderr).strip()}
    run = {"tag": tag, "name": sc["name"], "scenario": path, "country": sc["country"], "pid": int(m.group(1)),
           "log": m.group(2), "outputs": m.group(3).strip(), "started": dt.datetime.now().isoformat(timespec="seconds"),
           "horizon": sc["run"]["horizon"], "base_year": sc["run"]["base_year"],
           "charts": bool(((sc["run"].get("outputs") or {}).get("charts")))}
    with LOCK:
        runs = load_runs()
        runs.insert(0, run)
        save_runs(runs)
    return {"ok": True, "run": run}


def api_runs(q):
    return [run_status(r) for r in load_runs()[:30]]


def api_results(q):
    tag = q["tag"][0]
    r = next((x for x in load_runs() if x["tag"] == tag), None)
    if r is None:
        return {"ok": False}
    out = Path(r["outputs"])
    charts = []
    cdir = out / "Charts" / r["name"]
    if cdir.is_dir():
        charts = [str(p) for p in sorted(cdir.glob("*.png"))]
    files = [str(p) for p in sorted(out.glob(f"1_PROSTv2-{r['name']}-*"))]
    return {"ok": True, "run": run_status(r), "financing": financing(out, r["name"]), "charts": charts, "files": files}


def api_settings_get(q):
    return settings()


def api_settings_set(body):
    s = settings()
    s["stata"] = body.get("stata", s.get("stata", ""))
    SETTINGS_FILE.write_text(json.dumps(s, indent=1), encoding="utf-8")
    return {"ok": Path(s["stata"]).exists(), "settings": s}


def api_open(body):
    """Open a file or folder of the run with the program Windows associates with it."""
    p = Path(body["path"])
    if not (allowed_file(p) or (p.is_dir() and allowed_file(next(p.glob("*"), p)))):
        return {"ok": False}
    subprocess.Popen(["explorer", str(p)])
    return {"ok": True}


GET = {"/api/scenarios": api_scenarios, "/api/load": api_load, "/api/schema": api_schema, "/api/runs": api_runs,
       "/api/results": api_results, "/api/settings": api_settings_get}
POST = {"/api/check": api_check, "/api/save": api_save, "/api/run": api_run, "/api/settings": api_settings_set,
        "/api/open": api_open}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, code, body, ctype="application/json; charset=utf-8"):
        data = body if isinstance(body, bytes) else json.dumps(body, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        u = urlparse(self.path)
        q = parse_qs(u.query)
        try:
            if u.path in GET:
                return self.send(200, GET[u.path](q))
            if u.path == "/file":
                p = q["path"][0]
                if not allowed_file(p):
                    return self.send(404, {"error": "not found"})
                return self.send(200, Path(p).read_bytes(), mimetypes.guess_type(p)[0] or "application/octet-stream")
            name = "index.html" if u.path in ("/", "") else u.path.lstrip("/")
            f = (STATIC / name).resolve()
            if f.is_file() and str(f).startswith(str(STATIC)):
                return self.send(200, f.read_bytes(), (mimetypes.guess_type(str(f))[0] or "text/plain") + "; charset=utf-8")
            self.send(404, {"error": "not found"})
        except Exception as e:  # the page shows the message
            self.send(500, {"ok": False, "output": f"{type(e).__name__}: {e}"})

    def do_POST(self):
        u = urlparse(self.path)
        try:
            n = int(self.headers.get("Content-Length", 0))
            body = json.loads(self.rfile.read(n) or b"{}")
            if u.path in POST:
                return self.send(200, POST[u.path](body))
            self.send(404, {"error": "not found"})
        except Exception as e:
            self.send(500, {"ok": False, "output": f"{type(e).__name__}: {e}"})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--no-browser", action="store_true")
    a = ap.parse_args()
    srv = ThreadingHTTPServer(("127.0.0.1", a.port), Handler)
    url = f"http://localhost:{a.port}/"
    print(f"PROSTv2 interface at {url}  (close this window to stop it)")
    if not a.no_browser:
        threading.Timer(0.8, lambda: webbrowser.open(url)).start()
    srv.serve_forever()


if __name__ == "__main__":
    main()
