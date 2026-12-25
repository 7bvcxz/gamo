# GAMO Studio — Adapter contract, project manifest and build identity (normative)

Companion to `CLOCK_CONTRACT.md`. Written for the Step 02 freeze after `REVIEW_STEP02.md`
(C-3, C-5, C-8, C-9, C-14, C-28, C-30, C-31). Test IDs name the step that creates them.

## 1. What an adapter is

A GDScript class under `gamo-studio/adapters/<game>/`, loaded by the SDK runner by absolute path
(native) or from `res://studio/` of a QA build (Web). It may call into the game; the game never
calls it. It is pinned to the game state it was verified against (§6).

## 2. Lifecycle

- `attach(scene, ctx)` at the attach point of CLOCK_CONTRACT §2 (the runner's first `MainLoop`
  callback after `_ready`; natively the runner instances the main scene in its `_initialize`, in a Web QA build it adopts
  the `current_scene` the engine created); again after every
  `SceneTree.scene_changed` (re-attach). While no scene is attached, whatever needs one waits for the next, two seconds at
  most, and then answers `E_SESSION` (Step 30, **T-WAITS-FOR-SCENE**; before, a time command was refused at once). Test **T-ADP-REATTACH**: a game-initiated scene change at 20x is
  followed by re-attach before the next tick; the new scene's own driver never advances game time
  [07; Momonium 30].
