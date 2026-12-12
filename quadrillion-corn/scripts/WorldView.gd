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

const Defs = preload("res://scripts/Defs.gd")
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
const SWING_SECONDS := 0.5
## Band updates applied per frame after a rebuild.
const BANDS_PER_FRAME := 40


## One horizontal slice of static scenery: a retained draw of the per-chunk item
## lists that cross it. `parts` are references to lists the chunk cache owns, so
## updating a band copies no item.
class BandNode extends Node2D:
	var parts: Array = []
	var sig: String = ""
	var suppress: Dictionary = {}     # uid -> true: plants drawn elsewhere right now (a wobble)
	func set_parts(list: Array, signature: String) -> void:
		parts = list
		sig = signature
		queue_redraw()
	func _draw() -> void:
		for part: Array in parts:
			for it: Dictionary in part:
				if it["t"] == 0:
					if not suppress.is_empty() and it.has("uid") and suppress.has(it["uid"]):
						continue
					draw_texture_rect_region(it["tex"], it["dst"], it["src"])
				else:
					draw_line(it["a"], it["b"], it["col"], it["w"])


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
	var frame: String = "char/idle_0"
	var flip: bool = false
	var tint: Color = Color.WHITE
	var shadow: bool = true
	func set_frame(f: String, fl: bool) -> void:
		if f != frame or fl != flip:
			frame = f
			flip = fl
			queue_redraw()
	func _draw() -> void:
		# the ground shadow is the engine's, never baked into a sprite (spec.json "light")
		if shadow:
			var pts := PackedVector2Array()
			for i in 16:
				var a: float = float(i) / 16.0 * TAU
				pts.append(Vector2(cos(a) * 17.0, 1.0 + sin(a) * 6.5))
			draw_colored_polygon(pts, Color(0, 0, 0, 0.20 * tint.a))
		atlas.draw(self, frame, Vector2.ZERO, flip, tint)


func setup(sim_: Object) -> void:
	sim = sim_
	atlas = AtlasLib.get_instance()
	Iso.load_spec()
	_ground = GroundNode.new()
	_ground.z_index = -4096
	add_child(_ground)
	_player = ActorNode.new()
	_player.atlas = atlas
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


func update(dt: float, view_size: Vector2) -> void:
	_dt = dt
	_time += dt
	var area: String = sim.area
	_view_size = view_size
	if area != _window_area and _window_area != "":
		enter_area(area)
	var bounds: Rect2 = _camera_bounds(area)
	camera.follow(_to_view(sim.pos), dt, view_size, bounds)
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
		var sname: String = "corn/stump" if p["cut"] else "corn/idle_" + ["a", "b", "c"][p["variant"]]
		var bi: int = clampi(int(floor(at.y / bpx)), -4000, 4000)
		var it := {"t": 0, "tex": atlas.texture(sname), "src": atlas.src(sname), "dst": atlas.dst(sname, at), "uid": p["uid"]}
		if out.has(bi):
			out[bi].append(it)
		else:
			out[bi] = [it]
	_item_cache[key] = out
	return out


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
	_item_cache.erase("%s:%d:%d" % [sim.area, cell.x / Defs.CHUNK, cell.y / Defs.CHUNK])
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
	return _to_view(sim.pos)


## Simulation events the view answers itself (the fx layer and the speakers get the
## same list from Main): a swing plays the sickle frames once.
func on_event(ev: Dictionary) -> void:
	if ev["t"] == "swing":
		_swing_left = SWING_SECONDS


## Where the player's feet are on screen (this node's position is the camera).
func player_screen() -> Vector2:
	return position + _player.position


func _band_of(view_y: float) -> int:
	return clampi(int(floor(view_y / Defs.BAND_PX)), -4000, 4000)


func _band(i: int) -> BandNode:
	if not _bands.has(i):
		var b := BandNode.new()
		b.suppress = suppressed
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
			var ckey: String = "%d:%d" % [cx, cy]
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
			per_band[bj][1].append("s")
		else:
			per_band[bj] = [[sb[bj]], ["s"]]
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
		var at2: Vector2 = _to_view(pr["pos"])
		add.call(at2.y, {"t": 0, "tex": atlas.texture(pr["sprite"]), "src": atlas.src(pr["sprite"]), "dst": atlas.dst(pr["sprite"], at2)})
	_fence(area, add)
	_static_cache[area] = out
	return out


## A wooden fence round an enclosed area. PLACEHOLDER: the supplied art has no
## fence (design/ART_PIPELINE.md), so rails and posts are drawn with lines.
func _fence(area: String, add: Callable) -> void:
	if not Defs.AREAS[area]["enclosed"]:
		return
	var b: Rect2 = sim.world.bounds(area)
	var corners: Array = [b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)]
	var rail := Color(0.62, 0.42, 0.22)
	var post := Color(0.45, 0.29, 0.14)
	for e in 4:
		var a: Vector2 = corners[e]
		var c: Vector2 = corners[(e + 1) % 4]
		var len: float = a.distance_to(c)
		var n: int = int(round(len / 2.0))
		for k in n:
			var p0: Vector2 = a.lerp(c, float(k) / float(n))
			var p1: Vector2 = a.lerp(c, float(k + 1) / float(n))
			var s0: Vector2 = _to_view(p0)
			var s1: Vector2 = _to_view(p1)
			var y: float = maxf(s0.y, s1.y)
			add.call(y, {"t": 1, "a": s0 + Vector2(0, -10), "b": s1 + Vector2(0, -10), "col": rail, "w": 2.0})
			add.call(y, {"t": 1, "a": s0 + Vector2(0, -18), "b": s1 + Vector2(0, -18), "col": rail, "w": 2.0})
			add.call(s0.y, {"t": 1, "a": s0, "b": s0 + Vector2(0, -22), "col": post, "w": 4.0})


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
	var at: Vector2 = _to_view(sim.pos)
	_player.position = at
	_ghost.position = at
	_player.z_index = _band_of(at.y)
	var moving: bool = sim.walked != _prev_walked
	_prev_walked = sim.walked
	var frame: String
	if _swing_left > 0.0:
		_swing_left = maxf(_swing_left - _dt, 0.0)
		frame = "char/sickle_%d" % mini(3, int((1.0 - _swing_left / SWING_SECONDS) * 4.0))
	elif moving:
		_idle_since = _time
		frame = "char/walk_a_%d" % (int(sim.walked / Defs.STRIDE_UNITS) % 4)
	else:
		frame = "char/idle_%d" % (int((_time - _idle_since) * 3.0) % 4)
	_flip = not sim.facing_right
	(_player as ActorNode).set_frame(frame, _flip)
	(_ghost as ActorNode).set_frame(frame, _flip)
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


var _prev_walked: float = 0.0
var _idle_since: float = 0.0
