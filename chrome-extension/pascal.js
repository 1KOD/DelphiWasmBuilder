// Duraklamış Pascal kodundaki değişkenleri okur. Yerlerini ve türlerini derleyici
// kaynak haritasının "x_wasmbuilder" alanına yazar (src\WC.DebugInfo.pas); bellek
// düzeni lib\System.pas'takiyle aynıdır.
"use strict";
if (typeof module !== "undefined") Object.assign(globalThis, require("./wasm.js")); // Chrome'da devtools.html yükler

const IDENT = "[\\p{L}_][\\p{L}\\p{N}_]*";
// Scope listesinden gelen adlar görünmeyen bir işaret taşır: orada hangi değişkenin
// istendiği bellidir, imlecin altındaki adda ise değildir (bkz. candidates)
const LOCAL = "\u200b", GLOBAL = "\u200c";
const MAX_TEXT = 10000, PAGE = 100;

const lower = s => s.toLowerCase();

/// Kaynak haritası: [dosyadaki yer, kaynak, satır, sütun]
function readMappings(text) {
  const digits = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  const marks = [], at = [0, 0, 0, 0];
  for (const group of text.split(",")) {
    let field = 0, value = 0, shift = 0;
    for (const c of group) {
      const d = digits.indexOf(c);
      value |= (d & 31) << shift;
      shift += 5;
      if (d & 32) continue;
      at[field++] += value & 1 ? -(value >> 1) : value >> 1;
      value = shift = 0;
    }
    marks.push([...at]);
  }
  return marks;
}

/// Ad doğru ama değeri yok: nedeni imlecin altında da gösterilir (başka hatada kutu açılmaz)
class NoValue extends Error {}

/// Haritanın yalnızca Delphi kütüphanesini gösteren hali: DevTools adımlarken oraları
/// haritaya bakarak atlar. Kullanıcının kodu haritasız görünür
function libraryMap(map, marks) {
  const DIGITS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  const library = new Set(map.ignoreList ?? map.x_google_ignoreList ?? []), parts = [];
  let last = 0, inside;
  for (const [at, file] of marks) {
    if (library.has(file) === inside) continue;
    inside = library.has(file);
    let n = (at - last) * 2, text = "";
    do { const digit = n % 32; n = (n - digit) / 32; text += DIGITS[n ? digit + 32 : digit]; } while (n);
    parts.push(inside ? text + "AAA" : text);
    last = at;
  }
  const sources = map.sources.filter((_, i) => library.has(i)).slice(0, 1);
  return { version: 3, sources, sourcesContent: sources.map(() => ""), names: [], ignoreList: sources.map((_, i) => i),
    mappings: sources.length ? parts.join(",") : "" };
}

class PascalModule {
  constructor(map) {
    const info = map.x_wasmbuilder;
    if (info.version !== 1 && info.version !== 2) throw new Error("this library was built by a newer WasmBuilder; update the extension from its chrome folder");
    Object.assign(this, info);
    this.map = map;
    this.marks = readMappings(map.mappings);
    this.merged = false;
    for (const t of info.types) t.n = shortName(t.n);
    this.classes = new Map(); // sınıf tanımının adresi -> tür
    info.types.forEach((t, i) => { if (t.a) this.classes.set(t.a, i); });
  }

  /// Fonksiyonla okunan değerleri hesaplamak için .wasm'ın kodu
  wasm() {
    if (!this.code) throw new NoValue("it is read by a function; build the library again with the current WasmBuilder to see it");
    return this.parsed ??= new WasmCode(Uint8Array.from(atob(this.code), c => c.charCodeAt(0)));
  }

  funcAt(offset) {
    offset += this.base;
    return this.funcs.find(f => offset >= f.s && offset < f.e);
  }

  /// Satır bilgisi: bu adresten önceki son işaret
  markAt(offset) {
    offset += this.base;
    let low = 0, high = this.marks.length - 1;
    while (low < high) {
      const middle = (low + high + 1) >> 1;
      if (this.marks[middle][0] <= offset) low = middle; else high = middle - 1;
    }
    return this.marks[low];
  }

  /// Fonksiyonun begin..end arası, yorumsuz ve metin sabitsiz
  text(f) {
    if (f.text !== undefined) return f.text;
    let source, from = Infinity, to = -1;
    for (const [at, file, line] of this.marks)
      if (at >= f.s && at < f.e && file) {
        source = file;
        from = Math.min(from, line);
        to = Math.max(to, line);
      }
    return f.text = source === undefined ? "" : this.map.sourcesContent[source].split("\n").slice(from, to + 1).join("\n")
      .replace(/'[^'\n]*'|\{[^}]*\}|\(\*[^]*?\*\)|\/\/[^\n]*/g, " ");
  }
}

/// Bir duraklamadaki bellek ve yereller
class Frame {
  constructor(reader, module, f, offset, stop) {
    Object.assign(this, { reader, module, f, stop, early: offset + module.base < f.r });
  }

  async local(index) { return (await this.reader.local(index, this.stop)).value; }

  async view(address, length) {
    if (address <= 0) throw new Error("invalid address");
    if (this.shadow) return new DataView((await this.shadow.bytes(address, length)).buffer);
    const data = await this.reader.memory(address, length, this.stop);
    if (data.byteLength < length) throw new Error("invalid address");
    return new DataView(data);
  }

