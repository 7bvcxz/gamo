extends RefCounted
## The authoritative state of the game. No drawing, no input devices, no nodes:
## a headless test can play a whole session through it.
##
## Commands go in (`set_move`), `step()` advances one fixed tick, events come out
## (`drain_events`), and the views read plain accessors. Nothing outside this
## file writes to it.

const Defs = preload("res://scripts/Defs.gd")

var tick: int = 0
var pos: Vector2 = Vector2.ZERO
var _move: Vector2 = Vector2.ZERO
var _events: Array = []


## `dir` is any vector; its length is the analog strength, clamped to 1 so a
## diagonal is never faster than a straight line.
func set_move(dir: Vector2) -> void:
	_move = dir.limit_length(1.0)


func step() -> void:
	tick += 1
	if _move != Vector2.ZERO:
		pos += _move * Defs.PLAYER_SPEED * Defs.TICK


func seconds() -> float:
	return float(tick) * Defs.TICK


func drain_events() -> Array:
	var out: Array = _events
	_events = []
	return out


## A fingerprint of everything that matters, for determinism tests. Floats are
## quantised first so the number means "same state", not "same bit pattern".
func state_hash() -> int:
	return hash([tick, int(round(pos.x * 1000.0)), int(round(pos.y * 1000.0))])
