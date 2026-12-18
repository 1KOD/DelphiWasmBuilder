unit WC.Web;

{ .wasm dosyasının yanına yükleyici .js ve deneme sayfasını yazar.
  Yükleyici, Pascal türleriyle JavaScript değerleri arasında çeviri yapar:
    string <-> metin, Currency <-> sayı, Boolean <-> true/false,
    TDateTime ve TDate <-> Date (boş tarih null), TTime <-> "14:30:00",
    Int64 <-> BigInt, record <-> nesne, TArray ve array <-> dizi,
    TBytes ve TStream <-> Uint8Array.
  Pascal fonksiyonu (TProc gibi) JavaScript'e fonksiyon olarak gider }

interface

/// Info: TCodeGen.WebInfo'nun ürettiği tür ve fonksiyon listesi (JSON)
/// Api: fonksiyonların birimi ve Pascal tanımı (TCodeGen.ApiInfo); yalnızca deneme sayfasına girer
/// Embed: .wasm, .js dosyasının içine de yazılır
procedure WriteWebFiles(const WasmFile, Info, Api: string; MakeJs, Embed, MakeTestPage: Boolean);

function JsonText(const S: string): string;

implementation

uses
  System.SysUtils, System.StrUtils, System.IOUtils, System.NetEncoding, WC.TestPage;

const
  // Yalnızca FormatSettings kullanan kütüphanenin .js dosyasına girer (%LOCALE%)
  LOCALE_TEMPLATE =
'''
  // Currency of each region
  const CURRENCY = "AED:AE AFN:AF ALL:AL AMD:AM ANG:CW,SX AOA:AO ARS:AR AUD:AU,CC,CX,KI,NF,NR,TV AWG:AW AZN:AZ BAM:BA BBD:BB " +
    "BDT:BD BGN:BG BHD:BH BIF:BI BMD:BM BND:BN BOB:BO BRL:BR BSD:BS BTN:BT BWP:BW BYN:BY BZD:BZ CAD:CA CDF:CD " +
    "CHF:CH,LI CLP:CL CNY:CN COP:CO CRC:CR CUP:CU CVE:CV CZK:CZ DJF:DJ DKK:DK,FO,GL DOP:DO DZD:DZ EGP:EG ERN:ER " +
    "ETB:ET " +
    "EUR:AD,AT,AX,BE,BL,CY,DE,EE,ES,FI,FR,GF,GP,GR,HR,IE,IT,LT,LU,LV,MC,ME,MF,MQ,MT,NL,PM,PT,RE,SI,SK,SM,VA,XK,YT " +
    "FJD:FJ FKP:FK GBP:GB,GG,IM,JE GEL:GE GHS:GH GIP:GI GMD:GM GNF:GN GTQ:GT GYD:GY HKD:HK HNL:HN HTG:HT HUF:HU " +
    "IDR:ID ILS:IL,PS INR:IN IQD:IQ IRR:IR ISK:IS JMD:JM JOD:JO JPY:JP KES:KE KGS:KG KHR:KH KMF:KM KPW:KP KRW:KR " +
    "KWD:KW KYD:KY KZT:KZ LAK:LA LBP:LB LKR:LK LRD:LR LYD:LY MAD:MA MDL:MD MGA:MG MKD:MK MMK:MM MNT:MN MOP:MO " +
    "MRU:MR MUR:MU MVR:MV MWK:MW MXN:MX MYR:MY MZN:MZ NAD:NA NGN:NG NIO:NI NOK:NO,SJ NPR:NP NZD:CK,NU,NZ,PN,TK " +
    "OMR:OM PAB:PA PEN:PE PGK:PG PHP:PH PKR:PK PLN:PL PYG:PY QAR:QA RON:RO RSD:RS RUB:RU RWF:RW SAR:SA SBD:SB " +
    "SCR:SC SDG:SD SEK:SE SGD:SG SHP:SH SLE:SL SOS:SO SRD:SR SSP:SS STN:ST SYP:SY SZL:SZ THB:TH TJS:TJ TMT:TM " +
    "TND:TN TOP:TO TRY:TR TTD:TT TWD:TW TZS:TZ UAH:UA UGX:UG " +
    "USD:AS,BQ,EC,FM,GU,IO,MH,MP,PR,PW,SV,TC,TL,UM,US,VG,VI,ZW UYU:UY UZS:UZ VES:VE VND:VN VUV:VU WST:WS " +
    "XAF:CF,CG,CM,GA,GQ,TD XCD:029,AG,AI,DM,GD,KN,LC,MS,VC XDR:001,150,419 XOF:BF,BJ,CI,GW,ML,NE,SN,TG XPF:NC,PF,WF " +
    "YER:YE ZAR:LS,ZA ZMW:ZM";

  /// FormatSettings of a language, taken from the browser's own language data.
  /// The order is the one WasmUnpackLocale (lib\System.SysUtils.wasm.pas) reads
  function localeText(name) {
    const full = new Intl.Locale(name).maximize(), region = full.region;
    const tag = name + (new Intl.Locale(name).region ? "" : "-" + region);
    const num = (v, o) => new Intl.NumberFormat(tag, { numberingSystem: "latn", ...o }).formatToParts(v);
    const date = (d, o) => new Intl.DateTimeFormat(tag, { numberingSystem: "latn", calendar: "gregory", ...o }).formatToParts(d);
    const part = (parts, type, other) => (parts.find(p => p.type === type) || { value: other }).value;
    const space = s => s.replace(/[\u200e\u200f\u061c]/g, "").replace(/[\u00a0\u202f]/g, " ");
    const months = m => Array.from({ length: 12 }, (_, i) => date(new Date(2023, i, 1), { month: m }).map(p => p.value).join(""));
    const days = w => Array.from({ length: 7 }, (_, i) => part(date(new Date(2023, 0, 1 + i), { weekday: w }), "weekday", ""));

    const code = CURRENCY.split(" ").find(s => s.slice(4).split(",").includes(region));
    const money = { style: "currency", currency: code ? code.slice(0, 3) : "XXX", currencyDisplay: "narrowSymbol" };
    const digits = new Intl.NumberFormat(tag, money).resolvedOptions().maximumFractionDigits;
    // "$1", "1 $" ...: $ currency, 1 number, - sign
    const shape = v => {
      const s = num(v, money).map(p => p.type === "currency" ? "$" : p.type === "minusSign" ? "-" : p.type === "literal" ? space(p.value)
        : p.type === "integer" ? "1" : "").join("").trim();
      return s.replace(/1+/, "1").replace(/ +/g, " ");
    };
    const format = Math.max(["$1", "1$", "$ 1", "1 $"].indexOf(shape(1)), 0);
    const negative = tag === "en-US" ? 0 : ["($1)", "-$1", "$-1", "$1-", "(1$)", "-1$", "1-$", "1$-", "-1 $", "-$ 1", "1 $-", "$ 1-", "$ -1", "1- $", "($ 1)", "(1 $)"].indexOf(shape(-1));

    const probe = new Date(2003, 1, 1, 3, 4, 5); // one digit everywhere: "01" means dd
    const longMonth = part(date(probe, { month: "long", day: "numeric" }), "month", "");
    let dateSep = "", timeSep = "";
    const pattern = (o, long) => {
      const parts = date(probe, o), half = parts.some(p => p.type === "dayPeriod");
      return parts.map((p, i) => {
        const two = p.value.length > 1;
        switch (p.type) {
          case "year": return "yyyy";
          case "month": return /^\d/.test(p.value) ? two ? "mm" : "m" : long || p.value === longMonth ? "mmmm" : "mmm";
          case "day": return two ? "dd" : "d";
          case "weekday": return "dddd";
          case "hour": return two ? "hh" : "h";
          case "minute": return "nn";
          case "second": return "ss";
          case "dayPeriod": return "AMPM";
          case "literal": {
            const s = space(p.value);
            if (i === parts.length - 1 && !s.trim()) return "";
            if (o.timeStyle) {
              if (!timeSep && s.trim() && /^\D$/.test(s.trim())) timeSep = s.trim();
              return s.trim() && s.trim() === timeSep ? ":" : s.trim() ? "'" + s + "'" : s;
            }
            if (!long && !dateSep) dateSep = s.trim()[0] || " ";
            // Delphi writes the separator of the short date as "/" in the pattern
            return s.split("").map(c => c === dateSep && c !== " " ? "/" : c).join("").replace(/[^\s,./\-]+/g, t => "'" + t + "'");
          }
          default: return "";
        }
      }).join("").trim();
    };
    const shortDate = pattern({ dateStyle: "short" }), longDate = pattern({ dateStyle: "full" }, true);
    const period = h => part(date(new Date(2003, 1, 1, h), { hour: "numeric", hour12: true }), "dayPeriod", h < 12 ? "AM" : "PM");
    const shortTime = pattern({ timeStyle: "short" }), longTime = pattern({ timeStyle: "medium" });
    const decimal = part(num(1.5), "decimal", "."), group = part(num(1234567), "group", ",");
    return [part(num(1, money), "currency", "\u00a4"), format, negative < 0 ? [1, 5, 9, 8][format] : negative, digits,
      decimal, group, decimal === "," ? ";" : ",", dateSep, timeSep || ":", shortDate, longDate, shortTime, longTime, period(3), period(15),
      ...months("short"), ...months("long"), ...days("short"), ...days("long")].join("\u0001");
  }

  /// Empty for the language of the computer that compiled the library: the wasm already has it
  const formatsOf = name => {
    const l = new Intl.Locale(name).maximize();
    return l.language + "-" + l.region === info.locale ? "" : localeText(name);
  };

''';

  JS_TEMPLATE =
'''
// Generated by WasmBuilder. Do not edit: it is rewritten by every build.
//
// Usage:
//   <script src="%FILE%.wasm.js"></script>
//   wasm.ready(() => {
//     wasm.methods.MyFunction(1, "text");
//     const item = new wasm.models.TMyRecord();
//     item.Kind = wasm.enums.TMyEnum.First;
//   });
//   const answer = await wasm.methods.MyAsyncFunction(); // if it waits for JavaScript
//   wasm.locale = "tr-TR"; // optional: formats of another language than the browser's
(function (global) {
  "use strict";

  const info = %INFO%;
  const T = info.types;
  const embedded = %EMBED%; // base64 of the .wasm if it is embedded in this file
  const base = global.document && document.currentScript ? document.currentScript.src
    : global.location ? location.href : undefined;

  const NUM = {
    i8: [1, "Int8", -128, 127], u8: [1, "Uint8", 0, 255],
    i16: [2, "Int16", -32768, 32767], u16: [2, "Uint16", 0, 65535],
    i32: [4, "Int32", -2147483648, 2147483647], u32: [4, "Uint32", 0, 4294967295],
    f32: [4, "Float32"], f64: [8, "Float64"]
  };
  const ROOM = { b: 8 };
  const BYTE = { k: "num", w: "u8" };
  /// TBytes is a Uint8Array in JavaScript
  const isByte = t => t.k === "num" && t.w === "u8";
  const CUR_MAX = 922337203685477.5807;

  const isModel = v => typeof v.constructor === "function" && global.wasm.models[v.constructor.name] === v.constructor;
  const tag = v => Object.prototype.toString.call(v).slice(8, -1);
  const isBlob = v => tag(v) === "Blob" || tag(v) === "File";
  /// View of the bytes of a Uint8Array, ArrayBuffer, DataView or Buffer; undefined for anything else
  const asBytes = v => /^(Uint8Array|Uint8ClampedArray|DataView)$/.test(tag(v)) ? new Uint8Array(v.buffer, v.byteOffset, v.byteLength)
    : /^(Shared)?ArrayBuffer$/.test(tag(v)) ? new Uint8Array(v) : undefined;
  const isDate = v => Object.prototype.toString.call(v) === "[object Date]";
  const show = v => isDate(v) ? (isNaN(v) ? "an invalid Date" : v.toISOString()) : typeof v === "string" ? '"' + v + '"' : typeof v === "bigint" ? v + "n"
    : v !== null && typeof v === "object" ? (Array.isArray(v) ? v.length + " element array"
      : isBlob(v) ? "a " + tag(v) + " (read it first: await file.arrayBuffer())" : asBytes(v) ? asBytes(v).length + " bytes" : isModel(v) ? "wasm.models." + v.constructor.name : "object") : String(v);
  const fail = (at, want, v) => { throw new TypeError(at + " must be " + want + ", but got " + show(v)); };

  function toNumber(v, at) {
    if (typeof v === "string" && v.trim() !== "") v = Number(v);
    if (typeof v === "bigint") v = Number(v);
    if (typeof v !== "number" || Number.isNaN(v)) fail(at, "a number", arguments[0]);
    return v;
  }

  // Dates are the local date and time of the browser: 14:30 in JavaScript is 14:30 in Pascal.
  // Pascal counts days from 12/30/1899; 0 is its empty date, which is null here.
  const DAY = 86400000, DAY0 = Date.UTC(1899, 11, 30);

  // Half to even, like Delphi
  const round = v => { const r = Math.round(v); return r - v === 0.5 && r % 2 !== 0 ? r - 1 : r; };

  const timeOf = d => ((d.getHours() * 60 + d.getMinutes()) * 60 + d.getSeconds()) * 1000 + d.getMilliseconds();

  /// Local date and time from parts; undefined if there is no such date
  function makeDate(y, m, d, ms) {
    const r = new Date(2000, 0, 1);
    r.setFullYear(y, m - 1, d);
    if (r.getFullYear() !== y || r.getMonth() !== m - 1 || r.getDate() !== d) return;
    r.setHours(0, 0, 0, ms);
    return r;
  }

  /// "14:30", "14:30:15" or "14:30:15.250" as milliseconds
  function parseTime(s) {
    const m = /^(\d{1,2}):(\d{2})(?::(\d{2})(?:\.(\d{1,3})\d*)?)?$/.exec(s);
    if (m && m[1] < 24 && m[2] < 60 && (m[3] || 0) < 60)
      return ((+m[1] * 60 + +m[2]) * 60 + +(m[3] || 0)) * 1000 + +(m[4] || "").padEnd(3, "0");
  }

  /// "2026-12-31" and "2026-12-31T14:30" are local; with Z or +03:00 at the end it is that exact moment
  function parseDate(s) {
    const m = /^(\d{4})-(\d{2})-(\d{2})(?:[T ]([\d:.]+))?(Z|[+-]\d{2}:?\d{2})?$/.exec(s);
    const ms = m && (m[4] === undefined ? 0 : parseTime(m[4]));
    if (!m || ms === undefined) return;
    const local = makeDate(+m[1], +m[2], +m[3], ms);
    return local && m[5] ? new Date(s.replace(" ", "T")) : local;
  }

  function encodeDate(t, v, at) {
    if (v === null) return 0;
    const d = isDate(v) ? v : typeof v === "string" ? parseDate(v) : undefined;
    const y = d ? d.getFullYear() : NaN;
    if (!(y >= 1 && y <= 9999)) fail(at, "a Date between the years 1 and 9999, or null", v);
    const days = new Date(0).setUTCFullYear(y, d.getMonth(), d.getDate()) - DAY0;
    if (t.k === "day") return days / DAY;
    return (days < 0 ? days - timeOf(d) : days + timeOf(d)) / DAY;
  }

  function decodeDate(t, v) {
    if (v === 0) return null;
    const ms = round(v * DAY), u = new Date(DAY0 + Math.trunc(ms / DAY) * DAY);
    const r = new Date(2000, 0, 1);
    r.setFullYear(u.getUTCFullYear(), u.getUTCMonth(), u.getUTCDate());
    r.setHours(0, 0, 0, t.k === "day" ? 0 : Math.abs(ms) % DAY);
    return r;
  }

  function encodeTime(v, at) {
    const ms = isDate(v) ? timeOf(v) : typeof v === "string" ? parseTime(v) : undefined;
    if (!(ms >= 0)) fail(at, 'a time such as "14:30:00"', v);
    return ms / DAY;
  }

  function decodeTime(v) {
    const ms = Math.abs(round(v * DAY)) % DAY;
    const s = new Date(ms).toISOString().slice(11, 23);
    return ms % 1000 ? s : s.slice(0, 8);
  }

  // Values stored directly in memory: from JavaScript to wasm and back
  function encode(t, v, at) {
    switch (t.k) {
      case "num": {
        const n = NUM[t.w], x = toNumber(v, at);
        if (n.length > 2 && !(Number.isInteger(x) && x >= n[2] && x <= n[3]))
          fail(at, "an integer between " + n[2] + " and " + n[3], v);
        return x;
      }
      case "bool":
        if (typeof v !== "boolean" && v !== 0 && v !== 1) fail(at, "true or false", v);
        return v ? 1 : 0;
      case "char":
        if (typeof v !== "string" || v.length !== 1 || t.s === 1 && v.charCodeAt(0) > 255) fail(at, "a single character", v);
        return v.charCodeAt(0);
      case "enum": {
        let x = typeof v === "string" ? t.names.findIndex(n => n.toLowerCase() === v.toLowerCase()) : v;
        if (!Number.isInteger(x) || x < t.lo || x > t.hi)
          fail(at, "one of " + t.names.slice(t.lo, t.hi + 1).join(", ") + " (or its ordinal)", v);
        return x;
      }
      case "i64": case "u64": {
        if (typeof v === "string" && /^\s*[-+]?\d+\s*$/.test(v)) v = BigInt(v);
        if (typeof v === "number" && Number.isSafeInteger(v)) v = BigInt(v);
        if (typeof v !== "bigint" || (t.k === "i64" ? BigInt.asIntN(64, v) : BigInt.asUintN(64, v)) !== v)
          fail(at, "a 64-bit integer", v);
        return v;
      }
      case "cur": {
        const x = toNumber(v, at);
        if (!(Math.abs(x) <= CUR_MAX)) fail(at, "within the range of Currency", v);
        return BigInt(round(x * 10000));
      }
      case "date": case "day": return encodeDate(t, v, at);
      case "time": return encodeTime(v, at);
    }
  }

  function decode(t, v) {
    switch (t.k) {
      case "num": return t.w === "u32" ? v >>> 0 : v;
      case "bool": return v !== 0;
      case "char": return String.fromCharCode(v);
      case "cur": return Number(v) / 10000;
      case "u64": return BigInt.asUintN(64, v);
      case "date": case "day": return decodeDate(t, v);
      case "time": return decodeTime(v);
      default: return v;
    }
  }

  // x: the exports of the wasm module
  /// Does the value contain a Pascal object (class or interface)?
  function hasObject(t, seen = new Set()) {
    if (!t || seen.has(t)) return false;
    seen.add(t);
    return t.k === "cls" || (t.k === "dyn" || t.k === "arr") && hasObject(T[t.e], seen)
      || t.k === "rec" && t.f.some(f => hasObject(T[f[2]], seen));
  }

  function bridge(x) {
    let view = new DataView(x.memory.buffer);
    const mem = () => view.buffer === x.memory.buffer ? view : (view = new DataView(x.memory.buffer));

    function newString(v, at) {
      if (typeof v !== "string") fail(at, "a string", v);
      if (v === "") return 0;
      const p = x.$strNew(v.length);
      const a = new Uint16Array(x.memory.buffer, p, v.length);
      for (let i = 0; i < a.length; i++) a[i] = v.charCodeAt(i);
      return p;
    }

    function readString(p) {
      if (p === 0) return "";
      const a = new Uint16Array(x.memory.buffer, p, mem().getInt32(p - 4, true));
      let s = "";
      for (let i = 0; i < a.length; i += 8192) s += String.fromCharCode.apply(null, a.subarray(i, i + 8192));
      return s;
    }

    // store(address): called before filling, so it can be released even after an error
    function newArray(t, v, at, store) {
      const bytes = isByte(T[t.e]) && asBytes(v);
      if (bytes) {
        const p = x.$arrNew(t.i, t.s, bytes.length);
        store(p);
        new Uint8Array(x.memory.buffer, p, bytes.length).set(bytes);
        return;
      }
      if (v === null || typeof v !== "object" || typeof v.length !== "number") fail(at, "an array", v);
      const p = x.$arrNew(t.i, t.s, v.length);
      store(p);
      for (let i = 0; i < v.length; i++) write(T[t.e], p + i * t.s, v[i], at + "[" + i + "]");
    }

    // The target must be zero-filled
    function write(t, p, v, at) {
      switch (t.k) {
        case "str": { const s = newString(v, at); return mem().setUint32(p, s, true); }
        case "dyn": return newArray(t, v, at, a => mem().setUint32(p, a, true));
        case "cls": { const o = newObject(t, v, at); return mem().setUint32(p, o, true); }
        case "rec": {
          if (v === null || typeof v !== "object" || Array.isArray(v) || isModel(v) && v.constructor !== t.model)
            fail(at, t.n ? "a wasm.models." + t.n : "an object", v);
          if (t.rec !== undefined) return fillRecord(t, p, v, at);
          for (const key of Object.keys(v)) {
            const f = field(t, key);
            if (!f) throw new TypeError(at + ": " + noField(t, key).message);
            if (v[key] !== undefined) write(T[f[2]], p + f[1], v[key], at + "." + key);
          }
          return;
        }
        case "arr":
          if (v === null || typeof v !== "object" || typeof v.length !== "number" || v.length > t.c)
            fail(at, "an array of at most " + t.c + " elements", v);
          for (let i = 0; i < v.length; i++) write(T[t.e], p + i * t.s, v[i], at + "[" + i + "]");
          return;
        case "num": return mem()["set" + NUM[t.w][1]](p, encode(t, v, at), true);
        case "i64": case "cur": return mem().setBigInt64(p, encode(t, v, at), true);
        case "u64": return mem().setBigUint64(p, encode(t, v, at), true);
        case "date": case "day": case "time": return mem().setFloat64(p, encode(t, v, at), true);
        default:
          return mem()[t.s === 1 ? "setUint8" : t.s === 2 ? "setUint16" : "setUint32"](p, encode(t, v, at), true);
      }
    }

    function read(t, p) {
      switch (t.k) {
        case "str": return readString(mem().getUint32(p, true));
        case "dyn": return readArray(t, mem().getUint32(p, true));
        case "cls": return readObject(t, mem().getUint32(p, true));
        case "rec": {
          if (t.rec !== undefined) return withRoom(T[t.rec], r => {
            x.$table.get(t.get)(p, r);
            const o = Object.create(t.model.prototype);
            for (const f of t.f) o[f[0]] = read(T[f[2]], r + f[1]);
            return o;
          });
          const r = Object.create(t.model.prototype);
          for (const f of t.f) r[f[0]] = read(T[f[2]], p + f[1]);
          return r;
        }
        case "arr": return Array.from({ length: t.c }, (_, i) => read(T[t.e], p + i * t.s));
        case "num": return mem()["get" + NUM[t.w][1]](p, true);
        case "i64": case "cur": return decode(t, mem().getBigInt64(p, true));
        case "u64": return mem().getBigUint64(p, true);
        case "date": case "day": case "time": return decode(t, mem().getFloat64(p, true));
        default: return decode(t, mem()[t.s === 1 ? "getUint8" : t.s === 2 ? "getUint16" : "getUint32"](p, true));
      }
    }

    function readArray(t, p) {
      if (isByte(T[t.e])) return p === 0 ? new Uint8Array(0) : new Uint8Array(x.memory.buffer, p, mem().getInt32(p - 4, true)).slice();
      if (p === 0) return [];
      return Array.from({ length: mem().getInt32(p - 4, true) }, (_, i) => read(T[t.e], p + i * t.s));
    }

    // Temporary room for a record; clean receives how to release it
    function room(t, clean) {
      const p = x.$alloc(t.b);
      new Uint8Array(x.memory.buffer, p, t.b).fill(0);
      clean.push(() => { if (t.i) x.$finalize(p, t.i); x.$free(p); });
      return p;
    }

    // --- classes and interfaces: copied property by property ---
    // Objects of the call that is running: seen (Pascal object -> its copy), given (JavaScript
    // object -> its Pascal object), made (created here, released after the call)
    let call = null;
    const newCall = () => ({ seen: new Map(), given: new Map(), made: [], mark: x.$serial() });
    // Stamp written in front of an object when it is created, 0 after it is freed
    const stamp = p => mem().getInt32(p - 4, true);
    const ALIVE = 0x40000000;
    /// Was the object created by this call? A waiting call runs in several spans
    const created = s => call.spans ? call.spans.some(([from, to]) => s >= from && s < to) : s >= call.mark;

    function withRoom(t, work) {
      const clean = [], p = room(t, clean);
      try { return work(p); } finally { clean[0](); }
    }

    function readObject(t, p) {
      if (p === 0) return null;
      const key = t.n + p, old = call.seen.get(key);
      if (old) return old;
      if (!t.intf && stamp(p) < ALIVE)
        throw new Error("Pascal gave an object that was already freed (" + t.n + "). An object created by the called function is freed " +
          "after it is copied to JavaScript; if Pascal keeps it, write [JSExport(Wasm.Objects.Keep)]");
      if (t.stream) {
        const bytes = readStream(t, p);
        call.seen.set(key, bytes);
        return bytes;
      }
      const rec = T[t.rec];
      return withRoom(rec, r => {
        const o = t.list ? [] : Object.create(t.model.prototype);
        call.seen.set(key, o);
        x.$table.get(t.get)(p, r);
        if (t.list) for (const v of read(T[rec.f[0][2]], r)) o.push(v);
        else for (const f of rec.f) o[f[0]] = read(T[f[2]], r + f[1]);
        return o;
      });
    }

    // --- TStream: its bytes are copied in pieces, through a small room ---
    const PIECE = 1 << 20;

    function readStream(t, p) {
      const get = x.$table.get(t.get), all = new Uint8Array(get(p, 0, 0, 0));
      if (all.length) withRoom({ b: Math.min(all.length, PIECE) }, r => {
        for (let i = 0; i < all.length; i += PIECE) {
          const n = Math.min(all.length - i, PIECE);
          get(p, r, n, i);
          all.set(new Uint8Array(x.memory.buffer, r, n), i);
        }
      });
      return all;
    }

    /// Pascal receives the stream at its beginning
    function fillStream(t, p, v, at) {
      const set = x.$table.get(t.set), all = streamBytes(v, at);
      set(p, 0, all.length);
      if (all.length) withRoom({ b: Math.min(all.length, PIECE) }, r => {
        for (let i = 0; i < all.length; i += PIECE) {
          const part = all.subarray(i, i + PIECE);
          new Uint8Array(x.memory.buffer, r, part.length).set(part);
          set(p, r, part.length);
        }
        set(p, 0, -1);
      });
    }

    function streamBytes(v, at) {
      const bytes = asBytes(v);
      if (bytes) return bytes;
      if (!Array.isArray(v)) fail(at, "bytes (a Uint8Array, an ArrayBuffer or an array of numbers), or null", v);
      return Uint8Array.from(v, (b, i) => encode(BYTE, b, at + "[" + i + "]"));
    }

    function newObject(t, v, at) {
      if (v === null) return 0;
      checkObject(t, v, at);
      const old = call.given.get(v);
      if (old && old.t === t) return t.intf ? x.$intfAddRef(old.p) : old.p;
      if (!t.make) throw new TypeError(at + " cannot be created: " + t.why);
      const p = x.$table.get(t.make)();
      if (!t.intf) call.made.push([p, stamp(p)]);
      if (!t.stream) call.given.set(v, { t, p }); // the same bytes given twice are two streams, each with its own position
      try { fillObject(t, p, v, at); } catch (e) { if (t.intf) x.$intfRelease(p); throw e; }
      return p;
    }

    function checkObject(t, v, at) {
      if (t.stream) return; // fillStream checks it
      if (t.list) {
        if (!Array.isArray(v)) fail(at, "an array, or null", v);
      } else if (typeof v !== "object" || Array.isArray(v) || isModel(v) && v.constructor !== t.model)
        fail(at, "a wasm.models." + t.n + ", or null", v);
    }

    /// Only the properties the JavaScript object has are assigned
    function fillObject(t, p, v, at) {
      if (t.stream) return fillStream(t, p, v, at);
      const rec = T[t.rec], set = t.set && x.$table.get(t.set);
      const values = new Map();
      if (t.list) values.set(0, v);
      else for (const key of Object.keys(v)) {
        const f = field(rec, key);
        if (!f) throw new TypeError(at + ": " + noField(t, key).message);
        if (v[key] !== undefined) values.set(rec.f.indexOf(f), v[key]);
      }
      const inner = [...values.keys()].some(i => T[rec.f[i][2]].k === "cls");
      const work = now => withRoom(rec, r => {
        for (let i = 0; i < rec.f.length; i++) {
          if (!values.has(i)) continue;
          const f = rec.f[i], ft = T[f[2]], value = values.get(i), name = t.list ? at : at + "." + f[0];
          // An object the constructor already created is filled, not replaced
          const child = ft.k === "cls" && value !== null ? mem().getUint32(now + f[1], true) : 0;
          if (child && !call.given.has(value)) {
            checkObject(ft, value, name);
            if (!ft.stream) call.given.set(value, { t: ft, p: child });
            fillObject(ft, child, value, name);
          } else if (t.w[i]) {
            write(ft, r + f[1], value, name);
            set(p, r, i);
          }
        }
      });
      if (inner) withRoom(rec, now => { x.$table.get(t.get)(p, now); work(now); });
      else work(0);
    }

    /// A record with properties (or private fields) is filled like an object: only the given
    /// properties, through their setters, in the order Pascal declares them. The target is zero-filled
    function fillRecord(t, p, v, at) {
      const values = new Map();
      for (const key of Object.keys(v)) {
        const f = field(t, key);
        if (!f) throw new TypeError(at + ": " + noField(t, key).message);
        if (v[key] !== undefined) values.set(t.f.indexOf(f), v[key]);
      }
      const set = t.set && x.$table.get(t.set);
      withRoom(T[t.rec], r => {
        for (let i = 0; i < t.f.length; i++)
          if (values.has(i) && t.w[i]) {
            write(T[t.f[i][2]], r + t.f[i][1], values.get(i), at + "." + t.f[i][0]);
            set(p, r, i);
          }
      });
    }

    /// Pascal objects in a result that the caller owns: the object itself and the elements of
    /// arrays, lists and records, but not the objects in the properties of another object
    function owned(t, p, list) {
      switch (t.k) {
        case "cls": {
          const o = mem().getUint32(p, true);
          if (!o || t.intf || list.some(i => i[0] === o)) return;
          if (created(stamp(o))) list.push([o, stamp(o)]);
          if (t.list && hasObject(T[t.rec])) withRoom(T[t.rec], r => { x.$table.get(t.get)(o, r); owned(T[t.rec], r, list); });
          return;
        }
        case "rec":
          if (t.rec !== undefined) withRoom(T[t.rec], r => { x.$table.get(t.get)(p, r); owned(T[t.rec], r, list); });
          else for (const f of t.f) owned(T[f[2]], p + f[1], list);
          return;
        case "arr": for (let i = 0; i < t.c; i++) owned(T[t.e], p + i * t.s, list); return;
        case "dyn": {
          const a = mem().getUint32(p, true);
          if (a) for (let i = 0, n = mem().getInt32(a - 4, true); i < n; i++) owned(T[t.e], a + i * t.s, list);
        }
      }
    }

    /// An object already freed by another one (its owner) is recognized by its stamp
    function free(list) {
      x.$serial();
      for (const [p, s] of list) if (stamp(p) === s) x.$destroy(p);
    }

    // new wasm.models.Name(): the values given by the Pascal constructor
    function fresh(t) {
      const before = call, stack = x.$stack.value;
      if (t.k === "rec" && !hasObject(t)) // the getters of an empty record; no objects to follow
        try { return withRoom(t, r => read(t, r)); } catch (e) { throw translate(e, stack, { name: "new wasm.models." + t.n }); }
      call = newCall();
      let p = 0;
      try {
        if (t.k === "rec") return { ...withRoom(t, r => read(t, r)) }; // the getters of an empty record
        p = x.$table.get(t.make)();
        if (!t.intf) call.made.push([p, stamp(p)]);
        return { ...readObject(t, p) };
      } catch (e) {
        throw translate(e, stack, { name: "new wasm.models." + t.n });
      } finally {
        if (t.intf && p) x.$intfRelease(p);
        free(call.made);
        call = before;
      }
    }

    const isDay = t => t.k === "date" || t.k === "day" || t.k === "time";
    const isBlock = t => t.k === "rec" || t.k === "arr";

    function param(t, v, at, clean) {
      if (t.k === "str") {
        const p = newString(v, at);
        clean.push(() => x.$strRelease(p));
        return p;
      }
      if (t.k === "dyn") {
        let p;
        newArray(t, v, at, a => { p = a; clean.push(() => x.$arrRelease(p, t.i)); });
        return p;
      }
      if (t.k === "cls") {
        const p = newObject(t, v, at);
        if (t.intf) clean.push(() => x.$intfRelease(p));
        return p;
      }
      if (isBlock(t)) {
        const p = room(t, clean);
        write(t, p, v, at);
        return p;
      }
      return encode(t, v, at);
    }

    // Exception not caught in Pascal: name of the Error is its class, message its text
    const pascalError = (e, name) => errorOf(e.getArg(x.$exception, 0), name, e);

    function errorOf(object, name, cause) {
      const e = cause && { cause };
      if (!x.$errorText) return new Error("a Pascal exception was raised in " + name, e);
      const p = x.$errorText(object);
      const s = readString(p), n = s.indexOf("\n");
      x.$strRelease(p);
      const err = new Error(s.slice(n + 1), e);
      err.name = s.slice(0, n);
      return err;
    }

    // Lets Pascal catch the error of a JavaScript function with "except"
    function toPascal(e) {
      if (!x.$newError || e instanceof WebAssembly.RuntimeError || e instanceof RangeError) return e;
      return new WebAssembly.Exception(x.$exception, [newError(e)]);
    }

    function newError(e) {
      const p = newString(e instanceof Error ? e.message : String(e), "error");
      const obj = x.$newError(p);
      x.$strRelease(p);
      return obj;
    }

    // Stack position while JavaScript runs: restored after an error. It only changes
    // inside JavaScript called by Pascal (callback), so it is not read on every call
    let top = x.$stack.value;

    /// Makes an error coming out of the function readable
    function translate(e, stack, f) {
      x.$stack.value = stack;
      if (x.$exception && e instanceof WebAssembly.Exception && e.is(x.$exception)) return pascalError(e, f.name);
      if (e instanceof RangeError && /stack/.test(e.message))
        return new Error(f.name + " stopped: the call stack limit was exceeded (infinite recursion?)", { cause: e });
      if (!(e instanceof WebAssembly.RuntimeError)) return e;
      const why = /divide by zero|division by zero/.test(e.message) ? "division by zero"
        : /out of bounds/.test(e.message) ? "invalid memory address (nil pointer or array bound)"
        : /null function|table index/.test(e.message) ? "an empty function variable was called"
        : /unrepresentable|overflow/.test(e.message) ? "the number does not fit in the target type"
        : "invalid value or an error raised by Pascal";
      return new Error(f.name + " stopped: " + why, { cause: e });
    }

    /// Function with only numbers in and out: may be called millions of times per second.
    /// Unusual values are left to slow.
    /// With one or two parameters the count is not checked, for speed: a missing one is
    /// undefined and goes to slow, extra ones are ignored as usual in JavaScript.
    function wrapNumbers(f, raw, slow) {
      const all = f.p.map(p => NUM[T[p.t].w]);
      const lo = all.map(n => n.length > 2 ? n[2] : -Infinity);
      const hi = all.map(n => n.length > 2 ? n[3] : Infinity);
      const whole = all.map(n => n.length > 2);
      const unsigned = f.r !== undefined && T[f.r].w === "u32";
      const ok = (v, i) => typeof v === "number" && v >= lo[i] && v <= hi[i] && (!whole[i] || Math.floor(v) === v);
      // Most common types: checked in place, without the arrays (NaN is not equal to itself)
      const real = !whole.includes(true), int = all.every(n => n === NUM.i32);
      const out = r => unsigned ? r >>> 0 : r;
      switch (f.p.length) {
        case 0: return (...a) => {
          if (a.length) return slow(...a);
          try { return out(raw()); } catch (e) { throw translate(e, top, f); }
        };
        case 1:
          if (real) return function (a) {
            if (typeof a !== "number" || a !== a) return slow(a);
            try { return out(raw(a)); } catch (e) { throw translate(e, top, f); }
          };
          if (int) return function (a) {
            if (typeof a !== "number" || (a | 0) !== a) return slow(a);
            try { return out(raw(a)); } catch (e) { throw translate(e, top, f); }
          };
          return function (a) {
            if (!ok(a, 0)) return slow(a);
            try { return out(raw(a)); } catch (e) { throw translate(e, top, f); }
          };
        case 2:
          if (real) return function (a, b) {
            if (typeof a !== "number" || a !== a || typeof b !== "number" || b !== b) return slow(a, b);
            try { return out(raw(a, b)); } catch (e) { throw translate(e, top, f); }
          };
          if (int) return function (a, b) {
            if (typeof a !== "number" || (a | 0) !== a || typeof b !== "number" || (b | 0) !== b) return slow(a, b);
            try { return out(raw(a, b)); } catch (e) { throw translate(e, top, f); }
          };
          return function (a, b) {
            if (!ok(a, 0) || !ok(b, 1)) return slow(a, b);
            try { return out(raw(a, b)); } catch (e) { throw translate(e, top, f); }
          };
        default: return (...a) => {
          if (a.length !== all.length || !a.every(ok)) return slow(...a);
          try { return out(raw(...a)); } catch (e) { throw translate(e, top, f); }
        };
      }
    }

    /// The JavaScript side of an exported function
    function wrap(f) {
      if (f.async) return wrapAsync(f, x[f.name]);
      const slow = wrapAny(f);
      const plain = t => t === undefined || T[t].k === "num";
      return plain(f.r) && f.p.every(p => plain(p.t)) ? wrapNumbers(f, x[f.name], slow) : slow;
    }

    /// loose: extra parameters are ignored (as with browser events)
    function checkCount(f, args, loose) {
      if (!loose && args.length > f.p.length)
        throw new TypeError(f.name + "(" + names(f) + ") takes " + f.p.length + " parameters, but " + args.length + " given");
    }

    const names = f => f.p.map(p => p.n).join(", ");

    const params = (f, args, clean) => f.p.map((p, i) => {
      let v = args[i];
      if (v === undefined) {
        if (!("d" in p)) throw new TypeError(f.name + "(" + names(f) + "): " + p.n + " is missing");
        v = p.d;
        if (isDay(T[p.t])) return v; // written as a number by the compiler
      }
      return param(T[p.t], v, f.name + ": " + p.n, clean);
    });

    // --- functions that wait for JavaScript (Wasm.Method.Async) ---
    // Every function that waits keeps its state in a block of wasm memory:
    // 8 finished, 12 its exception, 24 its result. The promise settles when the outermost
    // one is finished. Several calls may be waiting at the same time.
    const DONE = 8, EXC = 12, RESULT = 24;
    let job = null; // the call that is running

    /// work gives the block of the function, or 0 if it is still waiting
    function run(next, work) {
      const beforeJob = job, beforeCall = call, stack = x.$stack.value;
      job = next;
      call = next.call;
      const from = call && x.$serial();
      try {
        const block = work();
        if (call) call.spans.push([from, x.$serial()]);
        if (block && mem().getInt32(block + DONE, true)) finish(next, block);
      } catch (e) {
        next.reject(translate(e, stack, next.f));
        release(next, []);
      } finally {
        job = beforeJob;
        call = beforeCall;
      }
    }

    function release(next, drop) {
      if (call && !next.f.keep) free(drop.concat(call.made));
      for (const c of next.clean.splice(0)) c();
    }

    function finish(next, block) {
      const { f, result } = next, p = block + RESULT, drop = [];
      const exc = mem().getUint32(block + EXC, true);
      let value, error;
      if (exc) error = errorOf(exc, f.name);
      else if (result) {
        if (call && !f.keep) owned(result, p, drop);
        try { value = read(result, p); } catch (e) { error = e; }
        const handle = mem().getUint32(p, true);
        if (result.k === "str") x.$strRelease(handle);
        else if (result.k === "dyn") x.$arrRelease(handle, result.i);
        else if (result.k === "cls" && result.intf) x.$intfRelease(handle);
        else if (isBlock(result) && result.i) x.$finalize(p, result.i);
      }
      x.$free(block);
      release(next, drop);
      if (error) next.reject(error); else next.resolve(value);
    }

    /// The JavaScript side of a function that waits: it gives a promise
    function wrapAsync(f, raw, loose = false, hold = undefined) {
      const result = f.r === undefined ? undefined : T[f.r];
      const objects = hasObject(result) || f.p.some(p => hasObject(T[p.t]));
      return (...args) => new Promise((resolve, reject) => {
        checkCount(f, args, loose);
        const next = { f, result, resolve, reject, clean: [], call: objects ? { ...newCall(), spans: [] } : null };
        run(next, () => {
          if (hold) hold(next.clean);
          return raw(...params(f, args, next.clean));
        });
      });
    }

    /// [JSImport('name', Wasm.Method.Async)]: the result goes into the block given by Pascal
    function callbackAsync(f, js) {
      const result = f.r === undefined ? undefined : T[f.r];
      const objects = hasObject(result) || f.p.some(p => hasObject(T[p.t]));
      const failed = (block, e) => {
        if (!x.$newError) throw e;
        mem().setUint32(block + EXC, newError(e), true);
        mem().setUint32(block + DONE, 1, true);
      };
      const done = (block, v) => {
        const before = call;
        if (objects) call = newCall(); // the result belongs to Pascal
        try {
          if (result) write(result, block + RESULT, v, "the result of " + f.n);
          mem().setUint32(block + DONE, 1, true);
        } catch (e) { failed(block, e); } finally { call = before; }
      };
      return function (...raw) {
        const block = raw[f.p.length], mine = job, beforeCall = call, before = top;
        let r;
        top = x.$stack.value;
        try {
          if (objects) call = newCall();
          const args = jsParams(f, raw);
          call = beforeCall;
          r = js(...args);
        } catch (e) { return failed(block, e); } finally { top = before; call = beforeCall; }
        if (r === null || r === undefined || typeof r.then !== "function") return done(block, r);
        // Always later, so Pascal is already waiting
        Promise.resolve(r).then(
          v => run(mine, () => { done(block, v); return x.$asyncResume(block); }),
          e => run(mine, () => { failed(block, e); return x.$asyncResume(block); }));
      };
    }

    function wrapAny(f, raw = x[f.name], loose = false) {
      const result = f.r === undefined ? undefined : T[f.r];
      const objects = hasObject(result) || f.p.some(p => hasObject(T[p.t]));
      return function (...args) {
        checkCount(f, args, loose);
        const clean = [];
        const stack = x.$stack.value;
        const before = call, drop = [];
        if (objects) call = newCall();
        try {
          const a = params(f, args, clean);
          if (!result) { raw(...a); return; }
          if (isBlock(result)) {
            const p = room(result, clean);
            raw(...a, p);
            if (objects && !f.keep) owned(result, p, drop);
            return read(result, p);
          }
          const r = raw(...a);
          if (objects && !f.keep && hasObject(result)) {
            const p = room(ROOM, []); // the same walk needs the result in memory
            mem().setUint32(p, r, true);
            try { owned(result, p, drop); } finally { x.$free(p); }
          }
          if (result.k === "cls") {
            if (result.intf) clean.push(() => x.$intfRelease(r));
            return readObject(result, r);
          }
          if (result.k === "str") { clean.push(() => x.$strRelease(r)); return readString(r); }
          if (result.k === "dyn") { clean.push(() => x.$arrRelease(r, result.i)); return readArray(result, r); }
          return decode(result, r);
        } catch (e) {
          throw translate(e, stack, f);
        } finally {
          try {
            if (objects && !f.keep) free(drop.concat(call.made));
          } catch (e) {
            throw translate(e, stack, f);
          } finally {
            call = before;
            for (const c of clean) c();
          }
        }
      };
    }

    // Pascal functions given to JavaScript. The same value is always the same function, so
    // removeEventListener works too. Once JavaScript drops it, the Pascal side is released.
    const fns = new Map();
    const gone = new FinalizationRegistry(({ key, ref, p }) => {
      const w = fns.get(key);
      if (w && !w.deref()) fns.delete(key);
      if (ref) x.$refRelease(p);
    });

    function readFunction(t, p, name) {
      if (p === 0) return null;
      const key = T.indexOf(t) + ":" + p, old = fns.get(key), live = old && old.deref();
      if (live) return live;
      // A negative number means that the function waits for JavaScript
      const index = t.ref ? mem().getInt32(p, true) : p, code = x.$table.get(Math.abs(index));
      let raw = code;
      if (t.ref) {
        x.$refAdd(p);
        const data = mem().getInt32(p + 4, true);
        raw = (...a) => code(data, ...a);
      }
      const f = { name, p: t.p, r: t.r };
      const fn = index > 0 ? wrapAny(f, raw, true)
        : wrapAsync(f, raw, true, t.ref && (clean => { x.$refAdd(p); clean.push(() => x.$refRelease(p)); }));
      fns.set(key, new WeakRef(fn));
      gone.register(fn, { key, ref: t.ref, p });
      return fn;
    }

    const jsParams = (f, raw) => f.p.map((p, i) => {
      const t = T[p.t], v = raw[i];
      return p.ref ? v : t.k === "str" ? readString(v) : t.k === "dyn" ? readArray(t, v)
        : t.k === "cls" ? readObject(t, v)
        : t.k === "fn" ? readFunction(t, v, f.n + ": " + p.n)
        : isBlock(t) ? read(t, v) : decode(t, v);
    });

    /// JavaScript function called by Pascal: [JSImport] or "external"
    function callback(f, js) {
      if (f.async) return callbackAsync(f, js);
      const result = f.r === undefined ? undefined : T[f.r];
      const objects = hasObject(result) || f.p.some(p => hasObject(T[p.t]));
      const run = function (...raw) {
        const args = jsParams(f, raw);
        let r;
        const before = top;
        top = x.$stack.value;
        try { r = js(...args); } catch (e) { throw toPascal(e); } finally { top = before; }
        if (!result) return;
        const at = "the result of " + f.n;
        if (result.k === "str") return newString(r, at);
        if (result.k === "dyn") { let p; newArray(result, r, at, a => p = a); return p; }
        if (result.k === "cls") return newObject(result, r, at); // now it belongs to Pascal
        if (isBlock(result)) return write(result, raw[f.p.length], r, at);
        return encode(result, r, at);
      };
      if (!objects) return run;
      return function (...raw) {
        const before = call;
        call = newCall();
        try { return run(...raw); } finally { call = before; }
      };
    }

    return { wrap, callback, readString, newString, fresh };
  }

  /// Dotted name such as "console.log": [owner, function]
  function find(path) {
    const parts = path.split("."), last = parts.pop();
    let o = global;
    for (const p of parts) o = o === undefined || o === null ? undefined : o[p];
    return [o, o === undefined || o === null ? undefined : o[last]];
  }

  // A function of the page is looked up when called: it may be defined after this file
  const globalFunction = path => (...a) => {
    const [owner, fn] = find(path);
    if (typeof fn !== "function") throw new TypeError("there is no JavaScript function named " + path);
    return fn.apply(owner, a);
  };

  function createApp() {
    const jobs = []; // one for each library on the page
    const locales = []; // told when wasm.locale changes
    const browser = global.navigator && navigator.language || new Intl.NumberFormat().resolvedOptions().locale;
    let left = 0, locale = browser;
    const all = async () => { for (let n = -1; n !== jobs.length;) { n = jobs.length; await Promise.all(jobs); } };
    return Object.defineProperties({
      methods: {}, models: {}, enums: {},
      /// ready(callback) runs the callback once everything is loaded, at once if it already is.
      /// It also returns a promise: await wasm.ready()
      ready: callback => { const p = all(); return typeof callback === "function" ? p.then(() => callback(global.wasm)) : p; }
    }, {
      loaded: { enumerable: true, get: () => left === 0 },
      /// Language of dates, numbers and month names in Pascal; null: the browser's language
      locale: { enumerable: true, get: () => locale, set: v => {
        let tag;
        try { tag = v === null || v === undefined ? browser : Intl.DateTimeFormat.supportedLocalesOf(String(v))[0]; } catch { }
        if (!tag) throw new RangeError('wasm.locale must be a language such as "tr-TR", but got ' + JSON.stringify(v));
        locale = tag;
        for (const f of locales) f();
      } },
      $locales: { value: locales },
      $libraries: { value: {} },
      $add: { value: job => { left++; jobs.push(job().then(() => { left--; })); } }
    });
  }

  const app = global.wasm = global.wasm || createApp();
  if (!app.$libraries) throw new Error("the global name \"wasm\" is already used by another script");

  app.$libraries[%NAME%] = { info };

%LOCALE%  /// Two libraries may share a unit: the same model or enum is kept once
  function share(kind, name, value, shape) {
    const old = Object.hasOwn(app[kind], name) && app[kind][name];
    if (!old) return app[kind][name] = value;
    if (JSON.stringify(shape(old)) === JSON.stringify(shape(value))) return old;
    throw new Error("wasm." + kind + "." + name + " is defined differently by two libraries");
  }

  /// The value Pascal gives to a variable that was never assigned
  function empty(t) {
    switch (t.k) {
      case "str": return "";
      case "bool": return false;
      case "char": return "\0";
      case "enum": return Math.max(t.lo, 0);
      case "i64": case "u64": return 0n;
      case "date": case "day": return null;
      case "time": return "00:00:00";
      case "dyn": return isByte(T[t.e]) ? new Uint8Array(0) : [];
      case "arr": return Array.from({ length: t.c }, () => empty(T[t.e]));
      case "rec": return new t.model();
      case "cls": return t.list ? [] : null;
      default: return 0;
    }
  }

  const field = (t, key) => t.f.find(f => f[0] === key) || t.f.find(f => f[0].toLowerCase() === key.toLowerCase());
  const noField = (t, key) => new TypeError((t.n || "the record") + ' has no field "' + key + '". Fields: ' + t.f.map(f => f[0]).join(", "));

  let link;

  /// Record, class or interface as a JavaScript class: new wasm.models.Name() or
  /// new wasm.models.Name({ Field: value })
  const makeModel = t => ({ [t.n]: class {
    constructor(values) {
      for (const f of t.f) this[f[0]] = empty(T[f[2]]);
      if ((t.make || t.k === "rec" && t.rec !== undefined) && link) Object.assign(this, link.fresh(t));
      for (const key of Object.keys(values || {})) {
        const f = field(t, key);
        if (!f) throw noField(t, key);
        this[f[0]] = values[key];
      }
    }
  } })[t.n];

  // Classes and records with properties are copied through a record of their properties (rec)
  for (const t of T)
    if (t.k === "cls" && !t.stream || t.k === "rec" && t.rec !== undefined) {
      const rec = T[t.rec];
      rec.f.forEach((f, i) => f[0] = t.names[i]);
      t.f = rec.f;
      rec.copy = true;
    }
  for (const t of T) {
    if (t.k === "enum" && t.n) share("enums", t.n, Object.freeze(t.v), v => v);
    if (t.k === "rec" && !t.copy || t.k === "cls" && !t.list && !t.stream) {
      t.model = makeModel(t);
      Object.defineProperty(t.model, "$fields", { value: t.f.map(f => f[0]) });
      if (t.n) t.model = share("models", t.n, t.model, m => m.$fields);
    }
  }

  // Until the file is loaded the methods exist, but tell that it is too early
  const call = info.exports.map(({ name }) => () => {
    throw new Error("wasm.methods." + name + " was called before the .wasm file was loaded; call it inside wasm.ready(() => { ... })");
  });
  const methods = info.methods(call);
  for (const { name } of info.exports) {
    if (Object.hasOwn(app.methods, name))
      throw new Error("wasm.methods." + name + " is already defined; is the same file included twice?");
    app.methods[name] = methods[name];
  }

  async function download() {
    // Do not use an old cached file after a new build
    const url = new URL(%WASMURL%, base);
    const response = await fetch(url, { cache: "no-cache" }).catch(e => {
      throw url.protocol === "file:"
        ? new Error("The browser does not download .wasm files for a page opened by double-click; embed the .wasm in the .js file in WASM Settings, or open the page from a web server (such as http://localhost)", { cause: e })
        : e;
    });
    if (!response.ok) throw new Error("could not download the wasm file: HTTP " + response.status);
    return response.arrayBuffer();
  }

  app.$add(async () => {
    const source = embedded ? Uint8Array.from(atob(embedded), c => c.charCodeAt(0)) : await download();
    // Pascal may call functions of the page while it starts
    if (global.document && document.readyState === "loading")
      await new Promise(done => document.addEventListener("DOMContentLoaded", done, { once: true }));
    // Needed by the library itself: local time, milliseconds since 1970; tick never goes back
    const env = { wasmbuilder: { now: () => { const t = Date.now(); return t - new Date(t).getTimezoneOffset() * 60000; },
      tz: (t) => -new Date(t).getTimezoneOffset(), tick: () => performance.now() } };
    // TFormatSettings.Create(name); as in Delphi, an unknown name gives the current language
    if (info.locale) env.wasmbuilder.locale = p => {
      let tag;
      try { tag = Intl.DateTimeFormat.supportedLocalesOf(link.readString(p))[0]; } catch { }
      return link.newString(formatsOf(tag || app.locale));
    };
    for (const f of info.imports) {
      let call;
      (env[f.m] = env[f.m] || {})[f.w] = (...a) => (call = call || link.callback(f, globalFunction(f.n)))(...a);
    }
    const { instance } = await WebAssembly.instantiate(source, env);
    const x = instance.exports;
    link = bridge(x);
    app.$libraries[%NAME%].memory = x.memory;
    info.exports.forEach((f, i) => { call[i] = link.wrap(f); });
    if (x.$setLocale) {
      const apply = () => {
        const a = link.newString(new Intl.Locale(app.locale).language), b = link.newString(formatsOf(app.locale));
        x.$setLocale(a, b);
        x.$strRelease(a);
        x.$strRelease(b);
      };
      apply();
      app.$locales.push(apply);
    }
    if (x._initialize) x._initialize();
    // After the ready callbacks: they may define the functions
    setTimeout(() => {
      const missing = info.imports.map(f => f.n).filter(n => typeof find(n)[1] !== "function");
      if (missing.length) console.warn("Pascal expects JavaScript functions that do not exist (yet): " + missing.join(", "));
    });
  });
})(globalThis);

''';

function JsonText(const S: string): string;
var
  C: Char;
begin
  Result := '"';
  for C in S do
    case C of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      // "</script>" sayfayı bölmesin
      #0..#31, '<', #$2028, #$2029, #$D800..#$DFFF: Result := Result + '\u' + IntToHex(Ord(C), 4);
    else
      Result := Result + C;
    end;
  Result := Result + '"';
end;

procedure SaveUtf8(const FileName, Text: string);
begin
  // BOM'suz UTF-8
  TFile.WriteAllBytes(FileName, TEncoding.UTF8.GetBytes(Text));
end;

/// İstenmeyen dosyanın eski kopyası kalmasın; yalnızca bizim ürettiğimiz silinir
procedure DeleteGenerated(const FileName: string);
var
  Text: string;
begin
  if not TFile.Exists(FileName) then
    Exit;
  Text := TFile.ReadAllText(FileName, TEncoding.UTF8);
  if Text.Contains('Generated by WasmBuilder') or Text.Contains('WasmBuilder[') then // ikincisi eski sürüm
    TFile.Delete(FileName);
end;

procedure WriteWebFiles(const WasmFile, Info, Api: string; MakeJs, Embed, MakeTestPage: Boolean);
var
  BaseName, Loader, Text, Data, JsFile: string;
  Encoder: TBase64Encoding;
begin
  BaseName := TPath.GetFileNameWithoutExtension(WasmFile);
  Encoder := TBase64Encoding.Create(0); // satır bölmeden
  try
    Data := Encoder.EncodeBytesToString(TFile.ReadAllBytes(WasmFile));
  finally
    Encoder.Free;
  end;
  Loader := JS_TEMPLATE
    .Replace('%FILE%', BaseName)
    .Replace('%NAME%', JsonText(BaseName))
    .Replace('%WASMURL%', JsonText(BaseName + '.wasm'))
    .Replace('%LOCALE%', IfThen(Info.Contains(sLineBreak + '    locale: '), LOCALE_TEMPLATE))
    .Replace('%INFO%', Info);
  JsFile := TPath.ChangeExtension(WasmFile, '.wasm.js');
  if MakeJs then
    SaveUtf8(JsFile, Loader.Replace('%EMBED%', IfThen(Embed, JsonText(Data), 'null')))
  else
    DeleteGenerated(JsFile);
  // Eski sürümün adı
  DeleteGenerated(TPath.ChangeExtension(WasmFile, '.js'));
  if not MakeTestPage then
  begin
    DeleteGenerated(TPath.ChangeExtension(WasmFile, '.test.html'));
    Exit;
  end;

  Text := HTML_TEMPLATE
    .Replace('%TITLE%', TNetEncoding.HTML.Encode(BaseName))
    .Replace('%NAME%', JsonText(BaseName))
    // Kullanıcının metninde %LOADER% gibi bir ad geçerse yerine bir şey konmasın
    .Replace('%API%', Api.Replace('%', '\u0025'))
    // Sayfa .js dosyasına bağlı kalmasın diye yükleyici içine gömülür
    .Replace('%LOADER%', Loader.Replace('%EMBED%', JsonText(Data)).Replace('</', '<\/'));
  SaveUtf8(TPath.ChangeExtension(WasmFile, '.test.html'), Text);
end;

end.
