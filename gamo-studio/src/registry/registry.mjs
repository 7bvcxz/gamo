// The command registry (ADR-0004, Step 04): one place where every Studio action is declared with
// its schemas, side effect and examples. Front ends never call features directly; they call
// `invoke`, which validates input, enforces the caller's ceiling and the registry version, runs the
// handler under a timeout, validates the output, and always returns an envelope.
import fs from 'node:fs';
import Ajv2020 from 'ajv/dist/2020.js';
import { StudioError, ERROR_CODES } from '../core/errors.mjs';
import { parseInt64 } from '../core/int64.mjs';
import { envSnapshot } from '../core/envsnap.mjs';
import { assertWireSafe, WireError } from '../core/wirejson.mjs';

export const REGISTRY_VERSION = '0.1.0';
export const SIDE_EFFECTS = ['read', 'capture', 'input', 'control', 'authoring', 'fixture', 'destructive', 'release'];
export const DEFAULT_CEILING = Object.freeze(['read', 'capture', 'input', 'control']);

const defSchema = JSON.parse(fs.readFileSync(new URL('./definition.schema.json', import.meta.url), 'utf8'));
const envSchema = JSON.parse(fs.readFileSync(new URL('../../architecture/contracts/envelope.schema.json', import.meta.url), 'utf8'));

export function createAjv() {
  const ajv = new Ajv2020({ allErrors: true, strict: true, strictRequired: false, allowUnionTypes: true });
  ajv.addFormat('date-time', /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/);
  ajv.addFormat('int64', { type: 'string', validate: (s) => { try { parseInt64(s); return true; } catch { return false; } } });
  ajv.addKeyword({ keyword: 'x-unit', schemaType: 'string' });      // annotation: the unit of a number (ms, bytes, runs, ticks…)
  return ajv;
}

/**
 * Registry compatibility (ADR-0004 addendum, Step 04). A client names the registry version it was
 * built against. Same major is required; in 0.x every minor may break, so 0.x needs the same minor;
 * from 1.0 minors only add, so the registry's minor must be >= the client's. Patch never matters.
 */
export function compatible(registryVersion, clientVersion) {
  const p = (v) => { const m = /^(\d+)\.(\d+)\.(\d+)$/.exec(v ?? ''); return m ? m.slice(1).map(Number) : null; };
  const r = p(registryVersion); const c = p(clientVersion);
  if (!r || !c) return { ok: false, reason: `not a semver version: ${clientVersion}` };
  if (r[0] !== c[0]) return { ok: false, reason: 'major versions differ' };
  if (r[0] === 0 && r[1] !== c[1]) return { ok: false, reason: '0.x: minor versions differ (0.x minors may break)' };
  if (r[1] < c[1]) return { ok: false, reason: 'the client expects commands added in a later minor' };
  return { ok: true };
}

const UNIT_SUFFIX = /(^|_)(ms|us|s|bytes|kb|mb|gb|days|ticks|frames|px|hz|fps|pct|count)$/;   // a unit name, or a unit suffix
const numeric = (s) => [].concat(s?.type ?? []).some((t) => t === 'number' || t === 'integer');

/**
 * Conformance of one definition beyond its JSON Schema (ADR-0004; T-REG-SCHEMA). Returns the list of
 * problems; registration refuses a definition with any.
 *  - every object in the INPUT schema that lists properties closes them (additionalProperties), so
 *    unknown keys are rejected;
 *  - every number in input and output carries a unit (`x-unit`, or a unit suffix in its name);
 *  - authoring commands are revisioned: they take a required `expected_revision` and may fail E_REVISION;
 *  - session-bound commands may fail E_SESSION; commands allowed more than 30 s state whether they can be cancelled.
 */
