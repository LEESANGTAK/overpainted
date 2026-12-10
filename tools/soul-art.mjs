// Key-art candidates for the soulstone theme (2026-12-10) with the OpenAI Images API (needs OPENAI_API_KEY; costs credits).
//   node tools/soul-art.mjs <variant|all> [n=1] [quality=high] [model=...]
// Writes art/candidates/soul-<variant>/<variant>-<time>-<i>.png and the prompt beside it (.txt).
// The designer picks one as the style reference; nothing here goes into the game by itself.
// Prompts name the qualities of the style, never a studio or a game: the world is our own.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { basename } from 'node:path';

const KEY = process.env.OPENAI_API_KEY;
if (!KEY) { console.error('OPENAI_API_KEY is not set'); process.exit(1); }

const STYLE = [
  'Stylized hand-painted fantasy game art, a finished screenshot from a polished mobile puzzle game.',
  'Chunky, exaggerated, slightly oversized forms with strong simple silhouettes; big readable shapes first, little fine detail.',
  'Visible painterly brush texture on every surface, soft hand-painted gradients, warm rim light, saturated but harmonious colours.',
  'Everything reads clearly at phone size. No text, no letters, no UI numbers, no logos, no characters from any existing game.',
].join(' ');

const BOARD = [
  'Seen from a high three-quarter angle: a square puzzle board of 8 columns by 6 rows of flat ground cells, set into the ground of the scene and filling the middle of the image.',
  'About half the cells hold a soulstone: a chunky rounded crystal-like stone, each with a glowing spirit wisp trapped inside, in one of four colours: ember red, sky blue, sun yellow, leaf green. Each colour is clearly distinct and the stones are the same shape apart from colour.',
  'The other cells are empty ground, plain and readable.',
  'One cell holds a sealed stone: a dark stone bound with iron chains and glowing runes, something ominous trapped inside, clearly "do not break".',
  'One cell holds a plain mossy boulder that blocks the way.',
].join(' ');

const V = {
  grove: `A sunny forest clearing at the edge of an ancient wood, soft grass and moss around the board, wildflowers, warm afternoon light. ${BOARD} A bolt of crackling white-blue lightning strikes one empty cell, forking along its row and column; where it touches two stones of the same colour, their spirits burst free and float upward as little glowing wisps.`,
  meadow: `A bright, cosy hillside meadow above a little village, rolling green hills and big round clouds, toy-like and cheerful, mid-morning light. ${BOARD} No lightning yet: a calm moment before the first strike, a few spirit wisps drifting above the stones.`,
  ruins: `An old stone circle of carved standing stones in a grassy glade at golden dusk, ancient tribal totems around the edge, fireflies. ${BOARD} The board is laid into the worn flagstones of the circle. A thick lightning bolt from a dark storm cloud strikes one empty cell, sparks running along the row and column.`,
  shaman: `A wide grassy plateau under a dramatic sky. At the bottom edge, seen from behind, a stocky original shaman character with a fur mantle, a carved wooden staff and a feathered headdress raises the staff to the sky. ${BOARD} Lightning comes down from the clouds into one empty cell and forks along the row and column; freed spirits rise from two matching stones.`,
  // 2026-12-10, round 2: the designer picked grove. Sent with that image as the reference (ref=).
  grove2: [
    'Repaint the attached image as the same sunny forest clearing, same camera angle, same warm afternoon light and the same 8 by 6 board of earthen cells, but change these things:',
    'Make it look like a real level of a sparse logic puzzle: only 10 soulstones on the board, placed so that most stones of a colour share a row or a column with their partner; every other cell is empty ground.',
    'The soulstones are no longer faceted shiny gems: each is a heavy, rough, chunky lump of raw crystal ore with a rounded, slightly lopsided silhouette, chipped edges, big flat painted planes and visible thick brush strokes, low gloss, like a hand-sculpted toy painted by hand. The trapped spirit glows softly through the stone as a small wisp with a cute face. Four colours: ember red, sky blue, sun yellow, leaf green.',
    'Keep the chained dark sealed stone with its purple runes and the mossy boulder, both drawn in the same chunky painted way.',
    'Calm the surroundings: keep the grass, moss, a few flowers and one old tree at the edge, but fewer small details, softer and less saturated than the board, so the board is clearly the brightest and clearest thing.',
    'Lightning: one crackling bolt strikes a single empty cell and splits into straight forks running exactly along that cell\'s row and column across the ground; at the end of two forks, two blue stones are cracking open and their spirits fly up.',
  ].join(' '),

  // 2026-12-10, round 3: single assets in the style of grove2 #2 (the designer's pick), sent with it as ref=.
  // Sheets are 2x2 on a 1024 square so tools/soul-slice.py can cut them into quarters.
  // Each is `{ prompt, size, bg }`; plain strings above are full scenes (1536x1024, opaque).
  stones: { size: '1024x1024', bg: 'transparent', prompt: [
    'Paint a 2 by 2 sprite sheet of four soulstones exactly in the style of the soulstones in the attached image:',
    'top-left ember red, top-right sky blue, bottom-left sun yellow, bottom-right leaf green.',
    'Each is the same heavy, rough, chunky lump of raw crystal ore, rounded and slightly lopsided, big flat painted planes, thick brush strokes, low gloss, seen from the same high three-quarter angle,',
    'with a small cute spirit face glowing softly from inside. All four the same shape and size, each centred in its quarter with generous empty space around it, nothing touching the edges.',
    'Fully transparent background, no ground, no cast shadow, no frame, no grid lines.',
  ].join(' ') },
  props: { size: '1024x1024', bg: 'transparent', prompt: [
    'Paint a 2 by 2 sprite sheet in exactly the style of the attached image, same high three-quarter angle:',
    'top-left the mossy grey boulder from the image; top-right the dark sealed stone bound with iron chains crossing in an X and glowing purple runes;',
    'bottom-left an empty, broken-open soulstone shell in neutral grey-brown, its spirit gone, cracked in a few chunky pieces;',
    'bottom-right one square earthen ground cell of the board as in the image, flat, seen from the same angle, with tiny tufts of grass at its corners.',
    'Each centred in its quarter with empty space around it, nothing touching the edges. Fully transparent background, no cast shadow, no frame, no grid lines.',
  ].join(' ') },
  spirits: { size: '1024x1024', bg: 'transparent', prompt: [
    'Paint a 2 by 2 sprite sheet of four freed spirits in exactly the style of the blue spirits rising in the attached image:',
    'a small glowing wisp with a cute smiling face and a curling tail, floating upward. Top-left ember red, top-right sky blue, bottom-left sun yellow, bottom-right leaf green.',
    'Same shape and size, each centred in its quarter with empty space around it. Fully transparent background, no frame, no grid lines.',
  ].join(' ') },
  backdrop: { size: '1536x1024', bg: 'opaque', prompt: [
    'Repaint the attached image as the same sunny forest clearing from the same camera angle and light, but with NO board, NO stones, NO lightning and NO spirits:',
    'where the board was there is now a wide, flat, plain patch of soft packed earth and short grass, evenly lit and calm, ready for a puzzle board to be placed on it.',
    'Keep the old tree, the carved standing stones, the boulders and the few flowers around the edges, painted the same way, a little softer.',
  ].join(' ') },
};

