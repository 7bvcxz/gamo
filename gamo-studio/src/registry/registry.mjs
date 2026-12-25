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

// 0.2.0 (Step 32): a release needs a whole gate and a gate an adapter that was seen live; a fixture session takes only the game's own knobs. The first change of this
// number since Step 04: until then a client that pinned a version was protected from nothing (AUDIT L7). What moves it: FINAL_AUDIT.md §7
// 0.2.1 (Step 36): content.* also tells the game's own word, the numbers in code and what a fraction may lose; every game has `settings`. Nothing that worked is refused.
export const REGISTRY_VERSION = '0.2.1';
export const SIDE_EFFECTS = ['read', 'capture', 'input', 'control', 'authoring', 'fixture', 'destructive', 'release'];
export const DEFAULT_CEILING = Object.freeze(['read', 'capture', 'input', 'control']);

const defSchema = JSON.parse(fs.readFileSync(new URL('./definition.schema.json', import.meta.url), 'utf8'));
const envSchema = JSON.parse(fs.readFileSync(new URL('../../architecture/contracts/envelope.schema.json', import.meta.url), 'utf8'));

export function createAjv() {
  const ajv = new Ajv2020({ allErrors: true, strict: true, strictRequired: false, allowUnionTypes: true });
  ajv.addFormat('date-time', /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/);
  ajv.addFormat('int64', { type: 'string', validate: (s) => { try { parseInt64(s); return true; } catch { return false; } } });
  ajv.addKeyword({ keyword: 'x-unit', schemaType: 'string' });      // annotation: the unit of a number (ms, bytes, runs, ticks…)
  ajv.addKeyword({ keyword: 'x-open', schemaType: 'string' });      // annotation: why an input object accepts any key (the reason)
  return ajv;
}

export const ID_RE = /^[a-z][a-z0-9_]*(\.[a-z0-9_-]+)+$/;
/** Codes the registry itself produces for any command; a handler's own codes must be declared in `errors`. */
export const REGISTRY_LEVEL_ERRORS = Object.freeze(['E_SCHEMA', 'E_UNKNOWN_COMMAND', 'E_PERMISSION', 'E_UNSUPPORTED', 'E_VERSION', 'E_TIMEOUT', 'E_CANCELLED', 'E_INTERNAL']);
export const MAX_CALL_DEPTH = 4;
export const CANCEL_GRACE_MS = 5000;
/** How long a timed-out command that is inside a critical section (past its commit point) is waited for (Step 12 NEW-10). */
export const CRITICAL_GRACE_MS = 120000;

/**
 * Registry compatibility (ADR-0004 addendum, Step 04). A client names the registry version it was
 * built against. Same major is required; in 0.x every minor may break, so 0.x needs the same minor;
 * from 1.0 minors only add, so the registry's minor must be >= the client's. Patch never matters.
 */
export function compatible(registryVersion, clientVersion) {
  const p = (v) => { const m = /^(\d+)\.(\d+)\.(\d+)$/.exec(v ?? ''); return m ? m.slice(1).map(Number) : null; };
  const r = p(registryVersion); const c = p(clientVersion);
  if (!r) return { ok: false, reason: `the registry's own version is not semver: ${registryVersion}` };
  if (!c) return { ok: false, reason: `the client's version is not semver: ${clientVersion}` };
  if (r[0] !== c[0]) return { ok: false, reason: 'major versions differ' };
  if (r[0] === 0 && r[1] !== c[1]) return { ok: false, reason: '0.x: minor versions differ (0.x minors may break)' };
  if (r[1] < c[1]) return { ok: false, reason: 'the client expects commands added in a later minor' };
  return { ok: true };
}

const UNIT_SUFFIX = /(^|_)(ms|us|s|bytes|kb|mb|gb|days|ticks|frames|px|hz|fps|pct|count)$/;   // a unit name, or a unit suffix
const numeric = (s) => [].concat(s?.type ?? []).some((t) => t === 'number' || t === 'integer');

