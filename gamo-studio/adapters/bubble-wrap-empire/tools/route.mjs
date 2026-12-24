// The committed route of Bubble Wrap Empire (scenarios/first-sitting.json), written out: two minutes by touch in a window of
// 720x1280, where Main._layout puts the controls below. node route.mjs > ../scenarios/first-sitting.json (Studio's own tests compare).
// It meets every rule once: pops on the sheet and through the pad, taps too soon after another, a tap on an empty spot of a popped
// sheet, a second finger while one is down, a finger held past eight seconds, a drag that lets go elsewhere, every upgrade bought and
// refused, the panel, the mirrored layout, the numbers, the sound, a reset armed and left, and one confirmed.
export const VIEW = '720x1280'; export const TICKS = 7200;
const up = (i) => [63, 793 + 104 * i]; const BTN = { reset: [48, 48], info: [122, 48], mirror: [598, 48], mute: [672, 48], num: [273, 520] };
export function route() {
  const I = []; const tap = (t, [x, y], h = 4, index) => I.push({ tick: t, gesture: { device: 'touch', x, y, ...(index ? { index } : {}) }, kind: 'hold', hold_ticks: h });
  const pops = (from, to, gap, k = 1) => { let n = 0; for (let t = from; t < to; t += gap, n++) tap(t, n % 3 === 2 ? [360 + (n * 83 * k) % 320, 900 + (n * 47) % 330] : [70 + (n * 97 * k) % 580, 150 + (n * 61) % 560]); };
  pops(20, 700, 52); tap(77, [300, 400]); tap(84, [320, 410]);                       // the second within a fifth of a second: the same touch
  for (const [t, i] of [[705, 1], [712, 0], [719, 4]]) tap(t, up(i));                 // the last cannot be afforded
  pops(730, 1500, 48, 3); [[1505, 1], [1512, 2], [1519, 3], [1526, 0]].forEach(([t, i]) => tap(t, up(i)));
  tap(1540, [200, 300], 60); tap(1560, [500, 500], 10, 1);                            // a second finger while the first is down
  I.push({ tick: 1650, gesture: { device: 'touch', x: 150, y: 200, to: { x: 560, y: 640 } }, kind: 'drag', hold_ticks: 24 });
  tap(1700, [360, 420], 520);                                                         // held past eight seconds: dropped, no pop
  tap(2300, BTN.info); tap(2330, BTN.num); tap(2360, BTN.num); tap(2390, BTN.info); tap(2420, BTN.mute); tap(2450, BTN.mirror);
  pops(2480, 2900, 60, 5); tap(2910, [720 - 63, 793]); tap(2940, BTN.mirror); tap(2960, BTN.mute); // mirrored: the first upgrade is on the right
  pops(3000, 4300, 46, 7); [1, 2, 3, 4, 0, 2, 1].forEach((i, n) => tap(4310 + 7 * n, up(i)));
  tap(4400, BTN.reset); pops(4560, 5380, 44, 11); [4, 2, 3, 1].forEach((i, n) => tap(5390 + 7 * n, up(i)));   // armed, and left alone for 2.6 s
  I.push({ tick: 5440, gesture: { device: 'key', key: 'Space' }, kind: 'tap' }); I.push({ tick: 5480, gesture: { device: 'key', key: '3' }, kind: 'tap' });
  tap(5500, BTN.reset); tap(5540, BTN.reset);                                         // armed and confirmed: a new sheet, the clock runs on
  pops(5600, 7100, 50, 13); [[6310, 1], [6710, 0], [7110, 2]].forEach(([t, i]) => tap(t, up(i)));
  return I.sort((a, b) => a.tick - b.tick);
}
export const scenario = (assertions) => ({ format: 'gamo-scenario', format_version: 1, id: 'first-sitting', title: 'Bubble Wrap Empire, two minutes by touch from the fresh sheet: every control and every refusal once, a confirmed reset near the end (tools/route.mjs)', kind: 'play', tags: ['timescale', 'equivalence', 'natural', 'bubble-wrap-empire'],
  session: { runtime: 'native-headless', mode: 'step', viewport: VIEW }, start: { fresh: true }, preconditions: [{ path: 'tick', op: '==', value: 0 }], fixtures: [], inputs: route(), assertions,
  end: { max_ticks: TICKS, until: { path: 'tick', op: '>=', value: TICKS }, stall_ms: 60000, wall_deadline_ms: 900000 }, artifacts: { replay: 'on_failure', checkpoint_on_failure: true, screenshot_on_failure: false } });
