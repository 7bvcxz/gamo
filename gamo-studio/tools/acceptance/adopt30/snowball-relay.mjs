// What Step 30's acceptance asks of Snowball Relay. The ball is pushed and every button acts when the finger lets go: a tap of one tick is a command one tick later.
const BUY = { mass: 0, power: 1, momentum: 2, attraction: 3, impact: 4 };
const button = (name, id, cmd, input, at = 60) => ({ name, at, taps: (s, h) => [[1, { device: 'touch', ...h.place(s, id) }]], cmds: () => [[1, cmd, input]] });
export default {
  route: 'first-sitting', hands: ['rest.main', 'rest.metrics', 'gesture.path_px'],     // the game's own notes of where a finger was, how far it went and how long it stayed
  pairs: [{ name: 'push 0.45 / a tap on the pad', taps: () => [[1, { device: 'touch', x: 520, y: 1000 }]], cmds: () => [[1, 'push', { strength: 0.45 }]] }, { name: 'push 0.7 / Up', taps: () => [[1, { device: 'key', key: 'Up' }]], cmds: () => [[0, 'push', { strength: 0.7 }]] },
    button('buy power / its button', 'ui:up1', 'buy', { upgrade: 'power' }, 900), button('buy mass / its button', 'ui:up0', 'buy', { upgrade: 'mass' }, 900), { name: 'buy momentum / the key 3', at: 1700, taps: () => [[1, { device: 'key', key: '3' }]], cmds: () => [[0, 'buy', { upgrade: 'momentum' }]] },
    button('view panel / its button', 'ui:info', 'view', { toggle: 'panel' }), button('view mirror / its button', 'ui:mirror', 'view', { toggle: 'mirror' }), button('view sound / its button', 'ui:mute', 'view', { toggle: 'sound' }),
    { name: 'view numbers / its button in the panel', at: 60, setup: (s, h) => { h.game(s, 'view', { toggle: 'panel' }); h.adv(s, 2); }, taps: (s, h) => [[1, { device: 'touch', ...h.place(s, 'ui:num') }]], cmds: () => [[1, 'view', { toggle: 'numbers' }]] },
    { name: 'new_session / reset, twice', at: 900, taps: (s, h) => { const p = { device: 'touch', ...h.place(s, 'ui:reset') }; return [[1, p], [20, p]]; }, cmds: () => [[20, 'new_session', {}]] }],
  checkpoints: [{ name: 'with a swipe half drawn', at: 4040, is: (st) => st.gesture.down && st.gesture.path_px > 0 }, { name: 'as the ball rolls', at: 3150, is: (st) => st.ball.rolling }, { name: 'with the panel open', at: 2400, is: (st) => st.view.panel }],
  speed: { ask: ['10', '20', 'max'], claimed: ['1', '10', '20'] }, tests: 'godot --headless --path "{}" --import >/dev/null 2>&1; godot --headless --path "{}" --script res://tests/test_sim.gd',
  hand: { keys: ['1', '2', '3', '4', '5', 'Up', 'Space'] },     // random-hand.mjs
};
