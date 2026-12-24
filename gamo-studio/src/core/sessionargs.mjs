// Shared pieces of session-bound command definitions (features use them; they are data, not actions).
import { StudioError } from './errors.mjs';
export const SID = { type: 'string', pattern: '^session-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}$' };
export const TICK = { type: 'string', format: 'int64', pattern: '^(0|-?[1-9][0-9]{0,18})$' };
export const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
export const sessionPort = (ctx) => { if (!ctx.sessions) throw new StudioError('E_SESSION', 'sessions live in the gateway daemon: start it with `gstudio daemon.start`', { hint: 'gstudio daemon.start' }); return ctx.sessions; };
/** What of a stale session is not as conformance saw it (view.drift; workspace/conformance.mjs drift), in words. */
export const driftSays = (what) => `the live check was of another ${(what?.length ? what : ['game']).map((w) => ({ game: 'source tree of the game', adapter: 'adapter (its script or its manifest has changed since)', sdk: 'SDK' }[w])).join(' and another ')}`;
/** The same as the warning that every result of a stale session carries. */
export const staleWarning = (what) => `conformance: stale — ${driftSays(what)}; time and state results are not evidence until \`adapter.conform\` passes`;
/** Envelope meta for a session-bound result: session, renderer, and the drift label (ADAPTER_CONTRACT §6). */
export function sessionMeta(ctx, sid, extra = {}) {
  const v = sessionPort(ctx).get(sid);
  const warnings = v.conformance === 'stale' ? [staleWarning(v.drift)] : [];
  const { warnings: more = [], ...rest } = extra; const all = [...warnings, ...more];
  return { session: sid, renderer: v.renderer, ...(all.length ? { warnings: all } : {}), ...rest };
}
