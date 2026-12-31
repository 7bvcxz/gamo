extends Node3D
## The trees and large rocks of the world of regions (#262), as the rules have them (rules.landmarks): each stands where its solid is, on the
## ground there, as large as the list says. Five kinds, each one mesh of this file's own making (shapes.gd: no model or picture from anywhere
## else), drawn many times: an oak, a great oak, a pine, a palm, a boulder; and since #274 what people built to be seen from afar: a windmill, a lighthouse.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const NEAR := 70.0                         # metres up to which a landmark is drawn as it is
const BARK := Color("6b4a2e")

var shown: Dictionary = {}                 # kind -> how many stand, for a test
var _kinds: Dictionary = {}                # kind -> {at: [Transform3D], where: PackedVector2Array, near: MultiMesh, far: MultiMesh}
var _eye := Vector2.INF
var turning: Array = []                    # [node, as it stands] of each windmill's sails
var drawn_near := 0                        # how many are drawn as they are now, for a test
var places: Array = []                     # [kind, x, z] of each that is drawn, in the order of the rules' list: for the same test

static func oak(far := false) -> RefCounted:
	var s := Shapes.new()
	s.pipe(Vector3(0, -0.3, 0), Vector3(0.05, 2.5, 0), 0.30, 0.20, 6, BARK)          # from under the ground: on a slope its lower side would stand in the air
	if far:
		s.lump(Vector3(0, 3.8, 0), Vector3(2.3, 1.9, 2.3), 7, 5, Color("4f8f3a"))
		return s
	s.pipe(Vector3(0.05, 2.2, 0), Vector3(0.9, 3.3, 0.3), 0.13, 0.08, 5, BARK.lightened(0.06))
	s.pipe(Vector3(0.05, 2.1, 0), Vector3(-0.8, 3.2, -0.5), 0.13, 0.08, 5, BARK.lightened(0.06))
	s.lump(Vector3(0.1, 3.9, 0.0), Vector3(2.0, 1.7, 2.0), 9, 6, Color("4f8f3a"))
	s.lump(Vector3(1.3, 3.5, 0.6), Vector3(1.3, 1.1, 1.3), 8, 5, Color("5c9c40"))
	s.lump(Vector3(-1.2, 3.4, -0.7), Vector3(1.4, 1.15, 1.4), 8, 5, Color("44823a"))
	s.lump(Vector3(-0.2, 4.9, 0.5), Vector3(1.2, 0.95, 1.2), 8, 5, Color("67a848"))
	return s

static func great_oak(far := false) -> RefCounted:
	var s := Shapes.new()
	s.pipe(Vector3(0, 0, 0), Vector3(0.1, 3.4, 0), 0.60, 0.40, 8, BARK.darkened(0.08))
	for i in 5:                                         # roots that hold it
		var a := TAU * i / 5.0 + 0.3
		s.pipe(Vector3(cos(a) * 0.45, 0.5, sin(a) * 0.45), Vector3(cos(a) * 1.05, -0.05, sin(a) * 1.05), 0.2, 0.08, 4, BARK.darkened(0.12))
	if far:
		s.lump(Vector3(0, 6.2, 0), Vector3(4.0, 3.0, 4.0), 8, 5, Color("47883a"))
		return s
	for i in 4:
		var a := TAU * i / 4.0 + 0.5
		s.pipe(Vector3(0.1, 3.0, 0), Vector3(cos(a) * 2.2, 5.0, sin(a) * 2.2), 0.24, 0.12, 5, BARK)
	s.lump(Vector3(0.0, 6.6, 0.0), Vector3(3.2, 2.5, 3.2), 10, 7, Color("47883a"))
	for i in 5:
		var a := TAU * i / 5.0
		s.lump(Vector3(cos(a) * 2.5, 5.6 + 0.4 * (i % 2), sin(a) * 2.5), Vector3(2.0, 1.5, 2.0), 8, 5, [Color("549640"), Color("3f7c36"), Color("5fa246")][i % 3])
	s.lump(Vector3(0.4, 8.2, -0.3), Vector3(1.9, 1.3, 1.9), 7, 3, Color("6aab4a"))
	return s

static func pine(far := false) -> RefCounted:
	var s := Shapes.new()
	s.pipe(Vector3(0, 0, 0), Vector3(0, 2.0, 0), 0.25, 0.16, 5, BARK.darkened(0.15))
	if far:
		s.bar(Vector3(0, 1.3, 0), Vector3(0, 7.0, 0), 1.7, 0.0, 6, Color("2f6a44"))
		return s
	for i in 4:
		var low := 1.2 + i * 1.35
		s.bar(Vector3(0, low, 0), Vector3(0, low + 2.1, 0), 1.75 - i * 0.36, 0.0, 7, [Color("2c6641"), Color("33724a"), Color("2f6a44"), Color("3d7d52")][i])
	return s

