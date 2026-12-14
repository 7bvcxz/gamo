<!--
Provenance (GAMO Studio Step 00, issue #196)
- Subject: Quadrillion Corn.
- Produced 2026-12-14 by a separate read-only audit agent (Claude Fable 5.2 subagent, own context) against
  commit 427335f8. The agent ran no game, test, export or server; it read source, docs and GitHub issues.
- Claims marked INFERRED are reasoning from code, not observation. Measured baselines are in ../BASELINES.md.
- Corrected on 2026-12-14 after the review by a separate agent context (../REVIEW_STEP00.md); every change is listed in the Errata section at the end of this file.
- Synthesis and decisions: ../AUDIT.md.
- Line numbers refer to commit 427335f8 and will drift.
-->

# Quadrillion Corn — technical audit for GAMO Studio adoption (pilot #1)

Read-only audit of `quadrillion-corn/` at commit `427335f8` (checkout `/home/merti/Workspace/gamo-studio-wt`), 2026-12-14.
Nothing was run (no godot, no suites, no servers); every statement is from reading source, docs, committed evidence and GitHub issues.
Paths are relative to the repo root. **INFERRED** marks a conclusion drawn from the code that was not observed running.
Abbreviations: `QC/` = `quadrillion-corn/`, `S/` = `quadrillion-corn/scripts/`, `T/` = `quadrillion-corn/tests/`.

---

## 1. Identity

| Item | Value | Evidence |
|---|---|---|
| Name / slug | "Quadrillion Corn" / `quadrillion-corn` (working title) | `QC/project.godot:8`, `S/Defs.gd:14-15` |
| Version | `0.1.12`; rule: +0.0.1 on every push | `QC/project.godot:11`, `QC/design/HANDOFF.md:7` |
| Build stage | `FOUNDATION DEV BUILD` (drawn bottom-left), `DEV_BRIDGE := true` | `S/Defs.gd:13,83`, `S/Main.gd:111-116` |
| Engine / renderer | Godot 4.7, GL Compatibility | `QC/project.godot:10,56` |
| Viewport / stretch | 960x540, `canvas_items` + `expand`, landscape only (`orientation=0`) | `QC/project.godot:19-23` |
| Main scene | `scenes/Main.tscn` = one `Node2D` with `Main.gd`; everything else is built in code | `QC/project.godot:9`, `QC/scenes/Main.tscn` |
| Autoloads | exactly one: `Audio` (`PROCESS_MODE_ALWAYS`) | `QC/project.godot:27`, `S/Audio.gd:89` |
| User dir | custom `quadrillion-corn` (web storage is per origin and shared by all gamo games) | `QC/project.godot:13-15` |
| Input map | `move_left/right/up/down` = WASD + arrows; touch does not emulate mouse | `QC/project.godot:33,37-52` |
| Physics settings | no `[physics]` section, no `_physics_process` anywhere; engine physics unused (defaults apply, INFERRED) | `QC/project.godot` (whole file), grep of `S/*.gd` |
| Simulation rate | fixed 30 Hz (`TICK_RATE 30`, `TICK 1/30`), `MAX_TICKS_PER_FRAME 8` | `S/Defs.gd:24-28` |
| Export | one preset `Web`, single-threaded (`thread_support=false`), `all_resources` minus `tests/ tools/ evidence/ design/ art_src/ perf/` | `QC/export_presets.cfg:3-4,9,11,26` |
| Save | schema 12, generator 1, `user://quadrillion_corn_save.json`, autosave 30 s | `S/Defs.gd:390-393` |
| Size | 85 `.gd` / 18,076 lines total; `scripts/` 26 files / 10,024 lines (largest: Sim 1577, Hud 1275, WorldView 1085, Main 882) | `find`/`wc` on the checkout |
| Tests | 35 unit files (5,852 lines, ~1,339 static check call sites; runner counts 36 = 35 + boot), 6 runner self-test fixtures, 33 e2e `.mjs` (4,582 lines), 17 tool `.gd` | `T/unit/`, `T/fixtures/`, `T/e2e/`, `QC/tools/` |
| Deployed build in this checkout | `docs/quadrillion-corn/version.json` -> `game-f5554455fcae.pck`, 3,234,036 B (matches the Step 27 report, #195) | `docs/quadrillion-corn/version.json` |

---

## 2. Architecture

### 2.1 Layers (as built)
- **Sim** (`S/Sim.gd`, `RefCounted`, no nodes): the only owner of game state. Commands in (`set_move`, `buy`, `buy_tool/equip/unequip`, `learn/forget/respec`, `robots.hire/buy_upgrade`, `frontier.buy_team/buy_fleet`), `step()` advances one tick, events out (`drain_events`). `S/Sim.gd:1-7,124-162,1563-1571`.
- **World / AreaGen / Areas** (pure data): plants are computed from a bijection, never stored; what was cut is a sparse per-chunk bitset. `S/World.gd:17-18,147-182`, `S/AreaGen.gd:1-12,86-107`, `S/Areas.gd:18-38`.
- **Robots / Frontier** (`RefCounted`, weak back-reference to Sim): automation FSMs and the aggregated late game. `S/Robots.gd:19-31,192-206`, `S/Frontier.gd:24-42,163-206`.
- **Defs / Stats**: all balance and ids as `const` tables; `Stats.value` = level -> modifiers -> clamp. `S/Defs.gd`, `S/Stats.gd:31-44`.
- **Main** (`Node2D`): clock, input routing, event dispatch, save/reset, web hooks, fixture bridge, snapshot publication. `S/Main.gd:123-171`.
- **Views (read-only)**: `WorldView` (ground + depth bands + player + ghost), `FxLayer` (popups, flights, robots, machine), `CameraRig`, `Hud` (custom-drawn `CanvasLayer`, no Control widgets; hit rectangles + per-pointer ownership), `Debug`. `S/WorldView.gd:1-14`, `S/FxLayer.gd:1-13`, `S/Hud.gd:86-102,534-619`.
- **Audio** autoload: event -> bank, fixed pool of 14 voices, budgeted mix. `S/Audio.gd:18-65`.
- **SaveStore / Settings / Loc / Num / Fmt**: static helpers. `S/SaveStore.gd`, `S/Settings.gd:11-26`, `S/Loc.gd:19-27`.
- Only three scripts have a `_process`: `Main`, `Audio`, and the dev-only `ArtCheck` (`S/Main.gd:123`, `S/Audio.gd:294`, `S/ArtCheck.gd:38`); `Debug` disables its own (`S/Debug.gd:69`). Everything else is called explicitly from `Main._process`. This single driver is the main structural asset for Studio.

### 2.2 Sim state (what is authoritative)
- Clock/position: `tick`, `area`, `pos`, `prev_pos` (interpolation only, not saved/hashed), `facing_right`, `walked`. `S/Sim.gd:20-33`.
- Corn ledger (integers): `money` (cents), `picked{area}`, `carried`, `capacity`, `sold`, `drops[]`, `next_drop_id`, `banked`, `deposited`, `hp_left{uid}`. `S/Sim.gd:36-43,60,78`.
- Progress: `key_awarded`, `has_key`, `gates_open`, `completed`, `cleared`, `keys`, `unlocks`. `S/Sim.gd:44-47,73-75`.
- Golden/talents: `golden`, `golden_earned`, `golden_sources`, `golden_drops`, `talents`, `sale_count`. `S/Sim.gd:51-59`.
- Processor: `proc{area->{in,pop,sea,t1,t2}}`, `held_pop/sea`, `made/coll/sold_pop/sea`. `S/Sim.gd:61-70`.
- Upgrades/equipment: `levels[8]`, `mods`, `owned`, `equipped{harvest,pickup}`. `S/Sim.gd:94-97`.
- Transient, **never saved**: `harvest_cd`, `pickup_cd`, `_swing`, `harvest_target`, `pickup_target`, `basket_blocked`, `_full_notice`, `sell_cd`, `proc_cd`, `pad_cd`, `idle_ticks`, `blocked_ticks`, `auto_work`, `_since_step`, and the counters `hits/swings/whiffs/pickups_auto/sales/purchases/wasted_damage`. `S/Sim.gd:48,70,76-92,98-102`.
- Invariants (`check_invariants`, `S/Sim.gd:1334-1461`): money/carried/sold ranges; per-area cut tally == sparse structure; `cut == on ground + carried + sold_named + banked + deposited + in automation` and `picked == carried + sold_named + banked + deposited + in automation` (`:1359-1362`); 1:1 processor conservation (`:1374-1381`); Frontier counter ordering (`:1383-1394`); robot loads/reservations (`:1395-1405`); hp records; levels; slots; `golden + talent_spent == golden_earned` (`:1427`); cleared <-> picked; key/gate consistency; unique drop ids. Loads are staged and must pass it before `adopt` (`S/SaveStore.gd:501-504`).
- `state_hash()` (`S/Sim.gd:1576-1577`): tick, area, pos quantised to 1/1000, ledger scalars, `drops.size()` (not positions), `cut_count`, dictionaries, `robots.signature()`, `frontier.signature()`. It omits every transient above (notably `swings`, cooldowns, `_swing`, `next_drop_id`, drop positions).

### 2.3 Data tables
`AREAS` (5 playable + `test_plot`) `S/Defs.gd:107-139`; `PROPS` `:144-159`; `UPGRADES` (8) `:206-215`; `TOOLS` (10 + implicit hand) `:233-254`; `LEGACY_TOOLS` `:256`; `GOLDEN` `:269`; `TALENTS` (10, total cost 26) `:274-285`; `PROCESSOR` `:300-306`; `ROBOTS` (3 roles, 12 upgrades) `:309-325`; `FRONTIER` `:330-332`; catalog schedule `S/Areas.gd:22-38`; audio `BANK/BUS_OF/RULES` `S/Audio.gd:22-50`; strings `S/Loc.gd:35,174`.
All are GDScript `const` (read-only at runtime, INFERRED) and `Defs.gd:6` refers to a dump tool `tools/dump_defs.gd` that does not exist in the checkout.

### 2.4 Event flow Sim -> Main -> views
- `Sim.emit` stamps `tick` and queues (`S/Sim.gd:1563-1565`); 38 event types are emitted across Sim/Robots/Frontier: `step, swing, hit, whiff, boomerang_back, drop, golden_drop, pickup, golden_pickup, golden_found_by_robot, full, sale, key, gate_open, area_change, area_cleared, upgrade, tool, equip, talent, talent_blocked, talent_fx, respec, proc_in, proc_out, proc_pop, robot_hired, robot_upgrade, robot_swing, robot_pick, robot_load, robot_unload, robot_recover, crate, frontier_team, frontier_fleet, frontier_regions, world_complete`.
- `Main._dispatch` (`S/Main.gd:179-212`) runs **once per rendered frame**, after all of that frame's ticks: sets `audio.listener` (`:182`); copies a **whitelist of detail keys** into the debug event log for every non-`step` event (`:184-192`, keys at `:187`: `hp max id banked n cents unit cost level dmg area from to crit spill k on kind refunded tool pattern radius slot` + `pos`, `tick`, `uid`); handles `area_change` (fade, HUD layout, save), `full` (HUD pulse), `area_cleared`/`gate_open`/`key` (force autosave) (`:193-204`); forwards every event to `view.on_event` and `view.fx.handle` (`:205-206`); plays `EVENT_SOUND[t]` (31-entry map, `:61`) positionally or not (`:207-212`).
- `WorldView.on_event` reacts to `gate_open/area_cleared/talent`, `swing`, `hit`, `drop`, `pickup`, `golden_drop`, `golden_pickup` (`S/WorldView.gd:529-554`); `FxLayer.handle` has 19 match arms, one a deliberate no-op (`S/FxLayer.gd:72-133`). Unknown types are ignored.
- FX -> HUD only for cosmetic pulses (`landed` signal, `S/Main.gd:103,264-268`).

### 2.5 Call graph of one frame (`Main._process`, `S/Main.gd:123-171`)
0. (before `_process`, INFERRED engine order) buffered input -> `Main._input` (`:409-434`): F3/F4/F6, debug-panel guard, portrait swallow, touch probe, `Audio.gesture()`, `hud.handle(event)`. HUD releases emit signals that call `sim.buy` / `buy_tool` / `equip` / `learn` / `robots.hire` / `frontier.buy_*` **immediately, outside the tick loop** (`:104-109,220-261`).
1. `now = Time.get_ticks_usec(); _acc += (now - _last_usec)/1e6` (`:126-128`).
2. `_update_portrait()` (`:130`), pause rule (`:131-132`).
3. Tick loop, at most 8: `cmd_now = _command(); sim.set_move(cmd_now); sim.step()` (`:133-138`).
4. `_dispatch(sim.drain_events())` (`:139`).
5. Excess whole ticks dropped and counted (`:140-142`).
6. Frame-time ring (`:143-149`); `alpha = clamp(_acc/TICK)` (`:152`).
7. `view.update(_delta, size, alpha)` -> camera follow, chunk window/rebuild, pending bands, player animation, `fx.update(dt)` (`:153`, `S/WorldView.gd:344-375`).
8. `dbg.frame(...)`, `dbg.tick_ui(_delta)` (`:154-156`); fade (`:157-159`); `hud.refresh` (`:160`).
9. `_poll_web` (cancel counter -> `hud.cancel_all()` + background save; other-tab reset; safe-area metrics) (`:161,519-542`); `_poll_reset` (`:162`).
10. Autosave (`:163-166`); `_poll_dev` fixture bridge (`:167`); snapshot publish every 0.1 s (`:168-171`).
`Audio._process` runs on its own as an autoload (before Main, INFERRED tree order).

### 2.6 Call graph of one tick (`Sim.step`, `S/Sim.gd:128-162`)
`tick += 1` -> `prev_pos = pos` -> movement (`Iso.to_world(move x speed x px_per_unit x TICK)`, `world.slide`, footfall `step` event, facing) `:131-150` -> `_run_harvest` `:869` -> `_run_pickup` `:1079` -> `_run_golden_pickup` `:377` -> `_run_magnet` `:547` -> `_run_processors` `:625` -> `robots.step()` (`S/Robots.gd:192`) -> `frontier.step()` (`S/Frontier.gd:163`) -> `_run_gate` `:812` -> `_run_pads` `:737` -> `_run_sell` `:1303` -> `idle_ticks += 1`, `blocked_ticks` `:161-162`.

### 2.7 Bridge and telemetry (summary; detail in section 7)
Three surfaces, deliberately separate (`QC/design/QA_AND_DEBUG.md:5-14`): read-only `window.__qc` snapshot (published only with `?debug=...` or `?qa=fixture`, `S/Main.gd:771-788`); the debug window (F3/F4/F6, `S/Debug.gd:1-17`); the state-writing fixture bridge `window.__qc_dev` / `__qc_art` (`S/Main.gd:545-700`).

---

## 3. Time and clocks (most important)

### 3.1 The accumulator — exact code and semantics
```gdscript
# quadrillion-corn/scripts/Main.gd:123-142
func _process(_delta: float) -> void:
	# Wall clock, not `delta`: Godot clamps `delta` to ~0.13 s a frame ...
	var now: int = Time.get_ticks_usec()
	_acc += float(now - _last_usec) / 1_000_000.0
	_last_usec = now
	var ticks: int = 0
	_update_portrait()
	if (hud.modal_open() and Defs.UPGRADE_PANEL_PAUSES) or portrait:
		_acc = 0.0                   # a paused clock does not bank time
	while _acc >= Defs.TICK and ticks < Defs.MAX_TICKS_PER_FRAME:
		_acc -= Defs.TICK
		cmd_now = _command()
		sim.set_move(cmd_now)
		sim.step()
		ticks += 1
	_dispatch(sim.drain_events())
	if _acc >= Defs.TICK:
		dropped_ticks += int(_acc / Defs.TICK)
		_acc = fmod(_acc, Defs.TICK)
```
Verified facts:
- **Time source is the wall clock** (`Time.get_ticks_usec`), deliberately not `delta` (`S/Main.gd:124-126`, `QC/design/ARCHITECTURE.md:28`). `Engine.time_scale` is never set and would not speed the sim up (it scales `delta`, not this clock) but *would* speed up the consumers in 3.3 that read engine `delta` (camera, swing pose, FX, fade, HUD pulses, autosave and publish cadence); the ones that read wall milliseconds (rows 14-18 and the guards in rows 22-23, all `Time.get_ticks_msec`) would not change — INFERRED: `Engine.time_scale` is not a usable acceleration path for this game.
- **Tick rate** 30 Hz, **cap 8 ticks per rendered frame** (`S/Defs.gd:24-28`). Maximum catch-up per frame = 8 x 33.3 ms = 266.7 ms.
- **Leftover**: after the loop, every *whole* tick still in `_acc` is discarded and added to `dropped_ticks`; only the sub-tick fraction is kept (`:140-142`). There is **no backlog across frames**: the backlog can never exceed one tick, so game time permanently falls behind wall time by the dropped amount (design intent, `S/Defs.gd:26-27`).
- **Counted, not replayed**: unit test pins both halves — a faked 5 s gap runs `<= 8` ticks and `dropped_ticks > 100` (`T/unit/test_main_scene.gd:20-24`); the browser test injects a 700 ms main-thread stall and requires `dropped_ticks > 0` and a bounded drawn jump (`T/e2e/step07star.mjs:154,168-170`). `dropped_ticks` is exported in `snapshot()` (`S/Main.gd:446`), `debug.perf` (`S/Debug.gd:225`) and per trace row (`S/Debug.gd:333,343`).
- **Maximum achievable speed through this code path = 8 x fps ticks/s**: 480 ticks/s (16x) at 60 fps, 240 (8x) at 30 fps. On the QA host (headless Chromium, software GL) the committed frame p95 is 45-140 ms per viewport (`QC/evidence/step18/foundation/budgets.log:5-10`), i.e. a ceiling of roughly 57-178 ticks/s (1.9x-5.9x) before every extra tick is dropped (INFERRED arithmetic). A naive "multiply elapsed time by N" would therefore drop ticks (counted in `dropped_ticks`, not replayed) at 20x on any device rendering below 75 fps (600 ticks/s needed > 8 x fps; 10 ticks/frame at 60 fps > 8; none dropped at 75 fps or more) and at 10x below ~38 fps (INFERRED arithmetic).
- **Input is sampled per tick but only changes per frame**: `_command()` is called inside the loop (`:135`) and returns the fixture vector, zero under a modal, the stick vector, or the key vector (`:395-402`); input events arrive between frames, so all ticks of one frame get the same command.
- **Events are drained once per frame** (`:139`), each carrying its own `tick` (`S/Sim.gd:1564`).
- **Start-up**: `_last_usec` is taken at the top of `_ready` (`:80`), before the view/HUD are built and the save is loaded (`:81-120`), so the first frame banks the whole start-up time and may immediately run up to 8 ticks and count drops (INFERRED). The tick at which the first player input lands is therefore not reproducible from wall time.

Pause / stall matrix:

| Situation | What the code does | Evidence |
|---|---|---|
| Upgrade panel or Settings open | **Clock keeps running** (`UPGRADE_PANEL_PAUSES := false`); only movement is zeroed. The comment in `Hud.modal_open` ("no clock banked") is stale. | `S/Defs.gd:199`, `S/Main.gd:131,398-399`, `S/Hud.gd:383-385`, `QC/QA_AND_DEBUG.md:13` |
| Reset confirmation modal | Same as Settings: sim keeps ticking behind it | `S/Hud.gd:691-700` (no clock call) |
| Portrait window | `_acc = 0` every frame (no ticks, nothing banked); held input released; HUD gets no input; on return `_last_usec = now; _acc = 0` | `S/Main.gd:131-132,419-420,846-860`; test `T/unit/test_foundation_quality.gd:145-159` |
| Window blur / focus out | Stick cancelled (`NOTIFICATION_*_FOCUS_OUT`); on web the blur/visibility/touchcancel counter triggers `hud.cancel_all()` + `save_now("background")` on the next processed frame. **Clock is not reset.** | `S/Hud.gd:431-440`, `S/Main.gd:510-513,522-527` |
| Hidden tab (rAF stops) | No frames -> no ticks; on return one frame receives the whole gap: 8 ticks run, the rest becomes `dropped_ticks` (INFERRED: only the portrait path resets `_last_usec`). `dropped_ticks` therefore mixes stalls with background time. | `S/Main.gd:126-142,859` |
| Main-thread stall | Same: 8 ticks, rest dropped | `T/e2e/step07star.mjs:148-170` |
| Reset in flight (`flushing`) | New game already ticking; saves blocked by `_reset_gate`; `_acc = 0` once | `S/Main.gd:311-340,296` |
| Stale tab (another tab reset) | Sim keeps ticking; saves refused forever | `S/Main.gd:296,388-392` |
| `get_tree().paused` | never used | grep of `S/*.gd` |

### 3.2 Consumers already in the game-tick domain (exact under any tick rate)
All of these count ticks or integrate with `Defs.TICK`; none reads a clock. At 10x/20x **exact-tick** execution they are correct by construction.

| Consumer | Units | Evidence |
|---|---|---|
| Tick counter, `seconds()` | ticks | `S/Sim.gd:20,129,1555-1556` |
| Player movement step, wall slide, footfall distance | per tick x `TICK`; world units | `S/Sim.gd:131-150`, `S/World.gd:257-265`, `S/Defs.gd:371` |
| Harvest period, contact delay, min period | 30 / 5 / >= 6 ticks | `S/Sim.gd:869-893`, `S/Defs.gd:54-55,367`, `S/Stats.gd:67-68` |
| Boomerang return pass; whiff retry | `back_ticks` 9; `harvest_cd <= 3` | `S/Sim.gd:1067-1074`, `S/Defs.gd:240` |
| Pickup period; "FULL" notice interval (stored as an absolute tick) | 30; 45 ticks | `S/Sim.gd:1079-1112,1102-1103`, `S/Defs.gd:60,75` |
| Sell cooldown; refused-sale retry | 8; 60 ticks | `S/Sim.gd:1303-1317`, `S/Defs.gd:73` |
| Processor stages and transfers (Parallel Pans x60 %) | 45 / 60 / 3 ticks | `S/Sim.gd:596-600,625-688`, `S/Defs.gd:300-306` |
| Travel-pad lockout; gate | 30 ticks; proximity | `S/Sim.gd:118,737-750,812-828` |
| Hint thresholds (20 s without progress; 20 s blocked basket) | 600 ticks | `S/Sim.gd:161-162,833-857`, `S/Defs.gd:69` |
| Magnet drift | <= 6 ears/tick, 0.2 units | `S/Sim.gd:547-577`, `S/Defs.gd:351-353` |
| Talent periodic effects | every 8th / 20th **swing** (count of `swings`), every 5th sale (`sale_count`) | `S/Sim.gd:929-934,1140,1168`, `S/Defs.gd:287-289,354-355` |
| Robots: action periods, travel, stuck, skip list, idle retries, partial-crate wait | ticks (`robot_period`), `speed x TICK`, 45, 900, 30/60, 60 | `S/Robots.gd:192-206,220,238-256,275,279,301`, `S/Defs.gd:334,341,343,346-347` |
| Frontier pipeline (milli-unit accumulators), rate cache | per tick; recomputed every 15 ticks | `S/Frontier.gd:128-132,163-206` |
| Telemetry invariant cache | recomputed when `tick - _inv_tick >= 30` | `S/Sim.gd:1327-1331` |

Evidence that the Sim runs far faster than real time headless: `tools/qa/stress18.gd` ran 216,000 ticks (2 simulated hours, 20 robots + Frontier) in 50.1 s wall = 144x, i.e. ~232 us per late-game tick (`QC/evidence/step18/stress18.json:41-44`, `QC/tools/qa/stress18.gd:1-7`).

### 3.3 Every other time consumer

Legend for "domain it SHOULD belong to": **G** game clock (ticks), **P** presentation clock (derived from game time, scalable/steppable), **W** wall-operational (must stay real time).

| # | Consumer | Evidence | Units / source today | Should be | At exact-tick 10x / 20x |
|---|---|---|---|---|---|
| 1 | Tick driver (3.1) | `S/Main.gd:126-142` | wall usec, cap 8, drop | G driver (injectable) | Cap + drop make 20x impossible below 75 fps and 10x impossible below ~38 fps (3.1); "no dropped ticks" cannot be guaranteed |
| 2 | Interpolation alpha (player, robots) | `S/Main.gd:152`, `S/Sim.gd:1545-1546`, `S/WorldView.gd:345-346`, `S/FxLayer.gd:564` | `_acc / TICK`; lerp `prev -> pos` of the **last** tick only | P | With N ticks/frame the drawn position jumps N-1 ticks then interpolates one: visibly steppy, numerically harmless |
| 3 | Camera follow | `S/WorldView.gd:354`, `S/CameraRig.gd:11,20-21` | engine `delta`, `1 - exp(-7 dt)` | P | Lag = screen speed / 7: at 20x base speed (3 units/s x 44 px/unit (`Progress.md:616`) x 20 = 2640 px/s) ~377 px, ~754 px at max move speed 6.0 -> player leaves the 960 px view (INFERRED) |
| 4 | Walk/idle classifier and gait | `S/WorldView.gd:1007-1018,1074`, `S/Defs.gd:168` | rendered distance per frame; `> 1.0` unit = "teleport, not walking"; hold 0.12 s | P | >= ~5-10 ticks/frame exceeds 1 unit/frame -> player drawn **idle while moving**; `visual_test` flicker/state checks fail by construction (INFERRED) |
| 5 | Swing/reach pose | `S/WorldView.gd:74,537,1022-1030` | 0.45 s of engine `delta`; contact phase computed from `HIT_DELAY_TICKS x TICK` | P | Swings every 6-30 ticks = 10-50 ms wall at 20x: pose restarts before it finishes; contact frame no longer matches the hit tick |
| 6 | Turn blend, idle frame cadence | `S/WorldView.gd:1034-1037,1051-1052,1075` | 0.25 s; `_time` x 3 fps | P | Cosmetic only |
| 7 | Band rebuild throttle | `S/WorldView.gd:76,642-647` | 40 band updates per **frame** | P (per frame is fine) | Camera crosses chunks N x faster -> `_pending` backlog, pop-in; `pending_bands` in snapshot grows (`S/Main.gd:462`) |
| 8 | FX lifetimes | `S/FxLayer.gd:285-351`; durations `:97,116-118,152,160,172,195,203,226,233,241` | engine `delta`; popup 0.85, flight 0.38/0.5 (+0.05 x i sale stagger), bounce 0.62, pull 0.32/0.4, pop 0.22, wobble 0.55, key 0.9, gate 0.6, shots 0.3-0.9 s; the golden reveal is the same bounce (`golden_drop`) + flight and "+1" (`golden_pickup`), no dedicated timer | P | Budgets saturate (`FX_MAX_*`, `S/Defs.gd:374-376`): `stats.dropped/merged` rise; ears stay hidden until a bounce ends or is dropped (`:166-171,319-322`); no state effect |
| 9 | Popup coalescing window | `S/FxLayer.gd:139`, `S/Defs.gd:378-379` | 0.30 s of FX time | P | "+N" texts merge far more -> any test reading popup text/pixels diverges |
| 10 | Hint ring | `S/FxLayer.gd:290-299,362-366` | polled every 6th **process frame**; pulse on `_hint_t` (engine `delta`) | threshold G (already), poll per frame, pulse P | `hints_shown` counter depends on frame rate, not ticks |
| 11 | Machine / robot bob, blocked blink | `S/FxLayer.gd:286,573,589,641-649` | `_mach_t` engine `delta` | P | Cosmetic |
| 12 | Area-change fade | `S/Main.gd:74,157-159,194` | 0.7 s engine `delta` | P | Several area changes can occur inside one fade |
| 13 | HUD pulses | `S/Hud.gd:444-450` | `get_process_delta_time()` x 3 / x 4 | P | Cosmetic |
| 14 | HUD notices | `S/Hud.gd:357-361,451`; callers `S/Main.gd:283-289,339,349,392` | **wall msec** (`Time.get_ticks_msec`): 5 s default, 8 s resetting, 12 s failed, 3600 s other-tab | W (player reading time) | Unchanged, correct to leave on wall |
| 15 | HUD redraw signature buckets | `S/Hud.gd:454` | wall msec / 40, / 60, / 500 | P | Redraw cadence only |
| 16 | Card / tool flash | `S/Hud.gd:645-674,972,1011,1060,1209,1247` | wall msec, 450 ms | P | Cosmetic; non-deterministic pixels |
| 17 | Key icon bob; golden-ear star bob; giant-bomb fuse spark | `S/Hud.gd:871`, `S/WorldView.gd:97,208,251` | `sin(Time.get_ticks_msec())` inside `_draw` | P | Pixel output depends on wall time and on when a retained node happens to redraw -> not reproducible for frame diffs |
| 18 | Audio cooldowns, voice age | `S/Audio.gd:35-50,106-107,189-191,248-249` | wall msec; cd 0.03-3.0 s per event | P (or W by policy) | N x more events per wall second -> mass `rejected["cooldown"/"cap"]`; `plays` no longer comparable to 1x; no state effect |
| 19 | Audio duck, ambient leaf accent | `S/Audio.gd:294-309` | engine `delta`; leaf every 7-16 s from seeded RNG | W/P | Unaffected by tick rate; RNG stream order changes with accepted plays |
| 20 | Autosave cadence | `S/Main.gd:163-166`, `S/Defs.gd:393` | engine `delta`, 30 s; also when `sim.area` changes | W | At 20x the loss window is 600 game-seconds; converting to game time would write (encode + tmp + read-back + `.bak` copy + rename, `S/SaveStore.gd:513-530`) every 1.5 s wall |
| 21 | Event-forced saves | `S/Main.gd:193-204` (`area_change`, `area_cleared`, `gate_open`, `key`), `:527` background | **same frame, one write**: `_dispatch` (`S/Main.gd:139`) only sets `_saved_area = ""` / `_save_t = AUTOSAVE_SECONDS` (`:196,200,202,204`), and the autosave check later in the same `_process` call (`:163-166`) makes a single synchronous write (`save_now`, `S/Main.gd:295-303`, which zeroes `_save_t` at `:302`) however many of these events the frame carried; the background save (`:527`) is its own direct call. **No debounce across frames** | W | More frequent at high rates; bounded by event count and by one such write per rendered frame |
| 22 | Reset-confirm arm guard | `S/Hud.gd:540,687,698` | wall msec, 450 ms | **W (safety)** | Must **not** scale: at 20x it would shrink to 22 ms and stop protecting a double tap |
| 23 | Synthetic-mouse guard | `S/Defs.gd:196`, `S/Hud.gd:483-507` | wall msec, 750 ms | W (input hygiene) | Must not scale |
| 24 | Reset flush wait | `S/Main.gd:354-364` (JS: 60 ms `setTimeout` poll, 6000 ms `Date.now` timeout), `:367-379` (0.05 s poll, 10 s limit on engine `delta`) | wall | W | Must not scale; with a scaled `delta` the 10 s limit would fire early |
| 25 | Web polls | `S/Main.gd:519-542` | cancel/stale every frame; safe-area metrics 0.25 s (`delta`) | W | Unaffected |
| 26 | Snapshot publish | `S/Main.gd:168-171,771-788` | 0.1 s of engine `delta` (10 Hz) | W cadence, **tick-stamped** | One snapshot per ~30 / 60 ticks: wall-paced bots (`walkTo` 70 ms loop, 0.35-unit tolerance, 1500 ms stuck rule, `T/e2e/play.mjs:85-113`) overshoot and mis-detect "stuck" |
| 27 | Telemetry invariant recheck | `S/Sim.gd:1325-1331`, called from `S/Main.gd:455`, `S/Debug.gd:220` | per 30 ticks, ~3.5 ms native on a cleared farm, "several times that in the browser" | on demand / W-gated | Runs on every publish (10/s) instead of 1/s: 35-150+ ms per wall second of pure observation cost (INFERRED) |
| 28 | Debug panel refresh; event/trace stamps; frame-time ring; rebuild timers | `S/Debug.gd:308-343,350-356`, `S/Main.gd:144-149`, `S/WorldView.gd:589,629` | 0.2 s; wall `ms` + sim `tick`; 300 / 900-row rings | W | Trace rows hold `ticks` per frame and `dropped`, so effective rate is directly measurable; 900 frames cover fewer game seconds |
| 29 | Quarantine file name | `S/SaveStore.gd:563` | unix time | W | n/a |
| 30 | Tab id | `S/Main.gd:508` | JS `Math.random` | W | n/a |

Not present anywhere (grep): `Tween`, `create_tween`, `Timer`, `create_timer` (only in tests), `_physics_process`, `Engine.time_scale`, `Engine.max_fps`, offline accrual (a load restores the saved tick and reads no clock, `QC/design/SAVE_AND_STATE.md:32`).

### 3.4 What this means for 10x / 20x
1. The **simulation itself is ready**: every gameplay timing is an integer tick count (3.2).
2. The **driver is not**: wall-coupled, capped, lossy (3.1). An exact-tick driver must (a) take a tick budget instead of elapsed wall time, (b) keep a backlog instead of dropping, (c) report effective rate, and (d) keep the production strategy untouched, because two existing tests assert cap + drop (`T/unit/test_main_scene.gd:23-24`, `T/e2e/step07star.mjs:169-170`).
3. **Two different clocks already feed one frame at 1x**: sim from `Time.get_ticks_usec` (`S/Main.gd:126`), presentation from Godot's clamped `delta` (`S/Main.gd:153`). They diverge whenever a frame is long (delta clamp) or ticks are dropped.
4. Presentation consumers 3-13, 15-18 must move to a presentation clock derived from game time (`ticks_run x TICK`), or visual evidence must be taken only in slow/step mode; consumers 14, 20-26, 29-30 must stay on wall time.
5. Cost: 600 ticks/s x 232 us = ~139 ms per wall second native in the heaviest committed scenario (INFERRED from `stress18.json`); the wasm cost is unmeasured. `sim_step_us_mean` budget is 90 us (`QC/perf/budgets.json:9`).

---

## 4. Physics and movement
- **No engine physics.** No bodies, areas or `_physics_process`; collision is hand-written in `World` (`S/World.gd:228-306`).
- Player: disc radius 0.3 (`S/Defs.gd:100`). `is_free` = inside the enclosed area's rectangle (plants area + yard), or inside the open gate's corridor, and clear of every prop footprint of that area (rounded-box test) (`S/World.gd:232-253`). `slide` moves x then y, each accepted only if free (`:257-265`). Plants are not solid.
- Gate: unlock within 2.4 units with the key (`S/Sim.gd:816-820`, `S/Defs.gd:65`); passage rectangle (`S/World.gd:269-280`); area transition once the player is 1.3 units beyond the wall (`S/World.gd:297-306`, `S/Sim.gd:821-828`).
- Movement integration per tick: the stick is a **screen** direction; `step = Iso.to_world(move x move_speed x px_per_unit x TICK)` (`S/Sim.gd:132-139`), speed clamped to 0.5..6.0 (`S/Stats.gd:35-36`, `S/Defs.gd:366`). `Iso` loads camera elevation/yaw/px-per-unit from `assets/art/manifest.json` and uses `sin`/`cos` (`S/Iso.gd:18-30`). **The simulation's movement therefore depends on an art manifest.**
- Robots: straight-line hover clamped to the area bounds, no prop collision, positions rounded to 1 mm every tick so a save reproduces them (`S/Robots.gd:238-256`).
- Corrections are observable (`last_correction`, `corrections`, `S/Sim.gd:28-31,141-143`).

Determinism assessment:

| Aspect | Level | Why |
|---|---|---|
| Same build, same platform, same command sequence from a fresh `Sim` | **exact** | No RNG, no clock, no engine physics in Sim/World/Robots/Frontier; ties broken by id (`S/Sim.gd:329`, `S/World.gd:132-133`, `S/Sim.gd:1006`); pinned by tests (`T/unit/test_sim.gd:82`, `T/unit/test_tool_adversarial.gd:84`, `T/unit/test_upgrades.gd:233`) |
| Ledger / economy / Frontier counters | **exact** | Integers with checked add/mul (`S/Num.gd:14-30`); Frontier rate -> milli-units uses float then `int()` (`S/Frontier.gd:170-173`), deterministic per platform |
| Positions across platforms (native x64 vs wasm) | **tolerance** | `Vector2` is 32-bit, trig in `Iso`, `pow` in costs (`S/Stats.gd:77`, `S/Robots.gd:59,76`, `S/Frontier.gd:59,65,71`); `state_hash` quantises to 1/1000 unit (`S/Sim.gd:1577`). Cross-platform bit equality is unproven (INFERRED) |
| Continue vs save -> load -> continue | **tolerance / not exact** | Player and drop positions are quantised to mm on save (`S/SaveStore.gd:39,57,59`) while live values are not; all transient scheduler state is discarded (`S/Sim.gd:79`, `:1487-1496,1524`); `swings` (talent cadence) is not saved; robots lose `stuck/age` (`S/SaveStore.gd:250-251`); Frontier rate cache restarts |
| Dictionary iteration | deterministic by insertion order; **order changes after a load** | `JSON.stringify(payload, "", true)` sorts keys (`S/SaveStore.gd:67`), so `picked`, `hp`, `unlocks`, robot `levels` and the rebuilt `cut_count` come back in sorted order, not play order. If `hash()` of a Dictionary is order-sensitive (INFERRED for Godot 4.x), `state_hash()` can differ after a multi-area round trip with identical state; the round-trip hash tests only use single-area states (`T/unit/test_save.gd:22-36,56`) |
| Presentation (frames, FX, audio) | **unsupported** as a determinism target | wall-msec and engine-delta inputs (3.3), seeded-but-order-dependent audio RNG |

---

## 5. RNG
| Source | Seed | Domain | Evidence |
|---|---|---|---|
| Simulation | **none**: Sim, World, Robots, Frontier, Stats, Areas contain no random call | — | grep of `S/*.gd` |
| Plant placement, jitter, sprite variant | integer `stable_hash(area seed, i)`; area seeds 7001-7006 | game, stateless | `S/AreaGen.gd:70-74,101-107`, `S/Defs.gd:108-135`, `S/World.gd:91` |
| Golden Corn catalog (15 lifetime) | farm slot k = `lo + stable_hash(seed ^ 7717, k) % span` in the k-th equal part of the plant ids; slots farm_1 3, farm_2 2, farm_3 2, farm_4 3; Frontier 5 at fixed corn indices; each pays once by provenance id, capped at 15 | game, stateless | `S/AreaGen.gd:117-125`, `S/Defs.gd:269`, `S/Frontier.gd:222-232`, `S/Sim.gd:390-398,402-412` |
| Audio variant, pitch jitter, leaf interval | `RandomNumberGenerator`, seed 20261212 | presentation | `S/Audio.gd:80,88,238,246,308` |
| Fixture stress generator | seed 99 (re-seeded per call) | fixture only | `S/Main.gd:62,728-740` |
| Dev art-check jitter | seed 7 | dev scene | `S/ArtCheck.gd:26-29` |
| Tab id | JS `Math.random()` | operational | `S/Main.gd:508` |

No RNG state is saved because the game has none to save (`S/SaveStore.gd:25-62`). Golden placement is a pure function of `(area seed, slot)` and survives reloads; `GENERATOR_VERSION` guards saved stumps against a changed generator (`S/Defs.gd:386-391`, `S/SaveStore.gd:118-120`).

---

## 6. Input
- **Paths**: touch (`InputEventScreenTouch/Drag`), mouse (ignored for 750 ms after any touch), keys (Esc closes modals, `U` toggles the panel; keys can never confirm a reset) -> all through `Main._input` -> `Hud.handle` (`S/Main.gd:409-434`, `S/Hud.gd:480-531`).
- **Stick**: one analog stick, finger ownership, dead zone 0.12 rescaled, fixed ring bottom-right, visible on desktop too (`S/Stick.gd:62-112`, `S/Defs.gd:185-194`, `S/Hud.gd:102`). A held stick wins over keys; a modal zeroes movement (`S/Main.gd:395-402`).
- **HUD buttons** are rectangles with press/release ownership (`_owned[index]`); an action fires only if press and release are on the same target (`S/Hud.gd:534-684`). There is no action button: harvest, pickup, sell, processor transfer are proximity schedulers.
- **Sampling vs ticks**: movement command read per tick, constant within a frame (3.1). UI commands mutate the Sim at event time, between ticks, with no tick stamp and no log other than the bounded debug ring (`S/Main.gd:220-261`, `S/Debug.gd:308-318`).
- **Release on focus loss**: `cancel_all` on focus-out notifications and on the web cancel counter (blur, hidden, touchcancel) (`S/Hud.gd:431-440`, `S/Main.gd:510-513,522-527`); Settings (open and close, `set_settings`), the reset confirmation (`open_confirm`) and the reset itself (`reset_view_state`) also release the four move actions (`S/Hud.gd:388-402,694-696,724-725`). The Upgrade panel does not: `set_panel` (`S/Hud.gd:410-420`) only cancels the stick and never calls `_release_moves()`; movement under it is zeroed by `_command` while a modal is open (`S/Main.gd:398-399`). `cancel_all` itself does not release held keys.
- **Test input methods**: real keyboard (`holdKeys`), real mouse drag on the ring (`MouseStick`), CDP `Input.dispatchTouchEvent` (`TouchStick`, `tap`), steering from read-only telemetry (`walkTo`) (`T/e2e/play.mjs:44-113`, `T/e2e/lib.mjs:56-60`). Geometry comes from `snapshot().hud` = `Hud.rects()` normalised rectangles (`S/Hud.gd:1267-1275`). Headless tests feed `set_move` directly or call `main._input(event)` (`T/unit/test_sim.gd:13-15`, `T/unit/test_main_scene.gd:26-30`); `tools/balance/EconomyBot.gd:1-8` is a headless player that uses only stick vectors plus the purchase command.
- **What a tick-addressed "legal input" API needs**:
  1. a per-tick movement source replacing the single `_dev_move` slot (`S/Main.gd:36,396-397,697-700`): queue `{tick -> Vector2}` (run-length encoded);
  2. tick-stamped discrete commands routed through the same handlers the HUD signals use, so legality stays in the Sim and HUD pulses/telemetry still fire: `_on_buy(index)`, `_on_tool(id)`, `_on_talent(id or "respec")`, `_on_robot(role, id)`, `_on_frontier("team" or "fleet")`, `_reset_game()` (`S/Main.gd:220-261,311`);
  3. UI-state commands that change what input does: `hud.set_panel`, `hud.set_settings`, `panel_tab`, `Loc.set_locale`, `Audio.set_muted` (`S/Hud.gd:396-420`, `S/Loc.gd:359-369`, `S/Audio.gd:312-315`);
  4. an acknowledgement carrying the tick at which the command was applied and the Sim's result. The Sim-side calls return one: `buy`, `buy_tool`, `equip`, `unequip`, `learn`, `forget` -> `bool` (`S/Sim.gd:1214,1252,1269,1285,472,504`); `Robots.hire` / `buy_upgrade` and `Frontier.buy_team` / `buy_fleet` -> `bool` (`S/Robots.gd:101,125`, `S/Frontier.gd:74,84`); `respec()` -> `int` (refunded count, 0 = nothing to refund, -1 = blocked, `S/Sim.gd:518-529`); `set_move` -> `void` (`S/Sim.gd:124`). The HUD-facing handlers of item 2 do **not** pass it on: `_on_buy`, `_on_tool`, `_on_robot`, `_on_frontier`, `_on_talent` and `_reset_game` are all `-> void` (`S/Main.gd:220,228,242,250,257,311`); the five `_on_*` handlers use the result only for the debug note and the HUD pulse and then discard it, and `_reset_game` reports completion through `_reset_done(ok)` (`:345`), not a return value. An acknowledgement therefore needs those handlers changed to return the result (or the result captured beside them);
  5. optionally "ordinary input" replay at pointer level using `Hud.rects()`, for tests that must exercise the HUD's ownership rules.

---

## 7. Events, observability, debug

### 7.1 Snapshot (`window.__qc`)
`Main.snapshot()` (`S/Main.gd:438-491`): `tick, seconds, pos, hash, frames, dropped_ticks, touches, viewport, area, hud` (all rects), `player_screen, audio, save{saves, ok, bytes, load, load_error, file, files, reset{state, count, gate, stale_tab, t, recovery}}, ledger{money, carried, sold, picked, cut, drops, bad}, fx{alive, stats, suppressed}`, camera/occlusion/band counters, `nodes, mem_static, object_count, resource_count, orphans, draw_calls, objects, texture_mem, frame_ms{n,p50,p95,max}, process_ms, rebuild_*`, `version, stage, art, fixture, iso, portrait, debug_on, interp, corrections, render, debug`.
Published as a JSON string at 10 Hz only when telemetry or fixture mode is on (`S/Main.gd:771-788`; comment: ~10 KB). Money and counts inside `debug` are strings; `ledger.money` is a raw number (a JS double above 2^53).

### 7.2 Debug block (schema 1, `S/Debug.gd:24,154-231`)
Blocks: `player` (world/prev/render/screen, velocity, facing, `state`, `anim`, `flip`, `chest`, `vis_off`, `gait`, `move_hold`, `z_band`), `viewport`, `input` (cmd, source, stick owner/vector, panel_open, portrait_paused), `camera`, `area` (bounds, gate), `counts`, `nearby` (<= 8 standing plants, <= 8 drops within 3.5), `harvest`, `tutorial`, `upgrades`, `robots` (<= 24 rows, depot, hire costs, stats), `frontier` (strings), `processor`, `golden` (incl. `tree`, `area_sources`, `migration`), `areas`, `equipment`, `pickup`, `collision`, `economy` (`ledger_bad`), `save`, `perf`, `panel`, `events` (last 24 of a 64-entry ring), `unimplemented`.
Bounds: `NEARBY_MAX 8`, `LOG_MAX 64`, `TRACE_MAX 900` (`S/Debug.gd:25-28`). Byte budget enforced by test: whole block `< 9000 B` (`T/e2e/step07star.mjs:316`); the design doc still says `< 6 KB` (`QC/design/QA_AND_DEBUG.md:21`). Telemetry cost budget: `< 1.5 ms` process time vs off (`T/e2e/step07star.mjs:336`). `UNIMPLEMENTED` still lists equipment/talents/machines/automation although those blocks exist (`S/Debug.gd:31` vs `:199-216`).

### 7.3 Frame trace and export
Row fields (`S/Debug.gd:343`): `t_ms, dt_ms, ticks, alpha, cmd_x, cmd_y, prev_x, prev_y, cur_x, cur_y, foot_sx, foot_sy, cam_x, cam_y, correction, anim, dropped, interp, frame_id, flip, chest_sx, chest_sy, state`. Requested through `window.__qc_trace_req` (1 = send, 2 = clear) (`S/Main.gd:776-786`). `window.__qc_frame = Engine.get_frames_drawn()` is written in the same frame when `window.__qc_cap` is raised (`S/Debug.gd:336-338`) — the hook the consecutive-frame recorder joins on. F6 exports `{schema, trace_fields, trace, snapshot, viewport}` as `quadrillion-corn-debug.json` (web download) or `user://debug-export.json` (`S/Debug.gd:346-347`, `S/Main.gd:868-873`). F3 panel, F4 overlay (`S/Main.gd:411-415`, `S/Debug.gd:377-404`).

### 7.4 Fixture bridge (`?qa=fixture`)
Gate: `fixture_mode = Defs.DEV_BRIDGE and (URL contains "qa=fixture" or env QC_FIXTURE)` (`S/Main.gd:88`, `S/Defs.gd:83,88`); polled only `if fixture_mode and OS.has_feature("web")` (`S/Main.gd:546`), so there is **no native transport**. `test_project` requires `DEV_BRIDGE == BUILD_STAGE.contains("DEV")` (`T/unit/test_project.gd:36`); the public build is a DEV build, so the bridge is reachable there by URL. URL flags are read from the navigation entry because the shared runner rewrites the address bar (`S/Main.gd:794-808`).
Transport: `window.__qc_dev` is a **JSON string compared with the last one seen** and applied when it changes, once per frame after the ticks (`S/Main.gd:548-551`): level-triggered, no queue, no acknowledgement, no tick address; an identical repeat is ignored.
Commands in `_apply_dev` (`S/Main.gd:575-700`):

| Key | Effect | Line |
|---|---|---|
| `area` | `sim.enter_area` | 582 |
| `stick` | force the stick visible | 584 |
| `carried`, `money`, `picked` | direct ledger writes | 587-592 |
| `panel`, `settings` | open/close modals | 593-596 |
| `events` | inject arbitrary sim events (`near`, `at_player`, `pos`) | 597-599, 712-724 |
| `stress` | n random events in one frame (seed 99) | 600-601, 728-740 |
| `cut_near`, `pickup_all`, `sell` | real ledger operations in bulk | 602-613 |
| `save_now`, `corrupt_save`, `reload_game` | save / write damaged main + `.bak` and block saving / reload | 614-625 |
| `clear_area {area, leave}` | `sim.fixture_clear` through the ledger, then rebuild the view | 626-628 |
| `frontier {unlock, finish_world, money, teams, fleet, sold_to}` | late-game setup | 629-644 |
| `robots {money, hire[]}` | hire through the ledger | 645-651 |
| `talents {golden, learn[]}` | grant golden (still capped at 15), learn | 652-661 |
| `levels {id: n}` | set upgrade levels | 662-667 |
| `fx_demo {tool, kind, r, dur}` | play one tool shape at the player's feet; no sim change | 668-670 |
| `tools {own[], equip{}}` | own/equip without payment | 671-678 |
| `recovery_files` | write stand-ins for `.legacy.bak`, `.tmp`, `.erased` | 679-683 |
| `pending_save` | make the autosave due now | 684-685 |
| `auto` | switch both schedulers off/on (`set_auto_work`) | 686-687 |
| `interp` | toggle render interpolation | 688-689 |
| `mute` | `Audio.set_muted` | 690-693 |
| `pos` | teleport (also `prev_pos`) | 694-696 |
| `move` | hold a stick vector (`_dev_move`); absent = release | 697-700 |

`window.__qc_art` switches the dev art-check scene (`S/Main.gd:552-570`). There is no dedicated "hop" command: hop fixtures are `pos` writes from the test (`T/e2e/play_talents.mjs:79`) or direct `s.pos` writes in headless tools (`QC/tools/throughput_curve.gd:31-42`). `lib.mjs open()` pre-seeds `{auto:false}` so fixture suites start with a quiet world (`T/e2e/lib.mjs:33`).

---

## 8. Save and settings
- **Where `user://` is**: the project sets `config/use_custom_user_dir=true` and `config/custom_user_dir_name="quadrillion-corn"` (`QC/project.godot:14-15`; reason in the comment at `:12-13`: every gamo game shares one web origin). Native Linux `user://` is therefore `~/.local/share/quadrillion-corn/` (`$XDG_DATA_HOME/quadrillion-corn/` when that variable is set, as in Studio's baseline sandbox), **not** `godot/app_userdata/Quadrillion Corn/` like the other ten projects; on this machine that folder exists and holds `quadrillion_corn_save.json` and its `.bak` (directory listing, 2026-12-14). Any tool that isolates or inspects saves by `app_userdata/<config/name>/` misses this game.
- **Files**: `user://quadrillion_corn_save.json` plus `.bak` (previous generation, used for recovery), `.tmp` (atomic write), `.legacy.bak` (one-time copy of a pre-schema-10 save), `.erased` (old move-aside), `.corrupt-<unix time>` (quarantine; never loaded, never cleaned) (`S/Defs.gd:392`, `S/SaveStore.gd:513-530,560-580`).
- **Format**: `{schema, generator, app, payload (sorted JSON string), sha256}`; counts and money as decimal strings; strict decode; staged Sim must pass `check_invariants` (`S/SaveStore.gd:66-72,100-129,143-504`).
- **Schema 12 history and migrations** (`S/Defs.gd:390`): `<1` refused; newer refused (`S/SaveStore.gd:111-117`); `<3` key derived (`:497-499`); `<5` cleared derived (`:491-496`); `<10` golden capped to 15 via `Sim.cap_golden` (`:487-490`, `S/Sim.gd:419-447`); `<11` Factory/Seasoning talents become unlocks (`:478-486`); `<12` legacy tool ids mapped (`:364,372-373`, `S/Defs.gd:256`). Another generator version is refused (`:118-120`).
- **Write path**: encode -> write `.tmp` -> read back -> parse the existing file to decide on `.legacy.bak` -> copy to `.bak` -> rename (`S/SaveStore.gd:513-530`). Load: main, else `.bak` (`recovered`), else `corrupt` -> quarantine copy + notice + fresh game (`S/SaveStore.gd:539-565`, `S/Main.gd:273-292`).
- **Cadence**: 30 s; area change; `area_cleared` / `gate_open` / `key`; web background checkpoint; fixture (`S/Main.gd:163-166,193-204,527,614`). `save_now` refuses while `not persist`, `_block_save`, `_reset_gate` or `stale_tab` (`S/Main.gd:295-303`).
- **Reset (Step 27)**: only caller is the confirm modal's Reset button (`S/Hud.gd:733-746`). Sequence in `Main._reset_game` (`S/Main.gd:311-342`): gate closes -> HUD view state reset -> `Store.erase_all` deletes `"" .bak .tmp .legacy.bak .erased` (`S/SaveStore.gd:580,592-595`) -> `sim.reset()` -> clock/fade/fixture move cleared -> view/HUD rebuilt -> voices stopped -> on web: broadcast, then poll IndexedDB (`/userfs`, store `FILE_DATA`) until none of the keys is left, 6 s JS timeout / 10 s engine limit (`:354-379`) -> `_reset_done` opens the gate (`:345-349`). Settings file and `.corrupt-*` are kept.
- **IndexedDB sync lag**: the engine persists `user://` asynchronously; a reload within ~1-3 s of a save can lose it (`QC/design/SAVE_AND_STATE.md:35`; #173 report; #195 report "저장 직후 ~1초 내 새로고침은 ... 유실될 수 있음"). Tests sleep 1.5-3 s before reloading (`T/e2e/save.mjs:56,75`).
- **Cross-tab**: `BroadcastChannel('quadrillion_corn')`; a tab that hears `reset` becomes `stale_tab`, erases its own copies, refuses to save, shows a one-hour notice (`S/Main.gd:508-509,384-392,528-531`).
- **Settings**: separate `user://quadrillion_corn_settings.cfg`, sections `audio` (muted, volume) and `ui/locale`, merge-write through `.tmp` (`S/Settings.gd:7-26`, `S/Audio.gd:330-338`, `S/Loc.gd:23-24,326-334,365-366`). Locale order: env `QC_LOCALE` > saved > browser/OS (`S/Loc.gd:319-334`).

Isolation hazards for tooling:
1. Native runs of the real `Main` read/write the developer's save unless `QC_NO_SAVE` is set; there is no path override by env/CLI, only the instance variable `main.save_path` (`S/Main.gd:41-45`; used by `T/unit/test_reset.gd:204`). It must be set before `add_child`, because `_ready` ends with `_load_game()` (`S/Main.gd:120`).
2. The settings file is **not** covered by `QC_NO_SAVE`; `Settings.path` is a process-wide static (`S/Settings.gd:8`). `test_audio` writes and then deletes the real settings file, language choice included (`T/unit/test_audio.gd:134-146`).
3. Web: one IndexedDB `/userfs` per origin shared by all gamo games; isolation relies on a fresh browser context (`T/e2e/play.mjs:12`). `tools/serve.sh` serves the whole `docs/` tree on one origin and a fixed default port 8861 (`QC/tools/serve.sh:7-10`).
4. `.corrupt-<time>` files accumulate and survive reset (`S/SaveStore.gd:560-565,577-580`); F6 writes `user://debug-export.json` natively (`S/Main.gd:872`).
5. `tests/run.sh` runs `--import`, creating `.godot/` inside the checkout (`T/run.sh:51`).
6. `lib.mjs` defaults `PLAYWRIGHT_DIR` to another worktree's install (`T/e2e/lib.mjs:7`).

---

## 9. Assets, animation, audio
- **Three coexisting asset systems**: (a) `assets/art/manifest.json` + `character/corn/ground/props.png` from the deterministic pipeline `tools/art/process.gd` (single source `tools/art/spec.json`, validated by `validate.gd`) — 36 sprites, runtime camera and `chest_canonical` (`QC/design/ART_PIPELINE.md:11-12,56-63`, `S/Atlas.gd:18-22`); (b) `assets/art/pack2.png/json` — 10 robot/machine sprites from Drive pack v02, built by `pack_cells.gd` + `pack2.gd`, merged at load (`S/Atlas.gd:23-29`, `QC/design/ART_PIPELINE.md:95-100`); (c) **GridPack v03**: `assets/art/gridpack/02_tool_icons.png` (512x384, 11 cells of 128) with `tool_icons.json` recording source zip, bytes, manifest version, status "normalized candidates; in-engine validation pending", SHA-256, per-sprite `rect/content_rect/anchor_texels/source_components/source_rect/scale`; verified by `tools/art/check_gridpack.gd` (hash, atlas size, content bounds, margin, no cross-cell bleed) (`QC/tools/art/check_gridpack.gd:1-30`). Used only as Tools-tab card icons through `Hud.ICON_ID` (`S/Hud.gd:1181-1196`).
- **Player sprite**: one facing only; the sheet faces **left** and is mirrored when `sim.facing_right` (`S/WorldView.gd:1038-1042`, `QC/design/ART_PIPELINE.md:6`). Up/down reuse the side art. Frames: idle 4, `walk_a` 4 (the only 8 with chest landmarks).
- **Anchors**: physical root = feet (`anchor`), used for position, shadow, depth band, camera (`S/WorldView.gd:999-1003`); visual registration = chest pocket: `Atlas.chest_offset` shifts the sprite only (`canonical - landmark`, mirrored with the sprite), `chest_point` reports where it is drawn (`S/Atlas.gd:65-88`); a turn's jump is blended out over 0.25 s (`S/WorldView.gd:1043-1054`); the mirrored-rect fix is in `Atlas.dst` (`S/Atlas.gd:47-56`). Facing: commanded screen direction (`S/Sim.gd:149-150`), overridden toward the plant while reaching (`S/WorldView.gd:1040-1042`). Telemetry: `chest`, `vis_off`, `flip`, `gait` (`S/Debug.gd:184`).
- **In-hand tools are procedural**, not sprites: `HandNode._draw` draws arm, hand and one primitive drawing per harvest tool (`pitchfork, knife, boomerang, grenade, cannon, laser, airstrike, giant_bomb`) with hard-coded offsets (shoulder `(+-5,-36)`, reach scaled by `harvest_range`) (`S/WorldView.gd:191-255`). The lean pivots on the chest point (`S/WorldView.gd:172-186`). Pickup tools appear only as FX "pulls" (rake / vacuum) (`S/FxLayer.gd:191-196,379-402`). No grip anchor exists as data.
- **FX shots**: started from the `swing` event's `pattern` (`burst, wave, line, strike, boomerang`) and `boomerang_back`; at most 4 alive; drawn by `_draw_shot` (`S/FxLayer.gd:112-118,183-188,448`). Robots and machines are drawn in `FxLayer` (`_draw_automation :536`, `_draw_machine :617`), pack2 sprites with primitive fallback. Key, gate, sell pad, fence, travel pads are labelled primitive art (`QC/design/ART_PIPELINE.md:86-90`, `S/WorldView.gd:677-955`).
- **Golden reveal**: a catalog plant looks ordinary until cut (`S/WorldView.gd:397`); `golden_drop` -> bounce + gold-tinted ear with a bobbing star (`S/WorldView.gd:96-102,443-445,550-552`); `golden_pickup` -> flight + "+1" (`S/FxLayer.gd:99-101,125-126`); sounds reuse `upgrade` / `key` (`S/Main.gd:61`).
- **Fonts**: engine default + `assets/fonts/NotoSansKR-subset.ttf` (~102 KB, OFL) appended as a fallback of `ThemeDB.fallback_font` (`S/Loc.gd:20,344-355`); built by `tools/build_kr_font.cjs` from every non-ASCII character in `Loc.gd` and `Fmt.gd` (`QC/tools/build_kr_font.cjs:1-25`); `test_loc` fails if a Korean character is missing (`QC/TESTS.md:52`).
- **Audio**: 25 one-shots + `wind_loop.wav`, all synthesised deterministically by `tools/audio/build_sfx.py` (stdlib only, fixed seeds), audited by `tools/audio/audit.py`; credits in `assets/audio/CREDITS.md`. Seven buses declared in `default_bus_layout.tres` (Master, Music, Ambient, SFX, Character, Machine, UI) and never created at runtime (`S/Audio.gd:12-14`, `QC/default_bus_layout.tres:4-34`). Budgeted mix (`BUDGET 0.90`), gesture unlock, positional attenuation NEAR 4 / FAR 22 (`S/Audio.gd:51-65,114-119,169-180`).

---

## 10. Tests
- **`tests/run.sh`**: strict judge — a file passes only with a `PASS` line, no `FAIL`, no `SCRIPT ERROR`, no engine `ERROR:`/`WARNING:`, and no timeout (default 60 s, KILL) (`T/run.sh:18,22-30`); exports `QC_NO_SAVE=1`, `QC_LOCALE=en` (`:15-16`); imports first (`:51`); runs every `tests/unit/test_*.gd` (name filter optional) (`:54-57`); then boots the real main scene for 120 frames with a clean log (`:59-65`); `--selftest` proves the judge rejects five bad fixtures and accepts a good one (`:41-48`, `T/fixtures/`). Kit: `ok/eq/near/finish` (`T/kit.gd`).
- **Unit style**: `extends SceneTree` scripts; most drive `Sim` directly with `set_move` + `step()` loops; some instantiate the real `Main` (`test_main_scene`, `test_fx`, `test_reset`, `test_view_live`, `test_foundation_quality`). 35 files; per-file purpose is tabulated in `QC/TESTS.md:44-78`. The only clean-checkout unit timing in the docs, 54.7 s, is for the 30-file suite of Step 18 ("단위 30/30", `QC/design/HANDOFF.md:14`), not for the current 35 files.
- **e2e (Playwright from outside the repo, real HTTP)**:

| Suite | Covers | Fixture? |
|---|---|---|
| `smoke`, `world`, `art`, `fx`, `audio`, `hud`, `save`, `soak`, `gate_report` | Foundation Gate: canvas/clock/touch, 3,000-plant render budgets, art shimmer, FX pixels and budgets, real Web Audio signal (`audio_tap.mjs`), CDP-touch HUD, IndexedDB persistence and corruption, 150 s growth soak, budgets table | yes (`lib.open`) |
| `step07star` | real-input movement smoothness from the frame trace, walls/corners/gate, focus loss, 700 ms stall, resize, 5 landscape sizes, portrait, debug window, fixture separation | one labelled A/B block |
| `visual_test` (+ `visual_lib`) | >= 10 genuinely consecutive rendered frames; chest pocket measured on pixels by NCC; facing; flicker; turn; reach; HUD | optional `--fixture` placement |
| `play_tutorial`, `play_farm`, `play_upgrades` | fresh natural sessions: tutorial, first sale, 8-10 minutes of farming, real UI purchases | none |
| `play_harvest`, `play_equipment`, `play_tools`, `play_progression`, `play_golden`, `play_talents`, `play_processor`, `play_robots`, `play_frontier`, `play_settings`, `play_reset` | per-step scenarios with labelled fixture setup and real input | labelled (reset A is natural) |
| `soak17` | 30-minute late-game real-time soak | yes |
| `deploy_check` | index -> hashed pack -> `version.json` consistency and size | n/a |
| `capture_fx_demo`, `capture_tool_fx` | evidence capture of tool shapes | yes |

- **`playability_gate.sh`**: `unit`, `deploy`, `step07star`, `visual_fixture`, `visual_phone` (844x390), `visual_natural`, then every `tests/e2e/play_*.mjs` (14 files) — 20 suites, each logged to `$GATE_OUT/<name>.log`, non-zero exit on any failure, environment line with load average printed (`T/playability_gate.sh:20,24-31`). All suites run on the **real clock**; committed session lengths: `play_farm` 717 s, `play_upgrades` 588 s (`QC/evidence/step18/playability/play_upgrades.log:28`, `play_farm.log`). Typical total duration is not recorded anywhere; roughly an hour or more (INFERRED from the scenario lengths).
- **`foundation_gate.sh`**: unit, runner self-test, art validate, audio audit, eight browser suites (`smoke`, `art`, `audio`, `fx`, `save`, `world`, `hud`, `soak`, `:31-38`), then the budgets table (`gate_report.mjs`, `:39`) — 13 `suite` lines in all (`T/foundation_gate.sh:27-39`).
- **Visual frame recording**: `installCapture` wraps `requestAnimationFrame` and copies the canvas in the same task that rendered it, tagged with `window.__qc_frame`; `record(page, n)`; `consecutive(meta)` reports id gaps; `savePngs`; `joinRows` joins trace rows by frame id; `measurePocket` NCC-matches the atlas pocket patch in both mirrorings; `contactSheet` (`T/e2e/visual_lib.mjs:16-47,50-66,80-131,134-167`).
- **Headless tools**: `tools/throughput_curve.gd` (60 s per ladder step, hop fixture, Markdown table), `tools/talent_builds.gd` (three 15-point builds), `tools/balance/{EconomyBot,economy_sim,frontier_projection}.gd`, `tools/qa/stress18.gd` (2 simulated hours, invariants every 300 ticks) (`QC/tools/throughput_curve.gd:1-12`, `QC/tools/talent_builds.gd:1-15`, `QC/tools/qa/stress18.gd:1-7`).
- **Known flaky under host load** (all from issue reports, none from this audit):
  - `play_upgrades` — fewer purchases than required within the wall budget, or movement-smoothness sample (#193 report 2026-12-13; `Progress.md:639`). The suite budgets in wall time (`FARM_MINUTES`, `Date.now`) and asserts `>= 3` purchases (`T/e2e/play_upgrades.mjs:14,147`); dropped ticks under load reduce game progress per wall minute (INFERRED mechanism).
  - `play_equipment` — equipped state after reload differs (save not yet synced) (#191, #192 reports).
  - `step07star` — frame-interval band (#191 report, load ~13).
  - `play_farm` reload check relaxed to "0..2 more" after two failures (#187 report).
  - process p95 > 12 ms on one viewport at load 10-12 (#186 report).

Reusable by Studio as-is vs Corn-specific:

| Reusable (mechanism is game-agnostic) | Encodes Corn assumptions |
|---|---|
| `run.sh` judge + self-test fixtures, `kit.gd` | unit list glob and `QC_*` env names |
| `tools/serve.sh` "prove our file answers" | port 8861 and `/quadrillion-corn/index.html` probe |
| `visual_lib` `installCapture / record / consecutive / savePngs / joinRows` | needs a per-game frame-id hook (`__qc_frame`) and trace; `measurePocket`, `sourceInfo`, `contactSheet` are character/pocket specific (patch 24x18 texels, ground colour `#7a9a2e`) |
| `audio_tap.mjs` (already copied across games per its header) | — |
| `deploy_check.mjs` (shared `deploy-web.sh` layout) | default BASE |
| `gate_report.mjs` + `perf/budgets.json` shape; soak "last third vs first third" method | budget values, scenario |
| `lib.mjs` `open / state / px / tap / check` | bridge names `__qc`, `__qc_dev`, default query, `PLAYWRIGHT_DIR` path |
| `play.mjs` `MouseStick / TouchStick / holdKeys / getTrace` | `ring()` and `walkTo()` need `hud.stick`, `iso`, `debug.player.world`; `motion()` assumes 1x wall speed (`T/e2e/play.mjs:119-139`) |
| headless player pattern (`EconomyBot`) | farm/sell logic |

---

## 11. Build, export, deploy
- Export preset `Web` (`QC/export_presets.cfg:1-36`); `script_export_mode=2`; no custom HTML shell; `canvas_resize_policy=2`.
- `./deploy-web.sh quadrillion-corn` (repo root): `godot --headless --export-release "Web" docs/<game>/index.html` (`deploy-web.sh:41`), content-hash names for engine and pack (`:49-53`), one shared engine in `docs/engine/` (`:55-68,78-85`), runner + stable `index.html` + `version.json` (`:108-186`).
- Verification: `tests/e2e/deploy_check.mjs` against the public URL (`QC/TESTS.md:28`).
- Version rule: patch +0.0.1 per push; shown in the corner label (`QC/design/HANDOFF.md:7`, `S/Main.gd:115`).
- HeyDive registration: not done, owner approval required (`QC/design/HANDOFF.md:24,41`; #195 report).
- A release candidate must set `DEV_BRIDGE = false` together with `BUILD_STAGE` (`S/Defs.gd:80-83`, `T/unit/test_project.gd:36`).

---

## 12. Performance (documented measurements only)
| Metric | Budget (`QC/perf/budgets.json`) | Measured (where) |
|---|---|---|
| Sim step | mean 90 us, p99 400 us (`:9-10`) | 2.5 us mean / 4.6 us p99 early game (`QC/TESTS.md:75`); ~232 us per tick with 20 robots + Frontier (INFERRED from `QC/evidence/step18/stress18.json:41-44`) |
| Godot process p95 | 12 ms (`:11`) | 9.3-11.8 ms across six viewports (`QC/evidence/step18/foundation/budgets.log:5-10`); 15-19 ms late game on a loaded host = over budget (`QC/design/HANDOFF.md:29`) |
| Steady rebuild | 16 ms (`:12`) | 2.6-3.6 ms (same log) |
| Nodes / draw calls / objects / texture | 700 / 400 / 3500 / 64 MB (`:13-16`) | 428-442 / 157-201 / 2558-3227 / 18.8-41 MB (same log) |
| Frame p95, software GL | none (not a phone) | 45-140 ms (same log) |
| Pack | 4096 KB (`:17`) | 2471 KB at Step 18 (`budgets.log:13`); 3,234,036 B at v0.1.12 (`docs/quadrillion-corn/version.json`); +79,376 B from v0.1.10 (3,146,372 B) to v0.1.11 (3,225,748 B), a whole-pack delta for Step 26: the Korean font compressed plus code and strings (`QC/QA_AND_DEBUG.md:15`) |
| Cold start | 20,000 ms (`:18`) | 1034 ms, local server (`budgets.log:13`) |
| Soak growth | 10 % (`:19`) | nodes 0.0 %, objects 1.7 %, texture 0.0 % over 150 s (`budgets.log:12`) |
| Save size, full plot | 6000 B (`:20`) | "< 6 KB" (`QC/TESTS.md:74`) |
| Chunk build / ledger op | 6 ms / 150 us (`:21-22`) | 0.31 ms / 38 us (`QC/TESTS.md:75`) |
| Telemetry on vs off | < 1.5 ms (`T/e2e/step07star.mjs:336`) | +0.2-0.4 ms (#186 report) |
| Invariant check | — | ~3.5 ms native on a cleared farm (`S/Sim.gd:1325-1326`) |
| Events per tick, worst case | < 400 (`T/unit/test_tool_adversarial.gd:134`) | — |
| JS heap | — | one step 16 -> 69 MB during the 30-minute soak, cause unknown (`QC/design/HANDOFF.md:28`); the time, ~20 min, is from the samples in `QC/evidence/step17/soak17.json` (`heap_mb` 16.3 at t = 1204 s, 68.9 at t = 1223 s) |

Environment for all browser numbers: AMD Ryzen 7 H 255, headless Chromium, software GL, shared host; no phone was measured (`budgets.log:1`, `QC/design/HANDOFF.md:21`).

---

## 13. Known defects, limitations, open-issue gaps

### 13.1 Open issue #188 — Step 20, Drive asset integration (OPEN)
Latest report: comment of 2026-12-13T09:55:44Z (v0.1.4, commit 94f82f12). Its own gap list, verbatim:
> ### 보류·공백 (정직하게 미완)
> - 울타리·문(충돌 정렬 선 벽), 4방향 농부(Step 19 유지), 도구·바구니·나무·장식·지면(팩 지면은 등각 사전 투영 타일이라 탑다운에 부적합)은 교체하지 않았습니다.
> - 팝콘 가동 프레임이 FxLayer에서 그려져 플레이어를 가릴 수 있습니다.
> - 로봇·팝콘 처리의 10프레임 연속 검증은 아직 만들지 않았습니다.
> - 위 공백이 수락 기준을 충족하지 못하므로 이슈를 닫지 않고, 후속 Step(#193 고정 격자 에셋 팩 통합)과 함께 추적합니다.

Gloss: fence/gate, four-direction farmer, tools/basket/trees/decor/ground not replaced; the popcorn "working" frame is drawn in `FxLayer` and can cover the player; no 10-consecutive-frame verification of robots or popcorn processing exists. (The other comment, 2026-12-13T02:07:41Z, only queues Steps 21-24.)

### 13.2 Open issue #192 — Step 24, spectacle / balance / visual gate (OPEN)
Report of 2026-12-13T21:15:21Z (v0.1.8, commit 1656c616), verbatim:
> ### 아직 못 한 것 (그래서 종료하지 않음)
> - 선택적 카메라 흔들림·모션 감소, 도구별 전용 효과음(기존 소리 재사용), 황금 발견 전용 VFX 재검토·사전 단서 점검, 단계별 전/후 스크린샷 시트와 모든 도구의 정식 10프레임 시트(Step 23의 fx_demo 프레임만 있음), 세 재능 빌드의 시각 검증 재수행, 방향/가슴 앵커 재검증, 오프스크린 로봇 수·p95/메모리 정식 측정.
> - 후반(laser 이후) 투자 회수가 업그레이드 0 기준으로 여전히 수백 분 — Corn Price 업그레이드·로봇·Frontier 곱셈은 이 표에 없음. 줍기 병목 때문에 도구가 올라도 ears/min이 선형이 아님.
> - 사람이 느끼는 재미, 실기기 시험 없음.

Same report: the full gate ran once with 16 pass / 1 fail (`play_equipment` reload check under load ~12, not re-verified in a gate after the wait was lengthened). Follow-up of 2026-12-13T23:52:00Z confirms the public build at v0.1.10 and states:
> 위 보고의 미완 항목(카메라 흔들림·전용 효과음·황금 VFX 재검토·전후 시트·실기기)은 그대로라 이슈는 열어 둡니다.

Gloss: optional camera shake / reduced motion, per-tool sounds, golden-discovery VFX review and pre-harvest cue check, before/after sheets and formal 10-frame sheets for every tool (only `fx_demo` frames exist), re-run of the three talent-build visuals, direction/chest-anchor re-verification, formal off-screen robot count and p95/memory measurement are all not done; late-ladder payback is still hundreds of minutes at upgrade level 0; no human or handset evaluation.

### 13.3 Open issue #193 — Step 25, fixed-grid asset pack (OPEN)
Report of 2026-12-13T23:52:01Z (v0.1.9-0.1.10, commits c1a7ab91 / 443e6cb1), verbatim:
> ### 미채택/미완 (그래서 종료하지 않음)
> - `03_handheld_tools`/`04_large_tools`(월드 스프라이트): 손 잡는 지점(grip), 방향, 구워진 효과가 주석되지 않았고 Step 19 가슴 앵커와의 정합이 필요 — 기존 절차적 손 그림/효과(Step 23) 유지. 캐릭터 포즈 후보(바구니 구움·방향 미검증), `05_crop_states`(흙 구움), 투영 타일(참고 전용), 로봇·공장·물류·건물·소품·FX 시트는 검증/통합하지 않음(현재 에셋 유지).
> - 월드 스케일 검증(카테고리별 960x540 대비)과 10프레임 시퀀스는 아이콘(UI)에 한정되어 변경된 애니메이션이 없음. 실기기 시험 없음.
> - 다음 단계 제안: 핸드헬드/대형 도구 grip·방향 주석 → 월드 스프라이트 교체(10프레임 검증), 로봇 시트 재패킹.

Same report: gate 16/17, `play_upgrades` failed under load and passed alone. Gloss: only the 11-cell tool-icon sheet was adopted (UI); handheld/large tool world sprites, character poses, crop states, robots, factory/logistics/buildings/props/FX sheets are not validated or integrated; world-scale validation and 10-frame sequences exist only for the icons. (Comment of 2026-12-13T15:15:57Z only queues Steps 26-27.)

### 13.4 Other documented unresolved items
| Item | Status | Evidence |
|---|---|---|
| `save.mjs` 21/22: engine console error `Parse JSON failed` in the damaged-save scenario | reported as pre-existing (also on 0.1.10), "원인 미해결" | `QC/QA_AND_DEBUG.md:18`; #194 and #195 reports. **INFERRED cause**: `write_atomic` inspects the existing main file with `JSON.parse_string` (`S/SaveStore.gd:526`), the very call whose error printing the decoder avoids on purpose (`S/SaveStore.gd:77-84`); after a `corrupt` load the damaged main file is still in place (quarantine copies, `:560-565`), and the suite's next step changes area and forces a save (`T/e2e/save.mjs:103-105` -> `S/Main.gd:164,614-615`), so that write prints the engine error and the final "no console errors anywhere" check fails (`T/e2e/save.mjs:133`). The call was added with the Step 21 `.legacy.bak` logic (`S/SaveStore.gd:525-528`); `save.mjs` was 22/22 before that (#186 report). A real player would get the same one-off console error on the first autosave after a corrupt load |
| IndexedDB sync lag: a save can be lost if the tab reloads/closes ~1-3 s later | real, documented, mitigated only by waits | `QC/design/SAVE_AND_STATE.md:35`; #173, #195 reports |
| Delete race logs "Failed to save IDB file system" once; closing the tab within ~100 ms of the erase untested; no multi-tab guard without `BroadcastChannel` | documented | #195 report; `QC/QA_AND_DEBUG.md:6` |
| `play_upgrades` / `play_equipment` / `step07star` instability under host load | documented, passes alone | section 10 |
| JS heap one-off step 16 -> 69 MB | cause unknown | `QC/design/HANDOFF.md:28` |
| Late-game CPU 15-19 ms vs 12 ms budget on a loaded host | open | `QC/design/HANDOFF.md:29` |
| No up/down art (side art reused); placeholder primitives for fence, gate, key, sell pad, in-hand tools, tool FX | open | `QC/design/CURRENT_STATE.md:44`, `QC/design/ART_PIPELINE.md:86-93` |
| No real handset test, no human evaluation, Korean copy unreviewed, HeyDive unregistered | open | `QC/design/HANDOFF.md:21-24`; #195 report |

### 13.5 Found by this audit (all INFERRED from code; none executed)
1. **In-place reset is not a fresh Sim**: `adopt()` does not reset `swings`, `hits`, `whiffs`, `pickups_auto`, `sales`, `purchases`, `wasted_damage`, `corrections`, `_full_notice`, `proc_cd`, `auto_work`, `golden_robot_notes` (`S/Sim.gd:1466-1532`). After a reset the Shockwave/Finale phase continues from the old `swings` (`:929-934`) and the "FULL" notice is suppressed until `tick` passes the old absolute `_full_notice` (`:1102-1103`). `test_reset` compares payload JSON and `state_hash`, which contain none of these (`T/unit/test_reset.gd:208-240`).
2. **Migration disclosure is lost on a real load**: `migration_note` and `legacy_converted` are set on the staged Sim (`S/Sim.gd:447`, `S/SaveStore.gd:485`) but `adopt` does not copy them, so `debug.golden.migration` / `legacy_converted` stay empty in the live game (`S/Debug.gd:210`).
3. **Off-area robot drops reach the view**: `cut_plant` emits `drop` for any area (`S/Sim.gd:200,204`), robot pickups emit `pickup` only for the player's area (`S/Sim.gd:252-253`); `WorldView.on_event` adds an ear item for every `drop` without an area check (`S/WorldView.gd:543-547`), and `FxLayer` spends a bounce slot on it (`S/FxLayer.gd:82-83`). Items for other farms accumulate until the next `sync_ears()` (`S/WorldView.gd:419-434`); `ears_drawn` telemetry is inflated.
4. **`state_hash()` is coarse and possibly order-sensitive across a load** (section 4).
5. **Background checkpoint depends on a frame running after the hide event** (`_poll_web` is called from `_process`, `S/Main.gd:161,522-527`); for a really hidden tab (rAF stopped) the save happens only on return.
6. **Doc drift**: `QC/TESTS.md:93,122-123` (old two-tap reset; "not yet built" list), `QC/design/SAVE_AND_STATE.md:31,36` (old reset; "older schemas refused"), `QC/design/QA_AND_DEBUG.md:20-21`, `QC/design/CURRENT_STATE.md:3` (header says "Step 07*"), `S/Main.gd:5-7`, `S/Hud.gd:383`, `S/Defs.gd:6` (missing `tools/dump_defs.gd`), `S/Debug.gd:31`.

### 13.6 Representative historical defects (closed issues)
| Defect | Issue | Root cause / fix |
|---|---|---|
| Movement looked like teleporting | #186 (Step 07*) | 30 Hz `sim.pos` drawn without interpolation: per-frame travel ratio 0.00-1.49 (42 fps) and 0.58-1.79 (26 fps); fixed with `prev_pos` + `render_pos(alpha)` -> 0.99-1.01. No state/collision/hash test could see it |
| Character faced the wrong way; mirrored sprite 64 px off its feet | #187 (Step 19) | sheet faces left but docs/code assumed right; negative-width rect keeps `position` as the left edge (`Atlas.dst`); found by the first 10-frame visual test |
| Idle/walk flicker at 60 Hz | #187 | state decided by "did a tick move this frame"; replaced by rendered-distance gait + 0.12 s hold |
| Chest-anchor drift between frames and on turns | #187 | pocket landmark registration + 0.25 s turn blend; residual 0.03-0.5 px RMS |
| Ten-consecutive-frame QA harness | #187 | rAF wrapper + strict frame-id continuity + NCC on pixels |
| Stale band drawing (cut plants still standing on screen) | #175 era, `Progress.md:623` | band signature ignored chunk list changes |
| Hauler rested forever holding goods after a refused sale | #184 (Step 18) | found by `test_adversarial` |
| Robots born outside the fence; Sim<->Robots reference cycle leak; 1 mm save rounding mismatch; straight-line collectors circling the crate for hours | #182, #183 | fixed (hover, `WeakRef`, mm grid) (`S/Robots.gd:19,245-252`) |
| Save race: pending autosave could write the old game back during reset | #195 (Step 27) | `_reset_gate`, IndexedDB-verified completion, stale-tab guard |
| `JSON.parse_string` printing engine errors on damaged saves | #173 (Step 07) | decoder switched to `JSON.new().parse` (one call site remains, 13.4) |
| Zero-radius polygon console error on the public build | #192/#193 follow-ups | fixed in v0.1.10 |
| Art ingestion (GridPack) partial | #193 | icons only |
| GPU / memory | #183, #184 | 30-minute soak: nodes +0.7 %, engine static memory 0 %, JS heap one-off step; plank polygons once pushed draw calls to 570 (> 400) and were replaced by lines (#186) |

---

## 14. Studio adoption assessment

### 14.1 Candidate capabilities
| Capability | Class | Notes |
|---|---|---|
| Command schema, discovery, ack with applied tick | common | Corn's Sim-side purchase/equip/talent calls return `bool` (`respec()` an `int`; `set_move` is `void`), but the `Main._on_*` handlers and `_reset_game` return `void` and discard the result (section 6, item 4) |
| Corn command set (move per tick; buy/tool/talent/respec/robot/frontier; panel/tab/settings/locale/mute; reset) | adapter-specific | wraps `Main._on_*`, `Hud.set_*`, `Loc.set_locale`, `Audio.set_muted` |
| Universal game clock contract (1x production, exact-tick Nx, step, pause, effective-rate report) | common | — |
| Corn clock strategy (replace the inline accumulator; keep cap + drop as the 1x strategy) | adapter-specific | one seam, `S/Main.gd:126-142` |
| Presentation-clock shim (FX, camera, HUD pulses, audio cooldowns) | adapter-specific, pattern common | ~11 `Time.get_ticks_msec` draw/cooldown sites + `_delta` fan-out |
| State inspection transport | common | Corn schema = `snapshot()` + `Debug.block()` (adapter mapping) |
| Canonical state hash (sorted keys, full state incl. transients) | common contract, adapter-specific field list | `state_hash()` stays for legacy tests |
| Full snapshot / restore (in-memory, all fields) | adapter-specific | not the save file |
| Save-file load/migration checks on isolated copies | game-specific | schema 1..12 path |
| Deterministic replay (tick-addressed command log + checkpoints) | common | Corn: exact per platform from a fresh Sim |
| Consecutive-frame capture + frame-id join | common (`visual_lib` core) | per-game hook `__qc_frame` |
| Chest-pocket / facing pixel measurement | game-specific | — |
| Strict runner judge, self-test fixtures, budgets file, soak method, deploy check, audio tap | common | section 10 |
| Scenario / fixture injection (areas, money, robots, Frontier, tools, golden) | adapter-specific (definitions game-specific) | today web-only string bridge |
| Economy tools (throughput curve, talent builds, EconomyBot, Frontier projection) | game-specific | callable through the adapter |
| Robots / talents / processor / Frontier / golden-catalog inspection | game-specific data through the adapter | already in `Debug.block()` |
| Reset (isolated profiles only) | adapter-specific | cross-tab guard is game-specific |
| Asset / provenance inspection (three manifests) | adapter-specific now; common format later | procedural art has no asset identity |
| Live authoring of balance data (`Defs` consts) | defer | needs a source-level draft copy + relaunch, or a data-file refactor |
| In-hand tool sprites, grip anchors, directional character art | defer | #193 content, not built |
| Camera shake / reduced motion, per-tool SFX | defer | #192 content, not built |
| Offline progress | defer / n.a. | game has none by design |

### 14.2 Do the open-issue gaps block Studio migration? (assessment)
| Gap | Blocks the clock/command adapter? | Why |
|---|---|---|
| #188 fence/gate/farmer/tools/ground art not replaced | No (independent art) | No code path depends on it |
| #188 popcorn working frame can cover the player | No, but it is a known visual defect that any pinned visual baseline will contain | depth order in `FxLayer` |
| #188 no 10-frame verification of robots / popcorn | **Blocks any "baseline visuals match" claim for those interactions** — there is no certified baseline to match | evidence gap, not code |
| #192 formal 10-frame sheets for all tools, talent-build visuals, anchor re-verification | Same: only `fx_demo` fixture frames exist, so a Studio baseline for tool tiers would be the first, uncertified one | evidence gap |
| #192 off-screen robot count / p95 / memory not formally measured | **Relevant to Step 28**: there is no accepted performance baseline for the late game to judge 10x/20x cost against (only loaded-host numbers) | measurement gap |
| #192 balance (late payback), camera shake, per-tool SFX, golden VFX review | No; but each, when done, changes `Defs`, events or adds a time consumer, invalidating pinned replays/visuals — sequencing risk, and any new shake/FX must use the presentation clock | content |
| #193 handheld/large tool world sprites, grip/direction annotation, robots repack, world-scale validation | No for clock/commands; **blocks an "asset/animation authoring" capability for in-hand tools** because they are procedural code without data | content |
| Shared: no handset, no human evaluation | No | independent |

Independent of those issues, the real migration prerequisites are in the code: the clock seam, tick-addressed commands, full snapshot, canonical hash, storage isolation (14.3).

### 14.3 Top obstacles to exact-tick 10x/20x, deterministic replay, snapshot/restore and command-driven legal input
| # | Obstacle | Evidence | Minimal-intrusion approach |
|---|---|---|---|
| 1 | Wall-clock accumulator fused into `_process`, cap 8, lossy drop; max 8 x fps | `S/Main.gd:126-142`, `S/Defs.gd:24-28` | Extract `_run_ticks(n)` and make the tick source a strategy object: default = today's code byte-for-byte (tests `test_main_scene.gd:20-24`, `step07star.mjs:169-170` keep passing); Studio strategy = integer tick budget with backlog, per-frame budget bounded by measured step time, zero drops, effective-rate counter |
| 2 | Presentation runs on engine `delta` and raw wall msec; sim on wall usec | `S/Main.gd:153-163`; `S/WorldView.gd:97,208`; `S/Hud.gd:360,451,454,871,972,1011,1060,1209,1247`; `S/Audio.gd:107`; `S/FxLayer.gd:291` | Pass `presentation_dt = ticks_run x TICK` (plus alpha delta) into `view.update / fx.update / hud.refresh`; route the listed `Time.get_ticks_msec()` reads through one `PresClock.now_msec()`; leave safety/input guards (`S/Hud.gd:483-507,540,698`) and reset waits on wall |
| 3 | Visual state breaks with many ticks per frame: teleport guard, camera lag, band throttle, single-tick interpolation | `S/WorldView.gd:76,642-647,1007-1011`; `S/CameraRig.gd:11,20-21`; `S/Main.gd:152` | Declare fast-forward presentation non-authoritative; take visual evidence in slow/step mode (1 tick per frame, frozen presentation clock); optionally `camera.snap` and `sync_ears()` after a burst |
| 4 | Commands have no tick address or durable log; UI commands mutate the Sim at event time | `S/Main.gd:104-109,135,220-261,395-402` | Command queue keyed by tick; apply between ticks inside the tick loop; record `{tick, command, args, result}`; replace the single `_dev_move` slot (`S/Main.gd:36,396`) with the per-tick movement queue |
| 5 | Fixture bridge: web-only, level-triggered string, no ack, direct field writes | `S/Main.gd:545-551,575-700` | Adapter transport with queued, acknowledged, tick-stamped commands; tag each as `legal` (goes through Sim commands) or `fixture` (state injection), keep the `?qa=fixture` gate semantics |
| 6 | Save payload is lossy for exact resume (transients dropped, mm quantisation, `swings` unsaved) | `S/SaveStore.gd:25-62,39,59,250-251`; `S/Sim.gd:79-92,1487-1496,1524` | Snapshot = adapter-level capture of every Sim/World/Robots/Frontier field (deep copy; relink `robots.sim` / `frontier.sim` as `adopt` does, `S/Sim.gd:1504-1507`), then resync presentation exactly as `_load_game` does (`S/Main.gd:290-292`). Keep SaveStore for the save-compat gate only |
| 7 | `state_hash()` coarse; dictionary order differs after load | `S/Sim.gd:1576-1577`; `S/SaveStore.gd:67` | Studio canonical hash over a sorted-key serialisation of the full snapshot; report both hashes |
| 8 | In-place `reset()` / `adopt()` keep session counters | `S/Sim.gd:1466-1532` | Replays start from a new `Sim` instance (or the adapter zeroes the listed fields); flag as a game defect to fix under its own issue |
| 9 | Sim depends on presentation config and on float/trig; balance is `const` | `S/Sim.gd:136-137`; `S/Iso.gd:18-30`; `S/Defs.gd` | Put the hashes of `manifest.json` and `Defs.gd`, engine build and platform into every replay/snapshot header; claim exactness per platform only; authoring = draft source copy in an isolated worktree + relaunch + rollback |
| 10 | Observation and bots are wall-paced: 10 Hz publish, 30-tick invariant cache, `walkTo` timing, wall budgets, IndexedDB sleeps | `S/Main.gd:168-171`; `S/Sim.gd:1327-1331`; `T/e2e/play.mjs:85-113`; `T/e2e/play_upgrades.mjs:14,147`; `T/e2e/save.mjs:56,75` | "Run N ticks, then publish, ack with tick" stepping; invariants on demand; scenario budgets expressed in ticks; keep storage waits on wall |
| 11 | `dropped_ticks` mixes stalls, hidden-tab time and start-up time | `S/Main.gd:80,140-142,859` | Under the Studio strategy keep separate counters (`dropped` must stay 0; `skipped_hidden`, `startup_banked` reported apart); reset `_last_usec` on visibility return in QA mode |
| 12 | Storage isolation: shared origin, no save-path override, settings not gated | `QC/project.godot:13-15`; `S/Main.gd:41-45,120`; `S/Settings.gd:8`; `T/unit/test_audio.gd:143-146` | Adapter sets `main.save_path` and `Settings.path` before `add_child`; browser runs only in fresh contexts on a dedicated origin/port; never the owner's profile |

### 14.4 Verdict per subsystem
| Subsystem | Exact-tick 10x/20x | Deterministic replay | Snapshot / restore | Command-driven input | Verdict |
|---|---|---|---|---|---|
| Sim core (ledger, schedulers, processor, golden, talents) | ready (tick-pure) | exact per platform | needs adapter capture (transients) | ready (Sim commands return results; the `Main` handlers discard them, section 6) | **strong**; smallest gap of any subsystem |
| Movement / collision | ready | exact per platform, tolerance across platforms | exact only from in-memory capture | per-tick vector | strong, float caveat |
| Robots | ready | exact (mm grid) | save drops `stuck/age`; adapter capture exact | hire/upgrade commands | strong |
| Frontier | ready (integer accumulators) | exact per platform | saved almost fully; rate cache recomputed | two commands | strong |
| Clock driver (`Main`) | **not supported today** (cap 8, drop, wall-coupled) | n.a. | n.a. | n.a. | needs the one seam (obstacle 1); blocker for Step 28 |
| Input / HUD | n.a. | pointer-level replay possible via `Hud.rects()` | UI state not captured (panel, tab, modals) | needs the command queue | medium |
| WorldView / FxLayer / camera | degrades above ~5-10 ticks per frame | unsupported (wall-time inputs) | rebuildable from Sim (`enter_area`, `sync_ears`) | n.a. | presentation-only; evidence in slow/step mode |
| Audio | bounded but not comparable to 1x | unsupported | stateless enough (`stop_voices`) | mute/volume | leave on wall clock |
| Save / settings | wall-operational | n.a. | robust for compatibility, lossy for exact resume | reset is adapter-gated | strong for its purpose; isolation work needed |
| Debug / telemetry | publish cadence and invariant cache need tick awareness | trace has per-frame `ticks`/`dropped` | n.a. | n.a. | strong observation base (schema 1) |
| Fixture bridge | n.a. | n.a. | n.a. | web-only, unacknowledged | replace transport, keep the gate |
| Tests | 1x wall-clock by design | unit determinism tests exist | round-trip tests single-area only | real-input e2e reusable | reusable core + Corn-specific scenarios |

Bottom line: the authoritative simulation is already tick-pure, RNG-free and runs 144x headless; the work for Studio is concentrated in `Main.gd` (clock seam, command queue, transport) and in separating the presentation clock — not in the game rules.

---

## Errata (applied 2026-12-14 after review by a separate agent context)

Source of the corrections: `../REVIEW_STEP00.md` (findings R-11, R-14 c–f and i, R-26, omission O-1; sampling log 3.1). Every row was re-checked against the checkout at `427335f8` before the text was changed; nothing was run (no Godot, suite or server). "Old line" is the line in this file before the correction. `QC/` = `quadrillion-corn/`, `S/` = `quadrillion-corn/scripts/`.

| # | Review item | Where (section / old line) | Was | Now | Verified against |
|---|---|---|---|---|---|
| 0 | task instruction | header comment, line 7 | "Reproduced here unedited except for this header." | "Corrected on 2026-12-14 after the review by a separate agent context …"; the pointer to `../AUDIT.md` kept on its own line | — |
| 1 | 3.1 row 8 (drift), R-26 | §2.4, line 73 | `audio.listener` set at `:183` | `:182` | `S/Main.gd:179-182` |
| 2 | 3.1 row 12, R-26 (agent only: upheld) | §3.1, line 125 | `Engine.time_scale` "would speed up every presentation consumer in 3.3" | only the consumers that read engine `delta`; the wall-millisecond consumers (rows 14-18, 22-23) would not change. Still INFERRED | `grep -n get_ticks_msec S/*.gd`: `Hud.gd:360,451,454,483-507,540,645-674,698,871,972,1011,1060,1209,1247`, `Audio.gd:107`, `WorldView.gd:97,208` |
| 3 | 3.1 row 13, R-26 (agent only: upheld) | §3.1, line 129 | ticks dropped "at 20x on any device" | below 75 fps only (20x needs 600 ticks/s, the cap gives 8 x fps); none dropped at 75 fps or more | arithmetic on `S/Defs.gd:24-28` and `S/Main.gd:133-142` |
| 4 | follows from row 3 | §3.3 table row 1, line 176 | "Cap + drop make 20x impossible and 10x fragile" | impossible below 75 fps (20x) and below ~38 fps (10x); "cannot be guaranteed" | same arithmetic |
| 5 | 3.1 row 19, R-14 c (agent only: upheld) | §3.3 table row 21, line 196 | event-forced saves happen "next frame … every trigger writes synchronously inside the frame" | same frame, one write: `_dispatch` only sets flags, the autosave check later in the same `_process` call writes once; no debounce across frames | `S/Main.gd:139,163-166,196,200,202,204,295-303,527` |
| 6 | 3.1 row 25, R-14 d (agent only: upheld) | §6, line 259 | "modals and reset also release the four move actions" | Settings, the reset confirmation and the reset do; the Upgrade panel (`set_panel`) does not | `S/Hud.gd:388-391,396-407,410-420,694-696,724-725`; `grep -n _release_moves S/Hud.gd` gives 388, 402, 696, 725 |
| 7 | R-11, 3.1 row 26 | §6 item 4, line 265 | "the Sim's boolean result (every Sim command already returns one)" | per call: `buy`, `buy_tool`, `equip`, `unequip`, `learn`, `forget` and the Robots/Frontier purchases return `bool`; `respec()` returns `int`; `set_move` returns `void`; the six HUD-facing handlers in `Main` are `-> void`; the five `_on_*` handlers discard the result and `_reset_game` reports through `_reset_done(ok)` | `S/Sim.gd:124,472,504,518-529,1214,1252,1269,1285`; `S/Robots.gd:101,125`; `S/Frontier.gd:74,84`; `S/Main.gd:220-261,311` |
| 8 | R-11, 3.1 row 26 | §14.1 first row, line 502 | "Corn handlers already return booleans" | Sim-side calls return results; the `Main._on_*` handlers and `_reset_game` return `void` and discard them | as row 7 |
| 9 | follows from R-11 | §14.4 "Sim core" row, line 558 | "ready (commands return results)" | "ready (Sim commands return results; the `Main` handlers discard them, section 6)" | as row 7 |
| 10 | 3.1 row 37, R-14 e | §10, line 352 | "35 files … Clean-checkout unit run: 54.7 s" | 54.7 s is the 30-file suite of Step 18, not the current 35 files | `QC/design/HANDOFF.md:14` ("단위 30/30 … 54.7초"); 35 files counted in `QC/tests/unit/` |
| 11 | 3.1 row 39, R-14 f | §10, line 367 | foundation gate has "nine browser suites, budgets" | eight browser suites, then the budgets table (`gate_report.mjs`); 13 `suite` lines | `QC/tests/foundation_gate.sh:27-39` |
| 12 | 3.1 row 41, R-26 (agent only: upheld) | §12, line 411 | "+79,376 B for the Korean font" | whole-pack delta v0.1.10 → v0.1.11 (font compressed, plus code and strings) | `QC/QA_AND_DEBUG.md:15` |
| 13 | 3.1 row 42 (drift), R-26 (agent only: upheld) | §12, line 419 | heap step "at ~20 min" cited to `HANDOFF.md:28` | the step is in `HANDOFF.md:28`; the time is from the soak samples (16.3 MB at t = 1204 s, 68.9 MB at t = 1223 s) | `QC/design/HANDOFF.md:28`; `QC/evidence/step17/soak17.json` (`samples[].heap_mb`) |
| 14 | R-14 i, O-1 | §8, new first bullet (before old line 318) | the custom user directory was not stated | `use_custom_user_dir=true`, `custom_user_dir_name="quadrillion-corn"`; native `user://` is `~/.local/share/quadrillion-corn/` | `QC/project.godot:12-15`; no other `project.godot` sets it (`grep -rn custom_user_dir`); directory listing of `~/.local/share/quadrillion-corn/` on 2026-12-14; the baseline sandbox holds `xdg/data/quadrillion-corn/` beside `xdg/data/godot/` |
| 15 | 3.1 row 23 (unverifiable) | §4 and §13.5 #4 | `state_hash()` may be order-sensitive across a load | unchanged; not verified (needs execution); it was already marked INFERRED | — |

Review claims not upheld: none for this appendix.
