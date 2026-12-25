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
function fakePort(runDir, events, clocks = null) {
  return {
    get: () => ({ session: SID, runtime: 'native-rendered', renderer: 'gl_compatibility', conformance: 'verified', run: path.basename(runDir) }),
    build: () => ({ project: 'p', rate: 60, identity_sha256: 'a'.repeat(64), build: {} }),
    runDir: () => runDir,
    async request(sid, cmd, args) {
      if (cmd === 'capture.frames') {
        const frames = [10, 11].map((t, i) => { const f = path.join(args.dir, `frame-${String(i).padStart(6, '0')}.png`); const b = encodePng(blank(4, 4, [i * 50, 0, 0, 255])); fs.writeFileSync(f, b);
          return { frame: String(100 + i), source_frame: String(100 + i), tick: String(t), path: f, sha256: crypto.createHash('sha256').update(b).digest('hex'), width: 4, height: 4, state_hash: 'b'.repeat(64), last_event_seq: [3, 6][i], ...(clocks ? { game_clock: String(clocks[i]) } : {}) }; });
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
  // the clock ran on to tick 12. The events carry the game's own clock, which a load had raised: they are cut by number (Step 28 QA round 5)
  const all = [{ seq: 4, tick: 1810, kind: 'a' }, { seq: 5, tick: 1811, kind: 'b' }, { seq: 6, tick: 1811, kind: 'c' }, { seq: 7, tick: 1812, kind: 'late' }];
  const port = fakePort(runDir, ({ seq, limit }) => { asked.push(seq); const after = all.filter((e) => e.seq > seq); const n = Math.min(2, limit ?? 1000); return { events: after.slice(0, n), truncated: after.length > n }; });
  const r = await reg.invoke('capture.frames', { session: SID, count: 2, with_state: true }, { sessions: port, home });
  assert.equal(r.ok, true, JSON.stringify(r.error));
  const man = JSON.parse(fs.readFileSync(path.join(runDir, r.result.manifest), 'utf8'));
  assert.deepEqual(man.events.events.map((e) => e.kind), ['a', 'b', 'c'], 'every page, no event skipped at a page boundary, and not the later tick');
  assert.deepEqual([man.events.until_tick, asked], ['11', [3, 5]], 'the second cursor is the last seq received');
  // the first frame's own tick is one of them: its events are those before its last that carry its clock, in one piece; one of the same number from before a reset is not
  const ring = [{ seq: 1, tick: 1810, kind: 'before a reset' }, { seq: 2, tick: 1809, kind: 'a tick earlier' }, { seq: 3, tick: 1810, kind: 'its own' }, ...all.map((e) => ({ ...e, tick: e.tick + 1 }))];
  const whole = fakePort(runDir, ({ seq }) => ({ events: ring.filter((e) => e.seq > seq), truncated: false }), [1810, 1812]);
  const w = await reg.invoke('capture.frames', { session: SID, count: 2, with_state: true }, { sessions: whole, home }); assert.equal(w.ok, true, JSON.stringify(w.error));
  assert.deepEqual(JSON.parse(fs.readFileSync(path.join(runDir, w.result.manifest), 'utf8')).events.events.map((e) => e.kind), ['its own', 'a', 'b', 'c'], 'the first tick\'s own event too (the review of round 5\'s answers)');
  const sets = () => fs.readdirSync(path.join(runDir, 'artifacts', 'frames'));
  const before = sets();
  const bad = fakePort(runDir, () => { throw Object.assign(new Error('link lost'), { code: 'E_RUNTIME' }); });
  const e = await reg.invoke('capture.frames', { session: SID, count: 2, with_state: true }, { sessions: bad, home });
  assert.equal(e.ok, false, 'a failed event read is not a capture without its events');
  // delta N2: the frames it had written (read-only, hashed) are removed with their folder, and the error says so
  assert.deepEqual(sets(), before, 'no frame set without a manifest is left behind');
  assert.equal(e.error.details?.partial_files_removed, 2);
  fs.rmSync(home, { recursive: true, force: true });
});

test('T-EVD-R-CANCEL (delta N4, N2): a timed-out capture cancels by its own token; confirmed, its files go; unconfirmed, they are left where they are (the runner may still be writing) and the answer says so', async () => {
  const home = tmp('gs-e14c-'); const runDir = path.join(home, 'runs', SID); fs.mkdirSync(runDir, { recursive: true });
  const reg = buildRegistry();
  const slow = (cancelAnswers) => { const seen = {}; const port = fakePort(runDir, () => ({ events: [] }));
    port.request = async (sid, cmd, args) => {
      if (cmd === 'capture.frames') { seen.token = args.token; fs.writeFileSync(path.join(args.dir, 'frame-000000.png'), encodePng(blank(4, 4, [9, 9, 9, 255]))); seen.dir = args.dir;
        throw Object.assign(new Error('runner did not answer capture.frames'), { code: 'E_TIMEOUT' }); }
      if (cmd === 'capture.cancel') { seen.cancel = args.token; if (!cancelAnswers) throw Object.assign(new Error('no answer'), { code: 'E_TIMEOUT' }); return { cancelled: true, frames_written: 1, another_capture_running: false }; }
      throw new Error(`unexpected ${cmd}`);
    }; return { port, seen }; };
  const a = slow(true); const ra = await reg.invoke('capture.frames', { session: SID, count: 5 }, { sessions: a.port, home });
  assert.deepEqual([ra.ok, ra.error.code], [false, 'E_TIMEOUT']);
  assert.ok(a.seen.token && a.seen.cancel === a.seen.token, 'the cancel names this capture\'s token');
  assert.equal(fs.existsSync(a.seen.dir), false, 'confirmed: the partial set is removed');
  const b = slow(false); const rb = await reg.invoke('capture.frames', { session: SID, count: 5 }, { sessions: b.port, home });
  assert.deepEqual([rb.ok, rb.error.code, rb.error.details?.cancelled], [false, 'E_TIMEOUT', false]);
  assert.match(rb.error.message, /left in place/); assert.equal(fs.existsSync(path.join(b.seen.dir, 'frame-000000.png')), true, 'unconfirmed: not removed under a runner that may still write');
  assert.notEqual(a.seen.token, b.seen.token, 'each capture its own token');
  // delta-2 R1: the next capture the runner accepts proves the old one ended: the left set goes
  const next = await reg.invoke('capture.frames', { session: SID, count: 2 }, { sessions: fakePort(runDir, () => ({ events: [] })), home });
  assert.equal(next.ok, true, JSON.stringify(next.error)); assert.equal(fs.existsSync(b.seen.dir), false, 'the unfinished set is swept');
  assert.equal(fs.existsSync(path.join(runDir, 'artifacts', '.unfinished.json')), false);
  fs.rmSync(home, { recursive: true, force: true });
});

test('T-EVD-R-MEDIA (delta-2 R2): audio and video artifacts carry their media type', async () => {
  const { mediaType } = await import('../../src/core/artifacts.mjs');
  assert.deepEqual(['a.wav', 'v.mkv', 'v.webm', 'v.mp4', 'f.png', 'x.bin'].map(mediaType), ['audio/wav', 'video/x-matroska', 'video/webm', 'video/mp4', 'image/png', 'application/octet-stream']);
});

test('T-EVD-R-BUDGET-AFTER (delta N3): a contact sheet that would end the run over its evidence budget is removed and refused, and says so', async () => {
  const home = tmp('gs-e14b-'); const runDir = path.join(home, 'runs', SID); fs.mkdirSync(runDir, { recursive: true });
  fs.writeFileSync(path.join(runDir, 'manifest.json'), '{}');
  const reg = buildRegistry();
  const c = await reg.invoke('capture.frames', { session: SID, count: 2 }, { sessions: fakePort(runDir, () => ({ events: [] })), home });
  assert.equal(c.ok, true, JSON.stringify(c.error));
  const old = process.env.GAMO_STUDIO_EVIDENCE_MAX_BYTES;
  const { evidenceBytes } = await import('../../src/core/evidence.mjs');
  process.env.GAMO_STUDIO_EVIDENCE_MAX_BYTES = String(evidenceBytes(runDir) + 10);   // room before the sheet, none after it
  try {
    const r = await reg.invoke('capture.contact_sheet', { run: SID, dir: c.result.dir, columns: 2 }, { home });
    assert.deepEqual([r.ok, r.error?.code], [false, 'E_SESSION'], JSON.stringify(r.result ?? r.error));
    assert.match(r.error.message, /contact sheet would end over it, so it was removed/);
    const sheets = path.join(runDir, 'artifacts', 'sheets'); const left = fs.existsSync(sheets) ? fs.readdirSync(sheets, { recursive: true }).filter((f) => String(f).endsWith('.png')) : [];
    assert.deepEqual(left, [], 'no sheet kept over the budget');
  } finally { if (old === undefined) delete process.env.GAMO_STUDIO_EVIDENCE_MAX_BYTES; else process.env.GAMO_STUDIO_EVIDENCE_MAX_BYTES = old; }
  fs.rmSync(home, { recursive: true, force: true });
});
