// Generate sound-effect candidates with the ElevenLabs Sound Effects API (needs ELEVENLABS_API_KEY).
//   node tools/sfx.mjs                 every sound, 4 candidates each
//   node tools/sfx.mjs lift peel -n 6  only these, 6 each
//   node tools/sfx.mjs --dry           print what would be made and the credits, make nothing
// Candidates go to audio-candidates/sfx/<name>/ (not in git: they cost credits, keep the folder).
// Then listen and pick in http://localhost:5173/tools/sfx-pick.html (node tools/serve.mjs): the page
// trims and levels the chosen ones and saves them as godot/audio/sfx/<name>_<k>.wav, which the game
// plays instead of its synthesized placeholder (scripts/audio/sfx.gd).
// Cost (ElevenLabs docs, 2026-11-26): 40 credits per second when the duration is given.
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';

// Ceramic tiles (2026-12-07). The paint-era prompts (drop, soak, blistering paint...) are at tag overpainted-final.
const QUIET = 'Dry, close, no room reverb, no music, no voice.';
export const SOUNDS = {
  lift: {
    seconds: 0.5, ko: '짝 맞은 타일이 딸깍 튀어 오름',
    text: [
      `Close-up foley: a single small glazed ceramic tile is knocked loose from a tiled floor and pops up, one crisp bright clack, short and satisfying, like a mahjong tile tapped hard. ${QUIET}`,
      `Close-up foley: one thick glazed ceramic tile flicked up off a ceramic surface, a clean hard "tock" with a tiny glassy ring. ${QUIET}`,
    ],
  },
  peel: {
    seconds: 0.5, ko: '겹친 타일의 위 장만 떨어짐 (아래 장이 남음)',
    text: [
      `Close-up foley: a thin glazed ceramic tile lifted off another tile it was stacked on, a light, higher, delicate clink. Quieter and thinner than a full tile. ${QUIET}`,
      `Close-up foley: two thin porcelain tiles separate, the top one clicks off: a small bright "tik". ${QUIET}`,
    ],
  },
  lift_mix: {
    seconds: 0.5, ko: '두 색 타일이 딸깍 튀어 오름',
    text: [
      `Close-up foley: a glazed ceramic tile pops loose with a quick double click, two clacks a split second apart, bright and crisp. ${QUIET}`,
      `Close-up foley: a ceramic tile made of two glued halves knocked loose, a crisp clack with a second softer click right after. ${QUIET}`,
    ],
  },
  ruin: {
    seconds: 1.0, ko: '깨면 안 되는 타일이 깨짐',
    text: [
      `Close-up foley: an old unglazed terracotta tile cracks in two by mistake, a dull dry crack and a couple of small fragments settling. A little ominous, no boom. ${QUIET}`,
      `Close-up foley: a fired clay tile snaps, a short gritty crack, a tiny crumble after. ${QUIET}`,
    ],
  },
  tape_on: {
    seconds: 0.5, ko: '돌 놓기 (테이프 규칙)',
    text: [
      `Close-up foley: a small heavy slate stone block set down onto a ceramic tile floor, a soft solid low thunk. ${QUIET}`,
      `Close-up foley: a smooth stone placed firmly on a tiled surface, one short dense knock. ${QUIET}`,
    ],
  },
  tape_off: {
    seconds: 0.6, ko: '돌 치우기 (되돌리기)',
    text: [
      `Close-up foley: a small stone block lifted off a ceramic tile floor with a short gritty slide. ${QUIET}`,
      `Close-up foley: a slate stone dragged a few centimetres across glazed tiles and picked up, a brief scrape. ${QUIET}`,
    ],
  },
  palette: {
    seconds: 0.6, ko: '팔레트로 새 타일 내려놓기',
    text: [
      `Close-up foley: a glazed ceramic tile set down into its place on a tiled floor, a light tap and a small settling clink. ${QUIET}`,
      `Close-up foley: a porcelain tile laid gently into a gap among other tiles, a soft click as it seats. ${QUIET}`,
    ],
  },
  restart: {
    seconds: 0.8, ko: '처음부터 (타일이 제자리로)',
    text: [
      `Close-up foley: a handful of small ceramic tiles quickly swept back into place, a soft short cascade of light clicks. ${QUIET}`,
      `Close-up foley: small glazed tiles gathered and set back down together, a gentle rattling clatter that settles. ${QUIET}`,
    ],
  },
  miss: {
    seconds: 0.5, ko: '짝이 안 맞음: 빛이 닿은 타일이 제자리에서 흔들림',
    text: [
      `Close-up foley: a glazed ceramic tile wobbles loose in its seat on a tiled floor and settles back, a quick soft dull double rattle, muted and low, a gentle "nope", not harsh. ${QUIET}`,
      `Close-up foley: a ceramic tile nudged in its grout so it rocks twice and stays put, two small dull taps, wooden and soft, no ring. ${QUIET}`,
    ],
  },
  clear: {
    seconds: 1.5, ko: '판을 다 비움 (레벨 클리어)',
    text: [
      `A short cheerful success jingle for a cozy puzzle game: a quick rising kalimba arpeggio of four notes in a major key, ending on a bright warm note that rings out softly. Gentle, playful, not a fanfare. No drums, no voice.`,
      `A small happy puzzle-solved sound: a light run of glazed ceramic tiles clinking upward in pitch like a tiny xylophone, then one clear bright chime that rings and fades. Warm and cozy, not loud. No voice.`,
    ],
  },
  load: {
    seconds: 0.5, ko: '떨어진 타일이 트럭 짐칸에 담김 (나무 짐칸 + 타일)',
    text: [
      `Close-up foley: a small glazed ceramic tile dropped into the wooden bed of a toy truck, a light hollow wooden knock with a tiny ceramic clink. ${QUIET}`,
      `Close-up foley: a ceramic tile lands on a small pile of other ceramic tiles in a wooden crate, a short bright clatter that settles at once. ${QUIET}`,
      `Close-up foley: a little porcelain tile tossed into a wooden toy cart, one soft "tok" on the wood and a small rattle. Gentle and satisfying. ${QUIET}`,
    ],
  },
  truck: {
    seconds: 2.0, ko: '판을 비우면 덤프트럭이 타일을 싣고 떠남 (부르릉~)',
    text: [
      `A small cartoonish dump truck starts and drives away: a short engine turnover, a brief chugging idle, then a friendly "vroom" as it pulls off and fades into the distance. Cozy and playful, not loud or aggressive. No horn, no music, no voice.`,
      `A little vintage pickup truck engine putt-putting at idle, then revving up warmly and pulling away, the sound moving off and fading out, with a faint rattle of small ceramic tiles in the back. Gentle, cozy. No horn, no music, no voice.`,
      `A toy-sized truck motor goes "brrrum", a quick playful rev with a soft rumble, then drives off and fades away. Light, cute, for a cozy puzzle game. No horn, no music, no voice.`,
    ],
  },
};

