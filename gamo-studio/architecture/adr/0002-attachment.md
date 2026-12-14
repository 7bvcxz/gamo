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

**Decision.** D. The SDK and adapters live only under `gamo-studio/`. Native sessions run the
unmodified game with Studio's runner as the main loop (spike S1: outside scripts load, autoloads
still load, main scene instantiates, clock can be taken over, rendered frames captured). Web
sessions use a QA build exported from a disposable shadow copy of the game with the SDK and
adapter added; the release build and the game folder are never modified by Studio. Where a game
needs a seam (Corn's clock strategy), the seam goes into the game's own source as an ordinary,
behaviour-preserving change tested by the game's own suite.

**Consequences.** Adapters depend on game internals by name, so each adapter is pinned to a game
commit and covered by a conformance test that runs on every adoption and every game change the
adapter touches. Shadow copies cost disk and time for large games (popcorn 380 MB incl. evidence)
— copy only what the game's export filter includes, cache by source hash. Godot writes its
`.godot/` cache into the game folder on native runs, as it does today; run on worktrees where that
is tracked (gunslinger, looproom).

**Reversibility.** High: option C can be generated from the same SDK sources if D fails for a
game; option B remains available per game where allowed.

**Status.** proposed. Web path unproven until the Step 02 spike.
