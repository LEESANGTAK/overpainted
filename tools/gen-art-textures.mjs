// Offline procedural heightfield & normal-map texture baker for The Overpainted.
// Zero external dependencies (Node built-ins only).
// Usage: node tools/gen-art-textures.mjs
import { mkdirSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { deflateSync } from 'node:zlib';

const OUT_DIR = resolve(import.meta.dirname, '..', 'godot', 'assets', 'textures');
mkdirSync(OUT_DIR, { recursive: true });

// ---------- Minimal RGBA PNG encoder ----------
const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    t[n] = c >>> 0;
  }
  return t;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const len = data.length;
  const out = Buffer.allocUnsafe(12 + len);
  out.writeUInt32BE(len, 0);
  out.write(type, 4, 4, 'ascii');
  data.copy(out, 8);
  out.writeUInt32BE(crc32(out.subarray(4, 8 + len)), 8 + len);
  return out;
}

function encodePNG(width, height, rgba) {
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.allocUnsafe(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;

  const stride = width * 4;
  const raw = Buffer.allocUnsafe((stride + 1) * height);
  for (let y = 0; y < height; y++) {
    const rowOff = y * (stride + 1);
    raw[rowOff] = 0; // filter None
    rgba.copy(raw, rowOff + 1, y * stride, (y + 1) * stride);
  }
  const idat = deflateSync(raw, { level: 9 });
  return Buffer.concat([
    sig,
    pngChunk('IHDR', ihdr),
    pngChunk('IDAT', idat),
    pngChunk('IEND', Buffer.alloc(0)),
  ]);
}

function writePNG(name, width, height, rgba) {
  writeFileSync(join(OUT_DIR, name), encodePNG(width, height, rgba));
}

// ---------- Deterministic math & noise ----------
const clamp = (v, lo, hi) => (v < lo ? lo : v > hi ? hi : v);
const lerp = (a, b, t) => a + (b - a) * t;
const smoothstep = (e0, e1, x) => {
  const t = clamp((x - e0) / (e1 - e0), 0, 1);
  return t * t * (3 - 2 * t);
};

function mulberry32(seed) {
  let a = seed >>> 0;
  return () => {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function hash2(ix, iy, seed) {
  let h = Math.imul(ix, 374761393) + Math.imul(iy, 668265263) + Math.imul(seed, 1442695041);
  h = (h ^ (h >>> 13)) >>> 0;
  h = Math.imul(h, 1274126177) >>> 0;
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}

function hash2v(ix, iy, seed) {
  return [hash2(ix, iy, seed), hash2(ix, iy, seed + 1013904223)];
}

function valueNoise(x, y, seed) {
  const ix = Math.floor(x);
  const iy = Math.floor(y);
  const fx = x - ix;
  const fy = y - iy;
  const ux = fx * fx * (3 - 2 * fx);
  const uy = fy * fy * (3 - 2 * fy);
  const a = hash2(ix, iy, seed);
  const b = hash2(ix + 1, iy, seed);
  const c = hash2(ix, iy + 1, seed);
  const d = hash2(ix + 1, iy + 1, seed);
  return lerp(lerp(a, b, ux), lerp(c, d, ux), uy);
}

function periodicNoise(x, y, period, seed) {
  const ix = Math.floor(x);
  const iy = Math.floor(y);
  const fx = x - ix;
  const fy = y - iy;
  const ux = fx * fx * (3 - 2 * fx);
  const uy = fy * fy * (3 - 2 * fy);
  const mod = (n) => ((n % period) + period) % period;
  const x0 = mod(ix), x1 = mod(ix + 1);
  const y0 = mod(iy), y1 = mod(iy + 1);
  const a = hash2(x0, y0, seed);
  const b = hash2(x1, y0, seed);
  const c = hash2(x0, y1, seed);
  const d = hash2(x1, y1, seed);
  return lerp(lerp(a, b, ux), lerp(c, d, ux), uy);
}

function fbm(x, y, seed, octaves = 4) {
  let sum = 0;
  let amp = 0.5;
  let norm = 0;
  let freq = 1;
  for (let i = 0; i < octaves; i++) {
    sum += amp * valueNoise(x * freq, y * freq, seed + i * 97);
    norm += amp;
    amp *= 0.5;
    freq *= 2.03;
  }
  return sum / norm;
}

function worleyEdge(x, y, seed) {
  const ix = Math.floor(x);
  const iy = Math.floor(y);
  const fx = x - ix;
  const fy = y - iy;
  let d1 = 99;
  let d2 = 99;
  for (let dy = -1; dy <= 1; dy++) {
    for (let dx = -1; dx <= 1; dx++) {
      const [ox, oy] = hash2v(ix + dx, iy + dy, seed);
      const px = dx + ox - fx;
      const py = dy + oy - fy;
      const d = Math.hypot(px, py);
      if (d < d1) {
        d2 = d1;
        d1 = d;
      } else if (d < d2) {
        d2 = d;
      }
    }
  }
  return d2 - d1;
}

function bakeNormalMap(height, w, h, strength) {
  const out = Buffer.allocUnsafe(w * h * 4);
  const at = (x, y) => height[clamp(y, 0, h - 1) * w + clamp(x, 0, w - 1)];
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const dx = (at(x + 1, y) - at(x - 1, y)) * 0.5 * strength;
      const dy = (at(x, y + 1) - at(x, y - 1)) * 0.5 * strength;
      // Godot 2D: +X right, +Y down, +Z out toward viewer.
      // Slope rising toward +X (dx > 0) has normal tilted left (-X -> R < 0.5).
      let nx = -dx;
      let ny = -dy;
      let nz = 1.0;
      const inv = 1.0 / Math.hypot(nx, ny, nz);
      nx *= inv;
      ny *= inv;
      nz *= inv;
      const o = (y * w + x) * 4;
      out[o] = Math.round(clamp((nx * 0.5 + 0.5) * 255, 0, 255));
      out[o + 1] = Math.round(clamp((ny * 0.5 + 0.5) * 255, 0, 255));
      out[o + 2] = Math.round(clamp((nz * 0.5 + 0.5) * 255, 0, 255));
      out[o + 3] = 255;
    }
  }
  return out;
}

function bakePeriodicNormalMap(height, w, h, strength) {
  const out = Buffer.allocUnsafe(w * h * 4);
  const at = (x, y) => height[(((y % h) + h) % h) * w + (((x % w) + w) % w)];
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const dx = (at(x + 1, y) - at(x - 1, y)) * 0.5 * strength;
      const dy = (at(x, y + 1) - at(x, y - 1)) * 0.5 * strength;
      let nx = -dx;
      let ny = -dy;
      let nz = 1.0;
      const inv = 1.0 / Math.hypot(nx, ny, nz);
      nx *= inv;
      ny *= inv;
      nz *= inv;
      const o = (y * w + x) * 4;
      out[o] = Math.round(clamp((nx * 0.5 + 0.5) * 255, 0, 255));
      out[o + 1] = Math.round(clamp((ny * 0.5 + 0.5) * 255, 0, 255));
      out[o + 2] = Math.round(clamp((nz * 0.5 + 0.5) * 255, 0, 255));
      out[o + 3] = 255;
    }
  }
  return out;
}

