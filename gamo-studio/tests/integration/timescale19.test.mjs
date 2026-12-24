// Step 19 integration tests: the reference's time-equivalence matrix on real runtimes (native headless, native rendered
// under Xvfb, the Web build in Chromium). Run: node --test --test-concurrency=1 tests/integration/timescale19.test.mjs
// Normative: architecture/TIME_EQUIVALENCE.md. Reports and logs: ~/Workspace/gamo-studio-artifacts/step19/.
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const REF = 'gamo-studio-reference-sandbox';
const home = tmp('gs-ts19-');
const g = new Gateway({ registry: buildRegistry(), home });
after(() => g.close());
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio');
const cli = (args) => JSON.parse(spawnSync(process.execPath, [CLI, ...args, '--ndjson', '--no-log'], { encoding: 'utf8', env: { ...process.env, GAMO_STUDIO_HOME: home }, timeout: 120000 }).stdout.trim().split('\n').at(-1));
const SUITE = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'timescale', 'reference-matrix.json'), 'utf8'));

test('T-TS-CLI: the suites are listed and inspected through the CLI; a run that seeds fixture controls is refused without the permission, nothing started', async () => {
  const l = cli(['timescale.list', '--project', REF]); assert.equal(l.ok, true, JSON.stringify(l.error));
  const s = l.result.suites.find((x) => x.id === 'reference-matrix'); assert.ok(s && s.valid, JSON.stringify(l.result));
  const i = cli(['timescale.inspect', '--project', REF, '--suite', 'reference-matrix']); assert.equal(i.ok, true, JSON.stringify(i.error));
  assert.deepEqual([i.result.route.scenario, i.result.route.ticks, i.result.needs_fixture], ['equivalence-route', 1210, true]);
  const before = g.port().list().length;
  const r = await g.invoke('timescale.run', { project: REF, suite: 'reference-matrix' });
  assert.equal(r.error?.code, 'E_PERMISSION', JSON.stringify(r.error)); assert.equal(g.port().list().length, before, 'no session was started');
});

