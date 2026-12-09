// PROSTv2 run interface (served by interface/server.py). Plain JavaScript, no libraries, works offline.
"use strict";

const S = { list: [], base: null, orig: null, cur: null, schema: null, files: [], rulesPath: "", baseYear: 2024, selRun: null };
// Keys of the rules whose value may be one number or a list of steps by year (rules.schema.json: tv_number,
// tv_integer, tv_duration); for these a number gets a "by year" button
const BY_YEAR = new Set(["normal_age", "early_age", "mandatory_age", "rate", "increment_per_year", "base_rate", "max_rate",
  "reduction_per_year", "family_share", "family_cap", "share", "end_age", "min_service", "early_with_service",
  "stop_after_service", "years", "window", "periods_per_year", "interest_rate", "premium_rate", "withdrawal_rate",
  "fixed_return", "credited_rate", "student_end_age", "months", "per_year", "per_month"]);
const READONLY = new Set(["id", "type", "source", "note", "citation", "spec_version", "scenario_version", "country"]);
const RULE_BLOCKS_OPEN = new Set(["contribution_base", "contributions", "eligibility", "reference_wage", "accrual",
  "minimum_pension", "maximum_pension", "indexation", "adjustments"]);
const SC_TITLES = { run: "Run settings", data: "Input data", macro: "Macro assumptions", labour_market: "Labour market",
  retirement: "Retirement behaviour", wages: "Wages", disability_behaviour: "Disability behaviour",
  survivor_behaviour: "Survivor behaviour", job_categories: "Job categories", finance: "Finance and returns", charts: "Charts" };

// ------------------------------------------------------------------ small helpers
const $ = (s, el = document) => el.querySelector(s);
const clone = x => JSON.parse(JSON.stringify(x));
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const human = k => String(k).replace(/_/g, " ").replace(/^./, c => c.toUpperCase());
const isScalar = v => v === null || typeof v !== "object";
function h(tag, attrs = {}, ...kids) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (k === "class") e.className = v; else if (k.startsWith("on")) e.addEventListener(k.slice(2), v);
    else if (k === "html") e.innerHTML = v; else if (v !== undefined && v !== null && v !== false) e.setAttribute(k, v === true ? "" : v);
  }
  for (const c of kids.flat()) if (c !== null && c !== undefined && c !== false) e.append(c.nodeType ? c : document.createTextNode(c));
  return e;
}
function getAt(obj, path) { let o = obj; for (const p of path) { if (o === null || o === undefined) return undefined; o = o[p]; } return o; }
async function api(url, body) {
  const r = await fetch(url, body ? { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) } : {});
  return r.json();
}
function fmt(x, d = 1) { return x === null || x === undefined || isNaN(x) ? "" : Number(x).toLocaleString("en-US", { maximumFractionDigits: d, minimumFractionDigits: d }); }
function fmtBig(x) {
  if (x === null || x === undefined) return "";
  const a = Math.abs(x);
  if (a >= 1e9) return fmt(x / 1e9, 1) + " bn"; if (a >= 1e6) return fmt(x / 1e6, 2) + " m"; if (a >= 1e3) return fmt(x / 1e3, 1) + " k";
  return fmt(x, 0);
}

// ------------------------------------------------------------------ schema (scenario only)
function resolve(s) {
  if (!s) return null;
  if (s.$ref) {
    if (s.$ref.startsWith("#/$defs/")) return { ...S.schema.$defs[s.$ref.slice(8)], description: s.description || S.schema.$defs[s.$ref.slice(8)].description, _file: s.$ref === "#/$defs/file" };
    return { description: s.description };   // a type of the rules schema: edited without hints
  }
  if (s.oneOf) {
    const br = s.oneOf.map(resolve).filter(b => b && b.type !== "null");
    const nullable = s.oneOf.some(b => b.type === "null");
    return { ...(br[0] || {}), description: s.description || (br[0] || {}).description, _nullable: nullable };
  }
  return s;
}
function childSchema(s, key) {
  if (!s) return null;
  if (s.properties && s.properties[key]) return resolve(s.properties[key]);
  if (s.patternProperties) return resolve(Object.values(s.patternProperties)[0]);
  return null;
}
function defaultFor(s) {
  if (!s) return "";
  if (s.default !== undefined) return clone(s.default);
  if (s.enum) return s.enum[0];
  if (s.const !== undefined) return s.const;
  if (s.type === "boolean") return false;
  if (s.type === "number" || s.type === "integer") return s.minimum !== undefined ? s.minimum : 0;
  if (s.type === "array") return [];
  if (s.type === "object") {
    const o = {};
    for (const k of s.required || []) o[k] = defaultFor(childSchema(s, k));
    return o;
  }
  return "";
}

