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
## Player speed in world units per second of SCREEN-isotropic motion (x px_per_unit
## = game px/s). [draft] The real base is measured in Step 05.
const PLAYER_SPEED := 3.0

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

# --- Harvest and pickup (Step 08) ----------------------------------------------------
## Two INDEPENDENT automatic schedulers; there is no action button. Each works on one
## target per action, keeps working while the player stands still, and does a bounded
## amount of work per tick. Ranges are world units from the player's feet.
## [confirmed] hand harvest: 1 action per second, damage 1, one target. HP 3 (HP 1 in the tutorial).
## [draft] the ranges, the contact delay, and pickup at 1 per second ("provisional" in #174).
const HARVEST_RANGE := 1.15
const HARVEST_PERIOD_TICKS := 30          # 1 action / second at 30 Hz
const HARVEST_HIT_DELAY_TICKS := 5        # the swing's contact moment, 0.17 s after it starts
const HARVEST_DAMAGE := 1
## A swing whose target walked out of reach before contact whiffs (no damage, cooldown kept).
const HARVEST_REACH_SLACK := 0.6
const PICKUP_RANGE := 1.5
const PICKUP_PERIOD_TICKS := 30
## The key and the gate (Step 09). The key appears when the LAST of the tutorial's corn has been
## PICKED UP (not merely harvested). The locked gate opens when the player holding the key stands within
## GATE_UNLOCK_RANGE of its middle; that spends the key. Through the open gate the way out is a short
## corridor; past GATE_EXIT_DEPTH beyond the wall the player is in the next area.
const GATE_UNLOCK_RANGE := 2.4
const GATE_PASSAGE_DEPTH := 1.8
const GATE_EXIT_DEPTH := 1.3
## A hint (a pulsing ring on the next thing to do) appears only after this much genuine lack of progress. AGENTS: 20 s.
const HINT_AFTER_TICKS := 600
## What one ear of normal corn sells for, in cents. [confirmed] $1 per unit.
const CORN_UNIT_CENTS := 100
## After a sale the seller waits this many ticks before the next (it sells the whole basket at once).
const SELL_COOLDOWN_TICKS := 8
## A full basket tells the player at most this often (ticks) while an ear lies in reach.
const FULL_NOTICE_TICKS := 45

# --- Web bridge ---------------------------------------------------------------
## window.<name> carries a JSON snapshot for the browser tests (read only).
const BRIDGE := "__qc"
## Development builds let the browser tests ask for a dev scene (window.__qc_art).
## Must be false in any release candidate; tests/unit/test_project.gd checks it
## agrees with BUILD_STAGE.
const DEV_BRIDGE := true
## The TEST fixture bridge (window.__qc_dev / __qc_art: put the player somewhere, grant
## corn, corrupt a save) works only when DEV_BRIDGE is on AND the page was opened with
## ?qa=fixture. Ordinary play, real-play QA and the debug window never turn it on, and
## the debug window cannot. Observation (window.__qc) is separate and read-only.
const FIXTURE_FLAG := "qa=fixture"
## ?debug=1 opens the debug window; ?debug=telemetry fills the debug block without it.
const DEBUG_FLAG := "debug="

# --- World ----------------------------------------------------------------------
## One grid cell is one world unit: about one corn plant. [draft]
const CELL := 1.0
## Cells per chunk side. Chunks are generated when they come into view. [draft]
const CHUNK := 8
## Chunks the cache keeps (least recently used go first).
const CHUNK_CACHE := 256
## Player collision radius in world units. Independent of the art. [draft]
const PLAYER_RADIUS := 0.3
## A plant sits in its cell with this much jitter each way (cell half-width 0.5). [draft]
const JITTER := 0.3

