extends Node3D
## The corn as it is seen, in three ways by how far it is:
## - near, a plant as it is; a few steps away the same plant with a fifth of the corners. Both in small squares of cells, one multimesh each;
## - far, two plants by two as one clump of a few triangles, in big squares of four small ones.
## A plant that falls leaves its squares' lists, and a square is written anew once a tick, however many fell in it. The small squares are made when
## the player comes near, a few a tick, and the clumps stay until they are ready: neither a walk nor a cleared field costs one long frame.

const Shapes := preload("res://src/view/shapes.gd")
const SIDE := 12                          # cells along one side of a small square
const BIG := 24                           # and of a big one
const BLOCK := 2                          # and of a clump: fields are made of such blocks (field.gd), so a clump is of one field
const WHOLE_WITHIN := 6.0                 # metres to a small square in which its plants are drawn whole
const CLUMPS_BEYOND := 16.0               # metres to a big square from which its corn is clumps
const BARE_BEYOND := 34.0                 # and from which a clump is one triangle a plant
const AHEAD := 8.0                        # metres before that at which its small squares are made
const GONE_BEYOND := 28.0                 # and from which they are given up again: however far one walks, there are never more than those around
const MAKE_A_TICK := 1                    # small squares made in one tick
const WRITE_A_TICK := 12                  # squares written anew in one tick, the nearest first

var material: ShaderMaterial = null        # of the corn that is near
var far: ShaderMaterial = null             # of the clumps: the same without what a blow does
var _field: RefCounted = null
var _across := 0                          # big squares along the world
var _big: Dictionary = {}                 # number -> {box: Rect2, blocks: PackedInt32Array, node, near: bool, stand: int, small: [numbers]}
var _small: Dictionary = {}               # number -> {box: Rect2, cells: PackedInt32Array, node or null, rows}
var _old: Dictionary = {}                 # small squares to write anew
var _old_big: Dictionary = {}             # and big ones
var _to_make: Array = []                  # small squares wanted soon, the nearest last
var _whole: ArrayMesh = null
var _plain: ArrayMesh = null
var _clump: ArrayMesh = null
var _bare: ArrayMesh = null
var _eye := Vector2(INF, INF)             # where the last choice of what is near was made

func small_of(id: int) -> int:
	return (id / _field.grid / SIDE) * _across * 2 + id % _field.grid / SIDE

func big_of(id: int) -> int:
	return (id / _field.grid / BIG) * _across + id % _field.grid / BIG

## How one plant stands: turned and as tall as its id says, always the same.
static func stand(field: RefCounted, id: int) -> Transform3D:
	var h := hash(id * 7919 + 17)
	var at: Vector2 = field.centre(id) + Vector2((h & 255) / 255.0 - 0.5, ((h >> 8) & 255) / 255.0 - 0.5) * 0.16
	var tall := 0.88 + 0.24 * ((h >> 16) & 255) / 255.0
	return Transform3D(Basis(Vector3.UP, TAU * ((h >> 24) & 255) / 256.0).scaled(Vector3(1.0, tall, 1.0)), Vector3(at.x, 0.0, at.y))

static func corn_mesh(of: Material) -> ArrayMesh:
	var s := Shapes.new()
	var stem := Color("7d9b3c")
	var dark := Color("3f7a2c")
	var light := Color("8fbf4a")
	s.pipe(Vector3.ZERO, Vector3(0.0, 2.05, 0.0), 0.036, 0.018, 4, stem)
	for i in 9:
		var a := i * 2.4
		var up := i / 8.0
		s.leaf(Vector3(0.0, 0.18 + 1.62 * up, 0.0), Vector3(cos(a), 0.0, sin(a)), 0.60 + 0.16 * sin(PI * up), 0.075 - 0.02 * up, 0.50, 0.58, 3, dark, light)
	for i in 4:
		var a := i * TAU / 4.0 + 0.4
		s.tri(Vector3(0.0, 1.98, 0.0), Vector3(cos(a) * 0.13, 2.32, sin(a) * 0.13), Vector3(cos(a + 0.5) * 0.05, 2.12, sin(a + 0.5) * 0.05), Color("e0c26a"), Vector3.UP)
	s.lump(Vector3(0.075, 1.22, 0.02), Vector3(0.05, 0.155, 0.05), 5, 4, Color("ffcf3f"), Basis(Vector3.FORWARD, 0.28))
	s.leaf(Vector3(0.03, 1.03, 0.02), Vector3(0.6, 0.0, 0.8), 0.12, 0.05, 0.26, 0.06, 2, dark, light)
	return s.mesh(of)

