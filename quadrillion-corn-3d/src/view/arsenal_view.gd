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
var _flash: MeshInstance3D = null          # (#298) the scythe's sweep or the spark's branches: one piece, as the pulse is, gone when it is over
var _flash_glow: StandardMaterial3D = null
var _flash_seq := -1
var _flash_of := ""
var _branches := 0
var _wheel: MeshInstance3D = null          # the returning disc while the rules have it out
var calm := false
const FLASH_TICKS := {"swept": 16, "spark": 14, "petals": 18, "quake": 40}
var _drum: MeshInstance3D = null           # (#299) the roller's drum on the ground before the feet, while it turns
var _rolled := 0.0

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
	_show_more()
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

## Whether the theme that is worn has no colours: then what is drawn here has none either.
func _colourless() -> bool:
	var g := Look.c(&"gold.main")
	return absf(g.r - g.g) < 0.02 and absf(g.g - g.b) < 0.02

func _lit() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	return m

## The scythe's sweep (#298): the band the rules swept, lying a hand over the ground before the player, brightest along its outer edge: a young moon.
## The spark's branches: a crooked bright line from the tool to the first plant and from each plant to the next, in the rules' own order; the same
## spark is crooked in the same way each time (no chance in it), and it does not flicker.
func _make_flash(kind: String, n: Dictionary) -> void:
	var gold := Look.c(&"gold.main")
	var pale := gold.lerp(Look.c(&"text.main"), 0.7)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: Color, colour_far: Color) -> void:
		var all := [[a, colour], [b, colour], [c, colour_far], [a, colour], [c, colour_far], [d, colour_far]]
		for v: Array in all:
			st.set_color(v[1])
			st.add_vertex(v[0])
	_branches = 0
	if kind == "petals":                               # (#299) a petal along each lane, in its own colour, pointed at both ends: they are where the rules' lanes are
		var mid: Vector2 = _rules.place()
		var far := float(n["reach"]) / 100.0
		var lanes := int(n["lanes"])
		var half := deg_to_rad(float(n["spread"])) * 0.5
		for k in lanes:
			var a := float(n["yaw"]) + (lerpf(-half, half, k / float(lanes - 1)) if lanes > 1 else 0.0)
			var dir := Vector2(-sin(a), -cos(a))
			var side := Vector2(-dir.y, dir.x) * 0.30
			var c: Color = Gear.PETALS[k % Gear.PETALS.size()] if not _colourless() else pale
			var was := Vector3.ZERO
			var was_w := 0.0
			for i in 7:
				var t := i / 6.0
				var p := mid + dir * lerpf(0.6, far, t)
				var now := Vector3(p.x, _rules.ground(p) + 0.9 + 0.25 * sin(PI * t), p.y)
				var w := sin(PI * t)
				if i > 0:
					var s0 := Vector3(side.x, 0, side.y) * was_w
					var s1 := Vector3(side.x, 0, side.y) * w
					quad.call(was - s0, was + s0, now + s1, now - s1, Color(c, 0.85), Color(c, 0.85))
				was = now
				was_w = w
			_branches += 1
	elif kind == "quake":                              # a flat ring a metre wide, lying on the ground: show_tick makes it as wide as the rules' wave is
		for i in 40:
			var a0 := TAU * i / 40.0
			var a1 := TAU * (i + 1) / 40.0
			var o0 := Vector3(cos(a0), 0, sin(a0))
			var o1 := Vector3(cos(a1), 0, sin(a1))
			quad.call(o0, o1, o1 * 0.78, o0 * 0.78, Color(pale, 0.9), Color(gold, 0.0))
			quad.call(o0, o1, o1 * 1.06, o0 * 1.06, Color(pale, 0.9), Color(gold, 0.0))
	elif kind == "swept":
		var near: float = _rules.value("crescent_scythe.inner_cm") / 100.0
		var far: float = _rules.value("crescent_scythe.reach_cm") / 100.0
		var half: float = deg_to_rad(_rules.value("crescent_scythe.arc_deg")) * 0.5
		var yaw := float(n["yaw"])
		var mid: Vector2 = _rules.place()
		var parts := 14
		var at := func(r: float, a: float) -> Vector3:
			var p := mid + Vector2(-sin(yaw + a), -cos(yaw + a)) * r
			return Vector3(p.x, _rules.ground(p) + 0.95, p.y)
		for i in parts:
			var a0 := lerpf(-half, half, float(i) / parts)
			var a1 := lerpf(-half, half, float(i + 1) / parts)
			var thin0 := sin(PI * float(i) / parts)                 # a crescent: thin at its two horns
			var thin1 := sin(PI * float(i + 1) / parts)
			var in0 := lerpf(far, maxf(near, far * 0.45), thin0)
			var in1 := lerpf(far, maxf(near, far * 0.45), thin1)
			quad.call(at.call(far, a0), at.call(far, a1), at.call(in1, a1), at.call(in0, a0), Color(pale, 0.85), Color(gold, 0.0))
	else:
		var plants: Array = n["plants"]
		var was: Vector3 = _rules.pos + Vector3(0, float(_rules.data["player"]["eye_m"]) - 0.25, 0) + Vector3(-sin(_rules.yaw), 0, -cos(_rules.yaw)) * 0.7
		for k in plants.size():
			var id := int(plants[k])
			var c: Vector2 = _rules.field.centre(id)
			var now := Vector3(c.x, _rules.base_of(id) + 1.1, c.y)
			var along := now - was
			var side := along.cross(Vector3.UP).normalized()
			var bits := 4
			var before := was
			for b in range(1, bits + 1):
				var t := float(b) / bits
				var off := 0.0 if b == bits else (float((id * 7 + b * 13 + k * 5) % 9) / 4.0 - 1.0) * 0.16
				var p := was + along * t + side * off + Vector3(0, off * 0.5, 0)
				for w: Vector3 in [Vector3(0, 0.045, 0), side * 0.045]:
					quad.call(before - w, before + w, p + w, p - w, Color(pale, 0.95), Color(pale, 0.95))
				quad.call(before - Vector3(0, 0.12, 0), before + Vector3(0, 0.12, 0), p + Vector3(0, 0.12, 0), p - Vector3(0, 0.12, 0), Color(gold, 0.35), Color(gold, 0.35))
				before = p
			was = now
			_branches += 1
	_flash_glow = _lit()
	if kind == "petals" and not _colourless():
		_flash_glow.blend_mode = BaseMaterial3D.BLEND_MODE_MIX      # petals have colours of their own: added to the sky they were all white
	_flash_glow.no_depth_test = true                   # seen through the corn it goes through, as the lance's light is
	_flash = MeshInstance3D.new()
	_flash.mesh = st.commit()
	_flash.material_override = _flash_glow
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flash)
	_flash_of = kind

