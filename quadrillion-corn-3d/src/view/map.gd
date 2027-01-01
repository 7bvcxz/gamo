extends Control
## The map of the whole world (#263), in the world of regions: M, or its button on a thumb's glass. It is drawn from what the rules have, and
## from nothing else: the plan's regions and ground, the corn as it stands and is cut, the fences and gates as they are, the trees and rocks of
## the rules' own list, where the player stands and which way they look. One transform takes a place of the world to a place of the map
## (to_map), and everything on it goes through that. A field is its rows of corn, green where it stands and straw where it is cut, and no sign more: what
## it gives is not on the map, known or not (#285). Looking at the map finds nothing, opens nothing and moves nobody.

const Look := preload("res://src/theme/look.gd")
signal closed

static var PAPER: Color:
	get: return Look.c(&"map.paper")
static var INK: Color:
	get: return Look.c(&"map.ink")
static var CORN: Color:
	get: return Look.c(&"map.corn")
static var CUT: Color:
	get: return Look.c(&"map.cut")
static var LYING: Color:      # where corn lies that nobody has picked up (#279)
	get: return Look.c(&"map.lying")

var _rules: RefCounted = null
var _plan: RefCounted = null
var _first := Vector2i.ZERO                # the world's first column and row, of cells
var _cells := Vector2i.ZERO                # and how many it is wide and deep
var image: Image = null                    # a dot for every cell: the ground and the corn. Made when the map is first opened, and kept
var _picture: ImageTexture = null
var _cut_then: PackedInt32Array = []       # how much of each field was cut when its dots were last drawn, and
var _lay_then: PackedInt32Array = []       # how much corn lay in it
var _robot: Texture2D = Look.icon("robot")
var _porter: Texture2D = Look.icon("porter")
var _icons: Dictionary = {}
var _font: Font = Look.font()
var _close: Button = null
var box := Rect2()                         # where the world lies on the glass, for a test
var _live: Control = null                  # what moves on the map: the player's mark and the ring about the next gate. It alone is drawn anew every tick (#264)
var _sheet: SubViewport = null             # all that does not move is drawn there once, and shown as one picture: some three hundred strokes were
var _on: Control = null                    # three hundred commands to the card in every frame while the map was open (820 in all, of 220: #288, #295)
var _shown := 0                            # a mark of all else that the map shows, as it was last drawn
var drawn_ms := 0                          # what the first drawing of the dots took, for the profile

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP              # nothing under it hears a click
	visible = false
	for id: String in ["lock", "key", "home", "machine", "coin"]:
		_icons[id] = Look.icon(id)
	_sheet = SubViewport.new()
	_sheet.transparent_bg = true
	_sheet.disable_3d = true
	_sheet.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_sheet)
	_on = Control.new()
	_on.draw.connect(_draw_sheet)
	_sheet.add_child(_on)
	_live = Control.new()
	_live.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live.draw.connect(_draw_live)
	add_child(_live)
	_close = Button.new()
	_close.icon = Look.icon("close")
	_close.expand_icon = true
	_close.flat = true
	_close.focus_mode = Control.FOCUS_NONE
	_close.size = Vector2(72, 72)
	_close.pressed.connect(func() -> void: closed.emit())
	add_child(_close)
	resized.connect(_fit)

## A new run, or one that was read: the map is of this world, and nothing of the last one is left on it.
func begin(rules: RefCounted) -> void:
	_rules = rules
	_plan = rules.plan
	image = null
	_picture = null
	_cut_then = []
	if _plan == null:
		return
	var low := Vector2i(1000000, 1000000)
	var top := Vector2i(-1000000, -1000000)
	for r: Dictionary in _plan.regions:
		low = Vector2i(mini(low.x, int(r["rect"][0])), mini(low.y, int(r["rect"][1])))
		top = Vector2i(maxi(top.x, int(r["rect"][2])), maxi(top.y, int(r["rect"][3])))
	_first = low
	_cells = top - low
	_fit()

func _fit() -> void:
	if _plan == null:
		return
	var room := Rect2(Vector2(36, 78), size - Vector2(72, 104))      # under the keys, over the edge of the paper
	var each := minf(room.size.x / _cells.x, room.size.y / _cells.y)
	box = Rect2(room.get_center() - Vector2(_cells) * each * 0.5, Vector2(_cells) * each)
	_close.position = Vector2(size.x - 92.0, 12.0)
	again()

