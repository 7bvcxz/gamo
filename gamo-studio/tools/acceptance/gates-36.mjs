// Step 36 (#233) acceptance: the gates of the seven games that had none. For each game, in a repository of its own that holds the games and their adapters as
// they lie here (tests/helpers/gamerepo.mjs), committed:
//   1. the whole gate passes, leaves nothing out, stands on a conformed adapter and may decide a release; what it covers nothing of is told;
//   2. with one defect committed (tests/helpers/defects.mjs) the gate is refused by the check that knows it, in its words;
//   3. with the defect taken back the tree is the first one again, byte for byte, and those suites pass.
// Nothing in this checkout is written, nothing is deployed.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/gates-36.mjs <out dir> [--only windup,momonium]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { gameRepo } from '../../tests/helpers/gamerepo.mjs';
import { tmp } from '../../tests/helpers/tmp.mjs';
import { GAMES, DEFECTS } from '../../tests/helpers/defects.mjs';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-gates-'))); fs.mkdirSync(out, { recursive: true });
const at = process.argv.indexOf('--only'); const only = at > 0 ? process.argv[at + 1].split(',') : Object.keys(GAMES);
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${new Date().toISOString().slice(11, 19)} ${ok ? 'PASS' : 'FAIL'} ${name}${detail && !ok ? ` — ${JSON.stringify(detail).slice(0, 900)}` : ''}\n`); };
const ALL = { ceiling: ['read', 'capture', 'input', 'control', 'fixture', 'authoring'] };
const { repo, git } = gameRepo(GAMES); const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-gates36-'), repo });
const gate = async (project, input = {}) => { const e = await g.invoke('qa.run', { project, ...input }, ALL); const r = e.ok ? e.result : (e.error?.details ?? {}); return { ok: e.ok, code: e.error?.code ?? null, message: e.error?.message ?? null, warnings: e.warnings ?? [], ...r }; };
const brief = (r) => ({ code: r.code, message: r.message, build: r.build, left_out: r.left_out, uncovered: r.uncovered, results: (r.results ?? []).map((x) => ({ key: x.key, status: x.status, wall_ms: x.wall_ms, ...(x.status === 'passed' ? {} : { reason: x.reason }) })) });
try {
  for (const d of DEFECTS.filter((x) => only.includes(x.game))) {
    const load = os.loadavg()[0].toFixed(1); const whole = await gate(d.game); fs.writeFileSync(path.join(out, `${d.game}.json`), JSON.stringify({ load, ...brief(whole), wall_ms: whole.wall_ms }, null, 1));
    const n = (whole.results ?? []).length; check(`${d.game}: the whole gate passes, ${n} checks (${Math.round((whole.wall_ms ?? 0) / 1000)} s, load ${load})`, whole.ok && n >= 5 && whole.results.every((x) => x.status === 'passed'), brief(whole).results.filter((x) => x.status !== 'passed'));
    check(`${d.game}: it left nothing out, stands on a conformed adapter and may decide a release`, whole.ok && !(whole.left_out ?? []).length && whole.build?.conformance?.state === 'verified' && whole.build?.release_eligible === true, { left_out: whole.left_out, build: whole.build });
    check(`${d.game}: what it covers nothing of is told`, (whole.uncovered ?? []).join() === 'REQ-BROWSER' && whole.warnings.some((w) => /REQ-BROWSER/.test(w)), { uncovered: whole.uncovered, warnings: whole.warnings });
    const f = path.join(repo, d.file); const text = fs.readFileSync(f, 'utf8'); const suites = [...new Set([d.check.split('/')[0], 'unit'])]; const tree = whole.build?.conformance?.source_tree_sha256;
    fs.writeFileSync(f, text.replace(d.from, d.to)); git('commit', '-qam', `a defect in ${d.game}`); const bad = await gate(d.game, { suites }); const hit = (bad.results ?? []).find((x) => x.key === d.check);
    check(`${d.game}: a defect (${d.from} → ${d.to}) is refused by ${d.check}, in its words`, !bad.ok && bad.code === 'E_CHECK_FAILED' && hit?.status === 'failed' && d.says.test(JSON.stringify(hit)), brief(bad));
    fs.writeFileSync(f, text); git('commit', '-qam', `${d.game} mended`); const good = await gate(d.game, { suites });
    check(`${d.game}: mended, it is the first tree again and passes`, good.ok && good.build?.conformance?.source_tree_sha256 === tree && good.build?.conformance?.state === 'verified', brief(good));
  }
} catch (e) { check(`the run did not crash: ${e.message}`, false, String(e.stack).slice(0, 800)); }
finally { await g.close().catch(() => {}); }
fs.writeFileSync(path.join(out, 'checks.json'), JSON.stringify(checks, null, 1)); const bad = checks.filter((c) => !c.ok).length;
process.stdout.write(`${checks.length - bad}/${checks.length} ${bad ? 'FAILED' : 'ALL PASS'}\n`); process.exit(bad ? 1 : 0);
