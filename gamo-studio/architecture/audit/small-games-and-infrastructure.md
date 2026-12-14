<!--
Provenance (GAMO Studio Step 00, issue #196)
- Subject: small games, prototypes and shared infrastructure.
- Produced 2026-12-14 by a separate read-only audit agent (Claude Fable 5.2 subagent, own context) against
  commit 427335f8. The agent ran no game, test, export or server; it read source, docs and GitHub issues.
- Claims marked INFERRED are reasoning from code, not observation. Measured baselines are in ../BASELINES.md.
- Corrected on 2026-12-14 after the review by a separate agent context (../REVIEW_STEP00.md); every change is listed in the Errata section at the end of this file.
- Synthesis and decisions: ../AUDIT.md.
- Line numbers refer to commit 427335f8 and will drift.
-->

# GAMO Studio audit — small games/prototypes (Part A) and shared infrastructure (Part B)

Read-only audit of `/home/merti/Workspace/gamo-studio-wt` at commit `427335f8` (branch `studio-work`, equal to
`origin/main`; the local `main` in `~/Workspace/gamo` is 214 commits behind at `bc23e30b`). Date 2026-12-14.
Machine at audit time: load 0.47, swap 7.5 of 8 GB used.

Method: `cat -n`/`grep`/`wc`/`git log`/`gh`, read-only. No test suite, export, build or server was run. One pure
function (`keptDirs`, `web/scripts/kept-dirs.mjs`) was imported with `node -e` against the real checkout and a
scratch tree outside any checkout (B4.3). Paths are relative to the repo root. "INFERRED" marks a conclusion not
directly shown by a file line or command output.

Not mine: an untracked `gamo-studio/tools/audit/baseline.sh` (94 lines) appeared in the checkout at 10:01 during
the audit (`git status`: `?? gamo-studio/`). I did not touch it. It discovers projects with an unlimited-depth
`find . -name project.godot ... -not -path './gamo-studio/*'` (`gamo-studio/tools/audit/baseline.sh:41`).

Capability scale used in the verdicts (mine, for comparison only): L0 catalogued · L1 boot + capture ·
L2 exact-tick drive, commands, state inspection · L3 snapshot/replay + QA gates · L4 release gate wired to deploy.

---

## PART A — small games and prototypes

### A0. Summary

| folder | name / version | viewport, aspect | state owner | sim clock | rule RNG | tests | `docs/` build | lifecycle | verdict |
|---|---|---|---|---|---|---|---|---|---|
| `bubble-wrap-empire` | Bubble Wrap Empire 0.5.0 | 720×1280 expand | `Sim.gd` (RefCounted) | frame delta, clamped 0.1 s, sliced 0.05 s | seeded (5) | 3 headless, 10 browser files | yes | POC, "Iterate" hypothesis, no human verdict | pilot fixture: L2 now, L3 cheap |
| `snowball-relay` | Snowball Relay 0.5.0 | 720×1280 expand | `Sim.gd` (RefCounted) | same | seeded (7) | 3 headless, 9 browser files | yes | same | adopt second, same adapter |
| `gunslinger` | Gunslinger 0.1.0 | 960×540 keep | `Main.gd` (one Node2D) | frame delta **and** wall-clock ms | unseeded | 7 headless | yes | finished POC, no verdict, idle since 2026-08-08 | L1, archive |
| `looproom` | Looproom 0.1.0 | 960×540 keep | `Main.gd` + static `Rooms.gd` | frame delta, unclamped | none | 10 headless | yes | finished POC, no verdict, idle since 2026-08-09 | L1 (L2 possible), archive |
| `nowhere` | Nowhere, no version | 320×320 keep | `Main.gd` + `Player.gd` | frame delta | unseeded | none | yes | first prototype, 2026-07-16 | L0/L1, archive |
| `incre-poc` | documents | — | — | — | — | — | no | report + empty scorecard | L0, decision record |
| `motorio-twoshot` | documents | — | — | — | — | — | no | superseded design stub | L0, archive |

Common to the five Godot projects:
- No `[autoload]`, no physics body, no `_physics_process`, `Timer`, tween or `Engine.time_scale`. A grep of
  `*/scripts` for `Time.`/`Engine.` hits only `gunslinger/scripts/Main.gd:110,128`.
- Every scene is one `Node2D` with a script (`gunslinger/scenes/Main.tscn`, `looproom/scenes/Main.tscn`,
  `bubble-wrap-empire/scenes/Main.tscn`); `nowhere/scenes/Main.tscn` adds a Player instance and a label.
  Renderer is `gl_compatibility` in all five; Godot feature tag 4.7.
- **No save anywhere**: `grep -rnE "user://|ConfigFile|FileAccess|localStorage|indexedDB"` hits only the two
  evidence writers `bubble-wrap-empire/tests/scenarios.gd:93` and `snowball-relay/tests/scenarios.gd:80`.

### A1. bubble-wrap-empire

Identity: `config/name="Bubble Wrap Empire"`, main scene `res://scenes/Main.tscn`, version 0.5.0
(`bubble-wrap-empire/project.godot:10-13`); 720×1280, `canvas_items`, `expand`, portrait (`:17-21`);
`emulate_mouse_from_touch=false` (`:27`); renderer `:31`.

Architecture:
- `scripts/Sim.gd` (250 lines), `extends RefCounted`, holds every rule: "no drawing, no input, so a headless test
  can play a whole session" (`Sim.gd:1-4`). Verbs: `trigger(at)` (`:129`), `buy(i)` (`:182`), `step(delta)`
  (`:191`), `drain_events()` (`:247`). State is typed arrays and scalars (`:28-54`).
- `scripts/Main.gd` (863 lines) owns drawing, input, audio. It holds `var sim = Sim.new(5)` (`Main.gd:20`) and
  rebuilds it on reset (`:346-347`). `scripts/Metrics.gd` (106 lines) counts presses locally (`Metrics.gd:1-4`).
- Frame loop `Main._process` (`Main.gd:401-418`): clamp delta, `sim.step(dt)`, drain events into effects,
  publish state to the browser every 0.2 s, redraw.

Time: `var dt = minf(delta, 0.1)` (`Main.gd:404`); `Sim.step` slices that into pieces of at most 0.05 s
(`Sim.gd:191-196`); `_step` does `time += dt` (`:200`). No fixed tick, no speed control. For a Studio clock:
- `Engine.time_scale` above about 6 at 60 fps is cut by the 0.1 s clamp (INFERRED from `:404`). Acceleration has
  to call `sim.step(1.0/60.0)` N times per frame, which the existing bot already does (`tests/bot.gd:10,28`).
- Scheduled pops compare against accumulated float time (`Sim.gd:207`), so results depend on how delta is split.
  A live session is replayable only with recorded per-frame dt or a forced fixed dt (INFERRED).

RNG: rules use a private generator seeded by the constructor, default 5 (`Sim.gd:54,57-58`), consumed in
`trigger` (`:163`). Particles use the global unseeded `randf()` (`Main.gd:435-436,450-451`), so pixels are not
deterministic even when rules are. Sound synthesis uses `seed = 13` (`Main.gd:791`).

Input: `_input` handles touch, drag, mouse and keys separately (`Main.gd:172-203`): Space/Enter trigger, `M`
mute, `H` hide numbers, `1`–`5` buy. Focus loss aborts a gesture (`:206-208`); the web build installs a
`touchcancel`/`blur`/`visibilitychange` counter through `JavaScriptBridge.eval` (`:69-74`).

State inspection exists already: `_publish()` writes a JSON string to `window.__bubble` (`Main.gd:827-863`) with
sim time, currency, levels, counters, normalised UI rectangles, metrics and a text summary. The browser scripts
read it (`tests/e2e/lib.mjs:11,26-28`). It is one-way; there is no command channel in.

Tests and commands (`bubble-wrap-empire/README.md:16-18`):
- `godot --headless --path bubble-wrap-empire --script res://tests/test_sim.gd` (exit code = failures, `:116`);
  `... --script res://tests/scenarios.gd -- --write` (input-economy threshold, exit 1 above it, `:96`).
  `tests/bot.gd` is a tuning printout that always exits 0 (`tests/bot.gd:35`).
- Browser: `node bubble-wrap-empire/tests/e2e/{smoke,input,metrics,feel}.mjs`, `session.mjs <low|spam> <s> <dir>`.
  Plain Node scripts, not `@playwright/test` specs. Defaults: `BASE=http://localhost:8851/bubble-wrap-empire/`
  (`tests/e2e/lib.mjs:10`) and Playwright from an absolute path in **another worktree** (`lib.mjs:6`; see H11).

Deploy: `docs/bubble-wrap-empire/` has `index.html`, `runner-v2.html`, `version.json`
(`game-716086ee20a3.pck`, 41,040 bytes), two packs and the site's `doc/`. The preset excludes
`tests/*, evidence/*, GOAL.md, PROGRESS.md, README.md` (`bubble-wrap-empire/export_presets.cfg:11`).

Lifecycle: POC #2 of issues #162–#166 (`README.md:3`). Registered on the site (`web/app/page.jsx:46-52`,
`web/app/doc/page.jsx:36`, `web/components/content/WhatIsGamo.jsx:58`, `web/vercel.json:42-51`).
`Progress.md:511`: the two POCs are "not grown into commercial games (until the owner approves)".
`Progress.md:519`: no human evaluation, no real device, not registered on HeyDive. All four commits: 2026-11-25.