  async u32(address) { return (await this.view(address, 4)).getUint32(0, true); }

  type(i) { return this.module.types[i] || { n: "Pointer", k: "ptr", t: -1 }; }

  /// Değişkenin yeri: { t, value } veya { t, at: adres }
  async place([, t, index, path, , high]) {
    if (this.early && this.f.a) throw new Error("not set yet: step to the first statement");
    const type = this.type(t);
    if (!path.length) return { t, value: await this.local(index) };
    let at = Number(await this.local(index)) >>> 0;
    if (!at) throw new Error(this.early ? "not set yet: step to the first statement" : "nil");
    for (const step of path.slice(0, -1)) at = await this.u32(at + step);
    const node = { t, at: at + path[path.length - 1] };
    if (type.k === "open") node.count = Number(await this.local(high)) + 1;
    return node;
  }

  /// Parametresiz Pascal işlevini hesaplar (bkz. wasm.js). self: nesnenin veya kaydın adresi.
  /// Sonuç, işlevin yazdığı belleği gören ayrı bir çerçevededir (node.frame)
  async call([t, f, slot, mode, size, index], self, intf) {
    const code = this.module.wasm();
    const frame = Object.create(this);
    const read = (at, n) => this.reader.memory(at, n, this.stop);
    frame.shadow = new ShadowMemory(read);
    if (this.shadow) { // başka bir işlevin sonucu üzerinden gidiliyor
      Object.assign(frame.shadow, { grown: this.shadow.grown, end: this.shadow.end, count: this.shadow.count });
      for (const [n, page] of this.shadow.pages) frame.shadow.pages.set(n, new DataView(page.buffer.slice(page.byteOffset, page.byteOffset + page.byteLength)));
    }
    let sp = Number((await this.reader.global(0, this.stop)).value);
    if (this.shadow) sp = Math.min(sp, this.sp);
    const args = [];
    if (slot >= 0) {
      if (intf) f = code.table[await this.u32(await this.u32(intf) + 4 + slot * 4)];
      else f = code.table[await this.u32(await this.u32(self) + 32 + slot * 4)]; // VMT_SLOTS
    }
    if (f === undefined || f < 0) throw new NoValue("the program does not use it, so it was not compiled");
    if (mode) args.push((mode === 2 ? await this.u32(self) : self) | 0);
    const params = code.typeOf(f).p;
    if (index !== undefined) args.push(params[args.length] === 0x7e ? BigInt(index) : index);
    if (size) {
      sp = (sp - size) & -16;
      await frame.shadow.write(sp, new Uint8Array(size));
      args.push(sp);
    }
    frame.sp = sp;
    const run = new WasmRun(code, frame.shadow, sp, await this.reader.timeOrigin?.());
    let value;
    try { value = await run.call(f, args); } catch (e) {
      if (!(e instanceof PascalRaise)) throw new NoValue(e.message);
      let text = "an exception";
      try {
        const n = code.exports.$errorText;
        text = await frame.text(await frame.u32(await frame.u32(e.object) + 4));
        if (n !== undefined) text = (await frame.text(await run.call(n, [e.object]))).replace("\n", ": ").replace(/: $/, "");
      } catch { }
      throw new NoValue("raised " + text);
    }
    return size ? { t, at: sp, frame } : { t, value, frame };
  }

  /// İşlevin sonucundan ulaşılan yer de onun belleğindedir
  keep(node) {
    if (this.shadow) node.frame = this;
    return node;
  }
  static of(frame, node) { return node.frame || frame; }

  static SIZES = { str: 4, ansi: 4, dyn: 4, cls: 4, intf: 4, cref: 4, ptr: 4, fn: 4, cur: 8 };

  /// Sayı, adres, küme baytları: türün çıplak değeri
  async raw(node) {
    if (node.frame && node.frame !== this) return node.frame.raw(node);
    const t = this.type(node.t), size = Frame.SIZES[t.k] || t.s || 4; // dizide s elemanın boyudur
    if (t.k === "set") {
      if (node.at !== undefined) return new Uint8Array((await this.view(node.at, size)).buffer);
      let bits = BigInt.asUintN(64, BigInt(node.value));
      return Uint8Array.from({ length: size }, () => { const b = Number(bits & 255n); bits >>= 8n; return b; });
    }
    let v = node.value;
    if (node.at !== undefined) {
      const m = await this.view(node.at, size);
      if (t.k === "flt") return size === 4 ? m.getFloat32(0, true) : m.getFloat64(0, true);
      v = size === 8 ? m.getBigInt64(0, true) : size === 1 ? m.getUint8(0) : size === 2 ? m.getUint16(0, true) : m.getInt32(0, true);
    }
    if (t.k === "flt") return v;
    if (size === 8) return t.u ? BigInt.asUintN(64, BigInt(v)) : BigInt.asIntN(64, BigInt(v));
    v = Number(v);
    if (t.k === "int" && !t.u) return size === 1 ? v << 24 >> 24 : size === 2 ? v << 16 >> 16 : v | 0;
    return size === 1 ? v & 255 : size === 2 ? v & 65535 : v >>> 0;
  }

