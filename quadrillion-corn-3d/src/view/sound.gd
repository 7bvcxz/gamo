extends Node
## What is heard, and what a phone lets the hand feel. Each sound follows from the rules' news, as the picture does; nothing here is asked by a rule.
## Every file peaks at PEAK (tools/build_sfx.py), so the loudest moment is known before it is played: a sound that would take all that sound together
## over MOST is played softer, or not at all. A browser plays them past the engine's buses, where no limiter can help.

const Told := preload("res://src/view/told.gd")
const Flow := preload("res://src/view/flow.gd")
const PEAK := 0.5
const MOST := 0.85                         # of full scale, for all that sound at once
const BRIM := 0.97                         # and with the music, which has its room first (#276): it cannot give way to every blow
const VOICES := 12
const AROUND := 4                          # more of them, for what is heard from where it is, left or right (#283)
const FAR := 26.0                          # metres at which a building is hardly heard
## Kind of news -> [files, how loud (of the file's own level), the building it comes from or ""].
const HEARD := {
	"hit": [["blow_1", "blow_2", "blow_3"], 0.42, ""],
	"harvested": [["cut_1", "cut_2"], 0.62, ""],
	"picked": [["pop_1", "pop_2", "pop_3", "pop_4"], 0.34, ""],
	"called": [["free"], 0.45, ""],
	"robot_rests": [["tap"], 0.5, ""],
	"robot_goes": [["collect"], 0.45, ""],
	"popped": [["done"], 0.36, "machine"],
	"bought": [["buy"], 0.5, ""],
	"got": [["buy"], 0.7, ""],
	"refused": [["no"], 0.5, ""],
	"held": [["tap"], 0.4, ""],
	"shot": [["pop_1", "pop_2", "pop_3", "pop_4"], 0.7, ""],
	"armed": [["load"], 0.5, ""],
	"empty": [["no"], 0.45, ""],
	"full": [["brim"], 0.6, ""],
	"bonk": [["bonk"], 0.6, ""],
	"fired": [["launch"], 0.6, ""],
	"blast": [["boom"], 1.0, ""],
	"cleared": [["feast"], 0.9, ""],
	"gate": [["buy"], 0.8, ""],
	"locked": [["no"], 0.45, ""],
	"found": [["collect"], 0.42, ""],
	"crossed": [["collect"], 0.8, ""],
	"pen_key": [["key_up"], 0.8, ""],
	"pen_locked": [["no"], 0.45, ""],
	"pen_turned": [["unlock"], 0.95, ""],
	"pen_fell": [["plank_1", "plank_2", "plank_3"], 0.72, ""],
	"pen_down": [["free"], 0.85, ""],
}
## What is on its way through the hub (#281) is heard piece by piece as it comes (flow.gd), and not when the rules tell of it: leg -> [files, how loud, where,
## how much higher the last piece of it sounds than the first]. A small run upwards says how much it was before one has read it.
const WAY := {
	"load": [["feed_1", "feed_2", "feed_3"], 0.36, "machine", 1.25],
	"drop": [["pop_1", "pop_2"], 0.22, "machine", 1.0],
	"take": [["pop_2", "pop_3"], 0.42, "machine", 1.5],
	"sell": [["pop_3", "pop_4"], 0.34, "stall", 1.2],
	"pay": [["coin"], 0.40, "stall", 2.0],
}
const KEY_AFTER := 150                    # ticks from a key being made to its sound: with its show (keys.gd WAITS), after the field's feast
## What a blow of a tool adds to the sound of the plants.
const TOOLS := {"rake": ["rake", 0.5], "vacuum": ["suck", 0.42]}
## What a phone does at it, in thousandths of a second: the longest of a tick, and not again before BUZZ_GAP. [초안]
const FELT := {"hit": 9, "harvested": 16, "picked": 7, "bonk": 14, "shot": 12, "refused": 28, "full": 30, "bought": 24, "got": 40, "fired": 36, "blast": 80, "cleared": 140, "locked": 24, "gate": 60, "crossed": 40, "pen_key": 60, "pen_locked": 24, "pen_turned": 50, "pen_fell": 22}
const PATTER := 4                          # ticks from one corn that is heard going into the bag to the next
const BUZZ_GAP := 6                        # ticks
const WIND := [0.07, 0.15]                 # how loud the wind is: in the yard, and in the leaves
const STRIDE := 1.75                       # metres between two footfalls that are heard
const BIRDS := ["bird_1", "bird_2", "bird_3"]
const BIRD_EVERY := 420                    # ticks; in two of three such times one bird is heard somewhere
const POPS := ["pop_1", "pop_2", "pop_3", "pop_4"]
const POP_EVERY := 5                       # ticks; about three of four are heard, so that it never ticks like a clock

