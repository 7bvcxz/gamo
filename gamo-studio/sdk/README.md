# GAMO Studio SDK — integrating a game

The SDK is two GDScript files: `godot/studio/runner.gd` (`class_name GamoStudioRunner`, version
`0.2.2`) and `godot/studio/carry.gd`, a helper an adapter may use (Step 30). Beside them stands one
**adapter** per game. None of them is ever part of a game's own files or its release build. Normative contracts: `../architecture/CLOCK_CONTRACT.md`, `../architecture/ADAPTER_CONTRACT.md`.

**A new game** gets all of this from the template (`gstudio game.init`, `doc/15-new-game.md`): a tick of its own, an adapter with a
checkpoint, a scenario, a matrix and a gate, conformed on the first commit. This page is for a game that exists already, and for
what the template's adapter does. `gstudio game.scaffold` begins the adapter of such a game: it only watches, and its `SCAFFOLD.md`
lists what the game's files say and the six questions a reader of the game has to answer.

## How Studio attaches to a game (no change to the game)

- **Native**: Studio makes a session copy of a commit and starts
  `godot --path <copy> [--fixed-fps R] --script <abs>/runner.gd`. The runner instances the game's main
  scene, connects out to the gateway on loopback with a session token, and loads the adapter from
  `GAMO_STUDIO_ADAPTER` (an absolute path outside the game).
- **Web**: Studio builds a *QA* export from the session copy with two kinds of additions —
  `res://studio/` (`runner.gd`, `carry.gd` and the game's `adapter.gd`), and `run/main_loop_type="GamoStudioRunner"`
  in the copy's `project.godot`. The engine adds the main scene; the runner adopts it. Messages use a
  `JavaScriptBridge` callback that only enqueues; requests run in the runner's own callbacks.
- **Release builds never contain Studio.** The game's own export command (`./deploy-web.sh <game>`)
  is unchanged. `packDiff` (`src/runtime/pck.mjs`, test T-WEB-PACKDIFF) proves a QA pack differs from
  the release export of the same source only by `res://studio/**`, the main-loop setting, one class
  cache entry and `res://studio/` uids.

## Pinning the SDK

A game's adapter manifest (`gamo-studio/adapters/<game>/studio.json`, contract
`architecture/contracts/studio-manifest.schema.json`) declares `sdk_range` (e.g. `^0.2.0`).
`session.start` refuses an adapter whose range excludes the runner's `SDK_VERSION` (`E_VERSION`),
and the gateway refuses a runner outside its own protocol range at the handshake. The manifest also
records what conformance saw live: the game's source tree, the adapter and this SDK (`verified_*_sha256`). A session on another of any of them
carries `conformance: stale` and says which (`drift`), and `session.verdict` answers `NOT-MEASURED` until `gstudio adapter.conform` passes
again. So a change here makes every adapter stale: run it for each, after their tests.

**A game outside this repository** keeps its release build free of Studio exactly as here: it does
not add the runner to its project. To run under Studio it needs (1) an adapter folder with
`adapter.gd` + `studio.json` naming the SDK range it was written for, and (2) a Studio checkout whose
`sdk/godot/studio/runner.gd` declares a version in that range — pin it by checking out the Studio
commit or tag whose `SDK_VERSION` matches, never by copying the runner into the game. Studio injects
the runner into session copies and QA builds only; `T-WEB-PACKDIFF` shows what a QA build adds.

## Which shape is the game? (Step 29)

Two games were adopted first, built differently on purpose; Step 30 added six more
(`architecture/ADOPTION.md`). Start from the one that is nearer:

| The game… | Declare | Example |
|---|---|---|
| runs its rules in `_physics_process`, or has a tick function its frame loop calls | `tick_phase` left out; a clock seam if its own pacer reads the wall clock | Corn (`adapters/quadrillion-corn/`) |
| runs its rules in `_process(delta)` | `tick_phase: "idle"`, a quantum of `1/60` with unit `dt`; its clock is a sum it keeps of the deltas it was given | Motorio (`adapters/motorio/`) |
| paints itself in `_draw`, and drawing writes nothing | `draw_gate(open)` | Motorio |
| draws its luck from `randi()`/`randf()` | `before_inputs(tick)`, pinning the generator | Motorio |
| lays its controls out in `call_deferred` | `tick_phase: "deferred"` | Momonium (`adapters/momonium/`) |
| is small, and keeps no save or an incomplete one | `ctx["carry"]`: the whole scene to the bit | Windup, Bubble Wrap Empire, Snowball Relay |
| makes its nodes as it goes, over rules kept apart | `ctx["carry"]` with `only`: the rules and what of the screen decides a tap | Popcorn & Glory, Momonium |
| keeps nothing at all | `snapshot` unsupported, said with its reason; a run is had again by its inputs | the Momonium Fun Lab |
| runs while the tree is paused (`PROCESS_MODE_ALWAYS`) | an ordinary node under Studio's clock, set in `attach`/`clock_mode`; a `time_exceptions` row | Popcorn & Glory, the Fun Lab |
| replaces its scene in the middle of a run | go on counting from the tick it was at | Momonium's sale |
| never pauses its own clock (menus are states in which frames still run) | no hold | Motorio |
| pauses it (a panel, a portrait window) | `hold()` with declared reasons | Corn |

