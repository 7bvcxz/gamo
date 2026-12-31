extends Node3D
## The trees and large rocks of the world of regions (#262), as the rules have them (rules.landmarks): each stands where its solid is, on the
## ground there, as large as the list says. Five kinds, each a few meshes of this file's own making (shapes.gd: no model or picture from anywhere
## else), drawn many times: an oak, a great oak, a pine, a palm, a boulder; and since #274 what people built to be seen from afar: a windmill, a lighthouse.

const Look := preload("res://src/theme/look.gd")
const Shapes := preload("res://src/view/shapes.gd")
const Farm := preload("res://src/view/farm.gd")
const NEAR := [24.0, 56.0]                 # metres up to which a landmark is drawn as it is, and up to which with most of what it has
const TALL := {"windmill": 45.0, "lighthouse": 45.0}      # and of what is this tall one sees the top when one looks up, even standing with the back half to it
const BESIDE := 14.0                       # one that is nearer than this is drawn even if it is behind the eye: a crown is wide
static var BARK: Color:
	get: return Look.paint(&"mark.bark", Color("6b4a2e"))

var shown: Dictionary = {}                 # kind -> how many stand, for a test
var _kinds: Dictionary = {}                # kind -> {at: [Transform3D], where: PackedVector2Array, levels: [MultiMesh] by NEAR}
var _eye := Vector2.INF
var _looks := Vector2.ZERO                 # which way the eye looked when it was last told
var reach := 1.0                           # how far the finer shapes go: less on a slow device, as the corn's (world_view.gd, pace)
var turning: Array = []                    # [node, as it stands] of each windmill's sails
var drawn_near := 0                        # how many are drawn as they are now, for a test
var places: Array = []                     # [kind, x, z] of each that is drawn, in the order of the rules' list: for the same test

## Each kind is three meshes: 0 as it is seen when one stands before it, 1 from some way off, 2 far away. All three have one outline (tests/test_looks.gd).
static func oak(level := 0) -> RefCounted:
	var s := Shapes.new()
	s.of("bark")
	s.pipe(Vector3(0, -0.3, 0), Vector3(0.02, 0.55, 0), 0.40, 0.26, [10, 6, 5][level], BARK)          # from under the ground: on a slope its lower side would stand in the air
	s.pipe(Vector3(0.02, 0.55, 0), Vector3(0.05, 2.6, 0), 0.26, 0.19, [10, 6, 5][level], BARK)
	if level < 2:
		for arm: Array in [[Vector3(1.1, 3.4, 0.4), 0.13], [Vector3(-1.0, 3.3, -0.6), 0.14], [Vector3(0.0, 3.6, 0.9), 0.10], [Vector3(0.2, 3.5, -1.0), 0.10]].slice(0, 4 if level == 0 else 2):
			s.pipe(Vector3(0.05, 1.9 + arm[1] * 2.0, 0), arm[0], arm[1], 0.05, [6, 4][level], BARK.lightened(0.05))
	var from: int = s.corners()
	s.of("leaves")
	if level == 2:
		s.knob(Vector3(0.05, 3.95, 0), Vector3(2.35, 1.75, 2.30), 8, 5, LEAF, 0.22, 3)
	else:
		var crown := [[Vector3(0.1, 3.95, 0.0), Vector3(1.75, 1.45, 1.70)], [Vector3(1.35, 3.45, 0.55), Vector3(1.15, 0.92, 1.15)], [Vector3(-1.25, 3.40, -0.65), Vector3(1.25, 0.98, 1.20)],
			[Vector3(-0.25, 4.90, 0.45), Vector3(1.10, 0.86, 1.10)], [Vector3(-0.55, 3.30, 1.25), Vector3(1.00, 0.80, 0.95)], [Vector3(0.55, 3.45, -1.30), Vector3(1.05, 0.82, 1.0)]]
		for i in crown.size():
			s.knob(crown[i][0], crown[i][1], [11, 7][level], [7, 4][level], LEAF, 0.26, i + 1)
			if level == 0:
				s.of("plain")
				s.twigs(crown[i][0], crown[i][1], 34 if i == 0 else 24, 0.40, 0.085, LEAF.darkened(0.12), LEAF.lightened(0.20), i + 5)
				s.of("leaves")
	_crown_light(s, from, Vector3(0, 3.9, 0), 2.6, 5.7)
	return s

