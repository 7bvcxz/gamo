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

**What a call may touch** is decided by `src/gateway/frontpolicy.mjs` (since Step 25 shared with the MCP server; `src/editor/policy.mjs` re-exports it). The registry's side-effect classes say what a command
may change; the policy adds *whose* thing it changes. Every command that is not a `read` is classified there by what it
acts on — a session, its own new sessions or runs, a project's records, a team run, a play run, a job, a nested command,
or refused — and **a command the table does not know is refused** (a unit test fails when a new command is not
classified).

| Editor | May do |
|---|---|
| read-only (default) | `read` commands, and `capture.frame` as an **observer** on any session. The server marks every frame of a session the editor does not own: it is kept under the run's `artifacts/observer/`, reported `first_capture_of_tick: false`, and the session's record of captured ticks is unchanged, so the owner's next capture of that tick is still the evidence. One frame, one draw. **Observer frames have a quota of their own** per run (256 MiB; `GAMO_STUDIO_OBSERVER_MAX_BYTES`, passed to the daemon by `daemon.start`): at it only the observer is refused. They never count against the owner's evidence budget, and they stop at 90 % of the home's total so the owners keep the rest (re-review Q1). The quota is **reserved before a frame is drawn**: each observer frame in flight holds the size of its run's largest frame against the run's quota and the home's share, and a frame that does not fit beside them waits for one to land, so a burst of parallel frames cannot pass one check together (Steps 23/25 re-review R-3: 40 parallel frames wrote 1.78× the quota); a frame of a run with no frame to size it by goes alone No multi-frame capture (it paces the owner's session and holds its capture slot), no recorder, no checkpoint, no QA record, no asset or clip |
| `--write` | also input, control and the captures, **only on what this editor started or attached**: a session named anywhere in a call's input (any key, any depth, inside a `batch.run` step or a `job.submit` command) must be its own. A session is its own when a call of this editor *created* it (`session.start`, `session.restart`, `snapshot.restore`, `scenario.load`, a kept `replay.play` or `capture.ticks` session, directly, in a batch or in a job it reads back) — never because a status lists it (`daemon.start` answers every session and grants none). A play run (`play.pause/resume`) or a job (`job.cancel`) must be one it started. **A run named to be written into must be one it made** — `workspace.snapshot {run}`, `qa.reproduce {run}` (a new stamped directory in that QA run) and `team.run.start {supersedes}` (which marks the old run superseded and takes over its roles, defects and grants) — made by `run.create`, `workspace.snapshot`, `qa.run` or `team.run.start` here, or a run of one of its sessions; without the run, each makes its own (re-review Q2–Q4). Replacing a named record (`overwrite`: a checkpoint, a recording — `replay.record.start` or `.stop` —, a clip) is a CLI operation: who made a record now cannot be told from its name. In a replayed batch, only a step that starts a session may carry `result_ids`, and only for its `session`: that session is the batch's own when the batch stops at a failure. `daemon.stop` (every session) and `run.clean` (every owner's runs) are refused: they stay CLI operations. **No person is recorded:** an identity field given as kind `human` (a team run's author, a reviewer, `by` of a team or QA record) or a decision taken as the `owner` (`team.escalate {as_role: "owner"}`) is refused — directly, in a batch step or in a job's command — because the editor's API cannot tell a person from a program holding its token. A person's decision is recorded at the CLI (Step 25 review F-1). A project's shared records — asset sets, QA baselines and defects, team packets and reviews — are written as the CLI's default ceiling writes them: they belong to the project, and the team's own rules (assignment tokens, escalation roles) decide who may record what |
| `--allow CLASS` | adds that class exactly as the CLI's `--allow` does: `fixture` goes with every call (the gateway asks for it by what the input holds — fixture knobs, a checkpoint made with fixture help, a fixture replay, a suite's faults), the other classes with the calls whose class needs them; each grant is recorded first. The scope rules still apply |

Attaching a session (`Attach` in the sessions list, write mode only) is an **editor permission, not a command**: the
CLI has no session ownership, so there is nothing to replay; it is recorded in `logs/editor.ndjson`.

**The records**

| Log | What goes in it |
|---|---|
| `logs/commands.ndjson` | every call that reached the gateway, in the CLI's own line shape (`registry_version`, `request_id`, `result_ids`, `allow`) plus `via: "editor"`, so the log replays as a batch. A `batch.run` is logged as its steps (a batch cannot run a batch), each **as it ran** — with the ids its earlier steps made, not the ids the request named — and `in_batch`. An input that is not a JSON object is refused (400) and never logged. **The input is kept whole only when the call ran** (up to 1 MiB of JSON) or was refused before running and is at most 1 KiB; any other is `input_omitted {bytes, sha256, reason}` with `input: {}`, and a replay fails that step `E_SCHEMA` rather than run it with some other input — the CLI and MCP log the same way (`src/core/cmdlog.mjs`; Steps 23/25 re-review R-5: refused calls grew the log by their whole input) |
| `logs/grants.ndjson` | every privileged grant, as the CLI records it: at the editor's start (`editor.start`) and before each call that uses it; no record, no call |
| `logs/editor.ndjson` | the editor's own events: start, refusals (they never reached the gateway, so a replay must not run them; a refused input over 1 KiB is its size and sha256, as above), attaches |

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
| command console | any registry command, with its input as JSON, and the answer — the registry's id shape, so a game's own commands too (`game.quadrillion-corn.settings`: hyphens and all), under the same policy as any session command (Steps 23/25 re-review R-6: the editor refused every one of them) |
| logs and events | the command log (the CLI equivalent is `tail -n 80 <home>/logs/commands.ndjson`, shown), `events.tail` |
| jobs and artifacts | `job.list`, `run.list` |

