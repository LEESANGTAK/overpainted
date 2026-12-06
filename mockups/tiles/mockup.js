// Tile look mockups (2026-12-06): the same puzzle (core/rules.js) in three looks of our own.
// Strike an empty cell: something runs out along the row and column; matched tiles clack, hop and fall.
// Sounds here are throwaway placeholders; real ones come from ElevenLabs candidates, picked by the designer.
import { parseLevel, probe, applyHits, isWon, DIRS } from '../../core/rules.js';

const cv = document.getElementById('c');
const ctx = cv.getContext('2d');
const $ = id => document.getElementById(id);

const SPEED = 16;      // cells per second the sweep runs
const LEVEL_IDS = ['p-06', 'p-08', 'p-09', 'p-peel', 'p-mix5', 'p-11'];

// ---------- helpers
const rr = (x, y, w, h, r) => { ctx.beginPath(); ctx.roundRect(x, y, w, h, r); };
const shade = (hex, k) => { // k < 0 darker, k > 0 lighter
  const n = parseInt(hex.slice(1), 16);
  let r = n >> 16, g = (n >> 8) & 255, b = n & 255;
  const t = k < 0 ? 0 : 255, a = Math.abs(k);
  r = Math.round(r + (t - r) * a); g = Math.round(g + (t - g) * a); b = Math.round(b + (t - b) * a);
  return `rgb(${r},${g},${b})`;
};
const hash = (i, s = 1) => { const x = Math.sin(i * 127.1 + s * 311.7) * 43758.5453; return x - Math.floor(x); };