## From a place of the world, in metres, to a place of the glass. The one way onto the map.
func to_map(at: Vector2) -> Vector2:
	return box.position + (at / _plan.cell - Vector2(_first)) * (box.size.x / _cells.x)

## And back: the place of the world that a place of the glass shows.
func to_world(at: Vector2) -> Vector2:
	return ((at - box.position) / (box.size.x / _cells.x) + Vector2(_first)) * _plan.cell

func open() -> void:
	if _plan == null:
		return
	_dots()
	visible = true
	again()

## The game goes on behind the map. The player's mark breathes every tick; the map itself (some three hundred strokes: on a phone 60 ms of a
## frame when they were all drawn anew every tick, 12 frames a second, #264) only when something that it shows is another.
func show_tick() -> void:
	if not visible:
		return
	_live.queue_redraw()
	if _rules.tick % 20 == 0 and _state() != _shown:
		_dots()
		again()

func _state() -> int:
	return hash([fields(), _rules.field.lying, gates().map(func(g: Dictionary) -> Array: return [g["state"], g["next"]]), _rules.gauge(), _rules.keys_held()])

## The dots: one for every cell of the world. All of them the first time; after that only the fields in which something was cut since.
func _dots() -> void:
	var f: RefCounted = _rules.field
	var from := Time.get_ticks_msec()
	if image == null:
		image = Image.create(_cells.x, _cells.y, false, Image.FORMAT_RGBA8)
		var grass := [Look.c(&"map.home"), Look.c(&"map.hills"), Look.c(&"map.ridge"), Look.c(&"map.coast")]      # Homestead, the Hills, the Ridge, the Coast: paler than the world, as on paper
		var kinds := {"lane": Look.c(&"map.lane"), "trees": Look.c(&"map.trees"), "rock": Look.c(&"map.rock"), "water": Look.c(&"map.water"), "bridge": Look.c(&"map.bridge"), "sand": Look.c(&"map.sand"), "hub": Look.c(&"map.hub")}
		var names: Array = _plan.NAMES
		var WATER: int = names.find("water")
		var BRIDGE: int = names.find("bridge")
		var wide: int = _plan.id(0, 1) - _plan.id(0, 0)
		var out := PackedByteArray()
		out.resize(_cells.x * _cells.y * 4)
		for row in _cells.y:
			var c: int = _plan.id(_first.x, _first.y + row)
			for col in _cells.x:
				var region := int(_plan.region_of[c]) - 1
				if region >= 0:
					var paint: Color = grass[mini(region, 3)]
					var kind := int(_plan.ground[c])
					if kind == WATER:                           # a pale line along the shore, and small waves
						paint = kinds["water"]
						if [c - 1, c + 1, c - wide, c + wide].any(func(n: int) -> bool: return n >= 0 and n < _plan.ground.size() and int(_plan.region_of[n]) > 0 and int(_plan.ground[n]) not in [WATER, BRIDGE]):
							paint = Look.c(&"map.foam")
						elif row % 7 == 0 and (col + row * 5) % 15 < 4:
							paint = paint.lightened(0.28)
					elif kind != 0 and kind != _plan.LANE:     # (what is kept free for walking is grass; where people walk is drawn over it, #274)
						paint = kinds[names[kind]]
					elif (col + row) % 7 == 0:
						paint = paint.darkened(0.035)          # a little grain, as of a pencil
					var at := (row * _cells.x + col) * 4
					out[at] = int(paint.r * 255.0)
					out[at + 1] = int(paint.g * 255.0)
					out[at + 2] = int(paint.b * 255.0)
					out[at + 3] = 255
				c += 1
		image.set_data(_cells.x, _cells.y, false, Image.FORMAT_RGBA8, out)
		_cut_then.resize(f.clusters.size())
		_cut_then.fill(-1)
		_lay_then.resize(f.clusters.size())
		drawn_ms = 0
	var corn := CORN
	var cut := CUT
	var lying := LYING
	for k in f.clusters.size():
		if _cut_then[k] == f.cut[k] and _lay_then[k] == f.lies_in[k]:
			continue
		_cut_then[k] = f.cut[k]
		_lay_then[k] = f.lies_in[k]
		for c in f.cells_of(k):
			var col: int = c % f.grid - _plan.half - _first.x
			var row: int = c / f.grid - _plan.half - _first.y
			var paint: Color = corn if f.hp[c] > 0 else cut                       # rows, as it is planted, with a line round all of it
			if f.hp[c] == 0 and f.lies[c] != 0:
				paint = lying
			elif f.cluster_of[c - 1] != k + 1 or f.cluster_of[c + 1] != k + 1 or f.cluster_of[c - f.grid] != k + 1 or f.cluster_of[c + f.grid] != k + 1:
				paint = paint.darkened(0.26)
			elif row % 3 == 0:
				paint = paint.darkened(0.10)
			image.set_pixel(col, row, paint)
	if drawn_ms == 0:
		drawn_ms = maxi(1, Time.get_ticks_msec() - from)
	if _picture == null:
		_picture = ImageTexture.create_from_image(image)
	else:
		_picture.update(image)

