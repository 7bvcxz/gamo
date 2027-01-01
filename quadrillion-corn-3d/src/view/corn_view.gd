extends Node3D
## The corn as it is seen, by how far it is. What a frame costs goes by its triangles, and most corn is far and behind other corn:
## - near, a plant as it is; a few steps away the same plant with a fifth of the corners, and then with a few. In small squares of cells, one multimesh each,
##   and a second one in the squares round the player for the plants within a few steps: a square is ten metres wide, and all of it as fine as what
##   stands before the eye was most of what a picture cost (#287);
## - far, two plants by two as one clump of a few triangles, in big squares of four small ones; the farther, the fewer.
## Each shape has the outline of the one before it: stems, leaves that hang and tassels over a dark foot, down to a wall with a rough top (#286).
## A plant that falls leaves its squares' lists, and a square is written anew once a tick, however many fell in it. The small squares are made when
## the player comes near, a few a tick, and the clumps stay until they are ready: neither a walk nor a cleared field costs one long frame.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const SIDE := 12                          # cells along one side of a small square
const BIG := 24                           # and of a big one
const BLOCK := 2                          # and of a clump: fields are made of such blocks (field.gd), so a clump is of one field
const NEAR_LOOKS: Array[String] = ["whole", "plain", "thin"]       # the shapes of a plant, in small squares, and
const FAR_LOOKS: Array[String] = ["clump", "bare", "hedge"]        # those of four of them, in big ones. From where each is used: data/corn.json
const TALLEST := 2.9                      # metres over the ground that no plant is higher than
const MAKE_A_TICK := 1                    # small squares made in one tick
const STEP := 1.0                         # metres the eye goes before those within a few steps are chosen anew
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
const WHOLE := [1.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0]        # what a plant says that nobody struck
const ROW := 20                            # numbers a plant: twelve of where it stands, and those eight
const SWINGS := 50                         # ticks a struck plant takes to stand still again
var _tick := 0
var _was_hp := PackedByteArray()           # the health of every plant as it was last shown: from where one swings to where it is now
var _swings: Dictionary = {}               # plant -> [the harm it had before the last blow, the tick of that blow], for as long as it swings
var _fell: Dictionary = {}                 # plant -> the harm it had before the blow that felled it, while it falls (world_view.gd, _show_falling)
var _settles: Dictionary = {}              # small square -> the last tick at which something in it was struck
var looks: Dictionary = {}                 # the shape of each level by its name: a theme may put others in their places
var _by: Dictionary = {}                   # data/corn.json
var reach := 1.0:                          # how far the finer shapes go: less on a device that is slow (world_view.gd, pace)
	set(to):
		reach = to
		_eye = Vector2(INF, INF)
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

static var STEM: Color:
	get: return Look.paint(&"corn.stem", Color("6f8c3a"))
static var DARK: Color:
	get: return Look.paint(&"corn.dark", Color("2f6b2a"))
static var LIGHT: Color:
	get: return Look.paint(&"corn.light", Color("7fb046"))
static var RIB: Color:
	get: return Look.paint(&"corn.rib", Color("a3c26a"))
static var TASSEL: Color:
	get: return Look.paint(&"corn.tassel", Color("d9b56a"))
static var KERNEL: Color:
	get: return Look.paint(&"corn.kernel", Color("ffc935"))

const COB := 11
const REED := 13                           # a stem without a joint, for far away: where the others break it only gets shorter
const BREAKS := 1.60                       # metres up the stem: over the cob. A plant that has lost most of its health is broken over there (corn.gdshader)
## A colour that says what of the plant it is on, in its alpha: a leaf by its number (corn.gdshader, as_hurt), the cob or a REED.
static func of(c: Color, part: int) -> Color:
	return Color(c, (part + 1) / 16.0)