var workers: Array = []                    # what works by itself (worker.gd), told by who shows it: heard where it is, by data/voices.json (#283)
var gain := 1.0                            # the player's own: 0 is silence
var beside := 0.0                          # what the music can reach now, of full scale (music.gd peak)
var buzz := false                          # whether there is a phone in the hand, and it may
var felt := 0                              # how often it did: for tests
var _files: Dictionary = {}
var _voices: Array[Node] = []              # VOICES that are heard in the head and AROUND that are heard from a place
var _loud: PackedFloat32Array = []
var _wind: AudioStreamPlayer = null
var _breeze := 0.0                         # how loud the wind is now
var _stride := 0                           # footfalls so far
var _felt_at := -1000                      # the tick of the last buzz
var _heard := 0                            # the news already heard
var _picked_at := -1000                    # the tick of the last corn that was heard going into the bag
var _came_at: Dictionary = {}              # leg of the way through the hub -> the tick in which a piece of it was last heard
var _table: Dictionary = {}                # data/voices.json
var _loops: Dictionary = {}                # kind.loop -> {player, loud (now), on (it is told to play), since (the tick it was last wanted)}
var _spoke_at: Dictionary = {}             # kind.event -> the tick it was last heard
var begun := 0                             # how often a loop was begun: for tests. A browser copies all of a sound when it begins
var played: Dictionary = {}                # file -> how often: for tests

func build() -> void:
	for id: String in ["tap"] + POPS:
		_files[id] = load("res://assets/sounds/%s.wav" % id)
	for kind in HEARD:
		for id: String in HEARD[kind][0]:
			_files[id] = load("res://assets/sounds/%s.wav" % id)
	for id: String in TOOLS:
		_files[TOOLS[id][0]] = load("res://assets/sounds/%s.wav" % TOOLS[id][0])
	for id: String in BIRDS + ["step", "brush_1", "brush_2", "coin", "sale", "feed_1", "feed_2", "feed_3"]:
		_files[id] = load("res://assets/sounds/%s.wav" % id)
	_table = JSON.parse_string(FileAccess.get_file_as_string("res://data/voices.json"))
	for kind: String in _table:
		if not _table[kind] is Dictionary:
			continue
		for id: String in _table[kind]["loops"]:
			var file: String = _table[kind]["loops"][id]["file"]
			_files[file] = load("res://assets/sounds/%s.wav" % file)
			var p := _placed()
			p.stream = _files[file]
			_loops[kind + "." + id] = {"player": p, "loud": 0.0, "on": false, "since": -1000}
		for id: String in _table[kind]["events"]:
			for file: String in _table[kind]["events"][id]["files"]:
				_files[file] = load("res://assets/sounds/%s.wav" % file)
	if OS.has_feature("web"):                 # a page has to unpack a sound before it can play it: now, and not in the middle of the first burst
		for id: String in _files:
			AudioServer.register_stream_as_sample(_files[id])
	_wind = AudioStreamPlayer.new()
	_wind.stream = load("res://assets/sounds/wind.wav")
	add_child(_wind)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
		_loud.append(0.0)
	for i in AROUND:
		_voices.append(_placed())
		_loud.append(0.0)