static func palm(far := false) -> RefCounted:
	var s := Shapes.new()
	var at := Vector3.ZERO
	for i in 5:                                          # a trunk that leans and comes upright again
		var to := Vector3(0.20 * (i + 1) - 0.03 * (i + 1) * (i + 1) * 0.5, 1.05 * (i + 1), 0.0)
		s.pipe(at, to, 0.20 - i * 0.014, 0.185 - i * 0.014, 5, Color("9a7b52") if i % 2 == 0 else Color("8b6d47"))
		at = to
	for i in (5 if far else 8):
		var a := TAU * i / (5.0 if far else 8.0) + 0.2
		s.leaf(at + Vector3(0, 0.05, 0), Vector3(cos(a), 0.0, sin(a)), 2.5, 0.42, 0.9, 1.9, 2 if far else 4, Color("3f8a45"), Color("79b85a"))
	if not far:
		for i in 3:
			s.lump(at + Vector3(cos(i * 2.1) * 0.2, -0.22, sin(i * 2.1) * 0.2), Vector3.ONE * 0.17, 5, 3, Color("7a5a36"))
	return s

## A rock of two lumps, wider than it is high, grey with a little moss on top. Its solid is a square of 2 m: the rock covers it.
static func boulder(far := false) -> RefCounted:
	var s := Shapes.new()
	s.lump(Vector3(0, 0.55, 0), Vector3(1.38, 1.25, 1.22), 7 if far else 9, 4 if far else 6, Color("8c8a84"), Basis(Vector3.UP, 0.4))
	if not far:
		s.lump(Vector3(0.75, 0.30, 0.55), Vector3(0.75, 0.62, 0.7), 6, 4, Color("9b9992"), Basis(Vector3.UP, 1.1))
		s.lump(Vector3(-0.2, 1.48, 0.0), Vector3(0.8, 0.36, 0.7), 6, 3, Color("7d8f5c"))
	return s

const PLASTER := Color("efe6d2")
const RED := Color("b5402c")
const STONE := Color("9a948a")
const ARM := 4.6                            # metres of a windmill's sail, from the axle to its tip
const AXLE := Vector3(0, 7.1, 2.15)         # where they turn, in the mill's own metres: it looks to +z

## A windmill (#274): a white tower on a foot of stone, a red cap that looks one way, a door and two windows. Its sails turn, so they are a thing of
## their own (sails). Its solid is a square of 4 m: the tower's foot.
static func windmill(far := false) -> RefCounted:
	var s := Shapes.new()
	var round := 8 if far else 14
	s.bar(Vector3(0, -1.2, 0), Vector3(0, 0.9, 0), 2.45, 2.25, round, STONE.darkened(0.1), STONE)
	s.bar(Vector3(0, 0.85, 0), Vector3(0, 6.3, 0), 2.08, 1.42, round, PLASTER.darkened(0.07), PLASTER)
	s.bar(Vector3(0, 6.3, 0), Vector3(0, 6.55, 0), 1.72, 1.72, round, Farm.BEAM)
	s.bar(Vector3(0, 6.5, 0), Vector3(0, 7.7, 0), 1.62, 1.25, round, RED.darkened(0.08), RED)
	s.bar(Vector3(0, 7.7, 0), Vector3(0, 8.9, 0), 1.25, 0.12, round, RED, RED.lightened(0.12))
	s.bar(Vector3(0, AXLE.y, 0.6), AXLE + Vector3(0, 0, 0.12), 0.20, 0.17, 6, Farm.BEAM)
	if far:
		return s
	for i in 3:                                          # hoops of darker plaster round the tower, as one that was built up in rings
		var y := 2.2 + i * 1.45
		var r := lerpf(2.08, 1.42, (y - 0.85) / 5.45) + 0.02
		s.bar(Vector3(0, y, 0), Vector3(0, y + 0.10, 0), r, r - 0.012, round, PLASTER.darkened(0.16))
	s.block(Vector3(0, 1.72, 2.02), Vector3(1.10, 1.95, 0.34), Farm.BEAM, 0.03)      # the door, in its frame, with a step before it
	s.block(Vector3(0, 1.66, 2.10), Vector3(0.84, 1.72, 0.30), RED.darkened(0.12), 0.02)
	s.lump(Vector3(0.28, 1.62, 2.27), Vector3(0.05, 0.05, 0.05), 6, 4, Color("d9b25a"))
	s.block(Vector3(0, 0.25, 2.55), Vector3(1.5, 0.5, 0.9), STONE.lightened(0.08), 0.05)
	for w: Vector3 in [Vector3(0, 4.3, 1.70), Vector3(1.86, 3.2, 0.0), Vector3(-1.70, 4.3, 0.0)]:
		var side := Vector3(0.62, 0.78, 0.22) if w.x == 0.0 else Vector3(0.22, 0.78, 0.62)
		s.block(w, side, Farm.BEAM, 0.02)
		s.block(w * Vector3(1.03, 1.0, 1.03), side * Vector3(0.78, 0.78, 0.78) + (Vector3(0, 0, 0.05) if w.x == 0.0 else Vector3(0.05, 0, 0)), Color("3e5563"), 0.01)
	return s