## Areas. `origin`/`size` are in cells, `count` is the exact number of plants
## (<= size.x * size.y). [confirmed] tutorial = 100, first farm = 3,000.
## `test_plot` is a benchmark fixture, not a game area.
const AREAS := {
	"tutorial": {"id": 0, "origin": Vector2i(0, 0), "size": Vector2i(12, 12), "count": 100, "seed": 7001,
		"enclosed": true, "start": Vector2(6.0, 10.6),
		"yard_north": 3, "gate": {"edge": "north", "from": 5.0, "to": 7.0},
		"hp": TUTORIAL["corn_hp"], "auto_bank": TUTORIAL["auto_bank"],
		"next": "farm_1", "hints": true},
	# The first farm (Step 09 stages it; Step 10 adds the cottage and the sale). 3,000 plants. [confirmed] count.
	"farm_1": {"id": 1, "origin": Vector2i(200, 0), "size": Vector2i(64, 48), "count": 3000, "seed": 7003,
		"enclosed": true, "start": Vector2(231.0, 54.2), "yard_south": 8,
		"hp": NORMAL_CORN_HP, "auto_bank": false,
		# Travel pads (Step 13): stepping on an UNLOCKED pad (its destination's `requires` met) travels there. A cleared area's pads
		# open its neighbours; the way back is always open. Two forward pads = the player chooses the route.
		"pads": [{"pos": Vector2(213.0, 52.6), "range": 1.7, "to": "farm_2"}, {"pos": Vector2(258.5, 52.6), "range": 1.7, "to": "farm_3"}],
		# The sell point (Step 10): the player standing within `range` of `pos` with corn in the basket sells it all, $1 a
		# unit, by itself. It sits in the yard in front of the cottage, a few steps from where the player arrives, so the
		# first sale comes quickly. [draft] position and range.
		"sell": {"pos": Vector2(236.5, 51.4), "range": 2.7}},
	"test_plot": {"id": 90, "origin": Vector2i(40, 0), "size": Vector2i(64, 48), "count": 3000, "seed": 7002,
		"enclosed": true, "start": Vector2(72.0, 46.0),
		"hp": NORMAL_CORN_HP, "auto_bank": false},
	"farm_2": {"id": 2, "origin": Vector2i(300, 0), "size": Vector2i(80, 64), "count": 5000, "seed": 7004,
		"enclosed": true, "start": Vector2(341.0, 70.2), "yard_south": 8, "hp": NORMAL_CORN_HP, "auto_bank": false,
		"pads": [{"pos": Vector2(306.5, 69.8), "range": 1.7, "to": "farm_1", "back": true}, {"pos": Vector2(373.5, 69.8), "range": 1.7, "to": "farm_4"}],
		"sell": {"pos": Vector2(346.5, 67.4), "range": 2.7}},
	"farm_3": {"id": 3, "origin": Vector2i(420, 0), "size": Vector2i(90, 64), "count": 5500, "seed": 7005,
		"enclosed": true, "start": Vector2(470.0, 70.2), "yard_south": 8, "hp": NORMAL_CORN_HP, "auto_bank": false,
		"pads": [{"pos": Vector2(426.5, 69.8), "range": 1.7, "to": "farm_1", "back": true}, {"pos": Vector2(503.5, 69.8), "range": 1.7, "to": "farm_4"}],
		"sell": {"pos": Vector2(462.0, 67.4), "range": 2.7}},
	"farm_4": {"id": 4, "origin": Vector2i(560, 0), "size": Vector2i(100, 74), "count": 7000, "seed": 7006,
		"enclosed": true, "start": Vector2(612.0, 80.2), "yard_south": 8, "hp": NORMAL_CORN_HP, "auto_bank": false,
		"pads": [{"pos": Vector2(566.5, 79.8), "range": 1.7, "to": "farm_2", "back": true}, {"pos": Vector2(653.5, 79.8), "range": 1.7, "to": "farm_3", "back": true}],
		"sell": {"pos": Vector2(618.5, 77.4), "range": 2.7}},
}
const _FARMS_NOTE := "farm_2..farm_4: three more hand-made regions with their own size, seed, cottage, seller and pads"
## Static props: name in the art manifest, world position (ground contact),
## collision footprint in world units (centre-anchored). Footprints are the
## player's problem, not the art's.
const PROPS := [
	{"sprite": "prop/tree", "pos": Vector2(-2.5, 3.0), "foot": Vector2(1.2, 1.0), "area": "tutorial"},
	{"sprite": "prop/tree", "pos": Vector2(15.0, 2.0), "foot": Vector2(1.2, 1.0), "area": "tutorial"},
	{"sprite": "prop/house", "pos": Vector2(112.0, 8.0), "foot": Vector2(7.0, 3.0), "area": "test_plot"},
	{"sprite": "prop/crate", "pos": Vector2(108.0, 30.0), "foot": Vector2(3.5, 1.5), "area": "test_plot"},
	{"sprite": "prop/tree", "pos": Vector2(38.0, 20.0), "foot": Vector2(1.2, 1.0), "area": "test_plot"},
	# the first farm: the cottage and the sell crate, in the yard south of the corn
	{"sprite": "prop/house", "pos": Vector2(247.0, 53.0), "foot": Vector2(7.0, 3.0), "area": "farm_1"},
	{"sprite": "prop/crate", "pos": Vector2(236.5, 50.6), "foot": Vector2(3.0, 1.2), "area": "farm_1"},
	{"sprite": "prop/house", "pos": Vector2(326.0, 68.0), "foot": Vector2(7.0, 3.0), "area": "farm_2"},
	{"sprite": "prop/crate", "pos": Vector2(346.5, 66.6), "foot": Vector2(3.0, 1.2), "area": "farm_2"},
	{"sprite": "prop/house", "pos": Vector2(486.0, 69.0), "foot": Vector2(7.0, 3.0), "area": "farm_3"},
	{"sprite": "prop/crate", "pos": Vector2(462.0, 66.6), "foot": Vector2(3.0, 1.2), "area": "farm_3"},
	{"sprite": "prop/house", "pos": Vector2(591.0, 78.0), "foot": Vector2(7.0, 3.0), "area": "farm_4"},
	{"sprite": "prop/crate", "pos": Vector2(618.5, 76.6), "foot": Vector2(3.0, 1.2), "area": "farm_4"},
]
## Ground paths as (tile column, tile row, tile name); a tile is 4x4 world units.
const PATHS := [
	[2, 1, "path_v"], [2, 2, "path_v"], [2, 3, "path_corner2"], [3, 3, "path_h"],
]
## Game pixels per band the depth-sorted static layer is cut into.
const BAND_PX := 4.0
## The player-sprite frame rate while walking is driven by distance, not time:
## world units per walk-cycle frame (Motorio lesson: a time-driven foot slides).
const STRIDE_UNITS := 0.42

