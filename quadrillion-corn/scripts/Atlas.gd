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
	# The sprites of the two Drive packs (tools, gate, fence, depot, machines, robots, scenery) live in their own atlas, built by
	# tools/art/pack3.gd; merged here so the character/corn/ground manifest (and its validated bytes) stays untouched.
	var p3: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/pack3.json"))
	_tex["pack3"] = load("res://" + String(p3["atlas"]["file"]))
	for sname: String in p3["sprites"]:
		manifest["sprites"][sname] = p3["sprites"][sname]


func has(sname: String) -> bool:
	return manifest["sprites"].has(sname)


func texture(sname: String) -> Texture2D:
	return _tex[manifest["sprites"][sname]["atlas"]]


## Game px per texel of one sprite: the project's scale, times "mag" for art stored smaller than it is drawn.
func scale_of(sname: String) -> float:
	return scale * float(manifest["sprites"][sname].get("mag", 1.0))


## Source rectangle of a sprite's cell in its atlas.
func src(sname: String) -> Rect2:
	var r: Array = manifest["sprites"][sname]["rect"]
	return Rect2(r[0], r[1], r[2], r[3])


## Where the cell is drawn so the sprite's anchor lands on `at` (game px).
func dst(sname: String, at: Vector2, flip: bool = false) -> Rect2:
	var k: float = scale_of(sname)
	var sp: Dictionary = manifest["sprites"][sname]
	var r: Array = sp["rect"]
	var a: Array = sp["anchor"]
	if flip:
		# Godot draws a rect with a NEGATIVE width mirrored but keeps `position` as its LEFT edge, so the left edge of the
		# mirrored cell is anchor-mirrored: at.x + (anchor.x - width) * k. (Step 19: this used `at.x + anchor.x * k`, which
		# drew every mirrored sprite 128 texels = 64 game px to the right of the character's feet; found by the 10-frame visual test.)
		return Rect2(at + Vector2((float(a[0]) - float(r[2])) * k, -float(a[1]) * k), Vector2(-float(r[2]), float(r[3])) * k)
	return Rect2(at - Vector2(float(a[0]), float(a[1])) * k, Vector2(float(r[2]), float(r[3])) * k)


func draw(canvas: CanvasItem, sname: String, at: Vector2, flip: bool = false, modulate: Color = Color.WHITE) -> void:
	var d: Rect2 = dst(sname, at, flip)
	var s: Rect2 = src(sname)
	canvas.draw_texture_rect_region(texture(sname), d, s, modulate)


## The placement of a sprite that has a direction of its own (a tool: "anchor" is its grip, "to" its head or muzzle, both measured on the
## art) so that the grip is at `at` and it points along `dir`. Art that looks the other way is mirrored, never drawn upside down.
func along(sname: String, at: Vector2, dir: Vector2, size: float = 1.0) -> Transform2D:
	var sp: Dictionary = manifest["sprites"][sname]
	var a := Vector2(float(sp["anchor"][0]), float(sp["anchor"][1]))
	var v: Vector2 = Vector2(float(sp["to"][0]), float(sp["to"][1])) - a
	var mirror: bool = (v.x < 0.0) != (dir.x < 0.0)
	var k: float = scale * size
	var ang: float = dir.angle() - (Vector2(-v.x, v.y) if mirror else v).angle()
	var x: Vector2 = Vector2.from_angle(ang) * k
	var xf := Transform2D(-x if mirror else x, Vector2.from_angle(ang + PI / 2.0) * k, at)
	xf.origin = at - xf.basis_xform(a)
	return xf


## The same for a thing that stands on the ground (a cannon): upright, only mirrored to look left or right.
func standing(sname: String, at: Vector2, dir: Vector2, size: float = 1.0) -> Transform2D:
	var sp: Dictionary = manifest["sprites"][sname]
	var a := Vector2(float(sp["anchor"][0]), float(sp["anchor"][1]))
	var mirror: bool = (float(sp["to"][0]) < a.x) != (dir.x < 0.0)
	var k: float = scale * size
	var xf := Transform2D(Vector2(-k if mirror else k, 0.0), Vector2(0.0, k), at)
	xf.origin = at - xf.basis_xform(a)
	return xf


