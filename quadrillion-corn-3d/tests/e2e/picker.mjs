// The page of all tools in a browser, with the keys (#296): written by the independent QA of Step 63 as a probe and taken over. The game has five tools:
// the grid at the end of the row and the place to spare are not there yet, and what a thumb does with them waits for the first tool beyond the five.
//   tests/web.sh picker
import { open, judge, flush } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const held = async (g) => { const s = await flush(g.page); return [s.held, s.spare, Object.keys(s.tools)]; };
{
  const g = await open(folder, {});
  const shot = (n) => g.page.screenshot({ path: `${out}/${n}.png` });
  await g.page.waitForTimeout(800); await shot('1_farm');
  await g.page.keyboard.press('q'); await g.page.waitForTimeout(700); await shot('2_page_of_five');
  await g.page.keyboard.press('ArrowRight'); await g.page.waitForTimeout(200); await g.page.keyboard.press('f'); await g.page.waitForTimeout(500); await shot('3_rake_refused');
  ok((await held(g))[0] === 'hand', `F on the rake that is not owned takes nothing: ${JSON.stringify(await held(g))}`);
  await g.page.keyboard.press('q'); await g.page.waitForTimeout(500); await shot('4_shut');
  await g.page.keyboard.press('q'); await g.page.waitForTimeout(500); await g.page.keyboard.press('Escape'); await g.page.waitForTimeout(500); await shot('5_escape');
  await g.page.keyboard.press('q'); await g.page.waitForTimeout(500); await g.page.keyboard.press('5'); await g.page.waitForTimeout(600); await shot('6_key_5_not_owned');
  await g.page.keyboard.press('6'); await g.page.waitForTimeout(300);
  ok((await held(g))[0] === 'hand', `and 5 and 6 take nothing: ${JSON.stringify(await held(g))}`);
  await g.page.keyboard.press('q'); await g.page.waitForTimeout(500);
  await g.page.keyboard.down('w'); await g.page.waitForTimeout(900); await g.page.keyboard.up('w');
  const a = await flush(g.page); await g.page.waitForTimeout(600); const b = await flush(g.page);
  ok(b.tick > a.tick, `the page is shut and the farm goes on (tick ${a.tick}, then ${b.tick})`);
  ok(g.errors.length === 0, `desk: no error in the console ${g.errors.slice(0, 3).join(' | ')}`);
  await g.close();
}
{
  const keys = { move_forward: 87, move_left: 65, move_back: 83, move_right: 68, jump: 81, sprint: 4194325, harvest: 70, upgrade: 4194306, map: 77, robot: 82, tool_1: 49, tool_2: 50, tool_3: 51, tool_4: 52, tool_5: 53, look_up: 73, look_left: 74, look_down: 75, look_right: 76 };
  const g = await open(folder, { init: `if (!localStorage.getItem('user://quadrillion-corn-3d_settings.json')) localStorage.setItem('user://quadrillion-corn-3d_settings.json', ${JSON.stringify(JSON.stringify({ look: 1.0, keys }))});` });
  const shot = (n) => g.page.screenshot({ path: `${out}/${n}.png` });
  await g.page.waitForTimeout(800);
  await g.page.keyboard.press('q'); await g.page.waitForTimeout(200); await shot('7_old_settings_q_jumps');
  await g.page.waitForTimeout(700);
  await g.page.keyboard.press('n'); await g.page.waitForTimeout(600); await shot('8_old_settings_n_opens');
  ok(g.errors.length === 0, `old settings: no error in the console ${g.errors.slice(0, 3).join(' | ')}`);
  await g.close();
}
end();
