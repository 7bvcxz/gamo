// The committed route of Windup (scenarios/first-dolls.json), written out: three minutes by the mouse and Space in a window of 1280x720,
// where the key is at (640, 380) and the buttons are at the corners. node route.mjs > ../scenarios/first-dolls.json
// It meets every rule once: taps, a held key, both sources at once, taps faster than the cap, clicks on a sleeper, on the spirit and on
// nothing, twenty idle seconds, the window losing focus and a press that takes it back, the volume and the motion, a restart armed and left
// alone, and one confirmed.
export const VIEW = '1280x720'; export const TICKS = 10800;
const KEY = [640, 380], RESTART = [1240, 40], VOLUME = [40, 40], MOTION = [92, 40];
export function route() {
  const I = []; const click = (t, [x, y], h = 3) => I.push({ tick: t, gesture: { device: 'mouse', x, y }, kind: h > 1 ? 'hold' : 'tap', ...(h > 1 ? { hold_ticks: h } : {}) }); const space = (t, h = 3) => I.push({ tick: t, gesture: { device: 'key', key: 'Space' }, kind: 'hold', hold_ticks: h });
  for (let t = 30; t < 400; t += 24) click(t, KEY); click(410, KEY, 420); space(900, 300); click(1000, KEY, 90);     // held by both: letting one go is not letting go
  for (let t = 1300; t < 1360; t += 5) click(t, KEY, 2);                                                              // twelve a second: past the cap
  click(1400, [430, 610]); click(1440, [490, 275]); click(1480, [900, 120]);                                          // a sleeper, the spirit, the wall
  click(1500, KEY, 900); click(2420, VOLUME); click(2450, VOLUME); click(2480, VOLUME); click(2510, MOTION); click(2540, MOTION);
  space(2600, 700); for (let t = 3400; t < 4600; t += 30) click(t, KEY); click(4620, KEY, 700);                        // then hands off for twenty seconds: the hint
  click(6900, KEY, 900); click(7850, RESTART); click(8100, KEY, 500);                                                  // armed, and left alone for three seconds
  click(8700, RESTART); click(8760, RESTART); for (let t = 8800; t < 9200; t += 26) space(t); click(9220, KEY, 1200);  // a new atelier; the picture's time runs on
  return I.sort((a, b) => a.tick - b.tick);
}
export const scenario = (assertions) => ({ format: 'gamo-scenario', format_version: 1, id: 'first-dolls', title: 'Windup, three minutes from a fresh atelier by the mouse and Space: the first dolls, every refusal and every button once, a confirmed restart near the end (tools/route.mjs)', kind: 'play', tags: ['timescale', 'equivalence', 'natural', 'windup'],
  session: { runtime: 'native-headless', mode: 'step', viewport: VIEW }, start: { fresh: true }, preconditions: [{ path: 'tick', op: '==', value: 0 }], fixtures: [], inputs: route(), assertions,
  end: { max_ticks: TICKS, until: { path: 'tick', op: '>=', value: TICKS }, stall_ms: 60000, wall_deadline_ms: 1200000 }, artifacts: { replay: 'on_failure', checkpoint_on_failure: true, screenshot_on_failure: false } });
