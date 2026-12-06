// Paint candidates for the hidden paintings with the OpenAI Images API (needs OPENAI_API_KEY; costs credits).
//   node tools/paint.mjs <scene> [n=3] [quality=high] [model=...] [ref=path,path...]
// Scenes marked ref: true are drawn against art/reference/sheet.png (the designer's pick, 2026-12-05).
// Writes art/candidates/<scene>/<scene>-<time>-<i>.png and the prompt beside them (.txt). With ref=, the
// images are sent as references (the edits endpoint) so the house, the two people and the motifs stay the
// same from painting to painting. The designer picks; nothing here goes into the game by itself.
// The style and motif texts are docs/art-style.md sections 1-7: change them there and here together.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { basename } from 'node:path';

const KEY = process.env.OPENAI_API_KEY;
if (!KEY) { console.error('OPENAI_API_KEY is not set'); process.exit(1); }

// docs/art-style.md section 4 and 5 (word for word)
const M = {
  painter: 'a tall thin person with slightly stooped shoulders, short hair, a work shirt with rolled sleeves, paint on the hands, seen from behind',
  hidden: 'a smaller person with one long braid down the back, a long plain coat over trousers, always wearing the scarf, seen from behind',
  scarf: 'a chunky hand-knitted wool scarf in muted vermilion, fringe on one end only, one darned patch in paler yarn near the middle',
  cups: 'two identical handleless white bowl-shaped cups side by side, one with a small chip in the rim, one half full with a spoon resting in it',
  letter: 'a folded yellowed envelope, the address lines on its front left blank, sealed with a plain muted-vermilion wax seal',
  book: 'a small cloth-bound book, a length of the same muted-vermilion yarn as the scarf tucked between its pages as a bookmark',
  house: 'a two-storey timber house: one tall round-arched window in the main room only (every other window is plain and rectangular), wide plank floors, a narrow steep staircase, an attic under a sloping roof',
};

// docs/art-style.md section 7
const style = ({ focus, red = true }) => [
  'Ink line and transparent watercolour wash on cream paper, by one hand.',
  'Limited palette: umber ink, warm greys, cream paper; grey-blue only for sky and glass.',
  red ? `One muted vermilion accent and no other red: ${M.scarf}.` : 'No red anywhere.',
  `Hatching only in the shadows; lit surfaces are clean washes. Detail gathered around ${focus}, fading to loose wash toward the edges.`,
  'Soft overcast light, no light rays. Faces are never visible.',
  'No steam, no ivy, no birds, no dust motes, no solid black silhouettes, no lettering or text of any kind.',
].join(' ');

