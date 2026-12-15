// Shared pixel kit for the chapter/level select mockups (soulselect A, B, C), 2026-12-16.
// Concept (designer, 2026-12-14): the select screen should tell "the shaman breaks soulstones to free good spirits".
// Same rules as the play screen: one fixed 256x160 art-pixel screen at a whole-number scale, ordered (Bayer) dither
// for light and fades, Bresenham lightning, sprites from ../soulstone4/assets (pixelbanana). No words in the frame.
// Region backdrops are code stand-ins (to be painted with pixelbanana once a direction is chosen).

export const FW = 256, FH = 160;
export const SPIRIT = [
  ['#6e1c1c', '#c8402a', '#ff8a4a', '#ffd9a0'], // 0 fire
  ['#1b3a80', '#3a78dc', '#7cc0ff', '#dcf4ff'], // 1 ice-blue
  ['#7a4e10', '#d29420', '#ffd04a', '#fff4b8'], // 2 storm-yellow
  ['#185c34', '#36a656', '#7ee68a', '#dcffd4'], // 3 nature-green
  ['#5a1a6a', '#a33cc0', '#e080ff', '#f8dcff'], // 4 violet
  ['#0f5a5a', '#22a0a0', '#66e0d8', '#d8fff8'], // 5 teal
];
export const BOLT = { core: '#f4fbff', glow: '#7cc0ff', deep: '#3a5fbf' };
export const GOLD = ['#6b5a36', '#b8954a', '#e8c77a', '#fff0c0'];
const BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]];
export const dith = (x, y, k) => BAYER[y & 3][x & 3] < k * 16;

// ---- the demo's five chapters as five regions (chapter ids from levels/prototype.json, level counts as there)
// spirit: the colour of the spirits freed there (one per region, so a region reads by its colour)
export const REGIONS = [
  { id: 'solvent', n: 10, spirit: 3, kind: 'forest', sky: ['#070a14', '#0b1220', '#101c2c', '#14263a'], far: '#0e1a24', farHi: '#16283a', mid: '#08110f', ground: ['#121c14', '#18261a', '#1e301e', '#243822'], speck: ['#2c4228', '#101810'], stars: true },
  { id: 'shield', n: 5, spirit: 5, kind: 'marsh', sky: ['#070c10', '#0b1618', '#10201f', '#162a27'], far: '#0e1a18', farHi: '#1a2c28', mid: '#091210', ground: ['#0f1a18', '#132220', '#172a26', '#1c322c'], speck: ['#24403a', '#0a1412'], water: ['#0a1418', '#14303a', '#2a5a64'], stars: true },
  { id: 'coat', n: 5, spirit: 1, kind: 'snow', sky: ['#080c1e', '#0e1630', '#162248', '#22305e'], far: '#26305a', farHi: '#8a98c8', mid: '#1a2244', ground: ['#3a4672', '#46548a', '#5262a0', '#5e70b0'], speck: ['#8090c8', '#2e3a62'], stars: true },
  { id: 'under', n: 5, spirit: 4, kind: 'cave', sky: ['#06040a', '#0a0612', '#0e0a1a', '#140e22'], far: '#1a1228', farHi: '#2a1e3c', mid: '#0c0814', ground: ['#160f20', '#1c1428', '#221a30', '#2a2038'], speck: ['#3a2c4c', '#0e0a14'], stars: false },
  { id: 'mix', n: 6, spirit: 2, kind: 'canyon', sky: ['#120a16', '#2a1222', '#4a1e26', '#7a3428'], far: '#2a1420', farHi: '#5a2a26', mid: '#1a0c14', ground: ['#2a1a1c', '#362220', '#422a24', '#4e3428'], speck: ['#5e4030', '#1e1214'], stars: true },
];

let g = null;
export const px = (x, y, col) => { g.fillStyle = col; g.fillRect(x | 0, y | 0, 1, 1); };
export const mk = (w, h, f) => { const c = document.createElement('canvas'); c.width = w; c.height = h; const x = c.getContext('2d'); f(x, (a, b, col) => { x.fillStyle = col; x.fillRect(a, b, 1, 1); }); return c; };
let seed = 7; export const srand = s => { seed = s; }; export const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
const SLOW = Number(new URLSearchParams(location.search).get('slow')) || 1;
export const now = () => performance.now() / 1000 / SLOW;
export const wait = s => new Promise(r => setTimeout(r, s * 1000 * SLOW));

