extends Node2D
## Draws the world. Reads the simulation, never writes it.
##
## Layers, back to front:
##   ground   one retained draw of the visible tiles, rebuilt when the window moves
##   bands    the depth-sorted STATIC things (plants, props, fence): cut into thin
##            horizontal bands of game pixels, one retained node per band, so
##            there is a node per band (~150) and not a node per plant (thousands)
##   player   one node whose z follows its feet, so a plant just in front of it
##            draws over it and one just behind draws under it -- no global
##            "player on top"
##   ghost    the player's silhouette, faint, only while something in front of
##            them covers it: the readable-silhouette rule
## The camera is this node's position; moving it never redraws a retained layer.

const Loc = preload("res://scripts/Loc.gd")
const Defs = preload("res://scripts/Defs.gd")
const Anim = preload("res://scripts/Anim.gd")
const Areas = preload("res://scripts/Areas.gd")
const Iso = preload("res://scripts/Iso.gd")
const AtlasLib = preload("res://scripts/Atlas.gd")
const CameraRig = preload("res://scripts/CameraRig.gd")
const AreaGen = preload("res://scripts/AreaGen.gd")

var sim
var atlas
var camera: CameraRig = CameraRig.new()
var origin: Vector2 = Vector2.ZERO        # world point that is screen (0, 0) of the view space
var built_items: int = 0
var rebuilds: int = 0
var occluded: bool = false
var band_nodes: int = 0
var suppressed: Dictionary = {}   # shared with every band: uid -> true
var _ears: Dictionary = {}        # band -> Array of ear items (the lists the bands draw)
var _ear_band: Dictionary = {}    # drop id -> band
var hidden_ears: Dictionary = {}  # drop id -> true: still bouncing in, shown when it lands (shared with every band)
var reach: float = 0.0            # 0..1 how far the bare hand is out (derived from the swing's phase, never stored)
var _reach_dir: Vector2 = Vector2.ZERO
var ears_drawn: int = 0
var _chunk_ver: Dictionary = {}   # chunk key -> how many times its draw list was invalidated (part of a band's signature)
var robot_alpha: float = 1.0          # the robots' interpolation between ticks (the player's alpha)
var _static_ver: int = 0          # same for the static scenery (the gate changes it)
var fx: Node2D = null
var _swing_left: float = 0.0
var rebuild_usec_max: int = 0
var load_usec_max: int = 0
var rebuild_recent: Array = []     # the last 12 rebuild durations (usec): steady state, without the area's first build

var _ground: Node2D
var _bands: Dictionary = {}               # band index -> BandNode
var _player: Node2D
var _ghost: Node2D
var _window_chunks: Array = []
var _chunk_rects: Dictionary = {}
var _window_area: String = ""
var _frame: String = "char/idle_0"
var _flip: bool = false
var _time: float = 0.0
var _dt: float = 0.0
var _ground_rect: Rect2i = Rect2i(0, 0, 0, 0)
var _item_cache: Dictionary = {}
var _static_cache: Dictionary = {}
var _ground_for: String = ""
var _ground_window: Rect2i = Rect2i()
var _view_size: Vector2 = Vector2(960, 540)
var _pending: Array = []
var _built_centre: Vector2 = Vector2(INF, INF)
var _built_size: Vector2 = Vector2.ZERO

## Items farther than this beyond the view are not built; the view is rebuilt
## once the camera has moved half of it.
const CULL_MARGIN := 80.0
## One bare-hand reach: out to the plant by the contact moment (Defs.HARVEST_HIT_DELAY_TICKS), then pulled back.
const SWING_SECONDS := 0.45
## Band updates applied per frame after a rebuild.
const BANDS_PER_FRAME := 40


## One horizontal slice of static scenery: a retained draw of the per-chunk item
## lists that cross it. `parts` are references to lists the chunk cache owns, so
## updating a band copies no item.
class BandNode extends Node2D:
	var view = null                   # the WorldView (its clock: the golden ear's star)
	var parts: Array = []
	var sig: String = ""
	var suppress: Dictionary = {}     # uid -> true: plants drawn elsewhere right now (a wobble)
	var ears: Array = []              # ears lying on the ground in this band (the view owns the list)
	var hidden_ears: Dictionary = {}  # drop id -> true while its landing bounce is still playing
	func set_parts(list: Array, signature: String) -> void:
		parts = list
		sig = signature
		queue_redraw()
	func _draw() -> void:
		for it: Dictionary in ears:
			if not hidden_ears.has(it["id"]):
				draw_texture_rect_region(it["tex"], it["dst"], it["src"], it.get("mod", Color.WHITE))
				if it.has("gold"):
					var c: Vector2 = (it["dst"] as Rect2).get_center() + Vector2(0.0, -4.0 + 2.0 * sin(float(view.clock_msec()) * 0.005 + float(it["id"])))
					var pts := PackedVector2Array()
					for k in 10:
						var ang: float = -PI / 2.0 + float(k) / 10.0 * TAU
						pts.append(c + Vector2(cos(ang), sin(ang)) * (7.0 if k % 2 == 0 else 3.0) + Vector2(0.0, -12.0))
					draw_colored_polygon(pts, Color(1.0, 0.92, 0.35, 0.95))
		for part: Array in parts:
			for it: Dictionary in part:
				if it["t"] == 0:
					if not suppress.is_empty() and it.has("uid") and suppress.has(it["uid"]):
						continue
					draw_texture_rect_region(it["tex"], it["dst"], it["src"], it.get("mod", Color.WHITE))
				elif it["t"] == 1:
					draw_line(it["a"], it["b"], it["col"], it["w"])
				elif it["t"] == 2:
					draw_colored_polygon(it["pts"], it["col"])
				elif it["t"] == 3:
					draw_string(ThemeDB.fallback_font, it["at"], Loc.t(it["key"]) if it.has("key") else it["text"], HORIZONTAL_ALIGNMENT_CENTER, it["width"], it["size"], it["col"])
				elif it["t"] == 4:
					draw_circle(it["at"], it["r"], it["col"])


class GroundNode extends Node2D:
	var tiles: Array = []      # [Transform2D, Rect2 src]
	var tex: Texture2D
	var tile_px: float
	func set_tiles(list: Array, texture_: Texture2D, px: float) -> void:
		tiles = list
		tex = texture_
		tile_px = px
		queue_redraw()
	func _draw() -> void:
		for t: Array in tiles:
			draw_set_transform_matrix(t[0])
			draw_texture_rect_region(tex, Rect2(0, 0, tile_px, tile_px), t[1])
		draw_set_transform_matrix(Transform2D.IDENTITY)