/**
 * Conformance of one definition beyond its JSON Schema (ADR-0004; T-REG-SCHEMA). Returns the list of
 * problems; registration refuses a definition with any. (Step 04 review M1, M7, L1.)
 *  - the input is an object, and every object in it is closed (`additionalProperties: false`), a
 *    typed map (`additionalProperties: <schema>`), or carries `x-open: "<why>"`;
 *  - every input property and array item states a type (or enum/const), or `x-open`;
 *  - no `$ref`, `$defs`, `definitions`, `patternProperties`, `$dynamicRef` (they would hide schemas from these checks);
 *  - every number in input and output — including numeric enums and consts — carries a unit (`x-unit`, or a unit name);
 *  - `authoring` commands are `revisioned`, require `expected_revision`, and list `E_REVISION`;
 *  - authoring, destructive and release commands support `--dry-run`;
 *  - every command that is not `read` states `idempotent` (true = repeating it with the same input changes nothing more);
 *  - session-bound commands list `E_SESSION`; commands allowed more than 30 s state `cancellable`.
 */
const FORBIDDEN_KEYWORDS = ['$ref', '$defs', 'definitions', 'patternProperties', '$dynamicRef', 'prefixItems', 'unevaluatedProperties', 'unevaluatedItems', 'dependentSchemas'];
export const MAX_RESULT_BYTES = 1 << 20;        // bounded output on every route (Step 06 review): big data belongs in artifacts
export function lintDefinition(def) {
  const problems = [];
  const isObjectSchema = (s) => [].concat(s?.type ?? []).includes('object') || !!s?.properties;
  const numericEnum = (s) => (s?.enum ?? []).some((v) => typeof v === 'number') || typeof s?.const === 'number';
  const walk = (s, at, where, name, isProperty) => {
    if (!s || typeof s !== 'object') return;
    for (const k of FORBIDDEN_KEYWORDS) if (k in s) problems.push(`${where}${at}: ${k} is not allowed in a command definition`);
    if ((numeric(s) || numericEnum(s)) && !s['x-unit'] && !(name && UNIT_SUFFIX.test(name))) problems.push(`${where}${at}: number without a unit (x-unit or a _ms/_bytes/… name)`);
    if (where === 'input') {
      if (s['x-open'] !== undefined && (typeof s['x-open'] !== 'string' || s['x-open'].trim().length < 8)) problems.push(`input${at}: x-open needs a reason (8+ characters)`);
      if ((s.anyOf || s.oneOf) && at !== '') problems.push(`input${at}: anyOf/oneOf only at the top level of an input (each branch naming required keys)`);
      if (at === '' && [...(s.anyOf ?? []), ...(s.oneOf ?? [])].some((b) => Object.keys(b).some((k) => k !== 'required'))) problems.push('input: top-level anyOf/oneOf branches may only list required keys');
      if (isProperty && s.type === undefined && s.enum === undefined && s.const === undefined && !s['x-open'] && !s.anyOf && !s.oneOf) problems.push(`input${at}: no type (state one, or x-open with the reason)`);
      if (isObjectSchema(s) && s.additionalProperties !== false && !(s.additionalProperties && typeof s.additionalProperties === 'object') && !s['x-open']) problems.push(`input${at}: object does not close its properties (additionalProperties: false, a typed map, or x-open with the reason)`);
    }
    for (const [k, v] of Object.entries(s.properties ?? {})) walk(v, `${at}.${k}`, where, k, true);
    if (s.items) walk(s.items, `${at}[]`, where, name, true);
    if (s.additionalProperties && typeof s.additionalProperties === 'object') walk(s.additionalProperties, `${at}.*`, where, name, true);
    for (const k of ['anyOf', 'oneOf', 'allOf']) (s[k] ?? []).forEach((x, i) => walk(x, `${at}/${k}${i}`, where, name, false));
  };
  walk(def.input, '', 'input', null, false); walk(def.output, '', 'output', null, false);
  if (def.input?.type !== 'object') problems.push('input: the top level must be an object schema (type: "object")');
  else if (def.input.additionalProperties !== false) problems.push('input: the top level must be a closed object (additionalProperties: false)');
  if (def.side_effect === 'authoring') {
    if (def.revisioned !== true) problems.push('authoring commands must be revisioned');
    if (!(def.input?.required ?? []).includes('expected_revision')) problems.push('authoring commands must require expected_revision');
    if (!(def.errors ?? []).includes('E_REVISION')) problems.push('authoring commands must list E_REVISION');
  }
  if (['authoring', 'destructive', 'release'].includes(def.side_effect) && def.dry_run !== true) problems.push(`${def.side_effect} commands must support --dry-run`);
  if (def.side_effect !== 'read' && typeof def.idempotent !== 'boolean') problems.push('commands that are not read must state idempotent');
  if (def.session === 'required' && !(def.errors ?? []).includes('E_SESSION')) problems.push('session-bound commands must list E_SESSION');
  if (def.timeout_ms > 30000 && typeof def.cancellable !== 'boolean') problems.push('commands allowed more than 30 s must state cancellable');
  return problems;
}

