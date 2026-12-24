// What Step 30's acceptance asks of Popcorn & Glory. The kettle and the places of the factory act when they are pressed, the tiles and the frame's buttons when they are let go.
const B = (s, h, id) => ({ device: 'touch', ...h.place(s, id) }); const tap = (s, h, id, wait = 24) => { h.send(s, [{ tick: h.T(s) + 1, gesture: B(s, h, id), kind: 'hold', hold_ticks: 3 }]); h.adv(s, wait); };
const factory = (money = 0) => (s, h) => { h.adv(s, 30); h.game(s, 'open', { experiment: 'factory' }); if (money) h.game(s, 'prepare', { what: 'money', value: money }); h.adv(s, 60); }; const button = (name, id, cmd, input, setup, lag = 1) => ({ name, setup, taps: (s, h) => [[1, B(s, h, id)]], cmds: () => [[lag, cmd, input]] });
const machine = (s, h) => { factory(90000)(s, h); h.game(s, 'prepare', { what: 'level', value: 5 }); h.game(s, 'prepare', { what: 'build', value: [['cooker', 'kitchen']] }); h.adv(s, 5); tap(s, h, 'ui:slot_kitchen_3'); tap(s, h, 'ui:upgrade'); tap(s, h, 'ui:slot_kitchen_0'); tap(s, h, 'ui:slot_kitchen_3'); };
export default {
  route: 'factory-shift', hands: [], pairs: [button('open factory / its tile', 'ui:tile_factory', 'open', { experiment: 'factory' }, (s, h) => h.adv(s, 30)), button('back / the back button', 'ui:back', 'back', {}, factory()),
    { name: 'kettle / Space held for a second and a half', setup: factory(), taps: () => [[1, { device: 'key', key: 'Space' }, 90]], cmds: () => [[0, 'kettle', { down: true }], [90, 'kettle', { down: false }]], settle: 200 },
    button('buy / the purchase button', 'ui:upgrade', 'buy', {}, factory(5000)), button('act pause_machine / its button', 'ui:m_pause', 'act', { type: 'pause_machine', id: '1', paused: true }, machine),
    button('comfort sound / the speaker', 'ui:sound', 'comfort', { setting: 'sound' }, factory()), button('comfort motion / the motion button', 'ui:motion', 'comfort', { setting: 'motion' }, factory()),
    { name: 'restart / its button, twice', setup: factory(500), taps: (s, h) => { const p = B(s, h, 'ui:restart'); return [[1, p], [21, p]]; }, cmds: () => [[21, 'restart', {}]] }],
  checkpoints: [{ name: 'with the kettle held', setup: (s, h) => { factory()(s, h); h.game(s, 'kettle', { down: true }); h.adv(s, 40); }, is: (st) => st.kettle.heating }, { name: 'in the middle of a shift', at: 4800, is: (st) => st.run.presses >= 5 && st.kettle.heating }, { name: 'with a machine built and chosen', setup: machine, is: (st) => st.shop.machines === 1 && st.view.sel_machine >= 0 }],
  hold: null, speed: { ask: ['2', '4', 'max'], claimed: ['1', '2'] }, tests: 'bash "{}/tools/test.sh"',
  gate_known: { bridges: [...[49, 54, 64, 66].map((n) => `address:app/web.gd:${n} `), 'url:dev ungated at app/bridge.gd'] },     // the release gate says so of the game, not of Studio, and it is the owner's to decide (ADOPTION.md §6)
  hand: { keys: ['Space', 'Enter', 'Escape'] },     // random-hand.mjs
};
