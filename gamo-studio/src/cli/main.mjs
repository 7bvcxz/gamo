// gstudio — the CLI front end (ADR-0011, Step 06). It has no actions of its own: every invocation
// becomes one registry command, and its envelope goes to stdout (pretty JSON, or one line with
// --ndjson). Input: --json '<object>' and/or --<key> <value> flags (kebab-case → snake_case, typed by
// the command's input schema), plus positionals named by the definition's `cli.positional`.
// Exit code = ADR-0011 mapping of the envelope; diagnostics and progress go to stderr; nothing ever
// prompts. Stateful commands (sessions, jobs, batches) go to the gateway daemon when it runs.
// Every invocation is appended to $GAMO_STUDIO_HOME/logs/commands.ndjson (unless --no-log); that
// log replays as a batch: `gstudio batch <log> --allow …`.
import { buildRegistry, studioHome } from '../gateway/compose.mjs';
import { readText, appendCommandLog, appendGrantLog, writeVerified, readLocal } from './io.mjs';
import { loggedInput } from '../core/cmdlog.mjs';
import { exitCodeFor } from '../core/errors.mjs';
import { SIDE_EFFECTS, DEFAULT_CEILING, REGISTRY_VERSION } from '../registry/registry.mjs';
import { parseWire, WireError } from '../core/wirejson.mjs';
import { envSnapshot } from '../core/envsnap.mjs';
import { daemonInfo, callDaemon } from '../gateway/daemon.mjs';
import { helpText, overviewText } from './help.mjs';

export const ALIASES = Object.freeze({ doctor: 'doctor.run', inventory: 'workspace.inventory', commands: 'registry.list', describe: 'registry.describe', batch: 'batch.run', version: 'studio.version' });
const CLI_FLAGS = new Set(['--help', '-h', '--json', '--allow', '--registry-version', '--stream', '--ndjson', '--dry-run', '--no-log', '--output']);

class UsageError extends Error {}

/**
 * Flag text → typed value, by strict grammars (review H3): integers are decimal and safe, numbers are
 * JSON number literals that stay finite and do not underflow; anything else is left as a string so the
 * schema refuses it (E_SCHEMA). An empty or blank value is never a number.
 */
const INT_TEXT = /^-?(0|[1-9][0-9]*)$/;
const NUM_TEXT = /^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?$/;
export function coerce(value, schema) {
  if (value === true) return true;
  const types = [].concat(schema?.type ?? []);
  if (types.includes('integer') && INT_TEXT.test(value) && value !== '-0') { const n = Number(value); if (Number.isSafeInteger(n)) return n; }
  if (types.includes('number') && NUM_TEXT.test(value) && value !== '-0') { const n = Number(value); if (Number.isFinite(n) && !(n === 0 && /[1-9]/.test(value.split(/[eE]/)[0])) && !(Number.isInteger(n) && !Number.isSafeInteger(n))) return n; }
  if (types.includes('boolean')) { if (value === 'true') return true; if (value === 'false') return false; }
  if (types.includes('array')) return value.split(',');
  return value;
}

/** NDJSON steps for `gstudio batch <file|->`: one command per line; blank lines and # comments skipped. */
export function readSteps(file) {
  let text; try { text = readText(file); } catch (e) { throw new UsageError(`cannot read ${file}: ${e.code ?? e.message}`); }
  return text.split('\n').map((l, i) => [l.trim(), i + 1]).filter(([l]) => l && !l.startsWith('#')).map(([l, n]) => {
    try { return parseWire(l); } catch (e) { throw new UsageError(`${file}:${n}: ${e.message}`); }
  });
}

