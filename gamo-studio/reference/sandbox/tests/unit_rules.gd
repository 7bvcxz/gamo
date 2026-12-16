extends SceneTree
## The reference's own unit test of its pure rules (Step 21, the unit suite): the landmark's place and frame follow
## the tick, and the data loads in its current format. It needs no scene: the rules are functions of the tick.
## Studio runs it in an isolated session copy (qa check unit/rules):
##   godot --headless --path <game> --script res://tests/unit_rules.gd
## It exits with the number of failures. tests/ is left out of the Web export (export_presets.cfg exclude_filter).

var failures := 0

func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		failures += 1
		print("FAIL ", what)

func _init() -> void:
	var main_script: GDScript = load("res://scripts/main.gd")
	var m: Node = main_script.new()
	_check(m.beacon_at(0) == Vector2(20.0, 328.0), "the landmark starts at (20, 328)")
	_check(m.beacon_at(200) == Vector2(20.0, 328.0), "it moves 3 px a tick and wraps every 200 ticks")
	_check(m.beacon_at(10).x - m.beacon_at(9).x == 3.0, "3 px a tick")
	_check(m.beacon_frame(0) == 0 and m.beacon_frame(14) == 0 and m.beacon_frame(15) == 1 and m.beacon_frame(30) == 0, "its frame changes every 15 ticks")
	m.free()
	var f := FileAccess.open("res://data/content.json", FileAccess.READ)
	_check(f != null, "the data file opens")
	if f:
		var doc: Variant = JSON.parse_string(f.get_as_text())
		_check(doc is Dictionary and int((doc as Dictionary).get("format_version", 0)) == 3, "the data is content format 3")
		_check(doc is Dictionary and ((doc as Dictionary).get("levels", []) as Array).size() == 2, "two levels")
	quit(failures)