Verdict: **adopt as the first Studio pilot/fixture.** It has the cleanest seam in Part A: a pure sim object with
three verbs, a seeded generator, an event queue, a headless policy runner and a state bridge. L2 needs no game
change if the adapter drives `Sim` directly. L3 needs a `to_dict`/`from_dict` on `Sim` (none exists) and a seed
for the effects if captures must match. The value is to Studio; the game itself is waiting for its owner.

### A2. snowball-relay

Identity: `config/name="Snowball Relay"`, version 0.5.0, same display and input settings
(`snowball-relay/project.godot:10-13,17-21,27,31`). Its `export_presets.cfg` is identical to Bubble's (diffed).

Architecture: the same three files (`Sim.gd` 177, `Main.gd` 852, `Metrics.gd` 106 lines). `Sim` verbs:
`push(strength)` (`Sim.gd:83`), `buy(i)` (`:97`), `step(delta)` (`:106`), `drain_events()` (`:174`). The two
games share screen geometry but no code (`Progress.md:512`).

Time: same shape. Clamp at `snowball-relay/scripts/Main.gd:370`, `sim.step(dt)` at `:373`, 0.05 s slices at
`Sim.gd:106-111`. Same time-scale cap and dt-split caveat as A1.
RNG: seeded generator, default 7 (`Sim.gd:43,47-48`), used for prop placement (`:142,160-163`); `Sim.new(7)` at
`Main.gd:17` and on reset `:309`. Effects use global `randf()` (`Main.gd:403-436`).
Input: `_input` (`Main.gd:124`); Space/Enter/arrows push, `M`, `H`, `1`–`5` (`:148-156`).
State bridge: `window.__snow` (`Main.gd:852`). Save: none.
Tests (`snowball-relay/README.md:16-18`): `test_sim.gd`, `scenarios.gd -- --write` (threshold 2.5×), browser
`{smoke,metrics,feel}.mjs`, `session.mjs`. Same Playwright default (`tests/e2e/lib.mjs:6`).
Deploy: `docs/snowball-relay/` present (`game-aa51074c508b.pck`, 38,688 bytes).
Lifecycle and registration: as A1 (`web/app/page.jsx:39-45`, `web/vercel.json:32-41`).

Verdict: **adopt second.** Its worth is proving one adapter contract fits two independently written sims.

### A3. What `incre-poc/` decided about the two

- `incre-poc/REPORT.md:3`: the Go/Iterate/Discard "is a hypothesis; the final judgement is the owner's". Fun,
  hand fatigue, 10-second comprehension and wish to replay are "not verified at all" (`:4`; full list `:60`).
- Hypothesis: **both Iterate** (`:66`). No evidence for Go, no metric bad enough for Discard.
- Next human step: play Bubble Wrap Empire for 3 minutes first (`:67`). Its main risk, the wave saturating at
  78 s (`:44`), cannot be judged by numbers. Snowball's risk, spam earning 4.2× at 3 minutes (`:22,42`), is tuning.
- Content ends in 5–10 minutes when every upgrade is maxed; "POC scope, not extended" (`:45`).
- Worth keeping for Studio QA design: matched-state scenarios under-reported the spam advantage compared with
  full sessions, because sessions compound purchases (`:41`).
- `incre-poc/SCORECARD.md:12-22` is an empty table for a human. **No decision is recorded anywhere.**
- Load reached 38 with four browsers in parallel, giving 13–20 fps (`REPORT.md:57`).

### A4. gunslinger

Identity: `config/name="Gunslinger"`, version 0.1.0 (`gunslinger/project.godot:11-14`); 960×540 `keep`
(`:25-28`); `emulate_mouse_from_touch=false` (`:37`); one action `draw` = Space (`:41-45`); renderer `:49`.

Architecture: one script, `gunslinger/scripts/Main.gd` (343 lines): `State`, `Phase`, `Outcome` enums
(`:10,14,18`), round and match variables (`:64-86`), drawing and input.

Time, two clocks:
- Frame delta: `wait_left -= delta` inside `_process` (`Main.gd:94-113`), `result_t += delta` (`:96`).
- Wall clock: the signal time is `Time.get_ticks_msec()` (`:110`); reactions are
  `Time.get_ticks_msec() - signal_at_ms` (`:127-128`); the rival fires when that passes `rival_ms`
  (`:118-122`). `GOAL.md:38-39` requires the wall clock.
- So scaling delta shortens the wait but not the reaction window, and an exact-tick run cannot control the
  measured value. Tests fake time by moving `signal_at_ms` (`tests/test_reaction.gd:5-8,61`).

RNG: `wait_left = randf_range(WAIT_MIN, WAIT_MAX)` on the global generator, never seeded (`Main.gd:154`).
Input: `_unhandled_input` treats any press as the one verb (`:160-175`, `:186-193`); `1`/`2`/`3` pick the
difficulty on the title screen only (`:169-183`). Save: none.

Tests: 7 `extends SceneTree` scripts that instantiate `Main.tscn` and call private methods. The only documented
command is the load check `godot --headless --path gunslinger --quit-after 5` (`GOAL.md:24`,
`.claude/skills/goal/SKILL.md:69`). The per-test command is not written down; INFERRED to be
`--script res://tests/test_<name>.gd`.

Deploy: `docs/gunslinger/` present (`game-79cebe37fa16.pck`, 9,536 bytes, last changed 2026-08-08).
Lifecycle: all nine conditions checked (`GOAL.md:17-25`); nothing blocked (`PROGRESS.md:67`). The site says
"there is no answer yet ... a human has to play it" (`web/components/content/GunslingerPoc.jsx:26-27`). Two
commits, both 2026-08-08. Absent from `Progress.md`.
Hazard: `gunslinger/.godot/` is **tracked** (9 files, no `.gitignore`); see H9.

Verdict: **L1, document as archived.** Going further means injecting a clock into a finished prototype nobody is
iterating on.

### A5. looproom

Identity: `config/name="Looproom"`, version 0.1.0 (`looproom/project.godot:11-14`); 960×540 `keep` (`:24-27`);
actions `move_left/right/up/down` on arrows + WASD, logical keycodes (`:41-64`); renderer `:68`.

Architecture: `scripts/Main.gd` (796 lines) holds player position, current room, discovered set, sigil, timers
and clear time (`:62-108`). `scripts/Rooms.gd` (218 lines) is the hand-built 18-room map as static data
(`Main.gd:9`). No camera; one room is one viewport (`PROGRESS.md:7-12`).

