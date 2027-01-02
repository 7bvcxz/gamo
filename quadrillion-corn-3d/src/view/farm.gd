extends RefCounted
## What stands in the yard and never moves, as shapes: the house, the popcorn maker, the stall, the fence; and where the paths are. Every number
## of where a building is comes from data/rules.json. tools/build_ground.gd draws the yard's ground from the same functions.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const Rules := preload("res://src/rules.gd")
const SUN := Vector3(-52.0, -34.0, 0.0)              # degrees: how the sun is turned. It stands behind the house: the corn one looks at is lit from the front
static var WOOD: Color:
	get: return Look.paint(&"farm.wood", Color("b9814c"))
static var BEAM: Color:
	get: return Look.paint(&"farm.beam", Color("7a5031"))
static var CREAM: Color:
	get: return Look.paint(&"farm.cream", Color("f4e6c6"))
static var RED: Color:
	get: return Look.paint(&"farm.red", Color("c94a35"))
static var TEAL: Color:
	get: return Look.paint(&"farm.teal", Color("2f8f83"))
static var GOLD: Color:
	get: return Look.paint(&"farm.gold", Color(1.0, 0.79, 0.28, 0.55))
static var IRON: Color:
	get: return Look.paint(&"farm.iron", Color(0.55, 0.58, 0.61, 0.45))
static var PANE: Color:
	get: return Look.paint(&"farm.pane", Color(0.62, 0.80, 0.88, 0.15))

static func to_sun() -> Vector3:
	return Basis.from_euler(Vector3(deg_to_rad(SUN.x), deg_to_rad(SUN.y), 0.0)).z

static func _of(rules_data: Dictionary, id: String) -> Vector3:
	return Vector3(float(rules_data[id]["x"]), 0.0, float(rules_data[id]["z"]))

static func some(n: int) -> float:                        # 0 to 1, always the same for the same number
	return (hash(n * 7919 + 31) & 1023) / 1023.0

static func _aged(c: Color, n: int, much := 0.16) -> Color:
	var out := c.darkened(much * some(n)) if n % 2 == 0 else c.lightened(much * 0.45 * some(n))
	out.a = c.a
	return out

static func _dim(c: Color, by: float) -> Color:
	return Color(c.r * by, c.g * by, c.b * by, c.a)

# ---- the paths ---------------------------------------------------------------------------------------------------------------

## How far the house stands behind where its shape is drawn: its front wall is at 2.4 in the numbers below, and where the data has it in the yard.
static func set_back(data: Dictionary) -> float:
	for w: Dictionary in data["walls"]:
		if w["id"] == "house_front_left":
			return float(w["z0"]) - 2.4
	return 0.0

## Metres from here to the nearest path's edge; less than nothing is on it.
static func path(data: Dictionary, at: Vector2) -> float:
	var hub: Dictionary = data["world"]["hub"]
	var m := _of(data, "machine")
	var s := _of(data, "stall")
	var out := 1e9
	for line: Array in [[Vector2(0, 3.0 + set_back(data)), Vector2(0, -1.6), 1.25], [Vector2(0, -1.6), Vector2(0, float(hub["z0"]) - 1.0), 0.95],
			[Vector2(0, -1.8), Vector2(m.x + 1.6, m.z + 0.2), 0.85], [Vector2(0, -1.8), Vector2(s.x - 1.8, s.z + 0.2), 0.85],
			[Vector2(m.x, m.z), Vector2(m.x, m.z), 2.1], [Vector2(s.x, s.z), Vector2(s.x, s.z), 2.4]]:
		out = minf(out, at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[0], line[1])) - float(line[2]))
	return out

## Whether something is built here: no grass grows through it.
static func built(data: Dictionary, at: Vector2, more := 0.0) -> bool:
	for id: String in ["machine", "stall"]:
		var p := _of(data, id)
		if absf(at.x - p.x) < float(data[id]["half_x"]) + 0.3 + more and absf(at.y - p.z) < float(data[id]["half_z"]) + 0.3 + more:
			return true
	var h: Dictionary = data["house"]
	return at.x > float(h["x0"]) - 0.5 - more and at.x < float(h["x1"]) + 0.5 + more and at.y > float(h["z0"]) - 0.6 - more and at.y < float(h["z1"]) + 0.5 + more

# ---- the house ---------------------------------------------------------------------------------------------------------------

static func _inside(p: Vector3, out: Vector3, c: Color) -> Color:      # the sun does not come in, and it is darker towards the floor and the back
	var in_room := absf(p.x) < 5.86 and p.z > 2.55 and p.z < 10.86
	var faces := out.x * p.x < -0.1 or out.z * (p.z - 6.7) < -0.1
	if out.y > 0.9 and p.y > 0.4 and p.y < 3.5 and p.z > 2.0 and p.z < 11.4 and absf(p.x) > 5.9 - 3.8 * float(p.z < 2.8):      # the tops of the planks: the sun on them shone through the joints as a row of white dots
		return _dim(c, 0.42)
	if in_room and faces:
		return _dim(c, 0.50 + 0.07 * p.y)
	return _dim(c, 0.80 + 0.20 * smoothstep(0.0, 1.4, p.y) - 0.22 * smoothstep(2.7, 3.5, p.y))      # near the ground, and under the eaves

