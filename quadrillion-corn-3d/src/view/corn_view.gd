extends Node3D
## The corn as it is seen, by how far it is. What a frame costs goes by its triangles, and most corn is far and behind other corn:
## - near, a plant as it is; a few steps away the same plant with a fifth of the corners, and then with a few. In small squares of cells, one multimesh each;
## - far, two plants by two as one clump of a few triangles, in big squares of four small ones; the farther, the fewer.
## A plant that falls leaves its squares' lists, and a square is written anew once a tick, however many fell in it. The small squares are made when
## the player comes near, a few a tick, and the clumps stay until they are ready: neither a walk nor a cleared field costs one long frame.

const Shapes := preload("res://src/view/shapes.gd")
const SIDE := 12                          # cells along one side of a small square
const BIG := 24                           # and of a big one
const BLOCK := 2                          # and of a clump: fields are made of such blocks (field.gd), so a clump is of one field
const WHOLE_WITHIN := 6.0                 # metres to a small square in which its plants are drawn whole
const THIN_BEYOND := 13.0                 # and from which a plant is a few triangles
const CLUMPS_BEYOND := 16.0               # metres to a big square from which its corn is clumps
const BARE_BEYOND := 34.0                 # and from which a clump is one triangle a plant
const HEDGE_BEYOND := 58.0                # and from which it is two for all four
const TALLEST := 2.9                      # metres over the ground that no plant is higher than
const FAR_END := 170.0                    # metres from which a big square is not drawn at all (#264): the air has taken two thirds of it by then, and in a world of 350 m the squares beyond were a fifth of all that is drawn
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
var _thin: ArrayMesh = null
var _clump: ArrayMesh = null
var _bare: ArrayMesh = null
var _hedge: ArrayMesh = null
var wall := Vector2.ZERO                   # what hides what is far (#270, world_view.gd): metres to the farthest corner of the wall round the eye, and how much higher than the eye it is there; zero: nothing
var _walled := Vector2.ZERO               # as it was when it was last asked
var _eye := Vector2(INF, INF)             # where the last choice of what is near was made

func small_of(id: int) -> int:
	return (id / _field.grid / SIDE) * _across * 2 + id % _field.grid / SIDE

func big_of(id: int) -> int:
	return (id / _field.grid / BIG) * _across + id % _field.grid / BIG

## How one plant stands: turned and as tall as its id says, always the same.
static func stand(field: RefCounted, id: int) -> Transform3D:
	var h := hash(id * 7919 + 17)
	var at: Vector2 = field.centre(id) + Vector2((h & 255) / 255.0 - 0.5, ((h >> 8) & 255) / 255.0 - 0.5) * 0.16
	var tall := 0.84 + 0.30 * ((h >> 16) & 255) / 255.0
	var lean := Vector3(((h >> 4) & 31) / 31.0 - 0.5, 0.0, ((h >> 12) & 31) / 31.0 - 0.5) * 0.13      # none stands quite straight
	return Transform3D(Basis.from_euler(lean) * Basis(Vector3.UP, TAU * ((h >> 24) & 255) / 256.0).scaled(Vector3(1.0, tall, 1.0)), Vector3(at.x, field.high(at), at.y))      # its foot is on the ground, wherever the ground is (#261)

const STEM := Color("6f8c3a")
const DARK := Color("2f6b2a")
const LIGHT := Color("7fb046")
const RIB := Color("a3c26a")
const TASSEL := Color("d9b56a")
const KERNEL := Color("ffc935")

static func corn_mesh(of: Material) -> ArrayMesh:
	var s := Shapes.new()
	s.pipe(Vector3.ZERO, Vector3(0.0, 2.05, 0.0), 0.034, 0.016, 4, STEM)
	for i in 7:
		var a := i * 2.4
		var up := i / 6.0
		s.blade(Vector3(0.0, 0.20 + 1.62 * up, 0.0), Vector3(cos(a), 0.0, sin(a)), 0.62 + 0.18 * sin(PI * up), 0.062 - 0.016 * up, 0.56 + 0.10 * up, 0.66 - 0.12 * up, 3 if i in [1, 2, 3, 4] else 2, DARK, LIGHT, RIB)
	for i in 6:                                       # the tassel: a feather and not a crown
		var a := i * TAU / 6.0 + 0.4
		var out := Vector3(cos(a), 0.0, sin(a))
		var far := 0.05 + 0.09 * (i % 3) / 2.0
		s.tri(Vector3(0.0, 1.97, 0.0) + out * 0.004, Vector3(0.0, 2.38 - 0.10 * (i % 3) / 2.0, 0.0) + out * far, Vector3(0.0, 2.16, 0.0) + out * far * 0.7 + out.cross(Vector3.UP) * 0.022, TASSEL.lightened(0.10 * (i % 2)), Vector3.UP)
	var turn := Basis(Vector3.FORWARD, 0.30)
	s.lump(Vector3(0.080, 1.22, 0.02), Vector3(0.047, 0.150, 0.047), 5, 4, KERNEL, turn)
	for i in 2:                                       # its husk, opened, and the silk at its tip
		var a := i * PI + 0.9
		var out := turn * Vector3(cos(a), 0.0, sin(a))
		s.leaf(Vector3(0.045, 1.05, 0.02) + out * 0.022, (out + Vector3(0.25, 0, 0)).normalized(), 0.085, 0.052, 0.25, 0.05, 2, DARK, LIGHT)
	s.tri(Vector3(0.120, 1.35, 0.02), Vector3(0.175, 1.45, 0.035), Vector3(0.150, 1.40, -0.01), Color("b5763a"), Vector3.UP)
	return s.mesh(of)

