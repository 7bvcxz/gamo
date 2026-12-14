// Adapter conformance, static part (ADAPTER_CONTRACT §4–§6; Step 07): census vs inventory, seams,
// names, engine-fixed-step eligibility. The live part runs through commands (adapter.conform).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { StudioError } from '../core/errors.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../core/paths.mjs';
import { census, unclassified, efsLint, adapterSymbols, namesCheck, ENGINE_API } from './gdscan.mjs';
import { timeLint, domainOf } from './timelint.mjs';

export function adapterPaths(project) {
  const dir = project.kind === 'studio' ? path.join(REPO_ROOT, path.dirname(project.path), 'adapter') : path.join(STUDIO_ROOT, 'adapters', project.id);
  return { dir, script: path.join(dir, 'adapter.gd'), manifest: path.join(dir, 'studio.json') };
}

export function staticConformance(project) {
  const a = adapterPaths(project); const gameDir = path.join(REPO_ROOT, project.path);
  if (!fs.existsSync(a.script) || !fs.existsSync(a.manifest)) throw new StudioError('E_UNSUPPORTED', `${project.id} has no adapter (expected ${path.relative(REPO_ROOT, a.script)})`);
  const manifestText = fs.readFileSync(a.manifest, 'utf8'); const m = JSON.parse(manifestText);
  const checks = [];
  const add = (id, ok, detail) => checks.push({ id, ok, detail });
  const sites = census(gameDir);
  const un = unclassified(sites, m.frame_loop_inventory ?? []);
  add('T-ADP-CENSUS every frame-loop site is classified by the inventory', un.length === 0, { sites: sites.length, unclassified: un });
  const seams = new Set((m.seams ?? []).map((x) => x.symbol).filter(Boolean));
  const outside = adapterSymbols(a.script).filter((sym) => !seams.has(sym) && !ENGINE_API.has(sym));
  add('T-ADP-SYMBOLS the adapter touches only declared seams', outside.length === 0, { outside });
  const names = namesCheck(gameDir);
  add('T-ADP-NAMES no GamoStudioRunner class and no res://studio/ in the game', names.length === 0, { names });
  const holds = new Set((m.frame_loop_inventory ?? []).filter((e) => e.class === 'hold' || e.class === 'environment').length ? m.hold_reasons : []);
  add('hold reasons are declared with an inventory site', (m.hold_reasons ?? []).every((r) => holds.has(r)), { hold_reasons: m.hold_reasons });
  if ((m.modes ?? []).some((x) => x === 'engine-fixed-step' || x === 'step')) {
    const lint = efsLint(gameDir, { rate: project.physics_ticks_per_second, domainOf: (w) => domainOf(m, w) });
    add('T-EFS-LINT the game is eligible for engine-fixed-step', lint.length === 0, { findings: lint });
  }
  const tl = timeLint(gameDir, m);
  add('T-CLK-LINT every time site is declared in a time domain (or a documented exception)', tl.ok, { sites: tl.sites, counts: tl.counts, problems: tl.problems, unused_exceptions: tl.unused_exceptions });
  return { project: project.id, manifest: path.relative(REPO_ROOT, a.manifest), manifest_sha256: crypto.createHash('sha256').update(manifestText).digest('hex'),
    verified_source_tree_sha256: m.verified_source_tree_sha256 ?? null, checks, ok: checks.every((c) => c.ok) };
}

