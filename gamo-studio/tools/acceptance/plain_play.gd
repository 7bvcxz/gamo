extends SceneTree
## A route of a game played in the engine's own loop, with no runner of Studio in it: the game as a player runs it, frame by frame, given
## the same presses at the same frames. The state every N frames, read through the game's adapter, goes to a file. Against a session of
## the same route it says whether Studio's clock is that loop (Step 30; Motorio has its own, for keys and a seeded world). On a scratch
## copy of the game with a scratch XDG folder, never the player's:
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path <copy> --script <abs>/plain_play.gd -- <plan.json>
## The plan (adopt-30.mjs writes it): {adapter, carry, out, window: [w, h], ticks, every, deferred, events: [[tick, kind, pressed, …]]}.

class Late extends Node:
	var on_end: Callable
	func _process(_delta: float) -> void:
		on_end.call()

class Early extends Node:
	var on_begin: Callable
	func _physics_process(_delta: float) -> void:
		on_begin.call()

var plan: Dictionary
var game: Node
var adapter: RefCounted
var tick := 0
var at := 0
var hashes: Array = []
var t0 := 0

func _initialize() -> void:
	plan = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	_size()

func _size() -> void:
	var want := Vector2i(int(plan["window"][0]), int(plan["window"][1]))
	if root.size != want:
		root.size = want

## The scene comes in at the start of an iteration, before the nodes' physics step, as the engine's own first scene does.
func _physics_process(_delta: float) -> bool:
	if game == null:
		_size()               # the engine gives a headless window its own size once, on the first frame
		_begin()
	return false

func _begin() -> void:
	game = load(String(ProjectSettings.get_setting("application/run/main_scene"))).instantiate()
	root.add_child(game)
	current_scene = game
	adapter = load(String(plan["adapter"])).new()
	adapter.attach(game, {"mode": "step", "carry": load(String(plan["carry"]))})
	var late := Late.new()
	late.process_priority = 1 << 20
	late.process_mode = Node.PROCESS_MODE_ALWAYS
	late.on_end = (func() -> void: _end_of_frame.call_deferred()) if bool(plan.get("deferred", false)) else _end_of_frame
	root.add_child(late)
	var early := Early.new()
	early.process_physics_priority = -(1 << 20)
	early.process_mode = Node.PROCESS_MODE_ALWAYS
	early.on_begin = func() -> void: adapter.before_tick()
	root.add_child(early)
	t0 = Time.get_ticks_usec()
	_deliver(1)

func _deliver(t: int) -> void:
	adapter.before_inputs(t)
	var events: Array = plan["events"]
	while at < events.size() and int(events[at][0]) <= t:
		Input.parse_input_event(_event(events[at]))
		at += 1
	Input.flush_buffered_events()

func _event(e: Array) -> InputEvent:
	var pressed := bool(e[2])
	if String(e[1]) == "key":
		var k := InputEventKey.new()
		k.physical_keycode = OS.find_keycode_from_string(String(e[3]))
		k.keycode = k.physical_keycode
		k.pressed = pressed
		return k
	var to := root.get_final_transform() * Vector2(float(e[3]), float(e[4]))
	var by := root.get_final_transform().basis_xform(Vector2(float(e[5]), float(e[6])))
	var moved := by != Vector2.ZERO or (e.size() > 8 and bool(e[8]))
	if String(e[1]) == "mouse":
		if moved:
			var mm := InputEventMouseMotion.new()
			mm.position = to
			mm.global_position = to
			mm.relative = by
			mm.button_mask = MOUSE_BUTTON_MASK_LEFT
			return mm
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.position = to
		m.global_position = to
		m.pressed = pressed
		m.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		return m
	if moved:
		var d := InputEventScreenDrag.new()
		d.index = int(e[7])
		d.position = to
		d.relative = by
		return d
	var t := InputEventScreenTouch.new()
	t.index = int(e[7])
	t.position = to
	t.pressed = pressed
	return t

func _end_of_frame() -> void:
	tick += 1
	if tick % int(plan["every"]) == 0 or tick == int(plan["ticks"]):
		var row := {"tick": tick, "clock": adapter.clock(), "sha256": adapter.state_hash()}
		if bool(plan.get("states", false)):
			row["state"] = JSON.parse_string(JSON.stringify(adapter.project("all"), "", true, true))
		hashes.append(row)
	if tick >= int(plan["ticks"]):
		var f := FileAccess.open(String(plan["out"]), FileAccess.WRITE)
		f.store_string(JSON.stringify({"version": ProjectSettings.get_setting("application/config/version", ""), "ticks": tick, "wall_ms": (Time.get_ticks_usec() - t0) / 1000, "hashes": hashes}, " "))
		f.close()
		quit()
		return
	_deliver(tick + 1)
