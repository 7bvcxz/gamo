// GAMO Studio Editor (Step 23): a client of the editor server. Every action is a registry command sent to /api/invoke;
// the answer carries the CLI invocation that does the same. Nothing here simulates or renders the game: the preview is
// the runtime's own captured frame.
'use strict';
const $ = (id) => document.getElementById(id);
const token = new URLSearchParams(location.hash.slice(1)).get('token') ?? sessionStorage.getItem('studio-token') ?? '';
if (token) { sessionStorage.setItem('studio-token', token); history.replaceState(null, '', location.pathname); }
const H = { 'Content-Type': 'application/json', 'X-Studio-Token': token };
const state = { session: null, sessions: [], commands: new Map(), health: null, live: null, seq: 0, events: [], failures: 0 };

function say(msg, bad = false) { const s = $('status'); s.textContent = msg; s.classList.toggle('bad', bad); }
function hint(err) {
  const c = err?.code;
  if (c === 'E_REVISION') return ' — the data changed since you read it: read it again and retry';
  if (c === 'E_PERMISSION') return ' — not allowed here (see the mode, or attach the session)';
  if (c === 'E_UNSUPPORTED') return ' — this game or runtime does not support it';
  if (c === 'E_SESSION') return ' — the session or the gateway is gone: check the gateway and the sessions list';
  return '';
}
async function api(pathname, opts = {}) {
  const r = await fetch(pathname, { ...opts, headers: { ...H, ...(opts.headers ?? {}) } });
  if (r.headers.get('Content-Type')?.startsWith('image/')) return { ok: r.ok, blob: await r.blob(), tick: r.headers.get('X-Studio-Tick') };
  return r.json();
}
/** Run a registry command through the editor server; show its CLI and its answer. */
async function run(id, input = {}, { quiet = false } = {}) {
  const env = await api('/api/invoke', { method: 'POST', body: JSON.stringify({ id, input }) });
  if (!quiet) $('cli').textContent = env.cli ?? '';
  if (!quiet) $('out').textContent = JSON.stringify(env.ok ? env.result : env.error, null, 1);
  if (!env.ok) say(`${id}: ${env.error?.code} ${env.error?.message ?? ''}${hint(env.error)}`, true); else if (!quiet) say(`${id}: ok`);
  return env;
}

// ---- health, offline and reconnect ------------------------------------------------------------------------------
async function health() {
  try {
    const h = await api('/api/health'); state.health = h; state.failures = 0;
    $('mode').textContent = h.mode === 'write' ? 'write' : 'read-only'; $('daemon').textContent = h.daemon.running ? 'gateway: running' : 'gateway: stopped';
    $('offline').hidden = h.daemon.running; if (!h.daemon.running) $('offline').textContent = `The gateway daemon is not running. Start it with: ${h.daemon.hint}`;
    for (const b of document.querySelectorAll('button[data-command]')) { const c = state.commands.get(b.dataset.command); if (c) { b.disabled = !c.allowed; b.title = c.allowed ? `${c.id} (${c.side_effect})` : `${c.id} needs ${c.side_effect}: start the editor with --write`; } }
  } catch {
    state.failures += 1; $('offline').hidden = false; $('offline').textContent = `The editor server does not answer (try ${state.failures}); retrying…`;
  }
  setTimeout(health, Math.min(15000, 2000 * 2 ** Math.min(state.failures, 3)));
}