class ActorNode extends Node2D:
	var atlas
	var view_ref = null              # the WorldView (the hand reads which tool is equipped)
	var frame: String = "char/idle_0"
	var flip: bool = false
	var vis_off: Vector2 = Vector2.ZERO     # sprite-only chest registration (+ turn blend); the node position stays the physical root
	var tint: Color = Color.WHITE
	var shadow: bool = true
	var _hand: Node2D = null
	var reach: float = 0.0
	var reach_dir: Vector2 = Vector2.ZERO
	func _ready() -> void:
		_hand = HandNode.new()
		_hand.view = view_ref
		_hand.z_index = 100
		add_child(_hand)
	func set_pose(r: float, dir: Vector2) -> void:
		if r != reach or (r > 0.0 and dir != reach_dir):
			reach = r
			reach_dir = dir
			queue_redraw()
			if _hand != null:
				_hand.queue_redraw()
	func set_frame(f: String, fl: bool, off: Vector2 = Vector2.ZERO) -> void:
		if f != frame or fl != flip or off != vis_off:
			frame = f
			flip = fl
			vis_off = off
			queue_redraw()
	func _draw() -> void:
		# the ground shadow is the engine's, never baked into a sprite (spec.json "light")
		if shadow:
			var pts := PackedVector2Array()
			for i in 16:
				var a: float = float(i) / 16.0 * TAU
				pts.append(Vector2(cos(a) * 17.0, 1.0 + sin(a) * 6.5))
			draw_colored_polygon(pts, Color(0, 0, 0, 0.20 * tint.a))
		if reach <= 0.0:
			atlas.draw(self, frame, vis_off, flip, tint)
			return
		# bare-hand reach: the frame leans toward the plant and a hand goes out to it. The lean pivots at the CHEST POCKET
		# (Step 19), so the pocket stays where it is while the body tips around it.
		var side: float = 1.0 if reach_dir.x >= 0.0 else -1.0
		var pivot: Vector2 = atlas.chest_point(frame, Vector2.ZERO, flip, vis_off)
		var ang: float = deg_to_rad(9.0) * reach * side
		var sc := Vector2(1.0, 1.0 - 0.05 * reach)
		var lean: Transform2D = Transform2D(ang, sc, 0.0, Vector2.ZERO)
		draw_set_transform(pivot - lean.basis_xform(pivot) + reach_dir * 5.0 * reach * 0.0, ang, sc)
		atlas.draw(self, frame, vis_off, flip, tint)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if _hand != null:
			_hand.queue_redraw()


## The reaching arm lives on its own child node with a higher z, so it is drawn over the
## corn standing in front of the player (a plant south of her would otherwise hide the hand).
class HandNode extends Node2D:
	var view
	func _draw() -> void:
		var a: Node2D = get_parent()
		if a.reach <= 0.0:
			return
		var side: float = 1.0 if a.reach_dir.x >= 0.0 else -1.0
		var tint_a: float = a.tint.a
		var tool_id: String = String(view.sim.equipped["harvest"]) if view != null else "hand"
		# a tool with more reach puts the hand further out: the picture says how far it will cut
		var extra: float = (float(view.sim.stat("harvest_range")) - Defs.HARVEST_RANGE) * 16.0 if view != null else 0.0
		var shoulder := Vector2(side * 5.0, -36.0)
		var dir: Vector2 = a.reach_dir
		var hand: Vector2 = shoulder + dir * (8.0 + (24.0 + extra) * a.reach) + dir * 5.0 * a.reach
		draw_line(shoulder, hand, Color(0.32, 0.2, 0.1, 0.85 * tint_a), 8.0)         # a dark edge so the arm reads over corn
		draw_line(shoulder, hand, Color(0.96, 0.93, 0.85, tint_a), 5.6)
		var normal: Vector2 = Vector2(-dir.y, dir.x)
		var t: float = float(view.clock_msec()) * 0.001 if view != null else 0.0     # only the bomb's fuse reads it, and that needs a view
		match tool_id:
			"pitchfork":
				# a wooden shaft and three iron tines
				draw_line(hand - dir * 6.0, hand + dir * 10.0, Color(0.45, 0.28, 0.12, tint_a), 4.0)
				for q in 3:
					var o: float = (float(q) - 1.0) * 6.0
					draw_line(hand + dir * 10.0 + normal * o, hand + dir * 24.0 + normal * o, Color(0.78, 0.8, 0.84, tint_a), 2.6)
				draw_line(hand + dir * 10.0 - normal * 6.0, hand + dir * 10.0 + normal * 6.0, Color(0.55, 0.57, 0.62, tint_a), 3.0)
			"knife":
				# a short wooden grip and a bright blade swept in a short arc
				draw_line(hand - dir * 4.0, hand + dir * 5.0, Color(0.45, 0.28, 0.12, tint_a), 4.5)
				draw_line(hand + dir * 5.0, hand + dir * 22.0 + normal * 3.0, Color(0.9, 0.93, 0.97, tint_a), 5.0)
				draw_line(hand + dir * 5.0, hand + dir * 22.0 + normal * 3.0, Color(0.55, 0.6, 0.66, tint_a), 1.6)
			"boomerang":
				# a wooden crescent held out front
				draw_arc(hand + dir * 14.0, 11.0, dir.angle() - 1.2, dir.angle() + 1.2, 14, Color(0.55, 0.35, 0.15, tint_a), 6.0)
				draw_arc(hand + dir * 14.0, 11.0, dir.angle() - 1.2, dir.angle() + 1.2, 14, Color(0.88, 0.68, 0.38, tint_a), 2.4)
			"grenade":
				# a stubby brass launcher tube with a green cartoon orb
				draw_line(hand - dir * 6.0, hand + dir * 18.0, Color(0.72, 0.52, 0.18, tint_a), 10.0)
				draw_line(hand - dir * 6.0, hand + dir * 18.0, Color(0.95, 0.8, 0.4, tint_a), 3.0)
				draw_circle(hand + dir * 21.0, 4.5, Color(0.3, 0.55, 0.25, tint_a))
			"cannon":
				# a fat dark barrel on a wooden block
				draw_line(hand - dir * 8.0, hand + dir * 20.0, Color(0.2, 0.22, 0.26, tint_a), 15.0)
				draw_line(hand + dir * 18.0, hand + dir * 24.0, Color(0.1, 0.1, 0.12, tint_a), 17.0)
				draw_circle(hand - dir * 6.0, 7.0, Color(0.5, 0.33, 0.15, tint_a))
			"laser":
				# a silver emitter with a glowing red lens
				draw_line(hand - dir * 6.0, hand + dir * 18.0, Color(0.75, 0.78, 0.84, tint_a), 9.0)
				draw_circle(hand + dir * 19.0, 5.0, Color(1.0, 0.25, 0.3, tint_a))
				draw_circle(hand + dir * 19.0, 2.4, Color(1.0, 0.9, 0.9, tint_a))
			"airstrike":
				# a little brass signal flare gun and a tiny red plane flag
				draw_line(hand - dir * 4.0, hand + dir * 14.0, Color(0.55, 0.4, 0.2, tint_a), 7.0)
				draw_line(hand + dir * 14.0, hand + dir * 14.0 + normal * 10.0 + Vector2(0, -6), Color(0.85, 0.2, 0.15, tint_a), 3.0)
			"giant_bomb":
				# a huge round seed-bomb held in both arms, fuse spark on top
				var bc: Vector2 = hand + dir * 12.0
				draw_circle(bc, 15.0, Color(0.18, 0.15, 0.12, tint_a))
				draw_circle(bc + Vector2(-5, -5), 5.0, Color(0.5, 0.42, 0.3, tint_a))
				draw_line(bc + Vector2(0, -15), bc + Vector2(4, -22), Color(0.8, 0.6, 0.3, tint_a), 2.0)
				draw_circle(bc + Vector2(4, -23), 3.0 + sin(t * 20.0), Color(1.0, 0.75, 0.2, tint_a))
			_:
				pass
		draw_circle(hand, 6.8, Color(0.32, 0.2, 0.1, 0.9 * tint_a))
		draw_circle(hand, 5.6, Color(0.99, 0.82, 0.67, tint_a))


func _on_locale(_l: String) -> void:
	_redraw_tree(self)             # the gate text is drawn from its key whenever it is redrawn


func _redraw_tree(n: Node) -> void:
	if n is CanvasItem:
		(n as CanvasItem).queue_redraw()
	for ch in n.get_children():
		_redraw_tree(ch)