Time: `_process(delta)` only (`Main.gd:117-133`): `elapsed += delta` (`:119`), timers, then
`step(dir * SPEED * delta)` (`:131`). No clamp. Collision is a clamp to the room rectangle (`:209-213`,
`:320`), so a large delta cannot tunnel a wall. The 22 px sigil pickup (`:94`) could be stepped over at high
acceleration (INFERRED: 260 px/s × 0.33 s ≈ 87 px). `tests/test_clear.gd:5-8` asserts the timer is delta-based.

RNG: none (`grep rand|seed` on `looproom/scripts` is empty); the map is fixed by design (`GOAL.md:25`).
Input: polled axes (`Main.gd:181-182`) plus a floating touch stick fed by `_input` (`:189-205`). Because input is
polled, a command adapter must set the stick fields or call `step()`; the tests do this
(`tests/test_move.gd:162-188`). Save: none.

Tests: 10 scripts; each calls `main._ready()` explicitly because `_init` runs before the root is in the tree
(`tests/test_clear.gd:18-19`). Documented command: the load check only (`GOAL.md:19`, `PROGRESS.md:103-105`).
Deploy: `docs/looproom/` present (`game-00cc9a31fac6.pck`, 59,836 bytes, last changed 2026-08-09).
Lifecycle: 12 of 12 conditions (`GOAL.md:10-21`, `PROGRESS.md:135`); site says "no answer yet"
(`web/components/content/LooproomPoc.jsx:25-26`). Real work ended 2026-08-09. The later commits touching the
folder are a rename and an unrelated Motorio commit that modified a tracked cache file
(`git show --stat eb308c00 -- looproom`: `looproom/.godot/editor/filesystem_cache10`).
Hazard: `looproom/.godot/` is **tracked** (17 files, including imported textures); see H9.

Verdict: **L1, archived.** It is deterministic and `_process(dt)` is directly callable, so L2 is cheap if Studio
wants a second, spatial fixture. There is no product reason to do it.

### A6. nowhere

Identity: `config/name="Nowhere"`, no `config/version` (`nowhere/project.godot:9-11`); 320×320 viewport in a
640×640 window, `keep` (`:15-20`); renderer `:24-25`.
Architecture and time: `scripts/Main.gd` (66 lines) checks the room edge each frame (`Main.gd:33-34`) and
re-rolls the room colour with global `randf()`/`randi()` (`:57-58`). `scripts/Player.gd` (38 lines) polls
`Input.is_key_pressed` and moves by `SPEED * delta` (`Player.gd:5-14`). Keyboard only. No tests, no save.
Deploy: `docs/nowhere/` present (`game-82bdaa4012af.pck`, 7,264 bytes). Its preset excludes nothing
(`nowhere/export_presets.cfg:11`), the only such preset in the repo.
Lifecycle: the repo's first game (two commits, 2026-07-16). Listed as "an experimental prototype" with no doc
link (`web/app/page.jsx:74-78`); absent from `web/app/doc/page.jsx:29-40` and `Progress.md`; no `web/app/nowhere/`.

Verdict: **L0/L1, archived.** Useful only as the smallest smoke target for the shared deploy pipeline.

### A7. motorio-twoshot

Two markdown files (`GOAL.md`, `VISION.md`) plus `docs/game-design/` (six files). Every condition is unchecked (`GOAL.md:10-18`) and
`GOAL.md:30` says "this folder is not yet a Godot project". Last commit 2026-08-14 (`cdf1bc00`, a two-line
rename). The same document names now live, diverged, in `motorio/design/` (all five compared files differ, e.g.
`VERTICAL_SLICE.md` 267 vs 185 lines), which `AGENTS.md:13` names as the single source. Nothing on the site
references the folder.

Verdict: **archived, superseded.** Its `docs/` subfolder is unrelated to the published `docs/`. With no
`project.godot` no rule sees it; if it ever gained one it would become a game (B4).

### A8. Cross-cutting notes for adapters

1. Two shapes exist: "pure sim object + view" (Bubble, Snowball) and "everything in Main" (the other three).
   Only the first supports exact-tick drive without touching the game.
2. Delta clamps defeat `Engine.time_scale` (A1, A2), and wall-clock reads (A4) need an injectable clock. A
   universal clock must own the step count rather than scale delta.
3. Nothing persists, so snapshot/replay means serialising live objects. Rule RNG is seeded only in the two
   incremental POCs; visual RNG is unseeded everywhere.
4. Test style is uniform: `extends SceneTree`, one process per file, exit code = failure count
   (`gunslinger/tests/test_flow.gd:59`, `looproom/tests/test_room.gd:49`, `bubble-wrap-empire/tests/test_sim.gd:116`).

---

## PART B — shared infrastructure

### B1. `deploy-web.sh` (199 lines, read in full)

Discovery and selection
- `ROOT` is the script's directory, output `$ROOT/docs` (`deploy-web.sh:10-12`); one optional argument names a
  single game (`:13`).
- Games: `for proj in "$ROOT"/*/` with `[ -f "${proj}project.godot" ] || continue` (`:22-24`). Depth 1 only; the
  glob skips dot-directories. Non-matching names are skipped when an argument is given (`:25`).
- With **no argument every game is exported** (`:5`). A game without `platform="Web"` in `export_presets.cfg` is
  skipped with a warning (`:27-30`).

Export
- `godot --headless --path <game> --import`, output discarded, failure ignored (`:33`).
- `docs/<game>/index.*` and old `engine-*` copies are deleted first (`:35,40`).
- `godot --headless --path <game> --export-release "Web" docs/<game>/index.html` (`:41`); the preset must be
  named `Web`.

Content hashes and layout
- First 12 hex of SHA-256 of `index.wasm` and `index.pck` (`:49-50`) give `engine-<h>`, `game-<h>.pck`,
  `game-<h>.html` (`:51-53`).
- The four engine parts move to `docs/engine/engine-<h>.<part>`, or are dropped if already there (`:65-71`). One
  engine set serves every game; today 38 MB (`docs/engine/engine-7eda98958eb0.*`).
- Pack and page are renamed in place (`:72-73`).

Rewrites with `sed`, keyed on exact strings from Godot's HTML shell
- Page (`:80-86`): `src="index.js"`, `"args":[]` (adds `mainPack`), `"executable":"index"`, `"index.pck":`,
  `"index.wasm":`.
- Runner: the page is copied to `runner-v2.html` (`:106`); a block is inserted before `const engine = new Engine`
  (`:108-163`); `engine.startGame({` becomes an init → preload → start chain (`:164`); a range edit closes the
  extra parenthesis (`:165`); the phase label is removed before `setStatusMode('hidden')` (`:166`).

Retention and entry files
- `keep_builds=2`: older packs chosen by `ls -1t` (mtime) are removed with their `.html` (`:174-178`).
- `web-index-loader.html` → `docs/<game>/index.html`, `web-version.json` → `version.json` (`:180-181`), then
  `__RUNNER_PAGE__`, `__PACK_NAME__`, `__PACK_SIZE__` are substituted in both, first match per line (`:186-192`).

Failure modes (read from the script; nothing executed)
- F1. Unknown game name: nothing matches (`:25`), the script still prints the success line "✅ 배포 완료: (없음)" (`:197`)
  and then **exits 1**, not 0. Under `set -euo pipefail` (`:8`) the last command is the loop
  `for n in "${built[@]:-}"; do [ -n "$n" ] && echo …; done` (`:199`); with an empty `built` it runs once with an
  empty string, and the failed `[ -n "" ]` is the script's exit status. The hazard is success text with a failure
  status. (Read from the script; those last lines replayed in isolation under bash 5.2 give exit 1 for an empty
  list and 0 for a non-empty one. The script itself was not run.)
- F2. Import errors are invisible (`:33`) and the export output is not scanned for `SCRIPT ERROR`. Godot can exit
  0 with script errors (`AGENTS.md:466`), so a broken pack can be hashed and published. Per-game scripts add the
  scan (`popcorn-glory/tools/deploy.sh:33`, `windup/tools/check.sh:27`).
- F3. If the export fails, `set -e` (`:8`) stops after `index.*` was deleted (`:35`); `docs/<game>/index.html` is
  missing until restored from git.