# --- HUD and input -----------------------------------------------------------------
## What the HUD shows in each area. Step 19 (#187): the owner asked for the wallet and Upgrade from the very
## first frame, tutorial included (this overrides the earlier "nothing unusable in the tutorial" choice).
## The wallet shows the real $0; Upgrade shows its real affordable/locked state. [confirmed]
const HUD_BY_AREA := {
	"tutorial": {"money": true, "upgrade": true},
	"test_plot": {"money": true, "upgrade": true},
	"farm_1": {"money": true, "upgrade": true},
	"farm_2": {"money": true, "upgrade": true},
	"farm_3": {"money": true, "upgrade": true},
	"farm_4": {"money": true, "upgrade": true},
}
## "fixed": a ring drawn in the bottom-right corner. "floating": the ring appears
## where the thumb lands inside the same zone. [draft] configurable; fixed matches
## the reference.
const JOYSTICK_MODE := "fixed"
## The reachable zone for the stick, as a fraction of the screen: the right
## `ZONE_W` and the bottom `ZONE_H`.
const STICK_ZONE_W := 0.40
const STICK_ZONE_H := 0.62
## Stick geometry in game px (scaled with the screen, clamped to it).
const STICK_RADIUS := 54.0
const STICK_KNOB := 24.0
## Below this fraction of the radius the stick reads as zero.
const STICK_DEADZONE := 0.12
## Touch-synthesised mouse events are ignored this long after a touch.
const SYNTHETIC_MOUSE_GUARD_MSEC := 750
## While the Upgrade panel is open the world keeps running (the player does not
## move: the stick is ignored). [draft] true would stop the clock instead.
const UPGRADE_PANEL_PAUSES := false
## Smallest comfortable touch target, in CSS px (design guidance: ~44).
const MIN_TOUCH_CSS_PX := 44.0

