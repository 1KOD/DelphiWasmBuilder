unit WC.TestPage;

{ Deneme sayfası (Proje.test.html): solda birimlere göre metot ağacı, sağda seçilen
  metodun formu ve sonucu. Yerine konanlar: %TITLE%, %NAME%, %API%, %LOADER% (WC.Web) }

interface

const
  HTML_TEMPLATE =
'''
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%TITLE% - WASM test</title>
<style>
  :root {
    color-scheme: light dark;
    --back: light-dark(#ffffff, #1b1d21); --side: light-dark(#f5f6f8, #222529); --line: light-dark(#d9dce1, #3a3e45);
    --text: light-dark(#1d2127, #e6e8eb); --dim: light-dark(#626a75, #9aa2ad); --main: light-dark(#1f5fbf, #7fb0ff);
    --pick: light-dark(#dfe9f9, #2c3a52); --bad: light-dark(#b00020, #ff8a94); --good: light-dark(#1a7f43, #63cf8b);
    --mono: 13px/1.5 ui-monospace, Consolas, monospace;
  }
  * { box-sizing: border-box; }
  body { margin: 0; height: 100vh; display: grid; grid-template: auto minmax(0, 1fr) auto / 280px minmax(0, 1fr); background: var(--back); color: var(--text); font: 15px/1.5 system-ui, sans-serif; }
  header { grid-column: 1 / -1; display: flex; align-items: center; gap: .4rem 1rem; padding: .6rem 1rem; border-bottom: 1px solid var(--line); }
  header b { font-size: 1.05rem; }
  #status { color: var(--dim); }
  #status.ready { color: var(--good); }
  #language { margin-left: auto; display: flex; align-items: center; gap: .4rem; color: var(--dim); }
  #language[hidden] { display: none; }
  nav { background: var(--side); border-right: 1px solid var(--line); overflow: auto; padding: .75rem; }
  nav input { width: 100%; margin-bottom: .6rem; }
  nav summary { cursor: pointer; padding: .2rem 0; font-weight: 600; }
  nav a { display: flex; justify-content: space-between; gap: .5rem; margin-left: .9rem; padding: .2rem .5rem; border-radius: 5px; color: inherit; text-decoration: none; overflow-wrap: anywhere; }
  nav a:hover { background: var(--line); }
  nav a[aria-current] { background: var(--pick); color: var(--main); font-weight: 600; }
  nav small { color: var(--dim); font-weight: 400; }
  main { overflow: auto; padding: 1.25rem 1.5rem 3rem; min-width: 0; }
  main section { max-width: 860px; }
  h1 { font-size: 1.4rem; margin: 0 0 .5rem; overflow-wrap: anywhere; }
  h2 { font-size: 1rem; margin: 0; }
  pre { font: var(--mono); margin: 0; white-space: pre-wrap; overflow-wrap: anywhere; }
  .signature { padding: .6rem .8rem; background: var(--side); border: 1px solid var(--line); border-radius: 6px; margin-bottom: 1.1rem; }
  .row { display: grid; grid-template-columns: 190px 1fr; gap: .2rem 1rem; padding: .45rem 0; align-items: start; }
  .row.wide { grid-template-columns: 1fr; }
  .row > * { min-width: 0; }
  .group { border-left: 2px solid var(--line); padding-left: .9rem; }
  .group .row { grid-template-columns: 170px 1fr auto; padding: .25rem 0; }
  .group .row.wide { grid-template-columns: 1fr auto; }
  .group .row.wide > div { grid-row: 2; grid-column: 1 / -1; }
  .head { display: flex; align-items: center; gap: .7rem; }
  .head small { color: var(--dim); }
  .bytes { display: flex; flex-wrap: wrap; align-items: center; gap: .3rem .6rem; }
  button.small { padding: .1rem .6rem; font-size: .85rem; margin: .2rem .4rem .2rem 0; }
  button.remove { align-self: start; margin: .2rem 0 0; }
  [hidden] { display: none !important; }
  main a { color: var(--main); }
  .prose { white-space: pre-line; margin: 0 0 1rem; max-width: 70ch; }
  .table { overflow-x: auto; margin-bottom: 1.2rem; }
  table { border-collapse: collapse; width: 100%; }
  th, td { text-align: left; vertical-align: top; padding: .4rem .8rem .4rem 0; border-bottom: 1px solid var(--line); white-space: pre-line; }
  th { color: var(--dim); font-weight: 400; }
  .example { display: flex; align-items: center; justify-content: space-between; gap: 1rem; padding: .5rem .8rem; margin-bottom: 1.1rem; background: var(--side); border: 1px solid var(--line); border-radius: 6px; }
  .row label { padding-top: .3rem; font-weight: 600; overflow-wrap: anywhere; }
  .row label small { display: block; font-weight: 400; color: var(--dim); }
  .hint { color: var(--dim); font-size: .85rem; }
  input, select, textarea, button { font: inherit; color: inherit; background: var(--back); border: 1px solid var(--line); border-radius: 5px; padding: .3rem .5rem; }
  input:focus-visible, select:focus-visible, textarea:focus-visible, button:focus-visible, a:focus-visible, summary:focus-visible { outline: 2px solid var(--main); outline-offset: 1px; }
  .row input:not([type=checkbox]), .row select, .row textarea { width: 100%; max-width: 420px; }
  .row input[type=checkbox] { width: 1.1rem; height: 1.1rem; margin-top: .5rem; }
  textarea { display: block; resize: vertical; }
  .row textarea.json { max-width: none; height: 12rem; font: var(--mono); white-space: pre; }
  button { cursor: pointer; padding: .3rem .9rem; }
  button.run { background: var(--main); border-color: var(--main); color: var(--back); font-weight: 600; }
  .buttons { display: flex; align-items: center; gap: .6rem; margin: .8rem 0 1.4rem; }
  .result { border: 1px solid var(--line); border-radius: 6px; overflow: hidden; }
  .result[hidden] { display: none; }
  .result > .head { padding: .45rem .8rem; background: var(--side); border-bottom: 1px solid var(--line); }
  .views { margin-left: auto; display: flex; gap: .3rem; }
  .row .views button, .result .views button, #console .views button { padding: .1rem .6rem; font-size: .85rem; }
  .views button[aria-pressed=true] { background: var(--pick); color: var(--main); }
  #console { grid-column: 1 / -1; display: flex; flex-direction: column; max-height: 38vh; background: var(--back); border-top: 2px solid var(--line); }
  #console > .head { padding: .35rem 1rem; background: var(--side); border-bottom: 1px solid var(--line); }
  #console > .rows { overflow: auto; }
  #console.closed > .rows { display: none; }
  #console .hint { margin: .6rem .8rem; }
  .call { padding: .35rem .8rem; border-bottom: 1px solid var(--line); font: var(--mono); overflow-wrap: anywhere; }
  .call:last-child { border-bottom: 0; }
  .call details, .call > .leaf { margin-left: 1.1rem; }
  .call button.small { margin: 0; }
  .answer { padding: .7rem .8rem; font: var(--mono); overflow-wrap: anywhere; }
  .answer details > div, .answer .leaf, .call details > div, .call .leaf { padding-left: 1.1rem; }
  .answer summary, .call summary { cursor: pointer; }
  .answer .value, .call .value { white-space: pre-wrap; }
  .key { color: var(--main); }
  .dim { color: var(--dim); }
  .error { color: var(--bad); }
  @media (max-width: 720px) {
    body { height: auto; display: block; }
    header { flex-wrap: wrap; }
    nav { border-right: 0; border-bottom: 1px solid var(--line); max-height: 40vh; }
    main { padding: 1rem; }
    #console { position: sticky; bottom: 0; }
    .row, .group .row { grid-template-columns: 1fr auto; }
    .row > label { grid-column: 1; }
    .row > div, .group .row > div { grid-column: 1 / -1; grid-row: 2; }
    .row.wide > div { grid-row: auto; }
    .group { padding-left: .6rem; }
  }
</style>
</head>
<body>
<header><b>%TITLE%</b><span id="status" role="status">Loading...</span>
<label id="language" hidden>Language <select></select></label></header>
<nav><input id="search" type="search" placeholder="Search..." aria-label="Search methods and types"><div id="tree"></div></nav>
<main></main>
<script>
performance.mark("wasm-start");
%LOADER%
</script>
<script>
// The wasm is embedded in the page, so double-clicking the file is enough.
(async () => {
  const { info } = wasm.$libraries[%NAME%];
  // Units, Pascal declarations and /// comments: methods, imports and types
  // in the order of those in info
  const api = %API%;
  const types = info.types;
  const $ = id => document.getElementById(id);
  const status = $("status"), main = document.querySelector("main");

  /// make("p", { className: "x" }, "text", child, ...)
  function make(tag, props, ...children) {
    const e = Object.assign(document.createElement(tag), props);
    e.append(...children);
    return e;
  }
  function fail(err) {
    status.className = "error";
    status.textContent = "Error: " + err.message;
  }

  // --- /// comments ---
  /// Comment as { text, remarks, returns, params: { A: "..." }, raises: [...] }. Plain text
  /// or the XML tags Delphi knows: summary, param, returns, remarks, exception
  function comment(source) {
    const doc = { text: "", remarks: "", returns: "", params: {}, raises: [] };
    const xml = /<\w/.test(source) ? new DOMParser().parseFromString("<doc>" + source + "</doc>", "application/xml") : null;
    if (!xml || xml.querySelector("parsererror")) {
      doc.text = flow(source);
      return doc;
    }
    const plain = node => [...node.childNodes].map(n => {
      if (n.nodeType !== 1) return n.nodeType === 3 || n.nodeType === 4 ? n.data : "";
      const name = n.getAttribute("cref") || n.getAttribute("name") || "", inner = plain(n);
      return /^(para|code|list|item)$/i.test(n.tagName) ? "\n\n" + inner + "\n\n" : /^br$/i.test(n.tagName) ? "\n\n" : inner || name;
    }).join("");
    let rest = "";
    for (const n of xml.documentElement.childNodes) {
      const text = n.nodeType === 1 ? flow(plain(n)) : "", tag = n.nodeType === 1 ? n.tagName.toLowerCase() : "";
      if (tag === "param") doc.params[(n.getAttribute("name") || "").toLowerCase()] = text;
      else if (tag === "returns") doc.returns = text;
      else if (tag === "remarks") doc.remarks = text;
      else if (tag === "exception") doc.raises.push([n.getAttribute("cref") || "", text].filter(Boolean).join(": "));
      else if (tag === "summary") rest += "\n\n" + text + "\n\n";
      else rest += tag ? plain({ childNodes: [n] }) : n.data || "";
    }
    doc.text = flow(rest);
    return doc;
  }

  /// Lines are joined, except at an empty line and before a list item
  const flow = s => s.trim().split(/\n\s*\n/).map(p => p.trim().replace(/[ \t]*\n[ \t]*(?![-*\u2022] |\d+[.)] )/g, " ").replace(/\n[ \t]+/g, "\n"))
    .filter(Boolean).join("\n\n");

  const typeIndex = new Map(types.map((t, i) => [t, i]));
  const about = t => api.types[typeIndex.get(t)];
  const typeDoc = t => comment(about(t).doc);
  const memberDoc = (t, name) => comment(Object.hasOwn(about(t).docs, name) ? about(t).docs[name] : "").text;
  const prose = (text, className = "prose") => text ? make("p", { className }, text) : "";

  // --- values ---
  const isDate = v => v instanceof Date;
  const isBytes = v => v instanceof Uint8Array;
  const isByte = t => t.k === "num" && t.w === "u8";
  const isBytesType = t => t.stream || t.k === "dyn" && isByte(types[t.e]);
  const isObject = v => v !== null && typeof v === "object" && !isDate(v) && !isBytes(v);
  // Local date and time, as the functions also accept it
  const local = (d, day) => isNaN(d) ? "Invalid Date"
    : new Date(Date.UTC(2000, d.getMonth(), d.getDate(), d.getHours(), d.getMinutes(), d.getSeconds(), d.getMilliseconds()))
      .toISOString().replace(/^2000/, String(d.getFullYear()).padStart(4, "0")).replace(day ? /T.*/ : /(\.000)?Z$/, "");

  /// Type of a field or element; undefined if the value has none
  const part = (t, key) => !t ? undefined : t.k === "dyn" || t.k === "arr" ? types[t.e]
    : t.list ? types[types[t.f[0][2]].e] : t.f ? types[(t.f.find(f => f[0] === key) || [])[2]] : undefined;

  /// JSON the functions accept back: dates as local text, 64-bit integers as text
  function json(value, type) {
    const open = [];
    const plain = (v, t) => {
      if (isDate(v)) return local(v, t && t.k === "day");
      if (typeof v === "bigint" || typeof v === "number" && !isFinite(v)) return String(v);
      if (Object.is(v, -0)) return 0;
      if (isBytes(v)) return v.length > 1000 ? "(" + v.length + " bytes)" : Array.from(v);
      if (!isObject(v)) return v;
      if (open.includes(v)) return "(the same object as above)";
      open.push(v);
      const r = Array.isArray(v) ? v.map(x => plain(x, part(t))) : Object.fromEntries(Object.entries(v).map(([k, x]) => [k, plain(x, part(t, k))]));
      open.pop();
      return r;
    };
    return JSON.stringify(plain(value, type), null, 2);
  }

  // --- showing a result ---
  const LIMIT = 100, TEXT_LIMIT = 100000;
  const cut = s => s.length > TEXT_LIMIT ? s.slice(0, TEXT_LIMIT) + "\n... (" + (s.length - TEXT_LIMIT) + " more characters)" : s;

  function saveButton(bytes, name) {
    return make("button", { type: "button", textContent: "Save", onclick: () => {
      const url = URL.createObjectURL(new Blob([bytes]));
      make("a", { href: url, download: name + ".bin" }).click();
      setTimeout(() => URL.revokeObjectURL(url), 10000);
    } });
  }

  function simple(v, t, quoted, name) {
    const span = (text, className = "") => make("span", { className: "value " + className }, text);
    if (v === null || v === undefined) return span(String(v), "dim");
    if (isDate(v)) return span(local(v, t && t.k === "day"));
    if (isBytes(v)) {
      const hex = Array.from(v.subarray(0, 32), b => b.toString(16).padStart(2, "0").toUpperCase()).join(" ");
      return make("span", {}, v.length + " bytes ", make("span", { className: "dim" }, hex + (v.length > 32 ? " ... " : " ")), saveButton(v, name));
    }
    if (t && t.k === "enum" && typeof v === "number")
      return make("span", {}, t.names[v] || "?", make("span", { className: "dim" }, " (" + v + ")"));
    if (typeof v === "string") return !quoted && v === "" ? span("(empty text)", "dim") : span(cut(quoted ? JSON.stringify(v) : v));
    return span(Object.is(v, -0) ? "-0" : String(v));
  }

  /// One line of the tree. Children are created when it is opened: objects may refer to each other
  function branch(key, v, t, name, depth) {
    const title = key === undefined ? [] : [make("span", { className: "key" }, String(key)), ": "];
    if (!isObject(v)) return make("div", { className: "leaf" }, ...title, simple(v, t, true, name));
    const list = Array.isArray(v), keys = list ? v : Object.keys(v);
    const kind = list ? "[" + v.length + "]" : t && t.n || "object";
    if (!keys.length) return make("div", { className: "leaf" }, ...title, make("span", { className: "dim" }, list ? "(empty array)" : kind));
    const box = make("div"), node = make("details", {}, make("summary", {}, ...title, make("span", { className: "dim" }, kind)), box);
    let shown = 0;
    const more = () => {
      const end = Math.min(shown + LIMIT, keys.length);
      for (; shown < end; shown++) {
        const k = list ? shown : keys[shown];
        box.append(branch(k, v[k], part(t, k), name + "." + k, depth + 1));
      }
      if (shown < keys.length) {
        const next = make("button", { type: "button", textContent: (keys.length - shown) + " more...", onclick: () => { next.remove(); more(); } });
        box.append(next);
      }
    };
    const fill = () => { if (node.open && !shown) more(); };
    node.addEventListener("toggle", fill);
    node.open = depth < 2 && keys.length <= LIMIT || depth === 0;
    fill();
    return node;
  }

  // --- entering a parameter ---
  // A control has: e, hint, fill(value), read(). The value is the one json() shows: dates are
  // text, 64-bit integers may be text, bytes are a Uint8Array. fill throws if it cannot show
  // the value as it is, then nothing is changed. undefined means: not given.
  const FORM_LIMIT = 200;
  let nextId = 0;

  /// Adds the place to the message of an error: Order.Items[2].Price
  function within(key, work) {
    try { return work(); } catch (err) {
      err.path = key + (err.path ? (err.path[0] === "[" ? "" : ".") + err.path : "");
      throw err;
    }
  }
  const message = err => (err.path ? err.path + ": " : "") + (err instanceof Error ? err.message : String(err)).replace(INNER, "");
  // The library calls the JavaScript functions through our own copies: $test0.page.ask
  const INNER = /\$test\d+\./g;
  const changed = e => e.dispatchEvent(new Event("change", { bubbles: true }));
  const button = (text, onclick, props) => make("button", { type: "button", className: "small", textContent: text, onclick, ...props });

  /// Files that are being read
  const reading = new Set();
  const settled = async () => { while (reading.size) await Promise.allSettled([...reading]); };

  /// Value of a new variable or object, as Pascal gives it (an object: after its Create)
  function blank(t) {
    switch (t.k) {
      case "str": return "";
      case "bool": return false;
      case "char": return "\0";
      case "enum": return Math.min(Math.max(0, t.lo), t.hi);
      case "date": case "day": return null;
      case "time": return "00:00:00";
      case "dyn": return isByte(types[t.e]) ? new Uint8Array(0) : [];
      case "arr": return Array.from({ length: t.c }, () => blank(types[t.e]));
      case "rec": return new t.model();
      case "cls": return t.stream ? null : t.list ? [] : new t.model();
      default: return 0;
    }
  }

  const refuse = text => { throw new TypeError(text); };

  function boolControl() {
    const e = make("input", { type: "checkbox" });
    return { e, read: () => e.checked, fill: v => {
      if (typeof v !== "boolean") refuse("must be true or false");
      e.checked = v;
    } };
  }

  function enumControl(t) {
    const e = make("select", {}, ...t.names.slice(t.lo, t.hi + 1).map(n => new Option(n)));
    return { e, read: () => e.value, fill: v => {
      const i = typeof v === "string" ? t.names.findIndex(n => n.toLowerCase() === v.toLowerCase()) : v;
      if (!Number.isInteger(i) || i < t.lo || i > t.hi) refuse("must be one of " + t.names.slice(t.lo, t.hi + 1).join(", "));
      e.selectedIndex = i - t.lo;
    } };
  }

  function dateControl(t) {
    const e = make("input", { type: { date: "datetime-local", day: "date", time: "time" }[t.k], step: t.k === "day" ? "" : 1 });
    const read = () => {
      // The browser gives an unfinished date as empty
      if (e.validity.badInput) refuse("is not a complete date or time");
      return e.value || (t.k === "time" ? "" : null);
    };
    return { e, read, hint: t.k === "time" ? "" : "Empty: null", fill: v => {
      const text = isDate(v) ? local(v, t.k === "day") : v === null || v === undefined ? "" : v, old = e.value;
      if (typeof text !== "string") refuse("must be a date or time as text");
      e.value = text;
      if (text && !e.value) {
        e.value = old;
        refuse('the form cannot show "' + text + '"');
      }
    } };
  }

  /// Text the control cannot show exactly (#13#10, #0) is kept until it is edited
  function textControl(t) {
    const char = t.k === "char";
    const e = char ? make("input", { type: "text", maxLength: 1 }) : make("textarea", { rows: 1, spellcheck: false });
    let exact;
    e.addEventListener("input", () => { exact = undefined; e.placeholder = ""; });
    return { e, read: () => exact === undefined ? e.value : exact, fill: v => {
      if (typeof v !== "string" || char && v.length > 1) refuse(char ? "must be a single character" : "must be text");
      const hidden = char && v !== "" && v < " ";
      e.placeholder = hidden ? "#" + v.charCodeAt(0) : "";
      e.value = hidden ? "" : v;
      exact = e.value === v ? undefined : v;
      if (!char) e.rows = Math.min(v.split("\n").length, 8);
    } };
  }

  function numberControl() {
    const e = make("input", { type: "text", inputMode: "decimal", autocomplete: "off" });
    return { e, fill: v => {
      if (v !== undefined && !["number", "bigint", "string"].includes(typeof v)) refuse("must be a number");
      e.value = v === undefined ? "" : String(v);
    }, read: () => {
      let s = e.value.trim();
      // 12,5 is accepted too
      if (/^[-+]?\d*,\d+$/.test(s)) s = s.replace(",", ".");
      // Text stays if a number would not be exactly it: large 64-bit integers, and wrong
      // input that the function itself refuses
      return s !== "" && String(Number(s)) === s && isFinite(s) ? Number(s) : s;
    } };
  }

  function bytesControl(t) {
    const none = () => t.stream ? null : new Uint8Array(0);
    const file = make("input", { type: "file" }), note = make("span", { className: "hint" });
    const clear = button("Clear", () => { file.value = ""; take(none()); changed(file); });
    const e = make("div", { className: "bytes" }, file, note, clear);
    let bytes, job = 0, error;
    const take = (v, text = "") => {
      job++;
      bytes = v;
      error = undefined;
      const empty = v === null || !v.length;
      note.textContent = text || (v === null ? "No file: null" : empty ? "No file: no bytes" : v.length + " bytes");
      clear.hidden = v === null || empty && !t.stream;
    };
    file.onchange = () => {
      const chosen = file.files[0];
      if (!chosen) return take(none());
      take(none(), "Reading...");
      const mine = job;
      const work = chosen.arrayBuffer().then(b => {
        if (mine !== job) return;
        take(new Uint8Array(b));
        changed(note);
      }, err => {
        if (mine !== job) return;
        error = err;
        note.textContent = "The file could not be read";
      }).finally(() => reading.delete(work));
      reading.add(work);
    };
    return { e, main: file, read: () => { if (error) throw error; return bytes; }, fill: v => {
      if (v === null && !t.stream) refuse("must be an array of bytes");
      if (v !== null && !isBytes(v)) {
        if (!Array.isArray(v) || !v.every(b => Number.isInteger(b) && b >= 0 && b <= 255)) refuse("must be an array of numbers from 0 to 255");
        v = Uint8Array.from(v);
      }
      file.value = "";
      take(v);
    } };
  }

  /// One line of the form of an object or array
  function line(key, t, c, doc, ...more) {
    const target = c.main || c.e;
    target.id = target.id || "v" + nextId++;
    return make("div", { className: "row" + (c.wide ? " wide" : "") },
      make("label", { htmlFor: target.id }, key, make("small", {}, t && (key || isGroup(t)) ? typeLink(t) : "")),
      make("div", {}, c.e, doc ? make("div", { className: "hint" }, doc) : "", c.hint ? make("div", { className: "hint" }, c.hint) : ""), ...more);
  }

  // Objects that are being shown: the constructor may create objects that refer to each other
  const opening = [];
  // new wasm.models.X() is a copy of the object that the constructor created: an inner object
  // that refers to that one has the same values
  const isSame = (a, b) => a === b || a.constructor === b.constructor && Object.values(a).some(isObject)
    && Object.keys(a).every(k => Object.is(a[k], b[k]));

  /// Class or interface: may be null. fixed: a read-only property, Pascal keeps its own object
  function objectControl(t, fixed) {
    const e = make("div", { className: "group" }), nullable = t.k === "cls" && !fixed;
    let state, parts = new Map(); // state: null, undefined (not given) or the object itself
    const create = button("Create", () => { fill(blank(t)); changed(e); });
    const drop = button("Set to null", () => { fill(null); changed(e); });

    function fill(v) {
      const next = new Map();
      if (v === null && !nullable) refuse("cannot be null");
      if (v !== null && v !== undefined) {
        if (!isObject(v) || Array.isArray(v)) refuse("must be an object");
        if (opening.some(x => isSame(x, v))) return fill(undefined);
        const given = new Map();
        for (const key of Object.keys(v)) {
          const f = t.f.find(f => f[0] === key) || t.f.find(f => f[0].toLowerCase() === key.toLowerCase());
          if (!f) refuse((t.n || "the record") + ' has no field "' + key + '"');
          given.set(f[0], v[key]);
        }
        const base = v instanceof t.model ? v : blank(t);
        opening.push(v, base);
        try {
          t.f.forEach(([name, , type], i) => {
            const ft = types[type], locked = t.w && !t.w[i];
            // A read-only property cannot be given, but the object or list in it can be filled
            if (locked && (ft.k !== "cls" || base[name] === null)) return;
            const c = control(ft, locked);
            within(name, () => c.fill(given.get(name) === undefined ? base[name] : given.get(name)));
            next.set(name, [c, ft]);
          });
        } finally { opening.length -= 2; }
      }
      parts = next;
      state = v === null || v === undefined ? v : true;
      if (state) e.replaceChildren(...[...parts].map(([name, [c, ft]]) => line(name, ft, c, memberDoc(t, name))), nullable ? drop : "");
      else e.replaceChildren(make("span", { className: "dim" }, state === null ? "null " : "Refers to an object above; not given. "), create);
    }

    return { e, wide: true, fill, read: () => {
      if (!state) return state;
      const r = {};
      for (const [name, [c]] of parts) {
        const v = within(name, c.read);
        if (v !== undefined) r[name] = v;
      }
      return r;
    } };
  }

  /// TArray, array[0..2], TList<T>...
  function listControl(t, fixed) {
    const e = make("div", { className: "group" }), rows = make("div"), item = part(t);
    const nullable = t.k === "cls" && !fixed, sized = t.k === "arr";
    let items = null;
    const create = button("Create", () => { fill([]); changed(e); });
    const drop = button("Set to null", () => { fill(null); changed(e); });
    const add = button("+ Add", () => {
      const c = control(item);
      c.fill(blank(item));
      items.push(c);
      append(c);
      changed(e);
      (c.main || c.e).focus();
    });

    function append(c) {
      const row = line("", item, c, "", sized ? "" : button("×", () => {
        items.splice(items.indexOf(c), 1);
        row.remove();
        number();
        changed(e);
      }, { className: "small remove" }));
      rows.append(row);
      number();
    }
    const number = () => [...rows.children].forEach((row, i) => {
      row.querySelector("label").firstChild.data = "[" + i + "]";
      const remove = row.querySelector(":scope > .remove");
      if (remove) remove.setAttribute("aria-label", "Remove [" + i + "]");
    });

    function fill(v) {
      if (v === null && !nullable) refuse("must be an array");
      let next = null;
      if (v !== null) {
        if (!Array.isArray(v)) refuse("must be an array");
        if (sized && v.length > t.c) refuse("must have at most " + t.c + " elements");
        const count = sized ? t.c : v.length;
        if (count > FORM_LIMIT) refuse(count + " elements are too many for the form, use JSON");
        next = Array.from({ length: count }, (_, i) => {
          const c = control(item);
          within("[" + i + "]", () => c.fill(i < v.length ? v[i] : blank(item)));
          return c;
        });
      }
      items = next;
      rows.replaceChildren();
      if (items) {
        items.forEach(append);
        e.replaceChildren(rows, sized ? "" : add, nullable ? drop : "");
      } else e.replaceChildren(make("span", { className: "dim" }, "null "), create);
    }

    return { e, wide: true, fill, read: () => items && items.map((c, i) => within("[" + i + "]", c.read)) };
  }

  const isGroup = t => t.k === "rec" || t.k === "arr" || t.k === "dyn" && !isBytesType(t) || t.k === "cls" && !t.stream;

  function control(t, fixed) {
    if (isBytesType(t)) return bytesControl(t);
    switch (t.k) {
      case "bool": return boolControl();
      case "enum": return enumControl(t);
      case "date": case "day": case "time": return dateControl(t);
      case "str": case "char": return textControl(t);
      case "rec": return objectControl(t);
      case "cls": return t.list ? listControl(t, fixed) : objectControl(t, fixed);
      case "dyn": case "arr": return listControl(t);
      default: return numberControl();
    }
  }

  /// Pascal name of the type; leads to its page if it has one
  function typeLink(t) {
    const text = about(t).pas, item = t.list || t.k === "dyn" || t.k === "arr" ? part(t) : t, key = typeKey(item);
    return key ? make("a", { href: "#" + encodeURIComponent(key) }, text) : text;
  }
  const typeKey = t => t && t.n && (t.k === "enum" ? "enums/" + t.n : t.k === "rec" && !t.copy || t.k === "cls" && !t.list && !t.stream ? "models/" + t.n : "");

  /// Bytes do not fit into the JSON text if they are too many
  function checkBytes(v) {
    if (isBytes(v)) { if (v.length > 1000) refuse(v.length + " bytes are too many for JSON, use the form"); }
    else if (Array.isArray(v)) v.forEach((x, i) => within("[" + i + "]", () => checkBytes(x)));
    else if (isObject(v)) for (const k of Object.keys(v)) within(k, () => checkBytes(v[k]));
  }

  /// A saved value without the members its type no longer has (the library was built again);
  /// their paths are added to gone
  function prune(v, t, path, gone) {
    if (!t || !isObject(v)) return v;
    if (Array.isArray(v)) return t.k === "dyn" || t.k === "arr" || t.list ? v.map((x, i) => prune(x, part(t), path + "[" + i + "]", gone)) : v;
    if (!t.f || t.list) return v;
    const r = {};
    for (const [k, x] of Object.entries(v)) {
      const f = t.f.find(f => f[0] === k) || t.f.find(f => f[0].toLowerCase() === k.toLowerCase());
      if (f) r[k] = prune(x, types[f[2]], path + "." + f[0], gone);
      else gone.push(path + "." + k);
    }
    return r;
  }

  /// A parameter: e, row, read(), save() for the browser's storage, restore(saved)
  function parameter(p, doc) {
    const t = types[p.t], c = control(t), hasDefault = p.d !== undefined;
    if (!isGroup(t)) {
      const isEmpty = v => hasDefault && (v === "" && t.k !== "str" && t.k !== "char" || v === null);
      const start = () => hasDefault && !["date", "day", "time"].includes(t.k) ? p.d
        : hasDefault ? undefined : t.k === "char" ? "" : blank(t);
      const read = () => { const v = within(p.n, c.read); return isEmpty(v) ? undefined : v; };
      c.fill(start());
      if (hasDefault && !["bool", "enum", "str", "char"].includes(t.k)) c.hint = "Empty: the default value";
      return { row: line(p.n, t, c, doc), read,
        // The browser does not give a file again
        save: () => isBytesType(t) ? undefined : { value: read() },
        restore: s => { try { c.fill(s.value); } catch { c.fill(start()); } } };
    }

    const text = make("textarea", { className: "json", spellcheck: false }), error = make("div", { className: "error", role: "alert" });
    text.setAttribute("aria-label", p.n + " as JSON");
    const body = make("div", {}, c.e);
    const parse = () => {
      try { return JSON.parse(text.value); } catch (err) { refuse("is not valid JSON: " + err.message); }
    };
    let mode = "Form";
    const modes = make("div", { className: "views" }, ...["Form", "JSON"].map(m => button(m, () => {
      if (m === mode) return;
      try {
        within(p.n, () => {
          if (m === "Form") return c.fill(parse());
          const v = c.read();
          checkBytes(v);
          text.value = json(v, t);
        });
      } catch (err) { return void (error.textContent = message(err)); }
      open(m);
      changed(body);
    }, { className: "" })));
    function open(m, note = "") {
      mode = m;
      body.replaceChildren(m === "Form" ? c.e : text);
      for (const b of modes.children) b.setAttribute("aria-pressed", b.textContent === m);
      error.textContent = note;
    }
    /// What the form cannot show is opened as JSON, with the reason
    function start(v) {
      try { within(p.n, () => c.fill(v)); open("Form"); } catch (err) {
        text.value = json(v, t);
        open("JSON", message(err));
      }
    }
    start(blank(t));
    // Bytes are not saved: they would fill the storage, and a file cannot be chosen again by the page
    const slim = (v, vt) => isBytes(v) ? vt.stream ? null : [] : Array.isArray(v) ? v.map(x => slim(x, part(vt)))
      : isObject(v) ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, slim(x, part(vt, k))])) : v;
    return {
      row: make("div", { className: "row wide" }, make("div", { className: "head" }, make("b", {}, p.n), make("small", {}, typeLink(t)), modes), doc ? make("div", { className: "hint" }, doc) : "", body, error),
      read: () => within(p.n, mode === "Form" ? c.read : parse),
      save: () => mode === "JSON" ? { text: text.value } : { value: slim(c.read(), t) },
      restore: s => {
        const gone = [];
        if (s.text === undefined) start(prune(s.value, t, p.n, gone));
        else {
          let v;
          try { v = JSON.parse(s.text); } catch { } // kept as it was typed
          v = prune(v, t, p.n, gone);
          text.value = gone.length ? json(v, t) : s.text;
          open("JSON");
        }
        if (gone.length) error.textContent = (error.textContent ? error.textContent + " " : "") +
          "Saved values that no longer exist were dropped: " + gone.join(", ");
      }
    };
  }

  // --- remembering what was entered ---
  const store = "wasmbuilder.test:" + location.pathname + ":";
  function remember(key, value) {
    try {
      if (value === undefined) localStorage.removeItem(store + key);
      else localStorage.setItem(store + key, JSON.stringify(value));
    } catch { } // the browser may refuse it: private window, full storage
  }
  function recall(key) {
    try { return JSON.parse(localStorage.getItem(store + key)); } catch { return null; }
  }

  // --- the call as JavaScript ---
  const isName = s => /^[\p{L}_$][\p{L}\p{N}_$]*$/u.test(s);
  const member = (owner, name) => owner + (isName(name) ? "." + name : "[" + JSON.stringify(name) + "]");

  function code(v, t, indent = "") {
    const inner = indent + "  ";
    if (isBytes(v)) return v.length > 1000 ? "await file.arrayBuffer()" : "new Uint8Array([" + v.join(", ") + "])";
    if (Array.isArray(v)) {
      const all = v.map(x => code(x, part(t), inner));
      return !v.some(isObject) ? "[" + all.join(", ") + "]" : "[\n" + inner + all.join(",\n" + inner) + "\n" + indent + "]";
    }
    if (isObject(v)) {
      const all = Object.entries(v).map(([k, x]) => (isName(k) ? k : JSON.stringify(k)) + ": " + code(x, part(t, k), inner));
      return all.length ? "{\n" + inner + all.join(",\n" + inner) + "\n" + indent + "}" : "{}";
    }
    if (t && (t.k === "i64" || t.k === "u64") && /^-?\d+$/.test(v)) return v + "n";
    if (t && t.k === "enum" && t.n) {
      const name = typeof v === "number" ? t.names[v] : v;
      if (name in t.v) return member(member("wasm.enums", t.n), name);
    }
    return v === undefined ? "undefined" : JSON.stringify(v);
  }

  function callCode(f, args) {
    while (args.length && args[args.length - 1] === undefined) args.pop();
    const list = args.map((v, i) => code(v, types[f.p[i].t]));
    const text = (f.r === undefined ? "" : "const result = ") + (f.async ? "await " : "") + member("wasm.methods", f.name) + "(" + list.join(", ") + ");";
    return (list.some(s => s.includes("await file.")) ? "// file: the File chosen on your page\n" : "") + text;
  }

  async function copyText(text) {
    try { await navigator.clipboard.writeText(text); return; } catch { }
    const e = make("textarea", { value: text });
    document.body.append(e);
    e.select();
    const ok = document.execCommand("copy");
    e.remove();
    if (!ok) throw new Error("the browser did not allow copying");
  }

  // --- the page of a method ---
  function methodPage(f, item) {
    const doc = comment(item.doc);
    const all = f.p.map(p => parameter(p, doc.params[p.n.toLowerCase()])), saved = recall(f.name);
    if (saved) f.p.forEach((p, i) => { if (saved[p.n]) all[i].restore(saved[p.n]); });
    const read = async () => {
      await settled();
      return all.map(x => x.read());
    };
    let timer;
    const save = () => {
      clearTimeout(timer);
      timer = undefined;
      const values = {};
      f.p.forEach((p, i) => { try { values[p.n] = all[i].save(); } catch { } }); // an unfinished date is not kept
      remember(f.name, values);
    };
    addEventListener("pagehide", () => { if (timer) save(); });

    const run = make("button", { className: "run", textContent: "Run" });
    const reset = make("button", { type: "button", textContent: "Reset", onclick: () => {
      clearTimeout(timer);
      timer = undefined;
      remember(f.name);
      pages.delete(f.name);
      show();
    } });
    const copy = make("button", { type: "button", textContent: "Copy as JavaScript", onclick: async () => {
      try {
        await copyText(callCode(f, await read()));
        copy.textContent = "Copied";
        setTimeout(() => { copy.textContent = "Copy as JavaScript"; }, 1500);
      } catch (err) { showError(err); }
    } });
    const time = make("span", { className: "dim" }), views = make("div", { className: "views" });
    const answer = make("div", { className: "answer" });
    const result = make("div", { className: "result", hidden: true },
      make("div", { className: "head" }, make("h2", {}, "Result"), time, views), answer);
    result.setAttribute("aria-live", "polite");

    function clean(text) {
      views.replaceChildren();
      answer.replaceChildren();
      time.textContent = text;
      result.hidden = false;
    }
    function showError(err, text = "") {
      clean(text);
      const name = err instanceof Error && err.name !== "Error" && !err.path ? err.name + ": " : "";
      answer.append(make("span", { className: "value error" }, name + message(err)));
    }
    function showAnswer(v) {
      const t = f.r === undefined ? undefined : types[f.r];
      const kinds = { Tree: () => branch(undefined, v, t, f.name, 0), JSON: () => make("pre", {}, cut(json(v, t))) };
      const pick = kind => {
        answer.replaceChildren(kinds[kind]());
        for (const b of views.children) b.setAttribute("aria-pressed", b.textContent === kind);
      };
      if (f.r === undefined) return answer.replaceChildren(make("span", { className: "dim" }, "Done (a procedure returns nothing)"));
      if (!isObject(v)) return answer.replaceChildren(simple(v, t, false, f.name));
      views.replaceChildren(...Object.keys(kinds).map(k => make("button", { type: "button", textContent: k, onclick: () => pick(k) })));
      pick("Tree");
    }

    const form = make("form", { noValidate: true, onsubmit: async e => {
      e.preventDefault();
      if (run.disabled) return;
      run.disabled = true;
      clean(f.async ? "waiting..." : "");
      let start;
      const took = () => start === undefined ? "" : (performance.now() - start).toFixed(1) + " ms";
      try {
        const args = await read();
        start = performance.now();
        const r = await wasm.methods[f.name](...args);
        time.textContent = took();
        showAnswer(r);
      } catch (err) {
        showError(err, took());
      } finally {
        run.disabled = false;
      }
    } });
    form.append(...all.map(x => x.row));
    if (!f.p.length) form.append(make("p", { className: "hint" }, "No parameters."));
    form.append(make("div", { className: "buttons" }, run, f.p.length ? reset : "", copy));
    for (const type of ["input", "change"])
      form.addEventListener(type, () => { clearTimeout(timer); timer = setTimeout(save, 300); });
    // Enter runs; a new line in text is Shift+Enter, in JSON Enter (Ctrl+Enter runs)
    form.addEventListener("keydown", e => {
      if (e.key !== "Enter" || e.isComposing || e.target.tagName !== "TEXTAREA") return;
      if (e.ctrlKey || e.metaKey || !e.shiftKey && !e.target.classList.contains("json")) {
        e.preventDefault();
        form.requestSubmit();
      }
    });
    return make("section", {}, make("h1", {}, f.name), make("pre", { className: "signature" }, item.pas),
      prose(doc.text), prose(doc.remarks, "prose dim"), doc.returns ? prose("Returns: " + doc.returns) : "",
      ...doc.raises.map(x => prose("Raises " + x)), form, result);
  }

  // --- the page of a model or an enum ---
  function table(heads, rows) {
    return make("div", { className: "table" }, make("table", {}, make("thead", {}, make("tr", {}, ...heads.map(h => make("th", {}, h)))),
      make("tbody", {}, ...rows.map(r => make("tr", {}, ...r.map(c => make("td", {}, ...[c].flat())))))));
  }

  /// Methods that take or return the type, also inside another type
  function usedBy(type) {
    const reaches = (t, seen) => {
      if (t === type) return true;
      if (!t || seen.has(t)) return false;
      seen.add(t);
      return t.f ? t.f.some(f => reaches(types[f[2]], seen)) : t.k === "dyn" || t.k === "arr" ? reaches(types[t.e], seen) : false;
    };
    const uses = info.exports.filter(f => f.p.some(p => reaches(types[p.t], new Set())) || f.r !== undefined && reaches(types[f.r], new Set()));
    return uses.length ? make("p", {}, make("b", {}, "Used by: "), ...uses.flatMap((f, i) =>
      [i ? ", " : "", make("a", { href: "#" + encodeURIComponent(f.name) }, f.name)])) : "";
  }

  function example(text) {
    const copy = make("button", { type: "button", className: "small", textContent: "Copy", onclick: async () => {
      try { await copyText(text); copy.textContent = "Copied"; } catch { copy.textContent = "Not allowed"; }
      setTimeout(() => { copy.textContent = "Copy"; }, 1500);
    } });
    return make("div", { className: "example" }, make("pre", {}, text), copy);
  }

  function typePage(t) {
    const { unit, pas } = about(t), doc = typeDoc(t), isEnum = t.k === "enum";
    const name = member(isEnum ? "wasm.enums" : "wasm.models", t.n);
    const kind = isEnum ? "enum" : t.k === "rec" ? "record" : t.intf ? "interface" : "class";
    const body = isEnum
      ? [example(member(name, Object.keys(t.v)[0]) + ";"),
        table(["Name", "Value", "Description"], Object.entries(t.v).map(([n, v]) => [make("b", {}, n), String(v), memberDoc(t, n)]))]
      : [t.k === "cls" && !t.make ? prose("JavaScript cannot create it: " + t.why, "hint") : example("const item = new " + name + "();"),
        table(["Name", "Type", "Description"], t.f.map(([n, , type], i) => [make("b", {}, n), typeLink(types[type]),
          [t.w && !t.w[i] ? make("span", { className: "dim" }, types[type].k === "cls" ? "Read-only, but its contents can be given. " : "Read-only. ") : "", memberDoc(t, n)]]))];
    return make("section", {}, make("h1", {}, t.n), make("p", { className: "dim" }, pas + " is " + (/^[aeiou]/.test(kind) ? "an " : "a ") + kind + " of unit " + unit + "."),
      prose(doc.text), prose(doc.remarks, "prose dim"), ...body, usedBy(t));
  }

  // --- the JavaScript functions that Pascal calls ---
  const CALL_LIMIT = 200;
  const noCalls = make("p", { className: "hint" }, "Nothing yet. JavaScript functions that Pascal calls, console messages and JavaScript errors are listed here.");
  const callList = make("div", { className: "rows" }, noCalls), callCount = make("span", { className: "dim" });
  const fold = button("Hide", () => { fold.textContent = calls.classList.toggle("closed") ? "Show" : "Hide"; }, { className: "" });
  const calls = make("div", { id: "console" }, make("div", { className: "head" }, make("h2", {}, "JavaScript console"), callCount,
    make("div", { className: "views" }, button("Clear", () => { total = 0; waiting = []; callList.replaceChildren(noCalls); callCount.textContent = ""; }, { className: "" }), fold)), callList);
  document.body.append(calls);
  let total = 0, waiting = [], drawing;

  /// Pascal may call thousands of times: they are drawn together, only the last ones
  function draw() {
    drawing = undefined;
    // Follows the last line, unless an older one is being read
    const follow = callList.scrollHeight - callList.scrollTop - callList.clientHeight < 40;
    if (waiting.length) noCalls.remove();
    for (const c of waiting) callList.append(c.row = make("div", { className: "call" }));
    waiting.forEach(c => c.draw());
    waiting = [];
    while (callList.children.length > CALL_LIMIT) callList.firstChild.remove();
    callCount.textContent = total > CALL_LIMIT ? total + ", the last " + CALL_LIMIT + " are shown" : total || "";
    if (follow) callList.scrollTop = callList.scrollHeight;
  }

  function logCall(f, i, args) {
    const call = { state: "", draw() {
      const below = [], inline = args.flatMap((v, n) => {
        const p = f.p[n], t = types[p.t], comma = n ? [", "] : [];
        if (typeof v === "function") return [...comma, passed(v, p, t)];
        if (!isObject(v)) return [...comma, simple(v, t, true, p.n)];
        below.push(branch(p.n, v, t, p.n, 1));
        return [...comma, make("span", { className: "dim" }, p.n)];
      });
      const end = [];
      if (call.state === "waiting") end.push(" \u2192 ", make("span", { className: "dim" }, "waiting..."));
      if (call.state === "error") end.push(" \u2192 ", make("span", { className: "error" }, message(call.value)));
      if (call.state === "done" && f.r !== undefined) {
        end.push(" \u2192 ");
        if (isObject(call.value)) below.push(branch("result", call.value, types[f.r], "result", 1));
        end.push(isObject(call.value) ? make("span", { className: "dim" }, "result") : simple(call.value, types[f.r], true, "result"));
      }
      call.row.replaceChildren(make("a", { href: "#js%2F" + i }, f.label), "(", ...inline, ")", ...end, ...below);
    }, set(state, value) {
      call.state = state;
      call.value = value;
      if (call.row) call.draw();
    } };
    return listed(call);
  }

  function listed(call) {
    total++;
    waiting.push(call);
    if (waiting.length > CALL_LIMIT) waiting.shift();
    drawing = drawing || setTimeout(draw, 30);
    return call;
  }

  /// A console message or an error of the page
  function logText(kind, values, isError) {
    const call = { draw() {
      const below = [], inline = values.flatMap(v => {
        const plain = isObject(v) && (Array.isArray(v) || [Object.prototype, null].includes(Object.getPrototypeOf(v)) || types.some(t => t.model && v instanceof t.model));
        if (plain) below.push(branch(undefined, v, undefined, "value", 1));
        return plain ? [] : [" ", isObject(v) || typeof v === "function" ? cut(v instanceof Error ? v.name + ": " + message(v) : String(v)) : simple(v, undefined, false, "value")];
      });
      call.row.classList.toggle("error", isError);
      call.row.replaceChildren(make("span", { className: "dim" }, kind), ...inline, ...below);
    } };
    listed(call);
  }

  let quiet = false; // Pascal's own call of console.log is already in the list
  for (const kind of ["log", "info", "warn", "error", "debug"]) {
    const old = console[kind];
    console[kind] = (...values) => {
      old.apply(console, values);
      if (!quiet) logText("console." + kind, values, kind === "error");
    };
  }
  addEventListener("error", e => logText("error", [e.error || e.message], true));
  addEventListener("unhandledrejection", e => logText("error", [e.reason], true));

  /// A Pascal function given to JavaScript, such as a click event: can be run by hand
  function passed(fn, p, t) {
    const note = make("span");
    const show = (text, className) => note.replaceChildren(" ", make("span", { className }, text));
    return make("span", {}, button("Run " + p.n, async () => {
      note.replaceChildren();
      try {
        const r = await fn(...t.p.map(x => blank(types[x.t])));
        show(t.r === undefined ? "done" : "= " + code(r, types[t.r]), "dim");
      } catch (err) { show(message(err), "error"); }
    }, { title: t.p.length ? "Runs the Pascal function with empty values" : "Runs the Pascal function", className: "small passed" }), note);
  }

  /// What happens when Pascal calls the function: f.label its name, f.settings() its choices
  info.imports.forEach((f, i) => {
    const path = f.n.split("."), last = path.pop();
    const owner = () => path.reduce((o, k) => o === undefined || o === null ? undefined : o[k], globalThis);
    const real = () => { const o = owner(); return o === undefined || o === null ? undefined : o[last]; };
    const exists = typeof real() === "function", key = "js:" + f.n + ":" + api.imports[i].pas;
    const REAL = "Call the real function", ERROR = "Raise an error", ANSWER = f.r === undefined ? "Do nothing" : "Give this answer";
    const callReal = args => {
      const before = quiet;
      quiet = true;
      try { return real().apply(owner(), args); } finally { quiet = before; }
    };
    let made;

    f.label = f.n;
    f.settings = () => {
      if (made) return made;
      const mode = make("select", {}, ...(exists ? [REAL] : []).concat(ANSWER, ERROR).map(n => new Option(n)));
      const text = make("input", { type: "text", value: "Test error" });
      const delay = make("input", { type: "number", min: 0, step: 100, value: 0 });
      const answer = f.r === undefined ? null : parameter({ n: "Answer", t: f.r, ...types[f.r].k === "char" ? { d: " " } : {} });
      const rows = [
        line("When called", null, { e: mode, hint: exists ? "" : "This function is not in the test page: it belongs to your own page." }),
        answer && answer.row, line("Message", null, { e: text }), f.async && line("Wait (ms)", null, { e: delay })].filter(Boolean);
      const update = () => {
        if (answer) answer.row.hidden = mode.value !== ANSWER;
        text.closest(".row").hidden = mode.value !== ERROR;
        if (f.async) delay.closest(".row").hidden = mode.value === REAL;
      };
      const saved = recall(key);
      if (saved) {
        if ([...mode.options].some(o => o.value === saved.mode)) mode.value = saved.mode;
        text.value = saved.text;
        delay.value = saved.delay;
        if (answer && saved.answer) answer.restore(saved.answer);
      }
      const form = make("form", { noValidate: true, onsubmit: e => e.preventDefault() }, ...rows);
      for (const type of ["input", "change"]) form.addEventListener(type, () => {
        update();
        let value;
        try { value = answer && answer.save(); } catch { } // an unfinished date is not kept
        remember(key, { mode: mode.value, text: text.value, delay: delay.value, answer: value });
      });
      update();
      const give = () => {
        if (mode.value === ERROR) throw new Error(text.value);
        return answer ? answer.read() : undefined;
      };
      return made = { form, call: args => mode.value === REAL ? callReal(args) : !f.async ? give()
        : new Promise(done => setTimeout(done, Math.max(0, delay.valueAsNumber || 0))).then(settled).then(give) };
    };

    // Given under a name of its own: the page and the library may use the real one too
    let holder = globalThis["$test" + i] = {};
    for (const k of path) holder = holder[k] = {};
    holder[last] = (...args) => {
      const entry = logCall(f, i, args);
      try {
        const r = f.settings().call(args);
        if (f.async) {
          entry.set("waiting");
          Promise.resolve(r).then(v => entry.set("done", v), err => entry.set("error", err));
        } else entry.set("done", r);
        return r;
      } catch (err) {
        entry.set("error", err);
        throw err;
      }
    };
    f.n = "$test" + i + "." + f.n;
  });

  function importPage(f, item) {
    const doc = comment(item.doc);
    return make("section", {}, make("h1", {}, f.label), make("pre", { className: "signature" }, item.pas),
      prose(doc.text), prose(doc.remarks, "prose dim"), make("p", { className: "hint" }, "A JavaScript function that Pascal calls" + (f.async ? " and waits for" : "") + "."),
      f.settings().form);
  }

  // Before anything else is built: the time belongs to the library alone
  await wasm.ready();
  const loaded = performance.now() - performance.getEntriesByName("wasm-start")[0].startTime;
  status.className = "ready";
  status.replaceChildren("Ready", make("span", { className: "dim", title: "Decoding, compiling and starting the .wasm embedded in this page" },
    " \u00b7 loaded in " + loaded.toFixed(1) + " ms"));

  // --- the tree ---
  const pages = new Map(); // what was entered stays while another method is open
  const entries = new Map(); // address -> { link, page() }
  const units = new Map();

  function entry(group, key, name, tip, page, note = "") {
    if (!units.has(group)) units.set(group, make("details", { open: true }, make("summary", {}, group.trim())));
    const link = make("a", { href: "#" + encodeURIComponent(key), title: tip }, make("span", {}, name), note ? make("small", {}, note) : "");
    entries.set(key, { link, page });
    units.get(group).append(link);
  }
  info.exports.forEach((f, i) => {
    const item = api.methods[i];
    entry(item.unit, f.name, f.name, comment(item.doc).text, () => methodPage(f, item), f.async ? "async" : "");
  });
  info.imports.forEach((f, i) => {
    const item = api.imports[i];
    entry("JavaScript ", "js/" + i, f.label, comment(item.doc).text, () => importPage(f, item), f.async ? "async" : "");
  });
  // The space keeps them apart from a unit that is named Models
  for (const [group, isEnum] of [["Models ", false], ["Enums ", true]])
    for (const t of types) {
      const key = typeKey(t);
      if (key && (t.k === "enum") === isEnum && !entries.has(key)) entry(group, key, t.n, typeDoc(t).text, () => typePage(t));
    }
  $("tree").append(...units.values());
  const nothing = make("p", { className: "hint", hidden: true }, "Nothing found.");
  $("tree").append(nothing);

  const found = () => [...entries.values()].map(x => x.link).filter(a => a.style.display !== "none");
  $("search").oninput = () => {
    const text = $("search").value.trim().toLocaleLowerCase();
    for (const [unit, node] of units) {
      const all = unit.toLocaleLowerCase().includes(text);
      let any = false;
      for (const a of node.querySelectorAll("a")) {
        const ok = all || a.firstChild.textContent.toLocaleLowerCase().includes(text);
        a.style.display = ok ? "" : "none";
        any = any || ok;
      }
      node.style.display = any ? "" : "none";
      if (text && any) node.open = true;
    }
    nothing.hidden = found().length > 0;
  };
  $("search").onkeydown = e => {
    if (e.key === "Enter" && found().length) location.hash = found()[0].hash;
  };

  function show() {
    let name = "";
    try { name = decodeURIComponent(location.hash.slice(1)); } catch { }
    const key = [name, recall("$last"), [...entries.keys()][0]].find(k => entries.has(k)), { link, page } = entries.get(key);
    for (const x of entries.values()) x.link.toggleAttribute("aria-current", x.link === link);
    if (!pages.has(key)) pages.set(key, page());
    main.replaceChildren(pages.get(key));
    main.scrollTop = 0;
    remember("$last", key);
    link.scrollIntoView({ block: "nearest" });
  }

  if (info.locale) {
    const select = $("language").querySelector("select");
    const tags = [wasm.locale, "en-US", "en-GB", "tr-TR", "de-DE", "fr-FR", "es-ES", "it-IT", "pt-BR", "ru-RU", "ar-SA", "ja-JP", "zh-CN"];
    select.append(...[...new Set(tags)].map(t => new Option(t)));
    select.onchange = () => { try { wasm.locale = select.value; } catch (err) { fail(err); } };
    $("language").hidden = false;
  }
  if (info.exports.length) {
    addEventListener("hashchange", show);
    show();
  } else main.append(make("p", {}, "No function is exported. Write [JSExport] above a function to see it here."));
})().catch(err => {
  const status = document.getElementById("status");
  status.className = "error";
  status.textContent = "Error: " + err.message;
});
</script>
</body>
</html>

''';

implementation

end.