- F4. `sed` does not fail on no match. A changed Godot shell, or a custom shell missing an anchor, gives a
  silently wrong page. Momonium has a custom shell (`momonium/export_presets.cfg:30`) and asserts the anchors
  after deploy (`momonium/tools/deploy.sh:65-68`); Popcorn asserts each anchor once
  (`popcorn-glory/tools/deploy.sh:76`). The shared script asserts nothing.
- F5. mtime retention prunes the wrong pack after several local exports, or on a fresh clone where mtimes are
  equal (`momonium/tools/deploy.sh:7-11`, `windup/tools/deploy.sh:2-6`).
- F6. Engines are never pruned; a different Godot build adds another 38 MB set.
- F7. `$(ls ...)` word-splits (`:175`); a repo path containing a space breaks pruning.

### B2. Loader, runner and manifest

- `web-index-loader.html:29-39`: builds a URL to the runner, sets `pack`, `size`, `build`, copies query parameters
  not already set (`:36-38`), then `location.replace`. The URL is rebuilt from a relative name, so a `#fragment`
  is not carried; in-repo confirmation: "its loader drops the hash" (`popcorn-glory/tools/deploy.sh:7-9`).
- `web-version.json:1`: `{"page","pack","packSize"}`.
- Deployed example `docs/quadrillion-corn/`: `index.html` (1,795 bytes), `runner-v2.html` (276 lines),
  `version.json` (`{"page":"runner-v2.html","pack":"game-f5554455fcae.pck","packSize":3234036}`), two
  `game-<hash>.pck` with matching `.html`, three icons, and the site's `doc/`.
- Runner logic (`docs/quadrillion-corn/runner-v2.html`):
  - engine from `../engine/engine-7eda98958eb0.js` (`:112`); `GODOT_CONFIG` with `mainPack`, `executable`,
    `fileSizes` (`:114`); `pack`/`size` read from the query string into constants (`:116-118`).
  - `history.replaceState(null, '', './')` right after (`:121`): the address returns to `/gamo/<game>/` and
    `location.search` is empty from then on.
  - `resolvePack()` (`:140-158`), in order: (1) the requested pack on the same host; (2) the same name under
    `https://raw.githubusercontent.com/7bvcxz/gamo/main/docs/<game>/` (`:119`), both probed with `HEAD`; (3) the
    pack named by `version.json` beside the runner, fetched `no-store`; (4) the pack this runner was built with.
  - `engine.init` → `preloadFile(pack.url, pack.name)` → `engine.start` with `--main-pack` (`:257`).
- `AGENTS.md:49` forbids `api.github.com` on the load path. No executable line requests it today; besides the rule
  itself the string occurs only in comments and prose (`git grep 'api\.github\.com'`): the HTML comment at
  `web-index-loader.html:17` and its copies in eight `docs/*/index.html`; the HTML comment at
  `momonium/web/launch.html:11` and its copy `docs/momonium/launch.html:11`; the script comment at
  `popcorn-glory/tools/deploy.sh:12`; and `momonium/design/RELEASE.md:55`, `popcorn-glory/README.md:59`.

