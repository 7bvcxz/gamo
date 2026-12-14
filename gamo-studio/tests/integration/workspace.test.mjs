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
import { createRun, realUserDirs, changedSince } from '../../src/workspace/home.mjs';
import { importProject, editorLoad, runHeadless, exportWeb } from '../../src/runtime/godot.mjs';
import { serveDir, openPage, distinctColours } from '../../src/runtime/web.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../../src/core/paths.mjs';
import { makeSessionCopy, buildIdentity } from '../../src/workspace/sessioncopy.mjs';
import { engineIdentity } from '../../src/workspace/engine.mjs';

const home = tmp('gs-int-home-');
const SANDBOX = path.join(STUDIO_ROOT, 'reference', 'sandbox');

test('doctor: every check passes on this machine', async () => {
  const d = await doctor();
  assert.equal(d.status, 'pass', JSON.stringify(d.checks.filter((c) => c.status !== 'pass')));
});

test('discovery: the real repository satisfies every invariant, and the sandbox is a Studio project', async () => {
  const inv = discover(REPO_ROOT);
  const bad = (await checkInvariants(REPO_ROOT, inv)).filter((c) => !c.ok);
  assert.deepEqual(bad, []);
  assert.equal(inv.projects.find((p) => p.path === 'gamo-studio/reference/sandbox')?.kind, 'studio');
  assert.equal(inv.projects.filter((p) => p.kind === 'game').length, 10);
});

test('reference sandbox: clean import, editor load, headless run, Web export and browser smoke, all isolated', async (t) => {
  const projects = discover(REPO_ROOT).projects;
  const realDirs = realUserDirs(projects);
  const since = Date.now() - 1;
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
  assert.ok(e.ok, JSON.stringify(e));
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
  assert.deepEqual(changedSince(realDirs, since), [], 'a real user folder changed during the test');
  // positive proof the redirect was in effect: Godot created the project's user folder in the private home
  assert.ok(fs.existsSync(path.join(run.env.data, 'godot', 'app_userdata', 'GAMO Studio Reference Sandbox')), 'the private data home was not used');
});