// ---- the frame: 256x160 at a whole-number scale, letterboxed
export const S = { P: 1, FX: 0, FY: 0, dpr: 1, flash: 0, shake: 0, wipe: 0 };
export function stage() {
  const frame = document.getElementById('frame'), cv = document.getElementById('cv');
  g = cv.getContext('2d'); cv.width = FW; cv.height = FH;
  function layout() {
    const dpr = devicePixelRatio || 1, raw = Math.min(innerWidth * dpr / FW, innerHeight * dpr / FH), P = raw >= 1 ? Math.floor(raw) : raw;
    const cw = FW * P / dpr, ch = FH * P / dpr;
    Object.assign(S, { P, dpr, FX: Math.round((innerWidth - cw) / 2), FY: Math.round((innerHeight - ch) / 2) });
    Object.assign(frame.style, { left: S.FX + 'px', top: S.FY + 'px', width: cw + 'px', height: ch + 'px' });
    cv.style.width = cw + 'px'; cv.style.height = ch + 'px'; g.imageSmoothingEnabled = false;
  }
  addEventListener('resize', layout); layout();
  return g;
}
export const toBuf = (cx, cy) => [(cx - S.FX) * S.dpr / S.P, (cy - S.FY) * S.dpr / S.P];

// ---- sprites (pixelbanana, from mockup 4)
const loadImg = n => new Promise(r => { const i = new Image(); i.onload = () => r(i); i.onerror = () => r(null); i.src = `../soulstone4/assets/${n}`; });
const asCanvas = img => mk(img.width, img.height, x => x.drawImage(img, 0, 0));
const [slabImg, cryImg, rockImg] = await Promise.all(['slab.png', 'crystal.png', 'rock.png'].map(loadImg));
export const SLAB = asCanvas(slabImg), ROCK = asCanvas(rockImg);
export const SLAB_TOP = Math.round(SLAB.height * 0.42); // from the sprite's top to the middle of its top face
export const drawSlab = (cx, cy) => g.drawImage(SLAB, cx - (SLAB.width >> 1), cy - SLAB_TOP);

// the crystal as a shade map: -2 outline, -3 gleam, 0..3 shade of the spirit inside, -1 transparent
function mapFromImage(img) {
  const d = asCanvas(img).getContext('2d').getImageData(0, 0, img.width, img.height).data, m = [];
  for (let y = 0; y < img.height; y++) { m.push([]); for (let x = 0; x < img.width; x++) {
    const i = (y * img.width + x) * 4; if (d[i + 3] < 128) { m[y].push(-1); continue; }
    const l = (d[i] * 0.3 + d[i + 1] * 0.59 + d[i + 2] * 0.11) / 255; m[y].push(l < 0.16 ? -2 : l > 0.97 ? -3 : l); } }
  const ls = [...new Set(m.flat().filter(v => v >= 0 && v < 1))].sort((a, b) => a - b);
  return m.map(r => r.map(v => v >= 0 && v < 1 ? Math.min(3, Math.floor(ls.indexOf(v) * 4 / ls.length)) : v));
}
const CRY = mapFromImage(cryImg);
export const CH = CRY.length, CW = CRY[0].length, SINK = Math.round(CH * 0.4), HR = CW / 2 + 2.5;
const VIS_MID = (CH - SINK) / 2;
const GLASS = ['#1e2030', '#33374a', '#555b72', '#8a92aa'];

function hole(cx, cy) { for (let y = -4; y <= 4; y++) for (let x = -10; x <= 10; x++) { const e = Math.abs(x) / HR + Math.abs(y) / (HR / 2.4); if (e <= 1) px(cx + x, cy + y, e > 0.72 ? '#3c3f4d' : '#0b0a10'); } }
function lip(cx, cy) { for (let x = -Math.floor(HR) + 1; x <= Math.floor(HR) - 1; x++) px(cx + x, cy + 2, Math.abs(x) > HR - 3 ? '#3c3f4d' : '#7a7f93'); }
// a whole soulstone, its spirit (colour ci) swirling inside; (cx, cy) = the middle of its slab's top face
export function drawCrystal(cx, cy, ci, t, ph = 0, lift = 0, collect = null) {
  if (!collect) hole(cx, cy + 1);
  const x0 = cx - (CW >> 1), y0 = cy + 1 + SINK - CH - lift, put = collect ?? px;
  for (let y = 0; y < CH; y++) for (let x = 0; x < CW; x++) {
    const s = CRY[y][x]; if (s === -1 || y0 + y > cy + 2) continue;
    if (s === -2) { put(x0 + x, y0 + y, '#140c1c'); continue; }
    if (s === -3) { put(x0 + x, y0 + y, '#ffffff'); continue; }
    const n = Math.sin(x * 1.1 + t * 2.2 + ph) * Math.sin(y * 0.7 - t * 1.8 + ph * 1.7) + 0.5 * Math.sin((x + y) * 0.9 + t * 3);
    put(x0 + x, y0 + y, SPIRIT[ci][Math.max(0, Math.min(3, s + (n > 0.55 ? 1 : n < -0.45 ? -1 : 0)))]);
  }
  if (!collect) lip(cx, cy + 1);
}
// what is left after the spirit is out: the crystal's foot, clear glass, broken off unevenly
export function drawStump(cx, cy) {
  hole(cx, cy + 1);
  const x0 = cx - (CW >> 1), y0 = cy + 1 + SINK - CH;
  for (let y = 0; y < CH; y++) for (let x = 0; x < CW; x++) {
    const s = CRY[y][x], sy = y0 + y; if (s === -1 || sy > cy + 2 || sy < cy - 1 - ((x * 7 + 3) % 3)) continue;
    px(x0 + x, sy, s === -2 ? '#140c1c' : GLASS[s < 0 ? 3 : s]);
  }
  lip(cx, cy + 1);
}
// the gold diamond round a slab's top face (the cursor, as on the board)
export function ring(cx, cy, t) {
  const on = ((t * 3) | 0) % 2;
  for (let i = -13; i <= 13; i++) { const dy = Math.round((13 - Math.abs(i)) / 2); for (const s of [-1, 1]) px(cx + i, cy + s * dy, (i & 1) ? GOLD[2] : GOLD[on ? 3 : 2]); }
}
// a freed spirit: a small bright mote with a dithered halo, flickering
export function drawWisp(x, y, ci, t, ph = 0, big = false) {
  const c = SPIRIT[ci]; x = Math.round(x); y = Math.round(y);
  const R = big ? 5.5 : 4;
  for (let j = -6; j <= 6; j++) for (let i = -6; i <= 6; i++) { const r = Math.hypot(i, j); if (r > R || r < 1.5) continue; if (dith(x + i, y + j, (1 - r / R) * 0.8)) px(x + i, y + j, c[1]); }
  for (const [i, j] of [[0, -1], [-1, 0], [1, 0], [0, 1]]) px(x + i, y + j, c[2]);
  if (big) for (const [i, j] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) px(x + i, y + j, c[2]);
  px(x, y, Math.sin(t * 9 + ph) > 0.7 ? '#ffffff' : c[3]);
}
// a soft dithered pool of a spirit's light on the ground
export function glow(cx, cy, ci, k, rx = 12, ry = 5.5) {
  const c = SPIRIT[ci];
  for (let j = -Math.ceil(ry); j <= ry; j++) for (let i = -Math.ceil(rx); i <= rx; i++) { const r = Math.hypot(i / rx, j / ry); if (r > 1) continue; if (dith(cx + i, cy + j, k * (1 - r) * 1.6)) px(cx + i, cy + j, c[r < 0.35 ? 2 : 1]); }
}

