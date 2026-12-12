extends Node2D
## Development-only art check (Step 03): draws the processed atlases at their real
## in-game scale and projection so size, anchors, seams and shimmer can be judged
## in a real browser. Switched on by the browser tests through the dev bridge
## (window.__qc_art); not reachable from the game UI.
##
##   {"scene":"compose"}                                   a farm corner at game scale
##   {"scene":"shimmer","sprite":"char/idle_0","filter":"mip"|"nearest","phase":0.25,"scale":0.5}
##                                                         one sprite on a flat colour at a sub-pixel offset

const Defs = preload("res://scripts/Defs.gd")

var cfg: Dictionary = {"scene": "compose"}
var _manifest: Dictionary
var _tex: Dictionary = {}
var _spec: Dictionary
var _jitter: Array = []


func _ready() -> void:
	z_index = 100
	_manifest = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/manifest.json"))
	_spec = _manifest["runtime"]
	for aname in _manifest["atlases"]:
		_tex[aname] = load("res://" + _manifest["atlases"][aname]["file"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 200:
		_jitter.append(Vector2(rng.randf_range(-0.22, 0.22), rng.randf_range(-0.22, 0.22)))


func apply(new_cfg: Dictionary) -> void:
	cfg = new_cfg
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if cfg.get("filter", "mip") == "nearest" else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	queue_redraw()


func _process(_d: float) -> void:
	queue_redraw()


# --- projection: world units -> game pixels ---------------------------------------
func _axes(scale: float) -> Array:
	var yaw: float = deg_to_rad(float(_spec["camera"]["yaw_deg"]))
	var sn: float = sin(deg_to_rad(float(_spec["camera"]["elevation_deg"])))
	return [Vector2(cos(yaw), sin(yaw) * sn) * scale, Vector2(-sin(yaw), cos(yaw) * sn) * scale]


func _sprite(sname: String, at: Vector2, scale: float) -> void:
	var sp: Dictionary = _manifest["sprites"][sname]
	var r: Array = sp["rect"]
	var a: Array = sp["anchor"]
	var tex: Texture2D = _tex[sp["atlas"]]
	var dst := Rect2(at - Vector2(a[0], a[1]) * scale, Vector2(r[2], r[3]) * scale)
	draw_texture_rect_region(tex, dst, Rect2(r[0], r[1], r[2], r[3]))


func _draw() -> void:
	var size: Vector2 = get_viewport_rect().size
	if cfg.get("scene", "compose") == "shimmer":
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.35, 0.05, 0.45))
		var ph: float = float(cfg.get("phase", 0.0))
		_sprite(str(cfg.get("sprite", "char/idle_0")), size * 0.5 + Vector2(ph, ph * 0.37), float(cfg.get("scale", 0.5)))
		return
	_compose(size)


func _compose(size: Vector2) -> void:
	var S: float = 32.0   # game px per world unit along the projected x axis
	var ax: Vector2 = _axes(S)[0]
	var ay: Vector2 = _axes(S)[1]
	var centre_world := Vector2(6.0, 4.0)
	var origin: Vector2 = size * 0.5 - (ax * centre_world.x + ay * centre_world.y)
	var tile_units: float = float(_spec["ground"]["world_units"])
	var gsize: float = float(_spec["ground"]["size"][0])
	var ground: Texture2D = _tex["ground"]
	# ground: a path cross in the middle, soil under the field, grass elsewhere
	for j in range(-4, 6):
		for i in range(-4, 7):
			var tname: String = "grass"
			if i >= 0 and i < 2 and j >= 0 and j < 2:
				tname = "soil"
			var road_i: int = 2
			var road_j: int = 1
			if i == road_i and j == road_j: tname = "path_cross"
			elif j == road_j and i > road_i: tname = "path_h"
			elif i == road_i and j > road_j: tname = "path_v"
			elif i == road_i and j < road_j: tname = "path_v"
			var sp: Dictionary = _manifest["sprites"]["ground/" + tname]
			var r: Array = sp["rect"]
			var o: Vector2 = origin + ax * (float(i) * tile_units) + ay * (float(j) * tile_units)
			draw_set_transform_matrix(Transform2D(ax * tile_units / gsize, ay * tile_units / gsize, o))
			draw_texture_rect_region(ground, Rect2(0, 0, gsize, gsize), Rect2(r[0], r[1], r[2], r[3]))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# depth-sorted sprites (by the anchor's screen y)
	var items: Array = []
	var k: int = 0
	for gy in range(0, 6):
		for gx in range(0, 7):
			var w: Vector2 = Vector2(0.6 + float(gx) * 1.0, 0.6 + float(gy) * 1.0) + _jitter[k % _jitter.size()]
			k += 1
			items.append({"y": (origin + ax * w.x + ay * w.y).y, "p": origin + ax * w.x + ay * w.y, "n": "corn/idle_a" if (gx + gy) % 3 == 0 else ("corn/idle_b" if (gx + gy) % 3 == 1 else "corn/idle_c"), "s": 0.5})
	var props := {"prop/house": Vector2(13.5, -1.5), "prop/crate": Vector2(13.0, 5.5), "prop/tree": Vector2(-3.0, 4.0)}
	for pname in props:
		var wp: Vector2 = props[pname]
		var pos: Vector2 = origin + ax * wp.x + ay * wp.y
		items.append({"y": pos.y, "p": pos, "n": pname, "s": 0.5})
	var hero: Vector2 = origin + ax * 3.4 + ay * 3.2
	items.append({"y": hero.y, "p": hero, "n": "char/sickle_1", "s": 0.5})
	items.sort_custom(func(a, b): return a["y"] < b["y"])
	for it in items:
		_sprite(it["n"], it["p"], it["s"])
