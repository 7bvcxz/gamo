// Step 21 unit tests: the QA gate core (src/core/qa.mjs) — manifests, coverage, selection by risk, quarantine, the
// gate's statuses kept apart, performance summaries/budgets/baselines, the audio analysis on synthetic recordings,
// content invariants, defect transitions and run comparison. Run: node --test tests/unit/qa21.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { suiteProblems, requirementsProblems, quarantineProblems, quarantineState, coverage, globMatch, selectChecks, gateOf, statusOfError, GATE_ERROR,
  percentile, perfSummary, perfVerdict, perfCompare, sameHost, readWav, toneLevel, audioAnalyze, contentInvariants, defectUpdateProblems, compareReports } from '../../src/core/qa.mjs';
import { EXIT_CODES } from '../../src/core/errors.mjs';

const check = (id, extra = {}) => ({ id, type: 'content', title: `check ${id}`, requirements: ['REQ-A'], always: true, with: { validate: true }, ...extra });
const suite = (checks, extra = {}) => ({ format: 'gamo-qa-suite', format_version: 1, id: 'functional', kind: 'functional', title: 'a suite', checks, ...extra });

test('T-QA-MANIFEST: a suite is checked against its schema and meaning — unique checks, known requirements, a way to be selected; requirements and quarantine files too', () => {
  assert.deepEqual(suiteProblems(suite([check('a')]), { requirements: new Set(['REQ-A']) }), []);
  assert.ok(suiteProblems(suite([check('a'), check('a')])).some((p) => p.code === 'duplicate_check'));
  assert.ok(suiteProblems(suite([check('a')]), { requirements: new Set(['REQ-B']) }).some((p) => p.code === 'unknown_requirement'));
  assert.ok(suiteProblems(suite([{ ...check('a'), always: false }])).some((p) => p.code === 'never_selected'), 'a check no change could select');
  assert.ok(suiteProblems(suite([{ ...check('a'), type: 'perf', with: { scenario: 'x' } }])).some((p) => p.code === 'schema'), 'a perf check needs ticks and budgets');
  assert.ok(suiteProblems(suite([check('a')], { kind: 'vibes' })).some((p) => p.code === 'schema'), 'ten kinds only');
  assert.ok(suiteProblems(suite([{ ...check('a'), type: 'godot-script', with: { script: '/etc/passwd' } }])).some((p) => p.code === 'schema'), 'a script is a res:// .gd path');
  assert.deepEqual(requirementsProblems({ format: 'gamo-qa-requirements', format_version: 1, requirements: [{ id: 'REQ-A', text: 'the game does the thing' }] }), []);
  assert.deepEqual(requirementsProblems({ format: 'gamo-qa-requirements', format_version: 1, requirements: [{ id: 'REQ-A', text: 'the thing' }, { id: 'REQ-A', text: 'the game does the thing' }] }).map((p) => p.code).sort(), ['duplicate_requirement', 'schema']);
  const q = (e) => ({ format: 'gamo-qa-quarantine', format_version: 1, entries: [e] });
  const good = { check: 'functional/a', owner: 'td', reason: 'flaky under load; see defect', since: '2026-12-16', expires: '2026-12-30' };
  const now = new Date('2026-12-16T12:00:00Z');
  assert.deepEqual(quarantineProblems(q(good), { checks: new Set(['functional/a']), now }), []);
  assert.deepEqual(quarantineProblems(q({ ...good, owner: '' }), { now }).map((p) => p.code), ['no_owner'], 'an owner');
  assert.deepEqual(quarantineProblems(q({ ...good, expires: undefined }), { now }).map((p) => p.code), ['no_expiry'], 'an expiry');
  assert.deepEqual(quarantineProblems(q({ ...good, expires: '2027-03-01' }), { now }).map((p) => p.code), ['expiry_too_far'], 'at most 30 days');
  assert.deepEqual(quarantineProblems(q(good), { checks: new Set(['functional/b']), now }).map((p) => p.code), ['unknown_check']);
  // a start in the future stretches the exemption (review F4): refused, and not in force before it starts
  assert.deepEqual(quarantineProblems(q({ ...good, since: '2029-01-01', expires: '2029-01-31' }), { now }).map((p) => p.code), ['future_start']);
  assert.deepEqual(quarantineProblems(q({ ...good, since: '2026-11-01', expires: '2026-11-30' }), { now }), [], 'an old entry is a valid record (it has simply expired)');
  assert.equal(quarantineState(q({ ...good, since: '2029-01-01', expires: '2029-01-31' }), 'functional/a', now).active, false, 'not in force before its start');
  assert.deepEqual(quarantineState(q(good), 'functional/a', new Date('2026-12-30T23:00:00Z')).active, true, 'in force through its last day');
  assert.deepEqual(quarantineState(q(good), 'functional/a', new Date('2026-12-31T00:00:01Z')).expired, true);
});