// ---- lightning (jagged polylines, Bresenham) and pixel particles, as in mockup 4
let bolts = [], parts = [], rises = [];
function jagged(x1, y1, x2, y2, rough, depth) {
  let pts = [[x1, y1], [x2, y2]];
  for (let d = 0; d < depth; d++) { const nx = [pts[0]];
    for (let i = 1; i < pts.length; i++) { const [ax, ay] = pts[i - 1], [bx, by] = pts[i], L = Math.hypot(bx - ax, by - ay) || 1, o = (Math.random() - 0.5) * L * rough * 2;
      nx.push([(ax + bx) / 2 - (by - ay) / L * o, (ay + by) / 2 + (bx - ax) / L * o], pts[i]); }
    pts = nx; rough *= 0.9; }
  return pts.map(([x, y]) => [Math.round(x), Math.round(y)]);
}
export function line(x0, y0, x1, y1, col) {
  x0 = Math.round(x0); y0 = Math.round(y0); x1 = Math.round(x1); y1 = Math.round(y1);
  const dx = Math.abs(x1 - x0), dy = -Math.abs(y1 - y0), sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1; let e = dx + dy;
  g.fillStyle = col;
  for (let k = 0; k < 3000; k++) { g.fillRect(x0, y0, 1, 1); if (x0 === x1 && y0 === y1) break; const e2 = 2 * e; if (e2 >= dy) { e += dy; x0 += sx; } if (e2 <= dx) { e += dx; y0 += sy; } }
}
const polyline = (pts, col, off = [0, 0]) => { for (let i = 1; i < pts.length; i++) line(pts[i - 1][0] + off[0], pts[i - 1][1] + off[1], pts[i][0] + off[0], pts[i][1] + off[1], col); };
export function addBolt(x1, y1, x2, y2, o = {}) {
  const pts = jagged(x1, y1, x2, y2, o.rough ?? 0.13, o.depth ?? 6);
  bolts.push({ pts, t0: now(), life: o.life ?? 0.3, thick: o.thick ?? true });
  for (let k = 0; k < (o.branches ?? 0); k++) {
    const i = 3 + ((Math.random() * (pts.length - 6)) | 0), [bx, by] = pts[i], ang = Math.atan2(y2 - y1, x2 - x1) + (Math.random() - 0.5) * 1.8, len = Math.hypot(x2 - x1, y2 - y1) * (0.08 + Math.random() * 0.15);
    bolts.push({ pts: jagged(bx, by, bx + Math.cos(ang) * len, by + Math.sin(ang) * len, 0.25, 3), t0: now(), life: (o.life ?? 0.3) * 0.6, thick: false });
  }
}
export function spawn(p) { parts.push(Object.assign({ t0: now(), vx: 0, vy: 0, ax: 0, ay: 0, size: 1, life: 1, cols: ['#fff'], curl: 0, ph: Math.random() * 6, floor: 1e9 }, p)); }
export function burst(x, y, cols, n, sp = 70) { for (let i = 0; i < n; i++) { const a = Math.random() * Math.PI * 2, v = sp * (0.3 + Math.random());
  spawn({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v - sp * 0.5, ay: 180, life: 0.4 + Math.random() * 0.4, cols }); } }
