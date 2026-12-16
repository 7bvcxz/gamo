// The wire form of command input and output (ADR-0004): JSON whose numbers are finite and whose
// integers are exactly representable. JSON.parse would silently round 9007199254740993 to
// 9007199254740992; parseWire reads each number's source text and refuses an integer literal
// outside ±(2^53−1) (send it as an int64 decimal string) and any number literal that does not
// survive the round trip (e.g. 1e400 → Infinity). assertWireSafe checks values going out.
export class WireError extends Error {
  constructor(message, details) { super(message); this.code = 'E_SCHEMA'; this.details = details; }
}

export function parseWire(text) {
  let parsed;
  try {
    parsed = JSON.parse(text, function (key, value, context) {
      if (typeof value === 'number') {
        const src = context?.source;
        if (!Number.isFinite(value)) throw new WireError(`number ${src} is not finite`, { key, source: src });
        // any spelling (1e16, 9007199254740993.0) whose value is an integer beyond the safe range is refused (review H3)
        if (Number.isInteger(value) && !Number.isSafeInteger(value)) throw new WireError(`integer ${src ?? value} exceeds 2^53−1; send it as a decimal string (int64)`, { key, source: src });
        if (value === 0 && src !== undefined && /[1-9]/.test(src.split(/[eE]/)[0])) throw new WireError(`number ${src} underflows to 0`, { key, source: src });
      }
      return value;
    });
  } catch (e) {
    if (e instanceof WireError) throw e;
    throw new WireError(`not valid JSON: ${e.message}`);
  }
  return parsed;
}

/** Throws WireError at the first value that cannot travel as JSON unchanged. Returns the path list checked. */
export function assertWireSafe(value, at = '$', seen = new WeakSet()) {
  if (value === null || typeof value === 'boolean' || typeof value === 'string') return;
  if (typeof value === 'object') { if (seen.has(value)) throw new WireError(`cyclic value at ${at}`, { at }); seen.add(value); }
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new WireError(`non-finite number at ${at}`, { at, value: String(value) });
    if (Number.isInteger(value) && !Number.isSafeInteger(value)) throw new WireError(`unsafe integer at ${at}; use an int64 string`, { at, value: String(value) });
    return;
  }
  if (Array.isArray(value)) { value.forEach((v, i) => assertWireSafe(v, `${at}[${i}]`, seen)); seen.delete(value); return; }
  if (typeof value === 'object') { for (const [k, v] of Object.entries(value)) if (v !== undefined) assertWireSafe(v, `${at}.${k}`, seen); seen.delete(value); return; }
  throw new WireError(`${typeof value} cannot travel as JSON (at ${at})`, { at });
}

/**
 * How deep a message may nest (objects and arrays). Every walker over an input — JSON.stringify, the schema check, the
 * front ends' policy — is recursive, and a value nested tens of thousands deep (a few hundred KB) overflows the stack:
 * one such message killed gstudio-mcp (Step 25 review F-2). No command's input comes near this depth.
 */
export const MAX_JSON_DEPTH = 100;
/** Whether a parsed value nests deeper than `max` (iterative: it cannot overflow the stack itself). */
export function jsonDeeperThan(value, max = MAX_JSON_DEPTH) {
  const stack = [[value, 1]];
  while (stack.length) {
    const [v, d] = stack.pop();
    if (!v || typeof v !== 'object') continue;
    if (d > max) return true;
    for (const x of Array.isArray(v) ? v : Object.values(v)) if (x && typeof x === 'object') stack.push([x, d + 1]);
  }
  return false;
}