static var LEAF: Color:
	get: return Look.paint(&"mark.leaf", Color("63ab45"))

## The light in a crown: dark below and between its parts, warm on top.
static func _crown_light(s: RefCounted, from: int, middle: Vector3, low: float, top: float) -> void:
	s.shade(from, func(p: Vector3, out: Vector3, c: Color) -> Color:
		var high := clampf((p.y - low) / (top - low), 0.0, 1.0)
		var edge := clampf(((p - middle) * Vector3(1, 0.8, 1)).length() / 2.2, 0.55, 1.0)      # near the middle of the tree is where its parts meet
		var by := (0.74 + 0.38 * high) * lerpf(0.78, 1.0, edge) * (0.92 + 0.08 * out.y)
		return Color(c.r * by * (1.0 + 0.10 * high), c.g * by, c.b * by * (1.0 - 0.10 * high), c.a))

static func great_oak(level := 0) -> RefCounted:
	var s := Shapes.new()
	var bark := BARK.darkened(0.06)
	s.of("bark")
	s.pipe(Vector3(0, -0.4, 0), Vector3(0.03, 0.9, 0), 0.92, 0.55, [14, 8, 6][level], bark)
	s.pipe(Vector3(0.03, 0.9, 0), Vector3(0.1, 3.5, 0), 0.55, 0.44, [14, 8, 6][level], bark)
	if level < 2:
		for i in 6:                                         # roots that hold it
			var a := TAU * i / 6.0 + 0.3
			s.pipe(Vector3(cos(a) * 0.42, 0.62, sin(a) * 0.42), Vector3(cos(a) * 1.35, -0.12, sin(a) * 1.35), 0.24, 0.08, [6, 4][level], bark.darkened(0.05))
		for i in 5:
			var a := TAU * i / 5.0 + 0.5
			var joint := Vector3(cos(a) * 1.15, 4.1 + 0.3 * (i % 2), sin(a) * 1.15)
			s.pipe(Vector3(0.1, 3.0 + 0.1 * i, 0), joint, 0.27, 0.18, [8, 4][level], bark.lightened(0.05))
			var tip := Vector3(cos(a + 0.2) * 2.5, 5.4, sin(a + 0.2) * 2.5)
			s.pipe(joint - (tip - joint).normalized() * 0.11, tip, 0.182, 0.08, [7, 4][level], bark.lightened(0.05))
	var from: int = s.corners()
	var green := LEAF.darkened(0.06)
	s.of("leaves")
	if level == 2:
		s.knob(Vector3(0, 6.35, 0), Vector3(4.15, 2.75, 4.15), 10, 6, green, 0.20, 2)
	else:
		var crown := [[Vector3(0.0, 6.6, 0.0), Vector3(2.9, 2.2, 2.9)], [Vector3(0.4, 8.3, -0.3), Vector3(1.8, 1.25, 1.8)]]
		for i in 7:
			var a := TAU * i / 7.0
			crown.append([Vector3(cos(a) * 2.65, 5.65 + 0.55 * (i % 3) * 0.6, sin(a) * 2.65), Vector3(1.75, 1.28, 1.75)])
		for i in crown.size():
			s.knob(crown[i][0], crown[i][1], [12, 7][level], [7, 4][level], green.lightened(0.05 * (i % 3)), 0.24, i + 1)
			if level == 0:
				s.of("plain")
				s.twigs(crown[i][0], crown[i][1], 46 if i == 0 else 30, 0.48, 0.10, green.darkened(0.12), green.lightened(0.22), i + 3)
				s.of("leaves")
	_crown_light(s, from, Vector3(0, 6.2, 0), 4.3, 9.4)
	return s