## The house, as if its front wall stood at 2.4: whoever draws it puts it back by set_back().
static func house(data: Dictionary) -> RefCounted:
	var s := Shapes.new()
	var n := 0
	var back := Vector2(0, set_back(data))
	for w: Dictionary in data["walls"]:
		var a := Vector2(w["x0"], w["z0"]) - back
		var b := Vector2(w["x1"], w["z1"]) - back
		var along_x := b.x - a.x > b.y - a.y
		var long := b.x - a.x if along_x else b.y - a.y
		var mid := (a + b) * 0.5
		var hidden: int = Shapes.BOTTOM | Shapes.ENDS[0 if along_x else 2]      # a plank ends at the next one
		var put := func(from: float, to: float, y: float, high: float, thick: float, c: Color) -> void:
			var at := (from + to) * 0.5
			s.box(Vector3(a.x + at if along_x else mid.x, y, mid.y if along_x else a.y + at), Vector3(to - from if along_x else thick, high, thick if along_x else to - from), c, Basis.IDENTITY, hidden)
		s.of("wood")
		put.call(0.0, long, 1.9, 3.2, 0.16, BEAM)               # behind the joints of the planks
		var x := 0.0
		s.of("stone")
		while x < long - 0.01:                                  # stones to stand on
			var to := minf(long, x + 0.42 + 0.5 * some(n))
			put.call(x, to if long - to > 0.25 else long, 0.16, 0.30 + 0.05 * some(n + 1), 0.42, _aged(Color("a59c8d"), n, 0.28))
			x = to if long - to > 0.25 else long
			n += 1
		s.of("wood")
		for row in 8:                                         # planks, each of its own wood, none as long as the wall
			var y := 0.53 + row * 0.40
			x = 0.0
			while x < long - 0.01:
				var to := minf(long, x + 1.5 + 1.7 * some(n * 3))
				if long - to < 0.7:
					to = long
				put.call(x, to - (0.015 if to < long else 0.0), y, 0.385, 0.27 + 0.03 * some(n * 5), _aged(WOOD, n))
				x = to
				n += 1
	s.shade(0, _inside)
	var from: int = s.corners()
	s.of("wood")
	s.box(Vector3(0, 0.008, 6.7), Vector3(11.4, 0.016, 8.4), _dim(BEAM, 0.35), Basis.IDENTITY, 63 - 8)      # no grass between the boards of the floor
	for i in 12:                                              # the floor
		var x := -5.7 + i * 0.95
		s.box(Vector3(x + 0.475, 0.03, 6.7), Vector3(0.93, 0.06, 8.4), _dim(_aged(Color("c4935c"), 400 + i, 0.14), 0.72), Basis.IDENTITY, 63 - 8)
	for i in 5:                                               # and a step before it
		s.block(Vector3(-1.76 + i * 0.88, 0.04, 2.18), Vector3(0.85, 0.09, 0.62), _aged(Color("c4935c"), 440 + i, 0.14), 0.02)
	for x: float in [-6.0, -2.2, 2.2, 6.0]:                   # posts before the open front, and what they carry
		s.block(Vector3(x, 1.80, 2.5), Vector3(0.34, 3.6, 0.42), BEAM.lightened(0.05), 0.04)
	s.block(Vector3(0.0, 3.35, 2.42), Vector3(12.5, 0.42, 0.40), BEAM.lightened(0.05), 0.04)
	for side: float in [-1.0, 1.0]:                           # braces: the opening is a gate and not a hole
		s.block(Vector3(side * 1.72, 2.78, 2.42), Vector3(0.16, 1.25, 0.20), BEAM.lightened(0.10), 0.03, Basis(Vector3.BACK, side * 0.80))
	for x: float in [-3.7, 3.7]:                              # rafters within
		s.box(Vector3(x, 3.42, 6.7), Vector3(0.18, 0.22, 8.2), _dim(BEAM, 0.72))
	for z: float in [4.6, 7.0, 9.4]:
		s.box(Vector3(0, 3.62, z), Vector3(11.6, 0.20, 0.18), _dim(BEAM, 0.72))
	_windows(s)
	_roof(s, data)
	_gable(s)
	from = s.corners()
	s.of("metal")
	s.bar(Vector3(0, 3.55, 6.2), Vector3(0, 3.10, 6.2), 0.012, 0.012, 6, IRON)      # the lamp over what is for sale
	s.bar(Vector3(0, 3.12, 6.2), Vector3(0, 2.94, 6.2), 0.05, 0.26, 12, Color(TEAL, 0.6))
	s.of("plain")
	s.lump(Vector3(0, 2.93, 6.2), Vector3(0.10, 0.10, 0.10), 10, 6, Color("fff3c0"))
	return s