## The same plant from a few steps away: four leaves in two pieces, the cob a diamond.
static func plain_mesh(of: Material) -> ArrayMesh:
	var s := Shapes.new()
	s.pipe(Vector3.ZERO, Vector3(0.0, 2.05, 0.0), 0.040, 0.018, 2, STEM)
	for i in 4:
		var a := i * 2.4
		var up := i / 3.0
		s.leaf(Vector3(0.0, 0.26 + 1.52 * up, 0.0), Vector3(cos(a), 0.0, sin(a)), 0.66, 0.115, 0.56, 0.62, 2, DARK, LIGHT)
	for i in 2:
		var side := Vector3(cos(i * 1.57 + 0.4), 0.0, sin(i * 1.57 + 0.4)) * 0.11
		s.tri(Vector3(0.0, 1.95, 0.0), Vector3(0.0, 2.36, 0.0) + side, Vector3(0.0, 2.26, 0.0) - side, TASSEL, Vector3.UP)
	for i in 2:
		var side := Vector3(cos(i * 1.57), 0.0, sin(i * 1.57)) * 0.055
		s.tri(Vector3(0.075, 1.40, 0.02), Vector3(0.075, 1.10, 0.02) + side, Vector3(0.075, 1.10, 0.02) - side, KERNEL, Vector3(0.3, 0.8, 0.3).normalized())
	return s.mesh(of)

## The same plant when it is a finger high: a stem of two blades, four leaves that rise and hang, the tassel and the cob, a triangle each.
static func thin_mesh(of: Material) -> ArrayMesh:
	var s := Shapes.new()
	for i in 2:
		var side := Vector3(cos(i * 1.57), 0.0, sin(i * 1.57)) * 0.042
		s.tri(Vector3(0.0, 2.05, 0.0), -side, side, STEM, Vector3(0.3, 0.8, 0.3).normalized())
	for i in 4:
		var a := i * 2.4
		var out := Vector3(cos(a), 0.0, sin(a))
		var root := Vector3(0.0, 0.26 + 1.52 * i / 3.0, 0.0)
		s.tri(root, root + out * 0.36 + Vector3(0, 0.31, 0), root + out * 0.68 + Vector3(0, 0.14, 0), DARK.lerp(LIGHT, 0.36), (Vector3.UP + out * 0.3).normalized())
	var over := Vector3(cos(0.4), 0.0, sin(0.4)) * 0.11
	s.tri(Vector3(0.0, 1.95, 0.0), Vector3(0.0, 2.36, 0.0) + over, Vector3(0.0, 2.26, 0.0) - over, TASSEL, Vector3.UP)
	s.tri(Vector3(0.075, 1.40, 0.02), Vector3(0.115, 1.10, 0.06), Vector3(0.035, 1.10, -0.02), KERNEL, Vector3(0.3, 0.8, 0.3).normalized())
	return s.mesh(of)

## Four plants of a block from far away, three triangles each: the leaves, broad and pointed, the tassel and a spot of yellow. `bare`: one each, for
## what is so far that only its outline and colour are left.
static func clump_mesh(of: Material, cell: float, bare := false) -> ArrayMesh:
	var s := Shapes.new()
	var up := Vector3(0.3, 0.85, 0.3).normalized()
	for i in 4:
		var at := Vector3((i % 2 - 0.5) * cell, 0.0, (i / 2 - 0.5) * cell)
		var side := Vector3(cos(i * 0.785 + 0.3), 0.0, sin(i * 0.785 + 0.3))
		s.tri(at + Vector3(0, 2.25 if bare else 2.1, 0), at + Vector3(0, 0.35, 0) - side * 0.52, at + Vector3(0, 0.15, 0) + side * 0.52, Color("86a548") if bare else Color("6da03f"), up)
		if bare:
			continue
		s.tri(at + Vector3(0, 1.80, 0), at + Vector3(0, 2.40, 0) + side * 0.055, at + Vector3(0, 2.30, 0) - side * 0.065, TASSEL.darkened(0.06), Vector3.UP)
		var out := side.cross(Vector3.UP) * 0.05
		s.tri(at + out + Vector3(0, 1.38, 0), at + out + Vector3(0, 1.06, 0) + side * 0.065, at + out + Vector3(0, 1.10, 0) - side * 0.065, KERNEL.darkened(0.08), up)
	return s.mesh(of)

