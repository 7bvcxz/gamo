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
import * as meta from '../features/meta/commands.mjs';
import * as workspace from '../features/workspace/commands.mjs';
import * as protocol from '../features/protocol/commands.mjs';
import * as session from '../features/session/commands.mjs';
import * as artifacts from '../features/artifacts/commands.mjs';
import * as jobs from '../features/jobs/commands.mjs';
import * as gatewayCommands from './commands.mjs';

export const STUDIO_CAPABILITIES = Object.freeze(['registry', 'protocol', 'doctor', 'workspace', 'runs', 'gateway', 'sessions', 'jobs', 'artifacts']);
const FEATURES = [meta, protocol, workspace, session, artifacts, jobs, gatewayCommands];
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
  const reg = new Registry();
  const studioVersion = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'package.json'), 'utf8')).version;
  const projects = () => discover(repo).projects.filter((p) => p.kind === 'game' || p.kind === 'nested');
  const capabilities = (game, registry) => {
    const ps = projects().filter((p) => !game || p.id === game);
    if (game && !ps.length) throw new StudioError('E_UNSUPPORTED', `no game or nested project ${game} in this checkout`, { game });
    const manifests = loadManifests(adaptersDir, ps);
    const byCap = (cap) => registry.list().filter((c) => c.capability === cap).map((c) => c.id);
    return {
      studio: { studio_version: studioVersion, registry_version: REGISTRY_VERSION, capabilities: STUDIO_CAPABILITIES.map((id) => ({ id, commands: byCap(id) })) },
      games: ps.map((p) => {
        const e = manifests[p.id]; const m = e?.manifest;
        return { id: p.id, path: p.path, kind: p.kind, adopted: !!m, ...(e?.error ? { manifest_error: e.error } : {}),
          ...(m ? { adapter_version: m.adapter_version, capabilities: m.capabilities, modes: m.modes ?? [], speeds: (m.speeds ?? []).map(String), quantum: m.quantum, commands: byCap(`game:${p.id}`) } : {}) };
      }),
    };
  };
  for (const f of FEATURES) f.register(reg, { capabilities });
  for (const [game, e] of Object.entries(loadManifests(adaptersDir, projects()))) {
    if (!e.manifest) continue;
    for (const c of e.manifest.commands) {
      const input = { type: 'object', additionalProperties: false, ...c.input };
      reg.register({
        id: `game.${game}.${c.id}`, version: e.manifest.adapter_version, capability: `game:${game}`,
        summary: c.summary ?? `${game}: ${c.id} (${c.level})`, description: c.ui_equivalent ? `UI equivalent: ${c.ui_equivalent}` : undefined,
        side_effect: c.side_effect, session: 'required', timeout_ms: c.timeout_ms ?? 30000, errors: ['E_SESSION'],
        ...(c.side_effect === 'authoring' ? { revisioned: true, errors: ['E_SESSION', 'E_REVISION'] } : {}),
        input, output: c.output ?? { type: 'object' }, examples: c.examples ?? [{ input: {} }],
      }, () => { throw new StudioError('E_SESSION', `game.${game}.${c.id} needs a running ${game} session; sessions arrive with the gateway (Step 05) and the SDK runner (Step 07)`, { game }); });
    }
  }
  return reg;
}
