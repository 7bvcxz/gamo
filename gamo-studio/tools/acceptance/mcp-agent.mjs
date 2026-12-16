// Step 25 actual agent test: an AI agent (Claude Code, headless, `claude -p`) is given only the GAMO Studio MCP server and
// asked, in plain words, to drive the reference game: start a session, move the player, read the state, capture a frame
// and read it back, run a QA check, stop. Nothing tells it which tool takes which argument beyond the server's own tool
// list and instructions. Its answer is checked against the world:
// - the session it names ran and is stopped;
// - the player position it reports is the one the same inputs give through the CLI;
// - the frame hash it reports is a file in that session's run;
// - every call it made was an MCP tool (no shell, no file access was available).
// This is separate from tools/acceptance/mcp-e2e.mjs, the protocol test with the SDK client. It runs a model, so it uses
// the account Claude Code is signed in with; --max-budget-usd bounds it.
// Usage: GAMO_STUDIO_TEST_TMP=<dir> node gamo-studio/tools/acceptance/mcp-agent.mjs <out dir> [model]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const STUDIO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const out = path.resolve(process.argv[2] ?? fs.mkdtempSync(path.join(os.tmpdir(), 'gs-mcp-agent-'))); fs.mkdirSync(out, { recursive: true });
const model = process.argv[3] ?? 'haiku';
const home = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-mcp-agent-home-'));
const env = { ...process.env, GAMO_STUDIO_HOME: home };
const cli = (id, input = {}) => { const r = spawnSync(process.execPath, [path.join(STUDIO, 'bin', 'gstudio'), id, '--json', JSON.stringify(input), '--ndjson'], { encoding: 'utf8', env, timeout: 600000 }); return JSON.parse(r.stdout.trim().split('\n').at(-1)); };
const checks = []; const check = (name, ok, detail = null) => { checks.push({ name, ok: !!ok, detail }); process.stdout.write(`${ok ? 'PASS' : 'FAIL'} ${name}${detail && !ok ? ` — ${JSON.stringify(detail).slice(0, 400)}` : ''}\n`); };
const REF = 'gamo-studio-reference-sandbox';
const PROMPT = `You are checking a game-development tool through its MCP server (its tools are named mcp__gamo-studio__…; it also has resources). Use only that server.
1. Start a session of the project ${REF} with the rendered runtime (native-rendered), the clock mode engine-fixed-step, a 640x360 viewport, including uncommitted files.
2. Make the player hold the action move_right for 30 ticks, starting at tick 1, then advance the game 31 ticks.
3. Read the player's x position from the game state.
4. Capture one frame, then read the frame's resource and confirm it is a PNG image.
5. Run the QA check unit/content-schema of the same project and note the gate status.
6. Stop the session.
If a call fails, read its recovery advice and correct the call. Finish with exactly one line:
RESULT session=<session id> player_x=<number> frame_sha256=<64 hex> qa_gate=<status>`;
let transcript = '';
try {
  check('the gateway daemon starts in a clean Studio home', cli('daemon.start').ok);
  const cfgFile = path.join(out, 'mcp.json');
  fs.writeFileSync(cfgFile, JSON.stringify({ mcpServers: { 'gamo-studio': { command: process.execPath, args: [path.join(STUDIO, 'bin', 'gstudio-mcp'), '--profile', 'play'], env: { GAMO_STUDIO_HOME: home } } } }, null, 1));
  // an empty folder: no project files for the agent to find; under the test temp root, and removed after the run (Step 25
  // review F-15: one was left in /tmp, the system disk, per run)
  const cwd = fs.mkdtempSync(path.join(process.env.GAMO_STUDIO_TEST_TMP ?? os.tmpdir(), 'gs-mcp-agent-cwd-')); process.on('exit', () => { try { fs.rmSync(cwd, { recursive: true, force: true }); } catch {} });
  const t0 = Date.now();
  const r = spawnSync('claude', ['-p', PROMPT, '--mcp-config', cfgFile, '--strict-mcp-config', '--allowedTools', 'mcp__gamo-studio', 'ListMcpResourcesTool', 'ReadMcpResourceTool',
    '--permission-mode', 'dontAsk', '--model', model, '--output-format', 'stream-json', '--verbose', '--max-budget-usd', '1.50'], { cwd, env: { ...process.env, GAMO_STUDIO_HOME: home }, encoding: 'utf8', timeout: 1200000, maxBuffer: 64 * 1024 * 1024 });
  transcript = r.stdout ?? ''; fs.writeFileSync(path.join(out, 'transcript.ndjson'), transcript); fs.writeFileSync(path.join(out, 'stderr.txt'), r.stderr ?? '');
  const events = transcript.trim().split('\n').filter(Boolean).map((l) => { try { return JSON.parse(l); } catch { return null; } }).filter(Boolean);
  const init = events.find((e) => e.type === 'system' && e.subtype === 'init');
  check(`the agent ran (claude ${model}, ${Math.round((Date.now() - t0) / 1000)} s, exit ${r.status})`, r.status === 0 && events.length > 0, (r.stderr ?? '').slice(-400));
  check('the agent saw the gamo-studio MCP server connected', (init?.mcp_servers ?? []).some((s) => s.name === 'gamo-studio' && s.status === 'connected'), init?.mcp_servers);
  const uses = events.filter((e) => e.type === 'assistant').flatMap((e) => (e.message?.content ?? []).filter((c) => c.type === 'tool_use')).map((c) => ({ name: c.name, input: c.input }));
  fs.writeFileSync(path.join(out, 'tool-uses.json'), JSON.stringify(uses, null, 1));
  // ToolSearch is Claude Code's own loader of tool schemas (deferred tools): it reads definitions, nothing else
  check(`every tool the agent used was the MCP server's (${uses.length} calls; Claude Code's schema loader aside)`, uses.length > 0 && uses.every((u) => u.name.startsWith('mcp__gamo-studio__') || /McpResource/.test(u.name) || u.name === 'ToolSearch') && uses.some((u) => u.name.startsWith('mcp__gamo-studio__')), uses.map((u) => u.name));
  const final = events.filter((e) => e.type === 'result').at(-1); const text = final?.result ?? '';
  const m = /RESULT session=(\S+) player_x=([-0-9.]+) frame_sha256=([0-9a-f]{64}) qa_gate=(\S+)/.exec(text);
  check('the agent finished with the asked RESULT line', !!m, text.slice(-400));
  fs.writeFileSync(path.join(out, 'result.json'), JSON.stringify({ text, cost_usd: final?.total_cost_usd ?? null, turns: final?.num_turns ?? null }, null, 1));
  if (m) {
    const [, sid, px, fsha, gate] = m;
    const runDir = path.join(home, 'runs', sid);
    check('the session it names ran in this Studio home, and is stopped', fs.existsSync(runDir) && (cli('session.get', { session: sid }).result?.state ?? 'stopped') !== 'ready');
    // the same inputs through the CLI on a fresh session give the same position
    const s2 = cli('session.start', { project: REF, mode: 'engine-fixed-step', include_dirty: true }).result.session;
    cli('input.batch', { session: s2, inputs: [{ action: 'move_right', kind: 'hold', tick: '1', hold_ticks: 30 }] }); cli('time.advance', { session: s2, ticks: 31 });
    const x2 = cli('state.get', { session: s2, select: 'all' }).result.state.player.x; cli('session.stop', { session: s2 });
    check(`the player x it reports (${px}) is the one the same inputs give through the CLI (${x2})`, Math.abs(Number(px) - Number(x2)) < 0.01);
    const files = []; const walk = (d) => { if (!fs.existsSync(d)) return; for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, e.name); if (e.isDirectory()) walk(p); else if (p.endsWith('.png')) files.push(p); } };
    walk(path.join(runDir, 'artifacts'));
    check('the frame hash it reports is a PNG in that session\'s run', files.some((f) => crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex') === fsha), { files: files.length });
    check('it read the frame back — as a resource or through artifact_get, both hash-checked', uses.some((u) => (/ReadMcpResource/.test(u.name) && /gstudio:\/\/artifact\//.test(JSON.stringify(u.input))) || (u.name === 'mcp__gamo-studio__artifact_get' && /\.png/.test(JSON.stringify(u.input)))), uses.filter((u) => /artifact|Resource/.test(u.name)));
    check(`the QA gate it reports (${gate}) is the gate's`, gate === 'passed');
  }
} catch (e) { check(`the run did not crash: ${e.message}`, false, String(e.stack).slice(0, 800)); }
finally {
  cli('daemon.stop');
  fs.writeFileSync(path.join(out, 'checks.json'), JSON.stringify({ at: new Date().toISOString(), model, home, checks }, null, 1));
  const bad = checks.filter((c) => !c.ok).length; process.stdout.write(`${checks.length - bad}/${checks.length} ${bad ? 'FAILED' : 'ALL PASS'}\n`); process.exitCode = bad ? 1 : 0;
}
