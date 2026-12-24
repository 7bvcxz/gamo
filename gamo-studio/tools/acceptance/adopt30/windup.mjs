// What Step 30's acceptance asks of Windup. The key and the buttons act when they are pressed.
const M = (p) => ({ device: 'mouse', ...p }); const at = (s, h, id) => M(h.place(s, id));
export default {
  route: 'first-dolls', hands: [],
  pairs: [{ name: 'key / the button on it for a second and a half', at: 60, taps: (s, h) => [[1, at(s, h, 'ui:key'), 90]], cmds: () => [[0, 'key', { down: true }], [90, 'key', { down: false }]], settle: 200 },
    { name: 'poke the spirit / a click on it', at: 985, taps: (s, h) => [[1, at(s, h, 'ui:spirit')]], cmds: () => [[0, 'poke', { what: 'ui:spirit' }]] }, { name: 'poke a sleeper / a click on it', at: 985, taps: (s, h) => [[1, at(s, h, 'doll:3')]], cmds: () => [[0, 'poke', { what: 'doll:3' }]] },
    { name: 'comfort volume / the speaker', at: 60, taps: (s, h) => [[1, at(s, h, 'ui:volume')]], cmds: () => [[0, 'comfort', { setting: 'volume' }]] }, { name: 'comfort motion / the star', at: 60, taps: (s, h) => [[1, at(s, h, 'ui:motion')]], cmds: () => [[0, 'comfort', { setting: 'motion' }]] },
    { name: 'restart, twice / the arrow, twice', at: 985, taps: (s, h) => [[1, at(s, h, 'ui:restart')], [30, at(s, h, 'ui:restart')]], cmds: () => [[0, 'restart', {}], [29, 'restart', {}]], settle: 120 }],
  checkpoints: [{ name: 'with the key held', at: 1600, is: (st) => st.key.held }, { name: 'with dolls at work', at: 5200, is: (st) => st.dolls.awake >= 2 }, { name: 'with a restart armed', at: 7900, is: (st) => st.view.restart_armed > 0 }],
  hold: { name: 'the window loses its focus', with_the_next_tick: true, setup: (s, h) => h.adv(s, 40), on: (s, h) => h.focus(s, false), off: (s, h) => h.focus(s, true) }, speed: { ask: ['10', '20', 'max'], claimed: ['1', '10', '20'] }, tests: 'bash "{}/tools/test.sh"',
  gate_known: { bridges: ['address:src/web/web.gd:28 ', 'url:dev ungated at src/core/run_config.gd'] },     // the release gate says so of the game, not of Studio, and it is the owner's to decide (ADOPTION.md §6)
  hand: { mouse: true, keys: ['Space'] },     // random-hand.mjs
};