static func corn_mesh(paint: Material) -> ArrayMesh:
	var s := Shapes.new()
	s.own_alpha = true
	s.of("leaf")                                      # a stem runs in the same fine lines
	s.pipe(Vector3.ZERO, Vector3(0.0, BREAKS, 0.0), 0.034, 0.021, 4, STEM)
	s.pipe(Vector3(0.0, BREAKS, 0.0), Vector3(0.0, 2.05, 0.0), 0.021, 0.016, 4, STEM)
	for i in 7:
		var a := i * 2.4
		var up := i / 6.0
		s.blade(Vector3(0.0, 0.20 + 1.62 * up, 0.0), Vector3(cos(a), 0.0, sin(a)), 0.62 + 0.18 * sin(PI * up), 0.062 - 0.016 * up, 0.56 + 0.10 * up, 0.66 - 0.12 * up, 3 if i in [1, 2, 3, 4] else 2, of(DARK, i), of(LIGHT, i), of(RIB, i))
	s.of("plain")
	for i in 6:                                       # the tassel: a feather and not a crown
		var a := i * TAU / 6.0 + 0.4
		var out := Vector3(cos(a), 0.0, sin(a))
		var far := 0.05 + 0.09 * (i % 3) / 2.0
		s.tri(Vector3(0.0, 1.97, 0.0) + out * 0.004, Vector3(0.0, 2.38 - 0.10 * (i % 3) / 2.0, 0.0) + out * far, Vector3(0.0, 2.16, 0.0) + out * far * 0.7 + out.cross(Vector3.UP) * 0.022, TASSEL.lightened(0.10 * (i % 2)), Vector3.UP)
	var turn := Basis(Vector3.FORWARD, 0.30)
	s.of("cob")
	s.lump(Vector3(0.080, 1.22, 0.02), Vector3(0.047, 0.150, 0.047), 5, 4, of(KERNEL, COB), turn)
	s.of("leaf")
	for i in 2:                                       # its husk, opened, and the silk at its tip
		var a := i * PI + 0.9
		var out := turn * Vector3(cos(a), 0.0, sin(a))
		s.leaf(Vector3(0.045, 1.05, 0.02) + out * 0.022, (out + Vector3(0.25, 0, 0)).normalized(), 0.085, 0.052, 0.25, 0.05, 2, of(DARK, COB), of(LIGHT, COB))
	s.of("plain")
	s.tri(Vector3(0.120, 1.35, 0.02), Vector3(0.175, 1.45, 0.035), Vector3(0.150, 1.40, -0.01), of(Color("b5763a"), COB), Vector3.UP)
	return Look.shape(&"corn_whole", s).mesh(paint)

## The same plant from a few steps away: five leaves in two pieces, the cob a diamond.
static func plain_mesh(paint: Material) -> ArrayMesh:
	var s := Shapes.new()
	s.own_alpha = true
	var joint := Vector3(0.0, BREAKS, 0.0)
	s.quad(Vector3(0, 0, -0.040), Vector3(0, 0, 0.040), joint + Vector3(0, 0, 0.024), joint - Vector3(0, 0, 0.024), STEM, Vector3.RIGHT)      # a flat stem is one: the shader lights the side that is seen
	s.quad(joint - Vector3(0, 0, 0.024), joint + Vector3(0, 0, 0.024), Vector3(0, 2.05, 0.018), Vector3(0, 2.05, -0.018), STEM, Vector3.RIGHT)
	s.tri(Vector3(0.0, 0.22, -0.035), Vector3(0.0, 0.31, 0.035), Vector3(0.64, 0.40, 0.04), of(DARK.lerp(LIGHT, 0.36), 0), Vector3(0.3, 0.95, 0.0))      # the lowest leaf, slender: a high one stood at the foot of every field as a row of dark tents (#287)
	for i in range(1, 5):
		var a := i * 2.4
		var up := i / 4.0
		s.leaf(Vector3(0.0, 0.24 + 1.56 * up, 0.0), Vector3(cos(a), 0.0, sin(a)), 0.66, 0.110 - 0.02 * up, 0.56, 0.62, 2, of(DARK, i), of(LIGHT, i))
	for i in 3:                                       # a feather here too: two broad ones stood over the field as flags, right behind the fine plants (#287)
		var a := i * TAU / 3.0 + 0.4
		var out := Vector3(cos(a), 0.0, sin(a))
		var far := 0.05 + 0.045 * (i % 3)
		s.tri(Vector3(0.0, 1.95, 0.0), Vector3(0.0, 2.38 - 0.05 * (i % 3), 0.0) + out * far, Vector3(0.0, 2.16, 0.0) + out * far * 0.7 + out.cross(Vector3.UP) * 0.030, TASSEL.lightened(0.05 * (i % 3)), Vector3.UP)
	var cob := Vector3(0.080, 1.22, 0.02)
	for i in 2:                                       # slender at both ends, as the fine one is
		var side := Vector3(cos(i * 1.57 + 0.4), 0.0, sin(i * 1.57 + 0.4)) * 0.050
		var tip := Vector3(0.045, 0.155, 0.0)
		s.quad(cob - tip, cob + side - tip * 0.15, cob + tip, cob - side - tip * 0.15, of(KERNEL, COB), Vector3(0.3, 0.8, 0.3).normalized())
	return Look.shape(&"corn_plain", s).mesh(paint)