## A voice that is heard from a place. How loud it is there is this file's to say (peak() has to know it), so the engine only turns it left and right.
func _placed() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.attenuation_filter_cutoff_hz = 20500.0
	p.panning_strength = 1.5                  # of the project's own half: beside the ear three quarters go to that side, and the other is never left with nothing
	p.area_mask = 0
	add_child(p)
	return p

func _exit_tree() -> void:
	for p: Node in [_wind] + _voices + _loops.values().map(func(l: Dictionary) -> Node: return l["player"]):
		p.stop()                          # what still plays when the game ends is never given back, and the speakers' own thread needs a moment for it
	if not OS.has_feature("web"):
		OS.delay_msec(120)

## Nothing that has been is told again: after a save was read, or a new game begun.
func forget(rules: RefCounted) -> void:
	_heard = rules.news_count
	_stride = int(rules.walked / STRIDE)
	_felt_at = -1000
	_picked_at = -1000
	_came_at = {}
	_spoke_at = {}
	for id: String in _loops:
		_end(_loops[id])

## The world stands, or nobody looks at it: the wind stops with it, and what works by itself.
func hush() -> void:
	_let_wind(false)
	for id: String in _loops:
		_let(_loops[id]["player"], false)

## Said only when it changes: a browser begins a sound anew, with a copy of all of it, each time it is told to go on, even when it does. Told in every tick,
## the wind took two gigabytes, and a phone closed the page and all that was open beside it.
func _let_wind(blows: bool) -> void:
	_let(_wind, blows)

func _let(p: Node, plays: bool) -> void:
	if p.stream_paused == plays:
		p.stream_paused = not plays

func show_tick(rules: RefCounted) -> void:
	if rules.news_count < _heard:
		_heard = 0
	var shakes := 0
	var told: Dictionary = {}                 # kind -> how many of it are heard in this tick: twenty plants cut together are a few sounds, not twenty
	for n: Dictionary in Told.fresh(rules, _heard):
		if FELT.has(String(n["kind"])):
			shakes = maxi(shakes, int(FELT[String(n["kind"])] * _from_afar(rules, n, 30.0)))
		if HEARD.has(String(n["kind"])):
			var kind := String(n["kind"])
			var row: Array = HEARD[kind]
			var files: Array = row[0]
			var struck: bool = n.has("by")
			if struck and told.is_empty() and TOOLS.has(String(n["by"])):
				play(TOOLS[String(n["by"])][0], float(TOOLS[String(n["by"])][1]))
			if kind == "picked":                  # many go into the bag one after the other: a patter, and not a voice for each
				if rules.tick - _picked_at < PATTER and rules.tick >= _picked_at:
					continue
				_picked_at = rules.tick
			told[kind] = int(told.get(kind, 0)) + 1
			if told[kind] <= files.size():
				play(files[int(n["seq"]) % files.size()], float(row[1]) * _near(rules, row[2]) * _from_afar(rules, n, 80.0) * (1.0 if not struck or int(n["of"]) == 1 else 0.6))
	for i in range(rules.news.size() - 1 if Told.since(rules, "key") <= KEY_AFTER else -1, -1, -1):      # a key is heard when it is seen, and that is later than when it was made
		var age: int = rules.tick - int(rules.news[i]["tick"])
		if age > KEY_AFTER:
			break
		if age == KEY_AFTER and String(rules.news[i]["kind"]) == "key":
			play("done", 0.9)
			play("collect", 0.6)
			shakes = maxi(shakes, 60)
	_heard = rules.news_count
	shakes = maxi(shakes, _show_way(rules))
	if shakes > 0 and buzz and rules.tick - _felt_at >= BUZZ_GAP:
		_felt_at = rules.tick
		felt += 1
		Input.vibrate_handheld(shakes)
	_show_air(rules)
	_show_workers(rules)
	if rules.popping_until != 0 and rules.tick % POP_EVERY == 0:
		var h := hash(int(rules.tick))
		if h & 3 != 0:
			play(POPS[(h >> 4) & 3], (0.16 + 0.02 * ((h >> 8) & 7)) * _near(rules, "machine"))

