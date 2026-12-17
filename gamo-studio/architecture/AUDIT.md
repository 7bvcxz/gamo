# GAMO Studio — Repository Audit (Step 00)

Issue: [#196](https://github.com/7bvcxz/gamo/issues/196) · Audited commit: `427335f8` (2026-12-14) ·
Korean summary: `SUMMARY_KO.md`

This document is the synthesis. The evidence (file:line, issue numbers, quotes) is in the six
appendices under `audit/`; measured results are in `BASELINES.md` and `baseline-data/`.
Nothing in any game, in `docs/`, or in the deployment was changed by this step.

## 1. Method, and what kind of claim each statement is

| Kind | Meaning | Where |
|---|---|---|
| **Measured** | Run in this step on the audited commit, in an isolated `user://`, result files kept | `BASELINES.md`, `baseline-data/` |
| **Read** | Taken from source/docs/issues, not executed. The five code appendices cite `path:line`; the history appendix cites issue numbers and grep-able phrases of `AGENTS.md` | `audit/*.md` |
| **Inferred** | Reasoning from code, marked `INFERRED` in the appendices; a hypothesis until a later step runs it | `audit/*.md` |
| **Historical** | A result reported earlier by the game's own issue or log, not re-run here | labelled as such in `BASELINES.md` |
| **Not measured** | Named explicitly with the reason | `BASELINES.md` §4 |

How it was done:

1. Six read-only audits, one per subject, each by a separate agent context with a fixed section
   list (identity, architecture, clocks, physics, RNG, input, observability, saves, assets, tests,
   build, performance, defects, adoption). They ran no game code.
2. Four Studio-owned measurement tools (`tools/audit/`), run on a **detached worktree** with
   `XDG_DATA_HOME`/`XDG_CONFIG_HOME` redirected: `baseline.sh` (import, editor load, each
   project's own headless suite, error and leak counts, a check of the real user dirs),
   `export_baseline.sh` (Web export from source, twice), `census.sh` (API call-site counts),
   `web_smoke.mjs` (the Web builds committed in `docs/`, served locally, off-machine requests
   aborted), and two selftests that show the baseline and the smoke verdicts fail on
   deliberately broken inputs.
3. Ten load-bearing claims from the appendices were re-checked by hand against the source
   (§10). All ten held.
4. A review by a separate agent context (§11). It sampled 346 appendix claims: 282 confirmed,
   46 wrong, 8 with a drifted citation, 10 unverifiable. The appendices were corrected (each has
   an Errata section) and this file was re-issued after the review and after all measurements.

Model disclosure: the session and its sub-agents ran on Claude Fable 5.2. No other model was
used; reasoning effort was the session default, not a verified "xhigh" setting.

## 2. Inventory

Eleven Godot projects (ten top-level, one nested) and two document-only folders. `gd` counts are
shipped code / tests+tools (files, then lines), from `baseline-data/census.tsv`.

| Project | Name, version | gd files | gd lines | Lifecycle | Web build in `docs/` | CI |
|---|---|---|---|---|---|---|
| `quadrillion-corn/` | Quadrillion Corn 0.1.12 | 26 / 59 | 10,024 / 8,052 | active; 3 partial issues open | runner shape | none |
| `motorio/` | Motorio 1.0.45 | 23 / 185 | 23,666 / 31,058 | active (last work 2026-09) | runner shape | none |
| `momonium/` | Momonium 0.85.0 | 121 / 229 | 24,794 / 26,126 | frozen since 2026-11-03 | runner shape + own splash | yes |
| `momonium/experiments/` | Momonium Fun Lab 0.101.0 | 42 / 43 | 9,392 / 4,245 | experiment; decision memo unapproved | own page (`docs/momonium-experiments/`) | yes (same workflow) |
| `popcorn-glory/` | Popcorn Glory 0.48.1 | 51 / 51 | 18,297 / 13,367 | active; waits on owner decisions | Godot's own page, no runner | yes (+ weekly) |
| `windup/` | Windup 0.12.1 | 17 / 25 | 3,476 / 2,289 | waits on owner decisions | runner shape + variants page | yes |
| `bubble-wrap-empire/` | Bubble Wrap Empire 0.5.0 | 3 / 3 | 1,219 / 247 | POC ("Iterate", no human verdict) | runner shape | none |
| `snowball-relay/` | Snowball Relay 0.5.0 | 3 / 3 | 1,135 / 201 | POC (same) | runner shape | none |
| `gunslinger/` | Gunslinger 0.1.0 | 1 / 7 | 343 / 437 | finished POC, idle since 2026-08-08 | runner shape | none |
| `looproom/` | Looproom 0.1.0 | 2 / 10 | 1,014 / 1,411 | finished POC, idle since 2026-08-09 | runner shape | none |
| `nowhere/` | Nowhere (no version) | 2 / 0 | 104 / 0 | first prototype (2026-07-16) | runner shape | none |
| `incre-poc/` | documents only | — | — | report + empty scorecard | — | — |
| `motorio-twoshot/` | documents only | — | — | superseded design stub | — | — |

Other top-level folders: `web/` (Next.js site, static export), `docs/` (GitHub Pages output:
site + game builds + shared `engine/`), `deploy/` (nginx self-hosting), `server/` (Decisions API),
`.github/workflows/` (three per-game workflows). Detail: `audit/small-games-and-infrastructure.md`
Part B.

No editor tooling exists anywhere in the repository: no `@tool` script, no `EditorPlugin` or
`EditorScript`, no `addons/` folder (grep at `427335f8`). "Editor/debug interfaces" therefore
means in-game debug surfaces only; those are in each appendix §7.

Seven worktrees share this repository's object store on the machine: the primary checkout
(`gamo`, whose local `main` is 214 commits behind `origin/main`), `gamo-popcorn`, `gamo-windup`,
`gamo-incre`, `gamo-qc`, and the two this step created: `gamo-studio-wt` (branch `studio-work`)
and `gamo-studio-baseline` (detached at `427335f8`, used only for measurements; removed on
2026-12-17, recreated with `git worktree add --detach <path> 427335f8`). The other sessions' worktrees may hold uncommitted work; their branches are
not ahead of `origin/main`. This audit covers `origin/main` only.

## 3. The findings that shape the design

Each finding names its evidence. "→" is the consequence Step 01 has to honour.

### F1. No game uses engine physics, animation players, particles or shader time; engine timers and tweens are rare

Measured call-site counts in shipped code, all eleven projects (`baseline-data/census.tsv`):
`CharacterBody2D/RigidBody2D/StaticBody2D` **0**, `Area2D` **0**, `move_and_slide/collide` **0**,
`AnimationPlayer/AnimatedSprite2D` **0**, particle nodes **0**, shader `TIME` **0**,
`_physics_process` **1** (Motorio's player body), `Timer` node **1**, `create_timer` **2**,
`create_tween` **26** (22 of them in the Fun Lab, 4 in Momonium HUD), lines mentioning
`Engine.time_scale` **5** (all Motorio; two of them are writes).

The zeros also hold for `CollisionShape2D`, `PhysicsServer2D`, `RayCast2D` and `.tres` resources
(the census patterns were widened after review; the reviewer's own broader greps agree). The
non-zero rows are the exception that matters for Step 10: 29 engine timer/tween call sites, all
presentation, in three projects.

→ Collision, movement, animation and effects are hand-written per game and advanced by explicit
calls. A Studio clock can own stepping by calling those entry points; it does not have to fight
Godot's physics server, and "Godot physics determinism" is a question for the reference project
and future games, not for the existing ones. The Step 09 physics work must be proven on the
Studio reference, because no existing game can exercise it.

### F2. Seven different clock designs; one fixed integer tick

| Design | Games | Evidence |
|---|---|---|
| Fixed integer tick (30 Hz), wall-usec accumulator, **cap 8 ticks/frame, the rest dropped and counted** | quadrillion-corn | `quadrillion-corn/scripts/Main.gd:123-142`, `Defs.gd:24-28` |
| Integer-millisecond discrete-event scheduler (heap by `(at, seq)`), driven by a float remainder × `time_scale` | momonium | `momonium/src/sim/simulation.gd:113-132`, `momonium/src/app/main.gd:1051` |
| Integer milliseconds, rules moved only by `advance(ms)`, factory flow in fixed 50 ms steps; driver substitutes wall time on a hitch, 1 s cap | popcorn-glory | `popcorn-glory/app/main.gd:358-369`, `app/active_clock.gd:19-34` |
| Float seconds; one `advance()` moves rules, pictures and scheduled audio; sub-steps ≤ 0.25 s; rules integrate with whatever `dt` they get and no test asserts step-size invariance | windup | `windup/src/app/main.gd:252-294` |
| Variable frame delta straight into `sim.tick(delta)`; player body in `_physics_process`; timers that discard overflow; debug `Engine.time_scale` 1/4/10 shipped to players | motorio | `motorio/scripts/Main.gd:1533,4417-4419`, `PlayerActor.gd:247`, `Defs.gd:1426` |
| Frame delta clamped to 0.1 s and sliced into 0.05 s steps over a pure `Sim` | bubble-wrap-empire, snowball-relay | `audit/small-games-and-infrastructure.md` A1–A2 |
| Frame delta, unclamped; gunslinger also judges reactions on wall-clock ms; Fun Lab uses float seconds with variable sub-steps | looproom, nowhere, gunslinger, momonium/experiments | same, A4–A6; `audit/momonium.md` §15 |

→ The universal clock cannot be "the engine's delta, scaled". It has to be an integer tick count
owned by Studio, with each adapter declaring its **quantum** (Corn: one 1/30 s step; Windup and
Motorio: one fixed `dt`, proposed 1/60 s; Momonium and Popcorn: a fixed number of integer ms) and
its **driver seam** (one call site per game). "Faster" must mean *more quanta per rendered frame*,
never a larger quantum. The reason is read from code: Windup's and Motorio's rules integrate with
the `dt` they are handed, and Motorio's cycle timers discard overflow. The *size* of the effect is
**INFERRED** in the appendices, not run: about a fifth of held turns lost in Windup at 0.25 s
steps, slower splitters and coarser collision in Motorio at 0.167 s. For Popcorn the appendix
raises a possible reordering inside chunks longer than 50 ms as an open question; the game's own
invariance tests at 3–1000 ms pass, which is evidence against it. Step 19 measures all three.

### F3. `Engine.time_scale` is wrong everywhere it could be tried

- Corn's sim reads `Time.get_ticks_usec()` (read). So `time_scale` would speed presentation and
  not the simulation (INFERRED; never run).
- Motorio's debug speed *is* `time_scale`, at the shipped values 1, 4 and 10 (read). At 10x and
  60 fps a step is 0.167 s. 20x is not a shipped speed; if it were added the same way, a sprint
  along a belt could cross a two-cell machine (INFERRED arithmetic on verified constants,
  `audit/motorio.md` §4).
- Bubble/Snowball clamp delta to 0.1 s (read), so `time_scale` 10/20 would be capped (INFERRED).
- Godot itself caps `_process(delta)` near 0.133 s per frame (measured by Popcorn, history H-021).

→ Step 08's acceptance line "no claim that `Engine.time_scale` alone works" is supported by the
code of four games and by one measured case (H-021); the per-game consequences above are
inferences that Step 08 turns into tests. Studio asserts `Engine.time_scale == 1.0` in QA sessions.

### F4. Corn's driver, as written, cannot reach 20x and silently loses ticks at 10x

`MAX_TICKS_PER_FRAME = 8`; whole ticks left after the loop go to `dropped_ticks`. The ceiling is
8 × fps ticks/s: 16x at 60 fps, 8x at 30 fps, and roughly 2–6x on the software-GL QA host
(INFERRED from committed frame p95). Two existing tests assert cap-and-drop, so the production
1x behaviour must stay and Studio needs a second, exact strategy behind the same seam. The rules
themselves are integer-tick throughout, have no RNG, and a committed headless run did 216,000
late-game ticks in 50.1 s (144x; historical, `quadrillion-corn/evidence/step18/stress18.json`).

→ For Corn the Studio work is concentrated in `Main.gd` (clock seam, command queue, transport) and
in separating the presentation clock; not in the rules. `audit/quadrillion-corn.md` §3, §14.3.

### F5. Presentation follows two opposite policies, and both are deliberate

- **Views on wall/frame time** while the rules run on game time: Momonium (rigs, tweens, HUD,
  audio gaps, ocean uniform), Popcorn (13 view `_process` sites, audio gaps on wall ms), Corn
  (camera, FX lifetimes, gait classifier, HUD flashes, audio cooldowns), Motorio's layers.
- **Views on the game clock**: Windup (pictures and music advance with `advance()`; "a paused
  game is a still picture" is tested), Motorio's messages, cutscenes and day/night.

At many ticks per frame the appendices predict specific degradations (all **INFERRED** from
code; no game has been run that way): Corn's gait classifier would draw the player idle while
moving and its camera would lag by hundreds of pixels; Momonium's 30 s day would strobe; music
scheduled on game time (Windup) would retrigger every frame.

→ Step 10 cannot impose one policy. The time-domain model needs a presentation clock that an
adapter binds either to game time or to wall time per consumer, plus the rule the history already
teaches: **visual evidence is taken in slow/step mode with frame IDs, never from a fast run.**
A short list of consumers must stay on wall time whatever the speed: confirmation guards (Corn's
450 ms reset guard), synthetic-mouse guards, storage-settle waits, notice reading time.

### F6. Every game already has an acceleration or stepping seam — none exact through the frame loop

| Game | Seam today | Exact? |
|---|---|---|
| momonium | `dev_advance_ms(int)`, `advance_ms` (tests, bots, bench) | yes for rules; frame driver uses an unsaved float remainder |
| popcorn-glory | `dev_advance(ms)` via `clock.add_ms`, used by 23 of 50 browser specs | yes for rules in a fixed quantum |
| windup | `dev_advance(seconds)`; most integration tests call `advance()` with processing off (`test_boot.gd` runs the real scene) | deterministic per step size only |
| motorio | `tools/agent/body.gd` steps `_physics_process` + `_process` with a fixed `dt` | expected exact at a pinned `dt` (INFERRED; no test proves it) |
| quadrillion-corn | headless `Sim.step()` loops (unit tests, `stress18.gd`) | yes headless; not through `Main` |
| bubble / snowball | headless `sim.step(dt)` bot | yes headless |

→ The adapter contract can be small: *disable the game's own driver, call its step N times, flush
events*. The repository already contains the pattern five times.

### F7. Commands exist as choke points in three games and as key handlers in two

- Momonium: `sim.execute({type,…}) → {ok, reason}`, 23 types; but sale, reset, demo switch and
  several of 27 `dev_*` calls mutate outside it, and two commands are issued by UI open/close.
- Popcorn: `rules.execute(cmd)` behind `PopApp.on_command`, which stamps, logs and flushes.
- Windup: `press/release/restart/…`; results must be synthesised.
- Corn: the `Sim` calls return a result (`buy`, `buy_tool`, `equip`, `unequip`, `learn`, `forget`
  → bool; `respec` → int), but the `Main._on_*` handlers the HUD uses return void and discard it
  (`quadrillion-corn/scripts/Main.gd:220-257`), so an acknowledgement has to be taken at the `Sim`
  call, not at the handler. The fixture bridge is a web-only, level-triggered JSON string without
  acknowledgement or tick address.
- Motorio: 56 raw `KEY_*` branch lines in `Main.gd`; `tools/agent/body.gd` is a verdict-returning
  action harness that mixes legal paths with three direct state writes.

Browser bridges: Momonium, Popcorn and Windup share one shape (`window.<game>.call(name, json) →
json`, reads always on, `dev_*` gated). Corn (`window.__qc` + a `?qa=fixture` command string),
Bubble and Snowball (`window.__bubble` / `window.__snow`) publish a JSON state string instead.
Motorio has none.

→ The registry is new work (none of the bridges has schemas, IDs, acknowledgement, permission
tiers or a tick address), but its vocabulary can be harvested per game, and a web transport
can wrap the three call-shaped bridges before those games are edited. **Legal input vs fixture** must be a
property of each command, because every existing harness mixes them.

### F8. A save is a checkpoint, not a snapshot — in every game that has one

| Game | Save | Lossy for exact resume because |
|---|---|---|
| quadrillion-corn | JSON schema 12, atomic, `.bak/.tmp/.legacy.bak`, migrations 1–12 | cooldowns and in-flight swing dropped, positions rounded to mm, `swings` unsaved |
| motorio | `ConfigFile` schema 13, 31 slots, direct write (no temp + rename) | ore regenerated from seed, three RNG states unsaved, cat/machine transients, Main's state machine |
| momonium | schema 3, checksum envelope, `.tmp/.bak`, localStorage mirror | world only; no presentation state; float text round-trip unverified |
| popcorn-glory | localStorage / prefixed files, checksum | factory and stand only; drops an in-flight hold; A/B/C have no save |
| windup | `user://windup_save_c.json` | restore normalises state |
| the five small games | none | — |

→ Step 12's snapshot is an adapter capability separate from the player's save, with its own
"snapshot → restore → N ticks equals the straight run" test. Save compatibility stays a
game-owned gate that Studio runs on isolated copies.

### F9. Storage isolation is by convention, and the conventions fail

- Motorio: `clear_save()` deletes all 31 slots of the real `user://`; 100 of 163 test files call
  it, and the game calls it on game over (`audit/motorio.md` §8).
- Windup: the headless suite deletes and rewrites the real `user://windup_save_c.json`.
- Corn: `QC_NO_SAVE` does not cover the settings file; `test_audio` deletes the real one.
- History: H-013, H-014, H-015 are this class.

Measured in this step: `baseline.sh` ran the ten suites twice with `XDG_DATA_HOME`,
`XDG_CONFIG_HOME` and `XDG_CACHE_HOME` redirected; they passed, and afterwards no file under the
real Godot folders or Corn's custom user dir (`~/.local/share/quadrillion-corn/`) had been
modified during the run. The tool of those runs listed files only and so could not have seen a
deletion; the reviewer's own search of the same folders for files and directories modified in
both run windows found none, which covers the suites that delete saves. (The tool now includes
directories and has a negative control.) The contrast is also on disk: the Corn gate run earlier
the same day without the redirect left engine logs in that real folder (`BASELINES.md` §2). So
on native Linux the redirect contained the writes and deletions of all eleven projects in these
runs. Reads, the browser, and other platforms are not covered.

→ Isolation must be enforced by the launcher (Step 03/05), not remembered by each suite: a
private data home per run natively, a fresh browser context on a private port on the Web.

### F10. Test infrastructure: one framework copied four times, two more styles, four Playwright conventions

- The same `tests/framework/runner.gd` + `test.sh` + `check.sh` exists in Momonium, the Fun Lab,
  Popcorn and Windup. Motorio, Corn and the small games use one `extends SceneTree` script per
  file. Corn's `tests/run.sh` has a strict judge with must-fail self-test fixtures.
- Browser tests: Playwright Test specs (Momonium 83, Popcorn 50, Windup), plain node scripts
  (Corn: 33 `.mjs` files, 18 browser runs in its gate; Bubble; Snowball), none committed for
  Motorio.
- Playwright is resolved four ways: per-game `npm ci` (Momonium, Popcorn); a `node_modules`
  symlink into Momonium's install (Fun Lab, Windup: `momonium/experiments/tools/e2e.sh:9-11`,
  `windup/tools/e2e.sh:12-15`); `PLAYWRIGHT_DIR` defaulting to an **absolute path inside another
  worktree** (Corn, Bubble, Snowball: `quadrillion-corn/tests/e2e/lib.mjs:7`); and `NODE_PATH`
  for one-off tools.
- CI exists for Momonium, Popcorn and Windup only; a push touching only `gamo-studio/**` triggers
  none of them (path filters), but does trigger a Pages build and a Vercel build.

→ Reusable as they are: the runner/judge idea (engine error = failure, must-fail fixtures), the
two-phase `check.sh`, Corn's consecutive-frame recorder, the audio output tap, `dev_render_info`,
blind-play harnesses. Step 03 pins one Playwright for Studio and removes the cross-worktree
default from Studio's own tools (it does not edit the games' libs).

### F11. Some games defend their own isolation by test; that constrains a *uniform* SDK attachment

What each project's own tests forbid in shipped source, and what its packaging excludes:

| Project | Autoloads | Reaching outside the game (`../`) / other games' names | Network classes | Evidence |
|---|---|---|---|---|
| popcorn-glory | **forbidden** | **forbidden** | **forbidden** | `popcorn-glory/tests/unit/test_isolation.gd:8-11,54-56` |
| momonium | **forbidden** | not tested | not tested | `momonium/tests/unit/test_architecture.gd:29-32` |
| windup | allowed | **forbidden** (in `res://src`) | allowed | `windup/tests/unit/test_project.gd:32-39` |
| Fun Lab | allowed | not tested | **forbidden** (and storage words) | `momonium/experiments/tests/unit/test_isolation.gd:8-10` |
| quadrillion-corn | allowed — **already ships one** (`Audio`) | not tested | not tested | `quadrillion-corn/project.godot:25-27` |
| motorio and the five small projects | allowed | not tested | not tested | no such test |

Independently of those tests: every export preset except `nowhere`'s excludes `tests/*`, and
six of the eleven also exclude `tools/*`; the three CI workflows (covering Momonium, the Fun Lab,
Popcorn and Windup) check out a sparse `<game>/` + `.github/`, so one of those four that
referenced a file under `gamo-studio/` would fail its own CI. The other seven projects have no CI.

→ What follows from the evidence is narrower than "an SDK cannot be an autoload": *one attach
mechanism used identically by every game cannot require an autoload (Popcorn and Momonium forbid
it) or an out-of-tree include (Popcorn and Windup forbid it; the CI of four projects cannot see
it).* Per game an
autoload is permitted in nine of eleven projects and the first pilot already has one. The
choice — vendored copy in an export-excluded folder, per-game autoload where allowed,
bridge-only where a bridge exists, or a mix declared in the game's manifest — is **open for
Step 01**, which is required to compare "addon/vendor generation vs direct shared code" (#197).

### F12. Deployment has invariants Studio can break by accident

- A top-level folder with `project.godot` is a game to both `deploy-web.sh` (depth 1) and the
  site build's keep list (depth 1, plus depth 2 under a game). `gamo-studio/` without that file is
  invisible to both; Godot projects at depth 3 below it are invisible in every case (verified by
  importing `keptDirs` against a scratch tree, `audit/small-games-and-infrastructure.md` B4.3).
- Anything written to `docs/gamo-studio/` would be deleted by the next site build.
- No-argument `./deploy-web.sh` exports all ten games, including two whose published shape it
  does not produce; an unknown name prints the success line ("✅ 배포 완료: (없음)") having built
  nothing, and then exits 1 because the last loop returns non-zero (`deploy-web.sh:197-199`; read
  and replayed by the reviewer, not run): success text with a failure status; `sed` rewrites do
  not fail on no match; pack retention is by mtime.
- `gunslinger/.godot` (9 files) and `looproom/.godot` (17) are tracked: any import dirties the tree
  (measured: `baseline-data/tree_writes.txt`).

→ Nineteen checkable invariants are listed in the infrastructure appendix (B11). Step 03 turns
the discovery ones into a test; Step 26 wraps, and does not replace, the per-game deploy commands.

### F13. Documentation drifts, and the root rules describe a Motorio that no longer exists

In the root `AGENTS.md`, the Motorio bullets on collision-layer block traits (lines 54–57), the
smelter (61) and the fishing crews and research lab (79–80) describe mechanics that are not in
`motorio/scripts` (no physics bodies, no `research`, no smelter). The same section also holds
current rules (Zone table, room, village), so it cannot be dismissed as a whole. Corn, Momonium, Popcorn and Windup each
have smaller drift (appendices §13). The defect history shows written lessons being repeated
(`pkill -f` four times, the public-pack deletion after the lesson was written).

→ Studio's rules have to be enforced by commands, gates and lints. A document is not a control.
Studio must also read behaviour from code and tests, not from prose.

### F14. The host is shared and often saturated

Swap was 93% used during the audit (7.6 of 8.2 GB). Load was 1–2 during the headless suites and
rose during the browser smoke (`baseline-data/web_smoke.json` records it); the Corn gate earlier
the same day started at load 8.7, and the history records load 37 with full swap (H-029).

→ Every verdict carries its environment (load, memory, renderer); results are PASS / FAIL /
NOT-MEASURED(reason); the first attempt is never overwritten (history C.3 #7).

## 4. Representative failures the history already paid for

Seventy cases with dates, numbers and sources are catalogued in `audit/defect-history.md`. The
ones the issue asked for by name:

| Asked for | Case(s) | One line |
|---|---|---|
| Visual direction / chest-anchor drift | H-001, H-002 | Corn's mirrored sprite drawn 64 px off with all unit tests green; Momonium's pivot "verified" by the function that produced it, 56 px teleport |
| Real ten-frame QA | H-007, H-010, H-011 | Screenshot labelled with a frame it did not show; uninterpolated 30 Hz motion invisible to state tests; animation state chosen from ticks instead of rendered travel, measured by a harness that accepts only strictly consecutive frame IDs |
| Save races | H-015, H-016, H-017 | Hidden-tab checkpoint overwrote the corrupt-save fixture; IndexedDB loses a save made ~1 s before reload; one tap erased a 44-machine factory for 22 steps |
| Speed / clock inconsistency | H-021, H-022, H-023, H-025 | Godot's 0.133 s delta cap; max-of-two-clocks ran 1.04x; `int()` vs `round()` 1 ms; event-count ceiling silently shrank offline credit |
| Flaky test timing | H-029, H-031, H-032, H-033 | Load 37 failed 7 specs that passed alone; "skip under load" hid a real FPS regression; a "load" flake was real starvation |
| Art ingestion | H-034, H-035, H-039 | Transparent reference → unusable chroma; RGBA sheets with alpha 238–251 everywhere; 214 candidates → 11 adopted icons |
| GPU / memory | H-041, H-042, H-043, H-046 | Antialiased lines ×4–6 render objects; GL ids never reused on Web (20 MB/min); 27 MB of audio per press outside the JS heap; host memory incidents |
| Deployment | H-047, H-048, H-050, H-051 | Pages cache and API rate limit; hand-kept keep list deleted the shared engine; public pack deleted by retention; shipped game unreachable from the bare URL for 31 steps |

What the history requires of Studio, ranked, is in `LESSONS.md`.

## 5. Reuse classification

`common` = belongs in Studio, written once · `adapter` = thin per-game mapping · `game` = stays in
the game · `defer` = not now, with the reason. Sources are the §14 tables of each appendix.

| Capability | Class | Basis already in the repository |
|---|---|---|
| Integer-tick clock contract, pause reasons, step/advance, effective-rate report | common | `SimClock`/`Scheduler` (Momonium), `PopClock`, `GameClock` (reasons), Corn's tick counter |
| Per-game driver seam and quantum | adapter | one call site each (F2, F6) |
| Typed command registry, envelope `{ok, reason}`, tick-stamped acknowledgement | common | `sim.execute`/`SimResult`, `rules.execute`, `body.gd` verdict vocabulary |
| Command vocabulary and legal/fixture tagging | adapter | 23 Momonium types; Popcorn `on_command`; Corn handlers; Motorio harness verbs |
| Web transport wrapping existing bridges; native transport | common (transport) + adapter (binding) | three call-shaped `window.<game>` bridges, three state-string publishers |
| State projection transport, canonical hash algorithm | common | `sim.snapshot()`, `state()`, `Debug.block()`; replace 32-bit / coarse hashes |
| What is in the state, exclusion lists | adapter | per-game field lists |
| Snapshot container, RNG state capture, restore test | common + adapter serializer | `save_state/from_save`, `to_save/from_save` as starting points |
| Player-save schema, migration, slots, reset flows | game | each game's store |
| Replay recorder (tick-indexed commands + checkpoints), first-divergence report | common | no recorder exists anywhere |
| Consecutive-frame capture with frame IDs, hold/step | common | Corn `visual_lib.mjs` core; Momonium `dev_hold_momo` |
| Anchor / direction pixel measurement definitions | game | Corn chest-pocket, Momonium two-feet root (history D-8) |
| Audio output tap, render-info and heap telemetry | common | `audio_tap.mjs`, `onset.mjs`, `dev_render_info`, CDP heap sampling |
| Headless runner + strict judge + must-fail fixtures | common | `runner.gd`, Corn `run.sh --selftest` |
| Seed sweeps, scenario fixtures | common runner + adapter definitions | Motorio seed-sweep lesson, Corn fixtures, Momonium `DemoWorld` |
| Legal-play bots | game (protocol common) | `AutoPlayer`, `EconomyBot`, Motorio `mind.gd`, POC bots |
| Blind-play harness | common harness + game prompts | `momonium/tools/blind_playtest`, `popcorn-glory/tools/blind`, `windup/tools/blind` |
| Release gate around per-game deploy commands | common | wrappers' guards (infrastructure B3); `momonium/tools/verify_pages.sh`, `verify_release.sh`, `check_release.py`; Corn `tests/e2e/deploy_check.mjs`; `windup/tools/verify.sh` |
| Asset ingestion gate, provenance manifests | common format + adapter | Corn `check_gridpack.gd`, per-sprite provenance JSON |
| Transactional editing of balance data | **defer** until a data-file decision per game | Corn and Motorio keep balance as GDScript `const`; Momonium/Popcorn/Windup use JSON |
| Moving existing views wholesale to a presentation clock | **defer** | large, breaks tested behaviour (Windup), low QA value (F5) |
| In-hand tool sprites, grips, camera shake, per-tool SFX for Corn | **defer** to the Corn issues | content of #192/#193, not Studio |
| Touch-level (pixel) replay | **defer**, tolerance-only | layout, zoom and wall-gap dependent |
| Offline progress, store, Android device lab | **defer** | off, empty, or one shared phone |

## 6. Quadrillion Corn: the three open issues, rechecked

All three are still open at `427335f8`. Their own latest reports are quoted in
`audit/quadrillion-corn.md` §13. Assessed per gap:

| Gap | Blocks Studio's clock/command/snapshot adapter (Steps 27–28)? |
|---|---|
| #188 fence, gate, farmer directions, tools, ground art not replaced | No. Independent art |
| #188 popcorn working frame can cover the player | No, but any pinned visual baseline will contain it |
| #188 / #192 no formal 10-frame verification of robots, popcorn, tool tiers, talent builds; anchor re-check pending | **Yes for the claim "baseline visuals match"**: there is no certified baseline for those interactions to match against |
| #192 off-screen robot count, p95, memory not formally measured | **Relevant to Step 28**: no accepted late-game performance baseline to judge 10x/20x cost against |
| #192 balance, camera shake, per-tool SFX, golden VFX review | No; but each changes `Defs`, events or adds a time consumer when done, invalidating pinned replays — a sequencing risk |
| #193 handheld/large tool world sprites, grip/direction annotation, robots repack | No for clock/commands; blocks asset/animation *authoring* for in-hand tools (they are procedural code, no data) |
| No handset, no human evaluation | No |

Defects found by reading the code and not yet executed (to be verified and fixed under Corn's own
issues, not inherited as passed): in-place reset keeps `swings`, `_full_notice`, `proc_cd` and
other session counters; migration notes are lost on a real load; off-area robot drops accumulate
in the view; `state_hash()` is coarse and may be order-sensitive across a multi-area load; the
`save.mjs` "Parse JSON failed" error most likely comes from `SaveStore.gd:526`
(`audit/quadrillion-corn.md` §13.4–13.5).

## 7. What the evidence says not to build

1. **No ECS or shared gameplay base class.** Seven clock designs and five state-ownership shapes
   make a common gameplay engine unnecessary, and #196 forbids forcing games into one. Two games
   (Popcorn, Windup) would also reject an out-of-tree dependency by test (F11).
2. **No `Engine.time_scale` acceleration** (F3).
3. **No single presentation policy** (F5) and no wholesale move of views to a presentation clock.
4. **No attach mechanism that needs an out-of-tree include, and none that needs an autoload in
   every game** (F11). Whether a given game's adapter may be an autoload is Step 01's decision.
5. **No replacement of `deploy-web.sh` or the per-game wrappers**; gate around them (F12).
6. **No generic "legal move" enumerator**; legality stays the game's knowledge, exposed per
   command (F7).
7. **No pixel-driven input at accelerated speed for human-timed mechanics** (Popcorn's hold: one
   60 fps frame at 20x is 333 game ms against a 450 ms window).
8. **No automatic quality score that approves replacing established art**, and no forced common
   normalisation of sprites (history D-1, D-3).
9. **No new speculative abstraction before the reference vertical slice proves it** (Step 07).

## 8. Reproducible audit procedure

```bash
G=<repo root>; A=<artifact dir outside the repo>; D="$G/gamo-studio/architecture/baseline-data"
git -C "$G" worktree add --detach "$A/checkout" 427335f8
"$G/gamo-studio/tools/audit/baseline.sh"        "$A/checkout" "$A/baseline"      # ~26 min, sequential
"$G/gamo-studio/tools/audit/export_baseline.sh" "$A/checkout" "$A/export"        # ~1 min
"$G/gamo-studio/tools/audit/census.sh"          "$A/checkout" > "$A/census.tsv"  # seconds
export PLAYWRIGHT_DIR=<dir with node_modules/playwright>
node "$G/gamo-studio/tools/audit/web_smoke.mjs" "$A/checkout/docs" "$A/web_smoke"            # ~1 min
"$G/gamo-studio/tools/audit/web_smoke_selftest.sh" "$A/checkout/docs" "$A/web_smoke_selftest"
"$G/gamo-studio/tools/audit/baseline_selftest.sh"  "$A/checkout" "$A/baseline_selftest"
diff <(cut -f1-3 "$A/baseline/summary.tsv") <(cut -f1-3 "$D/summary.tsv")   # project, step, exit code
diff <(cut -f1-3,5,8,11 "$A/export/export.tsv") <(cut -f1-3,5,8,11 "$D/export.tsv")
diff "$A/census.tsv" "$D/census.tsv"
```

Each tool exits non-zero on failure, including for a mistyped project name (the census has no
verdict; its check is the `diff`). What they cannot see is listed in `tools/audit/README.md`.
The headless baseline was run twice in this step with the same verdicts; the census was re-run
by the reviewer in both passes with an empty diff; the smoke command as written here was run
and gives 11/11.

The read-only audits can be repeated from the section list in §1. The five code appendices cite
`path:line` at `427335f8`; the history appendix cites issue numbers and phrases to grep in
`AGENTS.md`. A sampled check by the reviewer found 13% of 346 rows wrong before correction, so
an appendix line is a pointer to verify, not a fact to quote unchecked.

## 9. Questions handed to Step 01

1. Quantum per game: is 1/60 s right for Motorio and Windup (matches their tests and the engine
   default), and which integer-ms quantum for Momonium and Popcorn (Popcorn's flow step is 50 ms;
   Momonium's events are 1 ms-addressed)?
2. SDK attachment (F11): vendored generated copy, per-game autoload where the game allows one,
   bridge-only, or a declared mix? Where does in-game code live so that the export pack is
   unchanged, given that only part of the games export repeatably (`BASELINES.md` §3b)?
3. Transport: stdio/loopback for native headless, and a Web transport that wraps
   `window.<game>.call` — one protocol, two bindings?
4. Presentation clock binding (F5): per consumer, per adapter — what is the minimum each pilot
   needs for evidence runs?
5. Canonical state: sorted-key serialisation of an adapter-declared field list, SHA-256, with
   per-subsystem sub-hashes for divergence localisation; float policy (exact per platform,
   tolerance across native ↔ wasm until measured).
6. Which reference-project mechanics are needed so that Steps 08–14 can be proven without any
   existing game (movement + collision, cooldown, RNG event, animation, sound event, save)?

## 10. Spot-checks made by the author of this synthesis

Re-read at `427335f8` and confirmed: Corn `Defs.gd:24-28` and `Main.gd:133-142` (30 Hz, cap 8,
drop); Motorio `Main.gd:4417-4419`, `Defs.gd:1426`, `PlayerActor.gd:247`, `Main.gd:1533`; Momonium
`main.gd:1051`, `simulation.gd:113-119`; Popcorn `app/main.gd:362-369`, `active_clock.gd:19,30`;
Windup `main.gd:252-260`; `web/scripts/kept-dirs.mjs:12-19`; `deploy-web.sh:22-24`; Popcorn
`test_isolation.gd:8-11,54-56`; Motorio `clear_save()` in 100 of 163 test files (`grep -l`);
`git ls-files gunslinger/.godot` = 9, `looproom/.godot` = 17.

## 11. Review

`REVIEW_STEP00.md` holds the reviewer's report, unedited, preceded by a table of how each
finding was resolved. The reviewer was a separate agent context on the same model
(Claude Fable 5.2), launched and briefed by the author session with the issue text and the
artifacts, not the author's reasoning. That is a separate context, not an organisationally
independent party. Its first verdict was "meets acceptance after the listed corrections, not
today" (2 blocker, 12 major, 12 minor findings); its second, after the corrections, "met, with
non-blocking residuals" (1 major and 13 minor new findings, addressed in Part A2 of that file
and not re-reviewed a third time).

## 12. Known gaps of this audit

- Claims marked INFERRED in the appendices are unexecuted; the ones this synthesis relies on are
  labelled where they are used (F2, F3, F5, F6).
- Not measured in this step: every game's browser suite at this commit; any native run with a
  renderer; memory or frame-time per game; native ↔ Web result equality (`BASELINES.md` §4).
- Android export presets exist for Momonium and Popcorn and were not examined (`RISKS.md` R-33).
- Hard-coded local ports in existing suites are inventoried only partly (`RISKS.md` R-31).
- Repository settings (public, `main` unprotected, no Actions secrets, no LFS) and host rules
  outside the repository are recorded as risks R-30 and R-32, not audited in depth.