## The same plant when it is a finger high: a stem of two blades, four leaves that rise and hang, the tassel and the cob, a triangle each.
static func thin_mesh(paint: Material) -> ArrayMesh:
	var s := Shapes.new()
	s.own_alpha = true
	for i in 2:
		var side := Vector3(cos(i * 1.57), 0.0, sin(i * 1.57)) * 0.042
		s.tri(Vector3(0.0, 2.05, 0.0), -side, side, of(STEM, REED), Vector3(0.3, 0.8, 0.3).normalized())
	for i in 4:
		var a := i * 2.4
		var out := Vector3(cos(a), 0.0, sin(a))
		var root := Vector3(0.0, 0.26 + 1.52 * i / 3.0, 0.0)
		s.tri(root, root + out * 0.36 + Vector3(0, 0.31, 0), root + out * 0.68 + Vector3(0, 0.14, 0), of(DARK.lerp(LIGHT, 0.36), i), (Vector3.UP + out * 0.3).normalized())
	var over := Vector3(cos(0.4), 0.0, sin(0.4)) * 0.11
	s.tri(Vector3(0.0, 1.95, 0.0), Vector3(0.0, 2.36, 0.0) + over, Vector3(0.0, 2.26, 0.0) - over, TASSEL, Vector3.UP)
	s.tri(Vector3(0.075, 1.40, 0.02), Vector3(0.115, 1.10, 0.06), Vector3(0.035, 1.10, -0.02), of(KERNEL, COB), Vector3(0.3, 0.8, 0.3).normalized())
	return Look.shape(&"corn_thin", s).mesh(paint)

