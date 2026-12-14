# ADR-0010 — Versioning, manifests, release builds

**Context.** Adapters depend on game internals by name; the games change independently; their CI is
path-filtered to their own folder, so nothing re-tests an adapter when its game changes (review R-10).

**Options.**
| Concern | Options | Chosen |
|---|---|---|
| Compatibility contract | (a) "latest everything"; (b) **semver for SDK and protocol + adapter range + pinned game commit** | (b) |
| Re-test trigger | (a) manual; (b) **a Studio CI workflow whose path filter covers `gamo-studio/**` and every adopted game folder**, running the conformance suites | (b), plus `doctor` reporting pin drift locally |
| Release build provenance | (a) Studio builds release packs; (b) **the game's own deploy command builds them; Studio's gate wraps and verifies** | (b) |

**Decision.**
- SDK and protocol semver; the adapter manifest (`adapters/<game>/studio.json`) declares the SDK range,
  the game commit it was verified against, the quantum and batching evidence, presentation bindings,
  the clock-domain inventory, capabilities with levels, and the game command set.
- Version negotiation at connect (ARCHITECTURE §14): protocol major and SDK range must match, else
  `E_VERSION`.
- Release builds come only from the game's own deploy command. Studio's release gate verifies that the
  pack contains no `res://studio/`, SDK or adapter path. Where Studio changed nothing in the game, it
  also verifies the pack equals the pack exported from the same source in the same checkout without
  Studio (the rule of BASELINES §3b — export-before vs export-after; clean-checkout reproducibility is
  unmeasured). Where an adoption added a seam, the pack differs by design and the check is behavioural.
- CLI, registry, protocol, SDK and adapter versions, game commit, dirty flag and source-tree hash are
  stamped into every run manifest.

**Consequences.** A Studio CI workflow exists from the first adoption (Step 26 builds it out).

**Reversibility.** High.

**Status.** accepted with conditions (Step 02 freeze, 2026-12-14; conditions in DECISIONS.md).

**Drift policy (Step 02 freeze, C-14).** When the session's source-tree hash differs from the
adapter's verified one, replays and QA verdicts answer `conformance: stale` / `NOT-MEASURED` until
the conformance suite is re-run on that source (ADAPTER_CONTRACT §6) — a warning alone is not
enough, because no Studio CI exists yet and `main` is unprotected.

**Conditions (accepted with conditions):** the pre-session drift check exists from Step 07; the
Studio CI trigger from Step 26.