export class Registry {
  constructor({ version = REGISTRY_VERSION, capabilities = [], criticalGraceMs = CRITICAL_GRACE_MS, eager = true } = {}) {
    this.eager = eager; this.version = version; this.ajv = createAjv(); this.defs = new Map(); this.criticalGraceMs = criticalGraceMs;
    this.capabilities = new Set(capabilities);          // what `requires` is checked against when the caller does not say (review L10)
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
    // compiled without an $id, so a failed registration leaves nothing behind in Ajv's cache; and only when it is first asked for: a CLI call uses one of
    // some 230 commands, and compiling all of them was a third of its second (Step 32). `eager` (a test's registry, and the trial of a game's commands)
    // compiles at once and holds every example against its schema.
    const { ajv } = this; const mine = Object.freeze(structuredClone(def)); const made = {}; const lazy = (k, schema) => () => { try { return (made[k] ??= ajv.compile(schema)); } catch (e) { throw new TypeError(`${def.id}: schema does not compile: ${e.message}`); } };
    const entry = { def: mine, handler, vin: lazy('in', mine.input), vout: lazy('out', mine.output) };
    if (this.eager) {
      const vin = entry.vin(); const vout = entry.vout();
      def.examples.forEach((ex, i) => {
        if (!vin(ex.input)) throw new TypeError(`${def.id}: example ${i} input invalid: ${this.ajv.errorsText(vin.errors)}`);
        if ('output' in ex && !vout(ex.output)) throw new TypeError(`${def.id}: example ${i} output invalid: ${this.ajv.errorsText(vout.errors)}`);
      });
    }
    if (typeof handler !== 'function') throw new TypeError(`${def.id}: handler missing`);
    this.defs.set(def.id, Object.freeze(entry));
    return this;
  }

  /**
   * Commands that come from files (the games' manifests) are read again when the files changed: the daemon, an MCP server and an editor live longer than
   * the list of games does (Step 32's audit: a game made while the daemon ran had no commands in it until somebody restarted it). `look` is asked
   * before every answer about commands and before a game's command runs; it is a few `stat`s when nothing changed.
   */
  watch(look) { this.look = look; return this; }
  /** Forget the commands of the capabilities `which` names. A call under way keeps the definition it began with. */
  forget(which) { for (const [id, { def }] of this.defs) if (which(def.capability)) this.defs.delete(id); }

  list() { this.look?.(); return [...this.defs.values()].map(({ def }) => ({ id: def.id, version: def.version, summary: def.summary, side_effect: def.side_effect, session: def.session ?? 'none', capability: def.capability, dry_run: def.dry_run === true })).sort((a, b) => a.id.localeCompare(b.id)); }
  describe(id) { this.look?.(); const e = Object.hasOwn(Object.fromEntries(this.defs), id) ? this.defs.get(id) : null; if (!e) throw new StudioError('E_UNKNOWN_COMMAND', `no command ${id}`, { id }); return e.def; }
  ids() { this.look?.(); return [...this.defs.keys()].sort(); }

