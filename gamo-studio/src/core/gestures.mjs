// What an input entry must be to be sent (Step 29 review F12), the same for input.gesture and input.batch.

/** What a gesture lacks or has too much of, or null: a key needs its name, a click or a touch its place (one without landed at 0,0), and an action is neither (Step 29 review F12). */
export function gestureProblem(x) {
  const extra = (names) => names.filter((n) => x[n] !== undefined);
  if (x.action !== undefined) { const e = extra(['key', 'x', 'y', 'index']); return e.length ? `is an action and also has ${e.join(', ')}` : null; }
  if (x.device === 'key') { if (x.key === undefined) return 'is a key press with no key'; const e = extra(['x', 'y', 'index']); return e.length ? `is a key press and also has ${e.join(', ')}` : null; }
  if (x.x === undefined || x.y === undefined) return `is a ${x.device === 'touch' ? 'touch' : 'click'} with no place (x and y)`;
  const e = extra(x.device === 'touch' ? ['key'] : ['key', 'index']); return e.length ? `is a ${x.device === 'touch' ? 'touch' : 'click'} and also has ${e.join(', ')}` : null;
}