// ------------------------------------------------------------------ generic editor
// ctx: { root: "scenario" | "rules", rerender() }
function markChanged(row, path, ctx) {
  const o = getAt(S.orig[ctx.root], path), c = getAt(S.cur[ctx.root], path);
  row.classList.toggle("changed", !same(o, c));
  updateBadges();
}

function scalarInput(parent, key, schema, path, ctx, row) {
  const v = parent[key];
  const set = nv => { parent[key] = nv; if (row) markChanged(row, path, ctx); };
  if (schema && schema.enum) {
    const sel = h("select", { onchange: e => set(e.target.value) }, schema.enum.map(o => h("option", { value: o, selected: o === v }, String(o))));
    return sel;
  }
  if (typeof v === "boolean" || (schema && schema.type === "boolean")) {
    return h("label", { class: "inline" }, h("input", { type: "checkbox", checked: v === true, onchange: e => set(e.target.checked) }), v ? "yes" : "no");
  }
  if (typeof v === "number" || (schema && (schema.type === "number" || schema.type === "integer"))) {
    const wrap = h("span", { class: "inline" });
    const inp = h("input", { type: "number", step: "any", value: v === null || v === undefined ? "" : v,
      oninput: e => set(e.target.value === "" ? null : Number(e.target.value)) });
    wrap.append(inp);
    if (ctx.root === "rules" && BY_YEAR.has(key) && !Array.isArray(parent)) {
      wrap.append(" ", h("button", { class: "small", title: "Let this value change over time", onclick: () => {
        parent[key] = [{ from: S.baseYear, value: parent[key] }]; ctx.rerender();
      } }, "by year"));
    }
    return wrap;
  }
  const attrs = { type: "text", value: v === null || v === undefined ? "" : v, spellcheck: "false",
    oninput: e => set(e.target.value === "" && schema && schema._nullable ? null : e.target.value) };
  if (schema && schema._file) attrs.list = "input-files";
  return h("input", attrs);
}

function isTableList(arr) {
  return arr.length > 0 && arr.every(x => x && typeof x === "object" && !Array.isArray(x) &&
    Object.values(x).every(v => isScalar(v) || (typeof v === "object" && !Array.isArray(v) && Object.values(v).every(isScalar))));
}

function tableEditor(arr, schema, path, ctx, row) {
  const cols = [];
  for (const it of arr) for (const [k, v] of Object.entries(it)) {
    if (isScalar(v)) { if (!cols.includes(k)) cols.push(k); }
    else for (const k2 of Object.keys(v)) if (!cols.includes(k + "." + k2)) cols.push(k + "." + k2);
  }
  const shown = cols.filter(c => c !== "source" && c !== "note");
  const itemSchema = schema && schema.items ? resolve(schema.items) : null;
  const t = h("table", { class: "grid" });
  t.append(h("tr", {}, shown.map(c => h("th", {}, human(c))), h("th", {}, "")));
  arr.forEach((it, i) => {
    const tr = h("tr");
    for (const c of shown) {
      const [k, k2] = c.split(".");
      const holder = k2 ? (it[k] && typeof it[k] === "object" ? it[k] : null) : it;
      const key = k2 || k;
      const td = h("td");
      if (holder && key in holder) {
        const sch = itemSchema ? childSchema(k2 ? childSchema(itemSchema, k) : itemSchema, key) : null;
        td.append(scalarInput(holder, key, sch, path.concat(k2 ? [i, k, k2] : [i, k]), ctx, null));
        td.addEventListener("input", () => markChanged(row, path, ctx));
        td.addEventListener("change", () => markChanged(row, path, ctx));
      } else if (k2 && it[k] === null) {
        td.append(h("span", { class: "readonly" }, "none"));
      }
      tr.append(td);
    }
    tr.append(h("td", {}, h("button", { class: "small", title: "Remove this row", onclick: () => { arr.splice(i, 1); ctx.rerender(); } }, "−")));
    t.append(tr);
  });
  const add = h("button", { class: "small", onclick: () => {
    const last = clone(arr[arr.length - 1]);
    if (typeof last.from === "number") last.from += 1;
    delete last.source; delete last.note;
    arr.push(last); ctx.rerender();
  } }, "+ row");
  return h("div", {}, t, h("div", { class: "add-opt" }, add));
}

