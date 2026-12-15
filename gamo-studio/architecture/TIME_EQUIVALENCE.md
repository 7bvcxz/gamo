# GAMO Studio — Time equivalence: the accelerated test matrix (normative, Step 19)

A game run at 1x, 10x, 20x, at the engine's top speed, stepped, headless, rendered or in a browser must be **the same
game**: the same ticks, the same state at every tick, the same events in the same order, the same RNG draws, the same
saves. Speed is a property of the run, never of the result. This document says how Studio proves that for a game,
what it measures, and which speed capabilities it may advertise. Commands: `COMMANDS.md` (`timescale.*`). The suite
format: `contracts/timescale-suite.schema.json`. Runs: `~/Workspace/gamo-studio-artifacts/step19/`.

## 1. The suite

A game's adapter declares a folder of suites (`studio.json` `timescale.dir`). A suite names:

- **A route**: a fresh-start play scenario of the game's library (Step 18), with legal input only and a fixed length
  (`end.max_ticks`). The reference's is `equivalence-route`: 1,210 ticks.
  - level 1: its coins and its exit, and a shot;
  - level 2: the menu, dashes against the cooldown, moves and shots;
  - two autosaves (600, 1,200) and the RNG's sparkles every 60 ticks.
- **A baseline**: the cell the route is recorded in, stepped (exact, as fast as the engine runs).
- **Probes**: ticks at which every cell stops (an advance ends paused at exactly its tick), and its whole state and its
  presentation are taken. The end is always a probe.
- **Dimensions**: what is compared, by name. Each lists its per-tick projection paths (recorded every tick beside the
  state hash), its event kinds, its whole-state keys and its presentation paths.
- **Cells**: a runtime, a mode, a speed, and an optional program (§3).
- **Faults**: deliberate defects that must make the matrix fail (§4).
- **Release claims**: the capabilities the matrix decides (§6).

`timescale.list`, `timescale.inspect` (the suite checked against its route) and `timescale.run` (one report) are the
commands. `timescale.report` reads a past report. A run that seeds a fixture control (a fault, a load) needs the fixture
permission (`--allow fixture`); without it nothing starts.

## 2. Equal means

The route is recorded once in the baseline: every tick's canonical hash and the values of the dimension paths, every
input as applied, every event in (tick, sequence) order. Each cell starts a new session at tick 0, is fed the recorded
inputs (the same tick-indexed entries, as a replay is), records its own play, and is compared:

| What | How | Exact or tolerance |
|---|---|---|
| The canonical state at every tick | the state hash, and the dimension paths' values | exact |
| Inputs | the applied inputs in order (tick, kind, action) | exact |
| Events and their order | every event as (tick, sequence, kind, data) | exact |
| The whole state at each probe | the game's checkpoint section (the RNG state, the event ring, the restore-only fields), the runner's queue of pending inputs (in order; the sequence numbers only order them), and the game's save files | exact (numbers to 12 significant digits; positions bit-exact by the adapter's float fingerprint, Step 12) |
| The presentation at each probe | the dimensions' presentation paths (the beacon's frame and place, the notice's life) | exact |
| Ticks | every tick from 1 to the end recorded once (nothing dropped), and the game's own tick at the end equal to the scheduler's | exact |

**Exact for every discrete authoritative value, and no tolerance claimed.** The reference's physics is Godot's own,
stepped one fixed step per tick in every mode (CLOCK_CONTRACT §6), so its positions are bit-equal across runtimes and
speeds. A game whose rules need a tolerance declares it in its adapter (replay `compare: tolerance`, per field, with a
reason: Step 13). The matrix then names every tick compared within tolerance. None is declared here.

**Wall time is never state.**
- Every per-tick path is a canonical field of the adapter's projection (T-TS-WALL). No wall or presentation field is
  hashed.
- The game's `wall` section of a checkpoint (its music playback) is never compared (Step 12).
- The runner's clock fields (mode, speed, anchors) are the cell's, not the game's, and are not compared.

A divergence is attributed to the dimensions whose paths, events, whole-state keys or presentation paths differ. The
reference's dimensions are clock, resources, rng, physics, cooldown, background, scene, animation_phase and ordering.

**Exercised, or it proves nothing.** An equal value that never changed says nothing. The report counts, for each
dimension, the distinct values of its paths in the baseline, its events and its whole-state keys across the probes. A
dimension the route never moved is reported as not exercised; the reference's route moves all nine.

## 3. The cells

The reference matrix (`reference/adapter/timescale/reference-matrix.json`):

