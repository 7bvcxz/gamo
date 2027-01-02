extends Node3D
## What the tools beyond the first five show in the world (#297): the solar lance's pulse of light, and the blades of the orbit reapers that go round
## the player. Both are the rules' own: the pulse lies where the rules say it went (news `beam`), the blades turn while the rules say they do
## (`spinning`) and are as wide as the rules' ring. Nothing here finds or cuts anything.
##
## Each is one piece, made when it is needed and put away when it is over: who does not use these tools has no node of theirs in the farm, and who
## uses them has one.

const Look := preload("res://src/theme/look.gd")
const Gear := preload("res://src/view/gear.gd")
const Told := preload("res://src/view/told.gd")
const BEAM_TICKS := 24                     # how long the pulse is seen: it comes at once and goes out evenly, and does not flicker
const SPIN_UP := 14                        # ticks in which the blades come out and go in
const TURN := 0.30                         # radians a tick: three blades, so a blade passes a place five times a second
const STRIP := 2.0                         # metres of the lit lane between two places where the ground is asked how high it is

var _rules: RefCounted = null
var _paint: Material = null
var _light: MeshInstance3D = null          # the pulse: a lit lane on the ground as wide as what it cut, and a thin shaft over it from the lance's glass
var _glow: StandardMaterial3D = null
var _lit_seq := -1                         # which pulse it was made for
var _long := 0.0
var _ring: MeshInstance3D = null           # the blades, round the player
var _out := 0.0                            # how far they are out: 0 folded, 1 turning at their width
var calm := false

func build(rules: RefCounted, paint: Material) -> void:
	_rules = rules
	_paint = paint

## How bright the pulse is so many ticks after it went: all of it at once, then out along a smooth curve.
static func bright(age: int) -> float:
	return 0.0 if age < 0 or age >= BEAM_TICKS else pow(1.0 - float(age) / BEAM_TICKS, 1.6)

## The pulse as one shape in the world's own places: the lane it went along, lying on the ground as wide as the light was, and a thin shaft from where
## the lance's glass was to where the light ended. The theme's colours: its gold, and its lightest for the core.
func _make_light(n: Dictionary) -> void:
	var from := Vector3(n["from"][0], n["from"][1], n["from"][2])
	var to := Vector3(n["to"][0], n["to"][1], n["to"][2])
	var wide := float(n["wide"]) / 100.0
	var gold := Look.c(&"gold.main")
	var pale := gold.lerp(Look.c(&"text.main"), 0.7)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color) -> void:
		for p: Vector3 in [a, b, c, a, c, d]:
			st.set_color(colour)
			st.add_vertex(p)
	var flat := Vector2(to.x - from.x, to.z - from.z)
	_long = from.distance_to(to)
	if flat.length() > 0.5:
		var side := Vector3(-flat.normalized().y, 0.0, flat.normalized().x) * wide * 0.5
		var parts := maxi(1, ceili(flat.length() / STRIP))
		var was := Vector3.ZERO
		for i in parts + 1:
			var t := float(i) / parts
			var p := Vector2(from.x, from.z) + flat * t
			var high: float = minf(_rules.ground(p) + 0.07, lerpf(from.y, to.y, t))      # on the ground, and never over the light itself (a pulse at the sky leaves the ground behind)
			var now := Vector3(p.x, high, p.y)
			var over: float = lerpf(from.y, to.y, t) - _rules.ground(p)      # the ground is lit where the light passes through the corn, and not under a pulse that has risen over it
			if i > 0 and t > 0.03 and over <= float(_rules.data["plant"]["height_m"]) + 0.4:
				var near := 0.50 * (1.0 - 0.55 * t)      # fainter where it is far
				quad.call(was - side, was + side, now + side, now - side, Color(gold, near))
				quad.call(was - side * 0.28, was + side * 0.28, now + side * 0.28, now - side * 0.28, Color(pale, near))
			was = now
	var look := (to - from).normalized() if _long > 0.01 else Vector3.FORWARD
	var aim := Basis.looking_at(look, Vector3.UP if absf(look.y) < 0.99 else Vector3.RIGHT)
	var mouth := from + aim * Vector3(0.20, -0.16, -0.95)
	for pair: Array in [[aim.x * 0.05, pale], [aim.y * 0.05, pale], [aim.x * 0.12, Color(gold, 0.6)]]:      # a cross of two thin blades of light, and a little glow round them
		var w: Vector3 = pair[0]
		quad.call(mouth - w, mouth + w, to + w, to - w, pair[1])
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.vertex_color_use_as_albedo = true
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD      # light is added to what is behind it
	_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glow.no_depth_test = true                            # and is seen through the corn it goes through, all its length
	_glow.disable_fog = true
	_light = MeshInstance3D.new()
	_light.mesh = st.commit()
	_light.material_override = _glow
	_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_light)

func show_tick() -> void:
	var n: Dictionary = Told.last(_rules, "beam")
	var age: int = _rules.tick - int(n["tick"]) if not n.is_empty() else BEAM_TICKS
	var much := bright(age)
	if _light != null and (much <= 0.0 or int(n["seq"]) != _lit_seq):
		_light.queue_free()                            # over: it leaves no node behind
		_light = null
	if much > 0.0:
		if _light == null:
			_make_light(n)
			_lit_seq = int(n["seq"])
		_glow.albedo_color = Color(1, 1, 1, much)
	# the blades
	var on: bool = _rules.spinning and _rules.held == "orbit_reapers"
	_out = move_toward(_out, 1.0 if on else 0.0, 1.0 / SPIN_UP)
	if _out > 0.0 and _ring == null:
		_ring = MeshInstance3D.new()
		_ring.mesh = Gear.reaper_ring(_paint)
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ring)
	elif _out <= 0.0 and _ring != null:
		_ring.queue_free()
		_ring = null
	if _ring != null:
		var r: float = _rules.value("orbit_reapers.radius_cm") / 100.0
		_ring.transform = Transform3D(Basis(Vector3.UP, -_rules.tick * TURN).scaled(Vector3.ONE * r * maxf(_out, 0.05)), _rules.pos + Vector3(0.0, float(_rules.data["orbit_reapers"]["height_m"]), 0.0))

## What is drawn of it now, for a picture's check: the pulse's length and how bright it is, the blades' width; 0 for what is not there.
func drawn() -> Dictionary:
	return {"beam_m": _long if _light != null else 0.0, "beam_alpha": _glow.albedo_color.a if _light != null else 0.0,
		"ring_m": (_rules.value("orbit_reapers.radius_cm") / 100.0) * _out if _ring != null else 0.0, "blades": 3 if _ring != null else 0}