// ---------- the three looks. Each draws: the page, the board, an empty cell, a tile, a wall, the sweep.
const STYLES = {
  // ① glazed ceramic tiles set on a bisque floor with grout lines (one colour, not a checkerboard)
  ceramic: {
    ui: { '--fg': '#3b3330', '--btn': '#f4efe6', '--line': '#cbbfae' },
    pig: ['#c4572f', '#2f5fa7', '#d9a441', '#5e9c84', '#7d4e7a', '#4a5560'],
    page(W, H) {
      const g = ctx.createRadialGradient(W / 2, H / 2, 0, W / 2, H / 2, Math.max(W, H) * .7);
      g.addColorStop(0, '#efe8dd'); g.addColorStop(1, '#d9cfc0');
      ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
    },
    board(x, y, w, h, s) {
      ctx.fillStyle = '#bdb2a2'; rr(x - s * .18, y - s * .18, w + s * .36, h + s * .36, s * .12); ctx.fill();
    },
    cell(x, y, s, hover) {
      rr(x + s * .03, y + s * .03, s * .94, s * .94, s * .06);
      ctx.fillStyle = hover ? '#f8f3ea' : '#ece4d7'; ctx.fill();
      ctx.strokeStyle = 'rgba(255,255,255,.5)'; ctx.lineWidth = 1; ctx.stroke();
    },
    tile(x, y, s, t, lift = 0) {
      const inset = s * .08, w = s - inset * 2, r = s * .14;
      ctx.fillStyle = `rgba(60,40,30,${.18 + lift * .1})`;
      rr(x + inset + s * (.03 + lift * .06), y + inset + s * (.06 + lift * .12), w, w, r); ctx.fill();
      const layer = (c, mix, dy) => {
        const yy = y + inset - dy;
        ctx.fillStyle = shade(c, -.35); rr(x + inset, yy + s * .07, w, w, r); ctx.fill();   // edge
        ctx.save(); rr(x + inset, yy, w, w, r); ctx.clip();
        ctx.fillStyle = c; ctx.fillRect(x, yy - s, s, s * 3);
        if (mix != null) { ctx.fillStyle = mix; ctx.beginPath(); ctx.moveTo(x + s, yy); ctx.lineTo(x + s, yy + s); ctx.lineTo(x, yy + s); ctx.fill(); }
        const g = ctx.createLinearGradient(x, yy, x + s * .7, yy + s * .9);
        g.addColorStop(0, 'rgba(255,255,255,.5)'); g.addColorStop(.45, 'rgba(255,255,255,.05)'); g.addColorStop(1, 'rgba(0,0,0,.12)');
        ctx.fillStyle = g; ctx.fillRect(x, yy, s, s);
        ctx.fillStyle = 'rgba(255,255,255,.75)';
        ctx.beginPath(); ctx.ellipse(x + s * .3, yy + s * .25, s * .12, s * .05, -.6, 0, 7); ctx.fill();
        ctx.restore();
      };
      if (t.layers >= 2) layer(t.under, null, s * (.0 + lift * .1));
      layer(t.top, t.mix, s * ((t.layers >= 2 ? .09 : 0) + lift * .1));
    },
    wall(x, y, s) {
      rr(x + s * .06, y + s * .06, s * .88, s * .88, s * .1); ctx.fillStyle = '#6e655c'; ctx.fill();
      ctx.strokeStyle = 'rgba(0,0,0,.25)'; ctx.lineWidth = s * .03;
      ctx.beginPath(); ctx.moveTo(x + s * .25, y + s * .3); ctx.lineTo(x + s * .55, y + s * .5); ctx.lineTo(x + s * .7, y + s * .78); ctx.stroke();
    },
    sweepCell(x, y, s, a) { // a ripple of light along the grout
      ctx.strokeStyle = `rgba(255,252,235,${a})`; ctx.lineWidth = s * .06;
      rr(x + s * .02, y + s * .02, s * .96, s * .96, s * .08); ctx.stroke();
    },
    sweepFront() {},
    gravity: 22, flutter: false,
  },

  // ② painted wooden blocks sitting in the wells of a wooden tray; a small bead rolls out and knocks them
  wood: {
    ui: { '--fg': '#f0e2c8', '--btn': '#3a2e25', '--line': '#6b5643' },
    pig: ['#b8483a', '#3e6f9e', '#e0b042', '#5f8f4e', '#7a5a8c', '#e8e0d0'],
    page(W, H) {
      ctx.fillStyle = '#2b231d'; ctx.fillRect(0, 0, W, H);
      ctx.strokeStyle = 'rgba(255,255,255,.025)'; ctx.lineWidth = 2;
      for (let i = 0; i < H; i += 9) { ctx.beginPath(); ctx.moveTo(0, i); ctx.bezierCurveTo(W * .3, i + 6, W * .7, i - 6, W, i + 3); ctx.stroke(); }
    },
    board(x, y, w, h, s) {
      ctx.fillStyle = 'rgba(0,0,0,.4)'; rr(x - s * .2, y - s * .1, w + s * .4, h + s * .45, s * .2); ctx.fill();
      ctx.fillStyle = '#a7764a'; rr(x - s * .22, y - s * .22, w + s * .44, h + s * .44, s * .2); ctx.fill();
      ctx.save(); rr(x - s * .22, y - s * .22, w + s * .44, h + s * .44, s * .2); ctx.clip();
      ctx.strokeStyle = 'rgba(80,45,20,.18)'; ctx.lineWidth = 1.5;
      for (let i = -s; i < h + s; i += s * .13) { ctx.beginPath(); ctx.moveTo(x - s, y + i); ctx.bezierCurveTo(x + w * .3, y + i + s * .1, x + w * .6, y + i - s * .1, x + w + s, y + i + s * .05); ctx.stroke(); }
      ctx.restore();
    },
    cell(x, y, s, hover) {
      rr(x + s * .05, y + s * .05, s * .9, s * .9, s * .16);
      const g = ctx.createLinearGradient(x, y, x, y + s);
      g.addColorStop(0, hover ? '#7a5332' : '#6a4529'); g.addColorStop(1, hover ? '#9a6c44' : '#8a5e3a');
      ctx.fillStyle = g; ctx.fill();
    },
    tile(x, y, s, t, lift = 0) {
      const inset = s * .1, w = s - inset * 2, r = s * .12, depth = s * .12;
      ctx.fillStyle = `rgba(20,10,0,${.35 - lift * .1})`; rr(x + inset + lift * s * .05, y + inset + depth + lift * s * .15, w, w, r); ctx.fill();
      const block = (c, mix, dy) => {
        const yy = y + inset - dy;
        ctx.fillStyle = shade(c, -.4); rr(x + inset, yy + depth, w, w, r); ctx.fill();          // side
        ctx.save(); rr(x + inset, yy, w, w, r); ctx.clip();
        ctx.fillStyle = c; ctx.fillRect(x, yy, s, s);
        if (mix != null) { ctx.fillStyle = mix; ctx.beginPath(); ctx.moveTo(x + s, yy); ctx.lineTo(x + s, yy + s); ctx.lineTo(x, yy + s); ctx.fill(); }
        ctx.strokeStyle = 'rgba(60,30,10,.16)'; ctx.lineWidth = 1.2;
        for (let i = 0; i < 6; i++) { const gy = yy + inset + i * w / 6 + 3; ctx.beginPath(); ctx.moveTo(x, gy); ctx.bezierCurveTo(x + s * .4, gy + 4, x + s * .6, gy - 4, x + s, gy + 2); ctx.stroke(); }
        ctx.restore();
        ctx.strokeStyle = 'rgba(255,255,255,.35)'; ctx.lineWidth = s * .025; rr(x + inset + 1, yy + 1, w - 2, w - 2, r); ctx.stroke();
      };
      if (t.layers >= 2) block(t.under, null, lift * s * .12);
      block(t.top, t.mix, (t.layers >= 2 ? depth : 0) + lift * s * .12);
    },
    wall(x, y, s) { // an iron peg in the tray
      ctx.fillStyle = 'rgba(0,0,0,.35)'; ctx.beginPath(); ctx.arc(x + s * .53, y + s * .56, s * .24, 0, 7); ctx.fill();
      const g = ctx.createRadialGradient(x + s * .43, y + s * .42, 1, x + s * .5, y + s * .5, s * .26);
      g.addColorStop(0, '#9aa0a6'); g.addColorStop(1, '#3a3d42');
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(x + s * .5, y + s * .5, s * .24, 0, 7); ctx.fill();
    },
    sweepCell(x, y, s, a) {
      ctx.fillStyle = `rgba(255,225,170,${a * .25})`; rr(x + s * .05, y + s * .05, s * .9, s * .9, s * .16); ctx.fill();
    },
    sweepFront(px, py, s, a) { // the bead
      ctx.fillStyle = `rgba(0,0,0,${a * .35})`; ctx.beginPath(); ctx.arc(px + s * .04, py + s * .06, s * .11, 0, 7); ctx.fill();
      const g = ctx.createRadialGradient(px - s * .04, py - s * .04, 1, px, py, s * .12);
      g.addColorStop(0, `rgba(255,245,220,${a})`); g.addColorStop(1, `rgba(150,110,60,${a})`);
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(px, py, s * .11, 0, 7); ctx.fill();
    },
    gravity: 26, flutter: false,
  },

  // ③ folded paper squares on a sheet with a faint pencil grid; a pencil line runs out, matched squares flip and flutter away
  paper: {
    ui: { '--fg': '#45403a', '--btn': '#fbf8f1', '--line': '#d6cfc2' },
    pig: ['#e07a5f', '#3d5a80', '#f2cc8f', '#81b29a', '#9a7bb5', '#6b6b6b'],
    page(W, H) {
      ctx.fillStyle = '#f3efe6'; ctx.fillRect(0, 0, W, H);
      ctx.strokeStyle = 'rgba(120,100,70,.06)'; ctx.lineWidth = 1;
      for (let i = 0; i < 260; i++) {
        const x = hash(i, 2) * W, y = hash(i, 3) * H, a = hash(i, 4) * 6, l = 8 + hash(i, 5) * 22;
        ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x + Math.cos(a) * l, y + Math.sin(a) * l); ctx.stroke();
      }
    },
    board(x, y, w, h, s) {
      ctx.strokeStyle = 'rgba(70,64,58,.16)'; ctx.lineWidth = 1;
      const cols = Math.round(w / s), rows = Math.round(h / s);
      for (let i = 0; i <= cols; i++) { ctx.beginPath(); ctx.moveTo(x + i * s, y - s * .1); ctx.lineTo(x + i * s, y + h + s * .1); ctx.stroke(); }
      for (let j = 0; j <= rows; j++) { ctx.beginPath(); ctx.moveTo(x - s * .1, y + j * s); ctx.lineTo(x + w + s * .1, y + j * s); ctx.stroke(); }
    },
    cell(x, y, s, hover) {
      if (hover) { ctx.fillStyle = 'rgba(70,64,58,.06)'; ctx.fillRect(x + 1, y + 1, s - 2, s - 2); }
    },
    tile(x, y, s, t, lift = 0, id = 0) {
      const sheet = (c, mix, k, dx, dy) => {
        const ang = (hash(id, k) - .5) * .12;
        ctx.save(); ctx.translate(x + s / 2 + dx, y + s / 2 + dy); ctx.rotate(ang);
        const h = s * .4;
        ctx.shadowColor = 'rgba(60,45,30,.28)'; ctx.shadowBlur = s * (.08 + lift * .2); ctx.shadowOffsetY = s * (.04 + lift * .1);
        ctx.fillStyle = c; ctx.fillRect(-h, -h, h * 2, h * 2);
        ctx.shadowColor = 'transparent';
        // the crease: one half catches the light, the other is in shade; a mixed sheet is folded from two colours
        ctx.fillStyle = mix != null ? mix : 'rgba(0,0,0,.10)';
        ctx.beginPath(); ctx.moveTo(h, -h); ctx.lineTo(h, h); ctx.lineTo(-h, h); ctx.fill();
        ctx.strokeStyle = 'rgba(255,255,255,.45)'; ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(-h, h); ctx.lineTo(h, -h); ctx.stroke();
        ctx.restore();
      };
      if (t.layers >= 2) sheet(t.under, null, 7, s * .05, s * .05);
      sheet(t.top, t.mix, 1, 0, -lift * s * .1);
    },
    wall(x, y, s) { // a strip of brown paper tape
      ctx.save(); ctx.translate(x + s / 2, y + s / 2); ctx.rotate(-.5);
      ctx.fillStyle = 'rgba(170,140,95,.85)'; ctx.fillRect(-s * .52, -s * .17, s * 1.04, s * .34);
      ctx.restore();
    },
    sweepCell() {},
    sweepFront(px, py, s, a, ox, oy) { // a pencil line from the struck cell to the front
      ctx.strokeStyle = `rgba(60,55,50,${a * .55})`; ctx.lineWidth = 1.4; ctx.lineCap = 'round';
      ctx.beginPath(); ctx.moveTo(ox, oy); ctx.lineTo(px, py); ctx.stroke();
    },
    gravity: 7, flutter: true,
  },
};