function listEditor(arr, schema, path, ctx) {
  const box = h("div", { class: "nested" });
  arr.forEach((it, i) => {
    const d = h("details", { class: "block", open: true },
      h("summary", {}, (it && (it.label || it.id || it.class || (it.from !== undefined ? "from " + it.from : null))) || `item ${i + 1}`,
        h("span", { class: "count" }, h("button", { class: "small", onclick: e => { e.preventDefault(); arr.splice(i + 1, 0, clone(it)); ctx.rerender(); } }, "duplicate"),
          " ", h("button", { class: "small", onclick: e => { e.preventDefault(); arr.splice(i, 1); ctx.rerender(); } }, "remove"))));
    const body = h("div", { class: "body" });
    if (isScalar(it)) body.append(scalarInput(arr, i, null, path.concat([i]), ctx, null));
    else body.append(objectEditor(it, schema && schema.items ? resolve(schema.items) : null, path.concat([i]), ctx));
    d.append(body); box.append(d);
  });
  return box;
}

function valueEditor(parent, key, schema, path, ctx, row) {
  const v = parent[key];
  if (Array.isArray(v)) {
    if (v.every(isScalar)) {
      return h("input", { type: "text", value: v.join(", "), spellcheck: "false", oninput: e => {
        const parts = e.target.value.split(",").map(s => s.trim()).filter(s => s !== "");
        parent[key] = parts.every(p => !isNaN(Number(p))) ? parts.map(Number) : parts;
        markChanged(row, path, ctx);
      } });
    }
    if (isTableList(v)) return tableEditor(v, schema, path, ctx, row);
    return listEditor(v, schema, path, ctx);
  }
  if (v && typeof v === "object") return objectEditor(v, schema, path, ctx);
  return scalarInput(parent, key, schema, path, ctx, row);
}

function objectEditor(obj, schema, path, ctx) {
  const box = h("div", { class: path.length ? "nested" : "" });
  for (const key of Object.keys(obj)) {
    const sch = childSchema(schema, key);
    const row = h("div", { class: "field" });
    const desc = sch && sch.description ? h("span", { class: "desc" }, sch.description) : null;
    row.append(h("div", { class: "key" }, human(key), desc));
    if (READONLY.has(key) || (ctx.root === "scenario" && key === "name")) {
      row.append(h("div", { class: "readonly" }, typeof obj[key] === "object" ? JSON.stringify(obj[key]) : String(obj[key])));
    } else {
      row.append(h("div", {}, valueEditor(obj, key, sch, path.concat([key]), ctx, row)));
    }
    const required = schema && schema.required && schema.required.includes(key);
    row.append(h("div", {}, schema && !required && !READONLY.has(key)
      ? h("button", { class: "small", title: "Remove this option (back to the model's default)", onclick: () => { delete obj[key]; ctx.rerender(); } }, "×") : ""));
    if (!same(getAt(S.orig[ctx.root], path.concat([key])), obj[key])) row.classList.add("changed");
    box.append(row);
  }
  // options of the schema that the scenario does not use yet
  if (schema && schema.properties) {
    const missing = Object.keys(schema.properties).filter(k => !(k in obj) && k !== "source");
    if (missing.length) {
      const sel = h("select", {}, h("option", { value: "" }, `Add an option (${missing.length} available)…`),
        missing.map(k => h("option", { value: k, title: (resolve(schema.properties[k]) || {}).description || "" }, human(k))));
      const btn = h("button", { class: "small", onclick: () => {
        if (!sel.value) return;
        obj[sel.value] = defaultFor(resolve(schema.properties[sel.value])); ctx.rerender();
      } }, "add");
      box.append(h("div", { class: "add-opt" }, sel, btn));
    }
  }
  return box;
}