// ---- projects and sessions --------------------------------------------------------------------------------------
async function loadCommands() {
  const r = await api('/api/commands'); if (!r.ok) { say(r.error?.message ?? 'cannot list commands', true); return; }
  for (const c of r.commands) state.commands.set(c.id, c);
  $('cmds').innerHTML = r.commands.map((c) => `<option value="${c.id}">`).join('');
}
async function loadProjects() {
  // the projects of this checkout (workspace.inventory): games and Studio's reference; test fixtures are left out
  const env = await run('workspace.inventory', {}, { quiet: true }); if (!env.ok) return;
  const ps = (env.result.projects ?? []).filter((p) => !/-tests-fixtures-/.test(p.id));
  $('project').innerHTML = ps.map((p) => `<option value="${p.id}">${p.id}${p.kind === 'studio' ? ' (Studio reference)' : ''}</option>`).join('');
}
async function loadSessions() {
  const env = await run('session.list', {}, { quiet: true }); if (!env.ok) return;
  state.sessions = env.result.sessions ?? []; const mine = new Set([...(state.health?.owned ?? []), ...(state.health?.attached ?? [])]);
  const ul = $('sessions'); ul.innerHTML = '';
  for (const s of state.sessions) {
    const li = document.createElement('li'); li.className = s.session === state.session ? 'sel' : '';
    const pick = document.createElement('button'); pick.textContent = `${s.session.slice(0, 22)}… ${s.runtime ?? ''} ${s.state ?? ''}`; pick.onclick = () => select(s.session); pick.setAttribute('aria-pressed', String(s.session === state.session));
    li.append(pick);
    if (!mine.has(s.session) && state.health?.mode === 'write') { const at = document.createElement('button'); at.textContent = 'Attach'; at.title = 'make this session writable from this editor (recorded in the command log)'; at.onclick = async () => { await api('/api/attach', { method: 'POST', body: JSON.stringify({ session: s.session }) }); await health(); loadSessions(); }; li.append(at); }
    else if (!mine.has(s.session)) { const ro = document.createElement('span'); ro.className = 'dim'; ro.textContent = 'read-only'; li.append(ro); }
    const stop = document.createElement('button'); stop.textContent = 'Stop'; stop.dataset.command = 'session.stop'; stop.onclick = async () => { await run('session.stop', { session: s.session }); if (state.session === s.session) state.session = null; loadSessions(); }; li.append(stop);
    ul.append(li);
  }
}
function select(sid) { state.session = sid; state.seq = 0; state.events = []; $('session-label').textContent = sid ? `— ${sid}` : ''; loadSessions(); refresh(); frame(); }

// ---- the session: state, frame, clock, events ---------------------------------------------------------------------
async function refresh() {
  if (!state.session) return;
  const env = await run('state.get', { session: state.session, select: 'all' }, { quiet: true }); if (!env.ok) return;
  $('tick').textContent = `tick ${env.result.tick}`;
  const f = $('filter').value.trim().toLowerCase(); const st = env.result.state ?? {};
  const shown = f ? Object.fromEntries(Object.entries(st).filter(([k]) => k.toLowerCase().includes(f))) : st;
  $('state').textContent = JSON.stringify(shown, null, 1);
  const ev = await run('events.since', { session: state.session, seq: state.seq, limit: 500 }, { quiet: true });
  if (ev.ok) { state.events.push(...(ev.result.events ?? [])); if (ev.result.next_seq !== undefined) state.seq = ev.result.next_seq; drawEvents(Number(env.result.tick)); }
}
function drawEvents(tick) {
  const c = $('events-bar'); const g = c.getContext('2d'); g.clearRect(0, 0, c.width, c.height); const end = Math.max(60, tick);
  g.fillStyle = '#6cb6ff'; for (const e of state.events) { const x = (Number(e.tick) / end) * (c.width - 2); g.fillRect(x, 3, 2, 12); }
  g.fillStyle = '#56d364'; g.fillRect(c.width - 2, 0, 2, c.height);
}
async function frame() {
  if (!state.session) { $('frame').hidden = true; $('noframe').hidden = false; return; }
  const r = await api(`/api/frame?session=${encodeURIComponent(state.session)}`);
  if (r.blob && r.ok) { const img = $('frame'); const old = img.src; img.src = URL.createObjectURL(r.blob); if (old.startsWith('blob:')) URL.revokeObjectURL(old); img.hidden = false; $('noframe').hidden = true; img.alt = `the game's frame at tick ${r.tick}`; }
  else { $('frame').hidden = true; $('noframe').hidden = false; $('noframe').textContent = r.error ? `${r.error.code}: ${r.error.message}` : 'no frame'; }
}
const S = () => ({ session: state.session });
const need = (fn) => async () => { if (!state.session) { say('select a session first', true); return; } await fn(); await refresh(); };
$('pause').onclick = need(() => run('time.pause', S()));
$('resume').onclick = need(() => run('time.resume', S()));
$('step').onclick = need(() => run('time.advance', { ...S(), ticks: Number($('stepn').value) || 1 }));
$('setspeed').onclick = need(() => run('time.set', { ...S(), speed: $('speed').value }));
$('capture').onclick = need(async () => { await frame(); });
$('refresh').onclick = need(async () => {});
$('filter').oninput = () => refresh();
$('entities').onclick = need(async () => { const env = await run('entity.list', { ...S(), limit: 200 }); if (env.ok) $('entity-list').innerHTML = (env.result.items ?? []).map((i) => `<li><span>${i.id}</span><span class="dim">${i.kind} ${i.summary?.x ?? ''},${i.summary?.y ?? ''}</span></li>`).join(''); });
$('live').onchange = () => { clearInterval(state.live); if ($('live').checked) state.live = setInterval(() => { if (state.session) { frame(); refresh(); } }, 1000); };
$('start').onclick = async () => { const env = await run('session.start', { project: $('project').value, runtime: $('runtime').value, mode: 'step', viewport: '640x360', include_dirty: true }); if (env.ok) { await health(); select(env.result.session); } };

