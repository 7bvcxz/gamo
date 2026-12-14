import crypto from 'node:crypto';
// run-20261214T123456123Z-a1b2c3 : time to the millisecond, then 24 random bits. Ids made by one
// process are strictly increasing (a repeated millisecond is bumped), so sorting by id is sorting
// by creation; ids from different processes are unique by the random part.
let lastMs = 0;
export function newRunId(prefix = 'run', now = new Date()) {
  let ms = now.getTime(); if (ms <= lastMs) ms = lastMs + 1; lastMs = ms;
  const ts = new Date(ms).toISOString().replace(/[-:]/g, '').replace(/\.(\d{3})Z$/, '$1Z');
  return `${prefix}-${ts}-${crypto.randomBytes(3).toString('hex')}`;
}
export const RUN_ID_RE = /^[a-z]+-\d{8}T\d{9}Z-[0-9a-f]{6}$/;
