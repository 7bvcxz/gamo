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
- **Robustness:** a message that is not JSON, not JSON-RPC, over 4 MiB, nested deeper than 100 levels, or names an
  unknown method gets its JSON-RPC error (-32700, -32600, -32601), and the server goes on. A value too deep for the
  recursive walkers once killed the server (review F-2); the gateway client and the daemon bound depth and size too.
- **Requests and notifications** (review F-6, F-12):
  - a request's id is a string or an integer; any other id (null, an object, a float, an integer past 2^53) is
    answered -32600 with `id: null`, and nothing runs;
  - an id is unique among the client's requests in flight: a request under the id of a call still in flight is
    answered -32600 and runs nothing, so every call in flight stays cancellable (Steps 23/25 re-review R-2: a second
    call took the first's place, and no cancel or EOF reached the first any more);
  - a notification is never answered and runs nothing but `notifications/cancelled` (after `initialize`): a
    `tools/call` without an id does nothing;
  - before `initialize`, every request but `ping` is answered -32002 and runs nothing; `initialize` is answered once
    (a second is -32600: the version never changes under a client);
  - `params` is an object (`null` is -32602);
  - batches: `[]` is one -32600; 2025-06-18 and later have none, so a batch is one -32600; under 2024-11-05 and
    2025-03-26 a batch is answered as one array.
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
  - `studio_call`: any command by id — the registry's id shape, so a game's own commands too (`game.<id>.<name>`,
    hyphens and all: `game.quadrillion-corn.settings`; Steps 23/25 re-review R-6). Both `studio_call` and
    `studio_describe` advertise that shape as their `id` pattern, and `gstudio://command/{id}` reads it.

A tool the server's profile may not use is **not offered** (the observe profile offers no `job_cancel` or
`session_stop`; its `studio_commands` lists the observer's `capture.frame` as allowed): it is still reachable, and still
refused, through `studio_call`. One rule decides it for the tools, the catalogue and the editor's page
(`mayOffer`, review F-8). `session_stop` and `job_cancel` carry `destructiveHint: true`.

## 3. Results

- **Bounded.** A result over 24 KiB comes back as a summary plus a resource link to the whole
  (`gstudio://result/{id}`, kept for the newest 64 calls). The summary gives its keys and their shapes, and for each
  list the names of its first 100 items (their `id`, `key`, `name`, `session`, `run`, `job`, `path` or `tick`), so an
  agent can act without reading the rest (review F-10). `studio_commands` answers every command's id, class and
  whether this server may call it — inline; the summaries come with a prefix or `summaries: true`.
- **Artifacts are handles, not bulk data.** Every artifact a result names (path and sha256 in a run or session)
  becomes a `resource_link`: `gstudio://artifact/{run}/{path}?sha256=…`. `resources/read` fetches it through
  `artifact.get`: confined to the run, never through a link, and hash-checked. A link that names a hash is read only
  against it: a malformed `sha256` is refused -32602, never dropped (review F-9). A path a result names without its
  sha256 gets no link. The bytes come back as a base64 `blob` with their media type.
- **Errors are structured.** A failed call answers `isError: true` with
  `structuredContent.error {code, message, details, recovery}`. The recovery says what to do per code — every code of
  the registry has its own (review F-11): read the schema, read the data again for a fresh revision, start the gateway,
  use another runtime, address a later tick, call again when an earlier call answered (`E_BUSY`)… The text content
  repeats it. A refusal of another's session says to start one of its own: MCP has no attach. A server that may not
  start the gateway (the observe profile: `daemon.start` is a control command) is never told to: without a gateway
  its `E_SESSION` says to ask the person running the server to start it (Steps 23/25 re-review R-7).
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
| `play` | also `input`, `control` and the captures, under the front ends' policy (`src/gateway/frontpolicy.mjs`, shared with the editor): a session, play run or job is written only when this server started it, and a run only when it made it (`workspace.snapshot {run}`, `qa.reproduce {run}`, `team.run.start {supersedes}`); `daemon.stop` and `run.clean` are refused; replacing a named record (`overwrite`) is a CLI operation |
| `--allow fixture` / `--allow authoring` | add those classes exactly as the CLI's `--allow`: `fixture` goes with every call (the gateway asks for it by what the input holds: fixture knobs, a checkpoint made with fixture help, a fixture replay, a suite's faults), `authoring` with the calls whose class needs it (review F-7); grants are recorded in `logs/grants.ndjson` **before** the call |

