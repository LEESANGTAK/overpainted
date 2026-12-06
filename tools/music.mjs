// Background music candidates with the ElevenLabs Music API (needs ELEVENLABS_API_KEY, a paid plan).
//   node tools/music.mjs [style ...] [-n 1]   writes audio-candidates/music/<style>-<time>-<i>.mp3
// The designer listens and picks; the pick is copied to godot/audio/calm.mp3 (the piece the game loops).
// 2026-12-07: the game is now a light ceramic tile puzzle (딸깍 / Clack), so the music is light and cozy.
// The earlier night-studio pieces (calm / lost, slow D, felt piano) are at tag overpainted-final.
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';

const COMMON = 'Instrumental background music for a light, cozy, tactile puzzle game where the player taps glazed ceramic tiles ' +
  'off a board and they pop off with a crisp click. Cheerful but relaxed, playful, warm and handmade, like a small indie puzzle game. ' +
  'Around 92 BPM, major key, simple memorable melody that stays in the background, not busy, leaving room for click sound effects. ' +
  'No vocals. One steady groove from start to end, no big intro, no ending or fade, so it can loop seamlessly. Mixed softly.';

const STYLES = {
  kalimba: COMMON + ' Instruments: kalimba and soft marimba carrying the melody, a gentle plucked upright bass, light shaker and woodblock, ' +
    'a few warm felt piano chords. Bouncy and sunny.',
  guitar: COMMON + ' Instruments: fingerpicked nylon acoustic guitar, a little glockenspiel answering the melody, ' +
    'soft brushed snare and a mellow bass. Lo-fi warmth, a sunny afternoon at a kitchen table.',
  pizzicato: COMMON + ' Instruments: pizzicato strings and clarinet trading a whimsical melody, light celesta sparkles, ' +
    'a soft bassoon bass line and a quiet tambourine. Gently mischievous, storybook-like but not childish.',
};

const args = process.argv.slice(2);
const ni = args.indexOf('-n');
const n = ni >= 0 ? Number(args[ni + 1]) : 1;
const names = args.filter((a, i) => !a.startsWith('-') && !(ni >= 0 && i === ni + 1));
for (const name of names) if (!STYLES[name]) { console.error(`unknown style "${name}" (${Object.keys(STYLES).join(', ')})`); process.exit(2); }
const todo = names.length ? names : Object.keys(STYLES);

const KEY = process.env.ELEVENLABS_API_KEY;
if (!KEY) { console.error('ELEVENLABS_API_KEY is not set'); process.exit(1); }
const dir = join(import.meta.dirname, '..', 'audio-candidates', 'music');
mkdirSync(dir, { recursive: true });
const stamp = new Date().toISOString().replace(/[-:]/g, '').replace('T', '-').slice(0, 15);

// one at a time: the plan allows only two requests at once
for (const name of todo) for (let i = 0; i < n; i++) {
  const t0 = Date.now();
  const res = await fetch('https://api.elevenlabs.io/v1/music?output_format=mp3_44100_128', {
    method: 'POST',
    headers: { 'xi-api-key': KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify({ prompt: STYLES[name], music_length_ms: 120_000, model_id: 'music_v2_5', force_instrumental: true }),
  });
  if (!res.ok) { console.error(`${name}: HTTP ${res.status} ${await res.text()}`); process.exitCode = 1; continue; }
  const buf = Buffer.from(await res.arrayBuffer());
  const file = `${name}-${stamp}-${i + 1}`;
  writeFileSync(join(dir, file + '.mp3'), buf);
  writeFileSync(join(dir, file + '.txt'), STYLES[name] + '\n');
  console.log(`audio-candidates/music/${file}.mp3: ${(buf.length / 1e6).toFixed(2)} MB in ${((Date.now() - t0) / 1000).toFixed(0)}s`);
}