## The house as it is seen from the fields: the same walls, roof, windows and sign in the same places and colours, without a plank or a shingle of its own.
## The other is eight thousand triangles, and stood in every picture that looked that way (#287).
static func house_from_afar(data: Dictionary) -> RefCounted:
	var s := Shapes.new()
	var back := Vector2(0, set_back(data))
	for w: Dictionary in data["walls"]:
		var a := Vector2(w["x0"], w["z0"]) - back
		var b := Vector2(w["x1"], w["z1"]) - back
		var along_x := b.x - a.x > b.y - a.y
		var mid := (a + b) * 0.5
		var long := b.x - a.x if along_x else b.y - a.y
		s.of("stone")
		s.box(Vector3(mid.x, 0.17, mid.y), Vector3(long, 0.34, 0.42) if along_x else Vector3(0.42, 0.34, long), Color("b0a695"))
		s.of("wood")
		s.box(Vector3(mid.x, 1.95, mid.y), Vector3(long, 3.24, 0.30) if along_x else Vector3(0.30, 3.24, long), _dim(WOOD, 1.14))      # (its eight corners are all by the ground or under the eaves, where _inside makes it dark)
		if mid.y > 3.0:                                   # and from within as dark as the planks are there: its corners lie outside the room, and it was lighter from afar
			var into := Vector3(0, 0, -1) if along_x else Vector3(-signf(mid.x), 0, 0)
			var along := Vector3(long * 0.5 - 0.02, 0, 0) if along_x else Vector3(0, 0, long * 0.5 - 0.02)
			var at := Vector3(mid.x, 0, mid.y) + into * 0.17
			s.quad(at - along + Vector3(0, 0.06, 0), at + along + Vector3(0, 0.06, 0), at + along + Vector3(0, 3.5, 0), at - along + Vector3(0, 3.5, 0), _dim(WOOD, 0.80), into)
	s.shade(0, _inside)
	s.box(Vector3(0, 0.03, 6.7), Vector3(11.4, 0.06, 8.4), _dim(Color("c4935c"), 0.72))
	for x: float in [-6.0, -2.2, 2.2, 6.0]:
		s.box(Vector3(x, 1.80, 2.5), Vector3(0.34, 3.6, 0.42), BEAM.lightened(0.05))
	s.box(Vector3(0.0, 3.35, 2.42), Vector3(12.5, 0.42, 0.40), BEAM.lightened(0.05))
	for x: float in [-4.1, 4.1]:
		s.of("plain")
		s.box(Vector3(x, 1.95, 2.35), Vector3(1.24, 1.24, 0.06), CREAM)
		for i in 4:                                       # its four panes: one grey plate was seen to come and go with the distance
			s.box(Vector3(x - 0.275 + 0.55 * (i % 2), 1.70 + 0.5 * (i / 2), 2.31), Vector3(0.47, 0.42, 0.04), PANE.lightened(0.18 * (i / 2)), Basis.IDENTITY, 63 - 16)
		for side: float in [-1.0, 1.0]:
			s.box(Vector3(x + side * 0.88, 1.95, 2.33), Vector3(0.44, 1.16, 0.07), TEAL)
		s.box(Vector3(x, 1.27, 2.25), Vector3(1.30, 0.36, 0.28), BEAM.lerp(Color("5d9440"), 0.45))
	var r: Dictionary = data["house"]["roof"]
	var ridge := float(r["ridge_m"])
	var eave := float(r["eave_m"])
	var half := float(r["half_x"])
	var front := float(r["z0"]) - back.y
	var end := float(r["z1"]) - back.y
	for side: float in [-1.0, 1.0]:
		var out := Vector3(side * (ridge - eave), half, 0.0).normalized()
		s.of("shingle")
		for row in 9:                              # its rows of shingles: each a little other in colour, and dark where the row above lies over it
			var low := lerpf(0.0, 1.0, row / 9.0)
			var up := (row + 1) / 9.0
			var at := func(z: float, part: float) -> Vector3: return Vector3(side * half * (1.0 - part), lerpf(eave, ridge, part), z) + out * 0.07
			for i in 5:
				var z0 := lerpf(front, end, i / 5.0)
				var z1 := lerpf(front, end, (i + 1) / 5.0)
				s.quad(at.call(z0, low), at.call(z1, low), at.call(z1, up - 0.036), at.call(z0, up - 0.036), _aged(Color("b8523d"), 300 + row * 11 + i, 0.24), out)
			s.quad(at.call(front, up - 0.036), at.call(end, up - 0.036), at.call(end, up), at.call(front, up), _dim(Color("b8523d"), 0.50), (Vector3(side * half, eave - ridge, 0.0).normalized() + out * 0.5).normalized())      # (it is the edge of the row above, and looks down the slope as that does)
		s.quad(Vector3(side * half, eave, front), Vector3(0, ridge, front), Vector3(0, ridge, end), Vector3(side * half, eave, end), _dim(BEAM, 0.62), -out)
		s.of("painted")
		for z: float in [front + 0.01, end - 0.01]:
			s.box(Vector3(side * 3.52, (ridge + eave) * 0.5 - 0.05, z), Vector3(7.72, 0.24, 0.10), CREAM.darkened(0.06), Basis(Vector3.BACK, -side * atan2(ridge - eave, half)))
	s.of("wood")
	for z: float in [2.30, 10.90]:
		s.tri(Vector3(-6.2, 3.4, z), Vector3(6.2, 3.4, z), Vector3(0.0, 6.35, z), WOOD.lightened(0.08).darkened(0.07), Vector3(0, 0, -1 if z < 5.0 else 1))
	s.of("stone")
	s.box(Vector3(3.3, 5.60, 8.7), Vector3(0.70, 2.30, 0.80), Color("9b5d49"))
	s.of("plain")
	s.bar(Vector3(0, 4.62, 2.28), Vector3(0, 4.62, 2.19), 0.92, 0.92, 16, BEAM.lightened(0.05))
	s.bar(Vector3(0, 4.62, 2.19), Vector3(0, 4.62, 2.17), 0.80, 0.80, 16, CREAM)
	var leans := Basis(Vector3.BACK, -0.28)
	s.lump(Vector3(0, 4.60, 2.10), Vector3(0.24, 0.58, 0.20), 8, 6, Color("ffcf3f"), leans)
	for side: float in [-1.0, 1.0]:
		s.leaf(Vector3(0, 4.60, 2.10) + leans * Vector3(side * 0.07, -0.52, -0.10), (leans * Vector3(side, 0, -0.25)).normalized(), 0.44, 0.13, 0.82, 0.25, 3, Color("4f8a34"), Color("9ccb57"))
	return s

## Which way a stand faces (#298): 0 for one of the rows, which look to the door; a quarter turn for one that stands along a side wall, which looks
## into the room. Its price tag hangs on that side, and its board is on the wall behind it.
static func stand_faces(data: Dictionary, stand: Vector2) -> float:
	var h: Dictionary = data["house"]
	if stand.x < float(h["x0"]) + 1.2:
		return -PI * 0.5
	if stand.x > float(h["x1"]) - 1.2:
		return PI * 0.5
	return 0.0

