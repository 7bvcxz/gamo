# ADR-0002 — Attach to games from outside

**Context.** Popcorn and Momonium forbid autoloads by test; Popcorn and Windup forbid `../` and
other games' names in source; CI checks out only `<game>/` + `.github/`; Corn already has an
autoload; exports exclude `tests/*` (10 of 11) and `tools/*` (6 of 11) (AUDIT F11). A uniform
attach mechanism must not require changes that some game rejects. #197 asks to compare "Godot
addon/vendor generation vs direct shared code".

**Options.**
| Option | How | Native | Web | Game change | Verdict |
|---|---|---|---|---|---|
| A. Shared code via `res://../` or a symlink | game scripts load `gamo-studio/sdk` | works locally | packs cannot include it | yes; forbidden by 2 games' tests; breaks sparse CI | rejected |
| B. Godot addon / autoload in each game | `addons/gamo_studio` + `[autoload]` | yes | yes | yes; autoload forbidden in 2 games; SDK ships in release packs unless excluded | rejected as the uniform mechanism |
| C. Vendored generated copy in each game's export-excluded folder (`tools/studio/`) + a runner script there | Studio writes a stamped copy | yes (`--script res://tools/studio/runner.gd`) | no (excluded from packs) | adds files to every game repo folder; version skew per game | fallback |
| D. **External runner** for native: `godot --path <game> --script <studio>/sdk/.../runner.gd`; **shadow QA project** for Web | Studio composes, the game is untouched | yes (spike S1) | yes via QA export of a disposable copy (to be spiked) | none | **chosen** |

**Decision.** D, with a **session copy** for every runtime. The SDK and adapters live only under
`gamo-studio/`. Every session runs a disposable copy of the game's export-included files plus its
import cache (0.1–0.44 s, spike S2a), so the game folder is read-only to Studio and provenance is
a source-tree hash. Native sessions run the copy with Studio's runner as the main loop (spike S1);
Web sessions export a QA build from the copy with the runner set as main loop in the copy's
`project.godot` (spike S2a; `override.cfg` is ignored by exports). The runner re-attaches the
adapter on `SceneTree.scene_changed` (spike S1f).

**Adapters drive the game through its own code.** `step(n)` must run the game's own per-tick code
path and `present` its own per-frame path (ARCHITECTURE §4.3). Where a game's frame loop fuses its
clock with its rules (Corn's `Main._process`), adoption first adds a **seam** to the game's own
source — a behaviour-preserving extraction such as `run_ticks(n)` / `present(dt, alpha)` — owned
and tested by the game. This applies to native and Web alike (the first draft of this ADR wrongly
said the native runner could step `Sim` directly; that skips the frame-loop rules, review R-1).
So "unmodified" is not the promise; the promise is that **no game imports Studio, and the only
game changes adoption makes are behaviour-preserving seams**, verified by the game's own suites
and by T-LOOP-EQUIV.

**Consequences.** Adapters depend on game internals by name, so each adapter is pinned to a game
commit and covered by a conformance suite that runs on every adoption, every SDK change and every
change to an adopted game (Studio CI path filter, ADR-0010). A seam changes the game's exported
pack; the adoption check is "same behaviour" (the game's own suites, browser gate, T-LOOP-EQUIV),
not "same bytes". Note on option C: the games' isolation tests are scoped (`popcorn-glory/tests/unit/test_isolation.gd:8`
scans app/core/art/variants; `windup/tests/unit/test_project.gd:32-39` scans `res://src`), so a
vendored copy under `tools/` would not trip them — C stays a viable fallback.

**Reversibility.** High: option C can be generated from the same SDK sources if D fails for a
game; option B remains available per game where allowed.

**Status.** accepted with conditions (Step 02 freeze, 2026-12-14; conditions in DECISIONS.md).

**Normative detail (Step 02 freeze).** `ADAPTER_CONTRACT.md`: lifecycle (attach before the first
frame, re-attach, hold/step/present), the frame-loop rule inventory and T-LOOP-EQUIV v2 with one
failing control per rule, naming inside QA builds, drift policy, the project manifest and build
identity (session copy from a named commit, never a live worktree).

**Conditions (accepted with conditions):** build identity and the session copy are implemented to
ADAPTER_CONTRACT §8 in Step 03 (C-8); the Web binding executes commands in the runner's `_process`
and its in-engine capture is spiked before Step 07 (C-12).
