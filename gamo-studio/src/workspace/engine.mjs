// The engine part of build identity and of `doctor`: the Godot binary's version and SHA-256, and
// the Web export templates' hashes. Hashes are cached by (path, size, mtime) for the process.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';

const cache = new Map();
function fileSha(p) {
  const st = fs.statSync(p); const key = `${p}|${st.size}|${st.mtimeMs}`;
  if (!cache.has(key)) cache.set(key, crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex'));
  return cache.get(key);
}
export function godotBinary(env = process.env) {
  const name = env.GODOT || 'godot';
  if (name.includes('/')) return fs.realpathSync(name);
  for (const dir of (env.PATH || '').split(':')) { const p = path.join(dir, name); if (fs.existsSync(p)) return fs.realpathSync(p); }
  return null;
}
export function engineIdentity({ env = process.env, templateFiles = ['web_nothreads_debug.zip', 'web_nothreads_release.zip'] } = {}) {
  const bin = godotBinary(env);
  const version = bin ? execFileSync(bin, ['--version'], { encoding: 'utf8' }).trim() : null;
  const tplDir = realTemplateDir(version, env);
  const templates = {};
  for (const f of templateFiles) { const p = path.join(tplDir ?? '', f); templates[f] = tplDir && fs.existsSync(p) ? fileSha(p) : null; }
  return { version, binary: bin, binary_sha256: bin ? fileSha(bin) : null, templates_dir: tplDir, templates };
}
export function realTemplateDir(version, env = process.env) {
  if (!version) return null;
  const data = env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share');
  return path.join(data, 'godot', 'export_templates', version.split('.').slice(0, 2).join('.') + '.stable');
}
