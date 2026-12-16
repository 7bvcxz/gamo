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
| read-only (default) | `read` commands, and `capture.frame` as an **observer** on any session. The server marks every frame of a session the editor does not own: it is kept under the run's `artifacts/observer/`, reported `first_capture_of_tick: false`, and the session's record of captured ticks is unchanged, so the owner's next capture of that tick is still the evidence. One frame, one draw. No multi-frame capture (it paces the owner's session and holds its capture slot), no recorder, no checkpoint, no QA record, no asset or clip |
| `--write` | also input, control and the captures, **only on what this editor started or attached**: a session named anywhere in a call's input (any key, any depth, inside a `batch.run` step or a `job.submit` command) must be its own. A session is its own when a call of this editor *created* it (`session.start`, `session.restart`, `snapshot.restore`, `scenario.load`, a kept `replay.play` or `capture.ticks` session, directly, in a batch or in a job it reads back) — never because a status lists it (`daemon.start` answers every session and grants none). A play run (`play.pause/resume`) or a job (`job.cancel`) must be one it started. A named record (a checkpoint, a recording, a clip) is replaced with `overwrite` only when this editor made it. In a replayed batch, a session an earlier step started is the batch's own only when that step always answers with a new session and the batch stops at a failure. `daemon.stop` (every session) and `run.clean` (every owner's runs) are refused: they stay CLI operations. A project's shared records — asset sets, QA baselines and defects, team packets and reviews — are written as the CLI's default ceiling writes them: they belong to the project, and the team's own rules (assignment tokens, escalation roles) decide who may record what |
| `--allow CLASS` | adds that class exactly as the CLI's `--allow` does; the scope rules still apply |

Attaching a session (`Attach` in the sessions list, write mode only) is an **editor permission, not a command**: the
CLI has no session ownership, so there is nothing to replay; it is recorded in `logs/editor.ndjson`.

**The records**

| Log | What goes in it |
|---|---|
| `logs/commands.ndjson` | every call that reached the gateway, in the CLI's own line shape (`registry_version`, `request_id`, `result_ids`, `allow`) plus `via: "editor"`, so the log replays as a batch. A `batch.run` is logged as its steps (a batch cannot run a batch), each **as it ran** — with the ids its earlier steps made, not the ids the request named — and `in_batch`. An input that is not a JSON object is refused (400) and never logged |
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

## 5. The modules (Step 24)

The Modules panel edits and inspects the game's own data, assets, animation, world, audio and QA evidence. It reuses
the commands of Steps 14–22: nothing in it writes a file or simulates the game. Every read and every change is a
registry command (shown with its CLI) and goes through the same policy as any other call. Code:
`src/editor/app/modules.js`.

**Data families** are drawn from the game's schema (`content.schema`): every field with its role, unit and bounds,
made concrete for the data as it is (one row per coin, per block…).

The editing loop is **edit → Preview** (`content.plan`: the diff and the problems; nothing written) **→ Apply**
(`content.apply`, with the revision read and a reason) **→ Undo** (`content.revert`) **→ History** (`content.history`,
the audit).
- Apply stays disabled until a preview passes. Invalid data is refused at preview, and by the same command if sent
  from the CLI.
- Unsaved edits are kept per module and can be discarded.
- The data is read again whenever a module opens, so a change made by the CLI is what it shows.

| Family | What the reference supports | Proven in the acceptance | Partial or not applicable |
|---|---|---|---|
| Tools and abilities | the player's speeds, dash ticks, cooldown | speed 180→240: the engine walks 120 px in 30 ticks instead of 90; undo restores the bytes | — |
| Economy | coin value, wallet size, exit prices | a coin worth 2 is worth 2 in legal play (`play.run`), 1 again after undo | upgrades, talents, robots and production: **not declared by this game**, said in the module |
| World, entities, collision | coin, block and exit positions and rectangles; entities (`entity.list`) drawn over the runtime's own frame with the data's collision rectangles | a coin moved to (120, 300) stands there in the engine; a block leaving the area is refused | positions are edited in the table: **no drag-and-drop on the overlay**. Entities are drawn as markers at their position, not their engine shapes |
| UI and localization | the strings file | the DASH button relabelled: the engine draws it differently, and identically again after undo | one locale in the reference; **no layout editor** |
| Assets | `asset.import`/`slice`/`validate`/`pack`/`preview`, provenance from `asset.list`, the images the data names (`asset.inspect`) | cells that touch are rejected with the reason per cell; a packed sprite drawn by the engine lands where and as large as the spec says | files are named by path (in the repository or the Studio home): **no upload**. `asset.export` from the console |
| Animation | `animation.define` (a draft from the data), the timeline (frames along their ticks, anchors, chest, grip, measured feet), `animation.validate`, `animation.observe` in the engine | the landmark's clip defined from the data, observed in the engine tick by tick: frame, pixels and place match | chest and grip are written in the definition: **no visual point picker**. Directions are the art's facing plus its mirror (the Studio's rule) |
| Audio and FX | the game's sound events at their ticks, and the QA runs that hold the audio checks | — | buses, volumes and FX timing: **not declared by this game's data, so nothing to edit**. Listening is not measured |
| Scenarios, QA and evidence | the scenarios (`scenario.list`) and QA runs (`qa.report`); the **evidence viewer**: N consecutive ticks, each stepped one tick and captured (`time.step`, `capture.screenshot`, `artifact.get` with the hash), with tick, frame id and hash, stepped through | 10 consecutive ticks, 10 distinct pictures of the runtime | running a scenario or a suite is from the console (`scenario.run`, `qa.run`), **not a button** |
| All data | a generic schema inspector over every field the families above do not show | — | — |

The acceptance is `tools/acceptance/editor-modules-e2e.mjs`, 43 checks (see `TESTS.md`). It also checks that no
section overlaps another or clips a control at 1400×900 and 1280×800, and that there is no console error.

## 6. Not done, stated

- The ownership rule lives in the editor, not in the gateway: a second front end (MCP, Step 25) must apply the same
  policy (`src/editor/policy.mjs`) or a gateway-side caller identity.
- The preview is a captured frame refreshed each second, not a video stream. It is the runtime's own pixels, at the
  runtime's pace.
- A Web-runtime session's frame comes through the same command. The acceptance used native sessions.
- **Identity:** whoever holds the token is the editor's user. There are no user accounts: this is a local tool for the
  person at the machine.
