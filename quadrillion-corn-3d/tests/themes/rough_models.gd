extends RefCounted
## A theme of a test: a house and a cob of its own, and an oak with something added to the usual one.
const Shapes := preload("res://src/view/shapes.gd")

static func house(usual: Callable, _of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	s.of("metal")
	s.lump(Vector3(0, 7.0, 5.0), Vector3(1.4, 1.4, 1.4), 12, 8, Color("ff5a5a"))
	return s

static func cob(_usual: Callable, _of: Array) -> RefCounted:
	var s := Shapes.new()
	s.of("cob")
	s.box(Vector3.ZERO, Vector3(0.12, 0.34, 0.12), Color("ffcf3f"))
	return s

static func oak(usual: Callable, of: Array) -> RefCounted:
	var s: RefCounted = usual.call()
	if int(of[0]) == 0:
		s.lump(Vector3(0, 6.0, 0), Vector3(0.6, 0.6, 0.6), 8, 6, Color("ffffff"))
	return s
