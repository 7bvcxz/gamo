# ADR-0004 — One typed command registry

**Context.** Command First: every capability and setting reachable by a command with
discoverable schemas, structured results and retrievable artifacts; CLI, Editor and MCP share one
architecture (#196, #200).

**Decision.**
- Each command is a declarative definition (`id`, `version`, `summary`, `input`/`output` JSON
  Schema (2020-12 subset), `examples`, `side_effect`, `permission`, `requires`, `timeout_ms`,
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
