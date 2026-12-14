# ADR-0008 — Isolation and security

**Decision.**
- Every session gets a private `XDG_DATA_HOME`, `XDG_CONFIG_HOME`, `XDG_CACHE_HOME` (native) or a
  fresh browser context on an OS-assigned port (Web); the real user dirs (incl. custom ones such as
  Corn's) are checked after each session for changes; a change fails the session.
- Paths: every path argument is resolved against an allowlist of roots (game folder read-only,
  session run dir read-write, artifact store); symlinks resolved; `..` refused; no shell string is
  ever built from arguments (spawn with argv arrays).
- Listeners: loopback only; tokens per session/launch; Unix socket mode 0600; origin check on the
  Editor.
- Bounded queues, output sizes and timeouts on every command; process groups killed on stop or
  crash; a supervisor reaps orphans on gateway start.
- Permission ceiling per session (ADR-0004 classes); `fixture` and `destructive` refused unless the
  session was created with that ceiling; `release` additionally requires an explicit authorization
  token recorded in the run.
- Resource admission: one heavy job at a time by default; memory check before browser/export jobs
  (host memory incidents, RISKS R-32).

**Status.** proposed.
