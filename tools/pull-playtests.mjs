// Download tester sessions from the Google Sheet collector into playtests/<session>.jsonl,
// so tools/playtest.mjs and tools/predict.mjs --calibrate can use them.
//   node tools/pull-playtests.mjs         sessions since the last reset ("since" in collector.json, ms)
//   node tools/pull-playtests.mjs --all   every session in the sheet
// A reset never deletes rows from the sheet: it moves the local logs to playtests/archive-<date>/ and
// sets "since", so older rows are simply not pulled.
// Needs playtests/collector.json (not committed):  { "url": "https://script.google.com/…/exec", "key": "<READ_KEY>" }
// The developer's own sessions go to playtests/mine/ instead, so the analysis reads testers only. The game
// marks them (open it once with ?own=1); older ones are listed in playtests/own.json (not committed):
//   { "names": ["..."], "browsers": ["..."], "sessions": ["..."] }
import { readFileSync, writeFileSync, mkdirSync, existsSync, rmSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { ownSessions, endOf, lastBoard, testerOf } from './sessions.mjs';

const root = resolve(import.meta.dirname, '..');
const dir = join(root, 'playtests');
const cfgFile = join(dir, 'collector.json');
if (!existsSync(cfgFile)) {
  console.error('Missing playtests/collector.json  ->  { "url": "<web app …/exec URL>", "key": "<READ_KEY>" }  (see docs/playtest-setup.md)');
  process.exit(1);
}
const { url, key, since } = JSON.parse(readFileSync(cfgFile, 'utf8'));
const from = process.argv.includes('--all') ? 0 : Number(since || 0);
const res = await fetch(`${url}?key=${encodeURIComponent(key)}${from ? `&since=${from}` : ''}`, { redirect: 'follow' });
if (from) console.log(`Since the reset of ${new Date(from).toLocaleString()} (--all for everything)`);
const text = await res.text();
if (!res.ok || text.startsWith('forbidden') || text.trimStart().startsWith('<')) {
  console.error(`Collector refused (${res.status}): ${text.slice(0, 200)}`);
  process.exit(1);
}

const sessions = new Map();
for (const line of text.split('\n')) {
  if (!line.trim()) continue;
  const { session, event } = JSON.parse(line);
  if (!/^[\w-]{1,64}$/.test(session)) continue;
  if (!sessions.has(session)) sessions.set(session, new Map());
  sessions.get(session).set(`${event.t}|${event.type}|${JSON.stringify(event)}`, event); // dedupe beacon/fetch repeats
}
const lists = new Map([...sessions].map(([session, evs]) => [session, [...evs.values()].sort((a, b) => a.t - b.t)]));
const ownFile = join(dir, 'own.json');
const mine = ownSessions(lists, existsSync(ownFile) ? JSON.parse(readFileSync(ownFile, 'utf8')) : {});
const mineDir = join(dir, 'mine');
mkdirSync(mineDir, { recursive: true });
let events = 0;
const rows = [];
for (const [session, list] of lists) {
  events += list.length;
  const own = mine.has(session), name = session + '.jsonl';
  writeFileSync(join(own ? mineDir : dir, name), list.map(e => JSON.stringify(e)).join('\n') + '\n');
  rmSync(join(own ? dir : mineDir, name), { force: true }); // an earlier pull may have filed this same session on the other side
  rows.push({ own, session, tester: testerOf(list) ?? '–', strikes: list.filter(e => e.type === 'strike').length, wins: list.filter(e => e.type === 'win').length, last: lastBoard(list) ?? '–', end: endOf(list) });
}
const show = list => { for (const r of list) console.log(`  ${r.session.padEnd(26)} tester ${String(r.tester).padEnd(12)} strikes ${String(r.strikes).padStart(4)}  cleared ${String(r.wins).padStart(3)}  last ${String(r.last).padEnd(14)} ${r.end}`); };
console.log(`Pulled ${lists.size} session(s), ${events} events\n`);
console.log(`Testers (${rows.length - mine.size}) -> playtests/`);
show(rows.filter(r => !r.own));
console.log(`\nYour own (${mine.size}) -> playtests/mine/, not analysed`);
show(rows.filter(r => r.own));
console.log('\nend: closed = the game was closed · hidden = left in the background and never came back · cut = the events just stop');
console.log('Next:  node tools/playtest.mjs');
