// The command registry (ADR-0004, Step 04): one place where every Studio action is declared with
// its schemas, side effect and examples. Front ends never call features directly; they call
// `invoke`, which validates input, enforces the caller's ceiling and the registry version, runs the
// handler under a timeout, validates the output, and always returns an envelope.
import fs from 'node:fs';
import Ajv2020 from 'ajv/dist/2020.js';
import { StudioError, ERROR_CODES } from '../core/errors.mjs';
import { parseInt64 } from '../core/int64.mjs';
import { envSnapshot } from '../core/envsnap.mjs';

export const REGISTRY_VERSION = '0.1.0';
export const SIDE_EFFECTS = ['read', 'capture', 'input', 'control', 'authoring', 'fixture', 'destructive', 'release'];
export const DEFAULT_CEILING = Object.freeze(['read', 'capture', 'input', 'control']);

const defSchema = JSON.parse(fs.readFileSync(new URL('./definition.schema.json', import.meta.url), 'utf8'));
const envSchema = JSON.parse(fs.readFileSync(new URL('../../architecture/contracts/envelope.schema.json', import.meta.url), 'utf8'));

export function createAjv() {
  const ajv = new Ajv2020({ allErrors: true, strict: true, strictRequired: false, allowUnionTypes: true });
  ajv.addFormat('date-time', /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/);
  ajv.addFormat('int64', { type: 'string', validate: (s) => { try { parseInt64(s); return true; } catch { return false; } } });
  return ajv;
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

  list() { return [...this.defs.values()].map(({ def }) => ({ id: def.id, version: def.version, summary: def.summary, side_effect: def.side_effect, session: def.session ?? 'none' })).sort((a, b) => a.id.localeCompare(b.id)); }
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
      const e = { command: id, request_id: requestId, registry_version: this.version, ...(ctx.run ? { run: ctx.run } : {}), ...fields,
        timing: { started: started.toISOString(), wall_ms: Math.round((performance.now() - t0) * 1000) / 1000 }, env: envSnapshot() };
      if (!this.validateEnvelope(e)) return { ok: false, command: id, request_id: requestId, registry_version: this.version, error: { code: 'E_INTERNAL', message: 'envelope invalid', details: this.ajv.errorsText(this.validateEnvelope.errors) }, timing: e.timing, env: e.env };
      return e;
    };
    const fail = (code, message, details) => env({ ok: false, error: { code, message: message ?? ERROR_CODES[code], ...(details !== undefined ? { details } : {}) } });
    const entry = this.defs.get(id);
    if (!entry) return fail('E_UNKNOWN_COMMAND', `no command ${id}`, { id, hint: 'registry.list shows every command' });
    const { def, handler, vin, vout } = entry;
    if (ctx.registryVersion && ctx.registryVersion.split('.')[0] !== this.version.split('.')[0]) return fail('E_VERSION', `registry ${this.version}, client expects ${ctx.registryVersion}`, { registry: this.version, client: ctx.registryVersion });
    const ceiling = ctx.ceiling ?? DEFAULT_CEILING;
    if (!ceiling.includes(def.side_effect)) return fail('E_PERMISSION', `${id} is a ${def.side_effect} command; this caller's ceiling is [${ceiling.join(', ')}]`, { side_effect: def.side_effect, ceiling, hint: `request it explicitly (--allow ${def.side_effect})` });
    const missing = (def.requires ?? []).filter((c) => !(ctx.capabilities ?? new Set()).has(c));
    if (missing.length) return fail('E_UNSUPPORTED', `${id} needs ${missing.join(', ')}`, { missing });
    if (!vin(input)) return fail('E_SCHEMA', `input does not match ${id}`, { errors: vin.errors.map((e) => ({ path: e.instancePath, message: e.message, params: e.params })) });
    let result;
    const ac = new AbortController(); const timeout = setTimeout(() => ac.abort(new StudioError('E_TIMEOUT', `${id} exceeded ${def.timeout_ms} ms`)), def.timeout_ms);
    const onCancel = () => ac.abort(new StudioError('E_CANCELLED'));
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
    const { artifacts = [], warnings = [], value, session, tick } = result && result.__envelope ? result : { value: result };
    if (!vout(value)) return fail('E_INTERNAL', `${id} produced output that violates its own schema`, { errors: vout.errors.map((e) => ({ path: e.instancePath, message: e.message })) });
    return env({ ok: true, result: value, ...(artifacts.length ? { artifacts } : {}), ...(warnings.length ? { warnings } : {}), ...(session ? { session } : {}), ...(tick !== undefined ? { tick } : {}) });
  }
}

/** A handler may return withMeta(value, {artifacts, warnings, session, tick}) to fill envelope fields. */
export const withMeta = (value, meta = {}) => ({ __envelope: true, value, ...meta });
