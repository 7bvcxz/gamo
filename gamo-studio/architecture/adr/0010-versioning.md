# ADR-0010 — Versioning, manifests, release builds

**Decision.**
- SDK and protocol carry semver; the adapter manifest (`adapters/<game>/studio.json`) declares
  the SDK range, the game commit it was verified against, the quantum, the presentation bindings,
  the capability list with levels (`exact` / `tolerance` / `unsupported`), and game commands.
- Release builds are produced only by the game's own deploy command; Studio's release gate wraps
  it and verifies that the pack contains no `res://studio/`, SDK or adapter path and is
  byte-identical to the pack exported from the same source without Studio (where the game's export
  is repeatable — BASELINES §3b).
- The Studio CLI version, registry version, SDK version and protocol version are reported by
  `doctor` and stamped into every run manifest.

**Status.** proposed.