## The fields as the map has them: {id, at, done, part, locked}. For the mark of what is drawn, and for a test.
func fields() -> Array:
	var out: Array = []
	for k in _rules.field.clusters.size():
		var c: Dictionary = _rules.field.clusters[k]
		out.append({"id": c["id"], "at": to_map(Vector2(float(c["x"]), float(c["z"]))), "done": _rules.cleared(k), "part": float(_rules.field.cut[k]) / float(c["size"]),
			"locked": not _rules.unlocked(_plan.place(c["region"]))})
	return out

const GATE_APART := 30.0

## What stands for a gate: {id, at, mark: where it is drawn, state: "locked", "open" or "passed", next: the one the key in the pocket opens}.
func gates() -> Array:
	var out: Array = []
	for g in _plan.gates.size():
		var state: int = _rules.gate_state(g)
		out.append({"id": _plan.gates[g]["id"], "at": to_map(_plan.gate_place(_plan.gates[g])["at"]), "mark": to_map(_plan.gate_place(_plan.gates[g])["at"]), "state": ["locked", "open", "passed"][state], "next": g == _rules.next_gate() and _rules.keys_held() > 0})
	# Three of the four regions' corners are one crossing, and there three locks were drawn as one: each is moved until it can be told from the others, and
	# a point like a pin's says where it is (#288)
	for turn in 24:
		for a in out.size():
			for b in a:
				var off: Vector2 = out[a]["mark"] - out[b]["mark"]
				if off.length() < GATE_APART:
					var push := (off.normalized() if off.length() > 0.01 else Vector2.from_angle(a * 2.1)) * ((GATE_APART - off.length()) * 0.5 + 0.05)
					out[a]["mark"] += push
					out[b]["mark"] -= push
	return out

## Where the player is on the map, and the way they look as a step on it.
func player() -> Dictionary:
	return {"at": to_map(_rules.place()), "way": _rules.ahead()}

func _draw() -> void:
	if _plan != null and _picture != null:
		draw_texture_rect(_sheet.get_texture(), Rect2(Vector2.ZERO, size), false)

## What does not move is drawn anew: as sharp as the screen is, whatever the glass is stretched to.
func again() -> void:
	var sharp := maxf(1.0, get_viewport().get_screen_transform().get_scale().x) if is_inside_tree() else 1.0
	_sheet.size = Vector2i((size * sharp).ceil()).max(Vector2i(2, 2))
	_on.size = size
	_on.scale = Vector2.ONE * sharp
	_on.queue_redraw()
	_sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()