// ------------------------------------------------------------------ the two editors
function renderScenario() {
  const ed = $("#scenario-editor"); ed.innerHTML = "";
  const sc = S.cur.scenario;
  const ctx = { root: "scenario", rerender: renderScenario };
  for (const key of Object.keys(sc)) {
    if (["scenario_version", "name", "country", "rules", "description"].includes(key)) continue;
    const v = sc[key];
    const sch = childSchema(S.schema, key);
    const d = h("details", { class: "block", open: ["run", "retirement", "labour_market"].includes(key) },
      h("summary", {}, SC_TITLES[key] || human(key), h("span", { class: "count", "data-badge": key })));
    const body = h("div", { class: "body" });
    if (sch && sch.description) body.append(h("p", { class: "hint" }, sch.description));
    body.append(isScalar(v) ? scalarInput(sc, key, sch, [key], ctx, null) : objectEditor(v, sch, [key], ctx));
    d.append(body); ed.append(d);
  }
  const missing = Object.keys(S.schema.properties).filter(k => !(k in sc));
  if (missing.length) {
    const sel = h("select", {}, h("option", { value: "" }, "Add a section…"), missing.map(k => h("option", { value: k }, SC_TITLES[k] || human(k))));
    ed.append(h("div", { class: "add-opt" }, sel, h("button", { class: "small", onclick: () => {
      if (sel.value) { sc[sel.value] = defaultFor(resolve(S.schema.properties[sel.value])); renderScenario(); }
    } }, "add")));
  }
  keepOpen(ed);
  updateBadges();
}

function renderRules() {
  const ed = $("#rules-editor"); ed.innerHTML = "";
  const r = S.cur.rules;
  const ctx = { root: "rules", rerender: renderRules };
  $("#rules-path").textContent = S.rulesPath;
  if (r.reference_amounts) {
    const d = h("details", { class: "block" }, h("summary", {}, "Reference amounts (minimum wage, units of the law)", h("span", { class: "count", "data-badge": "reference_amounts" })));
    d.append(h("div", { class: "body" }, objectEditor(r.reference_amounts, null, ["reference_amounts"], ctx)));
    ed.append(d);
  }
  r.schemes.forEach((s, i) => {
    ed.append(h("h3", { class: "scheme-title" }, `${s.label || s.id}`, h("span", { class: "pill" }, s.type)));
    for (const key of Object.keys(s)) {
      const v = s[key];
      if (isScalar(v)) continue;
      const d = h("details", { class: "block", open: RULE_BLOCKS_OPEN.has(key) },
        h("summary", {}, human(key), h("span", { class: "count", "data-badge": `schemes.${i}.${key}` })));
      d.append(h("div", { class: "body" }, Array.isArray(v) ? valueEditor(s, key, null, ["schemes", i, key], ctx, h("div"))
        : objectEditor(v, null, ["schemes", i, key], ctx)));
      ed.append(d);
    }
  });
  keepOpen(ed);
  updateBadges();
}

// keep the open/closed state of the blocks across re-renders
const OPEN = {};
function keepOpen(ed) {
  ed.querySelectorAll("details.block").forEach((d, i) => {
    const k = ed.id + i;
    if (k in OPEN) d.open = OPEN[k];
    d.addEventListener("toggle", () => { OPEN[k] = d.open; });
  });
}

function updateBadges() {
  document.querySelectorAll("[data-badge]").forEach(b => {
    const key = b.getAttribute("data-badge");
    const root = b.closest("#rules-editor") ? "rules" : "scenario";
    const path = key.split(".").map(p => /^\d+$/.test(p) ? Number(p) : p);
    const n = diffList(getAt(S.orig[root], path), getAt(S.cur[root], path), "").length;
    b.textContent = n ? `${n} changed` : "";
  });
}