// ---------- 1. Palette-Knife Dab Variants (4x) ----------
// A dab is one pass of the knife (2026-12-05, art pass "not a jelly button"): laid on thin and
// broken where the knife touched down, flattened along its pass with drag lines, piled into a ridge
// where it lifted off. Matte: oil paint dried in an attic, not candy. Square enough to read as a cell.
function bakeDabVariant(variant) {
  const S = 256;
  const seed = 7100 + variant * 131;
  const H = new Float32Array(S * S);
  const depthArr = new Float32Array(S * S);
  const alphaArr = new Float32Array(S * S);
  const glossArr = new Float32Array(S * S);
  const aoArr = new Float32Array(S * S);

  // the knife's pass: mostly sideways, a little tilted, alternating direction
  const angle = [-0.10, 0.14, 0.06, -0.16][variant] + (variant % 2 ? Math.PI : 0);
  const ca = Math.cos(angle);
  const sa = Math.sin(angle);
  const halfU = 0.80; // along the pass
  const halfV = 0.72; // across it

  for (let py = 0; py < S; py++) {
    const ny = (py / (S - 1)) * 2 - 1;
    for (let px = 0; px < S; px++) {
      const nx = (px / (S - 1)) * 2 - 1;
      const idx = py * S + px;
      const u = nx * ca + ny * sa;  // -1: where the knife touched down, +1: where it lifted
      const v = -nx * sa + ny * ca;

      // outline: a squarish slab whose sides waver and chip, wider where more paint was pushed
      const sideNoise = (fbm(u * 3.2 + 4, v * 0.8 + variant, seed + 3, 4) - 0.5) * 0.10
        + (valueNoise(u * 14, v * 2 + 9, seed + 5) - 0.5) * 0.035;
      const endNoise = (fbm(v * 3.5 + 7, u * 0.5, seed + 11, 4) - 0.5) * 0.12;
      const widen = 0.05 * smoothstep(-0.8, 0.6, u);
      const dv = halfV + widen + sideNoise - Math.abs(v);
      const du = halfU + endNoise - Math.abs(u + 0.02);
      // rounded corners: a soft minimum of the two distances
      const kr = 0.07;
      const depth = -kr * Math.log(Math.exp(-dv / kr) + Math.exp(-du / kr));
      depthArr[idx] = depth;
      if (depth <= -0.02) {
        H[idx] = 0; alphaArr[idx] = 0; glossArr[idx] = 0.3; aoArr[idx] = 1; continue;
      }
      const d = Math.max(0, depth);

      // thickness grows along the pass; a ridge where the knife lifted off
      const along = smoothstep(-0.85, 0.55, u);
      const body = lerp(0.14, 0.50, along);
      const ridgeAt = halfU - 0.13 + endNoise * 0.6;
      const ridge = Math.exp(-Math.pow((u - ridgeAt) / 0.075, 2)) * (0.26 + 0.12 * fbm(v * 5, 3, seed + 17, 2));
      // paint squeezed out along both sides of the knife
      const lip = Math.exp(-Math.pow((dv - 0.045) / 0.03, 2)) * 0.10 * along;
      // drag lines along the pass (the knife's nicks), finer bristle-free texture
      const drag = (fbm(u * 1.6, v * 26 + 3, seed + 41, 3) - 0.5) * 0.10
        + Math.sin(v * 31 + fbm(u * 2, v * 4, seed + 43, 2) * 6) * 0.018;
      const tooth = (valueNoise(nx * 30, ny * 30, seed + 157) - 0.5) * 0.025;
      const edge = smoothstep(0.0, 0.035, d);
      H[idx] = Math.max(0, edge * (body + drag * along + tooth) + ridge * edge + lip);

      // where it touched down the paint is thin and breaks over the weave
      const dry = 1 - smoothstep(-0.78, -0.35, u);
      const grain = fbm(u * 9, v * 3.5, seed + 61, 4);
      const broken = dry > 0 ? smoothstep(dry * 0.62 - 0.08, dry * 0.62 + 0.08, grain) : 1;
      alphaArr[idx] = smoothstep(0.0, 0.02, depth) * broken;
      glossArr[idx] = clamp(0.30 + ridge * 0.5 + drag * 0.6, 0.15, 0.55);
      const underRidge = Math.exp(-Math.pow((u - ridgeAt + 0.1) / 0.05, 2)) * 0.16;
      aoArr[idx] = clamp(1.0 - underRidge - (1 - edge) * 0.12, 0.7, 1.0);
    }
  }

  const albedo = Buffer.allocUnsafe(S * S * 4);
  const spec = Buffer.allocUnsafe(S * S * 4);
  const normal = bakeNormalMap(H, S, S, 30.0);

  for (let py = 0; py < S; py++) {
    for (let px = 0; px < S; px++) {
      const idx = py * S + px;
      const o = idx * 4;
      const hx0 = H[py * S + Math.max(0, px - 1)];
      const hx1 = H[py * S + Math.min(S - 1, px + 1)];
      const hy0 = H[Math.max(0, py - 1) * S + px];
      const hy1 = H[Math.min(S - 1, py + 1) * S + px];
      const slope = clamp((hx1 - hx0) * 1.2 + (hy1 - hy0) * 1.2, -0.14, 0.14);
      // flat, even colour: the light does the modelling, not a baked bevel
      const thin = 1 - smoothstep(0.1, 0.35, H[idx]);
      const shade = clamp(0.93 * aoArr[idx] + slope * 0.35 + thin * 0.05, 0.72, 1.0);
      const g = Math.round(shade * 255);
      albedo[o] = g; albedo[o + 1] = g; albedo[o + 2] = g;
      albedo[o + 3] = Math.round(alphaArr[idx] * 255);
      spec[o] = Math.round(glossArr[idx] * 255);
      spec[o + 1] = Math.round(aoArr[idx] * 255);
      spec[o + 2] = Math.round(clamp(H[idx], 0, 1) * 255);
      spec[o + 3] = 255;
    }
  }

  writePNG(`dab_${variant}_albedo.png`, S, S, albedo);
  writePNG(`dab_${variant}_normal.png`, S, S, normal);
  writePNG(`dab_${variant}_spec.png`, S, S, spec);
}

