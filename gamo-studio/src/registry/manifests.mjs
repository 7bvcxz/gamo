// The adapters' manifests (studio.json): read against their contract, and their commands as registry definitions. One place for the
// composition root, which registers them, and for the conformance check, which says why they would not be (Step 30: two of the new
// adapters passed conformance and had no commands, because only the registry had looked).
import fs from 'node:fs';
import path from 'node:path';
import { Registry, createAjv } from './registry.mjs';
import { STUDIO_ROOT } from '../core/paths.mjs';

const manifestSchema = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'studio-manifest.schema.json'), 'utf8'));

/** One manifest, read against its contract: {manifest} | {error}. */
export function readManifest(file, id, compiled = null) {
  const { ajv, validate } = compiled ?? contract();
  let m; try { m = JSON.parse(fs.readFileSync(file, 'utf8')); } catch (e) { return { error: `studio.json is not JSON: ${e.message}` }; }
  if (!validate(m)) return { error: `studio.json does not match the manifest contract: ${ajv.errorsText(validate.errors)}` };
  if (m.game !== id) return { error: `studio.json names game ${m.game}, but it is in adapters/${id}` };
  return { manifest: m };
}
const contract = () => { const ajv = createAjv(); return { ajv, validate: ajv.compile(manifestSchema) }; };

/** Read and validate every adapter manifest. Returns {id -> {manifest} | {error}}. */
export function loadManifests(adaptersDir, projects) {
  const compiled = contract(); const out = {};
  for (const p of projects) {
    const f = path.join(adaptersDir, p.id, 'studio.json');
    if (fs.existsSync(f)) out[p.id] = readManifest(f, p.id, compiled);
  }
  return out;
}

/** A manifest's commands as registry definitions, each beside its manifest entry. */
export function commandDefs(game, manifest) {
  return manifest.commands.map((c) => [{
      id: `game.${game}.${c.id}`, version: manifest.adapter_version, capability: `game:${game}`,
      summary: c.summary ?? `${game}: ${c.id} (${c.level})`, ...(c.ui_equivalent ? { description: `UI equivalent: ${c.ui_equivalent}` } : {}),
      side_effect: c.side_effect, session: 'required', stateful: true, timeout_ms: c.timeout_ms ?? 30000, errors: ['E_SESSION', 'E_SCHEMA', 'E_UNSUPPORTED', 'E_RUNTIME'], ...(c.dry_run === true ? { dry_run: true } : {}),
      ...(c.side_effect !== 'read' ? { idempotent: c.idempotent === true } : {}),
      ...(c.side_effect === 'authoring' ? { revisioned: true, errors: ['E_SESSION', 'E_SCHEMA', 'E_UNSUPPORTED', 'E_RUNTIME', 'E_REVISION'] } : {}),
      // closed AFTER the manifest's own keys, so a manifest cannot open its input (review H1)
      input: { ...c.input, type: 'object', additionalProperties: false }, output: c.output ?? { type: 'object' }, examples: c.examples,
    }, c]);
}

/** Why the registry would refuse them, or null. All or nothing: one refused command keeps them all out. */
let trial = null;                     // one for all games: making one is most of what a trial costs (Step 32)
export function registrationProblem(defs) {
  trial ??= new Registry();
  try { for (const [d] of defs) trial.register(structuredClone(d), () => {}); return null; }
  catch (err) { return `a manifest command does not pass registration: ${err.message}`; }
  finally { trial.forget(() => true); }
}
