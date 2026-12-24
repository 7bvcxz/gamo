# GAMO Studio — State inspection, telemetry and event observability (normative, Step 11)

How an agent (or the editor, or a person at the CLI) reads a running game: its state, its entities,
its events and the runtime's own counters — without a shadow model, without changing the game, and
without paying for it when nobody looks. Commands are in `COMMANDS.md`; the clock in
`CLOCK_CONTRACT.md`; presentation in `PRESENTATION.md`. Numbers are measured on this host
(`~/Workspace/gamo-studio-artifacts/step11/`).

## 1. The projection: typed, versioned, declared

An adapter declares its read projection in `studio.json` → `projection` (schema in
`contracts/studio-manifest.schema.json`):

- `version` (semver). A change to a field's meaning bumps it; a reader compares versions before
  comparing values.
- `fields`: every readable path with its `type`, optional `unit` and `class`:
  - `canonical` — game state. `state.get` with no selector (`all`) returns exactly the canonical
    leaves, and `state.hash` hashes exactly that (sorted keys, floats snapped to 1e-4).
  - `presentation` — what the frame shows at the tick (animation phase, tween values, shader
    uniforms). Readable, never hashed. Under Studio's clock it follows ticks (PRESENTATION §1).
  - `wall` — wall-time UI and jobs (toasts, banners, music position, a loader's polls). Readable,
    never hashed, nondeterministic by nature.
  - `diagnostic` — facts about the machine (where the save is). Never hashed; may be `redact`ed.
  A path ending in `.*` declares an open subtree of one class (`presentation.*`).
- `entities`: the entity kinds with their id pattern and fields.
- `events`: the ring size of the game's event buffer and the event kinds.

**Absent is not zero.** `state.get` refuses a path the projection does not declare
(`E_UNSUPPORTED`, "state.schema lists what is"). A declared path the game does not have at this
moment answers `present: false` with a null value — never a 0 or an empty object a reader could take
for a value. The test checks that the canonical leaves of `all` are exactly the declared canonical
fields, both ways (T-OBS-DECLARED). Adapters without a projection are read unchecked and say
`projection_version: null`.

**No shadow model.** Every value is read from the running game at the moment of the request by the
adapter (`project`, `entity`, `events_since`); Studio stores nothing about the game between requests
except kept reads the caller asked for.

## 2. Reads

| Command | What | Bounds |
|---|---|---|
| `state.get` | `all`, a declared path, or `selects` (≤ 8 paths answered from one tick: canonical and presentation together); `detail: summary` reduces nested objects to their size | selector ≤ 8 levels; `max_bytes` (default and maximum 900,000, under the 1 MiB wire limit) is enforced **in the runner**: over it, the one-level summary cut to the keys that fit (`truncated`, `keys_total`, `keys_returned`) |
| `state.keep` | a full read written as a write-once state artifact with its checksum; the file's hash is also recorded apart from it (`artifacts/state/index.jsonl`) and checked by `state.diff` (side effect `capture`) | ≤ 500 kept reads or 128 MiB per run, checked under one lock per run; a read larger than one answer cannot be kept |
| `state.schema` | the projection | — |
| `state.hash` | canonical SHA-256 and the game's clock | — |
| `state.diff` | changed leaves between a kept read and another kept read or now; a kept file changed afterwards fails its checksum (`E_CHECK_FAILED`), a malformed one is `E_SCHEMA`, a summary or truncated read is refused | ≤ 1,000 changes per answer, `truncated` beyond |
| `entity.list` | one page of stable ids (`kind`, `offset` or the cursor `after_id`), the total, the scene `generation` | `limit` ≤ 1,000; the answer is cut under the wire limit |
| `entity.inspect` | one entity by id; `found: false` when it does not exist; with the `generation` it was listed in, `scene_changed: true` after a scene change | — |
| `events.since` | events after a seq, by kind; `next_seq` to continue; a seq past the last event is refused (`E_SCHEMA`); answers carry the session's `timeline` | ≤ 1,000 per answer and under the wire limit **in UTF-8 bytes**, `truncated` beyond; an event over 256 KB travels as a stub `{seq, tick, kind, oversized, bytes}` so a cursor can pass it |
| `events.tail` | the newest events | ≤ 1,000, and the newest that fit under the wire limit in bytes |
| `events.subscribe` | a long poll: answered by the runtime when an event arrives, or empty at `wait_ms` | `wait_ms` ≤ 25 s; ≤ 64 pending per session; the cursor names its session and timeline (`session:seq@timeline` after a checkpoint was applied, SNAPSHOTS §6) and must not be past the last event; a subscription waiting across an apply is answered `rewound` |
| `runtime.inspect` | the runner's counters and the gateway's view of the session (wall and diagnostic only) | — |
| `trace.start` / `trace.get` | per-tick observations (row seq, tick, clock, hash, counters) in a **ring of 20,000 rows**; `trace.get` pages them (`since`, `limit` ≤ 2,000, `next`, `truncated`) and counts the rows the ring dropped (`lost`); a `since` past the last row is refused | the trace is the per-tick cost; it is off unless started |

Every read answers with the tick it describes, and `state.get` also with the game clock, game
seconds (`ticks / rate`, reduced), the presentation tick (= the tick under Studio's clock; null
under the game's own driver), the class, type and unit of what was read, and the projection version.

**Stable entity ids** (reference): `player`, `exit`, `target`, `coin:<node name>`,
`bullet:<node name>`. An id names the same entity for its whole life **within a scene generation**
(Studio's attach count, in every entity answer): a level change rebuilds the scene and can reuse a
name, so a caller that remembers ids passes the generation it saw and is told `scene_changed`. A
collected coin answers `found: false`. The runner asks the adapter for one page, never for every
entity, and cuts a page that is longer than asked; how the adapter builds that page is the adapter's
(the reference filters its node's children; a game with a huge entity space computes the page). Over
a live set an offset can skip an entity that left; `after_id` is a cursor that cannot. With no `kind` every kind is listed. An adapter without
`entities_after` lists its ids in their order and the runner finds the place; one that answers `{"error": …}` is told as `E_UNSUPPORTED`, never as an empty page
(Step 30, **T-LIST-ALL**).

**Bounded buffers, explicit truncation.** The game's event buffer is bounded (the reference keeps the
newest 256). Every event read reports the window (`oldest_seq`, `last_seq`) and `lost`: how many
events after the caller's seq the buffer no longer holds. Pages report `truncated` and `next_seq`;
paging from `oldest_seq − 1` covers the window once, in order, without gaps or repeats (T-OBS-EVENTS).

## 3. Snapshot consistency

A read describes one tick in every consumer. Requests are read twice per engine iteration: at the
start of the physics phase (between ticks: everything of tick T has run, tick T+1 has not), and in
the runner's process callback — after tick T's physics phase but before its idle phase (animation,
idle tweens, CPU particles). A read arriving there in an iteration that ran a tick is deferred to
the start of the next iteration's physics phase, before the next tick; reads in iterations without a
tick are answered at once (the tree is paused). Measured at `max`: 0 torn reads, with the deferral
exercised (T-OBS-TORN: the idle-phase coin spin and the physics-phase shader uniform both match the
tick of every read).

"Tick T+1 has not" was not true of a game that acts in its event handlers (Step 29 review F3): T+1's inputs are
handed over at the boundary that ends T, so at the start of the next physics phase such a game had begun T+1. With the
clock at 1x and a key every third tick, 229 of 704 reads of Motorio held the next tick's key. So:
- **what reads the game** (the reads) **and what changes it between ticks** (`game.command`, `control.seed`) is answered after the
  tick that ran is accounted for (its clock checked, its row recorded) and before the next one's inputs. A request that arrives
  elsewhere waits for that place. A command is therefore recorded where it ran (REPLAY.md). Reads keep their order among
  themselves and changes among themselves. In a game whose tick ends with the physics step a read waits longer than a change
  (next point), so of a read and a change sent together, without waiting for the first answer, the read is answered last and
  shows the change (150 of 150 on the reference; re-check N3). Who needs the order waits for each answer, as every client here does;
- in a game whose tick ends with the physics step a read still waits for the idle phase too, and the next tick is not
  committed while one waits if inputs are due for it: one iteration runs no tick (`iterations_held_for_reads` in
  `runtime.inspect`). The price is that iteration: one constant reader costs nothing measurable at 20x (19.98x), twelve
  reading without a pause, with a key on every tick, brought the reference from 20x to 13x; the speed is reported as it is.
  In a game whose tick ends with `_process` the boundary itself is that place, and twelve readers cost nothing;
- **what the engine delivers late is read late.** Godot hands a tick's area and body signals over at the start of the next
  iteration, before the runner reads there. In a game with such signals (the reference; not Corn, not Motorio) a read on a
  running clock can show a contact one tick label early: on the reference's route the hit of tick 57 and the coins of 69, 163, 257
  and 517 (re-check N3). The recorded rows and the final states are the stepped run's;
- in realtime the game's own driver runs the ticks and this does not apply (such a session is not evidence).
Tests: T-BETWEEN-TICKS: both game shapes (without physics signals), a key on every tick and one reader, and a recording of
commands sent to a running clock.

A deferred read waits at most one iteration, or two when it holds one back. A read during a scene change waits
for the next scene to attach instead of being refused — at most 2 s and at most 256 reads (then
`E_SESSION`: a game that freed its scene and added none is answered, not waited on forever), each
counted once (Step 11 delta NEW-1). Advances, inputs, game commands and checkpoints wait in the same queue (Step 30). All answer bounds are UTF-8 bytes, strings are cut on a character
boundary, and the gateway's line reader counts bytes (delta NEW-2: Korean data used to pass the
character count and fail the wire limit).

## 4. Read-only

Read endpoints never change the game. Two checks, neither a proof:

- **a lint** over the adapter's read functions (`project`, `state_hash`, `events_since`,
  `event_window`, `entities`, `entities_after`, `entity`, `clock`, `hold`, `barrier`, `attached`,
  `capabilities`, `snapshot` and its helpers) **and every adapter helper they call**: no assignment
  through any reference to the game (a member chain, a node path, a loop variable, a lambda
  parameter, an alias of an alias), no mutating method on one, no call of a game method the manifest
  does not declare a query (`seams[].query`), no global mutator (Input, Engine, the physics, audio and
  rendering servers, OS, files) — T-OBS-READONLY in static conformance; it catches the 19 write forms
  the Step 11 review found. It reads the adapter's code, not what an engine method does inside.
- **a behaviour test**: the reference run with a storm of every read kind between ticks equals the run
  without reads — the state hash at every tick through the level change and the rendered frames
  (T-OBS-READONLY-RUN); 600 reads at a paused tick leave the hash unchanged (T-OBS-READONLY).

Reads take no mutation slot and no revision.

## 5. Privacy and redaction

Fields marked `redact` (the reference: the save file's absolute path and the user folder, which name
the machine's user) are replaced by `{redacted: true, sha256_12}` in every answer: equal values stay
comparable, the value does not leave the runtime. A redacted field can never be canonical (static
check T-OBS-PROJECTION), so it is never part of a hash or a diff of canonical state.

## 6. Cost when nobody looks

Observation that costs per tick — a trace, a pending subscription — is counted in
`runtime.inspect.observation_work_ticks`, 0 when nothing observes. A counter only sees what it
counts, so the cost is also **measured against a yardstick in the same run**: with nothing observing,
throughput at `max` must exceed 1.4 times the throughput with one state hash per tick (a trace every
tick), medians of 3 runs of 60,000 ticks — an always-on hash or worse fails it; a 50 Hz reader must
keep 80 % of the idle throughput (T-OBS-COST; measured numbers in TESTS.md). The adapter counts every
call of its read functions (idle: none). And the runner times its own callbacks every iteration
(`runtime.inspect.runner_us`, `runner_us_per_iteration`): on the reference at `max`, idle, the runner
takes 11.9–12.2 µs of a ~21 µs iteration (share 0.574–0.576); its **budget is a share of 0.60** — a
cost of 150 GDScript additions per iteration (2 µs) breaks it (0.609). Raising the budget is a decision
recorded in DECISIONS.md, not a test edit (Step 11 delta H-2). Subscriptions are checked
once per iteration and read the game only when its last event seq passed theirs.

## 7. Isolation

Every read is addressed to one session: events, subscriptions, cursors (`<session>:<seq>`), kept
reads (`artifacts/state/` of that session's run, refused from another session) and counters belong
to it (T-OBS-SUBSCRIBE, T-OBS-LIMITS). Sessions are separate processes with separate data homes
(Step 05). Paths in answers (a session's user folder, a log, an error's path) are given relative to
the Studio home (`<studio-home>/…`) or the run, never with the machine's home folder (T-OBS-PRIVATE).

## 8. Canonical versus nondeterministic

Canonical state (`all`, `state.hash`, `state.diff` of canonical reads) is the evidence of game time:
equal at a tick in every mode and at every speed. Presentation follows ticks under Studio's clock but
is not hashed. Wall data (UI timers, music position, loaders), runtime counters, read latencies and
traces' wall fields are nondeterministic by nature; they are reported, never compared as evidence.

## 9. Not supported, stated

- Reading arbitrary node properties outside the projection (by design: the projection is the
  contract; an agent that needs a value asks for it to be declared).
- Push streams over the CLI: `events.subscribe` is a long poll; a client loops on its cursor.
- Writing through any read command.
