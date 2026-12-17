// Özelliği okuyan Pascal fonksiyonunu (read GetTutar) duraklamış programda hesaplar.
// Fonksiyon sayfada çağrılmaz, komutları burada tek tek yürütülür: yazdıkları yalnızca
// buradaki kopyada kalır, yani değer göstermek programın gidişini değiştirmez.
// Komutları derleyici kaynak haritasına "code" olarak koyar (WC.DebugInfo.pas).
"use strict";

const PAGE_BITS = 12, PAGE_SIZE = 1 << PAGE_BITS;
const MAX_TIME = 3000, MAX_DEPTH = 1000;

/// Pascal exception'ı: object nesnenin adresi
class PascalRaise extends Error {
  constructor(object) { super("exception"); this.object = object; }
}

/// Sayfa belleğinin kopyası: okunan bölümler istendikçe gelir, yazılanlar burada kalır
class ShadowMemory {
  /// read(adres, uzunluk): ArrayBuffer
  constructor(read) {
    this.read = read;
    this.pages = new Map();
    this.grown = Infinity; // bu adresten sonrası yalnızca burada var
  }

  async load(n) {
    const at = n * PAGE_SIZE;
    let data;
    if (at >= this.grown) data = at < this.end ? new ArrayBuffer(PAGE_SIZE) : null;
    else try { data = await this.read(at, PAGE_SIZE); } catch { }
    if (!data || data.byteLength < PAGE_SIZE) throw new Error("invalid address");
    const page = new DataView(data instanceof ArrayBuffer ? data : Uint8Array.from(data).buffer);
    this.pages.set(n, page);
    return page;
  }

  async bytes(at, length) {
    const out = new Uint8Array(length);
    for (let i = 0; i < length;) {
      const n = (at + i) >>> PAGE_BITS, from = (at + i) & (PAGE_SIZE - 1), count = Math.min(length - i, PAGE_SIZE - from);
      const page = this.pages.get(n) || await this.load(n);
      out.set(new Uint8Array(page.buffer, page.byteOffset + from, count), i);
      i += count;
    }
    return out;
  }

  async write(at, bytes) {
    for (let i = 0; i < bytes.length;) {
      const n = (at + i) >>> PAGE_BITS, from = (at + i) & (PAGE_SIZE - 1), count = Math.min(bytes.length - i, PAGE_SIZE - from);
      const page = this.pages.get(n) || await this.load(n);
      new Uint8Array(page.buffer, page.byteOffset + from, count).set(bytes.subarray(i, i + count));
      i += count;
    }
  }

  /// Belleğin 64 KB'lık bölüm sayısı; DevTools söylemez, denenerek bulunur
  async size() {
    if (this.count === undefined) {
      const exists = async n => { try { return (await this.read(n * 65536, 1)).byteLength === 1; } catch { return false; } };
      let low = 0, high = 1;
      while (high < 65536 && await exists(high)) { low = high; high *= 2; }
      while (high - low > 1) {
        const middle = (low + high) >> 1;
        if (await exists(middle)) low = middle; else high = middle;
      }
      this.count = low + 1;
    }
    return this.count;
  }

  async grow(n) {
    const old = await this.size();
    if (old + n > 65535) return -1;
    if (this.grown === Infinity) this.grown = old * 65536;
    this.count = old + n;
    this.end = this.count * 65536;
    return old;
  }
}

/// .wasm dosyasının çalıştırmak için gereken bölümleri
class WasmCode {
  constructor(bytes) {
    this.b = bytes;
    this.view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    Object.assign(this, { types: [], imports: [], funcs: [], table: [], exports: {}, globals: [], bodies: [] });
    this.p = 8;
    while (this.p < bytes.length) {
      const id = bytes[this.p++], size = this.u32(), end = this.p + size;
      this.section(id);
      this.p = end;
    }
  }

  u32() {
    let v = 0, shift = 0, c;
    do { c = this.b[this.p++]; v |= (c & 127) << shift; shift += 7; } while (c & 128);
    return v >>> 0;
  }
  s32() {
    let v = 0, shift = 0, c;
    do { c = this.b[this.p++]; v |= (c & 127) << shift; shift += 7; } while (c & 128);
    return shift < 32 && c & 64 ? v | -1 << shift : v;
  }
  s64() {
    let v = 0n, shift = 0n, c;
    do { c = this.b[this.p++]; v |= BigInt(c & 127) << shift; shift += 7n; } while (c & 128);
    return BigInt.asIntN(64, c & 64 ? v | -1n << shift : v);
  }
  str() {
    const n = this.u32();
    return new TextDecoder().decode(this.b.subarray(this.p, this.p += n));
  }
  list(read) { return Array.from({ length: this.u32() }, read); }

