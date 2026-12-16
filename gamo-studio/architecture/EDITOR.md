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
| its own origin | a request with another `Origin` is refused (403); no CORS headers are ever sent |
| its token | every API call carries the 192-bit token printed at start (header `X-Studio-Token`, compared in constant time; 401 otherwise). The page reads it from the URL fragment, which never reaches a server, keeps it in session storage, and removes it from the address bar |
| a strict page | `Content-Security-Policy: default-src 'none'`, scripts, styles and connections from itself only, no framing, no referrer |
| read-only by default | observation commands (`read`, `capture`) only. `--write` adds `input` and `control`. Any other class (authoring, fixture…) needs `--allow`, exactly as the CLI's `--allow` |
| no cross-session writes | a write to a game session needs that session to be this editor's: started from it, or attached to it on purpose (`Attach`, write mode, recorded in the command log). A session the CLI or another editor started is read-only to it |
| one log | every call is appended to the Studio home's `logs/commands.ndjson` beside the CLI's lines, marked `via: "editor"`, refusals included |

## 2. What it shows, and the command behind each part

| Part | Commands |
|---|---|
| project and session picker | `workspace.inventory`, `session.list`, `session.start` (step mode, 640×360 by default), `session.stop`, attach |
| live runtime preview | `capture.frame`: the runtime's own frame, served from the session's run folder (live: every second) |
| clock controls | `time.pause`, `time.resume`, `time.advance` (step N ticks), `time.set` (speed) |
| timeline | the tick from `state.get`, and events from `events.since` as marks on a bar |
| inspector | `state.get` (filterable), `entity.list` |
| command console | any registry command, with its input as JSON, and the answer |
| logs and events | the command log, `events.tail` |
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

`tools/acceptance/editor-e2e.mjs` runs from a clean Studio home: the daemon, a write editor and a read-only editor as
their own processes (`gstudio-editor`), and Chromium driving the page. It checks:
- the transport rules: no token, a wrong token, another Host, another Origin;
- the actual reference runtime started from the GUI, with its CLI shown;
- a real frame in the preview: 640×360, many colours;
- a GUI step of 10 ticks read back by the CLI as the same tick and the same state;
- a CLI step seen by the GUI;
- pause;
- one command log holding both;
- a CLI session read-only to the editor until attached;
- the read-only editor refusing writes and authoring;
- a headless session's frame answered as unsupported;
- the gateway stopped and restarted, with the editor saying so and recovering;
- no console error.

28/28 (`step23/e2e-4/checks.json`, screenshot `editor.png`).

## 5. Not done, stated

- Editor modules (assets, animation, world, balance, audio, FX) are Step 24.
- The preview is a captured frame refreshed each second, not a video stream. It is the runtime's own pixels, at the
  runtime's pace.
- A Web-runtime session's frame comes through the same command. The acceptance used native sessions.
- **Identity:** whoever holds the token is the editor's user. There are no user accounts: this is a local tool for the
  person at the machine.
