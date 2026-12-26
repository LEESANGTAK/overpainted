// Drops the glyphs the web build never shows, so the first load is small.
//   node tools/subset-fonts.mjs <folder with the Galmuri .ttf files>     (overwrites them: used by .github/workflows/pages.yml)
// Galmuri11 and its Bold keep the characters found in the game's scripts and data. Galmuri9 also keeps every
// Hangul syllable and the scripts below, because it shows the name a tester types.
// Glyph ids stay as they are: a dropped glyph loses its outline and its character, nothing else moves.
import { readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const range = (a, b) => Array.from({ length: b - a + 1 }, (_, i) => a + i);
const ALWAYS = [...range(0x20, 0x7e), ...range(0xa0, 0xff), ...range(0x2010, 0x2026)];
const NAMES = [...range(0x100, 0x24f), ...range(0x370, 0x3ff), ...range(0x400, 0x4ff), // Latin, Greek, Cyrillic
  ...range(0x3000, 0x30ff), ...range(0x3130, 0x318f), ...range(0xac00, 0xd7a3)]; // kana, Hangul

/** Every character in the game's scripts and shipped data (comments too: a few glyphs more, none missed). */
export function gameChars(root = ROOT) {
  const set = new Set(ALWAYS);
  const read = (dir, ext) => {
    for (const e of readdirSync(dir, { withFileTypes: true })) {
      if (e.isDirectory()) read(join(dir, e.name), ext);
      else if (e.name.endsWith(ext)) for (const ch of readFileSync(join(dir, e.name), 'utf8')) set.add(ch.codePointAt(0));
    }
  };
  read(join(root, 'godot/scripts'), '.gd');
  read(join(root, 'godot/data'), '.json');
  return set;
}

export const keepFor = (file, root = ROOT) => {
  const set = gameChars(root);
  if (file === 'Galmuri9.ttf') NAMES.forEach((c) => set.add(c));
  return set;
};

function tablesOf(b) {
  const t = {};
  for (let i = 0; i < b.readUInt16BE(4); i++) {
    const o = 12 + 16 * i;
    const at = b.readUInt32BE(o + 8);
    t[b.toString('latin1', o, o + 4)] = b.subarray(at, at + b.readUInt32BE(o + 12));
  }
  return t;
}

/** character -> glyph, from the font's cmap (format 4 or 12). */
export function charMap(font) {
  const c = tablesOf(font).cmap;
  const map = new Map();
  for (let i = 0; i < c.readUInt16BE(2); i++) {
    if (c.readUInt16BE(4 + 8 * i) !== 3) continue;
    const s = c.subarray(c.readUInt32BE(8 + 8 * i));
    const format = s.readUInt16BE(0);
    if (format === 12) {
      for (let g = 0; g < s.readUInt32BE(12); g++) {
        const o = 16 + 12 * g;
        for (let ch = s.readUInt32BE(o); ch <= s.readUInt32BE(o + 4); ch++) map.set(ch, s.readUInt32BE(o + 8) + ch - s.readUInt32BE(o));
      }
    } else if (format === 4) {
      const n = s.readUInt16BE(6) / 2;
      for (let k = 0; k < n; k++) {
        const end = s.readUInt16BE(14 + 2 * k);
        const start = s.readUInt16BE(16 + 2 * n + 2 * k);
        const delta = s.readUInt16BE(16 + 4 * n + 2 * k);
        const ro = 16 + 6 * n + 2 * k;
        const off = s.readUInt16BE(ro);
        for (let ch = start; ch <= end && ch !== 0xffff; ch++) {
          let g = ch;
          if (off) g = s.readUInt16BE(ro + off + 2 * (ch - start));
          if (off && g === 0) continue;
          g = (g + delta) & 0xffff;
          if (g) map.set(ch, g);
        }
      }
    }
  }
  return map;
}

const pad4 = (b) => (b.length % 4 ? Buffer.concat([b, Buffer.alloc(4 - (b.length % 4))]) : b);
const checksum = (b) => {
  let s = 0;
  for (let i = 0; i < b.length; i += 4) s = (s + b.readUInt32BE(i)) >>> 0;
  return s;
};

export function subset(font, keep) {
  const t = { ...tablesOf(font) };
  const count = t.maxp.readUInt16BE(4);
  const long = t.head.readInt16BE(50) === 1;
  const at = (g) => (long ? t.loca.readUInt32BE(4 * g) : 2 * t.loca.readUInt16BE(2 * g));
  const all = charMap(font);
  if (!all.size) throw new Error('no character map found');
  const kept = new Map([...all].filter(([ch]) => keep.has(ch)).sort((a, b) => a[0] - b[0]));

  // the glyphs to keep: those characters', every glyph no character names (.notdef, alternates), their parts
  const named = new Set(all.values());
  const glyphs = new Set(kept.values());
  for (let g = 0; g < count; g++) if (!named.has(g)) glyphs.add(g);
  const todo = [...glyphs];
  while (todo.length) {
    const g = todo.pop();
    const d = t.glyf.subarray(at(g), at(g + 1));
    if (d.length < 10 || d.readInt16BE(0) >= 0) continue;
    for (let o = 10, flags = 0x20; flags & 0x20;) {
      flags = d.readUInt16BE(o);
      const part = d.readUInt16BE(o + 2);
      if (!glyphs.has(part)) { glyphs.add(part); todo.push(part); }
      o += 4 + (flags & 1 ? 4 : 2) + (flags & 8 ? 2 : flags & 0x40 ? 4 : flags & 0x80 ? 8 : 0);
    }
  }

  const parts = [];
  const loca = Buffer.alloc(4 * (count + 1));
  let size = 0;
  for (let g = 0; g < count; g++) {
    loca.writeUInt32BE(size, 4 * g);
    if (!glyphs.has(g)) continue;
    const d = pad4(t.glyf.subarray(at(g), at(g + 1)));
    parts.push(d);
    size += d.length;
  }
  loca.writeUInt32BE(size, 4 * count);
  t.glyf = Buffer.concat(parts);
  t.loca = loca;
  t.head = Buffer.from(t.head);
  t.head.writeInt16BE(1, 50);
  t.head.writeUInt32BE(0, 8);

  const groups = [];
  for (const [ch, g] of kept) {
    const last = groups.at(-1);
    if (last && ch === last[1] + 1 && g === last[2] + ch - last[0]) last[1] = ch;
    else groups.push([ch, ch, g]);
  }
  const cmap = Buffer.alloc(28 + 12 * groups.length);
  cmap.writeUInt16BE(1, 2);
  cmap.writeUInt16BE(3, 4);
  cmap.writeUInt16BE(10, 6);
  cmap.writeUInt32BE(12, 8);
  cmap.writeUInt16BE(12, 12);
  cmap.writeUInt32BE(16 + 12 * groups.length, 16);
  cmap.writeUInt32BE(groups.length, 24);
  groups.forEach((g, i) => g.forEach((v, k) => cmap.writeUInt32BE(v, 28 + 12 * i + 4 * k)));
  t.cmap = cmap;

  t.post = Buffer.from(t.post.subarray(0, 32)); // without the glyph names
  t.post.writeUInt32BE(0x00030000, 0);

  const tags = Object.keys(t).sort();
  const header = Buffer.alloc(12 + 16 * tags.length);
  const log = Math.floor(Math.log2(tags.length));
  header.writeUInt32BE(font.readUInt32BE(0), 0);
  header.writeUInt16BE(tags.length, 4);
  header.writeUInt16BE(16 * 2 ** log, 6);
  header.writeUInt16BE(log, 8);
  header.writeUInt16BE(16 * tags.length - 16 * 2 ** log, 10);
  let offset = header.length;
  let headAt = 0;
  const body = tags.map((tag, i) => {
    const d = pad4(t[tag]);
    const o = 12 + 16 * i;
    header.write(tag, o, 'latin1');
    header.writeUInt32BE(checksum(d), o + 4);
    header.writeUInt32BE(offset, o + 8);
    header.writeUInt32BE(t[tag].length, o + 12);
    if (tag === 'head') headAt = offset;
    offset += d.length;
    return d;
  });
  const out = Buffer.concat([header, ...body]);
  out.writeUInt32BE((0xb1b0afba - checksum(out)) >>> 0, headAt + 8);
  return out;
}

if (process.argv[1] && fileURLToPath(import.meta.url).toLowerCase() === process.argv[1].replace(/\//g, process.platform === 'win32' ? '\\' : '/').toLowerCase()) {
  const dir = process.argv[2];
  if (!dir) {
    console.error('usage: node tools/subset-fonts.mjs <folder with the Galmuri .ttf files>  (overwrites them)');
    process.exit(1);
  }
  for (const file of ['Galmuri11.ttf', 'Galmuri11-Bold.ttf', 'Galmuri9.ttf']) {
    const path = join(dir, file);
    const before = readFileSync(path);
    const after = subset(before, keepFor(file));
    writeFileSync(path, after);
    console.log(`${file}: ${charMap(before).size} -> ${charMap(after).size} characters, ${before.length} -> ${after.length} bytes`);
  }
}
