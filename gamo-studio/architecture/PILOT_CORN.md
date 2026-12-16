# Quadrillion Corn — the Studio pilot (Step 27, #223)

Status: **an adapter-only pilot.** Studio reads the actual game, drives its ordinary input and its own UI handlers,
drafts its one data file, and loads old saves, all in isolated copies. The game folder is not written. This is **not
yet a full migration**: the game's clock is still its own wall clock, so stepped, fixed-step and accelerated play,
snapshots and exact replay wait for Step 28 (§5).

## 1. The baseline, pinned

| What | Value |
|---|---|
| Game commit (the last to touch `quadrillion-corn/`) | `427335f8` (2026-12-14), recorded in `adapters/quadrillion-corn/studio.json` as `verified_game_commit` |
| Version | 0.1.12 (`project.godot`) |
| Save schema | 12 (`Defs.SAVE_SCHEMA`), with migrations from 1 |
| Art manifest | `assets/art/manifest.json`, hashed in each acceptance run (`baseline.json`) |
| The game's own tests | `tests/run.sh`: 36/36, in a `git archive` copy of the commit (`step27/baseline-unit.log`). That run wrote Godot logs to the player's real folder: §7. |
| The game's own visual tests | Run on its published v0.1.12 build (the `427335f8` export), served locally: §1.1 |
| The player's own folders | `~/.local/share/quadrillion-corn` and `~/.local/share/godot/app_userdata/quadrillion-corn`, every file hashed before and after |

### 1.1 The game's own visual tests at the baseline

`tests/e2e/visual_test.mjs` and `deploy_check.mjs`, run against `docs/quadrillion-corn` served locally. That folder holds
the v0.1.12 pack committed in `427335f8`. Load was 10–47. Evidence is in `step27/corn-visual*/` and `step27/phone-ab/`.

| Suite | Result |
|---|---|
| deploy check | pass |
| fixture (1280×720) | 71/71. The first try ran past a 900 s limit with no failure; the rerun ran under 2,400 s. |
| natural | 39/39. The first run was 39/40: `walk_diag_right_down` walked into the field's fence (0.7 units, frames kept). The rerun passed, so it was the test's path, not the game. |
| phone (844×390) | 72/77 at 4–7 fps. All five failures are `steady movement stays 'walk'`: walk/idle flicker while a key is held. Facing and the pocket's registration passed. |

**The phone failures are load, not a regression.** The five sequences were run against today's build and the Step 19
build (v0.1.3, `e6be3a1d`, whose committed evidence was 77/77), interleaved, with the same test code at 7–11 fps. Both
fail the same checks: v0.1.12 had 2 and 1 failures, v0.1.3 had 1 and 3.