func setup(sim_: Object) -> void:
	Loc.connect_changed(_on_locale)
	sim = sim_
	atlas = AtlasLib.get_instance()
	Iso.load_spec()
	_ground = GroundNode.new()
	_ground.z_index = -4096
	add_child(_ground)
	_player = ActorNode.new()
	_player.atlas = atlas
	_player.view_ref = self
	add_child(_player)
	_ghost = ActorNode.new()
	_ghost.atlas = atlas
	_ghost.tint = Color(1.0, 1.0, 1.0, 0.34)
	_ghost.shadow = false
	_ghost.z_index = 4000
	_ghost.visible = false
	add_child(_ghost)
	fx = load("res://scripts/FxLayer.gd").new()
	add_child(fx)
	fx.setup(self)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	enter_area(sim.area)


func _area_centre(area: String) -> Vector2:
	var b: Rect2 = sim.world.bounds(area)
	return b.position + b.size * 0.5


## Re-bases the view on an area: bands and screen coordinates are relative to
## this origin, so a distant area never pushes z_index or floats out of range.
func enter_area(area: String) -> void:
	origin = _area_centre(area)
	_window_chunks = []
	_chunk_rects.clear()
	_window_area = ""
	if fx != null:
		fx.clear()
	_item_cache.clear()
	_static_cache.clear()
	_pending.clear()
	_ground_for = ""
	_built_centre = Vector2(INF, INF)
	for b: Node in _bands.values():
		b.queue_free()
	_bands.clear()
	render_pos = sim.pos
	sync_ears()
	camera.snap(_to_view(sim.pos), Vector2(960, 540), _camera_bounds(area))


func _to_view(w: Vector2) -> Vector2:
	return Iso.to_screen(w - origin)


func _camera_bounds(area: String) -> Rect2:
	var b: Rect2 = sim.world.bounds(area).grow(2.0)
	var pts: Array = [_to_view(b.position), _to_view(Vector2(b.end.x, b.position.y)), _to_view(b.end), _to_view(Vector2(b.position.x, b.end.y))]
	var lo: Vector2 = pts[0]
	var hi: Vector2 = pts[0]
	for p: Vector2 in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	return Rect2(lo, hi - lo)


## The player's position as drawn this frame: between the last two simulation ticks.
var render_pos: Vector2 = Vector2.ZERO
var anim_state: String = "idle"
var anim_frame: String = ""
var interpolate: bool = true      # false only so a test can measure the difference
## The clock the world's cosmetic motion reads (the golden ear's star, the bomb's fuse spark): wall milliseconds as shipped;
## under GAMO Studio's clock (tick_clock, set only by Main.studio_seam) the game's own time, ticks x 1000/30, so a frame drawn
## at a tick is the same picture at any speed and in every run.
var tick_clock: bool = false


func clock_msec() -> int:
	return int(round(float(sim.tick) * Defs.TICK * 1000.0)) if tick_clock else Time.get_ticks_msec()


## The frame count a cadence reads (FxLayer's hint poll): engine process frames as shipped; under Studio's clock the tick,
## since the engine keeps counting frames while Studio holds the tree between ticks.
func frame_no() -> int:
	return int(sim.tick) if tick_clock else Engine.get_process_frames()



func update(dt: float, view_size: Vector2, alpha: float = 1.0) -> void:
	robot_alpha = alpha
	render_pos = sim.render_pos(alpha) if interpolate else sim.pos
	_dt = dt
	_time += dt
	var area: String = sim.area
	_view_size = view_size
	if area != _window_area and _window_area != "":
		enter_area(area)
	var bounds: Rect2 = _camera_bounds(area)
	camera.follow(_to_view(render_pos), dt, view_size, bounds)
	position = (view_size * 0.5 - camera.centre).round()
	# the chunks that can be seen: the world-space box of the view is the coarse
	# cut (a rotated view makes it far bigger than the screen), each chunk's
	# projected rectangle against the view plus a margin is the fine one
	var view_rect := Rect2(camera.centre - view_size * 0.5, view_size).grow(Defs.CHUNK * 0.5 * Iso.px_per_unit)
	var aabb: Rect2 = Iso.world_aabb(view_rect)
	aabb.position += origin
	var cr: Rect2i = sim.world.chunk_range(area, aabb)
	var vis: Array = []
	for cy in range(cr.position.y, cr.position.y + cr.size.y):
		for cx in range(cr.position.x, cr.position.x + cr.size.x):
			if _chunk_view_rect(area, cx, cy).intersects(view_rect):
				vis.append(Vector2i(cx, cy))
	if vis != _window_chunks or _window_area != area or view_size != _built_size:
		_window_chunks = vis
		_window_area = area
		_built_size = view_size
		_rebuild(area, aabb)
	_apply_pending()
	_update_player()
	fx.update(dt)


## The draw items of one chunk, built once per (area, chunk) and bucketed by band:
## {band index: [item, ...]}. A rebuild then only picks which chunk lists a band
## draws; no item is created, copied or tested again.
func _chunk_bands(area: String, cx: int, cy: int) -> Dictionary:
	var key: String = "%s:%d:%d" % [area, cx, cy]
	if _item_cache.has(key):
		return _item_cache[key]
	if _item_cache.size() > Defs.CHUNK_CACHE:
		_item_cache.clear()
	var out: Dictionary = {}
	var bpx: float = Defs.BAND_PX
	for p: Dictionary in sim.world.chunk(area, cx, cy):
		var at: Vector2 = _to_view(p["pos"])
		var sname: String = "corn/stump" if p["cut"] else _plant_sprite(int(p["uid"]), int(p["variant"]))
		var bi: int = clampi(int(floor(at.y / bpx)), -4000, 4000)
		var it := {"t": 0, "tex": atlas.texture(sname), "src": atlas.src(sname), "dst": atlas.dst(sname, at), "uid": p["uid"]}
		if out.has(bi):
			out[bi].append(it)
		else:
			out[bi] = [it]       # Step 21: a golden source plant looks exactly like any other (no tint, no star) until it is cut
	_item_cache[key] = out
	return out


## A standing plant's sprite: its idle pose, or one of the two hit-damaged poses once it has lost HP.
func _plant_sprite(uid: int, variant: int) -> String:
	if sim.hp_left.has(uid):
		var mx: int = int(Defs.AREAS[sim.area]["hp"])
		var lost: int = clampi(mx - int(sim.hp_left[uid]), 1, 2)
		return "corn/hit_%d" % lost
	return "corn/idle_" + ["a", "b", "c"][variant % 3]


# --- the ears lying on the ground ---------------------------------------------------------------
func _ears_of(band: int) -> Array:
	if not _ears.has(band):
		_ears[band] = []
	return _ears[band]


## Rebuilds the ear lists from the simulation (area entry, load, reset).
func sync_ears() -> void:
	for b: Node in _bands.values():
		(b as BandNode).ears = []
	_ears.clear()
	_ear_band.clear()
	hidden_ears.clear()
	ears_drawn = 0
	for d: Dictionary in sim.drops:
		if d["area"] == sim.area and ears_drawn < 4000:
			add_ear(int(d["id"]), d["pos"], false)
	for g: Dictionary in sim.golden_drops:
		if g["area"] == sim.area:
			add_ear(int(g["id"]), g["pos"], false, true)
	for b: int in _bands:
		(_bands[b] as BandNode).ears = _ears_of(b)
		(_bands[b] as BandNode).queue_redraw()


func add_ear(id: int, world_pos: Vector2, bouncing: bool, gold: bool = false) -> void:
	if _ear_band.has(id):
		return
	var at: Vector2 = _to_view(world_pos)
	var band: int = _band_of(at.y)
	var item: Dictionary = {"id": id, "tex": atlas.texture("corn/drop"), "src": atlas.src("corn/drop"), "dst": atlas.dst("corn/drop", at)}
	if gold:
		item["mod"] = Color(1.0, 0.82, 0.25)
		item["gold"] = true
	_ears_of(band).append(item)
	_ear_band[id] = band
	ears_drawn += 1
	if bouncing:
		hidden_ears[id] = true
	if _bands.has(band):
		(_bands[band] as BandNode).ears = _ears_of(band)
		(_bands[band] as BandNode).queue_redraw()


