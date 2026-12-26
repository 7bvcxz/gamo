extends RefCounted
## How each harvest tool looks while it is used (#192, #193): what is in the hand, how it moves, and where its shot leaves it. One pure
## function of the moment, asked by the farmer's hand (WorldView.HandNode) and by the shots (FxLayer), so the ball leaves the barrel that
## is drawn. Presentation only: the simulation decides what is hit and when.
##
## A swing lands Defs.HARVEST_HIT_DELAY_TICKS after it starts, for every tool. What differs is what is seen around that moment:
##   wind     anticipation. It plays while the previous swing cools down (sim.harvest_cd), so it takes no time from the player
##   strike   0..1 from the start of the swing to the contact tick; whatever flies is at the target at 1, not before and not after
##   rest     0..1 from the contact to the end of the recovery, which is as long as the tool is heavy

const Defs = preload("res://scripts/Defs.gd")
const Anim = preload("res://scripts/Anim.gd")

const CONTACT := float(Defs.HARVEST_HIT_DELAY_TICKS) * Defs.TICK      # seconds from the swing to the hit
const SHOULDER := Vector2(5.0, -36.0)                                 # of the farmer facing right
const ARM_MAX := 40.0                                                 # a hand does not reach four units; the shot does

## wind, recover: seconds. after: how long the shot is still seen once it has landed. kick: recoil in game px.
const LOOK := {
	"hand": {"kind": "reach", "wind": 0.08, "recover": 0.28, "after": 0.0, "kick": 0.0},
	"pitchfork": {"kind": "thrust", "sprite": "tool/pitchfork", "wind": 0.14, "recover": 0.24, "after": 0.0, "kick": 0.0},
	"knife": {"kind": "slash", "sprite": "tool/knife", "wind": 0.10, "recover": 0.18, "after": 0.0, "kick": 0.0},
	"boomerang": {"kind": "throw", "sprite": "tool/boomerang", "wind": 0.14, "recover": 0.22, "after": 0.0, "kick": 0.0},
	"grenade": {"kind": "gun", "sprite": "tool/grenade", "wind": 0.10, "recover": 0.24, "after": 0.30, "kick": 7.0},
	"cannon": {"kind": "stand", "sprite": "tool/cannon", "wind": 0.16, "recover": 0.36, "after": 0.36, "kick": 9.0},
	"laser": {"kind": "stand", "sprite": "tool/laser", "wind": 0.16, "recover": 0.26, "after": 0.20, "kick": 2.0},
	"airstrike": {"kind": "signal", "wind": 0.16, "recover": 0.34, "after": 0.45, "kick": 0.0},
	"giant_bomb": {"kind": "heave", "sprite": "fx/bomb", "wind": 0.16, "recover": 0.38, "after": 0.70, "kick": 0.0},
}


static func of(tool: String) -> Dictionary:
	return LOOK.get(tool, LOOK["hand"])


static func swing_seconds(tool: String) -> float:
	return CONTACT + float(of(tool)["recover"])


## How far the hand is out, 0..1: at the plant on the contact tick, then pulled back.
static func reach_at(tool: String, since: float) -> float:
	if since < CONTACT:
		return Anim.ease_out_cubic(since / CONTACT)
	return 1.0 - Anim.ease_in_out((since - CONTACT) / float(of(tool)["recover"]))