`architecture/PILOT_MOTORIO.md` §6 is the list of steps the second adoption took, in order.

## The adapter's helper (Step 30)

`ctx["carry"]` in `attach` is the script `carry.gd`; an adapter makes one with `.new()`. It holds what the second and third adoption
wrote again: `digest` and `rest` (sixteen digits over values, or over every plain variable of an object), `pick` (a value by its dotted
path), `Ring` (the event ring), and `pack`/`unpack`/`fingerprint` (a checkpoint of the scene's script variables, engine properties,
random generators, timers, eased cameras and script objects, to the bit), and `look`/`apart`/`lay_out` (what of a screen that is not carried whole has to
be back, and what is not). It carries or it refuses, and names the variable; what could not be made again is refused at the save. `leave`, `keep`, `only`,
`shown`, `make` and `objects` are explained at the head of the file. What it does not see, an adoption must look for: static variables, a
coroutine waiting in `await`. A list or a dictionary that two variables share stays one. Tests: T-CARRY, T-ADOPT-<game> on six games, T-MOMO-SCREEN and T-POP-SCREEN.

Situations chosen by hand show what their author thought of. `tools/acceptance/random-hand.mjs <game> <seed>,…` plays a seeded legal hand, takes checkpoints
wherever it is, a finger down or not, and asks each to end where the straight run did. Run it for a new adapter before anything else is believed.

## Holds and inputs

`hold()` returns the game's hold reasons now; each reason is declared in `hold_reasons` and named by
an inventory site of class `hold` or `environment` (`"hold_reasons": ["banner"]`). While the game
holds, Studio applies only environment inputs (focus) and the actions the adapter lists in
`capabilities().hold_actions` (the ones that can end a hold, e.g. a pause menu's "resume"); every
other action waits for the frame that runs its tick, so its just-pressed edge lands on that tick.

## Writing an adapter

An adapter is a `RefCounted` script with these methods (duck-typed; no Studio base class, no
gameplay class to inherit):

| Method | Returns | Contract |
|---|---|---|
| `attach(scene, ctx)` / `attached()` | — / bool | called at the runner's first MainLoop callback after `_ready`, again after every scene change |
| `clock()` | int | the game's **own** tick or time counter (T-CLK-NODROP compares it with the scheduler) |
| `hold()` | Array[String] | the game's hold reasons now (`[]` when running); declared in `hold_reasons` |
| `barrier()` | String | `"scene_change_pending"` / `"deferred_rule_effect"` while the engine must resolve one first, else `""` |
| `project(select)` | Dictionary | the read projection (`"all"` or a dotted path → `{value}`) |
| `state_hash()` | String | SHA-256 of a canonical projection (sorted keys, snapped floats) |
| `capabilities()` | Dictionary | modes and features offered |
| `events_since(seq)` (optional) | Array | game events stamped with the game tick |
| `before_tick()`, `seed_bypass(rule, on)` (optional, tests) | — | the seeded controls of T-LOOP-EQUIV v2 |
| `snapshot()`/`restore()` (optional) | Dictionary | a checkpoint; without them the manifest says `snapshot: unsupported` with the reason, and Studio refuses one in the same words |

The adapter reads the game only through the symbols listed under `seams` in its manifest
(T-ADP-SYMBOLS). Every frame-loop site of the game (callbacks, signal wiring, deferred calls,
awaits, timers, tweens, clock reads, I/O) must be classified in `frame_loop_inventory`
(T-ADP-CENSUS). A game that uses engine physics runs in engine-fixed-step mode and must pass the
eligibility lint (no wall-clock reads in rules, no `PROCESS_MODE_ALWAYS`, no tree pausing, …;
T-EFS-LINT). `gstudio adapter.conformance --project <id>` runs the static checks.

## Declaring time (Step 08)

Every place the game reads or drives time must sit in one of the domains of
`architecture/TIME_DOMAINS.md`. The manifest's `clock_domains` maps sites (`file:function`,
`file:*`, a scene's `file:NodeName`) to `game`, `presentation-game`, `presentation-free`,
`wall-guard` or `wall-operational`; `time_exceptions` keeps a forbidden use (for example a debug
`Engine.time_scale`) with a reason. `gstudio time.lint --project <id>` checks them (it is part of
`adapter.conformance`); `gstudio time.lint --all` audits every game. Under Studio's clock the runner
guards `Engine.time_scale` and the physics rate (`E_CLOCK_GUARD`). The reference's coin toast
(`reference/sandbox/scripts/toast.gd`) is the worked example of a wall-guard consumer.

## What is not there yet (capability gaps, stated)

- **Adapter-stepped exact mode** (games whose time is a counter Studio steps through a seam) is specified (CLOCK_CONTRACT §1, §4–§5) and
  no game uses it: Corn, for which it was written, is stepped by the engine's own fixed step through its seam (Step 28).
- **Web speed** is bound by the browser's frame pacing (`requestAnimationFrame`): engine-fixed-step
  on the Web measured 0.65–0.75× at "1×" on this host and cannot reach 10×/20×. Effective speed is
  always reported; accelerated QA runs natively.
- The reference declares no game action commands, so T-ADP-ACTION-UI has nothing to compare on it;
  it applies to each adopted game.