func remove_ear(id: int) -> void:
	if not _ear_band.has(id):
		return
	var band: int = _ear_band[id]
	var list: Array = _ears_of(band)
	for k in list.size():
		if int(list[k]["id"]) == id:
			list.remove_at(k)
			break
	_ear_band.erase(id)
	hidden_ears.erase(id)
	ears_drawn -= 1
	if _bands.has(band):
		(_bands[band] as BandNode).queue_redraw()


## Its landing bounce is over: the ear on the ground becomes visible.
func reveal_ear(id: int) -> void:
	if hidden_ears.erase(id) and _ear_band.has(id) and _bands.has(_ear_band[id]):
		(_bands[_ear_band[id]] as BandNode).queue_redraw()


## The rectangle a chunk covers on screen (view space), cached.
func _chunk_view_rect(area: String, cx: int, cy: int) -> Rect2:
	var key: String = "%s:%d:%d" % [area, cx, cy]
	if _chunk_rects.has(key):
		return _chunk_rects[key]
	var a: Dictionary = Defs.AREAS[area]
	var x0: float = float(a["origin"].x) + float(cx * Defs.CHUNK)
	var y0: float = float(a["origin"].y) + float(cy * Defs.CHUNK)
	var x1: float = x0 + float(Defs.CHUNK)
	var y1: float = y0 + float(Defs.CHUNK)
	var pts: Array = [_to_view(Vector2(x0, y0)), _to_view(Vector2(x1, y0)), _to_view(Vector2(x1, y1)), _to_view(Vector2(x0, y1))]
	var lo: Vector2 = pts[0]
	var hi: Vector2 = pts[0]
	for p: Vector2 in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	# plants stand above their cell: tall sprites reach up past the chunk's top edge
	var r := Rect2(lo - Vector2(0.0, 70.0), hi - lo + Vector2(0.0, 70.0))
	_chunk_rects[key] = r
	return r


## A plant was cut (or a save was loaded): its chunk's draw lists are stale. Only that
## chunk is rebuilt; the next update re-bands the view from the cached lists.
func on_plant_cut(uid: int) -> void:
	var inf: Dictionary = sim.world.info(sim.area)
	var cell: Vector2i = AreaGen.cell_of_plant(inf, uid & ((1 << 40) - 1))
	var ck: String = "%s:%d:%d" % [sim.area, cell.x / Defs.CHUNK, cell.y / Defs.CHUNK]
	_item_cache.erase(ck)
	_chunk_ver[ck] = int(_chunk_ver.get(ck, 0)) + 1     # part of the band signature: a band whose chunk changed is redrawn
	_window_chunks = []                  # forces the next update to re-band (cheap: cached lists)


## A plant is drawn by something else for a while (a wobble): the band skips it and
## redraws. Only the one band it is in is touched.
func set_suppressed(uid: int, band: int, on: bool) -> void:
	if on:
		suppressed[uid] = true
	else:
		suppressed.erase(uid)
	if _bands.has(band):
		(_bands[band] as BandNode).queue_redraw()


## The player's feet in view space (stable under the camera).
func player_view() -> Vector2:
	return _to_view(render_pos)


## Simulation events the view answers itself (the fx layer and the speakers get the
## same list from Main): a swing plays the sickle frames once.
func on_event(ev: Dictionary) -> void:
	match ev["t"]:
		"gate_open", "area_cleared", "talent":
			_static_cache.erase(sim.area)           # the gate / the pads are drawn in their new state from now on
			_static_ver += 1
			_window_chunks = []
			_window_chunks = []
		"swing":
			_swing_left = SWING_SECONDS
			var to: Vector2 = (_to_view(ev["pos"]) - _to_view(ev["from"])) if ev.has("pos") and ev.has("from") else Vector2.ZERO
			_reach_dir = to.normalized() if to.length() > 0.5 else Vector2(1.0 if sim.facing_right else -1.0, 0.0)
		"hit":
			if int(ev.get("hp", 0)) > 0 and ev.has("uid"):
				on_plant_cut(int(ev["uid"]))        # the damaged sprite replaces the idle one (hp > 0), the chunk redraws
		"drop":
			if ev.has("uid"):
				on_plant_cut(int(ev["uid"]))        # a stump now
			if ev.has("id") and ev.has("ear"):
				add_ear(int(ev["id"]), ev["ear"], true)
		"pickup":
			remove_ear(int(ev.get("id", -1)))
		"golden_drop":
			if ev.has("id") and ev.has("ear"):
				add_ear(int(ev["id"]), ev["ear"], true, true)
		"golden_pickup":
			remove_ear(int(ev.get("id", -1)))


## Where the player's feet are on screen (this node's position is the camera).
func player_screen() -> Vector2:
	return position + _player.position


## Step 19 telemetry: where the registered chest pocket is drawn (game px, screen).
func chest_screen() -> Vector2:
	var a: ActorNode = _player as ActorNode
	return position + atlas.chest_point(a.frame, _player.position, a.flip, a.vis_off)


func player_flip() -> bool:
	return (_player as ActorNode).flip


func _band_of(view_y: float) -> int:
	return clampi(int(floor(view_y / Defs.BAND_PX)), -4000, 4000)


func _band(i: int) -> BandNode:
	if not _bands.has(i):
		var b := BandNode.new()
		b.view = self
		b.suppress = suppressed
		b.hidden_ears = hidden_ears
		b.ears = _ears_of(i)
		b.z_index = i
		add_child(b)
		_bands[i] = b
	return _bands[i]


func _rebuild(area: String, aabb: Rect2) -> void:
	var t0: int = Time.get_ticks_usec()
	rebuilds += 1
	var per_band: Dictionary = {}     # band -> [parts, signature pieces]
	var items: int = 0
	var gen0: int = sim.world.chunks_built
	for c: Vector2i in _window_chunks:
		var cx: int = c.x
		var cy: int = c.y
		if true:
			var ckey: String = "%d:%d.%d" % [cx, cy, int(_chunk_ver.get("%s:%d:%d" % [area, cx, cy], 0))]
			var cb: Dictionary = _chunk_bands(area, cx, cy)
			for bi: int in cb:
				var list: Array = cb[bi]
				items += list.size()
				if per_band.has(bi):
					per_band[bi][0].append(list)
					per_band[bi][1].append(ckey)
				else:
					per_band[bi] = [[list], [ckey]]
	built_items = items
	var sb: Dictionary = _static_bands(area)
	for bj: int in sb:
		if per_band.has(bj):
			per_band[bj][0].append(sb[bj])
			per_band[bj][1].append("s%d" % _static_ver)
		else:
			per_band[bj] = [[sb[bj]], ["s%d" % _static_ver]]
	# Queue the bands whose set of lists changed. Applying them a few per frame
	# keeps the hitch off one frame; the window margin means nothing the player can
	# see is waiting in the queue.
	_pending.clear()
	for i: int in _bands:
		if not per_band.has(i) and (_bands[i] as BandNode).sig != "":
			_pending.append([i, [], ""])
	for i: int in per_band:
		var sig: String = ",".join(PackedStringArray(per_band[i][1]))
		if not _bands.has(i) or (_bands[i] as BandNode).sig != sig:
			_pending.append([i, per_band[i][0], sig])
	if _ground_for != area or _ground_window != _tile_window(aabb):
		_build_ground(area, aabb)
	var took: int = Time.get_ticks_usec() - t0
	rebuild_usec_max = maxi(rebuild_usec_max, took)
	if sim.world.chunks_built == gen0:
		# a rebuild that generated no chunk: the steady-state cost of crossing a
		# chunk boundary (rebuilds that generate chunks are loads, counted apart)
		rebuild_recent.append(took)
		if rebuild_recent.size() > 12:
			rebuild_recent.remove_at(0)
	else:
		load_usec_max = maxi(load_usec_max, took)


