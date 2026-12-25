// Step 03 acceptance on this machine: doctor passes; the reference sandbox imports, loads, runs
// headless and exports to Web from a clean state inside an isolated run; the Web build starts and
// draws in a browser; no real user folder changes; the repository's discovery is unaffected.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { doctor } from '../../src/workspace/doctor.mjs';
import { discover } from '../../src/workspace/discover.mjs';
import { checkInvariants } from '../../src/workspace/invariants.mjs';
import { createRun, realUserDirs, watchRealDirs, watchChanges, attributeChanges } from '../../src/workspace/home.mjs';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { importProject, editorLoad, runHeadless, exportWeb } from '../../src/runtime/godot.mjs';
import { serveDir, openPage, distinctColours } from '../../src/runtime/web.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../../src/core/paths.mjs';
import { makeSessionCopy, buildIdentity } from '../../src/workspace/sessioncopy.mjs';
import { engineIdentity } from '../../src/workspace/engine.mjs';

const home = tmp('gs-int-home-');
const SANDBOX = path.join(STUDIO_ROOT, 'reference', 'sandbox');

test('doctor: every check passes on this machine (a warning about the host is reported, not failed — F-L4)', async (t) => {
  const d = await doctor();
  const notPass = d.checks.filter((c) => c.status !== 'pass');
  for (const c of notPass) t.diagnostic(`${c.status}: ${c.id} ${JSON.stringify(c.detail)}`);
  // little memory, or a Studio home that a person made and others may read, is the host's state: said, with what to do (Step 28 regression QA round 5)
  const HOST = ['memory available', 'studio home closed to others'];
  assert.deepEqual(notPass.filter((c) => !(HOST.includes(c.id) && c.status === 'warn')).map((c) => c.id), []);
});

test('NEGATIVE (F-M1): doctor fails the browser check when Playwright would look in an empty cache', () => {
  const empty = tmp('gs-empty-cache-');
  const env = { ...process.env, XDG_CACHE_HOME: empty }; delete env.PLAYWRIGHT_BROWSERS_PATH;
  const r = spawnSync(process.execPath, [path.join(STUDIO_ROOT, 'bin', 'gstudio'), 'doctor'], { encoding: 'utf8', env });
  const out = JSON.parse(r.stdout); const checks = out.ok ? out.result.checks : out.error.details.checks;
  const b = checks.find((c) => c.id === 'playwright browsers');
  assert.equal(b.status, 'fail', JSON.stringify(b)); assert.equal(r.status, 1, 'doctor exits 1 (E_CHECK_FAILED)');
  assert.equal(b.detail.error, undefined, 'it fails because the browser is missing, not because the check broke');
  assert.equal(b.detail.chromium_exists, false); assert.ok(b.detail.chromium.startsWith(empty), b.detail.chromium);
});

test('discovery: the real repository satisfies every invariant, and the sandbox is a Studio project', async () => {
  const inv = discover(REPO_ROOT);
  const bad = (await checkInvariants(REPO_ROOT, inv)).filter((c) => !c.ok);
  assert.deepEqual(bad, []);
  assert.equal(inv.projects.find((p) => p.path === 'gamo-studio/reference/sandbox')?.kind, 'studio');
  assert.equal(inv.projects.filter((p) => p.kind === 'game').length, 10);
});

