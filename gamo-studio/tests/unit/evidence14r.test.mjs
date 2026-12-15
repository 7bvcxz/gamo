// Step 14 review L4, as a unit test with a runner that answers exactly: the events paired with a frame set are
// those of the captured ticks — a later tick's event is not paired even when the read sees it — every page of
// events is followed, and a failed read of the events fails the capture instead of silently dropping them.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { blank, encodePng } from '../../src/core/png.mjs';
import { tmp } from '../helpers/tmp.mjs';

const SID = 'session-20261215T000000000Z-abcdef';
function fakePort(runDir, events) {
  return {
    get: () => ({ session: SID, runtime: 'native-rendered', renderer: 'gl_compatibility', conformance: 'verified', run: path.basename(runDir) }),
    build: () => ({ project: 'p', rate: 60, identity_sha256: 'a'.repeat(64), build: {} }),
    runDir: () => runDir,
    async request(sid, cmd, args) {
      if (cmd === 'capture.frames') {
        const frames = [10, 11].map((t, i) => { const f = path.join(args.dir, `frame-${String(i).padStart(6, '0')}.png`); const b = encodePng(blank(4, 4, [i * 50, 0, 0, 255])); fs.writeFileSync(f, b);
          return { frame: String(100 + i), source_frame: String(100 + i), tick: String(t), path: f, sha256: crypto.createHash('sha256').update(b).digest('hex'), width: 4, height: 4, state_hash: 'b'.repeat(64), last_event_seq: 3 + i }; });
        return { frames, presentation: { exact: true, reasons: [] } };
      }
      if (cmd === 'events.since') return events(args);
      throw new Error(`unexpected ${cmd}`);
    },
  };
}

test('T-EVD-R-EVENTS (L4): the paired events are those of the captured ticks, over every page; a later tick\'s event is left out; a failed read fails the capture', async () => {
  const home = tmp('gs-e14u-'); const runDir = path.join(home, 'runs', SID); fs.mkdirSync(runDir, { recursive: true });
  const reg = buildRegistry(); const asked = [];
  // the runner's own paging: the events AFTER the cursor, two at most a page (adapter.gd events_since); the read happens after
  // the clock ran on to tick 12
  const all = [{ seq: 4, tick: 10, kind: 'a' }, { seq: 5, tick: 11, kind: 'b' }, { seq: 6, tick: 11, kind: 'c' }, { seq: 7, tick: 12, kind: 'late' }];
  const port = fakePort(runDir, ({ seq, limit }) => { asked.push(seq); const after = all.filter((e) => e.seq > seq); const n = Math.min(2, limit ?? 1000); return { events: after.slice(0, n), truncated: after.length > n }; });
  const r = await reg.invoke('capture.frames', { session: SID, count: 2, with_state: true }, { sessions: port, home });
  assert.equal(r.ok, true, JSON.stringify(r.error));
  const man = JSON.parse(fs.readFileSync(path.join(runDir, r.result.manifest), 'utf8'));
  assert.deepEqual(man.events.events.map((e) => e.kind), ['a', 'b', 'c'], 'every page, no event skipped at a page boundary, and not the later tick');
  assert.deepEqual([man.events.until_tick, asked], ['11', [3, 5]], 'the second cursor is the last seq received');
  const bad = fakePort(runDir, () => { throw Object.assign(new Error('link lost'), { code: 'E_RUNTIME' }); });
  const e = await reg.invoke('capture.frames', { session: SID, count: 2, with_state: true }, { sessions: bad, home });
  assert.equal(e.ok, false, 'a failed event read is not a capture without its events');
  fs.rmSync(home, { recursive: true, force: true });
});
