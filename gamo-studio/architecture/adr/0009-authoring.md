# ADR-0009 — Authoring and data ownership

**Decision.** The game's source files remain the only authority. Studio authoring commands
produce a *plan* (dry-run diff against a revision), and `apply` writes the plan in a dedicated
worktree/branch with compare-and-swap on file hashes, then runs the game's own checks; `revert`
restores the exact previous bytes. Live update of a running session is claimed only where the
adapter declares hot-reload for that data; otherwise the session restarts. For games whose
balance is GDScript `const` (Corn, Motorio), authoring is "draft copy + relaunch + rollback" until
the owner approves a data-file change (RISKS R-27). Saves are never edited by authoring commands.

**Status.** proposed.
