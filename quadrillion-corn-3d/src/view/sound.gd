extends Node
## What is heard. Each sound follows from the rules' news, as the picture does; nothing here is asked by a rule.
## Every file peaks at PEAK (tools/build_sfx.py), so the loudest moment is known before it is played: a sound that would take all that sound together
## over MOST is played softer, or not at all. A browser plays them past the engine's buses, where no limiter can help.

const PEAK := 0.5
const MOST := 0.85                         # of full scale, for all that sound at once
const VOICES := 12
const FAR := 26.0                          # metres at which a building is hardly heard
## Kind of news -> [files, how loud (of the file's own level), the building it comes from or ""].
const HEARD := {
	"hit": [["blow_1", "blow_2", "blow_3"], 0.42, ""],
	"harvested": [["cut_1", "cut_2"], 0.62, ""],
	"loaded": [["load"], 0.55, "machine"],
	"popped": [["done"], 0.36, "machine"],
	"collected": [["collect"], 0.5, "machine"],
	"sold": [["sale"], 0.5, "stall"],
	"bought": [["buy"], 0.5, ""],
	"got": [["buy"], 0.7, ""],
	"refused": [["no"], 0.5, ""],
	"held": [["tap"], 0.4, ""],
}
const POPS := ["pop_1", "pop_2", "pop_3", "pop_4"]
const POP_EVERY := 5                       # ticks; about three of four are heard, so that it never ticks like a clock

var on := true
var _files: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _loud: PackedFloat32Array = []
var _heard := 0                            # the news already heard
var played: Dictionary = {}                # file -> how often: for tests

func build() -> void:
	for id: String in ["tap"] + POPS:
		_files[id] = load("res://assets/sounds/%s.wav" % id)
	for kind in HEARD:
		for id: String in HEARD[kind][0]:
			_files[id] = load("res://assets/sounds/%s.wav" % id)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
		_loud.append(0.0)

## Nothing that has been is told again: after a save was read, or a new game begun.
func forget(rules: RefCounted) -> void:
	_heard = rules.news_count

func show_tick(rules: RefCounted) -> void:
	if rules.news_count < _heard:
		_heard = 0
	for n in rules.news:
		if int(n["seq"]) > _heard and HEARD.has(String(n["kind"])):
			var row: Array = HEARD[String(n["kind"])]
			var files: Array = row[0]
			play(files[int(n["seq"]) % files.size()], float(row[1]) * _near(rules, row[2]))
	_heard = rules.news_count
	if rules.popping_until != 0 and rules.tick % POP_EVERY == 0:
		var h := hash(int(rules.tick))
		if h & 3 != 0:
			play(POPS[(h >> 4) & 3], (0.16 + 0.02 * ((h >> 8) & 7)) * _near(rules, "machine"))

func _near(rules: RefCounted, building: String) -> float:
	if building == "":
		return 1.0
	var b: Dictionary = rules.data[building]
	return clampf(1.0 - rules.place().distance_to(Vector2(float(b["x"]), float(b["z"]))) / FAR, 0.0, 1.0)

## What all voices together can reach now, of full scale.
func peak() -> float:
	var sum := 0.0
	for i in _voices.size():
		sum += _loud[i] * PEAK if _voices[i].playing else 0.0
	return sum

func play(id: String, loud: float) -> void:
	if not on or loud < 0.02:
		return
	var room := (MOST - peak()) / PEAK
	loud = minf(loud, room)
	if loud < 0.04:
		return
	for i in _voices.size():
		if not _voices[i].playing:
			_loud[i] = loud
			_voices[i].stream = _files[id]
			_voices[i].volume_db = linear_to_db(loud)
			_voices[i].play()
			played[id] = int(played.get(id, 0)) + 1
			return
