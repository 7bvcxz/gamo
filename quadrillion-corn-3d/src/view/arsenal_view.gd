extends Node3D
## What the tools beyond the first five show in the world (#297): the solar lance's pulse of light, and the blades of the orbit reapers that go round
## the player. Both are the rules' own: the pulse lies where the rules say it went (news `beam`), the blades turn while the rules say they do
## (`spinning`) and are as wide as the rules' ring. Nothing here finds or cuts anything.

const Look := preload("res://src/theme/look.gd")
const Gear := preload("res://src/view/gear.gd")
const Told := preload("res://src/view/told.gd")
const BEAM_TICKS := 24                     # how long the pulse is seen: it comes at once and goes out evenly, and does not flicker
const SPIN_UP := 14                        # ticks in which the blades come out and go in
const TURN := 0.30                         # radians a tick: three blades, so a blade passes a place five times a second
const BLADES := 3

var _rules: RefCounted = null
var _light: MeshInstance3D = null          # the pulse: a box as long as the way it went
var _core: MeshInstance3D = null           # and a thinner, whiter one inside it
var _glow: StandardMaterial3D = null
var _white: StandardMaterial3D = null
var _ring: Node3D = null                   # the blades, round the player
var _out := 0.0                            # how far they are out: 0 folded, 1 turning at their width
var calm := false

var _paint: Material = null

## Nothing of it is made until it is first needed: who never holds these tools has no node of theirs in the farm (the farm has a budget of nodes).
func build(rules: RefCounted, paint: Material) -> void:
	_rules = rules
	_paint = paint

func _make_light() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_glow = _shine()
	_white = _shine()
	_light = _piece(box, _glow)
	_core = _piece(box, _white)

func _make_ring() -> void:
	_ring = Node3D.new()
	add_child(_ring)
	var blade := Gear.reaper(_paint)
	for i in BLADES:
		var m := MeshInstance3D.new()
		m.mesh = blade
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.add_child(m)
	_ring.visible = false

static func _shine() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD      # light is added to what is behind it: a shaft, and not a yellow board
	m.no_depth_test = true                            # and it is seen through the corn it goes through, all its length: behind the first leaf it was a bright patch and no line
	m.disable_fog = true
	return m

func _piece(mesh: Mesh, material: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	add_child(m)
	return m

## How bright the pulse is so many ticks after it went: all of it at once, then out along a smooth curve.
static func bright(age: int) -> float:
	return 0.0 if age < 0 or age >= BEAM_TICKS else pow(1.0 - float(age) / BEAM_TICKS, 1.6)

func show_tick() -> void:
	var n: Dictionary = Told.last(_rules, "beam")
	var age: int = _rules.tick - int(n["tick"]) if not n.is_empty() else BEAM_TICKS
	var much := bright(age)
	if much > 0.0 and _light == null:
		_make_light()
	if _light != null:
		_light.visible = much > 0.0
		_core.visible = much > 0.0
	if much > 0.0:
		var from := Vector3(n["from"][0], n["from"][1], n["from"][2])
		var to := Vector3(n["to"][0], n["to"][1], n["to"][2])
		var wide := float(n["wide"]) / 100.0
		var look := (to - from).normalized() if to != from else Vector3.FORWARD
		var aim := Basis.looking_at(look, Vector3.UP if absf(look.y) < 0.99 else Vector3.RIGHT)
		var mouth := from + aim * Vector3(0.20, -0.16, -0.95)      # where the lance's glass is: the light leaves the lance, and not the face
		var way := to - mouth
		var long := maxf(way.length(), 0.01)
		var turn := Basis.looking_at(way / long, Vector3.UP if absf((way / long).y) < 0.99 else Vector3.RIGHT)
		for pair: Array in [[_light, 0.44, 0.10], [_core, 0.13, 0.05]]:      # a flat shaft from the glass to where the light ends, and a bright one in it
			var m: MeshInstance3D = pair[0]
			var swell := 0.45 + 0.55 * much
			m.global_transform = Transform3D(turn * Basis.from_scale(Vector3(float(pair[1]) * swell, float(pair[2]) * swell, long)), mouth + way * 0.5)
		_glow.albedo_color = Color(Look.paint(&"gear.yellow", Color(1.0, 0.77, 0.23)), 0.70 * much)
		_white.albedo_color = Color(Look.paint(&"gear.cream", Color("fbf0d8")), much)
	# the blades
	var on: bool = _rules.spinning and _rules.held == "orbit_reapers"
	_out = move_toward(_out, 1.0 if on else 0.0, 1.0 / SPIN_UP)
	if _out > 0.0 and _ring == null:
		_make_ring()
	if _ring != null:
		_ring.visible = _out > 0.0
	if _ring != null and _ring.visible:
		var r: float = _rules.value("orbit_reapers.radius_cm") / 100.0
		_ring.position = _rules.pos + Vector3(0.0, float(_rules.data["orbit_reapers"]["height_m"]), 0.0)
		_ring.rotation.y = -_rules.tick * TURN
		for i in _ring.get_child_count():
			var m: MeshInstance3D = _ring.get_child(i)
			var turn := Basis(Vector3.UP, TAU * i / BLADES)
			m.transform = Transform3D(turn.scaled(Vector3.ONE * r * 0.60 * maxf(_out, 0.05)), turn * Vector3(r * 0.40 * _out, 0.0, 0.0))

## What is drawn of it now, for a picture's check: the pulse's length and the blades' width, 0 for what is not there.
func drawn() -> Dictionary:
	var lit: bool = _light != null and _light.visible
	var turns: bool = _ring != null and _ring.visible
	return {"beam_m": _light.global_transform.basis.z.length() if lit else 0.0, "beam_alpha": _glow.albedo_color.a if lit else 0.0,
		"ring_m": (_rules.value("orbit_reapers.radius_cm") / 100.0) * _out if turns else 0.0, "blades": _ring.get_child_count() if turns else 0}
