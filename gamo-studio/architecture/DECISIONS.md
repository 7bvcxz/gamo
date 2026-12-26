# GAMO Studio — Decision log and design baseline (Step 02)

The design baseline is the set of documents below, at the commit that closes Step 02. A change to
it after the freeze needs a new ADR (or a contract revision) that names what it supersedes.

| Baseline document | Role |
|---|---|
| `ARCHITECTURE.md` | overview, layering, runtime, trust, migration |
| `CLOCK_CONTRACT.md` | normative time semantics (wins over ARCHITECTURE §6 and ADR-0005) |
| `ADAPTER_CONTRACT.md` | normative adapter lifecycle, T-LOOP-EQUIV v2, project manifest, build identity |
| `adr/0001…0014` | decisions with their options and conditions |
| `contracts/*.schema.json` | draft wire/data contracts (made final in Step 04) |
| `TRACEABILITY.md`, `THREAT_MODEL.md`, `RISKS.md` | requirement → test, threats, risks |
| `ROADMAP.md` §2 | Steps 03–07 dependency graph and exit criteria |

## Decision log

| # | Decision | Where | Status at freeze | Conditions / owner step |
|---|---|---|---|---|
| D-01 | Node.js toolchain + GDScript SDK | ADR-0001 | accepted | — |
| D-02 | Attach from outside via a session copy; drive the game through its own code; seams only | ADR-0002, ADAPTER_CONTRACT | accepted with conditions | build identity (03); Web execution point and capture (05/07) |
| D-03 | Transports: TCP loopback / JS bridge to games; in-process, socket, HTTP/WS, stdio to clients; one host lease | ADR-0003 | accepted with conditions | C-12, C-13 in Step 05 |
| D-04 | One typed registry, envelope, side-effect classes, int64 strings | ADR-0004 | accepted with conditions | contract defects C-26 fixed in Step 04 |
| D-05 | Clock: integer ticks, quantum = the game's own unit, modes incl. engine-fixed-step, holds, barriers, debt re-basing | ADR-0005, CLOCK_CONTRACT | accepted with conditions | presentation mechanisms verified in Step 10 |
| D-06 | Determinism scope, canonical state, replay = checkpoint + log; physics only in engine-fixed-step | ADR-0006 | accepted with conditions | the CCD mode and the physics conditions of ADR-0006 verified on the reference (07); wasm equality measured (19) |
| D-07 | Evidence captured in-engine after `frame_post_draw`, content-addressed | ADR-0007 | accepted with conditions | Web in-engine capture spiked before Step 07 (C-12) |
| D-08 | Isolation and security (private homes incl. HOME, real-dir scan of all games, allowlists, lints) | ADR-0008, ADAPTER_CONTRACT §7 | accepted with conditions | Steps 03, 05 |
| D-09 | Game source authoritative; authoring by plans in a worktree | ADR-0009 | accepted | — |
| D-10 | Versioning, manifests, drift policy, release builds only by the game's own command | ADR-0010 | accepted with conditions | drift check (07), Studio CI (26) |
| D-11 | CLI reference front end; Editor and MCP thin | ADR-0011 | accepted | — |
| D-12 | QA independence with honest labelling | ADR-0012 | accepted | — |
| D-13 | Input levels: action / gesture / fixture | ADR-0013 | accepted | — |
| D-14 | Migration strategy | ADR-0014 | accepted | — |

## Open owner decision (C-15) — deadline: before Step 27 starts

**Question for the owner.** Release authority for *games* is today the root rules: verified changes
are pushed to `main` and GitHub Pages serves `docs/` (root `AGENTS.md`). Studio's `release` ceiling
can only cover deploy commands Studio itself invokes, and any record an agent can write can also be
forged by an agent, so it is not an authorization. When an adoption adds a seam to a game (Corn's
`Main.gd`, Step 27/28), that is a game change: under Corn's rules it needs a version bump, browser
verification and a push that deploys it — while Corn's own issues #188, #192 and #193 are still
open. Who approves that push, and may it happen before those issues close? Until the owner
answers, Studio does not push seam commits for any game; it prepares them on a branch and reports.

**What was done (written at Step 32).** The question is still open. The rule above was not kept to the letter: Corn's seam (0.1.13, `6112cc23`, Step 28) and Motorio's fixes
(1.0.46 in Step 29, 1.0.47 in Step 33) were pushed to `main` as source, with their games' own tests passed. None was deployed: `docs/` still serves Corn 0.1.12 and Motorio
1.0.45. Whether and when they are published is the owner's. On 2026-12-25 he allowed the public build of Corn, for #188, #192 and #193.