// ------------------------------------------------------------------ changes
function diffList(a, b, p) {
  if (a && b && typeof a === "object" && typeof b === "object" && Array.isArray(a) === Array.isArray(b) && (!Array.isArray(a) || a.length === b.length)) {
    const keys = [...new Set([...Object.keys(a), ...Object.keys(b)])];
    return keys.flatMap(k => diffList(a[k], b[k], Array.isArray(a) ? `${p}[${k}]` : (p ? `${p}.${k}` : k)));
  }
  if (same(a, b)) return [];
  const show = x => x === undefined ? "(not set)" : JSON.stringify(x);
  return [`${p}: ${show(a)} → ${show(b)}`];
}
function renderChanges() {
  $("#run-base").textContent = S.base;
  const sc = diffList(S.orig.scenario, S.cur.scenario, "").filter(x => !x.startsWith("description"));
  const ru = diffList(S.orig.rules, S.cur.rules, "");
  const box = $("#changes"); box.innerHTML = "";
  box.append(h("p", {}, h("b", {}, "Scenario: "), sc.length ? `${sc.length} change${sc.length > 1 ? "s" : ""}` : "no changes"));
  if (sc.length) box.append(h("ul", { class: "changes" }, sc.map(x => h("li", {}, x))));
  box.append(h("p", {}, h("b", {}, "Policy rules: "), ru.length ? `${ru.length} change${ru.length > 1 ? "s" : ""} (saved as a copy of the rules)` : `no changes (the scenario uses ${S.rulesPath})`));
  if (ru.length) box.append(h("ul", { class: "changes" }, ru.map(x => h("li", {}, x))));
}

// ------------------------------------------------------------------ loading
async function loadList() {
  S.list = await api("/api/scenarios");
  const sel = $("#base"); sel.innerHTML = "";
  const groups = {};
  for (const s of S.list) {
    const g = s.user ? `${s.country} - saved from this page` : (s.path.startsWith("tests/") ? `${s.country} - golden (test) scenarios` : s.country);
    (groups[g] = groups[g] || []).push(s);
  }
  for (const g of Object.keys(groups).sort()) {
    sel.append(h("optgroup", { label: g }, groups[g].map(s => h("option", { value: s.path }, `${s.name}  —  ${s.path}`))));
  }
  const pref = S.base || (S.list.find(s => s.path.endsWith("/baseline.yaml")) || S.list[0]).path;
  sel.value = pref;
  await loadBase(pref);
}
async function loadBase(path) {
  const d = await api("/api/load?path=" + encodeURIComponent(path));
  if (d.ok === false) { alert(d.output); return; }
  S.base = path; S.orig = { scenario: d.scenario, rules: d.rules }; S.cur = clone(S.orig);
  S.rulesPath = d.rules_path; S.files = d.input_files; S.baseYear = (d.scenario.run || {}).base_year || 2024;
  $("#name").value = d.scenario.name + "_v2";
  $("#description").value = d.scenario.description || "";
  $("#base-note").textContent = `Country ${d.scenario.country}; rules ${d.rules_path}; inputs from ${d.scenario.data.input_folder}. Changed values are highlighted.`;
  const dl = $("#input-files") || document.body.appendChild(h("datalist", { id: "input-files" }));
  dl.innerHTML = ""; S.files.forEach(f => dl.append(h("option", { value: f })));
  for (const k of Object.keys(OPEN)) delete OPEN[k];
  renderScenario(); renderRules();
}

// ------------------------------------------------------------------ check, save, run
function payload(extra = {}) {
  const sc = clone(S.cur.scenario);
  sc.description = $("#description").value;
  return { name: $("#name").value.trim(), scenario: sc, rules: S.cur.rules, rules_changed: !same(S.orig.rules, S.cur.rules),
    rules_path: S.rulesPath, base_path: S.base, ...extra };
}
function show(out, d) {
  out.innerHTML = "";
  out.append(h("span", { class: d.ok ? "ok" : "bad" }, d.ok ? "OK\n" : "Not OK\n"), d.output || "");
}
async function doSave(overwrite = false) {
  const out = $("#check-out"); out.textContent = "Saving and checking…";
  let d = await api("/api/save", payload({ overwrite }));
  if (!d.ok && d.exists && confirm(d.output + "\nReplace it?")) d = await api("/api/save", payload({ overwrite: true }));
  show(out, d);
  if (d.ok) { out.prepend(`Saved as ${d.path}\n`); S.saved = d.path; }
  return d;
}
$("#btn-check").onclick = async () => {
  const out = $("#check-out"); out.textContent = "Checking…";
  show(out, await api("/api/check", payload()));
};
$("#btn-save").onclick = () => doSave();
$("#btn-run").onclick = async () => {
  const d = await doSave();
  if (!d.ok) return;
  const out = $("#check-out");
  out.append("\nStarting the run…");
  const r = await api("/api/run", { path: d.path, tag: $("#tag").value.trim() });
  if (!r.ok) { show(out, r); return; }
  out.append(`\nStarted: tag ${r.run.tag}, outputs in ${r.run.outputs}`);
  S.selRun = r.run.tag;
  await loadBase(d.path).catch(() => {});
  await loadList();
  switchTab("results");
};