  section(id) {
    const type = () => this.b[this.p++];
    switch (id) {
      case 1: this.types = this.list(() => { this.p++; return { p: this.list(type), r: this.list(type) }; }); break;
      case 2: this.imports = this.list(() => { const name = this.str() + "." + this.str(); this.p++; return { name, type: this.u32() }; }); break;
      case 3: this.funcs = this.list(() => this.u32()); break;
      case 6: this.globals = this.list(() => { this.p += 3; const v = this.s32(); this.p++; return v; }); break;
      case 7: this.list(() => { const name = this.str(), kind = type(), n = this.u32(); if (kind === 0) this.exports[name] = n; }); break;
      case 9: this.list(() => { this.p += 2; let at = this.s32(); this.p++; for (const f of this.list(() => this.u32())) this.table[at++] = f; }); break;
      case 10: this.bodies = this.list(() => { const n = this.u32(), at = this.p; this.p += n; return { at, end: at + n }; }); break;
    }
  }

  typeOf(f) {
    return this.types[f < this.imports.length ? this.imports[f].type : this.funcs[f - this.imports.length]];
  }

  /// Gövdenin komutları: [komut, a, b]. Bölümlerde a sonu, b else veya catch yerleri
  body(f) {
    const body = this.bodies[f - this.imports.length];
    if (body.ops) return body;
    this.p = body.at;
    body.locals = [];
    for (const [n, t] of this.list(() => [this.u32(), this.b[this.p++]])) for (let i = 0; i < n; i++) body.locals.push(t);
    const ops = [], open = [];
    while (this.p < body.end) {
      const op = this.b[this.p++], x = [op, 0, 0, 0];
      switch (op) {
        case 0x02: case 0x03: case 0x04: case 0x06: {
          const t = this.s32();
          const type = t >= 0 ? this.types[t] : { p: [], r: t === -64 ? [] : [t] };
          x[2] = [];
          x[3] = { params: type.p.length, results: type.r.length };
          open.push(x);
          break;
        }
        case 0x05: case 0x07: case 0x19: {
          const block = open[open.length - 1];
          if (op === 0x07) x[2] = this.u32();
          block[2].push(ops.length);
          x[3] = block;
          break;
        }
        case 0x0b: { const block = open.pop(); if (block) block[1] = ops.length; break; }
        case 0x08: case 0x09: case 0x0c: case 0x0d: case 0x10: case 0x20: case 0x21: case 0x22: case 0x23: case 0x24: x[1] = this.u32(); break;
        case 0x0e: x[1] = this.list(() => this.u32()); x[2] = this.u32(); break;
        case 0x11: x[1] = this.u32(); this.p++; break;
        case 0x1c: this.list(() => this.p++); break;
        case 0x3f: case 0x40: this.p++; break;
        case 0x41: x[1] = this.s32(); break;
        case 0x42: x[1] = this.s64(); break;
        case 0x43: x[1] = this.view.getFloat32(this.p, true); this.p += 4; break;
        case 0x44: x[1] = this.view.getFloat64(this.p, true); this.p += 8; break;
        case 0xfc:
          x[0] = 0x100 + this.u32();
          if (x[0] === 0x10a) this.p += 2;
          else if (x[0] === 0x10b) this.p++;
          break;
        default: if (op >= 0x28 && op <= 0x3e) { this.u32(); x[1] = this.u32(); }
      }
      ops.push(x);
    }
    body.ops = ops;
    return body;
  }
}

