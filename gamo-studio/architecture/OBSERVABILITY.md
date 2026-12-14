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
| `state.get` | `all` or a declared path; `detail: summary` reduces nested objects to their size; `keep` writes the read as an artifact | selector ≤ 8 levels; `max_bytes` (default 1 MiB, ≤ 4 MiB): a larger value is returned as its summary with `truncated: true` |
| `state.schema` | the projection | — |
| `state.hash` | canonical SHA-256 and the game's clock | — |
| `state.diff` | changed leaves between a kept read and another kept read or now | ≤ 1,000 changes per answer, `truncated` beyond |
| `entity.list` | one page of stable ids (`kind`, `offset`, `limit`), the total | `limit` ≤ 1,000; the adapter builds the page from the requested kind only |
| `entity.inspect` | one entity by id; `found: false` when it does not exist | — |
| `events.since` | events after a seq, by kind; `next_seq` to continue | ≤ 1,000 per answer, `truncated` beyond |
| `events.tail` | the newest events | ≤ 1,000 |
| `events.subscribe` | a long poll: answered by the runtime when an event arrives, or empty at `wait_ms` | `wait_ms` ≤ 25 s; the cursor names its session |
| `runtime.inspect` | the runner's counters and the gateway's view of the session (wall and diagnostic only) | — |
| `trace.start` / `trace.get` | per-tick observations (tick, clock, hash, counters) | the trace is the per-tick cost; it is off unless started |

Every read answers with the tick it describes, and `state.get` also with the game clock, game
seconds (`ticks / rate`, reduced), the presentation tick (= the tick under Studio's clock; null
under the game's own driver), the class, type and unit of what was read, and the projection version.

**Stable entity ids** (reference): `player`, `exit`, `target`, `coin:<node name>`,
`bullet:<node name>`. An id names the same entity for its whole life and is never reused for
another while it lives; a collected coin answers `found: false`. Nothing walks every entity of a
game to answer a page: a game with a huge entity space implements `entities(kind, offset, limit)` by
computing the page (the runner cuts a page that is longer than asked and says so).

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
tick of every read). A deferred read waits at most one iteration.

## 4. Read-only

Read endpoints never change the game:

- statically, the adapter's read functions (`project`, `state_hash`, `events_since`, `event_window`,
  `entities`, `entity`, `clock`, `hold`, `barrier`, `attached`, `capabilities`) may not assign to the
  game, to an alias of it (a member or node reference), or call a mutating method on it
  (T-OBS-READONLY in static conformance; it reads the adapter's own code, not what a game method it
  calls does);
- at runtime, 600 reads of every kind at a paused tick leave the state hash, the tick and the game
  clock unchanged (T-OBS-READONLY, integration).

Reads take no mutation slot and no revision.

## 5. Privacy and redaction

Fields marked `redact` (the reference: the save file's absolute path and the user folder, which name
the machine's user) are replaced by `{redacted: true, sha256_12}` in every answer: equal values stay
comparable, the value does not leave the runtime. A redacted field can never be canonical (static
check T-OBS-PROJECTION), so it is never part of a hash or a diff of canonical state.

## 6. Cost when nobody looks

Observation that costs per tick — a trace, a pending subscription — is counted in
`runtime.inspect.observation_work_ticks`. With nothing observing it stays 0 for 6,000 ticks at
`max`; a 50 Hz reader adds no per-tick work either (reads are answered between ticks), only the time
to answer each read; a trace every tick and a subscription are counted (T-OBS-COST, measured
throughput in TESTS.md). Subscriptions are checked once per iteration and read the game only when
its last event seq passed theirs.

## 7. Isolation

Every read is addressed to one session: events, subscriptions, cursors (`<session>:<seq>`), kept
reads (`artifacts/state/` of that session's run, refused from another session) and counters belong
to it (T-OBS-SUBSCRIBE, T-OBS-LIMITS). Sessions are separate processes with separate data homes
(Step 05).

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
