# ADR-0008 — Isolation and security

**Context.** Tests in this repository have deleted the developer's real saves (Motorio `clear_save()`
in 100 of 163 tests; Windup's suite); the host is shared with other sessions and has lost its network
from memory exhaustion; any local listener is reachable by every local process (AUDIT F9, F14;
RISKS R-12, R-16, R-19, R-32).

**Options.**
| Concern | Options considered | Chosen |
|---|---|---|
| Game data isolation | (a) rely on each suite's own flags; (b) containers per session; (c) **private `XDG_*` homes + session copy of the game** | (c): measured sufficient on Linux native in Step 00; containers add a runtime and do not exist for the Web path |
| Process control | (a) shell strings; (b) **argv arrays, process groups, explicit env** | (b) |
| Client transport exposure | (a) TCP on 0.0.0.0; (b) **loopback + token + Host/Origin checks; Unix socket 0600** | (b) |
| Privilege | (a) none; (b) OS users per role; (c) **per-session ceilings recorded in the run, owner-created release authorization** | (c), with its limit stated below |

**Decision.**
- Private `XDG_DATA_HOME`/`XDG_CONFIG_HOME`/`XDG_CACHE_HOME` per session, a session copy of the game,
  and a fresh browser context on an OS-assigned port. The child's environment is built explicitly;
  Studio never mutates its own (spike S2a: Playwright broke when a game's `XDG_CACHE_HOME` leaked).
- After each session Studio checks the **session game's** real user folder(s) (incl. custom ones such
  as Corn's `~/.local/share/quadrillion-corn`) for files and directories changed during the session.
  Changes are listed by path; because the host is shared, a change is reported as `isolation
  suspect` with the list, and fails the session only when it is inside that game's own folder
  (other games' folders are not this session's business and are not scanned).
- Paths resolved with `realpath` against an allowlist of roots; `..`, NUL and escapes refused
  (implemented in Step 03, `src/core/paths.mjs`, with tests).
- Listeners: loopback only; tokens; Unix socket mode 0600; Editor checks `Host` and `Origin` (HTTP
  and WebSocket upgrade).
- Bounded queues, output sizes and timeouts; process groups killed on stop, crash or timeout; a
  supervisor reaps orphans on gateway start.
- Ceilings and authorization: ARCHITECTURE §8. On a single-user machine they prevent mistakes and
  record privileged actions; they do not stop a malicious local process.
- Admission: one heavy job at a time by default; memory check before browser/export jobs.

**Consequences.** Every runtime launch goes through one launcher that builds env, copies the game,
and does the post-session check; nothing else may spawn Godot.

**Reversibility.** Medium (the launcher is the single place to change).

**Status.** accepted with conditions (Step 02 freeze, 2026-12-14; conditions in DECISIONS.md).

**Step 02 freeze additions.** Private `HOME` as well as `XDG_*` (C-9); export templates by explicit
read-only path, not a writable symlink (C-9); after every session the real user dirs of **every**
discovered game are scanned and changes reported (`isolation suspect`), failing the session only for
its own game (ADAPTER_CONTRACT §7); child environment allowlist with no credential variables, and a
lint forbidding `OS.execute`, `OS.create_process`, `OS.shell_open` and absolute-path `FileAccess`
in the SDK and adapters (C-18) — game code itself stays unsandboxed GDScript, which is stated, not
solved; `page.evaluate` only with structured arguments; the launcher never sets a game's fixture
knobs outside fixture sessions and asserts `Engine.time_scale == 1.0` every frame (C-23).

**Conditions (accepted with conditions):** implemented and tested in Steps 03 and 05.