  async text(p) {
    if (!p) return "";
    const length = await this.u32(p - 4), n = Math.min(length, MAX_TEXT);
    if (!n) return "";
    const s = new TextDecoder("utf-16le", { ignoreBOM: true }).decode(await this.view(p, n * 2));
    return length > n ? s + "\u2026 (" + length + " characters)" : s;
  }

  decode(bytes, page = this.module.cp) {
    try { return new TextDecoder(page === 65001 ? "utf-8" : "windows-" + page).decode(bytes); } catch { return new TextDecoder("latin1").decode(bytes); }
  }

  async ansi(p) {
    if (!p) return "";
    const length = await this.u32(p - 4), n = Math.min(length, MAX_TEXT);
    if (!n) return "";
    const page = (await this.view(p - 14, 2)).getUint16(0, true);
    const s = this.decode(await this.view(p, n), page);
    return length > n ? s + "\u2026 (" + length + " characters)" : s;
  }

  /// Nesnenin gerçek sınıfı: bildirilen türün alt sınıfı olabilir
  async classOf(object, declared) {
    let c = await this.u32(object), t;
    const name = shortName(await this.text(await this.u32(c + 4))), want = this.type(declared).a;
    let fits = !want;
    for (let depth = 0; c && depth < 100; depth++, c = await this.u32(c)) {
      t ??= this.module.classes.get(c);
      fits ||= c === want;
    }
    // Bırakılan nesnenin yerini başkası almış olabilir
    if (!fits) throw new Error("freed or invalid object");
    return { t: t ?? declared, name };
  }

  /// Sınıf, interface, işaretçi: gösterdiği nesne. nil ise null
  async object(node) {
    const t = this.type(node.t);
    let p = node.self || await this.raw(node);
    if (!p) return null;
    if (t.k === "intf") p -= await this.u32(await this.u32(p));
    const { t: actual, name } = await this.classOf(p, t.k === "cls" ? node.t : -1);
    return { at: p, t: actual, name };
  }

  *chain(t) {
    for (; t !== undefined && t >= 0; t = this.type(t).q) yield this.type(t);
  }

  /// Nesne.Ad
  async member(node, name) {
    if (node.frame && node.frame !== this) return node.frame.member(node, name);
    const t = this.type(node.t), key = lower(name);
    if (t.k === "ptr" && t.t >= 0) return this.member(await this.target(node), name);
    let at = node.at, types = [t];
    if (t.k === "cls" || t.k === "intf") {
      const o = await this.object(node);
      if (!o) throw new Error("nil");
      at = o.at;
      types = [...this.chain(o.t)];
      // Interface'in özellikleri nesnenin sınıfında bulunmayabilir
      if (t.k === "intf") types.push(...this.chain(node.t));
    } else if (t.k !== "rec") throw new Error(t.n + " has no member " + name);
    for (const c of types) {
      const f = (c.f || []).find(f => lower(f[0]) === key);
      if (f) return this.keep({ t: f[1], at: at + f[2] });
      for (const [p, path] of Object.entries(c.p || {}))
        if (lower(p) === key) {
          if (!path) throw new NoValue(this.module.version === 1 ? "it is read by a function; build the library again with the current WasmBuilder to see it"
            : "the program does not use it, so it was not compiled");
          if (Array.isArray(path)) return this.call(path, at, c.k === "intf" ? await this.raw(node) : 0);
          let v = node;
          for (const step of path.split(".")) v = await this.member(v, step);
          return v;
        }
      const s = (c.v || []).find(s => lower(s[0]) === key);
      if (s) return this.keep({ t: s[1], at: s[2] });
    }
    throw new Error(t.n + " has no field " + name);
  }

  async target(node) {
    if (node.frame && node.frame !== this) return node.frame.target(node);
    const t = this.type(node.t), p = await this.raw(node);
    if (!p) throw new Error("nil");
    return this.keep({ t: t.t, at: p });
  }

  /// Dizi: { elem(i), count, lo }. Koleksiyon sınıflarının elemanları da
  async items(node) {
    const t = this.type(node.t);
    switch (t.k) {
      case "dyn": {
        const p = await this.raw(node);
        return { lo: 0, count: p ? await this.u32(p - 4) : 0, elem: i => ({ t: t.t, at: p + i * t.s }) };
      }
      case "open": return { lo: 0, count: node.count, elem: i => ({ t: t.t, at: node.at + i * t.s }) };
      case "arr": return { lo: t.lo, count: t.hi - t.lo + 1, elem: i => ({ t: t.t, at: node.at + (i - t.lo) * t.s }) };
      case "cls": {
        const o = await this.object(node);
        if (!o) return null;
        for (const c of this.chain(o.t)) {
          const field = n => (c.f || []).find(f => f[0] === n);
          const list = field("FItems") || field("FList"), count = field("FCount");
          // TQueue halka biçimindedir, sırası alanlarından okunur
          if (!list || !count || field("FHead") || this.type(list[1]).k !== "dyn") continue;
          const items = await this.items({ t: list[1], at: o.at + list[2] });
          const inner = this.type(this.type(list[1]).t);
          const part = n => (inner.f || []).find(f => f[0] === n);
          const n = Number(await this.raw({ t: count[1], at: o.at + count[2] }));
          if (part("HashCode") && part("Key")) { // TDictionary: boş yerler -1
            const used = [];
            for (let i = 0; i < items.count && used.length < n; i++) {
              const e = items.elem(i);
              if (await this.raw({ t: part("HashCode")[1], at: e.at + part("HashCode")[2] }) !== -1) used.push(e);
            }
            return { lo: 0, count: used.length, elem: i => used[i] };
          }
          const text = part("FString");
          return { lo: 0, count: n, elem: i => { const e = items.elem(i); return text ? { t: text[1], at: e.at + text[2] } : e; } };
        }
      }
    }
    return null;
  }