  /**
   * Run a command. `ctx`: { ceiling, requestId, registryVersion, capabilities, signal, dryRun, depth, renderer, … }
   * Never throws: every outcome is a valid envelope (review L3, L4).
   * Handlers get a read-only view of the registry and an `invoke` bound to the caller's ceiling and
   * one level deeper (review M4): a command can never run another command above its caller's class.
   */
  async invoke(id, input = {}, ctx = {}) {
    const started = new Date(); const t0 = performance.now(); const warnings0 = [];
    let requestId = ctx.requestId;
    if (requestId !== undefined && !(typeof requestId === 'string' && requestId.length >= 1 && requestId.length <= 128)) { warnings0.push('request_id ignored: it must be a string of 1–128 characters'); requestId = undefined; }
    requestId ??= `req-${started.getTime().toString(36)}-${Math.random().toString(36).slice(2, 8)}`;
    const command = typeof id === 'string' && ID_RE.test(id) ? id : 'registry.unknown'; if (/^(game|registry|capabilities)\./.test(command)) this.look?.();
    const timing = () => ({ started: started.toISOString(), wall_ms: Math.round((performance.now() - t0) * 1000) / 1000 });
    let renderer = typeof ctx.renderer === 'string' ? ctx.renderer : 'none';   // 'none' for commands without a runtime; session commands name theirs (review M3)
    const envOf = () => ({ ...envSnapshot(), renderer });
    const env = (fields) => {
      const e = { command, request_id: requestId, registry_version: this.version, ...(ctx.run ? { run: ctx.run } : {}), ...fields, timing: timing(), env: envOf() };
      if (this.validateEnvelope(e)) return e;
      // the fallback is valid by construction: every field is one this function controls
      return { ok: false, command, request_id: requestId, registry_version: this.version, error: { code: 'E_INTERNAL', message: 'the envelope did not validate', details: { errors: this.ajv.errorsText(this.validateEnvelope.errors).slice(0, 2000) } }, timing: e.timing, env: e.env };
    };
    const safeDetails = (d) => { if (d === undefined) return undefined; try { assertWireSafe(d); return d; } catch { let text; try { text = String(d); } catch { text = '[unprintable]'; } return { unserializable: true, text: text.slice(0, 2000) }; } };
    const fail = (code, message, details, extraWarnings = []) => {
      const w = [...warnings0, ...extraWarnings]; const d = safeDetails(details);
      return env({ ok: false, error: { code, message: String(message ?? ERROR_CODES[code]), ...(d !== undefined ? { details: d } : {}) }, ...(w.length ? { warnings: w } : {}) });
    };
    // the client's version is checked before anything else, so a mismatched client learns that first (review L7)
    if (ctx.registryVersion !== undefined) {
      const c = compatible(this.version, ctx.registryVersion);
      if (!c.ok) return fail('E_VERSION', `registry ${this.version} is not compatible with a client built for ${ctx.registryVersion}: ${c.reason}`, { registry: this.version, client: String(ctx.registryVersion), reason: c.reason, policy: COMPATIBILITY_POLICY });
    }
    const entry = typeof id === 'string' && this.defs.has(id) ? this.defs.get(id) : null;
    if (!entry) return fail('E_UNKNOWN_COMMAND', `no command ${String(id).slice(0, 200)}`, { id: String(id).slice(0, 200), hint: 'registry.list shows every command' });
    const { def, handler } = entry; let vin; let vout; try { vin = entry.vin(); vout = entry.vout(); } catch (e) { return fail('E_INTERNAL', e.message); }
    const depth = Number.isInteger(ctx.depth) && ctx.depth >= 0 ? ctx.depth : 0;   // a negative or odd depth is treated as the top
    if (depth > MAX_CALL_DEPTH) return fail('E_PERMISSION', `${id}: commands nested deeper than ${MAX_CALL_DEPTH} levels are refused`, { depth });
    const ceiling = (ctx.ceiling ?? DEFAULT_CEILING).filter((c) => SIDE_EFFECTS.includes(c));
    if (!ceiling.includes(def.side_effect)) return fail('E_PERMISSION', `${id} is a ${def.side_effect} command; this caller's ceiling is [${ceiling.join(', ')}]`, { side_effect: def.side_effect, ceiling, hint: `request it explicitly (--allow ${def.side_effect})` });
    if (ctx.dryRun && def.dry_run !== true) return fail('E_UNSUPPORTED', `${id} has no dry run; it would really run`, { hint: 'run it without --dry-run, or use a command that supports dry runs (registry.list shows dry_run)' });
    const have = ctx.capabilities ?? this.capabilities;
    const missing = (def.requires ?? []).filter((c) => !have.has(c));
    if (missing.length) return fail('E_UNSUPPORTED', `${id} needs ${missing.join(', ')}`, { missing });
    // client values must travel unchanged: a non-finite or unsafe number is the client's error, not Studio's (review H3)
    try { assertWireSafe(input); } catch (e) { if (e instanceof WireError) return fail('E_SCHEMA', `input for ${id} cannot travel as JSON unchanged: ${e.message}`, e.details); return fail('E_SCHEMA', `input for ${id} is not JSON`); }
    if (!vin(input)) return fail('E_SCHEMA', `input does not match ${id}`, { errors: vin.errors.map((e) => ({ path: e.instancePath, message: e.message, params: e.params })) });
    if (ctx.signal?.aborted) {
      if (def.cancellable === true) return fail('E_CANCELLED', `${id} was cancelled before it started`, { handler_stopped: true, started: false });
      warnings0.push(`cancel refused: ${id} is not cancellable; it ran to completion`);
    }
    // Timeout always ends the wait. A cancel ends it only for commands declared cancellable: their
    // handler gets the signal, and the registry waits up to CANCEL_GRACE_MS for it to stop and
    // reports what it observed (review M2). Others refuse the cancel with a warning.
    const ac = new AbortController();
    const timeout = setTimeout(() => ac.abort(new StudioError('E_TIMEOUT', `${id} exceeded ${def.timeout_ms} ms`, { timeout_ms: def.timeout_ms })), def.timeout_ms);
    const onCancel = () => { if (def.cancellable === true) ac.abort(new StudioError('E_CANCELLED', `${id} was cancelled`)); else warnings0.push(`cancel refused: ${id} is not cancellable; it ran to completion`); };
    ctx.signal?.addEventListener('abort', onCancel, { once: true });
    const view = Object.freeze({ version: this.version, list: () => this.list(), describe: (i) => this.describe(i), ids: () => this.ids() });
    // a nested call never exceeds the caller's ceiling, nor the class of the calling command: a read
    // command may only read, a capture command may read and capture (Step 04 delta)
    const byClass = def.side_effect === 'read' ? ['read'] : def.side_effect === 'capture' ? ['read', 'capture'] : ceiling;
    const nested = (i, inp, c = {}) => this.invoke(i, inp, { ...ctx, ...c, requestId: undefined, depth: depth + 1, signal: c.signal ?? ac.signal,
      ceiling: (c.ceiling ?? ceiling).filter((x) => ceiling.includes(x) && byClass.includes(x)) });
    let settled = false; let outcome = null; let result;
    // a critical section is work past its commit point (a checkpoint transaction under way): a timeout must not
    // answer "did not finish" over work that goes on to apply. The handler enters one with ctx.critical(what) and
    // leaves it with the function that returns.
    const critical = new Set();
    const enterCritical = (what = 'a critical section') => { const tok = { what }; critical.add(tok); return () => critical.delete(tok); };
    const handlerP = Promise.resolve().then(() => handler(input, { ...ctx, signal: ac.signal, requestId, depth, registry: view, invoke: nested, critical: enterCritical }));
    handlerP.then((v) => { settled = true; outcome = { ok: true, v }; }, (e) => { settled = true; outcome = { ok: false, e }; });
    try {
      result = await Promise.race([handlerP, new Promise((_, rej) => ac.signal.addEventListener('abort', () => rej(ac.signal.reason), { once: true }))]);
    } catch (e) {
      clearTimeout(timeout); ctx.signal?.removeEventListener('abort', onCancel);
      if (ac.signal.aborted && e === ac.signal.reason) {
        if ((e.code === 'E_TIMEOUT' || e.code === 'E_CANCELLED') && critical.size > 0) {
          // past the commit point when the time ran out or a cancel came: wait for the work and report what really happened
          // (Step 12 delta-4: a cancel answered E_CANCELLED after its 5 s grace while the transaction went on)
          const what = [...critical].map((t) => t.what).join(', ');
          const t1 = performance.now();
          await Promise.race([handlerP.catch(() => {}), new Promise((ok) => setTimeout(ok, this.criticalGraceMs))]);
          if (!settled) return fail(e.code, `${e.message}, inside ${what}, which did not finish within ${this.criticalGraceMs} ms more: its outcome is unknown`, { ...(e.details ?? {}), applied: 'unknown', critical: what });
          if (!outcome.ok) return this.#handlerError(outcome.e, def, id, fail);
          result = outcome.v; warnings0.push(`${id} ${e.code === 'E_CANCELLED' ? 'was cancelled' : `reached its ${def.timeout_ms} ms timeout`} inside ${what}, which had already started; it finished ${Math.round(performance.now() - t1)} ms later and this is its real result`);
        } else if (e.code === 'E_CANCELLED') {
          await Promise.race([handlerP.catch(() => {}), new Promise((ok) => setTimeout(ok, CANCEL_GRACE_MS))]);
          // the work finished anyway: report what happened, never "cancelled" over a result (Step 04 delta D2)
          if (settled && outcome.ok) { result = outcome.v; warnings0.push(`cancel arrived after ${id} had done its work; the result is kept`); }
          else if (settled && !(outcome.e === ac.signal.reason || outcome.e?.name === 'AbortError' || outcome.e?.code === 'E_CANCELLED')) return this.#handlerError(outcome.e, def, id, fail);
          else return fail('E_CANCELLED', e.message, { handler_stopped: settled });
        } else return fail(e.code, e.message, { ...(e.details ?? {}), handler_stopped: settled ? true : (def.cancellable === true ? 'signalled' : false) });
      } else return this.#handlerError(e, def, id, fail);
    }
    if (result === undefined && outcome?.ok) result = outcome.v;
    clearTimeout(timeout); ctx.signal?.removeEventListener('abort', onCancel);
    const { artifacts = [], warnings: w = [], value, session, tick, run, renderer: r } = result && result.__envelope ? result : { value: result };
    if (typeof r === 'string' && r) renderer = r;
    const warnings = [...warnings0, ...w];
    const wall = performance.now() - t0;
    if (wall > def.timeout_ms) warnings.push(`${id} ran ${Math.round(wall)} ms, past its ${def.timeout_ms} ms timeout (synchronous work cannot be pre-empted; the result is kept)`);
    try { assertWireSafe(value); } catch (e) { if (e instanceof WireError) return fail('E_INTERNAL', `${id} produced output that cannot travel as JSON unchanged: ${e.message}`, e.details, warnings.slice(warnings0.length)); throw e; }
    if (!vout(value)) return fail('E_INTERNAL', `${id} produced output that violates its own schema`, { errors: vout.errors.map((e) => ({ path: e.instancePath, message: e.message })) }, warnings.slice(warnings0.length));
    const bytes = Buffer.byteLength(JSON.stringify(value));
    if (bytes > MAX_RESULT_BYTES) return fail('E_INTERNAL', `${id} returned ${bytes} bytes; results are bounded to ${MAX_RESULT_BYTES} bytes — large data belongs in artifacts`, { bytes, limit: MAX_RESULT_BYTES }, warnings.slice(warnings0.length));
    const envRun = ctx.run ?? run;
    for (const a of artifacts) {
      if (a?.id !== `sha256:${a?.sha256}` || (envRun && a.run !== envRun)) return fail('E_INTERNAL', `${id} returned an artifact descriptor that does not name its content or its run`, { artifact: a, run: envRun ?? null });
    }
    return env({ ok: true, result: value, ...(run && !ctx.run ? { run } : {}), ...(artifacts.length ? { artifacts } : {}), ...(warnings.length ? { warnings } : {}), ...(session ? { session } : {}), ...(tick !== undefined ? { tick } : {}) });
  }

  #handlerError(e, def, id, fail) {
    if (e instanceof StudioError) {
      if (!REGISTRY_LEVEL_ERRORS.includes(e.code) && !(def.errors ?? []).includes(e.code)) return fail('E_INTERNAL', `${id} failed with ${e.code}, which it does not declare (a Studio defect)`, { original_code: e.code, original_message: e.message, original_details: e.details });
      return fail(e.code, e.message, e.details);
    }
    return fail('E_INTERNAL', String(e?.message ?? e), { stack: String(e?.stack ?? '').split('\n').slice(0, 4) });
  }
}

export const COMPATIBILITY_POLICY = 'ADR-0004 addendum: same major; in 0.x the same minor; from 1.0 the registry minor >= the client minor; patch versions never matter';

/** A handler may return withMeta(value, {artifacts, warnings, session, tick, run, renderer}) to fill envelope fields. */
export const withMeta = (value, meta = {}) => ({ __envelope: true, value, ...meta });
