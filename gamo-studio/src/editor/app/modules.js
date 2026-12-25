// GAMO Studio Editor modules (Step 24): schema-driven editors over the game's data and views over its assets,
// animation, world, audio, scenarios and QA evidence. Nothing here writes a file or simulates the game: every read and
// every change is a registry command (content.*, asset.*, animation.*, entity.*, time.step, capture.screenshot,
// artifact.get, scenario.*, qa.*), each shown with its CLI. What the game does not declare, or the module does not do,
// is said where it would be.
'use strict';
// unsaved edits and the last applied change are kept per module: a change left in one module never rides along with
// another's apply, and one module's Undo never reverts another's change
const M = { schema: null, docs: {}, revision: null, edits: new Map(), lastTx: {}, frames: [], openRun: null };
const editsOf = (id) => { if (!M.edits.has(id)) M.edits.set(id, new Map()); return M.edits.get(id); };
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const project = () => $('project').value;
const ownSession = () => !!state.session && [...(state.health?.owned ?? []), ...(state.health?.attached ?? [])].includes(state.session);
/** The schema's fields made concrete for the data as it is: /levels/*\/coins/*\/at becomes one row per coin. */
function expand(fields, docs) {
  const out = [];
  for (const f of fields) {
    const doc = docs[f.file]; if (!doc) continue;
    const walk = (node, toks, at) => {
      if (!toks.length) { out.push({ ...f, pattern: f.path, path: at, value: node }); return; }
      const [t, ...rest] = toks;
      if (t === '*') { if (Array.isArray(node)) node.forEach((v, i) => walk(v, rest, `${at}/${i}`)); return; }
      if (node && typeof node === 'object' && Object.hasOwn(node, t)) walk(node[t], rest, `${at}/${t}`);
    };
    walk(doc, f.path.split('/').slice(1), '');
  }
  return out;
}
const MOST = 150;
const TIME_OR_SPEED = /(^|\/)(s|ms|ticks|px\/s|px\/tick|deg\/s)$/;
const declares = (re) => (M.schema?.fields ?? []).some((f) => re.test(f.path));
// the families of the issue, each picked from the roles and units the game's schema declares (the rule is said in each)
const FAMILIES = [
  { id: 'abilities', title: 'Tools and abilities', rule: 'balance fields measured in speed or time (px/s, ticks, s)', pick: (f) => f.role === 'balance' && TIME_OR_SPEED.test(f.unit ?? '') },
  { id: 'economy', title: 'Economy', rule: 'balance fields counted in a currency (coins, money, energy)', pick: (f) => f.role === 'balance' && /^(coins?|gold|money|credits|energy)$/.test(f.unit ?? ''),
    absent: () => [['upgrades', /upgrade/i], ['talents', /talent/i], ['robots', /robot/i], ['production', /produc/i]].filter(([, re]) => !declares(re)).map(([n]) => n) },
  { id: 'world', title: 'World, entities and collision', rule: 'fields with the role area (positions and rectangles)', pick: (f) => f.role === 'area' },
  { id: 'ui', title: 'UI and localization', rule: 'fields with the role text (the strings files)', pick: (f) => f.role === 'text' },
  { id: 'data', title: 'All data (generic schema inspector)', rule: 'every field but the file format', pick: (f) => f.role !== 'format' },
];