  async index(node, i) {
    if (node.frame && node.frame !== this) return node.frame.index(node, i);
    const t = this.type(node.t);
    if (t.k === "ptr" && t.t >= 0 && this.type(t.t).k === "arr") node = await this.target(node);
    if (t.k === "str" || t.k === "ansi") {
      const p = await this.raw(node), n = p ? await this.u32(p - 4) : 0;
      if (i < 1 || i > n) throw new Error("index " + i + " is out of range 1.." + n);
      const size = t.k === "str" ? 2 : 1;
      return this.keep({ char: size, at: p + (i - 1) * size });
    }
    const list = await this.items(node);
    if (!list) throw new Error(t.n + " is not an array");
    if (i < list.lo || i >= list.lo + list.count) throw new Error("index " + i + " is out of range " + list.lo + ".." + (list.lo + list.count - 1));
    return this.keep(list.elem(i));
  }

  // --- adlar ---

  constant([, t, text]) {
    const k = this.type(t).k;
    if (k === "str" || k === "ansi") return { t, constant: text };
    if (k === "flt") return { t, value: Number(text) };
    return { t, value: BigInt(text) };
  }

  /// with ve nokta olmadan yazılmış ad
  async name(name) {
    const key = lower(name), is = v => lower(v[0]) === key, { f, module } = this;
    const v = f.v.find(is);
    if (v) return this.place(v);
    const constant = (f.c || []).find(is);
    if (constant) return this.constant(constant);
    const self = f.v.find(v => v[0] === "Self");
    if (self) {
      try { return await this.member(await this.place(self), name); } catch (e) { if (!/ has no /.test(e.message)) throw e; }
    }
    // Fonksiyonun kendi adı, sonucudur
    if (lower(f.n.replace(/.*\./, "")) === key) {
      const result = f.v.find(v => v[0] === "Result");
      if (result) return { ...await this.place(result), label: "Result" };
    }
    return this.global(name);
  }

  async global(name) {
    const key = lower(name), own = this.module.units[this.f.u], found = [];
    for (const u of [own, ...this.module.units.filter(u => u !== own)]) {
      if (!u) continue;
      const v = u.v.find(v => lower(v[0]) === key), c = u.c.find(v => lower(v[0]) === key);
      if (v) found.push({ t: v[1], at: v[2] });
      else if (c) found.push(this.constant(c));
      if (u === own && found.length) return found[0];
    }
    // Adı birimde geçen işlevler ve kütüphanenin sabitleriyle değişkenleri
    const get = list => Object.entries(list || {}).find(([n]) => lower(n) === key);
    const mine = get(own?.g);
    if (mine) return this.call(mine[1], 0);
    if (!found.length && own?.x) {
      const v = own.x.v.find(is => lower(is[0]) === key), c = own.x.c.find(is => lower(is[0]) === key), g = get(own.x.g);
      if (v) return { t: v[1], at: v[2] };
      if (c) return this.constant(c);
      if (g) return this.call(g[1], 0);
    }
    if (found.length > 1) throw new Error("more than one unit has " + name);
    if (!found.length) throw new Error(name + " is not a variable here");
    return found[0];
  }

  qualified(owner, name, error) {
    const key = lower(name), { units, types } = this.module;
    const unit = units.find(u => lower(u.n.replace(/.*\./, "")) === lower(owner));
    if (unit) {
      const v = unit.v.find(v => lower(v[0]) === key), c = unit.c.find(c => lower(c[0]) === key);
      if (v) return { t: v[1], at: v[2] };
      if (c) return this.constant(c);
    }
    for (let i = 0; i < types.length; i++)
      if (lower(types[i].n) === lower(owner)) {
        for (const t of this.chain(i)) {
          const v = (t.v || []).find(v => lower(v[0]) === key);
          if (v) return { t: v[1], at: v[2] };
        }
        for (const [value, n] of Object.entries(types[i].e || {})) if (lower(n) === key) return { t: i, value: Number(value) };
      }
    throw error;
  }