// a spirit leaving its stone: pixel smoke spiralling up, light to dark
export function rise(x, y, ci, height = 34) {
  const c = SPIRIT[ci];
  rises.push({ x, y, c, t0: now(), dur: 1.0, side: Math.random() < 0.5 ? 1 : -1, acc: 0, height });
  for (let i = 0; i < 6; i++) spawn({ x: x + (Math.random() - 0.5) * 6, y, vx: (Math.random() - 0.5) * 10, vy: -25 - Math.random() * 30, life: 1.4 + Math.random(), cols: [c[3], c[2]], curl: 30 });
}
// a moving wisp leaves a short trail of motes
export function trail(x, y, ci, rate, dt) {
  if (Math.random() < rate * dt) { const c = SPIRIT[ci]; spawn({ x: x + (Math.random() - 0.5) * 2, y: y + 1, vx: (Math.random() - 0.5) * 4, vy: 3 + Math.random() * 4, life: 0.5 + Math.random() * 0.4, cols: [c[2], c[1], c[0]] }); }
}
// the stone's own pixels, in 2x2 chunks, thrown out and bouncing on the slab
export function shatter(cx, cy, ci) {
  const chunks = new Map();
  drawCrystal(cx, cy, ci, now(), 0, 0, (x, y, col) => { const key = `${x >> 1},${y >> 1}`; if (!chunks.has(key)) chunks.set(key, { x: x & ~1, y: y & ~1, col }); });
  for (const ch of chunks.values()) { const dx = ch.x - cx, v = 30 + Math.random() * 50;
    spawn({ x: ch.x + 1, y: ch.y + 1, vx: dx * 4 + (Math.random() - 0.5) * 40, vy: -v + (ch.y - cy) * 2, ay: 260, size: 2, life: 1.0 + Math.random() * 0.5, cols: [ch.col], floor: cy + 2 + (Math.random() * 6 | 0) - 2, blink: true }); }
}
// bolts and particles, drawn in the caller's coordinates (inside its camera translate)
export function drawFx(t, dt) {
  rises = rises.filter(s => t < s.t0 + s.dur);
  for (const s of rises) { const k = (t - s.t0) / s.dur; s.acc += dt * 40;
    const hx = s.x + Math.cos(k * 9 * s.side) * 5 * (1 - k * 0.4), hy = s.y - k * s.height;
    for (; s.acc >= 1; s.acc--) spawn({ x: hx + (Math.random() - 0.5) * 3, y: hy, vx: Math.sin(k * 9) * 6 * s.side, vy: -10 - Math.random() * 8, size: Math.random() < 0.5 ? 2 : 3,
      life: 0.8 + Math.random() * 0.5, cols: [s.c[3], s.c[2], s.c[2], s.c[1], s.c[0]], curl: 25 * s.side }); }
  parts = parts.filter(p => t < p.t0 + p.life);
  for (const p of parts) {
    const age = t - p.t0, k = age / p.life;
    p.vx += p.ax * dt; p.vy += p.ay * dt; if (p.curl) p.vx += Math.sin(age * 3 + p.ph) * p.curl * dt;
    p.x += p.vx * dt; p.y += p.vy * dt;
    if (p.y > p.floor && p.vy > 0) { p.y = p.floor; p.vy *= -0.3; p.vx *= 0.5; }
    if (p.blink && k > 0.75 && ((age * 20) | 0) % 2) continue;
    g.fillStyle = p.cols[Math.min(p.cols.length - 1, (k * p.cols.length) | 0)];
    g.fillRect(Math.round(p.x - p.size / 2), Math.round(p.y - p.size / 2), p.size, p.size);
  }
  bolts = bolts.filter(b => t < b.t0 + b.life);
  for (const b of bolts) { const age = t - b.t0;
    if (age > b.life * 0.4 && ((age * 30) | 0) % 2) continue;
    if (b.thick && age < b.life * 0.6) for (const off of [[-1, 0], [1, 0], [0, -1], [0, 1]]) polyline(b.pts, BOLT.glow, off);
    polyline(b.pts, BOLT.core); }
}
// screen-wide: the strike's flash and the dither wipe between screens
export function drawScreenFx(dt) {
  if (S.flash > 0) { g.globalAlpha = S.flash; g.fillStyle = '#c8dcff'; g.fillRect(0, 0, FW, FH); g.globalAlpha = 1; S.flash = Math.max(0, S.flash - dt * 4); }
  if (S.wipe > 0) { g.fillStyle = '#05060a'; for (let y = 0; y < FH; y++) for (let x = 0; x < FW; x++) if (dith(x, y, S.wipe)) g.fillRect(x, y, 1, 1); S.wipe = Math.max(0, S.wipe - dt * 2.4); }
}
export function shakeOffset(dt) {
  if (S.shake <= 0) return [0, 0];
  S.shake = Math.max(0, S.shake - dt * 2.5);
  return [Math.round((Math.random() - 0.5) * S.shake * 6), Math.round((Math.random() - 0.5) * S.shake * 4)];
}
// the strike that frees a stone: bolt, flash, shatter, the spirit out. `freed` runs at the moment it breaks.
export async function strike(cx, cy, ci, freed, height = 34) {
  sfx('bolt'); addBolt(cx + Math.round((Math.random() - 0.5) * 70), -4, cx, cy - 6, { life: 0.34, branches: 4, depth: 7 });
  S.flash = 0.35; S.shake = 0.5; burst(cx, cy - 4, [BOLT.core, BOLT.glow, BOLT.deep], 18, 80);
  await wait(0.09);
  shatter(cx, cy, ci); sfx('shatter', 0.9); freed();
  rise(cx, cy - 4, ci, height); sfx('spirit', 0.8, 0.1);
  await wait(0.5);
}
// a bolt on a stone already freed (replaying a board): no break, the stump just takes the hit
export function strikeStump(cx, cy) {
  sfx('bolt', 0.6); addBolt(cx + Math.round((Math.random() - 0.5) * 50), -4, cx, cy - 2, { life: 0.25, branches: 2, depth: 6 });
  S.flash = 0.15; S.shake = 0.25; burst(cx, cy - 1, [BOLT.core, BOLT.glow], 10, 50);
}

