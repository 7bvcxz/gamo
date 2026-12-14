// Minimal readers for project.godot and export_presets.cfg (INI-like). Only what discovery needs.
import fs from 'node:fs';

export function readIni(file) {
  const out = {}; let section = '';
  if (!fs.existsSync(file)) return null;
  for (const raw of fs.readFileSync(file, 'utf8').split('\n')) {
    const line = raw.trim();
    if (!line || line.startsWith(';')) continue;
    const sec = /^\[(.+)\]$/.exec(line);
    if (sec) { section = sec[1]; out[section] ??= {}; continue; }
    const kv = /^([^=]+?)=(.*)$/.exec(line);
    if (kv) { (out[section] ??= {})[kv[1].trim()] = unquote(kv[2].trim()); }
  }
  return out;
}
const unquote = (v) => (v.startsWith('"') && v.endsWith('"') ? v.slice(1, -1) : v);

export function readProject(dir) {
  const p = readIni(`${dir}/project.godot`) ?? {};
  const app = p.application ?? {};
  const presets = readIni(`${dir}/export_presets.cfg`) ?? {};
  const exports = Object.entries(presets).filter(([s]) => /^preset\.\d+$/.test(s))
    .map(([s, v]) => ({ name: v.name, platform: v.platform, exclude_filter: v.exclude_filter ?? '', include_filter: v.include_filter ?? '' }));
  const customDir = app['config/use_custom_user_dir'] === 'true' ? (app['config/custom_user_dir_name'] || null) : null;
  return {
    name: app['config/name'] ?? null,
    version: app['config/version'] ?? null,
    main_scene: app['run/main_scene'] ?? null,
    renderer: p.rendering?.['renderer/rendering_method'] ?? null,
    physics_ticks_per_second: Number(p.physics?.['common/physics_ticks_per_second'] ?? 60),
    autoloads: Object.keys(p.autoload ?? {}),
    custom_user_dir: customDir,
    exports,
  };
}
