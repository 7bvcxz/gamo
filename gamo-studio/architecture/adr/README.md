# Architecture Decision Records

Format: Context · Options · Decision · Consequences · Reversibility · Status.
Status values: `proposed` (Step 01) → `accepted` or `accepted with conditions` (frozen by the Step 02 gate on 2026-12-14; conditions and owning steps in DECISIONS.md) → `superseded by ADR-x`.
A decision changes only through a new ADR that supersedes the old one; the old file stays.

| ADR | Title | Status |
|---|---|---|
| [0001](0001-toolchain.md) | Studio is a Node.js toolchain plus a GDScript SDK | accepted |
| [0002](0002-attachment.md) | Attach from outside via a session copy; drive the game through its own code; seams only | accepted with conditions |
| [0003](0003-transport.md) | Transports: TCP loopback and JS bridge to games; in-process, Unix socket, HTTP/WS, stdio to clients | accepted with conditions |
| [0004](0004-commands.md) | One typed command registry, envelope, side-effect classes, int64 wire format | accepted with conditions |
| [0005](0005-clock.md) | Universal clock: integer ticks, quantum = the game's own unit, rational speed, no tick skipped, debt re-based and reported | accepted with conditions |
| [0006](0006-determinism.md) | Determinism scope, canonical state hash, replay = checkpoint + command log | accepted with conditions |
| [0007](0007-evidence.md) | Evidence: post-draw frames with frame and tick IDs; content-addressed artifact store | accepted with conditions |
| [0008](0008-isolation-security.md) | Isolation and security: private data homes, loopback only, path allowlist, permission tiers | accepted with conditions |
| [0009](0009-authoring.md) | Authoring: game source stays authoritative; transactional plans in a worktree | accepted |
| [0010](0010-versioning.md) | SDK/adapter versioning, capability manifests, release builds never contain Studio | accepted with conditions |
| [0011](0011-front-ends.md) | CLI first; Editor and MCP are thin front ends over the same gateway | accepted |
| [0012](0012-qa-independence.md) | QA independence: separate contexts, recorded identity, no self-approval | accepted |
| [0013](0013-input.md) | Input model: action and gesture levels, legality, wall-time guards | accepted |
| [0014](0014-migration.md) | Migration strategy: games, saves, Studio data, SDK | accepted |