// ---- region backdrops (code stand-ins): sky bands, a far and a near silhouette, the ground; all dithered
const noise = (x, s) => Math.sin(x * 0.031 + s) * 0.5 + Math.sin(x * 0.073 + s * 2.1) * 0.3 + Math.sin(x * 0.17 + s * 3.7) * 0.2;
function silhouette(kind, x, layer, s) { // height above the horizon at column x (world px)
  const n = noise(x * (layer ? 1.4 : 1), s + layer * 9);
  switch (kind) {
    case 'forest': { // a treeline, then pines standing out of it
      let h = (layer ? 10 : 16) + n * 4;
      const step = layer ? 9 : 13, k = Math.floor((x + s * 31) / step), c = k * step - s * 31 + step / 2, th = (layer ? 20 : 30) + ((k * 7919) % 13) * (layer ? 1.2 : 1.6);
      const w = th * 0.32, dx = Math.abs(x - c); if (dx < w) h = Math.max(h, th - dx / w * th * 0.85 - (Math.floor(dx) % 3 === 2 ? 2 : 0));
      return h;
    }
    case 'marsh': { let h = (layer ? 4 : 9) + n * 3; const k = Math.floor((x + s * 17) / 23); if (!layer && (k * 31) % 5 === 0) { const c = k * 23 - s * 17 + 11, dx = Math.abs(x - c); if (dx < 1) h = 26 + (k % 3) * 4; else if (dx < 5 && Math.abs(dx - 3) < 1) h = Math.max(h, 18); } return h; }
    case 'snow': { let h = 0; for (let p = -3; p <= 3; p++) { const k = Math.floor(x / 60) + p, c = k * 60 + ((k * 7919) % 30), ph = (layer ? 22 : 46) + ((k * 104729) % 23); h = Math.max(h, ph - Math.abs(x - c) * (layer ? 0.9 : 0.75)); } return h + n * 3; }
    case 'cave': { const k = Math.floor((x + s * 13) / 37); if ((k * 13) % 3 === 0) { const c = k * 37 - s * 13 + 18, dx = Math.abs(x - c), w = 5 + (k % 3); if (dx < w) return (layer ? 28 : 60) - (dx > w - 2 ? 3 : 0) - (Math.floor(x) % 4 === 0 ? 2 : 0); } return (layer ? 3 : 5) + n * 2; }
    case 'canyon': { const k = Math.floor((x + s * 7) / 70), base = (layer ? 12 : 34) + ((k * 7919) % 3) * 8, e = ((x + s * 7) % 70 + 70) % 70; return e < 8 ? base * e / 8 + n * 2 : e > 58 ? base * (70 - e) / 12 + n * 2 : base + n * 1.5; }
  }
  return 0;
}
// one region's backdrop, w px wide, the horizon at `hz`; x0 = its left edge in world px (so neighbours continue)
export function regionScene(R, w, hz, x0 = 0, s = 1, sil = 1) { // sil: scales the silhouettes' height (lower = more sky)
  srand(97 + s * 131);
  return mk(w, FH, (x, p) => {
    const sky = R.sky, gr = R.ground;
    for (let y = 0; y < FH; y++) for (let i = 0; i < w; i++) {
      const X = x0 + i;
      if (y < hz) { const k = y / hz * (sky.length - 1), a = Math.floor(k); p(i, y, dith(X, y, k - a) ? sky[Math.min(sky.length - 1, a + 1)] : sky[a]); }
      else { const k = (y - hz) / (FH - hz) * (gr.length - 1), a = Math.floor(k); p(i, y, dith(X, y, k - a) ? gr[Math.min(gr.length - 1, a + 1)] : gr[a]); }
    }
    if (R.stars) for (let k = 0; k < w * hz / 90; k++) { const a = rnd() * w | 0, b = rnd() * (hz - 12) | 0; p(a, b, rnd() < 0.2 ? '#c8d0ff' : '#5a6488'); }
    if (R.kind === 'canyon') for (let i = 0; i < w; i++) for (let y = hz - 46; y < hz - 30; y++) if (dith(x0 + i, y, 0.3 * (1 - Math.abs(y - hz + 38) / 8))) p(i, y, '#9a4a2c'); // the last of the sun
    for (let layer = 0; layer < 2; layer++) {
      const col = layer ? R.mid : R.far;
      for (let i = 0; i < w; i++) { const X = x0 + i, h = Math.round(silhouette(R.kind, X, layer, s) * (layer ? 0.75 : 1) * sil), top = hz - h + (layer ? 3 : 0);
        for (let y = Math.max(0, top); y < hz + (layer ? 3 : 1); y++) p(i, y, col);
        if (!layer && R.kind === 'snow') for (let y = top; y < top + 7 && y < hz; y++) if (dith(X, y, 1 - (y - top) / 7)) p(i, y, R.farHi);
        else if (!layer && top < hz) p(i, top, R.farHi); }
    }
    if (R.kind === 'cave') for (let i = 0; i < w; i++) { const X = x0 + i, k = Math.floor(X / 9), len = 4 + ((k * 7919) % 9) + (X % 9 === 4 ? 6 : 0) - Math.abs(X % 9 - 4); for (let y = 0; y < len; y++) p(i, y, y === len - 1 ? '#2a1e3c' : '#05030a'); }
    // ground texture: specks, and the region's own marks
    for (let k = 0; k < w * (FH - hz) / 14; k++) { const a = rnd() * w | 0, b = hz + 2 + (rnd() * (FH - hz - 2) | 0); p(a, b, R.speck[rnd() < 0.6 ? 0 : 1]); }
    if (R.kind === 'forest') for (let k = 0; k < w / 3; k++) { const a = rnd() * w | 0, b = hz + 4 + (rnd() * (FH - hz - 4) | 0); p(a, b, '#2e4a2a'); p(a + 1, b - 1, '#36562e'); p(a - 1, b - 1, '#2e4a2a'); }
    if (R.kind === 'marsh') for (let k = 0; k < w / 40; k++) { const a = rnd() * w | 0, b = hz + 8 + (rnd() * (FH - hz - 16) | 0), L = 10 + rnd() * 26 | 0;
      for (let j = 0; j < 4; j++) for (let i = -L; i <= L; i++) if (Math.abs(i) / L + j / 4 < 1) p(a + i, b + j, j === 0 && (i & 3) === 0 ? R.water[2] : R.water[j ? 0 : 1]); }
    if (R.kind === 'snow') for (let k = 0; k < w / 4; k++) { const a = rnd() * w | 0, b = hz + 3 + (rnd() * (FH - hz - 3) | 0); p(a, b, '#a8b8e8'); }
    if (R.kind === 'cave') for (let k = 0; k < w / 30; k++) { const a = rnd() * w | 0, b = hz + 6 + (rnd() * (FH - hz - 8) | 0); p(a, b, '#5a3a8a'); p(a, b - 1, '#9a6ad8'); p(a + 1, b, '#3a2a5a'); }
    if (R.kind === 'canyon') for (let k = 0; k < w / 12; k++) { const a = rnd() * w | 0, b = hz + 4 + (rnd() * (FH - hz - 4) | 0), L = 2 + rnd() * 5 | 0; for (let i = 0; i < L; i++) p(a + i, b + (i > L / 2 ? 1 : 0), '#1e1214'); }
  });
}
// live weather over a region, between world columns x0..x1 (cam = the camera's left edge, for drift)
export function weather(R, t, x0, x1, hz, seedOff = 0) {
  const W = x1 - x0;
  if (R.kind === 'forest') for (let k = 0; k < W / 22; k++) { const ph = k * 2.39 + seedOff, x = x0 + ((k * 61.7 + Math.sin(t * 0.4 + ph) * 14) % W + W) % W, y = hz + 6 + ((k * 37) % (FH - hz - 12)) + Math.sin(t * 0.7 + ph * 2) * 5;
    if (Math.sin(t * 1.6 + ph * 3) > 0.2) { px(x, y, '#d8f070'); if (Math.sin(t * 1.6 + ph * 3) > 0.8) { px(x + 1, y, '#5a7a2a'); px(x - 1, y, '#5a7a2a'); } } }
  if (R.kind === 'marsh') for (let k = 0; k < W / 9; k++) { // mist: short pale streaks drifting low over the water
    const ph = k * 2.13 + seedOff, L = 5 + (k % 4) * 3, x = x0 + ((k * 47.3 + t * (3 + k % 3)) % W + W) % W, y = hz - 3 + ((k * 31) % (FH - hz)), on = Math.sin(t * 0.5 + ph);
    if (on > -0.3) for (let i = 0; i < L; i++) if (i % 4 !== 3 || on > 0.4) px(x + i, y, i === 0 || i === L - 1 ? '#1e3430' : '#2c4842'); }
  if (R.kind === 'snow') for (let k = 0; k < W / 6; k++) { const ph = k * 1.91 + seedOff, sp = 9 + (k % 5) * 3, y = ((k * 53 + t * sp) % (FH + 10)) - 5, x = x0 + ((k * 89.3 + Math.sin(t * 0.9 + ph) * 4) % W + W) % W; px(x, y, k % 3 ? '#c8d4f8' : '#8896c8'); }
  if (R.kind === 'cave') for (let k = 0; k < W / 26; k++) { const ph = k * 2.7 + seedOff, y = FH - ((k * 41 + t * (4 + k % 3)) % (FH - 20)), x = x0 + ((k * 71.3 + Math.sin(t * 0.8 + ph) * 6) % W + W) % W; px(x, y, Math.sin(t * 2 + ph) > 0 ? '#9a6ad8' : '#5a3a8a'); }
  if (R.kind === 'canyon') for (let k = 0; k < W / 14; k++) { const ph = k * 1.3 + seedOff, x = x0 + ((k * 57.1 + t * (18 + k % 4 * 6)) % W + W) % W, y = hz - 10 + ((k * 29) % (FH - hz + 6)) + Math.sin(t + ph) * 2; px(x, y, '#8a5a3a'); px(x - 1, y, '#5e4030'); }
}
// several regions side by side as one long strip (`widths` per region), blended over `blend` px at each border
export function worldStrip(widths, hz, blend = 24) {
  const W = widths.reduce((a, b) => a + b, 0), starts = []; let x = 0; for (const w of widths) { starts.push(x); x += w; }
  const scenes = widths.map((w, i) => regionScene(REGIONS[i], w + blend * 2, hz, starts[i] - blend, i + 1));
  const data = scenes.map(c => c.getContext('2d').getImageData(0, 0, c.width, FH).data);
  return { W, starts, canvas: mk(W, FH, (ctx) => {
    const out = ctx.createImageData(W, FH);
    for (let X = 0; X < W; X++) {
      let r = 0; while (r < widths.length - 1 && X >= starts[r + 1]) r++;
      // near a border: dither between this region and the neighbour
      let o = r; const dl = X - starts[r], dr = starts[r] + widths[r] - X;
      for (let y = 0; y < FH; y++) {
        o = r;
        if (r > 0 && dl < blend && !dith(X, y, 0.5 + dl / blend / 2)) o = r - 1;
        if (r < widths.length - 1 && dr < blend && !dith(X, y, 0.5 + dr / blend / 2)) o = r + 1;
        const lx = X - (starts[o] - blend), si = (y * scenes[o].width + lx) * 4, di = (y * W + X) * 4;
        for (let c = 0; c < 4; c++) out.data[di + c] = data[o][si + c];
      }
    }
    ctx.putImageData(out, 0, 0);
  }) };
}

