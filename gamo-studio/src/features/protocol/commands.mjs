// protocol.* — wire conformance for clients (Step 04). A front end or MCP client proves it carries
// 64-bit integers and structured values unchanged by echoing them through the registry.
import { parseInt64, formatInt64 } from '../../core/int64.mjs';
import { StudioError } from '../../core/errors.mjs';

const INT64 = { type: 'string', format: 'int64', pattern: '^(0|-?[1-9][0-9]{0,18})$' };

export function register(reg) {
  reg.register({
    id: 'protocol.echo', version: '1.0.0', capability: 'protocol', summary: 'Echo int64 counts and a structured value back, with their int64 sum, to test a client\'s wire handling',
    side_effect: 'read', timeout_ms: 5000, idempotent: true,
    input: { type: 'object', additionalProperties: false, required: ['counts'], properties: {
      counts: { type: 'array', items: INT64, maxItems: 1000, description: '64-bit integers as decimal strings' },
      value: { 'x-open': 'any JSON value, echoed back', description: 'any JSON value; numbers must be finite and safe' } } },
    output: { type: 'object', additionalProperties: false, required: ['counts', 'sum', 'value'], properties: {
      counts: { type: 'array', items: INT64 }, sum: { ...INT64, description: 'int64 sum of counts; E_SCHEMA if it overflows int64' }, value: {} } },
    examples: [{ input: { counts: ['9223372036854775806', '1'] }, output: { counts: ['9223372036854775806', '1'], sum: '9223372036854775807', value: null }, cli: 'gstudio protocol.echo --json \'{"counts":["9223372036854775806","1"]}\'' }],
    errors: ['E_SCHEMA'],
  }, (inp) => {
    let sum = 0n; for (const c of inp.counts) sum += parseInt64(c);
    let s; try { s = formatInt64(sum); } catch { throw new StudioError('E_SCHEMA', 'the sum of counts overflows int64', { sum: sum.toString() }); }
    return { counts: inp.counts, sum: s, value: inp.value ?? null };
  });
}