## Each piece that comes, but not two within a few ticks. With the first coin the till rings, louder for more: once for a sale, however large it is. How much
## the hand feels of it.
func _show_way(rules: RefCounted) -> int:
	var shakes := 0
	for a: Array in Flow.arrivals(rules):
		var id: String = a[0]
		var row: Array = WAY[id]
		var near := _near(rules, row[2])
		if id == "pay" and int(a[2]) == 0:
			var loud: Dictionary = Flow.data()["sale_loud"]
			play("sale", minf(float(loud["most"]), float(loud["one"]) + float(loud["each_doubling"]) * log(float(a[4])) / log(2.0)) * near)
			shakes = clampi(18 + 4 * int(log(float(a[4])) / log(2.0)), 18, 54) if a[1] == "player" else 0
		if rules.tick - int(_came_at.get(id, -1000)) < int(Flow.leg(id)["heard_every"]) and rules.tick >= int(_came_at.get(id, -1000)):
			continue
		_came_at[id] = rules.tick
		var files: Array = row[0]
		play(files[int(a[2]) % files.size()], float(row[1]) * near, pow(float(row[3]), float(a[2]) / maxf(1.0, float(a[3]) - 1.0)))
	return shakes

## What works by itself: a loop for as long as it goes or its tool runs, louder and higher the faster, and a sound for each thing it does. All of it from where
## it is, and nothing of it from afar. A loop that is not wanted any more dies away and goes on in silence for a moment: a robot that stops at every plant
## would else begin it anew each time.
func _show_workers(rules: RefCounted) -> void:
	for w: RefCounted in workers:
		var table: Dictionary = _table[w.kind]
		var far: float = w.at.distance_to(rules.eye())
		for id: String in table["loops"]:
			var row: Dictionary = table["loops"][id]
			var share: float = w.get(id) if w.here else 0.0
			_loop(_loops[w.kind + "." + id], float(row["loud"]) * sqrt(share) * _fades(far, float(row["far"])), lerpf(float(row["high"][0]), float(row["high"][1]), share), w.at, rules.tick)
		for what: String in w.said:
			var row: Dictionary = table["events"].get(what, {})
			var key: String = w.kind + "." + what
			if row.is_empty() or (rules.tick - int(_spoke_at.get(key, -100000)) < int(row["every"]) and rules.tick >= int(_spoke_at.get(key, -100000))):
				continue
			var loud := float(row["loud"]) * _fades(far, float(row["far"]))
			if loud >= 0.02:
				_spoke_at[key] = rules.tick
				play(row["files"][hash(rules.tick) % (row["files"] as Array).size()], loud, float(row.get("high", 1.0)), w.at)

## All of it near by, and less with every metre, to nothing at `gone`: a quarter is left half way there.
func _fades(far: float, gone: float) -> float:
	var near := float(_table["near_m"])
	return pow(clampf(1.0 - (far - near) / (gone - near), 0.0, 1.0), 2.0)

func _loop(l: Dictionary, wanted: float, high: float, at: Vector3, tick: int) -> void:
	var p: AudioStreamPlayer3D = l["player"]
	if wanted > 0.004:
		l["since"] = tick
	wanted = minf(wanted, maxf(0.0, (minf(MOST, (BRIM - beside) / maxf(gain, 0.01)) - peak()) / PEAK + float(l["loud"])))      # it gives way to what the player does
	var was: float = l["loud"]
	l["loud"] = move_toward(was, wanted, float(_table["rises_per_tick"]))
	if gain <= 0.0 or (float(l["loud"]) <= 0.0 and (tick - int(l["since"]) > int(_table["stops_after"]) or tick < int(l["since"]))):
		_end(l)
		return
	if not l["on"]:
		if wanted <= 0.004:
			return
		l["on"] = true
		begun += 1
		p.volume_db = linear_to_db(0.0001)
		p.position = at
		if DisplayServer.get_name() != "headless":      # (without a screen there are no speakers either, and a run that ends would leave it behind)
			p.play()
	_let(p, true)
	p.position = at
	if absf(float(l["loud"]) - was) > 0.0 or int(l["since"]) == tick:
		p.volume_db = linear_to_db(maxf(0.0001, float(l["loud"]) * gain))
		if absf(p.pitch_scale - high) > 0.004:
			p.pitch_scale = high

