extends SceneTree
## Step 27 review corrections, tested on the actual game's Main in a COPY of the game (Godot writes .godot/ into what it
## opens). Each check fails on the adapter before the correction:
## - entity paging by the list's own order (string order repeated and skipped entities);
## - the talent command's `done` on a no-op after talents learned out of alphabetical order;
## - one tap per scene, however often the runner attaches;
## - a turnover of the game's 64-entry log between two reads is reported (a gap), and a new log after a reload is not
##   (the fallback tap, ctx event_tap "telemetry");
## - every read function leaves the game's persisted state as it was.
## Step 28, the clock seam (Main.studio_seam):
## - the mode says who ticks: realtime leaves the game's pacer on and its physics step off; step turns the seam on; back to
##   realtime turns it off and restarts the pacer;
## - under the seam one physics step is exactly one tick; an open upgrade panel holds it exactly when the game's own rule
##   says so (UPGRADE_PANEL_PAUSES), and the adapter's hold() agrees; 300 events dispatched in one frame all reach the
##   adapter (the fallback log keeps 64), in order, with no gap.
## The entities and talents set here are a test fixture in a throwaway copy, never a save.
##   CORN_ADAPTER=/abs/adapter.gd QC_NO_SAVE=1 XDG_DATA_HOME=<scratch> godot --headless --path <copy> --script /abs/adapter_selftest.gd
## Step 28 part 2: the wall-guarded input paths are named for the runner (a mouse after a touch, a press into the reset
## confirmation), and nothing else is.
## Prints `ok`/`FAIL` lines and `SELFTEST <passed>/<total> of 9`; exits with the number of failures. A script error ends a
## function early, so a caller must also require all 8 checks and no SCRIPT ERROR line.

const EXPECTED := 9
var main: Node
var frame := 0
var passed := 0
var total := 0

func ok(c: bool, what: String) -> void:
	total += 1
	if c:
		passed += 1
	print(("ok    " if c else "FAIL  ") + what)

func _initialize() -> void:
	main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)

func _process(_d: float) -> bool:
	frame += 1
	if frame == 3:
		_run()
		print("SELFTEST %d/%d of %d" % [passed, total, EXPECTED])
		quit(EXPECTED - passed)
	return false

## The page order the adapter promises: the kind's place, then the number (computed here, not borrowed from the adapter).
func _key(id: String) -> Array:
	var kind := id.get_slice(":", 0)
	var rest := id.get_slice(":", 1) if id.contains(":") else ""
	# after the things of the field the HUD's buttons, in the order the adapter names them (Step 35)
	return [["player", "drop", "golden", "robot", "ui"].find(kind), ["upgrade", "gear", "close", "settings_done", "world", "settings_en", "settings_ko", "settings_sound", "settings_shake", "settings_reset", "confirm_reset", "confirm_cancel"].find(rest) if kind == "ui" else (int(rest) if rest != "" else -1)]

func _payload_hash() -> String:
	return JSON.stringify((load("res://scripts/SaveStore.gd") as GDScript).call("payload", main.sim), "", true).sha256_text()

