extends RefCounted
## The authoritative state of the game. No drawing, no input devices, no nodes:
## a headless test can play a whole session through it.
##
## Commands go in (`set_move`), `step()` advances one fixed tick, events come out
## (`drain_events`), and the views read plain accessors. Nothing outside this
## file writes to it.

const Defs = preload("res://scripts/Defs.gd")
const World = preload("res://scripts/World.gd")
const Iso = preload("res://scripts/Iso.gd")

var tick: int = 0
var world: World = World.new()
var area: String = "tutorial"
var pos: Vector2 = Vector2.ZERO
var facing_right: bool = true
var walked: float = 0.0   # world units travelled, drives the walk cycle
## Ledger fields the HUD reads. Nothing writes them until Step 08; they exist so the
## HUD binds to the simulation now and not to a stub of its own.
var money: int = 0                      # integer cents
var picked: Dictionary = {}             # area name -> corn picked up from it (credited once)
var carried: int = 0
var capacity: int = Defs.START_CAPACITY
var _move: Vector2 = Vector2.ZERO
var _events: Array = []
var _since_step: float = 0.0


func _init() -> void:
	enter_area("tutorial")


## Puts the player at an area's start. (Area transitions arrive in Step 13.)
func enter_area(name: String) -> void:
	area = name
	pos = Defs.AREAS[name]["start"]
	_move = Vector2.ZERO


## `dir` is a screen direction; its length is the analog strength, clamped to 1
## so a diagonal is never faster than a straight line.
func set_move(dir: Vector2) -> void:
	_move = dir.limit_length(1.0)


func step() -> void:
	tick += 1
	if _move != Vector2.ZERO:
		# The stick is a SCREEN direction (up = away from the camera) and the speed
		# is constant on screen, so a thumb pushed up and a thumb pushed right
		# cover the same number of pixels per second. The step is turned into world
		# units through the camera's inverse (the world is rotated and squashed).
		Iso.load_spec()
		var step: Vector2 = Iso.to_world(_move * (Defs.PLAYER_SPEED * Iso.px_per_unit * Defs.TICK))
		var before: Vector2 = pos
		pos = world.slide(area, pos, step, Defs.PLAYER_RADIUS)
		var moved: float = pos.distance_to(before)
		walked += moved
		_since_step += moved
		if _since_step >= Defs.FOOTFALL_UNITS:
			_since_step -= Defs.FOOTFALL_UNITS      # keep the remainder: no distance is lost
			emit({"t": "step", "pos": pos})
		if absf(_move.x) > 0.05:
			facing_right = _move.x > 0.0


## Plants an area started with (the HUD's total).
func area_total(name: String = "") -> int:
	return int(Defs.AREAS[area if name == "" else name]["count"])


func area_picked(name: String = "") -> int:
	return int(picked.get(area if name == "" else name, 0))


func seconds() -> float:
	return float(tick) * Defs.TICK


## The one way anything happens that the views and the speakers should answer:
## an event with a type `t` and, where it has a place, `pos` (world units). Events
## are facts about what the simulation already did; presentation reads them once
## and never writes back (Step 06: it never delays or duplicates state).
func emit(ev: Dictionary) -> void:
	ev["tick"] = tick
	_events.append(ev)


func drain_events() -> Array:
	var out: Array = _events
	_events = []
	return out


## A fingerprint of everything that matters, for determinism tests. Floats are
## quantised first so the number means "same state", not "same bit pattern".
func state_hash() -> int:
	return hash([tick, area, int(round(pos.x * 1000.0)), int(round(pos.y * 1000.0))])