## The eight upgradable stats. `base` is the value at level 0, taken from the
## earlier steps' confirmed numbers; prices and curves arrive in Step 11 and are
## NOT here. `unit` is only for display.
const UPGRADES := [
	{"id": "harvest_speed", "name": "Harvest Speed", "base": float(TICK_RATE) / float(HARVEST_PERIOD_TICKS), "step": 0.25, "max_level": 16, "unit": "/s", "cost": 1200, "growth": 1.48},
	{"id": "harvest_amount", "name": "Harvest Amount", "base": 1, "step": 1, "max_level": 9, "unit": "", "cost": 4000, "growth": 1.95},
	{"id": "harvest_damage", "name": "Harvest Damage", "base": 1, "step": 1, "max_level": 12, "unit": "", "cost": 2500, "growth": 1.62},
	{"id": "corn_price", "name": "Corn Price", "base": CORN_UNIT_CENTS, "step": 12, "max_level": 30, "unit": "$", "cost": 1500, "growth": 1.42},     # cents: base $1, +12 cents a level
	{"id": "pickup_speed", "name": "Pickup Speed", "base": float(TICK_RATE) / float(PICKUP_PERIOD_TICKS), "step": 0.25, "max_level": 16, "unit": "/s", "cost": 1000, "growth": 1.46},
	{"id": "pickup_amount", "name": "Pickup Amount", "base": 1, "step": 1, "max_level": 9, "unit": "", "cost": 3500, "growth": 1.9},
	{"id": "carry_capacity", "name": "Carry Capacity", "base": START_CAPACITY, "step": 5, "max_level": 30, "unit": "", "cost": 1000, "growth": 1.4},
	{"id": "move_speed", "name": "Move Speed", "base": PLAYER_SPEED, "step": 0.2, "max_level": 12, "unit": "", "cost": 1400, "growth": 1.5},
]
## Player equipment (Step 12): TWO independent slots, harvest and pickup, each holding at most one tool; the hand is always
## the fallback. A tool only adds modifiers to stats (`mods`, additive, applied in Stats.value after the upgrade level and
## before the clamp); it never touches the other slot and a harvest tool never collects (the Combine is harvest-only).
## Prices are the user's [confirmed]; names, modifiers and looks are [draft] reversible defaults. Cents.
## `tier` orders tools within a slot: buying a higher tier than the one equipped equips it (without losing the old one).
## Reach rule of thumb: an ear lands up to ~0.28 beyond its plant, so a pickup reach that is at least the harvest reach + 0.3 collects
## everything a standing player harvests. The Power Cutter (1.85) needs the Rake (2.3) or better; the Combine (2.25) needs the Vacuum
## (3.0); the Sickle (1.6) with the bare hand (1.5) leaves some ears for the player to walk to -- that mismatch IS the bottleneck the
## player sees (waiting ears on the ground), never a lock (the ears are drawn and reachable by walking).
const TOOL_SLOTS := ["harvest", "pickup"]
## Step 23 ladder (the owner's exact order): Hand -> Pitchfork -> Rake -> Knife -> Boomerang -> Vacuum Cleaner -> Grenade Launcher -> Cannon ->
## Laser Cannon -> Airstrike -> Giant Bomb. ROLE CONTRACT [confirmed]: Rake and Vacuum are COLLECTION-only (slot "pickup": they only move existing
## drops into the basket, never cut); every other tool is HARVEST-only (slot "harvest": cut standing plants into real drops, never pick up).
## The hand does both through its two baseline schedulers. `tier` orders a slot; a newly bought tool auto-equips only its own slot.
## `pattern` = the spatial footprint that picks the plants of one action (Sim._expand_pattern): bounded by the harvest_amount stat and
## PATTERN_MAX_TARGETS, only real standing plants, stable order. Fictional farm gadgets only. All numbers [draft]; prices in cents. Step 24 re-priced the ladder from
## measured throughput (tools/throughput_curve.gd), and 0.1.14 again from WHEN each tool arrives (tools/balance/pace.gd): the last three used
## to come as the last farm ended, and the laser and the airstrike collected less than the cannon before them. A migrated save keeps every tool it owned (it paid the OLD, higher price; see LEGACY_TOOLS).
const TOOLS := [
	{"id": "pitchfork", "name": "Pitchfork", "slot": "harvest", "tier": 1, "price": 10000, "look": "pitchfork", "pattern": {"kind": "poke"},
		"mods": {"harvest_range": 0.45, "harvest_speed": 0.25, "harvest_amount": 2}},
	{"id": "rake", "name": "Rake", "slot": "pickup", "tier": 1, "price": 15000, "look": "rake", "pattern": {"kind": "fan"},
		"mods": {"pickup_range": 0.8, "pickup_speed": 0.25, "pickup_amount": 1}},
	{"id": "knife", "name": "Knife", "slot": "harvest", "tier": 2, "price": 45000, "look": "knife", "pattern": {"kind": "arc"},
		"mods": {"harvest_range": 0.7, "harvest_speed": 0.75, "harvest_amount": 2, "harvest_damage": 1}},
	{"id": "boomerang", "name": "Boomerang", "slot": "harvest", "tier": 3, "price": 80000, "look": "boomerang", "pattern": {"kind": "boomerang", "back_ticks": 9},
		"mods": {"harvest_range": 1.0, "harvest_speed": 0.75, "harvest_amount": 3, "harvest_damage": 1}},
	{"id": "vacuum", "name": "Vacuum Cleaner", "slot": "pickup", "tier": 2, "price": 150000, "look": "vacuum", "pattern": {"kind": "cone"},
		"mods": {"pickup_range": 2.4, "pickup_speed": 2.0, "pickup_amount": 12}},
	{"id": "grenade", "name": "Grenade Launcher", "slot": "harvest", "tier": 4, "price": 300000, "look": "grenade", "pattern": {"kind": "burst", "radius": 1.6},
		"mods": {"harvest_range": 1.1, "harvest_speed": 1.0, "harvest_amount": 8, "harvest_damage": 2}},
	{"id": "cannon", "name": "Cannon", "slot": "harvest", "tier": 5, "price": 600000, "look": "cannon", "pattern": {"kind": "burst", "radius": 2.2},
		"mods": {"harvest_range": 1.4, "harvest_speed": 1.0, "harvest_amount": 14, "harvest_damage": 3}},
	{"id": "laser", "name": "Laser Cannon", "slot": "harvest", "tier": 6, "price": 1000000, "look": "laser", "pattern": {"kind": "line", "width": 1.3},
		"mods": {"harvest_range": 2.0, "harvest_speed": 2.0, "harvest_amount": 32, "harvest_damage": 3}},
	{"id": "airstrike", "name": "Airstrike", "slot": "harvest", "tier": 7, "price": 1700000, "look": "airstrike", "pattern": {"kind": "strike", "radius": 1.5, "spread": 2.0},
		"mods": {"harvest_range": 2.6, "harvest_speed": 1.5, "harvest_amount": 40, "harvest_damage": 4}},
	{"id": "giant_bomb", "name": "Giant Bomb", "slot": "harvest", "tier": 8, "price": 3000000, "look": "bomb", "pattern": {"kind": "wave", "radius": 4.0},
		"mods": {"harvest_range": 3.2, "harvest_speed": 1.0, "harvest_amount": 46, "harvest_damage": 6}},
]
## Pre-ladder tool ids -> the ladder tool of the same slot (the tool and its slot are kept; nothing is repurchased; the old price paid is at least the new one).
const LEGACY_TOOLS := {"sickle": "pitchfork", "power_cutter": "knife", "corn_vacuum": "vacuum", "combine": "grenade"}
const PATTERN_MAX_TARGETS := 48
## Stats that are not upgrades but equipment can still modify (their base lives here: one source).
const EXTRA_STATS := {"harvest_range": HARVEST_RANGE, "pickup_range": PICKUP_RANGE}