## Four plants of a block from far away. A cone of green is a fir and not corn (#286: from 15 m on a field was a wood of them), so what is kept is what
## tells corn from afar: a thin stem with its tassel over everything, leaves that rise, arch and hang, and dark between the stems. Eight triangles each:
## the shade, the stem, four leaves in the order a plant has them, the tassel and a spot of yellow. `bare`, for what is farther: the shade, the two broadest leaves, the stem with the tassel at its tip.
static func clump_mesh(paint: Material, cell: float, bare := false) -> ArrayMesh:
	var s := Shapes.new()
	s.as_is = true
	s.own_alpha = true
	var up := Vector3(0.3, 0.85, 0.3).normalized()
	for i in 4:
		var at := Vector3((i % 2 - 0.5) * cell, 0.0, (i / 2 - 0.5) * cell) + Vector3(0.09 * (i % 3 - 1), 0.0, 0.08 * ((i * 2) % 3 - 1))      # not on a string
		var tall := 1.0 + 0.05 * ((i * 5) % 4 - 1.5)
		var turn := i * 1.1 + 0.3
		var side := Vector3(cos(turn), 0.0, sin(turn))
		_shade(s, at, side, 0.30 if bare else 0.22, 1.25 * tall)
		if bare:
			s.tri(at + Vector3(0, 2.42 * tall, 0), at - side * 0.075, at + side * 0.075, _from_afar(Color("9fae55"), true), up)
			for k in 2:
				var out := side.rotated(Vector3.UP, 0.5 + k * PI)
				s.tri(at + Vector3(0, (0.85 + 0.35 * k) * tall, 0), at + out * 0.30 + Vector3(0, (1.62 + 0.30 * k) * tall, 0), at + out * 0.66 + Vector3(0, (1.05 + 0.35 * k) * tall, 0), _from_afar(LEAVES[k + 1]), (Vector3.UP + out * 0.3).normalized())
			continue
		s.tri(at + Vector3(0, 2.10 * tall, 0), at - side * 0.045, at + side * 0.045, _worn(STEM), up)
		for k in 4:
			var out := side.rotated(Vector3.UP, k * 2.4)
			var root := at + Vector3(0, (0.45 + 0.42 * k) * tall, 0)
			s.tri(root, root + out * 0.32 + Vector3(0, 0.40, 0), root + out * 0.66 + Vector3(0, 0.12, 0), _from_afar(LEAVES[k]), (Vector3.UP + out * 0.3).normalized())
		s.tri(at + Vector3(0, 1.92 * tall, 0), at + Vector3(0, 2.46 * tall, 0) + side * 0.075, at + Vector3(0, 2.32 * tall, 0) - side * 0.085, _worn(TASSEL, &"plain"), Vector3.UP)
		var out := side.cross(Vector3.UP) * 0.07
		s.tri(at + out + Vector3(0, 1.42, 0), at + out + Vector3(0, 1.06, 0) + side * 0.06, at + out + Vector3(0, 1.10, 0) - side * 0.06, _worn(KERNEL.darkened(0.05), &"cob"), up)
	return Look.shape(&"corn_clump", s, [bare]).mesh(paint)

## The colours of a plant that is far away, in a theme's: as near to its dark and its light green as they are to the usual ones, and toned as its leaves are (#291:
## the far half of a field stayed the farm's by day when the near half was of another world). `straw`: with the tassels in it.
static func _from_afar(c: Color, straw := false) -> Color:
	var own: Dictionary = Look.worn().paints
	if own.has(&"corn.dark") or own.has(&"corn.light") or (straw and own.has(&"corn.tassel")):
		c = LIGHT.lerp(TASSEL, 0.35) if straw else DARK.lerp(LIGHT, clampf(inverse_lerp(Color("2f6b2a").get_luminance(), Color("7fb046").get_luminance(), c.get_luminance()), 0.0, 1.0))
	return _worn(c)

static func _worn(c: Color, matter := &"leaf") -> Color:
	return Look.worn().toned(matter, c)

const LEAVES: Array[Color] = [Color("3c7a2d"), Color("478332"), Color("538d37"), Color("659a3e")]      # from the lowest to the highest

## What is dark between the stems: without it the ground shines through a field that is seen from its side.
static func _shade(s: Shapes, at: Vector3, side: Vector3, wide: float, tall: float) -> void:
	s.tri(at + Vector3(0, tall, 0), at - side * wide, at + side * wide, _from_afar(Color("39702c")), Vector3(0.3, 0.85, 0.3).normalized())

## And from where a plant is no higher than a letter: the block as two walls across each other, flat on top as a field is, with four tassels over them.
static func hedge_mesh(paint: Material, cell: float) -> ArrayMesh:
	var s := Shapes.new()
	s.as_is = true
	s.own_alpha = true
	var up := Vector3(0.3, 0.85, 0.3).normalized()
	for i in 2:
		var side := Vector3(cos(i * 1.57 + 0.4), 0.0, sin(i * 1.57 + 0.4)) * cell
		s.quad(-side * 0.95, side * 0.95, side * 0.86 + Vector3(0, 1.78, 0), -side * 0.80 + Vector3(0, 1.90, 0), _from_afar(Color("5f9140")), up)
		for k in 2:
			var at := side * (k - 0.5) * 1.05 + Vector3(0, 1.5, 0)
			s.tri(at + Vector3(0, 0.92 - 0.12 * k, 0), at - side * 0.26, at + side * 0.26, _from_afar(Color("93a152"), true), up)
	return Look.shape(&"corn_hedge", s).mesh(paint)

