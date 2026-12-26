extends SceneTree
## The art pipeline's contract, from the real files: sources unchanged (sha256),
## atlases validate against tools/art/spec.json, the manifest is complete and
## honest about what is placeholder, and the keying code does what it says.
const Kit = preload("res://tests/kit.gd")
const Gate = preload("res://tools/art/pack_gate.gd")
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
	# Step 19: a mirrored sprite is drawn mirrored ABOUT ITS ANCHOR. Godot keeps `position` as the left edge of a negative-width rect, so a
	# mirror that kept anchor.x as the left edge drew every mirrored sprite 64 game px to the right of the feet.
	var at_lib = load("res://scripts/Atlas.gd").new()
	for sn in ["char/idle_0", "char/walk_a_2", "corn/idle_a"]:
		var at := Vector2(100.0, 50.0)
		var sp0: Dictionary = manifest["sprites"][sn]
		var a0: Array = sp0["anchor"]
		var plain: Rect2 = at_lib.dst(sn, at, false)
		var mraw: Rect2 = at_lib.dst(sn, at, true)
		var mir := Rect2(mraw.position, Vector2(absf(mraw.size.x), mraw.size.y))      # Godot: position is the left edge, the negative width only mirrors
		k.near(mir.size.x, plain.size.x, 0.001, sn + ": mirrored cell has the same width")
		# the anchor column maps to at.x in both: mirrored left edge = at.x + (anchor.x - width) * s
		k.near(mir.position.x, at.x + (float(a0[0]) - plain.size.x / at_lib.scale) * at_lib.scale, 0.001, sn + ": the mirrored cell is mirrored about the anchor (left edge)")
		var cr: Rect2 = at_lib.content_rect(sn, at, true)
		k.ok(mir.grow(0.5).encloses(cr), sn + ": the mirrored content rect lies inside the mirrored cell (drawn where the occlusion test thinks it is)")
	# the chest landmarks exist for every frame the game draws, inside the cell
	for sn in ["char/idle_0", "char/idle_1", "char/idle_2", "char/idle_3", "char/walk_a_0", "char/walk_a_1", "char/walk_a_2", "char/walk_a_3"]:
		var ch: Array = manifest["sprites"][sn].get("chest", [])
		k.ok(ch.size() == 2 and float(ch[0]) > 40.0 and float(ch[0]) < 216.0 and float(ch[1]) > 100.0 and float(ch[1]) < 200.0, sn + ": has a chest-pocket landmark inside the cell")
		k.near(float(at_lib.chest_offset(sn, false).x) + (float(ch[0]) - 128.0) * at_lib.scale, (float(manifest["runtime"]["chest_canonical"][0]) - 128.0) * at_lib.scale, 0.001, sn + ": registered pocket = canonical pocket relative to the root")
		k.near(at_lib.chest_point(sn, Vector2.ZERO, true, at_lib.chest_offset(sn, true)).x, -at_lib.chest_point(sn, Vector2.ZERO, false, at_lib.chest_offset(sn, false)).x, 0.001, sn + ": mirroring puts the pocket on the other side of the root, same distance")
		k.near(at_lib.chest_point(sn, Vector2.ZERO, true, at_lib.chest_offset(sn, true)).y, at_lib.chest_point(sn, Vector2.ZERO, false, at_lib.chest_offset(sn, false)).y, 0.001, sn + ": mirroring does not change the pocket height")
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
	# the two Drive packs (tools/art/pack3.gd): provenance, bounds, anchors, and what a keyed sprite must be
	var p3: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/pack3.json"))
	var p3img := Image.load_from_file(ProjectSettings.globalize_path("res://" + String(p3["atlas"]["file"])))
	k.ok(p3img != null and p3img.get_width() == int(p3["atlas"]["size"][0]) and p3img.get_height() == int(p3["atlas"]["size"][1]), "pack3 atlas file matches its declared size")
	k.ok(p3img.get_width() <= 1024 and p3img.get_height() <= 1024, "one page of at most 1024 px")
	var imp3: String = FileAccess.get_file_as_string("res://assets/art/pack3.png.import")
	k.ok(imp3.contains("mipmaps/generate=true") and imp3.contains("compress/mode=0"), "pack3: mipmaps generated, lossless")
	var picked: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/art/pack3_spec.json"))
	k.eq((p3["sprites"] as Dictionary).size(), (picked["sprites"] as Array).size(), "the atlas holds what the selection lists")
	k.ok((picked["rejected"] as Array).size() >= 20 and (picked["rejected"] as Array).all(func(q: Dictionary) -> bool: return String(q["reason"]).length() > 10), "what was not taken is listed with its reason")
	var at: RefCounted = load("res://scripts/Atlas.gd").new()
	for sn: String in p3["sprites"]:
		var sp: Dictionary = p3["sprites"][sn]
		var r: Array = sp["rect"]
		var an: Array = sp["anchor"]
		k.ok(int(r[0]) >= 0 and int(r[1]) >= 0 and int(r[0]) + int(r[2]) <= p3img.get_width() and int(r[1]) + int(r[3]) <= p3img.get_height(), sn + ": cell inside the atlas")
		k.ok(float(an[0]) >= 0.0 and float(an[0]) <= float(r[2]) and float(an[1]) > 0.0 and float(an[1]) <= float(r[3]) + 1.0, sn + ": anchor inside the cell")
		k.ok(String(sp["source"]["sha256"]).length() == 64 and sp["source"].has("cell"), sn + ": source sheet hash and cell recorded")
		k.ok(at.has(sn), sn + ": served by the runtime Atlas")
		var im: Image = p3img.get_region(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
		var used: Rect2i = im.get_used_rect()
		k.ok(used.size.x > 10 and used.size.y > 10, sn + ": has content (%dx%d)" % [used.size.x, used.size.y])
		var laid: bool = sn in ["fence/rail", "gate/door"]            # laid edge to edge along the boundary: no margin wanted
		k.ok(laid or Gate.margin(im) >= Gate.MARGIN, sn + ": a transparent margin of %d px" % Gate.margin(im))
		if String(sp["source"]["sheet"]).contains("_v02_"):          # keyed here from opaque paper; v03 comes with the artist's own alpha
			k.ok(Gate.holes(im) <= 6, sn + ": nothing shows through its body (%d px)" % Gate.holes(im))
		k.ok(Gate.pale_edge(im) < 0.20, sn + ": no paper left on its edge (%.2f)" % Gate.pale_edge(im))
	# the gate itself: a solid body passes, the same body with a speckled patch does not
	var body := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	body.fill_rect(Rect2i(4, 4, 32, 32), Color(0.3, 0.25, 0.2))
	k.eq(Gate.holes(body), 0, "the hole gate passes a solid body")
	for q in 30:
		body.set_pixel(10 + q % 6 * 2, 10 + q / 6 * 2, Color(0, 0, 0, 0))
	k.ok(Gate.holes(body) >= 30, "and sees a key that ate into it (%d)" % Gate.holes(body))
	quit(k.finish())