For a Studio web attach (INFERRED): a flag such as `?studio=1` survives the hop as a parameter but is gone from
`location.search` once the game runs (still reachable through the runner's `RUNNER_PARAMS`). A fragment does not
survive at all on runner-shape games.

### B3. Two deploy shapes and four wrappers

| game | command that publishes it | shape |
|---|---|---|
| motorio, quadrillion-corn, gunslinger, looproom, nowhere, bubble-wrap-empire, snowball-relay | `./deploy-web.sh <name>` | loader + `runner-v2.html` |
| momonium | `momonium/tools/deploy.sh` (calls `./deploy-web.sh momonium`, `:15`) | same, plus own splash `index.html`, `launch.html`, richer `version.json` (`:36-64`) |
| windup | `windup/tools/deploy.sh` (calls `./deploy-web.sh windup`, `:14`) | same, plus `variants.html` (`:27`) |
| popcorn-glory | `popcorn-glory/tools/deploy.sh` | Godot's own page as `index.html`, no runner (`:59-78`) |
| momonium Fun Lab | `momonium/experiments/tools/deploy.sh` → `docs/momonium-experiments/` | as Popcorn; packs `lab-<hash>.pck` (`:38`) |

Seen in `docs/`: `popcorn-glory/` and `momonium-experiments/` have no `runner-v2.html` and no `game-*.html`; their
`version.json` carries `version`, `engine`, `godot`, `source`.

Guards the wrappers add, which a Studio release gate should reuse:
- Keep exactly "new + published at HEAD" (`momonium/tools/deploy.sh:16-32`, `windup/tools/deploy.sh:13-25`,
  `popcorn-glory/tools/deploy.sh:81-87`).
- Fail if anything in `docs/` outside the game's folder and `docs/engine/` changed
  (`popcorn-glory/tools/deploy.sh:28-29,99-102`, `momonium/experiments/tools/deploy.sh:28-29`).
- Fail if the pack contains `res://design/`, `tests/`, `tools/` or `evidence/`
  (`popcorn-glory/tools/deploy.sh:37-41`, `windup/tools/check.sh:29-33`).
- Stamp the source commit, `-dirty` when the game folder has changes. `momonium/tools/deploy.sh:39` ignores
  untracked files; `popcorn-glory/tools/deploy.sh:95` does **not** (it excludes only `evidence`, `tests/results`).

### B4. Site build into `docs/`: `kept-dirs.mjs` and `to-docs.mjs` (both read in full)

B4.1 The rule (`web/scripts/kept-dirs.mjs:12-19`)
- `dirs(path)`: immediate subdirectories whose name does not start with `.` (`:13`).
- `games`: top-level directories containing `project.godot` (`:14`).
- `nested`: for each **game**, its immediate subdirectories containing `project.godot`, named `<game>-<dir>`
  (`:15-17`). Result: `games ∪ nested ∪ {'engine'}` (`:18`).

B4.2 What `to-docs.mjs` does with it
- Requires `web/out/` (`web/scripts/to-docs.mjs:40-43`). For each entry at the top of `docs/` except `.nojekyll`
  (`:51`): not in KEEP → **deleted recursively** (`:52-55`); in KEEP and present in the site export → only the
  entries the site publishes under it are deleted (`:56-59`), e.g. `docs/motorio/doc`. Then `web/out` is copied
  over `docs/` (`:61`).
- It is the last step of `npm run build:pages` (`web/package.json:9`), which `deploy/publish.sh:20` runs by default.

B4.3 Verified behaviour (function imported read-only; scratch tree outside any checkout)
- Real checkout → `bubble-wrap-empire, gunslinger, looproom, momonium, motorio, nowhere, popcorn-glory,
  quadrillion-corn, snowball-relay, windup, momonium-experiments, engine`.
- Scratch tree containing `alpha/project.godot`, `alpha/side/project.godot`, `alpha/deep/er/project.godot`,
  `gamo-studio/reference/project.godot`, `gamo-studio/fixtures/x/project.godot`, `.hidden/project.godot`:

| case | `keptDirs` | `deploy-web.sh:22-24` loop |
|---|---|---|
| A: no `gamo-studio/project.godot` | `alpha, alpha-side, engine` | `alpha` |
| B: `gamo-studio/project.godot` added | `alpha, gamo-studio, alpha-side, gamo-studio-reference, engine` | `alpha, gamo-studio` |

What the table says:
- A top-level `gamo-studio/` **without** `project.godot` is invisible to both rules, and so is every Godot project
  below it at any depth. `gamo-studio/reference/project.godot` and `gamo-studio/fixtures/x/project.godot` are not
  mis-detected (case A).
- Depth 3 is never seen by either rule, even inside a real game (`alpha/deep/er`).
- Once `gamo-studio/project.godot` exists (case B), Studio is a game: KEEP gains `gamo-studio` and
  `gamo-studio-<dir>` for each depth-2 project, and a no-argument `./deploy-web.sh` either exports it or prints
  the "no Web preset" warning (`deploy-web.sh:27-30`).
- The opposite direction is the live risk: a `docs/gamo-studio/` written by anything but the site export is not
  in KEEP and is deleted by the next site build (`to-docs.mjs:52-55`). `AGENTS.md:17` says the same of documents.
- A site route at a game's root (`web/app/<game>/page.jsx`) would make the export own `<game>/index.html`;
  `to-docs.mjs:56-59` would delete the Godot loader and copy the site page over it (INFERRED from the code path;
  no such route exists today).

### B5. Rest of `web/`

- Stack: Next 16.2.11, React 19.2.4, static export (`web/package.json:14-16`, `web/next.config.mjs:15`). Two
  targets by `GAMO_TARGET=pages`: base `/gamo` for Pages, `/` for Vercel (`next.config.mjs:12,18,27`); games are
  linked absolutely from Vercel (`:30`).
- `web/lib/links.js:10-17`: `site(path)` and `game(path)`; `AGENTS.md:41` requires them for every link.
- `web/vercel.json`: `$schema`, `regions`, 14 temporary redirects from game paths to Pages (`:6-77`). There is
  **no `ignoreCommand`**; it was removed on purpose and every push builds (`web/README.md:39-60`). Vercel's root
  directory is `web` (`web/README.md:79`).
- Game registration is four hand-kept lists plus a doc page (`AGENTS.md:28`): `GAMES` in `web/app/page.jsx:6-79`
  (10 games), `web/app/doc/page.jsx:29-40` (9, no Nowhere), `web/components/content/WhatIsGamo.jsx:23-86` (10),
  the redirects, and `web/app/<game>/doc/page.jsx` (9 folders). **Nothing scans for games**, so a new top-level
  folder does not appear on the site by itself.
- `web/scripts/design-to-json.mjs`: reads `motorio/design/*.md` (`:22,55`), writes `web/lib/generated/design.json`
  (`:23,80`), copies `motorio/design/captures/` into `web/public/motorio/design/captures/` (`:86-91`). Runs in both
  builds (`web/package.json:7,9`). Hard-wired to Motorio.
- `web/scripts/decisions-snapshot.mjs`: fetches `http://127.0.0.1:8790/api/gamo/v1/decisions` (`:20,22`), writes
  `web/lib/generated/decisions.json` (`:19,35-39`); if the server is down it keeps the file and exits 0
  (`:23-31`). Run by hand before committing (`AGENTS.md:16`). The current snapshot is 64 KB.
- `web/scripts/mermaid-render.mjs`: by hand; needs `NODE_PATH` with playwright-core and a Chrome path (`:17-22`).
- Game tools that write into `web/` (five, all Motorio's): `motorio/tools/dump_balance.gd` (`:17`),
  `motorio/tools/sprite/build_objects.py` (`:49-50`), `motorio/tools/sprite/publish_art.py` (`:38-39`),
  `motorio/tools/sprite/sprite_tool.py` (`:611,617`: `web/public/sprite-candidates/`, `web/lib/generated/sprites.json`),
  `motorio/tools/sprite/build_freeze.py` (`:65-66`: `web/public/freeze/`, `web/lib/generated/freeze.json`).
- Site-owned top-level entries in `docs/` (replaced on every build): `_next`, `doc`, `404`, `_not-found`, `art`,
  `diagrams`, `freeze`, `object-candidates`, `sprite-candidates`, `deploy.html`, `index.html`, `*.txt`.
  Sizes: `web/public` 33 MB, `docs/` 119 MB.

### B6. `deploy/` (self-hosting)

- `deploy/publish.sh`: optional site build (`:15-21`); `rsync -a --delete --exclude='*.gz'` from `docs/` to
  `${GAMO_SERVE_ROOT:-~/srv/gamo}` (`:13,27`); `gzip -9 -k` of wasm/pck/js/css/html/json/svg over 1 KB
  (`:36-42`); HTTP checks on `127.0.0.1:8090` for `/gamo/`, `/gamo/motorio/`, `/gamo/motorio/graphic/proposals/`,
  failing on non-200 (`:48-52`).
- `deploy/docker-compose.yml`: `nginx:1.27-alpine` as `gamo-gateway` (`:17-19`), serve root read-only (`:25`),
  bound to `127.0.0.1:8090` (`:32`), on the external network `heydive-server_default` (`:36-39`).
- `deploy/nginx.conf`: cache by name (`:17-29`: hashed assets immutable, html/json `no-cache`, else 300 s);
  `/gamo/` alias with `gzip_static` (`:50-64`); no frame headers because HeyDive embeds the games (`:66-67`).
- Documentation drift, not a code fault: `deploy/README.md:24` says publish "drops bundles nothing references"
  (the script does not); `:42` names `gamo-web:80` (compose says `gamo-gateway`, nginx listens on 8088); `:59`
  refers to `web/vite.config.js`.

### B7. `server/` (Decisions API)

- Stack: Kotlin, Spring Boot 3.5.3, Java 21, Postgres 16, built inside Docker (`server/README.md:5`,
  `server/pom.xml:12-13`, `server/Dockerfile:4,13`). 758 lines in 11 source files.
- Endpoints under `/api/gamo/v1/decisions` (`controller/DecisionController.kt:30`): list filtered by
  `status|priority|category|q` (`:33`), get (`:41`), create (`:44`), patch (`:47`), delete (`:51`), add comment
  (`:59`), delete comment (`:63`). Health: `/api/ping` (`controller/HealthController.kt:10-12`).
- Authors are an enum `HUMAN | CLAUDE` (`entity/Comment.kt:24`); anything else is a 400
  (`service/DecisionService.kt:176-178`, `AGENTS.md:15`).
- **Auth: none.** `pom.xml:31-43` lists web, data-jpa, validation and actuator starters, no security starter, and
  there is no auth code in `src/`. The only gate is a CORS origin list (`config/WebConfig.kt:19-23`,
  `application.yml:34`).
- Exposure: compose publishes `"8790:8080"` without a loopback bind (`server/docker-compose.yml:50-51`), unlike
  the nginx (`deploy/docker-compose.yml:32`); the DB password defaults to `gamo` (`:24`); schema is
  `ddl-auto: update` (`application.yml:13`), which the comment above it justifies with "this is a single-user tool"
  (`application.yml:10`). The README does not use that phrase; at `server/README.md:86-87` it describes opening
  editing from the public address through the Cloudflare tunnel.
- The site edits only when opened on localhost and otherwise reads the snapshot (`web/lib/decisions.js:8-20`).

### B8. CI (`.github/workflows/`, three files, all read in full)

| | momonium.yml | popcorn-glory.yml | windup.yml |
|---|---|---|---|
| push to `main`, paths | `momonium/**`, own yml (`:11-13`) | `popcorn-glory/**`, own yml (`:12-14`) | `windup/**`, own yml (`:10-12`) |
| pull_request, paths | same (`:14-15`) | same (`:15-16`) | same (`:13-14`) |
| other triggers | `workflow_dispatch` (`:16`) | `workflow_dispatch`, cron Mon 03:17 UTC (`:17-19`) | `workflow_dispatch` (`:15`) |
| checkout | sparse `momonium`, `.github` (`:31-35`) | sparse `popcorn-glory`, `.github` (`:33-37`) | sparse `windup`, `.github` (`:30-34`) |
| job 1 | `momonium/tools/check.sh`, `momonium/experiments/tools/check.sh` (`:52-56`) | `popcorn-glory/tools/check.sh`, log kept 14 days (`:54-63`) | `windup/tools/check.sh` (`:50-51`) |
| job 2, not on PRs | web export + browser smoke; also checks out `/docs/momonium/version.json`; Node 22; `npm ci`, `npx playwright install --with-deps chromium` (`:58-114`) | none | `windup/tools/check.sh --export` (`:53-95`) |

- Godot comes by `curl` from the GitHub release `4.7-stable`, cached at `~/godot` under key
  `godot-4.7-stable-linux` (`momonium.yml:22-23,36-50`; same in the others). Web templates: only
  `web_nothreads_*` and `version.txt`, cache key `godot-4.7-stable-web-templates`, shared by Momonium and Windup
  (`momonium.yml:88-104`, `windup.yml:79-93`).
- Concurrency groups `<game>-<ref>` with cancel-in-progress (`momonium.yml:18-20` and equivalents).
- No workflow exists for motorio, quadrillion-corn or any Part A game. The comment at `momonium.yml:1-2` ("other
  games have no CI") is out of date.
- **A push touching only `gamo-studio/**` starts none of the three** (path filters above). It still causes:
  (a) a GitHub Pages build, since Pages is `build_type: legacy`, source `main` `/docs`
  (`gh api repos/7bvcxz/gamo/pages`); `gh run list` shows one `pages-build-deployment` per push (12 in about
  24 h, one failure, one cancellation); (b) a Vercel build of `web/` (`web/README.md:56-58`).
- Latest runs: windup 2026-11-03, momonium 2026-11-04, popcorn (weekly) 2026-12-07, all success.

### B9. Toolchain on this machine (read-only checks)

| item | value |
|---|---|
| `godot` | `/home/merti/.local/bin/godot`, `4.7.stable.official.5b4e0cb0f` (the string in published `version.json` files) |
| export templates | `~/.local/share/godot/export_templates/4.7.stable/`: `web_nothreads_debug.zip`, `web_nothreads_release.zip`, `android_debug.apk`, `android_release.apk`, `version.txt`. No desktop or threaded-web templates |
| node / npm | v24.20.0 / 11.19.0 (CI uses Node 22, `momonium.yml:105-107`) |
| python3 | 3.12.3, no Pillow (`import PIL` fails) |
| other | `xvfb-run`, `ffmpeg`, `docker`, `rsync`, `jq`, `gh` present |
| Playwright browsers | `~/.cache/ms-playwright`: `chromium-1228`, `-1237`, `-1248`, `chromium_headless_shell-1228`, `-1248`, `ffmpeg-1011`, `-1013` |
| Playwright package | none in the audited checkout (no `node_modules`); 1.64.1 in another worktree, `/home/merti/Workspace/gamo-popcorn/popcorn-glory/tests/e2e/node_modules` |
| `/tmp/motorio-playwright` | absent, though still named in `AGENTS.md:150` |
| Godot user data | `~/.local/share/godot/app_userdata/`: 14 folders on 2026-12-14 — one for each of seven `config/name`s (Bubble Wrap Empire, Momonium, Momonium Fun Lab, Motorio, Popcorn Glory, Snowball Relay, Windup), none for Gunslinger, Looproom or Nowhere, plus leftovers of earlier worktree and tool runs (`Momonium wt60`, `Popcorn Glory wt29`, `[unnamed project]`, …). **Quadrillion Corn is not there by design**: it sets `config/use_custom_user_dir=true` and `config/custom_user_dir_name="quadrillion-corn"` (`quadrillion-corn/project.godot:14-15`), so its `user://` is `~/.local/share/quadrillion-corn/` (present, holding its save and `.bak`) |

Four Playwright resolution conventions coexist:
1. Per-game `package.json` with `@playwright/test` 1.64.1: `momonium/tests/e2e` and `popcorn-glory/tests/e2e`
   have lockfiles and install with `npm ci` (`.github/workflows/momonium.yml:111`, `popcorn-glory/tools/e2e.sh:13`);
   `windup/tests/e2e` has **no lockfile**, and its script asks for `npm install` (`windup/tools/e2e.sh:8,19`).
2. `PLAYWRIGHT_DIR`, defaulting to the absolute path in the `gamo-popcorn` worktree:
   `bubble-wrap-empire/tests/e2e/lib.mjs:6`, `snowball-relay/tests/e2e/lib.mjs:6`, `quadrillion-corn/tests/e2e/lib.mjs:7`.
3. `NODE_PATH=<dir>/node_modules` for one-off tools (`AGENTS.md:150`, `web/scripts/mermaid-render.mjs:20-22`).
4. A `node_modules` symlink into Momonium's install: always for the Fun Lab, which has no `package.json` of its own
   (`momonium/experiments/tools/e2e.sh:9-11`), and for Windup when its own install is missing
   (`windup/tools/e2e.sh:12-17`). The browser suites of two projects thereby depend on a third project's folder.

### B10. Root documents and ignore rules

- `Progress.md`: 657 lines, 106 KB. Sections: motorio (`:5-451`), popcorn-glory (`:452`), the two incremental POCs
  (`:509-519`), next work (`:521`), gamo-server (`:541`), windup (`:553`), shared tools (`:587`), operating rules
  (`:601`), quadrillion-corn steps (`:611-656`). No mention of gunslinger, looproom, nowhere or motorio-twoshot.
  `:603-605`: per-game records moved to each game's doc site; only repository-wide matters stay here.
- `AGENTS.md`: 611 lines, 252 KB; `CLAUDE.md` only imports it. `.claude/skills/goal/SKILL.md` is the only
  repo-level skill. No shared tool directory at the root: shared tooling lives outside the repo
  (`Progress.md:587-599`) or inside a game (`motorio/tools/`).
- Root `.gitignore` (26 lines): secret patterns, Python bytecode, `server/target/`, two Motorio cutscene patterns.
  It ignores neither `.godot/` nor `node_modules/`. Nine of the eleven project folders have their own `.gitignore`
  covering `.godot/`; gunslinger and looproom have none. `node_modules` is covered in four only (momonium,
  momonium/experiments, popcorn-glory, windup).
- Repository pack size 1.26 GiB (`git count-objects -vH`); 12,461 tracked files, 552 under `docs/`.

### B11. Invariants Studio must not break (each is checkable)

Discovery
- I1. `gamo-studio/project.godot` does not exist.
- I2. `keptDirs(repo)` returns exactly the twelve names in B4.3 before and after any Studio change.
- I3. The depth-1 directories containing `project.godot` are exactly the ten games.
- I4. No game folder gains a depth-2 `project.godot`. It would add `<game>-<dir>` to KEEP, and Godot would stop
  importing that folder into the game (`momonium/experiments/tests/unit/test_isolation.gd:54`).

Working tree
- I5. `git status --porcelain` is empty after any Studio run on a checkout. Today this fails for any Godot run in
  gunslinger or looproom (H9).
- I6. No untracked Studio file is left in `popcorn-glory/` outside `evidence/` and `tests/results/`; otherwise the
  next deploy stamps `-dirty` (`popcorn-glory/tools/deploy.sh:95`).

Published tree
- I7. Studio writes nothing into `docs/`. `docs/<game>/{index.html,runner-v2.html,version.json,game-*}` change only
  through the commands in B3; `docs/engine/` gains a file only when the Godot build changes.
- I8. For unchanged game source, the exported pack's SHA-256 prefix equals `version.json.pack` with the Studio
  adapter present. Momonium already compares this as a warning (`momonium/tools/check.sh:62-71`).
- I9. No pack contains `res://tests/`, `res://tools/`, `res://design/` or `res://evidence/`
  (`windup/tools/check.sh:29-33`, `popcorn-glory/tools/deploy.sh:37-41`).
- I10. Each `sed` anchor of `deploy-web.sh:80-86,108,164,166` occurs exactly once in the exported shell.
- I11. No request to `api.github.com` on any load path (`AGENTS.md:49`).
- I12. The public address of a runner-shape game is `/gamo/<game>/` after load (`AGENTS.md:50`).

Site
- I13. No `web/app/<game>/page.jsx` exists for any game (B4.3).
- I14. `deploy/publish.sh` checks stay 200: `/gamo/`, `/gamo/motorio/`, `/gamo/motorio/graphic/proposals/`
  (`deploy/publish.sh:48-52`).
- I15. Studio is not added to the four game lists or the redirects; every link uses `site()`/`game()`.

CI
- I16. Each game's `tools/check.sh` passes in a sparse checkout of `<game>/` + `.github/` only, so no game may
  reference a file under `gamo-studio/`.
- I17. A push limited to `gamo-studio/**` starts no game workflow; a Studio workflow has its own path filter and
  its own concurrency group name.

Data
- I18. Decision comments use only `HUMAN` or `CLAUDE` (`AGENTS.md:15`); the snapshot is regenerated before a
  commit that should publish new decisions (`AGENTS.md:16`).
- I19. Every Studio-owned Godot project resolves to a user directory that no existing project uses. `config/name`
  alone does not decide that: ten projects use `godot/app_userdata/<config/name>/`
  (`grep '^config/name' */project.godot momonium/experiments/project.godot` lists eleven distinct names), but
  Quadrillion Corn sets `config/use_custom_user_dir=true` and `custom_user_dir_name="quadrillion-corn"`
  (`quadrillion-corn/project.godot:14-15`) and lives in `~/.local/share/quadrillion-corn/`. The check must
  therefore compare both the `config/name` and any `custom_user_dir_name`, and an isolation tool must redirect or
  snapshot both locations.

### B12. Concrete hazards

- H1. **No-argument `./deploy-web.sh` exports all ten games**, including popcorn-glory, whose published shape is
  not the runner shape, and momonium/windup, whose wrappers post-process. A Studio gate must always name a game
  and use the per-game command from B3.
- H2. Unknown name → the success line is printed with nothing built, while the exit status is 1 (F1). A caller that
  reads the text or ignores the status sees a success; a gate must assert the built list is non-empty and check
  the status.
- H3. The shared script has no error scan and deletes before it exports (F2, F3).
- H4. mtime retention (F5) is guarded only by the momonium, windup and popcorn scripts.
- H5. Silent `sed` no-ops (F4) are guarded only by momonium's and popcorn's scripts. The seven games on the bare
  shared script have neither guard.
- H6. Engine accumulation (F6): an export with a Godot build other than `5b4e0cb0f` adds 38 MB and splits
  players' caches.
- H7. `to-docs.mjs` deletes any top-level `docs/` folder not derived from a `project.godot` (`:52-55`). A
  `docs/gamo-studio/` would vanish on the next site build or `publish.sh`.
- H8. A site route at a game's root replaces the game loader (B4.3, INFERRED).
- H9. **Tracked Godot caches**: `git ls-files gunslinger/.godot` = 9 files, `looproom/.godot` = 17 (editor caches,
  `uid_cache.bin`, an exported scene, imported textures). Any `--import`, editor load or export dirties the tree;
  it already leaked into an unrelated commit (`eb308c00`). Run these two only on a detached worktree, or have the
  owner untrack them.
- H10. Popcorn's `-dirty` stamp counts untracked files (I6).
- H11. Playwright by absolute path into another worktree (B9 #2). Removing or cleaning `~/Workspace/gamo-popcorn`
  breaks the browser scripts of three games. Windup has no lockfile.
- H12. Browser builds differ in codecs: `AGENTS.md:147` records H.264 as present in `chromium-1228` and absent in
  `chromium-1187` (1187 is no longer installed; `chromium-1237` and `-1248` are, B9, and nothing records whether
  they have it); the bundled
  `ffmpeg-1011` has no H.264 decoder (`AGENTS.md:155`).
- H13. Only no-threads web and Android templates are installed (B9); CI caches only the web pair. Desktop
  exports need an install.
- H14. Fixed local ports are taken by convention: 8090 (gamo nginx), 8790 (decisions), 8088/8089/8080/8000/5432
  (other services; `deploy/docker-compose.yml:28-32`, `server/README.md:16-17`), 8851, 8861, 18530 (test
  servers). `momonium/tools/check.sh:74` asks the OS for a free port; Studio should too.
- H15. Load: swap was 92% used at audit time. `AGENTS.md` (2026-11-04 lesson) records a full E2E checkpoint
  failing 7 specs from load alone. Record `uptime` and `free -m` with every gate result.
- H16. Vercel builds on every push. Hobby allows 100 deployments a day and a 100 MB upload
  (`web/README.md:23-25,41`); `web/public` is already 33 MB, so bulk evidence must not go there.
- H17. Every push to `main` runs a legacy Pages build over 119 MB of `docs/`; the repo is 1.26 GiB. Binary
  evidence committed per run makes both worse.
- H18. The runner's second fallback is pinned to `7bvcxz/gamo` branch `main` (`deploy-web.sh:112`); it cannot be
  exercised from a branch build.
- H19. The Decisions server has no authentication and listens on all interfaces (B7). Do not keep anything there
  that must not be edited by anyone on the network.
- H20. `deploy/README.md` drift (B6): do not derive behaviour from it.
- H21. Root `.gitignore` covers neither `.godot/` nor `node_modules/` (B10). A Godot project or Node package
  under `gamo-studio/` is unprotected until it has its own rules.
- H22. Delta clamps and wall-clock reads defeat a naive `Engine.time_scale` clock (A1, A2, A4).
- H23. Query parameters leave the address and fragments are dropped on runner-shape games (B2).
- H24. Adding files to an export-excluded folder is expected to leave the pack unchanged: Windup's CI export gate
  finds zero `res://tests/` strings in the pack although 21 `tests/*.gd.uid` files are tracked, and that job last
  passed on 2026-11-03. INFERRED, not measured; measure I8 per game before relying on it. `nowhere` excludes
  nothing (`nowhere/export_presets.cfg:11`), so any file added there ships.

Every pattern that enumerates projects today (repo-wide grep of scripts): `deploy-web.sh:22-24` (depth 1);
`web/scripts/kept-dirs.mjs:14-17` (depth 1, and depth 2 under a game); `popcorn-glory/tools/summarize.mjs:9-11`
(walks **up** to the nearest `project.godot`); `gamo-studio/tools/audit/baseline.sh` (unlimited
depth, excludes `./gamo-studio/*`). Nothing in `.github/`, `deploy/` or `web/app` globs for `project.godot`.

### B13. Recommendations: Studio-owned Godot projects under `gamo-studio/`

1. Keep `gamo-studio/` free of a root `project.godot`, permanently. If Studio itself ever has to be a Godot
   project (a plugin host, a viewer), put it at depth 3, e.g. `gamo-studio/app/<name>/project.godot`.
2. Put reference and fixture projects at **depth 3**: `gamo-studio/fixtures/<name>/project.godot`,
   `gamo-studio/reference/<name>/project.godot`. This is a safety margin, not a necessity: while
   `gamo-studio/project.godot` does not exist (rule 1, I1), a depth-2 project is exactly as invisible as a depth-3
   one (case A). If rule 1 were ever broken (case B), each depth-2 project would add the name `gamo-studio-<dir>`
   to `keptDirs()`. That set only exempts a `docs/` entry of that name from deletion by the site build
   (`web/scripts/kept-dirs.mjs:15-18`, `web/scripts/to-docs.mjs:52-55`); nothing publishes it, and `deploy-web.sh`
   looks at depth 1 only. Depth 3 stays out of the set in both cases.
3. Give fixtures no Web preset unless a test needs one, and then export into a temp directory, as
   `windup/tools/check.sh:9,26` and `momonium/tools/check.sh:20` do. Never into `docs/`.
4. Add `gamo-studio/.gitignore` for `**/.godot/`, `**/node_modules/`, build and artifact folders (H21). Use a
   unique, prefixed `config/name` per fixture (I19) and a scratch `XDG_DATA_HOME`/`XDG_CONFIG_HOME` on every run,
   as `tools/audit/baseline.sh` already does.
5. Make a guard Studio's first gate: assert I1–I4 by calling `keptDirs()` and replaying the `deploy-web.sh:22-24`
   loop against a committed expected list. It catches the one mistake that silently deletes or publishes folders.
6. Keep artifacts and evidence out of `docs/` and `web/public` (H7, H16): a directory outside the repo
   (`~/Workspace/gamo-studio-artifacts` already exists) or a size-budgeted `gamo-studio/evidence/`.
7. If Studio needs a public page, make it a site route (`web/app/gamo-studio/...`) fed by generated JSON under
   `web/lib/generated/`, the pattern of `design-to-json.mjs` and `decisions-snapshot.mjs`. It is then site-owned
   and survives `to-docs.mjs`. Do not register it as a game (I15).
8. Per-game adapters must live inside the game folder (I16), in a folder the game's preset already excludes:
   `tests/*` is excluded by nine of the ten presets, `tools/*` by five. They must not be referenced from
   `project.godot`, autoloads or exported scenes (I9), and should start the way existing tests do
   (`--script res://tests/...`, `extends SceneTree`). Verify I8 per game on adoption.
9. A Studio workflow should copy the existing pattern: path filter `gamo-studio/**` plus its own yml; sparse
   checkout of `gamo-studio`, `.github` and only the games it drives; the same Godot cache key
   (`godot-4.7-stable-linux`) so the cached binary is reused; a distinct concurrency group.
10. Settle Playwright resolution before building capture on it: require `PLAYWRIGHT_DIR` explicitly, with no
    default into another worktree, or give Studio its own locked `package.json`.
11. Build the release gate as a wrapper around the B3 command table and add the checks the wrappers already
    prove useful: non-empty build list; export log free of `SCRIPT ERROR|Parse Error`; anchors present once; pack
    free of non-game folders; nothing changed outside `docs/<game>/` and `docs/engine/`; published pack retained;
    load figures recorded.

---

## Errata (applied 2026-12-14 after review by a separate agent context)

Source of the corrections: `../REVIEW_STEP00.md` (findings R-10, R-14 i, R-23, R-25, R-26, omission O-1; sampling log 3.5). Every row was re-checked against the checkout at `427335f8`; no script, export, build or server was run. "Old line" is the line in this file before the correction. Before this correction the header said the text differed from the audit agent's report only by the header and by two mentions of Studio's own baseline tool (it was untracked while the audit ran); those two mentions are unchanged.

| # | Review item | Where (section / old line) | Was | Now | Verified against |
|---|---|---|---|---|---|
| 0 | task instruction | header comment, lines 7-8 | "Reproduced here unedited except for this header and two mentions of Studio's own baseline tool …" | "Corrected on 2026-12-14 after the review by a separate agent context …"; the pointer to `../AUDIT.md` kept on its own line | — |
| 1 | 3.5 row 13, R-26 (agent only: upheld) | A7, line 227 | motorio-twoshot: "Three markdown files plus `docs/game-design/` (six files)" | two markdown files (`GOAL.md`, `VISION.md`) plus six | `git ls-files motorio-twoshot` (8 files) |
| 2 | R-10, 3.5 row 18 | B1 failure mode F1, line 287 | unknown game name: "prints … (없음) and exits 0" | prints the success line and then exits 1: the last command is the `for … [ -n "$n" ] && echo …` loop, which fails once on the empty list | `deploy-web.sh:8` (`set -euo pipefail`), `:21,25,197,199`, read in full. The last lines were replayed in isolation under bash 5.2 (exit 1 with an empty list, 0 with one name); `deploy-web.sh` itself was not run |
| 3 | R-10, 3.5 row 18 | B12 hazard H2, line 555 | "Unknown name → success with nothing built" | the success line is printed with nothing built while the exit status is 1; a gate must check the built list and the status | as row 2 |
| 4 | 3.5 row 21, R-26 (agent only: upheld) | B2, lines 320-321 | `api.github.com`: "Its only occurrences today are the HTML comment at `web-index-loader.html:17` and the copies of it" | no executable request, but five more occurrences in comments and prose | `git grep 'api\.github\.com'`: `AGENTS.md:49`, `web-index-loader.html:17` and eight `docs/*/index.html:17`, `momonium/web/launch.html:11`, `docs/momonium/launch.html:11`, `popcorn-glory/tools/deploy.sh:12`, `momonium/design/RELEASE.md:55`, `popcorn-glory/README.md:59` |
| 5 | 3.5 row 28, R-26 (agent only: upheld) | B5, lines 410-411 | three Motorio tools write into `web/` | five: also `sprite_tool.py` and `build_freeze.py` | `motorio/tools/dump_balance.gd:17`; `motorio/tools/sprite/build_objects.py:49-50`, `publish_art.py:38-39`, `sprite_tool.py:611,617`, `build_freeze.py:65-66`; no other game tool targets the root `web/` (grep) |
| 6 | 3.5 row 33 (drift), R-26 (agent only: upheld) | B7, line 444 | "The README treats it as a single-user tool (`server/README.md:86-87`)" | the phrase is a comment in `application.yml:10`; `README.md:86-87` is about editing from the public address | `server/src/main/resources/application.yml:10-13`; `server/README.md:86-87` |
| 7 | R-14 i, O-1, 3.5 row 39 | B9 table, "Godot user data" row, line 483 | "`app_userdata/`: one folder per `config/name`, plus leftovers" | 14 folders, covering seven of the eleven names; none for Gunslinger, Looproom, Nowhere; Quadrillion Corn uses a custom user directory, `~/.local/share/quadrillion-corn/` | directory listings of `~/.local/share/godot/app_userdata/` and `~/.local/share/quadrillion-corn/` on 2026-12-14; `quadrillion-corn/project.godot:14-15`; `grep -rn custom_user_dir` over every `project.godot` (Corn only) |
| 8 | 3.5 row 40, R-25, R-26 (agent only: upheld) | B9, lines 485-490 | "Three Playwright resolution conventions"; `npm ci` given for all three per-game installs | four conventions: the added one is a `node_modules` symlink into Momonium's install (Fun Lab always, Windup as a fallback); Windup has no lockfile and its script asks for `npm install` | `momonium/experiments/tools/e2e.sh:9-11`; `windup/tools/e2e.sh:8,12-19`; `.github/workflows/momonium.yml:111`; `popcorn-glory/tools/e2e.sh:13`; lockfiles by `git ls-files` |
| 9 | 3.5 row 42, R-26 (agent only: upheld) | B10, lines 502-503 | "Each game has its own `.gitignore` for those, except gunslinger and looproom" | nine of eleven project folders ignore `.godot/`; only four (momonium, momonium/experiments, popcorn-glory, windup) ignore `node_modules` | `git ls-files` for `.gitignore` files and grep of each |
| 10 | R-14 i, O-1, 3.5 row 44 | B11 invariant I19, lines 547-548 | "a `config/name` different from the eleven in use …, so `user://` never collides" | the resolved user directory must differ: ten projects use `app_userdata/<config/name>/`, Corn uses `custom_user_dir_name`; compare both, and isolate both locations | `quadrillion-corn/project.godot:14-15`; eleven distinct `config/name` values by grep |
| 11 | 3.5 row 46, R-26 (agent only: upheld) | B12 hazard H12, line 572 | "H.264 only in `chromium-1228` here (`AGENTS.md:147`)" | `AGENTS.md:147` compares 1228 (has it) with 1187 (does not); 1187 is no longer installed, 1237 and 1248 are installed and unrecorded | `AGENTS.md:147`; listing of `~/.cache/ms-playwright` on 2026-12-14 |
| 12 | R-23, 3.5 row 50 | B13 recommendation 2, lines 608-610 | depth 2 "becomes a published 'nested' name the day rule 1 is broken" | depth 3 is a safety margin, not a necessity: without `gamo-studio/project.godot` depth 2 is as invisible as depth 3; `keptDirs()` only exempts a `docs/` entry from deletion, nothing publishes it | `web/scripts/kept-dirs.mjs:12-18`; `web/scripts/to-docs.mjs:50-55`; `deploy-web.sh:22-24` |
| 13 | 3.5 row 48 (unverifiable) | B12 hazard H15, line 579, against the header, line 16 | "swap was 92% used" versus "swap 7.5 of 8 GB used" | unchanged; not verified: the audit-time value cannot be re-measured (on 2026-12-14 at correction time `free -m` showed swap 8191 of 8191 MiB used) | — |
| 14 | 3.5 row 47 (confirmed, "list incomplete") | B12 hazard H14, line 576 | list of fixed ports | unchanged; the review notes the list is incomplete (O-11); no port inventory was made in this correction pass | — |

Review claims not upheld: none for this appendix.