## Applies up to BANDS_PER_FRAME queued band updates.
func _apply_pending() -> void:
	var n: int = 0
	while not _pending.is_empty() and n < BANDS_PER_FRAME:
		var u: Array = _pending.pop_back()
		_band(u[0]).set_parts(u[1], u[2])
		n += 1
	band_nodes = _bands.size()


## Props and fence of an area as {band: [item]}, built once.
func _static_bands(area: String) -> Dictionary:
	if _static_cache.has(area):
		return _static_cache[area]
	var out: Dictionary = {}
	var add := func(view_y: float, item: Dictionary) -> void:
		var bi: int = clampi(int(floor(view_y / Defs.BAND_PX)), -4000, 4000)
		if out.has(bi):
			out[bi].append(item)
		else:
			out[bi] = [item]
	for pr: Dictionary in Defs.PROPS:
		if pr.get("area", area) != area:
			continue
		var at2: Vector2 = _to_view(pr["pos"])
		add.call(at2.y, {"t": 0, "tex": atlas.texture(pr["sprite"]), "src": atlas.src(pr["sprite"]), "dst": atlas.dst(pr["sprite"], at2)})
	_sell_pad(area, add)
	_processor_body(area, add)
	_travel_pads(area, add)
	_fence(area, add)
	_static_cache[area] = out
	return out


## The sell point's pad: a worn, dark "sell hole" ring on the ground round the crate, drawn flat and under everything
## that stands on it (its band is the pad's northern edge). PLACEHOLDER art made of polygons (ART_PIPELINE.md).
func _sell_pad(area: String, add: Callable) -> void:
	var a: Dictionary = Defs.AREAS[area]
	if not a.has("sell"):
		return
	var c: Vector2 = a["sell"]["pos"]
	var r: float = float(a["sell"]["range"])
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var top: float = INF
	for i in 36:
		var ang: float = float(i) / 36.0 * TAU
		var po: Vector2 = _to_view(c + Vector2(cos(ang), sin(ang)) * r)
		var pi: Vector2 = _to_view(c + Vector2(cos(ang), sin(ang)) * (r - 0.35))
		outer.append(po)
		inner.append(pi)
		top = minf(top, po.y)
	add.call(top - 2.0, {"t": 2, "pts": outer, "col": Color(0.95, 0.78, 0.22, 0.55)})
	add.call(top - 1.9, {"t": 2, "pts": inner, "col": Color(0.30, 0.20, 0.10, 0.92)})


## A box on the ground: top face + two visible side faces, `h` pixels tall (placeholder art made of polygons).
func _box(add: Callable, c: Vector2, half: float, h: float, top: Color, left: Color, right: Color, base: float = 0.0) -> void:
	var n: Vector2 = _to_view(c + Vector2(-half, -half))
	var e: Vector2 = _to_view(c + Vector2(half, -half))
	var s: Vector2 = _to_view(c + Vector2(half, half))
	var w: Vector2 = _to_view(c + Vector2(-half, half))
	var lift := Vector2(0.0, -h)
	var b0 := Vector2(0.0, -base)
	n += b0
	e += b0
	s += b0
	w += b0
	add.call(s.y, {"t": 2, "pts": PackedVector2Array([w, s, s + lift, w + lift]), "col": left})
	add.call(s.y + 0.01, {"t": 2, "pts": PackedVector2Array([s, e, e + lift, s + lift]), "col": right})
	add.call(s.y + 0.02, {"t": 2, "pts": PackedVector2Array([n + lift, e + lift, s + lift, w + lift]), "col": top})


## The popcorn machine (Step 15): a fixed site beside the sell crate. Locked (no Factory Key): a grey, padlocked box. Unlocked: a red
## machine with a glass top, a GREEN arrow on its west side (corn goes IN) and an ORANGE arrow on its east side (products come OUT); with
## the Seasoning talent a second, orange box stands on the output side. The buffers, the popping and the blocked cue are drawn live by
## the fx layer; this is only the body, so it is cached and sorted with everything else.
func _processor_body(area: String, add: Callable) -> void:
	var a: Dictionary = Defs.AREAS[area]
	if not a.has("sell") or area == "tutorial" or area == "test_plot":
		return
	var c: Vector2 = Defs.processor_site(area)
	var r: float = float(Defs.PROCESSOR["range"])
	var on: bool = sim.processor_active()
	var ring := PackedVector2Array()
	var top: float = INF
	for i in 28:
		var ang: float = float(i) / 28.0 * TAU
		var po: Vector2 = _to_view(c + Vector2(cos(ang), sin(ang)) * r)
		ring.append(po)
		top = minf(top, po.y)
	add.call(top - 2.0, {"t": 2, "pts": ring, "col": Color(0.35, 0.62, 0.9, 0.35) if on else Color(0.5, 0.5, 0.5, 0.25)})
	var mid: Vector2 = _to_view(c)
	if on:
		if atlas.has("machine/popcorn"):
			# Step 20: the v02 pack machine (the "working" frame is overlaid live by the fx layer while corn is inside)
			add.call(mid.y + 0.3, {"t": 0, "tex": atlas.texture("machine/popcorn"), "dst": atlas.dst("machine/popcorn", mid), "src": atlas.src("machine/popcorn")})
			if sim.seasoning_on():
				var sm: Vector2 = _to_view(c + Vector2(1.9, 0.0))
				add.call(sm.y + 0.3, {"t": 0, "tex": atlas.texture("machine/seasoner"), "dst": atlas.dst("machine/seasoner", sm), "src": atlas.src("machine/seasoner")})
		else:
			_box(add, c, 0.85, 32.0, Color(0.86, 0.2, 0.16), Color(0.62, 0.12, 0.1), Color(0.74, 0.16, 0.13))
			_box(add, c, 0.7, 34.0, Color(1.0, 0.97, 0.85, 0.55), Color(0.85, 0.93, 1.0, 0.45), Color(0.9, 0.96, 1.0, 0.45), 32.0)
			if sim.seasoning_on():
				_box(add, c + Vector2(1.9, 0.0), 0.55, 22.0, Color(0.96, 0.62, 0.2), Color(0.7, 0.4, 0.1), Color(0.82, 0.5, 0.14))
		var wm: Vector2 = mid + Vector2(-62.0, -6.0)
		add.call(mid.y + 0.5, {"t": 2, "pts": PackedVector2Array([wm + Vector2(22, 0), wm + Vector2(0, -14), wm + Vector2(0, 14)]), "col": Color(0.4, 0.85, 0.3, 0.95)})
		var em: Vector2 = mid + Vector2(112.0 if sim.seasoning_on() else 46.0, -6.0)
		add.call(mid.y + 0.5, {"t": 2, "pts": PackedVector2Array([em + Vector2(22, 0), em + Vector2(0, -14), em + Vector2(0, 14)]), "col": Color(1.0, 0.6, 0.15, 0.95)})
	else:
		_box(add, c, 0.8, 30.0, Color(0.55, 0.55, 0.57), Color(0.38, 0.38, 0.4), Color(0.46, 0.46, 0.48))
		add.call(mid.y + 0.5, {"t": 4, "at": mid + Vector2(0.0, -40.0), "r": 6.0, "col": Color(0.8, 0.65, 0.2)})
		add.call(mid.y + 0.51, {"t": 4, "at": mid + Vector2(0.0, -40.0), "r": 3.2, "col": Color(0.22, 0.22, 0.22)})
		add.call(mid.y + 0.52, {"t": 2, "pts": PackedVector2Array([mid + Vector2(-8, -36), mid + Vector2(8, -36), mid + Vector2(8, -24), mid + Vector2(-8, -24)]), "col": Color(0.9, 0.72, 0.2)})