test('T-QA-COVERAGE-SELECT: every requirement maps to its checks and an uncovered one is named; a change selects checks by paths, kinds and risk, each with why; no change selects the whole gate', () => {
  const reqs = [{ id: 'REQ-A', text: 'a' }, { id: 'REQ-B', text: 'b' }];
  const s = [suite([check('a'), { ...check('b'), always: false, paths: ['scripts/**'], kinds: ['audio'], risk: 'high' }])];
  const c = coverage(reqs, s); assert.deepEqual([c.covered, c.total, c.uncovered], [1, 2, ['REQ-B']]); assert.deepEqual(c.requirements[0].checks, ['functional/a', 'functional/b']);
  assert.ok(globMatch('scripts/**', 'scripts/a/b.gd') && globMatch('**/*.md', 'x/y.md') && !globMatch('scripts/*', 'scripts/a/b.gd') && globMatch('assets/*.png', 'assets/beacon.png'));
  const by = (change) => Object.fromEntries(selectChecks(s, change).map((x) => [x.key, x.selected]));
  assert.deepEqual(by(null), { 'functional/a': true, 'functional/b': true });
  assert.deepEqual(by({ paths: ['data/content.json'], kinds: ['data'], risk: 'low' }), { 'functional/a': true, 'functional/b': false });
  assert.deepEqual(by({ paths: ['scripts/player.gd'] }), { 'functional/a': true, 'functional/b': true });
  assert.deepEqual(by({ kinds: ['audio'] })['functional/b'], true); assert.deepEqual(by({ risk: 'high' })['functional/b'], true); assert.deepEqual(by({ risk: 'medium' })['functional/b'], false);
  assert.ok(selectChecks(s, { paths: ['x'] }).every((x) => x.why.length > 0));
});

test('T-QA-GATE: passed, failed, blocked, not-run and unsupported are counted apart and never merged; the worst decides; optional and unselected checks never decide; an active quarantine lists a failure without deciding, an expired one decides; each status has its own exit code', () => {
  const r = (key, status, extra = {}) => ({ key, status, required: true, selected: true, quarantine: null, ...extra });
  const g = gateOf([r('a', 'passed'), r('b', 'failed'), r('c', 'blocked'), r('d', 'unsupported'), r('e', 'not-run'), r('f', 'passed', { selected: false })]);
  assert.deepEqual(g.counts, { passed: 1, failed: 1, blocked: 1, 'not-run': 1, unsupported: 1 }); assert.equal(g.not_selected, 1); assert.equal(g.status, 'failed');
  assert.equal(gateOf([r('a', 'passed'), r('c', 'blocked'), r('d', 'unsupported')]).status, 'blocked');
  assert.equal(gateOf([r('a', 'passed'), r('d', 'unsupported'), r('e', 'not-run')]).status, 'unsupported');
  assert.equal(gateOf([r('a', 'passed'), r('e', 'not-run')]).status, 'not-run');
  assert.equal(gateOf([r('a', 'passed'), r('b', 'failed', { required: false })]).status, 'passed', 'an optional check is reported, not deciding');
  assert.equal(gateOf([r('f', 'passed', { selected: false })]).status, 'not-run', 'nothing selected is not a pass');
  const active = { owner: 'td', expires: '2026-12-30', active: true, expired: false }; const expired = { owner: 'td', expires: '2026-12-01', active: false, expired: true };
  const q = gateOf([r('a', 'passed'), r('b', 'failed', { quarantine: active })]); assert.deepEqual([q.status, q.quarantined.map((x) => x.key)], ['passed', ['b']]);
  const x = gateOf([r('a', 'passed'), r('b', 'failed', { quarantine: expired })]); assert.equal(x.status, 'failed'); assert.ok(x.why.some((w) => /expired/.test(w)));
  const codes = Object.values(GATE_ERROR).map((c) => EXIT_CODES[c]); assert.equal(new Set(codes).size, 4, `one exit code per status: ${codes}`); assert.ok(!codes.includes(0));
  assert.deepEqual(['E_UNSUPPORTED', 'E_CHECK_FAILED', 'E_RUNTIME', 'E_TIMEOUT', 'E_SESSION'].map(statusOfError), ['unsupported', 'failed', 'blocked', 'blocked', 'blocked']);
});