## The farmer's arm and tool, relative to the feet, `dir` = the direction of the plant on the screen (unit length).
##   wind   0..1 anticipation, or 0 while a swing is out          since   seconds since the swing began, -1 = no swing
## -> {"hand": where the hand is, "tool": sprite or "", "xf": its placement, "back": the tool is drawn behind the hand}
static func pose(atlas: RefCounted, tool: String, dir: Vector2, wind: float, since: float, more_reach: float = 0.0, stand_side: float = 0.0) -> Dictionary:
	var k: Dictionary = of(tool)
	var side: float = 1.0 if dir.x >= 0.0 else -1.0
	var shoulder := Vector2(side * SHOULDER.x, SHOULDER.y)
	var on: bool = since >= 0.0
	var reach: float = reach_at(tool, since) if on else 0.0
	var struck: bool = on and since >= CONTACT
	var kick: float = float(k["kick"]) * (1.0 - clampf(since / CONTACT, 0.0, 1.0)) if on else 0.0
	var arm: float = clampf(8.0 + (24.0 + more_reach) * reach - 6.0 * wind, 2.0, ARM_MAX)
	var out: Dictionary = {"hand": shoulder + dir * arm, "tool": "", "xf": Transform2D.IDENTITY}
	match String(k["kind"]):
		"thrust":
			out["tool"] = k["sprite"]
			out["xf"] = atlas.along(k["sprite"], out["hand"], dir)
		"slash":
			# from behind the shoulder, through the plant at the contact, on to the other side
			var a: float = -1.5 * wind if not on else (lerpf(-1.5, 0.0, reach) if not struck else lerpf(1.2, 0.0, reach))
			var d: Vector2 = dir.rotated(a * side)
			out["hand"] = shoulder + d * arm
			out["tool"] = k["sprite"]
			out["xf"] = atlas.along(k["sprite"], out["hand"], d)
		"throw":
			if not on:
				var d2: Vector2 = dir.rotated(-1.9 * side * wind)
				out["hand"] = shoulder + d2 * 16.0
				out["tool"] = k["sprite"]
				out["xf"] = atlas.along(k["sprite"], out["hand"], d2, 0.8)
		"gun":
			out["hand"] = shoulder + dir * (12.0 - kick + 2.0 * wind)
			out["tool"] = k["sprite"]
			out["xf"] = atlas.along(k["sprite"], out["hand"], dir)
		"stand":
			# it is set down beside the farmer: up at once, away again when the work is done
			var up: float = wind if not on else (minf(since / 0.05, 1.0) if not struck else maxf(wind, reach))
			var at_side: float = stand_side if stand_side != 0.0 else side
			out["hand"] = Vector2(at_side * 16.0, -24.0)
			if up > 0.05:
				out["tool"] = k["sprite"]
				out["xf"] = _stand(atlas, k["sprite"], dir, at_side, kick, 0.6 + 0.4 * up)
		"signal":
			out["hand"] = shoulder + Vector2(side * 0.35, -1.0).normalized() * 26.0 * maxf(wind, reach)
		"heave":
			out["hand"] = shoulder + Vector2(side * 0.2, -1.0).normalized() * 24.0 * maxf(wind, reach)
			if not on and wind > 0.0:
				out["tool"] = k["sprite"]
				out["xf"] = atlas.standing(k["sprite"], OVERHEAD + Vector2(0.0, 6.0 * (1.0 - wind)), dir, 0.5 + 0.5 * wind)
	return out


const OVERHEAD := Vector2(0.0, -92.0)          # the foot of the bomb held over the head


## A cannon stands beside the farmer on one side of her and is tipped a little towards a target above or below.
static func _stand(atlas: RefCounted, sprite: String, dir: Vector2, side: float, kick: float, size: float) -> Transform2D:
	var base := Vector2(side * (34.0 - kick), 5.0)
	var xf: Transform2D = atlas.standing(sprite, Vector2.ZERO, Vector2(side, 0.0), size)
	return Transform2D(TILT * side * clampf(dir.y, -1.0, 1.0), base) * xf


const TILT := 0.32                             # radians, for a target straight above or below


## Where the shot leaves the tool as the swing starts, relative to the feet.
static func muzzle(atlas: RefCounted, tool: String, dir: Vector2, stand_side: float = 0.0) -> Vector2:
	var k: Dictionary = of(tool)
	match String(k["kind"]):
		"gun", "stand":
			var side: float = 1.0 if dir.x >= 0.0 else -1.0
			if k["kind"] == "stand":
				return atlas.placed(k["sprite"], _stand(atlas, k["sprite"], dir, stand_side if stand_side != 0.0 else side, 0.0, 1.0))
			return atlas.placed(k["sprite"], atlas.along(k["sprite"], Vector2(side * SHOULDER.x, SHOULDER.y) + dir * 12.0, dir))
		"heave":
			return OVERHEAD
	return Vector2(0.0, -30.0)