// ---------- 2. Palette-Knife Swirled & Folded Oil Mix Masks (4x) ----------
function bakeMixSwirl(variant) {
  const S = 256;
  const seed = 9200 + variant * 179;
  const out = Buffer.allocUnsafe(S * S * 4);
  const strokeAngle = [-0.28, 0.34, -0.12, 0.22][variant];
  const ca = Math.cos(strokeAngle);
  const sa = Math.sin(strokeAngle);
  const [cx, cy] = [[0.09, -0.06], [-0.08, 0.08], [0.06, 0.09], [-0.09, -0.05]][variant];
  const twistDir = variant % 2 === 0 ? 1 : -1;
  const twistStrength = [2.75, 3.05, 2.65, 2.95][variant];

  for (let py = 0; py < S; py++) {
    const ny = (py / (S - 1)) * 2 - 1;
    for (let px = 0; px < S; px++) {
      const nx = (px / (S - 1)) * 2 - 1;
      const rx = nx * ca - ny * sa;
      const ry = nx * sa + ny * ca;

      const dx = rx - cx;
      const dy = ry - cy;
      const r = Math.hypot(dx, dy);
      const twist = twistDir * twistStrength * Math.exp(-r * r * 1.75);
      const ct = Math.cos(twist);
      const st = Math.sin(twist);
      const ux = dx * ct - dy * st;
      const uy = dx * st + dy * ct;

      const fold = (fbm(ux * 1.7 + 2.3, uy * 1.7 + 4.1, seed, 3) - 0.5) * 0.42;
      const bristle = fbm(ux * 1.8 + fold, uy * 9.5 + fold * 2.5, seed + 41, 4) - 0.5;
      const hair = fbm(ux * 2.4, uy * 20.0, seed + 89, 2) - 0.5;

      const s = uy + fold + bristle * 0.28 + hair * 0.09;
      let mask = smoothstep(-0.24, 0.24, s);

      // Localized secondary folded ribbon wisps dragged into each lobe (no repeating stripes)
      const wispB = Math.exp(-Math.pow((uy + 0.34 + fold * 0.65 + bristle * 0.14 - 0.22 * ux * ux) / 0.095, 2))
        * Math.exp(-Math.pow((ux - 0.1) / 0.46, 2));
      const wispA = Math.exp(-Math.pow((uy - 0.36 + fold * 0.65 + bristle * 0.14 + 0.2 * ux * ux) / 0.085, 2))
        * Math.exp(-Math.pow((ux + 0.12) / 0.44, 2));
      mask = clamp(mask + wispB * 0.72 * (1.0 - mask) - wispA * 0.66 * mask, 0, 1);

      const byte = Math.round(mask * 255);
      const o = (py * S + px) * 4;
      out[o] = byte;
      out[o + 1] = byte;
      out[o + 2] = byte;
      out[o + 3] = 255;
    }
  }
  writePNG(`mix_swirl_${variant}.png`, S, S, out);
}

