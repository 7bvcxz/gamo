# ADR-0011 — Front ends

**Context.** The owner requires CLI, Web Editor and MCP to use the same command architecture, and
Command First: no capability reachable only through a GUI.

**Options.**
| Option | For | Against |
|---|---|---|
| A. **CLI as the reference front end; Editor and MCP thin over the same gateway** | one behaviour; parity testable by comparing envelopes | the Editor cannot shortcut the registry |
| B. Godot editor plugin as the Editor | native feel | requires `addons/` in each game (ADR-0002 rejected); not usable for Web sessions |
| C. Separate APIs per front end | freedom per UI | parity drifts — the status quo across games (AUDIT F7) |

**Decision.** A. The CLI exposes every command, generated help, `--json` and NDJSON output and stable
exit codes (0 ok, 1 command failed, 2 usage/schema, 3 unsupported, 4 permission, 5 runtime/session,
6 timeout, 7 not run — a quality gate that judged nothing, added in Step 21, 10 internal). The Web Editor is a static app served by an `editor/server` transport over
the gateway on loopback; every GUI action shows the equivalent CLI invocation and goes through the
registry. MCP exposes registry commands as tools with the same schemas and returns artifact handles,
not bulk data.

**Consequences.** Parity tests compare the envelope and the resulting state hash of the same command
issued through CLI, Editor and MCP (T-PARITY-*).

**Reversibility.** High for the Editor and MCP; the CLI surface is a contract.

**Status.** accepted (Step 02 freeze, 2026-12-14).

## Addendum — Step 06 implementation (2026-12-14)

- **Output.** One envelope on stdout per invocation — pretty JSON by default, one line with
  `--ndjson`; progress (`--stream`) and diagnostics on stderr; no prompts anywhere. Every failure,
  including usage errors found before a command runs, is an envelope with the ADR-0011 exit code.
- **Help and docs are generated** from definitions (`src/cli/help.mjs`, `docs.commands` →
  `architecture/COMMANDS.md`), so they cannot disagree with validation.
- **Common options:** `--json OBJ`, `--allow CLASS,…`, `--dry-run` (refused `E_UNSUPPORTED` by
  commands that cannot dry-run), `--ndjson`, `--stream`, `--registry-version V`, `--no-log`;
  `artifact.get --output FILE` writes the bytes only after they hash to the descriptor.
- **Batches and logs.** `gstudio batch <file|->` = `batch.run` over NDJSON steps (`stop` or
  `continue`, a time budget, the caller's ceiling for every step). Every invocation is appended to
  `$GAMO_STUDIO_HOME/logs/commands.ndjson`; a log replays as a batch.
- **Cancellation.** Ctrl-C cancels: in-process through the command's abort signal; for stateful
  commands the CLI always runs them as daemon jobs and sends `job.cancel`. A second Ctrl-C exits 130.
- **Parity contract.** `T-PARITY-CLI` compares CLI and in-process envelopes for every read command
  example; the Editor (Step 23) and MCP (Step 25) parity tests reuse the same normalisation.

## Addendum — Step 25 MCP (2026-12-16)

- **Tools.** MCP exposes about 30 registry commands as named tools (the reference loop: sessions, input, time, state,
  capture, artifacts, QA, jobs), with their registry schemas. Every other command is reachable through `studio_call`
  and described by `studio_describe`.
  - This is a deliberate narrowing of "registry commands as tools": listing ~150 schemas would spend an agent's
    context on commands it rarely needs, and nothing becomes unreachable.
- **Results** are bounded (a summary and a resource for the whole); artifacts are `resource_link` handles read through
  `artifact.get`.
- **Policy.** The front ends' policy is shared (`src/gateway/frontpolicy.mjs`).
- **Parity.** The MCP acceptance compares `state.get` and `events.since` with the CLI's results, field for field
  (`tools/acceptance/mcp-e2e.mjs`). The agent test checks an AI agent's report against the world
  (`tools/acceptance/mcp-agent.mjs`). Normative: `architecture/MCP.md`.