static func pine(level := 0) -> RefCounted:
	var s := Shapes.new()
	var tiers: int = [8, 5, 4][level]
	var points: int = [13, 8, 6][level]
	s.of("bark")
	s.pipe(Vector3(0, -0.3, 0), Vector3(0, 2.2, 0), 0.30, 0.16, [8, 5, 4][level], BARK.darkened(0.15))
	var from: int = s.corners()
	s.of("needles")
	for i in tiers:
		var t := i / float(tiers)
		var low := lerpf(1.05, 6.55, t)
		var wide := lerpf(1.80, 0.42, pow(t, 0.88)) * (1.0 + 0.05 * sin(i * 2.7))
		var tall := 5.6 / tiers + 0.62 - 0.25 * t
		var c: Color = [Color("30704a"), Color("398054"), Color("347850")][i % 3]
		s.skirt(Vector3(0.03 * sin(i * 1.9), 0, 0.03 * cos(i * 2.3)), low + tall, 0.05, low, wide, points, 0.10, c.darkened(0.22), c.lightened(0.14), i * 0.37)
		if level == 0 or i == 0:                              # what is seen from below: dark
			for k in points:
				var a := TAU * k / points + i * 0.37
				var b := TAU * (k + 1) / points + i * 0.37
				s.tri(Vector3(0, low + tall * 0.45, 0), Vector3(cos(a) * wide * 0.92, low + tall * 0.10, sin(a) * wide * 0.92), Vector3(cos(b) * wide * 0.92, low + tall * 0.10, sin(b) * wide * 0.92), c.darkened(0.55), Vector3(cos(a) * 0.3, -1, sin(a) * 0.3).normalized())
	s.shade(from, func(p: Vector3, _out: Vector3, c: Color) -> Color:
		var by := 0.80 + 0.30 * clampf((p.y - 1.0) / 6.0, 0.0, 1.0)
		return Color(c.r * by, c.g * by, c.b * by, c.a))
	return s

static func palm(level := 0) -> RefCounted:
	var s := Shapes.new()
	var at := Vector3(0, -0.3, 0)
	var pieces: int = [11, 5, 3][level]
	s.of("bark")
	for i in pieces:                                      # a trunk that leans and comes upright again, ring over ring where its leaves were
		var t := (i + 1) / float(pieces) * 5.0
		var to := Vector3(0.20 * t - 0.03 * t * t * 0.5, 1.05 * t, 0.0)
		var thick := lerpf(0.215, 0.125, t / 5.0) * (1.12 if i == 0 and level == 0 else 1.0)
		s.pipe(at, to, thick * 1.02, thick * (1.16 if level == 0 else 0.97), [9, 6, 4][level], Color("a08158") if i % 2 == 0 else Color("8f7049"))
		at = to
	s.of("frond")
	for i in range(0, 13, 2 if level == 2 else 1):            # the same leaves from near and from far: fewer parts of each, and at last every other one
		var a := TAU * i / 13.0 + 0.2 + 0.25 * sin(i * 3.1)
		var out := Vector3(cos(a), 0.0, sin(a))
		var high := 0.5 + 0.5 * sin(i * 2.4)                 # some stand, some hang
		if level == 2:
			s.leaf(at + Vector3(0, 0.05, 0), out, 2.3 + 0.25 * high, 0.50, 0.55 + 0.95 * high, 1.75 + 0.35 * high, 2, Color("3f8a45"), Color("79b85a"))
		else:
			s.frond(at + Vector3(0, 0.05, 0), out, 2.35 + 0.25 * high, 0.62, 0.55 + 0.95 * high, 1.75 + 0.35 * high, [11, 5][level], Color("37803f").lerp(Color("4c9047"), high), Color("86c25e"))
	s.of("bark")
	if level == 0:
		s.lump(at, Vector3(0.20, 0.26, 0.20), 9, 6, Color("7d6a3c"))
	if level < 2:
		for i in 4:
			s.lump(at + Vector3(cos(i * 1.7) * 0.21, -0.20 - 0.05 * (i % 2), sin(i * 1.7) * 0.21), Vector3(0.15, 0.17, 0.15), [9, 5][level], [6, 3][level], Color("6f4e2c"))
	return s