## The four sails of a windmill, round the axle at (0, 0, 0): a beam each, a ladder of laths on one side of it, and cloth on that.
static func sails() -> RefCounted:
	var s := Shapes.new()
	for i in 4:
		var turn := Basis(Vector3.BACK, TAU * i / 4.0)
		s.box(turn * Vector3(0, ARM * 0.5, 0), Vector3(0.15, ARM, 0.11), Farm.BEAM.lightened(0.05), turn)
		for k in 6:
			s.box(turn * Vector3(0.42, 1.05 + k * 0.67, 0.02), Vector3(0.86, 0.06, 0.05), Farm.BEAM.lightened(0.10), turn)
		s.box(turn * Vector3(0.84, 2.72, 0.02), Vector3(0.06, 3.42, 0.05), Farm.BEAM.lightened(0.10), turn)
		for side: float in [1.0, -1.0]:
			s.quad(turn * Vector3(0.10, 1.02, 0.03 + 0.012 * side), turn * Vector3(0.80, 1.02, 0.03 + 0.012 * side), turn * Vector3(0.80, 4.42, 0.03 + 0.012 * side), turn * Vector3(0.10, 4.42, 0.03 + 0.012 * side), Color("f6eedb") if side > 0.0 else Color("e2d6ba"), Vector3(0, 0, side))
	s.lump(Vector3(0, 0, 0.06), Vector3(0.30, 0.30, 0.20), 8, 5, RED)
	return s

## A lighthouse (#274): white and red in rings on a foot of stone, a gallery, and a lantern under a red roof. Its solid is a square of 4 m.
static func lighthouse(far := false) -> RefCounted:
	var s := Shapes.new()
	var round := 8 if far else 16
	s.bar(Vector3(0, -1.6, 0), Vector3(0, 0.9, 0), 2.75, 2.45, round, STONE.darkened(0.12), STONE)
	for i in 5:
		var y := 0.9 + i * 2.0
		s.bar(Vector3(0, y, 0), Vector3(0, y + 2.0, 0), lerpf(2.0, 1.25, i / 5.0), lerpf(2.0, 1.25, (i + 1) / 5.0), round, RED if i % 2 == 1 else PLASTER.lightened(0.05))
	s.bar(Vector3(0, 10.9, 0), Vector3(0, 11.15, 0), 1.80, 1.80, round, Farm.IRON.darkened(0.25))
	s.bar(Vector3(0, 11.15, 0), Vector3(0, 12.95, 0), 0.92, 0.92, round, Color("ffe9a0"))
	s.bar(Vector3(0, 12.95, 0), Vector3(0, 14.4, 0), 1.25, 0.10, round, RED, RED.lightened(0.1))
	if far:
		return s
	for i in 8:
		var a := TAU * i / 8.0
		var post := Vector3(cos(a) * 1.68, 11.15, sin(a) * 1.68)
		var next := Vector3(cos(a + TAU / 8.0) * 1.68, 11.15, sin(a + TAU / 8.0) * 1.68)
		s.bar(post, post + Vector3(0, 0.85, 0), 0.035, 0.035, 4, Farm.IRON.darkened(0.25))
		for h: float in [0.45, 0.85]:
			s.bar(post + Vector3(0, h, 0), next + Vector3(0, h, 0), 0.025, 0.025, 4, Farm.IRON.darkened(0.25))
		s.bar(Vector3(cos(a) * 0.93, 11.15, sin(a) * 0.93), Vector3(cos(a) * 0.93, 12.95, sin(a) * 0.93), 0.04, 0.04, 4, Farm.IRON.darkened(0.25))
	s.lump(Vector3(0, 14.5, 0), Vector3(0.16, 0.16, 0.16), 8, 5, Color("d9b25a"))
	s.block(Vector3(0, 1.85, 1.90), Vector3(1.05, 1.95, 0.34), Farm.BEAM, 0.03)
	s.block(Vector3(0, 1.80, 1.98), Vector3(0.80, 1.72, 0.30), Color("37606b"), 0.02)
	for y: float in [4.9, 8.3]:
		var r := lerpf(2.0, 1.25, (y - 0.9) / 10.0)
		s.block(Vector3(0, y, r - 0.03), Vector3(0.46, 0.62, 0.16), Color("3e5563"), 0.02)
	return s