const LOADS = {
  0x28: [4, (m, p) => m.getInt32(p, true)], 0x29: [8, (m, p) => m.getBigInt64(p, true)],
  0x2a: [4, (m, p) => m.getFloat32(p, true)], 0x2b: [8, (m, p) => m.getFloat64(p, true)],
  0x2c: [1, (m, p) => m.getInt8(p)], 0x2d: [1, (m, p) => m.getUint8(p)],
  0x2e: [2, (m, p) => m.getInt16(p, true)], 0x2f: [2, (m, p) => m.getUint16(p, true)],
  0x30: [1, (m, p) => BigInt(m.getInt8(p))], 0x31: [1, (m, p) => BigInt(m.getUint8(p))],
  0x32: [2, (m, p) => BigInt(m.getInt16(p, true))], 0x33: [2, (m, p) => BigInt(m.getUint16(p, true))],
  0x34: [4, (m, p) => BigInt(m.getInt32(p, true))], 0x35: [4, (m, p) => BigInt(m.getUint32(p, true))],
};
const STORES = {
  0x36: [4, (m, p, v) => m.setInt32(p, v, true)], 0x37: [8, (m, p, v) => m.setBigInt64(p, v, true)],
  0x38: [4, (m, p, v) => m.setFloat32(p, v, true)], 0x39: [8, (m, p, v) => m.setFloat64(p, v, true)],
  0x3a: [1, (m, p, v) => m.setUint8(p, v)], 0x3b: [2, (m, p, v) => m.setUint16(p, v, true)],
  0x3c: [1, (m, p, v) => m.setUint8(p, Number(v & 255n))], 0x3d: [2, (m, p, v) => m.setUint16(p, Number(v & 65535n), true)],
  0x3e: [4, (m, p, v) => m.setUint32(p, Number(v & 0xffffffffn), true)],
};

const bit = v => v ? 1 : 0, i64 = v => BigInt.asIntN(64, v), u64 = v => BigInt.asUintN(64, v);
const scratch = new DataView(new ArrayBuffer(8));
const nearest = v => {
  if (!Number.isFinite(v) || Math.abs(v) >= 2 ** 52) return v;
  const low = Math.floor(v), d = v - low;
  const r = d < 0.5 ? low : d > 0.5 ? low + 1 : low % 2 ? low + 1 : low;
  return r === 0 && (v < 0 || Object.is(v, -0)) ? -0 : r;
};
const copySign = (a, b) => (a < 0 || Object.is(a, -0)) === (b < 0 || Object.is(b, -0)) ? a : -a;
const stop = text => { throw new Error(text); };
const divide = (a, b) => b === 0 ? stop("division by zero") : a === -2147483648 && b === -1 ? stop("integer overflow") : a / b | 0;
const divide64 = (a, b) => b === 0n ? stop("division by zero") : i64(a / b) !== a / b ? stop("integer overflow") : a / b;

/// Ondalıktan tam sayıya; sat: sığmayan değer sınıra çekilir, yoksa hata
const toInt = (low, high, big, sat) => v => {
  const t = Math.trunc(v);
  if (!(t >= low && t < high)) {
    if (!sat) stop("the number does not fit");
    if (t !== t) return big ? 0n : 0;
    const edge = big ? (t < low ? BigInt(low) : BigInt(high) - 1n) : (t < low ? low : high - 1);
    return big ? i64(edge) : edge | 0;
  }
  return big ? i64(BigInt(t)) : t | 0;
};
const P31 = 2 ** 31, P32 = 2 ** 32, P63 = 2 ** 63, P64 = 2 ** 64;

