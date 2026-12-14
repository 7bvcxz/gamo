// Adapter conformance, static part (ADAPTER_CONTRACT §4–§6; Steps 07–08): census vs inventory, seams,
// names, hold reasons, engine-fixed-step eligibility, the time-domain lint. The live part runs
// through commands (adapter.conform).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../core/errors.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../core/paths.mjs';
import { census, unclassified, efsLint, adapterSymbols, namesCheck, ENGINE_API } from './gdscan.mjs';
import { timeLint, domainOf } from './timelint.mjs';

export function adapterPaths(project, repo = REPO_ROOT) {
  const dir = project.kind === 'studio' ? path.join(repo, path.dirname(project.path), 'adapter') : path.join(repo === REPO_ROOT ? STUDIO_ROOT : path.join(repo, 'gamo-studio'), 'adapters', project.id);
  return { dir, script: path.join(dir, 'adapter.gd'), manifest: path.join(dir, 'studio.json') };
}

/** The rate Studio launches engine-fixed-step with: the adapter's quantum (CLOCK §6), else the project setting. */
export function quantumRate(manifest, project) {
  const q = manifest?.quantum?.value; return q && q.num > 0 ? q.den / q.num : project.physics_ticks_per_second;
}

/** The efsLint options an adapter's declarations give: its rate, the time domain of a site, and its declared hold sites. */
export function efsOptions(manifest, project) {
  const holds = new Set((manifest?.frame_loop_inventory ?? []).filter((e) => (e.class === 'hold' || e.class === 'environment') && (e.hold_reasons ?? []).length).map((e) => e.where));
  return { rate: quantumRate(manifest, project), domainOf: (w) => domainOf(manifest, w), holdSite: (w) => holds.has(w) };
}

export function staticConformance(project, repo = REPO_ROOT) {
  const a = adapterPaths(project, repo); const gameDir = path.join(repo, project.path);
  if (!fs.existsSync(a.script) || !fs.existsSync(a.manifest)) throw new StudioError('E_UNSUPPORTED', `${project.id} has no adapter (expected ${path.relative(repo, a.script)})`);
  const manifestText = fs.readFileSync(a.manifest, 'utf8'); const m = JSON.parse(manifestText);
  const checks = [];
  const add = (id, ok, detail) => checks.push({ id, ok, detail });
  const sites = census(gameDir);
  const un = unclassified(sites, m.frame_loop_inventory ?? []);
  add('T-ADP-CENSUS every frame-loop site (callbacks, handlers, deferred targets, reached functions) is classified by the inventory', un.length === 0, { sites: sites.length, unclassified: un });
  const seams = new Set((m.seams ?? []).map((x) => x.symbol).filter(Boolean));
  const outside = adapterSymbols(a.script).filter((sym) => !seams.has(sym) && !ENGINE_API.has(sym));
  add('T-ADP-SYMBOLS the adapter touches only declared seams', outside.length === 0, { outside });
  const names = namesCheck(gameDir);
  add('T-ADP-NAMES no GamoStudioRunner class and no res://studio/ in the game', names.length === 0, { names });
  // every declared hold reason is raised or ended at an inventoried hold/environment site, and every
  // reason a site names is declared (the first version passed any list once one site existed; review H-2)
  const declared = new Set(m.hold_reasons ?? []);
  const named = new Set((m.frame_loop_inventory ?? []).filter((e) => e.class === 'hold' || e.class === 'environment').flatMap((e) => e.hold_reasons ?? []));
  const missing = [...declared].filter((r) => !named.has(r)); const undeclared = [...named].filter((r) => !declared.has(r));
  add('hold reasons: each declared reason has an inventory site, and each site\'s reason is declared', missing.length === 0 && undeclared.length === 0, { hold_reasons: [...declared], without_site: missing, undeclared });
  if ((m.modes ?? []).some((x) => x === 'engine-fixed-step' || x === 'step')) {
    const lint = efsLint(gameDir, efsOptions(m, project));
    add('T-EFS-LINT the game is eligible for engine-fixed-step', lint.length === 0, { findings: lint });
  }
  const tl = timeLint(gameDir, m);
  add('T-CLK-LINT every time site is declared in a time domain (or a documented exception)', tl.ok, { sites: tl.sites, counts: tl.counts, problems: tl.problems, unused_exceptions: tl.unused_exceptions });
  return { project: project.id, manifest: path.relative(repo, a.manifest), manifest_sha256: crypto.createHash('sha256').update(manifestText).digest('hex'),
    verified_source_tree_sha256: m.verified_source_tree_sha256 ?? null, checks, ok: checks.every((c) => c.ok) };
}
