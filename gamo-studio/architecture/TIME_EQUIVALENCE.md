# GAMO Studio — Time equivalence: the accelerated test matrix (normative, Step 19)

A game run at 1x, 10x, 20x, at the engine's top speed, stepped, headless, rendered or in a browser must be **the same
game**: the same ticks, the same state at every tick, the same events in the same order, the same RNG draws, the same
saves. Speed is a property of the run, never of the result. This document says how Studio proves that for a game,
what it measures, and which speed capabilities it may advertise. Commands: `COMMANDS.md` (`timescale.*`). The suite
format: `contracts/timescale-suite.schema.json`. Runs: `~/Workspace/gamo-studio-artifacts/step19/`. The independent
review and its corrections: `REVIEW_STEP19.md`.

## 1. The suite

A game's adapter declares a folder of suites (`studio.json` `timescale.dir`). A suite names:

- **A route**: a fresh-start play scenario of the game's library (Step 18), with legal input only and a fixed length
  (`end.max_ticks`). The reference's is `equivalence-route`: 1,210 ticks.
  - level 1: its coins and its exit, and a shot;
  - level 2: the menu, dashes against the cooldown, moves and shots;
  - two autosaves (600, 1,200) and the RNG's sparkles every 60 ticks.
  The route's own assertions are checked on the baseline: a route that stopped reaching what it is for fails the
  matrix, even if every cell is equal.
- **A baseline**: the cell the route is recorded in, stepped (exact, as fast as the engine runs).
- **Probes**: ticks at which every cell stops (an advance ends paused at exactly its tick), and its whole state and its
  presentation are taken. The end is always a probe. The reference probes at 300 (level 1), 360, 600 and 900.
- **Dimensions**: what is compared, by name. Each lists its per-tick projection paths (recorded every tick beside the
  state hash), its event kinds, its whole-state keys and its presentation paths.
- **Cells**: a runtime, a mode, a speed, and an optional program (§3).
- **Faults**: deliberate defects that must make the matrix fail (§4).
- **Release claims**: the capabilities the matrix decides (§6).

`timescale.list`, `timescale.inspect` (the suite checked against its route) and `timescale.run` (one report;
cancellable between plays) are the commands. `timescale.report` reads a past report. A run that seeds a fixture control
(a fault, a load) needs the fixture permission (`--allow fixture`); without it nothing starts.

## 2. Equal means

The route is recorded once in the baseline: every tick's canonical hash and the values of the dimension paths, every
input as applied, every event in order. Each cell starts a new session at tick 0, is fed the recorded inputs (the same
tick-indexed entries, as a replay is), records its own play, and is compared:

| What | How | Exact or tolerance |
|---|---|---|
| The canonical state at every tick | the state hash, **and** every dimension path's recorded value, compared even where the hash agrees | exact |
| Physics at every tick | the projection snaps positions to 1e-4 for the hash, so physics also records `diagnostic.float_fingerprint`: the bits of every position and velocity, every tick. One ulp is found at its tick (review M-3) | bit-exact |
| Inputs | the applied inputs in order (tick, kind, action) | exact |
| Events and their order | every event as (tick, kind, data), in order. The sequence numbers only number events and are not compared | exact |
| The whole state at each probe | the game's checkpoint section (the RNG state, the event ring, the restore-only fields), the runner's queue of pending inputs (in order; the sequence numbers only order them), and the game's save files (byte for byte, without the text the manifest declares wall time, `persistence.wall_text`: a save card's date; Step 29). Where the window puts things (`layout`, ADAPTER_CONTRACT §2) is compared between runs in windows of one size and left out between two sizes, as a rendered cell and its headless baseline are. Every key belongs to a dimension: a key of the baseline's whole state that no dimension declares fails the matrix (delta N-4), and a difference in such a key is reported as `unattributed`, never dropped | exact (numbers to 12 significant digits; positions bit-exact by the fingerprint) |
| The presentation at each probe | the dimensions' presentation paths (the beacon's frame and place, the notice's life) | exact |
| Ticks | every tick from 1 to the end recorded exactly once (none dropped, none duplicated), and the game's own tick at the end equal to the scheduler's | exact |
| The build | every session of a cell ran the baseline's source tree, Studio SDK, adapter and engine version (and, between native sessions, engine binary) | exact |