// ---------- 3. Craquelure Crack Maps ----------
function bakeCraquelure() {
  const S = 256;
  const seed = 5501;
  const H = new Float32Array(S * S);
  const maskBuf = Buffer.allocUnsafe(S * S * 4);

  for (let py = 0; py < S; py++) {
    const ny = py / (S - 1);
    for (let px = 0; px < S; px++) {
      const nx = px / (S - 1);
      const wx = (fbm(nx * 6.0, ny * 6.0, seed + 11, 3) - 0.5) * 0.14;
      const wy = (fbm(nx * 6.0, ny * 6.0, seed + 29, 3) - 0.5) * 0.14;
      const e1 = worleyEdge((nx + wx) * 3.8, (ny + wy) * 3.8, seed + 47);
      const e2 = worleyEdge((nx + wx * 0.6) * 8.4, (ny + wy * 0.6) * 8.4, seed + 89);

      const cPrimary = 1.0 - smoothstep(0.012, 0.052, e1);
      const cSecondary = (1.0 - smoothstep(0.008, 0.036, e2)) * 0.72;
      const cAll = Math.max(cPrimary, cSecondary);

      const idx = py * S + px;
      H[idx] = -cAll; // recessed crack groove
      const o = idx * 4;
      maskBuf[o] = Math.round(clamp(cAll, 0, 1) * 255);
      maskBuf[o + 1] = Math.round(clamp(cPrimary, 0, 1) * 255);
      maskBuf[o + 2] = 0;
      maskBuf[o + 3] = 255;
    }
  }

  const normBuf = bakeNormalMap(H, S, S, 26.0);
  writePNG('crack_mask.png', S, S, maskBuf);
  writePNG('crack_normal.png', S, S, normBuf);
}

