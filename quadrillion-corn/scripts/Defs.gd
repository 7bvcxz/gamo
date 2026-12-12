extends RefCounted
## Every tunable number and name of the game, in one place.
##
## Rule (design/ARCHITECTURE.md): balance, ids and asset names live here and
## nowhere else. A number copied into another file rots; this file is dumped by
## tools/dump_defs.gd when a document needs to quote it.
##
## Status tags follow the repo convention: [confirmed] was fixed by the owner,
## [draft] is a reversible default.

## Shown in the corner of every build until the owner declares otherwise.
## [confirmed] the build is a development build; the name is a working title.
const BUILD_STAGE := "FOUNDATION DEV BUILD"
const DISPLAY_NAME := "quadrillion corn"        # [draft] working title
const SLUG := "quadrillion-corn"                # [confirmed] stable internal id
const SAVE_NAMESPACE := "quadrillion_corn"      # file names under user://

## Lifetime planted corn across every area, tutorial included. [confirmed]
## Not the English "quadrillion" (10^15): exactly one trillion.
const TOTAL_CORN := 1_000_000_000_000

# --- Simulation clock ---------------------------------------------------------
## [draft] The simulation advances in fixed steps; Main feeds it wall-clock time.
const TICK_RATE := 30
const TICK := 1.0 / 30.0
## Most ticks one rendered frame may run. A longer stall is dropped and counted
## rather than replayed: replaying a stall is how a hitch becomes a freeze.
const MAX_TICKS_PER_FRAME := 8

# --- Player -------------------------------------------------------------------
## World units per second. [draft] The real base is measured in Step 05.
const PLAYER_SPEED := 4.0

# --- Tutorial area ------------------------------------------------------------
## [confirmed] 100 corn, one key, a gate. [draft] the two values below: a
## reversible answer to the 10-capacity / 3-hit softlock (design/CORE_LOOP.md).
const TUTORIAL := {
	"corn": 100,
	"auto_bank": true,
	"corn_hp": 1,
}
## Everywhere else. [confirmed]
const NORMAL_CORN_HP := 3
const START_CAPACITY := 10

# --- Web bridge ---------------------------------------------------------------
## window.<name> carries a JSON snapshot for the browser tests (read only).
const BRIDGE := "__qc"
## Development builds let the browser tests ask for a dev scene (window.__qc_art).
## Must be false in any release candidate; tests/unit/test_project.gd checks it
## agrees with BUILD_STAGE.
const DEV_BRIDGE := true