const args = Object.fromEntries(process.argv.slice(3).map(a => a.split('=')));
const which = process.argv[2] === 'all' ? ['grove', 'meadow', 'ruins', 'shaman'] : [process.argv[2]];
if (!which.every(v => V[v])) { console.error(`variants: ${Object.keys(V).join(', ')}, all`); process.exit(1); }
const refs = args.ref ? args.ref.split(',') : [];
const n = Number(args.n ?? 1), quality = args.quality ?? 'high';
const model = args.model ?? (refs.length ? 'gpt-image-2.6-sunburst' : 'gpt-image-2.6-flare');
const stamp = new Date().toISOString().replace(/[-:]/g, '').slice(0, 13);

await Promise.all(which.map(async v => {
  const spec = typeof V[v] === 'string' ? { prompt: V[v], size: '1536x1024', bg: 'opaque' } : V[v];
  const prompt = `${STYLE} ${spec.prompt}`;
  const t0 = Date.now();
  let res;
  if (refs.length) {
    const form = new FormData();
    for (const [k, val] of Object.entries({ model, prompt, n: String(n), size: spec.size, quality, background: spec.bg })) form.set(k, val);
    for (const r of refs) form.append('image[]', new Blob([readFileSync(r)], { type: 'image/png' }), basename(r));
    res = await fetch('https://api.openai.com/v1/images/edits', { method: 'POST', headers: { Authorization: `Bearer ${KEY}` }, body: form });
  } else {
    res = await fetch('https://api.openai.com/v1/images/generations', {
      method: 'POST',
      headers: { Authorization: `Bearer ${KEY}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ model, prompt, n, size: spec.size, quality, background: spec.bg, output_format: 'png' }),
    });
  }
  if (!res.ok) { console.error(`${v}: HTTP ${res.status} ${await res.text()}`); return; }
  const out = await res.json();
  const dir = new URL(`../art/candidates/soul-${v}/`, import.meta.url);
  mkdirSync(dir, { recursive: true });
  out.data.forEach((d, i) => {
    const name = `${v}-${stamp}-${i + 1}`;
    writeFileSync(new URL(`${name}.png`, dir), Buffer.from(d.b64_json, 'base64'));
    writeFileSync(new URL(`${name}.txt`, dir), `${model} ${quality}${refs.length ? ` refs: ${refs.join(', ')}` : ''}\n\n${prompt}\n`);
    console.log(`art/candidates/soul-${v}/${name}.png`);
  });
  console.log(`${v}: ${((Date.now() - t0) / 1000).toFixed(0)}s, usage ${JSON.stringify(out.usage ?? {})}`);
}));
