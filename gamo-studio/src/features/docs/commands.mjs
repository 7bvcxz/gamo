// docs.commands (Step 06): the command reference generated from the registry — never written by
// hand. `npm run docs` writes it to architecture/COMMANDS.md; a test fails if that file is stale.
const typeOf = (s) => (s?.enum ? s.enum.map((v) => JSON.stringify(v)).join(' \\| ') : [].concat(s?.type ?? (s?.properties ? 'object' : 'any')).join(' \\| ')) + (s?.format ? ` (${s.format})` : '') + (s?.['x-unit'] ? ` [${s['x-unit']}]` : '');

function commandsMarkdown(registry, version) {
  const defs = registry.ids().map((id) => registry.describe(id));
  const caps = [...new Set(defs.map((d) => d.capability))].sort();
  const lines = ['# GAMO Studio — command reference', '', `Generated from the registry (version ${version}) by \`npm --prefix gamo-studio run docs\`. Do not edit by hand: a test fails when this file differs from the registry.`, '',
    'Every command: `gstudio <id> [--key value …] [--json OBJ] [--allow CLASS,…] [--dry-run] [--ndjson] [--stream] [--no-log] [--registry-version V]`; `artifact.get` also takes `--output FILE` (written only when the bytes hash to the descriptor). Help: `gstudio help <id>`. Result: one JSON envelope on stdout; progress (`--stream`) and diagnostics on stderr; exit codes per ADR-0011. Every invocation is logged to `$GAMO_STUDIO_HOME/logs/commands.ndjson` (`--no-log` skips it; privileged `--allow` grants are always recorded in `grants.ndjson`); a log replays with `gstudio batch <log>`.', ''];
  for (const cap of caps) {
    lines.push(`## ${cap}`, '');
    for (const d of defs.filter((x) => x.capability === cap)) {
      lines.push(`### \`${d.id}\` (v${d.version})`, '', d.summary + '.', '');
      const flags = [`side effect **${d.side_effect}**`, `timeout ${d.timeout_ms} ms`, d.cancellable ? 'cancellable' : null, d.idempotent ? 'idempotent' : null, d.revisioned ? 'revisioned' : null, d.dry_run ? 'dry run' : null, d.stateful ? 'runs in the daemon' : null, d.session && d.session !== 'none' ? `session ${d.session}` : null].filter(Boolean);
      lines.push(flags.join(' · '), '');
      const props = d.input?.properties ?? {}; const req = new Set(d.input?.required ?? []);
      if (Object.keys(props).length) {
        lines.push('| Input | Type | Required | Description |', '|---|---|---|---|');
        for (const [k, s] of Object.entries(props)) lines.push(`| \`--${k.replace(/_/g, '-')}\` | ${typeOf(s)} | ${req.has(k) ? 'yes' : ''} | ${(s.description ?? '').replace(/\|/g, '\\|')} |`);
        lines.push('');
      } else lines.push('No input.', '');
      if (d.errors?.length) lines.push(`Errors: ${d.errors.map((e) => `\`${e}\``).join(', ')}.`, '');
      const cli = d.examples.filter((e) => e.cli).map((e) => e.cli);
      if (cli.length) lines.push('```', ...cli, '```', '');
    }
  }
  return lines.join('\n');
}

export function register(reg) {
  reg.register({ id: 'docs.commands', version: '1.0.0', capability: 'cli', summary: 'The command reference as Markdown, generated from the registry',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: { type: 'object', additionalProperties: false, properties: {} },
    output: { type: 'object', required: ['markdown'], additionalProperties: false, properties: { markdown: { type: 'string' } } }, examples: [{ input: {}, cli: 'gstudio docs.commands' }],
  }, (_i, ctx) => ({ markdown: commandsMarkdown(ctx.registry, ctx.registry.version) }));
}