// ---------- state
let styleName = new URLSearchParams(location.search).get('look') ?? 'ceramic';
let levels = [], def, board, hp, shown, hist = [];
let sweeps = [], events = [], pieces = [], jiggle = {};
let hover = -1, soundOn = true, won = false;
const geo = { s: 60, x: 0, y: 0 };

const now = () => performance.now() / 1000;

function tileInfo(t, layers = shown[t]) {
  const P = STYLES[styleName].pig;
  const top = layers >= 2 ? board.tileColor[t] : board.underColor[t];
  const m = board.mixColor[t];
  return { layers, top: P[top], under: P[board.underColor[t]], mix: m >= 0 && layers === 1 ? P[m] : null };
}

function load(id) {
  def = levels.find(l => l.id === id);
  board = parseLevel(def);
  hp = board.initHp.slice(); shown = hp.slice(); hist = [];
  sweeps = []; events = []; pieces = []; jiggle = {}; won = false; $('win').style.display = 'none';
  $('note').textContent = `${def.ko?.name ?? def.name} · 빈칸을 눌러 보세요`;
}

function setStyle(n) {
  styleName = n;
  for (const [k, v] of Object.entries(STYLES[n].ui)) document.documentElement.style.setProperty(k, v);
  document.querySelectorAll('[data-style]').forEach(b => b.classList.toggle('on', b.dataset.style === n));
}