const SCENES = {
  // the reference sheet every later painting is drawn against
  sheet: {
    prompt: () => [
      style({ focus: 'the two figures' }),
      'A single reference sheet from the painter\'s sketchbook, studies spread across one page with space between them, no labels:',
      `(1) ${M.painter}, full figure;`,
      `(2) ${M.hidden}, full figure, the scarf around the neck;`,
      `(3) the scarf alone, laid flat: ${M.scarf};`,
      `(4) ${M.cups};`,
      `(5) ${M.letter};`,
      `(6) a small study inside ${M.house}: the round-arched window and the narrow steep staircase beside it.`,
      'The two people are drawn to the same scale so their heights compare.',
    ].join(' '),
  },

  // ---- chapter 1 (docs/story.md): the early years, ordinary days, the two of them together. These are the
  // paintings as painted, before the overpaint: the hidden person is in them.
  ch1_window: {
    ref: true,
    prompt: () => [
      style({ focus: 'the two cups on the table' }),
      `A painting of a quiet morning inside ${M.house}, by the round-arched window.`,
      `${M.hidden}, standing at the window and looking out at a garden.`,
      `${M.painter}, younger, dark-haired, sitting at a small plank table nearby, seen from behind, a sketchbook open.`,
      `On the table: ${M.cups}.`,
      'An ordinary, unremarkable day; nothing dramatic.',
    ].join(' '),
  },
  ch1_courtyard: {
    ref: true,
    prompt: () => [
      style({ focus: 'the scarf hanging on the line' }),
      `A painting of the small yard behind ${M.house}, the round-arched window seen in the wall above.`,
      `Washing hangs on a line between two posts, and among it the scarf: ${M.scarf}.`,
      `${M.hidden}, without the scarf today, pegging a sheet to the line.`,
      `${M.painter}, younger, dark-haired, carrying a basket from the door, seen from behind.`,
      'Packed earth, a bench, a wooden bucket; an ordinary day.',
    ].join(' '),
  },

  // ---- chapter 2 (docs/story.md): the growing years. People are behind things, beyond doors (the shield
  // rule: sight passes on beyond what was lifted). Both a little older than in chapter 1.
  ch2_doorway: {
    ref: true,
    prompt: () => [
      style({ focus: 'the open doorway' }),
      `A painting looking along a narrow hallway inside ${M.house} (the staircase is not in view), towards an open door at the far end.`,
      `In the foreground, ${M.painter}, a few years older, dark-haired, standing at an easel, seen from behind.`,
      `Through the far doorway, in the next room and half hidden by the door frame, ${M.hidden}, a few years older, sitting on the floor reading ${M.book}.`,
      'A coat on a peg, a pair of boots by the wall; an ordinary afternoon.',
    ].join(' '),
  },
  ch2_kitchen: {
    ref: true,
    prompt: () => [
      style({ focus: 'the gap between the hanging sheet and the dresser' }),
      `A painting of the kitchen of ${M.house} (the staircase is not in view): a plank table, a stove, a tall dresser with plates.`,
      `${M.painter}, a few years older, dark-haired, at the stove, seen from behind.`,
      `Behind a sheet hung up to dry across the room, only partly visible through the gap beside the dresser, ${M.hidden}, a few years older.`,
      `On the table, ${M.book}.`,
      'Things stand in front of things; nothing dramatic.',
    ].join(' '),
  },

  // ---- chapter 3 (docs/story.md): danger begins. Curtains half drawn, rooms smaller, one cup instead of
  // two. From here the red shows only faintly (paint-pass --red below 1): the scarf is kept out of sight.
  ch3_curtain: {
    ref: true,
    prompt: () => [
      style({ focus: 'the hand on the half-drawn curtain' }),
      `A painting of the main room of ${M.house} at dusk, the round-arched window with a heavy curtain drawn half across it.`,
      `${M.painter}, a few years older still, dark hair, standing at the window holding the edge of the curtain, looking out through the gap, seen from behind.`,
      `Far from the window, low in the shadowed corner, ${M.hidden}, sitting on the floor with knees drawn up, the scarf folded in the lap and mostly hidden.`,
      'On the plank table, a single white handleless bowl-shaped cup, empty; only one.',
      'The room feels smaller and closed; dim, quiet, nothing dramatic happens.',
    ].join(' '),
  },
  ch3_stairwell: {
    ref: true,
    prompt: () => [
      style({ focus: 'the cracked glass of the leaning frame' }),
      `A painting of the narrow steep staircase of ${M.house} in the evening, seen from the foot of the stairs.`,
      `${M.hidden}, high up the stairs near the attic hatch, partly cut off by the stair wall, climbing, seen from behind; the scarf not visible.`,
      `${M.painter}, at the foot of the stairs, holding a small oil lamp low, seen from behind.`,
      'Against the wall below the stairs leans an empty picture frame, its glass cracked across.',
      'Drawn in the same ink line and wash as the people; no solid black shapes.',
    ].join(' '),
  },

  // ---- chapter 4 (docs/story.md): paintings hidden from the start: the painter paints the hidden person as
  // something else (a coat among coats, a shape behind canvases), and their colour lies only in the underlayer.
  // The workbench object is a key. Same dim and faint red as chapter 3 (paint-pass --dim 0.35 --red 0.4).
  ch4_coatstand: {
    ref: true,
    prompt: () => [
      style({ focus: 'the coats on the stand and the key on the small table' }),
      `A painting of the narrow entrance hall of ${M.house} by the plain rectangular front door, closed, in the evening (no arches in this room).`,
      'A tall wooden coatstand crowded with long dark coats hanging one over another.',
      `Standing pressed among the hanging coats so that at first it looks like one more coat on the stand, ${M.hidden}, seen from behind, the long braid and a thin edge of the scarf just showing between the coats.`,
      'On a small narrow table by the door, an old iron door key, at true size, and a candle in a holder, unlit.',
      'Boots on the floor; nobody else in the hall. Quiet, held breath, nothing dramatic.',
    ].join(' '),
  },
  ch4_alcove: {
    ref: true,
    prompt: () => [
      style({ focus: 'the canvas on the easel' }),
      `A painting of a cramped corner of the main room of ${M.house} used as a studio, in the evening, the round-arched window just out of frame, its grey light on the side of the easel.`,
      `${M.painter}, older, dark hair with a little grey, at the easel, seen from behind, brush raised.`,
      'On the easel a canvas in progress: a figure laid in with a muted vermilion underpainting, half covered already by grey-umber strokes that turn it into a hanging coat.',
      `Behind the easel, in a shallow recess in the wall, half hidden by canvases leaning against each other, ${M.hidden}, sitting still, seen from behind, the scarf not visible.`,
      'Jars of brushes, a rag, a palette on a stool. Dim, quiet, nothing dramatic.',
    ].join(' '),
  },
};
// The sheet draws the scarf and cups as enlarged studies; without this the scenes copy that size
// (2026-12-05: in ch1_courtyard a cup came out as big as a head).
const SCALE = 'Everything at true size next to the people: a cup fits in one hand, the scarf is about a hand wide; objects farther away are smaller.';
const REF_NOTE = "The first attached image is the painter's reference sheet: draw the same two people (same build, clothes, hair), the same scarf, cups and house exactly as on it. Its objects are enlarged studies, not their size in a scene. Do not copy its layout; paint the scene described. " + SCALE;

