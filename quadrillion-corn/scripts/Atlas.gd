extends RefCounted
## The processed art atlases (assets/art/manifest.json) as something a view can
## draw from by sprite name. One instance, loaded once.

static var _inst: RefCounted = null

var manifest: Dictionary
var scale: float                     # draw scale: texels -> game px
var _tex: Dictionary = {}


static func get_instance() -> RefCounted:
	if _inst == null:
		_inst = load("res://scripts/Atlas.gd").new()
	return _inst


func _init() -> void:
	manifest = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/manifest.json"))
	scale = float(manifest["runtime"]["draw_scale"])
	for aname in manifest["atlases"]:
		_tex[aname] = load("res://" + manifest["atlases"][aname]["file"])
	# Step 20: the v02 pack sprites (robots, machines) live in their own atlas, built by tools/art/pack2.gd; merged here so the
	# character/corn/ground manifest (and its validated bytes) stays untouched.
	var p2: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/pack2.json"))
	if p2 is Dictionary:
		_tex["pack2"] = load("res://" + String(p2["atlas"]["file"]))
		for sname: String in p2["sprites"]:
			manifest["sprites"][sname] = p2["sprites"][sname]


func has(sname: String) -> bool:
	return manifest["sprites"].has(sname)


func texture(sname: String) -> Texture2D:
	return _tex[manifest["sprites"][sname]["atlas"]]


## Source rectangle of a sprite's cell in its atlas.
func src(sname: String) -> Rect2:
	var r: Array = manifest["sprites"][sname]["rect"]
	return Rect2(r[0], r[1], r[2], r[3])


## Where the cell is drawn so the sprite's anchor lands on `at` (game px).
func dst(sname: String, at: Vector2, flip: bool = false) -> Rect2:
	var sp: Dictionary = manifest["sprites"][sname]
	var r: Array = sp["rect"]
	var a: Array = sp["anchor"]
	if flip:
		# Godot draws a rect with a NEGATIVE width mirrored but keeps `position` as its LEFT edge, so the left edge of the
		# mirrored cell is anchor-mirrored: at.x + (anchor.x - width) * scale. (Step 19: this used `at.x + anchor.x * scale`, which
		# drew every mirrored sprite 128 texels = 64 game px to the right of the character's feet; found by the 10-frame visual test.)
		return Rect2(at + Vector2((float(a[0]) - float(r[2])) * scale, -float(a[1]) * scale), Vector2(-float(r[2]), float(r[3])) * scale)
	return Rect2(at - Vector2(float(a[0]), float(a[1])) * scale, Vector2(float(r[2]), float(r[3])) * scale)


func draw(canvas: CanvasItem, sname: String, at: Vector2, flip: bool = false, modulate: Color = Color.WHITE) -> void:
	var d: Rect2 = dst(sname, at, flip)
	var s: Rect2 = src(sname)
	canvas.draw_texture_rect_region(texture(sname), d, s, modulate)


## Step 19: the chest-pocket landmark. `chest_offset` is the sprite-only shift (game px) that puts this frame's pocket on the
## canonical pocket position, so the pocket does not move relative to the feet's root when the art frame changes. It is mirrored
## with the sprite. The physical root (collision, shadow, sort, camera) is never moved by it.
func chest_offset(sname: String, flip: bool) -> Vector2:
	var sp: Dictionary = manifest["sprites"].get(sname, {})
	if not sp.has("chest"):
		return Vector2.ZERO
	var c: Array = sp["chest"]
	var k: Array = manifest["runtime"]["chest_canonical"]
	var d: Vector2 = Vector2(float(k[0]) - float(c[0]), float(k[1]) - float(c[1])) * scale
	if flip:
		d.x = -d.x
	return d


## Where the registered pocket is drawn (game px, view space) for a sprite drawn at `at` with sprite-only offset `off`.
func chest_point(sname: String, at: Vector2, flip: bool, off: Vector2) -> Vector2:
	var sp: Dictionary = manifest["sprites"][sname]
	var a: Array = sp["anchor"]
	var c: Array = sp.get("chest", manifest["runtime"]["chest_canonical"])
	var rel: Vector2 = Vector2(float(c[0]) - float(a[0]), float(c[1]) - float(a[1])) * scale
	if flip:
		rel.x = -rel.x
	return at + rel + off


## Rectangle of the drawn cell in game px (for overlap tests).
func screen_rect(sname: String, at: Vector2) -> Rect2:
	var sp: Dictionary = manifest["sprites"][sname]
	var r: Array = sp["rect"]
	var a: Array = sp["anchor"]
	return Rect2(at - Vector2(float(a[0]), float(a[1])) * scale, Vector2(float(r[2]), float(r[3])) * scale)


## The rectangle of the drawn pixels (the content box measured at processing
## time). A flipped sprite is mirrored about its anchor: source x maps to
## at.x + (anchor.x - x) * scale.
func content_rect(sname: String, at: Vector2, flip: bool = false) -> Rect2:
	var sp: Dictionary = manifest["sprites"][sname]
	var r: Array = sp["rect"]
	var a: Array = sp["anchor"]
	var c: Array = sp["content"]
	var lx: float = float(c[0] - r[0])
	var ly: float = float(c[1] - r[1])
	var w: float = float(c[2])
	var h: float = float(c[3])
	var y: float = at.y + (ly - float(a[1])) * scale
	if flip:
		return Rect2(at.x + (float(a[0]) - lx - w) * scale, y, w * scale, h * scale)
	return Rect2(at.x + (lx - float(a[0])) * scale, y, w * scale, h * scale)