// ---- console, log, events, jobs ----------------------------------------------------------------------------------
$('cmd').onchange = () => { const c = state.commands.get($('cmd').value); if (c) { const ex = { ...c.example }; if (state.session && c.input?.properties?.session) ex.session = state.session; $('input').value = JSON.stringify(ex, null, 1); } };
$('run').onclick = async () => { let input; try { input = JSON.parse($('input').value || '{}'); } catch (e) { say(`the input is not JSON: ${e.message}`, true); return; } await run($('cmd').value.trim(), input); };
$('copy').onclick = () => navigator.clipboard?.writeText($('cli').textContent).then(() => say('copied'), () => say('copy failed', true));
$('reload-log').onclick = async () => { const r = await api('/api/log?n=80'); $('log').innerHTML = (r.lines ?? []).reverse().map((l) => `<li><span>${l.at?.slice(11, 19) ?? ''} ${l.command}</span><span class="dim">${l.via ?? 'cli'} ${l.ok === false ? l.code ?? 'error' : ''}</span></li>`).join(''); };
$('reload-events').onclick = need(async () => { const env = await run('events.tail', { ...S(), limit: 50 }, { quiet: true }); if (env.ok) $('events').innerHTML = (env.result.events ?? []).map((e) => `<li><span>${e.tick} ${e.kind}</span><span class="dim">${JSON.stringify(e.data ?? {}).slice(0, 80)}</span></li>`).join(''); });
$('reload-jobs').onclick = async () => { const j = await run('job.list', {}, { quiet: true }); const r = await run('run.list', {}, { quiet: true }); $('jobs').textContent = JSON.stringify({ jobs: j.ok ? j.result : j.error, runs: r.ok ? (r.result.runs ?? []).slice(-20) : r.error }, null, 1); };
for (const t of document.querySelectorAll('[role=tab]')) t.onclick = () => { for (const u of document.querySelectorAll('[role=tab]')) u.setAttribute('aria-selected', String(u === t)); for (const p of document.querySelectorAll('[data-pane]')) p.hidden = p.dataset.pane !== t.dataset.tab; };

(async () => { await loadCommands(); await health(); await loadProjects(); await loadSessions(); say('ready'); })();
