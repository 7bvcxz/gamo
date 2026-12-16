// GAMO Studio Editor modules (Step 24): schema-driven editors over the game's data and views over its assets,
// animation, world, audio, scenarios and QA evidence. Nothing here writes a file or simulates the game: every read and
// every change is a registry command (content.plan/apply/revert/history, asset.*, animation.*, entity.*, capture.frames,
// artifact.get, scenario.*, qa.*), each shown with its CLI. A family the game does not declare is said, not hidden.
'use strict';
// unsaved edits are kept per module: a change left in one module never rides along with another's apply
const M = { schema: null, docs: {}, revision: null, edits: new Map(), lastTx: null, frames: [] };
const editsOf = (id) => { if (!M.edits.has(id)) M.edits.set(id, new Map()); return M.edits.get(id); };
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const project = () => $('project').value;
const ptrGet = (doc, p) => p.split('/').slice(1).reduce((o, k) => (o == null ? undefined : o[k]), doc);
/** The schema's fields made concrete for the data as it is: /levels/*\/coins/*\/at becomes one row per coin. */
function expand(fields, docs) {
  const out = [];
  for (const f of fields) {
    const doc = docs[f.file]; if (!doc) continue;
    const walk = (node, toks, at) => {
      if (!toks.length) { out.push({ ...f, path: at, value: node }); return; }
      const [t, ...rest] = toks;
      if (t === '*') { if (Array.isArray(node)) node.forEach((v, i) => walk(v, rest, `${at}/${i}`)); return; }
      if (node && typeof node === 'object' && t in node) walk(node[t], rest, `${at}/${t}`);
    };
    walk(doc, f.path.split('/').slice(1), '');
  }
  return out;
}
// the families of the issue, each from the roles and paths the game's schema declares
const FAMILIES = [
  { id: 'abilities', title: 'Tools and abilities', pick: (f) => f.role === 'balance' && /^\/player\//.test(f.path) && f.unit !== 'coins' },
  { id: 'economy', title: 'Economy', pick: (f) => f.role === 'balance' && f.unit === 'coins', absent: ['upgrades', 'talents', 'robots', 'production'] },
  { id: 'world', title: 'World, entities and collision', pick: (f) => f.role === 'area' },
  { id: 'ui', title: 'UI and localization', pick: (f) => f.role === 'text' },
  { id: 'data', title: 'All data (generic schema inspector)', pick: (f) => f.role !== 'format' },
];

// ---- data families: edit → preview (content.plan) → apply (content.apply) → undo (content.revert) → audit (history) ----
async function loadData() {
  const s = await run('content.schema', { project: project() }, { quiet: true }); if (!s.ok) return false;
  M.schema = s.result; M.docs = {};
  for (const file of Object.keys(s.result.files ?? {})) { const g = await run('content.get', { project: project(), file }, { quiet: true }); if (g.ok) { M.docs[file] = g.result.value; M.revision = g.result.revision; } }
  return true;
}
function renderFamily(fam, box) {
  const E = editsOf(fam.id);
  const rows = expand(M.schema.fields, M.docs).filter(fam.pick);
  const absent = (fam.absent ?? []).length ? `<p class="dim" data-unsupported="${fam.id}">Not declared by this game: ${fam.absent.join(', ')} — nothing to edit here.</p>` : '';
  if (!rows.length) { box.innerHTML = `<p class="dim" data-unsupported="${fam.id}">This game declares no ${esc(fam.title.toLowerCase())} fields.</p>${absent}`; return; }
  box.innerHTML = `${absent}<table class="fields"><thead><tr><th scope="col">field</th><th scope="col">value</th><th scope="col">unit / bounds</th></tr></thead><tbody>${rows.map((r, i) => {
    const id = `f-${fam.id}-${i}`; const v = E.has(`${r.file}:${r.path}`) ? E.get(`${r.file}:${r.path}`) : r.value;
    const input = r.type === 'boolean' ? `<input id="${id}" type="checkbox" ${v ? 'checked' : ''}>` : (r.type === 'number' || r.type === 'integer') ? `<input id="${id}" type="number" step="${r.type === 'integer' ? 1 : 'any'}" value="${esc(v)}">` : r.type === 'const' ? `<code>${esc(JSON.stringify(v))}</code>` : `<input id="${id}" value="${esc(typeof v === 'string' ? v : JSON.stringify(v))}" data-json="${typeof v === 'string' ? '0' : '1'}">`;
    return `<tr><th scope="row"><label for="${id}">${esc(r.file)}:${esc(r.path)}</label><span class="dim"> ${esc(r.role)}</span></th><td>${input}</td><td class="dim">${esc(r.unit ?? '')} ${r.bounds ? esc(JSON.stringify(r.bounds)) : ''}</td></tr>`;
  }).join('')}</tbody></table>
  <div class="row"><label for="reason-${fam.id}">Reason</label><input id="reason-${fam.id}" value="edited in the editor" size="28">
  <button data-command="content.plan" id="plan-${fam.id}">Preview change</button><button data-command="content.apply" id="apply-${fam.id}" disabled>Apply</button>
  <button id="discard-${fam.id}" title="forget the unsaved edits in this module (nothing was written)">Discard edits</button><button data-command="content.revert" id="undo-${fam.id}">Undo last</button><button data-command="content.history" id="hist-${fam.id}">History</button></div>
  <pre class="tree" id="diff-${fam.id}" tabindex="0" aria-live="polite"></pre>`;
  rows.forEach((r, i) => {
    const el = document.getElementById(`f-${fam.id}-${i}`); if (!el) return;
    el.onchange = () => { let v; if (el.type === 'checkbox') v = el.checked; else if (el.type === 'number') v = r.type === 'integer' ? parseInt(el.value, 10) : Number(el.value); else if (el.dataset.json === '1') { try { v = JSON.parse(el.value); } catch { say(`${r.path}: not JSON`, true); return; } } else v = el.value; E.set(`${r.file}:${r.path}`, v); document.getElementById(`apply-${fam.id}`).disabled = true; };
  });
  const changes = () => [...E].map(([k, value]) => { const [file, p] = [k.slice(0, k.indexOf(':')), k.slice(k.indexOf(':') + 1)]; return { ...(file !== 'content' ? { file } : {}), path: p, value }; });
  document.getElementById(`plan-${fam.id}`).onclick = async () => {
    const env = await run('content.plan', { project: project(), changes: changes(), expected_revision: M.revision }); const out = document.getElementById(`diff-${fam.id}`);
    if (!env.ok) { out.textContent = JSON.stringify(env.error, null, 1); return; }
    out.textContent = JSON.stringify({ ok: env.result.ok, problems: env.result.problems, diff: env.result.diff, takes_effect: env.result.takes_effect }, null, 1);
    document.getElementById(`apply-${fam.id}`).disabled = !(env.result.ok && changes().length);
    if (!env.result.ok) say(`the change is refused: ${(env.result.problems ?? []).map((p) => p.detail).join('; ')}`, true);
  };
  document.getElementById(`apply-${fam.id}`).onclick = async () => {
    const env = await run('content.apply', { project: project(), changes: changes(), expected_revision: M.revision, reason: document.getElementById(`reason-${fam.id}`).value || 'edited in the editor' });
    if (env.ok) { M.lastTx = env.result.transaction; E.clear(); await loadData(); renderFamily(fam, box); document.getElementById(`diff-${fam.id}`).textContent = `applied ${M.lastTx}; takes effect: ${JSON.stringify(env.result.takes_effect)}`; }
  };
  document.getElementById(`undo-${fam.id}`).onclick = async () => {
    const h = await run('content.history', { project: project(), limit: 20 }, { quiet: true }); const tx = M.lastTx ?? h.result?.entries?.find((e) => e.state === 'committed' && !e.reverted_by)?.transaction;
    if (!tx) { say('nothing to undo', true); return; }
    const env = await run('content.revert', { project: project(), transaction: tx, expected_revision: M.revision, reason: 'undone in the editor' });
    if (env.ok) { M.lastTx = null; E.clear(); await loadData(); renderFamily(fam, box); document.getElementById(`diff-${fam.id}`).textContent = `reverted ${tx}`; }
  };
  document.getElementById(`discard-${fam.id}`).onclick = () => { const n = E.size; E.clear(); renderFamily(fam, box); say(`${n} unsaved edit(s) discarded; nothing was written`); };
  document.getElementById(`hist-${fam.id}`).onclick = async () => { const h = await run('content.history', { project: project(), limit: 20 }); document.getElementById(`diff-${fam.id}`).textContent = JSON.stringify(h.result?.entries ?? h.error, null, 1); };
}

// ---- assets: provenance, the grid, validation and the engine's own drawing --------------------------------------
const field = (id, label, value, size = 30) => `<label for="${id}">${esc(label)}</label><input id="${id}" value="${esc(value)}" size="${size}">`;
const val = (id) => document.getElementById(id).value.trim();
const jsonVal = (id) => { const t = val(id); if (!t) return undefined; try { return JSON.parse(t); } catch { say(`${id}: not JSON`, true); throw new Error('not JSON'); } };
async function artifactUrl(runId, rel, sha256) { const a = await run('artifact.get', { run: runId, path: rel, ...(sha256 ? { sha256 } : {}) }, { quiet: true }); return a.ok && a.result.content_base64 ? `data:image/png;base64,${a.result.content_base64}` : ''; }
async function renderAssets(box) {
  const refs = expand(M.schema.fields, M.docs).filter((f) => f.role === 'asset' && typeof f.value === 'string' && /\.png$/.test(f.value));
  const root = (M.schema.files.content ?? '').replace(/data\/content\.json$/, '');
  const setRows = (sets) => sets.flatMap((st) => st.versions.map((v) => `<tr><th scope="row">${esc(st.name)}</th><td>${esc(v.version)}${v.version === st.current ? ' (current)' : ''}</td><td>${esc(v.license)}</td><td>${esc(v.origin ?? '')}<br><span class="dim">${esc(v.source)} · ${esc(String(v.sha256).slice(0, 12))}</span></td><td>${v.sliced ? 'sliced' : 'not sliced'} · ${esc(v.accepted)} / ${esc(v.rejected)} · ${v.packed ? 'packed' : 'not packed'}</td></tr>`)).join('') || '<tr><td colspan="5" class="dim">none imported yet</td></tr>';
  const sets = (await run('asset.list', { project: project() }, { quiet: true })).result?.sets ?? [];
  const refreshSets = async () => { const l = await run('asset.list', { project: project() }, { quiet: true }); if (l.ok) document.querySelector('#asset-sets tbody').innerHTML = setRows(l.result.sets ?? []); };
  const inspected = []; for (const r of refs) { const p = `${root}${r.value.replace(/^res:\/\//, '')}`; inspected.push({ r, p, i: await run('asset.inspect', { path: p }, { quiet: true }) }); }
  const firstRef = inspected[0]?.p ?? '';
  box.innerHTML = `<h3>Asset sets of this project (asset.list): versions, licence and provenance</h3>
    <table class="fields" id="asset-sets"><thead><tr><th scope="col">set</th><th scope="col">version</th><th scope="col">licence</th><th scope="col">origin / source</th><th scope="col">sliced · accepted / rejected · packed</th></tr></thead><tbody>${setRows(sets)}</tbody></table>
    <h3>Import (asset.import): the original kept once, content-addressed, with its licence</h3>
    <div class="row">${field('as-path', 'PNG', firstRef, 44)}${field('as-name', 'set', 'landmark', 14)}${field('as-license', 'licence', '', 18)}${field('as-origin', 'origin', '', 18)}<button id="as-import" data-command="asset.import">Import</button></div>
    <h3>Grid (asset.slice), checks (asset.validate), atlas (asset.pack)</h3>
    <div class="row">${field('as-grid', 'grid JSON', '{"cols":2,"rows":1,"cell":[12,12]}', 26)}${field('as-manifest', 'or manifest', '', 26)}${field('as-names', 'names JSON', '', 16)}<button id="as-slice" data-command="asset.slice">Slice</button>
      ${field('as-cell', 'cell spec', '', 10)}<button id="as-validate" data-command="asset.validate">Validate</button><button id="as-pack" data-command="asset.pack">Pack</button></div>
    <div id="as-cells" class="cells" aria-label="the cells and what the checks said"></div>
    <h3>In the engine (asset.preview): drawn at the project's scale in the running game and measured</h3>
    <div class="row">${field('as-sprite', 'sprite', '', 14)}${field('as-scale', 'scale', '', 5)}${field('as-pos', 'position JSON', '[300,60]', 10)}<button id="as-preview" data-command="asset.preview">Draw in the engine</button></div>
    <div id="as-engine" class="engine-shot"></div>
    <h3>Images the game's data names (asset.inspect)</h3>
    <table class="fields"><thead><tr><th scope="col">field</th><th scope="col">file</th><th scope="col">size</th><th scope="col">sha256</th></tr></thead><tbody>${inspected.map(({ r, p, i }) => `<tr><th scope="row">${esc(r.path)}</th><td>${esc(p)}</td><td>${i.ok ? `${i.result.width_px}×${i.result.height_px}` : esc(i.error?.code)}</td><td class="dim">${i.ok ? esc(i.result.sha256.slice(0, 12)) : ''}</td></tr>`).join('')}</tbody></table>`;
  const grid = new Map();   // cell name -> {rect, ok, problems}: the slice's rects, then each check's verdict
  const cells = (rows) => { for (const c of rows) grid.set(c.name, { ...(grid.get(c.name) ?? {}), ...Object.fromEntries(Object.entries(c).filter(([, v]) => v !== undefined)) }); rows = [...grid.entries()].map(([name, c]) => ({ name, ...c })); document.getElementById('as-cells').innerHTML = `<table class="fields"><thead><tr><th scope="col">cell</th><th scope="col">source rect</th><th scope="col">check</th></tr></thead><tbody>${rows.map((c) => `<tr data-cell="${esc(c.name)}" class="${c.ok === false ? 'bad' : ''}"><th scope="row">${esc(c.name)}</th><td>${esc(JSON.stringify(c.rect ?? ''))}</td><td>${c.ok === undefined ? '' : c.ok ? 'accepted' : `rejected: ${esc((c.problems ?? []).map((p) => `${p.code} — ${p.detail}`).join('; '))}`}</td></tr>`).join('')}</tbody></table>`; };
  const A = () => ({ project: project(), name: val('as-name') });
  document.getElementById('as-import').onclick = async () => { const e = await run('asset.import', { ...A(), path: val('as-path'), license: val('as-license'), ...(val('as-origin') ? { origin: val('as-origin') } : {}) }); if (e.ok) { await refreshSets(); say(`imported ${e.result.name} v${e.result.version} (${e.result.sha256.slice(0, 12)})${e.result.new_version ? '' : ' — the same bytes as before'}`); } };
  document.getElementById('as-slice').onclick = async () => { let inp; try { inp = { ...A(), ...(val('as-manifest') ? { manifest: val('as-manifest') } : { grid: jsonVal('as-grid') }), ...(val('as-names') ? { names: jsonVal('as-names') } : {}) }; } catch { return; } const e = await run('asset.slice', inp); if (e.ok) { grid.clear(); cells(e.result.cells.map((c) => ({ name: c.name, rect: c.source_rect }))); } await refreshSets(); };
  document.getElementById('as-validate').onclick = async () => { const e = await run('asset.validate', { ...A(), ...(val('as-cell') ? { cell: val('as-cell') } : {}) }); if (e.ok) { cells([...e.result.accepted.map((n) => ({ name: n, ok: true, problems: [] })), ...e.result.rejected.map((r) => ({ name: r.name, ok: false, problems: r.problems }))]); await refreshSets(); say(`${e.result.accepted.length} accepted, ${e.result.rejected.length} rejected`, e.result.rejected.length > 0); } };
  document.getElementById('as-pack').onclick = async () => { const e = await run('asset.pack', A()); if (e.ok) await refreshSets(); if (e.ok) say(`packed ${Object.keys(e.result.sprites).length} sprites into ${e.result.pages.length} page(s); excluded: ${(e.result.excluded ?? []).join(', ') || 'none'}`); };
  document.getElementById('as-preview').onclick = async () => {
    if (!state.session) { say('select a rendered session first', true); return; }
    let pos; try { pos = jsonVal('as-pos'); } catch { return; }
    const e = await run('asset.preview', { session: state.session, ...A(), sprite: val('as-sprite'), ...(val('as-scale') ? { scale: Number(val('as-scale')) } : {}), ...(pos ? { position: pos } : {}) }); if (!e.ok) return;
    const [b, a] = [await artifactUrl(state.session, e.result.before), await artifactUrl(state.session, e.result.after)];
    document.getElementById('as-engine').innerHTML = `<p class="${e.result.match && e.result.margins_transparent ? '' : 'bad'}" id="as-verdict">scale ${esc(e.result.scale)} · expected ${esc(JSON.stringify(e.result.expected))} · measured ${esc(JSON.stringify(e.result.measured))} · ${e.result.match ? 'where and as large as the spec says' : 'NOT where the spec says'} · margins ${e.result.margins_transparent ? 'transparent' : `${esc(e.result.changed_in_margin)} pixels changed`}</p><figure><img src="${b}" alt="the game before the sprite was drawn"><figcaption>before</figcaption></figure><figure><img src="${a}" id="as-after" alt="the game with the sprite drawn by the engine"><figcaption>after (the engine's own pixels)</figcaption></figure>`;
  };
}
// ---- animation: clips, the timeline with anchors and grip, validation and the engine ------------------------------
async function renderAnimation(box) {
  const clips = (await run('animation.list', { project: project() }, { quiet: true })).result?.clips ?? [];
  const lm = M.docs.content?.landmark; const root = (M.schema.files.content ?? '').replace(/data\/content\.json$/, '');
  // a starting definition from the data where it says enough (the landmark: an image of N frames side by side)
  let draft = { clip: 'clip', kind: 'idle', facing: 'right', facing_source: '', atlas: '', frames: [] };
  if (lm?.asset && lm.frames) { const ins = await run('asset.inspect', { path: `${root}${lm.asset.replace(/^res:\/\//, '')}` }, { quiet: true }); if (ins.ok) { const w = ins.result.width_px / lm.frames; const h = ins.result.height_px; draft = { clip: lm.id ?? 'landmark', kind: 'idle', facing: 'right', facing_source: '', atlas: `${root}${lm.asset.replace(/^res:\/\//, '')}`, frames: Array.from({ length: lm.frames }, (_, k) => ({ rect: [k * w, 0, w, h], anchor: [w / 2, h / 2], duration_ticks: 15 })) }; } }
  const clipItems = (cs) => cs.map((c) => `<li><button data-clip="${esc(c.clip)}">${esc(c.clip)}</button><span class="dim">${esc(c.kind)} · faces ${esc(c.facing)} (the other way is its mirror) · ${esc(c.frames)} frames · ${esc(c.ticks)} ticks${c.loop ? ' · loops' : ''}</span></li>`).join('') || '<li class="dim">none defined in this Studio home yet</li>';
  box.innerHTML = `<h3>Clips (animation.list)</h3><ul class="list" id="clips">${clipItems(clips)}</ul>
    <h3>Define (animation.define): frames, durations in game ticks, anchors, chest and grip, facing</h3>
    <p class="dim">facing_source is required: which way a body faces cannot be told from pixels. The draft below comes from the game's data where it says enough.</p>
    <textarea id="an-def" rows="9" spellcheck="false" aria-label="the clip definition (JSON)">${esc(JSON.stringify(draft, null, 1))}</textarea>
    <div class="row"><label class="check"><input id="an-over" type="checkbox"> overwrite an existing clip</label><button id="an-define" data-command="animation.define">Define</button></div>
    <h3>Timeline</h3><div id="an-timeline" class="anim-timeline" aria-label="the clip's frames along its ticks"></div><pre class="tree" id="clip" tabindex="0"></pre>
    <div class="row"><button id="an-validate" data-command="animation.validate">Validate from the pixels</button>${field('an-node', 'node in the game', 'Beacon', 12)}${field('an-entity', 'entity', 'beacon', 10)}${field('an-ticks', 'ticks', '40', 4)}<button id="an-observe" data-command="animation.observe">Observe in the engine</button></div>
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
    const e = await run('animation.define', { project: project(), ...def, ...(document.getElementById('an-over').checked ? { overwrite: true } : {}) }); if (e.ok) { await refreshClips(); await timeline(e.result.clip); }
  };
  document.getElementById('an-validate').onclick = async () => {
    if (!current) { say('define or pick a clip first', true); return; }
    const e = await run('animation.validate', { project: project(), clip: current }); if (!e.ok) return;
    document.getElementById('an-result').innerHTML = `<p class="${e.result.ok ? '' : 'bad'}" id="an-verdict">validate: ${e.result.ok ? 'ok' : 'problems'}</p><ul class="list">${e.result.frames.map((f) => `<li><span>${esc(f.name)}</span><span class="dim">${f.problems.length ? esc(f.problems.map((p) => `${p.code}: ${p.detail}`).join('; ')) : 'ok'}</span></li>`).join('')}</ul>`;
  };
  document.getElementById('an-observe').onclick = async () => {
    if (!current) { say('define or pick a clip first', true); return; } if (!state.session) { say('select a rendered session first', true); return; }
    const e = await run('animation.observe', { session: state.session, project: project(), clip: current, node: val('an-node'), ...(val('an-entity') ? { entity: val('an-entity') } : {}), ticks: Number(val('an-ticks')) || 40 }); if (!e.ok) return;
    const fr = e.result.frames ?? []; const off = fr.filter((f) => f.by_pixels !== 0 || f.placed?.residual > 0);
    document.getElementById('an-result').innerHTML = `<p class="${e.result.ok ? '' : 'bad'}" id="an-observed">observed in the engine over ${fr.length} ticks: ${e.result.ok ? 'the frame, pixels and place the clip says at every tick' : `${off.length} ticks differ`}</p><ol class="list">${fr.slice(0, 60).map((f) => `<li><span>tick ${esc(f.tick)} · frame ${esc(f.drawn)}${f.mirrored ? ' (mirrored)' : ''}</span><span class="dim">at ${esc(JSON.stringify(f.rect?.slice(0, 2)))} · residual ${esc(f.placed?.residual)} · pixels ${esc(f.pixel_distance)}</span></li>`).join('')}</ol>`;
  };
}
// ---- world: entities over the runtime's own frame ----------------------------------------------------------------
async function renderWorld(box) {
  box.innerHTML = `<p class="dim">Entities from the running game (entity.list) drawn over its last frame, with the data's collision rectangles; edit positions and rectangles in the table.</p><div class="overlay"><img id="world-img" alt="the runtime frame under the overlay"><canvas id="world-ov" width="640" height="360" aria-label="entities and collision rectangles"></canvas></div><div id="world-fields"></div>`;
  renderFamily(FAMILIES.find((f) => f.id === 'world'), document.getElementById('world-fields'));
  if (!state.session) { box.querySelector('p').textContent += ' Select a rendered session to see the overlay.'; return; }
  const fr = await api(`/api/frame?session=${encodeURIComponent(state.session)}`); if (fr.blob) document.getElementById('world-img').src = URL.createObjectURL(fr.blob);
  const el = await run('entity.list', { session: state.session, limit: 500 }, { quiet: true }); const st = await run('state.get', { session: state.session, select: 'level' }, { quiet: true });
  const g = document.getElementById('world-ov').getContext('2d'); g.clearRect(0, 0, 640, 360);
  const lv = (M.docs.content?.levels ?? []).find((x) => x.level === (st.result?.state?.level ?? st.result?.value ?? 1)) ?? M.docs.content?.levels?.[0];
  g.strokeStyle = '#ff7b72'; g.lineWidth = 2; for (const b of lv?.blocks ?? []) g.strokeRect(b.rect[0], b.rect[1], b.rect[2], b.rect[3]);
  g.fillStyle = 'rgba(108,182,255,.9)'; g.font = '10px monospace';
  for (const e of el.result?.items ?? []) { const x = e.summary?.x; const y = e.summary?.y; if (typeof x !== 'number') continue; g.strokeStyle = '#6cb6ff'; g.strokeRect(x - 8, y - 8, 16, 16); g.fillText(e.id, x + 10, y - 10); }
}
// ---- audio and FX --------------------------------------------------------------------------------------------------
async function renderAudio(box) {
  const ev = state.session ? await run('events.since', { session: state.session, seq: 0, limit: 1000, kinds: ['sfx'] }, { quiet: true }) : null;
  const qa = await run('qa.report', { project: project() }, { quiet: true });
  box.innerHTML = `<p class="dim">Sound events of the running game at their ticks (events.since, kind sfx), and the audio checks of the last QA runs (qa.report). <span data-unsupported="audio-buses">Buses, volumes and FX timing are not declared by this game's data: nothing to edit here.</span> Listening is not measured.</p>
    <ol class="list">${(ev?.result?.events ?? []).map((e) => `<li><span>tick ${esc(e.tick)}</span><span class="dim">${esc(e.data?.sound)}</span></li>`).join('') || '<li class="dim">no sound event yet (select a session and play)</li>'}</ol>
    <p class="dim">QA runs: ${esc((qa.result?.runs ?? []).length)} — open one in the QA tab.</p>`;
}
// ---- scenarios, QA and the 10-frame evidence viewer ----------------------------------------------------------------
async function renderQA(box) {
  const sc = await run('scenario.list', { project: project() }, { quiet: true }); const qa = await run('qa.report', { project: project() }, { quiet: true });
  box.innerHTML = `<div class="row"><label for="ev-n">Frames</label><input id="ev-n" type="number" min="10" max="60" value="10"><button id="ev-cap" data-command="capture.screenshot" title="time.step 1 then capture.screenshot, N times (the session is paused first)">Step and capture N frames</button></div>
    <div id="strip" class="strip" aria-label="consecutive frames"></div><div class="row"><button id="ev-prev">◀ frame</button><span id="ev-at" aria-live="polite"></span><button id="ev-next">frame ▶</button></div><img id="ev-big" alt="the selected frame" hidden>
    <h3>Scenarios (scenario.list)</h3><ul class="list">${(sc.result?.scenarios ?? []).map((s) => `<li><span>${esc(s.id)}</span><span class="dim">${esc(s.kind ?? '')}</span></li>`).join('')}</ul>
    <h3>QA runs (qa.report)</h3><ul class="list">${(qa.result?.runs ?? []).slice(-10).map((r) => `<li><span>${esc(r.run)}</span><span class="dim">${esc(r.gate ?? r.problem ?? '')}</span></li>`).join('') || '<li class="dim">none yet</li>'}</ul>`;
  let at = 0;
  const show = async (k) => { if (!M.frames.length) return; at = Math.max(0, Math.min(M.frames.length - 1, k)); const f = M.frames[at]; document.getElementById('ev-at').textContent = `frame ${at + 1}/${M.frames.length} · tick ${f.tick} · frame id ${f.frame ?? '?'} · ${String(f.sha256 ?? '').slice(0, 12)}${f.verified ? ' · verified' : ' · NOT verified'}`; const big = document.getElementById('ev-big'); big.src = f.url; big.hidden = false; for (const [i, t] of [...document.querySelectorAll('#strip img')].entries()) t.classList.toggle('sel', i === at); };
  document.getElementById('ev-prev').onclick = () => show(at - 1); document.getElementById('ev-next').onclick = () => show(at + 1);
  document.getElementById('ev-cap').onclick = async () => {
    if (!state.session) { say('select a rendered session first', true); return; }
    // frames are looked at stepped, as Studio's visual QA does: one tick run, one picture of it, N times. A free-running
    // clock draws frames between ticks and a fast one skips ticks, so neither is "consecutive frames" of the game.
    const n = Math.max(10, Math.min(60, Number(document.getElementById('ev-n').value) || 10)); M.frames = [];
    const p = await run('time.pause', { session: state.session }, { quiet: true }); if (!p.ok) return;
    for (let k = 0; k < n; k++) {
      const st = await run('time.step', { session: state.session, ticks: 1 }, { quiet: true }); if (!st.ok) return;
      const sh = await run('capture.screenshot', { session: state.session, scenario: 'editor evidence viewer' }, { quiet: k < n - 1 }); if (!sh.ok) return;
      const a = await run('artifact.get', { run: state.session, path: sh.result.path, sha256: sh.result.sha256 }, { quiet: true });
      M.frames.push({ ...sh.result, stepped_to: st.result.tick, verified: a.ok, url: a.ok && a.result.content_base64 ? `data:image/png;base64,${a.result.content_base64}` : '' });
    }
    document.getElementById('strip').innerHTML = M.frames.map((f, i) => `<figure><img src="${f.url}" alt="frame ${i + 1}, tick ${esc(f.tick)}"><figcaption>${esc(f.tick)}</figcaption></figure>`).join('');
    const consecutive = M.frames.every((f, i) => String(f.tick) === String(f.stepped_to) && (i === 0 || Number(f.tick) === Number(M.frames[i - 1].tick) + 1));
    say(`${M.frames.length} frames, ticks ${M.frames[0]?.tick}–${M.frames.at(-1)?.tick}; consecutive: ${consecutive}; distinct pictures: ${new Set(M.frames.map((f) => f.sha256)).size}`, !consecutive); show(0);
  };

}

const MODULES = [
  { id: 'abilities', title: 'Tools & abilities', render: (b) => renderFamily(FAMILIES[0], b) },
  { id: 'economy', title: 'Economy', render: (b) => renderFamily(FAMILIES[1], b) },
  { id: 'world', title: 'World & collision', render: renderWorld },
  { id: 'ui', title: 'UI & localization', render: (b) => renderFamily(FAMILIES[3], b) },
  { id: 'assets', title: 'Assets', render: renderAssets },
  { id: 'animation', title: 'Animation', render: renderAnimation },
  { id: 'audio', title: 'Audio & FX', render: renderAudio },
  { id: 'qa', title: 'Scenarios, QA & evidence', render: renderQA },
  { id: 'data', title: 'All data', render: (b) => renderFamily(FAMILIES[4], b) },
];
async function openModule(id) {
  for (const t of document.querySelectorAll('#mod-tabs [role=tab]')) { t.setAttribute('aria-selected', String(t.dataset.mod === id)); t.tabIndex = t.dataset.mod === id ? 0 : -1; }
  const gen = (M.gen = (M.gen ?? 0) + 1);   // a module opened later wins: an earlier one still loading does not draw over it
  const real = document.getElementById('mod-body'); real.innerHTML = '<p class="dim">loading…</p>';
  const box = document.createElement('div');
  // the data is read again each time a module opens: a change made by the CLI or another editor is what it shows
  if (M.project !== project()) { M.project = project(); M.edits.clear(); }
  const prev = M.revision;
  if (!(await loadData())) { real.innerHTML = '<p class="dim" data-unsupported="data">This project has no data schema (content.schema): no data module.</p>'; return; }
  if (prev && prev !== M.revision && [...M.edits.values()].some((e) => e.size)) say('the data changed since you read it: your unsaved edits are kept — preview again before applying', true);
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