// ---------- 4. Seamless Tileable Woven Linen Canvas ----------
function bakeLinen() {
  const S = 256;
  const threads = 32; // 8 px per thread, strictly periodic
  const H = new Float32Array(S * S);
  const albedo = Buffer.allocUnsafe(S * S * 4);

  for (let py = 0; py < S; py++) {
    const v = (py / S) * threads;
    const iy = Math.floor(v);
    const fy = v - iy;
    for (let px = 0; px < S; px++) {
      const u = (px / S) * threads;
      const ix = Math.floor(u);
      const fx = u - ix;

      const parity = (ix + iy) & 1;
      // Thread profile across width (smooth rounded yarn cross-section)
      const wx = Math.sin(fx * Math.PI);
      const wy = Math.sin(fy * Math.PI);
      const slubX = periodicNoise(u * 0.25, iy * 0.5, threads / 2, 1201) * 0.18;
      const slubY = periodicNoise(ix * 0.5, v * 0.25, threads / 2, 1297) * 0.18;
      const fine = periodicNoise(u * 2.0, v * 2.0, threads * 2, 1381) * 0.06;

      // Over/under weave modulation
      const archX = 0.5 + 0.5 * Math.cos((fy - 0.5) * Math.PI * (parity === 0 ? 1 : -1));
      const archY = 0.5 + 0.5 * Math.cos((fx - 0.5) * Math.PI * (parity === 1 ? 1 : -1));
      const hWarp = wx * (0.65 + 0.35 * archX) * (0.9 + slubX);
      const hWeft = wy * (0.65 + 0.35 * archY) * (0.9 + slubY);
      const hVal = Math.max(hWarp, hWeft) + fine;

      const idx = py * S + px;
      H[idx] = hVal;

      const tone = clamp(0.91 + hVal * 0.085, 0.88, 1.0);
      const b = Math.round(tone * 255);
      const o = idx * 4;
      albedo[o] = b;
      albedo[o + 1] = b;
      albedo[o + 2] = b;
      albedo[o + 3] = 255;
    }
  }

  const normal = bakePeriodicNormalMap(H, S, S, 18.0);
  writePNG('linen_albedo.png', S, S, albedo);
  writePNG('linen_normal.png', S, S, normal);
}