// ------------------------------------------------------------------ runs and results
async function refreshRuns() {
  const runs = await api("/api/runs");
  const t = $("#runs"); t.innerHTML = "";
  t.append(h("tr", {}, ["Tag", "Scenario", "Started", "Status", "Last year in log"].map(x => h("th", {}, x))));
  if (!runs.length) t.append(h("tr", {}, h("td", { colspan: 5 }, "No runs yet. Start one under 3 · Check and run.")));
  for (const r of runs) {
    t.append(h("tr", { class: "click" + (r.tag === S.selRun ? " sel" : ""), onclick: () => { S.selRun = r.tag; refreshRuns(); showResult(); } },
      h("td", {}, r.tag), h("td", {}, r.scenario), h("td", {}, r.started.replace("T", " ")),
      h("td", {}, h("span", { class: "status " + r.status }, r.status)), h("td", {}, r.last_year)));
  }
  return runs;
}
async function showResult() {
  const box = $("#result"); if (!S.selRun) { box.innerHTML = ""; return; }
  const d = await api("/api/results?tag=" + encodeURIComponent(S.selRun));
  box.innerHTML = "";
  if (!d.ok) return;
  const r = d.run;
  const head = h("div", { class: "card" }, h("h2", {}, `Run ${r.tag}: `, h("span", { class: "status " + r.status }, r.status)),
    h("p", { class: "hint" }, `Outputs: ${r.outputs}`),
    h("div", { class: "row buttons" }, h("button", { onclick: () => api("/api/open", { path: r.outputs }) }, "Open the output folder")));
  if (r.status !== "finished") head.append(h("pre", { class: "out" }, r.tail));
  box.append(head);
  if (d.financing) box.append(financeCard(d.financing));
  if (d.charts.length) {
    const g = h("div", { class: "charts-grid" });
    for (const c of d.charts) {
      const src = "/file?path=" + encodeURIComponent(c);
      g.append(h("figure", {}, h("img", { src, loading: "lazy", onclick: () => document.body.append(h("div", { class: "lightbox", onclick: e => e.currentTarget.remove() }, h("img", { src }))) }),
        h("figcaption", {}, c.split(/[\\/]/).pop().replace(".png", "").replace(/_/g, " "))));
    }
    box.append(h("div", { class: "card" }, h("h2", {}, `Charts (${d.charts.length})`), g));
  } else if (r.status === "finished") {
    box.append(h("div", { class: "card hint" }, "No charts: switch on Run settings → Outputs → Charts to have them drawn."));
  }
}
function lineChart(rows, series, unit) {
  const W = 760, H = 240, L = 48, R = 12, T = 10, B = 26;
  const xs = rows.map(r => r.year), x0 = Math.min(...xs), x1 = Math.max(...xs);
  const vals = series.flatMap(s => rows.map(r => r[s.key]).filter(v => v !== null && v !== undefined));
  if (!vals.length) return null;
  let y0 = Math.min(0, ...vals), y1 = Math.max(...vals); if (y1 === y0) y1 = y0 + 1;
  const X = x => L + (x - x0) / (x1 - x0 || 1) * (W - L - R), Y = y => T + (1 - (y - y0) / (y1 - y0)) * (H - T - B);
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg"); svg.setAttribute("viewBox", `0 0 ${W} ${H}`); svg.setAttribute("class", "chart"); svg.style.width = "100%";
  const add = (tag, a, txt) => { const e = document.createElementNS(ns, tag); for (const k in a) e.setAttribute(k, a[k]); if (txt !== undefined) e.textContent = txt; svg.append(e); return e; };
  for (let i = 0; i <= 4; i++) {
    const v = y0 + (y1 - y0) * i / 4;
    add("line", { x1: L, x2: W - R, y1: Y(v), y2: Y(v), stroke: "#e6e9ee" });
    add("text", { x: L - 6, y: Y(v) + 4, "text-anchor": "end" }, unit === "%" ? fmt(v, 1) : fmtBig(v));
  }
  for (let yr = Math.ceil(x0 / 10) * 10; yr <= x1; yr += 10) add("text", { x: X(yr), y: H - 8, "text-anchor": "middle" }, yr);
  for (const s of series) {
    const pts = rows.filter(r => r[s.key] !== null && r[s.key] !== undefined).map(r => `${X(r.year).toFixed(1)},${Y(r[s.key]).toFixed(1)}`);
    if (pts.length) add("polyline", { points: pts.join(" "), fill: "none", stroke: s.color, "stroke-width": 2 });
  }
  return h("div", {}, h("div", { class: "legend" }, series.filter(s => rows.some(r => r[s.key] !== null && r[s.key] !== undefined)).map(s => h("span", {}, h("i", { style: `background:${s.color}` }), s.label))), svg);
}
function financeCard(rows) {
  const card = h("div", { class: "card" }, h("h2", {}, "Main results (Financing report)"));
  const c1 = lineChart(rows, [
    { key: "spending_pct_gdp", label: "Spending, % of GDP", color: "#1f3557" },
    { key: "revenue_pct_gdp", label: "Contributions, % of GDP", color: "#6c8db0" },
    { key: "spending_pct_wage_bill", label: "Spending, % of the wage bill", color: "#7b3a4b" }], "%");
  const c2 = lineChart(rows, [
    { key: "contributors", label: "Contributors", color: "#1f3557" },
    { key: "n_oldage", label: "Old-age pensions", color: "#7b3a4b" },
    { key: "n_survivor", label: "Survivor pensions", color: "#9ca0a8" }], "n");
  if (c1) card.append(c1); if (c2) card.append(c2);
  const pick = rows.filter(r => r.year === rows[0].year || r.year % 10 === 0 || r.year === rows[rows.length - 1].year);
  const t = h("table", { class: "grid" });
  t.append(h("tr", {}, ["Year", "Contributors", "Old-age pensions", "Spending % GDP", "Contributions % GDP", "Balance % GDP", "Spending % wage bill"].map(x => h("th", {}, x))));
  for (const r of pick) t.append(h("tr", {}, h("td", {}, r.year), h("td", { class: "num" }, fmtBig(r.contributors)), h("td", { class: "num" }, fmtBig(r.n_oldage)),
    h("td", { class: "num" }, fmt(r.spending_pct_gdp, 2)), h("td", { class: "num" }, fmt(r.revenue_pct_gdp, 2)), h("td", { class: "num" }, fmt(r.balance_pct_gdp, 2)),
    h("td", { class: "num" }, fmt(r.spending_pct_wage_bill, 1))));
  card.append(t);
  card.append(h("p", { class: "hint" }, "Shares of GDP use the GDP of the macro file. Full tables: the Financing, Totals and Breakdowns csv files in the output folder."));
  return card;
}