  /// Ad.Alan[Sıra]^
  async path(text) {
    const tokens = text.match(new RegExp(IDENT + "|\\d+|[^\\s]", "gu")) || [];
    let i = 0;
    const bad = () => new Error("only Pascal variables can be shown here, such as Invoice.Total or Items[0]; " +
      "to run JavaScript, select a JavaScript function in the Call Stack");
    const ident = () => {
      if (tokens[i] === "&") i++;
      if (!tokens[i] || !new RegExp("^" + IDENT + "$", "u").test(tokens[i])) throw bad();
      return tokens[i++];
    };
    const walk = async () => {
      const first = ident();
      let node;
      try { node = await this.name(first); } catch (e) {
        // TTur.SinifDegiskeni, TRenk.Mavi, Birim.Degisken
        if (tokens[i] !== "." || !/is not a variable here/.test(e.message)) throw e;
        i++;
        node = this.qualified(first, ident(), e);
      }
      for (;;) {
        if (tokens[i] === ".") { i++; node = await this.member(node, ident()); }
        else if (tokens[i] === "^") { i++; node = await this.target(node); }
        else if (tokens[i] === "[") {
          do {
            i++;
            const minus = tokens[i] === "-" && ++i;
            let at = /^\d+$/.test(tokens[i]) ? Number(tokens[i++]) : Number(await this.raw(await walk()));
            if (tokens[i] === "+" || tokens[i] === "-") {
              const sign = tokens[i++] === "+" ? 1 : -1;
              if (!/^\d+$/.test(tokens[i])) throw bad();
              at += sign * Number(tokens[i++]);
            }
            node = await this.index(node, minus ? -at : at);
          } while (tokens[i] === ",");
          if (tokens[i++] !== "]") throw bad();
        } else return node;
      }
    };
    const node = await walk();
    if (i < tokens.length) throw bad();
    return node;
  }

  /// DevTools imlecin altındaki tek adı verir: "Fatura.Tutar" için yalnızca "Tutar".
  /// Adın fonksiyonda geçtiği bütün yazımlar bulunur: [yazım, yer]
  async candidates(name) {
    const text = this.module.text(this.f), found = [], errors = [], failed = [];
    const add = async (title, work, dotted) => {
      try {
        const node = await work();
        if (!found.some(([, n]) => n.at !== undefined && n.at === node.at && n.t === node.t)) found.push([title, node]);
      } catch (e) {
        errors.push(e);
        if (dotted) failed.push([title, { error: e.message }]);
      }
    };
    // İki ayrı bloktaki "var I": hangisinde olunduğu bilinmiyor
    const first = this.f.v.find(v => lower(v[0]) === lower(name));
    // Random(5) parametresiz Random değildir
    const called = new RegExp("(?<![\\p{L}\\p{N}_.]|\\.\\s)" + name + "\\s*\\((?!\\s*\\))", "iu").test(text);
    const plain = new RegExp("(?<![\\p{L}\\p{N}_.]|\\.\\s)" + name + "(?![\\p{L}\\p{N}_])(?!\\s*\\((?!\\s*\\)))", "iu").test(text);
    const same = first ? this.f.v.filter(v => lower(v[0]) === lower(name) && v[4] === first[4]) : [];
    if (same.length > 1) for (const v of same) await add(name + " #" + (same.indexOf(v) + 1), () => this.place(v));
    else if (first || !called || plain) await add(name, () => this.name(name));
    else errors.push(new Error(name + " needs parameters"));
    if (called && !first) failed.push([name + "(...)", { error: "result of a call, cannot be shown" }]);
    const prefixes = new Set();
    const before = "(" + IDENT + "(?:\\s*\\.\\s*" + IDENT + "|\\s*\\[[^\\]]*\\]|\\s*\\^)*)\\s*\\.\\s*";
    const end = "(?![\\p{L}\\p{N}_])", dots = new RegExp("(?<!\\.)\\.\\s*" + name + end, "giu");
    const rest = text.replace(new RegExp("(?<![\\p{L}\\p{N}_.]|[)\\]^]\\s*\\.\\s*)" + before + name + end, "giu"), (_, p) => { prefixes.add(p); return " "; });
    for (const p of prefixes) await add(p + "." + name, () => this.path(p + "." + name), true);
    // F(1).Ad gibi, hesaplanmadan bilinemeyen yerler: düz "Ad" ile karıştırılmasın
    if (dots.test(rest)) failed.push(["(...)." + name, { error: "result of a call, cannot be shown" }]);
    prefixes.clear();
    for (const m of text.matchAll(/\bwith\s+([^;]*?)\s+do\b/gi)) for (const p of m[1].split(",")) prefixes.add(p.trim());
    for (const p of prefixes) await add(p + "." + name, () => this.path(p + "." + name));
    if (found.length) return found.concat(failed);
    throw errors.find(e => !/is not a variable here| has no |only Pascal/.test(e.message)) || errors[0];
    return found;
  }
}

/// TList<System.Integer> -> TList<Integer>
const shortName = s => s.replace(/(?:[\p{L}_][\p{L}\p{N}_]*\.)+(?=[\p{L}_])/gu, "");

/// Delphi'nin gün sayısı -> "2026-12-31 14:30:00"
function dateText(v, kind) {
  if (!Number.isFinite(v)) return String(v);
  let days = Math.trunc(v), ms = Math.round(Math.abs(v - days) * 86400000);
  if (ms === 86400000) { ms = 0; days++; }
  const time = new Date(ms).toISOString().slice(11, ms % 1000 ? 23 : 19);
  if (kind === "time") return time;
  if (v === 0) return "0 (no date)";
  if (days === 0) return time; // Time gibi, yalnızca saati olan TDateTime
  const date = new Date(Date.UTC(1899, 11, 30) + days * 86400000);
  if (isNaN(date)) return String(v);
  const day = date.toISOString().replace(/T.*/, "");
  return ms || kind === "date" ? day + " " + time : day;
}