test('T-QA-PERF: frame percentiles, FPS, counters, CPU and memory from a recording; each budget ok, exceeded or unmeasured; a baseline of the same host flags a regression beyond tolerance, another host is not comparable', () => {
  const frame_us = [5000, ...Array.from({ length: 98 }, () => 16667), 50000];   // the first frame began before the recording
  const rec = { frame_us, counters_columns: ['frame', 'tick', 'process_us', 'physics_us', 'nodes', 'objects', 'draw_calls', 'drawn_objects', 'primitives', 'texture_bytes', 'video_bytes', 'static_bytes'],
    counters: [[30, 30, 2000, 500, 50, 1500, 12, 20, 400, 4194304, 8388608, 31457280], [60, 60, 3000, 600, 52, 1510, 14, 22, 420, 4194304, 8388608, 31457280]], wall_us: 1700000 };
  const s = perfSummary(rec, { cpuMs: 850, wallMs: 1700, rssPeakMb: 210, startupMs: 900 });
  assert.equal(s.frames, 99); assert.equal(s.frame_ms_p50, 16.67); assert.equal(s.frame_ms_max, 50); assert.equal(s.fps_p50, 60);
  assert.deepEqual([s.nodes_max, s.draw_calls_p95, s.texture_mb, s.cpu_cores], [52, 14, 4, 0.5]);
  assert.equal(percentile([1, 2, 3, 4], 50), 2); assert.equal(percentile([], 50), null);
  assert.equal(perfVerdict({ frame_ms_p95: null }, { frame_ms_p95: 20 }).measured, 0, 'nothing measured is said (review F5)');
  assert.deepEqual(perfVerdict(s, { fps_p5_min: 61 }).rows.map((x) => [x.metric, x.ok]), [['fps_p5', false]], 'the 5th-percentile frame rate has its own budget');
  const v = perfVerdict(s, { frame_ms_p95: 20, fps_p50_min: 55, nodes_max: 40, rss_mb_max: 300, soak_rss_growth_mb_max: 10 });
  assert.deepEqual(v.rows.map((x) => [x.budget, x.ok]), [['frame_ms_p95', true], ['fps_p50_min', true], ['nodes_max', false], ['rss_mb_max', true], ['soak_rss_growth_mb_max', null]]); assert.equal(v.ok, false);
  const worse = { ...s, frame_ms_p95: s.frame_ms_p95 * 1.6 };
  assert.deepEqual(perfCompare(s, worse, { frame_ms_p95: 0.5 }).regressions, ['frame_ms_p95']);
  assert.deepEqual(perfCompare(s, { ...s, frame_ms_p95: s.frame_ms_p95 * 1.4 }, { frame_ms_p95: 0.5 }).regressions, [], 'within tolerance');
  assert.deepEqual(perfCompare(s, { ...s, fps_p50: 30 }).regressions, ['fps_p50'], 'fewer frames per second is worse');
  assert.equal(perfCompare(s, worse, {}, { comparable: false, why: 'another host' }).comparable, false);
  assert.ok(sameHost({ host: 'k', cpu: 'c', cores: 16, engine: '4.7', runtime: 'r', rendering_driver: 'opengl3' }, { host: 'k', cpu: 'c', cores: 16, engine: '4.7', runtime: 'r', rendering_driver: 'opengl3', mem_gb: 64 }));
  assert.ok(!sameHost({ host: 'k', cores: 16 }, { host: 'k', cores: 8 }));
});