// ---------- strike
function strike(c) {
  const r = probe(board, hp, c);
  if (!r) return;
  const t0 = now();
  const { w } = board;
  const cx = c % w, cy = (c / w) | 0;
  const hits = r.hits.length >= 2 ? r.hits : [];
  const rays = r.rays.map(ray => {
    const [dx, dy] = DIRS[ray.dir];
    let len;
    if (ray.end >= 0) len = Math.abs((ray.end % w) - cx) + Math.abs(((ray.end / w) | 0) - cy);
    else len = dx > 0 ? board.w - cx : dx < 0 ? cx + 1 : dy > 0 ? board.h - cy : cy + 1;
    const ev = { at: t0 + len / SPEED, tile: ray.tile, wall: ray.wall, hit: hits.includes(ray.tile) };
    if (ray.tile >= 0 || ray.wall) events.push(ev);
    return { dx, dy, len, stop: ray.tile >= 0 || ray.wall };
  });
  sweeps.push({ cx, cy, t0, rays });
  if (hits.length) { hist.push(hp); hp = applyHits(hp, hits); }
  else if (!rays.some(r => r.stop)) events.push({ at: t0 + .05, fizzle: true });
}

function fire(ev) {
  if (ev.fizzle) return sound('miss');
  if (ev.wall) return sound('wall');
  const t = ev.tile;
  if (!ev.hit) { jiggle[t] = now(); return sound('tok'); }
  const before = shown[t];
  const info = tileInfo(t, before);
  shown[t] = before - 1;
  const c = board.tileCell[t];
  const piece = before >= 2 ? { layers: 1, top: info.top, under: info.top, mix: null } : { ...info, layers: 1 };
  pieces.push({ x: c % board.w, y: (c / board.w) | 0, vx: (hash(t, now()) - .5) * 2.2, vy: -4.2, rot: 0, vr: (hash(t, 9 + now()) - .5) * 5, t0: now(), info: piece, id: t });
  sound('clack', before >= 2 ? 1.12 : 1);
}

