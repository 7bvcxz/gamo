// Studio <-> SDK wire protocol (ADR-0003, ARCHITECTURE §4.4 and §14): newline-delimited JSON.
//   runner -> gateway  hello {protocol, sdk, token, adapter, runtime, engine, capabilities}
//   gateway -> runner  welcome {protocol, session, gateway}
//   gateway -> runner  req {id, cmd, args}         ids are strings (S2a: numbers came back as floats)
//   runner -> gateway  res {id, ok, result | error}
//   runner -> gateway  evt {seq, event, frame, data}
import fs from 'node:fs';
import crypto from 'node:crypto';
import { createAjv } from '../registry/registry.mjs';

export const PROTOCOL_VERSION = '1.0';
export const MAX_LINE_BYTES = 1 << 20;
const helloSchema = JSON.parse(fs.readFileSync(new URL('../../architecture/contracts/hello.schema.json', import.meta.url), 'utf8'));
const validateHello = createAjv().compile(helloSchema);

export const encode = (msg) => JSON.stringify(msg) + '\n';

/** Splits a byte stream into JSON lines; malformed or oversized lines are reported, never thrown. */
export class LineDecoder {
  constructor(onMessage, onMalformed, { maxLine = MAX_LINE_BYTES } = {}) { this.buf = ''; this.onMessage = onMessage; this.onMalformed = onMalformed; this.maxLine = maxLine; }
  push(chunk) {
    this.buf += chunk.toString('utf8');
    for (;;) {
      const i = this.buf.indexOf('\n');
      if (i < 0) { if (this.buf.length > this.maxLine) { this.onMalformed({ reason: 'line too long', bytes: this.buf.length }); this.buf = ''; } return; }
      const line = this.buf.slice(0, i); this.buf = this.buf.slice(i + 1);
      if (!line.trim()) continue;
      let m; try { m = JSON.parse(line); } catch (e) { this.onMalformed({ reason: 'not JSON', line: line.slice(0, 200) }); continue; }
      if (!m || typeof m !== 'object' || typeof m.type !== 'string') { this.onMalformed({ reason: 'not a protocol message', line: line.slice(0, 200) }); continue; }
      this.onMessage(m);
    }
  }
}

/** Checks a hello: schema, constant-time token comparison, protocol major, SDK range. */
export const SDK_RANGE = '^0.2.0';   // the SDK versions this gateway speaks to (sdk/godot/studio/runner.gd SDK_VERSION)
export function checkHello(m, { token, sdkRange = SDK_RANGE }) {
  if (!validateHello(m)) return { ok: false, code: 'E_SCHEMA', reason: `hello does not match the contract: ${JSON.stringify(validateHello.errors?.slice(0, 3))}` };
  const a = Buffer.from(String(m.token)); const b = Buffer.from(token);
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return { ok: false, code: 'E_PERMISSION', reason: 'wrong session token' };
  if (m.protocol.split('.')[0] !== PROTOCOL_VERSION.split('.')[0]) return { ok: false, code: 'E_VERSION', reason: `protocol ${m.protocol}, gateway ${PROTOCOL_VERSION}` };
  if (!inRange(m.sdk, sdkRange)) return { ok: false, code: 'E_VERSION', reason: `SDK ${m.sdk} outside ${sdkRange}` };
  return { ok: true };
}

/** Minimal semver range: ^x.y.z (0.x: same minor), ~x.y.z, >=x.y.z, exact. */
export function inRange(v, range) {
  const p = (s) => s.split('.').map(Number);
  const m = /^(\^|~|>=)?(\d+\.\d+\.\d+)$/.exec(range); if (!m) return false;
  const [op, base] = [m[1] ?? '', p(m[2])]; const x = p(v);
  const ge = x[0] > base[0] || (x[0] === base[0] && (x[1] > base[1] || (x[1] === base[1] && x[2] >= base[2])));
  if (op === '>=') return ge;
  if (op === '~') return ge && x[0] === base[0] && x[1] === base[1];
  if (op === '^') return ge && x[0] === base[0] && (base[0] !== 0 || x[1] === base[1]);
  return x.join('.') === base.join('.');
}

/** Error codes a runner may answer with; anything else becomes E_RUNTIME (one list for native and Web). */
export const RUNNER_ERRORS = Object.freeze(new Set(['E_SCHEMA', 'E_UNKNOWN_COMMAND', 'E_UNSUPPORTED', 'E_SESSION', 'E_RUNTIME', 'E_PATH', 'E_TIMEOUT', 'E_TICK_PAST', 'E_CLOCK_GUARD', 'E_CLOCK_OVERRUN', 'E_CHECK_FAILED']));