## What a tool takes with one blow, as cells of a field on a board behind its stand, the player at the lower edge. No word says what a tool is for, so
## this does: nine cells, a fan, a great square; and for the one that takes no corn, what it is for instead. The cells are the ones of the data.
static func board(s: RefCounted, data: Dictionary, id: String, at: Vector3) -> void:
	const CELL := 0.112
	const FRONT := 63 - 16                                    # only the side that is seen
	s.of("wood")
	s.block(at, Vector3(1.24, 1.12, 0.06), _dim(BEAM.lightened(0.12), 0.95), 0.02)
	s.of("plain")
	s.box(at + Vector3(0, 0, -0.032), Vector3(1.12, 1.00, 0.01), Color("1f4a34"), Basis.IDENTITY, FRONT)
	var rows: Array = Rules.disc(int(data[id]["across"])) if data[id].has("across") else data[id].get("rows", [])
	var foot := at + Vector3(0, -0.29, -0.042)
	var act := String(data["tools"].filter(func(t: Dictionary) -> bool: return t["id"] == id)[0]["act"])
	if act == "blast":
		_board_thrown(s, rows, at + Vector3(0, 0, -0.042))
		return
	if act == "orbit":                                        # (#297) a ring of cells round who holds it: as many cells out as the data's ring is wide
		var out := roundi(float(data[id]["radius_cm"]) / 100.0 / float(data["world"]["cell_m"]))
		var mid := at + Vector3(0, 0.02, -0.042)
		for dz in range(-out, out + 1):
			for dx in range(-out, out + 1):
				if dx * dx + dz * dz <= out * out and (dx != 0 or dz != 0):      # the cells whose middle the ring reaches
					s.box(mid + Vector3(dx * CELL, dz * CELL, 0), Vector3(CELL - 0.018, CELL - 0.018, 0.01), Color("ffd23f"), Basis.IDENTITY, FRONT)
		s.lump(mid + Vector3(0, 0, -0.012), Vector3(0.045, 0.045, 0.012), 10, 4, Color("fff6e0"))
		return
	s.lump(foot + Vector3(0, -0.13, 0), Vector3(0.045, 0.045, 0.012), 10, 4, Color("fff6e0"))      # who holds it
	if act in ["quake", "roll", "fan"]:                       # (#299) the cells each of the three reaches, from the data's own numbers; who holds it is in the middle of the quake's
		var cell_m := float(data["world"]["cell_m"])
		var lanes: Array = []
		if act == "fan":
			var half := deg_to_rad(float(data[id]["spread_deg"])) * 0.5
			for k in int(data[id]["lanes"]):
				lanes.append(Vector2.DOWN.rotated(lerpf(-half, half, k / float(int(data[id]["lanes"]) - 1))))
		for row in 7:
			for i in range(-4, 5):
				var p := Vector2(i, row + 1.125) * cell_m
				var takes := false
				if act == "quake":
					p = Vector2(i, row - 3) * cell_m
					takes = p.length() <= float(data[id]["radius_cm"]) / 100.0 * 0.62 and p.length() > 0.1      # (the board is seven cells high: the ring is drawn at a little less than two thirds)
				elif act == "roll":
					takes = absf(p.x) <= float(data[id]["width_cm"]) / 200.0 + 0.001
				else:
					takes = p.length() <= float(data[id]["reach_cm"]) / 100.0 and lanes.any(func(d: Vector2) -> bool: return p.dot(d) > 0.2 and absf(p.cross(d)) <= float(data[id]["petal_cm"]) / 100.0)
				s.box(foot + Vector3(i * CELL, row * CELL, 0), Vector3(CELL - 0.018, CELL - 0.018, 0.01), Color("ffd23f") if takes else Color("2f6446"), Basis.IDENTITY, FRONT)
		if act == "quake":
			s.lump(foot + Vector3(0, 3.0 * CELL, -0.012), Vector3(0.045, 0.045, 0.012), 10, 4, Color("fff6e0"))
		return
	if act in ["arc", "disc", "chain"]:                       # (#298) the cells each of the three reaches, drawn from the data's own numbers
		var cell_m := float(data["world"]["cell_m"])
		for row in 7:
			for i in range(-4, 5):
				var p := Vector2(i, row + 1.125) * cell_m            # this cell's middle, in metres from who holds it: the first row 0.9 m before the feet, as one stands before corn
				var takes := false
				if act == "arc":
					takes = p.length() >= float(data[id]["inner_cm"]) / 100.0 and p.length() <= float(data[id]["reach_cm"]) / 100.0 and absf(Vector2.DOWN.angle_to(p)) <= deg_to_rad(float(data[id]["arc_deg"])) * 0.5
				elif act == "disc":
					takes = absf(p.x) <= float(data[id]["radius_cm"]) / 100.0
				else:                                                # the spark's way from plant to plant: the first straight ahead, then a crooked line
					takes = [Vector2i(0, 1), Vector2i(1, 2), Vector2i(1, 3), Vector2i(0, 4), Vector2i(-1, 5), Vector2i(-2, 5), Vector2i(-3, 4), Vector2i(-3, 3), Vector2i(-2, 2), Vector2i(-3, 1), Vector2i(2, 4), Vector2i(3, 5), Vector2i(3, 6), Vector2i(2, 6)].slice(0, int(data[id]["jumps"]) + 1).has(Vector2i(i, row))
				s.box(foot + Vector3(i * CELL, row * CELL, 0), Vector3(CELL - 0.018, CELL - 0.018, 0.01), Color("ffd23f") if takes else Color("2f6446"), Basis.IDENTITY, FRONT)
		if act == "disc":                                      # and that it comes back: a small wheel at the far end, and an arrow home
			s.lump(foot + Vector3(0, 7.2 * CELL, -0.012), Vector3(0.05, 0.05, 0.012), 10, 4, Color("e2603a"))
			for k in range(1, 6):
				s.lump(foot + Vector3(0.34, (7.2 - k * 1.2) * CELL, -0.012), Vector3(0.016, 0.016, 0.010), 8, 4, Color("fff6e0"))
		return
	if act == "beam":                                         # (#297) a lane three cells wide, as the light mostly cuts, from who holds it to the board's upper edge and beyond it
		for row in 7:
			for i in range(-4, 5):
				s.box(foot + Vector3(i * CELL, row * CELL, 0), Vector3(CELL - 0.018, CELL - 0.018, 0.01), Color("ffd23f") if absi(i) <= 1 else Color("2f6446"), Basis.IDENTITY, FRONT)
		return
	if rows.is_empty():
		var straw := Color("e0b45a")
		s.box(foot + Vector3(0, 0.26, 0), Vector3(0.07, 0.56, 0.01), straw, Basis.IDENTITY, FRONT)
		s.box(foot + Vector3(0, 0.36, 0), Vector3(0.52, 0.09, 0.01), straw, Basis.IDENTITY, FRONT)
		s.lump(foot + Vector3(0, 0.60, 0), Vector3(0.12, 0.12, 0.012), 12, 4, straw)
		for p: Vector3 in [Vector3(-0.30, 0.12, 0), Vector3(0.24, 0.20, 0), Vector3(0.05, 0.40, -0.01), Vector3(-0.12, 0.52, -0.01)]:
			s.lump(foot + p, Vector3(0.045, 0.045, 0.014), 8, 4, Color("fffaf0"))
		return
	for row in 7:
		for i in range(-4, 5):
			var takes: bool = row < rows.size() and absi(i) * 2 < int(rows[row])
			s.box(foot + Vector3(i * CELL, row * CELL, 0), Vector3(CELL - 0.018, CELL - 0.018, 0.01), Color("ffd23f") if takes else Color("2f6446"), Basis.IDENTITY, FRONT)

## And for what is thrown (#272): a round patch that does not begin at who holds it, but lies where the way through the air comes down, round its middle.
static func _board_thrown(s: RefCounted, rows: Array, at: Vector3) -> void:
	const CELL := 0.076
	const FRONT := 63 - 16
	var mid := at + Vector3(0.18, 0.12, 0)
	for row in rows.size():
		for i in int(rows[row]):
			s.box(mid + Vector3((i - (int(rows[row]) - 1) * 0.5) * CELL, (row - (rows.size() - 1) * 0.5) * CELL, 0), Vector3(CELL - 0.014, CELL - 0.014, 0.01), Color("ffd23f"), Basis.IDENTITY, FRONT)
	var from := at + Vector3(-0.44, -0.38, -0.012)
	s.lump(from, Vector3(0.05, 0.05, 0.012), 10, 4, Color("fff6e0"))
	for k in range(1, 9):
		var t := k / 9.0
		s.lump(from.lerp(mid + Vector3(0, 0, -0.012), t) + Vector3(-0.10, 0.26, 0) * 4.0 * t * (1.0 - t), Vector3(0.017, 0.017, 0.010), 8, 4, Color("fff6e0"))
	s.lump(mid + Vector3(0, 0, -0.012), Vector3(0.042, 0.042, 0.012), 10, 4, Color("e2603a"))