test('reference sandbox: clean import, editor load, headless run, Web export (reproducible) and browser smoke, all isolated', async (t) => {
  const projects = discover(REPO_ROOT).projects;
  const watch = watchRealDirs(realUserDirs(projects));
  // the person's own folder of the sandbox, if there is one (the final audit's first finding made one on this machine): it is as it was when this is over
  const own = path.join(os.homedir(), '.local', 'share', 'godot', 'app_userdata', 'GAMO Studio Reference Sandbox');
  const seen = (d) => (fs.existsSync(d) ? [d, ...fs.readdirSync(d, { recursive: true }).sort().map((f) => path.join(d, f))].map((f) => { const st = fs.statSync(f); return `${f} ${st.size} ${st.mtimeMs}`; }) : null); const ownBefore = seen(own);
  // work on a copy so the import cache never lands in the repository
  const run = createRun({ home, kind: 'test' });
  // a session copy from the current commit plus uncommitted changes (ADAPTER_CONTRACT §8), re-imported from scratch
  const copy = path.join(run.dir, 'sandbox');
  const sc = makeSessionCopy({ repo: REPO_ROOT, gamePath: path.relative(REPO_ROOT, SANDBOX), dest: copy, includeDirty: true });
  const ident = buildIdentity({ copy: sc, engine: engineIdentity() });
  assert.match(ident.identity_sha256, /^[0-9a-f]{64}$/); assert.equal(sc.import_cache.policy, 'reimport');
  for (const step of [importProject, editorLoad]) { const r = await step(run, copy); assert.ok(r.ok, JSON.stringify(r)); }
  const h = await runHeadless(run, copy, { frames: 120 });
  assert.ok(h.ok, JSON.stringify(h));
  const out = path.join(run.artifacts, 'web');
  const e = await exportWeb(run, copy, out);
  assert.ok(e.ok, JSON.stringify(e)); assert.equal(e.leaks, 0);
  // F-L6: the export is reproducible (nodes carry unique_id): a SECOND session copy, imported from
  // scratch, exports the same pack (re-exporting one copy would reuse its cache and prove nothing)
  const copy2 = path.join(run.dir, 'sandbox2');
  makeSessionCopy({ repo: REPO_ROOT, gamePath: path.relative(REPO_ROOT, SANDBOX), dest: copy2, includeDirty: true });
  assert.ok((await importProject(run, copy2)).ok);
  const e2 = await exportWeb(run, copy2, path.join(run.artifacts, 'web2'));
  const sha = (f) => crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
  assert.equal(sha(e2.pck), sha(e.pck), 'two exports of the same copy differ');
  const srv = await serveDir(out);
  const pg = await openPage(srv.url + 'index.html');
  try {
    await pg.page.waitForFunction(() => document.querySelector('canvas') !== null, null, { timeout: 30000 });
    const deadline = Date.now() + 30000; let colours = 0;
    while (Date.now() < deadline && (pg.record.engine === null || colours <= 8)) { await new Promise((r) => setTimeout(r, 500)); if (pg.record.engine) colours = await distinctColours(pg.page, await pg.page.screenshot()); }
    await pg.page.waitForTimeout(1500);
    const shot = await pg.page.screenshot({ path: path.join(run.artifacts, 'sandbox_web.png') });
    colours = await distinctColours(pg.page, shot);
    assert.equal(pg.record.engine, '4.7.stable.official.5b4e0cb0f');
    assert.ok(colours > 8, `page is flat (${colours} colours)`);
    assert.deepEqual(pg.record.console_errors, []); assert.deepEqual(pg.record.page_errors, []); assert.deepEqual(pg.record.external, []);
    t.diagnostic(`export ${e.pck_bytes} B pack, ${colours} colours, run ${run.id}, identity ${ident.identity_sha256.slice(0, 12)}, source ${sc.source.commit.slice(0, 8)}${sc.source.dirty?.patch_sha256 || sc.source.dirty?.untracked.length ? ' + dirty' : ''}`);
  } finally { await pg.close(); await srv.close(); }
  // ADR-0008 / ADAPTER_CONTRACT §7: fail for the project's OWN real folders (any path under its name,
  // or a deleted shared root); changes attributed to other games or to unattributed shared Godot files
  // may come from other sessions on this host and are reported, not failed (review F-L4)
  const changed = attributeChanges(watchChanges(watch), projects);
  for (const c of changed) t.diagnostic(`real-folder change (${c.project ?? 'unattributed'}): ${c.path}`);
  assert.deepEqual(changed.filter((c) => c.project === 'gamo-studio-reference-sandbox' || (!c.project && !fs.existsSync(c.path))), [], 'the sandbox touched a real user folder');
  assert.deepEqual(seen(own), ownBefore, 'the sandbox neither makes a real user folder nor touches the one there is');
  // positive proof the redirect was in effect: Godot created the project's user folder in the private home
  assert.ok(fs.existsSync(path.join(run.env.data, 'godot', 'app_userdata', 'GAMO Studio Reference Sandbox')), 'the private data home was not used');
  // the editor writes its settings into the CONFIG home: positive proof that this redirect held too (Step 03 delta N-1)
  assert.ok(fs.readdirSync(path.join(run.env.config, 'godot')).some((f) => f.startsWith('editor_settings')), 'the private config home was not used');
});
