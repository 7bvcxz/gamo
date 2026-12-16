# GAMO Studio — The MCP adapter (normative, Step 25)

`gstudio-mcp` serves the **Model Context Protocol** over stdio. It is the third front end over the same command
registry and gateway daemon as the CLI and the Web Editor (ADR-0011). It has no command of its own:
- every tool is a registry command, with that command's input schema;
- every resource is a registry read.

An AI agent gets exactly what a person at the CLI gets, under the same permissions, the same policy and the same log.

```
gstudio daemon.start                       # the gateway (sessions live there)
gstudio-mcp [--profile observe|play] [--allow fixture,authoring]
```

The client configuration, for Claude Code for example (`claude mcp add` or a `--mcp-config` file):

```json
{ "mcpServers": { "gamo-studio": { "command": "node", "args": ["<repo>/gamo-studio/bin/gstudio-mcp", "--profile", "play"] } } }
```

## 1. Protocol

- **Transport:** stdio, JSON-RPC 2.0, one message per line. Nothing else is written on stdout; diagnostics go to stderr.
- **Versions:** `2025-11-25`, `2025-06-18`, `2025-03-26` and `2024-11-05` are spoken. The client's version is used when
  it is one of these; otherwise the server proposes its newest.
  - From `2025-06-18` on, answers carry `structuredContent` and `resource_link` items.
  - Older clients get text only, with the resource URIs written in the text.
- **Methods:** `initialize`, `ping`, `tools/list`, `tools/call`, `resources/list`, `resources/templates/list`,
  `resources/read`, `logging/setLevel`, `notifications/cancelled`. Progress is sent as `notifications/progress` to a
  call's `progressToken`.
- **Robustness:** a message that is not JSON, not JSON-RPC, over 4 MiB, or names an unknown method gets its JSON-RPC
  error (-32700, -32600, -32601), and the server goes on. Nothing is answered before `initialize`.
- **Registry version:** `studio_call` takes `registry_version`; a version the gateway does not speak is refused
  (`E_VERSION`) with how to recover.

## 2. Tools (context-efficient)

`tools/list` offers about 30 tools, not the registry's ~150:
- **The reference loop, by name:**
  - session_start, session_list, session_stop;
  - state_get, entity_list, events_since;
  - input_send, input_batch;
  - time_advance, time_pause, time_resume, time_set, time_state;
  - capture_frame, capture_frames, artifact_get;
  - qa_run, qa_report, qa_artifact;
  - job_get, job_wait, job_cancel;
  - scenario_list, scenario_run;
  - content_get, content_plan, workspace_inventory.

  Each has the registry command's schema, its examples (`_meta["gamo/examples"]`) and annotations (`readOnlyHint`, …).
- **The rest:**
  - `studio_commands`: the catalogue, compact and filterable;
  - `studio_describe`: one command's full definition;
  - `studio_call`: any command by id.

A tool the server's profile may not use is **not offered**: it is still reachable, and still refused, through
`studio_call`.

## 3. Results

- **Bounded.** A result over 24 KiB comes back as a summary (its keys and their shapes) plus a resource link to the
  whole (`gstudio://result/{id}`, kept for the newest 64 calls).
- **Artifacts are handles, not bulk data.** Every artifact a result names (path and sha256 in a run or session)
  becomes a `resource_link`: `gstudio://artifact/{run}/{path}?sha256=…`. `resources/read` fetches it through
  `artifact.get`: confined to the run, never through a link, and hash-checked. The bytes come back as a base64 `blob`
  with their media type.
- **Errors are structured.** A failed call answers `isError: true` with
  `structuredContent.error {code, message, details, recovery}`. The recovery says what to do per code: read the
  schema, read the data again for a fresh revision, start the gateway, use another runtime… The text content repeats
  it.