## Golden Corn (Step 13/14): a BONUS on an existing crop, never a replacement. Exactly one plant in every block of `period` plant ids is
## golden, at a position inside its block that depends only on (area seed, block): stable, discoverable (drawn gold), the same after
## any reload, never random per play, and a guaranteed count (count / period) -- the safety net is the construction itself. Harvesting
## it drops its normal ear (area accounting unchanged) AND one golden ear, which goes to a separate inventory (no capacity, no sale).
## Every `milestone_every` corn picked in an area also grants one golden, exactly once per (area, k). [draft] all numbers.
## Legendary Golden Corn (Step 21): EXACTLY `cap` units in a whole playthrough, never respawning. [draft] allocation: tutorial 0, farm_1 3,
## farm_2 2, farm_3 2, farm_4 3 (hand-made farms, one source plant each, spread over thirds of the area's plant ids so the first is early
## and the last late), the Frontier 5 (aggregate harvest crossing fixed corn indices). 3+2+2+3+5 = 15. Keyed by area id.
const GOLDEN := {"cap": 15, "salt": 7717, "slots": {1: 3, 2: 2, 3: 2, 4: 3}, "frontier": 5}
## Talent tree (Step 22) [draft all numbers]: 10 rule-changing nodes, costs 1-4, total 26 > the 15 lifetime golden corn, so no build buys all of it.
## `req` = prerequisites (all must be learned first); col/row place the card (columns: logistics 0, economy 1, manual power 2, automation 3).
## None of them creates, duplicates or raises golden corn, and the popcorn line (Factory Key / Seasoning) is no longer a talent: it opens with
## progression (see Sim.processor_active / seasoning_on). Every effect is bounded per tick and never recurses.
const TALENTS := [
	{"id": "overkill", "name": "Overkill", "cost": 1, "col": 2, "row": 0, "req": [], "text": "excess damage spills on 2 neighbours"},
	{"id": "chain", "name": "Chain Harvest", "cost": 2, "col": 2, "row": 1, "req": ["overkill"], "text": "each cut also hits 1 more plant"},
	{"id": "shockwave", "name": "Shockwave", "cost": 3, "col": 2, "row": 2, "req": ["chain"], "text": "every 8th swing hits all in reach"},
	{"id": "magnet", "name": "Corn Magnet", "cost": 2, "col": 0, "row": 0, "req": [], "text": "ears drift toward you"},
	{"id": "bottomless", "name": "Deep Basket", "cost": 3, "col": 0, "row": 1, "req": ["magnet"], "text": "basket holds +60 ears"},
	{"id": "critical", "name": "Critical Sale", "cost": 2, "col": 1, "row": 0, "req": [], "text": "every 5th sale pays double"},
	{"id": "pop_mastery", "name": "Pop Mastery", "cost": 3, "col": 1, "row": 1, "req": ["critical"], "text": "popcorn pays +30% (no extra corn)"},
	{"id": "parallel", "name": "Parallel Pans", "cost": 3, "col": 1, "row": 2, "req": ["pop_mastery"], "text": "popcorn stages run 40% faster"},
	{"id": "overclock", "name": "Overclock", "cost": 3, "col": 3, "row": 0, "req": [], "text": "robots swing, pick and walk 25% faster"},
	{"id": "finale", "name": "Grand Finale", "cost": 4, "col": 3, "row": 2, "req": ["shockwave", "overclock"], "text": "every 20th swing: double hit on 12 plants"},
]
const CHAIN_RANGE := 1.6
const SHOCK_EVERY := 8
const SHOCK_MAX_TARGETS := 8
const FINALE_EVERY := 20
const FINALE_MAX_TARGETS := 12
const DEEP_BASKET_BONUS := 60
const POP_MASTERY_PCT := 130            # the processor's product prices x130% (applied to the PRICE only: never creates corn)
const PARALLEL_PCT := 60                # processor stage time x60%
const OVERCLOCK_PCT := 125              # robot rates x125%
## The popcorn processor (Step 15): one fixed site beside each farm's sell crate, usable once the Factory Key talent is learned. Everything
## here is balance DATA [draft]; nothing is hard-coded elsewhere. Quantities are integers; 1 corn -> 1 popcorn -> 1 seasoned (explicit
## 1:1 ratios, so raw-equivalent conservation is exact: nothing is created or lost). Prices are a PERCENT of the current corn unit price,
## so a better Corn Price upgrade lifts every route and the products stay worth more per ear but are limited by throughput (one ear per
## `pop_ticks` / `sea_ticks`), which is what makes selling raw corn a real choice and not a mistake.
const PROCESSOR := {
	"offset": Vector2(-6.0, 0.6), "range": 2.3,
	"cap_in": 20, "cap_pop": 20, "cap_sea": 20, "hold_cap": 60,
	"pop_ticks": 45, "sea_ticks": 60, "xfer_ticks": 3,
	"corn_per_popcorn": 1, "popcorn_per_seasoned": 1,
	"popcorn_pct": 150, "seasoned_pct": 240,
}
## Robots (Step 16) [draft]: three independent roles per area, each with its own data-driven upgrades (value = base + step x level).
## cost / cost_growth: hiring the n-th robot of a role in an area costs cost x growth^n. Upgrades apply to every robot of the role.
const ROBOTS := {
	"harvester": {"name": "Harvester", "max": 2, "cost": 4000, "cost_growth": 2.0, "ups": [
		{"id": "move", "name": "Move", "base": 2.0, "step": 0.4, "max_level": 8, "cost": 700, "growth": 1.5},
		{"id": "speed", "name": "Swing", "base": 0.7, "step": 0.12, "max_level": 8, "cost": 900, "growth": 1.5},
		{"id": "amount", "name": "Amount", "base": 1.0, "step": 1.0, "max_level": 3, "cost": 2500, "growth": 2.0},
		{"id": "damage", "name": "Damage", "base": 1.0, "step": 1.0, "max_level": 3, "cost": 1500, "growth": 1.9}]},
	"collector": {"name": "Collector", "max": 2, "cost": 3000, "cost_growth": 2.0, "ups": [
		{"id": "move", "name": "Move", "base": 2.2, "step": 0.4, "max_level": 8, "cost": 600, "growth": 1.5},
		{"id": "range", "name": "Range", "base": 0.9, "step": 0.2, "max_level": 6, "cost": 800, "growth": 1.5},
		{"id": "speed", "name": "Pick", "base": 0.8, "step": 0.15, "max_level": 8, "cost": 800, "growth": 1.5},
		{"id": "amount", "name": "Amount", "base": 1.0, "step": 1.0, "max_level": 3, "cost": 1800, "growth": 1.9},
		{"id": "storage", "name": "Storage", "base": 6.0, "step": 4.0, "max_level": 6, "cost": 1000, "growth": 1.6}]},
	"hauler": {"name": "Hauler", "max": 1, "cost": 3500, "cost_growth": 2.0, "ups": [
		{"id": "move", "name": "Move", "base": 2.6, "step": 0.5, "max_level": 8, "cost": 700, "growth": 1.5},
		{"id": "capacity", "name": "Crates", "base": 1.0, "step": 1.0, "max_level": 5, "cost": 1200, "growth": 1.7},
		{"id": "loading", "name": "Loading", "base": 0.8, "step": 0.4, "max_level": 6, "cost": 900, "growth": 1.5}]},
}
const ROBOT_COLORS := {"harvester": Color(0.25, 0.5, 0.95), "collector": Color(0.3, 0.75, 0.35), "hauler": Color(0.95, 0.6, 0.15)}
## The Frontier (Step 17) [draft]: the aggregated late game. `teams` crews (each = one harvester + collector + hauler at the robots' own
## upgrade levels) x 4^fleet robots per crew, in aggregate. team/fleet price = cost x growth^n (cents). `batch` = one pallet = one sale
## transaction. `trip_tiles` / `travel_per_plant` are the individual robots' measured distances, so the aggregate matches them.
const FRONTIER := {"unlock_area": "farm_1", "teams_max": 8, "team_cost": 30000, "team_growth": 1.7,
	"fleet_max": 16, "fleet_base": 4, "fleet_cost": 500000, "fleet_growth": 5.0,
	"batch": 80, "buf_per_team": 200, "trip_tiles": 14.0, "travel_per_plant": 1.2, "reward_regions": 100}
