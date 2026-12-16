extends SceneTree
## Step 27 review corrections, tested on the actual game's Main in a COPY of the game (Godot writes .godot/ into what it
## opens). Each check fails on the adapter before the correction:
## - entity paging by the list's own order (string order repeated and skipped entities);
## - the talent command's `done` on a no-op after talents learned out of alphabetical order;
## - one tap per scene, however often the runner attaches;
## - a turnover of the game's 64-entry log between two reads is reported (a gap), and a new log after a reload is not;
## - every read function leaves the game's persisted state as it was.
## The entities and talents set here are a test fixture in a throwaway copy, never a save.
##   CORN_ADAPTER=/abs/adapter.gd QC_NO_SAVE=1 XDG_DATA_HOME=<scratch> godot --headless --path <copy> --script /abs/adapter_selftest.gd
## Prints `ok`/`FAIL` lines and `SELFTEST <passed>/<total> of 5`; exits with the number of failures. A script error ends a
## function early, so a caller must also require all 5 checks and no SCRIPT ERROR line.

const EXPECTED := 5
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
	return [["player", "drop", "golden", "robot"].find(id.get_slice(":", 0)), int(id.get_slice(":", 1)) if id.contains(":") else -1]

func _payload_hash() -> String:
	return JSON.stringify((load("res://scripts/SaveStore.gd") as GDScript).call("payload", main.sim), "", true).sha256_text()

func _run() -> void:
	var adapter: RefCounted = (load(OS.get_environment("CORN_ADAPTER")) as GDScript).new()
	adapter.attach(main, {})
	adapter.attach(main, {})
	# taps are counted by what they are (a node holding this adapter), not by name: Godot renames a second
	# "StudioEventTap" child to "@StudioEventTap@2"
	var taps := 0
	for c in main.get_children():
		if c.get("adapter") == adapter:
			taps += 1
	ok(taps == 1, "attach twice on one scene: one event tap (%d)" % taps)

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
	ok(dup == 0 and seen.size() == total_ids and order_ok, "paging seven at a time: %d ids, %d duplicates, all %d reached, in order %s" % [seen.size(), dup, total_ids, str(order_ok)])
	for i in 150:
		sim.drops.pop_back()

	# ---- talent: learned out of alphabetical order, then a no-op
	sim.golden = 5
	sim.golden_earned = 5
	var a: Dictionary = adapter.command("talent", {"id": "overkill"})
	var b: Dictionary = adapter.command("talent", {"id": "magnet"})
	var c: Dictionary = adapter.command("talent", {"id": "no_such_talent"})
	ok(bool(a["done"]) and bool(b["done"]) and not bool(c["done"]), "talent: overkill, then magnet, done; an unknown talent changes nothing and says so (done %s)" % str(c["done"]))

	# ---- the game's log turning over between two reads is a gap; a new log (a reloaded scene) is not
	adapter.event_window()
	var g0: int = (adapter.event_window()["gap_seqs"] as Array).size()
	for i in 10:
		main.dbg.note("event:selftest", {"i": i})
	var g1: int = (adapter.event_window()["gap_seqs"] as Array).size()
	for i in 100:
		main.dbg.note("event:selftest", {"i": i})
	var g2: int = (adapter.event_window()["gap_seqs"] as Array).size()
	main.dbg.ev_log = []
	for i in 3:
		main.dbg.note("event:selftest", {"i": i})
	var g3: int = (adapter.event_window()["gap_seqs"] as Array).size()
	ok(g1 == g0 and g2 == g0 + 1 and g3 == g2, "the log's turnover is one reported gap; ten new entries and a new log are none (%d, %d, %d, %d)" % [g0, g1, g2, g3])
