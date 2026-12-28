extends Node3D
## The corn as it is seen: the field in squares of cells, each one multimesh of the plants that still stand in it. A plant that falls leaves its
## square's list; the square is written anew once, however many fell in it in that tick.

const Shapes := preload("res://src/view/shapes.gd")
const SIDE := 12                          # cells along one side of a square
const WHOLE_WITHIN := 9.0                 # metres to a square in which its plants are drawn whole; beyond it they are drawn with a fifth of the corners

var material: ShaderMaterial = null
var _field: RefCounted = null
var _squares: Dictionary = {}             # number -> {node, cells: PackedInt32Array, rows: PackedFloat32Array}
var _changed: Dictionary = {}             # the numbers of the squares to write anew
var _whole: ArrayMesh = null
var _plain: ArrayMesh = null

static func number_of(field: RefCounted, id: int) -> int:
	return (id / field.grid / SIDE) * 1024 + (id % field.grid) / SIDE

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

## The same plant from afar: the leaves in two pieces, the cob a diamond.
static func plain_mesh(of: Material) -> ArrayMesh:
	var s := Shapes.new()
	var dark := Color("3f7a2c")
	var light := Color("8fbf4a")
	s.pipe(Vector3.ZERO, Vector3(0.0, 2.05, 0.0), 0.045, 0.02, 2, Color("7d9b3c"))
	for i in 5:
		var a := i * 2.4
		var up := i / 4.0
		s.leaf(Vector3(0.0, 0.25 + 1.5 * up, 0.0), Vector3(cos(a), 0.0, sin(a)), 0.62, 0.13, 0.50, 0.55, 2, dark, light)
	for i in 2:
		var side := Vector3(cos(i * 1.57), 0.0, sin(i * 1.57)) * 0.10
		s.tri(Vector3(0.0, 2.02, 0.0), Vector3(0.0, 2.32, 0.0) + side, Vector3(0.0, 2.30, 0.0) - side, Color("e0c26a"), Vector3.UP)
		s.quad(Vector3(0.075, 1.07, 0.02), Vector3(0.075, 1.22, 0.02) + side * 0.55, Vector3(0.075, 1.38, 0.02), Vector3(0.075, 1.22, 0.02) - side * 0.55, Color("ffcf3f"), Vector3(0.3, 0.8, 0.3).normalized())
	return s.mesh(of)

func grow(field: RefCounted) -> void:
	_field = field
	for c in get_children():
		c.queue_free()
	_squares = {}
	_changed = {}
	material = ShaderMaterial.new()
	material.shader = preload("res://src/view/corn.gdshader")
	_whole = corn_mesh(material)
	_plain = plain_mesh(material)
	for id in field.cluster_of.size():
		if field.cluster_of[id] != 0:
			var n := number_of(field, id)
			if not _squares.has(n):
				_squares[n] = {"cells": PackedInt32Array(), "rows": PackedFloat32Array()}
			var t := stand(field, id)
			_squares[n]["cells"].append(id)
			_squares[n]["rows"].append_array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, 0.0, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z])
	for n in _squares:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _plain
		many.instance_count = _squares[n]["cells"].size()
		var corner: Vector2 = Vector2((n % 1024) * SIDE - field.grid / 2, (n / 1024) * SIDE - field.grid / 2) * field.cell
		many.custom_aabb = AABB(Vector3(corner.x - 1.0, 0.0, corner.y - 1.0), Vector3(SIDE * field.cell + 2.0, 2.8, SIDE * field.cell + 2.0))
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_squares[n]["node"] = node
		_squares[n]["middle"] = corner + Vector2.ONE * SIDE * field.cell * 0.5
		_changed[n] = true
	refresh()

## Which squares are near enough to be drawn whole.
func near(eye: Vector2) -> void:
	var half: float = SIDE * _field.cell * 0.5
	for n in _squares:
		var off: Vector2 = (eye - (_squares[n]["middle"] as Vector2)).abs() - Vector2.ONE * half
		var mesh := _whole if off.max(Vector2.ZERO).length() < WHOLE_WITHIN else _plain
		var many: MultiMesh = _squares[n]["node"].multimesh
		if many.mesh != mesh:
			many.mesh = mesh

func fell(id: int) -> void:
	_changed[number_of(_field, id)] = true

func all_changed() -> void:
	for n in _squares:
		_changed[n] = true

## Write the squares that changed. What is drawn is what stands in the field's own table, read here and nowhere else.
func refresh() -> void:
	for n in _changed:
		var cells: PackedInt32Array = _squares[n]["cells"]
		var rows: PackedFloat32Array = _squares[n]["rows"]
		var out := PackedFloat32Array()
		var count := 0
		for i in cells.size():
			if _field.hp[cells[i]] > 0:
				out.append_array(rows.slice(i * 12, i * 12 + 12))
				count += 1
		out.resize(rows.size())
		var many: MultiMesh = _squares[n]["node"].multimesh
		many.buffer = out
		many.visible_instance_count = count
	_changed = {}

## How many plants are drawn: a test compares it with how many stand.
func drawn() -> int:
	var sum := 0
	for n in _squares:
		sum += (_squares[n]["node"] as MultiMeshInstance3D).multimesh.visible_instance_count
	return sum