## The same plant from a few steps away: four leaves in two pieces, the cob a diamond.
static func plain_mesh(of: Material) -> ArrayMesh:
	var s := Shapes.new()
	var dark := Color("3f7a2c")
	var light := Color("8fbf4a")
	s.pipe(Vector3.ZERO, Vector3(0.0, 2.05, 0.0), 0.045, 0.02, 2, Color("7d9b3c"))
	for i in 4:
		var a := i * 2.4
		var up := i / 3.0
		s.leaf(Vector3(0.0, 0.30 + 1.45 * up, 0.0), Vector3(cos(a), 0.0, sin(a)), 0.64, 0.14, 0.50, 0.55, 2, dark, light)
	var side := Vector3(0.10, 0.0, 0.0)
	s.tri(Vector3(0.0, 1.95, 0.0), Vector3(0.0, 2.32, 0.0) + side, Vector3(0.0, 2.30, 0.0) - side, Color("e0c26a"), Vector3.UP)
	for i in 2:
		side = Vector3(cos(i * 1.57), 0.0, sin(i * 1.57)) * 0.055
		s.tri(Vector3(0.075, 1.40, 0.02), Vector3(0.075, 1.12, 0.02) + side, Vector3(0.075, 1.12, 0.02) - side, Color("ffcf3f"), Vector3(0.3, 0.8, 0.3).normalized())
	return s.mesh(of)

## Four plants of a block from far away, three triangles each: the leaves, broad and pointed, the tassel and a spot of yellow. `bare`: one each, for
## what is so far that only its outline and colour are left. What a frame costs goes by the triangles in it (evidence/step02), and most plants are far.
static func clump_mesh(of: Material, cell: float, bare := false) -> ArrayMesh:
	var s := Shapes.new()
	var up := Vector3(0.3, 0.85, 0.3).normalized()
	for i in 4:
		var at := Vector3((i % 2 - 0.5) * cell, 0.0, (i / 2 - 0.5) * cell)
		var side := Vector3(cos(i * 0.785 + 0.3), 0.0, sin(i * 0.785 + 0.3))
		s.tri(at + Vector3(0, 2.25 if bare else 2.1, 0), at + Vector3(0, 0.35, 0) - side * 0.52, at + Vector3(0, 0.15, 0) + side * 0.52, Color("7f9f43") if bare else Color("649a3b"), up)
		if bare:
			continue
		s.tri(at + Vector3(0, 1.85, 0), at + Vector3(0, 2.32, 0) + side * 0.12, at + Vector3(0, 2.28, 0) - side * 0.12, Color("e0c26a"), Vector3.UP)
		var out := side.cross(Vector3.UP) * 0.05
		s.tri(at + out + Vector3(0, 1.38, 0), at + out + Vector3(0, 1.04, 0) + side * 0.10, at + out + Vector3(0, 1.10, 0) - side * 0.10, Color("ffcf3f"), up)
	return s.mesh(of)

## What a field looks like: its size gives the hue, its place among the others how bright, so that a border is seen.
static func tint(size: int, k: int) -> Color:
	var hue: Color = {3000: Color(0.96, 1.06, 0.86), 5000: Color(1.12, 1.08, 0.76), 7000: Color(0.82, 1.02, 1.04), 10000: Color(1.30, 1.06, 0.66)}.get(size, Color.WHITE)
	var much := 0.92 + 0.08 * (k % 3)
	return Color(hue.r * much, hue.g * much, hue.b * much)

