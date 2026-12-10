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

// 2026-12-10, round 4: the designer found grove2 too childish and asked for a serious, detailed look like
// big fantasy MMO / dark action-RPG art. Same rules: name the qualities, never a studio, game or its characters.
const SERIOUS = [
  'Serious, mature fantasy game art in a stylized hand-painted 3D style: weighty, slightly exaggerated proportions, chunky but richly detailed forms,',
  'hand-painted textures with baked light and shadow, clear material definition (weathered carved stone, tarnished bronze, rough crystal, moss, old wood), worn chipped edges, ornamental carved trim.',
  'Moody, dramatic lighting with strong contrast and coloured rim light, atmospheric depth, a sense of an ancient, sacred and slightly dangerous place.',
  'No cute faces, nothing childish or toy-like, no cartoon eyes. A finished in-game screenshot from a premium puzzle game, readable at phone size.',
  'No text, no letters, no UI, no logos, no characters, symbols or races from any existing game.',
].join(' ');
const BOARD_SPARSE = [
  'Seen from a high three-quarter angle: a square puzzle board of 8 columns by 6 rows, filling the middle of the image: an ancient ritual floor of carved, weathered stone slabs set into the ground, each slab one cell, with faint engraved runes and grout lines.',
  'Only 10 soulstones on the board, most of a colour sharing a row or column with its partner; the other cells are empty slabs.',
  'Each soulstone is a rough, heavy shard of raw crystal held in a small cradle of carved stone and tarnished bronze bands, and inside it an imprisoned spirit: a swirling, faintly humanoid wisp of light and mist, ghostly and solemn, no face drawn. Four colours: deep ember red, cold sky blue, pale gold, spectral green; each clearly distinct, all the same shape.',
  'One cell holds a sealed stone: a black obsidian block wrapped in heavy iron chains and nailed with iron spikes, corrupted violet light leaking through cracks, menacing, clearly "never break this".',
  'One cell holds a massive weathered standing stone stump that blocks the way.',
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

Object.assign(V, {
  barrow: { style: SERIOUS, prompt: `An ancient burial ground in a misty highland pine forest at dusk, old carved standing stones and leaning grave markers around the edge, low fog, cold blue twilight with warm torchlight. ${BOARD_SPARSE} A crackling lightning bolt from a dark storm sky strikes one empty slab and forks straight along its row and column; two blue soulstones crack open and their ghostly spirits rise, solemn and luminous.` },
  temple: { style: SERIOUS, prompt: `The overgrown courtyard of a ruined mountain temple of an old forgotten people, huge carved stone pillars and broken braziers, roots cracking the floor, golden late light through storm clouds, drifting embers. ${BOARD_SPARSE} A lightning bolt strikes one empty slab and forks along its row and column; where it reaches two red soulstones they shatter and their spirits rise in a spiral of light.` },
  crypt: { style: SERIOUS + ' Darker, grittier, more desaturated and gothic, closer to realism, heavy shadows.', prompt: `A torchlit underground crypt beneath a ruined cathedral, cracked flagstones, iron candelabra, cobwebs, a crumbling vaulted ceiling. ${BOARD_SPARSE} A bolt of pale lightning bursts down through a crack in the vault into one empty slab and forks along its row and column; two green soulstones break and their spirits rise.` },
});

// 2026-12-10, round 5: the designer picked barrow #1. Sent with it as ref=. The board is painted into the
// backdrop (5 x 5 slabs) so the pieces share its light; objects come as sprites lit the same way.
const LIT = 'Lit exactly as in the attached image: cold blue moonlight from the upper left, warm orange torch rim light from the lower right, same high three-quarter camera angle.';
Object.assign(V, {
  barrowBoard: { style: SERIOUS, prompt: [
    'Repaint the attached image as the same place, same camera angle, same light and mood, with these changes:',
    'the board in the middle is exactly 5 columns by 5 rows of large square carved stone slabs, a clean regular grid with straight grout lines, centred in the image and filling about the middle 55% of its width;',
    'all 25 slabs are EMPTY: no crystals, no cradles, no standing stone, no chained block, no lightning, no spirits, nothing standing on the board;',
    'the slab engravings are shallow and low in contrast so that objects placed on the slabs will read clearly; the board is evenly lit, a little brighter than its surroundings.',
    'Keep the torches in braziers, the carved standing stones, the ruined arch, the pines, the fog and the stormy night sky around it.',
  ].join(' ') },
  barrowStones: { style: SERIOUS, size: '1024x1024', bg: 'transparent', prompt: [
    'Paint a 2 by 2 sprite sheet of four soulstones in exactly the style of the soulstones in the attached image:',
    'each a rough heavy shard of raw crystal held upright in a small cradle of carved dark stone and tarnished bronze bands. Inside each crystal, a swirl of glowing coloured smoke, NO figure and NO face.',
    'Top-left deep ember red, top-right cold sky blue, bottom-left pale gold, bottom-right spectral green. All four the same shape and size.',
    LIT, 'Each centred in its quarter with generous empty space, nothing touching the edges. Fully transparent background, no ground, no cast shadow, no frame, no grid lines.',
  ].join(' ') },
  barrowProps: { style: SERIOUS, size: '1024x1024', bg: 'transparent', prompt: [
    'Paint a 2 by 2 sprite sheet in exactly the style of the attached image:',
    'top-left the sealed stone: a black obsidian block wrapped in heavy iron chains and iron spikes, corrupted violet light leaking through its cracks;',
    'top-right a massive weathered standing stone stump with a carved spiral, moss at its base, about as wide as one slab;',
    'bottom-left a small low scatter of broken crystal shards and dust lying flat on the ground, neutral grey with faint glints;',
    'bottom-right a flat, dark scorch mark burned into stone, seen from above at the same angle, with a few dying embers.',
    LIT, 'Each centred in its quarter with empty space, nothing touching the edges. Fully transparent background, no cast shadow, no frame, no grid lines.',
  ].join(' ') },
});

// 2026-12-10, round 6: the designer: round 5 "is just photoreal, not stylized". Keep the serious tone and the barrow,
// but push the rendering to stylized hand-painted 3D: big simple shapes, painted textures, no photographic detail.
const STYLIZED = [
  'Stylized hand-painted 3D fantasy game art with a serious, ancient, mystical tone (not cute, not childish).',
  'NOT photorealistic: no photographic textures, no realistic micro-detail, no film grain, no HDR look.',
  'Every surface is a hand-painted diffuse texture: big confident brush strokes, painted-in light and shadow, painted highlights on bevelled edges, low-frequency detail.',
  'Big simple chunky shapes and exaggerated proportions: thick heavy slabs, rounded bevelled stone edges, oversized crystals, bold readable silhouettes, like a painted 3D miniature diorama.',
  'Saturated colour with a strong colour-temperature contrast: cool teal-violet moonlight against warm orange torchlight, painted rim light.',
  'Readable at phone size. No text, no letters, no UI, no logos, no characters, symbols or races from any existing game.',
].join(' ');
Object.assign(V, {
  barrowStyl: { style: STYLIZED, prompt: [
    'Repaint the attached image in the stylized hand-painted style described: the same place and the same composition (a 5 by 5 board of large carved stone slabs on an ancient burial ground in a pine forest at night, braziers with fire, standing stones, a ruined arch, fog, a stormy sky),',
    'but simplify every surface into big painted shapes with fewer, larger engraved runes. The board is empty.',
  ].join(' ') },
  barrowStylScene: { style: STYLIZED, prompt: `An ancient burial ground in a misty pine forest at night: carved standing stones, braziers with fire, a ruined arch on a hill, a stormy sky. Seen from a high three-quarter angle, a 5 by 5 board of large carved stone slabs fills the middle. On it 7 soulstones: each a clear, glassy, oversized crystal in a chunky carved stone-and-bronze cradle, with a glowing coloured gas swirling inside it (ember red, cold blue, pale gold, spectral green); one crystal holds two colours tangling together. One sealed black block bound in chains with violet light leaking out; one mossy standing stone stump. A lightning bolt strikes an empty slab and forks along its row and column.` },
});

// 2026-12-10, round 7: the designer picked barrowStylScene #2. Sent with it as ref=. The crystal comes EMPTY and
// apart from its cradle: the spirit inside is drawn in code (drifting coloured gas, two tangling for a mixed stone).
const LIT_S = 'Lit as in the attached image: cool teal-violet moonlight from the upper left, warm orange torchlight from the lower right, same high three-quarter camera angle, same stylized hand-painted rendering.';
Object.assign(V, {
  stylBoard: { style: STYLIZED, prompt: [
    'Repaint the attached image as the same place in the same stylized hand-painted style and light, with these changes:',
    'the board in the middle is exactly 5 columns by 5 rows of large, thick, square carved stone slabs in a clean regular grid with straight, even gaps, seen from the same high angle, its top and bottom edges horizontal, centred and filling about the middle 55% of the image width, with a carved stone frame around it;',
    'all 25 slabs are EMPTY: no crystals, no cradles, no chained block, no stump, no lightning; the slab surfaces are calm and only faintly engraved so objects on them read clearly.',
    'Keep the braziers with fire, the carved standing stones with spirals, the ruined arch on the hill, the pines, the fog and the stormy violet sky.',
  ].join(' ') },
  stylPieces: { style: STYLIZED, size: '1024x1024', bg: 'transparent', prompt: [
    'Paint a 2 by 2 sprite sheet in exactly the style of the objects in the attached image:',
    'top-left: one soulstone crystal on its own, WITHOUT its cradle: a tall, chunky, faceted crystal, completely EMPTY and clear like thick glass, colourless with only faint pale blue-grey tints, bright painted highlights on its facets and edges, nothing inside it;',
    'top-right: the cradle on its own, without a crystal: the chunky carved stone-and-bronze holder from the image, its empty socket open at the top;',
    'bottom-left: the sealed black stone block bound with heavy rusty chains, violet light leaking from its cracks;',
    'bottom-right: the mossy standing stone stump with a carved spiral.',
    LIT_S, 'Each centred in its quarter with generous empty space, nothing touching the edges. Fully transparent background, no ground, no cast shadow, no frame, no grid lines.',
  ].join(' ') },
  stylBits: { style: STYLIZED, size: '1024x1024', bg: 'transparent', prompt: [
    'Paint a 2 by 2 sprite sheet in exactly the style of the attached image:',
    'top-left: a small low scatter of broken clear crystal shards and bronze bits lying flat on the ground;',
    'top-right: a flat dark scorch mark burned into stone with a few glowing embers, seen from the same high angle;',
    'bottom-left: the empty cradle broken in two, tipped over;',
    'bottom-right: a single large broken crystal shard lying on its side.',
    LIT_S, 'Each centred in its quarter with empty space, nothing touching the edges. Fully transparent background, no cast shadow, no frame, no grid lines.',
  ].join(' ') },
});

const args = Object.fromEntries(process.argv.slice(3).map(a => a.split('=')));
const which = process.argv[2] === 'all' ? ['grove', 'meadow', 'ruins', 'shaman'] : [process.argv[2]];
if (!which.every(v => V[v])) { console.error(`variants: ${Object.keys(V).join(', ')}, all`); process.exit(1); }
const refs = args.ref ? args.ref.split(',') : [];
const n = Number(args.n ?? 1), quality = args.quality ?? 'high';
const model = args.model ?? (refs.length ? 'gpt-image-2.6-sunburst' : 'gpt-image-2.6-flare');
const stamp = new Date().toISOString().replace(/[-:]/g, '').slice(0, 13);

await Promise.all(which.map(async v => {
  const spec = { size: '1536x1024', bg: 'opaque', ...(typeof V[v] === 'string' ? { prompt: V[v] } : V[v]) };
  const prompt = `${spec.style ?? STYLE} ${spec.prompt}`;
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
