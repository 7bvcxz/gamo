// capture.frames (Step 07; Step 14 grows evidence): N consecutive rendered frames, each read inside
// the engine after frame_post_draw, written into the session run and returned as hashed artifacts
// with the engine frame id, the scheduler tick and the game's own clock.
import fs from 'node:fs';
import path from 'node:path';
import { StudioError } from '../../core/errors.mjs';
import { describeArtifact } from '../../core/artifacts.mjs';
import { withMeta } from '../../registry/registry.mjs';
import { SID, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';

export function register(reg) {
  reg.register({ id: 'capture.frames', version: '1.0.0', capability: 'evidence', summary: 'Capture N consecutive rendered frames inside the engine as hashed PNG artifacts with frame ids and ticks',
    side_effect: 'capture', timeout_ms: 120000, cancellable: false, idempotent: false, stateful: true, session: 'required', artifacts: ['frame'],
    errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED'],
    input: obj({ session: SID, count: { type: 'integer', minimum: 1, maximum: 600, 'x-unit': 'frames' } }, ['session']),
    output: { type: 'object', required: ['frames', 'consecutive'], properties: { frames: { type: 'array', items: { type: 'object' } }, consecutive: { type: 'boolean' }, dir: { type: 'string' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', count: 10 }, cli: 'gstudio capture.frames <session> --count 10' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const p = sessionPort(ctx); const runDir = p.runDir(inp.session); const run = path.basename(runDir);
    const rel = path.join('artifacts', 'frames', `seq-${Date.now()}`); const dir = path.join(runDir, rel); fs.mkdirSync(dir, { recursive: true });
    const r = await p.request(inp.session, 'capture.frames', { dir, count: inp.count ?? 10 }, { timeoutMs: 110000 });
    const artifacts = []; const frames = [];
    for (const [i, f] of r.frames.entries()) {
      if (f.png_base64) { f.path = path.join(dir, `frame-${String(i).padStart(6, '0')}.png`); fs.writeFileSync(f.path, Buffer.from(f.png_base64, 'base64'), { flag: 'wx' }); }   // Web: the gateway writes the bytes the runner sent
      const a = describeArtifact(f.path, { runDir, runId: run, kind: 'frame', frame: f.frame, tick: f.tick });
      if (a.sha256 !== f.sha256) throw new StudioError('E_RUNTIME', `frame ${f.frame}: the file is not what the runner wrote`, { runner: f.sha256, file: a.sha256 });
      fs.chmodSync(f.path, 0o444); artifacts.push(a);
      frames.push({ frame: f.frame, tick: f.tick, game_clock: f.game_clock, path: a.path, sha256: a.sha256, width_px: f.width, height_px: f.height });
    }
    const consecutive = frames.every((f, i) => i === 0 || BigInt(f.frame) === BigInt(frames[i - 1].frame) + 1n);
    return withMeta({ frames, consecutive, dir: rel.split(path.sep).join('/') }, sessionMeta(ctx, inp.session, { run, artifacts }));
  });
}