// ------------------------------------------------------------------ settings and tabs
async function loadSettings() { const s = await api("/api/settings"); $("#stata").value = s.stata || ""; }
$("#btn-settings").onclick = async () => {
  const d = await api("/api/settings", { stata: $("#stata").value.trim() });
  $("#settings-out").textContent = d.ok ? "Saved." : "Saved, but no program was found at that path.";
};
function switchTab(t) {
  document.querySelectorAll("#tabs button").forEach(b => b.classList.toggle("active", b.dataset.tab === t));
  document.querySelectorAll(".tab").forEach(s => s.classList.toggle("active", s.id === "tab-" + t));
  if (t === "run") renderChanges();
  if (t === "results") { refreshRuns(); showResult(); }
}
document.querySelectorAll("#tabs button").forEach(b => b.onclick = () => switchTab(b.dataset.tab));
$("#base").onchange = e => {
  const dirty = !same(S.orig.scenario, S.cur.scenario) || !same(S.orig.rules, S.cur.rules);
  if (dirty && !confirm("Discard the changes made so far?")) { e.target.value = S.base; return; }
  loadBase(e.target.value);
};
setInterval(async () => {
  if (!$("#tab-results").classList.contains("active")) return;
  const runs = await refreshRuns();
  const sel = runs.find(r => r.tag === S.selRun);
  if (sel && (sel.status === "running" || S.lastStatus === "running")) showResult();
  S.lastStatus = sel ? sel.status : null;
}, 8000);

(async () => {
  S.schema = (await api("/api/schema")).scenario;
  await loadList();
  await loadSettings();
})();