static func _windows(s: RefCounted) -> void:
	for x: float in [-4.1, 4.1]:
		var at := Vector3(x, 1.95, 2.385)
		s.of("painted")
		s.box(at, Vector3(1.24, 1.14, 0.06), Color(CREAM, 0.9))
		s.of("plain")
		for i in 2:
			for j in 2:                                      # four panes, the upper ones with the sky in them
				var p := at + Vector3(-0.275 + 0.55 * i, -0.25 + 0.5 * j, -0.02)
				s.box(p, Vector3(0.47, 0.42, 0.06), PANE.lightened(0.18 * j))
				s.quad(p + Vector3(-0.17, -0.16, -0.032), p + Vector3(-0.08, -0.16, -0.032), p + Vector3(0.14, 0.16, -0.032), p + Vector3(0.05, 0.16, -0.032), PANE.lightened(0.55), Vector3(0, 0, -1))
		s.of("painted")
		s.box(at + Vector3(0, 0.62, -0.05), Vector3(1.44, 0.11, 0.18), Color(CREAM, 0.9))
		for side: float in [-1.0, 1.0]:                       # shutters
			s.block(at + Vector3(side * 0.88, 0, -0.03), Vector3(0.44, 1.16, 0.07), TEAL, 0.02)
			for i in 6:
				s.box(at + Vector3(side * 0.88, -0.42 + 0.168 * i, -0.075), Vector3(0.32, 0.075, 0.03), TEAL.lightened(0.14))
		s.of("wood")
		s.block(at + Vector3(0, -0.74, -0.13), Vector3(1.30, 0.24, 0.28), BEAM.lightened(0.12), 0.03)      # and flowers under them
		s.of("plain")
		for i in 11:
			var a := at + Vector3(-0.56 + 0.112 * i, -0.60 + 0.07 * some(i + 90), -0.14 + 0.05 * (some(i * 3) - 0.5))
			s.lump(a, Vector3(0.075, 0.075, 0.075), 5, 3, Color("5d9440").lightened(0.18 * some(i)))
			if i % 2 == 0:
				s.lump(a + Vector3(0, 0.08, -0.03), Vector3(0.048, 0.040, 0.048), 5, 3, [Color("ffd23f"), Color("ff7a5c"), Color("fff3d8")][i / 2 % 3])

## Two slopes of shingles, each row a little over the one below it, no two of quite the same red.
static func _roof(s: RefCounted, data: Dictionary) -> void:
	var r: Dictionary = data["house"]["roof"]                 # the rules know it too: it stops what flies (#272)
	var ridge := float(r["ridge_m"])
	var eave := float(r["eave_m"])
	var half := float(r["half_x"])
	var front := float(r["z0"]) - set_back(data)
	var back := float(r["z1"]) - set_back(data)
	s.of("shingle")
	const ROWS := 9
	for side: float in [-1.0, 1.0]:
		var up := Vector3(-side * half, ridge - eave, 0.0)
		var out := Vector3(side * (ridge - eave), half, 0.0).normalized()
		for row in ROWS:
			var low := Vector3(side * half, eave, 0) + up * (row / float(ROWS))
			var top := Vector3(side * half, eave, 0) + up * ((row + 1.12) / float(ROWS)) - out * 0.02
			low += out * 0.07
			var z := front - 0.30 * (row % 2)
			while z < back:
				var a := maxf(z, front)
				var b := minf(z + 0.60, back)
				var c := _aged(Color("b8523d"), int(z * 100.0) + row * 977 + int(side), 0.30)
				s.quad(low + Vector3(0, 0, a), low + Vector3(0, 0, b - 0.012), top + Vector3(0, 0, b - 0.012), top + Vector3(0, 0, a), c, out)
				s.quad(low + Vector3(0, 0, a), low + Vector3(0, 0, b - 0.012), low - out * 0.08 + Vector3(0, 0, b - 0.012), low - out * 0.08 + Vector3(0, 0, a), _dim(c, 0.55), -up.normalized())
				z += 0.60
		var lip := Vector3(side * half, eave, 0.0)                  # a board behind the lowest shingles, down to the one under the roof: a hand's breadth of sky was between the two
		s.quad(lip + out * 0.06 + Vector3(0, 0, front + 0.05), lip + out * 0.06 + Vector3(0, 0, back - 0.05), lip - out * 0.03 + Vector3(0, 0, back - 0.05), lip - out * 0.03 + Vector3(0, 0, front + 0.05), _dim(BEAM, 0.55), Vector3(side, 0, 0))
		s.quad(lip - out * 0.03 + Vector3(0, 0, front + 0.05), Vector3(0.0, ridge - 0.02, front + 0.05), Vector3(0.0, ridge - 0.02, back - 0.05), lip - out * 0.03 + Vector3(0, 0, back - 0.05), _dim(BEAM, 0.62), -out)
		s.of("painted")
		for z: float in [front + 0.01, back - 0.01]:                         # the boards at its ends
			s.box(Vector3(side * 3.52, (ridge + eave) * 0.5 - 0.05, z), Vector3(7.72, 0.24, 0.10), CREAM.darkened(0.06), Basis(Vector3.BACK, -side * atan2(ridge - eave, half)))
	s.of("shingle")
	s.bar(Vector3(0, ridge + 0.06, front - 0.03), Vector3(0, ridge + 0.06, back + 0.03), 0.12, 0.12, 6, Color("9a4030"))
	s.of("stone")
	for row in 9:                                             # the chimney
		for i in 2:
			var c := _aged(Color("a8624c"), 700 + row * 2 + i, 0.22)
			s.box(Vector3(3.3, 4.55 + row * 0.24, 8.7 + (-0.20 if i == 0 else 0.20) * (1.0 if row % 2 == 0 else 0.6)), Vector3(0.62, 0.225, 0.40), c)
	s.block(Vector3(3.3, 6.68, 8.7), Vector3(0.80, 0.14, 0.94), Color("8d8478"), 0.03)

## The triangle over the front: upright boards, and a corncob for whoever wonders what is done here.
## The underside of the roof, `x` metres from the middle of the house.
static func under(x: float) -> float:
	return 6.37 - (6.4 - 3.3) / 7.05 * absf(x)

