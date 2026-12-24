// A random but legal hand against a game's checkpoints and speeds (Step 30, #226; the idea is the independent review's, whose hand found what
// the chosen situations of adopt30/ had not). A seeded hand taps, holds, drags and presses keys, mostly on what the game itself lists as being on the
// screen, for some thousand ticks; on the way checkpoints are taken wherever it happens to be, a finger down or not. Then:
//  - the same route at `max` ends in the same state, hash and every variable;
//  - each checkpoint, rewound to in place and restored in a new session, goes on under the rest of the route to that same end;
//  - a checkpoint that is refused says why, and a refusal is counted, never hidden.
// Exit 1 when one ends elsewhere, or when a checkpoint that was accepted cannot be put back.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/random-hand.mjs <game> <seed>[,<seed>...] [--ticks 3000] [--saves 6] [--keys Space,Escape] [--mouse] [--log <file>]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { removeTree } from './scratch.mjs';

const args = process.argv.slice(2); const flag = (n, d) => { const i = args.indexOf(`--${n}`); return i < 0 ? d : args[i + 1]; };
const [game, seeds] = args; if (!game || !seeds || game.startsWith('-') || seeds.startsWith('-')) { process.stderr.write('usage: random-hand.mjs <game> <seed>[,<seed>...] [--ticks 3000] [--saves 6] [--log <file>]\n'); process.exit(2); }
const TICKS = Number(flag('ticks', 3000)); const SAVES = Number(flag('saves', 6)); const LOG = flag('log', null);
// what the hand has at this game: {keys, mouse, whole} in adopt30/<game>.mjs, or given: --keys Space,Escape --mouse
const own = path.join(import.meta.dirname, 'adopt30', `${game}.mjs`); const hand = args.includes('--mouse') || flag('keys', null) ? { keys: flag('keys', '').split(',').filter(Boolean), mouse: args.includes('--mouse') } : fs.existsSync(own) ? (await import(own)).default.hand : {}; const manifest = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', game, 'studio.json'), 'utf8')); const keeps = manifest.capabilities?.snapshot?.level !== 'unsupported';
const home = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-hand-')); const g = new Gateway({ registry: buildRegistry(), home });
const say = (...a) => { const l = a.map((x) => (typeof x === 'string' ? x : JSON.stringify(x))).join(' '); process.stdout.write(`${l}\n`); if (LOG) fs.appendFileSync(LOG, `${l}\n`); };
const raw = (id, input) => g.invoke(id, input, { ceiling: ['read', 'capture', 'input', 'control', 'fixture', 'authoring'] }); const ok = async (id, input) => { const e = await raw(id, input); if (!e.ok) throw new Error(`${id}: ${JSON.stringify(e.error).slice(0, 600)}`); return e.result; };
const VIEW = '720x1280'; const start = async (o = {}) => (await ok('session.start', { project: game, mode: 'step', viewport: VIEW, include_dirty: true, ...o })).session; const stop = (session) => raw('session.stop', { session }); const adv = (session, ticks) => ok('time.advance', { session, ticks });
const send = async (session, list) => { for (let i = 0; i < list.length; i += 300) await ok('input.batch', { session, inputs: list.slice(i, i + 300) }); };
const both = async (session) => ({ hash: (await ok('state.hash', { session })).sha256, whole: JSON.stringify((await ok('state.get', { session, select: hand?.whole ?? 'game.fingerprint' })).state.value) });
const same = (a, b) => a.hash === b.hash && a.whole === b.whole;
let bad = 0; let refused = 0; let good = 0;

