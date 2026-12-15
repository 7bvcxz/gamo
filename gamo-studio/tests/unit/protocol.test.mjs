// Step 05: the runner handshake (hello/welcome) and the wire framing, without a runtime.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { checkHello, inRange, LineDecoder, encode } from '../../src/protocol/wire.mjs';
import { Gateway, MAX_RESULT_BYTES } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { tmp } from '../helpers/tmp.mjs';

const token = 'k'.repeat(48);
const hello = (over = {}) => ({ type: 'hello', protocol: '1.0', sdk: '0.2.0', token, adapter: { id: 'none', version: '0.0.0', game_commit: '' }, runtime: 'native-headless', ...over });

test('handshake: the right token and versions are welcomed; anything else is refused with a reason', () => {
  assert.deepEqual(checkHello(hello(), { token }), { ok: true });
  for (const [over, code] of [[{ token: 'x'.repeat(48) }, 'E_PERMISSION'], [{ token: 'short' }, 'E_SCHEMA'], [{ protocol: '2.0' }, 'E_SCHEMA'], [{ sdk: '0.3.0' }, 'E_VERSION'], [{ sdk: '0.1.9' }, 'E_VERSION'], [{ sdk: '1.0.0' }, 'E_VERSION'], [{ runtime: 'web-remote' }, 'E_SCHEMA'], [{ extra: 1 }, 'E_SCHEMA']]) {
    assert.equal(checkHello(hello(over), { token }).code, code, JSON.stringify(over));
  }
  assert.equal(checkHello({ ...hello(), protocol: '1.7' }, { token }).ok, true, 'a newer protocol minor is accepted');
});

test('SDK ranges: caret on 0.x pins the minor; tilde pins the minor; >= is open', () => {
  for (const [v, r, ok] of [['0.1.5', '^0.1.0', true], ['0.2.0', '^0.1.0', false], ['1.4.0', '^1.2.0', true], ['2.0.0', '^1.2.0', false], ['1.2.9', '~1.2.0', true], ['1.3.0', '~1.2.0', false], ['3.0.0', '>=1.0.0', true], ['0.9.0', '>=1.0.0', false], ['0.1.0', '0.1.0', true], ['0.1.1', '0.1.0', false]]) assert.equal(inRange(v, r), ok, `${v} ${r}`);
});

test('framing: lines split across chunks, garbage and oversized lines are reported, never thrown', () => {
  const got = []; const bad = [];
  const d = new LineDecoder((m) => got.push(m), (b) => bad.push(b.reason), { maxLine: 64 });
  const line = encode({ type: 'res', id: '1', ok: true });
  d.push(Buffer.from(line.slice(0, 5))); d.push(Buffer.from(line.slice(5) + 'not json\n{"no":"type"}\n'));
  d.push(Buffer.from('x'.repeat(100)));
  assert.deepEqual(got, [{ type: 'res', id: '1', ok: true }]);
  assert.deepEqual(bad, ['not JSON', 'not a protocol message', 'line too long']);
});

test('bounded output: a result above the gateway bound becomes an error that points at artifacts', async () => {
  const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-bound-') });
  const ok = await g.invoke('protocol.echo', { counts: ['1'], value: 'x'.repeat(1000) }); assert.equal(ok.ok, true);
  const big = await g.invoke('protocol.echo', { counts: ['1'], value: 'x'.repeat(MAX_RESULT_BYTES + 10) });
  assert.equal(big.ok, false); assert.equal(big.error.code, 'E_INTERNAL'); assert.match(big.error.message, /artifacts/);
});

test('a session is refused when the host has less memory than the toolchain requires (review F-L8)', async () => {
  const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-mem-'), minMemMb: 10 ** 9 });
  const e = await g.invoke('session.start', { project: 'gamo-studio-reference-sandbox' });
  assert.equal(e.error.code, 'E_SESSION'); assert.match(e.error.message, /memory/);
  assert.equal(g.sessions.size, 0, 'nothing was created');
});

test('LineDecoder counts bytes, not characters, and decodes a character split across chunks (Step 11 delta NEW-2)', async () => {
  const { LineDecoder } = await import('../../src/protocol/wire.mjs');
  const got = []; const bad = [];
  const d = new LineDecoder((m) => got.push(m), (x) => bad.push(x), { maxLine: 100 });
  const msg = Buffer.from(`${JSON.stringify({ type: 'res', text: '가'.repeat(40) })}\n`, 'utf8');   // 40 characters, 120 bytes of text
  d.push(msg); assert.equal(got.length, 0); assert.equal(bad[0]?.reason, 'line too long');
  const d2 = new LineDecoder((m) => got.push(m), (x) => bad.push(x), { maxLine: 1000 });
  const one = Buffer.from(`${JSON.stringify({ type: 'res', text: '가나' })}\n`, 'utf8'); const cut = one.indexOf(Buffer.from('나', 'utf8')) + 1;
  d2.push(one.subarray(0, cut)); d2.push(one.subarray(cut));
  assert.equal(got.at(-1).text, '가나');
});