export function lintDefinition(def) {
  const problems = [];
  const walk = (s, at, where, name) => {
    if (!s || typeof s !== 'object') return;
    if (numeric(s) && !s['x-unit'] && !(name && UNIT_SUFFIX.test(name))) problems.push(`${where}${at}: number without a unit (x-unit or a _ms/_bytes/… name)`);
    if (where === 'input' && s.properties && s.additionalProperties === undefined) problems.push(`input${at}: object does not close its properties (additionalProperties)`);
    for (const [k, v] of Object.entries(s.properties ?? {})) walk(v, `${at}.${k}`, where, k);
    if (s.items) walk(s.items, `${at}[]`, where, name);
    if (s.additionalProperties && typeof s.additionalProperties === 'object') walk(s.additionalProperties, `${at}.*`, where, name);
    for (const k of ['anyOf', 'oneOf', 'allOf']) (s[k] ?? []).forEach((x, i) => walk(x, `${at}/${k}${i}`, where, name));
  };
  walk(def.input, '', 'input'); walk(def.output, '', 'output');
  if (def.input?.type === 'object' && def.input.additionalProperties !== false) problems.push('input: the top level must be a closed object (additionalProperties: false)');
  if (def.side_effect === 'authoring') {
    if (def.revisioned !== true) problems.push('authoring commands must be revisioned');
    if (!(def.input?.required ?? []).includes('expected_revision')) problems.push('authoring commands must require expected_revision');
    if (!(def.errors ?? []).includes('E_REVISION')) problems.push('authoring commands must list E_REVISION');
  }
  if (def.session === 'required' && !(def.errors ?? []).includes('E_SESSION')) problems.push('session-bound commands must list E_SESSION');
  if (def.timeout_ms > 30000 && typeof def.cancellable !== 'boolean') problems.push('commands allowed more than 30 s must state cancellable');
  if (['authoring', 'destructive', 'release'].includes(def.side_effect) && def.dry_run !== true) problems.push(`${def.side_effect} commands must support --dry-run`);
  return problems;
}

export class Registry {
  constructor({ version = REGISTRY_VERSION } = {}) {
    this.version = version; this.ajv = createAjv(); this.defs = new Map();
    this.validateDef = this.ajv.compile(defSchema);
    this.validateEnvelope = this.ajv.compile(envSchema);
  }

  /** Register a definition with its handler. Throws on a malformed definition or bad example. */
  register(def, handler) {
    if (!this.validateDef(def)) throw new TypeError(`bad definition ${def?.id}: ${this.ajv.errorsText(this.validateDef.errors)}`);
    if (this.defs.has(def.id)) throw new TypeError(`duplicate command id ${def.id}`);
    const problems = lintDefinition(def);
    if (problems.length) throw new TypeError(`${def.id}: ${problems.join('; ')}`);
    for (const code of def.errors ?? []) if (!(code in ERROR_CODES)) throw new TypeError(`${def.id}: unknown error code ${code}`);
    let vin, vout;
    // compiled without an $id, so a failed registration leaves nothing behind in Ajv's cache
    try { vin = this.ajv.compile(def.input); vout = this.ajv.compile(def.output); }
    catch (e) { throw new TypeError(`${def.id}: schema does not compile: ${e.message}`); }
    def.examples.forEach((ex, i) => {
      if (!vin(ex.input)) throw new TypeError(`${def.id}: example ${i} input invalid: ${this.ajv.errorsText(vin.errors)}`);
      if ('output' in ex && !vout(ex.output)) throw new TypeError(`${def.id}: example ${i} output invalid: ${this.ajv.errorsText(vout.errors)}`);
    });
    if (typeof handler !== 'function') throw new TypeError(`${def.id}: handler missing`);
    this.defs.set(def.id, Object.freeze({ def: Object.freeze(structuredClone(def)), handler, vin, vout }));
    return this;
  }

  list() { return [...this.defs.values()].map(({ def }) => ({ id: def.id, version: def.version, summary: def.summary, side_effect: def.side_effect, session: def.session ?? 'none', capability: def.capability, dry_run: def.dry_run === true })).sort((a, b) => a.id.localeCompare(b.id)); }
  describe(id) { const e = this.defs.get(id); if (!e) throw new StudioError('E_UNKNOWN_COMMAND', `no command ${id}`, { id }); return e.def; }
  ids() { return [...this.defs.keys()].sort(); }

