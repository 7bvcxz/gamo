// registry.* and capabilities.* — discovery (Step 04).
import { REGISTRY_VERSION, SIDE_EFFECTS } from '../../registry/registry.mjs';
import { ERROR_CODES } from '../../core/errors.mjs';

const listItem = { type: 'object', required: ['id', 'version', 'summary', 'side_effect', 'session'], additionalProperties: false,
  properties: { id: { type: 'string' }, version: { type: 'string' }, summary: { type: 'string' }, side_effect: { enum: SIDE_EFFECTS }, session: { enum: ['none', 'optional', 'required'] } } };

export function register(reg, { capabilities }) {
  reg.register({
    id: 'registry.list', version: '1.0.0', summary: 'List every command in the registry with its side effect and session need',
    side_effect: 'read', timeout_ms: 5000, idempotent: true,
    input: { type: 'object', additionalProperties: false, properties: { prefix: { type: 'string' }, side_effect: { enum: SIDE_EFFECTS } } },
    output: { type: 'object', required: ['registry_version', 'commands'], additionalProperties: false, properties: { registry_version: { type: 'string' }, commands: { type: 'array', items: listItem } } },
    examples: [{ title: 'all commands', input: {}, cli: 'gstudio registry.list' }, { title: 'only read commands under run.', input: { prefix: 'run.', side_effect: 'read' } }],
  }, (inp, ctx) => ({ registry_version: REGISTRY_VERSION, commands: ctx.registry.list().filter((c) => (!inp.prefix || c.id.startsWith(inp.prefix)) && (!inp.side_effect || c.side_effect === inp.side_effect)) }));

  reg.register({
    id: 'registry.describe', version: '1.0.0', summary: 'Full definition of one command: schemas, examples, errors, side effect',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, errors: ['E_UNKNOWN_COMMAND'], cli: { positional: ['id'] },
    input: { type: 'object', required: ['id'], additionalProperties: false, properties: { id: { type: 'string' } } },
    output: { type: 'object', required: ['definition'], additionalProperties: false, properties: { definition: { type: 'object' } } },
    examples: [{ input: { id: 'registry.list' }, cli: 'gstudio registry.describe registry.list' }],
  }, (inp, ctx) => ({ definition: ctx.registry.describe(inp.id) }));

  reg.register({
    id: 'registry.export', version: '1.0.0', summary: 'Every definition, the error codes and the registry version as one document',
    side_effect: 'read', timeout_ms: 5000, idempotent: true,
    input: { type: 'object', additionalProperties: false, properties: {} },
    output: { type: 'object', required: ['registry_version', 'error_codes', 'definitions'], additionalProperties: false,
      properties: { registry_version: { type: 'string' }, error_codes: { type: 'object' }, definitions: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: {} }],
  }, (_i, ctx) => ({ registry_version: REGISTRY_VERSION, error_codes: ERROR_CODES, definitions: ctx.registry.ids().map((id) => ctx.registry.describe(id)) }));

  reg.register({
    id: 'capabilities.get', version: '1.0.0', summary: 'What this Studio supports, and per discovered game whether it is adopted and what its adapter declares',
    side_effect: 'read', timeout_ms: 30000, idempotent: true,
    input: { type: 'object', additionalProperties: false, properties: { game: { type: 'string' } } },
    output: { type: 'object', required: ['studio', 'games'], additionalProperties: false, properties: {
      studio: { type: 'object', required: ['registry_version', 'capabilities'], properties: { registry_version: { type: 'string' }, capabilities: { type: 'array', items: { type: 'string' } } } },
      games: { type: 'array', items: { type: 'object', required: ['id', 'adopted'], properties: { id: { type: 'string' }, adopted: { type: 'boolean' }, manifest: { type: ['object', 'null'] } } } } } },
    examples: [{ input: {} }, { input: { game: 'quadrillion-corn' } }],
  }, (inp) => capabilities(inp.game));
}
