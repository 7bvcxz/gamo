// The journal of builds (builds/<project>/builds.jsonl, Step 26; re-review N4). One JSON line per event — a manifest
// recorded, a verification, a rehearsal, a release verdict — each carrying its sequence number (`seq`, from 1) and the
// SHA-256 of the line before it (`prev`; "genesis" for the first). A line appended again, edited, removed or moved
// breaks the chain where it stands, and the reader refuses the whole journal (E_CHECK_FAILED): an old passing line
// replayed after a newer failing one no longer supersedes it. Lines written before the chain (no `seq`) are ignored
// when they come first and refused after a chained line.
//
// The trust model is the QA journal's (src/features/qa/commands.mjs): these are checksums, not authentication. Whoever
// can write the Studio home can rewrite every line and every sealed record consistently; git, the audit log and the
// person who owns the home are the defence (architecture/RELEASE.md §2.5).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../../core/errors.mjs';

const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
export const GENESIS = 'genesis';

/** The chained lines of a journal file, or {broken: {line, why}}. */
export function readJournal(file) {
  if (!fs.existsSync(file)) return { lines: [], last: null, broken: null };
  const raw = fs.readFileSync(file, 'utf8').split('\n'); const lines = []; let prevText = null; let legacy = 0;
  for (let i = 0; i < raw.length; i++) {
    const text = raw[i]; if (!text) continue;
    let o; try { o = JSON.parse(text); } catch { return { lines: [], last: null, broken: { line: i + 1, why: 'not JSON' } }; }
    if (o === null || typeof o !== 'object' || Array.isArray(o)) return { lines: [], last: null, broken: { line: i + 1, why: 'not an object' } };
    if (o.seq === undefined) { if (lines.length) return { lines: [], last: null, broken: { line: i + 1, why: 'a line without a sequence number after the chain began' } }; legacy++; continue; }
    const want = lines.length + 1; const prev = prevText === null ? GENESIS : sha(prevText);
    if (o.seq !== want) return { lines: [], last: null, broken: { line: i + 1, why: `sequence number ${o.seq} where ${want} belongs (a line appended again, removed or moved)` } };
    if (o.prev !== prev) return { lines: [], last: null, broken: { line: i + 1, why: 'it does not follow the line before it (that line was edited, or this one moved)' } };
    lines.push(o); prevText = text;
  }
  return { lines, last: prevText, broken: null, legacy };
}
/** The journal's lines, or E_CHECK_FAILED when the chain is broken. */
export function journalLines(file) {
  const j = readJournal(file);
  if (j.broken) throw new StudioError('E_CHECK_FAILED', `the journal of builds ${path.basename(path.dirname(file))}/builds.jsonl is broken at line ${j.broken.line}: ${j.broken.why}; nothing in it is trusted (move it aside and build again)`, { journal: file, ...j.broken });
  return j.lines;
}
/** Append one event, chained to the last line. A broken journal is not extended. */
export function appendJournal(file, event) {
  const j = readJournal(file);
  if (j.broken) throw new StudioError('E_CHECK_FAILED', `the journal of builds is broken at line ${j.broken.line} (${j.broken.why}): not appended to`, { journal: file, ...j.broken });
  const line = JSON.stringify({ ...event, seq: j.lines.length + 1, prev: j.last === null ? GENESIS : sha(j.last) });
  fs.mkdirSync(path.dirname(file), { recursive: true }); fs.appendFileSync(file, `${line}\n`);
  return line;
}
