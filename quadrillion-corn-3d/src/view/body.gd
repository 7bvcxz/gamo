extends RefCounted
## What the body of the player does, said once for the eye and the ear (#288): a footfall and what it falls on, a landing and from how high, the top of a
## fence under the feet, and what stopped them short. All of it is read from what the rules say of the body; they are asked for nothing and told nothing.
## Names are those of data/feel.json.

const Feel := preload("res://src/view/feel.gd")
const HIGH := 0.87                         # metres: an ordinary jump. A landing is as heavy as the fall is of that
const STOPS := 1.6                         # metres a second lost between two ticks: nobody who lets the keys go stops so fast (45 m/s2 are 0.75)
const AGAIN := 30                          # ticks before one is stopped again
const RUNS := 1.15                         # times as fast as walking: a run

var said: Array = []                       # what of it is of this tick: [its name, how much of it, 0 to 2]
var dip := 0.0                             # metres the eye is lower now, for the tick that was shown last, and
var dip_was := 0.0                         # for the one before
var fast := 0.0                            # 0 walks, 1 runs, as the eye takes it in; and for the tick before
var fast_was := 0.0
var calm := false
var _walked := 0.0
var _since := 0.0                          # metres since the last footfall
var _foot := 0
var _top := -INF                           # the highest of this jump
var _air := false
var _speed := 0.0
var _hit_at := -1000                       # the tick at which something came up through the feet or stopped the body
var _hit := 0.0                            # and how many metres it takes the eye down,
var _hit_from := 0.0                       # from where it was then: a blow while it is still coming up from the last one
var _rising := 0.0
var _stopped_at := -1000

## Nothing that has been is told again: after a save was read, or a new game begun.
func forget(rules: RefCounted) -> void:
	said = []
	dip = 0.0
	dip_was = 0.0
	fast = 0.0
	fast_was = 0.0
	_walked = rules.walked
	_since = 0.0
	_air = false
	_top = -INF
	_speed = rules.going.length()
	_hit_at = -1000
	_stopped_at = -1000
	_rising = rules.rising

func show_tick(rules: RefCounted) -> void:
	said = []
	var speed: float = rules.going.length()
	var air: bool = rules.rising != 0.0 or (_air and _top - rules.pos.y < 0.02 and rules.pos.y - rules.ground(rules.place()) > 0.05)      # (at the top of a jump there is one tick in which one neither rises nor falls)
	var again: bool = _air and rules.rising > _rising + 1.0      # down and off again in the one tick, with the key held: nothing else lifts one who is in the air
	_rising = rules.rising
	if air and not again:
		_top = maxf(_top if _air else -INF, rules.pos.y)
	elif _air:
		var much := clampf((_top - float(rules.pos.y)) / HIGH, 0.0, 2.0)
		var above: float = rules.pos.y - rules.ground(rules.place())
		if much > 0.12:
			said.append(["on_fence" if above > 0.2 else "came_down", much])
			_struck(rules.tick, minf(Feel.eye("dip_m", calm) * much, Feel.eye("dip_most_m", calm)))
		_since = 0.0
		_top = rules.pos.y
	if speed < _speed - STOPS and rules.tick - _stopped_at >= AGAIN:
		_stopped_at = rules.tick
		_since = 0.0                                # (and no footfall right behind it)
		said.append(["bumped_leaves" if in_leaves(rules) else "bumped_wood", clampf((_speed - speed) / 4.6, 0.3, 1.5)])
		_struck(rules.tick, Feel.eye("bump_m", calm))
	if rules.walked < _walked:                     # another farm
		_walked = rules.walked
	if not air:
		_since += rules.walked - _walked
		if _since >= 1.3 + 0.1 * speed:             # longer steps, and more of them, the faster one goes
			_since = 0.0
			_foot += 1
			said.append(["step_" + under(rules), 1.0])
	_walked = rules.walked
	_air = air
	_speed = speed
	var walk: float = float(rules.data["player"]["walk_mps"]) * rules.value("player.walk_pct") / 100.0 * (rules.WHOLE + rules.bonus("walk")) / rules.WHOLE
	fast_was = fast
	fast = move_toward(fast, 1.0 if speed > walk * RUNS else 0.0, 1.0 / Feel.eye("sprint_ticks", false))
	dip_was = dip
	var t: float = (rules.tick - _hit_at) / Feel.eye("dip_ticks", false)
	dip = (lerpf(_hit_from, _hit, sin(PI * 0.5 * t / 0.25)) if t < 0.25 else _hit * (1.0 - smoothstep(0.25, 1.0, t))) if t >= 0.0 and t < 1.0 else 0.0

func _struck(tick: int, down: float) -> void:
	_hit_at = tick
	_hit_from = dip                                 # (still that of the tick before)
	_hit = maxf(dip, down)

## What a foot falls on: "leaves" beside corn that stands, "straw" where it was cut, a "way", or "grass".
static func under(rules: RefCounted) -> String:
	if in_leaves(rules):
		return "leaves"
	var g: int = rules.field.grid
	var on := Vector2i((rules.place() / float(rules.field.cell)).floor()) + Vector2i.ONE * (g / 2)
	if on.x >= 0 and on.y >= 0 and on.x < g and on.y < g and rules.field.cluster_of[on.y * g + on.x] != 0:
		return "straw"
	return "way" if rules.plan != null and rules.plan.in_way(rules.place()) > 0.0 else "grass"

## Whether corn stands within an arm of the player.
static func in_leaves(rules: RefCounted) -> bool:
	return in_leaves_at(rules, rules.place())

static func in_leaves_at(rules: RefCounted, at: Vector2) -> bool:
	var g: int = rules.field.grid
	var on := Vector2i((at / float(rules.field.cell)).floor()) + Vector2i.ONE * (g / 2)
	for y in range(maxi(0, on.y - 1), mini(g, on.y + 2)):
		for x in range(maxi(0, on.x - 1), mini(g, on.x + 2)):
			if rules.field.hp[y * g + x] > 0:
				return true
	return false
