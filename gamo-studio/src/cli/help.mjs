// Generated help (ADR-0011, Step 06): usage text built from a command's definition — the same
// source as validation, so help cannot disagree with what the command accepts.
const flag = (k) => `--${k.replace(/_/g, '-')}`;
function typeText(s = {}) {
  if (s.enum) return s.enum.join('|');
  const t = [].concat(s.type ?? (s.properties ? 'object' : 'json')).join('|');
  return t + (s.format ? `:${s.format}` : '') + (s['x-unit'] ? ` (${s['x-unit']})` : '');
}

export function usageLine(def) {
  const props = def.input?.properties ?? {}; const req = new Set(def.input?.required ?? []);
  const pos = def.cli?.positional ?? [];
  const parts = [`gstudio ${def.id}`];
  for (const p of pos) parts.push(req.has(p) ? `<${p}>` : `[<${p}>]`);
  for (const [k, s] of Object.entries(props)) {
    if (pos.includes(k)) continue;
    const v = s.type === 'boolean' ? flag(k) : `${flag(k)} <${typeText(s)}>`;
    parts.push(req.has(k) ? v : `[${v}]`);
  }
  return parts.join(' ');
}

export function helpText(def) {
  const props = def.input?.properties ?? {}; const req = new Set(def.input?.required ?? []);
  const out = [`${def.id} (v${def.version}) — ${def.summary}`, '', `usage: ${usageLine(def)}`, ''];
  if (Object.keys(props).length) {
    out.push('input:');
    for (const [k, s] of Object.entries(props)) out.push(`  ${flag(k).padEnd(22)} ${typeText(s)}${req.has(k) ? ', required' : ''}${s.description ? ` — ${s.description}` : ''}`);
    out.push('');
  }
  out.push(`side effect: ${def.side_effect}${['read', 'capture', 'input', 'control'].includes(def.side_effect) ? '' : ` (needs --allow ${def.side_effect})`}`);
  out.push(`timeout: ${def.timeout_ms} ms${def.cancellable ? ', cancellable (Ctrl-C cancels it)' : ''}${def.dry_run ? ', supports --dry-run' : ''}${def.stateful ? ', runs in the gateway daemon (gstudio daemon.start)' : ''}`);
  if (def.errors?.length) out.push(`errors: ${def.errors.join(', ')}`);
  const ex = def.examples.filter((e) => e.cli).map((e) => `  ${e.cli}`);
  if (ex.length) out.push('', 'examples:', ...ex);
  out.push('', 'common options: --json OBJ (input as JSON; int64 as strings) · --allow CLASS,… · --dry-run · --ndjson · --registry-version V · --no-log');
  return out.join('\n') + '\n';
}

export function overviewText(registry) {
  const list = registry.list(); const caps = [...new Set(list.map((c) => c.capability))].sort();
  const out = ['gstudio — GAMO Studio command line. Every command is a registry command; output is one JSON envelope.', '', 'usage: gstudio <command> [options]   ·   gstudio help <command>   ·   gstudio batch <file.ndjson|->', ''];
  for (const cap of caps) { out.push(`${cap}:`); for (const c of list.filter((x) => x.capability === cap)) out.push(`  ${c.id.padEnd(22)} ${c.summary}`); out.push(''); }
  return out.join('\n');
}
