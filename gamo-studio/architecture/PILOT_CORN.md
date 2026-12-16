# Quadrillion Corn — the Studio pilot (Step 27, #223; Step 28 part 1, #224)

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
| Scenario | `scenario.*` | **not yet exercised**: the stepped clock exists now; scenarios on Corn come with part 2's snapshots (§5.1). A save fixture stands in. |
| Stepped / fixed-step / accelerated play, 20x | `session.start` in step or engine-fixed-step mode, `time.*` | step and engine-fixed-step covered (part 1: exact at every checkpoint, conformance verified). 10x and 20x reach the 1x states in part 1's runs, but are not yet declared supported: part 2 |
| Snapshots, exact replay | — | **not covered**: part 2. Runs under Studio's clock are exactly repeatable (part 1: the same input, the same hashes); a checkpoint needs what a save omits (§5.1). |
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

## 5. Step 28: what part 1 did, what part 2 still needs

Done in part 1:
- **The event hook**: the seam's sink (§2.1). Under Studio no 64-entry log can turn over; the log stays as the fallback.
- **The clock audit**: the census and the time lint pass (§2.2), and `adapter.conform` ran live (§2.3).
- **The clock seam**: Studio steps the game in step mode, and runs it at a fixed step in engine-fixed-step at any speed,
  without changing a rule (§4: the seam's walk reaches the production run's persisted state).
- **Presentation from ticks** in the world layer; the HUD's wall-time consumers are declared (§2.1).

Part 2 still needs (it depends on Step 20, #216):
- **10x and 20x as supported speeds**: matched replays at 1x, 10x and 20x with exact ledger, RNG, event and state
  checkpoints; a natural tutorial-to-first-farm run and a representative earned progression at each speed; long
  accelerated sessions with the effective rate, CPU and memory, and no dropped tick. Part 1's runs at 10x and 20x
  (§2.3) are a preview, not that claim; the manifest's `speeds` stays `[1, max]` until then.
- **Snapshots and exact save/reload** (§5.1), then replays across a reload, and scenarios on top.
- **Independent QA** of the whole, and the issue's applicable gate.
- **Gestures at speed**: the HUD's synthetic-mouse guard drops a mouse event within 750 ms of *wall* time after a touch
  (`Hud.handle`, wall-guard by design: a browser synthesises a mouse event after each touch). At 20x, 750 ms of wall time
  is 450 ticks, so a recorded touch followed by a mouse click within that many ticks replays differently at 1x and
  20x. Replays should use one pointer kind, or the guard needs a game-time equivalent under Studio's clock.
- **The Web QA build** for Corn: the runner sets the physics rate from `--fixed-fps` on the Web too (parsed from the
  engine's arguments), but no Corn Web session has run under Studio's clock yet.

### 5.1 What a save does not hold (found by the audit; not changed in part 1)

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

Step 28 part 1, under `~/Workspace/gamo-studio-artifacts/step28/part1/`:
- `conformance-before.json` and `conformance-after.json` (`adapter.conformance`), `adapter-conform.json` (the live run);
- `corn-unit.log` (the game's own tests, 37/37, in a `git archive` copy), `studio-unit.log` and `studio-unit-2.log`
  (299/0);
- `web-smoke.log`, `corn-visual.log` and `corn-visual/` (the game's own browser tests on a scratch Web export);
- `frames-vs-step27.json`, `label-step27-vs-part1.png`;
- `ab-*/` and `ab-*.log` (`corn-ab-1x`), `clock-*/` and `clock-*.log` (`corn-clock-28`), `e2e-*/` and `e2e-*.log`
  (`corn-pilot-e2e`);
- `userdir-before.txt` and `userdir-after.txt` (the player's real Corn folder, every file with its mtime).
