// Composition root (ARCHITECTURE §3.1): the only module that wires features into one registry.
// Front ends (cli, mcp, editor-server) build the registry here and call registry.invoke.
//
// Game-specific commands (ADR-0004): an adopted game declares its commands once, in
// gamo-studio/adapters/<id>/studio.json (validated against contracts/studio-manifest.schema.json).
// They are registered here as `game.<id>.<name>` with the manifest's schemas, so registry.describe
// and capabilities.get work without a running session; they are session-bound (`session:
// required`), and until a session runtime exists (Step 05/07) invoking one fails E_SESSION.
import fs from 'node:fs';
import path from 'node:path';
import { Registry, REGISTRY_VERSION, createAjv } from '../registry/registry.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../core/paths.mjs';
import { StudioError } from '../core/errors.mjs';
import { discover } from '../workspace/discover.mjs';
export { studioHome } from '../workspace/home.mjs';   // front ends reach workspace facts only through the gateway (ARCHITECTURE §3.1)
import * as meta from '../features/meta/commands.mjs';
import * as workspace from '../features/workspace/commands.mjs';
import * as protocol from '../features/protocol/commands.mjs';
import * as session from '../features/session/commands.mjs';
import * as artifacts from '../features/artifacts/commands.mjs';
import * as jobs from '../features/jobs/commands.mjs';
import * as gatewayCommands from './commands.mjs';
import * as batch from '../features/batch/commands.mjs';
import * as docs from '../features/docs/commands.mjs';
import * as time from '../features/time/commands.mjs';
import * as input from '../features/input/commands.mjs';
import * as state from '../features/state/commands.mjs';
import * as evidence from '../features/evidence/commands.mjs';
import * as adapters from '../features/adapters/commands.mjs';
import * as snapshot from '../features/snapshot/commands.mjs';
import * as replay from '../features/replay/commands.mjs';
import * as asset from '../features/asset/commands.mjs';
import * as animation from '../features/animation/commands.mjs';
import * as content from '../features/content/commands.mjs';
import * as scenario from '../features/scenario/commands.mjs';
import * as timescale from '../features/timescale/commands.mjs';
import * as team from '../features/team/commands.mjs';
import * as qa from '../features/qa/commands.mjs';
import * as play from '../features/play/commands.mjs';
import * as build from '../features/build/commands.mjs';

export const STUDIO_CAPABILITIES = Object.freeze(['registry', 'protocol', 'doctor', 'workspace', 'runs', 'gateway', 'sessions', 'jobs', 'artifacts', 'cli', 'time', 'input', 'state', 'evidence', 'adapters', 'snapshot', 'replay', 'assets', 'animation', 'content', 'scenarios', 'timescale', 'team', 'qa', 'play', 'build']);
const FEATURES = [meta, protocol, workspace, session, artifacts, jobs, gatewayCommands, batch, docs, time, input, state, evidence, adapters, snapshot, replay, asset, animation, content, scenario, timescale, team, qa, play, build];
const manifestSchema = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'studio-manifest.schema.json'), 'utf8'));

/** Read and validate every adapter manifest. Returns {id -> {manifest} | {error}}. */
export function loadManifests(adaptersDir, projects) {
  const ajv = createAjv(); const validate = ajv.compile(manifestSchema); const out = {};
  for (const p of projects) {
    const f = path.join(adaptersDir, p.id, 'studio.json');
    if (!fs.existsSync(f)) continue;
    let m; try { m = JSON.parse(fs.readFileSync(f, 'utf8')); } catch (e) { out[p.id] = { error: `studio.json is not JSON: ${e.message}` }; continue; }
    if (!validate(m)) { out[p.id] = { error: `studio.json does not match the manifest contract: ${ajv.errorsText(validate.errors)}` }; continue; }
    if (m.game !== p.id) { out[p.id] = { error: `studio.json names game ${m.game}, but it is in adapters/${p.id}` }; continue; }
    out[p.id] = { manifest: m };
  }
  return out;
}