## What a field looks like: its size gives the hue, its place among the others how bright, so that a border is seen.
static func tint(size: int, k: int) -> Color:
	var hue: Color = {3000: Color(0.96, 1.06, 0.86), 5000: Color(1.12, 1.08, 0.76), 7000: Color(0.82, 1.02, 1.04), 10000: Color(1.30, 1.06, 0.66), 100: Color(0.86, 1.18, 0.74)}.get(size, Color.WHITE)
	hue = Color.WHITE.lerp(hue, Look.number(&"corn.differ"))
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
	_was_hp = field.hp.duplicate()
	_swings = {}
	_settles = {}
	_fell = {}
	_eye = Vector2(INF, INF)
	_across = ceili(float(field.grid) / BIG)
	material = Look.material("corn")
	Shapes.dress(material)
	far = Look.material("corn")
	far.shader = Shader.new()
	far.shader.code = material.shader.code.replace("#define NEAR\n", "")
	var tints := _tints()
	for m: ShaderMaterial in [material, far]:
		m.set_shader_parameter("tints", tints)
		m.set_shader_parameter("dry_colour", Look.c(&"corn.dry"))
		m.set_shader_parameter("differ", Look.number(&"corn.differ"))
		m.set_shader_parameter("cell", field.cell)
	if _by.is_empty():
		_by = JSON.parse_string(FileAccess.get_file_as_string("res://data/corn.json"))
	looks = {"whole": corn_mesh(material), "plain": plain_mesh(material), "thin": thin_mesh(material), "clump": clump_mesh(far, field.cell), "bare": clump_mesh(far, field.cell, true), "hedge": hedge_mesh(far, field.cell)}
	for id in field.cluster_of.size():
		if field.cluster_of[id] == 0:
			continue
		var n := small_of(id)
		if not _small.has(n):
			_small[n] = {"cells": PackedInt32Array(), "node": null, "fine": null, "close": PackedByteArray(), "from": Vector2(INF, INF), "box": _box(id, SIDE), "look": 1}
			var b := big_of(id)
			if not _big.has(b):
				_big[b] = {"blocks": PackedInt32Array(), "node": null, "box": _box(id, BIG), "near": false, "hid": false, "top": -INF, "stand": 0, "small": [], "look": 0}
			_big[b]["small"].append(n)
		_small[n]["cells"].append(id)
		if id % BLOCK == 0 and id / field.grid % BLOCK == 0:
			_big[big_of(id)]["blocks"].append(id)
			_big[big_of(id)]["top"] = maxf(_big[big_of(id)]["top"], field.high(field.centre(id)) + TALLEST)
	for b in _big:
		_big[b]["node"] = _many(looks["clump"], _big[b]["blocks"].size(), _big[b]["box"])
		(_big[b]["node"] as GeometryInstance3D).visibility_range_end = float(_by["levels"]["none"])      # (#264): the air has taken two thirds of it by then, and in a world of 350 m the squares beyond were a fifth of all that is drawn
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

func _many(mesh: Mesh, count: int, box: Rect2, says := false) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = says
	many.use_colors = true                             # of a clump: how fresh it is, in the alpha. Of a plant white: without one the compatibility renderer takes what an instance says for its colour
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
		rows.append_array(WHOLE)
	s["rows"] = rows
	s["node"] = _many(looks["plain"], s["cells"].size(), s["box"], true)
	s["fine"] = null
	s["close"] = PackedByteArray()
	s["look"] = 1
	(s["node"] as Node3D).visible = false
	_old[n] = true