func _end(l: Dictionary) -> void:
	if l["on"]:
		l["player"].stop()
	l["on"] = false
	l["loud"] = 0.0
	l["since"] = -1000

## The wind, louder among leaves; a footfall for every stride, which there is a brush of leaves; and now and then a bird.
func _show_air(rules: RefCounted) -> void:
	var leaves := _in_leaves(rules)
	_breeze = move_toward(_breeze, float(WIND[1 if leaves else 0]), 0.002)
	if gain > 0.0:
		if not _wind.playing and DisplayServer.get_name() != "headless":      # without a screen there are no speakers either, and a run that ends would leave it behind
			_wind.play()
		_let_wind(true)
		_wind.volume_db = linear_to_db(_breeze * gain)
	else:
		_wind.stop()
	var stride := int(rules.walked / STRIDE)
	if stride != _stride:
		_stride = stride
		play(["brush_1", "brush_2"][stride & 1] if leaves else "step", 0.20 if leaves else 0.13)
	if rules.tick % BIRD_EVERY == 0:
		var h := hash(int(rules.tick) + 11)
		if h % 3 != 0:
			play(BIRDS[(h >> 4) % BIRDS.size()], 0.07 + 0.02 * ((h >> 9) & 3))

## Whether corn stands within an arm of the player.
func _in_leaves(rules: RefCounted) -> bool:
	var g: int = rules.field.grid
	var on := Vector2i((rules.place() / float(rules.field.cell)).floor()) + Vector2i.ONE * (g / 2)
	for y in range(maxi(0, on.y - 1), mini(g, on.y + 2)):
		for x in range(maxi(0, on.x - 1), mini(g, on.x + 2)):
			if rules.field.hp[y * g + x] > 0:
				return true
	return false

## How much is left of a burst so far away (#272: a rocket may come down a field from here): all of it within ten metres, a quarter of it from `gone` on.
## Everything else that is heard happens where the player is.
func _from_afar(rules: RefCounted, n: Dictionary, gone: float) -> float:
	if n["kind"] != "blast":
		return 1.0
	return clampf(1.0 - 0.75 * (Vector3(n["at"][0], n["at"][1], n["at"][2]).distance_to(rules.eye()) - 10.0) / (gone - 10.0), 0.25, 1.0)

func _near(rules: RefCounted, building: String) -> float:
	if building == "":
		return 1.0
	var b: Dictionary = rules.data[building]
	return clampf(1.0 - rules.place().distance_to(Vector2(float(b["x"]), float(b["z"]))) / FAR, 0.0, 1.0)

## What all voices together can reach now, of full scale.
func peak() -> float:
	var sum := float(WIND[1]) * PEAK          # the wind always has its place
	for i in _voices.size():
		sum += _loud[i] * PEAK if _voices[i].playing else 0.0
	for id: String in _loops:
		sum += float(_loops[id]["loud"]) * PEAK
	return sum

## `high` is how many times as fast it is played, and so how much higher it is; `at` the place it is heard from, when it has one.
func play(id: String, loud: float, high := 1.0, at := Vector3.INF) -> void:
	if gain <= 0.0 or loud < 0.02:
		return
	var room := (minf(MOST, (BRIM - beside) / gain) - peak()) / PEAK      # (peak is told before the player's own loudness)
	loud = minf(loud, room)
	if loud < 0.04:
		return
	for i in range(0, VOICES) if at == Vector3.INF else range(VOICES, _voices.size()):
		if not _voices[i].playing:
			if at != Vector3.INF:
				_voices[i].position = at
			_loud[i] = loud
			_voices[i].stream = _files[id]
			_voices[i].volume_db = linear_to_db(loud * gain)
			_voices[i].pitch_scale = high
			_voices[i].play()
			played[id] = int(played.get(id, 0)) + 1
			return
