// What Step 30's acceptance asks of Bubble Wrap Empire. The sheet is popped and every button acts when the finger lets go: a tap of one tick is a command one tick later.
const B = (x, y) => ({ device: 'touch', x, y }); const BUY = { radius: 0, chain: 1, value: 2, refill: 3, mega: 4 };
const button = (name, id, cmd, input, at = 60) => ({ name, at, taps: (s, h) => [[1, { device: 'touch', ...h.place(s, id) }]], cmds: () => [[1, cmd, input]] });
export default {
  route: 'first-sitting', hands: ['rest.main', 'rest.metrics'],     // the game's own notes of where a finger was and how long it stayed
  pairs: [{ name: 'trigger / a tap on the first bubble', taps: () => [[1, B(70, 150)]], cmds: () => [[1, 'trigger', { x: 0, y: 0 }]] },
    ...Object.entries({ chain: 700, radius: 700 }).map(([u, at]) => button(`buy ${u} / its button`, `ui:up${BUY[u]}`, 'buy', { upgrade: u }, at)),
    { name: 'buy value / the key 3', at: 1500, taps: () => [[1, { device: 'key', key: '3' }]], cmds: () => [[0, 'buy', { upgrade: 'value' }]] },
    button('view panel / its button', 'ui:info', 'view', { toggle: 'panel' }), button('view mirror / its button', 'ui:mirror', 'view', { toggle: 'mirror' }), button('view sound / its button', 'ui:mute', 'view', { toggle: 'sound' }),
    { name: 'view numbers / its button in the panel', at: 60, setup: (s, h) => { h.game(s, 'view', { toggle: 'panel' }); h.adv(s, 2); }, taps: (s, h) => [[1, { device: 'touch', ...h.place(s, 'ui:num') }]], cmds: () => [[1, 'view', { toggle: 'numbers' }]] },
    { name: 'new_session / reset, twice', at: 700, taps: (s, h) => { const p = { device: 'touch', ...h.place(s, 'ui:reset') }; return [[1, p], [20, p]]; }, cmds: () => [[20, 'new_session', {}]] }],
  checkpoints: [{ name: 'with a finger down on the sheet', at: 1720, is: (st) => st.gesture.down }, { name: 'with the panel open', at: 2340, is: (st) => st.view.panel }, { name: 'as a wave runs over the sheet', at: 4250, is: (st) => st.sheet.scheduled > 0 }],
  speed: { ask: ['10', '20', 'max'], claimed: ['1', '10', '20'] }, tests: 'godot --headless --path "{}" --import >/dev/null 2>&1; godot --headless --path "{}" --script res://tests/test_sim.gd',
  hand: { keys: ['1', '2', '3', '4', '5', 'Space'] },     // random-hand.mjs
};