func _draw_sheet() -> void:
	if _plan == null or _picture == null:
		return
	_shown = _state()
	var each := box.size.x / _cells.x
	_on.draw_rect(Rect2(Vector2.ZERO, size), Look.c(&"glass.map", 0.72))
	_on.draw_style_box(Look.plate(&"map", PAPER, 18, 4, INK.lightened(0.25), 14), box.grow(18.0))
	_on.draw_texture_rect(_picture, box, false)
	# heights: a hill is rings, the ridge a row of peaks with its pass left open, the boulders a peak
	for t: Dictionary in _plan.data.get("terrain", []):
		match String(t["kind"]):
			"hill":
				for ring: float in [0.82, 0.52, 0.24]:      # lit from the upper left, and in its own shade on the other side
					_contour(t, float(t["radius"]) * ring, -PI * 1.25, Look.c(&"map.light", 0.42))
					_contour(t, float(t["radius"]) * ring, -PI * 0.25, Color(INK, 0.26))
			"ridge":
				var r: Array = t["rect"]
				var z := (float(r[1]) + float(r[3])) * 0.5
				var x := float(r[0]) + 6.0
				while x < float(r[2]) - 4.0:
					if x + 6.0 < float(t["pass"][0]) or x - 6.0 > float(t["pass"][1]):
						_peak(to_map(Vector2(x, z) * _plan.cell), 13.0 * each, 16.0 * each)
					x += 11.0
			"outcrop":
				var r: Array = t["rect"]
				_peak(to_map(Vector2((float(r[0]) + float(r[2])) * 0.5, (float(r[1]) + float(r[3])) * 0.5) * _plan.cell), 9.0 * each, 9.0 * each)
	# the roads and trails, as the rules' plan has them (#274)
	for under: bool in [true, false]:
		for w: Dictionary in _plan.ways:
			var line := PackedVector2Array()
			for p: Vector2 in w["line"]:
				line.append(to_map(p))
			var wide := maxf(2.0, 2.0 * float(w["half"]) / _plan.cell * each * (1.25 if w["kind"] == "gravel" else 1.0))
			_on.draw_polyline(line, Look.c(&"map.road_edge") if under else Look.c(&"map.gravel") if w["kind"] == "gravel" else Look.c(&"map.road"), wide + (2.5 if under else 0.0), true)
	for a: Dictionary in _plan.data["reserved"]:                # a bridge: its deck over the water, and its planks
		if a["kind"] == "bridge":
			var deck := Rect2(to_map(Vector2(float(a["rect"][0]), float(a["rect"][1])) * _plan.cell), Vector2(float(a["rect"][2]) - float(a["rect"][0]), float(a["rect"][3]) - float(a["rect"][1])) * each).grow(1.5)
			_on.draw_rect(deck, Look.c(&"map.bridge"))
			for i in range(1, 6):
				_on.draw_line(Vector2(lerpf(deck.position.x, deck.end.x, i / 6.0), deck.position.y), Vector2(lerpf(deck.position.x, deck.end.x, i / 6.0), deck.end.y), Color(INK, 0.45), 1.0)
			_on.draw_rect(deck, INK, false, 1.5)
	# trees and rocks, each where it stands
	for l: Dictionary in _rules.landmarks:
		var at := to_map(Vector2(l["x"], l["z"]))
		match String(l["kind"]):
			"boulder":
				_on.draw_circle(at, 2.4 * each, Look.c(&"map.stone_dark"))
				_on.draw_circle(at + Vector2(-0.5, -0.6) * each, 1.5 * each, Look.c(&"map.stone"))
			"pine":
				_on.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -3.6) * each, at + Vector2(2.4, 2.0) * each, at + Vector2(-2.4, 2.0) * each]), Look.c(&"map.pine"))
			"palm":
				for a: float in [0.3, 1.5, 2.7, 3.9, 5.1]:
					_on.draw_line(at, at + Vector2.from_angle(a) * 3.0 * each, Look.c(&"map.palm"), maxf(1.5, 0.9 * each), true)
				_on.draw_circle(at, 0.9 * each, Look.c(&"map.trunk"))
			"windmill":
				_mill(at, maxf(20.0, 9.0 * each))
			"lighthouse":
				_light(at, maxf(20.0, 9.0 * each))
			_:
				var big := 5.2 if l["kind"] == "great_oak" else 2.7
				_on.draw_circle(at, big * each, Look.c(&"map.oak_dark"))
				_on.draw_circle(at + Vector2(-0.3, -0.35) * big * each, big * 0.6 * each, Look.c(&"map.oak"))
	# a region that is locked is there to be seen, and pale: a wash and a hatch over it
	for i in _plan.regions.size():
		if _rules.unlocked(i):
			continue
		var r: Array = _plan.regions[i]["rect"]
		var a := to_map(Vector2(float(r[0]), float(r[1])) * _plan.cell)
		var b := to_map(Vector2(float(r[2]), float(r[3])) * _plan.cell)
		_on.draw_rect(Rect2(a, b - a), Look.c(&"map.unknown", 0.50))
		var n := int((b.x - a.x + b.y - a.y) / 14.0)
		for h in n:
			var d := h * 14.0
			var from := Vector2(a.x + minf(d, b.x - a.x), a.y + maxf(0.0, d - (b.x - a.x)))
			var to := Vector2(a.x + maxf(0.0, d - (b.y - a.y)), a.y + minf(d, b.y - a.y))
			_on.draw_line(from, to, Color(INK, 0.13), 1.5, true)
	# the fences: tall ones dark and whole, the low ones of a gate that was passed pale and broken; the gates' openings are left open
	for i in _rules.fences.size():
		var f: Dictionary = _rules.fences[i]
		var rect: Rect2 = f["rect"]
		var along_z: bool = f["along"] == "z"
		var a := to_map(Vector2(rect.get_center().x, rect.position.y) if along_z else Vector2(rect.position.x, rect.get_center().y))
		var b := to_map(Vector2(rect.get_center().x, rect.end.y) if along_z else Vector2(rect.end.x, rect.get_center().y))
		if f["opening"]:
			continue
		if _rules.fence_high[i] > _plan.fence("low_m") + 0.01:
			_on.draw_line(a, b, INK, 3.0, true)
		else:
			_on.draw_dashed_line(a, b, Look.c(&"map.fence"), 2.5, 7.0, true)
	# the yard: the house, the machine and the stall
	var d: Dictionary = _rules.data
	_stamp("home", to_map(Vector2(float(d["house"]["x0"]) + float(d["house"]["x1"]), float(d["house"]["z0"]) + float(d["house"]["z1"])) * 0.5), 30.0)
	_stamp("machine", to_map(Vector2(float(d["machine"]["x"]), float(d["machine"]["z"]))), 24.0)
	_stamp("coin", to_map(Vector2(float(d["stall"]["x"]), float(d["stall"]["z"]))), 20.0)
	# the gates: a lock, an open gate, or a gate that was passed
	for g: Dictionary in gates():
		var at: Vector2 = g["mark"]
		_pin(self, at, g["at"], 12.0, Look.c(&"map.post"))
		_on.draw_circle(at, 13.0, Look.c(&"glass.shade", 0.3))
		match String(g["state"]):
			"locked":
				_on.draw_circle(at, 12.0, Look.c(&"map.post"))
				_stamp("lock", at, 17.0)
			"open":                                    # a doorway: two posts and a beam, and nothing in it
				_on.draw_circle(at, 12.0, Look.c(&"map.open"))
				_on.draw_polyline(PackedVector2Array([at + Vector2(-5.5, 7), at + Vector2(-5.5, -5), at + Vector2(5.5, -5), at + Vector2(5.5, 7)]), Look.c(&"map.gate"), 3.0, true)
			_:
				_on.draw_circle(at, 12.0, Look.c(&"map.gate_open"))
				_on.draw_polyline(PackedVector2Array([at + Vector2(-6, 0), at + Vector2(-2, 5), at + Vector2(7, -5)]), Look.c(&"map.open"), 3.0, true)
	# the keys: how far the next one is, and those in the pocket
	var gauge: Dictionary = _rules.gauge()
	var x := box.position.x - 6.0
	if int(gauge["need"]) > 0 or _rules.keys_held() > 0:
		_on.draw_texture_rect(_icons["key"], Rect2(x, 22.0, 40.0, 40.0), false)
	x += 46.0
	if int(gauge["need"]) > 0:
		for i in int(gauge["need"]):
			_on.draw_circle(Vector2(x + 9.0, 42.0), 9.0, Look.c(&"glass.shade", 0.45))
			_on.draw_circle(Vector2(x + 9.0, 42.0), 7.0, Look.c(&"gold.main") if i < int(gauge["have"]) else Look.c(&"line.white", 0.25))
			x += 24.0
		_on.draw_string(_font, Vector2(x + 4.0, 52.0), "%d/%d" % [gauge["have"], gauge["need"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Look.c(&"text.pale"))
		x += 70.0
	if _rules.keys_held() > 0:
		_on.draw_string(_font, Vector2(x + 8.0, 52.0), "x%d" % _rules.keys_held(), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Look.c(&"gold.main"))

## [robot, where its face is drawn]: where it is, but moved off what stands in the yard and off the other one. At home they stood on the machine's mark
## and on each other (#285's review).
func robots() -> Array:
	var out: Array = []
	var d: Dictionary = _rules.data
	var marks: Array = [[to_map(Vector2(float(d["machine"]["x"]), float(d["machine"]["z"]))), 12.0], [to_map(Vector2(float(d["stall"]["x"]), float(d["stall"]["z"]))), 10.0]]
	for bot: RefCounted in [_rules.porter_bot, _rules.bot]:
		if bot == null:
			continue
		var there := to_map(bot.at)
		for turn in 12:
			var moved := false
			for mark: Array in marks:
				var off: Vector2 = there - mark[0]
				var apart: float = 15.0 + float(mark[1])
				if off.length() < apart - 0.1:
					there = mark[0] + (off.normalized() if off.length() > 0.5 else Vector2(0, -1)) * apart
					moved = true
			if not moved:
				break
		out.append([bot, there])
		marks.append([there, 16.0])
	return out

## A mark that was moved aside has a point like a pin's, to where it is.
func _pin(on: Control, there: Vector2, stands: Vector2, round: float, colour: Color) -> void:
	if there.distance_to(stands) <= round:
		return
	var to := (stands - there).normalized() * (round - 2.0)
	var wide := Vector2(-to.y, to.x) * 0.5
	on.draw_colored_polygon(PackedVector2Array([there + to + wide, stands, there + to - wide]), colour)

func _draw_live() -> void:
	if _plan == null or _picture == null:
		return
	for g: Dictionary in gates():                       # the gate that the key in the pocket opens: a ring that breathes
		if g["next"]:
			_live.draw_arc(g["mark"], 17.0 + 4.0 * sin(_rules.tick * 0.12), 0.0, TAU, 32, Look.c(&"gold.bar"), 3.5, true)
	for face: Array in robots():                                 # the robots: a small face beside where each is
		var bot: RefCounted = face[0]
		var there: Vector2 = face[1]
		var stands := to_map(bot.at)
		_pin(_live, there, stands, 15.0, INK)
		_live.draw_circle(there, 15.0, Look.c(&"map.light"))      # (a pale round under the robot: the colour of pale words is a dark one where plates are light)
		_live.draw_arc(there, 15.0, 0.0, TAU, 24, INK, 2.0, true)
		_live.draw_texture_rect(_porter if bot == _rules.porter_bot else _robot, Rect2(there - Vector2(12.0, 12.5), Vector2(24.0, 24.0)), false, Look.c(&"map.rests") if bot.rests else Color.WHITE)
	# the player: where they are and which way they look
	var me := player()
	var way: Vector2 = me["way"]
	var here: Vector2 = me["at"]
	var beat := 1.0 + 0.12 * sin(_rules.tick * 0.14)
	_live.draw_circle(here, 15.0 * beat, Look.c(&"line.white", 0.35))
	var side := Vector2(-way.y, way.x)
	var mark := PackedVector2Array([here + way * 15.0, here - way * 9.0 + side * 9.5, here - way * 4.0, here - way * 9.0 - side * 9.5])
	_live.draw_colored_polygon(mark, Look.c(&"map.me"))
	_live.draw_polyline(PackedVector2Array([mark[0], mark[1], mark[2], mark[3], mark[0]]), Look.c(&"map.open"), 2.5, true)

## A windmill and a lighthouse, as one draws them on a map: larger than they are.
func _mill(at: Vector2, side: float) -> void:
	_on.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.24, 0.5) * side, at + Vector2(-0.15, -0.2) * side, at + Vector2(0.15, -0.2) * side, at + Vector2(0.24, 0.5) * side]), Look.c(&"map.wall"))
	_on.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.19, -0.18) * side, at + Vector2(0, -0.46) * side, at + Vector2(0.19, -0.18) * side]), Look.c(&"map.roof"))
	for i in 4:
		_on.draw_line(at + Vector2(0, -0.2) * side, at + Vector2(0, -0.2) * side + Vector2.from_angle(PI * 0.5 * i + 0.6) * 0.5 * side, INK, maxf(2.0, side * 0.08), true)
	_on.draw_polyline(PackedVector2Array([at + Vector2(-0.15, -0.2) * side, at + Vector2(-0.24, 0.5) * side, at + Vector2(0.24, 0.5) * side, at + Vector2(0.15, -0.2) * side]), INK, 1.5, true)