func _show_more() -> void:
	var newest: Dictionary = {}
	var kind := ""
	for k: String in FLASH_TICKS:
		var n: Dictionary = Told.last(_rules, k)
		if not n.is_empty() and (newest.is_empty() or int(n["seq"]) > int(newest["seq"])):
			newest = n
			kind = k
	var age: int = _rules.tick - int(newest["tick"]) if not newest.is_empty() else 999
	var much: float = 0.0 if kind == "" or age < 0 or age >= int(FLASH_TICKS[kind]) else pow(1.0 - float(age) / int(FLASH_TICKS[kind]), 1.4)
	if kind == "quake" and _rules.wave.is_empty() and age > 6:
		much = minf(much, 0.25)                        # the wave is out: its ring fades where it ended
	if _flash != null and (much <= 0.0 or int(newest["seq"]) != _flash_seq):
		_flash.queue_free()
		_flash = null
	if much > 0.0:
		if _flash == null:
			_make_flash(kind, newest)
			_flash_seq = int(newest["seq"])
		_flash_glow.albedo_color = Color(1, 1, 1, much)
		if kind == "quake":                            # the ring is where the wave is, on the ground the wave began on
			var wide: float = maxf(0.05, _rules.wave_at(age))
			_flash.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(wide, 1.0, wide)), Vector3(float(newest["x"]), _rules.ground(Vector2(float(newest["x"]), float(newest["z"]))) + 0.12, float(newest["z"])))
			_flash_glow.albedo_color = Color(1, 1, 1, clampf(1.6 - age / 26.0, 0.0, 1.0))
	var rolls: bool = _rules.spinning and _rules.held == "harvest_roller"
	if rolls and _drum == null:
		_drum = MeshInstance3D.new()
		_drum.mesh = Gear.drum(_paint)
		_drum.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_drum)
	elif not rolls and _drum != null:
		_drum.queue_free()
		_drum = null
	if _drum != null:
		var dir := Vector2(-sin(_rules.yaw), -cos(_rules.yaw))
		var at: Vector2 = _rules.place() + dir * (_rules.value("harvest_roller.far_cm") / 100.0 - 0.5)      # at the far end of what it cuts (the lane is from the feet to the drum: corn that stands before the feet stops a walker): far enough ahead to be seen without looking down
		_rolled += 0.12 + 0.05 * Vector2(_rules.going.x, _rules.going.y).length() if _rules.get("going") is Vector2 else 0.12
		var wide: float = _rules.value("harvest_roller.width_cm") / 100.0
		_drum.transform = Transform3D(Basis(Vector3.UP, _rules.yaw) * Basis(Vector3.RIGHT, -_rolled) * Basis.IDENTITY.scaled(Vector3(wide, 1.6, 1.6)), Vector3(at.x, _rules.ground(at) + 0.40, at.y))
	var out: bool = not _rules.flung.is_empty()
	if out and _wheel == null:
		_wheel = MeshInstance3D.new()
		_wheel.mesh = Gear.disc(_paint)
		_wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shine := _lit()                            # and it is seen through the corn it flies in, faintly: where it is, is what the player has to know
		shine.no_depth_test = true
		shine.vertex_color_use_as_albedo = false
		shine.albedo_color = Color(Look.c(&"gold.main"), 0.45)
		_wheel.material_overlay = shine
		add_child(_wheel)
	elif not out and _wheel != null:
		_wheel.queue_free()
		_wheel = null
	if _wheel != null:
		var p: Vector2 = _rules.disc_at()
		_wheel.visible = p.distance_to(_rules.place()) > 1.3      # right before the eye it was a bright plate over the lower half of the picture (the QA of #298): it is seen once it has left the hand
		_wheel.transform = Transform3D(Basis(Vector3.UP, -_rules.tick * 0.55) * Basis(Vector3.RIGHT, 0.10), Vector3(p.x, _rules._disc_high(p), p.y))

## What is drawn of it now, for a picture's check: the pulse's length and how bright it is, the blades' width; 0 for what is not there.
func drawn() -> Dictionary:
	return {"beam_m": _long if _light != null else 0.0, "beam_alpha": _glow.albedo_color.a if _light != null else 0.0,
		"ring_m": (_rules.value("orbit_reapers.radius_cm") / 100.0) * _out if _ring != null else 0.0, "blades": 3 if _ring != null else 0,
		"flash": _flash_of if _flash != null else "", "flash_alpha": _flash_glow.albedo_color.a if _flash != null else 0.0, "branches": _branches if _flash != null and _flash_of == "spark" else 0,
		"drum": _drum != null, "drum_at": _drum.position if _drum != null else Vector3.ZERO, "ring_wide": _flash.transform.basis.x.length() if _flash != null and _flash_of == "quake" else 0.0,
		"disc": _wheel != null, "disc_at": _wheel.position if _wheel != null else Vector3.ZERO}