func grow(field: RefCounted) -> void:
	_field = field
	for c in get_children():
		c.queue_free()
	_big = {}
	_small = {}
	_old = {}
	_old_big = {}
	_to_make = []
	_eye = Vector2(INF, INF)
	_across = ceili(float(field.grid) / BIG)
	material = ShaderMaterial.new()
	material.shader = preload("res://src/view/corn.gdshader")
	far = ShaderMaterial.new()
	far.shader = Shader.new()
	far.shader.code = material.shader.code.replace("#define NEAR\n", "")
	var tints := _tints()
	for m: ShaderMaterial in [material, far]:
		m.set_shader_parameter("tints", tints)
		m.set_shader_parameter("cell", field.cell)
	_whole = corn_mesh(material)
	_plain = plain_mesh(material)
	_clump = clump_mesh(far, field.cell)
	_bare = clump_mesh(far, field.cell, true)
	for id in field.cluster_of.size():
		if field.cluster_of[id] == 0:
			continue
		var n := small_of(id)
		if not _small.has(n):
			_small[n] = {"cells": PackedInt32Array(), "node": null, "box": _box(id, SIDE)}
			var b := big_of(id)
			if not _big.has(b):
				_big[b] = {"blocks": PackedInt32Array(), "node": null, "box": _box(id, BIG), "near": false, "stand": 0, "small": []}
			_big[b]["small"].append(n)
		_small[n]["cells"].append(id)
		if id % BLOCK == 0 and id / field.grid % BLOCK == 0:
			_big[big_of(id)]["blocks"].append(id)
	for b in _big:
		_big[b]["node"] = _many(_clump, _big[b]["blocks"].size(), _big[b]["box"])
		_old_big[b] = true

## The ground a square of `side` cells with this cell in it covers.
func _box(id: int, side: int) -> Rect2:
	var corner := Vector2i(id % _field.grid / side * side, id / _field.grid / side * side)
	return Rect2(Vector2(corner - Vector2i.ONE * (_field.grid / 2)) * _field.cell, Vector2.ONE * side * _field.cell)

func _tints() -> ImageTexture:
	var g: int = _field.grid
	var all := PackedByteArray([128, 128, 128])
	for k in _field.clusters.size():
		var c := tint(int(_field.clusters[k]["size"]), k)
		all.append_array([int(c.r * 128.0), int(c.g * 128.0), int(c.b * 128.0)])
	var out := PackedByteArray()
	out.resize(g * g * 3)
	for id in g * g:
		var k: int = _field.cluster_of[id] * 3
		out[id * 3] = all[k]
		out[id * 3 + 1] = all[k + 1]
		out[id * 3 + 2] = all[k + 2]
	return ImageTexture.create_from_image(Image.create_from_data(g, g, false, Image.FORMAT_RGB8, out))

func _many(mesh: Mesh, count: int, box: Rect2) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = count
	many.visible_instance_count = 0
	many.custom_aabb = AABB(Vector3(box.position.x - 1.0, 0.0, box.position.y - 1.0), Vector3(box.size.x + 2.0, 2.8, box.size.y + 2.0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

static func _row(t: Transform3D) -> PackedFloat32Array:
	return PackedFloat32Array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z])

func _make(n: int) -> void:
	var s: Dictionary = _small[n]
	var rows := PackedFloat32Array()
	for id in s["cells"]:
		rows.append_array(_row(stand(_field, id)))
	s["rows"] = rows
	s["node"] = _many(_plain, s["cells"].size(), s["box"])
	(s["node"] as Node3D).visible = false
	_old[n] = true

func _give_up(n: int) -> void:
	if _small[n]["node"] != null:
		(_small[n]["node"] as Node).queue_free()
		_small[n]["node"] = null
		_small[n].erase("rows")
		_old.erase(n)

static func _away(box: Rect2, from: Vector2) -> float:
	return from.distance_to(from.clamp(box.position, box.end))

