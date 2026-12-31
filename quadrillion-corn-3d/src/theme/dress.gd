extends RefCounted
## A theme that can be worn (#289): its profile, the default's for what it does not say, and the things out of its pack, all looked at before anybody wears it.
## `wrong` says why it cannot be: then nothing of it is shown, and what was worn before stays. Nothing in here is a rule's.

const Profile := preload("res://src/theme/profile.gd")

const PICTURES := {"matter": "res://assets/ground/matter.png", "grain": "res://assets/ground/grain.png", "yard": "res://assets/ground/yard.png", "ways": "res://assets/ground/ways.png", "clouds": "res://assets/ground/clouds.png"}

var id: StringName
var profile: Profile = null
var wrong: PackedStringArray = []
var files: Dictionary = {}                 # "music/title" -> what was made of the file
var colours: Dictionary = {}               # every name -> its colour
var numbers: Dictionary = {}
var paints: Dictionary = {}                # only its own
var made: Dictionary = {}                  # the shapes it makes itself
var restyles := false                      # whether a shape changes at all when it becomes a mesh
var _solid: Dictionary = {}                # name -> how far what lies there half clear is made solid
var _tones: Dictionary = {}                # group or matter -> [tint of the brightness 1, keep, light, contrast, lift, shine]
var _toned: Dictionary = {}                # what was worked out once
var _shaders: Dictionary = {}
static var _hex: RegEx = null
static var _lines: Dictionary = {}
var _feel: Dictionary = {}
var _matters: Dictionary = {}

## `things`: what came out of its pack. The default needs none.
static func of(what: Resource, things: Dictionary = {}) -> RefCounted:
	var d: RefCounted = new()
	d._make(what, things)
	return d

func _make(what: Resource, things: Dictionary) -> void:
	if not what is Profile:
		wrong.append("it is no profile of a theme")
		return
	profile = what
	id = profile.id
	files = things
	wrong.append_array(profile.wrong())
	for slot: String in profile.from_pack:
		if not files.has(slot) or files[slot] == null:
			wrong.append("%s is not in its pack" % slot)
	if not wrong.is_empty():
		return
	var base: Profile = profile if id == &"golden_harvest" else load(Profile.DEFAULT)
	for n: StringName in base.numbers:
		numbers[n] = profile.numbers.get(n, base.numbers[n])
	for n: StringName in profile.tones:
		var t: Dictionary = profile.tones[n]
		var tint := Color(String(t.get("tint", "ffffff")))
		var bright := maxf(0.02, tint.get_luminance())
		_tones[n] = [Vector3(tint.r, tint.g, tint.b) / bright, float(t.get("keep", 0.0 if t.has("tint") else 1.0)), float(t.get("light", 1.0)), float(t.get("contrast", 1.0)), float(t.get("lift", 0.0)), float(t.get("shine", 1.0))]
	for n: StringName in base.colours:
		var group := StringName(String(n).get_slice(".", 0))
		colours[n] = Color(profile.colours[n]) if profile.colours.has(n) else toned(group, Color(base.colours[n]))
		var much := float(numbers.get(StringName("solid." + group), 0.0))
		if much > 0.0:
			_solid[n] = much
	for n: StringName in profile.paints:
		paints[n] = Color(profile.paints[n])
	for m: String in profile.made():
		made[StringName(m)] = true
	restyles = not _tones.is_empty() or number(&"shape.wobble") > 0.0 or number(&"shape.flat") > 0.0

func number(n: StringName) -> float:
	return numbers[n]

func colour(n: StringName, alpha: float) -> Color:
	var c: Color = colours[n]
	if alpha < 1.0:
		c.a *= lerpf(alpha, 1.0, _solid[n]) if alpha > 0.0 and _solid.has(n) else alpha
	return c

## A colour of the default's as this theme has it, by what is made of it. Its alpha stays: with a shape it says how dull a thing is, with a plant what it is of.
func toned(group: StringName, c: Color) -> Color:
	var t: Array = _tones.get(group, _tones.get(&"*", []))
	if t.is_empty():
		return c
	var v := Vector3(c.r, c.g, c.b)
	v = v * float(t[1]) + (t[0] as Vector3) * (c.get_luminance() * (1.0 - float(t[1])))
	v = ((v - Vector3.ONE * 0.5) * float(t[3]) + Vector3.ONE * (0.5 + float(t[4]))) * float(t[2])
	return Color(clampf(v.x, 0.0, 1.0), clampf(v.y, 0.0, 1.0), clampf(v.z, 0.0, 1.0), c.a)