## Where a measured point of the art ("to", "tail") is once it is placed.
func placed(sname: String, xf: Transform2D, point: String = "to") -> Vector2:
	var p: Array = manifest["sprites"][sname][point]
	return xf * Vector2(float(p[0]), float(p[1]))


## Draws a sprite through a placement; the transform is put back to `after` (never to nothing: the caller may have one).
func draw_placed(canvas: CanvasItem, sname: String, xf: Transform2D, modulate: Color = Color.WHITE, after: Transform2D = Transform2D.IDENTITY) -> void:
	var r: Rect2 = src(sname)
	canvas.draw_set_transform_matrix(after * xf)
	canvas.draw_texture_rect_region(texture(sname), Rect2(Vector2.ZERO, r.size), r, modulate)
	canvas.draw_set_transform_matrix(after)


## Step 19: the chest-pocket landmark. `chest_offset` is the sprite-only shift (game px) that puts this frame's pocket on the
## canonical pocket position, so the pocket does not move relative to the feet's root when the art frame changes. It is mirrored
## with the sprite. The physical root (collision, shadow, sort, camera) is never moved by it.
func chest_offset(sname: String, flip: bool) -> Vector2:
	var sp: Dictionary = manifest["sprites"].get(sname, {})
	if not sp.has("chest"):
		return Vector2.ZERO
	var c: Array = sp["chest"]
	var k: Array = sp.get("chest_canonical", manifest["runtime"]["chest_canonical"])
	var d: Vector2 = Vector2(float(k[0]) - float(c[0]), float(k[1]) - float(c[1])) * scale_of(sname)
	if flip:
		d.x = -d.x
	return d


## Where the registered pocket is drawn (game px, view space) for a sprite drawn at `at` with sprite-only offset `off`.
func chest_point(sname: String, at: Vector2, flip: bool, off: Vector2) -> Vector2:
	var k: float = scale_of(sname)
	var sp: Dictionary = manifest["sprites"][sname]
	var a: Array = sp["anchor"]
	var c: Array = sp.get("chest", manifest["runtime"]["chest_canonical"])
	var rel: Vector2 = Vector2(float(c[0]) - float(a[0]), float(c[1]) - float(a[1])) * k
	if flip:
		rel.x = -rel.x
	return at + rel + off


## Rectangle of the drawn cell in game px (for overlap tests).
func screen_rect(sname: String, at: Vector2) -> Rect2:
	var k: float = scale_of(sname)
	var sp: Dictionary = manifest["sprites"][sname]
	var r: Array = sp["rect"]
	var a: Array = sp["anchor"]
	return Rect2(at - Vector2(float(a[0]), float(a[1])) * k, Vector2(float(r[2]), float(r[3])) * k)


## The rectangle of the drawn pixels (the content box measured at processing
## time). A flipped sprite is mirrored about its anchor: source x maps to
## at.x + (anchor.x - x) * k.
func content_rect(sname: String, at: Vector2, flip: bool = false) -> Rect2:
	var k: float = scale_of(sname)
	var sp: Dictionary = manifest["sprites"][sname]
	var r: Array = sp["rect"]
	var a: Array = sp["anchor"]
	var c: Array = sp["content"]
	var lx: float = float(c[0] - r[0])
	var ly: float = float(c[1] - r[1])
	var w: float = float(c[2])
	var h: float = float(c[3])
	var y: float = at.y + (ly - float(a[1])) * k
	if flip:
		return Rect2(at.x + (float(a[0]) - lx - w) * k, y, w * k, h * k)
	return Rect2(at.x + (lx - float(a[0])) * k, y, w * k, h * k)
