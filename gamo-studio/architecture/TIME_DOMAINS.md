# GAMO Studio — Time domains (normative, Step 08)

Every time-dependent thing a game does reads exactly one of three clocks. This file says which,
how each behaves under a Studio pause, at speed N and in step mode, and how Studio checks it.
`CLOCK_CONTRACT.md` defines the game clock itself; this file defines everything around it. The
machine-readable form is `src/features/time/domains.mjs`, served by `gstudio time.domains` (a test
checks that every domain and consumer named there appears here).

## 1. The domains

| Domain | Meaning | Pause | Speed N | Step |
|---|---|---|---|---|
| `game` | Advances only when a tick runs. Read as the tick count or the game's own counter, never from a wall clock. | stops | N× ticks per wall second, same `dt` | exactly the stepped ticks |
| `presentation-game` | Presentation sampled from game time: its phase at tick T equals the 1x phase at T; at high speed frames may skip phases, never shift them. Bound in Step 10. | frozen at the tick's phase | phase follows ticks | phase per tick |
| `presentation-free` | Presentation on engine frame time, not bound to ticks: frame-rate dependent, paused with the tree. Never evidence of game time; Step 10 binds it or declares it unsupported. | frozen with the tree | engine frame time | one frame per iteration |
| `wall-guard` | Wall time that protects people or the process: accessibility and confirmation timers, watchdogs, QA timeouts. | keeps running | never scaled | wall |
| `wall-operational` | Wall time for operations: metrics, logs, file durability, audio playback, networking, timestamps. Never read by a rule. | n/a | never scaled | wall |

Three rules follow:

1. **A rule reads only game time.** A wall clock read in a rule is a defect: at 20x the rule sees
   1/20 of the game time it expects, and in step mode it sees none.
2. **Studio never changes the system clock** or the time the game reads from the system. Only
   game time is scheduled. A game reading `Time.get_unix_time_from_system()` sees the host's wall
   time at every speed (T-CLK-SYSTIME).
3. **`Engine.time_scale` alone is not acceleration.** It scales `delta` but not the number of
   physics ticks: at `time_scale = 20` the engine still runs 60 ticks a wall second, each with
   `dt` = 1/3 s — the game's own tick counter stays at 1x and every tick moves 20 times as far, so
   collisions and outcomes differ from exact 20x (measured: 60.8 game ticks per wall second, the
   player at x = 292 instead of 150; T-CLK-TIMESCALE). Studio never uses it; its guard fails a run
   that changes it (§6).

## 2. Which clock each consumer uses