// ---------- 5. Hand-Torn Paper Masking Tape ----------
function bakeTape() {
  const W = 256;
  const Hh = 64;
  const H = new Float32Array(W * Hh);
  const albedo = Buffer.allocUnsafe(W * Hh * 4);
  const seed = 3107;

  for (let py = 0; py < Hh; py++) {
    const ny = (py / (Hh - 1)) * 2 - 1; // -1..1
    for (let px = 0; px < W; px++) {
      const nx = px / (W - 1); // 0..1

      // Jagged hand-torn left/right paper ends (asymmetric fBM + multi-freq jagged tear)
      const tearL = 0.042 + (fbm(0.7, ny * 6.5 + 1.1, seed, 4) - 0.5) * 0.085 + 0.012 * Math.sin(ny * 7.3 + 1.9);
      const tearR = 0.958 - (fbm(3.4, ny * 6.5 + 4.2, seed + 17, 4) - 0.5) * 0.085 - 0.012 * Math.cos(ny * 8.1 - 0.7);

      // Slight crepe flutter on top/bottom edges
      const topEdge = -0.78 + (fbm(nx * 9.0, 1.2, seed + 41, 3) - 0.5) * 0.05;
      const botEdge = 0.78 + (fbm(nx * 9.0, 4.7, seed + 59, 3) - 0.5) * 0.05;

      const dX = Math.min(nx - tearL, tearR - nx);
      const dY = Math.min(ny - topEdge, botEdge - ny);

      const alphaX = smoothstep(0.0, 0.018, dX);
      const alphaY = smoothstep(0.0, 0.05, dY);
      // Paper fibers along torn ends
      const fiberAlpha = clamp(alphaX * alphaY * (0.94 + 0.06 * fbm(nx * 24.0, ny * 4.0, seed + 83, 2)), 0, 1);

      // Longitudinal crepe-paper wrinkles
      const crepe = (fbm(nx * 3.5, ny * 14.0, seed + 101, 4) - 0.5) * 0.24;
      const ridge = Math.sin(nx * 46.0 + crepe * 8.0) * 0.045;
      const paperGrain = (fbm(nx * 36.0, ny * 18.0, seed + 137, 2) - 0.5) * 0.08;
      const bevel = Math.min(smoothstep(0.0, 0.03, dX), smoothstep(0.0, 0.09, dY));
      const hVal = bevel * (0.45 + crepe * 0.35 + ridge + paperGrain);

      const idx = py * W + px;
      H[idx] = hVal;

      const shade = clamp(0.91 + crepe * 0.14 + ridge * 0.6 - (1.0 - bevel) * 0.1, 0.76, 0.99);
      const b = Math.round(shade * 255);
      const o = idx * 4;
      albedo[o] = b;
      albedo[o + 1] = b;
      albedo[o + 2] = b;
      albedo[o + 3] = Math.round(fiberAlpha * 242);
    }
  }

  const normal = bakeNormalMap(H, W, Hh, 24.0);
  writePNG('tape_strip_albedo.png', W, Hh, albedo);
  writePNG('tape_strip_normal.png', W, Hh, normal);
}