// fix mode: node tools/paint.mjs fix <image.png> "<what to change>" [n=2]
// Edits one candidate, keeping everything else; the result goes beside it as <name>-fix-<time>-<i>.png.
const fix = process.argv[2] === 'fix';
const args = Object.fromEntries(process.argv.slice(fix ? 5 : 3).map(a => a.split('=')));
const scene = fix ? basename(process.argv[3]).replace(/-\d{8}T\d{4}.*$/, '') : process.argv[2];
if (!fix && !SCENES[scene]) { console.error(`scenes: ${Object.keys(SCENES).join(', ')}, or fix <image> "<change>"`); process.exit(1); }
const n = Number(args.n ?? (fix ? 2 : 3));
const quality = args.quality ?? 'high';
const refs = fix ? [process.argv[3], 'art/reference/sheet.png']
  : args.ref ? args.ref.split(',') : (SCENES[scene].ref ? ['art/reference/sheet.png'] : []);
const model = args.model ?? (refs.length ? 'gpt-image-2.6-sunburst' : 'gpt-image-2.6-flare');
const prompt = fix
  ? `Edit the first image. Change only this: ${process.argv[4]} Keep everything else exactly as it is: composition, people, poses, line, colours, paper. The second image is the reference sheet for what the objects look like (its objects are enlarged studies). ${SCALE}`
  : (refs.length ? REF_NOTE + ' ' : '') + SCENES[scene].prompt();
const prefix = fix ? `${basename(process.argv[3], '.png')}-fix` : scene;

const dir = new URL(`../art/candidates/${scene}/`, import.meta.url);
mkdirSync(dir, { recursive: true });
const stamp = new Date().toISOString().replace(/[-:]/g, '').slice(0, 13);

const t0 = Date.now();
let res;
if (refs.length) {
  const form = new FormData();
  form.set('model', model);
  form.set('prompt', prompt);
  form.set('n', String(n));
  form.set('size', '1536x1024');
  form.set('quality', quality);
  for (const r of refs) form.append('image[]', new Blob([readFileSync(r)], { type: 'image/png' }), basename(r));
  res = await fetch('https://api.openai.com/v1/images/edits', { method: 'POST', headers: { Authorization: `Bearer ${KEY}` }, body: form });
} else {
  res = await fetch('https://api.openai.com/v1/images/generations', {
    method: 'POST',
    headers: { Authorization: `Bearer ${KEY}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ model, prompt, n, size: '1536x1024', quality, output_format: 'png' }),
  });
}
if (!res.ok) { console.error(`HTTP ${res.status} ${await res.text()}`); process.exit(1); }
const out = await res.json();
out.data.forEach((d, i) => {
  const name = `${prefix}-${stamp}-${i + 1}`;
  writeFileSync(new URL(`${name}.png`, dir), Buffer.from(d.b64_json, 'base64'));
  writeFileSync(new URL(`${name}.txt`, dir), `${model} ${quality}${refs.length ? ` refs: ${refs.join(', ')}` : ''}\n\n${prompt}\n`);
  console.log(`art/candidates/${scene}/${name}.png`);
});
console.log(`${((Date.now() - t0) / 1000).toFixed(0)}s, usage ${JSON.stringify(out.usage ?? {})}`);