for (const seed of seeds.split(',').map(Number)) {
  let x = (seed * 2654435761) % 4294967296; const rnd = () => { x = (x * 1664525 + 1013904223) % 4294967296; return x / 4294967296; }; const int = (a, b) => a + Math.floor(rnd() * (b - a + 1)); const pick = (l) => l[Math.floor(rnd() * l.length)];
  const s = await start(); const route = []; const saves = []; const free = { 0: 0, 1: 0, key: 0 }; let t = 0; let aimed = 0;
  while (t < TICKS) {
    const at = t + 1; let one = null;
    if (hand?.keys?.length && rnd() < 0.12) { if (free.key <= at) { one = { device: 'key', key: pick(hand.keys), kind: 'hold', hold_ticks: int(1, 50) }; free.key = at + one.hold_ticks + 1; } }
    else {
      const f = hand?.mouse || rnd() < 0.88 ? 0 : 1;
      if (free[f] <= at) {
        const there = (await ok('entity.list', { session: s, limit: 1000 })).items.filter((e) => e.x >= 0 && e.y >= 0 && e.x < 720 && e.y < 1280 && (rnd() < 0.03 || !/restart|reset|demo|sound|mute|volume|lang/i.test(e.id)));
        const on = there.length && rnd() < 0.72; aimed += on ? 1 : 0; const p = on ? pick(there) : { x: int(0, 719), y: int(0, 1279) }; const down = { device: hand?.mouse ? 'mouse' : 'touch', x: Math.round(p.x * 10) / 10, y: Math.round(p.y * 10) / 10, ...(f ? { index: 1 } : {}) };
        one = rnd() < 0.2 ? { ...down, kind: 'drag', to: { x: int(0, 719), y: int(0, 1279) }, hold_ticks: int(3, 28) } : { ...down, kind: 'hold', hold_ticks: rnd() < 0.6 ? int(1, 5) : int(5, 105) }; free[f] = at + one.hold_ticks + 1;
      }
    }
    if (one && at + one.hold_ticks <= TICKS - 5) { one.tick = String(at); route.push(one); await send(s, [one]); }
    const n = Math.min(1 + Math.floor(rnd() * rnd() * 90), TICKS - t); await adv(s, n); t += n;
    if (keeps && saves.length < SAVES && t > (saves.length + 0.6) * TICKS / (SAVES + 1)) { const name = `at-${t}`; const e = await raw('snapshot.save', { session: s, name, overwrite: true }); const row = { name, t, finger_down: [0, 1, 'key'].some((k) => free[k] > t + 1) }; saves.push({ ...row, ok: e.ok }); if (!e.ok) { refused++; say(`refused ${game} seed ${seed}`, row, String(e.error.message).slice(0, 300)); } }
  }
  const end = await both(s); const clock = await ok('time.state', { session: s }); if (clock.clock_mismatches || clock.hidden_ticks) { bad++; say(`CLOCK   ${game} seed ${seed}`, { mismatches: clock.clock_mismatches, hidden: clock.hidden_ticks }); }
  if (!aimed) { bad++; say(`BLIND   ${game} seed ${seed}: nothing the game lists was ever on the screen, the hand only tapped about`); }
  const judge = (what, row, now) => { if (same(now, end)) { good++; say(`ok      ${game} seed ${seed} ${what}`, row); } else { bad++; say(`DIFFERS ${game} seed ${seed} ${what}`, row, { hash: now.hash === end.hash, variables: now.whole === end.whole }); } };
  const rest = (c) => route.filter((r) => Number(r.tick) > c.t); const kept = saves.filter((c) => c.ok);
  // a rewind keeps a way back: where the run has ended in a moment that cannot be kept, it goes on until one can
  const rest_a_moment = async () => { for (let i = 0; i < 120; i++) { if ((await raw('snapshot.save', { session: s, name: 'here', overwrite: true })).ok) return; await adv(s, 1); } };
  for (const c of kept) { await rest_a_moment(); const e = await raw('snapshot.load', { session: s, name: c.name }); if (!e.ok) { bad++; say(`LOST    ${game} seed ${seed} rewound`, c, String(e.error.message).slice(0, 400)); continue; } await send(s, rest(c)); await adv(s, TICKS - c.t); judge('rewound', { t: c.t, finger_down: c.finger_down }, await both(s)); }
  await stop(s);
  const m = await start({ mode: 'engine-fixed-step' }); await ok('time.set', { session: m, speed: 'max' }); await send(m, route); await adv(m, TICKS); judge('at max', { inputs: route.length, on_what_is_listed: aimed }, await both(m)); await stop(m);
  for (const c of kept) { const e = await raw('snapshot.restore', { project: game, name: c.name, mode: 'step', include_dirty: true }); if (!e.ok) { bad++; say(`LOST    ${game} seed ${seed} restored`, c, String(e.error.message).slice(0, 400)); continue; } const id = e.result.session; await send(id, rest(c)); await adv(id, TICKS - c.t); judge('restored', { t: c.t, finger_down: c.finger_down }, await both(id)); await stop(id); }
}
await g.close(); removeTree(home); say(`${game}: ${good} ended where the straight run did, ${bad} did not, ${refused} checkpoints refused with a reason`); process.exit(bad ? 1 : 0);