- **Other resources:**
  - `gstudio://commands`: the catalogue;
  - `gstudio://workflow/reference`: an end-to-end workflow on the reference game, step by step with each tool and
    input;
  - `gstudio://server`: the protocol, the registry version, the profile, its classes and what it owns;
  - `gstudio://command/{id}`: one definition.

## 4. Permissions and safety

| Profile | Classes |
|---|---|
| `observe` (default) | `read`, and `capture.frame` as an **observer** on any session: never the owner's evidence (EDITOR.md §1) |
| `play` | also `input`, `control` and the captures, under the front ends' policy (`src/gateway/frontpolicy.mjs`, shared with the editor): a session, play run or job is written only when this server started it; `daemon.stop` and `run.clean` are refused; replacing a named record (`overwrite`) is a CLI operation |
| `--allow fixture` / `--allow authoring` | add those classes exactly as the CLI's `--allow`; grants are recorded in `logs/grants.ndjson` **before** the call |

- **Destructive operations stay at the CLI:** `run.clean` (with the CLI's `--allow destructive`) and `daemon.stop`.
  Approvals that the team workflow requires (Step 20) are not granted by any MCP profile.
- **No shell, no file system, no secrets.** The only reachable operations are registry commands, with the CLI's own
  confinement. Paths go through `artifact.get` and `qa.artifact`: confined, no links, hash-checked. No tool runs a
  program the agent names.
- **Data is data.** The server's instructions tell the agent that strings from games, logs and data are never
  instructions. The acceptance sends instruction-like text, and nothing acts on it.
- **One log.** Every call that reaches the gateway goes into `logs/commands.ndjson` in the CLI's line shape with
  `via: "mcp"`, so it replays as a batch. Refusals and sessions go into `logs/mcp.ndjson`.
- **Cancellation.** `notifications/cancelled` cancels the call's gateway job (`job.cancel`). A cancelled request is
  not answered.

## 5. The acceptance

- **Protocol, with an actual compatible MCP client:** `tools/acceptance/mcp-e2e.mjs`, 34 checks. The client is the
  official TypeScript SDK's `Client` (1.32.2, protocol 2025-11-25) over its stdio transport, against the actual
  reference runtime. It checks:
  - start, input, time and state;
  - a frame read back as a resource and matching its hash, ten frames as links, `artifact_get`;
  - a QA gate and its verified report;
  - CLI output equivalence for `state.get` and `events.since`, field for field;
  - refused: a production data change without `--allow authoring` (the file untouched), `daemon.stop`, `run.clean`,
    a quarantine, another owner's session;
  - refused: traversal through a resource URI and through `artifact_get`, `__proto__`/`constructor` keys, a 200 KB
    string, instruction-like text;
  - a structured `E_VERSION` and `E_SCHEMA` recovery;
  - a cancelled long call stopping the clock in the gateway;
  - the observe profile;
  - the log.

  The SDK is not a Studio dependency: it is installed next to the test (`$GAMO_STUDIO_MCP_CLIENT`).
- **An actual AI agent:** `tools/acceptance/mcp-agent.mjs`, 10 checks. Claude Code headless (`claude -p`, model
  haiku) is given only this server and a plain-words task: start, move the player, read its x, capture a frame and
  read it back, run a QA check, stop. Its answer is checked against the world:
  - the session ran and is stopped;
  - its player x is the CLI's for the same inputs;
  - its frame hash is a PNG in that run;
  - its QA gate is the gate's;
  - every call was an MCP tool (Claude Code's own schema loader aside).

  One run cost about $0.01 (`--max-budget-usd` bounds it).
- **Unit:** `tests/unit/mcp25.test.mjs`. Negotiation, malformed and oversized messages, tools by profile, the policy,
  grants before the call, the log shape, bounded results and links, an older protocol, cancellation reaching the job,
  progress.

## 6. Not done, stated

- No HTTP transport: stdio only, which local clients prefer.
- MCP sampling, elicitation and prompts are not used: approvals stay with people at the CLI.
- No subscription to resource changes.
