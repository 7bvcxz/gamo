# ADR-0004 — One typed command registry

**Context.** Command First: every capability and setting reachable by a command with
discoverable schemas, structured results and retrievable artifacts; CLI, Editor and MCP share one
architecture (#196, #200).

**Decision.**
- Each command is a declarative definition (`id`, `version`, `summary`, `input`/`output` JSON
  Schema (2020-12 subset), `examples`, `side_effect`, `permission`, `requires`, `timeout_ms`,
  `cancellable`, `idempotent`, `revisioned`, `errors`, `artifacts`) plus a handler. Game-specific
  commands come from the adapter manifest with the same shape, namespaced `game.<id>.*`.
- Side-effect classes = permission tiers: `read`, `input`, `control`, `capture`, `authoring`,
  `fixture`, `destructive`, `release`.
- Uniform envelope; stable error codes (`E_SCHEMA`, `E_UNKNOWN_COMMAND`, `E_UNSUPPORTED`,
  `E_PERMISSION`, `E_SESSION`, `E_TIMEOUT`, `E_CANCELLED`, `E_REVISION`, `E_TICK_PAST`,
  `E_CLOCK_OVERRUN`, `E_RUNTIME`, `E_INTERNAL`).
- Unknown input keys are rejected unless the schema allows them. `int64` values travel as decimal
  strings; floats must be finite; units in names or schema.
- Registry versioned (semver); a client may send `registry_version`; a mismatch in major version
  is refused with `E_VERSION`.

**Options rejected.** Ad-hoc per-front-end handlers (the status quo, F7); OpenAPI/HTTP-first
(couples the model to one transport); GraphQL (no benefit for command semantics).

**Consequences.** A conformance test validates every definition, every example against its own
schema, and that every front-end action maps to a registry id (coverage).

**Reversibility.** Medium: definitions are data; the envelope is a contract — changes are
versioned.

**Status.** proposed.