func _light(at: Vector2, side: float) -> void:
	for i in 3:
		var low := 0.5 - i * 0.26
		_on.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.22 + i * 0.03, low) * side, at + Vector2(-0.19 + i * 0.03, low - 0.26) * side, at + Vector2(0.19 - i * 0.03, low - 0.26) * side, at + Vector2(0.22 - i * 0.03, low) * side]), Look.c(&"map.roof") if i == 1 else Look.c(&"map.wall"))
	_on.draw_rect(Rect2(at + Vector2(-0.12, -0.42) * side, Vector2(0.24, 0.16) * side), Look.c(&"map.lamp"))
	_on.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.17, -0.42) * side, at + Vector2(0, -0.62) * side, at + Vector2(0.17, -0.42) * side]), Look.c(&"map.roof"))
	_on.draw_polyline(PackedVector2Array([at + Vector2(-0.13, -0.28) * side, at + Vector2(-0.22, 0.5) * side, at + Vector2(0.22, 0.5) * side, at + Vector2(0.13, -0.28) * side]), INK, 1.5, true)

## Half a ring of a hill, `far` cells from its middle, from an angle on. It ends where its region ends and where the hill beside it is the higher one: rings
## that went through each other said nothing about the ground (#288).
func _contour(hill: Dictionary, far: float, from: float, colour: Color) -> void:
	for part: PackedVector2Array in contour(hill, far, from):
		_on.draw_polyline(part, colour, 1.8, true)