  /**
   * Run a command. `ctx`: { ceiling: string[], requestId, registryVersion, capabilities: Set, signal, ... }
   * Never throws: every outcome is an envelope.
   */
  async invoke(id, input = {}, ctx = {}) {
    const started = new Date(); const t0 = performance.now();
    const requestId = ctx.requestId ?? `req-${started.getTime().toString(36)}-${Math.random().toString(36).slice(2, 8)}`;
    const env = (fields) => {
      const e = { command: /^[a-z][a-z0-9_]*(\.[a-z0-9_-]+)+$/.test(id) ? id : 'registry.unknown', request_id: requestId, registry_version: this.version, ...(ctx.run ? { run: ctx.run } : {}), ...fields,
        timing: { started: started.toISOString(), wall_ms: Math.round((performance.now() - t0) * 1000) / 1000 }, env: envSnapshot() };
      if (!this.validateEnvelope(e)) return { ok: false, command: id, request_id: requestId, registry_version: this.version, error: { code: 'E_INTERNAL', message: 'envelope invalid', details: this.ajv.errorsText(this.validateEnvelope.errors) }, timing: e.timing, env: e.env };
      return e;
    };
    const fail = (code, message, details) => env({ ok: false, error: { code, message: message ?? ERROR_CODES[code], ...(details !== undefined ? { details } : {}) } });
    const entry = this.defs.get(id);
    if (!entry) return fail('E_UNKNOWN_COMMAND', `no command ${id}`, { id, hint: 'registry.list shows every command' });
    const { def, handler, vin, vout } = entry;
    if (ctx.registryVersion !== undefined) {
      const c = compatible(this.version, ctx.registryVersion);
      if (!c.ok) return fail('E_VERSION', `registry ${this.version} is not compatible with a client built for ${ctx.registryVersion}: ${c.reason}`, { registry: this.version, client: ctx.registryVersion, reason: c.reason, policy: 'ADR-0004 addendum: same major; in 0.x the same minor; from 1.0 the registry minor >= the client minor' });
    }
    const ceiling = ctx.ceiling ?? DEFAULT_CEILING;
    if (!ceiling.includes(def.side_effect)) return fail('E_PERMISSION', `${id} is a ${def.side_effect} command; this caller's ceiling is [${ceiling.join(', ')}]`, { side_effect: def.side_effect, ceiling, hint: `request it explicitly (--allow ${def.side_effect})` });
    if (ctx.dryRun && def.dry_run !== true) return fail('E_UNSUPPORTED', `${id} has no dry run; it would really run`, { hint: 'run it without --dry-run, or use a command that supports dry runs (registry.list shows dry_run)' });
    const missing = (def.requires ?? []).filter((c) => !(ctx.capabilities ?? new Set()).has(c));
    if (missing.length) return fail('E_UNSUPPORTED', `${id} needs ${missing.join(', ')}`, { missing });
    if (!vin(input)) return fail('E_SCHEMA', `input does not match ${id}`, { errors: vin.errors.map((e) => ({ path: e.instancePath, message: e.message, params: e.params })) });
    let result; const warnings0 = [];
    // Timeout always ends the wait. Cancellation ends it only for commands declared cancellable (their
    // handler gets the signal and must stop); for others a cancel request is refused with a warning,
    // never reported as done when the work goes on (ADR-0004 addendum).
    const ac = new AbortController();
    const timeout = setTimeout(() => ac.abort(new StudioError('E_TIMEOUT', `${id} exceeded ${def.timeout_ms} ms`, { timeout_ms: def.timeout_ms, handler_stopped: def.cancellable === true ? 'signalled' : false })), def.timeout_ms);
    const onCancel = () => { if (def.cancellable === true) ac.abort(new StudioError('E_CANCELLED', `${id} was cancelled`, { handler_stopped: 'signalled' })); else warnings0.push(`cancel refused: ${id} is not cancellable; it ran to completion`); };
    ctx.signal?.addEventListener('abort', onCancel, { once: true });
    try {
      result = await Promise.race([
        Promise.resolve().then(() => handler(input, { ...ctx, signal: ac.signal, registry: this, requestId })),
        new Promise((_, rej) => ac.signal.addEventListener('abort', () => rej(ac.signal.reason), { once: true })),
      ]);
    } catch (e) {
      if (e instanceof StudioError) return fail(e.code, e.message, e.details);
      return fail('E_INTERNAL', String(e?.message ?? e), { stack: String(e?.stack ?? '').split('\n').slice(0, 4) });
    } finally { clearTimeout(timeout); ctx.signal?.removeEventListener('abort', onCancel); }
    const { artifacts = [], warnings: w = [], value, session, tick, run } = result && result.__envelope ? result : { value: result };
    const warnings = [...warnings0, ...w];
    if (!vout(value)) return fail('E_INTERNAL', `${id} produced output that violates its own schema`, { errors: vout.errors.map((e) => ({ path: e.instancePath, message: e.message })) });
    try { assertWireSafe(value); } catch (e) { if (e instanceof WireError) return fail('E_INTERNAL', `${id} produced output that cannot travel as JSON unchanged: ${e.message}`, e.details); throw e; }
    return env({ ok: true, result: value, ...(run && !ctx.run ? { run } : {}), ...(artifacts.length ? { artifacts } : {}), ...(warnings.length ? { warnings } : {}), ...(session ? { session } : {}), ...(tick !== undefined ? { tick } : {}) });
  }
}

/** A handler may return withMeta(value, {artifacts, warnings, session, tick, run}) to fill envelope fields. */
export const withMeta = (value, meta = {}) => ({ __envelope: true, value, ...meta });