| Cell | What it is |
|---|---|
| `h-step` | the baseline's own cell again: a repetition |
| `h-1x`, `h-10x`, `h-20x`, `h-max` | headless at each speed |
| `h-transitions` | 1x → 20x at 300 → 10x at 590 (a dash at 600 and the autosave in between) → a 1.5 s pause at 602 → 1x at 700 → 20x at 760 → step at 1,000 |
| `h-overload` | 20x with 25 ms of seeded load per tick from 400 to 520 (at most 40 ticks a second): the scheduler degrades and drops nothing |
| `h-lowcpu` | 20x with the session's process pinned to one core at the lowest priority (`taskset`, `renice` on every thread) |
| `h-save-resume` | 20x, a checkpoint saved at 600, the session stopped, a new **rendered** session restored from it at 10x |
| `r-1x` | rendered (640×360, Xvfb) at 1x |
| `r-20x` | rendered at 20x drawing at 60 Hz (the display's rate): every tick simulated, a frame every 1/60 s |
| `r-20x-every` | rendered at 20x drawing every iteration (1,200 frames a second): equal, its speed host-bound and measured |
| `r-20x-fps` | rendered at 20x while the draw rate changes: every iteration, then 60 Hz, then 10 Hz, then every iteration |
| `r-visual` | 20x, then a **visual phase** at 430: 1x for 10 captured frames (each a new tick, before a dash at 440), then 20x |
| `w-step`, `w-20x` | the Web build in Chromium: stepped, and asked for 20x |

Each cell's program runs at game ticks: speed and mode changes, draw rates, pauses, a load, a save and resume, a
visual phase. The load (`load_ms`) is the runner's pacing control. It changes wall time only, so its entries are named
in the report and left out of the compared input log.

**Visual QA is separate from logical speed.** Frames are captured in a slow phase only (1x, each drawn frame a new
tick: `ticks_consecutive`). A fast logical phase is never sampled for pictures, because at 20x a drawn frame shows a
tick out of many and its picture proves nothing about the ticks between.

## 4. Faults that must fail

| Fault | What it does | Compared with | Must diverge in |
|---|---|---|---|
| `faulty-timer` (`wall_timer`) | the dash cooldown runs on elapsed wall time (16,667 µs a 60 Hz tick), not game ticks | the same faulty game recorded stepped | `cooldown`, at 1x and 20x |
| `faulty-rng` (`wall_rng`) | the RNG draws once per 200 µs of wall time between ticks (a per-frame draw at a variable rate) | the same faulty game recorded stepped | `rng`, at 1x and 20x |
| `skipped-tick` (`skip_tick` at 500) | the scheduler counts tick 500 and the game does not run it | the clean baseline (its own entry left out of the compared log) | `clock`, at 500 |

A fault of the game is compared with the same faulty game, recorded stepped. Comparing it with the clean baseline
would differ at every speed, the stepped one included, and prove nothing about speed. A fault of the scheduler is
compared with the clean game. A fault is caught only when every one of its cells differs and the difference is
attributed to its dimension.

## 5. What is measured, and how

Every cell reports:
- **The requested speed and every change.**
- **The effective speed:** executed ticks over the clock's own running wall time outside pauses and holds, per
  segment and over the cell. A request's own figure counts only since its anchor, which the end of a hold moves (the
  level load at 338 is a 0.75 s hold), so it is reported beside it, not used.
- **Stepped ticks per second.**
- **Game and wall time:** 1,210 ticks are 20.17 game seconds.
- **Ticks:** expected, recorded and dropped, the first missing tick, and whether the game's tick matches.
- **Holds and debt:** held time and held ticks per segment, and the debt at the end.
- **Process cost:** CPU milliseconds (user and system, every thread) and peak resident memory of each session's whole
  process tree. A rendered session is xvfb-run, Xvfb and Godot. The low-CPU cell pins every process of the tree.
- **The divergence:** the first divergent tick with its fields and attributed dimensions, the first input and event
  difference, and the first probe difference with the whole-state keys and both values.
- **Capture costs:** milliseconds and bytes per frame.

The report also records:
- the CPU pinning, and the load entries left out;
- the host before and after (CPU model, cores, load, memory available, platform, Node);
- the suite's and the route's SHA-256.

**Never assumed:**
- A speed claim reads only the measured effective speed. A cell with none fails a claim that needs one.
- Nothing is skipped silently. Every tick is recorded, and a tick the scheduler counted and the game did not run
  fails as `skipped-tick` shows.
- The Web cell's process cost is reported as not measured (the browser's processes), not invented.

## 6. Release criteria (hard)

A capability is advertised only by a claim in the suite. An **advertised** claim holds only when each of its cells:
- ran without error;
- is equal to the baseline;
- dropped no tick;
- measured, when a `min_effective` is given, at least that effective speed.

A matrix passes when:
- the baseline is whole;
- every cell is equal;
- every fault is caught;
- every advertised claim holds.

A claim **not advertised** is a limitation. It is measured and reported with its reason, never claimed, and never a
failure of the matrix.

The reference's claims:
- exact equivalence on native headless across every speed, transition, pause, overload, one slow core, and save and
  resume;
- 20x (at least 19x measured) and 10x (at least 9.5x) on native headless;
- exact equivalence on native rendered at 640×360, including changing draw rates and a visual phase;
- 20x (at least 19x) on native rendered 640×360, drawing at 60 Hz;
- exact ticks on the Web, stepped and at its frame rate.

The limitations, measured in every report and never claimed:
- **20x on the Web.** The Web runs one tick per browser frame (`requestAnimationFrame`).
- **20x rendered while drawing every iteration.** Drawing 1,200 frames a second is bound by the host's software GL
  (Xvfb, llvmpipe).
  - On this host, under load 2–3, it measured 12.5–14.2x. Drawing at 60 Hz, it measured 19.87–19.99x
    (`step19/full1.json`).
  - Step 09 measured 19.98x at a lower load. That is a host's number, not a promise.
  - Draw at the display's rate instead.

These numbers belong to the host that measured them. A report names its host, and a claim made on another host needs
that host's report.

## 7. Platforms and limits, stated

- **Native headless and rendered (Linux x86_64, Xvfb, GL Compatibility):** measured here.
- **Web (Chromium, the QA build):** exact ticks; speed bound to the display's frame rate.
- **Other operating systems:** not measured; a claim for them needs their own report.
- **Rendered speed depends on the viewport.** SCHEDULER.md measured 960×540 at 15.35x when drawing every iteration,
  and 19.99x at a 60 Hz draw rate. The rendered claims are for 640×360.
- **Low CPU is one core at the lowest priority on a shared 16-core host.** A slower machine is another host, with its
  own report.
- The Web cells have no save and resume, load or CPU pinning; the suite format refuses them.
