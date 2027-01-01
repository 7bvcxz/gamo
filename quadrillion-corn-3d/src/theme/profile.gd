extends Resource
## What a theme is (#289): how everything of this one game looks, sounds and is laid out, and nothing of what it does. No rule reads it. The names it may
## use are those of data/theme_slots.json; what it leaves out it has from the default theme, whose own profile names all of them.
## The heavy things (its music, sounds, pictures and icons) are not in here but in a pack of their own (pack.gd), fetched when the theme is first asked for.

const FORMAT := 1
const DEFAULT := "res://themes/golden_harvest/profile.tres"
const SLOTS := "res://data/theme_slots.json"
# A list below is `:= PackedStringArray()` and never `: PackedStringArray = []`: with the second the engine's export writes it empty, whatever is in the file (#291).

@export var format := FORMAT
@export var id: StringName
@export var version := "0.1.0"
@export_enum("whole", "draft") var state := "draft"             # a draft has things that are still the default's, or not yet good: no player is offered it

@export_group("Colours")
@export var colours: Dictionary[StringName, String] = {}         # "gold.main" -> "ffd23f". The default has them all
@export var tones: Dictionary[StringName, Dictionary] = {}       # how the default's own colours change where nothing else is said: of a group of colours ("glass"), of a matter ("wood"), or "*"
@export var paints: Dictionary[StringName, String] = {}          # what the shapes are painted with, by name ("farm.red"): before the tone of their matter
@export var numbers: Dictionary[StringName, float] = {}          # how strong the sun is, how round a plate, how thick the air
@export_group("Shapes")
@export var models: GDScript = null                              # shapes of its own: a function for each it makes, named as the model ("house"); see src/theme/look.gd, model()
@export var matters: Dictionary[StringName, Dictionary] = {}     # what a matter's grain is, over data/looks.json
@export var style := PackedStringArray()                        # what the shaders do differently (src/view/style.gdshaderinc)
@export_group("Glass")
@export var plates: GDScript = null                              # what lies behind words and numbers, drawn by itself: plate(kind, fill, round, wide, line)
@export_group("Sound")
@export var feel: Dictionary[StringName, Dictionary] = {}        # what an event sounds like, over data/feel.json: its sounds, how loud and how high, never when
@export var peaks: Dictionary[StringName, float] = {}            # how loud each piece of music becomes at most
@export_group("Its pack")
@export var from_pack := PackedStringArray()                    # every slot that is in it: "music/title", "sounds/pop_1", "pictures/matter", "icons/corn" (tools/build_pack.py writes this line; the file itself is named in data/themes.json)

static func slots() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SLOTS))

## Everything that is wrong with it, "" for nothing: a name nobody asks for, a colour that is none, a number out of its bounds. What it does not say is not
## wrong, unless it says that it is whole.
func wrong(known: Dictionary = slots()) -> PackedStringArray:
	var out: PackedStringArray = []
	if format != FORMAT:
		return PackedStringArray(["it is of format %d, and this game knows %d" % [format, FORMAT]])
	if String(id) == "" or not String(id).is_valid_ascii_identifier():
		out.append("its id is no name: '%s'" % id)
	var names: Dictionary = known["colours"]
	for n: StringName in colours:
		if not names.has(String(n)):
			out.append("no colour is called " + n)
		elif not colours[n].is_valid_html_color():
			out.append("%s is no colour: %s" % [n, colours[n]])
	for n: StringName in paints:
		if not known["paints"].has(String(n)):
			out.append("nothing is painted with " + n)
		elif not paints[n].is_valid_html_color():
			out.append("%s is no colour: %s" % [n, paints[n]])
	var groups := {"*": true, "icon": true}     # (icon: every colour in the drawings on the buttons)
	for n: String in names:
		groups[n.get_slice(".", 0)] = true
	for n: String in known["matters"]:
		groups[n] = true
	for n: StringName in tones:
		if not groups.has(String(n)):
			out.append("no group or matter is called " + n)
		for part: String in tones[n]:
			if not known["tone"].has(part):
				out.append("a tone has no " + part)
			elif part == "tint":
				if not String(tones[n][part]).is_valid_html_color():
					out.append("the tint of %s is no colour" % n)
			elif not _within(tones[n][part], known["tone"][part]):
				out.append("%s of %s is out of bounds" % [part, n])
	for n: StringName in numbers:
		if not known["numbers"].has(String(n)):
			out.append("no number is called " + n)
		elif not _within(numbers[n], known["numbers"][String(n)]):
			out.append("%s is out of bounds: %s" % [n, numbers[n]])
	for n: StringName in matters:
		if not known["matters"].has(String(n)):
			out.append("no matter is called " + n)
	for n: String in style:
		if not known["style"].has(n):
			out.append("no shader knows the style " + n)
	for n: StringName in feel:
		if not known["events"].has(String(n)):
			out.append("nothing happens that is called " + n)
		for part: String in feel[n]:
			if part not in ["sounds", "sound", "loud", "high", "varies"]:
				out.append("%s: a theme does not say its %s" % [n, part])
			elif part == "loud" and not _within(feel[n][part], [0.0, 1.0]):
				out.append("%s is too loud" % n)
	for n: String in from_pack:
		var kind := n.get_slice("/", 0)
		if not known["files"].has(kind) or not known["files"][kind].has(n.get_slice("/", 1)):
			out.append("no slot is called " + n)
	if models != null:
		for m: String in made():
			if not known["models"].has(m):
				out.append("nothing is made by " + m)
	if state == "whole" and resource_path != DEFAULT:      # (all there is in the game itself is the usual one's)
		for n: String in missing(known):
			out.append("it calls itself whole and has no %s of its own" % n)
	return out

static func _within(v: Variant, bounds: Array) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and float(v) >= float(bounds[0]) and float(v) <= float(bounds[1])

## The shapes it makes itself. (A name that begins with _ is its own business.)
func made() -> PackedStringArray:
	var out: PackedStringArray = []
	if models != null:
		for m: Dictionary in models.get_script_method_list():
			if not String(m["name"]).begins_with("_") and not String(m["name"]) in out:
				out.append(m["name"])
	return out

## What a whole theme has to have of its own and this one still has from the default.
func missing(known: Dictionary = slots()) -> PackedStringArray:
	var out: PackedStringArray = []
	var own := made()
	for need: String in known["whole"]:
		var kind := need.get_slice("/", 0)
		var what := need.get_slice("/", 1)
		var has := false
		match kind:
			"model": has = what in own
			"colour": has = colours.has(StringName(what)) or tones.has(StringName(what.get_slice(".", 0)))
			"tone": has = tones.has(StringName(what)) or tones.has(&"*")
			"plates": has = plates != null
			_: has = need in from_pack
		if not has:
			out.append(need)
	return out
