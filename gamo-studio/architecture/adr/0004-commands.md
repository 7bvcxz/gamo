# ADR-0004 — One typed command registry

**Context.** Command First: every capability and setting reachable by a command with
discoverable schemas, structured results and retrievable artifacts; CLI, Editor and MCP share one
architecture (#196, #200).

**Decision.**
- Each command is a declarative definition (`id`, `version`, `summary`, `input`/`output` JSON
  Schema (2020-12 subset), `examples`, `side_effect` (the permission tier), `requires`, `timeout_ms`,
  `cancellable`, `idempotent`, `revisioned`, `errors`, `artifacts`) plus a handler. Game-specific
  commands are declared **once**, in the adapter's static manifest (`studio.json`), with the same
  shape, namespaced `game.<id>.*`, so `registry.describe` works without a running session; the
  adapter's `commands()` must implement exactly that set (conformance check).
- Side-effect classes = permission tiers: `read`, `input`, `control`, `capture`, `authoring`,
  `fixture`, `destructive`, `release`.
- Uniform envelope; stable error codes (`E_SCHEMA`, `E_UNKNOWN_COMMAND`, `E_UNSUPPORTED`,
  `E_PERMISSION`, `E_SESSION`, `E_TIMEOUT`, `E_CANCELLED`, `E_REVISION`, `E_TICK_PAST`,
  `E_CLOCK_OVERRUN`, `E_VERSION`, `E_PATH`, `E_RUNTIME`, `E_CHECK_FAILED` (a check ran and its
  verdict is fail; the report is in `details`), `E_INTERNAL`). Every envelope carries the registry
  version, the run id when there is one, and an environment snapshot (load, available memory).
- Unknown input keys are rejected unless the schema allows them. `int64` values travel as decimal
  strings (Corn already handles ledger values beyond 2^53 with its own number type,
  `quadrillion-corn/scripts/Num.gd:3-9`; ticks are int64 by contract); floats must be finite;
  units in names or schema.
- Registry versioned (semver); a client may send `registry_version`; a mismatch in major version
  is refused with `E_VERSION`.

**Options rejected.** Ad-hoc per-front-end handlers (the status quo, F7); OpenAPI/HTTP-first
(couples the model to one transport); GraphQL (no benefit for command semantics).

**Consequences.** A conformance test validates every definition, every example against its own
schema, and that every front-end action maps to a registry id (coverage).

**Reversibility.** Medium: definitions are data; the envelope is a contract — changes are
versioned.

**Status.** accepted with conditions (Step 02 freeze, 2026-12-14; conditions in DECISIONS.md).

## Addendum — Step 04 implementation rules (2026-12-14)

Implemented in `src/registry/registry.mjs`, `src/core/{wirejson,artifacts,int64,errors}.mjs`,
`src/gateway/compose.mjs`. Each rule has a test in `tests/unit/registry04.test.mjs`.

- **Definition fields.** Every definition names its `capability` (a Studio capability from
  `STUDIO_CAPABILITIES`, or `game:<id>`); `capabilities.get` lists the commands of each.
- **Conformance at registration** (`lintDefinition`): the input is a closed object at every level
  that lists properties (unknown keys are rejected); every number in input and output carries a unit
  (`x-unit`, an annotation keyword, or a unit suffix in its name: `_ms`, `_bytes`, `_mb`, `_days`,
  `_ticks`, `_frames`, …); `authoring` commands are `revisioned`, require `expected_revision` and
  list `E_REVISION`; session-bound commands list `E_SESSION`; commands allowed more than 30 s state
  `cancellable`. A definition that breaks a rule is refused, so the registry cannot hold one.
- **Wire JSON.** Inputs given as JSON text are parsed by `parseWire`, which reads each number's
  source text and refuses an integer literal beyond ±(2^53−1) (instead of rounding it) and a literal
  that is not finite (`1e400`). Outputs are checked by `assertWireSafe`; a non-finite or unsafe
  number in a result is `E_INTERNAL` (a Studio defect), never a silent `null`. `int64` values are
  decimal strings matching `^(0|-?[1-9][0-9]{0,18})$` and range-checked by the `int64` format.
- **Compatibility policy.** A client may name the registry version it was built for. Compatible =
  same major; in 0.x also the same minor (0.x minors may break); from 1.0 the registry's minor must
  be ≥ the client's (minors only add). Patch versions never matter. Anything else is `E_VERSION`
  (CLI exit 2) with the policy in `details`. Each command also carries its own semver `version`.
- **Cancellation and timeout.** A timeout always ends the wait (`E_TIMEOUT`, with
  `details.handler_stopped` = `signalled` for cancellable commands, `false` otherwise). A cancel
  request stops only commands declared `cancellable: true` (their handler gets the abort signal);
  for any other command the cancel is refused and the result carries a warning — a command is never
  reported cancelled while its work goes on.
- **Artifacts.** A command that writes files returns descriptors `{id: "sha256:<hex>", kind,
  sha256, bytes, media_type, run, path}` with `path` relative to the run folder, and the envelope
  names the run. Artifacts are written once (`wx`); `verifyArtifact` re-hashes on read.
- **Exit codes.** Every error code has an explicit exit code (ADR-0011 classes): `E_VERSION`,
  `E_PATH`, `E_TICK_PAST` → 2; `E_REVISION`, `E_CANCELLED`, `E_CHECK_FAILED` → 1;
  `E_CLOCK_OVERRUN` → 5.
- **Game commands.** A valid `adapters/<id>/studio.json` registers its commands as
  `game.<id>.<name>` (capability `game:<id>`, `session: required`, the manifest's schemas closed at
  the top level). An invalid manifest registers nothing and is reported as `manifest_error` by
  `capabilities.get`. Until a session runtime exists (Steps 05/07) a game command fails `E_SESSION`;
  it is never answered with a made-up result.
- **Coverage.** Front ends import only `gateway`, `registry` and `core` (T-ARCH-IMPORTS); every
  `features/*/commands.mjs` exports only `register`, and every command it registers is in the
  composed registry; every CLI alias names a registered id (T-REG-COV). There is no Editor or MCP
  yet; when they come they are held to the same import rule, so a GUI-only action cannot exist.
- **Not yet:** the envelope's `env.renderer` is set by session commands (Step 05); commands without
  a runtime carry load and memory only.

## Addendum 2 — rules added after the Step 04 review (2026-12-14)

Details and the finding behind each rule: `REVIEW_STEP04.md`. Tests: `tests/unit/review04.test.mjs`.

- **Definitions.** Input is `type: "object"`; every input object is closed, a typed map, or carries
  `x-open: "<reason>"`; every input property is typed; `$ref`, `$defs`, `definitions`,
  `patternProperties`, `$dynamicRef` are not allowed; numeric enums and consts need units; every
  command that is not `read` states `idempotent`.
- **Idempotency and retry.** `idempotent: true` means repeating the command with the same input
  changes nothing more. A client may retry an idempotent command after `E_TIMEOUT` or a lost
  connection; it must not blindly retry a non-idempotent one — it reads the state first
  (`session.list`, `run.list`, `job.get`).
- **Errors.** A handler may fail only with the codes it declares or the registry-level codes
  (`E_SCHEMA`, `E_UNKNOWN_COMMAND`, `E_PERMISSION`, `E_UNSUPPORTED`, `E_VERSION`, `E_TIMEOUT`,
  `E_CANCELLED`, `E_INTERNAL`); anything else is reported as `E_INTERNAL` with the original code.
  Client values that cannot travel as JSON are `E_SCHEMA`. The client's registry version is checked
  before the command lookup.
- **Cancellation (revised twice; supersedes the first addendum's cancel rule).** After a cancel of a
  cancellable command the registry waits up to 5 s for the handler: if the work finished anyway its
  result is returned (with a warning), never reported as cancelled; a cooperative stop is
  `E_CANCELLED` with `handler_stopped: true`; a handler still running is `E_CANCELLED` with
  `handler_stopped: false`. A pre-aborted signal is honoured. Synchronous work cannot be pre-empted:
  a result that arrives past the timeout is kept and carries a warning.
- **Nested calls.** Handlers see a read-only view of the registry and call other commands only
  through `ctx.invoke`, bounded by the caller's ceiling, by the calling command's own class (read →
  read; capture → read, capture) and by a depth of 4.
- **Front ends.** A front end holds no actions. The CLI's own file access is exactly the five
  functions of `src/cli/io.mjs` (batch files, the command and grant logs, hash-verified `--output`);
  everything else goes through the registry (test). Every privileged `--allow` is recorded.
- **Envelope.** `env.renderer` is always present (`none` without a runtime). Artifact descriptors
  require `id = sha256:<hex>`, the run id, a media type and a relative path without `..`; the
  registry checks the id against the hash and the run against the envelope's.
- **Game manifests.** A manifest whose commands fail registration registers none and is reported;
  a command's `level` fixes its side effect exactly (fixture → fixture, authoring → authoring,
  read → read, action/gesture → input or control).


## Addendum 3 (Step 08): `E_CLOCK_GUARD`

`E_CLOCK_GUARD` (exit code 5, the session class): the game changed an engine time knob
(`Engine.time_scale`, the physics rate, `max_physics_steps_per_frame`) under Studio's clock, so an
advance cannot keep the clock contract (TIME_DOMAINS.md §6). It is distinct from `E_RUNTIME` (the
runtime failed) and `E_CLOCK_OVERRUN` (the clock fell behind): the game did something the clock
forbids, and the run is not evidence. Runners may answer with it; one list of runner error codes
(`RUNNER_ERRORS`, `src/protocol/wire.mjs`) now serves native and Web — before Step 08 the native
list lacked `E_TICK_PAST`, so a past-tick input surfaced as `E_RUNTIME` natively (fixed, tested).

## Addendum 4 (Steps 23/25 review corrections): `E_BUSY`

`E_BUSY` (exit code 5, the session class): the call was refused before it ran, because a bound on calls in flight was
reached — one MCP server's (16 at once), the front ends' share of the gateway's connections (48 of 64, so 16 always
stay for the CLI), or the gateway's connections themselves (64). Nothing ran, so calling again when an earlier call has
answered is safe. It is distinct from `E_SESSION` (the session, job or gateway is gone): before it existed a full
gateway surfaced as `E_SESSION` with the recovery "start the gateway", which could not help (Step 25 review F-5). The
gateway client (`callDaemon`) reports it as the rejection's `studioCode`, as it does `E_SCHEMA` for a request it will
not send (nested deeper than 100 levels, or over the daemon's 8 MiB bound).

Since the combined re-review of Steps 23 and 25: a `job.cancel` is never refused `E_BUSY` for the front ends' share,
and the gateway keeps 8 connections beyond its 64 that carry nothing but a `job.cancel` — a cancel refused for a bound
was dropped and its job ran on (R-1); MCP still sends a cancel answered `E_BUSY` again, and tells the client of one that
never took effect. `daemon.start` and `daemon.status` declare `E_BUSY`: run in a front end's or the CLI's own process,
their status call to a full gateway is that code, not `E_INTERNAL` (R-4).
