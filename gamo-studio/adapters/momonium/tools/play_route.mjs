// The committed route of Momonium (scenarios/first-minutes.json) was played, not written: this player looks at a session of the game every
// half second as a person looks at the screen (the state and where its controls are), taps, and notes every tap with its tick. By touch
// only, from a new player's island, in a window of 720x1280. The same game gives the same minutes. No test runs it: they play what it noted.
import fs from 'node:fs';
export const VIEW = '720x1280';
/** Plays `ticks` in a session. `ask(command, input)` answers a result. Returns the inputs and what was done. */
export async function play(ask, session, ticks) {
  const I = []; const did = {}; let t = 0; const all = async () => (await ask('state.get', { session, select: 'all' })).state; const adv = async (n) => { t = Number((await ask('time.advance', { session, ticks: n })).tick); };
  const find = async (id) => { const e = await ask('entity.inspect', { session, id }); return e.found ? e.state : null; }; const list = async (kind) => (await ask('entity.list', { session, kind, limit: 200 })).items;
  const send = async (g, hold, to) => { const i = { tick: t + 1, gesture: g, kind: to ? 'drag' : 'hold', hold_ticks: hold }; I.push(i); await ask('input.batch', { session, inputs: [{ ...g, kind: i.kind, hold_ticks: hold, tick: String(i.tick) }] }); await adv(hold + 6); };
  const at = async (p, why) => { did[why] = (did[why] ?? 0) + 1; await send({ device: 'touch', x: Math.round(p.x), y: Math.round(p.y) }, 4); }; const tap = async (id, why = id) => { const p = await find(id); if (!p) return false; await at(p, why); return true; };
  const button = async (re) => (await list('button')).find((b) => re.test(b.id)); let looked = 0; let built = 0; await adv(40);
  while (t < ticks - 200) {
    const s = await all(); const step = s.view.tutorial; const bs = await list('building');
    if (s.view.panel[0]) { const c = await button(/Frame\.Head\.Close$/); if (c) await at(await find(c.id), 'close'); else await adv(30); continue; }
    if (step === 'hire') { if (!s.view.hire) await tap('button:Hud.Hud.Button_hire', 'hire'); else { const b = await button(/HireMenu\..*List/); if (b) await at(await find(b.id), 'hire card'); } await adv(20); continue; }
    if (step === 'momo_select') { await tap('momo:1', 'momo'); await adv(12); continue; }
    if (step === 'momo_schedule') { const b = await button(/Context\..*(Schedule|WatchEditor)/); if (b) await at(await find(b.id), 'schedule'); else await tap('momo:1', 'momo'); await adv(12); continue; }
    if (step === 'momo_edit') { await tap('tile:0,0', 'watch a tile'); const b = await button(/Context\..*(Schedule|WatchEditor)/); if (b) await at(await find(b.id), 'schedule done'); await adv(12); continue; }
    // whatever waits for a hand: a building that is neither working nor being built
    let hand = false; for (const b of bs) { const r = (await find(b.id))?.row; if (r && !/work|construct/i.test(String(r.state))) { await tap(b.id, 'hand'); hand = true; if (t > ticks - 200) break; } }
    if (!hand && s.population.momos >= 1 && s.economy.money >= 30 && built < 3) { const taken = new Set(bs.length ? (await Promise.all(bs.map(async (b) => JSON.stringify((await find(b.id)).row.anchor ?? (await find(b.id)).row.cell)))) : []); const free = (await list('tile')).find((x) => !taken.has(JSON.stringify(x.id.slice(5).split(',').map(Number)))); if (free && await tap(free.id, 'empty tile')) { await adv(20); const c = (await list('button')).filter((b) => /Context\..*(farm|Farm|Choice|Strip)/.test(b.id)); if (c.length) { await at(await find(c[built % c.length].id), 'build'); built++; } } }
    if (t > ticks * 0.45 && looked < 4) { const B = ['status', 'research', 'mailbox', 'settings'][looked++]; await tap(`button:Hud.Hud.Button_${B}`, B); await adv(40); continue; }
    if (looked === 4) { looked++; did.pan = 1; await send({ device: 'touch', x: 560, y: 900, to: { x: 420, y: 760 } }, 24, true); await send({ device: 'touch', x: 420, y: 760, to: { x: 560, y: 900 } }, 24, true); }
    await adv(24);
  }
  await adv(ticks - t); return { inputs: I, did };
}
