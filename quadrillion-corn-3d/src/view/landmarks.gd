extends Node3D
## The trees and large rocks of the world of regions (#262), as the rules have them (rules.landmarks): each stands where its solid is, on the
## ground there, as large as the list says. Five kinds, each one mesh of this file's own making (shapes.gd: no model or picture from anywhere
## else), drawn many times: an oak, a great oak, a pine, a palm, a boulder. From NEAR metres on a tree is its trunk and one crown.

const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const NEAR := 80.0
const BARK := Color("6b4a2e")

var shown: Dictionary = {}                 # kind -> how many stand, for a test
var places: Array = []                     # [kind, x, z] of each that is drawn, in the order of the rules' list: for the same test

static func oak(far := false) -> RefCounted:
	var s := Shapes.new()
	s.pipe(Vector3(0, 0, 0), Vector3(0.05, 2.5, 0), 0.30, 0.20, 6, BARK)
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

func build(rules: RefCounted, paint: Material) -> void:
	shown = {}
	places = []
	var by: Dictionary = {}
	for l: Dictionary in rules.landmarks:
		var at := Vector2(l["x"], l["z"])
		if not by.has(l["kind"]):
			by[l["kind"]] = []
		(by[l["kind"]] as Array).append(Transform3D(Basis(Vector3.UP, float(l["turn"])).scaled(Vector3.ONE * float(l["size"])), Vector3(at.x, rules.ground(at) - 0.06, at.y)))
		places.append([l["kind"], at.x, at.y])
	for kind: String in by:
		shown[kind] = (by[kind] as Array).size()
		for far: bool in [false, true]:
			var shape: RefCounted = call(kind, far)
			var m := MultiMesh.new()
			m.transform_format = MultiMesh.TRANSFORM_3D
			m.mesh = shape.mesh(paint)
			m.instance_count = (by[kind] as Array).size()
			for i in m.instance_count:
				m.set_instance_transform(i, by[kind][i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = m
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_begin = NEAR if far else 0.0
			node.visibility_range_end = 0.0 if far else NEAR
			add_child(node)