export function buildRegistry({ repo = REPO_ROOT, adaptersDir = path.join(STUDIO_ROOT, 'adapters') } = {}) {
  const reg = new Registry({ capabilities: STUDIO_CAPABILITIES });
  const studioVersion = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'package.json'), 'utf8')).version;
  const projects = () => discover(repo).projects.filter((p) => p.kind === 'game' || p.kind === 'nested');
  const registrationErrors = {};
  const capabilities = (game, registry) => {
    const ps = projects().filter((p) => !game || p.id === game);
    if (game && !ps.length) throw new StudioError('E_UNSUPPORTED', `no game or nested project ${game} in this checkout`, { game });
    const manifests = loadManifests(adaptersDir, ps);
    const byCap = (cap) => registry.list().filter((c) => c.capability === cap).map((c) => c.id);
    const known = new Set(projects().map((p) => p.id));
    const orphans = fs.existsSync(adaptersDir) ? fs.readdirSync(adaptersDir).filter((d) => !known.has(d)).sort() : [];
    return {
      orphan_adapters: orphans,          // adapters/<id> folders whose id is no discovered project (review L10)
      studio: { studio_version: studioVersion, registry_version: REGISTRY_VERSION, capabilities: STUDIO_CAPABILITIES.map((id) => ({ id, commands: byCap(id) })) },
      games: ps.map((p) => {
        const e = registrationErrors[p.id] ? { error: registrationErrors[p.id] } : manifests[p.id]; const m = e?.manifest;
        return { id: p.id, path: p.path, kind: p.kind, adopted: !!m, ...(e?.error ? { manifest_error: e.error } : {}),
          ...(m ? { adapter_version: m.adapter_version, capabilities: m.capabilities, modes: m.modes ?? [], speeds: (m.speeds ?? []).map(String), quantum: m.quantum, commands: byCap(`game:${p.id}`) } : {}) };
      }),
    };
  };
  for (const f of FEATURES) f.register(reg, { capabilities });
  for (const [game, e] of Object.entries(loadManifests(adaptersDir, projects()))) {
    if (!e.manifest) continue;
    // all or nothing: a manifest whose commands do not pass registration registers none of them
    const defs = e.manifest.commands.map((c) => [{
        id: `game.${game}.${c.id}`, version: e.manifest.adapter_version, capability: `game:${game}`,
        summary: c.summary ?? `${game}: ${c.id} (${c.level})`, ...(c.ui_equivalent ? { description: `UI equivalent: ${c.ui_equivalent}` } : {}),
        side_effect: c.side_effect, session: 'required', stateful: true, timeout_ms: c.timeout_ms ?? 30000, errors: ['E_SESSION', 'E_SCHEMA', 'E_UNSUPPORTED', 'E_RUNTIME'], ...(c.dry_run === true ? { dry_run: true } : {}),
        ...(c.side_effect !== 'read' ? { idempotent: c.idempotent === true } : {}),
        ...(c.side_effect === 'authoring' ? { revisioned: true, errors: ['E_SESSION', 'E_SCHEMA', 'E_UNSUPPORTED', 'E_RUNTIME', 'E_REVISION'] } : {}),
        // closed AFTER the manifest's own keys, so a manifest cannot open its input (review H1)
        input: { ...c.input, type: 'object', additionalProperties: false }, output: c.output ?? { type: 'object' }, examples: c.examples,
      }, c]);
    try { const trial = new Registry(); for (const [d] of defs) trial.register(structuredClone(d), () => {}); }
    catch (err) { registrationErrors[game] = `a manifest command does not pass registration: ${err.message}`; continue; }
    for (const [d, c] of defs) {
      // a game's own command (Step 27): in a session of that game, the runner asks its adapter (`command`), which calls
      // the game's handler; the answer is the adapter's
      reg.register(d, async (inp, ctx) => {
        if (!ctx.sessions) throw new StudioError('E_SESSION', `game.${game}.${c.id} runs in a ${game} session: sessions live in the gateway daemon (gstudio daemon.start)`, { game });
        const { session, ...args } = inp;
        const view = ctx.sessions.get(session);
        if (view.project !== game) throw new StudioError('E_SCHEMA', `${session} is a session of ${view.project}, not ${game}`, { session, project: view.project });
        // a game command changes the game: it goes through the session's mutation queue and bumps the revision, like
        // any input (Step 27 review). A fixture taints the session first, so even a failed attempt leaves its mark
        if (c.side_effect === 'fixture') ctx.sessions.addTaint?.(session, [`game.${game}.${c.id}`]);
        // its class travels with it: the runner records the command into a replay as an input, and labels a fixture (Step 28
        // gameplay QA D4: a replay of earned play held its keys and none of its cards)
        const r = await ctx.sessions.request(session, 'game.command', { name: c.id, args, side_effect: c.side_effect }, { mutation: true, timeoutMs: c.timeout_ms ?? 30000 });
        return r.result;   // the queue answers {result, revision}: the command's answer is the adapter's, as before
      });
    }
  }
  return reg;
}