test('T-TS-MATRIX: the reference matrix — every cell equal to the stepped baseline (tick by tick, event order, whole state and presentation at the probes), nothing dropped, every dimension exercised; the faulty timer, the faulty RNG and a skipped tick each diverge, attributed; the advertised claims pass, the Web 20x limitation is measured; the report holds the host and every measurement', async (t) => {
  const r = ok(await g.invoke('timescale.run', { project: REF, suite: 'reference-matrix' }, FIX));
  const rep = JSON.parse(fs.readFileSync(path.join(home, r.report), 'utf8'));
  for (const c of r.cells) t.diagnostic(`${c.id}: equal ${c.equal} effective ${c.speed?.effective ?? '-'} stepped ${c.speed?.stepped_ticks_per_s ?? '-'}/s wall ${c.wall_ms} ms cpu ${c.process?.cpu_ms ?? '-'} ms rss ${c.process?.peak_rss_mb ?? '-'} MB${c.error ? ` ERROR ${c.error.message}` : ''}`);
  for (const f of r.faults) t.diagnostic(`fault ${f.id}: caught ${f.caught} ${JSON.stringify(f.cells.map((c) => [c.cell, c.first_divergence?.tick ?? null, c.dimensions]))}`);
  for (const c of r.release) t.diagnostic(`claim ${c.verdict}: ${c.capability} ${c.why.join('; ')}`);
  // the baseline, and what it exercised
  assert.equal(r.baseline.ok, true); assert.deepEqual([r.baseline.ticks.expected, r.baseline.ticks.recorded, r.baseline.ticks.dropped], [1210, 1210, 0]);
  for (const [dim, e] of Object.entries(r.exercised)) assert.ok(e.exercised, `the baseline exercised ${dim}: ${JSON.stringify(e)}`);
  // every cell, against it
  assert.deepEqual(r.cells.map((c) => c.id), SUITE.cells.map((c) => c.id), 'every cell ran');
  for (const c of r.cells) {
    assert.equal(c.error, null, `${c.id}: ${JSON.stringify(c.error)}`);
    assert.equal(c.equal, true, `${c.id}: ${JSON.stringify({ d: c.first_divergence, p: c.first_probe_difference, dims: c.dimensions })}`);
    assert.deepEqual(c.violations, [], `${c.id}: the clock did what the program says, on the baseline's build`); assert.equal(c.pass, true);
    assert.ok(c.identities.length >= 1 && c.identities.every((i) => i.source_tree_sha256 === r.identity.source_tree_sha256), `${c.id}: the same source tree`);
    assert.deepEqual([c.ticks.dropped, c.ticks.recorded, c.ticks.game_tick_matches], [0, 1210, true], `${c.id}: no tick dropped, the game's tick is the scheduler's`);
    assert.ok(typeof c.speed.effective === 'number' || typeof c.speed.stepped_ticks_per_s === 'number', `${c.id}: a measured speed`);
    if (c.runtime !== 'web') assert.ok(c.process.measured && c.process.cpu_ms > 0 && c.process.peak_rss_mb > 0, `${c.id}: CPU and memory measured`);
    else assert.equal(c.process.measured, false, 'the Web runs in the browser: said, not invented');
  }
  const by = Object.fromEntries(r.cells.map((c) => [c.id, c]));
  // the speeds asked for are measured, not assumed
  assert.ok(by['h-20x'].speed.effective >= 19, `20x headless measured ${by['h-20x'].speed.effective}`);
  assert.ok(by['h-overload'].speed.effective < 19, `the overload is measured as a slowdown (${by['h-overload'].speed.effective}x), not hidden`);
  // review M-1: the program happened, read from the clock — each speed, a change while running, a pause on a running clock
  const tr = by['h-transitions'];
  for (const sg of tr.segments.filter((x) => x.mode === 'engine-fixed-step' && !x.live && x.ticks > 0)) assert.equal(sg.clock_speed, String(sg.speed), `segment ${sg.from}-${sg.to}`);
  const live = tr.program.find((x) => x.live); assert.ok(live.live.ran_ticks > 0 && live.ticks_during_pause === 0, `the live phase ran, then the pause held: ${JSON.stringify(live)}`);
  for (const sp of ['1', '20', '10']) assert.ok(tr.speed.changes.includes(sp), `${sp} in ${tr.speed.changes}`);
  assert.equal(tr.speed.changes.at(-1), 'step', `the last phase is stepped (delta N-5): ${tr.speed.changes}`);
  const fps = by['r-20x-fps'].segments; assert.ok(fps.find((x) => x.from === 0).frames_per_tick >= 0.9 && fps.find((x) => x.from === 600).frames_per_tick <= 0.2, `the draw rate changes took effect: ${JSON.stringify(fps.map((x) => [x.from, x.frames_per_tick]))}`);
  // review M-2: one slow core is slower, measured, and still equal
  assert.ok(by['h-lowcpu'].speed.effective < 19 && by['h-lowcpu'].cpu_limit.competitor.pid > 0, `low CPU measured ${by['h-lowcpu'].speed.effective}x with a competitor`);
  assert.ok(by['h-overload'].excluded_inputs.length === 2 && by['h-overload'].excluded_inputs.every((e) => e.rule === 'load'), 'the load control is named and left out of the compared input log');
  assert.match(by['h-lowcpu'].cpu_limit.pinned_to, /^\d+$/, `pinned to one core: ${JSON.stringify(by['h-lowcpu'].cpu_limit)}`);
  assert.ok(by['h-20x'].speed.effective_including_holds < by['h-20x'].speed.effective, 'the figure with the level-load hold counted in is reported too');
  assert.ok(by['w-20x'].speed.effective < 19, `the Web at 20x is frame-bound, measured ${by['w-20x'].speed.effective}x`);
  // the slow visual phase inside a fast run: 10 frames of consecutive ticks at 1x, its cost reported
  const cap = by['r-visual'].captures[0]; assert.deepEqual([cap.frames, cap.ticks_consecutive, cap.distinct_pictures], [10, true, 10], JSON.stringify(cap)); assert.ok(cap.bytes > 0 && cap.ms > 0);
  // a save at 20x resumed in another runtime at 10x, two processes
  assert.equal(by['h-save-resume'].process.sessions, 2); assert.equal(by['h-save-resume'].program[0].resumed_in, 'native-rendered');
  assert.ok(by['r-20x'].process.processes.length >= 2, `a rendered session is measured as its whole process tree: ${JSON.stringify(by['r-20x'].process)}`);
  // the faults: each diverges where it should and is attributed to its dimension
  for (const f of r.faults) assert.ok(f.caught, `${f.id}: ${JSON.stringify(f)}`);
  assert.deepEqual(r.faults.map((f) => f.id).sort(), ['faulty-rng', 'faulty-timer', 'skipped-tick']);
  assert.equal(r.faults.find((f) => f.id === 'skipped-tick').cells[0].first_divergence.tick, 500, 'the skipped tick is found at its tick');
  // the release claims
  for (const c of r.release.filter((x) => x.advertised)) assert.equal(c.verdict, 'pass', `${c.capability}: ${c.why.join('; ')}`);
  const web = r.release.find((x) => x.capability === '20x on the Web'); assert.equal(web.verdict, 'limitation'); assert.match(web.why.join(' '), /measured [0-9.]+x, below 19x/);
  for (const c of r.release.filter((x) => !x.advertised)) assert.ok(['limitation', 'met (not advertised)'].includes(c.verdict) && c.limitation, `${c.capability}: a limitation says why`);
  assert.deepEqual(r.why, []); assert.equal(r.pass, true);
  // the route's own checks held; what was tested is named; a run of uncommitted code is reported, never release-eligible (M-4, L-5)
  assert.ok(r.baseline.route_checks.length === 4 && r.baseline.route_checks.every((c) => c.ok), JSON.stringify(r.baseline.route_checks));
  assert.match(r.identity.commit, /^[0-9a-f]{40}$/); assert.equal(typeof r.identity.dirty, 'boolean');
  for (const d of ['gamo-studio/sdk', 'gamo-studio/src', 'gamo-studio/bin']) assert.ok(r.identity.dirty_checked.includes(d), `the dirty check covers ${d} (delta N-3): ${r.identity.dirty_checked}`);
  assert.equal(r.release_eligible, r.pass && r.identity.dirty === false && r.identity.conformance === 'verified'); assert.ok(['verified', 'stale'].includes(r.identity.conformance));
  // the report: reproducible inputs (suite and route hashes), the host before and after, every measurement
  assert.match(rep.suite_sha256, /^[0-9a-f]{64}$/); assert.match(rep.route.sha256, /^[0-9a-f]{64}$/);
  assert.ok(rep.host.before.cores > 0 && rep.host.before.cpu_model && Array.isArray(rep.host.after.load));
  assert.ok(rep.cells.every((c) => Array.isArray(c.segments) && c.segments.every((s) => typeof s.wall_ms === 'number' && typeof s.ticks === 'number')));
  assert.equal(ok(await g.invoke('timescale.report', { project: REF, suite: 'reference-matrix' })).reports[0].run, r.run);
});