export function parseArgs(argv, reg) {
  const [first, ...rest] = argv;
  const id = Object.hasOwn(ALIASES, first) ? ALIASES[first] : first;     // never through the prototype (review M5)
  const out = { id, input: {}, allow: [], help: false, registryVersion: undefined, stream: false, ndjson: false, dryRun: false, log: true, output: null };
  let def = null; try { def = reg.describe(id); } catch {}
  const props = def?.input?.properties ?? {};
  const positional = [...(def?.cli?.positional ?? [])];
  for (let i = 0; i < rest.length; i++) {
    const a = rest[i];
    const need = () => { if (i + 1 >= rest.length || /^--[a-z]/.test(rest[i + 1])) throw new UsageError(`${a} needs a value`); return rest[++i]; };
    if (a === '--help' || a === '-h') { out.help = true; continue; }
    if (a === '--json') {
      const v = parseWire(need()); if (!v || typeof v !== 'object' || Array.isArray(v)) throw new UsageError('--json must be a JSON object');
      for (const k of Object.keys(v)) { if (k in out.input) throw new UsageError(`${k} given twice`); out.input[k] = v[k]; }   // never a silent override, in either order
      continue;
    }   // refuses unsafe integers (send int64 as strings)
    if (a === '--allow') { out.allow.push(...need().split(',')); continue; }
    if (a === '--registry-version') { out.registryVersion = need(); continue; }
    if (a === '--stream') { out.stream = true; continue; }
    if (a === '--ndjson') { out.ndjson = true; continue; }
    if (a === '--dry-run' && !('dry_run' in props)) { out.dryRun = true; continue; }
    if (a === '--no-log') { out.log = false; continue; }
    if (a === '--output' && id === 'artifact.get') { out.output = need(); continue; }
    if (a.startsWith('--')) {
      const key = a.slice(2).replace(/-/g, '_');
      const next = rest[i + 1];
      const isFlag = next === undefined || (next.startsWith('--') && (CLI_FLAGS.has(next) || props[next.slice(2).replace(/-/g, '_')] !== undefined)) || props[key]?.type === 'boolean';
      if (key in out.input) throw new UsageError(`--${key.replace(/_/g, '-')} given twice`);
      // a switch may be written out (--overwrite true); it takes no other value (AUDIT L5)
      if (props[key]?.type === 'boolean' && (next === 'true' || next === 'false')) { out.input[key] = rest[++i] === 'true'; continue; }
      out.input[key] = coerce(isFlag ? true : rest[++i], props[key]);
      continue;
    }
    if (id === 'batch.run' && !out.input.steps) { out.input.steps = readSteps(a); continue; }
    if (positional.length) { const k = positional.shift(); if (k in out.input) throw new UsageError(`${k} given twice (as a flag and as a positional: "${a}")`); out.input[k] = coerce(a, props[k]); continue; }
    throw new UsageError(`"${a}" belongs to nothing: ${id} ${def ? `takes ${def.cli?.positional?.length ? `${def.cli.positional.join(', ')} without a name, and ` : ''}the rest as --name value (gstudio help ${id})` : 'is no command of this Studio (gstudio help)'}${/^--/.test(rest[i - 1] ?? '') && props[rest[i - 1].slice(2).replace(/-/g, '_')]?.type === 'boolean' ? `; ${rest[i - 1]} is a switch and takes no value but true or false` : ''}`);
  }
  return out;
}

function cliEnvelope(command, code, message, details) {
  return { ok: false, command: /^[a-z][a-z0-9_]*(\.[a-z0-9_-]+)+$/.test(command ?? '') ? command : 'cli.usage', request_id: `cli-${process.pid}-${Date.now()}`, registry_version: REGISTRY_VERSION,
    error: { code, message, ...(details !== undefined ? { details } : {}) }, timing: { started: new Date().toISOString(), wall_ms: 0 }, env: { ...envSnapshot(), renderer: 'none' } };
}

/** Ids a result created, recorded so a replayed log can map them to the ids of the replay (Step 06 review). */
function resultIds(env) {
  const r = env.ok && env.result && typeof env.result === 'object' ? env.result : {};
  const ids = {}; for (const k of ['session', 'run', 'job', 'id']) if (typeof r[k] === 'string') ids[k] = r[k];
  if (env.session) ids.session ??= env.session; if (env.run) ids.run ??= env.run;
  return ids;
}
function appendLog(args, env) {
  // the input whole when the call ran; its size and digest when it was refused before running or is too large (R-5)
  appendCommandLog(studioHome(), { at: new Date().toISOString(), command: args.id, ...loggedInput(args.input, env), allow: args.allow, ...(args.dryRun ? { dry_run: true } : {}), registry_version: REGISTRY_VERSION,
    ok: env.ok, code: env.ok ? null : env.error.code, request_id: env.request_id, result_ids: resultIds(env) });
}

/** artifact.get --output FILE: write the fetched bytes, after checking they hash to the descriptor. */
function saveArtifact(env, file, stderr) {
  const r = env.result; let buf;
  try { buf = r.content_base64 !== null ? Buffer.from(r.content_base64, 'base64') : readLocal(r.local_path); } catch (e) { return cliEnvelope('artifact.get', 'E_PATH', `cannot read ${r.local_path}: ${e.code ?? e.message}`); }
  const w = writeVerified(file, buf, r.artifact.sha256);
  if (!w.ok && w.reason === 'hash') return cliEnvelope('artifact.get', 'E_CHECK_FAILED', 'the bytes fetched do not hash to the artifact descriptor; nothing written', { expected: r.artifact.sha256, actual: w.sha256 });
  if (!w.ok) return cliEnvelope('artifact.get', 'E_PATH', `cannot write --output ${file}: ${w.message ?? w.reason}`, { output: file });
  stderr.write(`saved ${w.bytes} bytes to ${file} (sha256 ${w.sha256} verified)\n`);
  return env;
}

