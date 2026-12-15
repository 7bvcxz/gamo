// Step 12 unit tests: the checkpoint store (src/core/snapshots.mjs) — checksum, atomic writes with one
// backup, recovery, migration, compatibility.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { tmp } from '../helpers/tmp.mjs';
import { makeDocument, writeSnapshot, readDocument, loadSnapshot, compatibility, listSnapshots, snapshotPath, MIGRATIONS } from '../../src/core/snapshots.mjs';
import { hashOf } from '../../src/core/canonical.mjs';

const header = { kind: 'qa_checkpoint', project: 'p', tick: '10', state_hash: 'h', rate: 60, build: { source_tree_sha256: 's', adapter_manifest_sha256: 'm', sdk_version: '0.2.0', adapter_version: '1' } };
const body = { tick: '10', game: { coins: 1, x: 12.345678901234567 }, runner: { pending_inputs: [], pressed: [], input_seq: 0, env_frames_left: 0 } };

test('T-SNAP-STORE: a written checkpoint reads back equal (floats exact); one byte changed is corrupt; truncated is not a snapshot; names and namespaces are checked', () => {
  const home = tmp('gs-snap-'); const f = snapshotPath(home, 'p', 'qa', 'a');
  writeSnapshot(f, makeDocument(header, body));
  assert.deepEqual(readDocument(f).doc.body, body);
  const text = fs.readFileSync(f, 'utf8'); fs.writeFileSync(f, text.replace('"coins":1', '"coins":2'));
  assert.throws(() => readDocument(f), (e) => e.code === 'E_CHECK_FAILED');
  fs.writeFileSync(f, text.slice(0, 50)); assert.throws(() => readDocument(f), (e) => e.code === 'E_SCHEMA');
  assert.throws(() => snapshotPath(home, 'p', 'qa', '../x'), (e) => e.code === 'E_SCHEMA');
  assert.throws(() => snapshotPath(home, 'p', 'Q A', 'x'), (e) => e.code === 'E_SCHEMA');
});

test('T-SNAP-STORE: overwrite keeps one backup and a damaged or missing file falls back to it (a crash between the two renames leaves only the backup); without overwrite an existing name is refused', () => {
  const home = tmp('gs-snap-'); const f = snapshotPath(home, 'p', 'qa', 'b');
  writeSnapshot(f, makeDocument(header, body));
  assert.throws(() => writeSnapshot(f, makeDocument(header, body)), (e) => e.code === 'E_REVISION');
  writeSnapshot(f, makeDocument({ ...header, tick: '20' }, { ...body, tick: '20' }), { overwrite: true });
  assert.equal(readDocument(`${f}.bak`).doc.header.tick, '10');
  fs.writeFileSync(f, '{"form');
  const r = loadSnapshot(f); assert.deepEqual([r.recovered_from, r.doc.header.tick, r.primary_error.code], ['backup', '10', 'E_SCHEMA']);
  fs.unlinkSync(f); assert.equal(loadSnapshot(f).recovered_from, 'backup', 'the file itself gone: the backup');
  assert.deepEqual(fs.readdirSync(path.dirname(f)).filter((x) => x.includes('.tmp-')), []);
  assert.deepEqual(listSnapshots(home, 'p', 'qa').map((x) => [x.name, x.status]), [['b', 'recovered_from_backup']]);
});

test('T-SNAP-MIGRATE: a format-0 document (no runner section) is migrated on read and says so; a newer format is refused', () => {
  const home = tmp('gs-snap-'); const f = snapshotPath(home, 'p', 'qa', 'old');
  const { runner, ...b0 } = body; const d0 = { format: 'gamo-studio-snapshot', format_version: 0, header, body: b0 };
  fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, JSON.stringify({ ...d0, checksum: { algorithm: 'sha256', value: hashOf(d0) } }));
  const r = readDocument(f); assert.deepEqual([r.migrated_from, r.doc.format_version, r.doc.body.runner.pending_inputs], [0, 1, []]);
  assert.equal(typeof MIGRATIONS[0], 'function');
  const d9 = { ...d0, format_version: 9 }; fs.writeFileSync(f, JSON.stringify({ ...d9, checksum: { algorithm: 'sha256', value: hashOf(d9) } }));
  assert.throws(() => readDocument(f), (e) => e.code === 'E_VERSION');
});

test('T-SNAP-COMPAT: another game and another rate are always refused; another build is refused unless allowed, then not exact', () => {
  const doc = makeDocument(header, body); const target = { project: 'p', rate: 60, build: header.build };
  assert.deepEqual(compatibility(doc, target), { exact: true, mismatches: [] });
  assert.throws(() => compatibility(doc, { ...target, project: 'q' }), (e) => e.code === 'E_VERSION');
  assert.throws(() => compatibility(doc, { ...target, rate: 30 }), (e) => e.code === 'E_VERSION');
  const other = { ...target, build: { ...header.build, source_tree_sha256: 't' } };
  assert.throws(() => compatibility(doc, other), (e) => e.code === 'E_VERSION');
  assert.equal(compatibility(doc, other, { allowBuildMismatch: true }).exact, false);
});
