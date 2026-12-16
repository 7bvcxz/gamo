# Quadrillion Corn — the Studio pilot (Step 27, #223; Step 28 parts 1 and 2, #224)

Status after Step 28 part 1: **Studio can run Corn on its own clock.** Step 27 adopted the game with an adapter only (its
clock stayed its own wall clock). Step 28 part 1 added the clock audit (every frame-loop site and every time site
classified) and a game-side **clock seam**, inert as shipped (§2.1): under Studio's engine-fixed-step and step clocks the
game takes exactly one tick per engine physics step. Part 2 (10x/20x play, matched replays, independent QA; §5) depends on
Step 20 (#216). Snapshots and exact save/reload parity wait for part 2, with the save gaps the audit found (§5.1).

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
    Since Step 28 part 1 this tap is the fallback: the clock seam's sink hands the adapter every event (§2.1).
  - **Entities.** The player, drops, golden drops, robots.
  - **Commands.** The game's own UI handlers, called as a tap calls them: `buy_upgrade` (`_on_buy`), `tool`, `robot`,
    `frontier`, `talent`, and `settings` (`Loc.set_locale`, `Audio.set_muted`).
  - **Fixtures.** Two of them act only on the isolated session's user folder:
    - `load_save` writes the save and reloads the scene, so the game's own loader and migrations read it;
    - `reset` runs the game's confirmed reset, `Main._reset_game`.

    Both need `--allow fixture`.
- **`studio.json`** (as Step 27 left it; Step 28 part 1 added Studio's clocks and the full audit, §2.1–§2.3):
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

### 2.1 The clock seam (Step 28 part 1; game v0.1.13)

**As shipped, nothing changes.** The game's own pacer is `Main._realtime_ticks`, the old head of `_process` statement for
statement: wall time since the last frame is banked and spent in ticks of 1/30 s, at most 8 a frame, the rest counted as
dropped (in `_process`, as before). It was only split into functions so the audit can name each site: `_tick` (the
command into `sim.set_move`, then `sim.step`), `_held` (the game's hold), `_pacer_rebase` (the wall read that restarts the
pacer) and `_frame_metrics` (frame-time diagnostics). The 1x A/B reaches Step 27's persisted-state hashes (§4).

**Under Studio's clock.** `Main.studio_seam(clock_on, sink)` is the switch. Nothing in the game calls it, and `_ready`
switches the seam's physics step off (`set_physics_process(false)`), so in a browser or a player's run it never runs
(`T-CORN-SEAM-INERT`). The adapter calls it at attach and on every change of Studio's mode:

| Mode | Who ticks | What the adapter does |
|---|---|---|
| `realtime` | the game's own pacer, untouched (CLOCK §1) | the sink only; turning the seam off restarts the pacer from now, so time spent under Studio's clock is never caught up. In realtime the runner counts every engine iteration as a tick (right for the reference's driver, one tick per physics step), so for Corn, whose pacer ticks 30 a wall second, `tick` and the game's clock part there; leaving realtime re-bases the relation (part 2, below) |
| `engine-fixed-step`, `step` | `Main._physics_process`: exactly one tick per engine physics step, behind the game's own hold | the seam on |

- **Switching modes, loading and resetting under Studio's clock** (part 2, the part-1 review's F2, F5, F6). The mode can
  change at any point of a session (realtime ↔ step ↔ engine-fixed-step, while running too): the runner tells the adapter
  (`clock_mode`), and each Studio-clock segment is exact (`corn-clock-28` section 5). Leaving realtime **re-bases** the
  tick↔game-clock relation from the game's clock and sets the realtime segment's mismatches apart
  (`realtime_mismatches`): realtime is never clock evidence (CLOCK §10.5). The `load_save` and `reset` fixtures declare a
  re-base (`clock_rebase`): the reloaded scene at the save's tick, the reset game at 0, are expected, counted (`rebases`)
  and never hidden time; every tick after them is exact, and the verdict is PASS (CLOCK §11, amended).
- **The physics rate.** Studio launches `--fixed-fps 30` (the quantum). Corn's project keeps Godot's default physics rate
  of 60, so the engine ran two physics steps per frame (measured in a probe: 119 physics callbacks in 60 frames), and the
  runner, which decides each tick in its physics callback, would have decided twice per frame and paused the tree for the
  frame's second half. The runner now sets the physics rate to the launch rate before any game code runs
  (`session.probe` reports `physics_rate_project: 60`). The project setting is not changed: the shipped game's delta clamp
  (8 × 1/60 s) stays as it was. The override follows the launch flag, not the mode: a `realtime` session launched with
  `fixed_fps: true` (the T-LOOP-EQUIV "realtime-fixed" reference driver) runs at 30 physics steps a second too (the
  part-1 review measured it, F9). For Corn that is harmless (no engine physics; its pacer reads the wall clock); for the
  reference the launch rate and the project rate are both 60. Corn runs no engine physics, so the eligibility lint accepts the rate (CLOCK §6, amended):
  its only physics callback is the declared `clock_seam`, switched off in `_ready`.
- **No wall clock, no cap, no drop.** Under the seam `_process` runs no tick, reads no wall time for the clock and drops
  nothing: `_acc` stays where the pacer left it (below one tick) and `dropped_ticks` stays 0.
- **Holds.** The game's own rule is asked first in the seam's tick (`_held`: a portrait window; an open modal only when
  `Defs.UPGRADE_PANEL_PAUSES`, which is `false` in this build, so the modal raises no hold). The adapter's `hold()` asks
  the same. Between Studio's ticks the tree is paused, so the seam also listens to the viewport's `size_changed`: a turned
  window raises or ends the portrait hold while paused (otherwise a portrait hold could never end).
- **Events.** `_dispatch` offers every simulation event to `studio_sink` (Studio's adapter only). The seam's tick
  dispatches its own events in the physics step, so the runner reads them in the iteration of their tick. The adapter
  copies each into its 512-event ring with a sequence number: there is no 64-entry log to turn over, and the 300 events
  of one frame all arrive (adapter self-test). Footsteps (`step`, a sound cue) are counted, not kept. The telemetry tap
  stays as the fallback (a game without the seam, or `ctx.event_tap: "telemetry"`), with `upstream_gaps`.
- **Presentation (CLOCK §7).** Under the seam a frame shows the state after its tick in the world layer:
  - the interpolation `alpha` is 1 for the player and the robots (`render_pos == pos`);
  - the world's cosmetic motion reads `WorldView.clock_msec()`, which is the tick × 1000/30 there and wall milliseconds as
    shipped: the golden ear's star (a ±2 px offset frozen at each band redraw) and the bomb's fuse spark;
  - FxLayer's hint poll counts `WorldView.frame_no()`, the tick there and engine frames as shipped (engine frames keep
    counting while Studio holds the tree);
  - frame-delta consumers (the turn blend `_turn_comp`, gait, idle cycle, FX, machines, robot bob, the hint ring) run once
    per tick frame with `delta` = 1/30, so they follow ticks by construction.
  - **What stays presentation-free** (declared in `clock_domains`): the HUD's card flashes (450 ms of wall time), the
    key's bob and the HUD's redraw buckets; notices, the reset confirmation's 450 ms arming and the synthetic-mouse guard
    (wall-guard: a person must be able to read and confirm at any speed); audio playback (wall-operational: voice
    cooldowns in wall seconds, ducking, the wind bed and its leaf accents, the Audio node running while paused); the debug
    panel's telemetry. A capture near a tap or a notice can differ in the HUD; the world layer cannot.
    `presentation_binding` is therefore `tolerance`, not `exact`. Since part 2 the runtime says so too (part-1 review
    F7: it reported `exact: true`): the adapter's `capabilities()` declares the binding, and every clock view, capture and
    verdict of a Corn session reports `presentation: {exact: false, reasons: ["adapter_tolerance"]}`.
- **Autosave** (CLOCK §8): `_save_t` sums the frame delta, one quantum per tick frame under Studio's clock, so a save
  every 30 s of game time (900 ticks) and at once on an area change, a cleared area, a key or an opened gate: game-time
  cadence. As shipped it is engine frame time.

The adapter (`adapter.gd` 0.2.0) learns the mode from the runner (`ctx.mode` at attach, `clock_mode(mode)` on a change;
ADAPTER_CONTRACT §2), declares `modes: [realtime, engine-fixed-step, step]`, `speeds: [1, max]` (10x and 20x run with
`speed_verified: false` until part 2), `engine_fixed_step: exact`, `exact_step: unsupported` (the adapter-stepped mode is
not built), `presentation_binding: tolerance` and `snapshot: unsupported` (§5.1). A `load_save` fixture raises the
`scene_change_pending` barrier until the reloaded scene is attached.

### 2.2 The clock audit

Every function the census finds (frame callbacks, signal and scene handlers, deferred targets and everything they reach)
has an inventory entry with a class and a note, and every time site has a declared domain (`studio.json`). The entries were
written by reading each function: Main, Audio, SaveStore and Settings directly; the HUD, the views and the simulation by
three readers working from the census list. Their output was checked against the code: 14 entries sampled at random,
every clock site, and every defect they raised verified at its line. No class was bulk-assigned.

| Class | Entries | What it covers |
|---|---|---|
| rule | 210 | the Sim, robots, Frontier, world and number helpers a rule's result depends on; the per-tick command (`_command`, the stick); the card handlers; the reset; the fixture bridge (web and `?qa=fixture` only); the clock seam and the pacer; two FxLayer draw functions (below) |
| presentation | 215 | the views, FX, HUD painting and layout, audio playback, telemetry, queries only views read (`render_pos`, `hint`, `state_hash` …) |
| io | 33 | saves, the settings file, the reset's erase and its web flush |
| environment | 13 | resize, focus, safe-area metrics, locale |
| hold | 10 | `Main._held` and `_update_portrait` (modal, portrait), and the HUD functions that open or close the modal |
| wall-guard | 5 | notices, the synthetic-mouse guard, the reset confirmation's arming |

| Domain | Game sites | Where |
|---|---|---|
| game | 0 | no wall read, frame counter or timer is in a game-time function. The ticking functions (`_physics_process`, `_tick`, `_dispatch`, `_process`, `Sim.step`, `Robots.step`, `Frontier.step`) are declared `game` with no site in them |
| wall-operational | 18 | the pacer (`_realtime_ticks`, `_pacer_rebase`: never run under Studio's clock), frame and rebuild metrics, telemetry timestamps, the quarantined save's file name, audio playback |
| wall-guard | 9 | notices, the synthetic-mouse guard, the confirmation's arming |
| presentation-free | 14 | HUD flashes and bob, and `WorldView.clock_msec` / `frame_no` (the tick under Studio's clock) |
| (tooling) | 34 | the game's tests and QA tool: settle waits and timings, never shipped |

Two draw functions are classed `rule` on purpose: `FxLayer._draw_automation` and `_draw_machine` call
`Robots.depot_of` and `Sim.processor_of`, which create an empty entry when it is missing, and both are saved. It is a view
writing saved state, but it happens in the frame of the tick that made the area visible, in every run, headless included
(`_draw` runs headless: measured), so it does not break repeatability. It is left as it is: changing it changes what the
shipped game saves.

### Conformance (`adapter.conformance`, pinned by `tests/unit/corn27.test.mjs` and `corn28.test.mjs`)

| Check | Status |
|---|---|
| Check | Step 27 | Step 28 part 1 |
|---|---|---|
| T-ADP-SYMBOLS: the adapter touches only declared seams | pass (22 seams) | pass. 24 seams: the clock seam's switch `studio_seam` and its diagnostic `studio_clock` added. |
| T-OBS-READONLY: reads change nothing | pass | pass |
| T-OBS-PROJECTION, T-ADP-NAMES, hold reasons | pass | pass |
| T-ADP-CENSUS: every frame-loop site classified | **open**: 474 of 507 functions not inventoried | **pass**: 515 sites, 486 inventory entries (§2.2) |
| T-CLK-LINT: every time site in a time domain | **open**: 76 sites, 52 problems | **pass**: 75 sites (50 wall reads), 49 domain declarations, no exception |
| T-EFS-LINT: eligible for engine-fixed-step | not run (realtime only) | **pass** (the physics rate accepted through the declared clock seam, CLOCK §6) |
| `adapter.conform` (live, step mode) | not runnable | **pass**, recorded (§2.3) |

### 2.3 Live conformance (`adapter.conform`)

`gstudio adapter.conform --project quadrillion-corn --expected-revision c04d2e74… --allow authoring` (2026-12-16, load
20.8): every static check, then a live step-mode session of the committed game — attached once; `time.advance 300` with
the game's own clock equal to the scheduler's; a focus hold of 30 rendered frames that ran no tick; 330 at the end; no clock
mismatch. It recorded `verified_source_tree_sha256` `b9041b0c…` (the game's tree at `6112cc23` on main, unchanged since)
and `verified_game_commit`. Sessions on that tree report `conformance: verified`; any change to the game's files makes
them `stale` again until `adapter.conform` is re-run.

**The recorded commit** (corrected after the part-1 review, F9). Part 1 recorded the checkout's HEAD, `84fbd442`, a
commit of the local branch it ran on, which a clone of main cannot resolve. `adapter.conform` now records the commit that
is current at conform time for the game: the last commit that changed the game's folder at the commit conform ran on
(`gameCommitAt`, T-CONFORM-GAME-COMMIT). It was re-run in part 2 on a branch that changed only Studio (2026-12-16, load
13–14: attach 1, 330 ticks with tick = game clock, a 30-frame hold without a tick): the tree is the same `b9041b0c…` and
the recorded commit is **`6112cc23`**, Corn 0.1.13 on main. The tree hash, not the commit, is what sessions key on.


## 3. Coverage

| Area (the issue's list) | Through Studio | Status |
|---|---|---|
| Ordinary input | `input.send` / `input.batch` with the game's InputMap actions (`move_*`) | covered: realtime (Step 27), and tick-addressed under Studio's clock (Step 28: the same `input.batch` walk at 1x, 10x and 20x reaches the same states) |
| Settings | `game.quadrillion-corn.settings`: language (en/ko), sound | covered |
| Authoring data | `content.*` on the art manifest: a draft runs in its own session (the game loads it there), and apply then revert in a clean clone restores the same bytes | covered |
| State, economy, robots, talents, Frontier | `state.get` (the projection above) | covered |
| Events | `events.since` (kinds filter; `lost` and `upstream_gaps` reported) | covered. Step 28: the clock seam's sink hands the adapter every event as it is dispatched (300 in one frame arrive whole; `upstream_gaps` 0). The game's 64-entry telemetry log, which could turn over within a frame, is only the fallback. |
| Entities | `entity.list` / `entity.get`, paged in the list's own order (kind, then number) | covered |
| Economy actions | `buy_upgrade`, `tool`: through the game's cards; a refusal changes nothing | covered |
| Robots, Frontier, talents | `robot`, `frontier`, `talent` on a later-stage save | covered |
| Assets | `asset.import` of the committed atlas (hash, alpha); the game file is unchanged | covered |
| Animation | `animation.define` from Corn's own manifest; `validate` from the pixels at Corn's limits (an undeclared turn fails); `play` drawn by the engine over the running session | covered |
| Animation, tick-exact | `animation.capture` steps ticks | covered in a step-mode session (Step 28; `corn-pilot-e2e`); still refused in realtime, where the game's own driver owns time (`E_UNSUPPORTED`) |
| Old saves | `load_save`: schema 11 with the legacy sickle migrates to the pitchfork; a newer schema is refused | covered (fixture, isolated) |
| Reset | `reset`: the game's confirmed reset, in the isolated session | covered (fixture, isolated) |
| Capture | `capture.frame` / `capture.frames`, with the game's clock | covered |
| Scenario | `scenario.*`, `timescale.*` | part 2: Corn's scenario library holds its route (`natural-route`, §9.1), which the time-equivalence lab plays; other scenarios are not written yet |
| Stepped / fixed-step / accelerated play, 20x | `session.start` in step or engine-fixed-step mode, `time.*` | covered (part 2, §9): step, 1x, 10x, 20x and max equal tick by tick on native headless, 10x and 20x measured at their speed and declared (`speeds`); rendered 20x equal but host-bound; the Web exact, frame-bound |
| Snapshots, exact replay | `snapshot.*`, `replay.*` | covered (part 2, §9.2): a checkpoint is the save plus every other variable of the simulation; restored in a new session or in place it continues exactly; replays recorded at four speeds compare equal |
| Presentation binding | the seam's tick clock (§2.1) | covered in the world layer (a step-mode frame is the plain game's at its tick outside the player's sprite, which Studio draws at the tick); the HUD's wall-time flashes, notices and audio stay wall time, declared (`tolerance`) |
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

## 4c. Step 28 part 1: the seam against the production clock, and the clock under Studio

Evidence under `~/Workspace/gamo-studio-artifacts/step28/part1/`. Load is recorded in every log: 11–29 during the runs,
swap full, other sessions' Godot runs alongside.

**`corn-ab-1x` `ab-1`** (load 12–24): 17/18. The one failure was the adapter self-test, which did not parse (a shadowed
variable) and assumed the open panel holds the clock; fixed in `bc1d804c` (on main; `84fbd442` on the part-1 branch). The final run, **`ab-2`** (load 18–23, every
change committed): **18/18**, with the same numbers as below (1x: 29.99, 30.00 and 29.98 ticks/s, 0 dropped; the Studio
capture at game tick 30, runner 53).
| Check | Result |
|---|---|
| The plain production path against Step 27 | the same three hashes: `79ac928c…` at 300, `87897b49…` at 900, `64dd8473…` at 1,800, in all four walks (plain ×2, adapter ×2), no pin slip |
| The walk through the clock seam ×2 (adapter attached in step mode, physics rate 30, one tick per physics step, the pin only feeding input) | the same three hashes as the pinned production run; no slip; 71 events each, as many as the realtime adapter saw |
| Last frames | plain = plain = adapter (0 pixels); seam = seam (0 pixels) |
| Studio's realtime capture at game tick 30 (runner 54) | 0 pixels differ from the plain game outside the player's sprite |
| A step-mode Studio session advanced to tick 60 | tick 60 = game clock 60, no mismatch; its capture differs from the plain game at tick 60 in 0 pixels outside the player's sprite (353 inside it: the plain game draws its player between two ticks, Studio's frame at the tick) |
| 1x, 20 s ×3 | 29.99 ticks/s plain, 30.00 with the adapter, 30.02 in Studio (realtime: the game's own pacer); 0 dropped ticks |
| The player's real Corn folders | unchanged |

Against Step 27's own frames (`ab-4`): the last frame of each of the four walks differs from Step 27's in 40 pixels, all in
one 9×9 box at the bottom left: the version label, `v0.1.12` → `v0.1.13` (`frames-vs-step27.json`,
`label-step27-vs-part1.png`). The rest of the picture is pixel-identical, so the shipped game draws exactly what it drew.

**`corn-clock-28` `clock-1`** (load 11–20): 16/16.
| Check | Result |
|---|---|
| A headless step session | launched `--fixed-fps 30`, physics rate 30 (project 60); the seam on; `conformance: verified` |
| `time.advance` to 300, 900, 1,800 with a scripted walk | tick = game clock at each; 0 clock mismatches, 0 hidden ticks, 0 dropped ticks; 96–192x effective (step runs as fast as the engine can) |
| Events | 67 recorded (81 footsteps counted apart), `upstream_gaps` 0 |
| A 30-frame focus hold | `ticks_while_held` 0, 30 held frames; then 30 ticks, exact |
| `session.verdict` | PASS, `conformance: verified` |
| The same input twice (step) | the same state hash at 300, 900 and 1,800 (`915cdcde…`, `5e5e6b63…`, `b72b39f3…`) |
| engine-fixed-step at 1x | the same three hashes; effective 0.998–0.999x |
| Preview of part 2: engine-fixed-step at 10x and 20x | the same three hashes; effective 9.96–9.99x and 19.93–19.98x, no debt re-based; `speed_verified: false` (not yet declared) |
| A portrait window (540×960, rendered) at 20x for 10 s of wall time | held the whole time: 2,688 held frames, tick and game clock 0, `ticks_while_held` 0 |
| Realtime under Studio | the game's own pacer (the seam off), ticking, 0 dropped |
| The player's real Corn folders | unchanged |

**`corn-pilot-e2e`** `e2e-1` (load 14–27): 42/43. The new step-mode `animation.capture` ran 12 consecutive ticks with
every frame identified, phases and facing right, but measured a residual of 217 px against a 1.83 px limit on every
frame: Corn draws its 960×540 game at 1280×720 (a 4/3 stretch), and the capture's crop of its backdrop took one row more
than the backdrop covers, the field behind it, so the body ran to the crop's bottom. That was Studio's bug, never reached
before (the capture was refused on Corn in realtime, and the reference runs at an integer stretch). The crop is now the
pixels the backdrop covers whole (`backdropBox`, `dfe85eb1` on main, unit T-ANIM-BACKDROP-STRETCH): residual 0.67 px. `e2e-2`
(load 14–29): **43/43**, including capabilities (engine-fixed-step `exact`), the realtime refusal of the capture, the
step-mode capture, and every Step 27 check.

**The game in a browser** (v0.1.13, a Web export of the commit made in a scratch folder with `godot --export-release`,
served locally; `docs/` untouched, nothing deployed): Corn's own `tests/e2e/smoke.mjs` 39/39 over its five viewports
(load 14–27), and its `visual_test.mjs` in natural mode at 1280×720 39/39 (load 17–26; real keyboard, mouse-stick and
touch input, at least ten consecutive rendered frames per sequence). The phone and fixture suites were not run here:
Step 27 showed the phone suite's flicker checks fail under this load on old and new builds alike (§1.1).

## 5. Step 28: what part 1 did, and part 2

Done in part 1:
- **The event hook**: the seam's sink (§2.1). Under Studio no 64-entry log can turn over; the log stays as the fallback.
- **The clock audit**: the census and the time lint pass (§2.2), and `adapter.conform` ran live (§2.3).
- **The clock seam**: Studio steps the game in step mode, and runs it at a fixed step in engine-fixed-step at any speed,
  without changing a rule (§4: the seam's walk reaches the production run's persisted state).
- **Presentation from ticks** in the world layer; the HUD's wall-time consumers are declared (§2.1).

Part 1 left these for part 2. Part 2 (§9) built all of them but the independent QA:
- **10x and 20x as supported speeds**: matched replays at 1x, 10x and 20x with exact ledger, RNG, event and state
  checkpoints; a natural tutorial-to-first-farm run and a representative earned progression at each speed; long
  accelerated sessions with the effective rate, CPU and memory, and no dropped tick. Part 1's runs at 10x and 20x
  (§2.3) are a preview, not that claim; the manifest's `speeds` stays `[1, max]` until then.
- **Snapshots and exact save/reload** (§5.1), then replays across a reload, and scenarios on top.
- **Independent QA** of the whole, and the issue's applicable gate. **Still open**: it needs Step 20's team gate (#216,
  open at part 2); #224 stays open for it.
- **Gestures at speed**: the HUD's synthetic-mouse guard drops a mouse event within 750 ms of *wall* time after a touch
  (`Hud.handle`, wall-guard by design: a browser synthesises a mouse event after each touch). At 20x, 750 ms of wall time
  is 450 ticks, so a recorded touch followed by a mouse click within that many ticks replays differently at 1x and
  20x. Replays should use one pointer kind, or the guard needs a game-time equivalent under Studio's clock.
- **The Web QA build** for Corn: the runner sets the physics rate from `--fixed-fps` on the Web too (parsed from the
  engine's arguments), but no Corn Web session has run under Studio's clock yet.

### 5.1 What a save does not hold (found by the audit; decided in part 2, §9.2)

A Studio checkpoint, and an exact replay across a save and reload, need the whole state. The audit found state that a save
omits and that `Sim.adopt()` (load, and the reset's `Sim.reset()`) does not reset:
- `Sim.swings`: documented "observation only", but it decides when the Finale and Shockwave talents fire
  (`Sim.gd:929–932`, every `FINALE_EVERY` / `SHOCK_EVERY` swings). After a load, their timing depends on the swings this
  process made before; after a reset, too.
- `Sim.proc_cd` and `Sim._full_notice` survive a load and a reset.
- `Frontier._rates_cache` is not saved; it refreshes every 15 ticks (`Frontier.gd:129`), so a purchase reaches the Frontier up to 15 ticks
  later in a continuous run than after a reload.
- Smaller: a robot's `stuck` and `age`, and `Frontier.completed_at_tick`, are not saved.

These are the game's rules and save format, so fixing them changes what the shipped game does and saves; part 2 decides
it (a save schema change, or an adapter-level checkpoint of these fields). They do not affect part 1's results, which never
reload mid-run.

**Part 2's decision and a correction** (§9.2): the save format is not changed; a Studio checkpoint carries these fields and
every other variable a save leaves out. A *load* does not carry a previous run's fields over: the game loads in a new scene
with a new `Sim` (at start, and through `load_save`), so the fields start fresh and the reloaded game differs from the
continuous run only by what the save omits. A *reset* does carry some over (`Sim.adopt` into the same object): measured in
§9.5.

## 6. The Corn issues still open

| Issue | What is open there | Why the pilot neither closes nor waits for it |
|---|---|---|
| #188 (Step 20, Drive art) | fences, gates, the four-direction farmer, tools, baskets, trees and ground not replaced; the popcorn frame can cover the player; no 10-frame checks for robots and popcorn | Art is the game's. The adapter reads state and draws nothing. |
| #192 (Step 24, spectacle and balance) | the full-gate rerun under load and the public-build check of the draft prices | Balance is the game's constants. The pilot reads them and changes none. |
| #193 (Step 25, grid pack) | handheld and large tool sprites (grip, facing), world-scale checks, a real device | Art is the game's. Studio's animation checks can measure such sprites once they exist. |

Rechecked at Step 28 part 2 (2026-12-16): all three still open, their last comments unchanged since Step 27's notes. Part 2
changed no art, no balance and no game file; they neither block it nor are closed by it.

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

Step 28 part 1, under `~/Workspace/gamo-studio-artifacts/step28/part1/`:
- `conformance-before.json` and `conformance-after.json` (`adapter.conformance`), `adapter-conform.json` (the live run);
- `corn-unit.log` (the game's own tests, 37/37, in a `git archive` copy), `studio-unit.log` and `studio-unit-2.log`
  (299/0);
- `web-smoke.log`, `corn-visual.log` and `corn-visual/` (the game's own browser tests on a scratch Web export);
- `frames-vs-step27.json`, `label-step27-vs-part1.png`;
- `ab-*/` and `ab-*.log` (`corn-ab-1x`), `clock-*/` and `clock-*.log` (`corn-clock-28`), `e2e-*/` and `e2e-*.log`
  (`corn-pilot-e2e`);
- `userdir-before.txt` and `userdir-after.txt` (the player's real Corn folder, every file with its mtime).

## 9. Step 28 part 2: Corn at 1x, 10x and 20x

Part 2 builds what part 1 left (§5) except the independent QA, which needs Step 20's team gate (#216, still open). The game
is not changed: Corn stays 0.1.13 (`6112cc23`), and every check below runs the committed game in isolated copies. The
acceptance is `tools/acceptance/corn-speed-28.mjs` (TESTS.md, Step 28 part 2); evidence is under
`~/Workspace/gamo-studio-artifacts/step28/part2/`.

### 9.1 The natural route

`scenarios/natural-route.json`: a fresh game played with the movement keys only (`move_*`, the game's own InputMap), as
tick-indexed holds. It was generated by `tools/route_gen.gd`, a bot that plays the committed game under the clock seam
one tick a frame and holds the keys a player would (the game's own browser bots' rules: stand while something is in
reach, walk to the nearest ear or plant, to the gate with the key, to the seller with a full basket, then to the farm's
nearest golden plant and its ear). It reads the state and writes nothing but keys. 4,585 ticks (2 min 33 s of game
time), 253 holds:
- the tutorial's 100 corn and its key (tick 3,196), the gate, the first farm (3,238);
- a basket of 10 sold (4,197);
- the golden plant nearest the seller cut and its golden ear picked up (4,540): the rare reveal. Corn has no RNG; golden
  plants are at fixed hashed places (`AreaGen.golden_ids`), so "rare" means three plants in 3,000.

The route's own assertions (the key, the gate and the area change once each, a sale, the golden drop and pickup, at least
100 hits and pickups) are checked on the stepped baseline.

### 9.2 Checkpoints, and what a save holds (§5.1 decided)

**Decision: the shipped save format is not changed.** A save holds what the game persists; by design "a load starts both
schedulers fresh" (`Sim.gd`). Changing `SaveStore.payload` would change the persisted state the 1x A/B pins since Step 27
and every player's file, for no player-visible gain. Instead a **Studio checkpoint** (`snapshot`, `capabilities.snapshot:
exact`) is the game's own save text plus every other script variable of the Sim, its Robots, its Frontier and its World,
exactly (`var_to_bytes`), and Main's autosave timer, last saved area, fade and last command. That covers the audit's list
— `Sim.swings`, `proc_cd`, `_full_notice`, the schedulers' cooldowns, targets and swing in flight, robots' `stuck`, `age`
and reservations, `Frontier._rates_cache` and `completed_at_tick` — and everything else a save leaves out. Not carried and
never compared: the World's chunk cache (rebuilt on demand from the area's seed and the carried cut sets). A restore loads
the save text through the game's own loader in a rebuilt scene (the runner's rebuild, SNAPSHOTS §6), then sets the rest.
Refused, with the reason: a HUD panel open (its UI is not checkpointed, and under it the stick gives no command), a pointer
held on the HUD, a hold, a reload or a reset's flush in progress.

A correction to §5.1: a **load** does not leak the previous run's fields. The game loads in a new scene (`Main._ready`, a new
`Sim`) at start and through `load_save`, so the fields start fresh; a reloaded save differs from the continuous run by what
the save omits. A **reset** does leak: `Main._reset_game` adopts a new Sim into the same object, and `Sim.adopt` keeps the old
game's counters (§9.5 lists them). That is a game defect, reported here and not fixed: fixing it changes the shipped game,
outside this Studio step.

### 9.3 Mode switches, reloads and resets under Studio's clock

The part-1 review's F2, F5 and F6 (§2.1), in `corn-clock-28` section 5 (final run, load 20.6 → 15.3):
- **Mode changes mid-session** — step → realtime (2 s) → step, five rapid toggles, engine-fixed-step running at 20x, 1x
  and 10x (changed while running), running → step, realtime → engine-fixed-step 20x → realtime → step: every Studio-clock
  segment exact (game Δ = tick Δ: 100, 50, 30, 2,098, 25, 1,350, 40), the seam on in each, nothing counted. The verdict
  after them is PASS: eight declared re-bases (one per realtime exit), 112,878 realtime mismatches set apart (the realtime
  segments count engine iterations: CLOCK §11), none in the Studio clock. Without the runner's mode hook (the review's M5)
  the seam stays off and step mode runs the wall pacer: game Δ 8 for tick Δ 50.
- **A save loaded idle and while running at 20x, then a reset**: the game at the save's tick (900), then at 0; each a
  declared re-base (three), no hidden tick, no re-attach jump, and the 30 or 10 ticks after each exact; verdict PASS. On the
  old runner the same session counted 4,691 hidden ticks and two jumps (FAIL).
- **The declared tolerance** is reported: `presentation: {exact: false, reasons: ["adapter_tolerance"]}`.

Corn's 1x, 10x and 20x in the same acceptance (section 3) reach the step run's hashes at 300, 900 and 1,800, now as
declared speeds (`speed_verified: true`; effective 0.999x, 9.988x, 19.975x).

### 9.4 The time-equivalence matrix (`timescale/corn-matrix.json`; corn-speed-28 A)

Step 19's lab, unchanged in what it compares: the route recorded once stepped (every tick's hash and the dimension paths,
every input as applied, every event in order), then replayed by its recorded inputs in each cell from a fresh session;
equal means every tick, every event and, at the probes (600, 1,800, 3,300, 4,300 and the end), the whole checkpoint
(§9.2) and the game's save file. Dimensions: clock, movement, harvest (the tool: swings, hits, drops, pickups), ledger
(money, carried, sold, sales), progression (key, gate, area), golden, background (the autosave file) and ordering. Each
must change along the route, or the matrix fails: all eight did.

Final run `tsm-corn-matrix-20261216t145205-466431` (corn-speed-28 A on `5b0b03d8`, committed and clean: **release
eligible**; 1,121 s; host load 24.9 → 14.3, swap full; `final/speed/timescale-report.json`): **pass**. The stepped baseline
recorded every tick once (4,585; the game's tick at the end 4,585) and met the route's checks. Every cell is equal to it
tick by tick, event by event (518 events) and in whole state at the five probes:

| Cell | What it is | Effective speed | Wall | CPU / peak RSS |
|---|---|---|---|---|
| h-step | headless, stepped (the baseline again) | 806 ticks/s | 6 s | 6 s / 189 MB |
| h-1x, h-10x, h-20x | headless at each speed | **1.000x, 9.998x, 19.993x** | 153, 16, 8 s | 9, 6, 6 s / 189 MB |
| h-max | headless as fast as the engine runs while every tick is recorded | 41.0x | 4 s | 4 s |
| h-transitions | 1x → 20x at 600 → 10x at 1,700 → a live phase at 2,500 (running at 1x, 10x while running, then paused 1.5 s: 34 ticks, none during the pause) → 1x → 20x → stepped from 4,400 | every segment at its speed (19.96x, 9.98x, 1.00x, 19.90x …) | 36 s | 6 s |
| h-overload | 20x with 25 ms of load a tick from 1,000 to 1,120: degraded, nothing dropped | 14.4x | 11 s | 5 s |
| h-save-resume | 20x, a checkpoint at 3,300 resumed in a **rendered** session at 10x | 20.0x, then 4.9x (rendered, drawing every iteration: host-bound, measured) | 24 s | 41 s / 333 MB |
| r-1x | rendered 640×360 at 1x | 0.998x | 154 s | 215 s / 362 MB |
| r-20x | rendered at 20x drawing at 60 Hz | 18.88x (not claimed: below 19) | 9 s | 17 s |
| r-visual | 20x with three stepped visual phases (walking 201–212, the tool 1,001–1,012, the golden reveal 4,533–4,556: consecutive ticks, 12, 12 and 23 distinct pictures) | 3.4x between them (1280×720, every iteration drawn) | 62 s | 356 s / 374 MB |
| w-step, w-20x | the Web QA build in Chromium, stepped and asked for 20x | 30 ticks/s; 0.97x (one tick per browser frame) | 152, 159 s | (the browser) |

Faults: `wall-pacer` (the seam left off: the game's own wall-clock pacer) caught at 1x and 20x, attributed to clock (and
harvest, ledger, movement, ordering); `skipped-tick` at 2,000 caught at 20x, attributed to clock. Release claims, as
decided: exact equivalence on native headless (every speed, transitions, a pause, overload, save and resume) **holds**;
**10x and 20x on native headless hold** (≥ 9.5x, ≥ 19x); exact equivalence on native rendered holds; exact ticks on the
Web hold; **not claimed**: 20x rendered at 60 Hz (18.9x: the bottleneck is drawing Corn's scene on the host's software
renderer, Xvfb/llvmpipe, under the shared host's load — not the simulation, which runs 41x headless), and any Web speed
(frame-bound). The manifest's `speeds` is therefore `[1, 10, 20, max]` (`speed_verified: true` for each).

A development run earlier the same day (`lab-2/`, on `c6da368d`, load 11.8 → 21.2) gave the same equality and 9.996x /
19.992x; it failed only h-save-resume, by the lab's runtime defect named below, which this run no longer has.

What the lab needed for Corn, fixed in Studio (not in the game): it read a `presentation` projection Corn does not have
(now only when a suite declares one); it judged a resumed session's speed by the cell's runtime (a rendered session
drawing every iteration was floored as if headless); its game seconds assumed 60 Hz.

### 9.5 Save, reload and reset under the seam (corn-speed-28 C)

- **A checkpoint continues exactly.** Taken at 20x at tick 1,800 of the later segment (robots, the Frontier and the
  schedulers in flight), restored in a new session and run stepped to 3,600: the stepped run's state hash at 3,600 and its
  whole checkpoint (`snapshot.diff`: 0 leaves), verdict PASS. In place: the probe of §9.2 (route tick 3,300, 300 ticks
  after). In the matrix, the save-and-resume cell (20x → a rendered session at 10x) is equal tick by tick.
- **The game's own save, reloaded under Studio's clock, is the game's own load.** The save text at tick T (what the game
  writes: the checkpoint's `save`) loaded with `load_save` in the session that ran to T and in a fresh session: the same
  state, every game leaf, and the same state hash every 30 ticks for 600. The reload is a declared re-base (§9.3).
- **What the shipped save leaves out, measured at the same tick** (the continuous checkpoint at T against the save
  reloaded at T): 13 variables — `Frontier._rates_cache` and `_rates_tick`, Main's `_save_t`, the robots' entries (their
  `stuck`, `age` and so on), `Sim._since_step`, `drops` and `walked` and `facing_right` and `last_correction` (positions are
  saved to a thousandth), `idle_ticks`, `pad_cd`, `purchases`, and the World's cut sets (their in-memory form). Even the
  state hash differs at T (the player's facing is in the projection and not in the save), and the exact continuation and
  the reloaded save differ at every sample after (30 ticks apart). This is the game's design (a load starts its
  schedulers fresh); a checkpoint carries all of it, which is why replays and the matrix use checkpoints, never the save.
- **A reset is a new game in the projection, and leaks counters.** After the natural route to the first farm, `reset`
  against a fresh session: the same state hash, and the same keys give the same hash every 100 ticks for 600; verdict PASS
  (a declared re-base). What `Sim.adopt` keeps from the old game, measured: `swings` 131, `hits` 131, `pickups_auto` 110,
  `sales` 1, `last_correction`. `swings` decides when the Finale and Shockwave talents fire (every 20th and 8th swing), so
  after a reset their timing depends on the previous game's swings — a game defect, reported to the owner, not changed in
  this step. `proc_cd` and `_full_notice` (the audit's other two) were equal on this route: not exercised by it.

### 9.6 Gestures at speed: Corn's wall-guarded input

Two of Corn's input paths are decided by wall time on purpose (TIME_DOMAINS §4 wall-guard: a person must be able to read
and confirm at any speed), and the shipped game keeps them: `Hud.handle` ignores mouse events for 750 ms of wall time after
a touch (a browser synthesises a mouse event after each touch), and the reset confirmation's Reset button takes no press for
450 ms after it opens. Under Studio's clock the wall time between ticks depends on the speed, so a gesture into either path
could replay differently. Part 2 does not bind them to the tick (that would change the game). It makes such a run loud:
the runner asks the adapter (`wall_guarded_input`) for every pointer gesture it delivers under Studio's clock; Corn names a
mouse event in a session that has had a touch, and a press into the open confirmation. The gesture is delivered as it would
be, counted (`wall_guarded_inputs`, an `input_wall_guarded` event) and fails `session.verdict` with the reason
(`corn-clock-28` section 6: touch then mouse → 2 counted, FAIL; mouse only, touch only → 0, PASS). Studio's Corn replays are
therefore single-pointer: the movement keys for walking, the game's own handlers (action commands) for cards, and the
`reset` fixture for a reset. The adapter self-test checks that exactly these two paths are named (8/8).

### 9.7 The Web

A Corn Web QA session under Studio's step clock now runs exactly. The first try found a Studio defect: on the Web the
engine consumes `--fixed-fps`, so the runner never saw the launch rate and Corn's project rate (60) stayed under a 30 fps
clock — two physics steps a frame. The session reached native's state hashes at 150, 300 and 600, but counted every tick as
hidden (600) and Main's `_process` never ran (verdict FAIL). The page now passes the rate (`cfg.fixed_fps`), and the runner
sets the physics rate from it before any game code runs. After (final run, F): 0 mismatches, the same state hashes as
native at 150, 300 and 600, verdict PASS. In the matrix the Web cells play the whole route: w-step and w-20x are equal to
the baseline tick by tick and in whole state (§9.4). Speed on the Web is one tick per browser frame (30 ticks/s here;
SCHEDULER.md): no Web speed is claimed.

### 9.8 The later earned progression, a long accelerated session, and rendered frames

**The later segment (corn-speed-28 B).** From `tools/make_save.gd`'s later-stage fixture — LABELLED: farm_1 played by the
game's own robots under its rules (389,756 ticks), money ($10^9) and golden corn (5) set by hand, the tutorial skipped —
loaded with `load_save`. The player walks onto farm_1's pad to farm_2 with the movement keys (57 holds, generated by
`route_gen.gd` from that save; farm_2 at 184 ticks); then, at fixed ticks and through the game's own handlers (the action
commands, as a tap on a card calls them): five robots hired in farm_2, two Frontier crews and a fleet level, four upgrades,
the Critical Sale talent, a third crew; 3,600 ticks in all. Recorded with `replay.record` (every tick's hash, every applied
input, every event) at step, 1x, 10x and 20x:
| Run | Effective | `replay.compare` (3,600 ticks) | Whole checkpoint at 3,600 | Events (lost) | Dropped / hidden / mismatches | Verdict |
|---|---|---|---|---|---|---|
| step | 29.4x (as fast as it runs) | the reference | — | 449 (0) | 0 / 0 / 0 | PASS |
| 1x | 1.00x | equal: every tick's hash, 114 inputs, 449 events, the build | 0 leaves differ | 449 (0) | 0 / 0 / 0 | PASS |
| 10x | 9.99x | equal | 0 leaves differ | 449 (0) | 0 / 0 / 0 | PASS |
| 20x | 19.96x | equal | 0 leaves differ | 449 (0) | 0 / 0 / 0 | PASS |

The ledger at 600, 1,800 and 3,600 (equal at every speed): money $999,993,876.80 → $999,993,121.69 → $999,993,443.77
(purchases, then robot and Frontier sales), corn sold 2,992 → 3,088 → 3,272, sales 374 → 377 → 382, carried 0; ten
robots, the Frontier at 2 then 3 crews and fleet 1, golden 3 held of 5 earned. Every command was taken (`done`). Corn has
no RNG to compare: its "random" variety is hashed from fixed seeds. Host load 10.9–20.9 (final run, `final/speed`).

**A long accelerated session (corn-speed-28 D).** The later segment's state at 600 ticks (in farm_2 with ten robots, the
Frontier crews bought), then 10x and 20x, about four minutes of wall time each, sampled every 20 s:
| Speed | Wall | Ticks (game time) | Effective (run; 1-s windows) | CPU (one core = 100 %) | Resident memory | Dropped / hidden / mismatches |
|---|---|---|---|---|---|---|
| 10x | 258 s | 76,752 (42.6 min) | 10.00x; 9.966–10.005x | 29.9 % | 166 MB, flat (peak 166) | 0 / 0 / 0 |
| 20x | 258 s | 153,435 (85.2 min) | 20.00x; 19.994–20.016x | 45.0 % | 166 MB, flat (peak 166) | 0 / 0 / 0 |

Host load 10.5–13.6 (1-min), swap full, other sessions' runs alongside. The scheduler never degraded (no wall-pacing
backlog dropped) and the game's clock and Studio's stayed in step. The bottleneck at 20x is not reached on this host:
the simulation uses under half a core (headless `max` ran the route at 41x, §9.4). The development run (`speed-BCD2`, load
8–13) measured the same: 10.00x and 20.00x, 26.5 % and 42.6 % CPU, 165 MB.

**Rendered frames (corn-speed-28 E; `final/speed/frames/`).** A rendered session (1280×720, Xvfb) stepped one tick a
picture along the route:
- walking: ticks 200–211, 12 consecutive, 12 distinct pictures;
- the tool's swings: 1,000–1,011, 12 consecutive, 12 distinct (swing, hit and drop events among them);
- the golden reveal: 4,533–4,556, 24 consecutive, 23 distinct (the golden plant's hits, `golden_drop`, `golden_pickup`).
  At this scale the reveal is small: the golden ear lands and a "+1" rises over the player; the events are the evidence
  of what each picture shows.

Slow: the walk to the gate with the key at **1/4x** (engine-fixed-step running, every iteration drawn while capturing): 14
frames, 13 fresh consecutive ticks 3,205–3,217, the first frame repeating the paused tick (reported as a repeat, never as
evidence). **Visual regression against 1x**: tick 1,000 reached by running at 1x (39 s) and at 20x (14 s; 3.0x effective at
1280×720 drawing every iteration — rendering bound, measured) draws exactly the stepped picture of tick 1,000: **0 pixels
differ** in either (the HUD included: nothing wall-timed was on screen). The matrix's r-visual cell takes the same three
phases inside a 20x run. Corn's own browser tests were not rerun for part 2: the game is unchanged since part 1, which ran
them on 0.1.13 (smoke 39/39, visual 39/39).

### 9.9 Evidence and what is not done

Under `~/Workspace/gamo-studio-artifacts/step28/part2/`:
- `final/` — the final runs on `5b0b03d8` (committed, clean), with `loads.txt` (load, memory and swap at each start and end):
  `unit.log`, `ab/` and `ab.log` (corn-ab-1x), `clock/` and `clock.log` (corn-clock-28), `e2e/` and `e2e.log`
  (corn-pilot-e2e), `speed/` and `speed.log` (corn-speed-28: `timescale-report.json`, `results.json`, `frames/`, the
  fixture and the pad walk);
- `mutations.txt` — phase A: each correction's test on the reverted fix, and the Web physics-rate defect before and after;
- development runs: `lab-1`, `lab-2` (the matrix), `clock-s5-*`, `clock-s6-1`, `speed-F1`, `speed-F2`, `speed-E1`,
  `speed-BC1` (its B failures were the run's own: the SDK and adapter were edited under it), `speed-BCD2`, `ab-A`,
  `clock-A`, `f4/` (the event cross-check's walks, M3), `corn-unit.log` (the game's own tests, 37/37, in a `git archive`
  copy with scratch XDG folders), `adapter-conform.json`.

Not done in part 2:
- **The independent QA** of Step 28 (the issue's last item, the Step 20 team gate): Step 20 (#216) is open. #224 stays
  open for it; nothing here is reviewed by a separate agent yet.
- Corn's reset leak (§9.5) is reported, not fixed (a game change). Corn is not redeployed; 0.1.13 stays unpublished, as
  part 1 left it.
- Rendered 20x and any Web speed are measured, not claimed (§9.4).
