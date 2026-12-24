// The committed route of Snowball Relay (scenarios/first-sitting.json), written out: two minutes by touch in a window of 720x1280,
// where Main._layout puts the controls below. node route.mjs > ../scenarios/first-sitting.json (Studio's own tests compare).
// It meets every rule once: swipes short and long on the pad and on the snow, taps, pushes too soon after another, a roll left to stop,
// a second finger while one is down, a finger held past eight seconds, every upgrade bought and refused, the panel, the mirrored
// layout, the numbers, the sound, a reset armed and left, and one confirmed.
export const VIEW = '720x1280'; export const TICKS = 7200;
const up = (i) => [63, 793 + 104 * i]; const BTN = { reset: [48, 48], info: [122, 48], mirror: [598, 48], mute: [672, 48], num: [273, 520] };
export function route() {
  const I = []; const tap = (t, [x, y], h = 4, index) => I.push({ tick: t, gesture: { device: 'touch', x, y, ...(index ? { index } : {}) }, kind: 'hold', hold_ticks: h });
  const swipe = (t, a, b, h = 10) => I.push({ tick: t, gesture: { device: 'touch', x: a[0], y: a[1], to: { x: b[0], y: b[1] } }, kind: 'drag', hold_ticks: h });
  const rolls = (from, to, gap, k = 1) => { let n = 0; for (let t = from; t < to; t += gap, n++) { if (n % 5 === 4) tap(t, [520, 1000]); else if (n % 5 === 3) swipe(t, [200 + (n * 41 * k) % 300, 600], [260 + (n * 29) % 360, 300 + (n * 17) % 200], 8 + n % 6); else swipe(t, [560, 1180], [380 + (n * 37 * k) % 240, 900 + (n * 53) % 160], 7 + n % 9); } };
  rolls(20, 900, 88); swipe(118, [500, 1100], [500, 980]);                            // soon after another: worth less
  [[905, 1], [912, 0], [919, 4]].forEach(([t, i]) => tap(t, up(i)));
  tap(960, [500, 1000], 60); tap(980, [600, 1000], 10, 1);                            // a second finger while the first is down
  rolls(1100, 1700, 70, 3); [[1705, 3], [1712, 2], [1719, 4], [1726, 1]].forEach(([t, i]) => tap(t, up(i)));   // then nothing for ten seconds: the roll ends
  tap(1760, [500, 1000], 520);                                                        // held past eight seconds: dropped, no push
  tap(2360, BTN.info); tap(2390, BTN.num); tap(2420, BTN.num); tap(2450, BTN.info); tap(2480, BTN.mute); tap(2510, BTN.mirror);
  rolls(2540, 2960, 80, 5); tap(2970, [720 - 63, 793]); tap(3000, BTN.mirror); tap(3020, BTN.mute); // mirrored: the first upgrade is on the right
  rolls(3060, 4300, 75, 7); [0, 1, 2, 3, 4, 0, 2].forEach((i, n) => tap(4310 + 7 * n, up(i)));
  tap(4400, BTN.reset); rolls(4560, 5380, 82, 11); [4, 2, 3, 1].forEach((i, n) => tap(5390 + 7 * n, up(i)));   // armed, and left alone for 2.6 s
  I.push({ tick: 5440, gesture: { device: 'key', key: 'Up' }, kind: 'tap' }); I.push({ tick: 5480, gesture: { device: 'key', key: '3' }, kind: 'tap' });
  tap(5500, BTN.reset); tap(5540, BTN.reset);                                         // armed and confirmed: the road again from nothing, the clock runs on
  rolls(5600, 7100, 90, 13); [[6300, 1], [6700, 0], [7110, 2]].forEach(([t, i]) => tap(t, up(i)));
  return I.sort((a, b) => a.tick - b.tick);
}
export const scenario = (assertions) => ({ format: 'gamo-scenario', format_version: 1, id: 'first-sitting', title: 'Snowball Relay, two minutes by swipes and taps from the start of the road: every control and every refusal once, a confirmed reset near the end (tools/route.mjs)', kind: 'play', tags: ['timescale', 'equivalence', 'natural', 'snowball-relay'],
  session: { runtime: 'native-headless', mode: 'step', viewport: VIEW }, start: { fresh: true }, preconditions: [{ path: 'tick', op: '==', value: 0 }], fixtures: [], inputs: route(), assertions,
  end: { max_ticks: TICKS, until: { path: 'tick', op: '>=', value: TICKS }, stall_ms: 60000, wall_deadline_ms: 900000 }, artifacts: { replay: 'on_failure', checkpoint_on_failure: true, screenshot_on_failure: false } });