**Every answer carries `cli`**: the CLI invocation that does exactly the same (`gstudio <id> --json '<input>'`). The page
shows it with a Copy button. There is no GUI-only operation.

## 3. Failure

| Situation | What the editor does |
|---|---|
| the gateway daemon is not running | a banner with the command that starts it; health is polled with back-off and the banner clears by itself when the daemon is back |
| the editor server does not answer | a banner, retried with back-off |
| a session crashed or is gone | the command's `E_SESSION` with its message, and the sessions list reloaded, showing it `crashed` (the acceptance kills a session's game and checks the list after Capture) |
| a stale revision | `E_REVISION`, with "read it again and retry" |
| an unsupported capability | the command's `E_UNSUPPORTED` (for instance a headless session has no frame), and buttons disabled with the reason when the mode does not allow their class |
| a refused write | `E_PERMISSION`, with the reason: the mode, a session or run that is not this editor's, or a person's decision (the CLI's) |
| the gateway is full | `E_BUSY` (nothing ran; call again): the front ends together hold at most 48 of the daemon's 64 connections, so 16 always stay for the CLI. A `job.cancel` is never refused for that share, and the daemon keeps 8 connections beyond its 64 for cancels alone (Steps 23/25 re-review R-1) |
| a value nested deeper than 100 levels | 400 `E_SCHEMA`, never a 500 (the recursive walkers would overflow) |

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
  - an observer refused at its own quota of frames while the owner's captures, CLI and GUI, still run (the
    acceptance's home sets a small quota);
  - a session whose game is killed shown as `crashed` in the list after a failed Capture;
  - the gateway stopped and restarted, with the editor saying so and recovering;
  - no console error.

  Result: 44/44 (`step2325fix/editor-e2e/checks.json`, `editor.png`, `phone.png`), and 44/44 again after the combined
  re-review's corrections (`step2325fix2/acc/editor-e2e/`, at load 20–30). Before the Steps 23/25 review
  corrections: 42/42 in `step23/e2e-9`.
- The unit tests (`tests/unit/editor23.test.mjs`, with a stand-in daemon) caught 17 of 17 mutations at delta-1
  (`step23/delta-mutations.txt`) and 7 of 7 at delta-3 (Progress.md). The review corrections' mutations — of the
  observer quota, the runs, the person rule, overwrite of every record, the deep input, the page's offered commands —
  are in `step2325fix/mutations.txt`, each with the test that fails.
- Since the combined re-review of Steps 23 and 25 (R-1…R-8): T-EDITOR-OBSERVER-BURST (parallel observer frames held to
  the quota and the home's share), T-EDITOR-RECORDS extended (a run its batch step made, its own and an attached
  session's run, the depth bound's exact edge), and in `tests/unit/front2325.test.mjs` what the editor shares with MCP:
  T-FRONT-GAME-COMMANDS (a Corn game command through both front ends' policy over a stand-in gateway running the real
  registry) and T-FRONT-LOG-BOUND (the command log's input bound, and a replay refusing an omitted step). Each
  correction reverted, with the test that fails: `step2325fix2/mutations.txt` (34 of 34 killed, and the reviewer's
  other 12 still killed).

## 5. The modules (Step 24)

The Modules panel edits and inspects the game's own data, assets, animation, world, audio and QA evidence. It reuses
the commands of Steps 14–22, plus `qa.artifact` (one evidence file of a recorded gate run, hash-checked against its
sealed report, read confined to the run). Nothing in it writes a file or simulates the game: every read and every
change is a registry command, shown with its CLI and checked by the editor policy. Code: `src/editor/app/modules.js`.

**Only the data families need a data schema.** Assets, Animation, Audio and QA work for a project without one; its
data families say why they have nothing.

**Data families** are picked from the game's schema by role and unit, and each module states its rule:
- **tools and abilities:** balance fields in speed or time;
- **economy:** balance fields in a currency;
- **world:** fields with the role area;
- **UI:** fields with the role text;
- **all data:** everything but the file format.

Each field is listed with its role, unit and bounds, one row per instance. An id is shown, not edited (ids are
immutable). An emptied number is not a change. A module with more than 150 fields shows 150 and has a field to find the
others by the words of their names, or by a value (Step 36).

**Numbers in code** (Step 36): the constants of the scripts that the adapter names (CONTENT.md §4b), to read. Nothing there can be edited.

The editing loop:
- **Edit → Preview** (`content.plan`: the diff and the problems; nothing written).
- **→ Apply** (`content.apply`, with the revision read and a reason). Apply stays disabled until a preview passes.
- **→ Undo…** (`content.revert`): the module's own last apply, or after a reload the newest committed, unreverted
  change in the history that touches its fields. Undo **says which transaction, its reason and its changes, and asks
  for confirmation** before reverting. A module's Undo never reverts another module's change.
- **→ History** (`content.history`, the audit).

Also:
- Invalid data is refused at preview, and by the same command from the CLI.
- Unsaved edits are kept per module and can be discarded.
- The data is read again whenever a module opens, so a change made by the CLI is what it shows. A stale revision is
  refused (`E_REVISION`), and the edits are kept.

| Family | What the reference supports | Proven in the acceptance | Partial, or not applicable |
|---|---|---|---|
| Tools and abilities | the player's speeds, dash ticks, cooldown | speed 180→240: the engine walks 120 px in 30 ticks instead of 90; undo, after its confirmation, restores the bytes | — |
| Economy | coin value, wallet size, exit prices | a coin worth 2 is worth 2 in legal play (`play.run`); after a page reload its Undo finds the change in the history | the module lists, from the schema, what the game does not declare: upgrades, talents, robots and production for the reference |
| World, entities, collision | positions and rectangles; entities (`entity.list`) as markers at their positions over the runtime's frame, whatever its size, by the frame's own transforms (`to_image`): on the canvas or under the camera, as the adapter says (`space`; Corn's farmer and robots are in units of its rules, and are counted, not marked); how many are marked, outside the picture or without a place is written below it; with the data's rectangles and points for the level being played | a coin moved to (120, 300) stands there in the engine; every marker lands on its entity, in the reference, in a portrait game (Bubble Wrap Empire) and in Motorio's world; a block leaving the area is refused | **no drag-and-drop on the overlay** (edit in the table); markers, not the engine's shapes |
| UI and localization | the strings file | the DASH label changed: the engine draws it differently, and identically again after undo; markup typed into a field stays text | one locale in the reference; **no layout editor** |
| Assets | `asset.import`/`slice`/`validate`/`pack`/`preview`, provenance from `asset.list`, the images the data names; a grid drafted from the data's frame count | cells that touch rejected with the reason per cell; a packed sprite drawn by the engine where and as large as the spec says, its pixels differing from "before" inside its box | files are named by path: **no upload**; `asset.export` from the console |
| Animation | `animation.define` (a draft from the data), the timeline (frames along their ticks, anchors, chest, grip, measured feet), `animation.validate`, `animation.capture` in **both facings** (the engine's frames, a contact sheet each), `animation.observe` of the game's own sprite | the landmark's clip defined from the data, drawn by the engine facing right and left, and observed tick by tick: frame, pixels and place match | chest and grip are written in the definition: **no visual point picker**. **A clip name is defined once in the GUI**: replacing a clip has no revision or undo, so it is a CLI operation (`overwrite`) |
| Audio and FX | the game's sound events at their ticks; the QA runs, each opened in the QA module | a run opened from Audio | buses, volumes and FX timing: **the reference's schema declares none** (the game keeps them in code). Listening is not measured |
| Scenarios, QA and evidence | scenarios with their definition, validation and last reports (`scenario.inspect`, `validate`, `report`); QA runs with each check's status and its evidence files (`qa.report`, `qa.artifact`); the **evidence viewer**: N consecutive ticks of a session this editor owns, each stepped and captured, with tick, frame id and hash; a running session is resumed afterwards | 10 consecutive ticks whose pictures differ tick to tick, the large view the selected one; a QA run's checks and its observe evidence opened | running a scenario or a suite is from the console (`scenario.run`, `qa.run`): **no button** |
| All data | a generic schema inspector over every field but the format | — | a field the schema declares but the data lacks cannot be added here |

The acceptance is `tools/acceptance/editor-modules-e2e.mjs`, 57 checks (see `TESTS.md`; 57/57 after the Steps 23/25
re-review's corrections, `step2325fix2/acc/editor-modules-e2e/`). It also checks:
- no overlap, no clipped control and no sideways scroll in **every module at 1400×900, 1280×800 and 390×844**;
- a project without a data schema (quadrillion-corn);
- no console error.

## 6. Not done, stated

- The ownership rule lives in the front ends (the editor and the MCP server share `src/gateway/frontpolicy.mjs`), not
  in the gateway: the CLI, a person's own tool, is not held to it.
- The preview is a captured frame refreshed each second, not a video stream. It is the runtime's own pixels, at the
  runtime's pace.
- A Web-runtime session's frame comes through the same command. The acceptance used native sessions.
- **Identity:** whoever holds the token is the editor's user. There are no user accounts: this is a local tool for the
  person at the machine. Because the token cannot tell a person from a program, the editor records no person's
  identity or decision: those are the CLI's.
