// The committed route of Popcorn & Glory (scenarios/factory-shift.json) was played, not written: this player looks at a session of the
// game every few ticks as a person looks at the screen (the state and where its controls are), taps, and notes every tap with its tick.
// Taps and Space only, from the chooser, in a window of 720x1280. The same game gives the same shift. Needs a gateway with the game's
// adapter; it is not run by any test: they play what it noted. node play_route.mjs <out.json> [ticks]
import fs from 'node:fs';
export const VIEW = '720x1280';
/** Plays `ticks` in a session. `ask(command, input)` answers a result. Returns the inputs. */
export async function play(ask, session, ticks) {
  const I = []; let t = 0; const get = async (select) => (await ask('state.get', { session, select })).state; const adv = async (n) => { const r = await ask('time.advance', { session, ticks: n }); t = Number(r.tick); };
  const place = async (id) => { const e = await ask('entity.inspect', { session, id: `ui:${id}` }); return e.found ? e.state : null; };
  const send = async (i) => { I.push(i); await ask('input.batch', { session, inputs: [{ ...(i.gesture), kind: i.kind, hold_ticks: i.hold_ticks, tick: String(i.tick) }] }); };
  const tap = async (id, hold = 4) => { const p = await place(id); if (!p) return false; await send({ tick: t + 1, gesture: { device: 'touch', x: Math.round(p.x), y: Math.round(p.y) }, kind: 'hold', hold_ticks: hold }); await adv(hold + 4); return true; };
  await adv(20); await tap('tile_factory'); await adv(30); let batch = 0; let boughts = 0;
  while (t < ticks - 400) {
    const s = await get('all'); if (s.kettle.cooling_ms > 0 || s.kettle.heating) { await adv(6); continue; }
    // aim for the gold, a little off now and then, as a hand is; once in a while far too early, once held until it burns
    const [a, b] = s.kettle.gold; const off = [0, 70, -60, 0, 140, 0, -90, 30][batch % 8]; const aim = batch === 9 ? 500 : batch === 14 ? 2700 : (a + b) / 2 + off; const hold = Math.max(4, Math.round(aim * 0.06)); batch++;
    if (batch % 5 === 0) { await send({ tick: t + 1, gesture: { device: 'key', key: 'Space' }, kind: 'hold', hold_ticks: hold }); await adv(hold + 8); } else await tap('ring', hold);
    if (batch % 3 === 0) {                                                             // look at what is for sale: the kettle, then the packing floor, then the shop
      for (const floor of [null, 'badge_mid', 'badge_top']) { if (floor) await tap(floor); let o = (await get('all')).view.offer; for (let n = 0; o.enabled && o.price >= 0 && n < 2; n++) { await tap('upgrade'); boughts++; o = (await get('all')).view.offer; } if (floor) await tap(floor); }
    }
    if (batch === 24) { await tap('sound'); await tap('motion'); await tap('news'); await adv(60); await tap('news'); await tap('motion'); }
    const m = (await get('all')).shop; if (batch % 7 === 6 && m.sign >= 2 && m.machines < 4) { if (await tap(`slot_kitchen_${m.machines}`)) { const o = (await get('all')).view.offer; if (o.enabled) { await tap('upgrade'); boughts++; } await tap(`slot_kitchen_${m.machines}`); } }
  }
  await adv(ticks - t); return { inputs: I, batches: batch, purchases: boughts };
}
