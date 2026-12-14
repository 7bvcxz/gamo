// int64 on the wire (ADR-0004): decimal strings. Inside Node: BigInt. Range-checked both ways.
const MIN = -(2n ** 63n), MAX = 2n ** 63n - 1n;
export const INT64_RE = /^(0|-?[1-9][0-9]{0,18})$/;   // same as the envelope's pattern: no "-0", no leading zeros
export function parseInt64(s) {
  if (typeof s !== 'string' || !INT64_RE.test(s)) throw new TypeError(`not an int64 decimal string: ${JSON.stringify(s)}`);
  const v = BigInt(s); if (v < MIN || v > MAX) throw new RangeError(`int64 out of range: ${s}`); return v;
}
export function formatInt64(v) {
  const b = typeof v === 'bigint' ? v : (Number.isSafeInteger(v) ? BigInt(v) : (() => { throw new TypeError(`not a safe integer: ${v}`); })());
  if (b < MIN || b > MAX) throw new RangeError(`int64 out of range: ${b}`); return b.toString();
}