## Travel pads (Step 13): a ring on the ground at each exit. Open: a green ring with an arrow toward where it leads and the
## REWARD that clearing the destination will give shown as a small badge above it (the preview). Locked: a grey ring with a
## padlock, because the destination is not open yet. The way back is always open and shows no reward. Primitives (placeholder art).
func _travel_pads(area: String, add: Callable) -> void:
	var a: Dictionary = Defs.AREAS[area]
	if not a.has("pads"):
		return
	for pd: Dictionary in a["pads"]:
		var c: Vector2 = pd["pos"]
		var r: float = float(pd["range"])
		var open: bool = sim.pad_open(pd)
		var back: bool = bool(pd.get("back", false))
		var ring := PackedVector2Array()
		var core := PackedVector2Array()
		var top: float = INF
		for i in 28:
			var ang: float = float(i) / 28.0 * TAU
			var po: Vector2 = _to_view(c + Vector2(cos(ang), sin(ang)) * r)
			ring.append(po)
			core.append(_to_view(c + Vector2(cos(ang), sin(ang)) * (r - 0.3)))
			top = minf(top, po.y)
		add.call(top - 2.0, {"t": 2, "pts": ring, "col": Color(0.35, 0.8, 0.3, 0.75) if open else Color(0.5, 0.5, 0.5, 0.7)})
		add.call(top - 1.9, {"t": 2, "pts": core, "col": Color(0.14, 0.32, 0.12, 0.85) if open else Color(0.22, 0.22, 0.22, 0.85)})
		var mid: Vector2 = _to_view(c)
		var dx: float = 1.0 if float(pd["pos"].x) > float(a["start"].x) else -1.0
		if open:
			var tip: Vector2 = mid + Vector2(dx * 14.0, 0.0)
			add.call(mid.y + 0.5, {"t": 2, "pts": PackedVector2Array([tip, mid + Vector2(dx * 2.0, -9.0), mid + Vector2(dx * 2.0, 9.0)]), "col": Color(0.9, 1.0, 0.6, 0.95)})
			if not back:
				_reward_badge(Areas.reward_of(String(pd["to"])), mid + Vector2(0.0, -34.0), mid.y + 0.6, add)
		else:
			add.call(mid.y + 0.5, {"t": 4, "at": mid + Vector2(0.0, -9.0), "r": 6.0, "col": Color(0.8, 0.65, 0.2)})
			add.call(mid.y + 0.51, {"t": 4, "at": mid + Vector2(0.0, -9.0), "r": 3.2, "col": Color(0.22, 0.22, 0.22)})
			add.call(mid.y + 0.52, {"t": 2, "pts": PackedVector2Array([mid + Vector2(-8, -6), mid + Vector2(8, -6), mid + Vector2(8, 6), mid + Vector2(-8, 6)]), "col": Color(0.9, 0.72, 0.2)})
			if not back:
				_reward_badge(Areas.reward_of(String(pd["to"])), mid + Vector2(0.0, -34.0), mid.y + 0.6, add)


## A small icon for a reward kind (the preview over a pad): star = permanent bonus, square = tool, circle = golden corn, key shape = key.
func _reward_badge(rw: Dictionary, at: Vector2, y: float, add: Callable) -> void:
	var kind: String = String(rw.get("kind", ""))
	add.call(y, {"t": 4, "at": at, "r": 11.0, "col": Color(0.1, 0.1, 0.1, 0.55)})
	match kind:
		"bonus":
			var pts := PackedVector2Array()
			for i in 10:
				var ang: float = -PI / 2.0 + float(i) / 10.0 * TAU
				pts.append(at + Vector2(cos(ang), sin(ang)) * (9.0 if i % 2 == 0 else 4.0))
			add.call(y + 0.01, {"t": 2, "pts": pts, "col": Color(1.0, 0.85, 0.25) if rw.get("scope", "") == "global" else Color(0.55, 0.85, 1.0)})
		"tool":
			add.call(y + 0.01, {"t": 2, "pts": PackedVector2Array([at + Vector2(-7, -3), at + Vector2(7, -3), at + Vector2(7, 3), at + Vector2(-7, 3)]), "col": Color(0.75, 0.78, 0.85)})
			add.call(y + 0.02, {"t": 1, "a": at + Vector2(-7, -3), "b": at + Vector2(-7, -9), "col": Color(0.75, 0.78, 0.85), "w": 3.0})
		"golden":
			add.call(y + 0.01, {"t": 4, "at": at, "r": 8.0, "col": Color(1.0, 0.8, 0.1)})
			add.call(y + 0.02, {"t": 4, "at": at + Vector2(-2, -2), "r": 3.0, "col": Color(1.0, 0.97, 0.7)})
		"key", "robot":
			add.call(y + 0.01, {"t": 4, "at": at + Vector2(-3, 0), "r": 4.5, "col": Color(1.0, 0.85, 0.25)})
			add.call(y + 0.02, {"t": 1, "a": at + Vector2(0, 0), "b": at + Vector2(8, 0), "col": Color(1.0, 0.85, 0.25), "w": 3.0})
		_:
			pass


## The wall round an enclosed area: plank boards between posts, standing on the
## boundary that the collision uses (World.is_free keeps the player's circle inside
## it), so what is drawn is exactly where the player stops. If the area has a gate it
## is a pair of heavy doors with a padlock and the word LOCKED, in the same
## material: PLACEHOLDER art, labelled as such in design/ART_PIPELINE.md.
const WALL_H := 30.0
const PLANK_COLS := [Color(0.80, 0.58, 0.32), Color(0.70, 0.49, 0.26)]
const POST_COL := Color(0.38, 0.24, 0.12)
const POST_CAP := Color(0.90, 0.72, 0.45)
const EDGE_DARK := Color(0.20, 0.12, 0.06)


func gate_info(area: String) -> Dictionary:
	var a: Dictionary = Defs.AREAS[area]
	if not a.has("gate"):
		return {"present": false}
	var g: Dictionary = a["gate"]
	var b: Rect2 = sim.world.bounds(area)
	var r: Rect2
	match g["edge"]:
		"north": r = Rect2(b.position.x + float(g["from"]), b.position.y, float(g["to"]) - float(g["from"]), 0.0)
		"south": r = Rect2(b.position.x + float(g["from"]), b.end.y, float(g["to"]) - float(g["from"]), 0.0)
		"west": r = Rect2(b.position.x, b.position.y + float(g["from"]), 0.0, float(g["to"]) - float(g["from"]))
		_: r = Rect2(b.end.x, b.position.y + float(g["from"]), 0.0, float(g["to"]) - float(g["from"]))
	return {"present": true, "edge": g["edge"], "locked": sim.gate_locked(area), "rect": [r.position.x, r.position.y, r.size.x, r.size.y]}


## Whether the boundary point at distance `t` along an edge belongs to the gate.
func _in_gate(area: String, edge: String, t: float) -> bool:
	var a: Dictionary = Defs.AREAS[area]
	if not a.has("gate") or a["gate"]["edge"] != edge:
		return false
	return t >= float(a["gate"]["from"]) and t < float(a["gate"]["to"])