func _give_up(n: int) -> void:
	if _small[n]["node"] != null:
		(_small[n]["node"] as Node).queue_free()
		_small[n]["node"] = null
		_no_longer_fine(_small[n])
		_small[n].erase("rows")
		_old.erase(n)

static func _away(box: Rect2, from: Vector2) -> float:
	return from.distance_to(from.clamp(box.position, box.end))

## Whether a wall all round the eye hides what is `away` metres off and no higher than `top`: the line from the eye over the lowest place of the wall,
## as far off as the wall is anywhere, passes above it.
static func hides(by: Vector2, eye_at: float, away: float, top: float) -> bool:
	return by.x > 0.0 and top <= eye_at + by.y * away / by.x

## From where a shape is used, in metres.
func from(look: String) -> float:
	return float(_by["levels"][look]) * reach

## Which of these shapes is for something so far away that has the one numbered `now`. Who stands at a line does not see it go back and forth: a coarser one
## comes a little later than it goes.
func _look_for(away: float, now: int, of: Array[String]) -> int:
	while now + 1 < of.size() and away > from(of[now + 1]) + float(_by["slack_m"]):
		now += 1
	while now > 0 and away < from(of[now]):
		now -= 1
	return now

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
			if away < from("clump") + float(_by["made_ahead_m"]):
				for n in big["small"]:
					if _small[n]["node"] == null:
						_to_make.append([away, n])
			elif away > from("clump") + float(_by["kept_for_m"]) and not big["near"]:      # however far one walks, there are never more than those around
				for n in big["small"]:
					_give_up(n)
			var close: bool = away < from("clump") + (float(_by["slack_m"]) if big["near"] else 0.0)
			big["wants"] = close
			var hid := hides(wall, eye_high, away, big["top"])
			if hid != big["hid"]:
				big["hid"] = hid
				(big["node"] as Node3D).visible = not big["near"] and not hid
			big["look"] = _look_for(away, big["look"], FAR_LOOKS)
			var clump: Mesh = looks[FAR_LOOKS[big["look"]]]
			if (big["node"] as MultiMeshInstance3D).multimesh.mesh != clump:
				(big["node"] as MultiMeshInstance3D).multimesh.mesh = clump
		_to_make.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for i in _to_make.size() if now else mini(MAKE_A_TICK, _to_make.size()):
		_make(_to_make.pop_back()[1])
	for b in _big:
		var big: Dictionary = _big[b]
		if big["wants"] != big["near"] and (not big["wants"] or big["small"].all(func(n: int) -> bool: return _small[n]["node"] != null)):
			big["near"] = big["wants"]
			if not big["near"] and big.get("stale", false):
				big["stale"] = false
				_write_big(b)
			(big["node"] as Node3D).visible = not big["near"] and not big["hid"]
			for n in big["small"]:
				if _small[n]["node"] != null:
					(_small[n]["node"] as Node3D).visible = big["near"]
					if _small[n]["fine"] != null:
						(_small[n]["fine"] as Node3D).visible = big["near"] and (_small[n]["fine"] as MultiMeshInstance3D).multimesh.visible_instance_count > 0
		if big["near"]:
			for n in big["small"]:
				var many: MultiMesh = _small[n]["node"].multimesh
				var far_off := _away(_small[n]["box"], eye)
				_small[n]["look"] = _look_for(far_off, _small[n]["look"], NEAR_LOOKS)
				if _small[n]["look"] == 0:
					if _small[n]["fine"] == null:
						_small[n]["fine"] = _many(looks["whole"], _small[n]["cells"].size(), _small[n]["box"], true)
						_small[n]["from"] = Vector2(INF, INF)
					if not eye.distance_to(_small[n]["from"]) < STEP:
						_old[n] = true
				elif _small[n]["fine"] != null and not _old.has(n):      # what was near is written among the others first, and then its own is not needed
					if (_small[n]["fine"] as MultiMeshInstance3D).multimesh.visible_instance_count > 0:
						_old[n] = true
					else:
						_no_longer_fine(_small[n])
				var mesh: Mesh = looks[NEAR_LOOKS[maxi(1, _small[n]["look"])]]
				if many.mesh != mesh:
					many.mesh = mesh

