// Theme mock-up: "removing overpaint" dressed on one real level (Fragment 3).
// Rules come from core/rules.js; everything here is look and feel only (no game code depends on it).
//   node tools/serve.mjs 5173  ->  http://localhost:5173/mockups/paint/   (?mute to start silent)
import { parseLevel, probe, applyHits, isClear, DIRS } from '../../core/rules.js';
import { analyze } from '../../core/solver.js';

const board = parseLevel({ rows: ['.A..A', 'A.A.B', '.....', '..BAA'] });
const PIGMENT = ['#c4472f', '#2e4ea6', '#d3a23c'];
const W = board.w, H = board.h;

const cv = document.getElementById('c');
const ctx = cv.getContext('2d');
let dpr = 1, vw = 0, vh = 0, cell = 0, ox = 0, oy = 0, pad = 0;
let linen, scene, veilBase, veilWork, cracks, tileArt = [];

// ---------- small helpers ----------
function rng(seed) { return () => { seed = (seed + 0x6D2B79F5) | 0; let t = seed; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
function mk(w, h) { const c = document.createElement('canvas'); c.width = Math.ceil(w * dpr); c.height = Math.ceil(h * dpr); const g = c.getContext('2d'); g.scale(dpr, dpr); return { c, g, w, h }; }
function hex(h) { const n = parseInt(h.slice(1), 16); return [n >> 16, (n >> 8) & 255, n & 255]; }
function shade(h, f) { const [r, g, b] = hex(h); const m = f >= 0 ? (v => v + (255 - v) * f) : (v => v * (1 + f)); return `rgb(${m(r) | 0},${m(g) | 0},${m(b) | 0})`; }
const clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
const ease = t => t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2;
const now = () => performance.now() / 1000;

function daubs(g, x, y, w, h, colors, n, len, r, ang = null) {
  g.save(); g.lineCap = 'round';
  for (let i = 0; i < n; i++) {
    const px = x + r() * w, py = y + r() * h;
    const a = (ang ?? r() * Math.PI * 2) + (r() - 0.5) * 0.7, l = len * (0.4 + r() * 0.8);
    g.strokeStyle = colors[(r() * colors.length) | 0];
    g.globalAlpha = 0.16 + r() * 0.26;
    g.lineWidth = len * 0.14 * (0.5 + r());
    g.beginPath(); g.moveTo(px, py); g.lineTo(px + Math.cos(a) * l, py + Math.sin(a) * l); g.stroke();
  }
  g.restore();
}

// ---------- the canvas cloth: warp and weft ----------
function makeLinen(w, h) {
  const L = mk(w, h), g = L.g, r = rng(7);
  g.fillStyle = '#e2d5bb'; g.fillRect(0, 0, w, h);
  for (let i = 0; i < w * h / 25; i++) { g.fillStyle = r() < 0.5 ? 'rgba(90,70,40,0.05)' : 'rgba(255,250,235,0.06)'; g.fillRect(r() * w, r() * h, 1 + r() * 2, 1 + r() * 2); }
  for (let y = 0; y < h; y += 2.6) { g.strokeStyle = `rgba(110,85,50,${0.05 + r() * 0.06})`; g.lineWidth = 1; g.beginPath(); g.moveTo(0, y); g.lineTo(w, y + (r() - 0.5)); g.stroke(); }
  for (let x = 0; x < w; x += 2.6) { g.strokeStyle = `rgba(255,248,230,${0.05 + r() * 0.07})`; g.lineWidth = 1; g.beginPath(); g.moveTo(x, 0); g.lineTo(x + (r() - 0.5), h); g.stroke(); }
  return L;
}

// ---------- the hidden painting: someone by a window at dusk ----------
function branch(g, x, y, a, len, wd, depth, r) {
  if (depth === 0 || len < 2) return;
  const x2 = x + Math.cos(a) * len, y2 = y + Math.sin(a) * len;
  g.lineWidth = wd; g.beginPath(); g.moveTo(x, y); g.quadraticCurveTo((x + x2) / 2 + (r() - 0.5) * len * 0.3, (y + y2) / 2, x2, y2); g.stroke();
  const k = 1 + (r() < 0.6 ? 1 : 0);
  for (let i = 0; i <= k; i++) branch(g, x2, y2, a + (r() - 0.5) * 1.1, len * (0.62 + r() * 0.15), wd * 0.68, depth - 1, r);
}
function makeScene(w, h) {
  const S = mk(w, h), g = S.g, r = rng(21);
  let gr = g.createLinearGradient(0, 0, w, h); gr.addColorStop(0, '#7b5b3f'); gr.addColorStop(1, '#2d211f');
  g.fillStyle = gr; g.fillRect(0, 0, w, h);
  daubs(g, 0, 0, w, h, ['#6e5038', '#5a4030', '#86674a', '#3e2e26'], 1100, w * 0.06, r, -0.4);
  // warm lamp from the left
  gr = g.createRadialGradient(w * 0.12, h * 0.3, 0, w * 0.12, h * 0.3, w * 0.45);
  gr.addColorStop(0, 'rgba(255,196,120,0.45)'); gr.addColorStop(1, 'rgba(255,196,120,0)');
  g.fillStyle = gr; g.fillRect(0, 0, w, h);
  // arched window
  const wx = w * 0.56, wy = h * 0.06, ww = w * 0.33, wh = h * 0.72;
  const win = new Path2D(); win.moveTo(wx, wy + wh); win.lineTo(wx, wy + ww / 2); win.arc(wx + ww / 2, wy + ww / 2, ww / 2, Math.PI, 0); win.lineTo(wx + ww, wy + wh); win.closePath();
  g.save(); g.clip(win);
  gr = g.createLinearGradient(0, wy, 0, wy + wh); gr.addColorStop(0, '#202a52'); gr.addColorStop(0.55, '#5c4f7c'); gr.addColorStop(1, '#d89c70');
  g.fillStyle = gr; g.fillRect(wx, wy, ww, wh);
  daubs(g, wx, wy, ww, wh, ['#2c3866', '#6a5a88', '#c98d6c', '#8a6f8f'], 260, ww * 0.12, r, 0);
  g.fillStyle = 'rgba(250,236,200,0.9)'; g.beginPath(); g.arc(wx + ww * 0.28, wy + wh * 0.22, ww * 0.06, 0, 7); g.fill();
  g.strokeStyle = 'rgba(32,24,38,0.85)'; g.lineCap = 'round';
  branch(g, wx + ww * 0.78, wy + wh + 4, -Math.PI / 2 - 0.25, wh * 0.3, 5, 7, r);
  g.restore();
  g.strokeStyle = '#2b1d17'; g.lineWidth = w * 0.016; g.stroke(win);
  g.lineWidth = w * 0.009; g.beginPath(); g.moveTo(wx + ww / 2, wy); g.lineTo(wx + ww / 2, wy + wh); g.moveTo(wx, wy + wh * 0.5); g.lineTo(wx + ww, wy + wh * 0.5); g.stroke();
  // table and a sealed letter
  g.fillStyle = '#33241d'; g.fillRect(0, h * 0.8, w, h * 0.2);
  daubs(g, 0, h * 0.8, w, h * 0.2, ['#4a3326', '#2a1c17', '#5b3f2c'], 260, w * 0.08, r, 0);
  g.fillStyle = 'rgba(255,200,140,0.25)'; g.fillRect(0, h * 0.8, w, h * 0.012);
  g.save(); g.translate(w * 0.7, h * 0.87); g.rotate(-0.12);
  g.fillStyle = '#e6d9bd'; g.fillRect(-w * 0.07, -h * 0.045, w * 0.14, h * 0.09);
  g.strokeStyle = 'rgba(120,100,70,0.6)'; g.lineWidth = 1; g.beginPath(); g.moveTo(-w * 0.07, -h * 0.045); g.lineTo(0, h * 0.01); g.lineTo(w * 0.07, -h * 0.045); g.stroke();
  g.fillStyle = '#a3301e'; g.beginPath(); g.arc(0, h * 0.008, h * 0.017, 0, 7); g.fill();
  g.restore();
  // the figure: seated, turned to the window, face never shown
  const f = new Path2D();
  f.arc(w * 0.39, h * 0.35, h * 0.075, 0, Math.PI * 2);
  f.moveTo(w * 0.34 + h * 0.045, h * 0.31); f.arc(w * 0.34, h * 0.31, h * 0.045, 0, Math.PI * 2);
  const body = new Path2D();
  body.moveTo(w * 0.37, h * 0.4); body.bezierCurveTo(w * 0.3, h * 0.46, w * 0.22, h * 0.6, w * 0.2, h * 1.0);
  body.lineTo(w * 0.53, h * 1.0); body.bezierCurveTo(w * 0.52, h * 0.78, w * 0.49, h * 0.6, w * 0.43, h * 0.45);
  body.bezierCurveTo(w * 0.42, h * 0.43, w * 0.41, h * 0.42, w * 0.4, h * 0.41); body.closePath();
  f.addPath(body);
  // rim light on the window side: fill the shape in light, then lay the dark body over it shifted left
  g.save(); g.clip(f);
  g.fillStyle = '#c98a64'; g.fillRect(0, 0, w, h);
  g.translate(-h * 0.012, 0); g.save(); g.clip(f);
  g.fillStyle = '#2a2025'; g.fillRect(0, 0, w, h);
  daubs(g, w * 0.15, h * 0.25, w * 0.42, h * 0.78, ['#3a2c31', '#221a1f', '#4a3536'], 260, w * 0.05, r, 1.3);
  g.restore(); g.restore();
  // let the cloth show through the paint
  g.save(); g.globalCompositeOperation = 'multiply'; g.globalAlpha = 0.55; g.drawImage(linen.c, 0, 0, w, h); g.restore();
  return S;
}

// ---------- the overpaint that covers it ----------
function makeVeil(w, h) {
  const V = mk(w, h), g = V.g, r = rng(99);
  g.fillStyle = '#4a3c31'; g.fillRect(0, 0, w, h);
  daubs(g, -20, -20, w + 40, h + 40, ['#54453a', '#463a30', '#5a4a3d', '#4e4035'], 700, w * 0.16, r, 0.15);
  g.save(); g.globalCompositeOperation = 'multiply'; g.globalAlpha = 0.5; g.drawImage(linen.c, 0, 0, w, h); g.restore();
  return V;
}
function makeCracks(w, h) {
  const C = mk(w, h), g = C.g, r = rng(5);
  g.strokeStyle = 'rgba(28,18,12,0.85)'; g.lineWidth = 0.8;
  const walk = (x, y, a, n) => { g.beginPath(); g.moveTo(x, y); for (let i = 0; i < n; i++) { a += (r() - 0.5) * 0.9; x += Math.cos(a) * 9; y += Math.sin(a) * 9; g.lineTo(x, y); if (r() < 0.12) { g.stroke(); walk(x, y, a + (r() < 0.5 ? 1 : -1), n - i - 1); g.beginPath(); g.moveTo(x, y); } } g.stroke(); };
  for (let i = 0; i < 70; i++) walk(r() * w, r() * h, r() * 7, 6 + (r() * 10 | 0));
  return C;
}

// ---------- impasto dabs ----------
function blob(g, cx, cy, R, r) {
  const N = 22, pts = [];
  for (let i = 0; i < N; i++) {
    const a = i / N * Math.PI * 2;
    const sq = Math.min(1.22, Math.pow(1 / Math.max(Math.abs(Math.cos(a)), Math.abs(Math.sin(a))), 0.8));
    const rr = R * sq * (0.9 + r() * 0.1);
    pts.push([cx + Math.cos(a) * rr, cy + Math.sin(a) * rr]);
  }
  const p = new Path2D(); const mid = (a, b) => [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
  let m = mid(pts[N - 1], pts[0]); p.moveTo(m[0], m[1]);
  for (let i = 0; i < N; i++) { const q = pts[i], n = mid(q, pts[(i + 1) % N]); p.quadraticCurveTo(q[0], q[1], n[0], n[1]); }
  p.closePath(); return p;
}
function makeTile(t) {
  const S = cell * 1.1, col = PIGMENT[board.tileColor[t]], r = rng(100 + t * 13), R = cell * 0.36;
  const base = mk(S, S), gloss = mk(S, S), c = S / 2;
  const p = blob(base.g, c, c, R, r);
  let g = base.g;
  const gr = g.createLinearGradient(c - R, c - R, c + R, c + R); gr.addColorStop(0, shade(col, 0.22)); gr.addColorStop(1, shade(col, -0.32));
  g.fillStyle = gr; g.fill(p);
  g.save(); g.clip(p); g.lineCap = 'round';
  for (let i = 0; i < 7; i++) {
    const y = c - R + r() * R * 2, light = i % 2 === 0;
    g.strokeStyle = light ? shade(col, 0.35) : shade(col, -0.4); g.globalAlpha = light ? 0.35 : 0.25; g.lineWidth = R * (0.08 + r() * 0.08);
    g.beginPath(); g.moveTo(c - R * 1.2, y); g.bezierCurveTo(c - R * 0.4, y - R * (r() - 0.5), c + R * 0.4, y + R * (r() - 0.5), c + R * 1.2, y + (r() - 0.5) * R * 0.4); g.stroke();
  }
  g.globalAlpha = 1;
  const hl = g.createRadialGradient(c - R * 0.45, c - R * 0.5, 0, c - R * 0.45, c - R * 0.5, R * 0.9); hl.addColorStop(0, 'rgba(255,255,255,0.22)'); hl.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = hl; g.fillRect(0, 0, S, S);
  g.restore();
  g.strokeStyle = shade(col, -0.5); g.globalAlpha = 0.5; g.lineWidth = 1.2; g.stroke(p); g.globalAlpha = 1;
  // wet look: a soft glare inside the same outline
  g = gloss.g; g.save(); g.clip(p);
  const gl = g.createLinearGradient(c - R, c - R, c + R, c + R); gl.addColorStop(0.15, 'rgba(255,255,255,0)'); gl.addColorStop(0.38, 'rgba(255,252,240,0.75)'); gl.addColorStop(0.5, 'rgba(255,255,255,0.08)'); gl.addColorStop(0.7, 'rgba(255,252,240,0.35)'); gl.addColorStop(0.85, 'rgba(255,255,255,0)');
  g.fillStyle = gl; g.fillRect(0, 0, S, S); g.restore();
  // crack lines for when it lifts
  const cr = [];
  for (let i = 0; i < 6; i++) { const line = []; let x = c + (r() - 0.5) * R, y = c + (r() - 0.5) * R, a = r() * 7; for (let k = 0; k < 5; k++) { line.push([x - c, y - c]); a += (r() - 0.5) * 1.2; x += Math.cos(a) * R * 0.28; y += Math.sin(a) * R * 0.28; } cr.push(line); }
  return { base, gloss, S, cracks: cr, col };
}

// ---------- layout ----------
function layout() {
  dpr = Math.min(2, window.devicePixelRatio || 1); vw = Math.max(480, innerWidth); vh = Math.max(400, innerHeight);
  cv.width = vw * dpr; cv.height = vh * dpr;
  cell = Math.floor(Math.min(vw * 0.72 / (W + 0.8), (vh - 190) / (H + 0.8)));
  pad = cell * 0.4; ox = (vw - W * cell) / 2; oy = (vh - H * cell) / 2 - 18;
  const pw = W * cell + pad * 2, ph = H * cell + pad * 2;
  linen = makeLinen(pw, ph); scene = makeScene(pw, ph); veilBase = makeVeil(pw, ph); veilWork = mk(pw, ph); cracks = makeCracks(pw, ph);
  tileArt = []; for (let t = 0; t < board.nTiles; t++) tileArt.push(makeTile(t));
}
const PX = cx => ox + cx * cell, PY = cy => oy + cy * cell;          // cell units -> screen
const VX = cx => pad + cx * cell, VY = cy => pad + cy * cell;        // cell units -> painting

// ---------- game state ----------
let hp, history, trails, erases, stains, flakes, drops, tv, lostAt, wonAt, dryK = 0, hover = -1, mouse = { x: -99, y: -99, down: false };
function reset() {
  hp = board.initHp.slice(); history = []; trails = []; erases = []; stains = []; flakes = []; drops = []; lostAt = null; wonAt = null;
  const t = now(); tv = Array.from({ length: board.nTiles }, () => ({ liftT0: null, flaked: false, shineT0: null, appearT0: t }));
}
const SPEED = 9; // cells per second, how fast the solvent runs along the threads

function strike(cellIdx) {
  if (wonAt) return;
  const r = probe(board, hp, cellIdx); if (!r) return;
  const t = now(); history.push(hp); const move = history.length;
  const x0 = cellIdx % W + 0.5, y0 = ((cellIdx / W) | 0) + 0.5;
  drops.push({ x: x0, y: y0, t0: t });
  const t1 = t + 0.17;
  for (const ray of r.rays) {
    const [dx, dy] = DIRS[ray.dir];
    let x1, y1;
    if (ray.end >= 0) { x1 = ray.end % W + 0.5 - dx * 0.42; y1 = ((ray.end / W) | 0) + 0.5 - dy * 0.42; }
    else { x1 = dx > 0 ? W : dx < 0 ? 0 : x0; y1 = dy > 0 ? H : dy < 0 ? 0 : y0; }
    const dist = Math.hypot(x1 - x0, y1 - y0);
    trails.push({ x0, y0, x1, y1, t0: t1, dur: dist / SPEED, move, fizzle: r.hits.length === 0, seed: Math.random() * 100 });
    if (ray.tile >= 0) {
      const arrive = t1 + dist / SPEED;
      if (r.hits.includes(ray.tile)) {
        tv[ray.tile].liftT0 = arrive; tv[ray.tile].flaked = false;
        const c = board.tileCell[ray.tile];
        erases.push({ x: c % W + 0.5, y: ((c / W) | 0) + 0.5, r: 0.62, a: 1, t0: arrive + 0.7, dur: 1.4, move });
        setTimeout(() => sfx(), (arrive - now() + 0.55) * 1000);
      } else tv[ray.tile].shineT0 = arrive;
    }
    if (dist > 0.05) erases.push({ line: [x0, y0, x1, y1], a: 0.16, t0: t1, dur: dist / SPEED + 0.4, move });
  }
  hp = applyHits(hp, r.hits);
  if (isClear(hp, board.nTiles)) wonAt = t + 2.0;
  else if (!analyze(board, { hp }).solvable) lostAt = lostAt ?? t + 2.2; // the room turns a little after the mistake, never instantly
}
function undo() {
  if (!history.length) return;
  hp = history.pop(); wonAt = null;
  const m = history.length, t = now();
  trails = trails.filter(x => x.move <= m); erases = erases.filter(x => x.move <= m);
  for (let i = 0; i < board.nTiles; i++) if (hp[i] > 0 && (tv[i].liftT0 !== null)) tv[i] = { liftT0: null, flaked: false, shineT0: null, appearT0: t };
  lostAt = analyze(board, { hp }).solvable ? null : lostAt;
}

// ---------- sound (the designer's picks from the Godot build) ----------
const params = new URLSearchParams(location.search);
let soundOn = !params.has('mute'), started = false;
const calm = new Audio('../../godot/audio/calm.mp3'), lost = new Audio('../../godot/audio/lost.mp3');
calm.loop = lost.loop = true; calm.volume = 0.35; lost.volume = 0;
const lifts = ['lift_1', 'lift_2'].map(n => `../../godot/audio/sfx/${n}.wav`);
function startAudio() { if (started || !soundOn) return; started = true; calm.play().catch(() => {}); lost.play().catch(() => {}); }
function sfx() { if (!soundOn) return; const a = new Audio(lifts[(Math.random() * 2) | 0]); a.volume = 0.55; a.play().catch(() => {}); }
function toggleSound() { soundOn = !soundOn; if (soundOn) { started = false; startAudio(); } else { calm.pause(); lost.pause(); } document.getElementById('sound').textContent = soundOn ? '♪ 소리' : '♪ 꺼짐'; }

// ---------- drawing ----------
function drawRoom(t) {
  const g = ctx.createRadialGradient(vw / 2, vh * 0.45, 0, vw / 2, vh * 0.45, Math.max(vw, vh) * 0.7);
  g.addColorStop(0, '#221d27'); g.addColorStop(1, '#0a080c');
  ctx.fillStyle = g; ctx.fillRect(0, 0, vw, vh);
}
function drawFrame(x, y, w, h) {
  const f = cell * 0.26;
  ctx.save(); ctx.shadowColor = 'rgba(0,0,0,0.6)'; ctx.shadowBlur = 40; ctx.shadowOffsetY = 18;
  ctx.fillStyle = '#2a1d15'; ctx.fillRect(x - f, y - f, w + 2 * f, h + 2 * f); ctx.restore();
  const g = ctx.createLinearGradient(x - f, y - f, x + w + f, y + h + f); g.addColorStop(0, '#5a3f2a'); g.addColorStop(0.5, '#3b2819'); g.addColorStop(1, '#22160f');
  ctx.fillStyle = g; ctx.fillRect(x - f, y - f, w + 2 * f, h + 2 * f);
  ctx.strokeStyle = 'rgba(210,175,110,0.55)'; ctx.lineWidth = 1.5; ctx.strokeRect(x - f * 0.35, y - f * 0.35, w + f * 0.7, h + f * 0.7);
  ctx.strokeStyle = 'rgba(0,0,0,0.6)'; ctx.lineWidth = 2; ctx.strokeRect(x - 1, y - 1, w + 2, h + 2);
}
function composeVeil(t) {
  const g = veilWork.g, w = veilWork.w, h = veilWork.h;
  g.globalCompositeOperation = 'source-over'; g.clearRect(0, 0, w, h); g.drawImage(veilBase.c, 0, 0, w, h);
  g.globalCompositeOperation = 'destination-out';
  for (const e of erases) {
    const k = ease(clamp((t - e.t0) / e.dur)); if (k <= 0) continue;
    if (e.line) {
      g.strokeStyle = `rgba(0,0,0,${e.a * k})`; g.lineCap = 'round'; g.lineWidth = cell * 0.22;
      g.beginPath(); g.moveTo(VX(e.line[0]), VY(e.line[1])); g.lineTo(VX(e.line[2]), VY(e.line[3])); g.stroke();
    } else {
      for (const [ddx, ddy, rr] of [[0, 0, 1], [0.18, -0.12, 0.7], [-0.15, 0.16, 0.75]]) {
        const x = VX(e.x + ddx), y = VY(e.y + ddy), R = e.r * cell * rr * k;
        const gr = g.createRadialGradient(x, y, 0, x, y, R); gr.addColorStop(0, `rgba(0,0,0,${e.a})`); gr.addColorStop(0.6, `rgba(0,0,0,${e.a * 0.85})`); gr.addColorStop(1, 'rgba(0,0,0,0)');
        g.fillStyle = gr; g.beginPath(); g.arc(x, y, R, 0, 7); g.fill();
      }
    }
  }
  g.globalCompositeOperation = 'source-over';
}
function drawTrail(tr, t) {
  const p = clamp((t - tr.t0) / Math.max(0.001, tr.dur)); if (p <= 0) return;
  const life = tr.fizzle ? 0.9 : 2.4, fade = 1 - clamp((t - tr.t0 - tr.dur) / life); if (fade <= 0) return;
  const x0 = PX(tr.x0), y0 = PY(tr.y0), x1 = PX(tr.x0 + (tr.x1 - tr.x0) * p), y1 = PY(tr.y0 + (tr.y1 - tr.y0) * p);
  const len = Math.hypot(x1 - x0, y1 - y0); if (len < 1) return;
  const nx = -(y1 - y0) / len, ny = (x1 - x0) / len, steps = Math.max(2, len / 6 | 0);
  ctx.save(); ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  const path = (wob, off) => { ctx.beginPath(); for (let i = 0; i <= steps; i++) { const s = i / steps, j = Math.sin(tr.seed + s * len * 0.09) * wob + off; const x = x0 + (x1 - x0) * s + nx * j, y = y0 + (y1 - y0) * s + ny * j; i ? ctx.lineTo(x, y) : ctx.moveTo(x, y); } };
  ctx.strokeStyle = `rgba(52,34,20,${0.28 * fade})`; ctx.lineWidth = cell * 0.2; path(cell * 0.02, 0); ctx.stroke();
  ctx.strokeStyle = `rgba(52,34,20,${0.22 * fade})`; ctx.lineWidth = cell * 0.09; path(cell * 0.03, 0); ctx.stroke();
  ctx.strokeStyle = `rgba(255,244,220,${0.35 * fade})`; ctx.lineWidth = cell * 0.025; path(cell * 0.015, -cell * 0.04); ctx.stroke();
  // threads swelling across the wet line: the weave the solvent follows
  ctx.strokeStyle = `rgba(40,25,12,${0.22 * fade})`; ctx.lineWidth = 1;
  ctx.beginPath(); for (let d = 4; d < len; d += 4.2) { const x = x0 + (x1 - x0) * d / len, y = y0 + (y1 - y0) * d / len; ctx.moveTo(x - nx * cell * 0.1, y - ny * cell * 0.1); ctx.lineTo(x + nx * cell * 0.1, y + ny * cell * 0.1); } ctx.stroke();
  if (p < 1) { ctx.fillStyle = 'rgba(255,248,230,0.9)'; ctx.beginPath(); ctx.arc(x1, y1, cell * 0.035, 0, 7); ctx.fill(); }
  ctx.restore();
}
function drawDrop(d, t) {
  const k = t - d.t0, x = PX(d.x), y = PY(d.y);
  if (k < 0.17) {
    const fy = y - (1 - k / 0.17) * cell * 0.9;
    ctx.fillStyle = 'rgba(235,245,240,0.9)'; ctx.beginPath(); ctx.ellipse(x, fy, cell * 0.035, cell * 0.055, 0, 0, 7); ctx.fill();
  } else if (k < 0.9) {
    const s = (k - 0.17) / 0.73;
    ctx.strokeStyle = `rgba(250,240,220,${0.6 * (1 - s)})`; ctx.lineWidth = 2; ctx.beginPath(); ctx.ellipse(x, y, cell * (0.08 + s * 0.38), cell * (0.06 + s * 0.3), 0, 0, 7); ctx.stroke();
    ctx.fillStyle = `rgba(60,40,25,${0.25 * (1 - s)})`; ctx.beginPath(); ctx.arc(x, y, cell * 0.14, 0, 7); ctx.fill();
  }
}
function spawnFlakes(t, i) {
  const c = board.tileCell[i], cx = c % W + 0.5, cy = ((c / W) | 0) + 0.5, col = tileArt[i].col;
  for (let k = 0; k < 16; k++) {
    const a = Math.random() * Math.PI * 2, sp = 0.6 + Math.random() * 1.6;
    flakes.push({ x: cx + Math.cos(a) * 0.2, y: cy + Math.sin(a) * 0.2, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp - 1.4, rot: Math.random() * 7, vr: (Math.random() - 0.5) * 9,
      s: 0.05 + Math.random() * 0.1, col: shade(col, -0.1 - Math.random() * 0.35), t0: t, life: 1.2 + Math.random() * 0.6, curl: Math.random() * 7, pts: Array.from({ length: 5 }, (_, j) => [Math.cos(j / 5 * 6.28) * (0.6 + Math.random() * 0.5), Math.sin(j / 5 * 6.28) * (0.6 + Math.random() * 0.5)]) });
  }
  stains.push({ x: cx, y: cy, t0: t });
}
function drawTile(i, t) {
  const v = tv[i], art = tileArt[i];
  const lifting = v.liftT0 !== null && t >= v.liftT0;
  if (hp[i] <= 0 && (v.liftT0 === null || v.flaked)) return;
  let tau = lifting ? t - v.liftT0 : -1;
  if (lifting && tau >= 0.8) { if (!v.flaked) { v.flaked = true; spawnFlakes(t, i); } return; }
  const c = board.tileCell[i], x = PX(c % W + 0.5), y = PY(((c / W) | 0) + 0.5);
  const appear = clamp((t - v.appearT0) / 0.35);
  let lift = 0, scale = 1, wet = 0;
  if (lifting) { wet = Math.sin(clamp(tau / 0.35) * Math.PI / 2); scale = 1 + 0.05 * Math.sin(tau * 22) * (1 - tau / 0.8); lift = clamp((tau - 0.3) / 0.5); }
  if (v.shineT0 !== null && t >= v.shineT0) wet = Math.max(wet, 0.6 * (1 - clamp((t - v.shineT0) / 0.7)));
  if (hover >= 0 && hoverHits.includes(i)) wet = Math.max(wet, 0.25 + 0.1 * Math.sin(t * 5));
  ctx.save(); ctx.globalAlpha = appear * (1 - lift * 0.3); ctx.translate(x, y - lift * cell * 0.08); ctx.scale(scale * (1 + lift * 0.06), scale * (1 + lift * 0.06));
  ctx.shadowColor = 'rgba(0,0,0,0.5)'; ctx.shadowBlur = cell * (0.06 + lift * 0.18); ctx.shadowOffsetY = cell * (0.03 + lift * 0.1);
  ctx.drawImage(art.base.c, -art.S / 2, -art.S / 2, art.S, art.S);
  ctx.shadowColor = 'transparent';
  if (wet > 0) { ctx.globalAlpha = appear * wet; ctx.drawImage(art.gloss.c, -art.S / 2, -art.S / 2, art.S, art.S); }
  if (lift > 0) {
    ctx.globalAlpha = appear * lift; ctx.strokeStyle = 'rgba(20,12,8,0.9)'; ctx.lineWidth = 1.3;
    for (const line of art.cracks) { ctx.beginPath(); line.forEach(([a, b], k) => k ? ctx.lineTo(a, b) : ctx.moveTo(a, b)); ctx.stroke(); }
  }
  ctx.restore();
}
function drawFlakes(t, dt) {
  flakes = flakes.filter(f => t - f.t0 < f.life);
  for (const f of flakes) {
    f.vy += 7 * dt; f.x += f.vx * dt; f.y += f.vy * dt; f.vx *= 0.98; f.rot += f.vr * dt;
    const k = (t - f.t0) / f.life;
    ctx.save(); ctx.translate(PX(f.x), PY(f.y)); ctx.rotate(f.rot); ctx.scale(Math.cos(f.curl + k * 9), 1);
    ctx.globalAlpha = 1 - clamp((k - 0.55) / 0.45); ctx.fillStyle = f.col;
    const s = f.s * cell; ctx.beginPath(); f.pts.forEach(([a, b], j) => j ? ctx.lineTo(a * s, b * s) : ctx.moveTo(a * s, b * s)); ctx.closePath(); ctx.fill();
    ctx.fillStyle = 'rgba(255,255,255,0.25)'; ctx.fillRect(-s * 0.3, -s * 0.3, s * 0.3, s * 0.15);
    ctx.restore();
  }
}
let hoverHits = [], hoverRays = null;
function drawHover(t) {
  if (hover < 0 || wonAt || !hoverRays) return;
  const x0 = hover % W + 0.5, y0 = ((hover / W) | 0) + 0.5;
  ctx.save(); ctx.setLineDash([2, 6]); ctx.lineCap = 'round'; ctx.lineWidth = 1.5;
  ctx.strokeStyle = hoverHits.length ? 'rgba(245,225,175,0.45)' : 'rgba(245,225,175,0.2)';
  ctx.beginPath();
  for (const ray of hoverRays) {
    const [dx, dy] = DIRS[ray.dir]; let x1, y1;
    if (ray.end >= 0) { x1 = ray.end % W + 0.5 - dx * 0.42; y1 = ((ray.end / W) | 0) + 0.5 - dy * 0.42; } else { x1 = dx > 0 ? W : dx < 0 ? 0 : x0; y1 = dy > 0 ? H : dy < 0 ? 0 : y0; }
    ctx.moveTo(PX(x0), PY(y0)); ctx.lineTo(PX(x1), PY(y1));
  }
  ctx.stroke(); ctx.restore();
}
function drawSwab(t) {
  if (mouse.x < 0) return;
  const press = mouse.down ? 0.75 : 1;
  ctx.save(); ctx.translate(mouse.x, mouse.y); ctx.rotate(-0.75);
  ctx.strokeStyle = '#c9a777'; ctx.lineWidth = 3.5; ctx.lineCap = 'round'; ctx.beginPath(); ctx.moveTo(0, 10); ctx.lineTo(0, 86); ctx.stroke();
  ctx.strokeStyle = 'rgba(0,0,0,0.25)'; ctx.lineWidth = 1; ctx.beginPath(); ctx.moveTo(1.2, 12); ctx.lineTo(1.2, 86); ctx.stroke();
  const recent = drops.length && t - drops[drops.length - 1].t0 < 1.5;
  const g = ctx.createRadialGradient(-2, 2, 1, 0, 6, 11); g.addColorStop(0, '#fffdf8'); g.addColorStop(1, recent ? '#d8cbb2' : '#e4ddd0');
  ctx.fillStyle = g; ctx.beginPath(); ctx.ellipse(0, 8 * press, 7, 11 * press, 0, 0, 7); ctx.fill();
  ctx.restore();
}

let last = now();
function frame() {
  const t = now(), dt = Math.min(0.05, t - last); last = t;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  drawRoom(t);
  const px = ox - pad, py = oy - pad, pw = W * cell + pad * 2, ph = H * cell + pad * 2;
  drawFrame(px, py, pw, ph);
  ctx.drawImage(scene.c, px, py, pw, ph);
  composeVeil(t);
  const winK = wonAt ? ease(clamp((t - wonAt) / 3.5)) : 0;
  ctx.save(); ctx.globalAlpha = 0.86 * (1 - winK); ctx.drawImage(veilWork.c, px, py, pw, ph); ctx.restore();
  // wet stains where paint came off
  stains = stains.filter(s => t - s.t0 < 3);
  for (const s of stains) { const k = (t - s.t0) / 3; ctx.fillStyle = `rgba(40,26,16,${0.3 * (1 - k)})`; ctx.beginPath(); ctx.arc(PX(s.x), PY(s.y), cell * 0.38 * (1 + k * 0.2), 0, 7); ctx.fill(); }
  // the room's mood: after a dead end the canvas slowly dries and greys
  dryK = lostAt && t > lostAt ? Math.max(dryK, ease(clamp((t - lostAt) / 3.5))) : Math.max(0, dryK - dt * 2.5);
  for (const tr of trails) drawTrail(tr, t);
  drawHover(t);
  for (let i = 0; i < board.nTiles; i++) drawTile(i, t);
  drawFlakes(t, dt);
  drops = drops.filter(d => t - d.t0 < 1); for (const d of drops) drawDrop(d, t);
  if (dryK > 0.01) {
    ctx.save(); ctx.beginPath(); ctx.rect(px, py, pw, ph); ctx.clip();
    ctx.globalCompositeOperation = 'saturation'; ctx.globalAlpha = 0.75 * dryK; ctx.fillStyle = '#808080'; ctx.fillRect(px, py, pw, ph);
    ctx.globalCompositeOperation = 'source-over'; ctx.globalAlpha = 0.4 * dryK; ctx.drawImage(cracks.c, px, py, pw, ph);
    ctx.globalAlpha = 0.25 * dryK; ctx.fillStyle = '#0c0a10'; ctx.fillRect(px, py, pw, ph);
    ctx.restore();
  }
  if (wonAt && t > wonAt) { // a band of light passes as the last of the overpaint lets go
    const k = clamp((t - wonAt) / 3.5), bx = px - pw * 0.4 + (pw * 1.8) * k;
    ctx.save(); ctx.beginPath(); ctx.rect(px, py, pw, ph); ctx.clip(); ctx.globalCompositeOperation = 'screen';
    const g = ctx.createLinearGradient(bx - pw * 0.25, py, bx + pw * 0.25, py + ph * 0.3); g.addColorStop(0, 'rgba(255,220,160,0)'); g.addColorStop(0.5, `rgba(255,220,160,${0.35 * (1 - k * 0.6)})`); g.addColorStop(1, 'rgba(255,220,160,0)');
    ctx.fillStyle = g; ctx.fillRect(px, py, pw, ph); ctx.restore();
  }
  if (started && soundOn) { calm.volume = 0.35 * (1 - dryK); lost.volume = 0.35 * dryK; }
  drawSwab(t);
  requestAnimationFrame(frame);
}

// ---------- input ----------
function cellAt(x, y) { const cx = Math.floor((x - ox) / cell), cy = Math.floor((y - oy) / cell); return cx >= 0 && cy >= 0 && cx < W && cy < H ? cy * W + cx : -1; }
function updateHover() {
  hover = cellAt(mouse.x, mouse.y);
  const r = hover >= 0 ? probe(board, hp, hover) : null;
  if (!r) { hover = -1; hoverHits = []; hoverRays = null; } else { hoverHits = r.hits; hoverRays = r.rays; }
}
cv.addEventListener('pointermove', e => { mouse.x = e.clientX; mouse.y = e.clientY; updateHover(); });
cv.addEventListener('pointerleave', () => { mouse.x = -99; hover = -1; });
cv.addEventListener('pointerdown', e => { mouse.down = true; mouse.x = e.clientX; mouse.y = e.clientY; startAudio(); const c = cellAt(e.clientX, e.clientY); if (c >= 0) strike(c); updateHover(); });
addEventListener('pointerup', () => { mouse.down = false; });
addEventListener('keydown', e => { const k = e.key.toLowerCase(); if (k === 'z') undo(); if (k === 'r') reset(); if (k === 'm') toggleSound(); updateHover(); });
document.getElementById('undo').onclick = () => { undo(); updateHover(); };
document.getElementById('restart').onclick = () => { reset(); updateHover(); };
document.getElementById('sound').onclick = toggleSound;
if (!soundOn) document.getElementById('sound').textContent = '♪ 꺼짐';
addEventListener('resize', layout);
window.__mock = { strike, undo, reset, state: () => ({ hp, lostAt, wonAt, dryK }) }; // for checking in a browser console

layout(); reset(); frame();
