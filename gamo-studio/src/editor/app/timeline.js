// Where the session's events stand on the timeline (Step 23). An event carries the game's own clock, and a load or a reset moves that one while Studio's tick
// goes on: after a load 12 of 20 events fell off the bar (the review of Step 28's round 5). What arrived with one look at the session is placed by the two clocks
// of that look, and never outside the ticks since the look before.
'use strict';
function placeEvents(events, { tick, game_clock: clock, since }) {
  const now = Number(tick); const off = clock === null || clock === undefined ? 0 : Number(clock) - now; const from = Math.min(Number(since ?? 0), now);
  return events.map((e) => ({ ...e, at: Math.min(now, Math.max(from, Number(e.tick) - off)) }));
}
/** One look at a session's events: every page of what is new (a long session has more than one answer carries, and what was left for the next look stood at the
 *  right edge), then the two clocks. `state`: {session, seq, seen, events}, moved on when the whole look was read, and only while it is still that session's and
 *  no other look came first. Returns Studio's tick, or null when nothing was taken. */
async function lookAtEvents(run, state, tick) {
  const { session, seq: from } = state; let seq = from; const got = []; let ev;
  do {
    ev = await run('events.since', { session, seq, limit: 500 }, { quiet: true }); if (!ev.ok) return null;
    got.push(...(ev.result.events ?? [])); const next = ev.result.next_seq ?? seq; if (next === seq) break; seq = next;
  } while (ev.result.truncated);
  const c = await run('time.state', { session }, { quiet: true }); const now = c.ok ? c.result : { tick, game_clock: null };
  if (state.session !== session || state.seq !== from) return null;
  state.seq = seq; state.events.push(...placeEvents(got, { ...now, since: state.seen })); state.seen = Number(now.tick); return state.seen;
}
