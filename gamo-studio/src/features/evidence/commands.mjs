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
  reg.register({ id: 'capture.frames', version: '1.1.0', capability: 'evidence', summary: 'Capture N consecutive rendered frames inside the engine as hashed PNG artifacts with frame ids and ticks',
    side_effect: 'capture', timeout_ms: 120000, cancellable: false, idempotent: false, stateful: true, session: 'required', artifacts: ['frame'],
    errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED'],
    input: obj({ session: SID, count: { type: 'integer', minimum: 1, maximum: 600, 'x-unit': 'frames' } }, ['session']),
    output: { type: 'object', required: ['frames', 'consecutive'], properties: { frames: { type: 'array', items: { type: 'object' } }, consecutive: { type: 'boolean', description: 'frame ids are consecutive' },
      ticks_consecutive: { type: 'boolean', description: 'each frame shows the tick after the previous frame\'s (a running clock, one tick per drawn frame)' }, distinct_ticks: { type: 'integer', 'x-unit': 'ticks' },
      repeated_frames: { type: 'integer', 'x-unit': 'frames', description: 'frames whose tick was already drawn in an earlier frame of the session (source_frame is that frame): never counted as new evidence' },
      fresh_frames: { type: 'integer', 'x-unit': 'frames', description: 'frames that are the first captured picture of their tick in the session: the evidence of that tick' },
      presentation: { type: 'object', description: 'whether the frames are presentation by construction (PRESENTATION.md §1): exact, reasons (unseeded_particles, physics_interpolation, gpu_particles_skipped_draws, realtime), conditions' },
      dir: { type: 'string' } } },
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
      // a frame drawn while no tick ran shows the tick an earlier frame already showed: the runner names
      // that first frame (source_frame, across captures of the session) and the frame is a repeat, never
      // new evidence (Step 10; review M-5: marking used to restart with every request)
      const repeat = f.source_frame != null ? f.source_frame !== f.frame : frames.length > 0 && frames.at(-1).tick === f.tick;
      // evidence of a tick is its first captured frame (first_capture_of_tick, session-wide): a paused tick captured
      // once is evidence even though the advance drew it first (Step 10 delta N-4)
      frames.push({ frame: f.frame, source_frame: f.source_frame ?? null, tick: f.tick, game_clock: f.game_clock, repeat_of_previous_tick: repeat, first_capture_of_tick: f.first_capture_of_tick ?? !repeat, path: a.path, sha256: a.sha256, width_px: f.width, height_px: f.height });
    }
    const consecutive = frames.every((f, i) => i === 0 || BigInt(f.frame) === BigInt(frames[i - 1].frame) + 1n);
    const ticksConsecutive = frames.every((f, i) => i === 0 || BigInt(f.tick) === BigInt(frames[i - 1].tick) + 1n);
    const distinctTicks = new Set(frames.map((f) => f.tick)).size;
    const repeated = frames.filter((f) => f.repeat_of_previous_tick).length;
    return withMeta({ frames, consecutive, ticks_consecutive: ticksConsecutive, distinct_ticks: distinctTicks, repeated_frames: repeated, fresh_frames: frames.filter((f) => f.first_capture_of_tick).length, presentation: r.presentation ?? null, dir: rel.split(path.sep).join('/') }, sessionMeta(ctx, inp.session, { run, artifacts }));
  });
}
