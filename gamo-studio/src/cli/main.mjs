// gstudio — the CLI front end (ADR-0011). It has no actions of its own: every invocation becomes
// registry.invoke(<command id>, <input>), and the envelope goes to stdout as JSON. Input comes from
// --json '<object>' and/or --<key> <value> flags (kebab-case -> snake_case, values coerced by the
// command's input schema), plus positionals named by the definition's `cli.positional`.
// Exit code = ADR-0011 mapping of the envelope. Diagnostics (usage) go to stderr.
import { buildRegistry } from '../gateway/compose.mjs';
import { exitCodeFor } from '../core/errors.mjs';
import { SIDE_EFFECTS, DEFAULT_CEILING, REGISTRY_VERSION } from '../registry/registry.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT } from '../core/paths.mjs';
import { parseWire, WireError } from '../core/wirejson.mjs';
import { daemonInfo, callDaemon } from '../gateway/daemon.mjs';

export const ALIASES = Object.freeze({ doctor: 'doctor.run', inventory: 'workspace.inventory', commands: 'registry.list', describe: 'registry.describe' });

function coerce(value, schema) {
  const t = schema?.type;
  if (value === true) return true;
  if (t === 'integer') { if (!/^-?\d+$/.test(value)) return value; return Number(value); }
  if (t === 'number') { const n = Number(value); return Number.isFinite(n) ? n : value; }
  if (t === 'boolean') return value === 'true' ? true : value === 'false' ? false : value;
  if (t === 'array') return value.split(',');
  return value;
}

export function parseArgs(argv, reg) {
  const [first, ...rest] = argv;
  const id = ALIASES[first] ?? first;
  const out = { id, input: {}, allow: [], help: false, registryVersion: undefined, stream: false };
  let def = null; try { def = reg.describe(id); } catch {}
  const props = def?.input?.properties ?? {};
  const positional = [...(def?.cli?.positional ?? [])];
  for (let i = 0; i < rest.length; i++) {
    const a = rest[i];
    if (a === '--help' || a === '-h') { out.help = true; continue; }
    if (a === '--json') { Object.assign(out.input, parseWire(rest[++i])); continue; }   // refuses unsafe integers (send int64 as strings)
    if (a === '--allow') { out.allow.push(...rest[++i].split(',')); continue; }
    if (a === '--registry-version') { out.registryVersion = rest[++i]; continue; }
    if (a === '--stream') { out.stream = true; continue; }
    if (a.startsWith('--')) {
      const key = a.slice(2).replace(/-/g, '_');
      const next = rest[i + 1];
      const isFlag = next === undefined || next.startsWith('--') || props[key]?.type === 'boolean';
      out.input[key] = coerce(isFlag ? true : rest[++i], props[key]);
      continue;
    }
    if (positional.length) { const k = positional.shift(); out.input[k] = coerce(a, props[k]); continue; }
    out.input.__unexpected_positional = a;      // let schema validation reject it with E_SCHEMA
  }
  return out;
}

export async function main(argv, { stdout = process.stdout, stderr = process.stderr } = {}) {
  const reg = buildRegistry();
  if (argv[0] === '--version' || argv[0] === 'version') {
    const pkg = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'package.json'), 'utf8'));
    stdout.write(JSON.stringify({ studio_version: pkg.version, registry_version: REGISTRY_VERSION, node: process.versions.node, platform: process.platform }) + '\n');
    return 0;
  }
  if (argv.length === 0 || argv[0] === 'help' || argv[0] === '--help') {
    stderr.write('gstudio <command> [--json OBJ] [--key value ...] [--allow CLASS,...]\n' +
      `  every command: gstudio registry.list ; one command: gstudio <id> --help\n  aliases: ${Object.entries(ALIASES).map(([a, b]) => `${a}=${b}`).join(', ')}\n` +
      `  default ceiling: ${DEFAULT_CEILING.join(', ')}; side effects: ${SIDE_EFFECTS.join(', ')}\n`);
    return argv.length === 0 ? 2 : 0;
  }
  let args;
  try { args = parseArgs(argv, reg); }
  catch (e) {
    if (!(e instanceof WireError)) throw e;
    const env = { ok: false, command: ALIASES[argv[0]] ?? argv[0], request_id: 'cli-parse', registry_version: REGISTRY_VERSION, error: { code: 'E_SCHEMA', message: e.message, details: e.details }, timing: { started: new Date().toISOString(), wall_ms: 0 }, env: (await import('../core/envsnap.mjs')).envSnapshot() };
    stdout.write(JSON.stringify(env, null, 1) + '\n'); return exitCodeFor(env);
  }
  if (args.help) { const e = await reg.invoke('registry.describe', { id: args.id }); stdout.write(JSON.stringify(e, null, 1) + '\n'); return exitCodeFor(e); }
  const bad = args.allow.filter((c) => !SIDE_EFFECTS.includes(c));
  if (bad.length) { stderr.write(`--allow: unknown side-effect class ${bad.join(',')}\n`); return 2; }
  let def = null; try { def = reg.describe(args.id); } catch {}
  let env;
  if (def?.stateful && daemonInfo()) {
    // sessions and jobs live in the gateway daemon: forward the command, same envelope
    env = await callDaemon(args.id, { input: args.input, allow: args.allow, registry_version: args.registryVersion, stream: args.stream },
      { onProgress: args.stream ? (p) => stderr.write(JSON.stringify(p) + '\n') : null });
  } else env = await reg.invoke(args.id, args.input, { ceiling: [...new Set([...DEFAULT_CEILING, ...args.allow])], registryVersion: args.registryVersion });
  stdout.write(JSON.stringify(env, null, 1) + '\n');
  return exitCodeFor(env);
}