func _fence(area: String, add: Callable) -> void:
	if not Defs.AREAS[area]["enclosed"]:
		return
	var b: Rect2 = sim.world.bounds(area)
	var edges: Array = [
		["north", b.position, Vector2(b.end.x, b.position.y)],
		["east", Vector2(b.end.x, b.position.y), b.end],
		["south", b.end, Vector2(b.position.x, b.end.y)],
		["west", Vector2(b.position.x, b.end.y), b.position]]
	var gate_pts: Array = []
	for e: Array in edges:
		var a: Vector2 = e[1]
		var c: Vector2 = e[2]
		var n: int = int(round(a.distance_to(c)))
		for k in n:
			# distance along the edge, measured from the area's own corner order
			var t0: float = float(k) if e[0] == "north" or e[0] == "east" else float(n - 1 - k)
			var p0: Vector2 = a.lerp(c, float(k) / float(n))
			var p1: Vector2 = a.lerp(c, float(k + 1) / float(n))
			var s0: Vector2 = _to_view(p0)
			var s1: Vector2 = _to_view(p1)
			var y: float = maxf(s0.y, s1.y)
			if _in_gate(area, e[0], t0 + 0.5):
				gate_pts.append([s0, s1, y])
				continue
			# planks: a wall face, five boards high. Wide LINES, not polygons: lines batch into a
			# few draw calls however long the fence is (a polygon per plank cost 570 calls on the
			# 3,000-plant plot; the budget is 400 and the line fence is ~120).
			for r in 5:
				var hc: float = (float(r) + 0.5) * (WALL_H / 5.0)
				add.call(y, {"t": 1, "a": s0 + Vector2(0, -hc), "b": s1 + Vector2(0, -hc), "col": PLANK_COLS[(r + k) % 2], "w": WALL_H / 5.0 - 0.6})
			add.call(y, {"t": 1, "a": s0 + Vector2(0, -WALL_H), "b": s1 + Vector2(0, -WALL_H), "col": EDGE_DARK, "w": 2.0})
			if k % 2 == 0:
				add.call(s0.y + 0.01, {"t": 1, "a": s0, "b": s0 + Vector2(0, -WALL_H - 5.0), "col": POST_COL, "w": 5.0})
				add.call(s0.y + 0.02, {"t": 1, "a": s0 + Vector2(0, -WALL_H - 5.0), "b": s0 + Vector2(0, -WALL_H - 8.0), "col": POST_CAP, "w": 5.0})
	_gate(area, gate_pts, add)


## Two heavy doors, cross braces, an iron frame, a padlock and the word LOCKED.
func _gate(area: String, segs: Array, add: Callable) -> void:
	if segs.is_empty():
		return
	if not sim.gate_locked(area):
		_gate_open(area, add)
		return
	var first: Array = segs[0]
	var last: Array = segs[segs.size() - 1]
	var lo: Vector2 = first[0]
	var hi: Vector2 = last[1]
	if lo.x > hi.x or (is_equal_approx(lo.x, hi.x) and lo.y > hi.y):
		var tmp: Vector2 = lo
		lo = hi
		hi = tmp
	var y: float = maxf(lo.y, hi.y) + 0.05
	var H: float = WALL_H + 6.0
	var door := Color(0.58, 0.38, 0.20)
	var iron := Color(0.14, 0.14, 0.16)
	add.call(y, {"t": 2, "pts": PackedVector2Array([lo, hi, hi + Vector2(0, -H), lo + Vector2(0, -H)]), "col": door})
	var mid: Vector2 = (lo + hi) * 0.5
	add.call(y + 0.01, {"t": 1, "a": mid, "b": mid + Vector2(0, -H), "col": iron, "w": 3.0})           # where the two doors meet
	add.call(y + 0.01, {"t": 1, "a": lo, "b": mid + Vector2(0, -H), "col": EDGE_DARK, "w": 3.0})         # cross braces
	add.call(y + 0.01, {"t": 1, "a": hi, "b": mid + Vector2(0, -H), "col": EDGE_DARK, "w": 3.0})
	add.call(y + 0.01, {"t": 1, "a": lo + Vector2(0, -H), "b": hi + Vector2(0, -H), "col": iron, "w": 4.0})
	add.call(y + 0.01, {"t": 1, "a": lo, "b": lo + Vector2(0, -H - 4.0), "col": iron, "w": 5.0})
	add.call(y + 0.01, {"t": 1, "a": hi, "b": hi + Vector2(0, -H - 4.0), "col": iron, "w": 5.0})
	var lock: Vector2 = mid + Vector2(0, -H * 0.45)
	add.call(y + 0.02, {"t": 4, "at": lock + Vector2(0, -7.0), "r": 6.5, "col": Color(0.85, 0.7, 0.2)})     # shackle
	add.call(y + 0.021, {"t": 4, "at": lock + Vector2(0, -7.0), "r": 3.5, "col": door})
	add.call(y + 0.03, {"t": 2, "pts": PackedVector2Array([lock + Vector2(-9, -5), lock + Vector2(9, -5), lock + Vector2(9, 9), lock + Vector2(-9, 9)]), "col": Color(0.95, 0.78, 0.22)})
	add.call(y + 0.04, {"t": 4, "at": lock + Vector2(0, 2.0), "r": 2.2, "col": EDGE_DARK})
	add.call(y + 0.05, {"t": 3, "at": mid + Vector2(-39, -H - 7.0), "width": 80.0, "text": "LOCKED", "key": "world.locked_gate", "size": 13, "col": Color(0, 0, 0, 0.9)})
	add.call(y + 0.06, {"t": 3, "at": mid + Vector2(-40, -H - 8.0), "width": 80.0, "text": "LOCKED", "key": "world.locked_gate", "size": 13, "col": Color(1.0, 0.92, 0.55)})


## The gate once it has been unlocked: the opening, with each door leaf swung out along the way through
## (wooden leaves, iron hinges), a worn path on the ground, and no padlock.
func _gate_open(area: String, add: Callable) -> void:
	var gi: Dictionary = gate_info(area)
	var r: Array = gi["rect"]
	var edge: String = gi["edge"]
	var lo := Vector2(r[0], r[1])
	var hi := Vector2(r[0] + r[2], r[1] + r[3])
	var out: Vector2 = {"north": Vector2(0, -1), "south": Vector2(0, 1), "west": Vector2(-1, 0), "east": Vector2(1, 0)}[edge]
	var H: float = WALL_H + 2.0
	var door := Color(0.58, 0.38, 0.20)
	var iron := Color(0.14, 0.14, 0.16)
	# the way through: bare path ground between the posts and out along the corridor
	var a0: Vector2 = _to_view(lo)
	var a1: Vector2 = _to_view(hi)
	var b0: Vector2 = _to_view(lo + out * Defs.GATE_PASSAGE_DEPTH)
	var b1: Vector2 = _to_view(hi + out * Defs.GATE_PASSAGE_DEPTH)
	var yg: float = minf(minf(a0.y, a1.y), minf(b0.y, b1.y)) - 1.0
	add.call(yg, {"t": 2, "pts": PackedVector2Array([a0, a1, b1, b0]), "col": Color(0.74, 0.58, 0.36)})
	for post in [lo, hi]:
		var p0: Vector2 = _to_view(post)
		var p1: Vector2 = _to_view(post + out * 0.95)
		var y: float = maxf(p0.y, p1.y) + 0.05
		add.call(y, {"t": 2, "pts": PackedVector2Array([p0, p1, p1 + Vector2(0, -H), p0 + Vector2(0, -H)]), "col": door})
		add.call(y + 0.01, {"t": 1, "a": p0 + Vector2(0, -H * 0.25), "b": p1 + Vector2(0, -H * 0.25), "col": iron, "w": 3.0})
		add.call(y + 0.01, {"t": 1, "a": p0 + Vector2(0, -H * 0.75), "b": p1 + Vector2(0, -H * 0.75), "col": iron, "w": 3.0})
		add.call(y + 0.02, {"t": 1, "a": p0, "b": p0 + Vector2(0, -H - 5.0), "col": iron, "w": 5.0})


