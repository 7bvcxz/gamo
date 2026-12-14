# ADR-0009 — Authoring and data ownership

**Context.** The owner requires every "detailed configuration" to be reachable by command, while games
own their data: Momonium, Popcorn and Windup keep balance in JSON; Corn and Motorio keep it as
GDScript `const` (AUDIT §5).

**Options.**
| Option | For | Against |
|---|---|---|
| A. Studio database as the source of truth, exported into games | one editing model | games stop being independent; two sources drift |
| B. Live-patching a running game's values | fast feedback | not reproducible; lost on restart; claims "changed" without a source change |
| C. **Game source stays authoritative; Studio edits it through plans** (dry-run diff, CAS on file hashes, apply in a worktree, the game's own checks, exact revert) | reproducible, reviewable, rollback by bytes | a restart may be needed to see a change |

**Decision.** C. Live update only where the adapter declares hot-reload for that data; otherwise the
session restarts and says so. For `const`-in-code games, authoring is "draft copy + relaunch +
rollback" until the owner approves a data-file change (RISKS R-27). Saves are never edited by
authoring commands. Game *settings* (language, volume, UI scale) are game state, set through game
commands in a session and recorded as replay inputs (they change UI layout, hence gesture
positions), never by editing the player's settings file.

**Consequences.** Authoring is slower than live-patching; every change has a diff, a revision and an
exact revert. Step 17 builds it.

**Reversibility.** Medium.

**Status.** accepted (Step 02 freeze, 2026-12-14).