## Where a chip of a rock lies and its half axes: deep enough that on a slope none hangs in the air.
static func chip(i: int) -> Array:
	var a := i * 2.4 + 0.5
	return [Vector3(cos(a) * (1.38 + 0.12 * (i % 3)), -0.07, sin(a) * (1.28 + 0.10 * (i % 2))), Vector3(0.17, 0.21, 0.14) * (0.7 + 0.25 * (i % 3))]

## A rock as it broke off, a smaller one that leans on it, chips at their feet, moss where rain stays. Its solid is a square of 2 m: the rock covers it.
static func boulder(level := 0) -> RefCounted:
	var s := Shapes.new()
	s.of("stone")
	s.knob(Vector3(0, 0.50, 0), Vector3(1.26, 1.28, 1.16), [13, 8, 7][level], [9, 5, 4][level], Color("918e87"), 0.24, 4, 0.55, Basis(Vector3.UP, 0.4))
	if level < 2:
		s.knob(Vector3(0.70, 0.16, 0.52), Vector3(0.66, 0.60, 0.62), [10, 6][level], [6, 4][level], Color("a09d95"), 0.26, 7, 0.60, Basis(Vector3.UP, 1.1))
	if level == 0:
		for i in 6:
			var c := chip(i)
			s.knob(c[0], c[1], 6, 4, Color("9b978e"), 0.25, i, 0.6)
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color:
		var by := 0.60 + 0.42 * smoothstep(-0.1, 1.1, p.y)
		var moss := smoothstep(0.62, 0.90, out.y + 0.22 * Shapes.uneven(p * 2.4, 5)) * smoothstep(0.35, 0.8, p.y)
		return Color(c.r * by, c.g * by, c.b * by, c.a).lerp(Color("74883f"), moss * 0.85))
	return s

static var PLASTER: Color:
	get: return Look.paint(&"mark.plaster", Color("efe6d2"))
static var RED: Color:
	get: return Look.paint(&"mark.red", Color("b5402c"))
static var STONE: Color:
	get: return Look.paint(&"mark.stone", Color("9a948a"))
const ARM := 4.6                            # metres of a windmill's sail, from the axle to its tip
const AXLE := Vector3(0, 7.1, 2.15)         # where they turn, in the mill's own metres: it looks to +z