func _tile_window(aabb: Rect2) -> Rect2i:
	var tile_units: float = float(atlas.manifest["runtime"]["ground"]["world_units"])
	return Rect2i(int(floor(aabb.position.x / tile_units)) - 1, int(floor(aabb.position.y / tile_units)) - 1,
		int(floor(aabb.end.x / tile_units)) - int(floor(aabb.position.x / tile_units)) + 3, int(floor(aabb.end.y / tile_units)) - int(floor(aabb.position.y / tile_units)) + 3)


func _build_ground(area: String, aabb: Rect2) -> void:
	_ground_for = area
	_ground_window = _tile_window(aabb)
	var tile_units: float = float(atlas.manifest["runtime"]["ground"]["world_units"])
	var gsize: float = float(atlas.manifest["runtime"]["ground"]["size"][0])
	var i0: int = int(floor((aabb.position.x) / tile_units)) - 1
	var j0: int = int(floor((aabb.position.y) / tile_units)) - 1
	var i1: int = int(floor(aabb.end.x / tile_units)) + 1
	var j1: int = int(floor(aabb.end.y / tile_units)) + 1
	var paths := {}
	for p: Array in Defs.PATHS:
		paths[Vector2i(p[0], p[1])] = p[2]
	var soil := {}
	for name in Defs.AREAS:
		var a: Dictionary = Defs.AREAS[name]
		for ty in range(int(a["origin"].y) / 4, (int(a["origin"].y) + int(a["size"].y) + 3) / 4):
			for tx in range(int(a["origin"].x) / 4, (int(a["origin"].x) + int(a["size"].x) + 3) / 4):
				soil[Vector2i(tx, ty)] = true
	var list: Array = []
	var ax_t: Vector2 = Iso.ax * tile_units / gsize
	var ay_t: Vector2 = Iso.ay * tile_units / gsize
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var tname: String = "grass"
			if soil.has(Vector2i(i, j)):
				tname = "soil"
			elif paths.has(Vector2i(i, j)):
				tname = paths[Vector2i(i, j)]
			var sp: Dictionary = atlas.manifest["sprites"]["ground/" + tname]
			var r: Array = sp["rect"]
			var o: Vector2 = _to_view(Vector2(float(i) * tile_units, float(j) * tile_units) + Vector2.ZERO)
			list.append([Transform2D(ax_t, ay_t, o), Rect2(r[0], r[1], r[2], r[3])])
	(_ground as GroundNode).set_tiles(list, atlas.texture("ground/grass"), gsize)
	_ground_rect = Rect2i(i0, j0, i1 - i0 + 1, j1 - j0 + 1)


func _update_player() -> void:
	var at: Vector2 = _to_view(render_pos)
	_player.position = at
	_ghost.position = at
	_player.z_index = _band_of(at.y)
	# Step 19: movement is read from the RENDERED travel, not from "did a 30 Hz tick move this frame" (which alternated
	# idle/walk on every 60 Hz frame that had no tick). The gait phase is continuous distance; "moving" is held for
	# MOVE_HOLD_SECONDS after the last real travel so a frame without a tick cannot flicker to idle.
	var step_d: float = render_pos.distance_to(_last_render_pos) if _have_last_pos else 0.0
	_last_render_pos = render_pos
	_have_last_pos = true
	if step_d > 1.0:
		step_d = 0.0                       # a teleport/area change is not walking
	if step_d > 0.0005:
		_gait += step_d
		_move_hold = MOVE_HOLD_SECONDS
	else:
		_move_hold = maxf(_move_hold - _dt, 0.0)
	var moving: bool = _move_hold > 0.0
	var walk_frame: String = "char/walk_a_%d" % (int(_gait / Defs.STRIDE_UNITS) % 4)
	var frame: String
	anim_state = "idle"
	reach = 0.0
	if _swing_left > 0.0:
		_swing_left = maxf(_swing_left - _dt, 0.0)
		# The supplied sheet has one facing and a sickle; bare-handed harvest is this reversible
		# POSE instead (design/ART_PIPELINE.md): the current idle/walk frame leans toward the plant
		# while a hand reaches out to it, contact at HARVEST_HIT_DELAY_TICKS, then pulls back.
		var ph: float = 1.0 - _swing_left / SWING_SECONDS
		var contact: float = float(Defs.HARVEST_HIT_DELAY_TICKS) * Defs.TICK / SWING_SECONDS
		reach = Anim.ease_out_cubic(ph / contact) if ph < contact else 1.0 - Anim.ease_in_out((ph - contact) / (1.0 - contact))
		anim_state = "reach"
	elif moving:
		anim_state = "walk"
	if moving:
		_idle_since = _time
		frame = walk_frame
	else:
		frame = "char/idle_%d" % (int((_time - _idle_since) * 3.0) % 4)
	# The art FACES LEFT (basket on the right of the picture, leading boot on the left; spec.json): it is mirrored when the
	# character faces right. Facing comes from the commanded screen direction (Sim.facing_right), kept at idle.
	_flip = sim.facing_right
	if reach > 0.0 and absf(_reach_dir.x) > 0.2:
		_flip = _reach_dir.x > 0.0          # face the plant being worked on
	# a turn mirrors the sprite at once but the chest pocket must not jump: the difference is blended out over TURN_SECONDS
	var reg: Vector2 = atlas.chest_offset(frame, _flip)
	var rel_x: float = atlas.chest_point(frame, Vector2.ZERO, _flip, reg).x      # the registered pocket, relative to the root
	if _have_flip and _flip != _prev_flip:
		_turn_comp.x = clampf(_turn_comp.x + _prev_rel_x - rel_x, -40.0, 40.0)
	_prev_flip = _flip
	_prev_rel_x = rel_x
	_have_flip = true
	if _turn_comp.x != 0.0:
		_turn_comp.x = move_toward(_turn_comp.x, 0.0, absf(_turn_comp.x) / maxf(TURN_SECONDS, 0.001) * _dt + 0.0001)
	var vis: Vector2 = reg + _turn_comp
	vis_offset = vis
	anim_frame = frame
	(_player as ActorNode).set_pose(reach, _reach_dir)
	(_ghost as ActorNode).set_pose(reach, _reach_dir)
	(_player as ActorNode).set_frame(frame, _flip, vis)
	(_ghost as ActorNode).set_frame(frame, _flip, vis)
	# silhouette: is anything nearer the camera than the player's feet drawn over them?
	# the body (the drawn pixels), not the whole cell: a plant beside her that
	# merely falls inside the transparent corners of the cell is not covering her
	var prect: Rect2 = atlas.content_rect(frame, at, _flip).grow(-6.0)
	var cover: bool = false
	for p: Dictionary in sim.world.plants_near(sim.area, sim.pos, 3.0):
		var pat: Vector2 = _to_view(p["pos"])
		if pat.y > at.y + 2.0 and atlas.screen_rect("corn/idle_a", pat).intersects(prect):
			cover = true
			break
	occluded = cover
	_ghost.visible = cover


const MOVE_HOLD_SECONDS := 0.12
const TURN_SECONDS := 0.25
var _last_render_pos: Vector2 = Vector2.ZERO
var _have_last_pos: bool = false
var _gait: float = 0.0
var _move_hold: float = 0.0
var _prev_flip: bool = false
var _have_flip: bool = false
var _prev_rel_x: float = 0.0
var _turn_comp: Vector2 = Vector2.ZERO
var vis_offset: Vector2 = Vector2.ZERO      # telemetry: the sprite-only chest registration + turn blend
var _idle_since: float = 0.0