// ---- data families: edit → preview (content.plan) → apply (content.apply) → undo (content.revert) → audit (history) ----
async function loadData() {
  M.schema = null; M.docs = {};
  const s = await run('content.schema', { project: project() }, { quiet: true }); if (!s.ok) { M.noSchema = s.error; return false; }
  M.schema = s.result; M.noSchema = null;
  for (const file of Object.keys(s.result.files ?? {})) { const g = await run('content.get', { project: project(), file }, { quiet: true }); if (g.ok) { M.docs[file] = g.result.value; M.revision = g.result.revision; } }
  return true;
}
const noData = (what) => `<p class="dim" data-unsupported="schema">${esc(what)}: this project declares no data schema (${esc(M.noSchema?.code ?? '')} ${esc(M.noSchema?.message ?? '')}).</p>`;
function renderFamily(fam, box) {
  if (!M.schema) { box.innerHTML = noData(fam.title); return; }
  const E = editsOf(fam.id);
  const all = expand(M.schema.fields, M.docs).filter(fam.pick);
  // a game with a thousand fields: those that carry the words looked for, and as many as can be read
  const words = (M.find?.[fam.id] ?? '').toLowerCase().split(/\s+/).filter(Boolean); const found = all.filter((r) => words.every((w) => `${r.file}:${r.path}`.toLowerCase().includes(w) || String(r.value).toLowerCase() === w)); const rows = found.slice(0, MOST);
  const missing = fam.absent?.() ?? [];
  const absent = missing.length ? `<p class="dim" data-unsupported="${fam.id}">This game's schema declares no ${missing.join(', ')}: nothing to edit for them.</p>` : '';
  const note = `<p class="dim">Fields: ${esc(fam.rule)}. Limits beyond the type and bounds shown are checked at preview. A field the schema declares but the data lacks cannot be added here (content.apply from the console can).</p>`;
  if (!all.length) { box.innerHTML = `${note}<p class="dim" data-unsupported="${fam.id}">This game declares no ${esc(fam.title.toLowerCase())} fields.</p>${absent}`; return; }
  const finder = all.length > MOST ? `<div class="row"><span class="pair"><label for="find-${fam.id}">Find a field</label><input id="find-${fam.id}" type="search" value="${esc(M.find?.[fam.id] ?? '')}" size="28" placeholder="words of its name, or its value"></span><span class="dim" id="found-${fam.id}">${rows.length} shown of ${found.length} found, ${all.length} in all</span></div>` : '';
  box.innerHTML = `${note}${absent}${finder}<table class="fields"><thead><tr><th scope="col">field</th><th scope="col">value</th><th scope="col">unit / bounds</th></tr></thead><tbody>${rows.map((r, i) => {
    const id = `f-${fam.id}-${i}`; const v = E.has(`${r.file}:${r.path}`) ? E.get(`${r.file}:${r.path}`) : r.value;
    // an id is immutable (content.apply refuses it): shown, not edited
    const input = r.role === 'id' || r.type === 'const' ? `<code>${esc(JSON.stringify(v))}</code>` : r.type === 'boolean' ? `<input id="${id}" type="checkbox" ${v ? 'checked' : ''}>` : (r.type === 'number' || r.type === 'integer') ? `<input id="${id}" type="number" step="${r.type === 'integer' ? 1 : 'any'}" value="${esc(v)}">` : typeof v === 'string' && /[\r\n]/.test(v) ? `<textarea id="${id}" rows="3" data-json="0">\n${esc(v)}</textarea>`      // a one-line field takes the line ends out
        : `<input id="${id}" value="${esc(typeof v === 'string' ? v : JSON.stringify(v))}" data-json="${typeof v === 'string' ? '0' : '1'}">`;
    return `<tr><th scope="row"><label for="${id}">${esc(r.file)}:${esc(r.path)}</label><span class="dim"> ${esc(r.role)}</span></th><td>${input}</td><td class="dim">${esc(r.unit ?? '')} ${r.bounds ? esc(JSON.stringify(r.bounds)) : ''}</td></tr>`;
  }).join('')}</tbody></table>
  <div class="row"><span class="pair"><label for="reason-${fam.id}">Reason</label><input id="reason-${fam.id}" value="edited in the editor" size="24"></span>
  <button data-command="content.plan" id="plan-${fam.id}">Preview change</button><button data-command="content.apply" id="apply-${fam.id}" disabled>Apply</button>
  <button id="discard-${fam.id}" title="forget the unsaved edits in this module (nothing was written)">Discard edits</button><button data-command="content.revert" id="undo-${fam.id}" title="revert this module's last change: it says which transaction first and asks you to confirm">Undo last…</button><button data-command="content.history" id="hist-${fam.id}">History</button></div>
  <pre class="tree" id="diff-${fam.id}" tabindex="0" aria-live="polite"></pre><div id="confirm-${fam.id}" class="row"></div>`;
  const out = document.getElementById(`diff-${fam.id}`);
  const find = document.getElementById(`find-${fam.id}`);
  if (find) find.onchange = () => { M.find = { ...M.find, [fam.id]: find.value }; renderFamily(fam, box); document.getElementById(`find-${fam.id}`).focus(); if (E.size) say(`${E.size} unsaved edit(s) kept, shown or not`); };
  rows.forEach((r, i) => {
    const el = document.getElementById(`f-${fam.id}-${i}`); if (!el) return;
    el.onchange = () => {
      let v; const k = `${r.file}:${r.path}`;
      if (el.type === 'checkbox') v = el.checked;
      else if (el.type === 'number') { if (el.value.trim() === '') { E.delete(k); say(`${r.path}: empty — not a change (type a number)`, true); return; } v = r.type === 'integer' ? parseInt(el.value, 10) : Number(el.value); }
      else if (el.dataset.json === '1') { try { v = JSON.parse(el.value); } catch { say(`${r.path}: not JSON`, true); return; } }
      else v = el.value;
      E.set(k, v); document.getElementById(`apply-${fam.id}`).disabled = true;
    };
  });
  const changes = () => [...E].map(([k, value]) => { const [file, p] = [k.slice(0, k.indexOf(':')), k.slice(k.indexOf(':') + 1)]; return { ...(file !== 'content' ? { file } : {}), path: p, value }; });
  document.getElementById(`plan-${fam.id}`).onclick = async () => {
    const env = await run('content.plan', { project: project(), changes: changes(), expected_revision: M.revision });
    if (!env.ok) { out.textContent = JSON.stringify(env.error, null, 1); return; }
    out.textContent = JSON.stringify({ ok: env.result.ok, problems: env.result.problems, ...(env.result.warnings ? { warnings: env.result.warnings } : {}), ...(env.result.game_check ? { game_check: env.result.game_check } : {}), diff: env.result.diff, takes_effect: env.result.takes_effect }, null, 1);
    for (const w of env.result.warnings ?? []) say(`${w.path}: ${w.detail}`, true);
    document.getElementById(`apply-${fam.id}`).disabled = !(env.result.ok && changes().length);
    if (!env.result.ok) say(`the change is refused: ${(env.result.problems ?? []).map((p) => p.detail).join('; ')}`, true);
  };
  document.getElementById(`apply-${fam.id}`).onclick = async () => {
    const env = await run('content.apply', { project: project(), changes: changes(), expected_revision: M.revision, reason: document.getElementById(`reason-${fam.id}`).value || 'edited in the editor' });
    if (env.ok) { M.lastTx[fam.id] = env.result.transaction; E.clear(); await loadData(); renderFamily(fam, box); document.getElementById(`diff-${fam.id}`).textContent = `applied ${env.result.transaction}; takes effect: ${JSON.stringify(env.result.takes_effect)}`; }
  };
  // Undo: this module's last change, else the newest committed change in the history that touches this module's fields
  // and is not reverted yet — said (which transaction, its reason, what it changed) before anything is reverted
  const mine = new Set(all.map((r) => `${r.file}:${r.path}`));
  document.getElementById(`undo-${fam.id}`).onclick = async () => {
    const h = await run('content.history', { project: project(), limit: 200 }, { quiet: true }); const entries = h.result?.entries ?? [];
    const reverted = new Set(entries.filter((e) => e.outcome === 'committed' && e.reverts).map((e) => e.reverts));
    const touches = (e) => (e.changes ?? []).some((c) => mine.has(`${c.file}:${c.path}`) || [...mine].some((m) => m.startsWith(`${c.file}:${c.path}/`) || `${c.file}:${c.path}`.startsWith(`${m}/`)));
    const own = M.lastTx[fam.id]; const cand = (own && entries.find((e) => e.transaction === own && !reverted.has(own))) || [...entries].reverse().find((e) => e.outcome === 'committed' && !e.reverts && !reverted.has(e.transaction) && touches(e));
    const box2 = document.getElementById(`confirm-${fam.id}`);
    if (!cand) { box2.innerHTML = ''; out.textContent = `nothing of ${fam.title} to undo (no committed, unreverted change touches its fields)`; say('nothing to undo here'); return; }
    out.textContent = `Undo will revert ${cand.transaction}${own === cand.transaction ? ' (this module\'s last apply)' : ' (from the history: made by any writer)'}\nreason: ${cand.reason ?? '—'}\n${(cand.changes ?? []).map((c) => `${c.file}:${c.path}  ${JSON.stringify(c.before)} → ${JSON.stringify(c.after)}`).join('\n')}`;
    box2.innerHTML = `<button id="confirm-undo-${fam.id}" data-command="content.revert">Confirm: revert ${esc(cand.transaction)}</button><button id="cancel-undo-${fam.id}">Cancel</button>`;
    gate(box2);
    document.getElementById(`cancel-undo-${fam.id}`).onclick = () => { box2.innerHTML = ''; out.textContent = 'undo cancelled'; };
    document.getElementById(`confirm-undo-${fam.id}`).onclick = async () => {
      const env = await run('content.revert', { project: project(), transaction: cand.transaction, expected_revision: M.revision, reason: `undone in the editor (${fam.title})` });
      if (env.ok) { delete M.lastTx[fam.id]; E.clear(); await loadData(); renderFamily(fam, box); document.getElementById(`diff-${fam.id}`).textContent = `reverted ${cand.transaction}`; }
    };
  };
  document.getElementById(`discard-${fam.id}`).onclick = () => { const n = E.size; E.clear(); renderFamily(fam, box); say(`${n} unsaved edit(s) discarded; nothing was written`); };
  document.getElementById(`hist-${fam.id}`).onclick = async () => { const h = await run('content.history', { project: project(), limit: 20 }); out.textContent = JSON.stringify(h.result?.entries ?? h.error, null, 1); };
}