// ---- sound (the soulstone sounds from mockup 3), on the first key or click
const SFX = { bolt: 1, shatter: 1, spirit: 2, wind: 1, clear: 1 };
let ac = null; const bufs = {};
export function audioOn() {
  if (ac) return; ac = new AudioContext();
  for (const [n, k] of Object.entries(SFX)) bufs[n] = Array.from({ length: k }, (_, i) => fetch(`../soulstone3/audio/s_${n}_${i + 1}.wav`).then(r => r.arrayBuffer()).then(b => ac.decodeAudioData(b)));
  bufs.wind[0].then(b => { const src = ac.createBufferSource(), gn = ac.createGain(); src.buffer = b; src.loop = true; gn.gain.value = 0.3; src.connect(gn).connect(ac.destination); src.start(); });
}
export async function sfx(n, vol = 1, delay = 0) {
  if (!ac) return; const list = bufs[n], b = await list[Math.random() * list.length | 0];
  const src = ac.createBufferSource(), gn = ac.createGain(); src.buffer = b; src.playbackRate.value = (0.96 + Math.random() * 0.08) / SLOW;
  gn.gain.value = vol; src.connect(gn).connect(ac.destination); src.start(ac.currentTime + delay * SLOW);
}

// the line under the frame (mockup only, outside the game's screen); H hides it
export const HELP = (name, nav) => `<b>${name}</b> · ${nav} · Enter/A: 이 판을 깼다고 치고 영혼 풀기 · Q/E·LB/RB: 지역 · X: 되돌리기 · 0 처음 진행 · 9 전부 깸 · 8 전부 안 깸 · H 숨기기
  <span class="nav"><a href="a.html">A</a><a href="b.html">B</a><a href="c.html">C</a></span>`;