func build(rules: RefCounted, paint: Material) -> void:
	shown = {}
	places = []
	_kinds = {}
	for l: Dictionary in rules.landmarks:
		var at := Vector2(l["x"], l["z"])
		var kind: String = l["kind"]
		if not _kinds.has(kind):
			_kinds[kind] = {"at": [], "where": PackedVector2Array(), "near": null, "far": null}
		(_kinds[kind]["at"] as Array).append(Transform3D(Basis(Vector3.UP, float(l["turn"])).scaled(Vector3.ONE * float(l["size"])), Vector3(at.x, rules.ground(at) - 0.06, at.y)))
		var where: PackedVector2Array = _kinds[kind]["where"]      # (a packed array out of a dictionary is a copy: it is put back)
		where.append(at)
		_kinds[kind]["where"] = where
		places.append([kind, at.x, at.y])
		shown[kind] = int(shown.get(kind, 0)) + 1
	# Each kind is two meshes drawn many times: as it is, for those within NEAR metres of the eye, and as a trunk and one crown for the rest.
	# Which is which is told anew as the eye walks (near()). Ten things to draw in all, and at the first look 5,000 triangles where all of them
	# whole were 28,000 (#264). (The card's own near-and-far by distance goes by the middle of all that one mesh draws, not by each tree.)
	for kind: String in _kinds:
		for far: bool in [false, true]:
			var m := MultiMesh.new()
			m.transform_format = MultiMesh.TRANSFORM_3D
			m.mesh = (call(kind, far) as RefCounted).mesh(paint)
			m.instance_count = (_kinds[kind]["at"] as Array).size()
			m.visible_instance_count = 0
			var node := MultiMeshInstance3D.new()
			node.multimesh = m
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 80, 800))      # what it draws changes: its box is the world's
			add_child(node)
			_kinds[kind]["far" if far else "near"] = m
	turning = []
	for l: Dictionary in rules.landmarks:
		if l["kind"] == "windmill":
			var node := MeshInstance3D.new()
			node.mesh = sails().mesh(paint)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var stands := Transform3D(Basis(Vector3.UP, float(l["turn"])).scaled(Vector3.ONE * float(l["size"])), Vector3(l["x"], rules.ground(Vector2(l["x"], l["z"])) - 0.06, l["z"]))
			node.transform = stands * Transform3D(Basis(Vector3.RIGHT, -0.08), AXLE + Vector3(0, 0, 0.2))      # (the axle rises a little to the front, as a mill's does)
			add_child(node)
			turning.append([node, node.transform])
	_eye = Vector2.INF
	near(Vector2(rules.pos.x, rules.pos.z))

## The sails go round: one turn in eleven seconds, by the rules' own clock.
func turn(tick: int) -> void:
	for t: Array in turning:
		(t[0] as Node3D).transform = (t[1] as Transform3D) * Transform3D(Basis(Vector3.BACK, -fmod(tick * TAU / 660.0, TAU)), Vector3.ZERO)

## The eye is here: which landmarks are drawn as they are. Told anew every few metres walked.
func near(eye: Vector2) -> void:
	if _eye != Vector2.INF and eye.distance_to(_eye) < 3.0:
		return
	_eye = eye
	drawn_near = 0
	for kind: String in _kinds:
		var where: PackedVector2Array = _kinds[kind]["where"]
		var close: MultiMesh = _kinds[kind]["near"]
		var away: MultiMesh = _kinds[kind]["far"]
		var a := 0
		var b := 0
		for i in where.size():
			if where[i].distance_to(eye) < NEAR:
				close.set_instance_transform(a, _kinds[kind]["at"][i])
				a += 1
			else:
				away.set_instance_transform(b, _kinds[kind]["at"][i])
				b += 1
		close.visible_instance_count = a
		away.visible_instance_count = b
		drawn_near += a
