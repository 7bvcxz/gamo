extends RefCounted
## The heavy things of a theme (#289): its music, sounds, pictures and icons, in one file that is fetched when the theme is first asked for and not before.
## tools/build_pack.py makes it: the four letters QCT1, how long the list is, the list (JSON), and the things one after the other. A list and no zip, since
## the engine opens a zip only from a disk, and on a page that would be the player's own storage. There is no code in it and nothing in it is run.
## Everything is looked at before any of it is used: where it is, how large it is unpacked, and that it is what was packed (SHA-256).

const LETTERS := "QCT1"
const FORMAT := 1
const MOST := 8 * 1024 * 1024               # bytes of a pack, and
const MOST_OPEN := 40 * 1024 * 1024         # of all in it when it is unpacked
const KINDS := {"music": ["ogg"], "sounds": ["wav"], "pictures": ["png", "webp"], "icons": ["svg", "png"], "fonts": ["ttf"]}
const LARGEST := 4096                       # points of a picture's side: phones have no larger ones
const LAYERS := 8                          # that lie one under the other in the picture of the matters

var id := ""
var version := ""
var files: Array = []                      # {slot, kind, at, bytes, open, squeezed, sha256}
var wrong := ""                            # why nothing of it is used
var _all: PackedByteArray = []

## `is_to_be`: what the catalogue says of it: its id, version and sha256.
static func of(bytes: PackedByteArray, is_to_be: Dictionary) -> RefCounted:
	var p: RefCounted = new()
	p.wrong = p._read(bytes, is_to_be)
	return p

func _read(bytes: PackedByteArray, is_to_be: Dictionary) -> String:
	if bytes.size() < 12 or bytes.slice(0, 4).get_string_from_ascii() != LETTERS:
		return "this is no pack of a theme"
	if bytes.size() > MOST:
		return "it is larger than a pack may be"
	if is_to_be.has("sha256") and hash_of(bytes) != String(is_to_be["sha256"]):
		return "it is not the pack this game was made with"
	var long := bytes.decode_u32(4)
	if long <= 0 or 8 + long > bytes.size():
		return "its list is cut off"
	var json := JSON.new()
	if json.parse(bytes.slice(8, 8 + long).get_string_from_utf8()) != OK or not json.data is Dictionary:
		return "its list cannot be read"
	var list: Dictionary = json.data
	if int(list.get("format", 0)) != FORMAT:
		return "it is of format %s, and this game knows %d" % [list.get("format"), FORMAT]
	id = String(list.get("id", ""))
	version = String(list.get("version", ""))
	if id != String(is_to_be.get("id", id)) or version != String(is_to_be.get("version", version)):
		return "it is the pack of %s %s" % [id, version]
	if not list.get("files") is Array:
		return "its list has no things"
	var open := 0
	for f: Variant in list["files"]:
		if not f is Dictionary or not (f as Dictionary).has_all(["slot", "kind", "at", "bytes", "open", "squeezed", "sha256"]):
			return "a line of its list says too little"
		if not ["at", "bytes", "open"].all(func(n: String) -> bool: return f[n] is float or f[n] is int) or not ["slot", "kind", "sha256"].all(func(n: String) -> bool: return f[n] is String) or not f["squeezed"] is bool:
			return "a line of its list is not of numbers and names"
		var group := String(f["slot"]).get_slice("/", 0)
		if not KINDS.has(group) or not String(f["kind"]) in KINDS[group]:
			return "%s cannot be of kind %s" % [f["slot"], f["kind"]]
		var from := 8 + long + int(f["at"])
		if int(f["at"]) < 0 or int(f["bytes"]) <= 0 or from + int(f["bytes"]) > bytes.size():
			return "%s is cut off" % f["slot"]
		open += int(f["open"])
		files.append({"slot": String(f["slot"]), "kind": String(f["kind"]), "at": from, "bytes": int(f["bytes"]), "open": int(f["open"]), "squeezed": bool(f["squeezed"]), "sha256": String(f["sha256"])})
	if open > MOST_OPEN:
		return "unpacked it is larger than a theme may be"
	_all = bytes
	return ""

static func hash_of(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()

## One of its things, ready to be used; null, and `wrong` says why, when it is not what was packed.
func thing(f: Dictionary) -> Resource:
	var bytes := _all.slice(f["at"], int(f["at"]) + int(f["bytes"]))
	if hash_of(bytes) != f["sha256"]:
		wrong = "%s is damaged" % f["slot"]
		return null
	if f["squeezed"]:
		bytes = bytes.decompress(f["open"], FileAccess.COMPRESSION_DEFLATE)
	var made: Resource = _made(f, bytes) if bytes.size() == int(f["open"]) else null
	if made == null:
		wrong = "%s cannot be opened" % f["slot"]
	return made

static func _made(f: Dictionary, bytes: PackedByteArray) -> Resource:
	match String(f["kind"]):
		"ogg":
			return AudioStreamOggVorbis.load_from_buffer(bytes)
		"wav":
			if bytes.size() < 48 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.decode_u32(4) + 8 > bytes.size() + 1:
				return null                    # no sound, or only the first part of one: the engine would play what there is
			var sound := AudioStreamWAV.load_from_buffer(bytes)
			if sound == null or sound.get_length() <= 0.0:
				return null
			var usual := "res://assets/sounds/%s.wav" % String(f["slot"]).get_file()
			var as_ever: AudioStreamWAV = load(usual) if ResourceLoader.exists(usual) else null
			if as_ever != null and as_ever.loop_mode != AudioStreamWAV.LOOP_DISABLED:      # a file does not say that it goes round (the usual one's import does, #291): the wind blew once
				sound.loop_mode = as_ever.loop_mode
				sound.loop_begin = 0
				sound.loop_end = roundi(sound.get_length() * sound.mix_rate)
			return sound
		"ttf":
			if bytes.size() < 1000 or not bytes.slice(0, 4).hex_encode() in ["00010000", "74727565", "4f54544f"]:
				return null                    # nothing that begins as a font does
			var font := FontFile.new()
			font.data = bytes
			font.fallbacks = [ThemeDB.fallback_font]      # what it has no letter for (the Korean ones)
			return font
	var i := Image.new()
	var how: Error = {"png": i.load_png_from_buffer, "webp": i.load_webp_from_buffer, "svg": i.load_svg_from_buffer}[f["kind"]].call(bytes)
	if how != OK or i.is_empty() or i.get_width() > LARGEST or i.get_height() > LARGEST * (LAYERS if f["slot"] == "pictures/matter" else 1):
		return null
	if f["slot"] == "pictures/matter":
		var high := i.get_height() / LAYERS
		var layers: Array[Image] = []
		for n in LAYERS:
			var one := i.get_region(Rect2i(0, n * high, i.get_width(), high))
			one.generate_mipmaps()
			layers.append(one)
		var all := Texture2DArray.new()
		return all if all.create_from_images(layers) == OK else null
	i.generate_mipmaps()
	return ImageTexture.create_from_image(i)

## All that is in it is made: the file itself is not needed any more.
func close() -> void:
	_all = []