// ---------- placeholder sound (throwaway: the real ones are picked from ElevenLabs candidates)
let ac;
function sound(kind, pitch = 1) {
  if (!soundOn) return;
  ac ??= new AudioContext();
  const t = ac.currentTime;
  const base = { ceramic: 2300, wood: 900, paper: 1500 }[styleName];
  const vol = { clack: .5, tok: .15, wall: .12, miss: .05 }[kind];
  const len = kind === 'clack' ? .07 : .04;
  const buf = ac.createBuffer(1, ac.sampleRate * len, ac.sampleRate);
  const d = buf.getChannelData(0);
  for (let i = 0; i < d.length; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / d.length, styleName === 'paper' ? 2 : 6);
  const src = ac.createBufferSource(); src.buffer = buf;
  const f = ac.createBiquadFilter(); f.type = styleName === 'paper' ? 'highpass' : 'bandpass';
  f.frequency.value = base * pitch * (kind === 'clack' ? 1 : .6); f.Q.value = styleName === 'paper' ? .7 : 4;
  const g = ac.createGain(); g.gain.value = vol;
  src.connect(f).connect(g).connect(ac.destination); src.start(t);
}

// ---------- draw
function layout() {
  const dpr = devicePixelRatio || 1;
  cv.width = innerWidth * dpr; cv.height = innerHeight * dpr;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  const s = Math.min((innerWidth * .8) / board.w, (innerHeight * .66) / board.h, 96);
  geo.s = s; geo.x = (innerWidth - s * board.w) / 2; geo.y = (innerHeight - s * board.h) / 2 + 10;
}