## Choose what is near. `now`: make all that is wanted at once, for a new picture; else a square a tick, and the clumps wait for them.
func near(eye: Vector2, now := false) -> void:
	if now or eye.distance_to(_eye) > 0.5 or not _to_make.is_empty():
		_eye = eye
		_to_make = []
		for b in _big:
			var big: Dictionary = _big[b]
			var away := _away(big["box"], eye)
			if away < CLUMPS_BEYOND + AHEAD:
				for n in big["small"]:
					if _small[n]["node"] == null:
						_to_make.append([away, n])
			elif away > GONE_BEYOND and not big["near"]:
				for n in big["small"]:
					_give_up(n)
			var close: bool = away < CLUMPS_BEYOND + (2.0 if big["near"] else 0.0)      # who stands at the line does not see it flicker
			big["wants"] = close
			var clump := _bare if away > BARE_BEYOND else _clump
			if (big["node"] as MultiMeshInstance3D).multimesh.mesh != clump:
				(big["node"] as MultiMeshInstance3D).multimesh.mesh = clump
		_to_make.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for i in _to_make.size() if now else mini(MAKE_A_TICK, _to_make.size()):
		_make(_to_make.pop_back()[1])
	for b in _big:
		var big: Dictionary = _big[b]
		if big["wants"] != big["near"] and (not big["wants"] or big["small"].all(func(n: int) -> bool: return _small[n]["node"] != null)):
			big["near"] = big["wants"]
			(big["node"] as Node3D).visible = not big["near"]
			for n in big["small"]:
				if _small[n]["node"] != null:
					(_small[n]["node"] as Node3D).visible = big["near"]
		if big["near"]:
			for n in big["small"]:
				var many: MultiMesh = _small[n]["node"].multimesh
				var mesh := _whole if _away(_small[n]["box"], eye) < WHOLE_WITHIN else _plain
				if many.mesh != mesh:
					many.mesh = mesh

func fell(id: int) -> void:
	_old_big[big_of(id)] = true
	if _small[small_of(id)]["node"] != null:
		_old[small_of(id)] = true

func all_changed() -> void:
	for n in _small:
		if _small[n]["node"] != null:
			_old[n] = true
	for b in _big:
		_old_big[b] = true

## Write squares that changed, the nearest first; `all` of them for a new picture. What is drawn is what stands in the field's own table.
func refresh(all := false) -> void:
	if _old.is_empty() and _old_big.is_empty():
		return
	var turn: Array = []
	for n in _old:
		turn.append([_away(_small[n]["box"], _eye), n, false])
	for b in _old_big:
		turn.append([_away(_big[b]["box"], _eye) + (1000.0 if _big[b]["near"] else 0.0), b, true])
	if not all and turn.size() > WRITE_A_TICK:
		turn.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		turn.resize(WRITE_A_TICK)
	for t in turn:
		if t[2]:
			_write_big(t[1])
			_old_big.erase(t[1])
		else:
			_write(t[1])
			_old.erase(t[1])

func _write(n: int) -> void:
	var cells: PackedInt32Array = _small[n]["cells"]
	var rows: PackedFloat32Array = _small[n]["rows"]
	var out := PackedFloat32Array()
	for i in cells.size():
		if _field.hp[cells[i]] > 0:
			out.append_array(rows.slice(i * 12, i * 12 + 12))
	_put(_small[n]["node"], out, rows.size())

func _write_big(b: int) -> void:
	var out := PackedFloat32Array()
	var g: int = _field.grid
	var sum := 0
	for id in _big[b]["blocks"]:
		var here := 0
		for at: int in [id, id + 1, id + g, id + g + 1]:
			here += 1 if _field.hp[at] > 0 else 0
		if here > 0:
			var h := hash(id * 31 + 5)
			var at: Vector2 = _field.centre(id) + Vector2.ONE * _field.cell * 0.5
			out.append_array(_row(Transform3D(Basis(Vector3.UP, PI * 0.5 * (h & 3)).scaled(Vector3(1.0, 0.94 + 0.14 * ((h >> 8) & 255) / 255.0, 1.0)), Vector3(at.x, 0.0, at.y))))
		sum += here
	_big[b]["stand"] = sum
	_put(_big[b]["node"], out, _big[b]["blocks"].size() * 12)

func _put(node: MultiMeshInstance3D, rows: PackedFloat32Array, room: int) -> void:
	node.multimesh.visible_instance_count = rows.size() / 12
	rows.resize(room)
	node.multimesh.buffer = rows

## How many plants the picture stands for: a test compares it with how many stand.
func drawn() -> int:
	var sum := 0
	for b in _big:
		if _big[b]["near"]:
			for n in _big[b]["small"]:
				sum += (_small[n]["node"] as MultiMeshInstance3D).multimesh.visible_instance_count
		else:
			sum += _big[b]["stand"]
	return sum