**Exact for every discrete authoritative value, and no tolerance claimed.** The reference's physics is Godot's own,
stepped one fixed step per tick in every mode (CLOCK_CONTRACT §6). Its positions are bit-equal across runtimes and
speeds, and the fingerprint checks that at every tick. A game whose rules need a tolerance declares it in its adapter
(replay `compare: tolerance`, per field, with a reason: Step 13). The matrix then names every tick compared within
tolerance. None is declared here.

**Wall time is never state.**
- Every per-tick path is a canonical field of the adapter's projection, or a public diagnostic (the float bits).
  No wall or presentation field is hashed (T-TS-WALL).
- The game's `wall` section of a checkpoint (its music playback) is never compared (Step 12).
- The runner's clock fields (mode, speed, anchors) are the cell's, not the game's, and are not compared.

A divergence is attributed to the dimensions whose paths, events, whole-state keys or presentation paths differ. The
reference's dimensions are clock, resources, rng, physics, cooldown, background, scene, animation_phase and ordering.

**Exercised, or it fails.** An equal value that never changed says nothing. The report counts, for each dimension,
the distinct values of its paths in the baseline, its events and its whole-state keys across the probes. A dimension
the route never moved **fails the matrix** (review M-5); the reference's route moves all nine.

## 3. The cells

The reference matrix (`reference/adapter/timescale/reference-matrix.json`):

