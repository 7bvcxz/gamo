// Composition root (ARCHITECTURE §3.1): the only module that wires features into one registry.
// Front ends (cli, mcp, editor-server) build the registry here and call registry.invoke.
import fs from 'node:fs';
import path from 'node:path';
import { Registry, REGISTRY_VERSION } from '../registry/registry.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../core/paths.mjs';
import { discover } from '../workspace/discover.mjs';
import * as meta from '../features/meta/commands.mjs';
import * as workspace from '../features/workspace/commands.mjs';

export const STUDIO_CAPABILITIES = Object.freeze(['registry', 'workspace', 'runs', 'doctor']);

function capabilities(game) {
  const projects = discover(REPO_ROOT).projects.filter((p) => p.kind === 'game' || p.kind === 'nested').filter((p) => !game || p.id === game);
  return {
    studio: { registry_version: REGISTRY_VERSION, capabilities: [...STUDIO_CAPABILITIES] },
    games: projects.map((p) => {
      const f = path.join(STUDIO_ROOT, 'adapters', p.id, 'studio.json');
      return { id: p.id, adopted: fs.existsSync(f), manifest: fs.existsSync(f) ? JSON.parse(fs.readFileSync(f, 'utf8')) : null };
    }),
  };
}

export function buildRegistry() {
  const reg = new Registry();
  meta.register(reg, { capabilities });
  workspace.register(reg);
  return reg;
}