## Findings of the Step 02 challenge → resolution

| Finding | Rank | Resolution |
|---|---|---|
| C-1 holds/pauses, anchor and debt | BLOCKER | CLOCK_CONTRACT §3–§4; T-CLK-HOLD |
| C-2 batches, barriers, gesture flush, NODROP producer-check | BLOCKER | CLOCK_CONTRACT §4–§5; T-CLK-BARRIER, T-INPUT-GESTURE-AT-TICK, T-CLK-NODROP (game counter) |
| C-3 attach point | BLOCKER | CLOCK_CONTRACT §2; T-ADP-ATTACH |
| C-4 engine-fixed-step semantics; physics stepping | BLOCKER | CLOCK_CONTRACT §6; ADR-0006; T-PHY-STEP, T-EFS-LINT |
| C-5 T-LOOP-EQUIV cannot reliably fail | BLOCKER | ADAPTER_CONTRACT §4 (v2: inventory, coverage, one failing control per rule, side-effect observations, dt-game substitute) |
| C-6 no Steps 03–07 graph / exit criteria | BLOCKER | ROADMAP §2 graph and table; §10 metrics reassigned |
| C-7 spike archive incomplete; two wrong claims | BLOCKER | SPIKES.md corrections and archive section; S2c re-run with all files; challenger runs archived with hashes |
| C-8 provenance unit | HIGH | ADAPTER_CONTRACT §8; ADR-0002 condition; Step 03 |
| C-9 project manifest, cross-game writes, HOME, templates | HIGH | ADAPTER_CONTRACT §7; ADR-0008; Steps 03/05 |
| C-10 presentation mechanisms, alpha, R-04 contradiction | HIGH | CLOCK_CONTRACT §7; RISKS R-04 superseded; CAPABILITY_MATRIX §3 note; Step 10 |
| C-11 environment inputs | HIGH | CLOCK_CONTRACT §9; Step 13 |
| C-12 Web binding differences | HIGH | ADR-0003 addendum; Steps 05/07 |
| C-13 gateway topology, orphans, admission | HIGH | ADR-0003 addendum; Step 05 |
| C-14 drift only a warning | HIGH | ADAPTER_CONTRACT §6; ADR-0010 addendum; Step 07 |
| C-15 release authority vs push-to-deploy | HIGH | open owner decision above (deadline Step 27) |
| C-16 Step 03 code before the freeze | HIGH | not committed before the gate; treated as a throwaway draft and re-derived and reviewed as Step 03/04 work after the freeze |
| C-17 I/O cadence at speed | MEDIUM | CLOCK_CONTRACT §8; Steps 09/28 |
| C-18 code execution and secrets | MEDIUM | ADR-0008 addendum; Step 05 |
| C-19 untrusted text reaching agents | MEDIUM | recorded for Steps 20/25: game-originated strings are typed data; QA verdicts from structured checks only |
| C-20 storage growth | MEDIUM | recorded for Steps 05/14: budgets and manifest-rooted GC |
| C-21 stop granularity | MEDIUM | CLOCK_CONTRACT §5 (per-tick predicates); T-CLK-UNTIL |
| C-22 wall-time consumers and audio | MEDIUM | census-based lint per adoption (CLOCK_CONTRACT §6 eligibility, ADAPTER_CONTRACT §4 inventory); audio evidence plan in Step 21 |
| C-23 game-owned side channels | MEDIUM | ADAPTER_CONTRACT §7; ADR-0008 addendum |
| C-24 multi-client sessions, re-entrancy | MEDIUM | recorded for Steps 05/23: session owner, observers, serialized mutations, call-depth guard |
| C-25 scene-change state in snapshots | MEDIUM | recorded for Steps 12/13: Engine-meta handoff in snapshots; reloads as log events |
| C-26 contract defects | MEDIUM | Step 04 (int64 range, `-0`, error list, run id, environment, strict compile) |
| C-27 threat model defects | MEDIUM | THREAT_MODEL adopts REVIEW_STEP02 §3 |
| C-28 SDK class names | MEDIUM | ADAPTER_CONTRACT §5 |
| C-29 document hygiene | LOW | fixed in this revision (ADR sections, §5 rationale, registry wording) |
| C-30 session copy details | LOW | ADAPTER_CONTRACT §8 (skipped entries listed; manifest outside `res://`); Step 03 |
| C-31 runner exit leaks | LOW | ADAPTER_CONTRACT §2, T-RUN-EXIT; Step 07 |