const CRATE_SIZE := 8                    # a full crate; a PARTIAL crate is packed after PARTIAL_WAIT_TICKS without new corn
const PARTIAL_WAIT_TICKS := 60
const DEPOT_MAX_CRATES := 10
const DEPOT_LOOSE_MAX := 40
const ROBOT_DEPOT_OFFSET := Vector2(0.0, 2.6)
const ROBOT_RADIUS := 0.25
const ROBOT_REACH := 0.9
const ROBOT_SEARCH := 8.0
const ROBOT_STUCK_TICKS := 45
const ROBOT_GROUND_CAP := 60             # harvesters pause when this many loose ears already lie in their area (backpressure: no unbounded piles, no unbounded save)
const ROBOT_SKIP_TICKS := 900            # a target a robot gave up on is not picked again by it for 30 s
const HAULER_FETCH_MIN := 4              # the hauler fetches products from an otherwise idle machine once this many are waiting
const HAULER_BAG := 40
static func robot_period(_role: String, rate_per_s: float) -> int:
	return maxi(MIN_ACTION_TICKS, int(round(float(TICK_RATE) / maxf(rate_per_s, 0.05))))

const OVERKILL_MAX_TARGETS := 2
const OVERKILL_RANGE := 1.25
const MAGNET_RANGE := 2.9
const MAGNET_STEP := 0.2
const MAGNET_MAX_PER_TICK := 6
const CRIT_EVERY := 5
const CRIT_MULT := 2