| Cell | What it is |
|---|---|
| `h-step` | the baseline's own cell again: a repetition |
| `h-1x`, `h-10x`, `h-20x` | headless at each speed |
| `h-max` | as fast as the engine runs while the matrix records every tick. The recording is most of the cost: about 60x with it, 720–758x without (review L-9) |
| `h-transitions` | 1x → 20x at 300 → 10x at 590 (a dash at 600 and the autosave in between) → a **live phase** at 602 (the clock runs freely at 1x, is switched to 10x while running, then the pause lands on the running clock and holds for 1.5 s) → 1x at 800 → 20x at 860 → step at 1,000 |
| `h-overload` | 20x with 25 ms of seeded load per tick from 400 to 520 (at most 40 ticks a second): the scheduler degrades and drops nothing |
| `h-lowcpu` | 20x with the session's processes pinned to one core at the lowest priority (`taskset`, `renice` on every thread), sharing it with a normal-priority busy process the harness starts and stops: measurably slower (0.55x), still equal. The busy process is its own process group, stopped as a group, ends by itself when the harness's process dies, and lasts 30 minutes at most (delta N-2) |
| `h-save-resume` | 20x, a checkpoint saved at 600, the session stopped, a new **rendered** session restored from it at 10x |
| `r-1x` | rendered (640×360, Xvfb) at 1x |
| `r-20x` | rendered at 20x drawing at 60 Hz (the display's rate): every tick simulated, a frame every 1/60 s |
| `r-20x-every` | rendered at 20x drawing every iteration (1,200 frames a second): equal, its speed host-bound and measured |
| `r-20x-fps` | rendered at 20x while the draw rate changes: every iteration, then 60 Hz, then 10 Hz, then every iteration |
| `r-visual` | 20x, then a **visual phase** at 430: 10 ticks stepped, one picture of each (before a dash at 440), then 20x |
| `w-step`, `w-20x` | the Web build in Chromium: stepped, and asked for 20x |

Each cell's program runs at game ticks: speed and mode changes, draw rates, a live phase with a pause, a load, a save
and resume, a visual phase. **What the program asked is checked against the clock**, not against the harness's own
variables (review M-1).
- Every segment records the clock's own mode, speed, draw rate and frames drawn.
- A segment whose clock is not what the program says fails the cell. So does one whose measured speed is more than
  1.25 times its request, or less than half of it where the speed is the host's to give: headless, or rendered at a
  capped draw rate (unloaded, at least 30 ticks). Drawing every iteration is bound by the host's renderer: measured,
  not floored (delta N-1: under load the floor failed equal cells whose clock was at 20x).
- The live phase must run ticks, and no tick may run during its pause.
- The load (`load_ms`) is the runner's pacing control. It changes wall time only, so its entries are named in the
  report and left out of the compared input log.

**Visual QA is separate from logical speed.** Frames are taken in a stepped visual phase: one tick run, one picture of
it. They are consecutive ticks and distinct pictures. A fast logical phase is never sampled for pictures, because at
20x a drawn frame shows a tick out of many, and at a free-running 1x the engine draws frames between ticks. The
pictures are evidence of the phase; they are not compared with a reference picture (review L-3, stated).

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

What the two game faults show, precisely (review L-4): they detect **dependence on wall time**.
- A stepped repetition at the same speed also diverges from them.
- At 20x, the timer fault is caught here because this host steps at about 1,090 ticks a second, and 20x is 1,200.
  A host that steps at about 1,200 a second could see the same cooldown at 20x as stepped, and the matrix would then
  fail on that fault: a false failure, never a false pass.

## 5. What is measured, and how

Every cell reports:
- **Speeds:**
  - the requested speed, and every change as the clock reported it;
  - the effective speed: executed ticks over the clock's own running wall time outside pauses and holds, per segment
    and over the cell, with the figure **including holds** beside it (review L-1; the 0.75 s level load at 338 makes
    20x about 11x end to end);
  - stepped ticks per second.
- **Time and ticks:**
  - game and wall time (1,210 ticks are 20.17 game seconds);
  - ticks expected, recorded, dropped and duplicated, the first missing tick, and whether the game's tick matches;
  - held time and held ticks per segment, and the debt at the end.
- **Cost and conditions:**
  - CPU milliseconds (user and system, every thread) of each session's whole process tree, and its peak resident
    memory: the largest single process's peak. A rendered session is xvfb-run, Xvfb and Godot;
  - capture costs: milliseconds and bytes per frame;
  - the load average at the cell's start and end, so that a timing failure explains itself (review L-6).
- **Identity and the divergence:**
  - every session's identity: source tree, SDK, adapter manifest and script, engine version and binary;
  - the first divergent tick with its fields and attributed dimensions, the first input and event difference, and the
    first probe difference with the whole-state keys and both values.

The report also records:
- the CPU pinning and its competitor, and the load entries left out;
- the host before and after (CPU model, cores, load, memory available, platform, Node);
- the suite's and the route's SHA-256;
- the repository commit, and whether the game, its adapter, the SDK or Studio's own code (`src/`, `bin/`) had
  uncommitted changes, and which (delta N-3).

**Never assumed:**
- A speed claim reads only the measured effective speed. A cell with none fails a claim that needs one.
- Nothing is skipped silently. Every tick is recorded once, and a tick the scheduler counted and the game did not run
  fails as `skipped-tick` shows.
- The Web cell's process cost is reported as not measured (the browser's processes), not invented.

**The matrix's own recording costs.** The recorder builds the projection once per dimension path per tick. Speeds
measured by the matrix are speeds **with** that recording (review L-9). The game alone is faster.

## 6. Release criteria (hard)

A capability is advertised only by a claim in the suite. An **advertised** claim holds only when each of its cells:
- ran without error;
- is equal to the baseline;
- dropped and duplicated no tick;
- ran its program as the clock reports it, on the baseline's build;
- measured, when a `min_effective` is given, at least that effective speed **outside holds**.

A matrix passes when:
- the baseline is whole and its route's own checks hold;
- every dimension is exercised;
- every cell passes;
- every fault is caught;
- every advertised claim holds.

A passing matrix is **release-eligible** only on committed code: the game, its adapter and the SDK with no uncommitted
changes. A run with `include_dirty` is reported in full and decides no release.

