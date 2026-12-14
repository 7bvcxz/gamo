# ADR-0013 — Input model and legality

**Context.** "Accelerated QA must never bypass actual gameplay rules." Existing harnesses mix legal
paths with direct state writes (Motorio `tools/agent/body.gd`), call handlers directly as proof of
input (history H-052, H-055), and a finger is several events (H-052…H-057). Some UI guards run on
wall time (Corn's 450 ms reset-confirm guard).

**Options.**
| Option | For | Against |
|---|---|---|
| A. Gesture-only (InputEvents) | exercises the UI exactly | positions depend on layout/locale/zoom; wall-time guards and human-timed mechanics break at speed |
| B. Rule-object calls (e.g. `Sim.buy`) | fast, simple | bypasses the game's own checks in its handlers and frame loop (review R-1) |
| C. **Two declared levels: action (the function the player's UI handler calls) and gesture (InputEvents at a tick)** | legal by construction at the action level; UI covered at the gesture level | two paths to maintain |

**Decision.** C. Action commands are declared in the manifest, each naming the game function it calls
and the UI element that reaches the same function; a conformance check proves the UI path and the
action call produce the same state. Gesture commands inject press/release/cancel through
`Input.parse_input_event` at a tick. Replays record the level of every input. Wall-domain UI guards are
classified as such in the clock-domain inventory; gesture replays through them are valid only at 1x;
action commands do not pass through them, and their side-effect class guards them in Studio
(`destructive` for reset). Fixture commands (state injection) are a third, separately permissioned
class and are never "input".

**Consequences.** Each adapter's manifest lists action commands with their UI equivalents; Step 18
(scenario lab) and Step 22 (legal play) build on that list.

**Reversibility.** Medium.

**Status.** accepted (Step 02 freeze, 2026-12-14).