## And from where a plant is no higher than a letter: the block as two blades across each other.
static func hedge_mesh(of: Material, cell: float) -> ArrayMesh:
	var s := Shapes.new()
	for i in 2:
		var side := Vector3(cos(i * 1.57 + 0.4), 0.0, sin(i * 1.57 + 0.4)) * cell
		s.tri(Vector3(0, 2.25, 0) + side * (0.45 - 0.9 * i), Vector3(0, 0.35, 0) - side, Vector3(0, 0.15, 0) + side, Color("86a548"), Vector3(0.3, 0.85, 0.3).normalized())
	return s.mesh(of)

## What a field looks like: its size gives the hue, its place among the others how bright, so that a border is seen.
static func tint(size: int, k: int) -> Color:
	var hue: Color = {3000: Color(0.96, 1.06, 0.86), 5000: Color(1.12, 1.08, 0.76), 7000: Color(0.82, 1.02, 1.04), 10000: Color(1.30, 1.06, 0.66), 100: Color(0.86, 1.18, 0.74)}.get(size, Color.WHITE)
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
	_thin = thin_mesh(material)
	_clump = clump_mesh(far, field.cell)
	_bare = clump_mesh(far, field.cell, true)
	_hedge = hedge_mesh(far, field.cell)
	for id in field.cluster_of.size():
		if field.cluster_of[id] == 0:
			continue
		var n := small_of(id)
		if not _small.has(n):
			_small[n] = {"cells": PackedInt32Array(), "node": null, "box": _box(id, SIDE)}
			var b := big_of(id)
			if not _big.has(b):
				_big[b] = {"blocks": PackedInt32Array(), "node": null, "box": _box(id, BIG), "near": false, "hid": false, "top": -INF, "stand": 0, "small": []}
			_big[b]["small"].append(n)
		_small[n]["cells"].append(id)
		if id % BLOCK == 0 and id / field.grid % BLOCK == 0:
			_big[big_of(id)]["blocks"].append(id)
			_big[big_of(id)]["top"] = maxf(_big[big_of(id)]["top"], field.high(field.centre(id)) + TALLEST)
	for b in _big:
		_big[b]["node"] = _many(_clump, _big[b]["blocks"].size(), _big[b]["box"])
		(_big[b]["node"] as GeometryInstance3D).visibility_range_end = FAR_END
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
	var low := INF                                     # the ground under it, from its lowest to its highest
	var top := -INF
	for part: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0.5), Vector2(0.5, 0), Vector2(0, 0.5), Vector2(1, 0.5), Vector2(0.5, 1)]:
		var h: float = _field.high(box.position + box.size * part)
		low = minf(low, h)
		top = maxf(top, h)
	many.custom_aabb = AABB(Vector3(box.position.x - 1.0, low - (0.0 if top == low else 0.6), box.position.y - 1.0), Vector3(box.size.x + 2.0, 2.8 + top - low + (0.0 if top == low else 1.2), box.size.y + 2.0))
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

## Whether a wall all round the eye hides what is `away` metres off and no higher than `top`: the line from the eye over the lowest place of the wall,
## as far off as the wall is anywhere, passes above it.
static func hides(by: Vector2, eye_at: float, away: float, top: float) -> bool:
	return by.x > 0.0 and top <= eye_at + by.y * away / by.x

var eye_high := 0.0                        # how high the eye is, for the wall

## Choose what is near. `now`: make all that is wanted at once, for a new picture; else a square a tick, and the clumps wait for them.
func near(eye: Vector2, now := false) -> void:
	if now or eye.distance_to(_eye) > 0.5 or not _to_make.is_empty() or (wall == Vector2.ZERO) != (_walled == Vector2.ZERO):
		_eye = eye
		_walled = wall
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
			var hid := hides(wall, eye_high, away, big["top"])
			if hid != big["hid"]:
				big["hid"] = hid
				(big["node"] as Node3D).visible = not big["near"] and not hid
			var clump := _hedge if away > HEDGE_BEYOND else _bare if away > BARE_BEYOND else _clump
			if (big["node"] as MultiMeshInstance3D).multimesh.mesh != clump:
				(big["node"] as MultiMeshInstance3D).multimesh.mesh = clump
		_to_make.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for i in _to_make.size() if now else mini(MAKE_A_TICK, _to_make.size()):
		_make(_to_make.pop_back()[1])
	for b in _big:
		var big: Dictionary = _big[b]
		if big["wants"] != big["near"] and (not big["wants"] or big["small"].all(func(n: int) -> bool: return _small[n]["node"] != null)):
			big["near"] = big["wants"]
			(big["node"] as Node3D).visible = not big["near"] and not big["hid"]
			for n in big["small"]:
				if _small[n]["node"] != null:
					(_small[n]["node"] as Node3D).visible = big["near"]
		if big["near"]:
			for n in big["small"]:
				var many: MultiMesh = _small[n]["node"].multimesh
				var far_off := _away(_small[n]["box"], eye)
				var mesh := _whole if far_off < WHOLE_WITHIN else _plain if far_off < THIN_BEYOND else _thin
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
			out.append_array(_row(Transform3D(Basis(Vector3.UP, PI * 0.5 * (h & 3)).scaled(Vector3(1.0, 0.94 + 0.14 * ((h >> 8) & 255) / 255.0, 1.0)), Vector3(at.x, _field.high(at), at.y))))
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