A claim **not advertised** is a limitation. It is measured and reported with its reason, never claimed, and never a
failure of the matrix.

The reference's claims:
- exact equivalence on native headless across every speed, transition, live pause, overload, one slow core, and save
  and resume;
- 20x (at least 19x measured outside holds) and 10x (at least 9.5x) on native headless;
- exact equivalence on native rendered at 640×360, including changing draw rates and a visual phase;
- 20x (at least 19x outside holds) on native rendered 640×360, drawing at 60 Hz;
- exact ticks on the Web, stepped and at its frame rate.

The limitations, measured in every report and never claimed:
- **20x on the Web.** The Web runs one tick per browser frame (`requestAnimationFrame`): 1.00x measured.
- **20x rendered while drawing every iteration.** 1,200 frames a second, with the matrix's per-tick recording, measured
  12.5–15.2x on this host (`step19/run1–run4`; the review measured 13.2–13.4x). Without the recording the review
  measured 16.9–18.4x, so the limit is the host's software GL (Xvfb, llvmpipe) and the recording together. Step 09
  measured 19.98x without a recording, at a lower load. Draw at the display's rate instead: 19.82–19.87x measured.

These numbers belong to the host that measured them. A report names its host, and a claim made on another host needs
that host's report.

## 7. Platforms and limits, stated

- **Native headless and rendered (Linux x86_64, Xvfb, GL Compatibility):** measured here.
- **Web (Chromium, the QA build):** exact ticks; speed bound to the display's frame rate.
- **Other operating systems:** not measured; a claim for them needs their own report.
- **Rendered speed depends on the viewport.** SCHEDULER.md measured 960×540 at 15.35x when drawing every iteration,
  and 19.99x at a 60 Hz draw rate. The rendered claims are for 640×360.
- **Low CPU is one shared, lowest-priority core on a 16-core host.** A slower machine is another host, with its own
  report.
- The Web cells have no save and resume, load or CPU pinning; the suite format refuses them.
- **Stated, not built** (review L-7, L-8):
  - the report has a format and version, but no JSON schema of its own in `contracts/`;
  - the adapter manifest's `speeds` list is not reconciled with the claims (it names no runtime). **Partly built at Step 28
    part 3** (the part-2 review's P5): a manifest may name the speeds verified on each runtime (`speeds_by_runtime`), and
    `time.set` then answers `speed_verified` for the session's own runtime only (`speeds` stays the capability list: `max`
    needs it). Corn's manifest verifies 1, 10, 20 and max on native headless, 1 on native rendered, nothing on the Web, so a
    rendered or Web session at 20x answers false with the reason (T-TIME-VERIFIED-RUNTIME). The manifest is still written
    by hand, not derived from a report: corn-speed-28 A checks that the run's release decision says what the manifest says
    (every non-1x speed the manifest verifies is an advertised claim that holds; no unclaimed speed is verified), and fails
    otherwise. A game without `speeds_by_runtime` keeps the old answer (its `speeds` on every runtime);
  - a matrix is cancelled between plays, not in the middle of one.

## 8. Second adopter: Quadrillion Corn (Step 28 part 2)

`adapters/quadrillion-corn/timescale/corn-matrix.json` on `scenarios/natural-route.json`: a fresh game played with the
movement keys only (4,585 ticks: the tutorial, its gate, the first farm, a sale, the first golden ear), at step, 1x, 10x,
20x and max headless, with transitions and a live pause, an overload, a save resumed in a rendered session, rendered at 1x
and 20x (60 Hz), stepped visual phases, and the Web stepped and asked for 20x; faults `wall-pacer` (the clock seam left off:
the game's own wall-clock pacer) and `skipped-tick`. Corn has no RNG and no presentation projection: its whole state at the
probes is its checkpoint (SNAPSHOTS.md §9). What it changed in the lab: a suite without presentation paths reads none; a
save-and-resume segment's speed is judged by the resumed session's runtime; game seconds follow the game's rate. Results:
PILOT_CORN.md §9.4.

