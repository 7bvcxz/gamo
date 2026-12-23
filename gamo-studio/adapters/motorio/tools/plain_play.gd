extends SceneTree
## A scenario of Motorio's played in the engine's own loop, with no runner of Studio in it: the game as a player runs it, frame by
## frame, given the same keys at the same frames. The state every 600 frames, read through the adapter's projection, goes to a
## file. Run on two versions of the game it says whether 1x is still the same game; against the scenario's trace, whether Studio's
## clock is that loop. On a scratch copy of the game with a scratch XDG folder, never the player's:
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path <copy> --script <abs>/plain_play.gd -- <abs adapter.gd> <abs scenario.json> <out.json>
const Gen := preload("route_gen.gd")

## The last node of the frame: the tick is over when it runs, and the next one's keys go in, as a player's would between frames.
class Late extends Node:
	var on_end: Callable
	func _process(_delta: float) -> void:
		on_end.call()

## The first node of the frame: after the last picture and before the game's own nodes, where the runner calls the adapter's
## before_tick (it pins the global generator there: what a picture drew from it must reach no tick).
class Early extends Node:
	var on_begin: Callable
	func _physics_process(_delta: float) -> void:
		on_begin.call()

var main: Node2D
var adapter: RefCounted
var board: RefCounted
var down := {}     # tick -> [names pressed]
var up := {}       # tick -> [names let go]
var tick := 0
var last := 0
var hashes: Array = []
var out := ""
var t0 := 0

## The scene comes in at the start of an iteration, before the nodes' physics step, as the engine's own first scene does: added from
## a deferred call it had its first _process without a physics step before it, and her idle clock stood one frame behind for good
## (the re-check of Step 29, N2).
func _physics_process(_delta: float) -> bool:
	if main == null:
		_begin()
	return false

func _begin() -> void:
	var args := OS.get_cmdline_user_args()
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	out = args[2]
	last = int(doc["end"]["max_ticks"])
	for i in doc["inputs"]:
		var n: String = String(i["action"]) if i.has("action") else String(i["gesture"]["key"])
		var t := int(i["tick"])
		down.get_or_add(t, []).append(n)
		up.get_or_add(t + int(i.get("hold_ticks", 1)), []).append(n)
	main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	adapter = load(args[0]).new()
	adapter.attach(main, {"mode": "step"})
	board = Gen.Board.new()
	var late := Late.new()
	late.process_priority = 1 << 20
	late.on_end = _end_of_frame
	root.add_child(late)
	var early := Early.new()
	early.process_physics_priority = -(1 << 20)
	early.on_begin = func() -> void: adapter.before_tick()
	root.add_child(early)
	t0 = Time.get_ticks_usec()
	_deliver(1)

func _deliver(t: int) -> void:
	adapter.before_inputs(t)
	for n in up.get(t, []):
		board._send(n, false)
	for n in down.get(t, []):
		board._send(n, true)

func _end_of_frame() -> void:
	tick += 1
	if tick % 600 == 0 or tick == last:
		hashes.append({"tick": tick, "clock": adapter.clock(), "sha256": adapter.state_hash()})
	if tick >= last:
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify({"version": ProjectSettings.get_setting("application/config/version"), "ticks": tick, "wall_ms": (Time.get_ticks_usec() - t0) / 1000, "hashes": hashes}, " "))
		f.close()
		quit()
		return
	_deliver(tick + 1)