The Corn issues still open (#188 art, #192 spectacle and progression balance, #193 grid-pack scale) are about the
game's art and balance. The pilot changes neither, and their gaps do not decide what an adapter can observe. Each issue
carries a note saying so; they stay open under their own acceptance (§6).

## 2. The adapter (`adapters/quadrillion-corn/`)

- **`adapter.gd`**:
  - **Loading.** It is loaded by the runner from outside the project, so it reads the game's `Defs.gd` and `Loc.gd` by
    `load()`, never by global name.
  - **State.** It reads the authoritative `Sim` and never writes it:
    - the tick, the area (its name, open gates, completed and cleared areas), the player;
    - the economy: money as integer cents in a string (exact at $10^12), carried and capacity, sold, sales, upgrade
      levels, owned and equipped tools;
    - golden corn (held, earned, sources), talents, keys, the processor, robots, the Frontier.
    - `game.*` is diagnostic and never hashed: version, load status, saves, dropped ticks, frames, locale, modal,
      portrait, and the art the running game loaded.
  - **Events.** The game's own telemetry, `Debug.note`, is turned on: it records, it does not decide. Events are copied
    each frame into a 512-entry ring with sequence numbers, by a node that runs after `Main` (priority 1000).
  - **Entities.** The player, drops, golden drops, robots.
  - **Commands.** The game's own UI handlers, called as a tap calls them: `buy_upgrade` (`_on_buy`), `tool`, `robot`,
    `frontier`, `talent`, and `settings` (`Loc.set_locale`, `Audio.set_muted`).
  - **Fixtures.** Two of them act only on the isolated session's user folder:
    - `load_save` writes the save and reloads the scene, so the game's own loader and migrations read it;
    - `reset` runs the game's confirmed reset, `Main._reset_game`.

    Both need `--allow fixture`.
- **`studio.json`**:
  - realtime only, quantum 1/30;
  - the clock audit: `Main._process` keeps a wall-clock accumulator, at most 8 ticks a frame, the rest counted as dropped;
  - the eight commands with their schemas, the hold reasons (an open upgrade panel, portrait), the user folders, the
    persistence and the projection;
  - each capability Studio cannot give yet, with its reason.
- **`content.schema.json`**: the art manifest, which is the one data file the game reads at start: animation `fps`
  (1–30) and `loop`, sprite `rect` and `anchor`. The balance is GDScript constants (`Defs.gd`), so Studio reads it
  through state and never edits it (no gameplay rebalance in this step).
- **`tools/ab_1x.gd`**: the 1x A/B runner (§4).
- **`tools/make_save.gd`**: a later-stage save, partly played and partly set:
  - **Played:** farm_1 is cleared by the game's own robots under its rules. The loader refused a save that marked it
    cleared with corn left, which is why that part is played.
  - **Set by hand:** the tutorial is skipped (`Sim.enter_area`). After the play, money is set, and golden corn is
    topped up to 5 on held and earned alike, as `test_frontier.gd` does. The play earned 3, from 3 sources.
  - The game's encoder writes it and its decoder reads it back.
  - The loader does not refuse every hand-made state; the review showed one with 15 golden and no source accepted. So
    this is a fixture, not proof of a legal progression.

Wiring added for every adopted game:
- the runner answers `game.command` through the adapter's `command()`;
- the gateway routes `game.<id>.<name>` only to a session of that game (another game's session gives `E_SCHEMA`);
- the front ends' policy scopes a game command to the session it names;
- `capture.frame` also reports `game_clock`, the game's own clock at the drawn frame. In realtime this is not the
  runner's `tick`. In acceptance run `ab-2`, the first capture was at runner tick 65 and game tick 35.
  - In run `ab-1`, before this field existed, the capture was compared with the plain game at the runner's tick (62).
    It differed by 1 % of the pixels, including the HUD's harvest counter (1/100 against 2/100), and that check failed.
  - Compared at the game's tick, nothing outside the player's sprite differs (§4).

### Conformance (`adapter.conformance`, pinned by `tests/unit/corn27.test.mjs`)

| Check | Status |
|---|---|
| T-ADP-SYMBOLS: the adapter touches only declared seams | pass. 22 seams: the Sim, the telemetry log, the eight handlers, the hold query `Hud.modal_open`, and the diagnostics. |
| T-OBS-READONLY: reads change nothing | pass. The first version marked the game's log entries (`_studio_seen`): a write through a read. The tap now finds its place by reference (`is_same`) and counts rotated-out entries (`events_lost`). |
| T-OBS-PROJECTION, T-ADP-NAMES, hold reasons | pass |
| T-ADP-CENSUS: every frame-loop site classified | **open (Step 28)**: 474 of 507 functions not yet inventoried |
| T-CLK-LINT: every time site in a time domain | **open (Step 28)**: 76 sites, 51 of them wall-clock reads |
| `adapter.conform` (live, step mode) | **not runnable before Step 28**: it steps the game, which Corn's realtime clock refuses |

So a Corn session reports `conformance: stale`, with no verified source tree recorded. That is true until Step 28.

## 3. Coverage

| Area (the issue's list) | Through Studio | Status |
|---|---|---|
| Ordinary input | `input.send` / `input.batch` with the game's InputMap actions (`move_*`) | covered (realtime) |
| Settings | `game.quadrillion-corn.settings`: language (en/ko), sound | covered |
| Authoring data | `content.*` on the art manifest: a draft runs in its own session (the game loads it there), and apply then revert in a clean clone restores the same bytes | covered |
| State, economy, robots, talents, Frontier | `state.get` (the projection above) | covered |
| Events | `events.since` (kinds filter; `lost` and `upstream_gaps` reported) | covered, with a stated limit: the game's own telemetry log keeps 64 entries, so 8 ticks in one frame with robots can turn it over before the adapter reads it. Each turnover is reported (`upstream_gaps`), never silent; an exact count needs a game-side hook (Step 28). |
| Entities | `entity.list` / `entity.get`, paged in the list's own order (kind, then number) | covered |
| Economy actions | `buy_upgrade`, `tool`: through the game's cards; a refusal changes nothing | covered |
| Robots, Frontier, talents | `robot`, `frontier`, `talent` on a later-stage save | covered |
| Assets | `asset.import` of the committed atlas (hash, alpha); the game file is unchanged | covered |
| Animation | `animation.define` from Corn's own manifest; `validate` from the pixels at Corn's limits (an undeclared turn fails); `play` drawn by the engine over the running session | covered |
| Animation, tick-exact | `animation.capture` steps ticks | **not covered**: refused in realtime with that reason (`E_UNSUPPORTED`). Step 28. |
| Old saves | `load_save`: schema 11 with the legacy sickle migrates to the pitchfork; a newer schema is refused | covered (fixture, isolated) |
| Reset | `reset`: the game's confirmed reset, in the isolated session | covered (fixture, isolated) |
| Capture | `capture.frame` / `capture.frames`, with the game's clock | covered |
| Scenario | `scenario.*` | **not covered**: a scenario needs a snapshot or a stepped clock (Step 28). A save fixture stands in. |
| Stepped / fixed-step / accelerated play, 20x | — | **not covered**: Step 28 |
| Snapshots, exact replay | — | **not covered**: Step 28. Realtime runs are not exactly repeatable. |
| Presentation binding | — | **not covered**: the view interpolates by the wall-clock remainder (Step 28) |
| Balance studio | `balance.*` | **not covered by design**: Corn's balance is code, and this step forbids a rebalance. Corn's own `tools/balance` stays. |

## 4. 1x regression and visuals (`tools/acceptance/corn-ab-1x.mjs`)

In a copy of the committed game:
1. **The walk.** The same 1,800-tick scripted walk runs plain twice and with the adapter twice. The game's clock is
   pinned to one tick a frame by a node that runs before `Main` and sets its accumulator; the game's rules are
   untouched. The game's whole persisted state (`SaveStore.payload`) is hashed at ticks 300, 900 and 1,800, and the
   four runs must agree.
2. **The last frames**, pixel by pixel. Plain against plain is the control.
3. **Studio's own capture.** A Studio session's first capture, at its game clock, is compared with the plain game drawn
   at that tick. The player's sprite is left out, because its pose and its position between ticks run on the wall
   clock. Everything else must match the control.
4. **Performance** at the game's own clock, 20 s each, interleaved: plain, with the adapter, and in Studio.

Results, run `ab-2` (2026-12-16, load 29–34; `results.json`), 9/9:

| Check | Result |
|---|---|
| Persisted state, 4 walks × 3 checkpoints | identical: `79ac928c…` at 300, `87897b49…` at 900, `64dd8473…` at 1,800; no pin slip; the adapter read 71 events each time |
| Last frames | plain = plain = adapter, 0 pixels differ |
| Studio's first capture (game tick 35; runner tick 65) | outside the player's sprite: 0 pixels differ from the plain game at tick 35; the whole frame: 0.41 %, all inside the player box |
| 1x, 20 s ×3 | 29.99 ticks/s plain, 30.03 with the adapter, 30.01 in Studio; 0 dropped ticks in every run |

The final run, `ab-3` (load 20–26, on the committed adapter), was also 9/9:
- the same three state hashes, and pixel-identical frames;
- Studio's capture at game tick 31 (runner tick 55) differs from the plain game in 25 pixels (0.003 %) outside the
  player box;
- 1x held: 30.0 ticks/s in all three variants, 0 dropped ticks.

Run `e2e-4`, the pilot acceptance on the same adapter, was 41/41.

At this load the frame rate is noise: one variant ranged from 40 to 68 fps across runs. Medians were 62 plain, 66 with
the adapter and 67 in Studio. No frame-time overhead is claimed either way; the claim is that 1x holds.

## 4b. The independent review's corrections (2026-12-16)

The review (`gamo-studio-review/step27/REVIEW.md`) was **met after listed non-blocking corrections**. All are applied.

| Finding | Correction | Proof that fails without it |
|---|---|---|
| Entity paging compared ids as strings (`"drop:10" < "drop:9"`): pages repeated and skipped | The page order is the kind's place, then the id's number | `tools/adapter_selftest.gd`: the old adapter returned 50 ids with 28 duplicates out of 151; the corrected one returns 151, in order |
| Game commands skipped the session's mutation queue: no revision, and fixtures left no taint | `mutation: true` (the answer is unwrapped from the queue); a fixture taints the session before it runs | `T-CORN-ROUTING` fails on the committed `compose.mjs`. `corn-pilot-e2e` checks the revision and the taint. |
| The 1x visual checks were lenient: a planted 400-pixel square passed | The bounds are the controls' own pixel differences (0 here). The player box covers the raised tool. | The reviewer's `vis+clock` mutation (`ab-mut-visclock`): 400 pixels caught in both walks and in Studio's capture |
| The A/B never called the reads, and its clock pin hid a clock skew | Every read function runs every frame in the adapter variant. Ticks per second are measured by the game's own counters (Studio's from its own `wall_usec` and `sim_tick` in one read), within 0.5 %. | The same mutation: 30.6 ticks/s with the adapter, against 30.0 plain: caught |
| Event loss in the game's 64-entry log was silent | Turnovers are found by reference and reported as `upstream_gaps` (`events.since` 1.2.0) | self-test: an overflow is one gap; ten entries and a reloaded log are none. The old adapter has no gap field. |
| The talent command said `done` for a no-op | Both key lists are sorted before comparing | self-test (old adapter: `done true`) |
| Two event taps per session | `attach` is once per scene | self-test (old adapter: 2 taps) |
| "Played by the game's rules; a hand-written state cannot pass" was false | Restated: farm_1 is played, money and golden are set, and the tutorial is skipped (§2) | — |
| The real editor settings and caches were written | Every engine start in both tools gets scratch `XDG_DATA_HOME`, `XDG_CONFIG_HOME` and `XDG_CACHE_HOME`. `corn-ab-1x` now checks the real Corn folders too. | — |
| `studio.json` named the wrong settings file | `user://quadrillion_corn_settings.cfg` | — |
| A wrong-game routing check or a fixture declared as input escaped the unit tests | `T-CORN-ROUTING`, `T-CORN-CLASSES` | the routing check removed: caught |

Results after the corrections (load 16–31):
- unit 287/0;
- `corn-ab-1x` `ab-4`: **11/11**:
  - self-test 5/5;
  - the same three state hashes;
  - walk frames identical (0 pixels);
  - Studio's capture at game tick 60 (runner 113): 0 pixels differ outside the player box;
  - 1x: 30.00, 30.04 and 30.00 ticks/s, 0 dropped ticks;
  - real folders unchanged.
- `corn-pilot-e2e` `e2e-6`: **42/42**.

## 5. What Step 28 must add

- **An event hook**, so the adapter sees every event: the game's 64-entry telemetry log can turn over within one frame.
- **The clock audit**: classify every frame-loop site (T-ADP-CENSUS) and every time site (T-CLK-LINT). Then run
  `adapter.conform` live, which records the verified source tree.
- **A clock seam.** `Main._process` reads `Time.get_ticks_usec()`. Studio needs to step it, fix it, or accelerate it
  without changing a rule. The A/B pin above is a measurement device, not that seam.
- **Presentation from ticks.** The interpolation alpha, the turn blend and the bobbing (`WorldView`, `Hud`) read the
  wall clock.
- **Snapshots and replay** on top of the stepped clock; scenarios on top of snapshots.
- **20x play and independent QA**, which is the Step 28 issue itself.

## 6. The Corn issues still open

| Issue | What is open there | Why the pilot neither closes nor waits for it |
|---|---|---|
| #188 (Step 20, Drive art) | fences, gates, the four-direction farmer, tools, baskets, trees and ground not replaced; the popcorn frame can cover the player; no 10-frame checks for robots and popcorn | Art is the game's. The adapter reads state and draws nothing. |
| #192 (Step 24, spectacle and balance) | the full-gate rerun under load and the public-build check of the draft prices | Balance is the game's constants. The pilot reads them and changes none. |
| #193 (Step 25, grid pack) | handheld and large tool sprites (grip, facing), world-scale checks, a real device | Art is the game's. Studio's animation checks can measure such sprites once they exist. |

## 7. An incident: the player's real Corn folder

Studio's isolation monitor caught two changes to `~/.local/share/quadrillion-corn` that this step caused. Neither came
from a Studio session.
- **06:21 UTC, the game's own unit tests.** They ran for the baseline, in a `git archive` copy. Corn uses a custom user
  folder, so a copy still writes the real one. Godot wrote its logs to `logs/` and keeps five, so the run rotated out
  the older log files. The save and its `.bak` are untouched (dated 2026-12-12).
- **06:55 UTC, the acceptance's `godot --import` of its copy.** It changed the folder's mtime.

The acceptance's own check compared file hashes only, so it missed both. Now:
- every engine start in the Step 27 tools sets `XDG_DATA_HOME` to a scratch folder;
- the check also records every folder's mtime;
- the `session.stop` check requires `own_game_changed: false`.

The lesson is in the root `AGENTS.md`.

## 8. Evidence

Under `~/Workspace/gamo-studio-artifacts/step27/`:
- `baseline-unit.log`;
- `e2e-*/` (the pilot acceptance: `checks.json`, `baseline.json`, frames in English and Korean, the animation capture,
  the later-stage save);
- `ab-*/` (`results.json`, the frames, the logs).

The numbers are in the report on #223.