// ---- progress (kept per mockup in localStorage): which boards are cleared
export function progress(key) {
  const counts = REGIONS.map(r => r.n), total = counts.reduce((a, b) => a + b, 0);
  const first = counts.map((_, i) => counts.slice(0, i).reduce((a, b) => a + b, 0));
  const fresh = () => { const s = new Set(); for (let k = 0; k < 10; k++) s.add(k); for (const k of [10, 11, 13]) s.add(k); return s; }; // ch.1 done, ch.2 half
  let done; try { done = new Set(JSON.parse(localStorage.getItem(key))); if (!localStorage.getItem(key)) done = fresh(); } catch { done = fresh(); }
  const save = () => localStorage.setItem(key, JSON.stringify([...done]));
  return {
    counts, total, first, done,
    region: i => { let r = 0; while (r < counts.length - 1 && i >= first[r + 1]) r++; return r; },
    has: i => done.has(i), set(i, v) { v ? done.add(i) : done.delete(i); save(); },
    regionDone: r => { for (let k = 0; k < counts[r]; k++) if (!done.has(first[r] + k)) return false; return true; },
    freedIn: r => { let n = 0; for (let k = 0; k < counts[r]; k++) if (done.has(first[r] + k)) n++; return n; },
    firstOpen() { for (let i = 0; i < total; i++) if (!done.has(i)) return i; return total - 1; },
    reset() { done.clear(); for (const k of fresh()) done.add(k); save(); },
    clearAll() { for (let i = 0; i < total; i++) done.add(i); save(); },
    none() { done.clear(); save(); },
  };
}

