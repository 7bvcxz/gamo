# GAMO Studio — The Web Editor shell (normative, Step 23)

The Web Editor is a front end, like the CLI (ADR-0011). It has **no command, no gameplay and no rendering of its own**:
every action is a registry command sent to the same gateway daemon the CLI uses, so the GUI and the CLI share sessions,
state and the command log. The preview is the runtime's own frame. Code: `src/editor/server.mjs` (the transport) and
`src/editor/app/` (a static page). Start: `gstudio daemon.start`, then `gstudio-editor [--write] [--allow CLASS,…]
[--port N]`, and open the URL it prints. Tests: `TESTS.md` Step 23. Evidence: `~/Workspace/gamo-studio-artifacts/step23/`.

## 1. Trust

| Rule | How |
|---|---|
| local only | it listens on 127.0.0.1; no other interface, no public server |
| its own host | a request whose `Host` is not `127.0.0.1:<port>` or `localhost:<port>` is refused (421): a DNS-rebinding page cannot drive it |
| its own origin | a request carrying any other `Origin` — including `null` and an empty one — is refused (403); no CORS headers are ever sent |
| its token | every API call carries the 192-bit token printed at start (header `X-Studio-Token`, compared as bytes in constant time; 401 otherwise). The page reads it from the URL fragment, which never reaches a server, keeps it in session storage, and removes it from the address bar |
| a strict page | `Content-Security-Policy: default-src 'none'`, scripts, styles and connections from itself only, no framing, no referrer; strings from the game and the logs are put in the page as text, never as markup |
| malformed requests | bad JSON is 400, a body over 1 MiB is 413, never a 500 |

**What a call may touch** is decided by `src/editor/policy.mjs`. The registry's side-effect classes say what a command
may change; the policy adds *whose* thing it changes. Every command that is not a `read` is classified there by what it
acts on — a session, its own new sessions or runs, a project's records, a team run, a play run, a job, a nested command,
or refused — and **a command the table does not know is refused** (a unit test fails when a new command is not
classified).

| Editor | May do |
|---|---|
| read-only (default) | `read` commands; the observation captures `capture.frame`, `capture.frames`, `capture.screenshot`, `capture.contact_sheet`, `capture.video` (each writes new content-addressed files into a run and replaces nothing), on any session. Nothing else: no recorder, no checkpoint, no QA baseline or defect, no asset or clip, no `overwrite` |
| `--write` | also input, control and the other captures, **only on what this editor started or attached**: a session named anywhere in a call's input (any key, any depth, inside a `batch.run` step or a `job.submit` command) must be its own; a play run (`play.pause/resume`) or a job (`job.cancel`) must be one it started. A session a replayed log's earlier step started is the batch's own (remapped), only when the batch stops at a failure. `daemon.stop` (every session) and `run.clean` (every owner's runs) are refused: they stay CLI operations |
| `--allow CLASS` | adds that class exactly as the CLI's `--allow` does; the scope rules still apply |

Attaching a session (`Attach` in the sessions list, write mode only) is an **editor permission, not a command**: the
CLI has no session ownership, so there is nothing to replay; it is recorded in `logs/editor.ndjson`.

**The records**

| Log | What goes in it |
|---|---|
| `logs/commands.ndjson` | every call that reached the gateway, in the CLI's own line shape (`registry_version`, `request_id`, `result_ids`, `allow`) plus `via: "editor"`, so the log replays as a batch. A `batch.run` is logged as its steps (a batch cannot run a batch), each with the ids it made and `in_batch` |
| `logs/grants.ndjson` | every privileged grant, as the CLI records it: at the editor's start (`editor.start`) and before each call that uses it; no record, no call |
| `logs/editor.ndjson` | the editor's own events: start, refusals (they never reached the gateway, so a replay must not run them), attaches |

Every answer carries the CLI invocation that does the same, **with the `--allow` it needs** (the CLI refuses it
otherwise). A shell given that line runs that call (a test runs it through `sh`).

## 2. What it shows, and the command behind each part

