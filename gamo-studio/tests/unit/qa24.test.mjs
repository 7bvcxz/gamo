// Step 24 (review M-3): qa.artifact — one evidence file of a recorded gate run, as the editor's QA viewer reads it. Only a
// file the sealed report lists, read inside the run's folder without following a link, and only when it still hashes to
// what the report says. A run sealed here by hand, the way qa.run seals one (report + seal + the journal of runs).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { tmp } from '../helpers/tmp.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { canonicalJSON } from '../../src/core/canonical.mjs';

const REF = 'gamo-studio-reference-sandbox'; const RUN = 'qa-20261216t050000-abcdef';
const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');

test('T-QA-ARTIFACT: a listed artifact comes back hash-checked with its media type; an unlisted path, a path out of the run, a link and a changed file are refused', async () => {
  const home = tmp('gs-qa24-'); const runDir = path.join(home, 'qa', REF, 'runs', RUN); fs.mkdirSync(path.join(runDir, 'artifacts', 'c'), { recursive: true });
  const json = Buffer.from('{"frames":40}\n'); const png = Buffer.from('89504e470d0a1a0a00', 'hex');
  fs.writeFileSync(path.join(runDir, 'artifacts', 'c', 'observe.json'), json); fs.writeFileSync(path.join(runDir, 'artifacts', 'c', 'shot.png'), png);
  fs.writeFileSync(path.join(home, 'outside.json'), '{}'); fs.symlinkSync(path.join(home, 'outside.json'), path.join(runDir, 'artifacts', 'c', 'link.json'));
  const body = { format: 'gamo-qa-report', format_version: 1, run: RUN, project: REF, results: [{ key: 'visual/c', status: 'passed', artifacts: [
    { path: 'artifacts/c/observe.json', sha256: sha(json), kind: 'animation-observe' }, { path: 'artifacts/c/shot.png', sha256: sha(png) }, { path: 'artifacts/c/link.json', sha256: sha(Buffer.from('{}')) },
    { path: '../../../../outside.json', sha256: sha(Buffer.from('{}')) }] }] };   // a report listing a path out of its run (sealed here by hand): still confined
  const seal = { sha256: sha(canonicalJSON(body)) };
  fs.writeFileSync(path.join(runDir, 'report.json'), JSON.stringify({ ...body, seal }));
  fs.writeFileSync(path.join(home, 'qa', REF, 'runs.jsonl'), `${JSON.stringify({ run: RUN, sha256: seal.sha256 })}\n`);
  const reg = buildRegistry(); const get = (p) => reg.invoke('qa.artifact', { project: REF, run: RUN, path: p }, { home });
  const a = await get('artifacts/c/observe.json'); assert.equal(a.ok, true, JSON.stringify(a.error));
  assert.deepEqual([a.result.check, a.result.media_type, a.result.kind, Buffer.from(a.result.content_base64, 'base64').toString()], ['visual/c', 'application/json', 'animation-observe', json.toString()]);
  assert.equal((await get('artifacts/c/shot.png')).result.media_type, 'image/png');
  assert.equal((await get('artifacts/c/other.json')).error.code, 'E_PATH', 'not listed in the report');
  assert.equal((await get('../../../../outside.json')).error.code, 'E_PATH', 'a path out of the run is refused even when the report lists it');
  assert.equal((await get('artifacts/c/link.json')).error.code, 'E_PATH', 'a link is never followed');
  fs.chmodSync(path.join(runDir, 'artifacts', 'c', 'observe.json'), 0o644); fs.writeFileSync(path.join(runDir, 'artifacts', 'c', 'observe.json'), '{"frames":41}\n');
  assert.equal((await get('artifacts/c/observe.json')).error.code, 'E_CHECK_FAILED', 'changed after the run sealed it');
});
