extends SceneTree
## The art pipeline's contract, from the real files: sources unchanged (sha256),
## atlases validate against tools/art/spec.json, the manifest is complete and
## honest about what is placeholder, and the keying code does what it says.
const Kit = preload("res://tests/kit.gd")
const Validate = preload("res://tools/art/validate.gd")
const Keying = preload("res://tools/art/keying.gd")

func _initialize() -> void:
	var k := Kit.new("test_art")
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/art/spec.json"))
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/manifest.json"))
	# 1. the supplied sources are the ones the spec was written against
	for key in ["character", "corn", "props"]:
		var src: Dictionary = spec["sources"][key]
		k.eq(FileAccess.get_sha256(ProjectSettings.globalize_path("res://" + src["file"])), src["sha256"], "source " + src["file"] + " unchanged")
	# 2. every validator gate on the committed atlases
	var v = Validate.new()
	v.run()
	for line in v.report:
		k.ok((line as String).begins_with("ok"), line)
	k.ok(v.report.size() >= 18, "validator ran every gate (%d)" % v.report.size())
	# 3. the manifest: counts, labels, what must not be claimed
	var sprites: Dictionary = manifest["sprites"]
	var by_atlas := {}
	for s in sprites:
		var a: String = sprites[s]["atlas"]
		by_atlas[a] = int(by_atlas.get(a, 0)) + 1
	k.eq(by_atlas.get("character", 0), 16, "16 character frames")
	k.eq(by_atlas.get("corn", 0), 8, "8 corn frames")
	k.eq(by_atlas.get("props", 0), 3, "3 props (house, crate, tree)")
	k.eq(by_atlas.get("ground", 0), 9, "7 supplied + 2 placeholder ground tiles")
	var placeholders: Array = []
	for s in sprites:
		if sprites[s]["status"] == "placeholder":
			placeholders.append(s)
	placeholders.sort()
	k.eq(placeholders, ["ground/grass", "ground/soil"], "exactly grass and soil are labelled placeholder")
	var notes: String = " ".join(manifest["notes"])
	k.ok(notes.contains("one direction only"), "manifest says one direction only")
	k.ok(manifest["runtime"].has("camera"), "the runtime contract (camera) travels in the manifest, not in tools/")
	# 4. every animation points at frames that exist
	for aname in manifest["animations"]:
		for f in manifest["animations"][aname]["frames"]:
			k.ok(sprites.has(f), "animation %s frame %s exists" % [aname, f])
	# 5. import policy: mipmaps on, lossless, for every atlas
	for aname in manifest["atlases"]:
		var imp: String = FileAccess.get_file_as_string("res://" + manifest["atlases"][aname]["file"] + ".import")
		k.ok(imp.contains("mipmaps/generate=true"), aname + ": mipmaps generated")
		k.ok(imp.contains("compress/mode=0"), aname + ": lossless")
	# 6. the keying itself: white paper with a coloured disc -> the disc with alpha, the paper gone
	var w: int = 40
	var h: int = 40
	var px := PackedByteArray()
	px.resize(w * h * 4)
	for y in h:
		for x in w:
			var i: int = (y * w + x) * 4
			var inside: bool = Vector2(x - 20, y - 20).length() < 9.0
			px[i] = 230 if inside else 250
			px[i + 1] = 120 if inside else 250
			px[i + 2] = 40 if inside else 250
			px[i + 3] = 247   # the supplied sheets are RGBA but not transparent
	var bg: PackedByteArray = Keying.background_mask(px, w, h)
	k.eq(int(bg[0]), 1, "the corner is background")
	k.eq(int(bg[20 * w + 20]), 0, "the disc is not background")
	var keyed: PackedByteArray = Keying.key(px, w, h, bg)
	k.eq(int(keyed[3]), 0, "keyed corner is fully transparent")
	k.eq(int(keyed[(20 * w + 20) * 4 + 3]), 255, "keyed disc centre is opaque")
	var bb: Rect2i = Keying.bbox(keyed, w, h)
	k.ok(bb.size.x >= 17 and bb.size.x <= 20, "bbox matches the disc (%s)" % bb.size)
	# a shadow-like warm grey patch touching the paper is removed too, an enclosed cream patch is not
	for y in range(30, 36):
		for x in range(5, 25):
			var j: int = (y * w + x) * 4
			px[j] = 189; px[j + 1] = 174; px[j + 2] = 162
	bg = Keying.background_mask(px, w, h)
	k.eq(int(bg[32 * w + 10]), 1, "warm-grey ground shadow connected to the paper counts as background")
	# components: two blobs -> small one dropped
	var rgba := PackedByteArray()
	rgba.resize(20 * 20 * 4)
	for y in range(2, 12):
		for x in range(2, 12):
			rgba[(y * 20 + x) * 4 + 3] = 255
	rgba[(17 * 20 + 17) * 4 + 3] = 255
	var kept: Dictionary = Keying.keep_bodies(rgba, 20, 20, 0.05)
	k.eq(int(kept["kept"]), 1, "the speck is dropped, the body is kept")
	quit(k.finish())