| Part | Commands |
|---|---|
| project and session picker | `workspace.inventory`, `session.list`, `session.start` (step mode, 640×360 by default), `session.stop`, attach |
| live runtime preview | `capture.frame`: the runtime's own frame, read confined to the session's run (no link followed) and checked against the hash the runtime reported. Capture shows its CLI; live repeats capture and read once a second, one after the other, each logged, and stops itself after five minutes (a long watch is `capture.video`) |
| clock controls | a session starts in `engine-fixed-step` (paused; Resume runs it, Pause stops it, Step advances N ticks) or `step` (only Step advances it); `time.pause`, `time.resume`, `time.advance`, `time.set` (speed) |
| timeline | the tick from `state.get`, and events from `events.since` as marks on a bar |
| inspector | `state.get` (filterable), `entity.list` |
| command console | any registry command, with its input as JSON, and the answer |
| logs and events | the command log (the CLI equivalent is `tail -n 80 <home>/logs/commands.ndjson`, shown), `events.tail` |
| jobs and artifacts | `job.list`, `run.list` |

**Every answer carries `cli`**: the CLI invocation that does exactly the same (`gstudio <id> --json '<input>'`). The page
shows it with a Copy button. There is no GUI-only operation.

## 3. Failure

| Situation | What the editor does |
|---|---|
| the gateway daemon is not running | a banner with the command that starts it; health is polled with back-off and the banner clears by itself when the daemon is back |
| the editor server does not answer | a banner, retried with back-off |
| a session crashed or is gone | the command's `E_SESSION` with its message, and the sessions list |
| a stale revision | `E_REVISION`, with "read it again and retry" |
| an unsupported capability | the command's `E_UNSUPPORTED` (for instance a headless session has no frame), and buttons disabled with the reason when the mode does not allow their class |
| a refused write | `E_PERMISSION`, with the reason: the mode, or a session that is not this editor's |

The page has labelled controls, a status line read by screen readers (`aria-live`), keyboard focus outlines, tabs with
roles, and a single-column layout under 900 px.

## 4. The acceptance

- `tests/integration/parity23.test.mjs`, **T-PARITY-CLI-EDITOR**, runs on the actual reference runtime through one
  gateway daemon:
  - the same program through the CLI on one session and through the editor on another gives the same state, field for
    field;
  - one read through both front ends gives the same envelope;
  - an invalid call gets the same refusal code and message from both;
  - the CLI line the editor shows, run by a shell, returns the editor's envelope and advances the same session.
- `tools/acceptance/editor-e2e.mjs` runs from a clean Studio home: the daemon, a write editor and a read-only editor as
  their own processes, and Chromium. It checks:
  - the transport rules: no token, a wrong token, another Host, another Origin, Origin `null`, the security headers;
  - the actual reference runtime started from the GUI, and a real 640×360 frame;
  - a GUI step read back by the CLI as the same tick and state;
  - Resume and Pause from the GUI, seen by the CLI;
  - the shown CLI run by a shell, advancing the same session;
  - Capture with its CLI;
  - every GUI action in the shared log, in the CLI's shape;
  - a CLI session written neither directly nor inside a batch, nor as a job, nor by stopping the gateway, until
    attached;
  - a read-only editor refusing writes, authoring, a checkpoint overwrite and a recorder, while observing;
  - markup in a log line shown as text;
  - keyboard tabs, disabled buttons in a read-only page, the page at 390 px;
  - a headless session's frame answered as unsupported;
  - the gateway stopped and restarted, with the editor saying so and recovering;
  - no console error.

  Result: 40/40 (`step23/e2e-7/checks.json`, `editor.png`, `phone.png`; also `e2e-6`).
- The unit tests (`tests/unit/editor23.test.mjs`, with a stand-in daemon) caught 17 of 17 mutations of the gates,
  the policy, the logs and the frame read (`step23/delta-mutations.txt`).

## 5. Not done, stated

- Editor modules (assets, animation, world, balance, audio, FX) are Step 24.
- The ownership rule lives in the editor, not in the gateway: a second front end (MCP, Step 25) must apply the same
  policy (`src/editor/policy.mjs`) or a gateway-side caller identity.
- The preview is a captured frame refreshed each second, not a video stream. It is the runtime's own pixels, at the
  runtime's pace.
- A Web-runtime session's frame comes through the same command. The acceptance used native sessions.
- **Identity:** whoever holds the token is the editor's user. There are no user accounts: this is a local tool for the
  person at the machine.
