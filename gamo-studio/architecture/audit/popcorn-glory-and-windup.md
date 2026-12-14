<!--
Provenance (GAMO Studio Step 00, issue #196)
- Subject: Popcorn Glory and Windup.
- Produced 2026-12-14 by a separate read-only audit agent (Claude Fable 5.2 subagent, own context) against
  commit 427335f8. The agent ran no game, test, export or server; it read source, docs and GitHub issues.
- Claims marked INFERRED are reasoning from code, not observation. Measured baselines are in ../BASELINES.md.
- Corrected on 2026-12-14 after the review by a separate agent context (../REVIEW_STEP00.md); every change is listed in the Errata section at the end of this file.
- Synthesis and decisions: ../AUDIT.md.
- Line numbers refer to commit 427335f8 and will drift.
-->

# GAMO Studio technical audit — Popcorn Glory 0.48.1 and Windup 0.12.1

Read-only audit of checkout `/home/merti/Workspace/gamo-studio-wt` at commit `427335f8` (2026-12-14). Nothing was run: no Godot, no suites, no exports. All paths are relative to the repo root. `INFERRED` marks a conclusion drawn from reading code that no test or document in the checkout states. Line numbers are from this commit.

Reading guide: both games already separate an authoritative, picture-free rules object from views, both own one explicit game clock with named pause reasons, and both expose a JSON bridge (`window.popcorn` / `window.windup`). They differ in the one thing that matters most for exact-tick acceleration: **Popcorn's rules are integer milliseconds and tested invariant to how time is cut; Windup's rules are float seconds with variable `dt` and are not.**

---

# PART A — Popcorn Glory (`popcorn-glory/`)

## A1. Identity

| Item | Value | Evidence |
|---|---|---|
| `config/name` | "Popcorn Glory" (its own desktop `user://` folder) | `popcorn-glory/project.godot:11` |
| Version | 0.48.1 (release candidate, owner Go/No-Go pending) | `popcorn-glory/project.godot:15`, `popcorn-glory/RELEASE_CHECKLIST.md:3` |
| Engine / renderer | Godot 4.7, GL Compatibility (desktop and mobile) | `popcorn-glory/project.godot:14,46-47` |
| Viewport / stretch | 720×1280 portrait, `canvas_items` + `expand`, window override 405×720, handheld orientation 1 | `popcorn-glory/project.godot:29-35` |
| Runtime content scale | `content_scale_factor` 1.3 when the window is landscape | `popcorn-glory/app/main.gd:136-143` |
| Main scene | `res://app/main.tscn`: one `Node` with `app/main.gd` (`PopApp`); the whole tree is built in code | `popcorn-glory/project.godot:13`, `popcorn-glory/app/main.tscn`, `popcorn-glory/app/main.gd:47-88` |
| Autoloads | None, and a test forbids any | `popcorn-glory/tests/unit/test_isolation.gd:54-56` |
| Physics tick | No `[physics]` section: engine defaults (60 Hz, 8 max steps per frame, so `_process` delta is capped near 0.133 s) | `popcorn-glory/project.godot` (sections at 9,20,27,37,44), `AGENTS.md:359` |
| Touch | `emulate_mouse_from_touch=true`; only the mouse copy is counted | `popcorn-glory/project.godot:42`, `popcorn-glory/app/ui/press_area.gd:4-7` |
| Audio buses | SFX, Ambient, declared in `default_bus_layout.tres` (never added at run time) | `popcorn-glory/project.godot:25`, `popcorn-glory/default_bus_layout.tres:4,10` |
| Export presets | "Web" (no threads, no extensions, excludes `tests/ tools/ design/ evidence/`) and "Android (debug)" (`com.heydive.popcornglory`) | `popcorn-glory/export_presets.cfg:3-11,25-26,40-48,80-82` |
| Size | 102 `.gd` files, 31,664 lines: game 18,297, tests 9,701, tools 3,666 | counted with `find`/`wc` |
| Tests | 354 `test_` functions in 31 headless files; 50 browser spec files | counted with `grep`; `popcorn-glory/RELEASE_CHECKLIST.md:48-49` |

## A2. Architecture

- **Authoritative state is one `PopRules` object per run.** It has no picture and no frame clock: time is an integer of milliseconds that moves only through `advance(ms)`, commands go through `execute(cmd)` and answer `{ok, reason}`, and what happened leaves as events `{t, type, data}` drained once per frame (`popcorn-glory/core/rules.gd:4-13,31-45,71-74,105-106`).
- **`PopApp` owns everything around the rules**: route, clock, session log, save, audio, the chooser and the frame (`popcorn-glory/app/main.gd:20-44`). The file header states the contract: "the view asks (command), the app stamps the active time, logs the input, executes it on the rules, and hands the resulting events to the session log and back to the view in the same frame" (`popcorn-glory/app/main.gd:9-12`).
- **Experiments are a registry, not scenes.** Ten entries map an id to a rules script and a view script; `listed` puts a tile on the chooser, `save` and `keep` mark persistence and parking (`popcorn-glory/app/registry.gd:10-54`). The five playable ones are `factory` (the shipped game), `stand`, and the comparison experiments `click` (A), `perfect` (B), `explosion` (C). Code lives in `variants/`; the `experiments/` folder holds only decision documents (`popcorn-glory/experiments/DECISION.md`, `RESULTS.md`).
- **Inheritance chain of rules:** `PopRules` ← `perfect_rules.gd` (hold and release) ← `stand_rules.gd` and `factory_rules.gd` (`popcorn-glory/variants/stand/stand_rules.gd:1`, `popcorn-glory/variants/factory/factory_rules.gd:1`). The factory model is 4,171 lines; its view is 5,229.
- **Data-driven numbers:** `data/economy.json` (28.8 KB, tables per variant) is loaded and validated once by `PopEconomy` (`popcorn-glory/core/economy.gd:4-41`); `data/machines.json` (38.5 KB) holds the forty-machine catalogue. Both are force-included in the export (`popcorn-glory/export_presets.cfg:10`).
- **Presentation reads state two ways:** events of the frame (`on_events`, e.g. `popcorn-glory/app/play_view.gd:230-243`, `popcorn-glory/variants/factory/factory_view.gd:851`) and direct polling of `rules.state()` or fields (`popcorn-glory/variants/perfect/perfect_view.gd:32-33,96-100`). Views never mutate rules: they emit `command(kind, cmd)` (`popcorn-glory/app/play_view.gd:13,126-127`).
- **View-only state is not in the rules:** selected floor, selected machine, open news/contest panel, overview mode (`popcorn-glory/variants/factory/factory_view.gd:41,43,112,139`). It is neither saved nor part of any command.

One played frame (60 fps, tab visible):

```
InputEvent (mouse / touch copy / Space)                 Godot input phase
  PopPlayView._gui_input -> _press()/_release()         app/play_view.gd:87-97
    command.emit(kind, cmd) -> PopApp.on_command        app/main.gd:239-254
      session.record_input(clock.now_ms, kind)          stamped with LAST frame's clock
      rules.execute(cmd) -> {ok, reason}
      _flush(): drain events -> session + view; observe; frame.refresh   app/main.gd:498-505
PopApp._process(delta)                                  app/main.gd:358-377
  wall = now_us - _last_us; pick wall only if wall - delta > 0.05 s
  added = clock.step(...)      # int ms, <= 1000, 0 while paused       app/active_clock.gd:27-34
  rules.advance(added)         # _tick: heat, helper, flow in 50 ms steps
  _flush()
  autosave if clock.now_ms - _saved_at_ms >= 5000
PopPlayView._process(delta) and every other view/UI _process     Godot delta (wall, capped)
PopAudio._process(delta) -> step_beds                    app/audio.gd:324-338
```

## A3. Time and clocks

**Summary.** There is exactly one game-time path (`PopClock` → `PopRules.advance`), and it is integer milliseconds. Everything a player sees or hears runs on Godot's frame delta or on `Time.get_ticks_msec()`. No `Engine.time_scale`, no tween, no `AnimationPlayer`, no particle node and no shader `TIME` exists in game code (grep over `app/ core/ art/ variants/`: `create_tween` 0 call sites; the only `Tween` references are easing constants at `popcorn-glory/art/tokens.gd:72-73`).

| # | Time source or consumer | Evidence | Domain it should belong to | What happens at exact-tick 10x/20x |
|---|---|---|---|---|
| T1 | `PopApp._process(delta)`: the only caller of `clock.step` in play | `popcorn-glory/app/main.gd:358-369` | wall-operational (maps wall time to game time) | Must be bypassed. Studio should drive `clock.add_ms` + `rules.advance` itself, as `dev_advance` does (T5). |
| T2 | Wall frame measurement: `Time.get_ticks_usec()` kept in `_last_us`, used only when `wall - delta > HITCH_S` (0.05 s) | `popcorn-glory/app/main.gd:342-352,362-366` | wall-operational | Meaningless under acceleration. It exists because Godot's delta is capped near 0.133 s (`AGENTS.md:359`) and because taking the larger of two clocks every frame ran the game 1.04x fast (`AGENTS.md:340`). Tested by faking `_last_us` (`popcorn-glory/tests/integration/test_app.gd:192-215`). |
| T3 | `PopClock`: `now_ms` int, float accumulator `_ms_f`, `MAX_STEP` 1.0 s per frame, pause reasons | `popcorn-glory/app/active_clock.gd:19-58` | game | `step()` clamps one call to 1 s: a 20x frame fed as one delta above 1 s is silently shortened. Use `add_ms` (exact, no clamp, `:37-43`). |
| T4 | Hidden-tab pause: `visibilitychange`/`pagehide`/`pageshow` set pause reason "hidden", pause audio, save first, drop `_has_last` | `popcorn-glory/app/web.gd:82-98`, `popcorn-glory/app/main.gd:118-123` | wall-operational | Independent of speed. A Studio "pause" should be its own reason (the clock supports several: `popcorn-glory/tests/unit/test_clock.gd:22-30`). |
| T5 | Dev fast-forward: `dev_advance(ms)` in steps of at most 100 ms through `clock.add_ms` and `rules.advance`, flushing each step | `popcorn-glory/app/main.gd:328-339`, `popcorn-glory/app/bridge.gd:70-73` | game (already a universal-clock seam) | This is the acceleration primitive. 23 of 50 specs already use it (58 calls, counted; 61 lines mention the name, three of them comments or annotation text). It advances rules only: views still animate at wall speed. |
| T6 | Rules time: `now_ms` and `_tick(ms)`; B's `heat_ms`, `cooldown_left`, burn at its exact millisecond | `popcorn-glory/core/rules.gd:41-45`, `popcorn-glory/variants/perfect/perfect_rules.gd:77-96` | game | Exact. |
| T7 | Stand helper cycle, at its exact millisecond inside a step | `popcorn-glory/variants/stand/stand_rules.gd:237-256` | game | Exact. |
| T8 | Explosion show end at its exact millisecond | `popcorn-glory/variants/explosion/explosion_rules.gd:40-58` | game | Exact. |
| T9 | Factory flow in fixed `FLOW_STEP_MS` = 50 steps of absolute `flow_ms`; spoon hold by the millisecond | `popcorn-glory/variants/factory/factory_rules.gd:27,420-434` | game | Exact for commanded runs (tests cut time 3/16/17/50/1000 ms: `popcorn-glory/tests/unit/test_factory_rules.gd:156-181,2715-2734`). INFERRED edge: an automatic burn or spoon drip that falls inside a chunk longer than 50 ms is resolved before that chunk's flow steps (`factory_rules.gd:421-433`), so the lot can enter the lift up to one chunk earlier than it would at 16 ms frames. Feeding a fixed quantum at every speed removes the question. |
| T10 | Hold duration: `press` at `t0`, `release` at `t1`, judged on `heat_ms` | `popcorn-glory/variants/perfect/perfect_rules.gd:58-73,111-121` | game | Exact in game ms. See the hold analysis below. |
| T11 | Input stamps: `session.record_input(clock.now_ms, …)` uses the clock as left by the previous frame | `popcorn-glory/app/main.gd:245-248` | game | One-frame quantisation at 1x (16.7 ms); with N ticks per frame the adapter must place commands on tick boundaries itself. |
| T12 | Autosave every 5,000 game ms; backup every 60,000; restart keeps a backup for 600,000; `saved_unix` from the system clock | `popcorn-glory/app/main.gd:383,401,403,414-431,418` | cadence: wall-operational; currently game ms | At 20x the save is written every 0.25 s of wall time, each a full `to_save` + JSON + checksum + `localStorage` write and read-back. Disable or redirect saves in Studio sessions (`_saves()` is already false with `?seed`, `?scene`, `?trial`: `main.gd:391-392`). |
| T13 | Session log: lines stamped in active ms; `observe` once per flush; idle gap 5 s; `three_minutes` milestone | `popcorn-glory/app/session_log.gd:15-16,36-63` | game (observability) | Milestones `first_affordable` and `three_minutes` take the time of the first flush that sees them, so they depend on how time is cut. Compare with a tolerance or cut time identically. |
| T14 | Idle hints from game ms: ring after 8 s, finger after 20 s; factory repeats every 20 s | `popcorn-glory/app/play_view.gd:15-16,318-322`, `popcorn-glory/variants/factory/factory_view.gd:23-24,640-644` | presentation (reads the game clock) | Hints appear after 0.4–1 s of wall time at 20x. Harmless for QA, wrong for capture evidence. |
| T15 | View `_process(delta)` family, 13 sites besides the app and audio: `play_view` (`_t`, spring, hop, `fx.step`, gains), `perfect_view`, `stand_view`, `explosion_view`, `click_view` (`_pending` impacts), `factory_view` (actors, station, bell, cues, machine motion, spoons, news, motion fx, `_clock`), four design-sheet views, `upgrade_button`, `auto_button`, `money_view` | `popcorn-glory/app/play_view.gd:246-266`, `popcorn-glory/variants/perfect/perfect_view.gd:91-101`, `popcorn-glory/variants/stand/stand_view.gd:265`, `popcorn-glory/variants/explosion/explosion_view.gd:78`, `popcorn-glory/variants/click/click_view.gd:45-48`, `popcorn-glory/variants/factory/factory_view.gd:668-734`, `popcorn-glory/app/ui/upgrade_button.gd:79`, `popcorn-glory/app/ui/auto_button.gd:44`, `popcorn-glory/app/ui/money_view.gd:30` | presentation | Keeps wall speed while the rules run N times faster. Events arrive N times denser; caps absorb them (`PopFx.CAP` 400 at `popcorn-glory/art/pop_fx.gd:9`; motion buckets hold one second of budget at `popcorn-glory/art/motion.gd:11-13`). Cargo journeys (wall-timed, at most 40 at once: `factory_view.gd:2300`) cannot keep up, so "picture cargo = real goods" (G-13, `popcorn-glory/design/QUALITY_GATES.md:24`) is not checkable when accelerated. |
| T16 | Spring integrator `dt` clamped to 1/30 s | `popcorn-glory/app/play_view.gd:203-210` | presentation | Unaffected. |
| T17 | Motion director: `fps_avg` from delta, low effects after 4 s under 22 fps, back after 10 s above 40 | `popcorn-glory/art/motion.gd:36-39,123-141` | presentation (adaptive quality) | Depends on machine load, never on game state. A capture taken under load can differ from one taken idle; pin with `?fx=low` or `?motion=reduce` (`popcorn-glory/app/route.gd:24-25,34-35`). |
| T18 | Wall-clock gates in the UI: restart arming 2,500 ms (`Time.get_ticks_msec` plus the only `SceneTreeTimer` in game code); contest list "settle" 600 ms; dev cargo storm deadline | `popcorn-glory/app/frame.gd:233-253`, `popcorn-glory/variants/factory/factory_view.gd:1706,1689-1693,1738`, `:2327,2338` | wall-operational (human reaction time) | Correct to stay on the wall clock. Pixel-driven agents at speed must respect them; command-driven input bypasses them (the contest gate lives in the view, not in the rules). |
| T19 | Audio: per-sound minimum gap, duck window and voice bookkeeping on `Time.get_ticks_msec()`; bed fades on frame delta clamped to 0.25 s; B's sizzle pitch polled from rules state each frame | `popcorn-glory/app/audio.gd:40,53-55,187-198,256,324-338`, `popcorn-glory/variants/perfect/perfect_view.gd:96-100` | presentation | No scheduled audio, so nothing piles up: at 20x most sounds are refused by their gap. Audio assertions (`played`, peaks, RMS) are valid at 1x only. |
| T20 | Render-frame counters: baked textures wait 3 drawn frames; goods cache uses process frames because headless draws none | `popcorn-glory/variants/factory/actor.gd:138-145,189-193,373-380`, `popcorn-glory/variants/factory/factory_view.gd:1111-1113,3793-3799` | presentation (render) | Independent of game speed; a headless run never completes a bake. |
| T21 | Belt shader: no `TIME`; a `phase` uniform advanced by view delta while a line runs | `popcorn-glory/art/belt.gdshader:6`, `popcorn-glory/variants/factory/factory_view.gd:5109-5114` | presentation | Unaffected. |
| T22 | Profiling: moving averages of sim and flush ms, per-section view timings | `popcorn-glory/app/main.gd:367-375`, `popcorn-glory/variants/factory/factory_view.gd:656-669` | wall-operational | Reusable as a Studio metric. |
| T23 | Trial protocol: log button after 180,000 game ms | `popcorn-glory/app/frame.gd:295-297`, `popcorn-glory/app/session_log.gd:16` | game | Exact. |
| T24 | Offline progress | none: a reload continues from the saved `active_ms`, never the wall clock (`popcorn-glory/app/main.gd:471`, `popcorn-glory/design/SAVES.md:77-85`) | — | Nothing to accelerate or to fake. |
| T25 | Capture tools pin `Engine.max_fps = 60` and wait in frames | `popcorn-glory/tools/capture.gd:28`, `popcorn-glory/tools/sprite_audit.gd:35` | wall-operational | Reusable convention (root lesson: frames are not seconds under Xvfb). |

### The hold mechanic: what "accelerated QA" can and cannot mean

1. **In the rules a hold is a pair of commands and a count of game milliseconds.** `press` sets `heating` and zeroes `heat_ms`; `advance` adds to it; `release` judges it against the gold window (opens 1,400 ms after the press, 450 ms wide plus 50 per level up to 800, ±40 ms edge grace for the stand and the factory) (`popcorn-glory/variants/perfect/perfect_rules.gd:41-55,65-73,107-121`, `popcorn-glory/data/economy.json:19-25,42-51`). Nothing here knows about wall time.
2. **Therefore a command-driven hold is exact at any speed.** "press, advance exactly 1,460 ms, release" gives the same outcome at 1x, 20x or headless. The unit tests and simulators already play this way (`popcorn-glory/tests/unit/test_factory_rules.gd:156-166`, `popcorn-glory/tools/sim/runner.gd:172`), and the capture tool has a step language for it: `p,w1600,r` (`popcorn-glory/tools/capture.gd:14-16`).
3. **What ties the mechanic to a real finger is outside the rules, and acceleration cannot test it:**
   - the wall-to-game mapping of T1–T3 (hitch substitution, the 1 s cap, the 1.04x bias);
   - input latency, measured at +100 to +210 ms on a loaded machine, which the game now counts (`popcorn-glory/tests/e2e/lib/pop.mjs:89-91`);
   - frame quantisation of the press and release stamps (T11);
   - whether a person can see the ring and hear the heat cue in time (views and audio, T15 and T19).
   These need real-time runs: `stall09` blocks the main thread 0.8 s during a hold and requires the judged hold to stay within 250 ms of the finger (`popcorn-glory/tests/e2e/specs/stall09.spec.mjs:9-36`; gate G-02 at `popcorn-glory/design/QUALITY_GATES.md:11`).
4. **Pixel-level input at accelerated speed is not usable for holds.** At 10x one 16.7 ms frame is 167 game ms (37% of the 450 ms gold); at 20x it is 333 ms (74%). A harness that holds a mouse button for real milliseconds while the game clock runs fast measures the harness, the same class of error as the blind tool that captured mid-hold (`AGENTS.md:360`, `popcorn-glory/tools/blind/README.md:54-57`).
5. **Proposed split for Studio.** Skill-independent QA (economy, flow conservation, saves, news, contests, 60-minute careers) runs accelerated with scripted holds expressed in game ms. Anything about feel, latency or readability is a 1x wall-clock gate and must be labelled as such in reports. A scripted hold should carry its intent ("gold + 25%", as `holdGold` does at `pop.mjs:92-95`) so the same scenario is meaningful after a balance change.

## A4. Physics and movement

No engine physics: no `_physics_process`, no body, area or collision node anywhere in game code (grep). All motion is custom and presentational: a damped spring for the machine squash (`popcorn-glory/app/play_view.gd:36-42,203-210`), a fixed pool of effect pieces integrated per frame (`popcorn-glory/art/pop_fx.gd:9,86`), customer actors and cargo journeys stepped by view delta (`popcorn-glory/variants/factory/factory_view.gd:721,2889`). Goods positions in the model are queue membership, not coordinates (`popcorn-glory/variants/factory/factory_rules.gd:29-37`).

## A5. RNG

- **Factory rules: six independent `RandomNumberGenerator`s** (arrivals, orders, automatic kettles, packing overfill, cast, news), each derived from one seed with fixed offsets, default seed 20261116 (`popcorn-glory/variants/factory/factory_rules.gd:96-114`). Every draw restores the generator from a saved integer state and writes the state back (`:1013-1052,2550-2552,2585-2587,3059-3061,3170-3172,3780-3787`), and all six states are in the save (`:3806-3810`). So a normal run is seeded identically for every player, and a restored run continues the same draws (`popcorn-glory/tests/unit/test_factory_rules.gd:2727-2734`).
- **`?seed=N` or `--seed N`** reseeds a fresh run and disables load and save for it (`popcorn-glory/app/route.gd:30-31,49-52`, `popcorn-glory/app/main.gd:34-36,528-529,392`, `popcorn-glory/variants/factory/factory_rules.gd:2930-2943`).
- **A, B, C and the stand use no randomness in rules** (grep: no `rng`/`rand` in `variants/click`, `perfect`, `explosion`, `stand` rules).
- **Floats in the model:** `kitchen_heat` and `popularity`. Popularity is kept in hundredths because 54.20000000000006 did not survive a save (`popcorn-glory/variants/factory/factory_rules.gd:3098`, `AGENTS.md:282`). `kitchen_heat` is a plain float saved as JSON (`:2694-2705,3808,3933`). INFERRED: exact equality across builds for different CPU targets (web wasm against native) is untested.
- **View randomness** is one generator seeded with 1 per view (`popcorn-glory/app/play_view.gd:29,52`), consumed in event order and per frame, so effect pictures are reproducible only with identical frame timing. Customer looks derive from ids by hashing (`popcorn-glory/art/cast_art.gd:43`).

## A6. Input

- **One input path:** the play view's `_gui_input` accepts the left mouse button only (touch arrives as its mouse copy), press on down and release on up (`popcorn-glory/app/play_view.gd:87-97`). Space and Enter map to the same press and release through `PopApp._unhandled_input`; Escape goes back (`popcorn-glory/app/main.gd:485-495`).
- **Lost focus ends a hold** as a release, so a held kettle cannot burn because the key-up went elsewhere (`popcorn-glory/app/play_view.gd:113-123`; the factory spoon does the same at `popcorn-glory/variants/factory/factory_view.gd:598-603`).
- **Buttons fire on release inside the rect**, with a `denied` signal when disabled (`popcorn-glory/app/ui/press_area.gd:27-41`).
- **Stand shake** is mouse motion while held, turned into `shake` commands per direction change (`popcorn-glory/variants/stand/stand_view.gd:123-169`).
- **Factory hit-testing order** on press: news, spoon, machine slot, floor badges, kettle floor, detail panel (`popcorn-glory/variants/factory/factory_view.gd:553-584`). Keys 1–3 toggle floors (`:606-619`).
- **Command vocabulary** reaching `rules.execute`: `press`, `release`, `buy`, `buy_auto`, `buy_packer`, `buy_sign`, `build`, `buy_line`, `pause_all`, `sell_machine`, `upgrade_machine`, `pause_machine`, `pause_floor`, `select_machine`, `refill`, `set_flavor`, `finish_press`, `finish_release`, `news_read`, `news_focus`, `contest_enter`, `contest_cancel`, `contests_seen`, plus the stand's `shake` and `recipe` (`popcorn-glory/variants/factory/factory_rules.gd:333-381`, `popcorn-glory/core/rules.gd:31-37`, `popcorn-glory/variants/stand/stand_view.gd:134,162`). Every refusal is a reason key, never a sentence (`popcorn-glory/core/rules.gd:11`).
- **Routes:** the experiment is the address hash; options are query parameters or command-line arguments (`popcorn-glory/app/route.gd:8-54`). `open()` and `back()` change the screen first and the address second, because `set_route` dispatches `hashchange` synchronously and once finished the same run twice (`popcorn-glory/app/main.gd:153-168`, `popcorn-glory/app/web.gd:60-66`, `AGENTS.md:361`).
- **Dev bridge `window.popcorn`:** `state()`, `call(name, arg)`. Read-only queries (`state`, `summary`, `log`, `log_document`) always answer, including on the public build; `dev_*` hooks need `?dev=1` or `window.POPCORN_E2E = true` set before load, and are always allowed off the web (`popcorn-glory/app/bridge.gd:10-15,43-59`). Hooks: `dev_open`, `dev_back`, `dev_restart`, `dev_advance`, `dev_save`, `dev_money`, `dev_news`, `dev_contest`, `dev_build`, `dev_fill_bin`, `dev_level`, `dev_sound`, `dev_bake`, `dev_draws`, `dev_hide`, `dev_cargo`, `dev_render_info` (`:60-173`). **There is no generic "execute this command" hook**; only `dev_build` goes through `on_command` (`popcorn-glory/app/main.gd:285-306`).
- **Browser test library** `tests/e2e/lib/pop.mjs`: sets `POPCORN_E2E`, fakes a hidden tab (visibility state, event, held `requestAnimationFrame`), taps named rects from `state().rects`, holds with CDP touch events or the mouse, `holdGold()`, FPS sampling, fails any test with a page or console error (`popcorn-glory/tests/e2e/lib/pop.mjs:9-25,51-66,70-95,102-107,112-123`). `state().rects` gives window-pixel rectangles of everything tappable (`popcorn-glory/app/main.gd:640-666`).

## A7. Events, observability and debug

- **Rules events** carry the ids of the goods they move, so a view or an auditor can follow each lot, pack and customer (`popcorn-glory/variants/factory/factory_rules.gd:24-25`).
- **Session log** `PopSession`: one line per input, rules event, milestone, idle gap and reset; `summary()`; JSON and CSV (`popcorn-glory/app/session_log.gd:4-13,70-89`). `log_document()` adds build, variant, viewport and active time (`popcorn-glory/app/main.gd:173-177`). Local only, downloadable with `?dev=1` (`popcorn-glory/FUN_FIRST.md:22-33`).
- **Gap for replay:** an input line records only its kind, not the command's arguments (`popcorn-glory/app/session_log.gd:36-42`, `popcorn-glory/app/main.gd:245-248`), and `buy` lines record `what` but not the card's full command (`:219-221`).
- **`state()`** returns version, screen, experiment, window, rects, save info, `run` (rules state), `clock_ms`, pause reasons, effect counts, audio debug, and the factory view's `debug_state` (`popcorn-glory/app/main.gd:622-637`, `popcorn-glory/variants/factory/factory_view.gd:2955`).
- **Render and cost probes:** `dev_render_info` (draw calls, objects, primitives, nodes, static memory, FPS, process ms, bake counts, SubViewports, sim/flush/view profiles), `dev_draws` (which canvas items redraw and how often), `dev_hide` (hide one layer to cost it) (`popcorn-glory/app/bridge.gd:119-173`).
- **Blind-play harness** `tools/blind/`: a session daemon with a fresh browser profile and no test hooks, a player CLI (`look`, `tap`, `hold`, `drag`, `path`, `wait`, `note`, `status`), evaluator tables, a post-hoc audit of the player agent's tool calls, and a prepared-save option (`popcorn-glory/tools/blind/README.md:7-11,27-35,66-72,77-79`). Outputs per run: `actions.jsonl`, `state.jsonl`, `errors.jsonl`, `game_log.json` (and one per experiment), `summary.json`, video (`popcorn-glory/tools/blind/session.mjs:47-49,101-133`). Wall-clock `held_ms` is logged beside the game's own judged hold (`:157-164`).
- **Simulators on the real rules:** `tools/selftest.gd`, `tools/sim/runner.gd` (21 behaviours, invariants at every event, and `--replay` of a browser run's log), `tools/sim/stand.gd`, `career39.gd`, `news37.gd`, `contests38.gd`, `customers36.gd`, `flavor35.gd`, `tools/bench/forty.gd` (`popcorn-glory/TESTS.md:170-177`, `popcorn-glory/tools/sim/runner.gd:3-15,258-299`).

## A8. Save and settings

- **Store:** web uses `localStorage` under `popcorn-glory.<name>` (synchronous, written before a phone kills a hidden tab); elsewhere `user://popcorn_glory_<name>.json` with write-to-temp then rename (`popcorn-glory/app/save_store.gd:7-17,40-67`). A test keeps every other script away from storage (`popcorn-glory/tests/unit/test_isolation.gd:8-25`).
- **Envelope:** schema 1, game, experiment, version, `active_ms`, `saved_unix`, sha256 of the rules text, then the rules dictionary; additive keys only so older builds still read newer saves (`popcorn-glory/app/save_doc.gd:7-29,34-61`).
- **Keys:** `factory.v1`, `stand.v1`, each with `.bak` (last good, refreshed once a minute of play) and `.rejected` (a refused save set aside, never overwritten); settings `sound` and `motion` (`popcorn-glory/app/main.gd:395-396,420-431,438-461,190,198`).
- **Factory snapshot content:** clocks (`now_ms`, `flow_ms`), money and tiers, every goods list, machines, six RNG states, news, contests, popularity, statistics (`popcorn-glory/variants/factory/factory_rules.gd:3798-3818`). `from_save` validates conservation and limits and applies nothing on refusal (`:3834-3836`, `popcorn-glory/design/SAVES.md`). **Not kept by design:** a heat in progress, the cooldown, a spoon hold (`:3794-3796,3956`); the stand likewise (`popcorn-glory/variants/stand/stand_rules.gd:281-282,331-334`).
- **A, B and C have no save.** Leaving the stand parks its rules, clock and session in memory; only restart ends it (`popcorn-glory/app/main.gd:561-574`).
- **Restart** on saved experiments is two taps within 2.5 s; the old run stays in `.bak` for the first ten minutes of the new one (`popcorn-glory/app/frame.gd:229-253`, `popcorn-glory/app/main.gd:576-583`). There is no prestige.
- **Isolation hazards:**
  1. Web saves are per origin: a Studio session on the public URL with `?dev=1` and `dev_money` or `dev_build` writes into the player's real `factory.v1` unless `?seed`, `?scene` or `?trial` is set or the profile is fresh (`popcorn-glory/app/main.gd:257-261,391-392`).
  2. Native runs share `user://popcorn_glory_*`; tests and capture avoid it with `save_prefix` (`popcorn-glory/app/main.gd:384-385`, `popcorn-glory/tools/capture.gd:46-51`). A Studio adapter must set a prefix too.
  3. Recovery page `web/saves.html` reads and restores the same keys (`popcorn-glory/app/save_store.gd:12-14`).

## A9. Assets, animation, audio

- **Art is code plus one atlas.** Machines, environment, cast and factory pieces are drawn procedurally (`popcorn-glory/art/machine_art.gd`, `env_art.gd`, `cast_art.gd`, `factory_art.gd` 946 lines); small sprites come from `assets/atlas/sprites.png` + `sprites.json`, built from `art_src/*.svg` by `tools/build_atlas.gd`, `tools/render_svg.gd`, `tools/svg_png.cjs`.
- **Animation is procedural** (no `AnimationPlayer`): springs, sine breathing, timed poses. Customer motion is audited by rendering 36 frames per pose and measuring foot slide, centre jump and height change (`popcorn-glory/TESTS.md:102`, `popcorn-glory/tools/sprite_audit.gd`).
- **Baking:** actors and machine icons are drawn once into transparent `SubViewport`s and reused (`popcorn-glory/variants/factory/actor.gd:138-145`, `AGENTS.md:298-300`).
- **Capture:** `tools/capture.gd` renders the real app under Xvfb at a given size, with scripted steps (`popcorn-glory/tools/capture.gd:3-19`) and `--draws` layer costing (`:218-232`); `tools/check_gold_on_top.gd` is a render assertion in `check.sh` (`popcorn-glory/tools/check.sh:23-27`); `tools/contact_sheet.sh`, `tools/views48.mjs` make sheets.
- **Audio:** 32 Ogg files synthesised by `tools/build_audio.py`; sound classes with voice stealing, per-sound gaps, ducking, four looping beds whose levels follow what is really running (`popcorn-glory/app/audio.gd:12-24,26-63`, `popcorn-glory/app/soundscape.gd:4-47`).
- **Audio measurement:** `tests/e2e/lib/audio_tap.mjs` meters the page's real output on the audio thread (RMS over 23 ms, peak, stereo, buffer and source counts, a recorder) (`popcorn-glory/tests/e2e/lib/audio_tap.mjs:1-13`). There is no onset-latency library in this game (that one is `momonium/experiments/tests/e2e/lib/onset.mjs`, per `AGENTS.md`).

## A10. Tests

- **Framework:** a copied in-repo runner (`extends SceneTree`), cases are `test_*` methods of scripts extending `tests/framework/test_case.gd`; engine errors logged during a case fail it through a `Logger`; exit code is the failure count (`popcorn-glory/tests/framework/runner.gd:3-15,20-31,62-86,101`).
- **Commands** (`popcorn-glory/TESTS.md:7-15`, `popcorn-glory/tools/test.sh:4-6`, `popcorn-glory/tools/e2e.sh:4-7`):

```bash
popcorn-glory/tools/test.sh [unit|integration] [filter]     # headless; fails on SCRIPT ERROR, parse errors, leaks; 1800 s kill switch
popcorn-glory/tools/check.sh                                # import x2, editor load, tests, render check under Xvfb (what CI runs)
popcorn-glory/tools/deploy.sh                               # web export into docs/popcorn-glory/
popcorn-glory/tools/e2e.sh [specs/x.spec.mjs] [--project phone]   # Playwright against docs/ or POPCORN_E2E_BASE
popcorn-glory/tools/test_all.sh [--focused|--slow|--perf|--only=a,b|--public|--no-headless]   # all stages, one report
godot --headless --path popcorn-glory --script res://tools/sim/runner.gd -- [--replay /abs/log.json]
```

- **Counts:** 354 headless cases in 31 files (172 of them in `test_factory_rules.gd`); the release run reports 24,130 checks in 698 s (`popcorn-glory/RELEASE_CHECKLIST.md:48`). Browser: 50 spec files, 8 Playwright projects (three everyday sizes run every spec except `responsive07`, which all three ignore through `testIgnore: /responsive07/` although the comment above them says "every spec"; five matrix sizes run `responsive07` and `ui44`) (`popcorn-glory/tests/e2e/playwright.config.mjs:35-46`); the public 0.48.1 run was 314 passed, 0 failed, 57 skipped over 45 specs in 2 h 53 min (`popcorn-glory/RELEASE_CHECKLIST.md:47-51`).
- **Spec selection is derived from the folder**, with named on-demand exceptions and a focused set (`popcorn-glory/tools/specs.mjs:15-39`). The report records load, memory, git SHA, and marks a check PASSED, FAILED or SKIPPED with its reason (`popcorn-glory/tools/test_all.sh:15-20,35,61-64,89-90`).
- **CI** `.github/workflows/popcorn-glory.yml`: path-filtered push and PR, manual dispatch, weekly cron Monday 03:17 UTC; sparse checkout of the game; Godot 4.7-stable cached; runs `tools/check.sh` only; 30-minute timeout; log kept 14 days (`.github/workflows/popcorn-glory.yml:11-19,25-31,33-37,54-63`). The browser suite is not in CI (`:6-8`).
- **Reusable by Studio as is:** the runner and `test_case.gd`; `tools/test.sh` output scanning; `pop.mjs` (ready check by colour count, hidden-tab fake, rect tapping, CDP holds); `audio_tap.mjs`; `png.mjs`; `specs.mjs` + `run_info.mjs` + `summarize.mjs` (derived lists, PASSED/FAILED/SKIPPED with reasons, load recorded); the blind harness with its audit; `tools/sim/runner.gd --replay` as the seed of a replay verifier; save fixtures with checksums (`popcorn-glory/tests/fixtures/saves/SHA256SUMS`).

## A11. Build, export, deploy

- **Own deploy script, not the shared `deploy-web.sh`:** the shared runner rewrites the address and drops the hash, which would break `#factory` links (`popcorn-glory/tools/deploy.sh:7-12`). It exports to a temp folder, fails if the pack contains `res://design|tests|tools|evidence/` (`:36-41`), names engine and pack by content hash, reuses the shared engine in `docs/engine/` (`:43-48`), patches Godot's own page (asserting each replaced string occurs exactly once, `:59-79`), keeps two packs, writes `version.json` with pack, size, engine, Godot version and source commit (`:81-97`), and fails if anything outside its folders changed (`:99-103`).
- **Web shell specifics:** `translate="no"` and a notranslate meta (a real phone's translate prompt covered the UI) (`popcorn-glory/tools/deploy.sh:70-74`); canvas resize policy 2, focus canvas on start (`popcorn-glory/export_presets.cfg:32-33`).
- **Release checklist** (`popcorn-glory/RELEASE_CHECKLIST.md`): what ships, how to rebuild (`:23-31`), platform status (Web candidate; Android debug APK tried on a Samsung S23; PC and iOS untested, `:38-43`), the release matrix (`:45-76`), performance (`:86-95`), save and rollback (`:97-102`), owner decisions (`:106-111`).
- **Store documents:** `STORE.md` (English and Korean text, true screenshots, a 25 s teaser), `RELEASE_NOTES.md`, `CREDITS.md`, `web/about.html`, `web/saves.html`, `web/scorecard.html`.

## A12. Performance

| Budget or measurement | Value | Evidence |
|---|---|---|
| Draw calls | ≤ 200 in the first 10 minutes, ≤ 300 with 40 machines (gate G-31); measured maximum 139 | `popcorn-glory/design/QUALITY_GATES.md:42`, `popcorn-glory/TESTS.md:29` |
| Effect pieces | ≤ 400 (`PopFx.CAP`) | `popcorn-glory/art/pop_fx.gd:9` |
| JS heap | < 30 MB growth in a minute; 10-minute slope < 2 MB/min (G-30). Measured 1.98 MB/min at 44 machines: a narrow pass | `popcorn-glory/design/QUALITY_GATES.md:41`, `popcorn-glory/RELEASE_CHECKLIST.md:93` |
| FPS | Recorded, not gated, except collapse below 10: the same still screen measured 60 and 39 within 30 minutes on the shared machine | `popcorn-glory/TESTS.md:29` |
| Real phone (S23) | New factory 58–60 fps; 44 machines 13.2 fps against a target of 55: **missed** | `popcorn-glory/RELEASE_CHECKLIST.md:90-91` |
| Desktop, software WebGL, 44 machines | 13.8–15.3 fps against a Step 33 target of 20: missed | `popcorn-glory/RELEASE_CHECKLIST.md:92` |
| Pack | 1,007,040 bytes (gate ≤ 2 MB); shared engine wasm 39.5 MB uncompressed | `popcorn-glory/RELEASE_CHECKLIST.md:17`, `popcorn-glory/design/QUALITY_GATES.md:44` |
| First frame | 1.98–2.23 s local, 3.7–4.0 s on the phone | `popcorn-glory/RELEASE_CHECKLIST.md:94` |
| Headless suite | 540–560 s locally, about 11 minutes on CI | `popcorn-glory/tools/test.sh:25-28`, `.github/workflows/popcorn-glory.yml:31` |

Known cost drivers recorded in the repo: every redrawn polygon grows the engine's GL id tables on the web (R-01, `popcorn-glory/design/QUALITY_GATES.md:52`), which is why the factory view redraws layers only when a key changes (`popcorn-glory/variants/factory/factory_view.gd:647-652,679-707`).

## A13. Known defects, limitations, open questions

- **No open GitHub issue names Popcorn** (`gh issue list --repo 7bvcxz/gamo --state open --search "popcorn in:title"` returned none on 2026-12-14). The roadmap steps 13–48 (#126–#161, `popcorn-glory/PROGRESS.md:8`) are not in the open list; the game waits for an owner Go/No-Go (`popcorn-glory/OWNER_REVIEW.md:42-44`).
- **Phone performance at 44 machines** is the main release risk; the cause is attributed mostly to the engine's render path (`popcorn-glory/OWNER_REVIEW.md:24,32`).
- **Heap growth** passes its gate narrowly and may be faster on a 60 fps screen (`popcorn-glory/OWNER_REVIEW.md:26`).
- **Design limits:** packing bottleneck idles the hand; contest prizes are small for a large factory and some are won automatically; only 19–26 of 44 machines work on average because demand is the limit (`popcorn-glory/OWNER_REVIEW.md:27-28`).
- **Usability found by blind runs:** unnamed icon numbers, device meanings, the motion button; none of five blind runs changed a recipe (`popcorn-glory/OWNER_REVIEW.md:29`).
- **No human evaluation yet**; fun scores are AI proxy judgements (`popcorn-glory/OWNER_REVIEW.md:19-21`).
- **Untested platforms:** PC desktop exports and iOS (`popcorn-glory/RELEASE_CHECKLIST.md:42-43`). Rollback of a deploy was never actually performed (`:81`).
- **Stale documentation about the clock cap:** the cap is 1.0 s (`popcorn-glory/app/active_clock.gd:19`), but `FUN_FIRST.md:18`, `TESTS.md:42` and the name and header of the unit test still say a quarter second (`popcorn-glory/tests/unit/test_clock.gd:3-4,16-19`, whose assertions check 1 s).
- **Open questions for Studio:** (1) is the chunk-size edge in T9 real, and should `dev_advance`'s 100 ms step become 50 ms or less; (2) should A, B and C gain `to_save`/`from_save` so every experiment snapshots the same way; (3) which view state must a snapshot carry for a capture to be reproducible.

## A14. Studio adoption assessment

| Capability | Class | Basis |
|---|---|---|
| Typed command registry with `{ok, reason}` answers | **common** (contract), **adapter-specific** (mapping) | `execute(cmd)` already is this (`popcorn-glory/core/rules.gd:31-37`); the adapter lists the vocabulary of A6 |
| Universal game clock with pause reasons, integer ms | **common** | `PopClock` is a reference shape (`popcorn-glory/app/active_clock.gd`) |
| Exact-tick acceleration | **adapter-specific** | drive `clock.add_ms` + `rules.advance` + `_flush` in a fixed quantum (`popcorn-glory/app/main.gd:328-339`) |
| State inspection | **common** (transport), **game-specific** (schema) | `state()`, `rules.state()`, `debug_state` |
| Event log and run summary | **common** | `PopSession` lines and `summary()` |
| Snapshot and restore | **adapter-specific** | `to_save`/`from_save` for factory and stand only; envelope with checksum is reusable |
| Deterministic replay | **adapter-specific** | needs command payloads recorded; verifier seed exists (`tools/sim/runner.gd:260-299`) |
| Capture and evidence | **common** | Xvfb capture, Playwright shots, video, audio tap |
| Render and heap budgets as gates | **common** | `dev_render_info`, CDP heap sampling |
| Hidden-tab and focus handling | **common** | reason-based pauses |
| Hold-timing feel gates (latency, hitch, readability) | **game-specific** | 1x wall-clock only (A3) |
| Adaptive effects and audio grammar | **game-specific** | `art/motion.gd`, `app/audio.gd` |
| Blind AI playtest | **common** harness, **game-specific** prompts and evaluators | `tools/blind/` |
| Time-aware presentation (views on a Studio presentation clock) | **defer** | 13 view `_process` sites and audio gaps on wall time; large refactor, low QA value |
| Android device lab | **defer** | debug APK only, shared phone |

**Top obstacles and the least intrusive way through**

1. **The frame loop owns the clock.** `PopApp._process` computes wall time and calls `clock.step` (`popcorn-glory/app/main.gd:358-369`). Approach: add a "studio" pause reason so `step` returns 0 (`popcorn-glory/app/active_clock.gd:27-29`), then call a `dev_advance`-style loop with a fixed quantum from the adapter. No change to rules; one small method beside `dev_advance`, or reuse `dev_advance` as is through the bridge.
2. **No generic command hook on the bridge.** Add one `match` arm (`dev_command` → `_app.on_command(kind, cmd)`, plus `buy`, `buy_auto`, `restart`) in `popcorn-glory/app/bridge.gd:60` so commands are stamped, logged and flushed exactly like real input. UI reachability (which card is showing, contest settle) is not checked by the rules; a "legal input" claim at command level means "the rules accept it", and pixel-level legality needs the rect-driven path of `pop.mjs`.
3. **Replay needs the arguments.** Record the full `cmd` in the input line (`popcorn-glory/app/main.gd:245-248`) or keep a separate adapter-side journal of `(now_ms, kind, cmd)`. Dev hooks that mutate state directly (`dev_money`, `dev_level`, `dev_fill_bin`: `main.gd:257-325`) must be journalled as setup, not as play.
4. **Snapshots drop in-flight hand state** (heat, cooldown, spoon) and do not exist for A, B, C; parked runs and the session log are outside the save (`popcorn-glory/variants/factory/factory_rules.gd:3794-3796`, `popcorn-glory/app/main.gd:567`). Approach: an adapter-level snapshot = save dictionary + `{heating, heat_ms, cooldown_left, finishing}` + clock + session counters, restored by setting fields after `from_save`; or snapshot only at quiescent points (no heat, no spoon).
5. **Isolation tests constrain where an adapter may live.** Game sources may not mention `../`, another game's name, `HTTPRequest`, `WebSocket`, or use any autoload (`popcorn-glory/tests/unit/test_isolation.gd:8-11,54-56`). The export also excludes `tools/` and the deploy fails if `tools/` is in the pack (`popcorn-glory/tools/deploy.sh:36-41`). So: native adapter under `tools/` (a `SceneTree` script that instantiates `app/main.tscn`, as `tools/capture.gd:44-51` does) and, on the web, the existing bridge.
6. **Saves at accelerated cadence and shared storage** (T12, A8). Always start Studio runs with a save prefix, a fresh profile, or `?seed`.

**Capability verdict per subsystem**

| Subsystem | Verdict |
|---|---|
| Rules of all five experiments at a fixed quantum | **exact deterministic** |
| Rules across different chunk sizes | exact for commanded runs (tested); **tolerance-limited** in the T9 edge until verified |
| Clock through `add_ms` | **exact deterministic** |
| Clock through `_process` (wall) | **tolerance-limited** by design |
| Snapshot/restore, factory and stand, at quiescent points | **exact deterministic** (tested mid-cycle for machines) |
| Snapshot/restore mid-hold; A, B, C | **unsupported** without the adapter additions above |
| Replay of A, B, C | **exact deterministic** (existing tool) |
| Replay of factory and stand | **unsupported** today (payloads missing); exact once journalled |
| Session-log milestones and idle lines | **tolerance-limited** (frame-granular) |
| Views, effects, cargo journeys | **tolerance-limited** at 1x, **unsupported** for equivalence when accelerated |
| Audio | **tolerance-limited** at 1x, **unsupported** when accelerated |
| Hold feel, latency, hitch behaviour | 1x wall-clock gates only |

---

# PART B — Windup (`windup/`, "The Wind-Up Atelier")

## B1. Identity

| Item | Value | Evidence |
|---|---|---|
| `config/name` | "Windup" (its own `user://` folder) | `windup/project.godot:13` |
| Version | 0.12.1, a vertical-slice candidate: GO for human playtests, NO-GO for expansion | `windup/project.godot:17`, `windup/design/RELEASE_CANDIDATE.md:98-105` |
| Engine / renderer | Godot 4.7, GL Compatibility | `windup/project.godot:16,39-40` |
| Viewport / stretch | 1280×720 landscape ("PC first"), `canvas_items` + `expand` | `windup/project.godot:25-28` |
| Main scene | `res://scenes/main.tscn`: one `Node` with `src/app/main.gd` (`WindupMain`); the tree is built in code | `windup/project.godot:15`, `windup/scenes/main.tscn`, `windup/src/app/main.gd:50-105` |
| Autoloads / physics | None; no `[physics]` section (engine defaults) | `windup/project.godot` (sections at 11,23,30,37) |
| Touch | `emulate_mouse_from_touch=true`, mouse copy only | `windup/project.godot:35` |
| Audio buses | Music, Ambience, Effects, declared in the layout (a test checks it) | `windup/default_bus_layout.tres:4,10,16`, `windup/tests/unit/test_project.gd:16-20` |
| Export presets | "Web" only, no threads, excludes `tests/ tools/ design/ evidence/` | `windup/export_presets.cfg:3-11,26` |
| Size | 42 `.gd` files, 5,765 lines: game 3,476, tests 1,562, tools 727 | counted with `find`/`wc` |
| Tests | 75 `test_` functions in 19 headless files; 10 browser spec files with 11 `test(` declarations = 16 tests per project (two declarations sit in loops: 3 profiles in `profiles04.spec.mjs:63-64`, 4 variants by default in `variants06.spec.mjs:22-27`), 2 projects | counted with `grep`; `windup/tests/e2e/playwright.config.mjs:30-33` |

## B2. Architecture

- **Rules are one picture-free object, `Atelier`**: one currency (energy), one action (a quarter turn), dolls that wake in a fixed order; "no nodes, no drawing, no real time: `tick(dt)` is the only clock" (`windup/src/game/atelier.gd:4-12`). It emits four signals instead of an event queue (`:14-17`) and keeps an accounting identity `energy == manual_energy + auto_energy - spent` (`:11-12,198-200`).
- **`WindupMain` owns** the run configuration, the clock, telemetry, balance, the rules, the view, the HUD, three audio nodes, the save store and the settings (`windup/src/app/main.gd:14-41`). Every new game goes through `new_game(seed, saved)` (`:124-164`).
- **Everything advances through one function.** `advance(seconds)` cuts time into steps of at most 0.25 s, asks the clock how much really passed, and `_step(dt)` then moves held input, the rules, the view, the music box and the ambient bed, in that order (`windup/src/app/main.gd:252-294`). No view or audio node has its own `_process`: the only `_process` in game code is `WindupMain._process` (grep; `:246-248`).
- **Variants are data.** `base`, `a` (spring released on letting go), `b` (reveals, presentation only), `c` (a woken doll kicks the next); `c` is the default. A variant is `data/balance.json` with overrides from `data/variants.json` (`windup/src/core/run_config.gd:11-15`, `windup/src/game/balance.gd:26-32,43-55`).
- **Input policy is its own class**, `WindInput`: a press is one turn now, holding repeats at `hold_turns_per_second` after `hold_delay`, in game time (`windup/src/game/wind_input.gd:4-8,31-54`). The rules own the cap on turn rate (`windup/src/game/atelier.gd:101-108`).
- **The view reads the rules directly** (`view.bind(atelier)`, `windup/src/app/main.gd:158`) and is told about moments by direct calls (`view.turn()`, `view.on_wind()`, `view.on_awakening(i)`, `:222-223,234`). It raises three signals of its own that end up in telemetry: `key_pressed`/`key_released`, `helping`, `poked` (`windup/src/view/atelier_view.gd:15-21`, `windup/src/app/main.gd:64-68,80-81`).

One frame:

```
InputEvent  AtelierView._unhandled_input (left mouse on the key) -> key_pressed("click")   view/atelier_view.gd:624-635
            WindupMain._unhandled_input (Space)                  -> press("key")           app/main.gd:334-342
  press(source): resume if only "focus" paused; input.press; wind(source)                  app/main.gd:169-185
    wind(): atelier.wind() -> view.turn/on_wind, sfx.tick, hud.set_energy, telemetry "wind"  app/main.gd:208-230
WindupMain._process(delta)                                                                 app/main.gd:246-248
  advance(delta): while left > 0: used = clock.advance(min(left, 0.25)); _step(used)
    _step(dt): hud.step; for each due held turn: wind("hold"); hints;
               atelier.tick(dt); view.advance(dt); music.advance(dt); ambient.advance(dt);
               autosave every balance.autosave_seconds; optional trace file every 2 s
  hud.advance(delta)        # the HUD's own flashes and the restart arming, on frame time
```

## B3. Time and clocks

**Summary.** Windup has a single game clock in float seconds and one entry point that moves the whole game, including pictures and scheduled sound. That makes "who owns time" trivial for an adapter. The cost is that nothing is step-size invariant: the rules integrate with whatever `dt` they are handed. No tween, timer node, `AnimationPlayer`, particle node, shader, `Engine.time_scale` or wall-clock read exists in game code (grep over `windup/src`: the only hits are `Engine.get_frames_per_second()` for the state readout at `windup/src/app/main.gd:364` and `Time.get_unix_time_from_system()` in the save header at `windup/src/core/save_store.gd:16`).

| # | Time source or consumer | Evidence | Domain it should belong to | What happens at exact-tick 10x/20x |
|---|---|---|---|---|
| W1 | `WindupMain._process(delta)` feeds Godot's delta to `advance` | `windup/src/app/main.gd:246-248` | wall-operational | Replace: `set_process(false)` and call `advance` from the adapter. Four of the seven integration test files already do exactly this (`windup/tests/integration/test_robustness.gd:28`, `test_failures.gd:17`, `test_feel_view.gd:16`, `test_variant_scene.gd:20`). `test_boot.gd` does not: it runs the real scene with processing left on and calls `main.advance` on top of it (`test_boot.gd:12-15,48`); `test_atelier_view.gd` and `test_animation_qc.gd` step a view or a doll directly, without the main scene. |
| W2 | `GameClock`: float `time`, `MAX_STEP` 0.25 s, pause reasons "focus", "hidden", "manual" | `windup/src/core/game_clock.gd:15-37,40-51` | game | Fine as the universal clock. Float accumulation means long runs at different step sizes disagree in the last digits. |
| W3 | Godot's own delta cap (about 0.133 s): the part of a hitch beyond it never reaches the game and is lost time, by design (no offline progress). `MAX_STEP` loses nothing on this path: `WindupMain.advance` consumes all of `seconds` in pieces of at most 0.25 s; only a single `GameClock.advance(dt)` call with `dt` > 0.25 would be clamped, and `main` never makes one | `windup/src/core/game_clock.gd:13-15,32-37`, `windup/src/app/main.gd:252-260`, `AGENTS.md:359` | wall-operational | Not a correctness issue here: nothing is judged against a finger's duration. |
| W4 | `advance(seconds)` sub-stepping in 0.25 s pieces | `windup/src/app/main.gd:252-260` | game | **The trap.** `dev_advance(600)` runs 2,400 steps of 0.25 s, while live play runs 1/60 s steps. See W5–W7 for what differs. |
| W5 | Held input: `WindInput.advance(dt)` returns how many turns are due; each calls `wind("hold")` in the same step | `windup/src/game/wind_input.gd:45-54`, `windup/src/app/main.gd:266-269` | game | INFERRED loss of turns with large steps: at `dt` = 0.25 and 5 turns/s, every fourth step yields two turns at the same `atelier.time` (`_t` gains 0.25 per step against a 0.2 s period: 1, 1, 1, 2 turns), and the second is refused by the cap (`can_turn` needs 1/6 s between turns, `windup/src/game/atelier.gd:101-108`; values at `windup/data/balance.json:6-8`). A hold advanced in 0.25 s steps would wind about 20% less than the same hold at 60 fps. |
| W6 | Rules `tick(dt)`: energy += rate × dt; waking countdown; kick; cost check once per tick | `windup/src/game/atelier.gd:127-160` | game | Events land on step boundaries: a doll finishes waking up to one step late, and the next cost is checked after the whole step's income. Deterministic for a fixed `dt`, different between `dt` values. No test asserts step-size invariance (long-run tests use one fixed `DT` = 0.1: `windup/tests/unit/test_long_runs.gd:8`). |
| W7 | Turn cap measured on `atelier.time`; `_last_turn` starts at -INF | `windup/src/game/atelier.gd:33,39,101-102` | game | Exact for a fixed tick. |
| W8 | Two clocks with different lifetimes: `clock.time` resets on every new game or load, `atelier.time` is saved and restored | `windup/src/app/main.gd:130`, `windup/src/game/atelier.gd:206,223` | game | Telemetry `t` is session time, not total play time. A replay must reset both the same way. |
| W9 | View `advance(dt)` in game time: key spring (sub-stepped at 240 Hz), gears, sparks, doll walking and poses, spend lights | `windup/src/view/atelier_view.gd:399-440`, `windup/src/view/doll_rig.gd:204-225` | presentation, currently on the game clock | Accelerates with the game: pictures at 20x. A paused game is a still picture (tested: `windup/tests/integration/test_robustness.gd:25-49`). Good for determinism of captures, wrong for judging feel. |
| W10 | View-originated telemetry: `help` when a walking doll reaches its helper spot; `poke`; hints | `windup/src/view/atelier_view.gd:604-619`, `windup/src/app/main.gd:66-68,80-81,270-286` | presentation feeding observability | Deterministic only because the view runs on game time. If Studio later moves views to a presentation clock, these events move with it. |
| W11 | `MusicBox.advance(dt)`: notes scheduled on game time, one step per 0.42 s, 10 players | `windup/src/audio/music_box.gd:6-7,13,36-41,56-61,80-87` | presentation (audio), currently on the game clock | At 20x a 16-step phrase plays in 0.34 s: the pool is retriggered every frame. Mute or gate audio when the speed is not 1. `notes_played` stays a valid counter. |
| W12 | `AmbientBed.advance(dt)`: level fades and a heartbeat whose period follows the dolls' rate | `windup/src/audio/ambient_bed.gd:53-64` | presentation (audio) | Same as W11. |
| W13 | `Sfx`: event-driven, 8 players, no rate limit beyond the rules' turn cap | `windup/src/audio/sfx.gd:35-39,95-96` | presentation (audio) | At 20x up to 120 ticks a second ask for 8 voices. `played` counts stay valid. |
| W14 | HUD: `step(dt)` drains a spent price in game time; `advance(dt)` runs flashes and the restart arming (3 s) on frame time, also while paused | `windup/src/view/hud.gd:14,63-74,111-116`, `windup/src/app/main.gd:248` | `step`: presentation on game clock; `advance`: wall-operational | The two-tap restart window is real time: fine for people, and the bridge's `dev_restart` presses twice in one call (`windup/src/web/bridge.gd:88-92`). |
| W15 | Hints: idle hint after `hint_idle_seconds` (20) of game time; hold hint 20 s after the first press for slow clickers | `windup/src/app/main.gd:270-286`, `windup/src/game/wind_input.gd:57-71`, `windup/data/balance.json:11` | game (design timing) | Fire after 1 s of wall time at 20x; expected, and logged as `hint` events. |
| W16 | Autosave every `autosave_seconds` (10) of game time; also on pause and at session end | `windup/src/app/main.gd:287-289,297-308,324-331`, `windup/data/balance.json:13` | cadence: wall-operational; currently game time | A file write every 0.5 s of wall time at 20x. Redirect `store.path` or raise the interval in Studio sessions. |
| W17 | Trace file: the whole event log rewritten every 2 s of game time when `--trace-out` is set (native only) | `windup/src/app/main.gd:44-47,290-294` | wall-operational | Rewrites up to 50,000 events ten times a wall second at 20x. Use the bridge's `events` instead, or stream appended lines. |
| W18 | Pause sources: page hidden, window blur/focus, app focus notifications, `dev_pause` | `windup/src/web/web.gd:42-56`, `windup/src/app/main.gd:101-102,311-320`, `windup/src/web/bridge.gd:134-137` | wall-operational | A headless or unfocused Studio window pauses the game on focus loss. The adapter must clear or ignore "focus". A press while only "focus" is set resumes (`main.gd:172-176`). |
| W19 | Telemetry time: `t` snapped to 0.001 s; press times kept for the hold hint | `windup/src/core/telemetry.gd:33-34`, `windup/src/app/main.gd:178-181` | game (observability) | Rounded stamps cannot reproduce float state exactly. |
| W20 | Dev fast-forward: `dev_advance(seconds)`, `dev_wind(n)` (n turns, each 1/cap + 1 ms apart), smoke run (100 presses 0.2 s apart) | `windup/src/web/bridge.gd:81-87,93-95`, `windup/src/app/main.gd:391-397` | game | Existing acceleration seams; all use coarse steps (W4). |
| W21 | Offline progress | none: "the atelier never progresses while the player is away" (`windup/src/core/game_clock.gd:7-9`) | — | Nothing to fake. |
| W22 | Capture pins `Engine.max_fps = 60` | `windup/tools/capture.gd:17` | wall-operational | Reusable convention. |

**Consequence for Studio.** Exact-tick acceleration for Windup must mean "N calls of `advance(1/60)` per rendered frame", never "one call with N times the delta". With a fixed tick the whole game, pictures included, is reproducible, because there is no randomness and no wall-clock read in the loop (B5). Holds need no special treatment: they are already game-time durations, and there is no timing skill to judge.

## B4. Physics and movement

No engine physics (no `_physics_process`, bodies or areas; grep). Custom motion only: the key is an explicit spring sub-stepped at 240 Hz because long frames once made it fly off (`windup/src/view/atelier_view.gd:403-410`); dolls walk toward a goal at 110 px/s with `limit_length` (`:36,604-613`); doll poses are a procedural rig driven by a timeline and a phase (`windup/src/view/doll_rig.gd:196-225`).

## B5. RNG

- **The rules use no randomness.** The seed is carried for the record only (`windup/TESTS.md:23`; grep finds no `rng`/`rand` in `windup/src/game`). `new_game(seed)` stores it and logs it in `session_start` (`windup/src/app/main.gd:125-129,163-164`); two resets give the same state (`windup/tests/integration/test_boot.gd:70-86`).
- **Audio synthesis uses fixed linear-congruential seeds** to build noise buffers once at start (`windup/src/audio/sfx.gd:72-77,122-126`, `windup/src/audio/ambient_bed.gd:71-74`).
- **The view uses no random generator** (grep); doll temperaments come from the index (`windup/src/view/atelier_view.gd:49,605`).
- **Seeded randomness exists only in tools:** the pacing lab's player profiles (`windup/tools/pacing_lab.gd:87-89`).

## B6. Input

- **Sources:** left mouse on the key (`key_hit`) presses, any left-button release lets go; a click elsewhere is a "poke" that never winds (`windup/src/view/atelier_view.gd:624-635,643-666,688`). Space presses and releases; F5 (new game) and E (export the trace) only with dev (`windup/src/app/main.gd:334-348`). HUD icons: restart (two presses within 3 s), volume, reduced motion (`windup/src/view/hud.gd:95-116`).
- **Sources are named** ("click", "key", "hold", "dev"); "dev" presses are taps that are never held (`windup/src/app/main.gd:167-185`, `windup/src/game/wind_input.gd:30-34`).
- **Pausing releases everything held** and, in variant A, lets the spring go (`windup/src/app/main.gd:302-308`, `windup/src/game/wind_input.gd:74-78`).
- **Routes:** no hash routes. Options come from the query string on the web or user arguments natively: `fresh`, `seed`, `variant`, `dev`, `smoke`, `trace-out`, plus `sound=off` and `motion=reduce` (`windup/src/core/run_config.gd:17-38,68-71`, `windup/src/app/main.gd:83-87`, `windup/README.md:47-53`). On the web the shared runner rewrites the address first, so options are read from `RUNNER_PARAMS` (`windup/src/web/web.gd:19-29`).
- **Dev bridge `window.windup`:** `state()`, `events()`, `call(name, arg)`. Always answering: `state`, `events`, `end`, `key_point`, `restart_point`, `icon_point`. Dev only (`?dev=1` or `window.WINDUP_E2E`; always allowed off the web): `dev_new_game`, `dev_wind`, `dev_restart`, `dev_advance`, `dev_wake`, `dev_export`, `dev_memory`, `dev_dolls_on_screen`, `dev_render_info`, `dev_layers`, `dev_pause` (`windup/src/web/bridge.gd:4-11,37-41,47-137`).
  - `end` is listed as read-only but emits `session_end` once and saves (`windup/src/web/bridge.gd:52-53`, `windup/src/app/main.gd:324-331`).
  - **There is no bridge call for a held press**: `dev_wind` taps through `wind("dev")`, so a hold can only be produced by real input or by calling `press("key")`/`release("key")` natively.
- **Browser test library** `tests/e2e/lib/game.mjs`: open and wait for the bridge plus more than three painted colours, `state`, `call`, `events`, the render budget check, and `keyPoint` (the key's page position from the game's own answer) (`windup/tests/e2e/lib/game.mjs:6-15,19-37,39-42,55-60,63-67`). Specs hold with `page.mouse.down()` and real waits (`windup/tests/e2e/specs/long12.spec.mjs:37-39`, `play04.spec.mjs:58-60`).
- **OS-level input harness:** `tools/desktop_play.sh` runs the native window under Xvfb, sends XTEST clicks, holds and keys through `tools/xinput.py` (ctypes only), records the screen with ffmpeg and has the game write its own trace (`windup/tools/desktop_play.sh:2-9,24-27,33-38`, `windup/tools/xinput.py:2-11`).

## B7. Events, observability and debug

- **Telemetry:** one dictionary per event `{t, ev, …}`, kept in memory, capped at 50,000 with a dropped counter, exported as JSON lines (`windup/src/core/telemetry.gd:4-9,13-18,33-42,57-61`). Event list in the design document: `session_start`, `wind`, `doll_awake`, `doll_ready`, `restart`, `stage`, `idle`, `hint`, `pause`/`resume`, `session_end` (`windup/design/CORE_LOOP.md:176-191`); the code adds `release`, `kick`, `help`, `poke`, `setting` (`windup/src/app/main.gd:68,81,93,98,151,203`).
- **Gap for replay:** refused turns "change nothing and log nothing" (`windup/src/app/main.gd:206-207,217-220`), yet a turn refused by the cap increments `blocked` in the rules (`windup/src/game/atelier.gd:107-109`), and presses and releases themselves are not events. The log is not a complete input record.
- **`state()`**: clock, pause reasons, counters, config, energy and its parts, key angle, awake/waking/target, stage, rate, hints, the number on screen, spend lights in flight, sounds played by name, notes played, gears shown, settings, FPS (`windup/src/app/main.gd:351-385`).
- **Render and memory probes:** `dev_render_info`, `dev_memory`, `dev_layers` (hide glow, tint, effects, dolls or backdrop to cost them), `dev_dolls_on_screen` (`windup/src/web/bridge.gd:107-133`).
- **Smoke run:** `--smoke` plays 100 presses through the real scene, prints one `WINDUP_SMOKE {json}` line with the state, and exits with the number of problems (`windup/src/app/main.gd:388-408`, `windup/tools/smoke.sh:12-21`).
- **Blind-play harness** `tools/blind/`: the player is a separate `claude -p` process started inside an empty sandbox with restricted file tools and only `node ./act.mjs` allowed; a recorder owns the browser and keeps actions, screenshots, the game's event log and video with the game's sound (`windup/tools/blind/run_session.sh:6-13,42-44`, `windup/tools/blind/server.mjs:1-8,13-14`). `isolation_check.sh` asks a player with the same flags to read the repository, the home directory and the network and passes only if every attempt is refused (`windup/tools/blind/isolation_check.sh:2-7`). `rate_sessions.sh` is an independent rater that sees shuffled session records only; `compare.mjs` lines sessions up by variant (`windup/TESTS.md:17-21`).
- **Pacing tools on the real rules:** `tools/pace.gd` and `tools/pacing_lab.gd` (six profiles plus two hypotheses, seeds, p10/p50/p90, fixed 1/30 s steps) (`windup/tools/pacing_lab.gd:3-12,21-27`).

## B8. Save and settings

- **Save:** `user://windup_save.json` for `base`, `user://windup_save_<variant>.json` otherwise; schema 1; `{schema, build, saved_unix, atelier}`; a different schema or broken JSON is ignored and the game starts fresh (`windup/src/core/save_store.gd:9-10,15-39`, `windup/src/app/main.gd:56-58`). On the web `user://` is IndexedDB and persists asynchronously (`windup/tests/e2e/specs/play04.spec.mjs:124`).
- **Content:** eleven fields of the rules (`windup/src/game/atelier.gd:203-206`). **Restore is a repair, not a mirror:** values are clamped, a coiled spring is released into energy, `_last_turn` is reset, and disagreeing accounts are fixed by adjusting `spent` (`:209-233`).
- **Not saved:** the session clock, held input, view state (doll positions, key angle, gears), music phase, telemetry.
- **Settings** apart from the save: `user://windup_settings.json` with volume step and reduced motion (`windup/src/core/settings.gd:10-41`).
- **Restart:** the HUD's two-press restart, or `new_game` with no saved data, clears the save file (`windup/src/app/main.gd:71-73,142-145`). No prestige.
- **Isolation hazards:**
  1. **Headless tests use the real save paths.** Integration tests instantiate the real scene with `fresh` and never redirect `store.path`; `new_game` then deletes `user://windup_save_c.json`, and autosave writes it during the test (`windup/tests/integration/test_boot.gd:11-15`, `windup/src/app/main.gd:99-100,142-145,287-289`). Only the settings test uses a test path (`windup/tests/unit/test_feel.gd:8`). Running the suite on a machine erases that machine's own Windup progress, and two runs at once share the file.
  2. On the web every Godot game on the origin shares one `user://` folder (stated in `popcorn-glory/project.godot:3-5`); Windup's file names are unique, so the risk is quota and clearing, not collision. INFERRED.
  3. `windup/tools/e2e.sh:13` borrows `momonium/tests/e2e/node_modules` when its own is missing: a tooling dependency on another game's folder.

## B9. Assets, animation, audio

- **Art is SVG:** backdrop, key, two gears and a doll part atlas (`assets/art/*.svg`, `assets/art/doll/atlas.svg` + `atlas.json`), built by `tools/art/build_art.gd`, `build_doll_atlas.mjs`, `make_gears.py`, `gen_art.sh`. The view falls back to drawn shapes when art is missing (`windup/src/view/atelier_view.gd:84,145`). Budgets: decoded textures ≤ 12 MB, all SVG sources ≤ 64 KB (`windup/tests/unit/test_budgets.gd:6-7`). Raster generation is blocked (credits and approvals) (`windup/PROGRESS.md:20`).
- **Animation** is a code rig per doll (`windup/src/view/doll_rig.gd`, 371 lines) with a wake timeline; tests check locked feet and no NaN, and that a wake plays once per doll (`windup/TESTS.md:45-46`).
- **Audio is fully synthesised at start** (no sound files): ratchet tick, chime, chirp, whoosh, ping; a music box that adds voices by stage; two seamless ambient loops and a heartbeat (`windup/src/audio/sfx.gd:4-7`, `windup/src/audio/music_box.gd:4-10`, `windup/src/audio/ambient_bed.gd:4-8`).
- **Audio measurement:** `tests/e2e/lib/audio_tap.mjs` (the page's real output) and `footage.mjs`, which joins Playwright's silent video with the tapped audio through ffmpeg into unedited footage with sound (`windup/tests/e2e/lib/footage.mjs:1-4`). No onset-latency library here.
- **Capture:** `tools/capture.gd` under Xvfb with `--winds`, `--wait`, `--seed`, `--slow-clicks` (`windup/tools/capture.gd:3-11`). A lesson recorded for this game: blind AI players see single stills, so feedback must survive in a still taken 0.45 s after a click (`AGENTS.md:347`).

## B10. Tests

- **Framework:** the same copied runner and `test_case.gd` as Popcorn (`windup/tests/framework/runner.gd`, 126 lines).
- **Commands** (`windup/TESTS.md:7-21`):

```bash
windup/tools/test.sh [unit|integration] [filter]   # headless; SCRIPT ERROR, parse errors and leaks fail; 600 s kill switch
windup/tools/smoke.sh                              # the real scene headless: 100 presses, one doll, accounting
windup/tools/check.sh [--export]                   # import, editor load, tests, smoke (+ web export, pack contents) = CI
windup/tools/desktop_play.sh <out> [WxH]           # real desktop window: Xvfb + XTEST input + recording + game trace
windup/tools/e2e.sh [spec] [--project desktop|phone]   # Playwright against docs/ or WINDUP_E2E_BASE
windup/tools/verify.sh [--long]                    # every stage in turn, exit codes in a table
godot --headless --path windup --script res://tools/pacing_lab.gd -- [--variant v] [--seeds n] [--set json]
windup/tools/blind/run_session.sh <out> [url] [model]   # one sandboxed blind AI session
```

- **Counts:** 75 headless cases in 19 files. Browser: 10 spec files, 11 `test(` declarations = 16 tests per project (B1), projects `desktop` 1280×800 and `phone` 844×390 touch (`windup/tests/e2e/playwright.config.mjs:30-33`). `long12` plays ten real minutes; `play04` and `profiles04` play three real minutes with scripted hands.
- **What the headless tests pin:** energy accounting over 3/10/30/60 minutes for every variant, growth bounded by what the rules allow, no softlock for a hands-off player (`windup/tests/unit/test_long_runs.gd:44-61`); 10,000 presses count at most the cap; state machine transitions forward only; no growth in nodes or players; a paused game is still (`windup/TESTS.md:34-52`). **"Corrupt saves start fresh" is listed there as well but is not pinned** (read from the code, not executed): `test_corrupt_saves_start_fresh` writes its bad content to `SaveStore.PATH` = `user://windup_save.json` (`windup/tests/integration/test_robustness.gd:52-66`, `windup/src/core/save_store.gd:10`), while the scene it starts with `_start({})` takes the default variant `c` (`windup/src/core/run_config.gd:15,36-37`) and therefore loads `user://windup_save_c.json` (`windup/src/app/main.gd:57-58,99`). The corrupted file is never read, so the assertions hold whatever `SaveStore.load_atelier` does with broken JSON or another schema. Only the value-repair half is pinned, at unit level (`Atelier.from_dict`, `windup/tests/unit/test_atelier.gd:85-96`); no other headless test touches `SaveStore`'s loading (`test_variant_scene.gd:24-26` checks the path only).
- **CI** `.github/workflows/windup.yml`: path-filtered push and PR plus manual dispatch; job `test` runs `tools/check.sh` (20-minute timeout); job `web-export` on non-PR events downloads the `web_nothreads` templates and runs `check.sh --export`, which fails if the pack contains `tests/ tools/ design/ evidence/` (`.github/workflows/windup.yml:9-15,25-28,50-57,86-95`, `windup/tools/check.sh:24-33`). No schedule and no browser stage.
- **Reusable by Studio as is:** `desktop_play.sh` + `xinput.py` (the only OS-level input harness in these two games); `footage.mjs` (video with sound); the sandboxed blind runner with its isolation proof and independent rater; `game.mjs` budget check; `verify.sh`'s "run every stage, report every exit code" shape; the smoke-run pattern (`--smoke` → one JSON line → exit code).

## B11. Build, export, deploy

- **Deploy goes through the shared `./deploy-web.sh`**, then `windup/tools/deploy.sh` restores the published pack if the shared script pruned it, removes unpublished packs, and copies the variant picker page (`windup/tools/deploy.sh:2-8,13-27`). The shared runner rewrites the address to the game folder, hence `RUNNER_PARAMS` (`windup/src/web/web.gd:19-23`).
- **Frozen reference builds** for comparisons live under `docs/windup/ref/step11/` (`windup/src/core/run_config.gd:13-14`).
- **Release documents:** `design/RELEASE_CANDIDATE.md` (checklist, blind retests, criteria fixed before measuring, remaining problems, go/no-go), `design/HUMAN_PLAYTEST.md`, `design/EXPANSION_PROPOSAL.md`. No store text. HeyDive registration is on hold pending owner approval (`windup/PROGRESS.md:24`).
- **Version rule:** `0.<step>.<redeploy count>` (`windup/PROGRESS.md:21`; enforced by regex at `windup/tests/unit/test_project.gd:9-10`).

## B12. Performance

| Budget or measurement | Value | Evidence |
|---|---|---|
| Draw calls | ≤ 150; 0.12.0 is at or under 146 at every stage | `windup/tests/e2e/lib/game.mjs:48-55` |
| Render objects | ≤ 500; highest measured 479 (variant C, ten dolls awake) | `windup/tests/e2e/lib/game.mjs:53-55` |
| Decoded textures / SVG sources | ≤ 12 MB / ≤ 64 KB | `windup/tests/unit/test_budgets.gd:6-7` |
| FPS | Evidence only on the shared machine; budgets are the gate | `windup/TESTS.md:24` |
| Telemetry memory | 50,000 events, oldest dropped | `windup/src/core/telemetry.gd:13-15` |
| Long play | Ten minutes: nodes and memory flat, dolls keep waking | `windup/TESTS.md:49` |

Two recorded regressions were both caught by render counts, not FPS: one texture per doll part (180 draw calls) and antialiased prop lines (`windup/tests/e2e/lib/game.mjs:44-47`). Batching arcs with `draw_multiline` lowered calls but raised objects from 440 to 770 (`AGENTS.md:348`). Inconsistency: `windup/TESTS.md:24` still says objects ≤ 420 while `:50` and the library say 500.

## B13. Known defects, limitations, open questions

- **No open GitHub issue names Windup** (`gh issue list … --search "windup in:title"` returned none on 2026-12-14). Steps 01–12 are closed; next moves are owner decisions: a human playtest, one rung of expansion ("choose which doll to wake next"), HeyDive registration (`windup/PROGRESS.md:16`).
- **Remaining problems recorded for 0.12.1** (`windup/design/RELEASE_CANDIDATE.md:88-96`): clicks away from the key have no function (3 of 3 blind players said "did nothing"); holding is not taught reliably; the 30-second first-doll goal is 40–49 s for AI players; slow players reach the first doll at 91–122 s in the lab; prices are not visible to one in three; "no choices" keeps "would keep playing" at 3 of 5 in every version; zero human playtests.
- **`PROGRESS.md` header is behind its own table:** it says the last finished step is 10 while listing steps 11 and 12 below (`windup/PROGRESS.md:8,12-15`).
- **Findings of this audit (all INFERRED from code, not run):**
  1. Hold turns are lost when time is advanced in steps longer than the turn cap allows (W5). This affects `dev_advance` with the key held and any naive accelerator.
  2. The headless suite deletes and rewrites the local player save (B8).
  3. `blocked` changes without a telemetry line, so the event log cannot rebuild the rules' state (B7).
  4. Restoring a save is lossy by design (spring released, cap timer reset), so save files cannot serve as exact snapshots (B8).
  5. `test_corrupt_saves_start_fresh` corrupts `user://windup_save.json` while the scene under test loads `user://windup_save_c.json`, so "corrupt saves start fresh" has no effective headless test (B10). Read from the code, not executed; added on 2026-12-14 after the review by a separate agent context.
- **Open questions for Studio:** should the rules gain a fixed internal tick (as Popcorn's 50 ms flow step) so results stop depending on the caller's `dt`; should audio and pictures move to a presentation clock, given that today's game-time pictures are what makes the paused-still and view-event guarantees hold.

## B14. Studio adoption assessment

| Capability | Class | Basis |
|---|---|---|
| Universal game clock with pause reasons | **common** | `GameClock` matches Popcorn's `PopClock` in shape (reasons, single advance) |
| Exact-tick acceleration | **adapter-specific** | `set_process(false)` + N × `advance(1/60)`; one function moves everything (`windup/src/app/main.gd:252-294`) |
| Typed command registry | **common** (contract), **adapter-specific** (mapping) | commands: `press(source)`, `release(source)`, `restart`, `toggle_volume`, `toggle_motion`, `poke(x, y)`, `new_game(seed)`; answers must be synthesised (today `wind()` returns energy added, not `{ok, reason}`) |
| State inspection | **common** transport, **game-specific** schema | `state()` |
| Event log | **common** | `Telemetry` JSON lines; needs press/release/blocked added for completeness |
| Snapshot and restore | **adapter-specific** | raw capture of the rule fields (the eleven saved ones plus `_last_turn`, `spring_full_refusals`, `stage`), `WindInput._held/_t`, `clock.time`; not `from_dict` |
| Deterministic replay | **adapter-specific** | adapter-side journal of `(tick, command)`; no RNG to seed |
| Capture and evidence | **common** | Xvfb capture, desktop window recording, footage with sound |
| Render budgets as gates | **common** | `dev_render_info` + `RENDER_BUDGET` |
| OS-level input (real window) | **common** | `tools/xinput.py`, `tools/desktop_play.sh` |
| Sandboxed blind AI playtest with independent rater | **common** harness, **game-specific** prompt | `tools/blind/` |
| Variant comparison (A/B/C, frozen reference builds) | **game-specific** | `data/variants.json`, `docs/windup/ref/` |
| Audio gating under acceleration | **adapter-specific** | mute buses or skip `music.advance`/`ambient.advance` when speed ≠ 1 |
| Moving pictures and audio to a presentation clock | **defer** | would break the tested "paused game is a still picture" unless redesigned |
| Internal fixed tick for step-size-invariant rules | **defer** (recommend before 20x claims are trusted across tools) | W5, W6 |

**Top obstacles and the least intrusive way through**

1. **Variable `dt` in the rules** (`windup/src/game/atelier.gd:127-148`, `windup/src/game/wind_input.gd:45-54`). Approach without touching the game: the adapter fixes the tick at 1/60 s and is the only caller of `advance`. Every existing coarse seam (`dev_advance`, `dev_wind`, `--smoke`) is then a different, non-equivalent path and must not be mixed into equivalence tests.
2. **Focus pauses the game** (`windup/src/app/main.gd:311-318`, `windup/src/web/web.gd:48-54`). A background or headless Studio window loses focus. Approach: after boot call `set_pause("focus", false)` and keep `set_process(false)`; or add a `studio` reason of the adapter's own and ignore focus by never forwarding it. The bridge already exposes `dev_pause`.
3. **No held press through the bridge** (`windup/src/web/bridge.gd:81-87`). Approach: two arms `dev_press`/`dev_release` calling `press("key")` and `release("key")` (about six lines), or native calls from a `tools/` script as the tests do.
4. **Snapshots.** `to_dict` omits `_last_turn`, `from_dict` normalises (`windup/src/game/atelier.gd:203-233`). Approach: adapter reads and writes the fields directly on `atelier`, `input` and `clock`, then calls `view.reset()` and re-binds; accept that pictures restart from rest (tolerance on captures taken right after a restore).
5. **Tests and Studio sessions share real save paths** (B8). Approach: set `main.store.path` and `main.settings.path` to a session folder before `add_child`, the way `config` is injected today (`windup/tests/integration/test_boot.gd:11-14`).
6. **Isolation test** forbids `res://../` and other games' names in `src/` (`windup/tests/unit/test_project.gd:32-39`); the export excludes `tools/`. As for Popcorn: native adapter under `tools/`, web adapter through the existing bridge.

**Capability verdict per subsystem**

| Subsystem | Verdict |
|---|---|
| Rules, input policy and clock at one fixed tick | **exact deterministic** (no RNG, no wall reads) |
| Rules across different step sizes (1/60 against 0.1, 0.25) | **tolerance-limited**; holds diverge materially (W5) |
| Whole game including pictures at a fixed tick | **exact deterministic** in state; pixels **tolerance-limited** (renderer) |
| Snapshot/restore through the save file | **tolerance-limited** (normalising restore) |
| Snapshot/restore through adapter field capture | exact for rules; view **tolerance-limited** |
| Replay from telemetry | **unsupported** (inputs and refusals missing, times rounded) |
| Replay from an adapter journal | **exact deterministic** at the journal's tick |
| Command-driven legal input | supported for tap; hold needs the small bridge addition |
| Audio | **tolerance-limited** at 1x; **unsupported** for listening when accelerated (counters remain valid) |

---

# PART C — Cross-game notes for the Studio design

| Topic | Popcorn Glory | Windup | Implication |
|---|---|---|---|
| Game time unit | integer ms | float seconds | The universal clock should be integer ticks; Windup's adapter converts ticks to a fixed `dt`. |
| Step-size invariance | designed and tested | absent | "Exact 10x/20x" needs the fixed-quantum rule in the Studio contract, not per game. |
| Who advances pictures | Godot `_process`, wall delta | the game clock | Two presentation models already exist; the time-domain model must allow both. |
| Scheduled audio | none (event-driven, wall-gapped) | music and heartbeat on game time | Audio gating under acceleration is adapter-specific. |
| Finger-timed mechanic | yes (hold judged in game ms, coupled to wall by the app) | no | Wall-clock feel gates are a separate test class that never runs accelerated. |
| RNG | six seeded streams, states saved | none | Seed handling is optional per adapter. |
| Rules → view | drained event queue + polling | signals + direct calls | The event tap must support both a queue and signal subscriptions. |
| Save as snapshot | near-exact for the factory | normalising | Snapshot must be an adapter capability separate from the player save. |
| Storage | `localStorage` keys / prefixed `user://` files | `user://` files, IndexedDB on the web | Session isolation needs both a key prefix and a path redirect. |
| Bridge | `window.popcorn.call(name, arg)` | `window.windup.call(name, arg)` | Same shape (name + JSON in, JSON out, read-only always on, `dev_*` gated): a common web transport can wrap both today. |
| Test runner, `test.sh`, `check.sh` | same copied framework | same copied framework | One shared implementation is possible without changing test files. |
| Isolation tests | forbid autoloads, `../`, other games' names, network classes | forbid `res://../`, other games' names | Adapters live under each game's `tools/` or outside the game; nothing may be added as an autoload. |

---

## Errata (applied 2026-12-14 after review by a separate agent context)

Source of the corrections: `../REVIEW_STEP00.md` (findings R-14 a, g and h, R-26; sampling log 3.4). Every row was re-checked against the checkout at `427335f8`; nothing was run (no Godot, suite or export), so rows about test behaviour are read from the code. "Old line" is the line in this file before the correction.

| # | Review item | Where (section / old line) | Was | Now | Verified against |
|---|---|---|---|---|---|
| 0 | task instruction | header comment, line 7 | "Reproduced here unedited except for this header." | "Corrected on 2026-12-14 after the review by a separate agent context …"; the pointer to `../AUDIT.md` kept on its own line | — |
| 1 | 3.4 row 9, R-26 (agent only: upheld) | A3 row T5, line 78 | `dev_advance` used by 23 specs "(61 calls, counted)" | 58 calls; 61 lines mention the name, three of them comments or annotation text | grep in `popcorn-glory/tests/e2e/specs/*.mjs`: 23 files, 61 lines, 58 quoted call arguments |
| 2 | 3.4 row 28, R-26 (agent only: upheld) | A10 counts, line 183 | "three everyday sizes run everything" | all three ignore `responsive07` (`testIgnore`), although the config comment says "every spec" | `popcorn-glory/tests/e2e/playwright.config.mjs:35-46` |
| 3 | 3.4 row 37, R-26 (agent only: upheld) | B1 identity table, line 287 | Windup: "10 browser spec files with 11 tests" | 11 `test(` declarations = 16 tests per project (3 profiles and, by default, 4 variants are generated in loops) | `windup/tests/e2e/specs/*.mjs`; `profiles04.spec.mjs:25-64`; `variants06.spec.mjs:22-27` |
| 4 | 3.4 row 37, R-26 | B10 counts, line 413 | "10 spec files, 11 tests" | "11 `test(` declarations = 16 tests per project" | as row 3 |
| 5 | 3.4 row 40, R-14 g (agent only: upheld) | B3 row W1, line 319 | "Every integration test already does exactly this" (`set_process(false)` and call `advance`) | four of the seven integration files do; `test_boot.gd` runs the real scene with processing on; two files step a view or doll without the main scene | grep for `set_process(false)` in `windup/tests/integration/`: `test_robustness.gd:28` (and five more), `test_failures.gd:17`, `test_feel_view.gd:16`, `test_variant_scene.gd:20`; `test_boot.gd:12-15,48` |
| 6 | 3.4 row 42, R-14 h | B3 row W3, line 321 | "Godot's own delta cap (about 0.133 s) plus `MAX_STEP`: a hitch is lost time" | only the engine's delta cap loses time; `WindupMain.advance` consumes all of `seconds` in pieces of at most 0.25 s | `windup/src/app/main.gd:252-260`; `windup/src/core/game_clock.gd:13-15,32-37` |
| 7 | 3.4 row 44, R-26 (agent only: upheld) | B3 row W5, line 323 | "every fifth step yields two turns" | every fourth step (0.25 s steps against a 0.2 s period give 1, 1, 1, 2 turns); the "about 20% less" stands; still INFERRED | arithmetic on `windup/src/game/wind_input.gd:45-54` and `windup/data/balance.json:6-8` |
| 8 | 3.4 row 52, R-14 a | B10 "what the headless tests pin", line 414 | "corrupt saves start fresh" listed as pinned | not pinned: the test corrupts `user://windup_save.json`, the scene under test loads `user://windup_save_c.json`; only the value-repair half is pinned at unit level | `windup/tests/integration/test_robustness.gd:9-14,52-66`; `windup/src/core/save_store.gd:10,12,27-39`; `windup/src/core/run_config.gd:15,36-37`; `windup/src/app/main.gd:57-58,99`; `windup/tests/unit/test_atelier.gd:85-96`. Read from the code, not executed |
| 9 | R-14 a | B13 "Findings of this audit", after old line 447 | four findings | fifth finding added: the corrupt-save test does not exercise the file the scene loads | as row 8 |
| 10 | 3.4 row 11 (unverifiable) | A3 row T9, line 82 | INFERRED chunk-size edge for an automatic burn or spoon drip | unchanged; not verified. The review reports (agent only) that the cited invariance test already contains an automatic burn inside a long chunk; the script in `test_factory_rules.gd:156-181` does hold for 2.6 s under 1000 ms cuts, but whether that hold burns was not established here | `popcorn-glory/tests/unit/test_factory_rules.gd:156-181` read only |

Review claims not upheld: none for this appendix.