## A plant was struck and stands (#271): it leans more from now on. What it was is remembered for a moment, so that it swings there.
func struck(id: int, tick: int) -> void:
	var was := harm(_was_hp[id])
	_was_hp[id] = _field.hp[id]
	var b := big_of(id)
	if _big[b]["near"]:
		_big[b]["stale"] = true                # its clumps are not seen now: they are written when they are
	else:
		_old_big[b] = true
	if _small[small_of(id)]["node"] != null:
		_swings[id] = [was, tick]
		_old[small_of(id)] = true

## The part of its health that a plant has lost, for so much of it that is left.
func harm(left: int) -> float:
	return 1.0 - clampf(float(left) / _field.full, 0.0, 1.0)

func fell(id: int) -> void:
	if _fell.size() >= 256:                        # (a vacuum may go on for minutes with something always in the air)
		_fell.erase(_fell.keys()[0])
	_fell[id] = harm(_was_hp[id])
	_was_hp[id] = 0
	_old_big[big_of(id)] = true
	if _small[small_of(id)]["node"] != null:
		_old[small_of(id)] = true

func all_changed() -> void:
	_was_hp = _field.hp.duplicate()
	_swings = {}
	_settles = {}
	for n in _small:
		if _small[n]["node"] != null:
			_old[n] = true
	for b in _big:
		_old_big[b] = true

## Write squares that changed, the nearest first; `all` of them for a new picture. What is drawn is what stands in the field's own table.
func refresh(all := false, tick := 0) -> void:
	_tick = tick
	for n: int in _settles.keys():                 # what swung a second ago stands still: its square says so, and no more when it was
		if tick - int(_settles[n]) > SWINGS:
			_settles.erase(n)
			if _small[n]["node"] != null:
				_old[n] = true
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

func _no_longer_fine(s: Dictionary) -> void:
	if s["fine"] != null:
		(s["fine"] as Node).queue_free()
	s["fine"] = null
	s["close"] = PackedByteArray()

## A small square: each plant that stands, as it is when it is within a few steps, and else in the square's own shape. Who sways at that line sees no plant
## go back and forth: it is let go a little later than it came.
func _write(n: int) -> void:
	var s: Dictionary = _small[n]
	var cells: PackedInt32Array = s["cells"]
	var rows: PackedFloat32Array = s["rows"]
	var others := PackedFloat32Array()
	var fine := PackedFloat32Array()
	var comes := -1.0 if s["look"] > 0 or s["fine"] == null else from("plain")
	var goes := comes if comes < 0.0 else comes + float(_by["slack_m"]) * 0.5
	var was: PackedByteArray = s["close"]
	if comes >= 0.0 and was.is_empty():
		was.resize(cells.size())
	s["from"] = _eye
	for i in cells.size():
		var id := cells[i]
		var left: int = _field.hp[id]
		if left > 0:
			var close := false
			if comes >= 0.0:
				var off := Vector2(rows[i * ROW + 3], rows[i * ROW + 11]).distance_to(_eye)
				close = off < comes or was[i] > 0 and off < goes
				was[i] = int(close)
			var out := fine if close else others
			out.append_array(rows.slice(i * ROW, i * ROW + ROW))
			if left == _field.full:
				continue
			var says := out.size() - 4             # the last four numbers of its row: what the shader reads as INSTANCE_CUSTOM
			var is_now := harm(left)
			var swing: Variant = _swings.get(id)
			if swing != null and _tick - int(swing[1]) > SWINGS:
				_swings.erase(id)
				swing = null
			if swing == null:
				out[says] = is_now
				out[says + 1] = is_now
			else:
				out[says] = is_now
				out[says + 1] = swing[0]
				out[says + 2] = (int(swing[1]) % 512) / 512.0
				_settles[n] = maxi(int(_settles.get(n, 0)), int(swing[1]))
	s["close"] = was
	_put(s["node"], others, cells.size() * ROW, ROW)
	if s["fine"] != null:
		_put(s["fine"], fine, cells.size() * ROW, ROW)

