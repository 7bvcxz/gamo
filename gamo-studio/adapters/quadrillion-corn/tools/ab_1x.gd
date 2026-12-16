extends SceneTree
## Step 27, the 1x A/B. Quadrillion Corn's own Main scene runs at 1x with its clock pinned to exactly one simulation tick a
## frame, with the same scripted input, with or without the Studio adapter attached. The pin is a node that runs before Main
## and sets its wall-clock accumulator; the game's rules are untouched.
## It prints the game's persisted state (SaveStore.payload, everything a save holds) hashed at checkpoints, and saves the last
## rendered frame.
## Run it on a COPY of the game, never on the checkout: Godot writes .godot/ into the project it opens.
##   AB_FRAMES=1800 AB_SCRIPT=walk AB_PNG=/abs/out.png [AB_ADAPTER=/abs/adapter.gd] QC_NO_SAVE=1 XDG_DATA_HOME=<scratch> \
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --audio-driver Dummy --resolution 1280x720 --fixed-fps 30 \
##     --path <copy> --script /abs/ab_1x.gd
## AB_SEAM=1 (with AB_ADAPTER, Step 28) runs the walk through Studio's clock seam instead of the pin: the adapter attaches in
## step mode, the physics rate is the quantum's (30, as Studio's runner sets it), and Main._physics_process runs one tick per
## physics step; the pin node only feeds the inputs and reads. Its persisted state must equal the pinned production run's.
## AB_PERF_SECONDS=<s> instead runs the game unpinned, at its own realtime clock (as a Studio session does, without --fixed-fps),
## and prints `AB perf frames=… ticks=… dropped=… wall_ms=… median_ms=… p95_ms=…` from the game's own counters.
## Output lines: `AB check <frame> tick=<n> money=<cents> sha256=<hex>`, `AB slips <n>` (frames where the pin did not hold:
## the run is void if not 0), `AB events <n>` (adapter only), `AB png <path>`.
## With the adapter, the game's own telemetry log is also on (Debug.note records every dispatched event; it records, it decides
## nothing) and read every frame by reference: `AB evcheck sink=<n> telemetry=<n> gaps=<n> same=<bool> kinds=<json>` compares
## what the adapter's sink got with what the game itself logged, event by event (tick and kind), by that independent route
## (Step 28 part-1 review F4: a sink that dropped "hit" passed every check, the A/B compared the sink with itself).

## Held actions [first frame, end frame, action]. "walk" goes around and lets the auto-harvest work in between; "idle" holds nothing.
const SCRIPTS := {
	"walk": [[30, 150, "move_right"], [150, 240, "move_down"], [420, 540, "move_left"], [600, 690, "move_up"], [900, 1080, "move_right"], [1200, 1290, "move_down"]],
	"idle": [],
}

var pin: Node = null


