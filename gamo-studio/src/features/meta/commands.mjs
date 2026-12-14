// registry.* and capabilities.* — discovery (Step 04).
import { REGISTRY_VERSION, SIDE_EFFECTS, DEFAULT_CEILING, COMPATIBILITY_POLICY } from '../../registry/registry.mjs';
import { ERROR_CODES, EXIT_CODES } from '../../core/errors.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT } from '../../core/paths.mjs';

const listItem = { type: 'object', required: ['id', 'version', 'summary', 'side_effect', 'session', 'capability', 'dry_run'], additionalProperties: false,
  properties: { id: { type: 'string' }, version: { type: 'string' }, summary: { type: 'string' }, side_effect: { enum: SIDE_EFFECTS }, session: { enum: ['none', 'optional', 'required'] }, capability: { type: 'string' }, dry_run: { type: 'boolean' } } };

export function register(reg, { capabilities }) {
  reg.register({
    id: 'registry.list', version: '1.0.0', capability: 'registry', summary: 'List every command in the registry with its side effect and session need',
    side_effect: 'read', timeout_ms: 5000, idempotent: true,
    input: { type: 'object', additionalProperties: false, properties: { prefix: { type: 'string' }, side_effect: { enum: SIDE_EFFECTS }, capability: { type: 'string' } } },
    output: { type: 'object', required: ['registry_version', 'commands'], additionalProperties: false, properties: { registry_version: { type: 'string' }, commands: { type: 'array', items: listItem } } },
    examples: [{ title: 'all commands', input: {}, cli: 'gstudio registry.list' }, { title: 'only read commands under run.', input: { prefix: 'run.', side_effect: 'read' } }],
  }, (inp, ctx) => ({ registry_version: REGISTRY_VERSION, commands: ctx.registry.list().filter((c) => (!inp.prefix || c.id.startsWith(inp.prefix)) && (!inp.side_effect || c.side_effect === inp.side_effect) && (!inp.capability || c.capability === inp.capability)) }));

  reg.register({
    id: 'registry.describe', version: '1.0.0', capability: 'registry', summary: 'Full definition of one command: schemas, examples, errors, side effect',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, errors: ['E_UNKNOWN_COMMAND'], cli: { positional: ['id'] },
    input: { type: 'object', required: ['id'], additionalProperties: false, properties: { id: { type: 'string' } } },
    output: { type: 'object', required: ['definition'], additionalProperties: false, properties: { definition: { type: 'object' } } },
    examples: [{ input: { id: 'registry.list' }, cli: 'gstudio registry.describe registry.list' }],
  }, (inp, ctx) => ({ definition: ctx.registry.describe(inp.id) }));

  reg.register({
    id: 'studio.version', version: '1.0.0', capability: 'registry', summary: 'Studio, registry and protocol versions, and the Node runtime and platform',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, input: { type: 'object', additionalProperties: false, properties: {} },
    output: { type: 'object', required: ['studio_version', 'registry_version', 'node', 'platform'], additionalProperties: false, properties: { studio_version: { type: 'string' }, registry_version: { type: 'string' }, node: { type: 'string' }, platform: { type: 'string' } } },
    examples: [{ input: {}, cli: 'gstudio --version' }],
  }, () => ({ studio_version: JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'package.json'), 'utf8')).version, registry_version: REGISTRY_VERSION, node: process.versions.node, platform: process.platform }));

  reg.register({
    id: 'registry.export', version: '1.0.0', capability: 'registry', summary: 'The whole registry as one document: definitions, error and exit codes, side-effect classes, default ceiling, envelope schema, compatibility policy',
    side_effect: 'read', timeout_ms: 5000, idempotent: true,
    input: { type: 'object', additionalProperties: false, properties: {} },
    output: { type: 'object', required: ['registry_version', 'error_codes', 'exit_codes', 'side_effects', 'default_ceiling', 'compatibility_policy', 'envelope_schema', 'definitions'], additionalProperties: false,
      properties: { registry_version: { type: 'string' }, error_codes: { type: 'object' }, exit_codes: { type: 'object' }, side_effects: { type: 'array', items: { type: 'string' } }, default_ceiling: { type: 'array', items: { type: 'string' } },
        compatibility_policy: { type: 'string' }, envelope_schema: { type: 'object' }, definitions: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: {}, cli: 'gstudio registry.export' }],
  }, (_i, ctx) => ({ registry_version: REGISTRY_VERSION, error_codes: ERROR_CODES, exit_codes: EXIT_CODES, side_effects: SIDE_EFFECTS, default_ceiling: [...DEFAULT_CEILING], compatibility_policy: COMPATIBILITY_POLICY,
    envelope_schema: JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'envelope.schema.json'), 'utf8')), definitions: ctx.registry.ids().map((id) => ctx.registry.describe(id)) }));

  const gameEntry = { type: 'object', required: ['id', 'path', 'kind', 'adopted'], additionalProperties: false, properties: {
    id: { type: 'string' }, path: { type: 'string' }, kind: { enum: ['game', 'nested'] }, adopted: { type: 'boolean' },
    manifest_error: { type: 'string' },
    adapter_version: { type: 'string' }, capabilities: { type: 'object', description: 'the manifest\'s capability levels (exact | tolerance | unsupported, with reasons)' }, modes: { type: 'array', items: { type: 'string' } },
    speeds: { type: 'array', items: { type: 'string' } }, quantum: { type: 'object' }, commands: { type: 'array', items: { type: 'string' } } } };
  reg.register({
    id: 'capabilities.get', version: '1.0.0', capability: 'registry', summary: 'What this Studio supports, and per discovered game whether it is adopted and what its adapter declares',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, errors: ['E_UNSUPPORTED'],
    input: { type: 'object', additionalProperties: false, properties: { game: { type: 'string' } } },
    output: { type: 'object', required: ['studio', 'games', 'orphan_adapters'], additionalProperties: false, properties: {
      orphan_adapters: { type: 'array', items: { type: 'string' }, description: 'adapters/<id> folders that name no discovered project' },
      studio: { type: 'object', required: ['studio_version', 'registry_version', 'capabilities'], additionalProperties: false, properties: { studio_version: { type: 'string' }, registry_version: { type: 'string' }, capabilities: { type: 'array', items: { type: 'object', required: ['id', 'commands'], additionalProperties: false, properties: { id: { type: 'string' }, commands: { type: 'array', items: { type: 'string' } } } } } } },
      games: { type: 'array', items: gameEntry } } },
    examples: [{ input: {}, cli: 'gstudio capabilities.get' }, { input: { game: 'quadrillion-corn' }, cli: 'gstudio capabilities.get --game quadrillion-corn' }],
  }, (inp, ctx) => capabilities(inp.game, ctx.registry));
}
