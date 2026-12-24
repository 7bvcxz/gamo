// The committed visit to the Fun Lab (scenarios/a-visit.json) was played, not written: this player looks at a session of the game a few times a
// second as a person looks at the screen (what the run's numbers are and where its buttons lie), taps, and notes every tap with its tick. By
// touch only, from the launcher, in a window of 720x1280. The same Lab gives the same visit. No test runs it: they play what it noted.
export const VIEW = '720x1280'; export const PLAN = [['rock-plus', 0.36], ['tycoon-plus', 0.68], ['harvest', 0.86], ['island', 1]];
/** Plays `ticks` in a session. `ask(command, input)` answers a result. Returns the inputs and what was done. */
export async function play(ask, session, ticks) {
  const I = []; const did = {}; let t = 0; const all = async () => (await ask('state.get', { session, select: 'all' })).state; const adv = async (n) => { t = Number((await ask('time.advance', { session, ticks: n })).tick); };
  const find = async (id) => { const e = await ask('entity.inspect', { session, id }); return e.found ? e.state : null; };
  const at = async (p, why, hold = 3, off = [0, 0]) => { did[why] = (did[why] ?? 0) + 1; const g = { device: 'touch', x: Math.round(p.x + off[0]), y: Math.round(p.y + off[1]) }; I.push({ tick: t + 1, gesture: g, kind: 'hold', hold_ticks: hold }); await ask('input.batch', { session, inputs: [{ ...g, kind: 'hold', hold_ticks: hold, tick: String(t + 1) }] }); await adv(hold + 5); };
  const tap = async (id, why = id, ...o) => { const p = await find(id); if (!p) return false; await at(p, why, ...o); return true; };
  await adv(45); let n = 0;
  for (const [exp, until] of PLAN) {
    if ((await all()).app.screen === 'run') { await tap('ui:back', 'back'); await adv(20); }
    await tap(`ui:${exp}`, exp); await adv(40); let again = exp === 'tycoon-plus' && ticks > 6000;
    while (t < ticks * until - 120) {
      const s = await all(); n++;
      if (s.offer.affordable) { await tap('ui:action', `${exp} button`); await adv(10); continue; }
      if (exp === 'rock-plus') { if (n % 11 === 0) await at({ x: 90, y: 1010 }, 'beside the rock'); else await tap('ui:rock', 'rock', 3, [((n * 37) % 41) - 20, ((n * 23) % 31) - 15]); continue; }
      if (again && t > ticks * 0.42) { again = false; await tap('ui:action', 'a refused button'); await tap('ui:sound', 'sound'); await tap('ui:restart', 'restart'); continue; }
      await adv(20);
    }
  }
  await adv(ticks - t); return { inputs: I, did };
}
