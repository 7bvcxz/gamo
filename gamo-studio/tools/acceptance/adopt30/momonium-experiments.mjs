// What Step 30's acceptance asks of the Momonium Fun Lab. The one button and the rock act when they are pressed; the tiles and the small buttons when they are let go.
const t = (s, h, id) => ({ device: 'touch', ...h.place(s, id) }); const open = (experiment, coins = 0, wait = 60) => (s, h) => { h.adv(s, 30); h.game(s, 'open', { experiment }); if (coins) h.game(s, 'prepare', { what: 'coins', value: coins }); h.adv(s, wait); };
export default {
  route: 'a-visit', hands: [], pairs: [
    { name: 'open rock-plus / its tile', setup: (s, h) => h.adv(s, 30), taps: (s, h) => [[1, t(s, h, 'ui:rock-plus')]], cmds: () => [[1, 'open', { experiment: 'rock-plus' }]] }, { name: 'back / the back button', setup: open('harvest'), taps: (s, h) => [[1, t(s, h, 'ui:back')]], cmds: () => [[1, 'back', {}]] },
    { name: 'press, bought / the button', setup: open('tycoon-plus', 100), taps: (s, h) => [[1, t(s, h, 'ui:action')]], cmds: () => [[0, 'press', {}]] }, { name: 'press, refused / the button', setup: open('tycoon'), taps: (s, h) => [[1, t(s, h, 'ui:action')]], cmds: () => [[0, 'press', {}]] },
    { name: 'strike / a tap on the rock', setup: open('rock-plus'), taps: (s, h) => [[1, t(s, h, 'ui:rock')]], cmds: () => [[0, 'strike', {}]] }, { name: 'restart / the restart button', setup: open('rock', 50), taps: (s, h) => [[1, t(s, h, 'ui:restart')]], cmds: () => [[1, 'restart', {}]] },
    { name: 'sound / the speaker', setup: open('tree'), taps: (s, h) => [[1, t(s, h, 'ui:sound')]], cmds: () => [[1, 'sound', {}]] }, { name: 'answer / a tap on Yes, at three minutes', setup: open('island', 0, 10860), taps: (s, h) => [[1, t(s, h, 'ui:intent_yes')]], cmds: () => [[1, 'answer', { answer: 'yes' }]] }],
  hold: { name: 'the page loses its focus', setup: (s, h) => { h.game(s, 'open', { experiment: 'tycoon-plus' }); }, on: (s, h) => h.game(s, 'background', { on: true }), off: (s, h) => h.game(s, 'background', { on: false }) },
  speed: { ask: ['10', '20', 'max'], claimed: ['1', '10', '20'] }, tests: 'bash "{}/tools/test.sh"',
  gate_known: { bridges: [...[27, 32, 42, 44].map((n) => `address:lab/web.gd:${n} `), 'url:dev ungated at lab/bridge.gd'] },     // the release gate says so of the game, not of Studio, and it is the owner's to decide (ADOPTION.md §6)
  hand: { keys: ['Space', 'Escape'], whole: 'game.variables' },     // random-hand.mjs
};