## A windmill (#274): a white tower on a foot of stone, a red cap that looks one way, a door and two windows. Its sails turn, so they are a thing of
## their own (sails). Its solid is a square of 4 m: the tower's foot.
static func windmill(level := 0) -> RefCounted:
	var s := Shapes.new()
	var far := level == 2
	var round: int = [24, 14, 8][level]
	s.of("stone")
	s.bar(Vector3(0, -1.2, 0), Vector3(0, 0.9, 0), 2.28, 2.14, round, STONE.darkened(0.1), STONE)
	if level == 0:
		_stones(s, 2.20, 2.12, 0.12, 0.88, 2)
	s.of("plaster")
	s.bar(Vector3(0, 0.85, 0), Vector3(0, 6.3, 0), 2.08, 1.42, round, PLASTER.darkened(0.07), PLASTER)
	s.of("wood")
	s.bar(Vector3(0, 6.3, 0), Vector3(0, 6.55, 0), 1.72, 1.72, round, Farm.BEAM)
	s.of("shingle")
	if level < 2:                                        # shingles, row over row
		for i in 4:
			s.skirt(Vector3.ZERO, [7.15, 7.75, 8.35, 8.92][i], [1.42, 1.18, 0.78, 0.06][i], [6.52, 7.05, 7.65, 8.25][i], [1.78, 1.52, 1.27, 0.88][i], round, 0.02, RED.darkened(0.16), RED.lightened(0.04 * i), i * 0.13)
	else:
		s.bar(Vector3(0, 6.5, 0), Vector3(0, 7.7, 0), 1.72, 1.25, round, RED.darkened(0.08), RED)
		s.bar(Vector3(0, 7.7, 0), Vector3(0, 8.9, 0), 1.25, 0.12, round, RED, RED.lightened(0.12))
	s.of("wood")
	s.bar(Vector3(0, AXLE.y, 0.6), AXLE + Vector3(0, 0, 0.12), 0.20, 0.17, 6, Farm.BEAM)
	if far:
		return s
	for i in 3:                                          # hoops of darker plaster round the tower, as one that was built up in rings
		var y := 2.2 + i * 1.45
		var r := lerpf(2.08, 1.42, (y - 0.85) / 5.45) + 0.02
		s.bar(Vector3(0, y, 0), Vector3(0, y + 0.10, 0), r, r - 0.012, round, PLASTER.darkened(0.16))
	_door(s, 1.98, 1.66, RED.darkened(0.12), level)      # the door, in its frame, with a step before it
	s.of("stone")
	s.block(Vector3(0, 0.10, 2.30), Vector3(1.5, 0.36, 0.7), STONE.lightened(0.08), 0.05)
	s.of("wood")
	for w: Vector3 in [Vector3(0, 4.3, 1.70), Vector3(1.86, 3.2, 0.0), Vector3(-1.70, 4.3, 0.0)]:
		var side := Vector3(0.62, 0.78, 0.22) if w.x == 0.0 else Vector3(0.22, 0.78, 0.62)
		s.block(w, side, Farm.BEAM, 0.02)
		s.block(w * Vector3(1.03, 1.0, 1.03), side * Vector3(0.78, 0.78, 0.78) + (Vector3(0, 0, 0.05) if w.x == 0.0 else Vector3(0.05, 0, 0)), Color("3e5563"), 0.01)
	s.shade(0, func(p: Vector3, out: Vector3, c: Color) -> Color: return Farm._dim(c, (0.80 + 0.20 * smoothstep(0.0, 2.5, p.y)) * (1.0 - 0.22 * smoothstep(5.4, 6.3, p.y) * (1.0 - smoothstep(6.32, 6.5, p.y)) * (1.0 - absf(out.y)))))
	return s

## Stones round a foot, course over course, none quite as large or as far out as the next.
static func _stones(s: RefCounted, r0: float, r1: float, low: float, top: float, courses: int) -> void:
	for k in courses:
		var many := 17 - k
		for i in many:
			var a := TAU * (i + 0.5 * (k % 2)) / many
			var r := lerpf(r0, r1, (k + 0.5) / courses)
			var turn := Basis(Vector3.UP, -a + PI * 0.5)
			var high := (top - low) / courses
			s.box(Vector3(cos(a) * r, low + high * (k + 0.5), sin(a) * r), Vector3(TAU * r / many * (0.82 + 0.12 * Farm.some(i * 5 + k)), high * (0.80 + 0.10 * Farm.some(i + k * 31)), 0.18 + 0.10 * Farm.some(i * 3 + k)), Farm._aged(STONE.lightened(0.06), 600 + i + k * 40, 0.20), turn, 16)

## A door of boards in a frame, `out` metres before the middle of what it is in.
static func _door(s: RefCounted, out: float, y: float, c: Color, level: int) -> void:
	s.of("wood")
	s.block(Vector3(0, y + 0.06, out + 0.04), Vector3(1.10, 1.95, 0.34), Farm.BEAM, 0.03)
	s.of("painted")
	for i in (4 if level == 0 else 1):
		var wide := 0.84 / (4 if level == 0 else 1)
		s.block(Vector3(-0.42 + wide * (i + 0.5), y, out + 0.12), Vector3(wide - 0.008, 1.72, 0.30), Farm._aged(c, 640 + i, 0.14), 0.012)
	s.of("metal")
	if level == 0:
		for h: float in [-0.55, 0.55]:
			s.box(Vector3(-0.08, y + h, out + 0.28), Vector3(0.66, 0.07, 0.03), Farm.IRON.darkened(0.45))
	s.lump(Vector3(0.28, y - 0.04, out + 0.29), Vector3(0.05, 0.05, 0.05), 8, 5, Color(0.85, 0.70, 0.35, 0.4))