// ---- input: keyboard and a gamepad (D-pad, left stick, A, B, LB/RB), with key repeat for held directions
// h: { dir(name) name in up/right/down/left, ok(), prev(), next(), undo(), reset(), fill(), empty() }
export function input(h) {
  const help = document.getElementById('help');
  addEventListener('keydown', e => {
    audioOn();
    const k = e.code, dirs = { ArrowUp: 'up', KeyW: 'up', ArrowRight: 'right', KeyD: 'right', ArrowDown: 'down', KeyS: 'down', ArrowLeft: 'left', KeyA: 'left' };
    if (dirs[k]) { h.dir(dirs[k]); e.preventDefault(); return; }
    if (k === 'Enter' || k === 'Space' || k === 'KeyZ') { h.ok(); e.preventDefault(); }
    else if (k === 'KeyQ' || k === 'PageUp') h.prev?.();
    else if (k === 'KeyE' || k === 'PageDown') h.next?.();
    else if (k === 'Backspace' || k === 'KeyX') h.undo?.();
    else if (k === 'Digit0') h.reset?.();
    else if (k === 'Digit9') h.fill?.();
    else if (k === 'Digit8') h.empty?.();
    else if (k === 'KeyH' && help) help.hidden = !help.hidden;
    else h.key?.(k);
  });
  addEventListener('pointerdown', audioOn);
  // gamepad: polled every frame by the page (poll(dt))
  const held = {}, rep = {};
  const edge = (name, on, dt, fire, repeat) => {
    if (on && !held[name]) { fire(); rep[name] = 0.32; } else if (on && repeat) { rep[name] -= dt; if (rep[name] <= 0) { fire(); rep[name] = 0.13; } }
    held[name] = on;
  };
  return function poll(dt) {
    const pads = navigator.getGamepads ? [...navigator.getGamepads()].filter(Boolean) : []; if (!pads.length) return;
    const b = i => pads.some(p => p.buttons[i]?.pressed), ax = i => pads.reduce((a, p) => Math.abs(p.axes[i] ?? 0) > Math.abs(a) ? p.axes[i] : a, 0);
    const sx = ax(0), sy = ax(1), m = Math.hypot(sx, sy) > 0.55, horiz = Math.abs(sx) > Math.abs(sy);
    edge('up', b(12) || (m && !horiz && sy < 0), dt, () => h.dir('up'), true);
    edge('down', b(13) || (m && !horiz && sy > 0), dt, () => h.dir('down'), true);
    edge('left', b(14) || (m && horiz && sx < 0), dt, () => h.dir('left'), true);
    edge('right', b(15) || (m && horiz && sx > 0), dt, () => h.dir('right'), true);
    edge('a', b(0), dt, () => h.ok());
    edge('x', b(2), dt, () => h.undo?.());
    edge('lb', b(4), dt, () => h.prev?.());
    edge('rb', b(5), dt, () => h.next?.());
  };
}
// the nearest point in a screen direction (within ±60°), for screens whose stones are not on a grid
export function nearestToward(from, pts, dir) {
  const v = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] }[dir]; let best = -1, bs = 1e9;
  pts.forEach((p, i) => { if (!p) return; const dx = p[0] - from[0], dy = p[1] - from[1], L = Math.hypot(dx, dy); if (L < 1) return;
    const cos = (dx * v[0] + dy * v[1]) / L; if (cos < 0.5) return; const s = L / (cos * cos); if (s < bs) { bs = s; best = i; } });
  return best;
}
