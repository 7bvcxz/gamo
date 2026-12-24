// What an input entry must be to be sent (Step 29 review F12), the same for input.gesture and input.batch.

/** What a gesture lacks or has too much of, or null: a key needs its name, a click or a touch its place (one without landed at 0,0), and an action is neither (Step 29 review F12). */
export function gestureProblem(x) {
  if (x.kind === 'drag' && (x.action !== undefined || x.device === 'key' || !x.to)) return x.to ? 'is a drag of something that has no place' : 'is a drag with nowhere to go (to: x and y)';
  if (x.to !== undefined && x.kind !== 'drag') return `has somewhere to go (to) and is a ${x.kind ?? 'tap'}, not a drag`;
  const extra = (names) => names.filter((n) => x[n] !== undefined);
  if (x.action !== undefined) { const e = extra(['key', 'x', 'y', 'index']); return e.length ? `is an action and also has ${e.join(', ')}` : null; }
  if (x.device === 'key') { if (x.key === undefined) return 'is a key press with no key'; const e = extra(['x', 'y', 'index']); return e.length ? `is a key press and also has ${e.join(', ')}` : null; }
  if (x.x === undefined || x.y === undefined) return `is a ${x.device === 'touch' ? 'touch' : 'click'} with no place (x and y)`;
  const e = extra(x.device === 'touch' ? ['key'] : ['key', 'index']); return e.length ? `is a ${x.device === 'touch' ? 'touch' : 'click'} and also has ${e.join(', ')}` : null;
}

/** Ticks a drag takes when none are given: a fifth of a second at 60 a second. */
export const DRAG_TICKS = 12;
/** A gesture as the runner takes it. A drag (Step 30) becomes a hold with a move at every tick between its press and its release, in a straight line and at an even pace; the release is where it was going. */
export function gestureForRunner(x) {
  if (x.kind !== 'drag') return x;
  const { to, ...rest } = x; const n = Math.max(2, x.hold_ticks ?? DRAG_TICKS); const moves = [];
  for (let i = 1; i < n; i++) { const k = i / (n - 1); moves.push([i, x.x + (to.x - x.x) * k, x.y + (to.y - x.y) * k]); }
  return { ...rest, kind: 'hold', hold_ticks: n, moves };
}
