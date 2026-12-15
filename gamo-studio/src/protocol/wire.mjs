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
  // bytes, not characters (Step 11 delta NEW-2): the line limit is a byte limit, and a multi-byte character
  // split across chunks is only decoded once its line is complete
  constructor(onMessage, onMalformed, { maxLine = MAX_LINE_BYTES } = {}) { this.parts = []; this.size = 0; this.onMessage = onMessage; this.onMalformed = onMalformed; this.maxLine = maxLine; this.skipping = false; }
  push(chunk) {
    let b = Buffer.isBuffer(chunk) ? chunk : Buffer.from(String(chunk), 'utf8');
    for (;;) {
      const i = b.indexOf(0x0a);
      if (i < 0) {
        if (this.skipping) return;
        this.parts.push(b); this.size += b.length;
        if (this.size > this.maxLine) { this.onMalformed({ reason: 'line too long', bytes: this.size }); this.parts = []; this.size = 0; this.skipping = true; }
        return;
      }
      const head = b.subarray(0, i); b = b.subarray(i + 1);
      if (this.skipping) { this.skipping = false; continue; }
      const bytes = this.size + head.length;
      const line = (this.parts.length ? Buffer.concat([...this.parts, head]) : head).toString('utf8'); this.parts = []; this.size = 0;
      if (bytes > this.maxLine) { this.onMalformed({ reason: 'line too long', bytes }); continue; }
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
export const RUNNER_ERRORS = Object.freeze(new Set(['E_SCHEMA', 'E_UNKNOWN_COMMAND', 'E_UNSUPPORTED', 'E_SESSION', 'E_RUNTIME', 'E_PATH', 'E_TIMEOUT', 'E_TICK_PAST', 'E_CLOCK_GUARD', 'E_CLOCK_OVERRUN', 'E_CHECK_FAILED', 'E_PERMISSION']));