class PascalPlugin {
  /// reader.isLocal(): sayfa bu bilgisayardan mı açıldı
  constructor(reader) {
    this.reader = reader;
    this.modules = new Map();
    this.objects = new Map();
    this.next = 1;
  }

  // --- DevTools'un çağırdıkları ---

  async addRawModule(id, symbols, script) {
    const data = /^data:application\/json;base64,(.*)$/s.exec(symbols);
    const map = data && JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(data[1]), c => c.charCodeAt(0))));
    if (!map || !map.x_wasmbuilder) throw new Error("not built by WasmBuilder with debug information");
    const module = new PascalModule(map);
    this.modules.set(id, module);
    // Dosyalar DevTools'a kaynak haritasındaki adresleriyle bir de buradan bildirilir;
    // yoksa her fonksiyonda "No debug information" uyarısı çıkar. DevTools içeriği o
    // zaman adresinden, derleyicinin yazdığı Proje.debug klasöründen okur. Sayfa başka
    // bilgisayardan geliyorsa klasör yoktur: uyarıya razı olunur
    module.merged = await this.reader.isLocal();
    // Harita da aynı dosyaları bildirmiştir. İki kopya kalırsa editör haritanınkini açar,
    // durma noktası ise buradakine yazılır ve satırdaki mavi işaret çıkmaz
    if (module.merged) await this.reader.replaceSourceMap?.(script?.url, libraryMap(map, module.marks));
    return module.merged ? map.sources : [];
  }
  async removeRawModule(id) { this.modules.delete(id); }

  /// Kullanıcının fonksiyonu
  func(location) {
    const f = this.modules.get(location.rawModuleId)?.funcAt(location.codeOffset);
    return f?.v && f;
  }

  async rawLocationToSourceLocation({ rawModuleId, codeOffset }) {
    const module = this.modules.get(rawModuleId);
    if (!module?.funcAt(codeOffset)) return [];
    // Geçerli bir adres yazılmalıdır, yoksa DevTools hata vermeden durur. Dosyalar
    // bildirilmediyse DevTools bu adresi bulamaz ve satırı kaynak haritasından gösterir
    const [, file, line, column] = module.markAt(codeOffset);
    return [{ rawModuleId, sourceFileURL: module.map.sources[file], lineNumber: line, columnNumber: column }];
  }

  /// Satırın kodu: durma noktası ve adımlama için. Satır birkaç parça olabilir; arka arkaya
  /// gelenler, aralarındaki ve sonlarındaki kütüphane koduyla birlikte tek adımda geçilir
  async sourceLocationToRawLocation({ rawModuleId, sourceFileURL, lineNumber, columnNumber }) {
    const module = this.modules.get(rawModuleId);
    if (!module) return [];
    const { marks, base, map } = module, file = map.sources.indexOf(sourceFileURL), found = [];
    const library = new Set(map.ignoreList);
    const here = ([, source, line]) => source === file && line === lineNumber;
    for (let i = 0; i < marks.length; i++) {
      if (!here(marks[i])) continue;
      const end = module.funcAt(marks[i][0] - base)?.e ?? marks[i][0] + 1, starts = new Map();
      let next = i;
      for (; next < marks.length && marks[next][0] < end && (here(marks[next]) || library.has(marks[next][1])); next++) {
        const [at, source, , column] = marks[next], key = columnNumber < 0 ? -1 : column;
        if (source === file && key === columnNumber && !starts.has(key)) starts.set(key, at);
      }
      const stop = Math.min(marks[next]?.[0] ?? end, end);
      for (const at of starts.values()) found.push({ rawModuleId, startOffset: at - base, endOffset: stop - base });
      i = Math.max(i, next - 1);
    }
    return found;
  }

  async getFunctionInfo({ rawModuleId, codeOffset }) {
    const module = this.modules.get(rawModuleId), f = module?.funcAt(codeOffset);
    return { frames: f && module.merged ? [{ name: shortName(f.n) }] : [] };
  }
  async getInlinedFunctionRanges() { return []; }
  /// Step over bunların üzerinde durmaz: fonksiyonun içindeki kütüphane kodu (bekleyen
  /// fonksiyon beklemeye geçerken ortadan oraya atlar)
  async getInlinedCalleesRanges({ rawModuleId, codeOffset }) {
    const module = this.modules.get(rawModuleId), f = module?.funcAt(codeOffset);
    if (!f) return [];
    const { marks, base, map } = module, library = new Set(map.ignoreList), found = [];
    marks.forEach(([at, source], i) => {
      if (at >= f.s && at < f.e && library.has(source))
        found.push({ rawModuleId, startOffset: at - base, endOffset: Math.min(marks[i + 1]?.[0] ?? f.e, f.e) - base });
    });
    return found;
  }
  async getMappedLines(id, url) {
    const module = this.modules.get(id), file = module?.map.sources.indexOf(url) ?? -1;
    return file < 0 ? undefined : [...new Set(module.marks.filter(m => m[1] === file).map(m => m[2]))];
  }

  async getScopeInfo(type) {
    return type === "GLOBAL" ? { type, typeName: "Unit" } : { type, typeName: "Local" };
  }

  async listVariablesInScope(location) {
    const module = this.modules.get(location.rawModuleId), f = this.func(location);
    if (!f) return [];
    const list = [], count = new Map();
    for (const v of f.v) {
      const key = lower(v[0]), n = (count.get(key) || 0) + 1;
      count.set(key, n);
      // Aynı adlı ikinci değişken (iki bloktaki "var I" veya dıştaki fonksiyonunki)
      list.push({ scope: "LOCAL", name: v[0] + LOCAL + (n > 1 ? " #" + n : ""), type: module.types[v[1]]?.n || "" });
    }
    for (const v of module.units[f.u]?.v || [])
      list.push({ scope: "GLOBAL", name: v[0] + GLOBAL, type: module.types[v[1]]?.n || "" });
    return list;
  }

  async evaluate(expression, location, stop) {
    const module = this.modules.get(location.rawModuleId), f = this.func(location);
    if (!f) return null;
    const frame = new Frame(this.reader, module, f, location.codeOffset, stop);
    // \ua789: derleyicinin ":" yerine koyduğu (WC.Debug.pas); "I:=1" yazımında ada yapışır
    const text = expression.trim().replace(/\s*\ua789.*$/s, "").replace(/^\$(?=[\p{L}_])/u, "");
    const listed = new RegExp("^(" + IDENT + ")([" + LOCAL + GLOBAL + "])(?: #(\\d+))?$", "u").exec(text);
    if (listed) {
      try {
        if (listed[2] === GLOBAL) return await this.show(frame, await frame.global(listed[1]));
        return await this.show(frame, await frame.place(f.v.filter(v => lower(v[0]) === lower(listed[1]))[(listed[3] || 1) - 1]));
      } catch (e) { return this.note("(" + e.message + ")"); }
    }
    let found;
    try {
      if (!new RegExp("^" + IDENT + "$", "u").test(text)) return await this.show(frame, await frame.path(text));
      found = await frame.candidates(text);
    } catch (e) {
      if (e instanceof NoValue) return this.note("(" + e.message + ")");
      throw e;
    }
    if (found.length === 1 && !found[0][1].label) return this.show(frame, found[0][1]);
    // Hangisinin üzerinde durulduğu bilinmiyor: hepsi adıyla gösterilir
    const all = [];
    for (const [name, node] of found) all.push({ name: node.label || name, value: await this.show(frame, node) });
    return this.group(all.map(p => p.name + " = " + this.short(p.value)).join(", "), async () => all);
  }

  async getProperties(id) {
    const list = this.objects.get(id);
    return list ? list() : [];
  }
  async releaseObject(id) { this.objects.delete(id); }

  // --- gösterim ---

  note(description) { return { type: "number", value: NaN, description, hasChildren: false }; }
  nil() { return { type: "null", value: null, description: "nil", hasChildren: false }; }
  short(o) { return o.type === "string" ? "'" + (o.value.length > 40 ? o.value.slice(0, 40) + "\u2026" : o.value) + "'" : o.description; }

  group(description, list, className = description) {
    const objectId = "pas" + this.next++;
    this.objects.set(objectId, list);
    return { type: "object", className, description, objectId, hasChildren: true };
  }

  async safe(frame, node) {
    try { return await this.show(frame, node); } catch (e) { return this.note("(" + e.message + ")"); }
  }

  async elements(frame, list, from = list.lo, to = list.lo + list.count) {
    const out = [];
    if (to - from > PAGE) {
      let step = PAGE;
      while ((to - from) / step > PAGE) step *= PAGE;
      for (let i = from; i < to; i += step) {
        const end = Math.min(i + step, to);
        out.push({ name: "[" + i + ".." + (end - 1) + "]", value: this.group("", () => this.elements(frame, list, i, end), "") });
      }
      return out;
    }
    for (let i = from; i < to; i++) out.push({ name: "[" + i + "]", value: await this.safe(frame, list.elem(i)) });
    return out;
  }

  async fields(frame, at, types) {
    const out = [];
    for (const t of types) for (const [name, ft, ofs] of t.f || []) out.push({ name, value: await this.safe(frame, { t: ft, at: at + ofs }) });
    for (const t of types) for (const [name, vt, addr] of t.v || []) out.push({ name, value: await this.safe(frame, { t: vt, at: addr }) });
    return out;
  }

  /// Tek satırlık özet: ilk birkaç yalın alan
  async summary(frame, at, fields) {
    const parts = [];
    for (const [name, ft, ofs] of fields) {
      if (parts.length === 4) { parts.push("\u2026"); break; }
      if (["int", "flt", "cur", "bool", "chr", "enum", "str"].includes(frame.type(ft).k))
        parts.push(name + ": " + this.short(await this.safe(frame, { t: ft, at: at + ofs })));
    }
    return parts.length ? " (" + parts.join("; ") + ")" : "";
  }

  async show(frame, node) {
    frame = Frame.of(frame, node);
    const text = value => ({ type: "string", value, description: value, hasChildren: false });
    const number = description => ({ type: "number", value: Number(description), description, hasChildren: false });
    if (node.error) return this.note("(" + node.error + ")");
    if (node.constant !== undefined) return text(node.constant);
    if (node.char) {
      const v = await frame.view(node.at, node.char);
      return text(node.char === 2 ? String.fromCharCode(v.getUint16(0, true)) : frame.decode(v));
    }
    const t = frame.type(node.t);
    switch (t.k) {
      case "int": return number(String(await frame.raw(node)));
      case "flt": {
        const v = await frame.raw(node);
        return number(t.d ? dateText(v, t.d) : t.s === 4 ? String(Number(v.toPrecision(7)) === v || Math.fround(Number(v.toPrecision(7))) === v ? Number(v.toPrecision(7)) : v) : String(v));
      }
      case "cur": {
        const v = await frame.raw(node), a = v < 0n ? -v : v, rest = String(a % 10000n).padStart(4, "0").replace(/0+$/, "");
        return number((v < 0n ? "-" : "") + a / 10000n + (rest && "." + rest));
      }
      case "bool": { const v = Boolean(await frame.raw(node)); return { type: "boolean", value: v, description: v ? "True" : "False", hasChildren: false }; }
      case "chr": { const v = Number(await frame.raw(node)); return text(t.s === 1 ? frame.decode(Uint8Array.of(v)) : String.fromCharCode(v)); }
      case "enum": { const v = Number(await frame.raw(node)); return this.note(t.e[v] ? t.e[v] + " (" + v + ")" : String(v)); }
      case "set": {
        const bytes = await frame.raw(node), elem = frame.type(t.t), on = [];
        bytes.forEach((b, i) => { for (let j = 0; j < 8; j++) if (b >> j & 1) {
          const v = t.b + i * 8 + j;
          on.push(elem.k === "enum" ? elem.e[v] || String(v) : elem.k === "chr" ? "'" + String.fromCharCode(v) + "'" : String(v));
        } });
        return this.note("[" + on.join(", ") + "]");
      }
      case "str": return text(await frame.text(await frame.raw(node)));
      case "ansi": return text(await frame.ansi(await frame.raw(node)));
      case "short": {
        const n = (await frame.view(node.at, 1)).getUint8(0);
        return text(n ? frame.decode(await frame.view(node.at + 1, n)) : "");
      }
      case "dyn": case "open": case "arr": {
        const list = await frame.items(node), title = t.n === "array" ? "array of " + frame.type(t.t).n : t.n;
        return { ...this.group(title + " (" + list.count + ")", () => this.elements(frame, list), t.n), hasChildren: list.count > 0 };
      }
      case "rec": return this.group(t.n + await this.summary(frame, node.at, t.f || []), () => this.fields(frame, node.at, [t]), t.n);
      case "cls": case "intf": {
        const o = await frame.object(node);
        if (!o) return this.nil();
        const chain = [...frame.chain(o.t)].reverse(); // önce ata sınıfın alanları
        const list = await frame.items({ t: o.t, self: o.at });
        const fields = () => this.fields(frame, o.at, chain);
        if (list) return this.group(o.name + " (" + list.count + ")", async () =>
          [...await this.elements(frame, list), { name: "(fields)", value: this.group("", fields, "") }], o.name);
        return this.group(o.name + await this.summary(frame, o.at, chain.flatMap(c => c.f || [])), fields, o.name);
      }
      case "cref": {
        const c = await frame.raw(node);
        return c ? this.note("class " + await frame.text(await frame.u32(c + 4))) : this.nil();
      }
      case "fn": return await frame.raw(node) ? this.note(t.n) : this.nil();
      case "vari": return this.variant(frame, node.at);
      default: {
        const p = await frame.raw(node), title = "$" + p.toString(16).toUpperCase().padStart(8, "0");
        if (!p) return this.nil();
        if (!(t.t >= 0)) return this.note(title);
        return this.group(t.n + " " + title, async () => [{ name: "^", value: await this.safe(frame, { t: t.t, at: p }) }], t.n);
      }
    }
  }

  async variant(frame, at) {
    const m = await frame.view(at, 16), kind = m.getUint16(0, true);
    const note = s => this.note(s + " (Variant)");
    switch (kind) {
      case 0: return note("Unassigned");
      case 1: return note("Null");
      case 2: return note(m.getInt16(8, true));
      case 3: return note(m.getInt32(8, true));
      case 4: return note(m.getFloat32(8, true));
      case 5: return note(m.getFloat64(8, true));
      case 6: return note(Number(m.getBigInt64(8, true)) / 10000);
      case 7: return note(dateText(m.getFloat64(8, true), "date"));
      case 11: return note(m.getInt16(8, true) ? "True" : "False");
      case 16: return note(m.getInt8(8));
      case 17: return note(m.getUint8(8));
      case 18: return note(m.getUint16(8, true));
      case 19: return note(m.getUint32(8, true));
      case 20: return note(m.getBigInt64(8, true));
      case 21: return note(m.getBigUint64(8, true));
      case 258: { const s = await frame.text(m.getUint32(8, true)); return { type: "string", value: s, description: s, hasChildren: false }; }
      default: return note("type " + kind);
    }
  }
}

if (typeof module !== "undefined") module.exports = { PascalPlugin }; // Node'da sınamak için