/** A 16-bit mono WAV: silence, a quiet 220 Hz bed, and 60 ms 880 Hz beeps at the given times. */
function wav({ seconds = 3, rate = 22050, beeps = [], amp = 0.24, bed = 0.06, clip = 0 }) {
  const n = Math.round(seconds * rate); const data = Buffer.alloc(n * 2);
  for (let i = 0; i < n; i++) {
    const t = i / rate; let v = bed * Math.sin(2 * Math.PI * 220 * t);
    for (const b of beeps) if (t >= b && t < b + 0.06) v += amp * Math.sin(2 * Math.PI * 880 * (t - b));
    data.writeInt16LE(Math.max(-32768, Math.min(32767, Math.round(v * 32768))), i * 2);
  }
  for (let i = 0; i < clip; i++) data.writeInt16LE(32767, (100 + i) * 2);
  const h = Buffer.alloc(44); h.write('RIFF', 0); h.writeUInt32LE(36 + data.length, 4); h.write('WAVE', 8); h.write('fmt ', 12); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22);
  h.writeUInt32LE(rate, 24); h.writeUInt32LE(rate * 2, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34); h.write('data', 36); h.writeUInt32LE(data.length, 40);
  return readWav(Buffer.concat([h, data]));
}
const SOUNDS = { coin: { trigger: 'coin', hz: 880, seconds: 0.06 } };
const ev = (ticks, extra = []) => [...ticks.flatMap((t) => [{ tick: t, kind: 'coin' }, { tick: t, kind: 'sfx', data: { sound: 'coin' } }]), ...extra];

test('T-QA-AUDIO: on synthetic recordings — sounds found at their ticks with the latency taken out; a late sound, a missing sound, a sound without its trigger, too many voices and clipping each fail their own check; subjective quality is not claimed', () => {
  const base = { events: ev([60, 120]), sounds: SOUNDS, startTick: 0, tickHz: 60, maxPolyphony: 4, onsetToleranceMs: 30 };
  assert.ok(toneLevel(wav({ beeps: [1] }).samples, 22050, 880, 22050, 220) > 0.2 && toneLevel(wav({ beeps: [] }).samples, 22050, 880, 22050, 220) < 0.01, 'the tone is told from the 220 Hz bed');
  const good = audioAnalyze({ ...base, wav: wav({ beeps: [1.04, 2.04] }) });   // 40 ms of output latency on both
  assert.equal(good.ok, true, JSON.stringify(good.checks)); assert.ok(Math.abs(good.latency_ms - 40) < 6, `latency ${good.latency_ms}`); assert.equal(good.subjective.status, 'not-run');
  const by = (a) => Object.fromEntries(a.checks.map((c) => [c.id, c.ok]));
  assert.equal(by(audioAnalyze({ ...base, wav: wav({ beeps: [1.04, 2.24] }) })).onset_timing, false, 'one sound 200 ms later than the other');
  assert.equal(by(audioAnalyze({ ...base, wav: wav({ beeps: [1.04] }) })).available, false, 'a sound that never played');
  assert.equal(by(audioAnalyze({ ...base, wav: wav({ beeps: [1.04, 2.04] }), events: [...ev([60]), { tick: 120, kind: 'sfx', data: { sound: 'coin' } }] })).pairing, false, 'a sound with no trigger');
  assert.equal(by(audioAnalyze({ ...base, wav: wav({ beeps: [1.04, 2.04] }), events: [...ev([60, 120]), { tick: 150, kind: 'coin' }] })).pairing, false, 'a trigger with no sound');
  assert.equal(by(audioAnalyze({ ...base, wav: wav({ beeps: [1.04, 2.04] }), maxPolyphony: 1, events: ev([60, 61, 120]) })).polyphony, false, 'two at once, one voice');
  assert.equal(by(audioAnalyze({ ...base, wav: wav({ beeps: [1.04, 2.04], clip: 3 }) })).clipping, false, 'full-scale samples');
  assert.equal(by(audioAnalyze({ ...base, wav: wav({ beeps: [1.04, 2.04], amp: 0.01 }) })).available, false, 'too quiet to be heard');
  const shared = audioAnalyze({ ...base, wav: wav({ beeps: [1.2, 2.2] }), maxLatencyMs: 100 }); assert.equal(by(shared).onset_timing, true, 'a shared delay is invisible to the spread'); assert.equal(by(shared).onset_window, false, 'but not to the window');
  assert.equal(by(audioAnalyze({ ...base, wav: wav({ beeps: [1.04, 2.04] }), maxLatencyMs: 100 })).onset_window, true);
  // measured tick times (a hold of 1.5 s after tick 90): the second sound is expected where the frames say, not where the rate implies
  const held = audioAnalyze({ ...base, wav: wav({ seconds: 5, beeps: [1.04, 3.54] }), wallOf: (t) => (t <= 90 ? (t / 60) * 1000 : (t / 60) * 1000 + 1500) });
  assert.equal(held.ok, true, JSON.stringify(held.checks));
  assert.equal(by(audioAnalyze({ ...base, wav: wav({ seconds: 5, beeps: [1.04, 3.54] }) })).available, false, 'without the measured times the held sound is not found where the rate says');
});

