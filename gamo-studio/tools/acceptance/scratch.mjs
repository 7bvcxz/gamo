// Scratch folders for the acceptances (Step 26 review F9, F13).
// - removeTree: Studio's evidence is write-once (files 0444, folders 0555: a run's provisioned templates, a sealed
//   record's folder). fs.rmSync cannot unlink inside a 0555 folder, so every folder is made writable first, as
//   tests/helpers/tmp.mjs does.
// - godotEnv: the environment for a Godot started by an acceptance outside Studio (the plain-engine build, deploy-web.sh
//   in a scratch clone). Godot writes its editor data and the project's user folder (logs, app_userdata/<name>) on any
//   start, even `--import`, under XDG_DATA_HOME/XDG_CONFIG_HOME/XDG_CACHE_HOME (HOME when they are unset): all four point
//   into the scratch folder, never at the person's. The export templates are linked in read-only from where the engine
//   keeps them.
import fs from 'node:fs';
import path from 'node:path';

function writable(p) {
  let st; try { st = fs.lstatSync(p); } catch { return; }
  if (st.isSymbolicLink()) return;
  if (st.isDirectory()) { fs.chmodSync(p, 0o755); for (const n of fs.readdirSync(p)) writable(path.join(p, n)); }
}
export function removeTree(dir) { writable(dir); fs.rmSync(dir, { recursive: true, force: true }); }

/** templatesDir: the engine's export templates (…/export_templates/4.7.stable), linked into the scratch data folder. */
export function godotEnv(scratch, { templatesDir = null, base = process.env } = {}) {
  const env = { home: path.join(scratch, 'home'), data: path.join(scratch, 'data'), config: path.join(scratch, 'config'), cache: path.join(scratch, 'cache') };
  for (const d of Object.values(env)) fs.mkdirSync(d, { recursive: true });
  if (templatesDir && fs.existsSync(templatesDir)) {
    const link = path.join(env.data, 'godot', 'export_templates', path.basename(templatesDir));
    fs.mkdirSync(path.dirname(link), { recursive: true }); if (!fs.existsSync(link)) fs.symlinkSync(templatesDir, link);
  }
  return { ...base, HOME: env.home, XDG_DATA_HOME: env.data, XDG_CONFIG_HOME: env.config, XDG_CACHE_HOME: env.cache };
}