// ---- the numbers that a game keeps in its scripts: read, never written (content.get on a name of content.schema's `code`) ----
async function renderCode(box) {
  const names = Object.entries(M.schema?.code ?? {});
  if (!names.length) { box.innerHTML = `<p class="dim" data-unsupported="code">This project names no scripts whose numbers can be read${M.schema ? '' : ` (${esc(M.noSchema?.code ?? '')} ${esc(M.noSchema?.message ?? '')})`}.</p>`; return; }
  box.innerHTML = `<p class="dim">The constants of the game's own scripts, as its engine reads them. They are read only: to change one is to change the game's code.</p>
  <div class="row"><span class="pair"><label for="code-file">Script</label><select id="code-file">${names.map(([n, p]) => `<option value="${esc(n)}">${esc(p)}</option>`).join('')}</select></span><span class="pair"><label for="code-find">Find</label><input id="code-find" type="search" size="24" placeholder="words of its name"></span><button data-command="content.get" id="code-read">Read</button><span class="dim" id="code-count"></span></div>
  <table class="fields"><thead><tr><th scope="col">constant</th><th scope="col">value</th></tr></thead><tbody id="code-rows"></tbody></table>`;
  const show = async () => {
    const file = val('code-file'); const r = await run('content.get', { project: project(), file }); const body = document.getElementById('code-rows'); if (!body) return;
    if (!r.ok) { body.innerHTML = `<tr><td colspan="2">${esc(r.error.message)}</td></tr>`; return; }
    const words = val('code-find').toLowerCase().split(/\s+/).filter(Boolean); const rows = Object.entries(r.result.value).filter(([k]) => words.every((w) => k.toLowerCase().includes(w)));
    document.getElementById('code-count').textContent = `${rows.length} of ${Object.keys(r.result.value).length} constants of ${r.result.in_code}`;
    body.innerHTML = rows.map(([k, v]) => { const t = JSON.stringify(v); return `<tr><th scope="row">${esc(k)}</th><td><code>${esc(t.length > 600 ? `${t.slice(0, 600)}… (${t.length} characters: content.get --file ${file} --path /${k})` : t)}</code></td></tr>`; }).join('');
  };
  document.getElementById('code-read').onclick = show; document.getElementById('code-file').onchange = show; document.getElementById('code-find').onchange = show; await show();
}