static func _gable(s: RefCounted) -> void:
	s.of("wood")
	for i in 25:
		var x := -6.0 + i * 0.5
		if absf(x) < 6.2:
			var c := _aged(WOOD.lightened(0.08), 800 + i, 0.14)
			var left := under(x - 0.24) - 3.4          # as high as the roof: they ended a hand lower, and the sky was between them and the board of the eaves
			var right := under(x + 0.24) - 3.4
			for z: float in [2.30, 10.90]:
				var out := Vector3(0, 0, -1 if z < 5.0 else 1)
				s.quad(Vector3(x - 0.24, 3.4, z), Vector3(x + 0.24, 3.4, z), Vector3(x + 0.24, 3.4 + right, z), Vector3(x - 0.24, 3.4 + left, z), c, out)
	for z: float in [2.42, 10.78]:                             # behind the boards, and seen from within
		for side: float in [-1.0, 1.0]:
			for x: float in [-6.2, 6.2]:
				s.quad(Vector3(x, 3.4, z), Vector3(0, 3.4, z), Vector3(0, under(0.0), z), Vector3(x, under(x), z), _dim(BEAM, 0.60), Vector3(0, 0, side))
	var at := Vector3(0, 4.62, 2.22)
	s.bar(at + Vector3(0, 0, 0.06), at - Vector3(0, 0, 0.03), 0.92, 0.92, 28, BEAM.lightened(0.05))
	s.bar(at - Vector3(0, 0, 0.03), at - Vector3(0, 0, 0.05), 0.80, 0.80, 28, CREAM)
	cob(s, at - Vector3(0, 0.02, 0.12), 0.21, 0.55, Basis(Vector3.BACK, -0.28))

## A corncob as a sign: rows of kernels, and its leaves.
static func cob(s: RefCounted, at: Vector3, thick: float, high: float, turn := Basis.IDENTITY) -> void:
	var was: String = s.of("plain")
	s.lump(at, Vector3(thick * 0.92, high * 0.98, thick * 0.92), 10, 8, Color("eda91f"), turn)
	for row in 9:
		var y := -0.80 + row * 0.20
		var r := thick * sqrt(1.0 - y * y * 0.80)
		for i in 9:
			var a := TAU * (i + 0.5 * (row % 2)) / 9.0
			s.lump(at + turn * Vector3(cos(a) * r, y * high, sin(a) * r), Vector3(thick * 0.30, high * 0.105, thick * 0.30), 6, 4, Color("ffcf3f").lightened(0.12 * some(row * 9 + i)))
	for side: float in [-1.0, 1.0]:
		var out := turn * Vector3(side, 0, -0.25).normalized()
		s.leaf(at + turn * Vector3(side * thick * 0.35, -high * 0.95, -thick * 0.5), out, thick * 2.1, thick * 0.62, high * 1.5, high * 0.45, 5, Color("4f8a34"), Color("9ccb57"))
	s.of(was)

# ---- the popcorn maker -------------------------------------------------------------------------------------------------------

## A cart with a glass box on it, a kettle in the box and a striped roof over it. Around its own middle.
static func machine() -> RefCounted:
	var s := Shapes.new()
	s.of("painted")
	var red := Color(RED, 0.55)
	s.block(Vector3(0, 0.56, 0), Vector3(1.84, 0.62, 1.84), red, 0.05)
	s.block(Vector3(0, 0.92, 0), Vector3(2.04, 0.12, 2.04), Color(CREAM, 0.7), 0.03)
	s.of("metal")
	s.block(Vector3(0, 0.27, 0), Vector3(1.92, 0.09, 1.92), GOLD, 0.03)
	for side: float in [-1.0, 1.0]:                           # wheels, and a panel with a popcorn on each side one walks past
		for x: float in [-0.56, 0.56]:
			var hub := Vector3(x, 0.36, side * 0.99)
			var out := Vector3(0, 0, side)
			s.of("rubber")
			_ring(s, hub, out, 0.36, 0.29, 0.07, Color(0.27, 0.24, 0.22, 0.8), 15)
			s.of("metal")
			s.bar(hub, hub + out * 0.07, 0.085, 0.07, 10, GOLD)
			for i in 6:
				var a := Basis(Vector3.BACK, TAU * i / 6.0) * Vector3.UP
				s.pipe(hub + out * 0.03 + a * 0.06, hub + out * 0.03 + a * 0.31, 0.020, 0.020, 4, CREAM)
		s.of("painted")
		_medal(s, Vector3(0, 0.62, side * 0.925), Vector3(0, 0, side), 0.24)
	_medal(s, Vector3(-0.925, 0.62, 0), Vector3(-1, 0, 0), 0.24)
	s.of("metal")
	for x: float in [-0.90, 0.90]:                            # posts of brass, and the bars of the glass
		for z: float in [-0.90, 0.90]:
			s.pipe(Vector3(x, 0.96, z), Vector3(x, 2.46, z), 0.050, 0.050, 8, GOLD)
			s.lump(Vector3(x, 0.99, z), Vector3(0.085, 0.05, 0.085), 7, 4, GOLD)
			s.lump(Vector3(x, 2.42, z), Vector3(0.085, 0.05, 0.085), 7, 4, GOLD)
	for side: float in [-1.0, 1.0]:
		s.bar(Vector3(-0.90, 1.0, side * 0.90), Vector3(0.90, 1.0, side * 0.90), 0.026, 0.026, 6, GOLD)
		s.bar(Vector3(side * 0.90, 1.0, -0.90), Vector3(side * 0.90, 1.0, 0.90), 0.026, 0.026, 6, GOLD)
	# the roof: a striped cloth in twelve pieces, its hem in scallops
	s.of("cloth")
	var top := Vector3(0, 3.16, 0)
	for i in 16:
		var a := TAU * i / 16.0
		var b := TAU * (i + 1) / 16.0
		var c := RED if i % 2 == 0 else CREAM
		var at := func(t: float, r: float, y: float) -> Vector3:      # round above, square at the hem
			var v := Vector2(cos(t), sin(t))
			var sq := v / maxf(absf(v.x), absf(v.y))
			var w := v.lerp(sq, 0.72) * r
			return Vector3(w.x, y, w.y)
		var ring := [[1.14, 2.56], [0.86, 2.80], [0.44, 3.02]]
		for k in 2:
			var p: Vector3 = at.call(a, ring[k][0], ring[k][1])
			var q: Vector3 = at.call(b, ring[k][0], ring[k][1])
			var q1: Vector3 = at.call(b, ring[k + 1][0], ring[k + 1][1])
			var p1: Vector3 = at.call(a, ring[k + 1][0], ring[k + 1][1])
			s.quad(p, q, q1, p1, c, ((p + q) * Vector3(1, 0, 1)).normalized() * 0.55 + Vector3.UP * 0.8)
		s.tri(at.call(a, ring[2][0], ring[2][1]), at.call(b, ring[2][0], ring[2][1]), top, c, Vector3.UP)
		var h0: Vector3 = at.call(a, 1.14, 2.56)
		var h1: Vector3 = at.call(b, 1.14, 2.56)
		var face := ((h0 + h1) * Vector3(1, 0, 1)).normalized()
		s.quad(h0, h1, h1 - Vector3(0, 0.13, 0), h0 - Vector3(0, 0.13, 0), c, face)
		s.tri(h0 - Vector3(0, 0.13, 0), h1 - Vector3(0, 0.13, 0), (h0 + h1) * 0.5 - Vector3(0, 0.24, 0), c, face)
	s.box(Vector3(0, 2.49, 0), Vector3(1.94, 0.05, 1.94), Color("f7e9c8"))
	s.of("plain")
	popcorn(s, top + Vector3(0, 0.12, 0), 0.24)               # and a popcorn on the top
	# the kettle hangs from the roof and tips over the tray
	for side: float in [-1.0, 1.0]:
		s.of("metal")
		s.bar(Vector3(side * 0.46, 2.46, 0), Vector3(side * 0.46, 1.92, 0), 0.022, 0.022, 6, IRON)
	s.bar(Vector3(-0.50, 1.92, 0), Vector3(0.50, 1.92, 0), 0.020, 0.020, 6, IRON)
	s.bar(Vector3(0, 1.74, 0), Vector3(0, 2.06, 0), 0.27, 0.37, 16, IRON)
	_ring(s, Vector3(0, 2.05, 0), Vector3.UP, 0.40, 0.34, 0.05, Color(0.80, 0.82, 0.84, 0.35), 16)
	# the trough towards the middle of the yard: what waits is seen in it from the corn and from the house
	for z: float in [-0.74, 0.74]:
		s.block(Vector3(1.24, 0.82, z), Vector3(0.54, 0.48, 0.07), IRON, 0.02)
	s.block(Vector3(1.50, 0.82, 0), Vector3(0.07, 0.48, 1.55), IRON.lightened(0.10), 0.02)
	s.box(Vector3(1.24, 0.62, 0), Vector3(0.52, 0.06, 1.44), IRON.darkened(0.3))
	s.of("wood")
	for z: float in [-0.62, 0.62]:
		s.bar(Vector3(1.42, 0.60, z), Vector3(1.05, 0.30, z), 0.03, 0.03, 6, BEAM)
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color:
		var by := 0.62 + 0.38 * smoothstep(0.0, 0.75, p.y)
		if out.y < -0.3:
			by *= 0.6
		return _dim(c, by))
	return s