## All corners of a shape as this theme has them: their colours by what each is of, and where it is cut by hand or broken, their places and what they face.
## `keeps_alpha`: the alpha is not how dull it is (a plant's says what it is of). `loose`: every three corners are a triangle of their own.
func restyle(at: PackedVector3Array, normal: PackedVector3Array, colour_of: PackedColorArray, which: PackedVector2Array, names: Array, keeps_alpha := false, loose := true) -> Array:
	if not _tones.is_empty():
		for i in colour_of.size():
			var key := (int(which[i].x) << 33) | (colour_of[i].to_rgba32() << 1) | (1 if keeps_alpha else 0)
			var is_now: Variant = _toned.get(key)
			if is_now == null:
				var matter := StringName(names[int(which[i].x)])
				var c := toned(matter, colour_of[i])
				if not keeps_alpha:
					c.a = 1.0 - clampf((1.0 - c.a) * float(_tones.get(matter, _tones.get(&"*", [0, 0, 0, 0, 0, 1.0]))[5]), 0.0, 1.0)
				_toned[key] = c
				is_now = c
			colour_of[i] = is_now
	var wobble := number(&"shape.wobble")
	if wobble > 0.0:                           # by the place alone: corners that lay together still do
		for i in at.size():
			var p := at[i]
			at[i] = p + Vector3(sin(p.y * 9.1 + p.z * 5.3), 0.6 * sin(p.x * 7.7 + p.z * 6.1), sin(p.x * 8.3 + p.y * 6.7)) * wobble
	var flat := number(&"shape.flat")
	if flat > 0.0 and loose:
		for i in range(0, at.size() - 2, 3):
			var n := (at[i + 2] - at[i]).cross(at[i + 1] - at[i]).normalized()
			for k in 3:
				normal[i + k] = normal[i + k].lerp(n, flat).normalized()
	return [at, normal, colour_of]

## A shader of src/view, with what this theme does differently in it.
func shader(name: String) -> Shader:
	if not _shaders.has(name):
		var plain: Shader = load("res://src/view/%s.gdshader" % name)
		var words: Array = Array(profile.style) + ([] if _tones.is_empty() else ["TONED"])
		if not words.is_empty():
			var own := Shader.new()
			var at := plain.code.find("\n") + 1      # (after the first line, which says what kind of shader it is)
			own.code = plain.code.insert(at, "".join(words.map(func(s: String) -> String: return "#define %s\n" % s)))
			plain = own
		_shaders[name] = plain
	return _shaders[name]

## What is done to a colour of this group, for a shader that has to do it itself: the tint, and how much of its own colour stays, how light, the contrast, how
## much is added.
func tone(group: StringName) -> Array:
	var t: Array = _tones.get(group, _tones.get(&"*", []))
	return [Vector3.ONE, Vector4(1, 1, 1, 0)] if t.is_empty() else [t[0], Vector4(t[1], t[2], t[3], t[4])]

func picture(name: String) -> Texture:
	return files.get("pictures/" + name, load(PICTURES[name]) if not files.has("pictures/" + name) else null)

func icon(name: String) -> Texture2D:
	var slot := "icons/" + name
	if not files.has(slot):
		var own: Texture2D = _icon_toned(name) if _tones.has(&"icon") or _tones.has(&"*") else null
		files[slot] = own if own != null else load("res://assets/icons/%s.svg" % name)
	return files[slot]

## The usual drawing in this theme's colours: each colour that is written in it is toned, and it is drawn from that. (An export keeps the finished picture
## alone, so the lines are in a file of their own: tools/build_pack.py --icons.)
func _icon_toned(name: String) -> Texture2D:
	if _hex == null:
		_hex = RegEx.create_from_string("#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})\\b")
	if _lines.is_empty():
		_lines = JSON.parse_string(FileAccess.get_file_as_string("res://data/icon_lines.json"))
	var text := String(_lines[name])
	var out := ""
	var at := 0
	for m in _hex.search_all(text):
		out += text.substr(at, m.get_start() - at) + "#" + toned(&"icon", Color(m.get_string())).to_html(false)
		at = m.get_end()
	var i := Image.new()
	if i.load_svg_from_string(out + text.substr(at)) != OK:
		return null
	i.generate_mipmaps()
	return ImageTexture.create_from_image(i)

func sound(name: String) -> AudioStream:
	return files["sounds/" + name] if files.has("sounds/" + name) else load("res://assets/sounds/%s.wav" % name)

func music(name: String) -> AudioStream:
	return files["music/" + name] if files.has("music/" + name) else load("res://assets/music/%s.ogg" % name)

func peak(piece: String) -> float:
	var usual: Profile = load(Profile.DEFAULT)
	return float(profile.peaks.get(StringName(piece), usual.peaks[StringName(piece)]) if files.has("music/" + piece) else usual.peaks[StringName(piece)])

func font() -> Font:
	return files.get("fonts/text", ThemeDB.fallback_font)

## data/feel.json as this theme has it: other sounds for what happens. When it happens, how a phone answers it and what is the most of anything stay as they are.
func feel(table: Dictionary) -> Dictionary:
	if profile.feel.is_empty():
		return table
	if _feel.is_empty():
		_feel = table.duplicate(true)
		for n: StringName in profile.feel:
			for part: String in ["events", "ways", "tools"]:
				if _feel[part].has(String(n)):
					(_feel[part][String(n)] as Dictionary).merge(profile.feel[n], true)
	return _feel

## data/looks.json's matters as this theme has them.
func matters(table: Dictionary) -> Dictionary:
	if profile.matters.is_empty():
		return table
	if _matters.is_empty():
		_matters = table.duplicate(true)
		for n: StringName in profile.matters:
			(_matters[String(n)] as Dictionary).merge(profile.matters[n], true)
	return _matters
