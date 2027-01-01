// Step 22 (#255): five minutes from a new farm by two thumbs, as the owner played it on a phone. The same play drives a phone-shaped page in a desktop
// browser (tests/e2e/five.mjs, EMULATED) and Chrome on a real phone (tests/e2e/handset.mjs with FIVE=1): `io` hands it the fingers and the save.
// Everything is done by touches through the browser's own touch input; where the thumbs walk and where the head looks is read from the game's save,
// four times a second. It is a scripted pair of thumbs: it says that the game can be played so and what the numbers are, not that it is fun.
//
// 1. The owner's failure (#247): the left thumb on the stick, the right on the strike button, both down, and then every way the two can move, land and
//    leave. The head may turn only while the right thumb is dragged, and by what it is dragged.
// 2. The first run: ten corn, the machine, the stall ($10), the hand ($5).
// 2b. Since Step 32 (#265) a farm begins in an enclosure: the thumbs finish the hundred of the first field, take the key to the gate, tap once before it
//    and walk out over the fence when it is down. In a build under test '?pen=open' leaves it out (a fixture), and then this is left out too.
// 3. The house: a tool is taken for nothing at the price that is written on it (the demo's rule).
// 4. A large harvest with it, the machine, the stall; again until the five minutes are over.
import { page } from './page.mjs';
import zlib from 'node:zlib';
import { num } from './lib.mjs';