## The four sails of a windmill, round the axle at (0, 0, 0): a beam each, a ladder of laths on one side of it, and cloth on that.
static func sails() -> RefCounted:
	var s := Shapes.new()
	s.of("wood")
	for i in 4:
		var turn := Basis(Vector3.BACK, TAU * i / 4.0)
		s.box(turn * Vector3(0, ARM * 0.5, 0), Vector3(0.15, ARM, 0.11), Farm.BEAM.lightened(0.05), turn)
		for k in 6:
			s.box(turn * Vector3(0.42, 1.05 + k * 0.67, 0.02), Vector3(0.86, 0.06, 0.05), Farm.BEAM.lightened(0.10), turn)
		s.box(turn * Vector3(0.84, 2.72, 0.02), Vector3(0.06, 3.42, 0.05), Farm.BEAM.lightened(0.10), turn)
		s.of("cloth")
		for side: float in [1.0, -1.0]:
			s.quad(turn * Vector3(0.10, 1.02, 0.03 + 0.012 * side), turn * Vector3(0.80, 1.02, 0.03 + 0.012 * side), turn * Vector3(0.80, 4.42, 0.03 + 0.012 * side), turn * Vector3(0.10, 4.42, 0.03 + 0.012 * side), Color("f6eedb") if side > 0.0 else Color("e2d6ba"), Vector3(0, 0, side))
		s.of("wood")
	s.of("painted")
	s.lump(Vector3(0, 0, 0.06), Vector3(0.30, 0.30, 0.20), 14, 8, RED)
	return s

## A lighthouse (#274): white and red in rings on a foot of stone, a gallery, and a lantern under a red roof. Its solid is a square of 4 m.
static func lighthouse(level := 0) -> RefCounted:
	var s := Shapes.new()
	var far := level == 2
	var round: int = [26, 16, 8][level]
	s.of("stone")
	s.bar(Vector3(0, -1.6, 0), Vector3(0, 0.9, 0), 2.38, 2.18, round, STONE.darkened(0.12), STONE)
	if level == 0:
		_stones(s, 2.26, 2.16, 0.10, 0.88, 2)
	s.of("plaster")
	for i in 5:
		var y := 0.9 + i * 2.0
		s.bar(Vector3(0, y, 0), Vector3(0, y + 2.0, 0), lerpf(2.0, 1.25, i / 5.0), lerpf(2.0, 1.25, (i + 1) / 5.0), round, RED if i % 2 == 1 else PLASTER.lightened(0.05))
		if level < 2 and i > 0:
			s.bar(Vector3(0, y - 0.03, 0), Vector3(0, y + 0.03, 0), lerpf(2.0, 1.25, i / 5.0) + 0.03, lerpf(2.0, 1.25, i / 5.0) + 0.03, round, PLASTER.darkened(0.12))
	s.of("metal")
	if level == 0:
		s.bar(Vector3(0, 10.5, 0), Vector3(0, 10.92, 0), 1.27, 1.66, round, PLASTER.darkened(0.14))
	s.bar(Vector3(0, 10.9, 0), Vector3(0, 11.15, 0), 1.80, 1.80, round, Farm.IRON.darkened(0.25))
	s.bar(Vector3(0, 11.15, 0), Vector3(0, 12.95, 0), 0.92, 0.92, round, Color("ffe9a0"))
	s.of("painted")
	s.bar(Vector3(0, 12.95, 0), Vector3(0, 13.75, 0), 1.25, 0.72, round, RED, RED.lightened(0.05))
	s.bar(Vector3(0, 13.75, 0), Vector3(0, 14.4, 0), 0.72, 0.10, round, RED.lightened(0.05), RED.lightened(0.12))
	s.of("metal")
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
	s.lump(Vector3(0, 14.5, 0), Vector3(0.16, 0.16, 0.16), 12, 8, Color(0.85, 0.70, 0.35, 0.4))
	_door(s, 1.86, 1.80, Color("37606b"), level)
	s.of("wood")
	for y: float in [4.9, 8.3]:
		var r := lerpf(2.0, 1.25, (y - 0.9) / 10.0)
		s.block(Vector3(0, y, r - 0.05), Vector3(0.62, 0.80, 0.16), PLASTER.darkened(0.25), 0.03)
		s.block(Vector3(0, y, r - 0.02), Vector3(0.42, 0.60, 0.16), Color("3e5563"), 0.02)
	s.shade(0, func(p: Vector3, _out: Vector3, c: Color) -> Color: return Farm._dim(c, 0.82 + 0.18 * smoothstep(0.0, 3.0, p.y)))
	return s