- `clock_mode(mode)` (optional, Step 28): the runner's clock mode (`realtime`, `engine-fixed-step`,
  `step`) on every change after attach; `attach`'s `ctx.mode` says it at attach. A game whose rules
  run in its own frame loop turns its clock seam on under Studio's clock and off in realtime
  (CLOCK_CONTRACT §6, Corn's `Main.studio_seam`). Without it an adapter ignores modes.
- `capabilities()` may declare `presentation_binding: "tolerance"` (with `presentation_reason`) when the game keeps
  presentation on the wall clock that no tick binds (Corn's HUD flashes and notices): the runner then reports
  `presentation.exact: false` with `adapter_tolerance` (Step 28 part 2, review F7). A game command's answer may carry
  `clock_rebase: <reason>` when the fixture moved the game's clock by design (a save loaded, a reset; with `reloading`,
  at the next re-attach): a declared re-base, CLOCK_CONTRACT §11 — and should carry `clock_rebase_to: <tick>`, the clock
  the game must be at after it (Step 28 part 3, review P9): any other clock is counted as hidden ticks and fails the verdict.
- The manifest may name the speeds verified on each runtime, `speeds_by_runtime` (Step 28 part 3, review P5):
  `time.set` answers `speed_verified` only for a speed the session's own runtime lists; `speeds` stays the capability list.
- `wall_guarded_input(e) -> String` (optional, Step 28 part 2): asked for every pointer gesture the runner delivers under
  Studio's clock; a reason means the game decides that input by wall time (TIME_DOMAINS §4), and the gesture is counted
  (`wall_guarded_inputs`) and fails the verdict.
- `tick_phase` in `capabilities()` and in the manifest (optional, Step 29): `idle` for a game whose rules run in
  `_process(delta)`; the runner's tick boundary is then after the last node's `_process` (CLOCK_CONTRACT §6). Without it, or
  `physics`, the boundary is after the physics step. `deferred` (Step 30): as `idle`, and after the frame's deferred calls too.
- `ctx["carry"]` in `attach` (Step 30, SDK 0.2.2): the SDK's helper script (`sdk/README.md`). An adapter that needs it declares
  `sdk_range: "^0.2.2"`.
- An `attach()` that ends in an error leaves `attached()` false: the runner says so (`its attach() did not take the scene …`), the
  session answers every command with it, and nothing waits (Step 30, **T-ATTACH-TOLD**; before, the session hung).
- `after_boundary` in the manifest (Step 30): the functions whose timer, tween or, under `idle`, deferred call runs after the tick's
  boundary and may, each with the reason (what it changes is a picture no rule, save or tap reads). T-TICK-PHASE refuses one that is not
  named, and a name where nothing is deferred.
- `snapshot()`/`restore()` are optional (Step 30). A game that keeps nothing declares `snapshot: {"level": "unsupported", "reason": …}`.
  A checkpoint is then refused; a replay from tick 0 plays and seeks (back in a fresh copy); a time-equivalence matrix reads
  `project("game")` at its probes in place of a checkpoint's body.
- What a checkpoint does not carry whole it has to **ask about** (Step 30 review C1, M1). An adapter that puts back only what of a screen decides a tap
  writes `carry.look(root, PICTURE)` into the checkpoint and compares it with the screen after its `restore()` (`carry.apart`): which touchable
  controls are there and where, whether each is asleep, and every plain script variable. What is not back is named and the restore is refused; what may differ is
  named in `PICTURE` with its reason, and T-NAMES-REAL holds every such name against the game's scripts. An object that cannot be made again
  without being told how (its `_init` asks for arguments) is refused when the checkpoint is **saved**, unless `make` says how.
  A screen is laid out by what it said at the time, so a control lies where an earlier moment left it: `carry.places(root)` goes into the checkpoint and
  `carry.put(root, places)` lays everything back, words included, called again behind what containers have put off until nothing moves. After it a control's
  place tells only of one that could not be laid back. The adapter looks once more in the take that follows a restore (`for_rollback`), when all of it has run
  (T-LATE-LOOK).
- A tap the game judges by the wall clock is told by `wall_guarded_input(e)` (Step 28), and such a run is no evidence. Better is a rule that counts ticks: an
  adapter that writes the noted wall time again before every tick's inputs makes the same tap the same tap at every speed, and a checkpoint can carry what is
  left of the wait (Popcorn's restart and its contests, Step 30; T-POP-SECOND-TAP).
- `draw_gate(open: bool)` (optional, Step 29): hold the game's `_draw` callbacks back while no frame can be seen, show them
  again when one will be (CLOCK_CONTRACT §12). Only for a game whose drawing writes nothing a rule, a save or a hit test
  reads: the adoption shows it (Motorio: T-MOT-DRAW-PURE). Corn's drawing creates saved entries, so Corn's adapter has none.
- `before_inputs(tick: int)` (optional, Step 29): called at the boundary, before the inputs of `tick` are delivered. A game
  that draws from the global generator (`randi()` after `randomize()`: the world's seed, an effect) has it pinned to the tick
  here, so what an input draws does not depend on what drew before it, on how many frames were painted, or on a restore.
  **Pin it again in `before_tick()`** if any `_draw` draws from it: a frame is painted between the inputs and the nodes, and what it
  took would show in the next tick (the Step 29 review: sparks, at 33 of 120 ticks).
- `snapshot()["layout"]` (optional, Step 29): `{"view": [w, h], ...}`, where the window puts the controls. It decides what a tap hits, so a
  checkpoint carries it, apart from the state because another window lays it out otherwise: restore it to the bit in a window of that
  size and by the game's own code in another. The time-equivalence lab compares it between equal windows only. What is laid out
  only now and then (a page's controls that stay where they were), and a node property no variable holds, belong in the checkpoint
  too: compare a restored session with the one that went on by a click, not only by a hash.
- `restore() -> {"ok": true, "picture": bool, "why": text}` (`picture` optional, Step 29; `why` with a false one, Step 35, told as `picture_why`): true says that what is drawn now is what was drawn at the
  checkpoint's tick, and that what eases goes on from where it was. The scene was rebuilt and none of the game's frame code has run, so
  this takes more than the state: node properties that code sets (a sprite's frame, a modulate, a zoom), an eased camera's place, whatever
  is baked now and then. Carry them beside the state (`snapshot()["picture"]`: no hash and no comparison looks at it) or derive them, and
  prove it with pixels: a rendered frame at the restored tick, one tick on and a second on, against the run that went on. The runner
  queues a redraw of everything after such a restore. The picture never costs the state: one that cannot be taken is `{"missing": why}`, which the save tells, and one that
  cannot be put back is a false `picture` with why. An error ends a GDScript function and returns nothing, so "no complaint" is not success: let the drawing answer a word at its
  end, and read the picture again before claiming it (Corn's `_put_picture_back`). Without it Studio says of every frame that it is not the run's (PRESENTATION §1).
- `snapshot()`/`restore()` for a game whose save leaves state out (Corn, Step 28 part 2): the game's own save text plus every
  other script variable of its simulation, exactly; a restore loads the save through the game's own loader in a rebuilt
  scene, then sets the rest (SNAPSHOTS.md §9).
- `hold() -> Array[String]`, `step(n) -> {executed, barrier}`, `present(dt, alpha)`:
  CLOCK_CONTRACT §3–§5, §7. `step` runs the game's **own** per-tick code path (the same statements
  its frame loop runs per tick); `present` its own per-frame path.
- `observe_events()` taps the game's event stream; it never drains a queue the game reads.
- `project(selector)`, `snapshot()`, `restore()`: Steps 11–12.
- Runner shutdown frees the scene and waits a few frames before quitting, so exit logs no leaks
  (spike S1f logged "10 resources still in use at exit" every run; review C-31). Test
  **T-RUN-EXIT**: 4 consecutive sessions exit with 0 engine errors [07].

## 3. Commands

Declared once in the manifest (`contracts/studio-manifest.schema.json`), implemented by
`commands()`; levels `action` (calls the function the player's UI handler calls), `gesture`
(InputEvents at a tick, flushed — CLOCK_CONTRACT §5), `fixture` (state injection, separately
permitted), `read`, `authoring`. A command's input closes its properties and gives a number its unit, as
any command of Studio's does; a field that must stay open says why (`x-open`). **T-ADP-COMMANDS** (Step
30, part of `adapter.conformance`): the manifest matches its contract and every command it declares can be
registered. Before it, two adapters passed conformance and had no commands: only the registry had looked. Conformance: implemented set = declared set; **T-ADP-ACTION-UI**:
each action command and its UI equivalent produce the same state [07 reference; each adoption].

## 4. Frame-loop rule inventory, census and T-LOOP-EQUIV v2 (C-5; corrected after re-review N-2, N-4)

**Census (mechanical).** A static scan over **all** of the game's shipped scripts, autoloads
included, lists with file:line every frame-loop callback (`_process`, `_physics_process`, `_input`,
`_unhandled_input`, `_unhandled_key_input`, `_gui_input`, `_notification`), every per-frame poll
reached from them, every timer, tween, `call_deferred`/`await` target and UI signal handler, and
every `Time.*`/OS clock read. (Step 00's `tools/audit/census.sh` is the starting point; Step 07
makes it a conformance tool.)

**Inventory (classification).** Every census site is classified as **rule** (changes game state per
tick or frame: input gating under a modal, event dispatch with consequences), **hold**
(CLOCK_CONTRACT §3), **presentation**, **wall guard** (confirm/double-tap guards), **environment**
(focus, visibility, resize, locale — CLOCK_CONTRACT §9) or **I/O** (autosave). **Conformance fails if
any census site is unclassified**, so a rule cannot be left out of the inventory unnoticed; whether a
classification is *right* is what the review of each adoption checks. Test **T-ADP-CENSUS** [07]: a
rule planted in the reference outside the inventory fails conformance.

The adapter calls into the game only through symbols listed in the manifest (`seams`), and
conformance lists the symbols the adapter actually calls (REVIEW_STEP02 §3 row 16; re-review N-14).

**T-LOOP-EQUIV v2:**
1. **Reference run** in `realtime` mode (the game's own driver) of a scenario that exercises every
   inventoried rule and hold (coverage checked against the inventory). Studio records the tick at
   which each input was applied, each hold interval with its length in rendered frames, and the side
   effects.
2. **Replays** of the same inputs at the recorded ticks in `exact` (or `engine-fixed-step`) mode at
   1x, 10x and 20x; recorded holds are replayed as hold/environment inputs with their `frames`
   (CLOCK_CONTRACT §3), so they are real intervals.
3. **Observation set**: the game's own clock, the canonical state hash, `ticks_while_held` (must be 0
   in every held interval), and the declared side-effect counters (events dispatched per consumer,
   saves and bytes written, HUD/UI refreshes).
4. Pass = equal observations at equal ticks and `ticks_while_held = 0`. **One seeded-bypass control
   per inventoried rule and per hold**, each skipping exactly that rule or ignoring that hold; every
   control must fail (a hold control fails through `ticks_while_held > 0`). The first version of this
   test had one control, and the challenger showed it matched the real driver on all 300 ticks of a
   scenario that never opened the panel.
5. Games whose rules integrate a variable frame time (Motorio, Windup, the incremental POCs) have no
   exact realtime reference. Their reference run is **`realtime-fixed`**: the game's own driver
   under `--fixed-fps <rate>`, unpaced, so the frame time is the quantum; the manifest states the
   remaining gap (production play uses variable frame times this reference does not reproduce). If
   even that is not possible, bypass detection is declared `unsupported` in the manifest; the test
   never silently does not apply.

Tests: **T-LOOP-EQUIV** [07] on the reference, which carries at least three frame-loop rules (a modal
input gate, a hold, a dispatch-dependent side effect), each with its failing control; on Corn
[27/28], controls for modal-zero-move, portrait hold and dispatch starvation.

### 4.1 Census scope (Step 07 review H-2)

The census lists, by `file:function` (inner classes as `file:Class.function`): every engine callback
(`_process`, `_physics_process`, `_input`…, `_draw`, `_integrate_forces`), every function named as a
signal target (`connect(f)`, `connect(f.bind(…))`, `Callable(self, "f")`), every deferred-call target,
every handler named by a scene's `[connection … method="f"]`, every function reached by calls from
any of these (a per-tick helper), and the sites inside them. The inventory classifies each.
Each declared hold reason must be named by an inventory site of class `hold` or `environment`
(`hold_reasons`), and each reason a site names must be declared. `T-ADP-SYMBOLS` follows aliases of
`game` and reports node paths (`get_node("p")` → `node:p`); a member of a declared seam object is
covered by that seam (the seam names an object the adapter may read). Also followed (Step 07 delta):
`connect("signal", f)`, `Callable(other, "f")`, `call("f")`, `tween_callback(f)`. **Stated limit:** the
census is function-granular — a lambda rule written inside an already-inventoried function inherits
that function's class, so a later change inside a classified function is caught only by drift
(`conformance: stale`) and the adoption review, not by the census.

## 5. Naming inside QA builds (C-28)

A Web QA build puts the SDK and adapter into the game's own global class namespace. The SDK
declares exactly one `class_name`, `GamoStudioRunner`; nothing else in the SDK or adapters
declares a `class_name`. Conformance check before export: the game declares no
`GamoStudioRunner` and no file under `res://studio/` (**T-ADP-NAMES**) [07].

## 6. Drift (C-14)

The manifest pins three things that conformance saw live together: the game (`verified_source_tree_sha256`, and its
commit), the adapter (`verified_adapter_sha256`: the script, and the manifest without its `verified_` fields) and the SDK
(`verified_sdk_sha256`). At session start the launcher compares all three. If one differs, the session still starts, but the answer to
every command that names it, or that starts such a session on its way (a replay, a restore, a play run, a capture of ticks), carries a warning,
`conformance: stale`, which says what is another; the session's own view has it as `drift` (`game`, `adapter`, `sdk`), and `session.verdict` is
`NOT-MEASURED`, until the conformance suite is run again and recorded (`adapter.conform`). The gateway says it in one place, for every command
(`gateway.mjs` `invoke`), so no feature can forget to; the command line, an agent's answer and the editor's status line show it. Until Step 32 only the game was compared: an adapter
that reported wrong points stayed `verified` with the verdict `PASS` (final audit, H2).

What stands on no session of its own says it too. A gate (`qa.run`), a scenario's run and a matrix on a stale adapter are
judged as they are, for a changed game is what they are run on, and their reports carry `conformance` and `drift` besides the warning; a gate's and a matrix's
`release_eligible` is `false`, and the gate says why (`not_eligible`). `release.verify` takes none of them (**T-DRIFT-ADAPTER**, **T-DRIFT-LIVE**, **T-QA-STANDS-ON**).

**Conforming again is no other build.** What `adapter.conform` writes (`verified_*`) is left out of the manifest's hash that a session's identity, a checkpoint and a
recording carry (`adapter_manifest_sha256`), so they outlive it. Another adapter script is another build: a checkpoint names it since Step 32
(`adapter_script_sha256`) and is refused in a session of another, as with another manifest, game, engine or SDK version. Other files of the SDK under the same
version are told with the restore (`sdk_sha256`) and not refused: the state is compared there, and what follows is the runner's (**T-SAME-ADAPTER**). Test **T-ADP-DRIFT**: one changed line in an adopted
reference game makes a verdict command return `NOT-MEASURED` until conformance re-runs [07]. The
verdict command is `session.verdict` (PASS / FAIL / NOT-MEASURED with reasons; Step 07 review M-1).

## 7. Project manifest (C-9)

`workspace.inventory` produces, per discovered project, the facts the launcher needs; adopted
games may add to them in `adapters/<game>/studio.json`:
`id`, `path`, `kind`, `config/name`, `use_custom_user_dir` + `custom_user_dir_name` → the real
user-dir path(s), export presets with their exclude filters, the deploy command
(`./deploy-web.sh <game>` or the game's wrapper), environment knobs the game reads
(`QC_NO_SAVE`, `QC_FIXTURE`, `QC_LOCALE`, `MOMONIUM_E2E`…; a fixture session takes only names that the game or its adapter reads, and
never a home, a path, a library, a display or a name of Studio's: T-KNOB-RESERVED, T-KNOB-SESSION; the launcher never sets fixture knobs
unless the session is a fixture session — C-23), and Engine-meta keys used across scene changes
(`momonium_handoff`…). After every session the launcher scans **every** discovered game's real user
dirs (not only the session game's) and reports changes as `isolation suspect`, failing the session
only for its own game's dirs (others may belong to another session on this shared host). The child
process gets a private `HOME` as well as private `XDG_*`; export templates are provided by an
explicit, read-only path (a copy or a bind), not by a writable symlink into the real data home.
Tests **T-ISO-CROSS** (a seeded write into another game's real dir is reported), **T-ISO-HOME**
(a seeded write via `$HOME` lands in the private home), **T-ISO-TPL** (templates cannot be modified
through the private home) [03, 05].

**A touch device** (Step 34, `session.start --device touch`; `src/core/device.mjs`). The game is told of a touchscreen before its first line, an autoload's static variable included: on the Web by
Chromium's emulation of a phone (touchscreen, mobile page, pixel ratio, a phone's user agent), natively by the engine
(`DisplayServer.is_touchscreen_available()`; `OS.has_feature("mobile")` stays false: it is no phone). Studio gives its touches to the engine, on the Web too: the page's own handling of a
finger (its listeners, `touch-action`, the mouse a browser makes after a touch) is not in the way and not tested; who wants that mouse sends it. A finger pressed again without having been
lifted, or lifted without having been pressed, is delivered as asked, counted (`impossible_inputs`), and the verdict fails. A mouse that Studio sends there is a mouse and no
finger besides. The device is in the identity, the recording and the checkpoint. An adapter whose game has a pad lists it as entities (Motorio: `pad:stick`,
`pad:z`, …), and names the inputs the game decides by the wall clock (`wall_guarded_input`): browsers send a mouse after a touch, and games sort it out by
milliseconds. What only a real phone shows (its bars, a thumb's drift, its speed) is not seen in either.

**What lies outside the scene** (Step 31): a checkpoint carries the main scene. An autoload, a `static var` of a script that ships and a
variable of a script that extends `Resource` (its `.tres` comes back as the file has it) are not in it, and a game that keeps its purse there would
be restored without it while the checkpoint says `exact`. So each one is answered
for in `persistence.outside`: where it is (`in`: the script, or `autoload`), its `names`, `how` (`constant`, `cache`, `picture`, `setting`,
`scene` for a Resource that is made in play, or `carried` by the adapter) and `why`. `adapter.conformance` finds them by itself (**T-ADP-OUTSIDE**): one that nobody answers for fails, and so
does an answer for one that is not there. `carried` has to be done: the adapter names the node, or the script and the variable (`.name` or `"name"`). `scene` has to be true: a
script makes the thing with `.new()`, and no scene and no `.tres` has it. The rest of an answer it cannot judge: `how` is a reader's word. And it is an answer about checkpoints; whether
the player's own save has the thing is another question, which the game's own test has to ask.

**Data** (Step 36, CONTENT.md §2a, §4a, §4b): `content` names the data files with their schema, the game's own loader that judges a change (`check`) and the scripts
whose numbers can be read (`code`). `adapter.conformance` misses what is not there, by name (**T-ADP-DATA**).

`adapter.conform` also starts the game twice and gives neither session anything: the two have to be in one state (**live: two sessions that are given
nothing are the same game**), or a recording made here cannot be played back.

## 8. Build identity (C-8)

A session's identity is the tuple:
- **source**: a named commit materialised with `git archive` (or `git worktree add --detach`), plus
  an explicit dirty patch if the caller asks for uncommitted changes — never a live worktree;
- **source-tree hash**: SHA-256 over sorted `sha256  path` lines of the copied files;
- **import cache policy**: `reimport` (default; the copy imports from scratch) or `cache-hashed`
  (the cache is copied and hashed as part of identity);
- **engine**: Godot version string and SHA-256 of the binary; for Web also the export-template file
  hashes;
- **SDK version**, **adapter manifest hash**;
- **launch**: argv and the allowlisted environment; **display**: viewport size, stretch mode,
  locale, OS feature set;
- for Web: the QA pack SHA-256 and the page shell used.
Files modified while the copy is being made abort the copy. Skipped entries (symlinks, unreadable
files) are listed, not silent. The source manifest is written next to the copy, outside its
`res://`. Tests **T-PROV-002** (two copies of one commit from different worktrees have equal
identity; a touched cache, a different binary, a fixture knob or a portrait viewport each changes
it; a file changed during the copy aborts it) [03, 05].