export async function main(argv, { stdout = process.stdout, stderr = process.stderr } = {}) {
  const reg = buildRegistry();
  const wantNdjson = argv.includes('--ndjson');          // honoured even when parsing fails (Step 06 review L-06-2)
  const print = (env, ndjson = wantNdjson) => stdout.write(ndjson ? JSON.stringify(env) + '\n' : JSON.stringify(env, null, 1) + '\n');
  if (argv[0] === '--version') argv = ['studio.version', ...argv.slice(1)];   // a registry command like any other (review H2)
  if (argv.length === 0) { stderr.write(overviewText(reg)); return 2; }
  if (argv[0] === 'help' || argv[0] === '--help' || argv[0] === '-h') {
    if (!argv[1]) { stdout.write(overviewText(reg)); return 0; }
    try { stdout.write(helpText(reg.describe(ALIASES[argv[1]] ?? argv[1]))); return 0; }
    catch { const e = cliEnvelope(argv[1], 'E_UNKNOWN_COMMAND', `no command ${argv[1]}`, { hint: 'gstudio help' }); print(e); return exitCodeFor(e); }
  }
  let args;
  try { args = parseArgs(argv, reg); }
  catch (e) {
    if (!(e instanceof WireError || e instanceof UsageError)) throw e;
    const env = cliEnvelope(ALIASES[argv[0]] ?? argv[0], 'E_SCHEMA', e.message, e.details); print(env); return exitCodeFor(env);
  }
  let def = null; try { def = reg.describe(args.id); } catch {}
  if (args.help) {
    if (!def) { const e = cliEnvelope(args.id, 'E_UNKNOWN_COMMAND', `no command ${args.id}`, { hint: 'gstudio help' }); print(e); return exitCodeFor(e); }
    stdout.write(helpText(def)); return 0;
  }
  const bad = args.allow.filter((c) => !SIDE_EFFECTS.includes(c));
  if (bad.length) { const e = cliEnvelope(args.id, 'E_SCHEMA', `--allow: unknown side-effect class ${bad.join(',')}`, { known: SIDE_EFFECTS }); print(e, args.ndjson); return exitCodeFor(e); }
  const ceiling = [...new Set([...DEFAULT_CEILING, ...args.allow])];
  const privileged = args.allow.filter((c) => !DEFAULT_CEILING.includes(c));
  if (privileged.length) {
    // every privileged grant is recorded, --no-log or not (Step 04 delta)
    try { appendGrantLog(studioHome(), { at: new Date().toISOString(), command: args.id, allow: privileged, dry_run: args.dryRun, pid: process.pid }); }
    catch (e) { const env = cliEnvelope(args.id, 'E_PATH', `privileged grants must be recorded and the grant log cannot be written: ${e.code ?? e.message}`); print(env, args.ndjson); return exitCodeFor(env); }
  }
  let env;
  if (def?.stateful && daemonInfo()) {
    // stateful commands run in the gateway daemon as jobs, so Ctrl-C can cancel them there
    let jobId = null; let cancelled = false;
    const onInt = () => { if (cancelled) process.exit(130); cancelled = true; stderr.write('cancelling…\n'); if (jobId) callDaemon('job.cancel', { input: { job: jobId } }).catch(() => {}); };
    process.on('SIGINT', onInt);
    try {
      env = await callDaemon(args.id, { input: args.input, allow: args.allow, registry_version: args.registryVersion, dry_run: args.dryRun, stream: true },
        // as long as the command itself may run, and a minute more (Step 18 review F7: a long scenario was cut at 11 min)
        { timeoutMs: (def.timeout_ms ?? 600000) + 60000, onProgress: (p) => { if (!jobId) { jobId = p.job; if (cancelled) callDaemon('job.cancel', { input: { job: jobId } }).catch(() => {}); } if (args.stream && p.message !== '__job') stderr.write(JSON.stringify(p) + '\n'); } });
    } catch (e) { env = e.studioCode ? cliEnvelope(args.id, e.studioCode, e.message) : cliEnvelope(args.id, 'E_SESSION', `the gateway daemon did not answer: ${e.message}`, { hint: 'gstudio daemon.status' }); }
    finally { process.off('SIGINT', onInt); }
  } else {
    const ac = new AbortController(); const onInt = () => { if (ac.signal.aborted) process.exit(130); stderr.write('cancelling…\n'); ac.abort(); };
    process.on('SIGINT', onInt);
    try { env = await reg.invoke(args.id, args.input, { ceiling, registryVersion: args.registryVersion, dryRun: args.dryRun, signal: ac.signal }); }
    finally { process.off('SIGINT', onInt); }
  }
  if (env.ok && args.output) env = saveArtifact(env, args.output, stderr);
  if (args.log && args.id !== 'batch.run') appendLog(args, env);
  print(env, args.ndjson);
  return exitCodeFor(env);
}
