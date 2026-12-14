<!--
Provenance (GAMO Studio Step 00, issue #196)
- Subject: Momonium and Momonium Fun Lab.
- Produced 2026-12-14 by a separate read-only audit agent (Claude Fable 5.2 subagent, own context) against
  commit 427335f8. The agent ran no game, test, export or server; it read source, docs and GitHub issues.
- Claims marked INFERRED are reasoning from code, not observation. Measured baselines are in ../BASELINES.md.
- Corrected on 2026-12-14 after the review by a separate agent context (../REVIEW_STEP00.md); every change is listed in the Errata section at the end of this file.
- Synthesis and decisions: ../AUDIT.md.
- Line numbers refer to commit 427335f8 and will drift.
-->

# Momonium + Momonium Fun Lab — technical audit for GAMO Studio

Checkout `/home/merti/Workspace/gamo-studio-wt` @ `427335f8`. READ-ONLY: nothing was run (no Godot, tests, exports, servers); every number below is read from source/docs or counted with grep/wc.
Path convention (relative to repo root): **`M/` = `momonium/`**, **`X/` = `momonium/experiments/`**. `file:line` after a claim is its evidence. **INFERRED** = reasoning that no single line states and that was not executed.

---

## 1. Identity (main game)

| Item | Value | Evidence |
|---|---|---|
| config/name, version | `Momonium`, `0.85.0` (frozen since 2026-11-03, roadmap paused, not deleted) | M/project.godot:11,15; M/README.md:3-4; M/PROGRESS.md:8 |
| Engine / renderer | Godot 4.7.stable, GL Compatibility (desktop+mobile) | M/README.md:18; M/project.godot:14,37-38 |
| Viewport / stretch | 720×1280 portrait, window override 405×720, `canvas_items` + `expand`; landscape windows get UI ×1.3 via `content_scale_factor` with camera zoom compensated | M/project.godot:20-26; M/src/app/main.gd:1348-1361 |
| Main scene | `res://scenes/main.tscn` = one `Node2D` with `src/app/main.gd` (`unique_id=1001`); the whole tree is built in code | M/project.godot:13; M/scenes/main.tscn:5-6; M/src/app/main.gd:138-518 |
| Autoloads | **None** (enforced by a test) | M/project.godot (no `[autoload]`, file ends :45); M/tests/unit/test_architecture.gd:29-32 |
| Physics tick | No `[physics]` section → engine defaults; **0** `_physics_process`, **0** physics nodes/APIs in `src` | M/project.godot; grep counts (§4) |
| Input setting | `emulate_mouse_from_touch=true` (router filters the emulated copies) | M/project.godot:30-33 |
| Export presets | Web (custom shell `res://web/shell.html`, no threads, excludes `tests/ tools/ design/ web/`, includes data JSON) and Android (`build/android/momonium.apk`) | M/export_presets.cfg:3,11-12,26,30,40,49 |
| Code size | 350 `.gd`, 50,920 lines outside the Lab: `src` 121 files/24,794; `tests` 131/19,729; `tools` 98/6,397. (The "435" in the brief is the total *including* the Lab's 85 files/13,637 lines.) | `find … -name '*.gd'`, `wc -l` |
| Biggest file | `M/src/app/main.gd` 2,267 lines (composition root + frame loop + 76 bridge queries) | `wc -l`; grep count of `bridge.register_query(` |
| Tests | unit 70 files / 526 cases; integration 58 / 365 → **891** headless cases (= "check.sh 891" at Step 100); E2E 83 spec files, 149 `test(` declaration lines (plus 17 conditional `test.skip(` calls inside test bodies; the two together are the 166 first written here) × 2 projects | grep `^func test_`; X/TRACKS.md:385-387 |
| Data | `M/data/{balance,buildings,research,items,recipes,letters,art,store}.json` + `i18n/`; closed table list (an unlisted file fails a test) | M/src/data/game_data.gd:14-16 |
| Publish | GitHub Pages `docs/momonium/`; launch page; demo islands `?demo=full|large` | M/README.md:9 |

---

## 2. Architecture (main game)

**One-sentence model** (the project's own): "the simulation does not know the screen, the screen only reads the simulation; one way to change (command), one way to tell (bus), one way for time to pass (scheduler)" — M/design/ARCHITECTURE.md:3-15.

- **Authoritative state** = `Simulation` (`RefCounted`, no nodes): owns `GameData`, `SimClock`, `Scheduler`, `EventBus`, and 19 `SimSystem`s in a fixed order that is "part of the rules" — M/src/sim/simulation.gd:4-13,22-25,42-49; M/src/sim/system_registry.gd:9-34. Each system owns its slice and implements `handled_events/handle_event/handled_commands/execute/on_day_started/save_state/load_state` — M/src/sim/sim_system.gd:27-60. Systems hold the sim weakly — sim_system.gd:12-20.
- **Layering is tested**: logic folders (`core data sim world buildings economy progression research persistence agents power community analytics prestige`) may not reference presentation — M/tests/unit/test_architecture.gd:7,13-27; M/design/ARCHITECTURE.md:39-41.
- **Commands**: `sim.execute({type,…}) -> {ok, reason, …}`; `reason` is an i18n key; duplicate claims assert — simulation.gd:84-94,186-195; M/src/core/sim_result.gd:4-18; JSON-tolerant field readers M/src/core/cmd.gd:4-28. Registered types (23): `land.buy`; `building.{tap,place,cancel,variety,recipe,priority,refit,demolish}`; `momo.{hire,assign,unassign,move,pin,watch,route}`; `research.{start,allocate,profile_save,acknowledge}`; `mail.read`; `tier.promote`; `prestige.welcomed` — M/src/world/land_system.gd:22; M/src/buildings/building_system.gd:74; M/src/agents/momo_system.gd:82; M/src/research/research_system.gd:123; M/src/agents/mail_system.gd:45; M/src/progression/tier_system.gd:24; M/src/prestige/prestige_system.gd:58. 31 `execute` call sites in `src` (views, drag, bridge, demo builders).
- **Event bus**: one `EventBus` per `Simulation` (not an autoload), a single signal `emitted(type: StringName, payload: Dictionary)`, plain-data payloads — M/src/core/event_bus.gd:4-15. 55 distinct event types emitted; 29 subscribers, of which **10 are sim systems themselves** (progression, power, community, goal, research, jobs, journey, mail, momo, analytics) — grep of `bus.emit(&"…")` and `bus.emitted.connect`; e.g. M/src/agents/momo_system.gd:87,92-110; M/src/agents/job_system.gd:70. So the bus is also an in-sim coupling path (listener order = registration order → deterministic, but load-bearing).
- **Services** (presentation side, created in `main.gd`): `SaveService`/`SaveMigration`/`OfflineProgress` (static, logic layer), `SettingsStore`, `AudioService` (Node), `WebBridge`, `WebLifecycle`, `WebStorage`, `PlaySession`, `LocaleService`, `PremiumStore`/`Storefront` (no purchases exist) — M/src/app/main.gd:9,82-124,433-436; M/src/app/local_data.gd:14-16.
- **Job system**: event-driven, never polled; dispatch on building idle / Momo arrival / morning / edits; routes `order strict nearest rows zigzag zone auto` — M/src/agents/job_system.gd:4-52; M/src/agents/momo_system.gd:42-51.
- **Data-driven**: all numbers in JSON, read via `get_int/get_float`, validated on load; money is integer dollars; rate effects use milli-carry integers — M/src/data/game_data.gd:4-12,43-60; M/design/ARCHITECTURE.md:59-62; M/src/buildings/special_system.gd:85; M/src/buildings/building_system.gd:1071.
- **Presentation reads, never writes**: views get `setup(sim, …)`, read state every frame/refresh and react to bus events (HUD refresh hud.gd:471-490; panels 4 Hz panel_frame.gd:290-296).

**One frame** (M/src/app/main.gd:1044-1064):
```
Main._process(delta)
  session.step(delta)            # 0 if background / first frame back; else clamp(delta, 0, max_frame=0.5)   play_session.gd:58-64
  sim.advance_seconds(that)      # _remainder_ms += d*1000*time_scale; whole ms -> advance_to(now+whole)        simulation.gd:113-119
  _check_land_tip(delta); _apply_busy()
  autosave countdown (15 s wall) -> save_now()
other nodes' _process: DayNight.apply (reads sim.clock), MomoViews (position_of(now)), rigs (real delta), HUD.refresh, Audio easing …
input: Godot GUI first -> InputRouter._unhandled_input -> tapped -> SelectionController.on_tap -> sim.execute(...)
```
**One sim advance** (M/src/sim/simulation.gd:126-132,161-179):
```
advance_to(target): while heap.peek_time() <= target:
    e = heap.pop()                      # min by (at, seq)                         scheduler.gd:39-45,74-77
    clock.now_ms = max(now, e.at)
    DAY_EVENT -> reschedule next day; each system.on_day_started(day) in registry order; bus.emit(day_started)
    else      -> _event_handlers[type].handle_event(type, data)   (unclaimed type = push_error + unhandled_events)
       handler mutates own state, calls peers directly, schedules follow-ups, bus.emit(...) -> sim listeners + views run synchronously
clock.now_ms = max(now, target)
```

---

## 3. Time & clocks (most important)

### 3.1 How exact the existing sim clock is

- **Unit**: `SimClock.now_ms: int`, simulated ms since the save began; "only moves when the simulation is advanced, never by reading a frame counter or the wall clock" — M/src/core/sim_clock.gd:4-11.
- **Ordering**: binary heap keyed `(at_ms, seq)`; `seq` is a monotonically increasing insertion counter that is saved (`next_seq`) — M/src/core/scheduler.gd:4-8,18-23,57-70,74-77. Events are plain `{at, seq, type, data}`; cancellation by token mismatch, never removal — scheduler.gd:10-12.
- **Chunk independence**: advancing 60 s in one call or 3,600 calls gives the same world — simulation.gd:11-13; tested with 16/17/1000/95000 ms chunks (M/tests/unit/sim/test_simulation.gd:37-52), "frames vs one stretch vs save+offline catch-up" on a real island for 20 min (M/tests/unit/sim/test_performance.gd:34-50), day rollover exactness (M/tests/unit/sim/test_day_cycle.gd:42).
- **Rounding rule**: durations are `int(round(seconds * 1000.0))` for stages, cooldowns, builds, research, walks — M/src/buildings/building_system.gd:654,800,958,1173; M/src/research/research_system.gd:507; M/src/agents/momo_system.gd:795; M/src/agents/job_system.gd:415,420,465. Tests share the same helper `ms()` (M/tests/framework/test_case.gd:42-46) after a truncation bug cost 20 failures (AGENTS.md:369). **Residual truncating conversions** still exist in logic (harmless while the data are integers, but the same class of bug): M/src/power/power_system.gd:48; M/src/agents/manager_system.gd:43,77; M/src/agents/mail_system.gd:140; M/src/buildings/special_system.gd:53-54; M/src/agents/job_system.gd:452,574,636; M/src/analytics/analytics_system.gd:42; M/src/agents/momo_system.gd:814.
- **What is NOT exact**:
  1. The *frame driver*: `advance_seconds` accumulates a **float** remainder (`_remainder_ms += real_delta*1000*time_scale`), which is **not saved** — simulation.gd:37,113-119,217-226. The ms advanced per frame, and hence the `now_ms` at which a UI command lands, depends on real frame deltas. Tests accept 9999..10000 for 600×(1/60 s) — test_simulation.gd:55-62.
  2. `time_scale` is a float multiplier on real time (bridge clamps 0..1000) — simulation.gd:26-27; M/src/platform/web_bridge.gd:78-79. It scales *how much* sim time a frame covers; it is not a tick contract.
  3. Float math inside rules: wind = two `sin()` of clock days (M/src/power/power_system.gd:105-110), Momo positions/targets are floats from `randf_range` and `lerp` (momo_system.gd:194-207,771-772), walk time from `distance/speed`. Same binary → same result; **cross-platform (native x86 vs web wasm) bit-equality is unproven** — the bench hash is only ever computed headless-native (M/tools/bench/sim_bench.gd:77-89). INFERRED risk, small because results are re-quantised to integer ms.
- **Net**: with an integer-ms driver (`advance_ms`) and commands applied at known `now_ms`, the simulation is already an exact, replayable discrete-event system. Acceleration cannot "lose" events or tunnel: there is no per-frame integration in the rules.

### 3.2 Every time source / consumer

Domain = where it SHOULD belong: **G** game clock, **P** presentation clock, **W** wall-operational.

| # | Source / consumer | Evidence | Driven by today | Domain | At exact-tick 10×/20× |
|---|---|---|---|---|---|
| 1 | `SimClock.now_ms`, `Scheduler` | sim_clock.gd:11; scheduler.gd:18-23 | `advance_*` only | G | Unchanged; this *is* the clock |
| 2 | `advance_ms / advance_to / advance_to_budget` | simulation.gd:122-154 | callers (tests, bots, bench, `dev_*`) | G | Exact. Budgeted variant stops on an event **count** (deterministic) |
| 3 | `advance_seconds(real_delta)` | simulation.gd:113-119 | frame delta × float scale | G-driver | Replace with integer ticks; float remainder makes command timestamps frame-dependent |
| 4 | Frame loop | main.gd:1044-1051 | `_process(delta)` | G-driver | **The single injection point** for a Studio clock |
| 5 | `PlaySession` (max frame 0.5 s, skip first frame after resume, no catch-up) | play_session.gd:4-17,58-64; M/data/balance.json:217 | delta + wall unix (stats only: main.gd:1083,1089) | W gate on G | Clamp is applied *before* `time_scale`; a 0.5 s hitch at 20× = 10 s of sim in one frame (still exact, but coarse command timing) |
| 6 | Background/visibility | M/src/platform/web_lifecycle.gd:17-37; main.gd:418,1067-1089 | DOM events / app notifications | W | Hidden tab freezes sim; Studio headless runs must not look "hidden" (opened-in-background tab starts hidden: web_lifecycle.gd:35-37) |
| 7 | Autosave 15 s + focus-out + close + background | main.gd:1060-1064,1069-1071,1083-1084; balance.json:225 | real delta | W | At 20× a save every 300 sim-s; fine, but snapshots must not rely on it |
| 8 | Save envelope `saved_unix` | M/src/persistence/save_service.gd:24,70 | `Time.get_unix_time_from_system()` (injectable arg) | W | Only picks the newer of file vs localStorage mirror (save_service.gd:119-126; main.gd:1116-1126). Makes envelope bytes non-reproducible → hash `state`, not the envelope |
| 9 | Offline catch-up (8 h / 40,000 events) | M/src/persistence/offline_progress.gd:13-50; balance.json:220-222 | **off in play since Step 79**; only `dev_away`, bench, bots, captures | G | N/A in play (main.gd:1123-1126). Known: the event cap is hit long before 8 h on fast farms (M/PROGRESS.md:13; AGENTS.md:393) |
| 10 | Day boundary event / day length 30 s | simulation.gd:20,56,174-179; balance.json:31 | scheduler | G | Exact |
| 11 | Day/night look, night lights | M/src/render/day_night.gd:34-51; M/src/sim/day_cycle.gd:25-39 | reads `sim.clock` each frame | P reading G | A 30 s day becomes 3 s / 1.5 s: full-screen palette strobing (INFERRED: photosensitivity/readability hazard for live 20× viewing; captures at a fixed phase are fine) |
| 12 | Ocean shader time | M/src/render/ocean_renderer.gd:93; M/assets/shaders/ocean.gdshader:38,134-177 (no `TIME`, grep 0) | `Time.get_ticks_msec()` → uniform `time_s` | P | Unaffected by scale; **non-reproducible captures** unless `time_s` is injected (easy: it is a uniform) |
| 13 | Momo position | momo_system.gd:194-207; M/src/actors/momo_views.gd:66-76 | pure function of `now_ms` | G-derived | Exact; glides 20× faster |
| 14 | Momo rig animation (walk cycle, timed work loop, blink, breathe) | M/src/actors/momo_rig.gd:151-201,204-229,249-255 | real `delta` by design; per-instance RNG for rest/blink (:47,233,255), **seeded** with the Momo id (:77-79; momo_actor.gd:65) | P | Stays 1× → foot-slide vs 20× travel; `struck` contact frames (→ audio taps, momo_rig.gd:184-185; momo_views.gd:58-59; main.gd:437) no longer correspond to sim progress |
| 15 | Momo actor shake/pop/sit timers, mood bubble | M/src/actors/momo_actor.gd:131-166; M/src/actors/mood_bubble.gd:60-68,101-106 | delta / `rig.time` | P | Cosmetic |
| 16 | Building view: bounce/shake/sparkle decay, ring redraw cadence; construction rise | M/src/render/building_view.gd:166-199 | delta; rise from `buildings.progress` (G) | P (+G-derived) | OK |
| 17 | Building work effect (seeds/water arcs) | building_view.gd:412-417 | `Time.get_ticks_msec()` | P | Unaffected; non-reproducible pixels |
| 18 | Player's hand (`HandWorks`) pose + contact sounds | M/src/render/hand_works.gd:142-169 | **`sim.now_ms()`** | P on G | Flails 20× and emits contacts 20× (rate-limited by #20) |
| 19 | Sea life splash | M/src/render/sea_life.gd:32-53 | `sim.now_ms()` + `hash(slot)` | P on G | Reproducible; 20× faster |
| 20 | Audio: ambience easing, retarget 0.25 s; effect de-dup `MIN_GAP_MS` (coin/harvest 250, thunk 180), tap gap 320 ms; tap pitch RNG (unseeded) | M/src/audio/audio_service.gd:155,175-188,196-220,226,252,262 | delta + `Time.get_ticks_msec()`; **injectable `clock_ms`** (:216-220); `process_mode ALWAYS` (:55); mute while `replaying` (:249) | P/W | Most reward sounds dropped at 20×; `audio.played` counters read by E2E (main.gd:800) become scale-dependent. No scheduled audio (no `AudioServer` timing calls) |
| 21 | HUD feedback batching (0.08 s SceneTreeTimer), pop merge 800 ms, letter pulse gap 6 s, hire-dot poll 500 ms | M/src/ui/hud.gd:40,236-249,282,389-392,538-540 | wall ticks / tree timer | P | More events per pop; sums stay right |
| 22 | Tweens (4 call sites) | M/src/ui/exp_bar.gd:49; hud.gd:366,379,420 | SceneTree tween (real time) | P | Unaffected |
| 23 | FeedbackFx pops; burst watch Timer 0.25 s | M/src/render/feedback_fx.gd:58-64,138-146 | delta; `Timer` polling `specials.burst()` | P | Poll can straddle a short burst at very high scale (fine ≤20×: 30 s active = 1.5 s wall) INFERRED |
| 24 | Tutorial pulse `_time`, steps computed from world+screen | M/src/ui/tutorial.gd:139-160,386 | delta | P | OK (steps are state-derived) |
| 25 | Tips (14 s life), land-tip check 1 s | M/src/ui/tips.gd:11,90-100; main.gd:1305-1318 | delta | P/W | A tip can steal a scripted tap (AGENTS.md:390); gated off under E2E (main.gd:513) |
| 26 | Panel refresh 4 Hz; `await process_frame` (1 site) | M/src/ui/panel_frame.gd:290-296; M/src/ui/research_view.gd:173 | delta / frame | P | Shown seconds lag the sim at 20× (a test already raced a 0.25 s line: M/PROGRESS.md:20, `pace78`) |
| 27 | Other `_process(delta)` views (31 defs total): island look fade, land rise, tier celebration, level-up fx, selection marker, watch overlay, land preview, away view, reset dialog, hud button | e.g. M/src/render/island_renderer.gd:174-185; grep `func _process` | delta | P | OK |
| 28 | Input: ignore real mouse within 600 ms of a touch | M/src/input/input_router.gd:26,73,81,92 | `Time.get_ticks_msec()` | W | Scripted mixed touch+mouse input must respect a **wall** gap regardless of scale |
| 29 | Profiling stopwatches | main.gd:1050-1053; job_system.gd:322-331; M/src/render/island_renderer.gd:246,304 | ticks_usec | W | `JobSystem.dispatch_usec` lives in a logic class but is write-only and unsaved (job_system.gd:825-829) |
| 30 | FPS cap (low power 30; `dev_max_fps`) | main.gd:774-776,1362 | Engine | W | Affects only how finely #3 slices |
| 31 | E2E time control | web_bridge.gd:46,78-79; main.gd:650-653,1543-1549 | `setTimeScale(x)` (float), `dev_advance_ms(int)`, `dev_advance_to([day, frac])` | G | `dev_advance_ms` is already an exact jump; note the frame loop keeps running at the current scale between calls |
| — | AnimationPlayer / AnimatedSprite / particles / `Engine.time_scale` | grep: 0 / 0 / 0 / 0 in `src` | — | — | None to migrate |

**What a Studio clock must own**: only row 4 (one line, main.gd:1051). Everything in domain P already ignores the sim scale by design (momo_rig.gd:204-209 states the intent), except rows 11, 18, 19 which deliberately follow the game clock.

---

## 4. Physics & movement

- **No engine physics at all**: 0 hits for `Area2D|CharacterBody|RigidBody|StaticBody|CollisionShape|PhysicsServer|move_and_|intersect_` in `M/src`; 0 `_physics_process`.
- **Movement** = one straight segment per Momo `{from, to, start, end}`; position is `lerp` by clock; a save restores mid-stride — momo_system.gd:6-10,194-207. Travel time `int(round(dist/speed*1000))` — momo_system.gd:795. No pathfinding: wander targets are the Momo's own cell or an edge-neighbouring owned cell, so a straight line never leaves land — momo_system.gd:12-14,771-772.
- **Collision/occupancy** is grid logic (`buildings.building_at(cell)`, `world.is_owned/is_buildable`) — M/src/ui/selection_controller.gd:77-96.
- **Picking** is manual: iso projection `cell_at`, sprite hit rects, front-most by y — M/src/render/projection.gd:42,55; M/src/actors/momo_views.gd:92-100; M/src/render/building_views.gd:116.
- Consequence: acceleration has no tunnelling, no solver stability and no `max_physics_steps_per_frame` issue (the 0.133 s `_process` delta cap noted in AGENTS.md for popcorn-glory is irrelevant to rules here; `PlaySession` clamps anyway).

---

## 5. RNG & determinism

- **Sim RNG**: exactly one — `MomoSystem.rng`, seeded from data `balance.momo.seed` (20261025), `seed` and `state` saved **as strings** (64-bit safe through JSON) — momo_system.gd:15,70,150,830,841-843; M/data/balance.json:160. Used for hire placement, wander target, rest length — momo_system.gd:305-306,771-772,814.
- **No global RNG** (`randi()/randf()/randomize()` unscoped) in logic; everything else "random" in rules is a deterministic curve (wind: power_system.gd:103-110).
- **Presentation RNG**: per-cell seeded generators for props/grass (M/src/render/island_renderer.gd:698-703; M/src/render/island_props.gd:93-132) → stable art; three instance RNGs are **seeded** too — rig rest/blink with the Momo id (momo_rig.gd:47,77-79; called from momo_actor.gd:65), sit timers with `id * 7919` (momo_actor.gd:32,60), confetti with the literal 7 (M/src/ui/tier_celebration.gd:33-34) — so their sequences repeat run to run. The only **unseeded** presentation generator is the tap-pitch `_tap_rng` (audio_service.gd:214, used at :262, ±6% pitch) → that one audio detail is not reproducible. Frame-level pixels still vary for another reason: the rig and several effects run on real `delta` and wall ticks (§3.2 rows 12, 14, 17), not because of RNG seeding.
- **Determinism tests** (all compare full JSON snapshots or event histories): chunking (test_simulation.gd:37-52), save→load continues identically (:65-78), frames = stretch = reload+offline (test_performance.gd:34-50), reload keeps integer tile numbers (:53-58), **bot play with a save in the middle gives the same island and the same action count** (M/tests/unit/sim/test_balance.gd:160-168), "away is the same as staying" (M/tests/unit/persistence/test_persistence.gd:215). `journey` is erased before comparing (it records played/offline/wall splits by design: M/src/progression/journey_system.gd:9-14,45-53,110-113).
- **Bench hash**: `tools/bench/sim_bench.gd --size 30 --hours 1 --offline 8 --check` builds `StressIsland`, advances 1 h, hashes `JSON.stringify(snapshot minus analytics, journey).hash()` and compares with `budgets.json` (`"hash": "1568339523"`, 40,000 ms/sim-hour, 25 s offline) — M/tools/bench/sim_bench.gd:51-70,77-89; M/tools/bench/budgets.json (`sim.30`). The file's `_doc` is a changelog of every rule change that moved the hash. **Not part of `test.sh` or CI** — it silently went stale for three steps (AGENTS.md:383).
- **Blind spot** (INFERRED): equality is checked on `JSON.stringify` text with default float precision (save path: `JSON.stringify(sim.save_state(), "", false)` — save_service.gd:25). A float that loses bits in the save text re-stringifies to the same text, so "same world, number for number" (test_performance.gd:58) cannot see sub-precision loss; only later divergence across an `int(round())` boundary would. Studio state hashes should canonicalise floats explicitly (or hash a quantised form).

---

## 6. Input, and the E2E dev bridge

- **Router** (`InputRouter._unhandled_input`): UI first (Godot GUI), then registered drag handlers (schedule painter, Momo drag), then camera pan/pinch/wheel; a press that ends within `TAP_SLOP` 10 px is a tap → `tapped(screen, world)` — M/src/input/input_router.gd:4-18,24-28,59-60,63-94,130-187; handlers added at main.gd:277,280.
- **Touch/mouse duplication**: emulated mouse (device `DEVICE_ID_EMULATION`) and real mouse within 600 ms of a touch are dropped — input_router.gd:15-18,92. A global `blocked` callable drops all world input while any panel/modal is open (`_busy_now`) and cancels a drag in progress — input_router.gd:43-47,64-70,99-104; main.gd:195.
- **Tap → intent**: `SelectionController.on_tap` resolves Momo > building > owned tile (build strip) > buyable sea tile and issues `building.tap` — M/src/ui/selection_controller.gd:62-111. Panels dismiss on *release of a press that began on them* (AGENTS.md:371); scroll containers need PASS filters and `mouse_force_pass_scroll_events=false` (AGENTS.md:372).
- **No scripted-input harness in the game**; integration tests each define their own `_tap/_touch/_click` helpers (≥20 copies; 68 `push_input/parse_input_event` uses) — e.g. M/tests/integration/ui/test_hire_shop.gd:54,69; rule: use `viewport.push_input(event, true)` in viewport coords (M/design/TESTING.md:58-59; AGENTS.md:371).
- **Bridge** (`window.momonium`): every web build publishes `{version, ready, e2e}`; if the page set `window.MOMONIUM_E2E = true` before engine start it also exposes `state()`→`sim.snapshot()`, `command(c)`→`sim.execute(c)`, `setTimeScale(x)`, `call(name,arg)`→a registered query. Synchronous: GDScript writes the JSON result into `window.momonium._out` via `eval`, the JS wrapper parses it — M/src/platform/web_bridge.gd:4-17,29-48,62-87.
- **Gating**: off the web `attach` returns before exposing anything (web_bridge.gd:31-32); on the web the four callables exist only when `e2e` (:36-48). `bridge.e2e` also changes behaviour: bare `new_game()` instead of the player's start unless `MOMONIUM_E2E_ISLAND` (main.gd:1134-1137), no auto-tutorial unless `MOMONIUM_E2E_TUTORIAL` (:1143-1147), tips off unless `MOMONIUM_E2E_TIPS` (:509-513 — the order bug of AGENTS.md:390). The gate is a page global, not a security boundary: anyone can set it before load on the public build (INFERRED; acceptable for a local-first solo game, M/README.md:79).
- **How E2E drives**: Playwright fixture injects the flag, waits for `ready` and for a canvas with >8 colours, then mixes **real** touch/mouse (`game.tap`, CDP multi-touch in `lib/touch.mjs`) with bridge reads and `dev_*` set-up — M/tests/e2e/lib/fixtures.mjs:10-39; M/tests/e2e/lib/touch.mjs:1-14; M/tests/e2e/lib/coords.mjs:1-13; policy "state through the bridge, actions by real input where possible" M/tests/e2e/README.md:13-15. Time is moved exactly with `dev_advance_ms` using rule numbers fetched from the game (`rules` query, main.gd:526-541; M/tests/e2e/lib/farm.mjs:1-14). 39 spec files use `dev_advance_*`, 71 use `setTimeScale`; 358 `waitForTimeout` remain.

---

## 7. Events, observability, debug surface

- **Bus events (55)**: `game_started game_loaded day_started money_changed sold produced consumed inventory_changed exp_gained level_up mastery_gained mastery_up building_added building_built building_ready building_idle building_removed building_refit building_demolished construction_started task_started task_completed task_stopped variety_changed recipe_changed priority_changed occupancy_changed power_changed amenity_opened momo_added momo_hired momo_assigned momo_unassigned momo_moved momo_arrived momo_pinned momo_skilled momo_watch_changed momo_route_changed manager_moved letter_written letter_read land_added land_bought research_started research_completed research_discovered research_seen research_allocated research_profile_saved tier_promoted goal_reached journey_marked settlement_sold released` (grep of `bus.emit(&"…")`). Events carry no timestamp/sequence; a listener reads `sim.now_ms()`.
- **In-sim records**: `AnalyticsSystem` samples every `analytics.sample_seconds` (M/src/analytics/analytics_system.gd:14,42); `JourneySystem` "firsts" with played/offline/wall times (journey_system.gd:105,116-121); `GoalSystem` milestones (system_registry.gd:31-32); `Simulation.events_processed`, `unhandled_events` (simulation.gd:18-19,38-39).
- **Inspection**: `sim.snapshot()` = clock fields + every system's `save_state()` (simulation.gd:198-212). `Simulation.replaying` is a presentation hint during catch-up (simulation.gd:28-31).
- **Bridge queries: 76** registered inline in `Main._ready` (main.gd:519-1041), stored in `WebBridge._queries` on every platform (web_bridge.gd:57-59).
  - **`dev_*` mutators (27)** `name:line` in M/src/app/main.gd — `dev_reveal:561 dev_set_option:573 dev_settings_reveal:577 dev_grow_island:596 dev_badge:609 dev_news:616 dev_tier:638 dev_add_land:643 dev_advance_to:650 dev_advance_ms:651 dev_place_building:656 dev_add_momo:662 dev_add_exp:665 dev_add_money:669 dev_sale:770 dev_max_fps:774 dev_audio_setting:807 dev_play:810 dev_level:833 dev_select_cell:886 dev_away:915 dev_status_tab:931 dev_add_items:972 dev_research_open:978 dev_research_done:981 dev_research_levels:988 dev_hold_momo:1032`. Several bypass commands and write system state directly (e.g. `tiers.tier = …` :638-642, `mail._write` :622, `rs.seen.erase` :633).
  - **Read / UI queries (49)** — `save_roundtrip:519 tutorial:520 tutorial_start:521 settings_ui:525 rules:528 journey:549 perf:583 art_info:590 fx:591 moods:592 cell_screen:593 logical_screen:594 camera:595 island:599 day_look:649 hud:654 premium_shop:655 selection:659 land_buy:672 build_ui:673 status:674 panels:675 mail:676 research:677 sale:678 rp:693 route:718 goal:741 tier:757 frames:777 vfx:779 audio:785 options:814 watch:838 strip:864 life:891 power:896 save_now:906 persistence:909 panel_layout:924 layers:926 hands:929 reset_ui:941 local_data:958 session:968 details:997 momos:1031 momo_poses:1033 set_language:1039`. Not all are pure reads (`tutorial_start`, `save_now`, `set_language`, `save_roundtrip` writes `user://e2e_roundtrip.json` main.gd:1405-1411). Most return control rectangles in window pixels for real taps.
- **Rendering info**: main game exposes `frames` (`Engine.get_frames_drawn/fps`, main.gd:777-778) and `perf` (overlay numbers: fps, frame ms, sim ms, awake buildings/Momo, **draw calls** from `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, static memory — main.gd:583-589; M/src/ui/perf_overlay.gd:69-79; `PerfOverlay.sim_ms` main.gd:1052-1053). Object and primitive counts through `RenderingServer.get_rendering_info` exist **only in the Lab** (X/lab/bridge.gd:68-75), which reports draw calls as well.
- **Logs**: no structured runtime log in the game; test runner captures engine errors with a `Logger` (M/tests/framework/runner.gd:19-30). Blind-playtest harness writes `actions.jsonl`, `state.jsonl` (save summary every 10 s), `errors.jsonl` (M/tools/blind_playtest/README.md:17-24).
- `LabSession`, milestones-with-detail and `dev_render_info` are Fun Lab only (§15).

---

## 8. Save & settings

| Aspect | Fact | Evidence |
|---|---|---|
| Paths | `user://momonium_save.json` (+`.tmp .bak .corrupt`), web mirror `localStorage["momonium_save"]`; settings `user://momonium_settings.json` + `localStorage["momonium_settings"]` | save_service.gd:17-20; M/src/app/settings_store.gd:11-12; M/src/app/local_data.gd:24-31 |
| Format | Envelope `{format:"momonium", schema, saved_unix, checksum(SHA-256 of state text), state(JSON string)}`; state = `{schema, clock, scheduler{next_seq, events sorted}, systems{key:…}}` | save_service.gd:6-8,24-27; simulation.gd:217-226; scheduler.gd:57-62 |
| Schema | `SAVE_SCHEMA = 3`; migrations 1→2 (envelope), 2→3 (Step 50 pacing: pays out stock once, remaps farm stages); newer save → `too_new`, never overwritten (`save_blocked`) | simulation.gd:15-17; M/src/persistence/save_migration.gd:13-26,42-67,72-83; save_service.gd:56-63; main.gd:1127 |
| Atomicity | write `.tmp` → current → `.bak` → rename; read save then backup; damaged file kept as `.corrupt` | save_service.gd:10-15,75-88,93-114 |
| Web durability | synchronous localStorage mirror because IndexedDB sync is async; newest of the two wins by `saved_unix` | M/src/platform/web_storage.gd:4-10; main.gd:1116-1120,1245-1253 |
| Autosave | 15 s on screen, on focus-out/close, once on background; none while hidden | main.gd:1060-1071,1082-1084 |
| Offline | **Off in play**: island loads exactly as saved (main.gd:1092-1126); catch-up code kept for tools/tests only (balance.json:220) | also M/PROGRESS.md:13 |
| Missing-from-save | float `_remainder_ms`, `time_scale`, `events_processed`, `JobSystem.dispatch_*`, all presentation state (camera, selection, open panels, tutorial progress, fx); `tips_seen`/`tutorial_done`/language live in settings | simulation.gd:18-19,26-27,37; settings_store.gd:14-17 |
| Reset flows | Reset All Data: `persist=false` first, erase the named stores all-or-nothing, then `reload_current_scene`; sale: `PrestigeSystem.sell(sim)` builds the next `Simulation`, saves it, hands it over through `Engine` meta `momonium_handoff`, reloads the scene; demo enter/leave via meta `momonium_demo` + reload | main.gd:1222-1242; 1160-1173,1103-1107; 1200-1208; local_data.gd:34-50 |
| Config by Engine meta | `momonium_no_save`, `momonium_save_path`, `momonium_settings_path`, `momonium_demo`, `momonium_handoff`, `momonium_launch_read` (process-global, survive scene reload) | main.gd:1098-1107,1189-1191; settings_store.gd:26-28; runner.gd:39 |
| Test isolation hazards | runner sets `momonium_no_save` globally (runner.gd:36-39); tests that need real saves swap metas and must delete the save **and its `.bak`** (M/tests/integration/ui/test_device.gd:14-35; AGENTS.md:392); the user:// folder is shared by `config/name`, so two suites of the same project must not run concurrently and clean-folder runs need a worktree with a changed name (AGENTS.md:392,403); bus lambdas that capture the test leak 343 objects and fail the run (AGENTS.md:370; TESTING.md:57) | |
| Doc drift | ARCHITECTURE.md still says hidden-tab time is caught up (M/design/ARCHITECTURE.md:86-90) — contradicted by Step 79 code (play_session.gd:4-7); `test_device.gd:5` header likewise | |

---

## 9. Assets, animation, audio

- **Art pipeline is in-repo Godot scripts** (no Pillow): `tools/art/build_atlas.gd` (SVG/PNG → `assets/atlas/sprites.{png,json}`), `build_textures.gd` (palette → terrain) — M/README.md:39-41; drawn sources in `assets/src/` under `.gdignore`; 27 generation/measurement scripts in `M/tools/art/gen/` (contact sheets, keying, pivots, anchors, montage, legends).
- **Momo**: 5×5 sprite sheet + work atlas + hand tools, each with JSON metadata (`assets/momo/momo_sheet.{png,json}`, `momo_work.*`, `assets/hands/hand_tools.*`); the rig is one sprite body (`texture`/`region_rect`/`offset`) driven by named cells, per-animation `durations`, `rest`, `contact` frame, pivots — momo_rig.gd:164-201; M/PROGRESS.md:17-19.
- **Anchors**: root = ground point between the two feet, *measured from the drawing* (cream blobs filtered by foot size/shape), never from the bounding box — M/tools/art/gen/momo_anchor.gd:3-30,148,247. The earlier `feet_point` ("lowest 6 % cream band") was fooled by dust/water/sparks and validated by a test that called the same function (AGENTS.md:377). The replacement test measures independently and **asserts that the old measure fails** — M/tests/unit/art/test_momo_anchors.gd:110,158,169,204; browser twin `M/tests/e2e/lib/momo_feet.mjs:1-13` with `anchor76.spec`; frames are frozen with `dev_hold_momo` before screenshots (main.gd:2238-2244; AGENTS.md:378).
- **Work pose is keyed by the stage's `action`, not building family** (AGENTS.md:380).
- **Import/export determinism**: every scene node carries a fixed `unique_id` (M/tests/unit/test_project.gd:51; M/scenes/main.tscn:5) because Godot 4.7 otherwise writes a random node id per fresh export; reproducibility is verified from two clean worktrees (AGENTS.md:403); `check.sh --export` compares the exported pack's SHA-256 prefix with the published `version.json` (warning only) — M/tools/check.sh:59-71.
- **Audio**: synthesised Ogg from `tools/audio/build_audio.py` (audio_service.gd:17); buses `Music/Ambience/Effects` **declared in `default_bus_layout.tres`** because buses added at run time are silent with web sample playback — M/default_bus_layout.tres; audio_service.gd:19-24,56-62; AGENTS.md:381. 6 effect voices + 2 tap players, pile attenuation ×0.5 per sounding voice (audio_service.gd:30,198-203,233-242).
- **Audio measurement**: `tests/e2e/lib/audio_tap.mjs` taps every node bound for the destination and meters RMS/peak in an AudioWorklet (measures signal, not `play()` calls) — M/tests/e2e/lib/audio_tap.mjs:1-8; the Lab adds onset timing via `getOutputTimestamp` (X/tests/e2e/lib/onset.mjs; AGENTS.md:349-354).
- i18n: 4 locales as imported translation tables; per-language Noto CJK subsets built by `tools/fonts/build_fonts.mjs` (M/project.godot:44-45; M/README.md:43-44).

---

## 10. Tests

| Layer | What | Command | Count / status |
|---|---|---|---|
| Framework | `tests/framework/runner.gd` (`extends SceneTree`, 128 lines): collects `test_*.gd`, one instance per `test_*` method, `before_each/after_each`, `await` allowed; **engine errors captured by an `OS.add_logger` Logger fail the case**; exit code = failures; waits 3 frames + 0.25 s before quit to avoid audio "leak" noise. `test_case.gd`: asserts + pace helpers (`ms()`, `work_scale`, `build_ms`, `unit_pace`) | — | M/tests/framework/runner.gd:11-14,19-30,36-41,64-103; test_case.gd:21-68,79-125 |
| Wrapper | `tools/test.sh [suite] [filter]`: import first, `timeout -s KILL 600`, greps the log for `SCRIPT ERROR / Parse Error / leaked` and fails on any | `momonium/tools/test.sh` | M/tools/test.sh:20-39 |
| Unit | logic, data, persistence, art metadata, web shell text, architecture rules | `momonium/tools/test.sh unit` | 70 files / 526 cases |
| Integration | instantiates `main.tscn` headless (dummy renderer), real `InputEvent`s via `push_input` | `momonium/tools/test.sh integration` | 58 files / 365 cases |
| CI gate | import ×2 → editor load (all scripts parse) → tests; `--export`: Web export, pack ≤ 20 MB, no `res://tests/` or `res://experiments/` in pack, `check_release.py` pack listing, reproducibility warning, local HTTP + `smoke.mjs` | `momonium/tools/check.sh [--export] [--skip-tests]` | M/tools/check.sh:26-80 |
| CI | GitHub Actions `momonium.yml`: job `test` (game `check.sh` + Lab `check.sh`), job `web-export-smoke` on push to main (templates cached, Playwright chromium, `check.sh --export --skip-tests`). **Never runs E2E.** Path-filtered to `momonium/**` | — | .github/workflows/momonium.yml:10-16,52-56,58-114 |
| Smoke | per deploy: phone+desktop load, ≥12 canvas colours (`>= 12`, :37), version, one tap, no page errors | `node smoke.mjs --url … --version … --pack …` | M/tests/e2e/smoke.mjs:1-37 |
| E2E | Playwright 1.64.1, `workers:1`, `retries:0`, 120 s timeout, local `python3 -m http.server` on `docs/` (port 18432) or `MOMONIUM_E2E_BASE`; projects `phone` (390×844, DPR 2, touch) and `desktop` (1280×800) | `cd momonium/tests/e2e && npx playwright test [specs/x.spec.mjs]` | M/tests/e2e/playwright.config.mjs:13-35; 83 specs; last full run **292 pass / 0 fail / 32 skip** (X/TRACKS.md:385). Run only at 10-step checkpoints (M/tests/e2e/README.md:8) |
| Bench | sim hash + time budget; render work counts (rings/bodies/processing nodes per second at fit/close/far) | `godot --headless --path momonium --script res://tools/bench/sim_bench.gd -- --size 30 --hours 1 --offline 8 --check`; `… --fixed-fps 60 … render_bench.gd -- --check` | M/tools/bench/sim_bench.gd:3-11; M/tools/bench/render_bench.gd:3-12; budgets.json |
| Play bot | `AutoPlayer` plays the whole loop **through commands only**, 1 decision/s ("human") or ~10 s ("blind" profile), logs feedback events, milestones, refused commands, stuck seconds; used as tests (targets, no dead ends, mid-save equality) and reports | `godot --headless --path momonium --script res://tools/playtest/run.gd -- --minutes 30` | M/tools/playtest/autoplayer.gd:3-60; test_balance.gd:62-168 |
| Balance optimizer | sim tables for candidates vs fixed targets (`targets.json`, tolerance 60 %), blind-run scoring, charts | `tools/balance_optimizer/{optimize.gd,score_blind.mjs,chart.mjs,grid.gd}` | M/PROGRESS.md:12 |
| Blind playtest | session daemon opens the **public** build in a fresh profile with no bridge; an AI player gets only `look/tap/drag/wait/note/status` + screenshots for 10 real minutes; controller reads action log and the game's own localStorage save | `node momonium/tools/blind_playtest/session.mjs --run DIR --url URL` → `play.mjs` → `evaluate.mjs` | M/tools/blind_playtest/README.md:1-45 |
| Capture | real renderer under Xvfb, **pinned `Engine.max_fps = 60`**, wait in frames, optional scenario script that calls `sim.execute/advance_ms` then `time_scale = 0`, grab after `frame_post_draw` | README.md:49-51 | M/tools/capture.gd:10-13,20-23,57-74; M/tools/scenarios/farm_cycle.gd:6-28 (55 scenario scripts) |

**Reusable by Studio as-is (generalises):**
1. `runner.gd` + `test_case.gd` assert core + `test.sh` log scanning — game-agnostic except one line (`Engine.set_meta("momonium_no_save")`, runner.gd:39) and the pace helpers (test_case.gd:18-68). Already copied to the Lab with a 3-hunk diff (X/tests/framework/runner.gd vs M/…): the header sentence, the two usage lines, and the game's two comment lines plus its meta line, which the Lab copy drops — 4 lines on the Lab side, 6 on the game side.
2. `check.sh` skeleton (import twice, editor-load parse gate, engine-error grep, pack budget, "tests leaked into pack" grep, reproducible-pack comparison).
3. E2E JS libs: `png.mjs` (dependency-free decoder + colour count readiness), `touch.mjs` (CDP touch drag/pinch — Playwright's touchscreen only taps), `audio_tap.mjs`, the hidden-tab shim (`rAF` withholding + `visibilityState` override, X/tests/e2e/lib/lab.mjs:10-26; AGENTS.md:374), `onset.mjs`.
4. `capture.gd` pattern (Xvfb, fixed fps, frame-counted waits, scenario hook).
5. Blind-playtest session/play/evaluate protocol (URL + screenshots only); only the save-reading evaluator is game-specific.
6. `check_release.py` (reads the PCK directory instead of grepping) and `verify_release.sh` (Pages wait + CI watch).
7. Concepts with a clean seam: command dictionary + `SimResult`, `EventBus`, `Scheduler`, `PlaySession`, injectable audio clock.

**Momonium-specific:** `AutoPlayer` heuristics, balance targets, `StressIsland`/`DemoWorld`, the 76 queries (UI rectangles, panel layouts), Momo anchor measurement (colour-specific), all specs.

**Harness weaknesses to fix when generalising:** no per-case timeout (one KILL for the run, test.sh:27); stdout-grep results (no JUnit/JSON); strictly sequential; no seed/shuffle control; process-global Engine metas as fixtures; duplicated input helpers; E2E relies on 358 real-time sleeps and is load-sensitive (AGENTS.md:330-336).

---

## 11. Build / export / deploy

- **Flow**: commit source → `M/tools/deploy.sh` → commit+push `docs/` → `M/tools/verify_release.sh` (M/PROGRESS.md:24; M/README.md:53-57).
- `deploy.sh` calls the repo-wide `./deploy-web.sh momonium` (content-hashed pack, shared engine in `docs/engine/`), keeps exactly the new and the currently published pack, writes `version.json` `{version, godot, source commit[-dirty]}`, copies `launch.html`, and composes Momonium's own `index.html` from `web/index-loader.html` + splash blocks cut out of `web/shell.html` (asserting each marker occurs exactly once), then runs `check_release.py` — M/tools/deploy.sh:12-72.
- **Custom shell** (Step 62): `html/custom_html_shell="res://web/shell.html"` (M/export_presets.cfg:30); the runner must keep `id="momo-splash"`, `window.MomoSplash.started();`, `PHASE.remove();`, `const RUNNER_PARAMS` exactly once (deploy.sh:65-69); text invariants in `M/tests/unit/web/test_web_shell.gd`; the sed-rewrites-comments trap is AGENTS.md:382. Launch options are read from `RUNNER_PARAMS` (main.gd:1194).
- **Version rule**: `config/version` is semver (test_project.gd:20); shown on the HUD and published to `window.momonium.version` (main.gd:400-401,509).
- **Lab deploy**: own script, own folder `docs/momonium-experiments/`, fails if anything outside it and the shared engine changed (X/tools/deploy.sh:1-25; X/tests/unit/test_isolation.gd:74); root rule AGENTS.md:44.
- Android: `tools/android/build.sh debug`, templates fetched by script (M/README.md:21,59-60). Not exercised by CI.

---

## 12. Performance

- **Sim cost**: ~143 µs per scheduled event on the dev machine, ceiling 330 µs; 20×20 stress island (133 buildings, 44 Momo) 10 sim-min < 8 s — M/tests/unit/sim/test_performance.gd:114-136. Bench budget 40 s wall per simulated hour for 30×30; the recorded figure at the current pace is 100,189 events and 6,203 ms wall per simulated hour (budgets.json `_doc`, Steps 84-85). INFERRED: 20× real-time on the stress island ≈ 560 events per wall-second ≈ 3-4 % of one native core; web/wasm headroom unmeasured.
- **Event-count ceilings silently shrink when pace changes** (offline cap; AGENTS.md:393) — any Studio "max events per tick" guard must be expressed per sim-time, not per count.
- **Render**: culling + LOD by camera (`set_awake`, `lod_step`, ring redraw cadence) — momo_views.gd:66-79; building_view.gd:166-199; counted (machine-independent) budgets in `render_bench` (budgets.json `render`). Low-power 30 fps option (main.gd:1362); `perf_overlay`.
- **Known regressions / traps recorded**: sea shader −25 % found by swapping one file into an old worktree (AGENTS.md:390); antialiased `draw_line`/`draw_multiline` explode render object counts (AGENTS.md:364,348,358); headless tests do not compile shaders (AGENTS.md:402); FPS under load is noise — compare render-object counts instead (AGENTS.md:330-336,358).
- No FPS number for the main game is asserted in CI; `perf.spec` prints fps for the large demo and checks awake counts (M/tests/e2e/specs/perf.spec.mjs:32,55,72).

---

## 13. Known defects, limitations, open questions

1. **Project state**: main roadmap frozen at 0.85.0; all work since Step 86 is in the Lab; **DECISION.md is UNAPPROVED** — no direction chosen, zero human scores (X/DECISION.md:3-5,43,114-119). Adopting Studio for "Momonium" means adopting a frozen game plus a moving lab.
2. **Stale docs**: PROGRESS "current state" header says last step 97 / Lab 0.94.0 while its table has Steps 100-101 and the Lab is 0.101.0 (M/PROGRESS.md:9,11 vs :152-153; X/project.godot:20); README still cites issues step01-49 (M/README.md:10); ARCHITECTURE offline paragraph (§8).
3. **Offline cap** reached before 8 h on fast farms; moot in play (M/PROGRESS.md:13).
4. **Bench hash not in any suite** (AGENTS.md:383); `test_performance` flaps under machine load (M/PROGRESS.md:15).
5. **E2E under load**: full checkpoints fail for non-game reasons on a busy machine (load 37, swap full): Pages network errors, FPS ratios; rerun with `--last-failed`, report both (AGENTS.md:330-336; X/TRACKS.md:388-394). Playwright Chromium here never hides a page — needs the shim (AGENTS.md:374).
6. **Pace changes break tests in non-obvious places**: `dev_advance_ms` loop limits, real-time `expect.poll` timeouts, `\d s` regexes, demo pre-roll, day/night assumptions (AGENTS.md:366,373,379).
7. **Sim state depends on presentation in two spots** (INFERRED from code): closing the research frame executes `prestige.welcomed` (main.gd:355-357), and `tier_promoted`/`goal_reached` bus callbacks call `_close_frames()` (main.gd:372-379,1826-1840) → a view reaction issues a command *inside* an event dispatch; opening Research executes `research.acknowledge` (main.gd:1649). A headless replay without views would not issue them → snapshots differ in `prestige.welcome` (saved: prestige_system.gd:223) and research `seen`.
8. **World changes that are not commands**: island sale (`PrestigeSystem.sell` + scene reload, main.gd:1160-1173), reset (1222-1242), demo switch (1200-1208), every `dev_*` mutator (§7).
9. **Android / real devices**: built but not in CI; Lab phone numbers are headless Chromium only; "S23 not measured" (X/DECISION.md:69; X/TRACKS.md:379).
10. **Open GitHub issues**: none titled momonium; it appears only in Studio issues #196 and #226 (`gh issue list --repo 7bvcxz/gamo --state open --search momonium`). Step issues are known to be rewritten mid-run (M/PROGRESS.md:21).
11. Unknown: cross-platform float determinism (§3.1), float precision through save text (§5), wasm sim throughput at 20×.

---

## 14. Studio adoption assessment

### 14.1 Candidate capabilities

| Capability | Class | Basis in Momonium | Note |
|---|---|---|---|
| Command envelope `{type,…}` → `{ok, reason,…}` | **common** | simulation.gd:186-195; sim_result.gd | Add schema/arg validation, ids, actor, timestamp — none exist |
| Command discovery | **adapter-specific** | `handled_commands()` per system; `handles_command()` (simulation.gd:194) | Names only; argument shapes live in handler code |
| Game clock contract (integer tick, pause, scale) | **common** | sim_clock.gd; `advance_ms` | Adapter maps tick → `advance_ms(tick_ms)` |
| Clock adapter for this game | **adapter-specific** | main.gd:1051 | One call site |
| State inspection | **adapter-specific** | `sim.snapshot()`; 49 read queries | Snapshot is generic; UI-rect queries are game-specific |
| Canonical state hash | **common** (algorithm) + adapter (what to exclude) | sim_bench.gd:84-89 | Replace 32-bit `String.hash` with SHA-256 over canonical JSON; per-system sub-hashes |
| Snapshot / restore | **adapter-specific** | `save_state` / `Simulation.from_save`; handoff meta | Restore into a live app = set `momonium_handoff` + reload scene (main.gd:1103-1107) |
| Save migration checks | **game-specific** | save_migration.gd | Pattern reusable |
| Deterministic replay (command log) | **common** recorder + adapter hook | choke point `Simulation.execute` | No recorder exists today |
| Input-level replay (touch) | **defer** | input_router.gd | Camera/UI layout/time-of-wall dependent; tolerance only |
| Legal-input enumeration | **game-specific** | `AutoPlayer` (commands the screen offers; refused counts) | No generic "legal moves" API; `SimResult.reason` gives refusal causes |
| Event stream / telemetry | **common** transport, adapter subscription | event_bus.gd | Add seq + `now_ms` stamping at the adapter |
| Capture / evidence | **common** | capture.gd; e2e png/audio libs | Inject `time_s` for reproducible frames; the only unseeded presentation RNG is the tap pitch (§5) |
| Headless test runner + log gate | **common** | runner.gd, test.sh, check.sh | §10 |
| Browser E2E fixtures | **common** | lib/*.mjs | §10 |
| Blind play harness | **common** | tools/blind_playtest | |
| Balance bot / optimizer | **game-specific** | tools/playtest, balance_optimizer | Protocol (profiles, targets, tolerance) reusable |
| Sim/render benches | adapter (scenario) + **common** (budget file, counted metrics) | tools/bench | |
| Release gates (pack listing, reproducible pack, version.json) | **common** | check_release.py, check.sh:59-71 | |
| Animation anchors QA | **game-specific → defer** | momo_anchor.gd, test_momo_anchors.gd | Keep the principle: independent measure + "old measure must fail" |
| Audio QA | **common** | audio_tap.mjs, onset.mjs | |
| Offline catch-up, premium store, Android build | **defer** | — | Off / empty / untested |

### 14.2 Top obstacles and minimal-intrusion approach

| # | Obstacle | Where | Minimal approach |
|---|---|---|---|
| 1 | Frame-driven float time; command timestamps depend on frame deltas | main.gd:1051; simulation.gd:113-119 | Inject a clock provider: `sim.advance_ms(studio.ticks_due(delta) * TICK_MS)`; default provider reproduces today's behaviour. Leave `PlaySession` as the default provider's gate. No rule code changes |
| 2 | No transport off the web; bridge is `JavaScriptBridge` + sync `eval` | web_bridge.gd:29-48,62-66 | Keep `WebBridge` as one transport; add a second (WebSocket/TCP/stdio) that calls the same `_on_command/_on_state/_on_call`. `_queries` is already populated on native (web_bridge.gd:57-59) |
| 3 | 76 untyped query lambdas closed over `Main`, registered inside a ~900-line `_ready`; args indexed unchecked (`arg[0]`), `dev_*` and reads share one namespace | main.gd:519-1041 | Adapter-side manifest (name, kind read/dev/ui, arg schema) wrapping the existing registry; refuse `dev_*` unless the session grants it. Do not refactor `main.gd` first |
| 4 | Mutations outside `execute` (sale, reset, demo, `dev_*` direct writes) | main.gd:1160-1242; §7 | Record them as adapter "meta commands" at their existing call sites (5 functions); long-term promote `prestige.sell` to a real command |
| 5 | Presentation → sim feedback (`prestige.welcomed`, `research.acknowledge`) | main.gd:355-357,1649 | Record at `Simulation.execute` (so replays feed them as commands) and hash with those two fields excluded, or replay with views attached |
| 6 | Scene reload is a state transition; bridge and views are rebuilt | main.gd:1172-1173,1203,1208,1240-1241 | Adapter object must live outside the scene (Engine meta or SceneTree-level) and re-bind on each `_ready` (`bridge.attach`, main.gd:509) |
| 7 | Wall-clock presentation (shader `time_s`, ticks in building/hud/audio/input) | §3.2 rows 12,17,20,21,28 | For evidence runs only: presentation clock provider (one static accessor replacing 9 `Time.get_ticks_msec()` sites; `AudioService.clock_ms` already exists) + seed the one unseeded presentation RNG, the tap-pitch generator (audio_service.gd:214); the rig, sit-timer and confetti generators are already seeded (§5) |
| 8 | State hash quality | sim_bench.gd:84-89 | Studio-side canonical hash over `save_state()`; exclusions declared by the adapter (`journey`, `analytics`) |
| 9 | Process-global Engine metas as configuration | §8 | One game process per Studio session; never share a process |
| 10 | E2E flag changes game start (bare island, no tutorial/tips) | main.gd:513,1134-1147 | Studio sessions must state which of `MOMONIUM_E2E[_ISLAND/_TUTORIAL/_TIPS]` they emulate; otherwise QA observes a different game than players |

### 14.3 Verdict per subsystem

| Subsystem | Capability level | Why |
|---|---|---|
| Simulation rules & time (commands at known `now_ms`) | **Exact deterministic** (same build/platform) | integer ms, `(at,seq)` heap, saved RNG state, chunk-independence tests |
| Same, across native ↔ web | **Tolerance-limited until proven** | float `sin/lerp/distance` in rules; no cross-platform hash check |
| 10×/20× acceleration of rules | **Exact, no-loss** via `advance_ms`; today's `time_scale` path is exact in outcome but not in command timing | §3.1 |
| Snapshot / restore of world | **Exact** (modulo §5 float-text blind spot) | `save_state/from_save`, mid-save equality test |
| Snapshot of presentation (camera, panels, fx, audio position) | **Unsupported** | not saved anywhere |
| Command-level replay | **Exact, not yet built** | single choke point; obstacles 4-5 |
| Touch-level replay | **Tolerance-limited** | layout/zoom/wall-gap dependent |
| Animation, FX, audio output | **Tolerance-limited** (real-delta, wall gaps, one unseeded tap-pitch RNG) | §3.2 rows 14-23 |
| Physics | **N/A** | none |
| Legal autonomous play | **Supported (game-specific bot)**; generic legal-move listing **unsupported** | AutoPlayer |

### 14.4 Best prior art for Studio, with concrete weaknesses

- **Dev bridge (`WebBridge`)** → model for the command gateway: tiny surface (`state / command / setTimeScale / call`), versioned handshake `{version, ready}`, opt-in gate. Weaknesses: web-only; synchronous string hand-off through a page global; no schemas, ids, auth, capability tiers, or error taxonomy beyond `err.bad_command` / `unknown query`; reads and cheats mixed; gate changes the game under test; registry is rebuilt per scene and lives in the god object.
- **`Simulation.execute` + `SimResult`** → model for typed commands with machine-stable refusal reasons. Weaknesses: untyped dictionaries, no timestamp/actor/idempotency, not every mutation goes through it.
- **`EventBus`** → model for the event stream. Weaknesses: no seq/timestamp, synchronous re-entrancy, also used for in-sim coupling, lambdas can leak the sim (TESTING.md:57).
- **`Scheduler` + `SimClock`** → reference implementation of a universal integer game clock with saved pending events. Weakness: frame adapter uses an unsaved float remainder.
- **Bench hash + `budgets.json` changelog** → model for "state hash must not change unless rules change", with the rule that the reason is written beside the new hash. Weaknesses: 32-bit, JSON-text based, one scenario, native only, outside CI, no divergence localisation.
- **Runner / `test.sh` / `check.sh`** → model for the QA gate ("engine error = failure", "parse gate", "nothing but the game in the pack"). Weaknesses in §10.
- **`AutoPlayer` + blind harness + `PlaySession`** → models for legal-play QA, black-box QA and "only on-screen time counts".

---

## 15. Fun Lab delta (`momonium/experiments/`, "Momonium Fun Lab" 0.101.0)

**Identity.** Separate nested Godot project (Godot skips a folder with its own `project.godot`), own `config/name` → own `user://`; same renderer/viewport/stretch/touch settings as the game; main scene `res://lab/main.tscn`; Web preset only, default shell, excludes `tests/ tools/ web/ evidence/` — X/project.godot:1-10,16-20,28-34,45,49-50; X/export_presets.cfg:3,10-11,30. 85 `.gd`, 13,637 lines. Reused game assets are byte copies in `shared/` (`tools/sync_shared.sh`, `MANIFEST.json`, checked by `test_shared_assets.gd`) — X/README.md:56-59. No autoloads, no physics (grep 0).

**Structure.**
- `lab/main.gd` `LabApp`: route from address (`LabRoute.parse` of hash/query/CLI args), launcher or one `LabHost`; touches are swallowed in `_input` so only the emulated mouse copy reaches controls (one finger = one press) — X/lab/main.gd:27-46,66-98,115-121; X/lab/route.gd:1-30; AGENTS.md:367.
- `lab/host.gd` `LabHost`: the frame (back, restart, sound, one resource, one button, dev clock/report), owns the run: a fresh experiment + fresh `LabSession` per start; pause by reason (`hidden`, `focus`) through `get_tree().paused`; nothing caught up — X/lab/host.gd:4-13,121-165,217-232.
- `lab/experiment.gd` `LabExperiment` (a `Control`): `tick(dt)`, `hud()`, `action_info()`, `do_action()`, `state()`, `dev(name,arg)`, `probe()`; "an experiment keeps all its state in itself" — X/lab/experiment.gd:4-17,30-68.
- `lab/registry.gd`: six experiments A–F (`island evolution rock harvest tycoon tree`) + stub; tracks **C `rock` / C+ `rock-plus`, E `tycoon` / E+ `tycoon-plus`**; baselines frozen by file SHA-256 and 3-minute numbers (`test_baselines.gd:22-46`) — X/lab/registry.gd:11-40; X/README.md:22-27. Variants via `?alt=` (`light`, `hold`, `grand`) — X/README.md:46; X/DECISION.md:119.
- Shared code: `lab/art/{atlas,fx,glove,island,iso,momo,ocean,wear}.gd`, `lab/audio.gd`, `lab/ui/*`, `lab/web.gd`, `lab/session.gd`, `lab/bridge.gd`.

**Time model (differs fundamentally from the game).**
- Play time is **float seconds**, frame-stepped: `_process` → `step(min(delta, MAX_STEP=0.25) * time_scale)` → split into ≤0.25 s pieces → `session.advance(d)` (`active_ms: float`) and `experiment.tick(d)` — X/lab/host.gd:15,62,170-178,206-214; X/lab/session.gd:36,62-73.
- Experiments integrate with variable `dt`; e.g. `TycoonLine.advance` sub-steps at `STEP=0.05` **with a variable last piece** (`d = min(left, STEP)`), float spawn timers, belt positions — X/experiments/tycoon/tycoon_line.gd:11-14,49-66. Results therefore depend on how frames chunk time (unlike the game's event queue). Economy is integer coins with a ledger check "coins = earned − spent" (X/TRACKS.md:335,364).
- `time_scale` is clamped to 0..10 in the dev hook (X/lab/bridge.gd:76-79); `dev_advance(seconds)` calls `host.step` (exact for a given call sequence, bridge.gd:61-67). Scripted tools use fixed `STEP=0.05`, reaction 1.5 s (X/tools/selftest.gd:22-23), and play-style matrices (`tools/runs15.gd`, `runs30.gd`: tap rates 1/1.5/2.5/4 per s, buy-at-once / look every 30 s / idle — X/TRACKS.md:329-355).
- Presentation: 22 tween call sites, 16 `_process` defs, wall ticks in C+ hit-sound de-dup and D's animation (X/experiments/rock_plus/rock_plus.gd:238; X/experiments/harvest/harvest.gd:244). RNG: ten generators in Lab code. Four have fixed literal seeds (X/experiments/island/island.gd:43 `87`; rock.gd:369 `88`; rock_plus.gd:657 `95`; lab/art/momo.gd:122 `86`); five take their seed from a value the caller passes or the code computes — `100 + n` / `1000 + n` from the level number, or the literal 9 for a goal view (X/experiments/rock/rock_view.gd:44 ← rock.gd:58,178; rock_plus_view.gd:55,95 ← rock_plus.gd:340,345; X/experiments/tree/tree_view.gd:49 ← tree.gd:141-155), or the spawn position and count (X/lab/art/fx.gd:56); one is **never seeded**: the pitch-jitter generator in X/lab/audio.gd:43 (used at :91).
- C/C+ are **tap-rate games**: at 10×/20× a human or scripted finger delivers 1/10–1/20 of the taps per game-second, so accelerated runs are a different play style unless input is scheduled in game time (the 30-minute "browser" runs already fast-forward after 3 real minutes and say so: X/TRACKS.md:371-374).

**`LabSession`** (in memory only; downloadable JSON/CSV in `?dev=1`): actions by kind and minute, refused presses, upgrades (time/level/cost), milestones, idle intervals ≥5 s, metrics, frozen summaries at 0/3/7/10/15/20/30 min with FPS and the experiment's `probe()`, pauses, three-minute "keep playing?" intent — X/lab/session.gd:4-24,62-105; X/lab/host.gd:36-41,181-203; X/README.md:123-139. Trap: `milestone(name, detail)` merges `detail` without overwrite, so a `"name"` key in detail is lost (session.gd:99-105; AGENTS.md:337-339).

**`LabWeb.set_route(id)`**: `location.hash = id`, or for "" `history.pushState` + a synthetic `hashchange` dispatched **synchronously** — X/lab/web.gd:36-44. Callers must change state before the address (double-finish bug recorded for popcorn-glory, AGENTS.md:361). `LabWeb.keep_run` is the Lab's only persistence: `localStorage["funlab.play15.runs.v1"]`, newest 40 — web.gd:52-65; X/README.md:60-64.

**Bridge (`window.funlab`)**: `state()` and read queries `state summary csv history count` always available; `dev_*` only with `?dev=1`, `window.FUNLAB_E2E`, or off the web: `dev_open dev_back dev_restart dev_advance dev_render_info dev_time_scale dev_pause dev_action dev_quiet`, everything else `dev_<x>` is forwarded to `experiment.dev(x, arg)` — X/lab/bridge.gd:4-10,33-96. Compared with the game: read/dev split is explicit, queries are a `match` (not closures in a god object), full render info (draw calls, objects, primitives) is exposed; but there is **no command path for world taps** (C's rock taps arrive only as mouse events) and no `command()`.

**Tests.** Same runner (copy), `tools/test.sh`, `tools/check.sh` (import ×2, editor load, tests) — X/tools/check.sh:1-22. Headless: 17 unit files / 87 cases + 12 integration / 76 cases = 163 (158 at Step 100 before `test_decision`: X/TRACKS.md:390). E2E: 16 specs, 51 `test(` declaration lines (plus 26 conditional `test.skip(` calls; together the 77 first written here) × 3 projects (`phone`, `p720` 720×1280, `desktop`), 180 s timeout, uses the game's Playwright install via symlink — X/tests/e2e/playwright.config.mjs:16-35; X/tools/e2e.sh. Last public full run 125 pass / 7 fail / 39 skip, the 7 passing on rerun (X/TRACKS.md:388-394). Isolation is itself tested: own name, stores only its record, game project untouched, published game pack has no Lab, deploy writes only its folder (X/tests/unit/test_isolation.gd:21-74). CI runs the Lab's `check.sh` in the game's workflow (.github/workflows/momonium.yml:54-56).

**Performance.** Web FPS in headless Chromium on a phone profile: 16–22 quiet, 10–14 under load, collapses to 3–7 in the worst loaded run; desktop ~25 (X/DECISION.md:38-39; X/TRACKS.md:375-379). Render objects are the stable metric; caps: C+ 140 shards (X/TRACKS.md:336,369), E+ up to 83 items on belts (the largest value in the run table, X/TRACKS.md:354; "over 80", :369).

**Status.** Steps 93–100 measured; Step 101 decision memo **awaiting owner approval** with three options (A two games, B one first candidate — provisional preference, C merge only if a small experiment wins); every human-judgment cell is "pending"; `test_decision.gd` asserts the memo stays unapproved and makes no choice (X/DECISION.md:3-5,54-66,114-119; X/tests/unit/test_decision.gd:17-51). If approved, C and/or E become independent game folders with their own name/save/deploy, sharing a copied toolkit (`LabAtlas LabMomo LabFx LabIso LabAudio LabWeb LabSession`, test framework, E2E libs) — X/DECISION.md:102-112.

**For Studio purposes, versus the main game:**

| Aspect | Main game | Fun Lab |
|---|---|---|
| Clock | integer ms, event-scheduled | float seconds, frame-stepped `tick(dt)` |
| Exact 10×/20× | yes via `advance_ms` | **tolerance-limited**: results depend on dt chunking; would need a fixed-dt stepper in `LabHost.step` (one function, host.gd:170-178) and experiments ticking only in whole fixed steps |
| Commands | `sim.execute` (23 types) | one button (`press_action`) + raw mouse taps; `dev_action` only |
| Snapshot/restore | full save/load | **none** (state is read-only `state()`; Restart only) |
| RNG | one saved sim RNG | four literal seeds, five seeds passed in or computed, one audio pitch generator never seeded; none saved |
| Rule/view separation | enforced by test | none: an experiment is a `Control` holding rules + drawing (except extracted pure models such as `TycoonLine`, `*_levels.gd`) |
| Telemetry | bus + analytics/journey | `LabSession` (richer, purpose-built for play studies) |
| Persistence | save + settings + mirror | none, except the 15-minute record |
| Bridge | 76 queries, web-only | small, read/dev split, also callable headless (`LabBridge.query`) |

Capability verdict for the Lab: time **tolerance-limited**, replay **tolerance-limited** (scripted players are deterministic per fixed step, INFERRED same-platform), snapshot/restore **unsupported**, command-driven legal input **partial** (button yes, world taps no). Because the Lab's future shape is undecided, Studio should treat it as a *second, weaker adapter target* (good test of the "tolerance-limited" tier) and take `LabSession`, the read/dev bridge split and `dev_render_info` as design input rather than adopt the Lab wholesale.

---

## Errata (applied 2026-12-14 after review by a separate agent context)

Source of the corrections: `../REVIEW_STEP00.md` (findings R-12, R-26; sampling log 3.3). Every row was re-checked against the checkout at `427335f8`; nothing was run (no Godot, test or export). "Old line" is the line in this file before the correction. `M/` = `momonium/`, `X/` = `momonium/experiments/`.

| # | Review item | Where (section / old line) | Was | Now | Verified against |
|---|---|---|---|---|---|
| 0 | task instruction | header comment, line 7 | "Reproduced here unedited except for this header." | "Corrected on 2026-12-14 after the review by a separate agent context …"; the pointer to `../AUDIT.md` kept on its own line | — |
| 1 | 3.3 row 6, R-26 | §1, line 32 | "166 `test()` declarations × 2 projects" | 149 `test(` declaration lines plus 17 conditional `test.skip(` calls inside test bodies | grep in `M/tests/e2e/specs/*.mjs` (149 and 17) |
| 2 | R-12, 3.3 row 20 | §3.2 row 14, line 107 | rig rest/blink RNG "unseeded" | seeded with the Momo id | `M/src/actors/momo_rig.gd:47,77-80`; caller `M/src/actors/momo_actor.gd:65` |
| 3 | R-12, 3.3 row 27 | §5, line 145 | four "unseeded" presentation RNGs (rig, sit timers, tap pitch, confetti) → "frame-level pixels/audio are not reproducible" | three are seeded (rig: Momo id; sit timers: `id * 7919`; confetti: 7); only the tap-pitch `_tap_rng` is unseeded, so one audio detail is not reproducible. Frames still vary because of real `delta` and wall ticks, not RNG | `momo_rig.gd:79`; `momo_actor.gd:32,60`; `M/src/ui/tier_celebration.gd:33-34`; `M/src/audio/audio_service.gd:214,262` |
| 4 | 3.3 row 33, R-26 (agent only: upheld) | §7, line 172 | `RenderingServer.get_rendering_info` "exists only in the Lab"; the game's `perf` listed as fps and awake counts | the game's `perf` query also returns `draw_calls` (a `Performance` monitor), frame ms, sim ms, memory; object and primitive counts are Lab-only | `M/src/ui/perf_overlay.gd:69-79`; `M/src/app/main.gd:583-589`; `X/lab/bridge.gd:72-74` |
| 5 | 3.3 row 41, R-26 (agent only: upheld) | §10, line 220 | smoke needs ">12 canvas colours" | "≥12" (`>= 12`) | `M/tests/e2e/smoke.mjs:37` |
| 6 | 3.3 row 39, R-26 (agent only: upheld in substance) | §10, line 229 | Lab runner copy has "a 3-line diff … only the header and the meta line" | a 3-hunk diff: header sentence, two usage lines, and the game's two comment lines plus its meta line; 4 lines on the Lab side, 6 on the game side | `diff X/tests/framework/runner.gd M/tests/framework/runner.gd`. The review's "6 lines" is the game side only |
| 7 | follows from R-12 | §14.1 "Capture / evidence" row, line 298 | "seed presentation RNG for reproducible frames" | the only unseeded presentation RNG is the tap pitch | as row 3 |
| 8 | R-12, 3.3 row 45 | §14.2 obstacle 7, line 319 | "seed the 4 unseeded presentation RNGs" | "seed the one unseeded presentation RNG, the tap-pitch generator"; the other three are already seeded | as row 3 |
| 9 | follows from R-12 | §14.3 "Animation, FX, audio output" row, line 335 | "(real-delta, unseeded RNG, wall gaps)" | "(real-delta, wall gaps, one unseeded tap-pitch RNG)"; the verdict (tolerance-limited) is unchanged | as row 3 |
| 10 | R-12, 3.3 row 48 | §15 time model, line 366 | "all generators have fixed literal seeds" | ten generators: four literal seeds, five seeds passed in or computed, one never seeded (`X/lab/audio.gd:43`) | grep for `RandomNumberGenerator` and `.seed =` in `X/experiments`, `X/lab`: `island.gd:36,43`; `rock.gd:366,369`; `rock_view.gd:43-44`; `rock_plus.gd:654,657`; `rock_plus_view.gd:44,55,94-95`; `tree_view.gd:48-49`; `lab/art/fx.gd:55-56`; `lab/art/momo.gd:47,122`; `lab/audio.gd:43,91` |
| 11 | follows from R-12 | §15 comparison table, RNG row, line 389 | Fun Lab: "fixed literal seeds, not saved" | "four literal seeds, five seeds passed in or computed, one audio pitch generator never seeded; none saved" | as row 10 |
| 12 | follows from row 4 | §15 bridge paragraph, line 373 | "render info is exposed" (as a difference from the game) | "full render info (draw calls, objects, primitives) is exposed" | as row 4 |
| 13 | 3.3 row 52, R-26 | §15 tests, line 375 | "77 `test()` × 3 projects" | 51 `test(` declaration lines plus 26 conditional `test.skip(` calls | grep in `X/tests/e2e/specs/*.mjs` (51 and 26) |
| 14 | 3.3 row 53 (drift), R-26 (agent only: upheld) | §15 performance, line 377 | "E+ ~83 items on belts (X/TRACKS.md:336,369)" | 83 is the largest value in the run table at `X/TRACKS.md:354`; `:336,369` carry the 140-shard cap and "over 80" | `X/TRACKS.md:336,346-354,369` |
| 15 | 3.3 row 54 (unverifiable) | §3.1, line 85 | native vs wasm equality unproven | unchanged; not verified (needs execution on both platforms) | — |

Review claims not upheld: none in substance. One detail (row 6): the review counted the runner diff as "3 hunks, 6 lines"; it is 3 hunks with 4 + 6 changed lines.
