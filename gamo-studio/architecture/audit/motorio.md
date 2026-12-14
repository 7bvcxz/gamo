<!--
Provenance (GAMO Studio Step 00, issue #196)
- Subject: Motorio.
- Produced 2026-12-14 by a separate read-only audit agent (Claude Fable 5.2 subagent, own context) against
  commit 427335f8. The agent ran no game, test, export or server; it read source, docs and GitHub issues.
- Claims marked INFERRED are reasoning from code, not observation. Measured baselines are in ../BASELINES.md.
- Corrected on 2026-12-14 after the review by a separate agent context (../REVIEW_STEP00.md); every change is listed in the Errata section at the end of this file.
- Synthesis and decisions: ../AUDIT.md.
- Line numbers refer to commit 427335f8 and will drift.
-->

# Motorio — technical audit for GAMO Studio adoption

Read-only audit of `motorio/` at commit `427335f8` (branch `studio-work`, checkout `/home/merti/Workspace/gamo-studio-wt`).
Nothing was run: no Godot, no tests, no exports. Every statement is from source unless marked **INFERRED**
(engine semantics recalled from Godot 4 behaviour, arithmetic on verified constants, or consequences not executed).
Paths are relative to the repo root.

## 1. Identity

| Item | Value | Evidence |
|---|---|---|
| config/name | `Motorio` (decides the `user://` directory) | `motorio/project.godot:8`, `motorio/scripts/Main.gd:1447-1452` |
| Version | `1.0.45`; shown on the title via `ProjectSettings` | `motorio/project.godot:10`, `motorio/scripts/HUD.gd:2401` |
| Engine / renderer | Godot 4.7, GL Compatibility (desktop and mobile) | `motorio/project.godot:12,93-94` |
| Viewport / stretch | 960x540, `canvas_items`, aspect `expand`; default texture filter nearest | `motorio/project.godot:16-21,95` |
| Main scene | `res://scenes/Main.tscn` (one scene, 18 nodes) | `motorio/project.godot:11`, `motorio/scenes/Main.tscn:28-99` |
| Autoloads | none (sections are application/display/input/input_devices/rendering only) | `motorio/project.godot:6,14,24,87,91` |
| Physics tick | not configured: no `physics_ticks_per_second`, no `max_physics_steps_per_frame`, no `max_fps` (engine defaults 60 / 8 — **INFERRED**) | grep over `motorio/project.godot` returns nothing |
| Touch | `emulate_mouse_from_touch=false` | `motorio/project.godot:89` |
| Export presets | one, `Web`; `export_filter=all_resources`; excludes `docs/*, tests/*, tools/*, test-results/*`; no threads, no extensions, no PWA, canvas resize policy 2 | `motorio/export_presets.cfg:3,9,11,25-26,32,35` |
| Audio buses | Master + Music, Ambient, SFX, Machine/Character/Environment (→SFX), UI, Interior | `motorio/default_bus_layout.tres:4-51` |
| Code size | 208 `.gd`, 54,724 lines: `scripts/` 23 files / 23,666 lines; `tests/` 163 `test_*.gd` (26,216 lines) + 3 helpers (290 lines); `tools/` 19 `.gd` / 4,552 lines | `find`/`wc` on the checkout |
| Largest files | `Main.gd` 5,617 · `Sim.gd` 4,820 · `Defs.gd` 3,516 · `HUD.gd` 3,151 · `MachineLayer.gd` 1,746 | `wc -l motorio/scripts/*.gd` |
| Test count | **163** test scripts (matches `TESTS.md`), 3 helpers, 2 save fixtures; the brief's 167 is not reproduced | `motorio/TESTS.md:53`, `motorio/tests/fixtures/` |

## 2. Architecture

**State is split across three owners, not one.**

- `Sim` (a plain `Node`, no `_process`) owns the world: ore nodes, machines, cats, ground items, stock, unlocks,
  warm radius, props. It is documented as pure and headless-testable and is instantiable alone
  (`Sim.new(); sim.setup(seed)`) — `motorio/scripts/Sim.gd:1-7,154-163`, `motorio/tests/helpers/factory.gd:13-15`.
  Entities are `RefCounted` inner classes (`Cat` `Sim.gd:34`, `Machine` `Sim.gd:95`), not nodes.
- `Main` (root `Node2D`) owns the run: screen state machine (`State`/`Phase`/`Mission`), the day clock `time_left`,
  day number, missions/quests, tool slot, windows, craft queue, night sequence, messages/log, save/load,
  input routing — `motorio/scripts/Main.gd:10,13,84,87,93,121,667,4106`. The header calls it "thin"; it is 5,617 lines.
- `PlayerActor` owns the body: `position`, `velocity`, `facing`, `warmth`, `locked`, `collapse` —
  `motorio/scripts/PlayerActor.gd:111,126,130-131,141`. The Sim does not know where she is; Main pushes it every
  frame (`sim.drop_from`, `sim.torch_lit`, `sim.carry_at`) — `Main.gd:1307,1311,1516`.

**Scene tree** (`motorio/scenes/Main.tscn:28-99`): `Main` → `Sim`, `Ground`(z -20), `World`(-10), `Machines`(0),
`Cats`(2), `Player`{`Character` Sprite2D, `Camera2D` with position smoothing 9.0}(12), `ColdFog`(8), `Fx`(20),
`Audio`, `Music`, `Grade/Atmosphere` (shader ColorRect), `UI/TouchControls`, `UI/HUD`.

**Data tables.** All balance/content is GDScript `const` in `Defs.gd` (368 consts, 106 static funcs): `ITEMS` (`:286`),
`RECIPES` (`:762`), `MACHINES` with `size`/`anchor`/`ports` (`:1656`), `BASE_LEVELS` (`:2925`), `BASE_CRAFTS` (`:2326`),
`MISSIONS`/`QUESTS` (`:2520,2556`), `KEY_PROMPTS`/`KEY_GUIDE` (`:2633,2738`), `ROOM_PIECES` (`:2251`),
`VILLAGE_PIECES` (`:2450`), `CUTSCENE_PANELS` (`:89`). Derived registries are `static var` filled in `_static_init`
(`Defs.gd:391-399,1777-1791`). There is no external data file; `tools/dump_balance.gd` exports a read-only JSON
for the docs site (`motorio/tools/dump_balance.gd:14-16`). `Zone.gd` is the per-place rule table (`Zone.gd:29-66`),
`Grid.gd` the only cell↔pixel arithmetic (`Grid.gd:27-32`).

**Presentation reads state by reference and by push.** Layers hold a `sim` reference set in `Main._ready`
(`Main.gd:268-272`); Main pushes view rect, night level, focus cell, previews each frame (`Main.gd:1235-1268`).
`CatPool` keeps one `CatView` per `sim.cats` entry and calls `view.sync` (`CatPool.gd:24-50`). HUD is immediate-mode
`_draw` reading `main`/`main.sim` (`HUD.gd:82-98,658`). Sim→Main events are 8 connected signals (`Main.gd:260-267`).

**One frame (engine-driven, 1x).** Order of nodes is **INFERRED** from tree order (parent before children).

```
[physics step x k]  PlayerActor._physics_process(dt_phys)          PlayerActor.gd:247
   poll Input or touch_direction -> velocity -> + belt_drift -> _move() (grid AABB) -> _animate()  :249-296
[process]  Main._process(delta)                                     Main.gd:1221
   player.modal = modal_open() or state != PLAY                     :1230
   _apply_camera_zoom, push view/night to layers                    :1234-1268
   _update_ambience (audio.apply, work sounds), _update_deploy, _update_slide   :1270-1272
   hud_reveal, _update_missions, hint timers, _announce_unlocks(sim.take_unlocks())  :1273-1286
   message lifetimes, _update_hand_mining (sim.hand_mine)           :1287-1292
   sim.drop_from, sim.carry_at, autosave timer, camera shake (randf) :1307-1324
   match state:  PLAY -> _process_play(delta)                       :1327 / :1507
      waking? -> _update_wake; return                               :1510-1512
      sim.torch_lit, footsteps, sim.mark_explored, sim.walked       :1516-1522
      time_left -= delta  (only Mission.DONE and Zone.clock_runs)   :1531-1532
      sim.tick(delta)                                               :1533  -> Sim.gd:3183
         shown radius, cats, thaw, frozen drift, power; per machine: flash, meter,
         miner | belt | generator | splitter | tick_recipe; radius, income rate   Sim.gd:3184-3228
      _update_craft, nibbles, gacha, _collect_and_adopt, _update_warmth, kit search, miner unlock,
      room, sign, debris, thaw, torch, preview                      :1534-1548
      night warning, rest/rouse cats, _carried_home at time_left<=0, missions, quest log  :1554-1574
   OPENING/NIGHTFALL/DAYBREAK/GAMEOVER -> their own _process_*      :1328-1333
   player.visible, port view                                        :1346-1360
[process, children]  GroundLayer, WorldLayer, MachineLayer, CatPool, ColdFog, FxLayer, Audio, Music,
                     Atmosphere, TouchControls, HUD  (each its own _process)
```

## 3. Time and clocks (most important)

### 3.1 The picture in one paragraph

There is **no fixed-tick simulation**. Everything except the player's body advances in `Main._process(delta)` with the
engine's variable frame delta; the player's body advances in `_physics_process`. There is no accumulator and no
delta clamp anywhere in game code: grep for `minf(delta`, `MAX_DELTA`, `accumulat` in `motorio/scripts` returns six
comment lines and no code, and the only clamps applied to `delta` (grep `(clampf?|minf?|maxf?)\(\s*delta`) are three
presentation lerp weights, `Audio.gd:594`, `Main.gd:5103,5107`. The only acceleration is the debug key, which sets `Engine.time_scale` to
1/4/10 (`Defs.gd:1426`, `Main.gd:4417-4419`) — delta scaling, the opposite of exact-tick. Most periodic timers
**discard overflow** when they fire, so throughput already depends on frame rate at 1x.
The good news: there are **zero** `Timer` nodes, `create_timer`, `Tween`/`create_tween`, `AnimationPlayer`,
`AnimatedSprite2D`, and no shader `TIME` — so nothing is hidden inside the engine's own clocks, and the whole game
can be stepped by calling two functions with a chosen `dt`, which the repo's own harnesses already do
(`motorio/tools/agent/body.gd:37-49`).

### 3.2 Counts (grep over `motorio/scripts`, `motorio/assets/*.gdshader`)

| API | Call sites |
|---|---|
| `_process` | 12 (Main, HUD, MachineLayer, WorldLayer, GroundLayer, CatPool, ColdFog, FxLayer, Audio, Music, Atmosphere, TouchControls) |
| `_physics_process` | 1 (`PlayerActor.gd:247`) |
| functions taking a time `delta` | 25 in `Sim.gd`, 25 in `Main.gd` |
| `Engine.time_scale` writes | 2 (`Main.gd:258`, `Main.gd:4419`) |
| `Timer`, `create_timer`, `Tween`, `create_tween`, `AnimationPlayer`, `AnimatedSprite2D` | 0 |
| shader `TIME` | 0 (`atmosphere.gdshader` has uniforms only; fog shader is built in code, `ColdFog.gd:79-113`) |
| `Time.get_ticks_msec` | 7 (`HUD.gd:788,811,861,2204`; `TouchControls.gd:131,141,152`) |
| `Time.get_unix_time_from_system` / datetime; `get_ticks_usec`, `OS` clock | 1 / 1 (`Main.gd:4881`, `Main.gd:4982-4983`); 0 |
| `Engine.max_fps` | 0 in game; 3 capture tools set 60 (`tools/presentation_capture.gd:70`, `factory_capture.gd:28`, `world_visual_capture.gd:30`) |

### 3.3 Every time source and consumer

"Exact-tick Nx" below means the Studio target: N calls of `player._physics_process(dt)` + `main._process(dt)` per
rendered frame with a fixed `dt`. "time_scale" means today's debug key.

| # | Source / consumer | Evidence | Domain it should be | At exact-tick 10x/20x (and under today's `time_scale`) |
|---|---|---|---|---|
| 1 | Sim tick, variable delta from `_process` | `Main.gd:1533,5484,5515`; `Sim.gd:3183` | game | Exact if dt is fixed. Today dt = frame time, so results differ between 60/120/144 Hz displays. |
| 2 | Player body in `_physics_process` | `PlayerActor.gd:247-289` | game | Must be stepped by the same scheduler as #1. Under engine control the two interleave by frame rate. |
| 3 | `Engine.time_scale` debug speed 1/4/10 | `Defs.gd:1416-1426`; `Main.gd:4417-4423,3094,3221`; reset `Main.gd:258` | remove from game path (Studio clock replaces it) | **INFERRED:** scales both deltas (dt = 0.167 s at 10x/60 fps); process delta is capped at ~0.133 s unscaled (`AGENTS.md:359`), so effective speed drops below 10x under ~7.5 fps. Lives in release builds (no debug gate). |
| 4 | Day clock `time_left` | `Main.gd:87,1531-1532,1166-1170`; `Defs.gd:1911,2954-2955` | game | Linear; safe. Held while the opening missions are open and indoors (`Zone.clock_runs`). |
| 5 | Machine cycle timers that reset to 0 | recipe `Sim.gd:4301-4304`; miner `:4413-4417`; splitter `:4559-4584`; generator `:4615-4619`; hand mine `:3617-3620`; cat dig `:4213-4215` | game | Overflow discarded each cycle, at most one cycle per tick. Exact for a fixed dt; rate depends on dt (**INFERRED:** splitter 0.25 s period fires every 0.333 s at dt 0.167, 25% slower). |
| 6 | Belt transport | `Sim.gd:4504-4530`; speeds `Defs.gd:2820,2828-2840` | game | Item `t` clamps to 1.0 and one item leaves a cell per tick. Fine at dt 1/60 (tier-3 step 0.1 cell). **INFERRED:** under `time_scale` 10 a tier-3 belt moves at most 6 items per game-second against 8.8 nominal. |
| 7 | Timers that carry the remainder | cat eating `Sim.gd:4236-4240`; frozen-cat belt drift `:1321-1334` | game | Correct at any dt. Shows the repo knows both styles; #5 is the inconsistent one. |
| 8 | Cat movement, wander pauses, door/wake queues | `Sim.gd:3898-3932,3986-4003,3740-3757`; `Defs.gd:3028,3055` | game | Path-following with a per-tick distance budget; dt-safe. |
| 9 | Warmth, collapse grace/fall/blackout | `Main.gd:2761-2800,2830-2861`; `Defs.gd:2079,2950,2956,3199,3204-3206` | game | Linear drains; each phase needs at least one tick. Safe. |
| 10 | Thaw, torch burn, kit/debris search holds | `Sim.gd:2360-2371,2520-2521,1502,1802`; `Main.gd:2297,2438,2501,2517` | game | Safe; holds depend on `mine_held` being held across ticks. |
| 11 | Craft queue at the fire | `Main.gd:4106-4111,4167-4174` | game (logic lands when the timer ends, by design `:4184-4187`) | Safe. Not saved. |
| 12 | Opening cutscene, wake, deploy, slide, HUD reveal | `Main.gd:375-383,413-427,2331,2358,1273-1274`; `Defs.gd:116,2024,2029,2033` | game-gating presentation (they lock the player) | Run on game delta, so they shorten with speed. Acceptable; must be in the stepped path because they gate `player.locked`. |
| 13 | Night / daybreak / game-over sequences | `Main.gd:5479-5497,5514-5551,5346-5351`; `Defs.gd:3186-3189,2081` | game | `sim.tick` keeps running inside them (`:5484,5515`). Safe; each phase is time-bounded. |
| 14 | Room sleep fade gates `_finish_run()` | `Main.gd:2388-2406` | game (named like presentation) | Safe, but a day ends on a variable called `room_fade`. |
| 15 | Autosave every 30 s of **game** time; save at day end; `clear_save` on death | `Main.gd:1505,1315-1319,5574,5337` | wall-operational | At 20x: a full `ConfigFile` write every 1.5 s wall, inside the tick loop. Must be moved to wall time or disabled by the adapter. |
| 16 | Messages, `frozen_said`, `pickaxe_hint_until`, quest flash | `Main.gd:1278-1291,2044-2045,3528`; lives `Main.gd:114,119` | presentation (UX read time) | On game delta: a 4 s message lasts 0.2 s wall at 20x. `frozen_said` also throttles a log line and a sound, so the play log is speed-dependent. |
| 17 | Gacha reel spin 3 s | `Main.gd:1030-1038`; `Sim.gd:2633-2649` | game (pull lands when the timer ends) | Safe; unreachable in normal play (coins only from debug, `Main.gd:4461`). |
| 18 | Income-rate window, per-machine meters | `Sim.gd:3230-3254,3289-3298`; `Defs.gd:2857` | game-derived readout | Sampled per >=1 s of accumulated delta; values are dt-dependent floats. Compare with tolerance. |
| 19 | `shown_radius` easing, `machine.flash` | `Sim.gd:4251-4256,3195` | presentation stored inside Sim | Harmless; exclude from state hashes. |
| 20 | FxLayer pools and "flights" with an `arrive` callback | `FxLayer.gd:30-48,155-171`; callback `Main.gd:4245-4255` | presentation | Own `_process`, so under exact-tick it runs at wall speed while the game runs Nx: the hotbar slot reveal and its `_notify` log line land at a wall-time moment. Log timestamps then differ by speed. |
| 21 | Layer pulses and repaint throttles | `MachineLayer.gd:351-359`, `WorldLayer.gd:14-19`, `CatPool.gd:24-25`, `HUD.gd:82-98` | presentation | Cat sprite frame = `pulse * 10 fps + phase` (`MachineLayer.gd:1083-1084`). Wall speed under exact-tick; fine. |
| 22 | Player animation | `PlayerActor.gd:332-333,404-411` | presentation, but lives in the physics callback | Stride is distance-based (good). Main reads `step_frame`/`mine_frame` for sounds only (`Main.gd:1824-1833,1848-1853`). |
| 23 | HUD wall-clock pulses | `HUD.gd:788,811,861,2204` | presentation (wall) | Not game state, but screenshots at the same tick differ run to run. Needs a clock hook for pixel-stable evidence. |
| 24 | Touch synthetic-mouse guard, 750 ms wall | `TouchControls.gd:22,131,141,152` | wall-operational input hygiene | Unaffected by speed. Irrelevant if commands bypass raw events. |
| 25 | Audio manager clock, gap/cap rules, voice ends | `Audio.gd:288,366-370,435,441`; schedulers `:693-704,716-737,748-760,490-504` | presentation, driven partly by game delta | Gust/breath/chill/tap waits decrement by the **game** delta passed to `apply`/`work` (`Main.gd:1403,1420`), while the gap clock uses the node's own delta. Under exact-tick: N times the attempts per wall second, limited by gap/cap rules. Under `time_scale`: the gap clock also runs 10x, so sounds stack and voices are treated as ended early (**INFERRED**). |
| 26 | Music sequencer | `Music.gd:146-166` | presentation | Own `_process`. Under `time_scale` the score plays 10x tempo (**INFERRED**); under exact-tick it stays at wall tempo. |
| 27 | Camera zoom easing, engine camera smoothing | `Main.gd:5095-5113`; `Main.tscn:61-63` | presentation | Frame-rate-dependent lerp; the view rect feeds only culling and layers (`Main.gd:1235-1247`), not rules. |
| 28 | Save card timestamp | `Main.gd:4881,4979-4985` | wall-operational | Metadata only; makes save files non-byte-identical. |
| 29 | `restart_armed` 4 s double-press window | `HUD.gd:88`; `Main.gd:5227-5232` | wall-operational UI | "New game from settings" legality depends on a HUD wall timer. |
| 30 | Research timers | — | — | **Not present.** `AGENTS.md:80` describes a research lab with 10/20/30-minute timers; grep finds no `research`/`연구소` in `motorio/scripts`. That bullet describes an older build. |

### 3.4 Consequences

1. **Exact-tick is feasible with almost no game change**, because nothing is on an engine timer. The scheduler must
   own both callbacks (disable `Main` processing, then call `player._physics_process(dt)` and `main._process(dt)`),
   exactly as `tools/agent_playtest.gd:42` + `tools/agent/body.gd:43-45` do.
2. **`dt` must be pinned as part of the contract.** Because of #5/#6, 1/60 and 1/30 produce different production
   numbers. The repo already uses three: 1/60 (56 occurrences in tests), 1/30 (41 occurrences; agent harness
   `body.gd:16`), and 0.05 (`tests/helpers/factory.gd:49`). 1/60 matches the engine's physics default.
3. **`Engine.time_scale` must stay at 1.0 under Studio.** It is not exact, it changes collision granularity (§4),
   and it speeds up music and audio bookkeeping.
4. Children with their own `_process` (FX, audio, music, HUD, layers) keep running at wall rate when only `Main`
   is stepped manually — which is the right split for a fast run — but FX flight callbacks (#20) and message
   lifetimes (#16) make the **play log and HUD timing** speed-dependent. State comparison across speeds must
   exclude them or route them through a presentation clock.
5. Per-tick cost of `Main._process` includes presentation pushes, prompt/preview evaluation and audio decisions
   (`Main.gd:1235-1272,1523-1524,1548`). 20 ticks per frame repeats all of it; cost is unmeasured here.

## 4. Physics and movement

- **No engine physics.** grep for `CharacterBody2D|RigidBody2D|Area2D|StaticBody2D|CollisionShape|move_and_slide|PhysicsServer|collision_layer`
  in `motorio/scripts` and `motorio/scenes` returns nothing. The "Solid / Machine / TransportFloor / Fixed" groups
  and collision layers of `AGENTS.md:54-57` do not exist in this code; walkability is one attribute lookup
  (`Sim.gd:1625,1696`).
- **Player.** Velocity with `ACCEL`/`FRICTION` via `move_toward` (`PlayerActor.gd:11-14,266-270`); cold and carry
  multipliers (`:264-265`); belt drift added to velocity (`:284-287`; `Sim.gd:3024-3028`). Collision is an
  axis-separated test of the **destination** box only (`PlayerActor.gd:300-314`), 18 px box against 16 px cells
  (`Defs.gd:1413`, `PlayerActor.gd:322-330`). A rejected axis loses its whole step (`step.x = 0`), not a clipped one.
  If she already overlaps a structure, collision is suspended (`:304-306`).
  - Max speed 84 x 1.7 = 142.8 px/s, +33.6 px/s on a belt (`PlayerActor.gd:11-12`; `Defs.gd:2814-2820`).
    At dt 1/60 a step is 2.4–2.9 px: no tunneling.
  - **INFERRED (arithmetic):** the thinnest blockers are 2 cells = 32 px (2x2 machines, props, `Defs.gd:1711,2996`),
    so a tunnel needs a step >= 50 px: dt >= 0.28 s. Under `time_scale` 10 (dt 0.167) no tunnel, but she stops up to
    ~29 px short of a wall, about the whole reach depth (`Grid.probe`, 2 cells, `Grid.gd:178`). Under `time_scale` 20
    a sprint along a belt (58.8 px/step) clears a 2-cell machine. With exact-tick at dt 1/60 neither happens.
  - Other writers of `player.position`, all in `_process`: bed walk (`Main.gd:2396`), slide (`Main.gd:2358`),
    daybreak lerp (`Main.gd:5547`), teleports on sleep/nightfall/load (`Main.gd:5453,5476,5029`).
- **Cats.** A* on `AStarGrid2D`, 193x193 cells around the base, rebuilt when `_grid_dirty`
  (`Sim.gd:291-293,3839-3883`); diagonals only without obstacles (`:3855`). Start and goal cells are opened per
  query (`:3819-3826`). An empty route means a straight line through walls by design (`:3798-3801,3826-3827`).
  Movement spends a per-tick distance budget along the route (`:3913-3926`). Not dt-sensitive for tunneling.
- **Belts / splitters / ports.** Pure data: items are `{type, t}` on a belt cell (`Sim.gd:110-111,4504-4530`);
  hand-off goes through `_push_into` → `_accept_into` with port checks (`Sim.gd:4628-4636,2889`); splitter
  alternates with `next_out` (`:4569-4583`). Machines tick in dictionary insertion order (`Sim.gd:3193`), which is
  stable and is preserved by save/load (`Sim.gd:396,547-566`).
- **Frozen cats on belts** slide by sub-cell offset and carry the remainder across cells (`Sim.gd:1298-1336`).

**Determinism assessment**

| Scope | Level | Why |
|---|---|---|
| `Sim.tick` alone, fixed dt, same seed and commands, same build/platform | **exact** | No engine physics; seeded private RNG streams (§5); insertion-ordered dictionaries; no wall clock in Sim. |
| Main + Player stepped by a harness at fixed dt | **exact** in principle | Same reasons; depends on excluding I/O (§8) and on injecting movement through `touch_direction`. Not proven by an existing test. |
| Same run at a different dt (1/60 vs 1/30) | **tolerance-limited** | Overflow-dropping timers (§3 #5), belt clamp (#6), all-or-nothing collision step. |
| Engine-driven play (variable delta, two callbacks) | **tolerance-limited** | Frame rate decides tick count and physics/process interleaving. |
| `Engine.time_scale` 10x | **tolerance-limited, degraded** | dt 0.167 s: slower splitters, coarse collision. |
| `Engine.time_scale` 20x | **unsupported** | Tunneling becomes possible; audio/music bookkeeping breaks. |
| Native headless vs Web (wasm) with the same seed | **INFERRED: tolerance-limited** | World generation rounds `sin/cos` results to cells (`Sim.gd:1029-1030,1036-1038`); a last-bit libm difference can move a seam. Unverified. |

## 5. RNG

| Source | Seeded from | Used for | Saved? | Evidence |
|---|---|---|---|---|
| Global `randomize()` then `randi()` | OS entropy | the run seed, when none is given | seed is saved | `Main.gd:252,439-440,4887` |
| `_start_run(seed)` / `sim.setup(seed)` | caller | deterministic world | — | `Main.gd:439`, `Sim.gd:624` |
| Local `RandomNumberGenerator` per generator | `seed`, `seed+5501`, `seed+7717`, `seed+5501` | ore, shards, frozen cats, debris placement | regenerated on load | `Sim.gd:887-888,1056-1057,1079-1080,1455-1456` |
| `debris_rng` | `seed ^ 0xC2B2AE35` | wreck loot rolls | **state not saved** | `Sim.gd:692,1555-1560,1751` |
| `gacha_rng` | `seed ^ 0x9E3779B9` | rarity rolls | **state not saved** | `Sim.gd:273,708,2644` |
| `wander_rng` | `seed ^ 0x85EBCA6B` | cat stroll goals, pauses, wake order | **state not saved** | `Sim.gd:277,709,1396,1409-1410,3994-4028,4142` |
| Global `randf`/`randf_range` | unseeded | camera shake, nibble interval, thaw steam, FX sparks, machine jitter | presentation only | `Main.gd:1322,1675,2532`; `FxLayer.gd:81-83,105`; `MachineLayer.gd:810` |
| `Audio._rng` | default-constructed | takes, pitch, gust/breath/chill waits | presentation only | `Audio.gd:325-328,456-466,698-704` |
| Derived, no generator | cell coordinates; crew size | tile variants; cat animation phase (`cats.size() * phi`) | derived | `Defs.gd:1957`; `Sim.gd:2611-2612` |

Design is good: simulation streams are private and separate from presentation, with the reasons written down
(`Sim.gd:269-277`, `Audio.gd:325-327`). The gap is that **loading a save re-seeds the three live streams from the
run seed** (`Main.gd:5012-5013` → `Sim.gd:692,708-709`), so a restored run replays wander/gacha/debris rolls from the
start. Fine for a save; wrong for snapshot/replay. `RandomNumberGenerator.state` would close it.

## 6. Input

- **InputMap** (`motorio/project.godot:26-85`): `move_left/right/up/down` (A/D/W/S + arrows), `sprint` (Shift, Ctrl — physical keycodes 4194325 and 4194326, `:42-45`),
  `build` (Z, Enter), `demolish` (X), `rotate` (R), `mine` (C, Space — opens the meter), `recipe` (F),
  `debug_speed` (F2), `debug_unlock` (F3), `debug_scenario` (F4), `pause` (Esc), `restart` (Backspace — physical keycode 4194308, `:82-85`; Enter is 4194309 and belongs to `build`).
  `pause` and `restart` are defined but referenced by no script (grep).
- **Polling path (movement only):** `Input.get_action_strength` x4 and `Input.is_action_pressed("sprint")` inside
  `_physics_process` (`PlayerActor.gd:251-252,261`). `touch_direction`/`touch_sprint` override them
  (`PlayerActor.gd:145-146,256-257`) — the one scripted seam, used by every harness.
- **Event path:** `Main._unhandled_input` (`Main.gd:2907-3230`). Actions are tested on the event (`:3200-3203`);
  most other keys are raw `KEY_*` literals (65 lines of `Main.gd` contain `KEY_`: 56 are branch lines — `match` arms or
  `if`/`elif` conditions — 7 are value expressions, one is the `Defs.KEY_PROMPTS` table and one a comment): B build list, G gacha, M map, L log, Q quests,
  1–3 tools, `-`/`=` zoom, Esc, F1/F5–F12, backtick. A Studio command map cannot be derived from the InputMap alone.
- **Modal gating:** `modal_open()` is the single predicate (`Main.gd:1217-1219`); Main pushes
  `player.modal = modal_open() or state != PLAY` once per frame (`Main.gd:1230`); the player asks `takes_input()`
  (`PlayerActor.gd:244-245`). Each open window owns the keyboard in a fixed order (`Main.gd:3008-3061`).
- **Hold semantics:** Z acts on **release** (`Main.gd:2948-2956,3207-3220`); `mine_held` follows both edges
  (`:2912-2915`); a hold that did work sets `mine_swung` so the release does not also tap (`Main.gd:1847`).
  Mining, thawing, kit and wreck searching are holds advanced per frame (`Main.gd:1835,2517,2297,2438`).
- **Touch:** `TouchControls._input` handles `InputEventScreenTouch/Drag`, shows the pad on touch and hides it on any
  key (`TouchControls.gd:128-152`); joystick snaps to 8 directions (`:207-212`); buttons call
  `touch_primary(pressed)`, `touch_secondary()`, `touch_meter()` (`:214-226`; `Main.gd:3469,3489,3513`).
  HUD hit-testing uses rects the HUD publishes (20 `*_rect(s)` vars, `HUD.gd:41-75,464-467,1439`) via
  `touch_hud(position)` (`Main.gd:3248`).
- **Existing scripted-input harness (usable for legal-input automation):**
  - `tools/agent/body.gd` — verbs that return `OK/FAILED/BLOCKED/TIMEOUT/INVALID` (`:10-14`): `run`, `move_to`,
    `move_near`, `interact`, `hold_interact`, `mine`, `pick_up`, `put_down`, `open_base`, `craft`, `feed_fire`,
    `place_machine`, `place_carried`, `select_recipe`, `insert_by_hand`, `fuel_generator`, `take_output`,
    `turn_machine`, `equip_tool`, `light_torch` (`:37-443`). It walks with `touch_direction` and never sets position
    (`:127-128`), but it is semantic, not raw input: it sets `player.facing` (`:99,123-125`), `tool_index` (`:434`),
    `selected_index` (`:283`) and calls `sim.build` directly after checking the same gates (`:288-301`).
  - `tools/agent/nav.gd` (body-width A*), `observe.gd` (QA vs fog-limited PLAYER knowledge, `:1-23`),
    `mind.gd` (goal planner to `first_iron`), `telemetry.gd` (milestones, waits, stuck events, JSON record);
    drivers `tools/golden_path_run.gd` (no-debug run per seed, `:1-15`) and `tools/agent_playtest.gd` (one seed → JSON + log).

## 7. Events, observability, debug

- **Signals:** 12 on `Sim` (`Sim.gd:9-27`), 14 emit sites. Main connects 8 (`Main.gd:260-267`); `machine_built`,
  `machine_removed`, `machine_rotated`, `cat_adopted` are emitted with no listener in game scripts. No event bus.
- **Unlock queue** drained each frame (`Main.gd:1286`; `Sim.gd:3063-3073`). **Play log:** `note_log` via `_notify`,
  newest first, capped at 240, with day and clock text, in memory only (`Main.gd:218,842-855,4852-4869`).
- **Stdout:** one `print` in game scripts (save migration, `Main.gd:5050`). No telemetry, no `JavaScriptBridge`,
  no browser bridge (grep: none).
- **Debug keys — all live in the release Web build, no `OS.is_debug_build` gate (grep: none):** F1 base window,
  F2 speed, F3 unlock all, F4 standard scenario, F5 crowd, F6 belt loop, F7 frozen cat ahead, F8 spill,
  F9 force touch pad, F10 debris, F11 enter room, F12 village, backtick factory overlay
  (`Main.gd:3107-3166`; functions `Main.gd:4412-4738`).
- **Overlay / inspection:** factory debug overlay (`MachineLayer.gd:234,304-312`) fed by `Sim.machine_debug`
  (`Sim.gd:851-865`); `Sim.ore_errors` (`:872`); per-machine meter API (`Sim.gd:3309-3418`).
- **State dump tools:** `tools/dump_balance.gd` (Defs → `web/lib/generated/balance.json`), `tools/trace_scenario.gd`
  (cat states / miner stalls every 30 s — **stale:** it reads `main.State.RESULT` and the retired crystal item,
  `tools/trace_scenario.gd:36,44`, while the enum has no `RESULT`, `Main.gd:10`), `tools/audio_scene_report.gd`.
- **Capture tools (need a display, Xvfb works):** `hud_capture.gd`, `presentation_capture.gd`, `grid_capture.gd`,
  `factory_capture.gd`, `world_visual_capture.gd`; all save `root.get_texture().get_image()` after
  `RenderingServer.frame_post_draw` (`tools/hud_capture.gd:122-124`, `tools/factory_capture.gd:36-37`).

## 8. Save and settings

- **Files:** autosave `user://motorio_save.cfg`, slots `user://motorio_save_<n>.cfg` (31 slots including autosave),
  settings `user://motorio_settings.cfg`, backups `<slot>_v<schema>.bak.cfg`
  (`Main.gd:1446,1453,1503-1504,1484-1485,5070`). Format: `ConfigFile` with `schema`, `card`, `state`
  (`Main.gd:4875-4915`).
- **Schema:** `SAVE_SCHEMA := 13` (`Main.gd:1476`). 11 and 12 are migrated by `SaveMigration`
  (`SaveMigration.gd:30-37,45,90,189`); anything else is refused and a new game starts (`Main.gd:5000-5002`).
  Old files are copied aside before any write and never cleared (`Main.gd:1490-1501,5054-5058`).
- **Cadence:** every 30 s of game time in PLAY (`Main.gd:1505,1315-1319`), at day end (`Main.gd:5574`), manual.
- **Atomicity:** a direct `config.save(path)`; no temp file + rename, no checksum (`Main.gd:4915`).
- **Saved:** seed, day, `time_left`, day-start figures, player x/y/warmth, mission/quest progress
  (`Main.gd:4886-4912`); from Sim: machines (type, dir, progress, belt items, buffer, outbox, recipe, tier,
  splitter turn, ore node), cats (pos, state, assignment, hunger, eat timer, rarity), stock, ground piles, drops,
  debris, frozen cats, explored chunks, unlocks, base/shelter/food cells, torches (`Sim.gd:394-485`).
- **Not saved (verified by reading `to_save`):**
  - ore — regenerated from the seed, so a generator change moves the ground under a save
    (`Main.gd:1454-1463,5012-5013`; `AGENTS.md:419`);
  - RNG stream states (§5);
  - per cat: `carrying`, `haul_target`, `path`, `wander_timer`, `dig`, `heading`, `entering`, `waking`
    (`Sim.gd:416-423` vs fields `:34-80`). **INFERRED consequence:** a cat saved mid-haul reloads in
    `CAT_HAUL_TO_BASE` with `carrying = -1` and delivers nothing (`Sim.gd:4063-4064`) — the item is lost;
  - per machine: `operated`, `stalled`, `flash`, splitter `source`, meters;
  - hold progress (`hand_progress`, `thaw_progress`, `debris_progress`, `kit_progress`), `frozen_offset`,
    `carried_cat`, `indoors` (a run saved indoors reloads at the doorstep, `Main.gd:5028-5032`);
  - Main: screen state and night phase/timer, `collapse_timer`, `blackout`, craft in progress
    (`Main.gd:4103-4107`), tool slot, build direction/selection, room flags, night flags, gacha spin,
    messages and the play log; player velocity and facing.
  A save is a **checkpoint of durable facts**, not a snapshot.
- **Settings:** only `ui_scale` and `game_scale` (`Main.gd:5115-5119`); written by every setter, including the
  zoom keys and wheel (`Main.gd:5072-5092,4399-4409`). No audio settings.
- **Web persistence:** plain `user://` writes; no explicit sync call in game code. **INFERRED:** persisted by
  Godot's IndexedDB-backed user filesystem.
- **Isolation hazards:**
  1. `Main._ready` always reads the real `user://`: `load_settings()`, then `load_game()` (`Main.gd:279-281`).
  2. `clear_save()` deletes all 31 slots (`Main.gd:5053-5058`) and is called by 100 of 163 tests, by
     nine tool scripts (among them `agent_playtest.gd:43`, `golden_path_run.gd:44`), and **by the game itself**: on a
     new run from the title (`Main.gd:367`), on a confirmed restart from Settings (`Main.gd:5233`) and on freezing to
     death (`Main.gd:5337`). Running the suite or an autonomous run on a developer machine wipes that machine's saves.
  3. Six tests and the zoom path write settings; one left the scale at minimum for later tests and for the real
     user file (`AGENTS.md:405`). `hud_capture.gd` backs up and restores the file itself (`tools/hud_capture.gd:25,59-60,244`).
  4. All tests share one `user://`, so two suites cannot run concurrently (`AGENTS.md:414`). The repo's workaround
     is a worktree with a changed `config/name`. A per-session `XDG_DATA_HOME` would do the same without touching
     the project (**INFERRED**, Linux).

## 9. Assets, animation, audio pipeline

- **Inventory** (`motorio/assets`, 8.0 MB): 66 PNG, 8 WebP, 60 WAV, 2 OTF, 1 shader; folders `characters` (17),
  `cutscene` (7), `objects` (27), `portraits` (4), `room` (8), `sfx` (61), `tiles` (10).
- **Character sheets:** uniform 128 px cells, 8 frames, foot anchor (64,104), drawn at scale 0.5
  (`PlayerActor.gd:26-38,76-77`). Grim: idle S; walk/run S, E, N; mine S, W, N. West is the east sheet mirrored
  (`PlayerActor.gd:44-72`). Cats: idle S, walk S/E/N, work S, eat S, 4-stage freeze. Facing is 8-way for art,
  4-way for interaction (`Defs.gd:3381-3407`; `tools/sprite/spec.json` `directions`, `mirrored_from_east`).
- **Sprite pipeline:** `tools/sprite/spec.json` is the single contract (cells, directions, animations, subjects,
  palette (`palette_max` 32, while the `palette` list holds 35 entries, `tools/sprite/spec.json:196,205`), validation tolerances). `pipeline.py` runs clip → frames → loop find → normalise → validate →
  publish (`tools/sprite/pipeline.py:1-16`); frame extraction needs a Chromium with H.264
  (`AGENTS.md` "영상에서 프레임 뽑기"). Generation reads `ATLAS_API_KEY` from the environment
  (`tools/sprite/generate.py:4,301`). Python tools import PIL (`pipeline.py:27`).
- **Provenance:** generated building art keeps a JSON sidecar with timestamp, model and prompt
  (`tools/art/raw/assembler.png.json`; 8 such files). Sprite candidates are published to
  `web/public/sprite-candidates/` with content hashes (`AGENTS.md` deploy section). `design/` and
  `design/reference/` carry `.gdignore`, so report captures do not ship in the pack.
- **Import settings:** character sheets and cats are drawn `LINEAR_WITH_MIPMAPS` (`PlayerActor.gd:212`) and need
  mipmaps in `.import`; tiles stay nearest; `test_filter`/`test_sheets` guard this (`TESTS.md:125,230`).
- **Fonts:** Noto Sans/Serif CJK subset to the characters found in source by `tools/build_font.cjs` (19 MB → ~90 KB when first cut, `AGENTS.md:563`; at this commit `assets/ui-font.otf` is 161,120 B and the display face `assets/ui-display.otf` 330,556 B);
  `tests/test_font.gd` fails on a missing glyph (`scripts/UIFont.gd:4-15`). MSDF on (`assets/ui-font.otf.import:19-21`).
  The source `.ttc` files sit in `tools/` (219 MB in total, excluded from export, no `.gdignore`, so the editor imports them).
- **Audio:** 60 WAVs, all imported QOA (`compress/mode=2`): 37 synthesised by `tools/build_sfx.py`, 23 in `sfx/cc0/`
  processed from CC0 packs, recorded in `assets/sfx/LICENSES.md:1-11`. `Audio.gd` owns a sound bank with takes,
  per-sound bus (`BUS_OF`, `:129`), 10 flat + 16 positional voices (`:187-188`), distance fade 6–22 tiles
  (`:180-182`), per-sound gap/cap rules (`:434-451`), looping beds, bus mixes per zone (`:261-267`), and
  `apply()` called once per frame as the single decision point (`:640`). Music is a note sequencer over one sample
  (`Music.gd:25-34,146`). Observable counters for tests: `started`, `take_log`, `gusts`, `chill_log`, `strikes`
  (`Audio.gd:314-325`; `Music.gd:102`). QA: `tools/audio_audit.py`.

## 10. Tests

- **Framework:** none. Every test is a standalone `extends SceneTree` script (163 of 163) with a hand-rolled
  `_assert`, a failure count, and `quit(failures)` (`tests/test_crash.gd:15-33`). 104 instantiate `Main.tscn`;
  36 use a bare `Sim.new()`.
- **Run commands (documented, `motorio/TESTS.md:8-28`):**
  `cd motorio; for t in tests/test_*.gd; do godot --headless --path . --script res://$t; done`; single:
  `godot --headless --path . --script res://tests/test_touch.gd`. Pass/fail is read from stdout: `PASS`/`FAIL`
  **and** zero `SCRIPT ERROR` lines — the exit code is not trusted (`TESTS.md:13-32`).
- **Categories (rows in `TESTS.md`):** rules and progression 37; time and state 31; Grid v2 32; ore identity 7;
  ports/hand/rotation/splitter/zoom 28; screen and input 25. All 163 scripts are named in the file.
- **Time stepping in tests:** manual, synchronous. `_tick` = `player._physics_process(step)` then
  `main._process(step)` (`tests/test_crash.gd:101-103`); some call `_process_play` directly
  (`tests/test_golden_opening.gd:53-58`). Only 9 tests disable Main's engine processing (`main.process_mode = PROCESS_MODE_DISABLED`), and a tenth turns off the player's physics callback alone (`tests/test_frozen.gd:275`); the rest rely on not yielding
  frames while ticking (double-tick lesson, `AGENTS.md:531`).
- **Helpers:** `tests/helpers/factory.gd` (prepared bare Sim, `put`, `run`, `power`), `ore_post.gd`, `cold_ear.gd`;
  fixtures `save_v11.cfg`, `save_v12.cfg`. **Golden tests:** 6 `test_golden_*` (opening, copper, growth, iron, night,
  power) are contracts over milestones, not recorded-state comparisons.
- **Seeds:** 60 test files call `sim.setup(...)` directly and 16 pass a seed to `_start_run`; several sweep 40–600
  seeds (`TESTS.md:108,117,152,182`; `AGENTS.md:408`).
- **Agent harness tests:** 3 `test_agent_*` drive `tools/agent/body.gd`. `agent_playtest.gd:9-12` cites a batch
  wrapper `tools/agent_playtest.sh` and a guard test that greps the harness for debug calls; neither file exists in
  the checkout (`ls`, grep).
- **Browser checks (manual, named):** `real test`, `play test`, `mobile test`, `deep test`, `night test`,
  `zone test`, `perf test`, `deploy test` (`TESTS.md:253-325`). Recipes are prose; no browser test script is committed
  under `motorio/`. Readiness = canvas shows two or more colours (`TESTS.md:351`). **CI:** none for Motorio —
  `.github/workflows/` has `momonium.yml`, `popcorn-glory.yml`, `windup.yml` only.
- **Known flaky / hazard patterns:** unseeded `_start_run()` worlds (`AGENTS.md:408`); a run that walks far freezes
  and is carried home, changing everything after (`AGENTS.md:417`); PASS printed beside a SCRIPT ERROR
  (`AGENTS.md:414`); settings left behind (`AGENTS.md:405`); shared `user://`; headless ObjectDB leak warnings in
  74 of 126 files at the Factory Pass baseline (`design/FACTORY_INTERACTION_PASS_01.md:250`).

**Reusable by Studio as-is**

| Piece | Why |
|---|---|
| `tools/agent/body.gd`, `nav.gd`, `observe.gd` | Already a verdict-returning legal-action layer with a fixed-step clock; the natural basis of the command adapter. |
| `tools/agent/telemetry.gd`, `mind.gd`, `agent_playtest.gd`, `golden_path_run.gd` | Autonomous legal play with milestones and a JSON record, per seed. |
| `tests/helpers/factory.gd` | Minimal Sim fixture builder for scenario tests. |
| The 36 bare-Sim tests | Pure headless, no `user://`, cheapest regression gate. |
| The five capture tools | Scene lists for evidence; they already wait on `frame_post_draw`. |
| `tools/dump_balance.gd`, `audio_audit.py`, `audio_scene_report.gd` | Data and audio gates that need no player. |
| `TESTS.md` summary loop | The correct pass criterion (PASS and no SCRIPT ERROR). |
| Debug scenario builders (`debug_scenario`, `debug_spill`, `debug_belt_loop`, `debug_crowd`, `debug_rescue`) | Deterministic fixtures callable as functions (`Main.gd:4483-4720`); to be labelled non-legal. |

## 11. Build, export, deploy

- `./deploy-web.sh motorio` exports the `Web` preset to `docs/motorio/` (`deploy-web.sh:22-41`), then renames the
  engine and pack by content hash, moves the engine to the shared `docs/engine/` (`:49-71`), rewrites the page
  (`:80-86`), and generates `runner-v2.html` by `sed` insertion: pack resolution Pages → raw.githubusercontent →
  `version.json` → built-in pack, a loading-phase label, and `history.replaceState` back to the game directory
  (`:106-167`). It keeps two builds (`:174-178`) and writes `index.html` + `version.json` from root templates (`:180-192`).
  Published now: `docs/motorio/version.json` → `game-870a62381d40.pck`, 3,756,972 bytes.
- The export carries the debug keys; `script_export_mode=2` (`export_presets.cfg:19`; compressed tokens — **INFERRED** meaning).
- **Version rule:** bump the patch in `motorio/project.godot` before each push; minor/major only on request
  (`AGENTS.md:32-33`). Release notes go in `web/components/content/MotorioReleases.jsx` (has `1.0.45`), finished
  items leave `MotorioTodo.jsx` (`AGENTS.md:34`). Balance JSON must be regenerated in the same commit (`AGENTS.md:566`).
- Site and self-hosting (`web/`, `deploy/`) are separate from the game build; any loader/runner change requires a
  real-browser check, not a static one (`AGENTS.md` deploy and work rules).

## 12. Performance

- **No committed budget or measurement for Motorio.** `perf test` is a manual procedure: measure three or more times and
  take the median, because one build varied 5.1–7.8 fps under software rendering (`TESTS.md:324`; `AGENTS.md:500`).
- **Redraw pattern:** everything is immediate-mode `_draw`. Throttles: HUD and MachineLayer 30 Hz
  (`HUD.gd:94-98`; `MachineLayer.gd:355-359`), WorldLayer 24 Hz (`WorldLayer.gd:16-19`); GroundLayer and its tile
  layer every frame (`GroundLayer.gd:76-79`); PlayerActor every physics tick (`PlayerActor.gd:293-296`);
  TouchControls every frame while visible (`TouchControls.gd:124-126`); FxLayer only while effects live (`FxLayer.gd:36-38`).
  Lines calling a `draw_*` primitive (not counting `draw_set_transform`): HUD 127, MachineLayer 112, Icons 66. Layers cull to the camera rect pushed by Main (`Main.gd:1235-1248`).
- **Per-tick simulation cost drivers:** all machines (`Sim.gd:3193`), `_recount_power` (`:3188`), `_assign_haulers`
  over ground piles x cats (`:3943`), A* queries on goal change (`:3899-3901`), full A* grid rebuild (37,249 cells)
  whenever a structure changes (`:3839-3856`). FX pool capped at 96 (`FxLayer.gd:7`).
- **Download:** pack 3.76 MB; engine ~10 MB gzip, shared across games (`AGENTS.md` lessons on fonts and the engine).
  **For 20x:** 20 x (`Main._process` + `Sim.tick`) per frame is unmeasured. Software-rendered headless Chromium on
  this machine is already single-digit fps, so browser 20x needs measuring before it is advertised.

## 13. Known defects, limitations, open questions

- **Documentation drift.** Parts of `AGENTS.md:52-96` describe mechanics absent from this code — collision-layer
  block traits, box generator, smelter, fishing, research lab (`:54-57,60-61,79-80`; grep: 0 files) — beside bullets
  that are current (room, Zone, village). `design/CURRENT_STATE.md:3` is dated 0.20.63; it still says a 180 s day
  (`:109,131`) against 2,160 s in code (`Defs.gd:1911`). `TESTS.md:260,311` describe crystal seams and a summary
  card that no longer exist (`Main.gd:5569-5572`).
- **Stale or missing tooling:** `tools/trace_scenario.gd:44` references the removed `State.RESULT`;
  `tools/agent_playtest.sh` and the harness guard test are cited but absent (`tools/agent_playtest.gd:9-12`).
- **Save round-trip is lossy** for cats mid-haul and RNG streams (§8, §5); **game over wipes every slot**
  (`Main.gd:5337`), a design choice and an automation hazard; **debug keys ship to players** (§7).
- **Gacha is unreachable in normal play** and disabled by a static flag (`Defs.gd:1487-1494`; `Main.gd:4458-4461`);
  its fate is an open `[질문]` (`design/CURRENT_STATE.md:100,162`).
- **Open `[질문]` items (must not be implemented without the owner):** time allowed outside the warm radius and
  whether cat hauling is also frozen out (`design/EARLY_GAME.md:147,158`); progression levels 6–7
  (`design/PROGRESSION.md:20-21,174,182`); post-game (`design/WORLD_AND_STORY.md:222`); four opening questions
  (`design/OPENING.md:108`).
- **Known issues listed by the last pass** (`design/FACTORY_INTERACTION_PASS_01.md:242-250`): old saves whose
  splitters or recipe machines were fed from a face that is no longer an input now stall; Ctrl-zoom verified in
  Chromium only; overlay text overlaps; noisy `!` marks on full belt lines; ObjectDB leak warnings.
- **Tech debt named by the repo:** `Main.gd` and `Sim.gd` keep growing (`design/FACTORY_INTERACTION_PASS_01.md:254-258`).
- **GitHub:** no open issue is about a Motorio defect. Motorio appears as the Studio pilot, #225 (Step 29: physics profile,
  fixed dt, 1/10/20x matrix, old saves), whose body says "Dependencies: 28 (lessons incorporated),19-26" — step numbers,
  i.e. #224 and #215–#222. It does not name #204 (clock), #205 (fixed tick), #208 (snapshot) or #209 (replay). Closed #167 was an earlier Motorio architecture audit for quadrillion-corn.

## 14. Studio adoption assessment

### 14.1 Capability classification

| Capability | Class | Note |
|---|---|---|
| Fixed-tick scheduler that owns `_process`/`_physics_process` stepping, 1x/10x/20x | common | Game needs only "step(dt)" from the adapter. |
| Time-domain registry (game / presentation / wall) and its lint | common | Motorio's mapping is §3.3. |
| `step(dt)` = `player._physics_process(dt)` + `main._process(dt)`, processing disabled on `Main` | adapter-specific | Already the harness pattern (`tools/agent/body.gd:43-45`). |
| Command registry, schema, verdict vocabulary (`OK/FAILED/BLOCKED/TIMEOUT/INVALID`) | common | Vocabulary can be lifted from `body.gd:10-14`. |
| Motorio verbs (move_to, interact, hold, mine, craft, feed_fire, place_machine, rotate, insert/take, equip, sleep…) | adapter-specific | Thin wrapper over `tools/agent/body.gd` and Main entry points. |
| Body-width path planning (`nav.gd`), reach rules (`Grid.probe`, `target_cell`) | game-specific | Encodes this game's body and grid. |
| State inspection schema, hashing with exclusion lists (common); Motorio extractor over Sim + Main + Player (adapter-specific) | both | Start from `Sim.to_save` + `machine_debug` + telemetry `factory_state`. |
| Event stream subscription | common | Adapter maps the 12 Sim signals and `note_log`. |
| Snapshot/restore container, RNG state capture | common | Adapter supplies the Motorio serializer (superset of the save); save schema, migration and slot cards stay game-specific. |
| `user://` sandbox per session | common | Mandatory before any run (§8). |
| Capture / evidence (frame-post-draw screenshot, viewport sizes, scene lists) | common | Scene builders are adapter-specific. |
| Deterministic presentation clock for pixel-stable captures | common + small game hook | HUD uses `Time.get_ticks_msec` (4 sites). |
| Seed sweep runner, PASS/SCRIPT-ERROR log gate | common | Balance dump, audio audit and scene report become adapter-specific wrappers over the existing tools. |
| Fixture builders from debug scenarios | adapter-specific | Labelled non-legal. |
| Zone rules, ports, grid, cats, cold, day/night | game-specific | |
| Transactional editing of `Defs.gd` const tables | defer | Tables are code; needs a data-file decision first. |
| Sprite/animation authoring integration (spec.json, anchors) | defer | Pipeline is Python/PIL + paid generation, outside the runtime. |
| Browser-side control bridge for the Web export; `mind.gd` planner as a shared QA brain | defer | No bridge exists and headless native covers the first gates; the planner's goals are Motorio-specific. |

### 14.2 Top 10 obstacles and the least intrusive way round each

Tags: (a) exact-tick acceleration, (b) deterministic replay, (c) snapshot/restore, (d) command-driven legal input.

1. **(a)(b) No fixed tick; two engine callbacks on different clocks.** `Main.gd:1221,1533`; `PlayerActor.gd:247`.
   *Approach:* adapter sets `main.process_mode = PROCESS_MODE_DISABLED` and calls both functions with dt 1/60, N per
   frame. No game edit. Publish dt in the capability manifest.
2. **(a) Overflow-dropping timers and the belt clamp make rates dt-dependent.** `Sim.gd:4301-4304,4413-4417,4511,4584,4619,3620`.
   *Approach:* do not change them for the pilot; pin dt and declare "exact at dt 1/60, tolerance across dt".
   A later balance-affecting fix (carry the remainder, as `Sim.gd:4237-4240` already does) is the owner's decision.
3. **(a) `Engine.time_scale` debug speed is live in release and conflicts with a Studio clock.** `Main.gd:4417-4419,3094,3221`.
   *Approach:* adapter asserts `Engine.time_scale == 1.0` and never sends F2; advertise 10x/20x only through the
   stepper. Block `time_scale` 20x explicitly (§4).
4. **(a) Wall-operational work inside the tick: autosave every 30 game-seconds, save at day end.** `Main.gd:1315-1319,5574`.
   *Approach:* sandbox `user://` and, for fast runs, hold `main.autosave_elapsed = 0.0` from the adapter each step;
   longer term move the autosave timer to unscaled time (one line).
5. **(a)(b) Presentation with its own `_process` feeds observable state: FX flight callbacks write the log and the
   hotbar reveal; message and hint lifetimes run on game delta.** `FxLayer.gd:155-171`; `Main.gd:4245-4255,1287-1291,3528`.
   *Approach:* exclude `play_log`, `messages`, `presenting_tools` from state hashes; for strict runs the adapter
   calls `fx.advance_flights(dt)` (public, `FxLayer.gd:154-155`) inside the step.
6. **(b) Movement is polled from the `Input` singleton.** `PlayerActor.gd:251-252,261`.
   *Approach:* record and replay through `player.touch_direction` / `touch_sprint` (`PlayerActor.gd:145-146`), which
   already override polling; never synthesise OS key state.
7. **(b)(c) `user://` side effects and destructive calls in the run path.** `Main.gd:279-281,5053-5058,5337`; 100 tests call `clear_save`.
   *Approach:* per-session data directory before the process starts (Linux `XDG_DATA_HOME`, **INFERRED**); in the
   browser, an isolated profile. No game edit.
8. **(c) The save is not a snapshot: transient cat/machine fields, hold progress, Main's state machine, player
   velocity/facing and all three RNG states are missing; ore depends on generator code.** `Sim.gd:394-485,416-423,692,708-709`; `Main.gd:4886-4912,5012-5013`.
   *Approach:* adapter-side snapshot = `sim.to_save()` + a listed set of extra fields read/written by name
   (Sim, Main, Player) + `rng.state` for the three streams + the run seed and build hash. Restore = `setup(seed)`,
   `from_save`, then the extras. Guard with a "snapshot → restore → N ticks equals straight run" test.
9. **(d) Commands have no single entry layer: 56 raw `KEY_*` branch lines, tool select inline, menus take `InputEventKey`.**
   `Main.gd:2907-3230,3190-3199,749,760,4018` (the other handlers that take an `InputEventKey` are `_room_key` `:740`,
   `_map_key` `:870`, `_gacha_key` `:1055` and `_zoom_key` `:4381`; `:4120`, cited here before, is `craft_selected(index)`, not a key handler).
   *Approach:* build the registry on the existing semantic functions (`_primary_action`, `touch_primary(pressed)`,
   `touch_secondary`, `rotate_pressed`, `toggle_*`, `_base_menu_confirm`, `_machine_menu_confirm`, `craft_selected`,
   `confirm_slot`) as `body.gd` does; where only a key branch exists (tool 1–3, zoom), send a synthetic
   `InputEventKey` to `main._unhandled_input` as tests do (`tests/test_deploy.gd:55,72`).
10. **(d) "Legal" is not enforced by the game; the harness mixes real paths with direct writes, and debug keys are
    indistinguishable from play.** `tools/agent/body.gd:99,123-125,283,301,434`; `Main.gd:3107-3166`.
    *Approach:* two command classes in the manifest — `legal` (goes through the Z/X/R/menu functions and walking)
    and `fixture` (debug builders, direct state). Replace the direct writes with the real path where cheap
    (facing by a short `touch_direction` nudge; building via `_primary_action` with the gun), and add the guard
    test the harness comment already promises.

Also worth a line each: modal state is pushed once per frame (`Main.gd:1230`), so a command issued in the same tick
that opens a window sees the old `modal` — issue one command per tick; HUD pulses on wall time (`HUD.gd:788-2204`)
need a clock override before pixel comparison; the `restart` double-press depends on a HUD wall timer (`Main.gd:5227-5232`).

### 14.3 Verdict per subsystem

| Subsystem | Expected level under a Studio fixed-dt stepper | Under today's engine-driven loop |
|---|---|---|
| World generation (seeded) | exact on one platform; cross-platform unverified | same |
| Machines, recipes, power, ports | exact at pinned dt; tolerance across dt | tolerance-limited |
| Belts and splitters | exact at pinned dt; tolerance across dt | tolerance-limited |
| Cats (A*, hauling, hunger, sleep) | exact at pinned dt | tolerance-limited |
| Player movement and collision | exact at pinned dt 1/60; **unsupported** if dt is enlarged instead of ticks multiplied | tolerance-limited; `time_scale` 20x unsupported |
| Cold, day/night, collapse, sequences | exact | tolerance-limited |
| Crafting, missions, unlocks | exact | tolerance-limited |
| Save/load as replay anchor | **unsupported** as-is (lossy); exact only with the adapter snapshot | — |
| RNG | exact from a fresh seed; **unsupported** across a plain load | same |
| Play log, messages, HUD timing | tolerance-limited (presentation clocks) | tolerance-limited |
| FX, audio, music | presentation; not part of the deterministic set. Audible but denser at Nx | `time_scale` 10x distorts them |
| Screenshots | tolerance-limited until HUD wall-clock pulses and global `randf` FX are pinned | same |
| Legal command input | supported through the harness verbs; needs the legal/fixture split | raw-key automation is fragile (`TESTS.md:271-276`) |

**Bottom line.** Motorio is a good second pilot precisely because it has no engine physics and no engine timers:
10x/20x by tick multiplication at dt 1/60 should be exact for the simulation, and the repo already contains the
stepping pattern and a legal-action harness. What it lacks is a pinned dt, a real snapshot, storage isolation and a
command boundary. "20x through `Engine.time_scale`" should be blocked, not approximated.

---

## Errata (applied 2026-12-14 after review by a separate agent context)

Source of the corrections: `../REVIEW_STEP00.md` (findings R-14 b and j, R-17, R-25, R-26; sampling log 3.2). Every row was re-checked against the checkout at `427335f8` and, for #225, against the issue itself; nothing was run (no Godot, test or export). "Old line" is the line in this file before the correction.

| # | Review item | Where (section / old line) | Was | Now | Verified against |
|---|---|---|---|---|---|
| 0 | task instruction | header comment, line 7 | "Reproduced here unedited except for this header." | "Corrected on 2026-12-14 after the review by a separate agent context …"; the pointer to `../AUDIT.md` kept on its own line | — |
| 1 | 3.2 row 9, R-26 (agent only: upheld) | §3.1, lines 102-103 | grep for `minf(delta`, `MAX_DELTA`, `accumulat` "finds only presentation lerps: `Audio.gd:594`, `Main.gd:5103,5107`" | that grep returns six comment lines and no code; the three lerp lines are what a grep for a clamp applied to `delta` returns. The conclusion (no accumulator, no delta clamp) stands | both greps replayed in `motorio/scripts`: comments at `ColdFog.gd:133,201`, `Defs.gd:1344,1423,1899`, `Sim.gd:136`; clamps at `Audio.gd:594`, `Main.gd:5103,5107` |
| 2 | 3.2 row 34, R-14 j | §6, line 242 | `sprint` (Shift) | Shift and Ctrl (physical keycodes 4194325, 4194326) | `motorio/project.godot:42-45` |
| 3 | 3.2 row 35, R-14 j | §6, line 244 | `restart` (Enter) | Backspace (physical keycode 4194308); Enter is 4194309 and is bound to `build` | `motorio/project.godot:46-49,82-85`. Key names are Godot 4's `Key` enum values (`KEY_BACKSPACE` 4194308, `KEY_ENTER` 4194309), consistent with the arrow and F-key codes in the same file; the engine was not run |
| 4 | 3.2 row 37 (drift), R-26 | §6, line 248 | touch override at `PlayerActor.gd:255-256` | `:256-257` | `motorio/scripts/PlayerActor.gd:247-257` |
| 5 | 3.2 row 38, R-25 (agent only: upheld) | §6, line 250 | "raw `KEY_*` literals (65 in `Main.gd`)" | 65 lines contain `KEY_`: 56 branch lines, 7 value expressions (`:754,782,2991,2998,3001,3191,4023`), one `Defs.KEY_PROMPTS` reference (`:2586`), one comment (`:4375`) | `grep -n KEY_ motorio/scripts/Main.gd` (65 lines, classified by hand) |
| 6 | 3.2 row 38, R-25 | §14.2 obstacle 9, line 526 | "65 raw `KEY_*` branches" | "56 raw `KEY_*` branch lines" | as row 5 |
| 7 | 3.2 row 62 (drift), R-26 | §14.2 obstacle 9, line 527 | menu key handlers cited as `Main.gd:…,749,760,4018,4120` | `:4120` dropped (it is `craft_selected(index)`); the other functions that take an `InputEventKey` are named (`:740`, `:870`, `:1055`, `:4381`) | `grep -n InputEventKey motorio/scripts/Main.gd`; `Main.gd:4120` |
| 8 | 3.2 row 46 (confirmed, "list incomplete") | §8 isolation hazard 2, lines 330-332 | `clear_save()` called by 100 tests, two named tools and "by the game itself on freezing to death (`Main.gd:5337`)" | nine tool scripts; the game calls it at `Main.gd:367` (new run), `:5233` (confirmed restart) and `:5337` (freezing) | `grep -rn clear_save motorio/scripts motorio/tools`. The review's note said "8 more tools"; the grep finds 7 more (9 tool scripts in all) |
| 9 | 3.2 row 49, R-26 (agent only: upheld) | §9, line 348 | "32-colour palette" | `palette_max` is 32, the `palette` list holds 35 entries | `motorio/tools/sprite/spec.json:196,205` (list length read with a JSON parser) |
| 10 | 3.2 row 50, R-26 (agent only: upheld) | §9, line 358 | font subset "19 MB → ~90 KB" | ~90 KB when first cut (`AGENTS.md:563`); at this commit `ui-font.otf` is 161,120 B and `ui-display.otf` 330,556 B | file sizes of `motorio/assets/ui-font.otf`, `motorio/assets/ui-display.otf` |
| 11 | 3.2 row 53, R-26 (agent only: upheld) | §10, line 382 | "Only 9 tests disable engine processing" | 9 disable Main's processing; a tenth (`test_frozen.gd:275`) disables the player's physics callback only | grep for `PROCESS_MODE_DISABLED`, `set_process(false)`, `set_physics_process(false)` in `motorio/tests` (10 files) |
| 12 | 3.2 row 57, R-26 (agent only: upheld) | §12, line 437 | draw lines "HUD 128" | HUD 127 (the same count gives 112 and 66 for the other two files only when `draw_set_transform` is left out, so the method is now stated) | line count of draw-primitive calls in `HUD.gd`, `MachineLayer.gd`, `Icons.gd` |
| 13 | 3.2 row 61, R-14 b | §13, lines 466-468 | #225 "depends on #204 (clock), #205 (fixed tick), #208 (snapshot), #209 (replay)" | #225 says "Dependencies: 28 (lessons incorporated),19-26", i.e. #224 and #215–#222; it does not name #204, #205, #208 or #209 | `gh issue view 225 --repo 7bvcxz/gamo`; issue titles #196–#228 (Step N is issue 196 + N) |
| 14 | R-17 | §13, the stale-line citations (`AGENTS.md:54-57`, `:80`, "parts of `AGENTS.md:52-96`") | unchanged | unchanged: the cited lines are the stale bullets (block categories, research lab) | `AGENTS.md:54-57,60-61,79-80` read |
| 15 | 3.2 row 21 (unverifiable) | §3.3, line 134 | `Engine.time_scale` scales both deltas | unchanged; not verified (engine behaviour, needs execution); already marked INFERRED | — |

Review claims not upheld: one detail only (row 8): the review's "8 more tools" for `clear_save()` is 7 more by grep.
