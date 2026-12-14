// The game clock's arithmetic (Step 08; CLOCK_CONTRACT §4, TIME_DOMAINS.md). Pure and exact: speeds
// are reduced rationals, the target is computed in integers (BigInt here, int64 in the SDK runner,
// which uses the same split formula so no product can overflow), and a reference model of the
// scheduler replays a sequence of wall instants, speed changes and pauses. The SDK runner's
// `target_ticks` is cross-checked against `targetTicks` (T-CLK-ACCUM).

export const SPEED_LIMITS = Object.freeze({ maxPart: 10000, min: [1, 1000], max: [1000, 1] });   // 1/1000x … 1000x

const gcd = (a, b) => { a = Math.abs(a); b = Math.abs(b); while (b) [a, b] = [b, a % b]; return a; };

/**
 * Parse a speed: "N", "N/D", a decimal ("0.25", "2.5"), "max", or "pause"/"0" (→ {pause:true}).
 * Returns {num, den, text} reduced, {max:true, text:'max'} or {pause:true, text:'0'}; throws RangeError.
 */
export function parseSpeed(input) {
  const s = String(input).trim();
  if (s === 'max') return { max: true, text: 'max' };
  if (s === 'pause' || s === '0' || s === '0/1') return { pause: true, text: '0' };
  let num; let den;
  let m;
  if ((m = /^([1-9][0-9]{0,9})(?:\/([1-9][0-9]{0,9}))?$/.exec(s))) { num = Number(m[1]); den = Number(m[2] ?? 1); }
  else if ((m = /^([0-9]{1,6})\.([0-9]{1,4})$/.exec(s))) { den = 10 ** m[2].length; num = Number(m[1]) * den + Number(m[2]); }
  else throw new RangeError(`speed ${JSON.stringify(s)} is not a rational (N, N/D, a decimal), max or pause`);
  if (num === 0) return { pause: true, text: '0' };
  const g = gcd(num, den); num /= g; den /= g;
  if (num > SPEED_LIMITS.maxPart || den > SPEED_LIMITS.maxPart) throw new RangeError(`speed ${s} = ${num}/${den}: numerator and denominator must be ≤ ${SPEED_LIMITS.maxPart} once reduced`);
  if (num * SPEED_LIMITS.min[1] < SPEED_LIMITS.min[0] * den) throw new RangeError(`speed ${s} is below 1/1000x`);
  if (num * SPEED_LIMITS.max[1] > SPEED_LIMITS.max[0] * den) throw new RangeError(`speed ${s} is above 1000x`);
  return { num, den, text: den === 1 ? String(num) : `${num}/${den}` };
}

/** floor(elapsedUs × rate × num / (den × 10^6)), exact for any int64 elapsed (BigInt). */
export function targetTicks(elapsedUs, rate, num, den) {
  const e = BigInt(elapsedUs); if (e < 0n) return 0n;
  return (e * BigInt(rate) * BigInt(num)) / (BigInt(den) * 1000000n);
}

/** The runner's int64 formula (split so no product exceeds rate·num·den·10^6 ≤ 10^17): must equal targetTicks. */
export function targetTicksSplit(elapsedUs, rate, num, den) {
  const e = BigInt(elapsedUs); const R = BigInt(rate) * BigInt(num); const D = BigInt(den) * 1000000n;
  return (e / D) * R + ((e % D) * R) / D;
}

/**
 * Reference scheduler (engine-fixed-step pacing, CLOCK_CONTRACT §4): replays events
 * [{at_us, kind: 'frame'|'speed'|'pause'|'resume', speed?}] and returns per-frame decisions.
 * A frame runs one tick when due > 0 (one tick per engine iteration); speed changes and resume
 * re-base the anchor; pause runs nothing and accrues no debt.
 */
export function simulate(events, { rate = 60, speed = '1' } = {}) {
  let sp = parseSpeed(speed); let anchor = null; let since = 0n; let executed = 0n; let paused = false; let rebasedDebt = 0n;
  const frames = [];
  for (const ev of events) {
    const at = BigInt(ev.at_us);
    if (anchor === null) anchor = at;
    if (ev.kind === 'speed') { const debt = sp.max ? 0n : targetTicks(at - anchor, rate, sp.num, sp.den) - since - 1n; if (debt > 0n) rebasedDebt += debt; sp = parseSpeed(ev.speed); anchor = at; since = 0n; continue; }
    if (ev.kind === 'pause') { paused = true; continue; }
    if (ev.kind === 'resume') { paused = false; anchor = at; since = 0n; continue; }
    let ran = false;
    if (!paused && !sp.pause) {
      const due = sp.max ? 1n : targetTicks(at - anchor, rate, sp.num, sp.den) - since;
      if (due > 0n) { executed += 1n; since += 1n; ran = true; }
    }
    frames.push({ at_us: String(at), ran, executed: String(executed) });
  }
  return { executed: String(executed), debt_rebased_ticks_total: String(rebasedDebt), frames };
}

/** Rational game seconds for a tick count at an integer rate: {num, den, text}. */
export function gameSeconds(ticks, rate) {
  const t = BigInt(ticks); const r = BigInt(rate); let a = t; let b = r; while (b) [a, b] = [b, a % b];
  const g = a || 1n; const num = t / g; const den = r / g;
  return { num: String(num), den: String(den), text: den === 1n ? String(num) : `${num}/${den}` };
}