func _write_big(b: int) -> void:
	var out := PackedFloat32Array()
	var g: int = _field.grid
	var sum := 0
	for id in _big[b]["blocks"]:
		var here := 0
		var left := 0
		for at: int in [id, id + 1, id + g, id + g + 1]:
			here += 1 if _field.hp[at] > 0 else 0
			left += _field.hp[at]
		if here > 0:
			var h := hash(id * 31 + 5)
			var at: Vector2 = _field.centre(id) + Vector2.ONE * _field.cell * 0.5
			var turn := Basis(Vector3.UP, PI * 0.5 * (h & 3)).scaled(Vector3(1.0, 0.94 + 0.14 * ((h >> 8) & 255) / 255.0, 1.0))
			var fresh := 1.0
			if left < here * _field.full:          # far away it is the lean of the four together: they stand lower, and over to one side
				var hurt: float = 1.0 - float(left) / (here * _field.full)
				turn.y = turn.y * (1.0 - 0.32 * hurt) + turn.x * (0.60 * hurt * (0.5 + 0.5 * hurt))
				fresh = 1.0 - 0.85 * clampf((hurt - 0.12) / 0.68, 0.0, 1.0)
			out.append_array(_row(Transform3D(turn, Vector3(at.x, _field.high(at), at.y))))
			out.append_array([1.0, 1.0, 1.0, fresh])
		sum += here
	_big[b]["stand"] = sum
	_put(_big[b]["node"], out, _big[b]["blocks"].size() * 16, 16)

func _put(node: MultiMeshInstance3D, rows: PackedFloat32Array, room: int, each: int) -> void:
	node.multimesh.visible_instance_count = rows.size() / each
	rows.resize(room)
	node.multimesh.buffer = rows

## What the picture says of the health of one plant, read back from what the card was given: [the part it has lost, the part it swings from, when], and
## from far away [how much of its green its block of four has lost]. [] when it is not in the picture. For the tests and the Studio.
func says(id: int) -> Array:
	if _field.hp[id] == 0:
		return []
	var row := 0
	var b: Dictionary = _big[big_of(id)]
	if not b["near"]:
		var g: int = _field.grid
		var mine := id / g / BLOCK * BLOCK * g + id % g / BLOCK * BLOCK
		for first: int in b["blocks"]:
			if first == mine:
				return [snappedf(1.0 - (b["node"] as MultiMeshInstance3D).multimesh.buffer[row * 16 + 15], 0.001)]
			row += 1 if maxi(maxi(_field.hp[first], _field.hp[first + 1]), maxi(_field.hp[first + g], _field.hp[first + g + 1])) > 0 else 0
		return []
	var s: Dictionary = _small[small_of(id)]
	var close := PackedByteArray(s["close"])
	var mine: bool = not close.is_empty() and close[s["cells"].find(id)] > 0
	for i: int in s["cells"].size():
		var one: int = s["cells"][i]
		if one == id:
			var all: PackedFloat32Array = (s["fine" if mine else "node"] as MultiMeshInstance3D).multimesh.buffer
			return [snappedf(all[row * ROW + 16], 0.001), snappedf(all[row * ROW + 17], 0.001), all[row * ROW + 18]]
		row += 1 if _field.hp[one] > 0 and (not close.is_empty() and close[i] > 0) == mine else 0
	return []

## How many plants the picture stands for: a test compares it with how many stand.
func drawn() -> int:
	var sum := 0
	for b in _big:
		if _big[b]["near"]:
			for n in _big[b]["small"]:
				for node: String in ["node", "fine"]:
					sum += (_small[n][node] as MultiMeshInstance3D).multimesh.visible_instance_count if _small[n][node] != null else 0
		else:
			sum += _big[b]["stand"]
	return sum