## Findings of the re-review (fresh separate context) → resolution

| Finding | Rank | Resolution |
|---|---|---|
| N-1 attach mechanism false (PROCESS_MODE_DISABLED does not stop children, deferred calls, timers; overwrites the game's mode) | BLOCKER | CLOCK_CONTRACT §2 rewritten: attach in the runner's first `MainLoop` callback after `_ready`; never change the game's process mode; Web runner adopts `current_scene`; T-ADP-ATTACH gains one-scene-on-Web and two seeded start-up games |
| N-2 hold controls could never fail | BLOCKER | CLOCK_CONTRACT §3 (`ticks_while_held` restored, holds replayed with `frames`); ADAPTER_CONTRACT §4 observation set and per-hold controls failing through `ticks_while_held > 0`; ROADMAP Step 07 row "per rule and per hold" |
| N-3 pause gating leaks | HIGH | CLOCK_CONTRACT §6 (measured leaks stated; eligibility lint extended; runner sleeps between frames; seeded controls in T-PHY-STEP; reference decided to use engine physics, so [07]); §7 "bound automatically" removed; SPIKES drops Popcorn from the candidates |
| N-4 inventory completeness unchecked | HIGH | ADAPTER_CONTRACT §4 mechanical census over all scripts incl. autoloads; conformance fails on any unclassified site; T-ADP-CENSUS [07] |
| N-5 S2a ran two Corn instances | HIGH | SPIKES S2a corrected (claims limited, timings labelled); CLOCK §2 / ADAPTER §2 Web adoption of `current_scene` |
| N-6 debt re-basing | MEDIUM | CLOCK_CONTRACT §4 rewritten (target/due/debt defined; re-base only on resume and speed change; cumulative total; effective speed outside holds; `fail` on cumulative deficit); ADR-0005, ARCH §6.2, ADR README, TRACEABILITY U-05 aligned |
| N-7 input/hold order | MEDIUM | CLOCK_CONTRACT §3 order (apply inputs, then ask `hold()`); input-ends-hold case in T-CLK-HOLD |
| N-8 frame-scoped edge input | MEDIUM | CLOCK_CONTRACT §5 (a gesture tick ends its engine frame); T-INPUT-GESTURE-AT-TICK uses `just_pressed` |
| N-9 contradictions (ARCH §10; PACKDIFF allowed set; QA page fallback) | MEDIUM | (a) ARCH §10 rewritten per step, round-trip targets in ROADMAP 05/07b; (b) and (c) recorded for Steps 05/07b: allowed pack diff also covers the `GamoStudioRunner` entry in `global_script_class_cache.cfg` and `res://studio/` entries in `uid_cache.bin` (compared semantically); QA contexts block non-loopback requests and record the hash of the pack actually loaded |
| N-10 identity/header completeness | MEDIUM | recorded for Steps 03/04/13: SDK and runner content hash, browser name/version (Web), rendering driver and display server in the identity; session paths normalised out of `launch` argv; replay-header requirements in the Step 04 exit row |
| N-11 pre-gate work and unreviewed contract edits | MEDIUM | the contract-schema and ADR-0004 edits are part of this freeze and of the delta re-check; Step 03/04 code stays uncommitted until the gate passes and is then reviewed as Step 03/04 work |
| N-12 alpha definition; tween wording | MEDIUM | CLOCK_CONTRACT §7 |
| N-13 drift labelling | MEDIUM | ADAPTER_CONTRACT §6 (every result of a stale-adapter session); T-ADP-DRIFT in the Step 07 row |
| N-14 threat rows without owners | MEDIUM | THREAT_MODEL rows T-21…T-23 |
| N-15 SPIKES wording and archive hygiene | LOW | SPIKES corrected; READMEs with commands in every spike folder; S1's `sdk/helper.gd` archived where the runner looks for it |
| N-16 labels and statuses | LOW | `realtime-fixed` label; ADR statuses flipped at the freeze commit; D-06 conditions; TESTS.md aligned |

## Delta re-check (same fresh context) → closure corrections

Verdict of the delta re-check: **"freeze may proceed after listed non-blocking corrections"** (13 of
N-1…N-16 resolved, N-9 and N-15 partly; all seven unblocking conditions hold). Applied in the closure
commit without another review round, as the re-checker allowed:

| Item | Correction |
|---|---|
| D-1 replayed holds cut short | CLOCK_CONTRACT §3: same-tick inputs applied in `seq` order, `frames: k` runs k frames before the next input; `ticks_while_held` measured by the game's own clock over the recorded interval |
| N-9 / D-4 old pack-difference rule in ADR-0003 | ADR-0003 T-WEB-PACKDIFF text aligned with the N-9 resolution; QA contexts block non-loopback requests and record the loaded pack hash |
| N-15 citation and archive pointers | CLOCK_CONTRACT §6 cites `engine_fixed_step_probe.txt` for the `max_fps` rows; `step02/physics/README.md` names the CCD control script and its command, "200 and 1,000" |
| LOW | replay-header quantum vocabulary = manifest's; ROADMAP graph text states the physics decision; CLOCK §10.4 no longer overclaims; native runner instances the main scene in `_initialize`; THREAT T-04/T-08 superseded notes; T-ADP-SYMBOLS, T-WEB-PACKDIFF, T-WEB-CACHE placed in the Step 07/07b row |
| Not changed | the archived copy of the re-reviewer's probes contains a Godot-generated `debug.keystore` and editor caches; it stays as copied (outside the repository) so its hash list still verifies |

ADR statuses were flipped in this commit: 0001, 0009, 0011–0014 `accepted`; 0002–0008 and 0010
`accepted with conditions` (conditions in the decision log above).

## Contract corrections after the Step 03–04 reviews (2026-12-14)

The frozen contracts were tightened where a review showed they allowed a defect. These changes may
refuse values that earlier versions accepted (for example a descriptor without `media_type`); no
consumer outside Studio existed yet, so nothing depended on the looser form:

| Contract | Change | Finding |
|---|---|---|
| `envelope.schema.json` `$defs/artifact` | `id` = `sha256:<hex>`; `run` (run-id pattern) and `media_type` required; `path` relative without `..` | Step 04 M6 |
| `studio-manifest.schema.json` | semver `adapter_version`; command items closed, `id` pattern, `summary` and `examples` required, `timeout_ms`/`dry_run`/`idempotent` declared; `level` fixes the minimum `side_effect` | Step 04 H1, H4 |
| `replay-header.schema.json` `quantum` | the manifest's shape `{unit, value: {num, den}}` | Step 04 L8 |


## Step 08 decisions (2026-12-14)

| Decision | Why |
|---|---|
| An engine-fixed-step `time.advance` ends paused at its last tick; `time.resume` runs free | an advance is an exact amount of game time; before, the clock kept running after the answer, so a state read after an advance raced the clock |
| Speeds are reduced rationals ≤ 10,000/10,000 within 1/1000x–1000x; 0 is `time.pause` | exact arithmetic with no int64 overflow (CLOCK §11); a pause keeps the speed for resume |
| The manifest's `clock_domains[].where` is `file:function`, `file:*` or `file:NodeName`; new `time_exceptions` (where, rule, reason ≥ 20 chars) | the time-domain lint needs sites, not prose; exceptions must say why |
| The engine-fixed-step lint accepts a wall read or an ALWAYS node at a site declared outside game time | a wall-guard toast is legitimate; the same code in a rule is not (TIME_DOMAINS.md §5) |
| `E_CLOCK_GUARD` (exit 5) | a game changing engine time knobs makes the run not evidence; distinct from a runtime failure (ADR-0004 Addendum 3) |
| The reference slice gains one wall-guard consumer (the coin toast) | the domain separation needs something real to measure; it is outside the state hash |

## Step 07 review decisions (2026-12-14)

| Decision | Why |
|---|---|
| An engine-fixed-step session starts paused at tick 0; switching into engine-fixed-step pauses | the clock never runs on its own: where an advance stops cannot depend on request timing (review B-1) |
| A committed tick that a barrier or hold stops is undone (inverse action events while held, inputs re-queued) | Area2D signals of tick T arrive in the next iteration's physics flush, after T+1 is committed (measured); the edge must land on the tick that really runs (review H-3) |
| While the game holds, only environment inputs and declared `hold_actions` are applied | they are what can end a hold; other edges would expire in held frames |
| Realtime records late inputs (`input_late`) instead of promising exactness | the game's own driver can tick before Studio can apply anything; the contract is "never silent", not "always exact" in realtime |
| The census follows handlers, deferred targets, scene connections, inner classes and called functions | a rule anywhere reachable from a frame callback is a frame-loop site (review H-2) |
| Eligibility is decided per session and checked on every mode change; the rate is the adapter quantum | `time.set` bypassed the lint; the old rate check compared a value with itself (review H-1) |
| `session.verdict` (PASS / FAIL / NOT-MEASURED) | ADAPTER_CONTRACT §6 needed a verdict command (review M-1) |
| The session cap is per Studio home (lease), one Web browser per host | two gateways on one home passed the cap; a whole-session heavy slot blocked imports for 120 s (measured), so the browser has its own slot (review M-9) |
| The reference gains a wall-timed banner hold, visible level art, a seeded RNG and a game-time autosave | a hold only Studio enforces, frames that show the game, and the ROADMAP's frozen reference features (review H-5, M-7, L-5) |

## Step 09 decisions (2026-12-14)

| Decision | Why |
|---|---|
| Overrun policy per session: `degrade` (default) or `fail` with a debt bound counted from when the policy is set; a tripped `fail` refuses advances until reset | CLOCK §4 asked for both; counting an older deficit tripped the bound while paused and then let the advance run unbounded (found by T-SCHED-OVERLOAD) |
| A paced advance from a paused clock un-pauses the clock while it runs and pauses it again at its end | `paused: true` during a running advance was false information, and a stop during it recorded a stale `paused_at_tick` (found by the Step 09 smoke) |
| Rendered acceleration caps drawing with `draw_hz` (`RenderingServer.render_loop_enabled` per iteration); captures always draw | 20x needs more iterations than a display can draw; simulation steps and drawn frames must be told apart |
| No adapter-stepped physics; no tolerance-limited equivalence claimed | Godot 4.7 has no script-level physics step (probed); a 30 Hz run is a different simulation from a 60 Hz run |
| The reference gains a fast projectile and a thin target | "collisions/fast projectiles/no tunneling" needs a real case; time_scale 20 tunnels through it |

## Step 10 decisions (2026-12-14)

| Decision | Why |
|---|---|
| No per-consumer binding for engine-fixed-step games; the CLOCK §7 mechanisms stay for exact-mode games | measured: frame-driven consumers follow ticks by construction (pixel-identical frames at a tick at every speed) |
| Shader time is game time only through a uniform set from the tick; `TIME` is presentation-free | `TIME` moves on paused frames (the control frames differ) |
| Audio policy `auto` mutes the master bus above 1x; `play` and `mute` are explicit | no pitch-shifted claim, no voice storm; the trigger trace is the evidence |
| Captured frames carry their tick and are marked repeats when the tick did not change | frames drawn between ticks are not new evidence |

## Step 10 review decisions (2026-12-14)

- **Presentation runs with its tick** (B-1): the tree is unpaused for an iteration's idle phase exactly
  when that iteration ran a tick; the physics server's activity follows the commit of the next tick
  (so its query flush lands where it did). Inputs are still parsed with the tree unpaused before the
  gate closes (Step 07 delta N-1 holds). Rejected: stamping frames with a mixed state and refusing
  them as evidence — it would have left running captures unusable at every speed but 1x.
- **Interpolation under engine-fixed-step is not built** (H-3): CLOCK §7 amended — a drawn frame shows
  its tick, frames between ticks are repeats with a source frame, Godot physics interpolation is
  reported, and the sub-tick alpha with its original T-EVD-ALPHA moves to the first `exact`-mode
  adoption. Reason: no Studio game runs `exact` mode; an alpha with no consumer would be untested code.
- **Audio `auto` plays only at real time** (H-1, H-2, M-6): muted in step mode, `time.step`, `max` and
  every speed other than 1x; the 1x scheduler sleeps until the next due tick (≤ 20 ms) so every
  iteration runs a tick and sound is continuous; Studio keeps and restores the game's own bus mute.
  No voice cap: nothing is heard where voices could pile up (the earlier plan of a cap and dropped-
  trigger report is withdrawn).
- **The by-construction claim has checked conditions** (M-1, M-2): fixed-seed particles, no physics
  interpolation, GPU particles drawn every frame. Checked at attach and before every capture;
  reported in `time.state`, `capture.frames`, `session.verdict` and as `time.set` warnings.
- **Background jobs are part of the reference** (M-7): level 2 is loaded on a worker thread; the adapter
  reports the barrier `deferred_rule_effect` while it loads, so under Studio's clock no tick runs during
  the load and level 2 begins at the same tick at every speed. The game also skips its own tick while
  changing levels (the world waits); under the game's own driver the old scene's ticks during a load
  would be lost in the hand-off either way, so no runner check can see this rule and it is not claimed
  as tested (its mutation passes, `step10/mutations_fix10.txt`).