func build(rules: RefCounted, paint: Material) -> void:
	shown = {}
	places = []
	_kinds = {}
	for l: Dictionary in rules.landmarks:
		var at := Vector2(l["x"], l["z"])
		var kind: String = l["kind"]
		if not _kinds.has(kind):
			_kinds[kind] = {"at": [], "where": PackedVector2Array(), "levels": [], "nodes": []}
		(_kinds[kind]["at"] as Array).append(Transform3D(Basis(Vector3.UP, float(l["turn"])).scaled(Vector3.ONE * float(l["size"])), Vector3(at.x, rules.ground(at) - 0.06, at.y)))
		var where: PackedVector2Array = _kinds[kind]["where"]      # (a packed array out of a dictionary is a copy: it is put back)
		where.append(at)
		_kinds[kind]["where"] = where
		places.append([kind, at.x, at.y])
		shown[kind] = int(shown.get(kind, 0)) + 1
	# Each kind is three meshes drawn many times, by how far each tree is from the eye (NEAR): as it is, with most of what it has, and as a trunk and
	# one crown. Which is which is told anew as the eye walks (near()): it is what keeps 146 of them cheap (#264). (The card's own near-and-far by distance goes by the middle of all that one mesh draws, not by each tree.)
	for kind: String in _kinds:
		for level in 3:
			var m := MultiMesh.new()
			m.transform_format = MultiMesh.TRANSFORM_3D
			m.mesh = Look.model(StringName(kind), Callable(self, kind).bind(level), [level]).mesh(paint)
			m.instance_count = (_kinds[kind]["at"] as Array).size()
			m.visible_instance_count = 0
			var node := MultiMeshInstance3D.new()
			node.multimesh = m
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 80, 800))      # what it draws changes: its box is the world's
			add_child(node)
			(_kinds[kind]["levels"] as Array).append(m)
			(_kinds[kind]["nodes"] as Array).append(node)
	turning = []
	for l: Dictionary in rules.landmarks:
		if l["kind"] == "windmill":
			var node := MeshInstance3D.new()
			node.mesh = Look.model(&"sails", sails).mesh(paint)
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

## The eye is here and looks there (ZERO: all round): which landmarks are drawn, and how. Told anew every few metres walked and every ten degrees
## turned. One mesh drawn many times is drawn whole or not at all, so what is behind the eye has to be left out here (#287).
func near(eye: Vector2, looks := Vector2.ZERO) -> void:
	if _eye != Vector2.INF and eye.distance_to(_eye) < 3.0 and (looks == _looks or looks.dot(_looks) > 0.985):
		return
	_eye = eye
	_looks = looks
	drawn_near = 0
	for kind: String in _kinds:
		var where: PackedVector2Array = _kinds[kind]["where"]
		var count := [0, 0, 0]
		var beside: float = TALL.get(kind, BESIDE)
		var seen := PackedInt32Array()              # for tests: a headless game does not know what its cards were given
		for i in where.size():
			var off := where[i].distance_to(eye)
			if off > beside and (where[i] - eye).dot(looks) < 0.0:
				continue
			var level := 0 if off < NEAR[0] * reach else (1 if off < NEAR[1] * reach else 2)
			(_kinds[kind]["levels"][level] as MultiMesh).set_instance_transform(count[level], _kinds[kind]["at"][i])
			count[level] += 1
			seen.append(i)
		_kinds[kind]["seen"] = seen
		for level in 3:
			(_kinds[kind]["levels"][level] as MultiMesh).visible_instance_count = count[level]
			(_kinds[kind]["nodes"][level] as Node3D).visible = count[level] > 0      # (the card counts the corners of what is drawn no time)
		drawn_near += count[0]