const UNARY = {
  0x45: a => bit(a === 0), 0x50: a => bit(a === 0n),
  0x67: a => Math.clz32(a), 0x68: a => a ? 31 - Math.clz32(a & -a) : 32, 0x69: a => { let n = 0; for (a >>>= 0; a; a &= a - 1) n++; return n; },
  0x79: a => BigInt(a === 0n ? 64 : 64 - u64(a).toString(2).length),
  0x7a: a => { if (a === 0n) return 64n; let n = 0n; while (!(a >> n & 1n)) n++; return n; },
  0x7b: a => BigInt(u64(a).toString(2).replace(/0/g, "").length),
  0x8b: Math.abs, 0x8c: a => -a, 0x8d: Math.ceil, 0x8e: Math.floor, 0x8f: Math.trunc, 0x90: nearest, 0x91: a => Math.fround(Math.sqrt(a)),
  0x99: Math.abs, 0x9a: a => -a, 0x9b: Math.ceil, 0x9c: Math.floor, 0x9d: Math.trunc, 0x9e: nearest, 0x9f: Math.sqrt,
  0xa7: a => Number(BigInt.asIntN(32, a)),
  0xa8: toInt(-P31, P31), 0xa9: toInt(0, P32), 0xaa: toInt(-P31, P31), 0xab: toInt(0, P32),
  0xac: a => BigInt(a), 0xad: a => BigInt(a >>> 0),
  0xae: toInt(-P63, P63, true), 0xaf: toInt(0, P64, true), 0xb0: toInt(-P63, P63, true), 0xb1: toInt(0, P64, true),
  0xb2: Math.fround, 0xb3: a => Math.fround(a >>> 0), 0xb4: a => toSingle(a), 0xb5: a => toSingle(u64(a)), 0xb6: Math.fround,
  0xb7: a => a, 0xb8: a => a >>> 0, 0xb9: a => Number(a), 0xba: a => Number(u64(a)), 0xbb: a => a,
  0xbc: a => { scratch.setFloat32(0, a); return scratch.getInt32(0); }, 0xbd: a => { scratch.setFloat64(0, a); return scratch.getBigInt64(0); },
  0xbe: a => { scratch.setInt32(0, a); return scratch.getFloat32(0); }, 0xbf: a => { scratch.setBigInt64(0, a); return scratch.getFloat64(0); },
  0xc0: a => a << 24 >> 24, 0xc1: a => a << 16 >> 16,
  0xc2: a => BigInt.asIntN(8, a), 0xc3: a => BigInt.asIntN(16, a), 0xc4: a => BigInt.asIntN(32, a),
  0x100: toInt(-P31, P31, false, true), 0x101: toInt(0, P32, false, true), 0x102: toInt(-P31, P31, false, true), 0x103: toInt(0, P32, false, true),
  0x104: toInt(-P63, P63, true, true), 0x105: toInt(0, P64, true, true), 0x106: toInt(-P63, P63, true, true), 0x107: toInt(0, P64, true, true),
};

/// Int64 -> Single tek yuvarlamayla: 53 biti aşan kısım yalnızca "artan var" olarak eklenir
function toSingle(a) {
  const n = a < 0n ? -a : a, extra = BigInt(Math.max(0, n.toString(2).length - 50));
  const v = Math.fround(Number((n >> extra << 1n) | (n & ((1n << extra) - 1n) ? 1n : 0n)) * 2 ** (Number(extra) - 1));
  return a < 0n ? -v : v;
}

const rotate = (a, b) => (b &= 31) ? a << b | a >>> 32 - b : a;

const BINARY = {
  0x46: (a, b) => bit(a === b), 0x47: (a, b) => bit(a !== b), 0x48: (a, b) => bit(a < b), 0x49: (a, b) => bit(a >>> 0 < b >>> 0),
  0x4a: (a, b) => bit(a > b), 0x4b: (a, b) => bit(a >>> 0 > b >>> 0), 0x4c: (a, b) => bit(a <= b), 0x4d: (a, b) => bit(a >>> 0 <= b >>> 0),
  0x4e: (a, b) => bit(a >= b), 0x4f: (a, b) => bit(a >>> 0 >= b >>> 0),
  0x51: (a, b) => bit(a === b), 0x52: (a, b) => bit(a !== b), 0x53: (a, b) => bit(a < b), 0x54: (a, b) => bit(u64(a) < u64(b)),
  0x55: (a, b) => bit(a > b), 0x56: (a, b) => bit(u64(a) > u64(b)), 0x57: (a, b) => bit(a <= b), 0x58: (a, b) => bit(u64(a) <= u64(b)),
  0x59: (a, b) => bit(a >= b), 0x5a: (a, b) => bit(u64(a) >= u64(b)),
  0x6a: (a, b) => a + b | 0, 0x6b: (a, b) => a - b | 0, 0x6c: Math.imul, 0x6d: divide,
  0x6e: (a, b) => b ? (a >>> 0) / (b >>> 0) | 0 : stop("division by zero"), 0x6f: (a, b) => b ? a % b | 0 : stop("division by zero"),
  0x70: (a, b) => b ? (a >>> 0) % (b >>> 0) | 0 : stop("division by zero"),
  0x71: (a, b) => a & b, 0x72: (a, b) => a | b, 0x73: (a, b) => a ^ b, 0x74: (a, b) => a << b, 0x75: (a, b) => a >> b, 0x76: (a, b) => a >>> b | 0,
  0x77: rotate, 0x78: (a, b) => rotate(a, 32 - (b & 31)),
  0x7c: (a, b) => i64(a + b), 0x7d: (a, b) => i64(a - b), 0x7e: (a, b) => i64(a * b), 0x7f: divide64,
  0x80: (a, b) => b ? i64(u64(a) / u64(b)) : stop("division by zero"), 0x81: (a, b) => b ? a % b : stop("division by zero"),
  0x82: (a, b) => b ? i64(u64(a) % u64(b)) : stop("division by zero"),
  0x83: (a, b) => a & b, 0x84: (a, b) => a | b, 0x85: (a, b) => a ^ b, 0x86: (a, b) => i64(a << (b & 63n)), 0x87: (a, b) => a >> (b & 63n),
  0x88: (a, b) => i64(u64(a) >> (b & 63n)), 0x89: (a, b) => i64(u64(a) << (b & 63n) | u64(a) >> (64n - (b & 63n))),
  0x8a: (a, b) => i64(u64(a) >> (b & 63n) | u64(a) << (64n - (b & 63n))),
  0x92: (a, b) => Math.fround(a + b), 0x93: (a, b) => Math.fround(a - b), 0x94: (a, b) => Math.fround(a * b), 0x95: (a, b) => Math.fround(a / b),
  0x96: Math.min, 0x97: Math.max, 0x98: copySign,
  0xa0: (a, b) => a + b, 0xa1: (a, b) => a - b, 0xa2: (a, b) => a * b, 0xa3: (a, b) => a / b, 0xa4: Math.min, 0xa5: Math.max, 0xa6: copySign,
};
for (const from of [0x5b, 0x61]) // ondalık karşılaştırmalar: Single, Double
  [(a, b) => bit(a === b), (a, b) => bit(a !== b), (a, b) => bit(a < b), (a, b) => bit(a > b), (a, b) => bit(a <= b), (a, b) => bit(a >= b)]
    .forEach((f, i) => { BINARY[from + i] = f; });

