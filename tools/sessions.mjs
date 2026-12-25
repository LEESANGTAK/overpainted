// What a playtest session is, beyond its events: whose it was, and how it ended.
// Used by tools/pull-playtests.mjs; checked by tools/test.mjs.

const nameKey = s => String(s ?? '').trim().toLowerCase();

/** The tester's name: the one typed on the welcome card wins over one remembered from an earlier visit. */
export function testerOf(events) {
  return events.findLast(e => e.type === 'tester')?.tester ?? events.find(e => e.type === 'session_start')?.tester ?? null;
}

/**
 * The developer's own sessions, out of `sessions` (id -> events). A session is the developer's when
 *   - the game says so (session_start.own: that browser was opened once with ?own=1), or
 *   - `own` lists its name, its browser id or its session id (playtests/own.json, for older sessions), or
 *   - nobody typed a name and another of the developer's sessions came from the same browser.
 * A friend who typed their own name on the developer's device stays a tester, unless that browser is marked.
 */
export function ownSessions(sessions, own = {}) {
  const names = new Set((own.names ?? []).map(nameKey)), ids = new Set(own.sessions ?? []), browsers = new Set(own.browsers ?? []);
  const startOf = events => events.find(e => e.type === 'session_start') ?? {};
  const mine = new Set(), seen = new Set();
  for (const [id, events] of sessions) {
    const s = startOf(events), name = nameKey(testerOf(events));
    if (s.own === true || ids.has(id) || browsers.has(s.browser) || (name && names.has(name))) {
      mine.add(id);
      if (s.browser) seen.add(s.browser);
    }
  }
  for (const [id, events] of sessions)
    if (!testerOf(events) && seen.has(startOf(events).browser)) mine.add(id);
  return mine;
}

/**
 * How it ended: 'closed' (session_end), 'hidden' (went to the background and never came back: how a phone
 * usually ends a tab), or 'cut' (the events just stop: a crash, a killed browser or a lost connection).
 */
export function endOf(events) {
  // closing a tab may also hide it just after, so a session_end counts until something is played again
  // (a page can close and be brought back with the browser's Back button: play after the end counts)
  const played = events.findLast(e => e.type !== 'session_end' && e.type !== 'away');
  const after = events.slice(events.indexOf(played) + 1);
  return after.some(e => e.type === 'session_end') ? 'closed' : after.length ? 'hidden' : 'cut';
}

/** The last board the session was on, or null. */
export const lastBoard = events => events.findLast(e => e.lvl)?.lvl ?? null;