// ---------- 6. Chipped Paint Flake Variants (4x) ----------
function bakeFlake(variant) {
  const S = 64;
  const rng = mulberry32(4400 + variant * 97);
  const verts = [];
  const nVerts = 6 + (variant % 3);
  for (let i = 0; i < nVerts; i++) {
    const a = (i / nVerts) * Math.PI * 2 + (rng() - 0.5) * 0.35;
    const rad = 0.52 + rng() * 0.28;
    verts.push([Math.cos(a) * rad, Math.sin(a) * rad]);
  }

  const distToPoly = (x, y) => {
    let inside = false;
    let minD = 99;
    for (let i = 0, j = verts.length - 1; i < verts.length; j = i++) {
      const [xi, yi] = verts[i];
      const [xj, yj] = verts[j];
      if (((yi > y) !== (yj > y)) && (x < ((xj - xi) * (y - yi)) / (yj - yi + 1e-9) + xi)) inside = !inside;
      const dx = xj - xi;
      const dy = yj - yi;
      const t = clamp(((x - xi) * dx + (y - yi) * dy) / (dx * dx + dy * dy + 1e-9), 0, 1);
      minD = Math.min(minD, Math.hypot(x - (xi + t * dx), y - (yi + t * dy)));
    }
    return inside ? minD : -minD;
  };

  const out = Buffer.allocUnsafe(S * S * 4);
  for (let py = 0; py < S; py++) {
    const ny = (py / (S - 1)) * 2 - 1;
    for (let px = 0; px < S; px++) {
      const nx = (px / (S - 1)) * 2 - 1;
      const d = distToPoly(nx, ny);
      const alpha = smoothstep(0.0, 0.06, d);
      const bevel = smoothstep(0.0, 0.16, d);
      const grain = (fbm(nx * 5.0, ny * 5.0, 6100 + variant * 31, 3) - 0.5) * 0.16;
      const topLeft = clamp((-nx - ny) * 0.08, -0.1, 0.12);
      const shade = clamp(0.76 + bevel * 0.16 + topLeft + grain, 0.65, 1.0);
      const b = Math.round(shade * 255);
      const o = (py * S + px) * 4;
      out[o] = b;
      out[o + 1] = b;
      out[o + 2] = b;
      out[o + 3] = Math.round(alpha * 255);
    }
  }
  writePNG(`flake_${variant}.png`, S, S, out);
}

// ---------- 7. Soft Radial Light Falloff ----------
function bakeLightSoft() {
  const S = 256;
  const out = Buffer.allocUnsafe(S * S * 4);
  for (let py = 0; py < S; py++) {
    const ny = (py / (S - 1)) * 2 - 1;
    for (let px = 0; px < S; px++) {
      const nx = (px / (S - 1)) * 2 - 1;
      const r = Math.hypot(nx, ny) / 0.96;
      const falloff = r >= 1.0 ? 0.0 : Math.pow(1.0 - r * r, 2.2);
      const byte = Math.round(clamp(falloff, 0, 1) * 255);
      const o = (py * S + px) * 4;
      out[o] = 255;
      out[o + 1] = 255;
      out[o + 2] = 255;
      out[o + 3] = byte;
    }
  }
  writePNG('light_soft.png', S, S, out);
}

for (let v = 0; v < 4; v++) {
  bakeDabVariant(v);
  bakeMixSwirl(v);
  bakeFlake(v);
}
bakeCraquelure();
bakeLinen();
bakeTape();
bakeLightSoft();

console.log(`Baked art textures into ${OUT_DIR}`);