## Where an area's processor stands (its sell crate plus the offset), or the zero vector for an area without a crate.
static func processor_site(area: String) -> Vector2:
	var a: Dictionary = AREAS[area]
	return (a["sell"]["pos"] as Vector2) + (PROCESSOR["offset"] as Vector2) if a.has("sell") else Vector2.ZERO


## Hard bounds on what a stat may become, whatever the levels or (later) equipment and talents add. [draft]
## Movement is clamped so the camera stays readable and a step never overshoots a wall or a gate; cooldowns can
## never reach zero (a period is at least MIN_ACTION_TICKS ticks).
const MOVE_SPEED_MAX := 6.0
const MIN_ACTION_TICKS := 6          # 5 actions a second at most; a swing needs HARVEST_HIT_DELAY_TICKS (5) to land

# --- Feedback ------------------------------------------------------------------------
## World units between two footfalls (two per walk cycle of four frames).
const FOOTFALL_UNITS := 0.84
## Presentation budgets: what the feedback layer may have alive at once. Past a
## budget, effects are merged or dropped, never queued without bound.
const FX_MAX_POPUPS := 10
const FX_MAX_FLIGHTS := 24
const FX_MAX_WOBBLES := 8
## A popup within this many seconds and this many view px of a live one adds to it.
const FX_COALESCE_SEC := 0.30
const FX_COALESCE_PX := 40.0