const CREDITS_PER_SECOND = 40;
const root = join(import.meta.dirname, '..');
export const CANDIDATES = join(root, 'audio-candidates', 'sfx');

async function main() {
  const args = process.argv.slice(2);
  const dry = args.includes('--dry');
  const ni = args.indexOf('-n');
  const n = ni >= 0 ? Number(args[ni + 1]) : 4;
  const names = args.filter((a, i) => !a.startsWith('-') && !(ni >= 0 && i === ni + 1));
  for (const name of names) if (!SOUNDS[name]) { console.error(`unknown sound "${name}" (${Object.keys(SOUNDS).join(', ')})`); process.exit(2); }
  const todo = names.length ? names : Object.keys(SOUNDS);
  if (!(n >= 1 && n <= 10)) { console.error('-n must be 1..10'); process.exit(2); }

  const credits = todo.reduce((s, k) => s + SOUNDS[k].seconds * CREDITS_PER_SECOND * n, 0);
  console.log(`${todo.length} sounds x ${n} candidates, about ${Math.round(credits)} credits`);
  if (dry) { for (const k of todo) console.log(`  ${k} (${SOUNDS[k].seconds}s): ${[SOUNDS[k].text].flat().join(' / ')}`); return; }

  const KEY = process.env.ELEVENLABS_API_KEY;
  if (!KEY) { console.error('ELEVENLABS_API_KEY is not set'); process.exit(1); }
  const api = process.env.ELEVENLABS_API_BASE ?? 'https://api.elevenlabs.io'; // (a local stand-in in tests)
  const stamp = new Date().toISOString().replace(/[-:]/g, '').replace('T', '-').slice(0, 15);

  // one at a time: concurrency depends on the plan
  for (const name of todo) {
    const dir = join(CANDIDATES, name);
    mkdirSync(dir, { recursive: true });
    for (let i = 1; i <= n; i++) {
      const s = SOUNDS[name];
      const text = Array.isArray(s.text) ? s.text[(i - 1) % s.text.length] : s.text; // a list: one prompt per candidate
      const res = await fetch(`${api}/v1/sound-generation?output_format=mp3_44100_128`, {
        method: 'POST',
        headers: { 'xi-api-key': KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ text, duration_seconds: s.seconds, prompt_influence: 0.5, model_id: 'eleven_text_to_sound_v3' }),
      });
      if (!res.ok) { console.error(`${name} #${i}: HTTP ${res.status} ${await res.text()}`); process.exitCode = 1; continue; }
      const file = `${stamp}-${i}`;
      writeFileSync(join(dir, file + '.mp3'), Buffer.from(await res.arrayBuffer()));
      writeFileSync(join(dir, file + '.json'), JSON.stringify({ text, seconds: s.seconds, model: 'eleven_text_to_sound_v3', made: new Date().toISOString() }, null, 2));
      console.log(`${name} #${i}: ${file}.mp3`);
    }
  }
  console.log('Pick them in http://localhost:5173/tools/sfx-pick.html (node tools/serve.mjs)');
}

if (import.meta.main ?? process.argv[1]?.endsWith('sfx.mjs')) await main();