## The panes, and the streaks of light on them.
static func glass() -> RefCounted:
	var s := Shapes.new()
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		var at := func(x: float, y: float) -> Vector3: return turn * Vector3(x, y, 0.905)
		s.quad(at.call(-0.86, 1.02), at.call(0.86, 1.02), at.call(0.86, 2.44), at.call(-0.86, 2.44), Color(0.78, 0.92, 1.0, 0.10), turn * Vector3.BACK)
		for k in 2:
			var x := -0.55 + 0.34 * k
			var w := 0.20 - 0.11 * k
			s.quad(at.call(x, 1.10), at.call(x + w, 1.10), at.call(x + w + 0.62, 2.36), at.call(x + 0.62, 2.36), Color(1, 1, 1, 0.20), turn * Vector3.BACK)
	return s

static func _ring(s: RefCounted, at: Vector3, way: Vector3, r_out: float, r_in: float, deep: float, c: Color, sides: int) -> void:
	var x := way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.UP).normalized()
	var y := x.cross(way)
	s.pipe(at, at + way * deep, r_out, r_out, sides, c)
	s.pipe(at, at + way * deep, r_in, r_in, sides, c, true)
	for i in sides:
		var a := x * cos(TAU * i / sides) + y * sin(TAU * i / sides)
		var b := x * cos(TAU * (i + 1) / sides) + y * sin(TAU * (i + 1) / sides)
		s.quad(at + way * deep + a * r_in, at + way * deep + b * r_in, at + way * deep + b * r_out, at + way * deep + a * r_out, c, way)

static func _medal(s: RefCounted, at: Vector3, way: Vector3, r: float) -> void:
	var was: String = s.of("metal")
	s.bar(at, at + way * 0.02, r, r, 16, GOLD)
	s.bar(at + way * 0.02, at + way * 0.032, r * 0.84, r * 0.84, 16, CREAM)
	var x := way.cross(Vector3.UP).normalized()
	s.of("plain")
	for i in 5:
		var a := i * TAU / 5.0 + 0.3
		s.lump(at + way * 0.05 + (x * cos(a) + Vector3.UP * sin(a)) * r * 0.32, Vector3.ONE * r * 0.30, 6, 4, [Color("fffdf4"), Color("fff0d2"), Color("ffd977")][i % 3])
	s.of(was)

# ---- the stall ---------------------------------------------------------------------------------------------------------------