class WasmRun {
  /// sp: yığın göstergesi; origin: sayfanın açıldığı an, 1970'ten beri ms
  constructor(code, memory, sp, origin) {
    Object.assign(this, { code, memory, origin, globals: [...code.globals], start: Date.now(), steps: 0, depth: 0 });
    this.globals[0] = sp;
  }

  external(f, args) {
    const { name } = this.code.imports[f];
    if (name.startsWith("wasmbuilder.now")) { const t = Date.now(); return t - new Date(t).getTimezoneOffset() * 60000; }
    if (name === "wasmbuilder.tz") return -new Date(args[0]).getTimezoneOffset();
    if (name === "wasmbuilder.tick" && this.origin) return performance.timeOrigin + performance.now() - this.origin;
    throw new Error("it calls JavaScript, which is not done while paused");
  }

  async call(f, args) {
    const { code, memory, globals } = this;
    if (f < code.imports.length) return this.external(f, args);
    if (++this.depth > MAX_DEPTH) throw new Error("it calls itself too deeply");
    const { ops, locals } = code.body(f), results = code.typeOf(f).r.length;
    const local = [...args, ...locals.map(t => t === 0x7e ? 0n : 0)], s = [];
    let labels = [], pc = 0;

    const branch = n => {
      if (n >= labels.length) return false; // fonksiyondan çıkış
      const l = labels[labels.length - 1 - n], loop = l.x[0] === 0x03, keep = loop ? l.x[3].params : l.x[3].results;
      s.splice(l.height, s.length - l.height - keep);
      labels.length -= loop ? n : n + 1;
      pc = loop ? l.at + 1 : l.x[1] + 1;
      return true;
    };

    for (;;) {
      if ((++this.steps & 0xffff) === 0 && Date.now() - this.start > MAX_TIME) throw new Error("it takes too long");
      if (pc >= ops.length) break;
      const x = ops[pc++], op = x[0];
      try {
        const load = LOADS[op];
        if (load) {
          const at = (s.pop() >>> 0) + x[1], from = at & (PAGE_SIZE - 1);
          if (from + load[0] <= PAGE_SIZE) s.push(load[1](memory.pages.get(at >>> PAGE_BITS) || await memory.load(Math.floor(at / PAGE_SIZE)), from));
          else s.push(load[1](new DataView((await memory.bytes(at, load[0])).buffer), 0));
          continue;
        }
        const store = STORES[op];
        if (store) {
          const v = s.pop(), at = (s.pop() >>> 0) + x[1], from = at & (PAGE_SIZE - 1);
          if (from + store[0] <= PAGE_SIZE) store[1](memory.pages.get(at >>> PAGE_BITS) || await memory.load(Math.floor(at / PAGE_SIZE)), from, v);
          else {
            const b = new Uint8Array(store[0]);
            store[1](new DataView(b.buffer), 0, v);
            await memory.write(at, b);
          }
          continue;
        }
        const binary = BINARY[op];
        if (binary) { const b = s.pop(); s.push(binary(s.pop(), b)); continue; }
        const unary = UNARY[op];
        if (unary) { s.push(unary(s.pop())); continue; }
        switch (op) {
          case 0x00: throw new Error("run-time error");
          case 0x01: break;
          case 0x02: case 0x03: case 0x06: labels.push({ x, at: pc - 1, height: s.length - x[3].params }); break;
          case 0x04:
            if (s.pop()) labels.push({ x, at: pc - 1, height: s.length - x[3].params });
            else if (x[2].length) {
              labels.push({ x, at: pc - 1, height: s.length - x[3].params });
              pc = x[2][0] + 1; // else
            } else pc = x[1] + 1;
            break;
          case 0x05: case 0x07: case 0x19: labels.pop(); pc = x[3][1] + 1; break; // önceki bölüm bitti
          case 0x08: throw new PascalRaise(s.pop());
          case 0x09: throw labels[labels.length - 1 - x[1]].caught;
          case 0x0b: labels.pop(); break;
          case 0x0c: if (!branch(x[1])) pc = ops.length; break;
          case 0x0d: if (s.pop() && !branch(x[1])) pc = ops.length; break;
          case 0x0e: { const i = s.pop() >>> 0; if (!branch(i < x[1].length ? x[1][i] : x[2])) pc = ops.length; break; }
          case 0x0f: pc = ops.length; break;
          case 0x10: case 0x11: {
            let target = x[1];
            if (op === 0x11) {
              target = code.table[s.pop()];
              const want = code.types[x[1]], have = target !== undefined && code.typeOf(target);
              if (!have || String(have.p) !== String(want.p) || String(have.r) !== String(want.r)) throw new Error("invalid function");
            }
            const t = code.typeOf(target), n = t.p.length;
            const v = await this.call(target, s.splice(s.length - n, n));
            if (t.r.length) s.push(v);
            break;
          }
          case 0x1a: s.pop(); break;
          case 0x1b: case 0x1c: { const c = s.pop(), b = s.pop(); if (!c) { s.pop(); s.push(b); } break; }
          case 0x20: s.push(local[x[1]]); break;
          case 0x21: local[x[1]] = s.pop(); break;
          case 0x22: local[x[1]] = s[s.length - 1]; break;
          case 0x23: s.push(globals[x[1]]); break;
          case 0x24: globals[x[1]] = s.pop(); break;
          case 0x3f: s.push(await memory.size()); break;
          case 0x40: s.push(await memory.grow(s.pop() >>> 0)); break;
          case 0x41: case 0x42: case 0x43: case 0x44: s.push(x[1]); break;
          case 0x10a: { const n = s.pop() >>> 0, from = s.pop() >>> 0, to = s.pop() >>> 0; await memory.write(to, await memory.bytes(from, n)); break; }
          case 0x10b: { const n = s.pop() >>> 0, v = s.pop(), to = s.pop() >>> 0; await memory.write(to, new Uint8Array(n).fill(v)); break; }
          default: throw new Error("unknown instruction " + op.toString(16));
        }
      } catch (e) {
        if (!(e instanceof PascalRaise)) throw e;
        // En içteki try; kendi catch bölümündeyken çıkan hata dıştakine gider
        let l;
        do l = labels.pop(); while (l && (l.x[0] !== 0x06 || l.caught || !l.x[2].length));
        if (!l) { this.depth--; throw e; }
        s.length = l.height;
        l.caught = e;
        labels.push(l);
        pc = l.x[2][0] + 1;
        if (ops[pc - 1][0] === 0x07) s.push(e.object);
      }
    }
    this.depth--;
    return results ? s.pop() : undefined;
  }
}

if (typeof module !== "undefined") module.exports = { WasmCode, WasmRun, ShadowMemory, PascalRaise }; // Node'da sınamak için