test('T-QA-INVARIANTS: balance rules over the data — get, count, sum, add, each; a broken rule names where; a missing value fails rather than being skipped', () => {
  const doc = { player: { wallet_max: 9 }, items: [{ value: 1 }], levels: [{ coins: [{}, {}, {}], exit: { price_coins: 3 } }, { coins: [{}, {}], exit: { price_coins: 5 } }] };
  const inv = [
    { id: 'l1', left: { get: 'levels.0.exit.price_coins' }, op: '<=', right: { count: 'levels.0.coins' } },
    { id: 'l2', left: { get: 'levels.1.exit.price_coins' }, op: '<=', right: { add: [{ count: 'levels.0.coins' }, { count: 'levels.1.coins' }] } },
    { id: 'each', each: 'levels', left: { get: 'exit.price_coins' }, op: '>=', right: { value: 1 } },
    { id: 'sum', left: { sum: 'items', of: 'value' }, op: '==', right: { value: 1 } },
  ];
  assert.deepEqual(contentInvariants(doc, inv).map((r) => r.ok), [true, true, true, true]);
  const bad = { ...doc, levels: [{ ...doc.levels[0], exit: { price_coins: 4 } }, doc.levels[1]] };
  const r = contentInvariants(bad, inv); assert.deepEqual(r.map((x) => x.ok), [false, true, true, true]); assert.match(r[0].failures[0].detail, /4 <= 3/);
  const each = contentInvariants({ levels: [{ exit: { price_coins: 0 } }] }, [inv[2]])[0]; assert.equal(each.failures[0].at, 'levels.0');
  assert.equal(contentInvariants(doc, [{ id: 'm', left: { get: 'nowhere.x' }, op: '>=', right: { value: 1 } }])[0].ok, false, 'a missing value fails');
  assert.equal(contentInvariants({ levels: [] }, [inv[2]])[0].ok, false, 'each over an empty array fails (review F11)');
  assert.equal(contentInvariants({ levels: [] }, [{ ...inv[2], allow_empty: true }])[0].ok, true);
});

