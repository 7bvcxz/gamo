// Step 32 (#228): T-TRACE — every requirement of the owner, of the contract and of every step cites what proves it or says that it is open; every
// citation exists; TRACEABILITY.md is what its data says. A test renamed or an acceptance tool dropped fails here, by the requirement it proved.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { problems, readTraceability, render, knownTests, parts } from '../../tools/docs/traceability.mjs';

test('T-TRACE: every requirement cites a proof that exists, or says that it is open', () => {
  const doc = readTraceability(); assert.deepEqual(problems(doc), []); assert.equal(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'TRACEABILITY.md'), 'utf8'), render(doc), 'run node tools/docs/traceability.mjs');
  assert.deepEqual(doc.steps.map((s) => s.issue), Array.from({ length: 38 }, (_, i) => 196 + i), 'every step from 00 to 36, the documentation portal (11*) and this audit'); assert.equal(parts(doc)[0].clauses.length, 17);
  const bad = structuredClone(doc); bad.steps[3].clauses[0].tests = ['NO-SUCH-TEST']; bad.steps[4].clauses[0] = { asks: 'nothing' }; bad.steps[5].clauses[0].runs = ['no-such-tool.mjs']; bad.owner[0].docs = ['architecture/NONE.md'];
  const said = problems(bad).join('\n'); for (const w of [/no test T-NO-SUCH-TEST/, /Step 04: "nothing": nothing proves it/, /no acceptance tool no-such-tool/, /no document architecture\/NONE\.md/]) assert.match(said, w); assert.equal(knownTests().has('T-NO-SUCH-TEST'), false, 'this file names it, and no test is called so');
});