func _run() -> void:
	var adapter: RefCounted = (load(OS.get_environment("CORN_ADAPTER")) as GDScript).new()
	adapter.attach(main, {})
	adapter.attach(main, {})
	# taps are counted by what they are (a node holding this adapter), not by name: Godot renames a second
	# "StudioEventTap" child to "@StudioEventTap@2". With the seam the sink is the tap: one Callable, no node
	var taps := 0
	for c in main.get_children():
		if c.get("adapter") == adapter:
			taps += 1
	var sink_ok: bool = main.studio_sink.is_valid() and main.studio_sink.get_object() == adapter
	ok(taps == 0 and sink_ok, "attach twice on one scene: one event tap, the seam's sink (%d tap nodes, sink %s)" % [taps, str(sink_ok)])

	# ---- the mode says who ticks (realtime, as the runner's ctx without a mode, is the game's own pacer)
	var rt0: bool = not main.studio_clock and not main.is_physics_processing()
	adapter.clock_mode("step")
	var st1: bool = main.studio_clock and main.is_physics_processing()
	main._acc = 0.25
	adapter.clock_mode("realtime")
	var rt2: bool = not main.studio_clock and not main.is_physics_processing() and main._acc == 0.0
	adapter.clock_mode("engine-fixed-step")
	var ef3: bool = main.studio_clock and main.is_physics_processing()
	ok(rt0 and st1 and rt2 and ef3, "the clock follows the mode: realtime off (%s), step on (%s), realtime off with the pacer restarted (%s), engine-fixed-step on (%s)" % [str(rt0), str(st1), str(rt2), str(ef3)])

	# ---- under the seam: one physics step, one tick; an open panel holds it; a burst of events reaches the adapter whole
	var k0: int = int(main.sim.tick)
	for i in 5:
		main._physics_process(1.0 / 30.0)
	var k1: int = int(main.sim.tick)
	# the open upgrade panel holds the clock only where the game says so (Defs.UPGRADE_PANEL_PAUSES; false in v0.1.13):
	# the seam and the adapter's hold() must give the same answer as the game's own rule
	var pauses: bool = bool((load("res://scripts/Defs.gd") as Script).get_script_constant_map()["UPGRADE_PANEL_PAUSES"])
	main.hud.set_panel(true)
	var says_held: bool = adapter.hold().has("modal")
	main._physics_process(1.0 / 30.0)
	var k2: int = int(main.sim.tick)
	main.hud.set_panel(false)
	main._dispatch(main.sim.drain_events())
	var n0: int = int(adapter.event_count)
	for i in 300:
		main.sim.emit({"t": "selftest", "n": i})
	main._dispatch(main.sim.drain_events())
	var got: Array = adapter.events_since(n0)
	var in_order := true
	for i in got.size():
		if int(got[i]["data"].get("n", -1)) != i or String(got[i]["kind"]) != "selftest":
			in_order = false
	var gaps: int = (adapter.event_window()["gap_seqs"] as Array).size()
	ok(k1 == k0 + 5 and k2 == k1 + (0 if pauses else 1) and says_held == pauses and int(adapter.event_count) == n0 + 300 and got.size() == 300 and in_order and gaps == 0,
		"the seam: 5 physics steps = %d ticks; the open panel (pauses %s): %d tick, hold() says held %s; 300 events in one frame: %d reached the adapter, in order %s, %d gaps" % [k1 - k0, str(pauses), k2 - k1, str(says_held), got.size(), str(in_order), gaps])
	adapter.clock_mode("realtime")

	# ---- reads change nothing: every read function, thirty times, against the game's whole persisted state
	var h0 := _payload_hash()
	var t0: int = int(main.sim.tick)
	for i in 30:
		adapter.project("all"); adapter.project("game"); adapter.project("economy"); adapter.state_hash()
		adapter.event_window(); adapter.events_since(0); adapter.entities("", 0, 200); adapter.entities_after("", "player", 10)
		adapter.entity("player"); adapter.hold(); adapter.clock()
	ok(_payload_hash() == h0 and int(main.sim.tick) == t0, "thirty rounds of every read: the persisted state and the tick unchanged")

	# ---- paging: 150 entities whose ids have one, two and three digits
	var sim = main.sim
	for i in range(1, 151):
		sim.drops.append({"id": i, "area": sim.area, "uid": 900000 + i, "pos": Vector2(1.0, 1.0)})
	var seen := {}
	var dup := 0
	var order_ok := true
	var after := ""
	var prev: Array = []
	for page in 100:
		var r: Dictionary = adapter.entities_after("", after, 7)
		if (r["items"] as Array).is_empty():
			break
		for it in r["items"]:
			var id := String(it["id"])
			if seen.has(id):
				dup += 1
			seen[id] = true
			var k: Array = _key(id)
			if not prev.is_empty() and not (k[0] > prev[0] or (k[0] == prev[0] and k[1] > prev[1])):
				order_ok = false
			prev = k
			after = id
	var total_ids: int = int(adapter.entities("", 0, 1)["total"])
	var unknown: Array = seen.keys().filter(func(id: String) -> bool: return _key(id)[0] < 0 or (id.begins_with("ui:") and _key(id)[1] < 0))
	ok(unknown.is_empty(), "every id that the adapter pages is one this test knows the place of %s" % str(unknown))
	ok(dup == 0 and seen.size() == total_ids and order_ok, "paging seven at a time: %d ids, %d duplicates, all %d reached, in order %s" % [seen.size(), dup, total_ids, str(order_ok)])
	for i in 150:
		sim.drops.pop_back()

	# ---- talent: learned out of alphabetical order, then a no-op
	sim.golden = 5
	sim.golden_earned = 5
	var a: Dictionary = adapter.command("talent", {"id": "overkill"})
	var b: Dictionary = adapter.command("talent", {"id": "magnet"})
	var learned: Array = sim.talents.keys()
	var c: Dictionary = adapter.command("talent", {"id": "no_such_talent"})
	ok(bool(a["done"]) and bool(b["done"]) and String(c.get("error", "")) == "E_SCHEMA" and not c.has("done") and sim.talents.keys() == learned,
		"talent: overkill, then magnet, done; an unknown talent is refused by name and changes nothing (%s)" % str(c.get("error", c)))

	# ---- the wall-guarded input paths (Step 28 part 2): a mouse after a touch, a press into the reset confirmation
	var tap := {"kind": "touch", "pressed": true}
	var click := {"kind": "mouse", "pressed": true}
	var w0 := [adapter.wall_guarded_input(tap), adapter.wall_guarded_input(click)]
	main.hud.last_touch_msec = Time.get_ticks_msec()
	var w1 := [adapter.wall_guarded_input(tap), adapter.wall_guarded_input(click)]
	main.hud.last_touch_msec = -100000
	main.hud.confirm_open = true
	var w2 := [adapter.wall_guarded_input(tap), adapter.wall_guarded_input({"kind": "mouse", "pressed": false}), adapter.wall_guarded_input({"kind": "key", "pressed": true})]
	main.hud.confirm_open = false
	ok(w0[0] == "" and w0[1] == "" and w1[0] == "" and w1[1].contains("750 ms") and w2[0].contains("450 ms") and w2[1] == "" and w2[2] == "", "wall-guarded input: none at first; a mouse after a touch (%s); a press into the confirmation (%s); its release and a key are not" % [str(w1[1] != ""), str(w2[0] != "")])

	# ---- the fallback tap (the game's telemetry log): its turnover between two reads is a gap; a new log (a reloaded scene)
	# is not. A second adapter, told to use the log, on a second Main (the first one's sink stays the first adapter's)
	var main2: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main2)
	var fb: RefCounted = (load(OS.get_environment("CORN_ADAPTER")) as GDScript).new()
	fb.attach(main2, {"event_tap": "telemetry"})
	fb.attach(main2, {"event_tap": "telemetry"})
	var fb_taps := 0
	for ch in main2.get_children():
		if ch.get("adapter") == fb:
			fb_taps += 1
	fb.event_window()
	var g0: int = (fb.event_window()["gap_seqs"] as Array).size()
	for i in 10:
		main2.dbg.note("event:selftest", {"i": i})
	var g1: int = (fb.event_window()["gap_seqs"] as Array).size()
	for i in 100:
		main2.dbg.note("event:selftest", {"i": i})
	var g2: int = (fb.event_window()["gap_seqs"] as Array).size()
	main2.dbg.ev_log = []
	for i in 3:
		main2.dbg.note("event:selftest", {"i": i})
	var g3: int = (fb.event_window()["gap_seqs"] as Array).size()
	ok(fb_taps == 1 and g1 == g0 and g2 == g0 + 1 and g3 == g2, "the fallback log: one tap (%d); its turnover is one reported gap; ten new entries and a new log are none (%d, %d, %d, %d)" % [fb_taps, g0, g1, g2, g3])