test('T-QA-DEFECT: a defect moves only as the lifecycle allows — a root cause for a diagnosis or a fix, a fix commit, and verification only with a regression check that failed on the defect\'s build and passed on another, by someone who did not fix it', () => {
  const builder = { kind: 'agent', id: 'builder' }; const qa = { kind: 'agent', id: 'qa' };
  const d = { status: 'open', found: { build: { commit: 'aaaaaaa' } }, history: [{ status: 'open', by: qa }] };
  const runs = { 'qa-bad': { build: { commit: 'aaaaaaa' }, results: [{ key: 'functional/x', status: 'failed' }] }, 'qa-good': { build: { commit: 'bbbbbbb' }, results: [{ key: 'functional/x', status: 'passed' }] },
    'qa-same': { build: { commit: 'aaaaaaa' }, results: [{ key: 'functional/x', status: 'passed' }] }, 'qa-other': { build: { commit: 'ccccccc' }, results: [{ key: 'functional/x', status: 'failed' }] } };
  const env = { runOf: (r) => runs[r] ?? null, checkExists: (k) => k === 'functional/x' };
  const codes = (def, up) => defectUpdateProblems(def, up, env).map((p) => p.code);
  assert.deepEqual(codes(d, { status: 'verified', by: qa }), ['transition', 'no_regression']);
  assert.deepEqual(codes(d, { status: 'fixed', by: builder, fix_commit: 'bbbbbbb' }), ['no_root_cause']);
  assert.deepEqual(codes(d, { status: 'fixed', by: builder, root_cause: 'the cooldown counted two per tick' }), ['no_fix_commit']);
  assert.deepEqual(codes(d, { status: 'fixed', by: builder, root_cause: 'the cooldown counted two per tick', fix_commit: 'bbbbbbb' }), []);
  const fixed = { ...d, status: 'fixed', root_cause: 'the cooldown counted two per tick', history: [...d.history, { status: 'fixed', by: builder }] };
  const rg = (f, p, c = 'functional/x') => ({ status: 'verified', by: qa, regression: { check: c, failing_run: f, passing_run: p } });
  assert.deepEqual(codes(fixed, rg('qa-bad', 'qa-good')), []);
  assert.deepEqual(codes(fixed, rg('qa-good', 'qa-good')), ['regression_not_failing']);
  assert.deepEqual(codes(fixed, rg('qa-bad', 'qa-same')), ['regression_same_build'], 'nothing changed between the two runs');
  assert.deepEqual(codes(fixed, rg('qa-other', 'qa-good')), ['regression_wrong_build'], 'the failing run must be of the defect\'s build');
  assert.deepEqual(codes(fixed, rg('qa-bad', 'qa-good', 'functional/y')), ['no_regression']);
  assert.deepEqual(codes(fixed, { ...rg('qa-bad', 'qa-good'), by: builder }), ['self_verification']);
  // the regression is the defect's own check or covers its requirements; the passing run is clean and later (review F9)
  const found = { ...fixed, found: { ...fixed.found, check: 'functional/x', requirements: ['REQ-A'] } };
  const env2 = { ...env, checkExists: () => true, requirementsOf: (k) => (k === 'unit/y' ? ['REQ-A'] : []) };
  const codes2 = (def, up) => defectUpdateProblems(def, up, env2).map((p) => p.code);
  runs['qa-y-bad'] = { build: { commit: 'aaaaaaa' }, started: '2026-12-16T01:00:00Z', results: [{ key: 'unit/y', status: 'failed' }, { key: 'unit/z', status: 'failed' }] };
  runs['qa-y-good'] = { build: { commit: 'bbbbbbb', release_eligible: true }, started: '2026-12-16T02:00:00Z', results: [{ key: 'unit/y', status: 'passed' }, { key: 'unit/z', status: 'passed' }] };
  runs['qa-y-dirty'] = { build: { commit: 'bbbbbbb', release_eligible: false, dirty: ['scripts/x.gd'] }, started: '2026-12-16T02:00:00Z', results: [{ key: 'unit/y', status: 'passed' }] };
  runs['qa-y-old'] = { build: { commit: 'bbbbbbb', release_eligible: true }, started: '2026-12-15T02:00:00Z', results: [{ key: 'unit/y', status: 'passed' }] };
  assert.deepEqual(codes2(found, rg('qa-y-bad', 'qa-y-good', 'unit/y')), [], 'a check covering the defect\'s requirement');
  assert.deepEqual(codes2(found, rg('qa-y-bad', 'qa-y-good', 'unit/z')), ['regression_unrelated']);
  assert.deepEqual(codes2(found, rg('qa-y-bad', 'qa-y-dirty', 'unit/y')), ['regression_dirty']);
  assert.deepEqual(codes2(found, rg('qa-y-bad', 'qa-y-old', 'unit/y')), ['regression_older']);
  assert.deepEqual(codes({ ...d, status: 'verified' }, { status: 'fixed', by: builder, root_cause: 'x'.repeat(20), fix_commit: 'bbbbbbb' }), ['transition']);
  assert.deepEqual(codes(d, { status: 'rejected', by: qa }), ['no_reason']);
});

test('T-QA-COMPARE: two runs check by check — regressed, fixed, unchanged', () => {
  const a = { run: 'qa-1', build: { commit: 'a' }, gate: { status: 'failed' }, results: [{ key: 'x/a', status: 'passed' }, { key: 'x/b', status: 'failed' }, { key: 'x/c', status: 'passed' }] };
  const b = { run: 'qa-2', build: { commit: 'b' }, gate: { status: 'failed' }, results: [{ key: 'x/a', status: 'failed' }, { key: 'x/b', status: 'passed' }, { key: 'x/c', status: 'passed' }] };
  const c = compareReports(a, b); assert.deepEqual([c.regressed, c.fixed], [['x/a'], ['x/b']]); assert.equal(c.rows.find((r) => r.key === 'x/c').change, 'same');
});