function frame() {
  const T = now();
  while (events.length) {
    events.sort((a, b) => a.at - b.at);
    if (events[0].at > T) break;
    fire(events.shift());
  }
  layout();
  const S = STYLES[styleName], { s, x: bx, y: by } = geo, W = innerWidth, H = innerHeight;
  S.page(W, H);
  S.board(bx, by, s * board.w, s * board.h, s);
  for (let c = 0; c < board.w * board.h; c++) {
    const x = bx + (c % board.w) * s, y = by + ((c / board.w) | 0) * s;
    if (board.blocked[c]) { S.cell(x, y, s, false); S.wall(x, y, s); continue; }
    S.cell(x, y, s, c === hover && board.tileAt[c] < 0 || (c === hover && shown[board.tileAt[c]] === 0));
  }
  // sweeps: cells glow as the front passes; the front itself (bead / pencil)
  sweeps = sweeps.filter(sw => T - sw.t0 < 1.6);
  for (const sw of sweeps) {
    const ox = bx + (sw.cx + .5) * s, oy = by + (sw.cy + .5) * s;
    for (const r of sw.rays) {
      const run = Math.min((T - sw.t0) * SPEED, r.len - (r.stop ? .5 : 0));
      const done = (T - sw.t0) * SPEED - run;
      const fade = Math.max(0, 1 - done / (SPEED * .35));
      for (let k = 1; k <= Math.floor(run + .5) && k < r.len + (r.stop ? 0 : 1); k++) {
        const pass = sw.t0 + k / SPEED, a = Math.max(0, 1 - (T - pass) / .35);
        if (a > 0) S.sweepCell(bx + (sw.cx + r.dx * k) * s, by + (sw.cy + r.dy * k) * s, s, a);
      }
      if (fade > 0) S.sweepFront(ox + r.dx * run * s, oy + r.dy * run * s, s, fade, ox, oy);
    }
  }
  // tiles, back to front
  for (let t = 0; t < board.nTiles; t++) {
    if (!shown[t]) continue;
    const c = board.tileCell[t];
    let x = bx + (c % board.w) * s, y = by + ((c / board.w) | 0) * s;
    const j = jiggle[t] != null ? T - jiggle[t] : 9;
    if (j < .18) x += Math.sin(j * 70) * s * .03 * (1 - j / .18);
    S.tile(x, y, s, tileInfo(t), 0, t);
  }
  // pieces that hop and fall
  pieces = pieces.filter(p => T - p.t0 < 2.2);
  for (const p of pieces) {
    const a = T - p.t0, g = S.gravity;
    let px = p.x + p.vx * a * (S.flutter ? .5 : .35), py = p.y + p.vy * a + g * a * a / 2, rot = p.vr * a, sx = 1;
    if (S.flutter) { px += Math.sin(a * 5 + p.id) * .4 * a; rot = Math.sin(a * 4 + p.id) * .7; sx = Math.cos(a * 7); }
    const lift = Math.min(1, a * 6);
    ctx.save();
    ctx.globalAlpha = Math.max(0, Math.min(1, (2.2 - a) / .6));
    ctx.translate(bx + (px + .5) * s, by + (py + .5) * s); ctx.rotate(rot); ctx.scale(sx || .01, 1);
    S.tile(-s / 2, -s / 2, s, p.info, lift, p.id);
    ctx.restore();
  }
  if (!won && isWon(board, hp) && !events.length && !pieces.length) { won = true; $('win').style.display = 'block'; }
  requestAnimationFrame(frame);
}

// ---------- input
function cellAt(e) {
  const gx = Math.floor((e.clientX - geo.x) / geo.s), gy = Math.floor((e.clientY - geo.y) / geo.s);
  return gx >= 0 && gy >= 0 && gx < board.w && gy < board.h ? gy * board.w + gx : -1;
}
cv.addEventListener('pointermove', e => { hover = cellAt(e); });
cv.addEventListener('pointerleave', () => { hover = -1; });
cv.addEventListener('pointerdown', e => { const c = cellAt(e); if (c >= 0) strike(c); });
function undo() { if (!hist.length) return; hp = hist.pop(); shown = hp.slice(); events = []; sweeps = []; won = false; $('win').style.display = 'none'; }
$('undo').onclick = undo;
$('restart').onclick = () => load(def.id);
$('sound').onclick = () => { soundOn = !soundOn; $('sound').textContent = soundOn ? '♪ 임시 소리 켜짐' : '♪ 소리 꺼짐'; };
document.querySelectorAll('[data-style]').forEach(b => b.onclick = () => setStyle(b.dataset.style));
$('level').onchange = e => load(e.target.value);
addEventListener('keydown', e => {
  if (e.key === 'z' || e.key === 'Z') undo();
  if (e.key === 'r' || e.key === 'R') load(def.id);
  if (e.key === '1') setStyle('ceramic'); if (e.key === '2') setStyle('wood'); if (e.key === '3') setStyle('paper');
});

const data = await (await fetch('../../levels/prototype.json')).json();
levels = data.levels;
for (const id of LEVEL_IDS) {
  const l = levels.find(v => v.id === id);
  $('level').add(new Option(`${l.ko?.name ?? l.name} (${l.chapter})`, id));
}
setStyle(STYLES[styleName] ? styleName : 'ceramic');
load(LEVEL_IDS[0]);
requestAnimationFrame(frame);
