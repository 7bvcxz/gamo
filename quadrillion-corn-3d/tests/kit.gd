extends SceneTree
## What every test of the rules begins with. A test extends this, calls ok() and ends with done(); an error in the middle ends a function and
## not the script, so done() also asks that every part said it had run to its end.
const Rules := preload("res://src/rules.gd")
const Save := preload("res://src/save.gd")
var _scratch := _only_in_scratch()
var failures := 0
var checks := 0
var _parts: Array[String] = []

func ok(condition: bool, what: String) -> void:
	checks += 1
	failures += 0 if condition else 1
	print("%s %s" % ["ok" if condition else "FAIL", what])

func rows() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))

func fresh(luck_seed := 1, change := Callable()) -> RefCounted:
	var r := Rules.new()
	var data := rows()
	data["player"]["popcorn"] = 1000000    # nor how many popcorn are carried (#280)
	data["player"]["carry"] = 1000000      # a bag without a bound: these tests are about something else. What it holds (#266) is tests/test_carry.gd's
	if change.is_valid():
		change.call(data)
	r.begin(data, luck_seed)
	return r

## The world that is published, for fresh(): the regions with their fences. `let_out` after it: as if the enclosure a farm begins in (#265) had been opened long ago.
func regions_world(d: Dictionary) -> void:
	d["world"]["layout"] = "regions"
	d["world_plan"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	d["robot_ways"] = JSON.parse_string(FileAccess.get_file_as_string("res://data/robot_ways.json"))

func let_out(r: RefCounted) -> RefCounted:
	r.pen_at = r.PEN_GONE
	return r

func want(more := {}) -> Dictionary:
	var w: Dictionary = Rules.NOTHING.duplicate()
	w.merge(more, true)
	return w

func steps(r: RefCounted, n: int, more := {}) -> void:
	var w := want(more)
	for i in n:
		r.step(w)

## The kinds of the news since a count, in order.
func told(r: RefCounted, since := 0) -> Array:
	return r.news.filter(func(n: Dictionary) -> bool: return int(n["seq"]) > since).map(func(n: Dictionary) -> String: return n["kind"])

## Put the player before one plant, looking at it from the south.
func stand_before(r: RefCounted, id: int, gap := 0.9) -> void:
	var at: Vector2 = r.field.centre(id)
	r.pos = Vector3(at.x, 0.0, at.y + gap)
	r.going = Vector2.ZERO
	r.yaw = 0.0
	r.pitch = 0.0

## The plant at the edge of the hub that is straight ahead of where a game begins.
func front(r: RefCounted) -> int:
	var c: int = r.field.at(r.place())
	while not r.field.standing(c):
		c -= r.field.grid
	return c

## A place before a building of the hub, so far from its middle: where it stands is the data's to say, and it has moved before.
func beside(r: RefCounted, id: String, gap := 1.8) -> Vector3:
	return Vector3(float(r.data[id]["x"]), 0.0, float(r.data[id]["z"]) + gap)

func part(name: String) -> void:
	_parts.append(name)

func done(name: String, parts: Array) -> void:
	for p in parts:
		ok(p in _parts, "the part '%s' ran to its end" % p)
	print("%s %s (%d checks)" % ["PASS" if failures == 0 else "FAILED", name, checks])
	quit(mini(failures, 100))

## A test writes saves. Godot takes no XDG_DATA_HOME that is not an absolute path and uses the player's own folder then, without a word: twelve runs
## of a QA wrote test farms over the desktop game's first slot (#298). A test that finds itself there ends before it has written anything.
static func _only_in_scratch() -> bool:
	var home := OS.get_environment("HOME")
	if home != "" and OS.get_user_data_dir().begins_with(home.path_join(".local/share")):
		printerr("FAIL this test would write into the player's own saves (%s): give an absolute XDG_DATA_HOME" % OS.get_user_data_dir())
		OS.kill(OS.get_process_id())
	return true