class Pin extends Node:
	var main: Node = null
	var adapter: Variant = null
	var adapter_path: String = ""
	var frame: int = 0
	var frames: int = 1800
	var steps: Array = []
	var checks: Array = []
	var tick_usec: int = 0
	var last_tick: int = -1
	var slips: int = 0
	var png: String = ""
	var save_store: Script = null
	var done: bool = false
	var perf_s: float = 0.0
	var perf_t0: int = 0
	var perf_f0: int = 0
	var perf_k0: int = 0
	var perf_d0: int = 0
	var seam: bool = false
	var tele: Array = []              # "tick:kind" of every event the game's own telemetry logged, in order
	var tele_last: Variant = null     # the last log entry taken (by reference), as the adapter's fallback tap reads it
	var tele_ref: Variant = null
	var tele_gaps: int = 0            # the 64-entry log turned over between two reads: the comparison would be incomplete

	## New telemetry entries since the last read: each taken once, found again by reference; a turnover is counted.
	func _pull_tele() -> void:
		var log: Array = main.dbg.ev_log
		if not is_same(log, tele_ref):
			tele_ref = log
			tele_last = null
		var start := 0
		if tele_last != null:
			start = -1
			for i in range(log.size() - 1, -1, -1):
				if is_same(log[i], tele_last):
					start = i + 1
					break
			if start < 0:
				tele_gaps += 1
				start = 0
		for i in range(start, log.size()):
			var k := String(log[i].get("k", ""))
			if k.begins_with("event:"):
				tele.append("%d:%s" % [int(log[i].get("tick", -1)), k.substr(6)])
		if log.size() > 0:
			tele_last = log[log.size() - 1]

	func _process(_d: float) -> void:
		if done or main == null or main.get("sim") == null:
			return
		if adapter_path != "" and adapter == null:
			# exactly as the Studio runner attaches it (sdk/godot/studio/runner.gd): in the first frame with the scene ready,
			# the adapter's attach() on the game's main scene
			adapter = (load(adapter_path) as GDScript).new()
			adapter.attach(main, {"mode": "step"} if seam else {})
			main.dbg.telemetry = true          # the independent route: the game's own log of what it dispatched (F4)
			print("AB adapter attached %s (telemetry %s, studio clock %s, physics rate %d)" % [adapter_path, str(main.dbg.telemetry), str(main.get("studio_clock")), Engine.physics_ticks_per_second])
		if adapter != null:
			_pull_tele()
			# every read function, every frame, as a Studio session calls them (review: the A/B never exercised the
			# reads). They must leave the run identical to the plain one
			adapter.project("all"); adapter.project("game"); adapter.state_hash(); adapter.event_window()
			adapter.events_since(maxi(0, int(adapter.event_count) - 8)); adapter.entities("", 0, 50); adapter.hold(); adapter.clock()
		if perf_s > 0.0:
			_perf()
			return
		var t: int = int(main.sim.tick)
		if last_tick >= 0 and t != last_tick + 1:
			slips += 1
		last_tick = t
		if frame in checks:
			var text: String = JSON.stringify(save_store.call("payload", main.sim), "", true)
			print("AB check %d tick=%d money=%s sha256=%s" % [frame, t, str(main.sim.money), text.sha256_text()])
		if frame >= frames:
			# the last frame: no tick (the accumulator is emptied), Main draws the state of `frames` ticks, then the frame is saved
			done = true
			if not seam:
				main._acc = 0.0
				main._last_usec = Time.get_ticks_usec()
			for a in ["move_left", "move_right", "move_up", "move_down"]:
				Input.action_release(a)
			RenderingServer.frame_post_draw.connect(_save, CONNECT_ONE_SHOT)
			return
		for a in ["move_left", "move_right", "move_up", "move_down"]:
			var held := false
			for s: Array in steps:
				if frame >= int(s[0]) and frame < int(s[1]) and String(s[2]) == a:
					held = true
			if held:
				Input.action_press(a)
			else:
				Input.action_release(a)
		# one tick: Main reads (now - _last_usec) into _acc and steps while _acc >= TICK (the seam: the next physics step ticks)
		if not seam:
			main._acc = 0.0
			main._last_usec = Time.get_ticks_usec() - tick_usec - 20
		frame += 1

	func _perf() -> void:
		var now: int = Time.get_ticks_usec()
		if perf_t0 == 0:
			# counted from the second second: the first one is loading
			if frame < 1 or now - int(get_meta("start", now)) < 1_000_000:
				if not has_meta("start"):
					set_meta("start", now)
				frame += 1
				return
			perf_t0 = now; perf_f0 = int(main.frames); perf_k0 = int(main.sim.tick); perf_d0 = int(main.dropped_ticks)
			return
		if float(now - perf_t0) / 1_000_000.0 < perf_s:
			return
		done = true
		var ms: Array = (main._frame_ms as Array).duplicate()
		ms.sort()
		var med: float = float(ms[ms.size() / 2]) if ms.size() > 0 else -1.0
		var p95: float = float(ms[int(ms.size() * 0.95)]) if ms.size() > 0 else -1.0
		print("AB perf frames=%d ticks=%d dropped=%d wall_ms=%d median_ms=%.2f p95_ms=%.2f adapter=%s events=%d" % [int(main.frames) - perf_f0, int(main.sim.tick) - perf_k0,
			int(main.dropped_ticks) - perf_d0, (now - perf_t0) / 1000, med, p95, str(adapter != null), int(adapter.event_count) if adapter != null else 0])
		get_tree().quit(0)

	func _save() -> void:
		print("AB slips %d" % slips)
		if adapter != null:
			print("AB events %d" % int(adapter.event_count))
			_pull_tele()
			var sink: Array = []
			var kinds := {}
			for e in adapter.events:
				sink.append("%d:%s" % [int(e["tick"]), String(e["kind"])])
				kinds[String(e["kind"])] = int(kinds.get(String(e["kind"]), 0)) + 1
			var complete: bool = int(adapter.event_count) == adapter.events.size()     # the sink's ring held every event
			print("AB evcheck sink=%d telemetry=%d gaps=%d complete=%s same=%s kinds=%s" % [sink.size(), tele.size(), tele_gaps, str(complete), str(sink == tele), JSON.stringify(kinds, "", true)])
		var ps: Vector2 = main.view.player_screen() * main.get_viewport().get_final_transform().get_scale()
		print("AB player_screen %d %d" % [int(ps.x), int(ps.y)])
		var img: Image = get_viewport().get_texture().get_image()
		if png != "":
			img.save_png(png)
			print("AB png %s %dx%d" % [png, img.get_width(), img.get_height()])
		get_tree().quit(0 if slips == 0 else 3)


func _initialize() -> void:
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	pin = Pin.new()
	pin.process_priority = -1000
	pin.frames = int(OS.get_environment("AB_FRAMES")) if OS.get_environment("AB_FRAMES") != "" else 1800
	pin.steps = SCRIPTS[OS.get_environment("AB_SCRIPT") if OS.get_environment("AB_SCRIPT") != "" else "walk"]
	pin.checks = [300, 900, pin.frames]
	pin.png = OS.get_environment("AB_PNG")
	pin.save_store = load("res://scripts/SaveStore.gd") as Script
	var tick: float = float((load("res://scripts/Defs.gd") as Script).get_script_constant_map()["TICK"])
	pin.tick_usec = int(round(tick * 1_000_000.0))
	pin.seam = OS.get_environment("AB_SEAM") == "1"
	if pin.seam:
		Engine.physics_ticks_per_second = int(round(1.0 / tick))     # as Studio's runner does under --fixed-fps 30
	root.add_child(pin)
	root.add_child(main)
	pin.main = main
	pin.adapter_path = OS.get_environment("AB_ADAPTER")
	pin.perf_s = float(OS.get_environment("AB_PERF_SECONDS")) if OS.get_environment("AB_PERF_SECONDS") != "" else 0.0