# --- State, numbers and save -------------------------------------------------------------
## Money is signed 64-bit integer CENTS. The ceiling leaves a 2x margin under int64
## and is far above anything the economy can reach: one trillion units at $10,000
## each is 10^18 cents. An add past it is refused, never wrapped. [draft]
const MONEY_MAX := 4_000_000_000_000_000_000
## The save format. SCHEMA changes when the shape of the file changes; GENERATOR
## changes when the world generator would place plants differently (a saved
## game from another generator would put stumps on the wrong plants, so it is
## refused rather than guessed at).
const SAVE_SCHEMA := 12           # 2 = partial plant HP + the tutorial bank (Step 08); 3 = key + gate + completed areas (Step 09); 4 = owned/equipped tools (Step 12); 5 = cleared areas (Step 13); 6 = golden corn + talents (Step 14); 7 = popcorn processors (Step 15); 8 = robots, depots and crates (Step 16); 9 = the Frontier (Step 17); 10 = golden corn capped at 15 (Step 21); 11 = talent tree, the popcorn line is no longer a talent (Step 22); 12 = the Step 23 tool ladder (old tool ids mapped). Older files migrate on load
const GENERATOR_VERSION := 1
const SAVE_FILE := "user://quadrillion_corn_save.json"
const AUTOSAVE_SECONDS := 30.0


## The area an `area << 40 | i` plant uid belongs to ("" if none).
static func area_name_of_uid(uid: int) -> String:
	var id: int = uid >> 40
	for name in AREAS:
		if int(AREAS[name]["id"]) == id:
			return name
	return ""