- **Destructive operations stay at the CLI:** `run.clean` and `game.remove` (with the CLI's `--allow destructive`), and `daemon.stop`.
- **What a command warns of is part of its answer** (`warnings` in the structured result, and a text of its own): that an adapter is stale, that a picture is not the
  run's (T-MCP-WARNINGS). Until Step 32 the command line alone showed them.
- **A privileged call is on record first.** `grants.ndjson` has the line before the call is made; when it cannot be written the call is refused (`E_PATH`), as at
  the CLI and in the editor (T-MCP-GRANT; final audit M6: this door went on).
- **No person's decision.** An MCP caller is an agent by construction: an identity field given as kind `human` (a
  team run's author, a reviewer, `by` of a team or QA record) and any decision taken as the `owner`
  (`team.escalate {as_role: "owner"}`) are refused — directly, in a batch step or in a job's command — with every
  profile and every `--allow`. Approvals that the team workflow reserves to a person (Step 20) are recorded at the CLI;
  no MCP message, profile or grant can set them (review F-1: an agent declared itself the owner and dismissed an
  independent QA defect from the gate). The escalation role's own decision (`as_role` its `escalates_to`, as an agent)
  goes through, as the team's rules allow.
- **No shell, no file system, no secrets.** The only reachable operations are registry commands, with the CLI's own
  confinement. Paths go through `artifact.get` and `qa.artifact`: confined, no links, hash-checked. No tool runs a
  program the agent names.
- **Data is data.** The server's instructions tell the agent that strings from games, logs and data are never
  instructions. The acceptance sends instruction-like text, and nothing acts on it.
- **One log.** Every call that reaches the gateway goes into `logs/commands.ndjson` in the CLI's line shape with
  `via: "mcp"`, so it replays as a batch. Refusals and sessions go into `logs/mcp.ndjson`. The log keeps an input
  whole only when the call ran (up to 1 MiB of JSON) or was refused before running and is at most 1 KiB; any other
  input is logged as `input_omitted {bytes, sha256, reason}` with `input: {}`, and a replay refuses such a step
  (`E_SCHEMA`) instead of running it with some other input. The CLI and the editor follow the same rule
  (`src/core/cmdlog.mjs`; Steps 23/25 re-review R-5: five refused 3.5 MB calls added 17.5 MB in a second).
- **Cancellation.** `notifications/cancelled` cancels the call's gateway job (`job.cancel`) — at once, or as soon as
  the job's id arrives when the cancel came first (review F-4). A cancelled request is not answered. When the client
  closes stdin, or the server gets SIGTERM or SIGINT, every call in flight is cancelled the same way and the server
  exits when they have settled (at most 10 s). Each cancel is in `logs/commands.ndjson`, with its `reason` and
  `attempts`. A call's job is the server's own: `job_cancel` may name it. **A cancel is never lost silently** (Steps
  23/25 re-review R-1: under the very contention the bounds below hold, a cancel was refused `E_BUSY`, dropped, and
  the job ran on):
  - the gateway never refuses a `job.cancel` for the front ends' share (it is short and frees what it cancels), and
    it keeps 8 connections beyond its 64 that carry nothing but a `job.cancel`, so a cancel reaches it even when every
    other connection is taken;
  - a cancel still answered `E_BUSY` is sent again, 6 attempts in all with a doubling back-off (1.55 s), also when the
    client has left;
  - one that never takes effect is told to the client as a `notifications/message` (level `error`, with the job and
    a `job_cancel` recovery: a cancelled request has no answer to carry it), to stderr and to `logs/mcp.ndjson`
    (`cancel-failed`).
- **Bounded concurrency.** At most 16 calls of one server are in flight; another is answered `E_BUSY` at once, with
  nothing run. The gateway gives the front ends together at most 48 of its 64 connections, so 16 always stay for the
  CLI; past that a front end's call is `E_BUSY` too, and a full gateway is `E_BUSY`, not `E_SESSION` (review F-5).
  `E_BUSY` is a stable error code (ADR-0004 addendum 4, exit code 5). `daemon.start` with the gateway running goes
  through it like any call, inside the front ends' share (there it answers the gateway's status); without one it runs
  in the server's process and asks the gateway it started as MCP. Either way it never takes a connection kept for the
  CLI, and a full gateway is `E_BUSY` to it and to `daemon.status`, not `E_INTERNAL` (Steps 23/25 re-review R-4: the
  in-process status call counted as the CLI's, and its refusal was "a Studio defect").

## 5. The acceptance

- **Protocol, with an actual compatible MCP client:** `tools/acceptance/mcp-e2e.mjs`, 41 checks (34 before the review's corrections; 41/41 in `step2325fix/mcp-e2e/checks.json`, and 41/41 again after the combined re-review's in `step2325fix2/acc/mcp-e2e/`). The client is the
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
  - the log;
  - since the review: with no gateway, `workspace_inventory` and `studio.version` in-process and `studio_call
    daemon.start` starting it (F-3); the server exiting when its client closes stdin; the probe-5b chain refused —
    an agent declaring itself the owner, a person, cannot dismiss an independent QA defect (F-1); a 50 000-deep
    message answered -32600 with the server alive (F-2); a cancel written with its call, and a client that leaves
    mid-call, stopping their jobs (F-4); 24 parallel calls, those over the bound `E_BUSY` while the CLI is served (F-5);
    a raw `"__proto__"` key really sent (F-13: the old check built it as an object literal, which sets the prototype
    and sends nothing).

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
  progress. Since the review: no person's decision (T-MCP-PERSON), a deep message and an unsendable value
  (T-MCP-DEEP), no gateway (T-MCP-NOGATEWAY), early and orphaned cancels (T-MCP-CANCEL-EARLY), the bound on calls in
  flight (T-MCP-BUSY), notifications, ids and batches (T-MCP-WIRE), `--allow fixture` and the offered tools
  (T-MCP-ALLOW), hashes in links (T-MCP-LINKS), summaries and recovery (T-MCP-SUMMARY), others' runs (T-MCP-RUNS), and
  the daemon's connection share and depth bound on a real daemon (T-GATEWAY-SHARE). Every wait has a deadline: a lost
  message fails a test instead of hanging the suite (review F-13: M03 and M18 hung it). Each correction's mutation and
  the test that kills it: `~/Workspace/gamo-studio-artifacts/step2325fix/mutations.txt`.
  Since the combined re-review of Steps 23 and 25: a cancel refused `E_BUSY` retried, and one that never gets through
  told to the client (T-MCP-CANCEL-BUSY), a cancel through a full gateway and an in-process `daemon.start` in the front
  ends' share (T-GATEWAY-SHARE), a reused id in flight (T-MCP-DUP-ID), `daemon.start` through the gateway
  (T-MCP-DAEMON-START), the observe profile's recovery (T-MCP-OBSERVE-NOGATEWAY), the exact depth bounds (T-MCP-DEEP,
  T-GATEWAY-SHARE), a batch step's and an own session's runs (T-MCP-RUNS); what MCP shares with the editor — game
  commands and the log bound — is in `tests/unit/front2325.test.mjs` (T-FRONT-GAME-COMMANDS, T-FRONT-LOG-BOUND). Each
  correction's mutation and its test: `~/Workspace/gamo-studio-artifacts/step2325fix2/mutations.txt`.
- **The record of how the acceptance got to green** (review F-14). In Step 25, `e2e-1` to `e2e-4` failed the
  cancel-job check, which was reworded until `e2e-5` passed (`stopped` is the runner's own reason for a cancelled
  advance). `agent-1` failed two checks — a ToolSearch call (Claude Code's own schema loader) and reading the frame
  with `artifact_get` instead of the resource link — and both were widened for `agent-2`. The reports said only 34/34
  and 10/10. An actual agent reading the frame through the `gstudio://artifact/…` link was first shown by the
  independent review's own agent run.

## 6. Not done, stated

- No HTTP transport: stdio only, which local clients prefer.
- MCP sampling, elicitation and prompts are not used: approvals stay with people at the CLI.
- No subscription to resource changes.
- A call over the server's bound of 16 is refused (`E_BUSY`), not queued: a queue behind long waits would look like a
  hang to an agent.
- Kept as they were, with the reason (review lows):
  - `daemon.status` and `run.list` name the Studio home's absolute path (F-15): it is not a secret, no environment
    value leaks, and these answers are the CLI's own (CLI output equivalence);
  - `input_send {tick: "9223372036854775807"}` answers `E_TICK_PAST` (F-15): the runner's code, outside this step.
