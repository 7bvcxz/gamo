# GAMO Studio — Requirement → Component → Test

Every requirement the owner stated (the request that opened the program, and the global contract
in #196) and the acceptance criteria of each step map to the component that satisfies it and the
test that will prove it. Test IDs are reserved here and created by the owning step; a requirement
without a test is a gap and is listed in §3. Status column: `planned` → `implemented` →
`verified` (with the run that verified it).

## 1. Owner requirements

| ID | Requirement (owner's words, condensed) | Component | Test(s) | Step | Status |
|---|---|---|---|---|---|
| U-01 | Command First: every feature, operation and detailed configuration is accessible through commands | `registry`, every `features/*` registers commands; adapters register game commands incl. game settings | T-REG-COV (every front-end action and every Studio feature maps to a command), T-REG-SCHEMA, T-CFG-COV-<game> (every setting the game's own settings UI offers has a game command; Step 27+) | 04, 06, all | planned |
| U-02 | Every command provides discoverable schemas, structured results and retrievable artifacts | `registry` definitions, envelope, `core/artifacts` | T-REG-SCHEMA (examples validate), T-ENV-001 (every result is an envelope), T-ART-001 (artifact hash on retrieve) | 04, 05 | planned |
| U-03 | CLI, Web Editor and MCP use the same authoritative command architecture | `gateway` composition root; `cli`, `editor`, `mcp` thin | T-PARITY-CLI-EDITOR, T-PARITY-CLI-MCP (same command → same envelope and state hash) | 06, 23, 25 | planned |
| U-04 | Time-dependent systems support accelerated execution incl. 10x and 20x | clock (ADR-0005), SDK scheduler, adapters | T-CLK-RATE (exact tick counts at 1/10/20x), T-CLK-EFF (effective speed measured), T-TL-MATRIX | 08, 09, 19, 28, 29 | planned |
| U-05 | Accelerated QA never silently discards ticks or bypasses gameplay rules | scheduler (no tick ID skipped; wall-pacing debt re-based only at holds/pauses/speed changes and reported); adapter runs the game's own per-tick code; action-level input through the player's handlers | T-CLK-NODROP (game's own counter and event stamps agree with the scheduler; fault-injected skip must fail), T-CLK-HOLD (`ticks_while_held = 0`), T-CLK-OVERRUN, T-LOOP-EQUIV v2 (one failing control per inventoried rule and hold), T-ADP-CENSUS, T-SCN-PROVENANCE | 07, 09, 18 | planned |
| U-06 | Deterministic input replay | `replay`, command log, adapters' `step` | T-RPL-EQUAL (record/replay equal hash at 1/10/20 and headless), T-RPL-DIVERGE (altered input → first divergence tick) | 13 | planned |
| U-07 | Snapshots | `snapshot`, adapter `snapshot/restore` | T-SNP-CONT (snapshot → restore → N ticks = straight run), T-SNP-CORRUPT (refuse truncated/mismatched) | 12 | planned |
| U-08 | State inspection | `state`, adapter `project` | T-STA-001 (input changes inspectable state), T-STA-LIMIT (bounded queries), T-STA-OFF (no cost when disabled) | 11 | planned |
| U-09 | Frame-level analysis | `evidence` | T-EVD-CONSEC (≥10 consecutive frame IDs), T-EVD-GAP (gap detected), T-EVD-PIXEL (independent landmark check) | 14, 16 | planned |
| U-10 | Reproducible defect reports | `qa` defect records with build/run/seed/tick/input/replay/frames | T-QA-DEFECT (seeded bug → defect record → replay reproduces) | 21 | planned |
| U-11 | Independent AI development and QA roles | `agents`, ADR-0012 | T-AG-INDEP (broken change caught by a separate context; self-approval refused) | 20 | planned |
| U-12 | Preserve game independence | ADR-0002 (attach from outside), ADR-0010 | T-IND-NOIMPORT (no game file references `gamo-studio/`), T-IND-CI (each game's `check.sh` in a sparse checkout) | 03, 26, 27–30 | planned |
| U-13 | Preserve existing gameplay behaviour | realtime mode untouched; games' own suites as regression gates | T-REG-GAME-<game> (game's own suites + browser gate, isolated, before/after) | 27–30 | planned |
| U-14 | Preserve save compatibility | saves never touched; old-save loads in isolated copies | T-SAVE-OLD-<game> | 12, 27–30 | planned |
| U-15 | Preserve standalone exports | release builds only from the game's own command; pack unchanged | T-PACK-UNCHANGED-<game> (export before/after adoption; rule from BASELINES §3b), T-PACK-NOSDK | 26, 27–30 | planned |
| U-16 | All existing and future games adopt the validated architecture | adapters + template | T-ADOPT-<game> status table; T-TPL-001 (generated game passes the full flow) | 27–31 | planned |
| U-17 | "Use the highest engineering standards"; "Use actual runtime execution, browser testing, visual evidence, deterministic comparisons, and independent QA. Never fabricate success." (owner's execution instructions 6 and closing paragraph) | negative controls, tri-state verdicts, separate-context review | T-*-SELFTEST for every gate; review files per step | all | practised from Step 00 |

## 2. Global contract (#196) and per-step acceptance

| ID | Clause | Component | Test(s) | Step |
|---|---|---|---|---|
| C-01 | Explicit game/presentation/wall time domains | ADR-0005, SDK clock, adapter declarations | T-CLK-DOMAIN (each consumer bound as declared; wall guards unaffected by speed) | 08, 10 |
| C-02 | Exact-tick, no silent loss in QA | scheduler | T-CLK-NODROP | 09 |
| C-03 | 1x/10x/20x equivalence with measured effective speed | timelab | T-TL-MATRIX, T-TL-FAULTY (deliberate timer/RNG fault fails) | 19 |
| C-04 | Capability-based adapters; honest unsupported | manifests, registry `requires` | T-CAP-UNSUP (unsupported command → `E_UNSUPPORTED`, not a fake result) | 04, 07 |
| C-05 | Immutable evidence and independent QA | artifact store, ADR-0012 | T-ART-IMMUT (artifacts write-once; hash verified on read) | 05, 14, 20 |
| C-06 | Scoped writes, isolated saves; no external deploy/spend/credentials | ADR-0008 | T-ISO-REALDIR (real user dirs unchanged), T-SEC-PATH (traversal refused), T-SEC-LISTEN (loopback only) | 03, 05 |
| C-07 | Reversible decisions without routine approval, logged as ADR/draft | `architecture/adr/` | review of each step | all |
| C-08 | Honour `[질문]`, irreversible actions, safety blockers | process | review | all |
| C-09 | Test-first, real runtime/browser evidence, negative tests | every step | per step | all |
| C-10 | Review before closing; self-review never called independent | ADR-0012 | review files | all |
| A-01 | Step 01: every user requirement mapped to component/test; no dependency cycle; no game forced into a generic gameplay engine; unresolved choices and mitigations documented | architecture | this file §1–§2; T-ARCH-IMPORTS (import-graph test of ARCHITECTURE §3.1, Step 04); T-ARCH-NOBASE (no adapter extends or instantiates a Studio gameplay class — the SDK exposes none; Step 07); ARCHITECTURE §13; RISKS | 01 |
| C-11 | Source provenance: every run and replay names its game commit, dirty flag, source-tree hash (and pack hash for Web) | launcher, run manifest, replay header | T-PROV-001 (Step 05: manifest fields present and recomputable from the session copy) | 03, 05 |
| C-12 | Studio drives the game through its own per-tick/per-frame code; bypass is detectable | adapter contract (ARCHITECTURE §4.3) | T-LOOP-EQUIV (+ seeded-bypass control), T-ADP-REATTACH (scene change), T-ADP-ACTION-UI (action command ≡ UI path) | 07, 27–30 |
| C-13 | Presentation correct at speed | SDK presentation clock, adapters | T-PRES-PHASE (logical presentation state at a tick equals 1x) | 10, 28 |
| A-02 | Step 02: traceable resolution of blocking findings; unambiguous clock/command semantics; reproducible risk spikes; implementation dependency graph and exit criteria | design freeze | REVIEW_STEP02 (challenge + re-review), DECISIONS.md, CLOCK_CONTRACT, ADAPTER_CONTRACT, SPIKES archive reproduced by a separate context, ROADMAP §2 | 02 |
| C-14 | Clock semantics (Step 02 freeze) | CLOCK_CONTRACT | T-ADP-ATTACH, T-CLK-HOLD, T-CLK-RATE, T-CLK-NODROP (game counter), T-CLK-BARRIER, T-INPUT-GESTURE-AT-TICK, T-CLK-UNTIL, T-PHY-STEP, T-EFS-LINT, T-PRES-PHASE, T-EVD-ALPHA, T-IO-CADENCE, T-RPL-ENV | 07, 09, 10, 13 |
| C-15 | Adapter contract (Step 02 freeze) | ADAPTER_CONTRACT | T-ADP-REATTACH, T-RUN-EXIT, T-ADP-ACTION-UI, T-LOOP-EQUIV v2 (one failing control per inventoried rule), T-ADP-NAMES, T-ADP-DRIFT | 07, 27–30 |
| C-16 | Workspace isolation and provenance (Step 02 freeze) | ADAPTER_CONTRACT §7–8 | T-PROV-002, T-ISO-CROSS, T-ISO-HOME, T-ISO-TPL | 03, 05 |
| C-17 | Gateway robustness and Web binding (Step 02 freeze) | ADR-0003 addendum | T-GW-ORPHAN, T-WEB-EXEC, T-WEB-PACKDIFF, T-WEB-CAPTURE | 05, 07 |
| A-03 | Step 03: one-command setup and doctor; deterministic inventory; reference builds independently; legacy discovery unaffected; no real save touched | `workspace` | T-WS-DOCTOR, T-WS-INVENTORY, T-WS-DISCOVERY (keptDirs and deploy loop unchanged), T-ISO-REALDIR | 03 |
| A-04 | Step 04: discovery; clear failures for invalid/unsupported/unauthorized; large-int round trip; version mismatch | `registry` | T-REG-SCHEMA, T-REG-INT64, T-REG-VERSION, T-REG-PERM | 04 |
| A-05 | Step 05: real round trip; independent sessions; interrupted jobs; malformed commands; denied fixture/public access; artifact integrity; no orphans | `gateway`, `runtime` | T-GW-RT, T-GW-ISO, T-GW-CANCEL, T-GW-MALFORMED, T-GW-DENY, T-ART-001, T-GW-ORPHAN | 05 |
| A-06 | Step 06: agent discovers and runs reference functionality from the CLI alone, retrieves verified files, handles errors | `cli` | T-CLI-E2E (from a real terminal), T-CLI-EXIT, T-CLI-DOCS (docs generated from registry) | 06 |
| A-07 | Step 07: CLI starts the reference game, legal input, reads state, captures real frames, exits safely; no production game changed | `sdk`, `runtime`, `reference/sandbox` | T-SLICE-001 (the §10 slice of ARCHITECTURE.md) | 07 |
| A-08…A-26 | Steps 08–26 acceptance sentences | see each step's issue | test IDs reserved by each step in this table when it starts | 08–26 |
| A-27…A-32 | Pilots, adoption, template, final audit | adapters, template, audit | T-ADOPT-*, T-TPL-*, final audit | 27–32 |

## 3. Known gaps in this mapping

- A-08…A-26 are mapped to steps, not yet to test IDs; each step adds its rows before
  implementation (test-first).
- U-13 depends on running each game's browser suite isolated; none was measured in Step 00.
- U-15's rule differs per game (six packs reproduce the committed pack, five do not).
