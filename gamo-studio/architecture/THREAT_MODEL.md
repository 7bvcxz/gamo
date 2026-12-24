# GAMO Studio — Threat and failure analysis (Step 02 input)

Author's analysis of the threats #198 names, plus those the spikes exposed. The independent
challenge (`REVIEW_STEP02.md`) attacks this list; it is not evidence that the list is complete.
Each row: what can go wrong, how it would show, the design control, the test that proves the
control, and the step that owns it. Severity: H (corrupts data, hides a defect or breaks a game),
M (wrong result that a gate would likely catch), L (inconvenience).

| # | Threat / failure | How it would show | Control in the design | Test | Owner | Sev |
|---|---|---|---|---|---|---|
| T-01 | **Cross-game save corruption** — a session writes another game's or the player's save | lost progress; a game loads someone else's state | private `XDG_*` per session; Corn's custom user dir covered; post-run check of the real dirs incl. directories (deletions); browser: fresh context + OS-assigned port so no origin is reused | T-ISO-REALDIR (selftest proves it fails on a deletion), T-ISO-ORIGIN | 03, 05 | H |
| T-02 | **CLI arbitrary execution** — an argument reaches a shell | command injection | no shell strings: every spawn uses an argv array; game commands are registry ids validated by schema; SDK and adapters are linted against `OS.execute`/`create_process`/`shell_open` (game code itself is unsandboxed GDScript — stated, not solved; Step 02 C-18) | T-SEC-ARGV (static check: no `exec`/`shell:true`), T-SEC-INJECT (args with `;`, `$()`, quotes are inert) | 05 | H |
| T-03 | **Path traversal / symlink escape** | a command reads or writes outside the session or game folder | paths resolved with `realpath` against an allowlist of roots; `..` and absolute paths outside roots refused; artifact ids are hashes, not paths | T-SEC-PATH (traversal, symlink to `/etc`, to another game) | 05 | H |
| T-04 | **Stale config / stale build** — a session runs a build or adapter older than the source | results attributed to the wrong code | run manifest stamps game commit + dirty flag, export pack hash, SDK/adapter/registry versions; adapter manifest pins the game commit it was verified on; mismatch → warning or refusal by policy | T-WS-STAMP, T-ADP-PIN | 03, 07 | M |
| T-05 | **Clock drift** — game time and wall time disagree silently | wrong cooldowns in feel tests; wrong effective speed | game time only from ticks; wall only for guards/metrics; effective speed computed from executed ticks over wall, not from requested speed | T-CLK-EFF, T-CLK-DOMAIN | 08 | M |
| T-06 | **Dropped ticks** | progression faster/slower than input; replay mismatch | exact mode never discards due ticks; debt carried and reported; overrun policy explicit; realtime mode (game's own driver, may drop) is labelled and never used for equivalence | T-CLK-NODROP (forced overload, spike S2b reproduced as a test), T-CLK-OVERRUN | 09 | H |
| T-07 | **Time-dependent callbacks** outside the tick (timers, tweens, `create_timer`, `_process` of views, wall reads) change game state | state depends on frame rate or speed | per-adapter clock-domain inventory (Step 00 census lists every call site); state hash excludes declared presentation fields; equivalence suite runs the same input at 1/10/20x and two frame paces | T-TL-MATRIX, T-TL-PACE | 10, 19 | H |
| T-08 | **High-speed physics** — tunnelling or different contacts at speed | collisions missed at 20x only | quantum never enlarged; physics stepped at its fixed `dt` (`--fixed-fps` or adapter); spike S2c: identical digests across frame paces | T-PHY-PACE (reference project), T-TL-MATRIX | 09 | H |
| T-09 | **Render sampling** — frames at high speed skip animation phases or show interpolation artefacts that are taken as defects (or hide real ones) | false visual pass/fail | visual evidence only in step or 1x mode with frame IDs; fast-run frames labelled non-authoritative; phase checks use logical animation state at a tick, not pixels from a fast run | T-EVD-CONSEC, T-EVD-PHASE | 10, 14 | M |
| T-10 | **Concurrency** — two clients mutate one session, or two sessions share a resource | lost updates; interleaved inputs | per-session serialized mutation queue; revision CAS on authoring; sessions isolated by process, data home, port; heavy-job admission | T-GW-SERIAL, T-GW-ISO | 05 | M |
| T-11 | **Replay divergence** — a replay differs without the tool saying where | unreproducible defect | command log records `(tick, seq)` and fixture class; snapshot includes RNG state and pending work; per-subsystem hashes give the first divergent tick; build/platform/quantum in the header; replays across platforms labelled tolerance | T-RPL-EQUAL, T-RPL-DIVERGE | 13 | H |
| T-12 | **False QA** — a gate passes when the product is wrong | regressions shipped | every gate has a must-fail control; tri-state verdicts; engine errors and leak deltas fail; independent reviewer for step closure; evidence hashed and retrievable | T-*-SELFTEST, review files | 20, 21 | H |
| T-13 | **Mobile export** — Studio changes break the Web/Android builds players get | broken public game | Studio never edits release presets or release packs; QA builds come from session copies; release gate checks the pack contains no Studio path; where Studio changed nothing in the game, the pack equals the export from the same checkout without Studio (BASELINES §3b rule); where an adoption added a seam, the check is behavioural (Step 02 C-27) | T-PACK-NOSDK, T-PACK-UNCHANGED | 26 | H |
| T-14 | **Shared code version skew** — SDK changes break an adopted game's adapter | sessions fail or, worse, silently mis-step | semver SDK + protocol; adapter declares SDK range and pinned game commit; conformance suite per adapter runs on every SDK change for every adopted game | T-ADP-CONF-<game> | 07, 27–30 | M |
| T-15 | **Foreign main loop changes game behaviour** — the game assumes the default `SceneTree`, being the main scene, or an engine-driven `_process` | different behaviour under Studio than in play | realtime mode leaves the game's own driver on; adoption runs the game's own regression suite under the runner and compares; Momonium's scene reloads verified under the runner | T-ADP-REALTIME-<game> | 07, 27–30 | M |
| T-16 | **Environment leakage into tools** — the session's isolation variables reach Node/Playwright (seen in spike S2a) | browser cannot launch, or uses the wrong cache | the launcher builds the game's environment explicitly and never mutates its own | T-RT-ENV | 05 | L |
| T-17 | **Host exhaustion** — parallel browsers/exports exhaust memory; the host has lost its network this way before | everything fails; other sessions harmed | one heavy job at a time by default; memory check before heavy jobs; bounded artifact size | T-GW-ADMIT | 05 | M |
| T-18 | **Fixture leak** — fixture state injection reaches an ordinary or release run | earned-play metrics contaminated; cheats shipped | fixture commands only under a `fixture` ceiling; runs that used one are labelled; release gate scans packs for SDK paths | T-SCN-PROVENANCE, T-PACK-NOSDK | 18, 26 | H |
| T-19 | **Public exposure of control** | remote control of a dev machine | loopback listeners only, tokens, socket mode 0600, origin checks; a test binds-and-scans | T-SEC-LISTEN | 05 | H |
| T-20 | **Evidence tampering or loss** | a report cites a frame that is not what was captured | content-addressed write-once artifacts; hash verified on every read; manifests per run | T-ART-IMMUT | 05, 14 | M |

## Adopted from the Step 02 challenge

`REVIEW_STEP02.md` §3 (the challenger's independent threat and failure table, rows 1–26) is adopted
as part of this threat model. Where a row there names a gap in a row here, the resolution is in
`DECISIONS.md` (finding → resolution) and the normative contracts (`CLOCK_CONTRACT.md`,
`ADAPTER_CONTRACT.md`).

## Rows added after the re-review (N-14)

| # | Threat / failure | Control | Test | Owner | Sev |
|---|---|---|---|---|---|
| T-21 | **Path TOCTOU** — a path checked by the allowlist is swapped for a symlink before it is opened | open with no-follow and compare device/inode of the opened file with the checked one | T-SEC-PATH (race case) | 05 | H |
| T-22 | **Adapter reaches private game internals that change** | adapters call only seam symbols listed in the manifest; conformance lists the symbols actually called; drift policy (ADAPTER_CONTRACT §6) | T-ADP-SYMBOLS, T-ADP-DRIFT | 07 | M |
| T-23 | **Export cost per session** — a QA export per session (Web) exhausts time or disk | QA builds cached by build identity; budget per run | T-WEB-CACHE | 07b | L |
| T-24 | **A caller's own environment** — a fixture session's knobs name another home, another program or a library (final audit H1: the reference ran on the real user folder, and a stranger's `godot` in the engine's place) | names of the system, the engine and Studio are refused, and every name that neither the game nor its adapter reads; the private homes and the path come last in the child's environment | T-KNOB-RESERVED, T-KNOB-SESSION | 32 | H |
| T-25 | **A call without its record** — a privileged call goes on when its grant cannot be written | recorded first at all three doors, or refused | T-MCP-GRANT | 32 | M |

Row T-08 (high-speed physics) is superseded by CLOCK_CONTRACT §6: Godot physics is stepped only in
engine-fixed-step mode, never by an adapter; its test is T-PHY-STEP. Row T-04 (stale build) is
superseded by ADAPTER_CONTRACT §6 and §8: every result of a session on a stale adapter carries
`conformance: stale`, and build identity is the §8 tuple.

## Test ids as implemented (Steps 03–07)

| Id in the table | Implemented by |
|---|---|
| T-ISO-REALDIR | `tests/integration/workspace.test.mjs` (real-folder watch), `tests/unit/workspace.test.mjs` (`NEGATIVE (F-H2)`), `tools/acceptance/clean_checkout.sh` |
| T-SEC-ARGV, T-SEC-INJECT | `tests/unit/security.test.mjs` (no shell strings; argv arrays only) |
| T-SEC-PATH | `tests/unit/core.test.mjs` (`resolveWithin`, F-M3), gateway `rendered session … path escapes refused`, `artifact.get serves only artifacts/…` |
| T-SEC-LISTEN | gateway `the daemon: owner-only socket, no non-loopback listener …` |
| T-GW-SERIAL | gateway `malformed and stalled input …` (serialized, revisioned, bounded mutations) |
| T-GW-ISO | gateway `independent sessions …` |
| T-RT-ENV | gateway `denied fixture access and the child environment allowlist` |
| T-GW-ADMIT | gateway `heavy-job admission is host-wide …`, unit protocol (memory floor) |
| T-ART-IMMUT | unit review04 `M6/L5` (write-once, read-only), gateway (tampered artifact refused) |
| T-CLK-NODROP, T-CLK-HOLD, T-PHY-STEP | `tests/integration/slice.test.mjs` |
| T-ADP-DRIFT (T-04) | `tests/integration/slice.test.mjs` (private repository: conform → verified/PASS, one changed line → stale/NOT-MEASURED via `session.verdict`) |
| session token and Web bridge (T-19, Step 07 review M-4) | slice `T-ADP-ATTACH` (`token_held: false`), web `M-4, M-9` (no token in the page, no global binding, frozen entry point, a forged answer ignored). Residual, stated: game code is unsandboxed GDScript (T-02) and can reach the runner object; Studio's guarantees concern page scripts and later reads, not a hostile game. Known residuals (Step 07 delta L-D1): an autoload's `_init` runs before the runner and can read the token from the environment (it is single-use after the hello); game code or a page script can call the runner's request entry point and change its mode behind the gateway — `session.verdict` reads the runner's own mode and reports the disagreement |
| T-CLK-EFF, T-CLK-DOMAIN (T-05) | `tests/integration/clock.test.mjs` (T-CLK-RATE: effective speed from executed ticks over wall; T-CLK-DOMAIN, T-CLK-SYSTIME, T-CLK-TIMESCALE, T-CLK-GUARD), `tests/unit/clock08.test.mjs` (T-CLK-LINT) |