const GATE = -9.4;                                                      // data/world_regions.json enclosure: the gate is in the middle of the north side
const PLANT = (i) => [-4.4 + 0.8 * (i % 10), Z0 + 0.8 * Math.floor(i / 10)];      // the first field's cells in their order: ten rows of ten
const Z0 = -7.6;
/** The save says -1 while the enclosure stands and the tick in which its key was turned after that (or less than -1 where there never was one). All of it lies 154 ticks later. */
export const down = (s) => s.pen_at !== -1 && s.tick > s.pen_at + 154;
export async function five(io, { seconds = 300, tool = 'rocket', until = '' } = {}) {
  const { put, lift, flush, wait, W, H, shot, data, ok } = io;
  const say = (what, o) => console.log('FIVE', JSON.stringify({ what, ...o }));
  const strike = [W - 130, H - 140], stick = [190, H - 200], jump = [W - 108, H - 312], open = [W * 0.58, H * 0.30];
  const where = (s) => { const b = Buffer.from(s.pos.bytes, 'base64'); return [b.readFloatLE(4), b.readFloatLE(12)]; };
  const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
  let s = await flush(), id = 100;
  const began = Date.now(), t0 = s.tick, at = {}, marks = [];
  const left = () => seconds - (s.tick - t0) / 60;      // of the game's own clock: on a phone that is the wall's, a software renderer on a busy machine is slower
  const note = (what) => { if (at[what] === undefined) { at[what] = +((s.tick - t0) / 60).toFixed(1); say('first', { of: what, game_s: at[what], wall_s: +((Date.now() - began) / 1000).toFixed(1) }); } };
  const mark = () => { const m = { wall_s: Math.round((Date.now() - began) / 1000), game_s: Math.round((s.tick - t0) / 60), harvested: s.harvested, made: s.made, sold: s.sold, dollars: num(s.cents) / 100, corn_waiting: s.corn + s.hopper, popcorn_unsold: s.tray + s.popcorn, tools: Object.keys(s.tools ?? {}), held: s.held, guide: s.guide }; marks.push(m); say('mark', m); };
  let next_mark = 30; const tick = async () => { s = await flush(); if ((s.tick - t0) / 60 >= next_mark) { next_mark += 30; mark(); } return s; };
  const seen = () => { if (s.guide >= 1) note('blow'); if (s.harvested >= 1) note('corn'); };
  const head = async () => { await wait(180); s = await flush(); seen(); return [num(s.yaw), num(s.pitch)]; };
  const turned = (a, b) => Math.hypot(wrap(a[0] - b[0]), a[1] - b[1]);

  // ---- 1. the owner's failure -----------------------------------------------------------------------------------------------------------------
  ok(s.guide === 0 && num(s.cents) === 0 && s.harvested === 0 && Object.keys(s.tools ?? {}).length === 0, 'a new farm with nothing');
  const L = id++, R = id++; const moves = [];
  const still = async (what, f) => { const a = await head(); await f(); const b = await head(); const by = turned(a, b); moves.push([what, +by.toFixed(4), where(s).map((v) => +v.toFixed(1)).join(','), s.guide, Math.round((s.tick - t0) / 60)]); return by; };
  await put(L, ...stick); await put(L, stick[0], stick[1] - 90);                       // forward, into the corn
  let worst = 0;
  worst = Math.max(worst, await still('the right thumb lands on the strike button while the left one pushes', async () => { await put(R, ...strike); await wait(400); }));
  worst = Math.max(worst, await still('the left thumb moves on the stick, forward and a little to each side, while the right one holds', async () => { for (let i = 0; i <= 24; i++) { await put(L, stick[0] + 30 * Math.sin(i / 2), stick[1] - 70 - 20 * Math.cos(i / 3)); await wait(25); } await put(L, stick[0], stick[1] - 90); }));      // forward all the while: a thumb that goes round the stick walks the player away from the corn
  worst = Math.max(worst, await still('the left thumb leaves and lands again, far from where it was, while the right one holds', async () => { await lift(L); await wait(120); await put(L, stick[0] + 60, stick[1] - 40); await wait(60); await put(L, stick[0] + 60, stick[1] - 130); await wait(250); }));
  worst = Math.max(worst, await still('the right thumb leaves first and comes back', async () => { await lift(R); await wait(150); await put(R, ...strike); await wait(250); }));
  worst = Math.max(worst, await still('the right thumb jumps: off the strike button, a tap on the jump button, back', async () => { await lift(R); await wait(60); await put(R, ...jump); await wait(90); await lift(R); await wait(350); await put(R, ...strike); await wait(250); }));
  ok(worst < 0.01, `left stick and right strike together, in every order of landing and leaving, and a jump between: the head does not turn (${worst.toFixed(4)} rad at most)`);
  const a0 = await head();
  for (let i = 1; i <= 10; i++) { await put(R, strike[0] - 12 * i, strike[1]); await wait(20); }      // the striking thumb is dragged 120 to the left
  const a1 = await head();
  ok(Math.abs(wrap(a1[0] - a0[0])) > 0.1 && Math.abs(a1[1] - a0[1]) < 0.03, `the striking thumb dragged by 120 turns the head by ${wrap(a1[0] - a0[0]).toFixed(3)} rad, sideways only, and it goes on striking`);
  worst = await still('the left thumb moves on while the right one rests where it was dragged to', async () => { for (let i = 0; i <= 12; i++) { await put(L, stick[0] + 30 * Math.sin(i / 2), stick[1] - 90); await wait(25); } await put(L, stick[0], stick[1] - 90); });
  ok(worst < 0.01, `and stays where the thumb left it while only the left one moves (${worst.toFixed(4)})`);
  for (let i = 9; i >= 0; i--) { await put(R, strike[0] - 12 * i, strike[1]); await wait(20); }      // and back
  const a2 = await head(); const per = wrap(a1[0] - a2[0]) / 120;      // on the way back every unit turns: a thumb that has begun to turn goes on turning
  const slip = wrap(a2[0] - a0[0]) / per;                              // on the way out the first of it did not: the striking thumb slips 16 units before it turns (touch.gd SLIP), and that is not made up for
  ok(Math.sign(wrap(a1[0] - a2[0])) === Math.sign(wrap(a1[0] - a0[0])) && Math.abs(slip) <= 16 + 12 + 1, `dragged back by the same 120, the head comes back by ${wrap(a1[0] - a2[0]).toFixed(3)} rad: past where it was by the ${Math.abs(slip).toFixed(0)} units the thumb slipped before it began to turn, and no more`);
  say('the head through the failure case', { moves, radians_per_unit: +per.toFixed(5) });
  for (const from = Date.now(); s.harvested < 10 && Date.now() - from < 150000;) { await wait(250); await tick(); seen(); }
  worst = await still('the left thumb leaves first, then the right', async () => { await lift(L); await wait(120); await lift(R); await wait(120); });
  ok(worst < 0.01 && s.harvested >= 10, `ten corn by two thumbs, and letting go in the other order turns nothing (${s.harvested} plants, ${worst.toFixed(4)})`);
  note('ten corn'); await shot('five_01_ten_corn');

  // ---- the thumbs' walking and looking, told by the save ---------------------------------------------------------------------------------------
  const walk = async (to, near = 0.7, most = 60000) => {
    const thumb = id++; await put(thumb, ...stick); let far = 99;
    for (const from = Date.now(); Date.now() - from < most;) {
      await tick(); const [x, z] = where(s), d = [to[0] - x, to[1] - z]; far = Math.hypot(...d);
      if (far < near) break;
      const yaw = num(s.yaw), f = [-Math.sin(yaw), -Math.cos(yaw)], r = [-f[1], f[0]];      // rules.gd ahead(), and its right
      const push = far > 6 ? 90 : far > 2.2 ? 46 : 27;      // near the place slowly: the thumb is told where it is only four times a second
      await put(thumb, stick[0] + push * (d[0] * r[0] + d[1] * r[1]) / far, stick[1] - push * (d[0] * f[0] + d[1] * f[1]) / far); await wait(far > 6 ? 150 : 30);
    }
    await lift(thumb); await wait(150); await tick(); return Math.hypot(to[0] - where(s)[0], to[1] - where(s)[1]);
  };
  const turn = async (want) => {
    for (let i = 0; i < 30; i++) {
      await tick(); const off = wrap(want - num(s.yaw)); if (Math.abs(off) < 0.06) return true;
      const by = Math.max(-260, Math.min(260, off / per)), f = id++;      // per: what the first drag was measured to turn
      await put(f, ...open); for (let k = 1; k <= 8; k++) { await put(f, open[0] - by * k / 8, open[1]); await wait(16); } await lift(f); await wait(160);
    }
    return false;
  };
  const tilt = async (want) => {      // the same up and down: a thrown rocket (#272) goes as far as one looks up
    for (let i = 0; i < 12; i++) {
      await tick(); const off = want - num(s.pitch); if (Math.abs(off) < 0.03) return true;
      const by = Math.max(-120, Math.min(120, off / per)), f = id++;
      await put(f, ...open); for (let k = 1; k <= 8; k++) { await put(f, open[0], open[1] - by * k / 8); await wait(16); } await lift(f); await wait(160);
    }
    return false;
  };
  const tap = async (x, y, ms = 70) => { const f = id++; await put(f, x, y); await wait(ms); await lift(f); };
  const bag = data.upgrades.find((u) => u.id === 'bag');
  const holds = () => data.player.carry + bag.adds['player.carry'].slice(0, s.owned?.bag || 0).reduce((a, n) => a + n, 0);      // rules.gd carry()
  const lanes = { yard: 0.9, west: -5.5, east: 4.4 };
  // the last place is well inside what each building reaches (2.6 m, 2.8 m): a thumb that is told where it is four times a second stops up to half a metre off,
  // and a place at the rim (as the first one here was) leaves it standing outside, the popcorn in the tray for good
  const at_machine = [lanes.west, data.machine.z + 0.8], at_stall = [lanes.east + 0.2, data.stall.z + 0.9];
  const to_machine = async () => { await walk([where(s)[0], lanes.yard]); await walk([lanes.west, lanes.yard]); return walk(at_machine, 0.5); };
  const to_stall = async () => { await walk([where(s)[0] < 0 ? lanes.west : lanes.east, lanes.yard]); await walk([lanes.east, lanes.yard]); return walk(at_stall, 0.5); };

  // ---- 2. the first run ----------------------------------------------------------------------------------------------------------------------
  { const off = await to_machine(); ok(off < 1.6, `round the first field to the machine (${off.toFixed(1)} m off)`); }
  for (const from = Date.now(); !(s.popcorn >= 1) && Date.now() - from < 30000;) { await wait(300); await tick(); }
  note('popcorn'); ok(s.popcorn >= 1 && s.guide === 4 && s.made === 1 && s.harvested >= 10, `ten corn made exactly one popcorn (made ${s.made})`);
  { const off = await to_stall(); ok(off < 1.6, `and round to the stall (${off.toFixed(1)} m off)`); }
  await tick(); note('sale'); ok(num(s.cents) === 1000 && s.guide === 5 && s.sold === 1, `one popcorn sold for exactly $10 (${num(s.cents) / 100})`);
  await wait(1200); await tap(W - 14 - 46, 72 + 46); await wait(900);
  // the bag on the shared page, the hand on its own (#268). A finger that stays looks, a short tap buys (#278)
  { const p = page(data, W, H), two = ['bag'], one = ['hand']; await tap(...p.tab('common')); await wait(500); await tap(...p.node('bag', two), 1200); await wait(300); await tick(); ok(!s.owned.bag && num(s.cents) === 1000, 'a finger that stays on the bag buys nothing'); await shot('five_02a_the_bag_is_looked_at');
    await tap(...p.node('bag', two)); await wait(700); await tick(); ok(s.owned.bag === 1 && num(s.cents) === 500 && holds() === 25, `a tap buys it for $5: it holds ${holds()} (${JSON.stringify(s.owned)})`);
    for (let n = 0; n < 3 && !s.owned.hand; n++) { await tap(...p.tab('hand')); await wait(700 + 500 * n); await tap(...p.node('hand', one)); await wait(1200); await tick(); } }      // (a page that is slow to turn took the tap for the tab it left: once in four runs beside another browser)
  note('hand'); ok(s.owned.hand === 1 && num(s.cents) === 0 && s.guide === (s.pen_at === -1 ? 6 : 8), `the hand is bought with the other $5: all six of the first run are done (${JSON.stringify(s.owned)})`);
  await shot('five_02_hand_bought'); await tap(W - 58, 58); await wait(700);

  // ---- 2b. the enclosure (Step 32) -------------------------------------------------------------------------------------------------------------
  // which of the hundred stand yet is read from the save (the field's own bytes, packed by the engine); the thumbs go up column after column from the south,
  // a step on whenever the plant before the eyes is gone
  const stands = () => { const b = Buffer.from(s.fields.f00.bytes, 'base64'); return [...zlib.zstdDecompressSync(b.subarray(8, 8 + b.readUInt32LE(4)))].map((hp, i) => [hp, PLANT(i)]).filter(([hp]) => hp > 0).map(([, p]) => p); };
  if (s.pen_at === -1) {
    await turn(0); let thin = false, trips = 0;
    for (const from = Date.now(); s.harvested < 100 && Date.now() - from < 900000;) {
      const up = stands(); if (!up.length) break;
      const x = up.reduce((a, p) => (Math.abs(p[0] - where(s)[0]) < Math.abs(a - where(s)[0]) ? p[0] : a), 99);
      const column = up.filter((p) => p[0] === x).sort((a, b) => b[1] - a[1]), south = column[0][1];
      await walk([where(s)[0], lanes.yard]); await walk([x, lanes.yard], 0.25);
      let b = id++; await put(b, ...strike);                       // the striking thumb rests on its button for the whole column; the other one steps on when a plant is gone
      for (const [, z] of column) {
        if (s.corn >= holds()) {                                     // full (#266): out of the column, to the machine and back
          await lift(b); trips++; if (trips === 1) { await wait(300); await shot('five_02b_the_bag_is_full'); }
          await walk([where(s)[0], lanes.yard]); await to_machine(); await tick(); ok(s.corn < 10, `a full bag to the machine: ${s.corn} are left in it`);
          await walk([lanes.west, lanes.yard]); await walk([x, lanes.yard], 0.25); await turn(0); b = id++; await put(b, ...strike);
        }
        await walk([x, z + 1.05], 0.22, 8000);
        for (const t = Date.now(); Date.now() - t < 20000 && stands().some((p) => p[0] === x && p[1] === z);) { await wait(120); await tick(); }
      }
      await lift(b); await tick();
      if (!thin && s.harvested >= 60) { thin = true; await shot('five_02b_the_field_grows_thin'); }
      say('column', { x, from: south, cut: s.harvested, left_of_the_field: stands().length, game_s: +((s.tick - t0) / 60).toFixed(1) });
    }
    note('field done'); ok(s.harvested === 100 && s.pen_at === -1 && stands().length === 0, `the whole hundred by two thumbs, and the enclosure stands (${s.harvested}, ${trips} times to the machine with a full bag)`);
    await wait(1100); await shot('five_02c_the_key'); await wait(2200);
    await walk([where(s)[0], lanes.yard]); await walk([0, lanes.yard]); const off = await walk([0, GATE + 1.6], 0.4); await turn(0);
    await wait(300); await shot('five_02d_before_the_gate'); note('at the gate'); ok(off < 1.0 && s.pen_at === -1, `before the gate, which waits for a press (${off.toFixed(2)} m off)`);
    await tap(...strike); await wait(450); await shot('five_02e_the_key_turns'); await wait(500); await shot('five_02f_it_falls'); await tick();
    note('turned'); ok(s.pen_at !== -1, 'one tap of the strike button turns the key');
    for (const from = Date.now(); !down(s) && Date.now() - from < 20000;) { await wait(200); await tick(); }
    note('down'); await shot('five_02g_down');
    await walk([0, GATE - 2.0], 0.6); ok(where(s)[1] < GATE - 0.6 && down(s), `and the thumbs walk out over it (${where(s).map((v) => v.toFixed(1))}): it is gone for good`);
    await shot('five_02h_outside');
    if (until === 'out') { mark(); return { firsts_game_s: at, marks, end: { harvested: s.harvested, dollars: num(s.cents) / 100, corn: s.corn } }; }
    await walk([0, lanes.yard]);
  }

  // ---- 3. the house --------------------------------------------------------------------------------------------------------------------------
  const t = data.tools.find((x) => x.id === tool); const money = num(s.cents);
  await walk([where(s)[0], lanes.yard]); await walk([0.2, lanes.yard]); await walk([0.2, 4.6]);
  const before = await walk([t.stand[0], t.stand[1] - 1.7], 0.5);
  const faced = await turn(Math.PI);                                                     // the stands are behind who comes in: the head is turned to them by drags
  await shot('five_03_before_the_stand'); await tap(...strike); await wait(600); await tick();
  note(tool); ok(faced && s.tools?.[tool] === true && s.gifts?.[tool] === true && num(s.cents) === money && s.held === tool, `in the house the ${tool} is taken by one tap for nothing; its tag says $${t.cents / 100} and the purse is as it was (${before.toFixed(1)} m from the place, $${num(s.cents) / 100})`);
  await turn(0); await walk([0.2, 4.6]); await walk([0.2, lanes.yard]);

  // ---- 4. harvest, the machine, the stall, until the time is over -----------------------------------------------------------------------------
  let rounds = 0, full = 0;      // full: rounds that went to the machine with no place left in the bag
  while (left() > 45) {
    const had = s.harvested; const a = id++, b = id++;
    await turn(0); if (tool === 'rocket') ok(await tilt(0.16 * (rounds % 3)), `the head is raised to ${(0.16 * (rounds % 3)).toFixed(2)}: over what was cut in the round before`);
    await put(a, ...stick); await put(a, stick[0], stick[1] - 60); await put(b, ...strike);
    // what a rake and a rocket cut lies where it stood (#279): enough is cut, the striking thumb goes, and the other walks on over it until the bag is full
    let strikes = true;
    // (a thumb that only pushes ahead walks one line through a round patch nine plants wide and takes a third of it: it sweeps, as a hand does)
    for (const from = Date.now(); Date.now() - from < 40000 && s.corn < holds() && left() > 40;) { await wait(250); await tick(); if (strikes && s.harvested - had >= 30) { strikes = false; await lift(b); }
      if (!strikes) { const k = Math.floor((Date.now() - from) / 1600) % 4; await put(a, stick[0] + [46, 0, -46, 0][k], stick[1] - [34, 60, 34, 60][k]); } }
    await lift(a); if (strikes) await lift(b); await tick(); if (s.corn >= holds()) full++;
    if (rounds === 0) { note('large harvest'); await shot('five_04_harvest'); }
    if (tool === 'rocket') await tilt(0);
    await to_machine();
    for (const from = Date.now(); Date.now() - from < 12000 && left() > 25;) { await wait(400); await tick(); if (s.hopper < 10 && s.tray === 0 && s.corn < 10) break; }
    await walk(at_machine, 0.4); await tick();
    await to_stall(); await tick(); rounds++;
    say('round', { n: rounds, cut: s.harvested - had, harvested: s.harvested, made: s.made, sold: s.sold, dollars: num(s.cents) / 100, waiting: s.corn + s.hopper, left_s: Math.round(left()) });
    await walk([lanes.east, lanes.yard]); await walk([0.4, lanes.yard]);
  }
  for (; left() > 0;) { await wait(500); await tick(); }
  mark(); await shot('five_05_end');
  const end = await head();
  // what is asked is that the whole round was gone twice after the first run, each time with a full bag, and not a number of plants: that follows from what the bag holds (#266)
  // Until #279–#281 two rounds with a full bag went into five minutes, and five sales. What a rocket cuts lies on the ground now and is walked over, the hands
  // hold three popcorn, and the first sale comes twelve seconds later: one whole round after the first run, three sales. (Measured at the gate of #295; the
  // minutes of a longer play are tests/play.sh session.)
  // A farm that begins in its enclosure (a real phone: tests/e2e/handset.mjs) spends the five minutes on its hundred plants: nine popcorn, the first sale.
  ok((rounds >= 1 && s.sold >= 3 && s.harvested >= 40) || (rounds === 0 && s.harvested >= 100 && s.made >= 9 && s.sold >= 1), `in ${Math.round(seconds / 60)} minutes: ${s.harvested} plants cut, ${s.made} popcorn made, ${s.sold} sold, $${num(s.cents) / 100} in the purse, ${rounds} rounds of harvest, machine and stall after the first run, ${full} of them with a full bag`);
  ok(s.made * 10 + s.hopper + s.corn <= s.harvested && num(s.cents) === (s.sold - 1) * 1000, `the books are whole: ten corn a popcorn and $10 a popcorn, to the cent (${s.made} made of ${s.harvested} corn, ${s.sold} sold)`);
  return { firsts_game_s: at, marks, rounds, radians_per_unit: +per.toFixed(5), end: { harvested: s.harvested, made: s.made, sold: s.sold, dollars: num(s.cents) / 100, corn_waiting: s.corn + s.hopper, popcorn_unsold: s.tray + s.popcorn, tools: Object.keys(s.tools ?? {}), yaw: +end[0].toFixed(3), game_s: Math.round((s.tick - t0) / 60), wall_s: Math.round((Date.now() - began) / 1000) } };
}