| Consumer | Domain | Pause | Speed N | Mechanism | Test |
|---|---|---|---|---|---|
| simulation rules | game | stops | per tick | the scheduler runs ticks (exact / engine-fixed-step) | T-CLK-RATE, T-LOOP-EQUIV |
| physics | game | stops | same fixed `dt`, more steps per second | `--fixed-fps R` with pause gating; never `Engine.time_scale` | T-PHY-STEP, T-CLK-TIMESCALE |
| AI and pathing | game | stops | per tick | runs inside the tick | T-LOOP-EQUIV |
| cooldowns | game | stops | counted in ticks | tick counters, not `create_timer` | T-CLK-DOMAIN |
| gameplay timers | game | stops | counted in ticks | tick counters, or Timer nodes under the paused tree; never a SceneTreeTimer with `process_always` | T-CLK-LINT |
| RNG and event ordering | game | no draws | per tick, ordered by (tick, seq) | seeded per run; events stamped with the tick | T-CLK-ORDER |
| input timing | game | queued for their tick | applied at their tick | tick-addressed input queue (CLOCK §5) | T-INPUT-GESTURE-AT-TICK |
| animation and tweens (idle or physics callback) | presentation-game | frozen at the tick | one step per tick | engine-fixed-step: the tree runs only in iterations that run a tick, idle phase included (PRESENTATION.md §1); `exact`-mode games bind `advance(dt)` at adoption | T-PRES-PHASE, T-PRES-RUNNING |
| animation (cosmetic, on engine time) | presentation-free | as declared | engine time | a node in `PROCESS_MODE_ALWAYS` or reading wall time | declared per adapter |
| FX: particles | presentation-game | frozen at the tick | one step per tick with a fixed seed; GPU particles only when every frame is drawn | engine default; unseeded particles, physics interpolation and GPU particles with skipped draws are reported (`presentation.exact`) | T-PRES-FRAME-AT-TICK, T-PRES-CONDITIONS |
| FX: shader time | presentation-free | `TIME` keeps moving | engine time; a uniform set from the tick is presentation-game | the time lint finds `TIME` in `.gdshader`, scene shaders and shader code in GDScript strings | T-PRES-FRAME-AT-TICK control, T-CLK-LINT |
| camera and render interpolation | presentation-game | holds the last tick | a drawn frame shows its tick; frames between ticks are repeats with a `source_frame` | no sub-tick interpolation under engine-fixed-step (CLOCK §7 amended); Godot physics interpolation is reported | T-EVD-ALPHA |
| audio triggers (which sound, at which tick) | game | none fire | fire at their tick | a game event at the tick | T-CLK-ORDER |
| audio playback (pitch, time stretch, voices, music loops) | wall-operational | pauses with the tree (pausable players) | plays only at real time under `auto`; never pitch-shifted or time-stretched (§4) | playback policy on the master bus | T-PRES-AUDIO, T-PRES-AUDIO-UNPACED, T-PRES-MUSIC |
| UI modal (the game's own pause or menu) | game | is a hold reason | at its tick | adapter `hold()` (CLOCK §3) | T-CLK-HOLD |
| UI accessibility and confirmation timers | wall-guard | keep running | never scaled | a wall read in a node that runs while paused, declared `wall-guard` | T-CLK-DOMAIN |
| autosave cadence | game | no saves | N× the writes per wall second (or a declared wall cadence) | the adapter classifies each periodic write (CLOCK §8) | T-IO-CADENCE (Step 09) |
| save durability (flush, fsync, file timestamps) | wall-operational | — | wall | the write path | Step 12 |
| QA timeouts and watchdogs | wall-guard | keep running | never scaled | gateway request timeouts, runner watchdog | T-RUN-EXIT, T-GW-SERIAL |
| metrics and logs | wall-operational | — | wall | monotonic clock | T-CLK-RATE |
| networking | wall-operational | — | wall | not used by any game today; a networked rule would need its own contract | — |
| background jobs (loading, threads) | wall-operational | may continue | wall | a rule that waits for one is a barrier (CLOCK §5); the reference loads level 2 on a worker thread under `deferred_rule_effect` | T-PRES-JOB, T-CLK-BARRIER |

## 3. What the clock commands report

`time.state` (and every `time.*` answer) carries all three clocks:

- **game**: `tick` (the scheduler), `game_clock` (the game's own counter; they must be equal —
  T-CLK-NODROP), `simulated.seconds` (ticks ÷ rate as a reduced rational, e.g. `401/10`);
- **requested and effective speed**: `speed` (reduced: `20`, `1/4`, `max`), `effective_speed` over
  the current segment (since the last speed change, resume or hold end), `effective_speed_window`
  (last second of running time), `effective_speed_session` (all ticks this session ran, `simulated.ran_here`, ÷ wall time outside pauses
  and holds; ticks run by `time.step` count, so it can exceed the requested speed; those a restored checkpoint had behind it do
  not: Step 28 QA round 5);
  `target_ticks_since_anchor` and `executed_since_anchor` (their difference is the due tick plus
  debt, CLOCK §4); `debt_ticks`, `debt_rebased_ticks_total`;
- **wall**: `wall.since_attach_ms`, `running_ms`, `paused_ms`, `held_ms` (the three add up to the
  attached time), `unix_ms` (the host's clock, as the game sees it);
- `paused` / `paused_at_tick` (a Studio pause) — distinct from `held` (the game's own hold);
- `guards` (§6).

An answer to `time.advance` or `time.step` adds `request`: its ticks, the tick it started from,
its wall milliseconds and its own effective speed.

## 4. Audio playback and accessibility policies

- **Audio**: which sound plays, and at which tick, is game time; the sound itself plays in wall
  time. Studio never pitch-shifts or time-stretches audio to match a speed, and makes no claim of
  pitch-correct audio at 20x. Under the default policy `auto` sound plays only where ticks run at real
  time — the game's own driver, or engine-fixed-step at exactly 1x outside `time.step` — and the master
  bus is muted everywhere else: step mode, `time.step`, `max` and every other speed (above 1x N times
  the triggers per wall second would overlap; below 1x the tree pauses between ticks and a sound would
  stop and resume). Studio does not cap voices or drop triggers: nothing is heard where a storm could
  form, and `audio.audible_unpaced_ticks` counts ticks run with sound on away from real time (0 under
  `auto`). `play` keeps sound at every speed (overlapping, chopped below 1x) and `mute` mutes at 1x
  too. Studio silences with the master volume (−80 dB) and never writes the game's own mute: a mute or
  unmute the game makes at any speed stays the game's, a volume change the game makes while Studio
  holds the bus is kept for the release and silenced again — at a tick's start and again after every
  node's frame (a last-priority node), so a game that sets its volume in its own `_process` is
  silenced within the frame — and the counter counts every tick in which the bus was found audible at
  either point: what the bus did, not Studio's intent (Step 10 delta N-2, Step 11 review). The audio
  thread mixes on its own clock, so a few milliseconds of such a game's sound can still be heard; the
  counter says so. Leaving for realtime gives the game its volume back. At 1x every iteration runs a tick (the scheduler sleeps until the next one), so loops
  and music play continuously: playback position over wall time 0.9–1.1, as under the game's own
  driver. A trace of trigger events (tick, sound) is the evidence; recorded audio at speed ≠ 1 is
  not.
- **Accessibility and confirmation**: a message that must be readable stays up for its wall
  duration at any speed and while game time is paused; a confirmation never accepts or times out
  on game time. Such a node reads the monotonic wall clock, runs while the tree is paused, never
  changes game state, and is declared `wall-guard`. The reference slice has one: the coin toast
  (`reference/sandbox/scripts/toast.gd`): 1.5 s of wall time is ~90 game ticks at 1x and ~1800 at
  20x, and it still hides on time while game time is paused (T-CLK-DOMAIN).
- **Wall-guarded input** (Step 28 part 2, Corn): a wall-guard that decides whether an *input* is taken
  changes what a tick does, so its outcome depends on the speed. Corn has two: `Hud.handle` ignores
  mouse events for 750 ms of wall time after a touch (a browser synthesises a mouse event after each
  touch), and the reset confirmation's Reset button takes no press for 450 ms after it opens. They stay
  wall time (a person must be able to confirm at any speed; the shipped game is unchanged). Under
  Studio's clock the runner asks the adapter (`wall_guarded_input`) for every pointer gesture it
  delivers; one the adapter names is delivered as it would be, counted (`wall_guarded_inputs`) and
  fails `session.verdict` — never a silent divergence. Corn's replays are therefore single-pointer and
  reset through the `reset` fixture (PILOT_CORN.md §9).
- **A wall-timed hold** is the other combination: a wall-guard node decides when a game hold ends.
  The reference's level banner (`scripts/banner.gd`) holds game time for 0.75 s of wall time when
  level 2 starts — zero game ticks pass during it at any speed (the scheduler sees the hold reason
  `banner`), and the banner still ends after 0.75 s of wall time at 20x (T-CLK-HOLD, banner).

## 5. The time-domain lint (T-CLK-LINT) and documented exceptions

`gstudio time.lint --project <id>` (also part of `adapter.conformance`) finds every place a game
reads or drives time and checks it against the adapter manifest:

| Rule | Finds | Needs |
|---|---|---|
| `wall_read` | `Time.get_ticks_*`, `Time.get_unix_time_from_system`, `Time.get_*_from_system`, `OS.get_ticks_*`; and frame rates, which are per wall second: `Engine.get_frames_per_second()`, `Performance.get_monitor(Performance.TIME_FPS / TIME_PROCESS / TIME_PHYSICS_PROCESS / TIME_NAVIGATION_PROCESS)` (or 0–3 by number; also spelled through the enum, `Performance.Monitor.TIME_FPS`, with a space before the parenthesis, or as a method reference `.call()` — round-2 D12) — Step 28 functional QA D8: a rule reading the frame rate passed both lints and diverged at 20x | a wall or presentation-free domain |
| `time_scale_write` | `….time_scale =` (also through an alias of `Engine`), `Engine.set_time_scale(`, `set("time_scale", …)` | forbidden (exception only) |
| `frame_counter` | `Engine.get_physics_frames()`, `get_process_frames()`, `get_frames_drawn()`, `get_tree().get_frame()` (they keep counting while Studio pauses game time) | a presentation or wall domain |
| `engine_rate_write` | writes to `Engine.physics_ticks_per_second`, `max_physics_steps_per_frame`, `max_fps` | forbidden (exception only) |
| `os_delay` | `OS.delay_msec/usec` | forbidden (exception only) |
| `scene_timer`, `timer_node`, `tween`, `animation`, `audio`, `frame_await` | SceneTreeTimers, Timer nodes (scripts and scenes), tweens, AnimationPlayer/Tree/AnimatedSprite, AudioStreamPlayer and `pitch_scale`, frame, `RenderingServer.frame_*_draw` and timeout awaits | a declared domain |
| `particles`, `shader_time`, `video` | GPU/CPU particles, `TIME` in shaders (also a shader written inline in a scene), VideoStreamPlayer | a presentation or wall domain |
| `process_always` | `PROCESS_MODE_ALWAYS` / `WHEN_PAUSED`, `process_mode = 2/3` and `set("process_mode", 3)` in scripts and scenes | a presentation or wall domain (never game) |
| `tree_pause` | `get_tree().paused =` | `game` (it is a hold) |

Comments are stripped outside strings only (a `"#"` in a string is not a comment); class-level lines
belong to `file:<top>`, not to the function above them. The time lint and the eligibility lint share
one pattern list (`src/workspace/timepatterns.mjs`). Declarations live in the adapter manifest: `clock_domains` maps a site (`file:function`,
`file:*` or a scene's `file:NodeName`) to a domain; `time_exceptions` lists a site, a rule and a
reason of at least 20 characters. A site with a forbidden use, an undeclared site, a site declared
in a domain its use does not allow (a wall read declared `game`), or an exception that matches no
site fails the lint. The engine-fixed-step eligibility lint (CLOCK §6) accepts a wall read or an
`ALWAYS` node only at a site declared outside game time — so a wall-guard toast is eligible and the
same code in a rule is not.

`gstudio time.lint --all` runs the same scan as an audit over every game (no adapter: findings and
counts only). The snapshot at the time of Step 08 is `architecture/audit/time-domains.md`.

## 6. The SDK guard (T-CLK-GUARD)

Under Studio's clock the engine's time knobs belong to Studio. Every iteration the runner compares
`Engine.time_scale` (must be 1), `Engine.physics_ticks_per_second` (must be the session rate) and
`Engine.max_physics_steps_per_frame` (must be its value at launch) with what the scheduler runs at.
Every change is recorded with the tick it was seen at (`guards.violations`, `guards.last`, a `guard`
event); the knobs are read before any game code runs, so a change in the game's `_ready` is recorded
too. While a knob is off, under Studio's clock (engine-fixed-step and step): time stops at that
boundary — the committed tick does not run, a running `time.advance`/`time.step` fails with
`E_CLOCK_GUARD`, an engine-fixed-step clock pauses (`paused_at_tick` = the tick it was seen at, also
when it was free-running), and new advances are refused. In realtime mode (the game's own driver) the
change is recorded but nothing is refused. `Engine.max_fps` is not guarded: under `--fixed-fps` it does
not pace engine-fixed-step (measured: 600 ticks at 20x in 501 ms with `max_fps` 10; Step 08 review).