// ---- assets: provenance, the grid, validation and the engine's own drawing --------------------------------------
const field = (id, label, value, size = 30, ph = '') => `<span class="pair"><label for="${id}">${esc(label)}</label><input id="${id}" value="${esc(value)}" size="${size}"${ph ? ` placeholder="${esc(ph)}"` : ''}></span>`;
const val = (id) => document.getElementById(id).value.trim();
const jsonVal = (id) => { const t = val(id); if (!t) return undefined; try { return JSON.parse(t); } catch { say(`${id}: not JSON`, true); throw new Error('not JSON'); } };
async function artifactUrl(runId, rel, sha256) { const a = await run('artifact.get', { run: runId, path: rel, ...(sha256 ? { sha256 } : {}) }, { quiet: true }); return a.ok && a.result.content_base64 ? `data:image/png;base64,${a.result.content_base64}` : ''; }
const gameRoot = () => (M.schema?.game ? `${M.schema.game}/` : '');
/** Images the data names, with an image of N frames side by side where a sibling field says how many. */
async function dataImages() {
  if (!M.schema) return [];
  const out = [];
  for (const r of expand(M.schema.fields, M.docs).filter((f) => f.role === 'asset' && typeof f.value === 'string' && /\.png$/.test(f.value))) {
    const p = `${gameRoot()}${r.value.replace(/^res:\/\//, '')}`; const i = await run('asset.inspect', { path: p }, { quiet: true });
    const parent = r.path.split('/').slice(0, -1).join('/'); const obj = parent.split('/').slice(1).reduce((o, k) => (o == null ? undefined : o[k]), M.docs[r.file]);
    out.push({ r, p, i, frames: Number.isInteger(obj?.frames) && obj.frames > 0 ? obj.frames : null, ownerId: typeof obj?.id === 'string' ? obj.id : null });
  }
  return out;
}
async function renderAssets(box) {
  const setRows = (sets) => sets.flatMap((st) => st.versions.map((v) => `<tr><th scope="row">${esc(st.name)}</th><td>${esc(v.version)}${v.version === st.current ? ' (current)' : ''}</td><td>${esc(v.license)}</td><td>${esc(v.origin ?? '')}<br><span class="dim">${esc(v.source)} · ${esc(String(v.sha256).slice(0, 12))}</span></td><td>${v.sliced ? 'sliced' : 'not sliced'} · ${esc(v.accepted)} / ${esc(v.rejected)} · ${v.packed ? 'packed' : 'not packed'}</td></tr>`)).join('') || '<tr><td colspan="5" class="dim">none imported yet</td></tr>';
  const l0 = await run('asset.list', { project: project() }, { quiet: true });
  const refreshSets = async () => { const l = await run('asset.list', { project: project() }, { quiet: true }); if (l.ok) document.querySelector('#asset-sets tbody').innerHTML = setRows(l.result.sets ?? []); };
  const images = await dataImages(); const first = images[0];
  // a grid for the first image the data names, from its size and its frame count (empty when the data does not say)
  const g0 = first?.i.ok && first.frames ? JSON.stringify({ cols: first.frames, rows: 1, cell: [first.i.result.width_px / first.frames, first.i.result.height_px] }) : '';
  box.innerHTML = `<p class="dim">Files are named by their path in the repository or the Studio home: there is no upload here. Exports (asset.export) run from the console.</p>
    <h3>Asset sets of this project (asset.list): versions, licence and provenance</h3>
    ${l0.ok ? '' : `<p class="bad">${esc(l0.error?.code)} ${esc(l0.error?.message)}</p>`}
    <div class="scroll-x"><table class="fields wrap" id="asset-sets"><thead><tr><th scope="col">set</th><th scope="col">version</th><th scope="col">licence</th><th scope="col">origin / source</th><th scope="col">sliced · accepted / rejected · packed</th></tr></thead><tbody>${setRows(l0.result?.sets ?? [])}</tbody></table></div>
    <h3>Import (asset.import): the original kept once, content-addressed, with its licence</h3>
    <div class="row">${field('as-path', 'PNG', first?.p ?? '', 40)}${field('as-name', 'set', first?.ownerId ?? '', 14)}${field('as-license', 'licence', '', 18)}${field('as-origin', 'origin', '', 18)}<button id="as-import" data-command="asset.import">Import</button></div>
    <h3>Grid (asset.slice), checks (asset.validate), atlas (asset.pack)</h3>
    <div class="row">${field('as-grid', 'grid JSON', g0, 26, '{"cols":…,"rows":…,"cell":[w,h]}')}${field('as-manifest', 'or manifest', '', 26)}${field('as-names', 'names JSON', '', 16)}<button id="as-slice" data-command="asset.slice">Slice</button>
      ${field('as-cell', 'cell spec', '', 10)}<button id="as-validate" data-command="asset.validate">Validate</button><button id="as-pack" data-command="asset.pack">Pack</button></div>
    <div id="as-cells" class="cells scroll-x" aria-label="the cells and what the checks said"></div>
    <h3>In the engine (asset.preview): drawn at the project's scale in the running game and measured</h3>
    <div class="row">${field('as-sprite', 'sprite', '', 14)}${field('as-scale', 'scale', '', 5)}${field('as-pos', 'position JSON', '[300,60]', 10)}<button id="as-preview" data-command="asset.preview">Draw in the engine</button></div>
    <div id="as-engine" class="engine-shot"></div>
    <h3>Images the game's data names (asset.inspect)</h3>
    ${M.schema ? `<div class="scroll-x"><table class="fields wrap"><thead><tr><th scope="col">field</th><th scope="col">file</th><th scope="col">size</th><th scope="col">sha256</th></tr></thead><tbody>${images.map(({ r, p, i }) => `<tr><th scope="row">${esc(r.path)}</th><td>${esc(p)}</td><td>${i.ok ? `${i.result.width_px}×${i.result.height_px}` : esc(i.error?.code)}</td><td class="dim">${i.ok ? esc(i.result.sha256.slice(0, 12)) : ''}</td></tr>`).join('')}</tbody></table></div>` : noData('Images the data names')}`;
  const grid = new Map();   // cell name -> {rect, ok, problems}: the slice's rects, then each check's verdict
  const cells = (rows) => { for (const c of rows) grid.set(c.name, { ...(grid.get(c.name) ?? {}), ...Object.fromEntries(Object.entries(c).filter(([, v]) => v !== undefined)) }); rows = [...grid.entries()].map(([name, c]) => ({ name, ...c })); document.getElementById('as-cells').innerHTML = `<table class="fields wrap"><thead><tr><th scope="col">cell</th><th scope="col">source rect</th><th scope="col">check</th></tr></thead><tbody>${rows.map((c) => `<tr data-cell="${esc(c.name)}" class="${c.ok === false ? 'bad' : ''}"><th scope="row">${esc(c.name)}</th><td>${esc(JSON.stringify(c.rect ?? ''))}</td><td>${c.ok === undefined ? '' : c.ok ? 'accepted' : `rejected: ${esc((c.problems ?? []).map((p) => `${p.code} — ${p.detail}`).join('; '))}`}</td></tr>`).join('')}</tbody></table>`; };
  const A = () => ({ project: project(), name: val('as-name') });
  document.getElementById('as-import').onclick = async () => { const e = await run('asset.import', { ...A(), path: val('as-path'), license: val('as-license'), ...(val('as-origin') ? { origin: val('as-origin') } : {}) }); if (e.ok) { await refreshSets(); say(`imported ${e.result.name} v${e.result.version} (${e.result.sha256.slice(0, 12)})${e.result.new_version ? '' : ' — the same bytes as before'}`); } };
  document.getElementById('as-slice').onclick = async () => { let inp; try { inp = { ...A(), ...(val('as-manifest') ? { manifest: val('as-manifest') } : { grid: jsonVal('as-grid') }), ...(val('as-names') ? { names: jsonVal('as-names') } : {}) }; } catch { return; } const e = await run('asset.slice', inp); if (e.ok) { grid.clear(); cells(e.result.cells.map((c) => ({ name: c.name, rect: c.source_rect }))); } await refreshSets(); };
  document.getElementById('as-validate').onclick = async () => { const e = await run('asset.validate', { ...A(), ...(val('as-cell') ? { cell: val('as-cell') } : {}) }); if (e.ok) { cells([...e.result.accepted.map((n) => ({ name: n, ok: true, problems: [] })), ...e.result.rejected.map((r) => ({ name: r.name, ok: false, problems: r.problems }))]); await refreshSets(); say(`${e.result.accepted.length} accepted, ${e.result.rejected.length} rejected`, e.result.rejected.length > 0); } };
  document.getElementById('as-pack').onclick = async () => { const e = await run('asset.pack', A()); if (e.ok) await refreshSets(); if (e.ok) say(`packed ${Object.keys(e.result.sprites).length} sprites into ${e.result.pages.length} page(s); excluded: ${(e.result.excluded ?? []).join(', ') || 'none'}`); };
  document.getElementById('as-preview').onclick = async () => {
    if (!ownSession()) { say('drawing a sprite changes the session: select a rendered session this editor started or attached', true); return; }
    let pos; try { pos = jsonVal('as-pos'); } catch { return; }
    const e = await run('asset.preview', { session: state.session, ...A(), sprite: val('as-sprite'), ...(val('as-scale') ? { scale: Number(val('as-scale')) } : {}), ...(pos ? { position: pos } : {}) }); if (!e.ok) return;
    const [b, a] = [await artifactUrl(state.session, e.result.before), await artifactUrl(state.session, e.result.after)];
    document.getElementById('as-engine').innerHTML = `<p class="${e.result.match && e.result.margins_transparent ? '' : 'bad'}" id="as-verdict" data-expected="${esc(JSON.stringify(e.result.expected))}">scale ${esc(e.result.scale)} · expected ${esc(JSON.stringify(e.result.expected))} · measured ${esc(JSON.stringify(e.result.measured))} · ${e.result.match ? 'where and as large as the spec says' : 'NOT where the spec says'} · margins ${e.result.margins_transparent ? 'transparent' : `${esc(e.result.changed_in_margin)} pixels changed`}</p><figure><img src="${b}" id="as-before" alt="the game before the sprite was drawn"><figcaption>before</figcaption></figure><figure><img src="${a}" id="as-after" alt="the game with the sprite drawn by the engine"><figcaption>after (the engine's own pixels)</figcaption></figure>`;
  };
}
// ---- animation: clips, the timeline with anchors and grip, validation, and the engine's frames in both facings -----
async function renderAnimation(box) {
  const clips = (await run('animation.list', { project: project() }, { quiet: true })).result?.clips ?? [];
  // a starting definition from the data where it says enough: an image of N frames side by side
  const img = (await dataImages()).find((x) => x.i.ok && x.frames);
  let draft = { clip: 'clip', kind: 'idle', facing: 'right', facing_source: '', atlas: '', frames: [] };
  if (img) { const w = img.i.result.width_px / img.frames; const h = img.i.result.height_px; draft = { clip: img.ownerId ?? 'clip', kind: 'idle', facing: 'right', facing_source: '', atlas: img.p, frames: Array.from({ length: img.frames }, (_, k) => ({ rect: [k * w, 0, w, h], anchor: [w / 2, h / 2], duration_ticks: 15 })) }; }
  const clipItems = (cs) => cs.map((c) => `<li><button data-clip="${esc(c.clip)}">${esc(c.clip)}</button><span class="dim">${esc(c.kind)} · faces ${esc(c.facing)} (the other way is its mirror) · ${esc(c.frames)} frames · ${esc(c.ticks)} ticks${c.loop ? ' · loops' : ''}</span></li>`).join('') || '<li class="dim">none defined in this Studio home yet</li>';
  box.innerHTML = `<h3>Clips (animation.list)</h3><ul class="list" id="clips">${clipItems(clips)}</ul>
    <h3>Define (animation.define): frames, durations in game ticks, anchors, chest and grip, facing</h3>
    <p class="dim">facing_source is required: which way a body faces cannot be told from pixels. ${img ? 'The draft comes from the game\'s data.' : 'The data names no image of frames: write the definition.'} Chest and grip points are written in the definition: there is no visual point picker. A clip name is defined once here: replacing a clip has no revision or undo, so it is done from the CLI (overwrite).</p>
    <textarea id="an-def" rows="9" spellcheck="false" aria-label="the clip definition (JSON)">${esc(JSON.stringify(draft, null, 1))}</textarea>
    <div class="row"><button id="an-define" data-command="animation.define">Define</button></div>
    <h3>Timeline</h3><div id="an-timeline" class="anim-timeline" aria-label="the clip's frames along its ticks"></div><pre class="tree" id="clip" tabindex="0"></pre>
    <div class="row"><button id="an-validate" data-command="animation.validate">Validate from the pixels</button><button id="an-capture" data-command="animation.capture" title="animation.capture in both facings: the engine plays the clip one tick a frame; a contact sheet each">Draw in the engine, both facings</button></div>
    <div id="an-sheets" class="engine-shot" aria-label="the engine's frames of the clip"></div>
    <div class="row">${field('an-node', 'the game\'s own node', '', 12, 'e.g. its sprite node')}${field('an-entity', 'entity', img?.ownerId ?? '', 10)}${field('an-ticks', 'ticks', '40', 4)}<button id="an-observe" data-command="animation.observe">Observe the game's own sprite</button></div>
    <div id="an-result" aria-live="polite"></div>`;
  let current = null;
  const timeline = async (clip) => {
    const i = await run('animation.inspect', { project: project(), clip }); if (!i.ok) return; current = clip; const r = i.result;
    document.getElementById('an-timeline').innerHTML = `<p class="dim">${esc(clip)} · ${esc(r.kind)} · faces ${esc(r.facing)} · ${esc(r.ticks)} ticks${r.loop ? ' · loops' : ''}</p><div class="anim-bar">${r.frames.map((f, k) => `<div class="anim-frame" data-ticks="${esc(f.duration_ticks)}" data-frame="${k}" title="${esc(f.name)}"><b>${esc(f.name)}</b><span>${esc(f.duration_ticks)} ticks</span><span class="dim">anchor ${esc(JSON.stringify(f.declared.anchor))}${f.declared.grip ? ` · grip ${esc(JSON.stringify(f.declared.grip))}` : ''}${f.declared.chest ? ` · chest ${esc(JSON.stringify(f.declared.chest))}` : ''}</span><span class="dim">measured feet ${esc(JSON.stringify(f.measured.feet))} · h ${esc(f.measured.height)}</span></div>`).join('')}</div>`;
    // widths by duration through the CSSOM (the page's policy forbids inline style attributes)
    for (const el of document.querySelectorAll('#an-timeline .anim-frame')) el.style.flex = `${Number(el.dataset.ticks) || 1} 1 0`;
    document.getElementById('clip').textContent = JSON.stringify({ frames: r.frames.map((f) => ({ name: f.name, duration_ticks: f.duration_ticks, declared: f.declared, measured: f.measured })) }, null, 1);
  };
  const bindClips = () => { for (const b of box.querySelectorAll('[data-clip]')) b.onclick = () => timeline(b.dataset.clip); };
  bindClips();
  const refreshClips = async () => { const l = await run('animation.list', { project: project() }, { quiet: true }); if (l.ok) { document.getElementById('clips').innerHTML = clipItems(l.result.clips ?? []); bindClips(); } };
  document.getElementById('an-define').onclick = async () => {
    let def; try { def = JSON.parse(document.getElementById('an-def').value); } catch (e) { say(`the definition is not JSON: ${e.message}`, true); return; }
    delete def.overwrite;
    if (clips.some((c) => c.clip === def.clip) || (await run('animation.list', { project: project() }, { quiet: true })).result?.clips?.some((c) => c.clip === def.clip)) { say(`a clip named ${def.clip} exists: choose another name (replacing a clip has no undo here; the CLI can, with overwrite)`, true); return; }
    const e = await run('animation.define', { project: project(), ...def }); if (e.ok) { await refreshClips(); await timeline(e.result.clip); }
  };
  document.getElementById('an-validate').onclick = async () => {
    if (!current) { say('define or pick a clip first', true); return; }
    const e = await run('animation.validate', { project: project(), clip: current }); if (!e.ok) return;
    document.getElementById('an-result').innerHTML = `<p class="${e.result.ok ? '' : 'bad'}" id="an-verdict">validate: ${e.result.ok ? 'ok' : 'problems'}</p><ul class="list">${e.result.frames.map((f) => `<li><span>${esc(f.name)}</span><span class="dim">${f.problems.length ? esc(f.problems.map((p) => `${p.code}: ${p.detail}`).join('; ')) : 'ok'}</span></li>`).join('')}</ul>`;
  };
  document.getElementById('an-capture').onclick = async () => {
    if (!current) { say('define or pick a clip first', true); return; }
    if (!ownSession()) { say('the engine draws the clip into the session: select a rendered session this editor started or attached', true); return; }
    const out = [];
    for (const face of ['right', 'left']) {
      const e = await run('animation.capture', { session: state.session, project: project(), clip: current, face }); if (!e.ok) return;
      out.push({ face, e: e.result, url: await artifactUrl(state.session, e.result.sheet) });
    }
    document.getElementById('an-sheets').innerHTML = out.map(({ face, e, url }) => `<figure><img src="${url}" class="sheet" data-face="${face}" alt="the engine's frames of ${esc(current)} facing ${face}"><figcaption>facing ${face}${face === draft.facing ? '' : ' (the mirror)'} · ${esc(e.frames?.length ?? e.frames ?? '')} frames · ${e.ok ? 'anchors and grip within tolerance' : 'problems'}${e.facing_ok === false ? ' · facing wrong' : ''}</figcaption></figure>`).join('');
  };
  document.getElementById('an-observe').onclick = async () => {
    if (!current) { say('define or pick a clip first', true); return; } if (!state.session) { say('select a rendered session first', true); return; }
    if (!val('an-node')) { say('name the game\'s own sprite node (its path in the scene)', true); return; }
    const e = await run('animation.observe', { session: state.session, project: project(), clip: current, node: val('an-node'), ...(val('an-entity') ? { entity: val('an-entity') } : {}), ticks: Number(val('an-ticks')) || 40 }); if (!e.ok) return;
    const fr = e.result.frames ?? []; const off = fr.filter((f) => f.by_pixels !== 0 || f.placed?.residual > 0);
    document.getElementById('an-result').innerHTML = `<p class="${e.result.ok ? '' : 'bad'}" id="an-observed">observed in the engine over ${fr.length} ticks: ${e.result.ok ? 'the frame, pixels and place the clip says at every tick' : `${off.length} ticks differ`}</p><ol class="list">${fr.slice(0, 60).map((f) => `<li><span>tick ${esc(f.tick)} · frame ${esc(f.drawn)}${f.mirrored ? ' (mirrored)' : ''}</span><span class="dim">at ${esc(JSON.stringify(f.rect?.slice(0, 2)))} · residual ${esc(f.placed?.residual)} · pixels ${esc(f.pixel_distance)}</span></li>`).join('')}</ol>`;
  };
}
// ---- world: entities over the runtime's own frame, with the data's areas -------------------------------------------
async function renderWorld(box) {
  box.innerHTML = `<p class="dim">Entities from the running game (entity.list) as markers at their positions — not their engine shapes — over its last frame, with the data's areas: rectangles in red, points in yellow. Positions and rectangles are edited in the table below: there is no drag-and-drop on the overlay.</p><div class="overlay"><img id="world-img" alt="the runtime frame under the overlay"><canvas id="world-ov" width="640" height="360" aria-label="entities and areas"></canvas></div><p class="dim" id="world-count" aria-live="polite"></p><div id="world-fields"></div>`;
  renderFamily(FAMILIES.find((f) => f.id === 'world'), document.getElementById('world-fields'));
  if (!state.session) { box.querySelector('p').textContent += ' Select a rendered session to see the overlay.'; return; }
  const fr = await api(`/api/frame?session=${encodeURIComponent(state.session)}`); const img = document.getElementById('world-img'); const ov = document.getElementById('world-ov');
  // the overlay is the picture's own pixels, whatever its size and shape (a portrait game was drawn over as if it were 640 by 360)
  if (fr.blob) { img.src = URL.createObjectURL(fr.blob); try { await img.decode(); ov.width = img.naturalWidth; ov.height = img.naturalHeight; ov.parentElement.style.aspectRatio = `${ov.width} / ${ov.height}`; } catch { /* no picture: the markers are drawn on nothing */ } }
  const el = await run('entity.list', { session: state.session, limit: 500 }, { quiet: true }); const st = await run('state.get', { session: state.session, select: 'all' }, { quiet: true });
  const g = ov.getContext('2d'); g.clearRect(0, 0, ov.width, ov.height); g.lineWidth = 2;
  // a place in the game (under its camera, or on its canvas) to the picture's pixels, by the frame's own transforms
  const onto = (space, x, y) => { const t = fr.to_image?.[space]; return t ? [t[0] * x + t[2] * y + t[4], t[1] * x + t[3] * y + t[5]] : [x, y]; };
  // the areas of the level being played, when the data lists levels with a number and the game says which; else all
  let rows = M.schema ? expand(M.schema.fields, M.docs).filter((f) => f.role === 'area' && Array.isArray(f.value) && f.value.every((n) => typeof n === 'number')) : [];
  const levels = M.docs.content?.levels; const lvl = st.result?.state?.level;
  if (Array.isArray(levels) && typeof lvl === 'number') { const k = levels.findIndex((x) => x?.level === lvl); if (k >= 0) rows = rows.filter((r) => !/^\/levels\//.test(r.path) || r.path.startsWith(`/levels/${k}/`)); }
  for (const r of rows) {
    const [x, y] = onto('world', r.value[0], r.value[1]);
    if (r.value.length === 4) { const [x2, y2] = onto('world', r.value[0] + r.value[2], r.value[1] + r.value[3]); g.strokeStyle = '#ff7b72'; g.strokeRect(x, y, x2 - x, y2 - y); }
    else if (r.value.length === 2) { g.strokeStyle = '#e3b341'; g.beginPath(); g.moveTo(x - 5, y); g.lineTo(x + 5, y); g.moveTo(x, y - 5); g.lineTo(x, y + 5); g.stroke(); }
  }
  g.fillStyle = 'rgba(108,182,255,.9)'; g.font = '10px monospace';
  // a marker for each entity that says where it is and is in the picture; how many are not is written, for a view without markers explains nothing (AUDIT M5)
  let drawn = 0; let away = 0; let nowhere = 0; let own = 0; let hidden = 0;
  for (const e of el.result?.items ?? []) {
    const space = el.result.spaces?.[e.kind] ?? 'world'; if (space === 'rules') { own += 1; continue; } if ((e.summary?.shown ?? e.shown) === false) { hidden += 1; continue; }
    const at = placeOf(e); if (!at) { nowhere += 1; continue; } const [x, y] = onto(space, ...at); if (x < 0 || y < 0 || x > ov.width || y > ov.height) { away += 1; continue; }
    drawn += 1; g.strokeStyle = '#6cb6ff'; g.strokeRect(x - 8, y - 8, 16, 16); g.fillText(e.id, x + 10, y - 10);
  }
  document.getElementById('world-count').textContent = el.ok ? `${drawn} entities marked${away ? `, ${away} outside the picture` : ''}${hidden ? `, ${hidden} not on the screen now` : ''}${own ? `, ${own} in the game's own units, which are no place on a picture` : ''}${nowhere ? `, ${nowhere} without a place` : ''}${el.result.truncated ? ` (the first ${el.result.items.length} of ${el.result.total})` : ''}` : `entity.list: ${el.error?.code} ${el.error?.message ?? ''}`;
}
// ---- audio and FX --------------------------------------------------------------------------------------------------
async function renderAudio(box) {
  const ev = state.session ? await run('events.since', { session: state.session, seq: 0, limit: 1000, kinds: ['sfx'] }, { quiet: true }) : null;
  const qa = await run('qa.report', { project: project() }, { quiet: true });
  const declared = M.schema && declares(/audio|sound|sfx|bus|volume|fx|music/i);
  box.innerHTML = `<p class="dim">Sound events of the running game at their ticks (events.since, kind sfx). Listening is not measured.</p>
    ${!M.schema ? noData('Buses, volumes and FX timing') : declared ? '<p class="dim">This game\'s data declares audio fields: edit them in All data.</p>' : '<p class="dim" data-unsupported="audio-buses">This game\'s schema declares no buses, volumes or FX timing: nothing to edit here (the game keeps them in its code).</p>'}
    <ol class="list">${(ev?.result?.events ?? []).map((e) => `<li><span>tick ${esc(e.tick)}</span><span class="dim">${esc(e.data?.sound)}</span></li>`).join('') || `<li class="dim">${state.session ? 'no sound event yet' : 'select a session and play'}</li>`}</ol>
    <h3>QA runs with their audio checks</h3><ul class="list">${(qa.result?.runs ?? []).slice(-10).reverse().map((r) => `<li><button data-open-run="${esc(r.run)}">${esc(r.run)}</button><span class="dim">${esc(r.gate ?? r.problem ?? '')}</span></li>`).join('') || '<li class="dim">none yet</li>'}</ul>`;
  for (const b of box.querySelectorAll('[data-open-run]')) b.onclick = () => { M.openRun = b.dataset.openRun; openModule('qa'); };
}
// ---- scenarios, QA runs and their evidence, and the N-frame evidence viewer ------------------------------------------
async function renderQA(box) {
  const sc = await run('scenario.list', { project: project() }, { quiet: true }); const qa = await run('qa.report', { project: project() }, { quiet: true });
  box.innerHTML = `<p class="dim">Running a scenario or a suite is done from the console (scenario.run, qa.run): there is no button for it here.</p>
    <h3>Evidence: N consecutive ticks of the selected session</h3>
    <div class="row"><label for="ev-n">Frames</label><input id="ev-n" type="number" min="10" max="60" value="10"><button id="ev-cap" data-command="time.step" title="time.pause, then time.step 1 and capture.screenshot N times; a running session is resumed afterwards. Needs a session this editor started or attached">Step and capture N frames</button></div>
    <div id="strip" class="strip" aria-label="consecutive frames"></div><div class="row"><button id="ev-prev">◀ frame</button><span id="ev-at" aria-live="polite"></span><button id="ev-next">frame ▶</button></div><img id="ev-big" alt="the selected frame" hidden>
    <h3>Scenarios (scenario.list)</h3>${sc.ok ? '' : `<p class="bad">${esc(sc.error?.code)} ${esc(sc.error?.message)}</p>`}<ul class="list" id="scenarios">${(sc.result?.scenarios ?? []).map((s) => `<li><button data-scenario="${esc(s.id)}">${esc(s.id)}</button><span class="dim">${esc(s.kind ?? '')}</span></li>`).join('')}</ul>
    <pre class="tree" id="scenario-view" tabindex="0" aria-live="polite"></pre>
    <h3>QA runs (qa.report): their checks and evidence</h3><ul class="list" id="qa-runs">${(qa.result?.runs ?? []).slice(-10).reverse().map((r) => `<li><button data-run="${esc(r.run)}">${esc(r.run)}</button><span class="dim">${esc(r.gate ?? r.problem ?? '')} ${esc(r.label ?? '')}</span></li>`).join('') || '<li class="dim">none yet</li>'}</ul>
    <div id="qa-run" aria-live="polite"></div><div id="qa-evidence" class="engine-shot"></div>`;
  for (const b of box.querySelectorAll('[data-scenario]')) b.onclick = async () => {
    const id = b.dataset.scenario; const [i, v, r] = [await run('scenario.inspect', { project: project(), id }), await run('scenario.validate', { project: project(), id }, { quiet: true }), await run('scenario.report', { project: project(), scenario: id, limit: 5 }, { quiet: true })];
    document.getElementById('scenario-view').textContent = JSON.stringify({ scenario: i.ok ? { ...i.result.scenario, inputs: i.result.inputs, assertions: i.result.assertions } : i.error, valid: v.ok ? { ok: v.result.ok, problems: v.result.problems } : v.error, last_reports: r.ok ? r.result.reports : r.error }, null, 1);
  };
  const openRun = async (runId) => {
    const e = await run('qa.report', { project: project(), run: runId }); if (!e.ok) return; const rep = e.result.report;
    document.getElementById('qa-run').innerHTML = `<p id="qa-run-head">${esc(runId)} · gate ${esc(rep.gate?.status ?? '')} · ${esc(JSON.stringify(rep.gate?.counts ?? {}))} · ${esc(rep.label ?? '')}</p><table class="fields wrap"><thead><tr><th scope="col">check</th><th scope="col">status</th><th scope="col">evidence</th></tr></thead><tbody>${rep.results.map((x) => `<tr class="${x.status === 'failed' ? 'bad' : ''}"><th scope="row">${esc(x.key)}</th><td>${esc(x.status)}${x.reason ? ` — ${esc(x.reason)}` : ''}</td><td>${(x.artifacts ?? []).map((a) => `<button data-art="${esc(a.path)}" data-run="${esc(runId)}">${esc(a.path.split('/').pop())}</button>`).join(' ')}</td></tr>`).join('')}</tbody></table>`;
    for (const b of document.querySelectorAll('#qa-run [data-art]')) b.onclick = async () => {
      const a = await run('qa.artifact', { project: project(), run: b.dataset.run, path: b.dataset.art }); const box3 = document.getElementById('qa-evidence'); if (!a.ok) return;
      if (a.result.media_type === 'image/png' && a.result.content_base64) box3.innerHTML = `<figure><img id="qa-evidence-img" src="data:image/png;base64,${a.result.content_base64}" alt="${esc(a.result.path)}"><figcaption>${esc(a.result.path)} · ${esc(a.result.sha256.slice(0, 12))} · hash checked</figcaption></figure>`;
      else { const pre = document.createElement('pre'); pre.className = 'tree'; pre.id = 'qa-evidence-text'; pre.textContent = a.result.content_base64 ? atob(a.result.content_base64).slice(0, 20000) : `${a.result.bytes} bytes: too large to show`; box3.replaceChildren(pre); }
    };
  };
  for (const b of box.querySelectorAll('#qa-runs [data-run]')) b.onclick = () => openRun(b.dataset.run);
  if (M.openRun) { const r = M.openRun; M.openRun = null; await openRun(r); }
  let at = 0;
  const show = async (k) => { if (!M.frames.length) return; at = Math.max(0, Math.min(M.frames.length - 1, k)); const f = M.frames[at]; document.getElementById('ev-at').textContent = `frame ${at + 1}/${M.frames.length} · tick ${f.tick} · frame id ${f.frame ?? '?'} · ${String(f.sha256 ?? '').slice(0, 12)}${f.verified ? ' · verified' : ' · NOT verified'}`; const big = document.getElementById('ev-big'); big.src = f.url; big.hidden = false; for (const [i, t] of [...document.querySelectorAll('#strip img')].entries()) t.classList.toggle('sel', i === at); };
  document.getElementById('ev-prev').onclick = () => show(at - 1); document.getElementById('ev-next').onclick = () => show(at + 1);
  document.getElementById('ev-cap').onclick = async () => {
    if (!ownSession()) { say('the evidence viewer steps the session: select a rendered session this editor started or attached', true); return; }
    // frames are looked at stepped, as Studio's visual QA does: one tick run, one picture of it, N times. A free-running
    // clock draws frames between ticks and a fast one skips ticks, so neither is "consecutive frames" of the game.
    const n = Math.max(10, Math.min(60, Number(document.getElementById('ev-n').value) || 10)); M.frames = [];
    const before = await run('time.state', { session: state.session }, { quiet: true }); const wasRunning = before.ok && before.result.paused === false && before.result.mode !== 'step';
    const p = await run('time.pause', { session: state.session }, { quiet: true }); if (!p.ok) return;
    for (let k = 0; k < n; k++) {
      const st = await run('time.step', { session: state.session, ticks: 1 }, { quiet: true }); if (!st.ok) return;
      const sh = await run('capture.screenshot', { session: state.session, scenario: 'editor evidence viewer' }, { quiet: k < n - 1 }); if (!sh.ok) return;
      const a = await run('artifact.get', { run: state.session, path: sh.result.path, sha256: sh.result.sha256 }, { quiet: true });
      M.frames.push({ ...sh.result, stepped_to: st.result.tick, verified: a.ok, url: a.ok && a.result.content_base64 ? `data:image/png;base64,${a.result.content_base64}` : '' });
    }
    if (wasRunning) await run('time.resume', { session: state.session }, { quiet: true });
    document.getElementById('strip').innerHTML = M.frames.map((f, i) => `<figure><img src="${f.url}" alt="frame ${i + 1}, tick ${esc(f.tick)}"><figcaption>${esc(f.tick)}</figcaption></figure>`).join('');
    const consecutive = M.frames.every((f, i) => String(f.tick) === String(f.stepped_to) && (i === 0 || Number(f.tick) === Number(M.frames[i - 1].tick) + 1));
    say(`${M.frames.length} frames, ticks ${M.frames[0]?.tick}–${M.frames.at(-1)?.tick}; consecutive: ${consecutive}; distinct pictures: ${new Set(M.frames.map((f) => f.sha256)).size}${wasRunning ? '; resumed' : '; left paused, as it was'}`, !consecutive); show(0);
  };
}

const MODULES = [
  { id: 'abilities', title: 'Tools & abilities', data: true, render: (b) => renderFamily(FAMILIES[0], b) },
  { id: 'economy', title: 'Economy', data: true, render: (b) => renderFamily(FAMILIES[1], b) },
  { id: 'world', title: 'World & collision', data: true, render: renderWorld },
  { id: 'ui', title: 'UI & localization', data: true, render: (b) => renderFamily(FAMILIES[3], b) },
  { id: 'assets', title: 'Assets', render: renderAssets },
  { id: 'animation', title: 'Animation', render: renderAnimation },
  { id: 'audio', title: 'Audio & FX', render: renderAudio },
  { id: 'qa', title: 'Scenarios, QA & evidence', render: renderQA },
  { id: 'data', title: 'All data', data: true, render: (b) => renderFamily(FAMILIES[4], b) },
  { id: 'code', title: 'Numbers in code', data: true, render: renderCode },
];
async function openModule(id) {
  for (const t of document.querySelectorAll('#mod-tabs [role=tab]')) { t.setAttribute('aria-selected', String(t.dataset.mod === id)); t.tabIndex = t.dataset.mod === id ? 0 : -1; }
  const gen = (M.gen = (M.gen ?? 0) + 1);   // a module opened later wins: an earlier one still loading does not draw over it
  const real = document.getElementById('mod-body'); real.innerHTML = '<p class="dim">loading…</p>';
  const box = document.createElement('div');
  // the data is read again each time a module opens: a change made by the CLI or another editor is what it shows.
  // Only the data families need it; the others work for a project without a data schema.
  if (M.project !== project()) { M.project = project(); M.edits.clear(); M.lastTx = {}; M.find = {}; }
  const prev = M.revision;
  await loadData();
  if (prev && M.revision && prev !== M.revision && [...M.edits.values()].some((e) => e.size)) say('the data changed since you read it: your unsaved edits are kept — preview again before applying', true);
  if (gen !== M.gen) return;
  real.replaceChildren(box);   // in the page before it renders: its handlers find their elements by id
  await MODULES.find((m) => m.id === id).render(box);
  if (gen !== M.gen) return;
  gate(box);
}
(function mountModules() {
  const tabs = document.getElementById('mod-tabs');
  tabs.innerHTML = MODULES.map((m) => `<button role="tab" aria-selected="false" data-mod="${m.id}">${m.title}</button>`).join('');
  for (const t of tabs.querySelectorAll('[role=tab]')) { t.setAttribute('aria-controls', 'mod-body'); t.tabIndex = -1; t.onclick = () => openModule(t.dataset.mod); }
  tabs.querySelector('[role=tab]').tabIndex = 0;
  $('project').addEventListener('change', () => { M.schema = null; });
})();