static func stall() -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	for i in 9:                                               # the counter: upright boards all round
		var x := -1.2 + i * 0.30
		for side: float in [-1.0, 1.0]:
			s.box(Vector3(x, 0.50, side * 0.72), Vector3(0.285, 0.96, 0.06), _aged(Color("cf9656"), 900 + i * 2 + int(side), 0.16))
	for i in 5:
		for side: float in [-1.0, 1.0]:
			s.box(Vector3(side * 1.33, 0.50, -0.56 + i * 0.28), Vector3(0.06, 0.96, 0.265), _aged(Color("cf9656"), 940 + i * 2 + int(side), 0.16))
	s.block(Vector3(0, 0.09, 0), Vector3(2.76, 0.16, 1.56), BEAM, 0.03)
	s.block(Vector3(0, 1.03, 0), Vector3(2.96, 0.10, 1.84), Color("ecca92"), 0.03)
	for x: float in [-1.34, 1.34]:
		for z: float in [-0.74, 0.74]:
			s.block(Vector3(x, 1.72, z), Vector3(0.11, 1.40, 0.11), BEAM.lightened(0.08), 0.02)
	s.of("cloth")
	const PARTS := 11
	var wide := 3.40 / PARTS
	for i in PARTS:                                           # the striped roof, hanging a little between its beams, and its scallops
		var x := -1.70 + i * wide
		var c := TEAL if i % 2 == 0 else CREAM
		for side: float in [-1.0, 1.0]:
			var ridge := Vector3(0, 2.94, 0)
			var half := Vector3(0, 2.62, side * 0.68)
			var hem := Vector3(0, 2.42, side * 1.32)
			var to := Vector3(wide, 0, 0)
			var at := Vector3(x, 0, 0)
			s.quad(at + hem, at + hem + to, at + half + to, at + half, c, Vector3(0, 0.95, side * 0.30))
			s.quad(at + half, at + half + to, at + ridge + to, at + ridge, c.lightened(0.05), Vector3(0, 0.90, side * 0.43))
			var low := Vector3(0, 0.16, 0)
			s.quad(at + hem - low, at + hem + to - low, at + hem + to, at + hem, _dim(c, 0.94), Vector3(0, 0, side))
			for k in 4:
				var a := PI * k / 4.0
				var b := PI * (k + 1) / 4.0
				var mid := at + hem + to * 0.5 - low
				s.tri(mid, mid + Vector3(-cos(a) * wide * 0.5, -sin(a) * 0.12, 0), mid + Vector3(-cos(b) * wide * 0.5, -sin(b) * 0.12, 0), _dim(c, 0.94), Vector3(0, 0, side))
			s.quad(at + hem, at + hem + to, at + ridge + to, at + ridge, _dim(c, 0.55), Vector3(0, -0.93, -side * 0.37))      # from below
	s.of("wood")
	s.bar(Vector3(-1.72, 2.95, 0), Vector3(1.72, 2.95, 0), 0.045, 0.045, 8, BEAM)
	# over it a coin as large as a wheel: this is where money is
	s.bar(Vector3(0, 2.95, 0), Vector3(0, 3.30, 0), 0.05, 0.05, 8, BEAM)
	for side: float in [-1.0, 1.0]:
		s.of("metal")
		s.bar(Vector3(0, 3.62, 0), Vector3(0, 3.62, side * 0.06), 0.40, 0.38, 24, GOLD)
		_ring(s, Vector3(0, 3.62, side * 0.06), Vector3(0, 0, side), 0.36, 0.29, 0.03, GOLD.lightened(0.2), 24)
		s.lump(Vector3(0, 3.62, side * 0.07), Vector3(0.10, 0.20, 0.035), 10, 6, GOLD.lightened(0.35))
	s.of("plain")
	for i in 3:                                               # on the counter: bags of popcorn, and money
		bag(s, Vector3(0.36 + i * 0.36, 1.08, 0.12 * (i % 2) - 0.12), 0.16, 0.34)
	for i in 3:
		s.of("metal")
		for k in 2 + i * 2:
			var on := Vector3(-1.02 + i * 0.23, 1.08 + k * 0.032, -0.42 + 0.05 * i)
			if k == 1 + i * 2:                        # the uppermost has a face, the others only an edge
				s.bar(on, on + Vector3(0, 0.028, 0), 0.095, 0.095, 12, _aged(GOLD, k + i * 7, 0.10))
			else:
				s.pipe(on, on + Vector3(0, 0.028, 0), 0.095, 0.095, 12, _aged(GOLD, k + i * 7, 0.30))
	s.shade(0, func(p: Vector3, _out: Vector3, c: Color) -> Color: return _dim(c, (0.66 + 0.34 * smoothstep(0.0, 0.8, p.y)) * (0.86 if p.y > 0.9 and p.y < 2.3 else 1.0)))
	return s

## One popcorn, `size` from its middle to its rim. A heap that is seen from a way off is made of pieces with fewer clouds.
static func popcorn(s: RefCounted, at: Vector3, size: float, clouds := 4, round := Vector2i(7, 4)) -> void:
	var from: int = s.corners()
	var turned := at.x * 7.0 + at.z * 3.0
	for i: int in Array(range(clouds)) + ([4] if clouds > 2 else []):      # four clouds that burst out of one skin, none like the next, and a bit of the skin
		var a := i * 1.75 + turned
		var way := Vector3(cos(a), [0.35, -0.25, 0.75, 0.05, -0.55][i], sin(a) * 0.9)
		var big: float = [0.62, 0.55, 0.52, 0.47, 0.30][i]
		s.knob(at + way * size * [0.40, 0.44, 0.38, 0.50, 0.34][i], Vector3(big, big * 0.88, big) * size, round.x, round.y, Color("fffaf0") if i < 4 else Color("e0a23c"), 0.22, i + 3)
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color:      # it is drawn without light: white where it swells, butter in the folds and underneath
		var folds := 1.0 - smoothstep(0.42, 0.88, p.distance_to(at) / size)
		return c.lerp(Color("eec778"), 0.80 * folds).lerp(Color("d9b98a"), 0.38 * smoothstep(0.05, -0.9, out.y)))
	s.to_the_sky(from, 1.0)                                # and where it is drawn in the light, light comes through it: its underside is no stone's

## A paper bag in stripes, full to the top and over it.
static func bag(s: RefCounted, at: Vector3, wide: float, high: float) -> void:
	var was: String = s.of("plain")
	for i in 12:
		var a := TAU * i / 12.0
		var b := TAU * (i + 1) / 12.0
		var low := func(t: float) -> Vector3: return at + Vector3(cos(t) * wide * 0.66, 0, sin(t) * wide * 0.66)
		var top := func(t: float) -> Vector3: return at + Vector3(cos(t) * wide, high, sin(t) * wide)
		s.quad(low.call(a), low.call(b), top.call(b), top.call(a), RED if i % 2 == 0 else CREAM.lightened(0.3), Vector3(cos((a + b) * 0.5), -0.1, sin((a + b) * 0.5)).normalized())
	for i in 8:
		var a := i * 2.4
		var r := wide * 0.72 * sqrt(i / 8.0)
		popcorn(s, at + Vector3(cos(a) * r, high + wide * (0.36 * (1.0 - r / wide) - 0.04), sin(a) * r), wide * 0.48, 2)
	s.of(was)

# ---- the edge of the world --------------------------------------------------------------------------------------

static func fence(long: float) -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	s.bar(Vector3(0, 0, 0), Vector3(0, 1.28, 0), 0.10, 0.085, 7, BEAM.lightened(0.06), BEAM.lightened(0.20))
	for i in 3:
		var y := 0.38 + i * 0.36
		s.box(Vector3(long * 0.5, y + 0.02 * (i % 2), 0.03), Vector3(long, 0.13, 0.05), _aged(WOOD, 960 + i, 0.2), Basis(Vector3.BACK, 0.008 * (i - 1)))
	return s