func contour(hill: Dictionary, far: float, from: float) -> Array[PackedVector2Array]:
	var parts: Array[PackedVector2Array] = []
	var line := PackedVector2Array()
	var land: Array = _plan.regions[_plan.place(hill["region"])]["rect"]
	var room := Rect2(float(land[0]), float(land[1]), float(land[2]) - float(land[0]), float(land[3]) - float(land[1]))
	for i in 49:
		var at := Vector2(float(hill["at"][0]), float(hill["at"][1])) + Vector2.from_angle(from + PI * i / 48.0) * far
		if room.has_point(at) and _plan.data["terrain"].all(func(other: Dictionary) -> bool: return other == hill or String(other["kind"]) != "hill" or _rises(other, at) < _rises(hill, at)):
			line.append(to_map(at * _plan.cell))
		else:
			if line.size() > 1:
				parts.append(line)
			line = PackedVector2Array()
	if line.size() > 1:
		parts.append(line)
	return parts

static func _rises(hill: Dictionary, at: Vector2) -> float:
	return float(hill["height_m"]) * maxf(0.0, 1.0 - at.distance_squared_to(Vector2(float(hill["at"][0]), float(hill["at"][1]))) / pow(float(hill["radius"]), 2.0))

func _peak(at: Vector2, wide: float, high: float) -> void:
	_on.draw_colored_polygon(PackedVector2Array([at + Vector2(-wide * 0.5, high * 0.4), at + Vector2(0, -high * 0.6), at + Vector2(wide * 0.5, high * 0.4)]), Look.c(&"map.peak"))
	_on.draw_colored_polygon(PackedVector2Array([at + Vector2(-wide * 0.17, -high * 0.27), at + Vector2(0, -high * 0.6), at + Vector2(wide * 0.17, -high * 0.27)]), Look.c(&"map.snow"))
	_on.draw_polyline(PackedVector2Array([at + Vector2(-wide * 0.5, high * 0.4), at + Vector2(0, -high * 0.6), at + Vector2(wide * 0.5, high * 0.4)]), Color(INK, 0.6), 1.5, true)

func _stamp(icon: String, at: Vector2, side: float, seen := 1.0) -> void:
	_on.draw_texture_rect(_icons[icon], Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Color(1, 1, 1, seen))
