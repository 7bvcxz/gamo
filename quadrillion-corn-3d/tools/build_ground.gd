extends SceneTree
## The two pictures of the ground and the one of the clouds, made from numbers by this project: no photograph and no download.
##   XDG_DATA_HOME=<scratch> godot --headless --path quadrillion-corn-3d --script res://tools/build_ground.gd
## assets/ground/grain.png  the grain of grass, earth and straw, one in each of its colours; it repeats
## assets/ground/yard.png   the yard round the house: grass, the paths (src/view/farm.gd path), and in the alpha the sun's shadows and the dark by the walls
## assets/ground/clouds.png a piece of sky that repeats: the colour of the clouds, and in the alpha how thick they are
## assets/ground/yard.json  what the yard was drawn from: tests/test_art.gd fails when a building has moved since
const Farm := preload("res://src/view/farm.gd")
const GRAIN := 512
const TEXELS := 24                            # of the yard, for a metre
const RAYS := 8
var dice := RandomNumberGenerator.new()

func _init() -> void:
	dice.seed = 11
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ground"))
	_grain()
	_yard()
	_clouds()
	_ways()
	quit()

## Soft lumps on lumps, wide ones and three times smaller ones; what is over a certain height is cloud.
func _clouds() -> void:
	const N := 512
	var own := RandomNumberGenerator.new()     # its own dice: the other pictures stay as they are whatever is changed here
	own.seed = 3
	var all := PackedFloat32Array()
	all.resize(N * N)
	for octave: Array in [[4, 0.31], [9, 0.17], [21, 0.09], [43, 0.05], [12, 0.19], [27, 0.11], [63, 0.05], [129, 0.03]]:
		var g: int = octave[0]
		var knots := PackedFloat32Array()
		for i in g * g:
			knots.append(own.randf())
		for y in N:
			var v := float(y) / N * g
			var j := int(v)
			var fy := smoothstep(0.0, 1.0, v - j)
			for x in N:
				var u := float(x) / N * g
				var i := int(u)
				var fx := smoothstep(0.0, 1.0, u - i)
				all[y * N + x] += float(octave[1]) * lerpf(lerpf(knots[j * g + i], knots[j * g + (i + 1) % g], fx), lerpf(knots[(j + 1) % g * g + i], knots[(j + 1) % g * g + (i + 1) % g], fx), fy)
	var out := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var n := all[y * N + x]
			var c := Color("ccdff0").lerp(Color("fffdf4"), smoothstep(0.53, 0.68, n))
			out.set_pixel(x, y, Color(c, 0.88 * smoothstep(0.515, 0.65, n)))
	print("clouds ", error_string(out.save_png("res://assets/ground/clouds.png")))

func _grain() -> void:
	var n := GRAIN
	var of: Array[PackedFloat32Array] = []
	for k in 3:
		var a := PackedFloat32Array()
		a.resize(n * n)
		of.append(a)
	for k in 3:                                # soft patches under all three, each its own
		for octave: Array in [[8, 0.16], [24, 0.10], [64, 0.07]]:
			var g: int = octave[0]
			var knots := PackedFloat32Array()
			for i in g * g:
				knots.append(dice.randf() - 0.5)
			for y in n:
				var v := float(y) / n * g
				var j := int(v)
				var fy := smoothstep(0.0, 1.0, v - j)
				for x in n:
					var u := float(x) / n * g
					var i := int(u)
					var fx := smoothstep(0.0, 1.0, u - i)
					of[k][y * n + x] += float(octave[1]) * 2.0 * lerpf(lerpf(knots[j * g + i], knots[j * g + (i + 1) % g], fx), lerpf(knots[(j + 1) % g * g + i], knots[(j + 1) % g * g + (i + 1) % g], fx), fy)
	for i in 5200:                             # blades of grass: short, upright more than not, light at the tip
		_stroke(of[0], Vector2(dice.randf(), dice.randf()) * n, dice.randf_range(-0.7, 0.7) - PI * 0.5, dice.randf_range(7.0, 20.0), dice.randf_range(-0.30, 0.42), 1.1)
	for y in n:                                # earth: the rows it was ploughed in, three to the picture as there are three cells, and clods
		var row := cos(TAU * 3.0 * y / n)
		for x in n:
			of[1][y * n + x] += 0.10 * row
	for i in 900:
		_blot(of[1], Vector2(dice.randf(), dice.randf()) * n, dice.randf_range(1.5, 6.5), dice.randf_range(-0.26, 0.30))
	for i in 3400:                             # straw: long, thin, every way
		_stroke(of[2], Vector2(dice.randf(), dice.randf()) * n, dice.randf() * TAU, dice.randf_range(16.0, 46.0), dice.randf_range(-0.34, 0.36), 1.25)
	var stones := _stones(n)
	var out := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			out.set_pixel(x, y, Color(clampf(0.5 + of[0][y * n + x], 0, 1), clampf(0.5 + of[1][y * n + x], 0, 1), clampf(0.5 + of[2][y * n + x], 0, 1), stones[y * n + x]))
	print("grain ", error_string(out.save_png("res://assets/ground/grain.png")))

## The stones of a gravel road (#274), seen from above: each a rounded thing with a light side, small ones between large ones, and dark where there is none.
## Its own dice: the other grains stay as they were.
func _stones(n: int) -> PackedFloat32Array:
	var own := RandomNumberGenerator.new()
	own.seed = 41
	var a := PackedFloat32Array()
	a.resize(n * n)
	a.fill(0.10)
	for size: Array in [[5200, 2.5, 5.0], [1500, 5.0, 8.5], [240, 8.5, 13.0]]:
		for i in int(size[0]):
			var at := Vector2(own.randf(), own.randf()) * n
			var r := own.randf_range(size[1], size[2])
			var turn := own.randf() * PI
			var flat := own.randf_range(0.62, 0.95)
			var own_light := own.randf_range(0.42, 0.88)
			for y in range(int(-r) - 1, int(r) + 2):
				for x in range(int(-r) - 1, int(r) + 2):
					var p := Vector2(x, y).rotated(turn)
					var d := Vector2(p.x / r, p.y / (r * flat)).length()
					if d < 1.0:
						var k := posmod(int(at.y) + y, n) * n + posmod(int(at.x) + x, n)
						a[k] = clampf(own_light * (1.0 - 0.55 * pow(d, 4.0)) - 0.14 * (x + y) / r, 0.05, 1.0)
	return a

## How far every half cell of the world is inside a road or a trail of the plan (world_plan.ways): 0 is 1.2 m beside one, 255 is 1.6 m inside. That is the
## red of the picture; its green is the shade that trees, rocks and towers throw (#287): they never move, and nor does the sun.
static func ways_from(plan: Dictionary) -> String:
	return JSON.stringify([plan["paths"]["list"], plan["grid"], plan["cell_m"], plan["landmarks"], str(Farm.SUN), SHADES]).md5_text()

## What throws shade: discs over the foot, [metres up, how wide there]. The shade of each lies where the sun puts it.
const SHADES := {
	"oak": [[0.0, 0.55], [1.2, 0.30], [2.2, 0.28], [3.3, 1.9], [4.1, 2.2], [4.9, 1.5]],
	"great_oak": [[0.0, 1.2], [1.5, 0.6], [3.0, 0.6], [4.5, 2.6], [5.6, 3.9], [6.8, 3.8], [8.4, 2.1]],
	"pine": [[0.0, 0.5], [1.3, 1.7], [2.5, 1.45], [3.7, 1.15], [5.0, 0.8], [6.2, 0.45]],
	"palm": [[0.0, 0.4], [1.0, 0.24], [2.0, 0.22], [3.0, 0.22], [4.0, 0.22], [5.0, 1.7]],
	"boulder": [[0.0, 1.62], [0.6, 1.45], [1.2, 1.0]],
	"windmill": [[0.0, 2.6], [1.0, 2.25], [2.0, 2.0], [3.0, 1.9], [4.0, 1.75], [5.0, 1.65], [6.0, 1.6], [7.0, 1.5], [8.0, 0.95]],
	"lighthouse": [[0.0, 2.8], [1.0, 2.2], [2.0, 1.95], [3.0, 1.85], [4.0, 1.75], [5.0, 1.65], [6.0, 1.6], [7.0, 1.5], [8.0, 1.45], [9.0, 1.4], [10.0, 1.4], [11.0, 1.8], [12.0, 1.0], [13.0, 1.25], [14.0, 0.4]],
}

## Every place's shade from what stands there, 0 to 1, soft at its edge and softer the higher up it comes from.
static func shade_of(landmarks: Array, n: int, dot: float) -> PackedFloat32Array:
	var sun := Farm.to_sun()
	var off := Vector2(-sun.x, -sun.z) / sun.y            # for a metre up
	var out := PackedFloat32Array()
	out.resize(n * n)
	for l: Dictionary in landmarks:
		for d: Array in SHADES[l["kind"]]:
			var size: float = l["size"]
			var at := Vector2(l["x"], l["z"]) + off * float(d[0]) * size
			var r: float = float(d[1]) * size
			var soft := 0.30 + 0.09 * float(d[0])
			for y in range(floori((at.y - r - soft) / dot), ceili((at.y + r + soft) / dot) + 1):
				for x in range(floori((at.x - r - soft) / dot), ceili((at.x + r + soft) / dot) + 1):
					var k := (y + n / 2) * n + x + n / 2
					if x + n / 2 >= 0 and x + n / 2 < n and k >= 0 and k < out.size():
						out[k] = maxf(out[k], 1.0 - smoothstep(r - soft, r + soft, (Vector2(x + 0.5, y + 0.5) * dot).distance_to(at)))
	return out

func _ways() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json"))
	var plan: RefCounted = preload("res://src/world_plan.gd").new()
	plan.read(data)
	var n: int = plan.grid * 2
	var dot: float = plan.cell * 0.5
	var out := PackedByteArray()
	out.resize(n * n)
	for w: Dictionary in plan.ways:
		var line: PackedVector2Array = w["line"]
		var reach: float = w["half"] + 1.2
		for i in line.size() - 1:
			for y in range(floori((minf(line[i].y, line[i + 1].y) - reach) / dot), ceili((maxf(line[i].y, line[i + 1].y) + reach) / dot) + 1):
				for x in range(floori((minf(line[i].x, line[i + 1].x) - reach) / dot), ceili((maxf(line[i].x, line[i + 1].x) + reach) / dot) + 1):
					var at := Vector2(x + 0.5, y + 0.5) * dot
					var inside: float = w["half"] - at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1]))
					var k := (y + n / 2) * n + x + n / 2
					if inside > -1.2 and k >= 0 and k < out.size():
						out[k] = maxi(out[k], clampi(roundi((inside + 1.2) / 2.8 * 255.0), 0, 255))
	var world: RefCounted = preload("res://tools/build_robot_ways.gd").rules_of()
	var shade := shade_of(world.landmarks, n, dot)
	var both := PackedByteArray()
	both.resize(n * n * 3)
	for k in n * n:
		both[k * 3] = out[k]
		both[k * 3 + 1] = roundi(shade[k] * 255.0)
	print("ways ", error_string(Image.create_from_data(n, n, false, Image.FORMAT_RGB8, both).save_png("res://assets/ground/ways.png")))
	var f := FileAccess.open("res://assets/ground/ways.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"note": "tools/build_ground.gd drew ways.png from the paths and the landmarks of data/world_regions.json", "drawn_from": ways_from(data)}) + "\n")

func _stroke(a: PackedFloat32Array, at: Vector2, way: float, long: float, much: float, wide: float) -> void:
	var n := GRAIN
	var to := Vector2.from_angle(way)
	var side := to.orthogonal()
	for i in int(long):
		var fade := sin(PI * minf(1.0, (i + 1.0) / long))
		for w: int in [-1, 0, 1]:
			var p := at + to * i + side * w * 0.8
			var k := posmod(int(p.y), n) * n + posmod(int(p.x), n)
			a[k] = lerpf(a[k], much, (0.75 if w == 0 else 0.35) * fade * minf(1.0, wide))

func _blot(a: PackedFloat32Array, at: Vector2, r: float, much: float) -> void:
	var n := GRAIN
	for y in range(int(-r) - 1, int(r) + 2):
		for x in range(int(-r) - 1, int(r) + 2):
			var d := Vector2(x, y).length() / r
			if d < 1.0:
				var k := posmod(int(at.y) + y, n) * n + posmod(int(at.x) + x, n)
				a[k] += much * (1.0 - d * d) * (1.0 if y < 0 else 0.6)

# ---- the yard ----------------------------------------------------------------------------------------------------------------

static func box_of(data: Dictionary) -> Rect2:
	var h: Dictionary = data["world"]["hub"]
	return Rect2(float(h["x0"]) - 0.8, float(h["z0"]) - 0.8, float(h["x1"]) - float(h["x0"]) + 1.6, float(h["z1"]) - float(h["z0"]) + 1.6)

static func drawn_from(data: Dictionary) -> String:
	return JSON.stringify([data["world"]["hub"], data["machine"], data["stall"], data["walls"], data["house"], data["dummies"], str(Farm.SUN)]).md5_text()

func _yard() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	var box := box_of(data)
	var w := int(box.size.x * TEXELS)
	var h := int(box.size.y * TEXELS)
	var sun := Farm.to_sun()
	var rays: Array[Vector3] = []
	for i in RAYS:                             # the sun is not a point: the farther what throws a shadow, the softer its edge
		rays.append((sun + Vector3(dice.randf() - 0.5, dice.randf() - 0.5, dice.randf() - 0.5) * 0.10).normalized())
	var solid: Array[AABB] = []
	for a: Dictionary in data["walls"]:
		solid.append(AABB(Vector3(a["x0"], 0, a["z0"]), Vector3(a["x1"] - a["x0"], 3.5, a["z1"] - a["z0"])))
	var m := Vector3(data["machine"]["x"], 0, data["machine"]["z"])
	var s := Vector3(data["stall"]["x"], 0, data["stall"]["z"])
	solid.append(AABB(m + Vector3(-1.0, 0, -1.0), Vector3(2.0, 0.98, 2.0)))
	solid.append(AABB(m + Vector3(-1.12, 2.45, -1.12), Vector3(2.24, 0.35, 2.24)))
	solid.append(AABB(m + Vector3(-0.6, 2.8, -0.6), Vector3(1.2, 0.4, 1.2)))
	solid.append(AABB(m + Vector3(0.95, 0.55, -0.75), Vector3(0.6, 0.5, 1.5)))
	solid.append(AABB(s + Vector3(-1.4, 0, -0.8), Vector3(2.8, 1.08, 1.6)))
	solid.append(AABB(s + Vector3(-1.7, 2.45, -1.3), Vector3(3.4, 0.25, 2.6)))
	solid.append(AABB(s + Vector3(-0.4, 3.2, -0.06), Vector3(0.8, 0.8, 0.12)))
	for d: Dictionary in data["dummies"]:
		solid.append(AABB(Vector3(d["x"] - 0.27, 0, d["z"] - 0.27), Vector3(0.54, float(d["height_m"]) + 0.2, 0.54)))
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spots := FastNoiseLite.new()
	spots.seed = 5
	spots.frequency = 0.35
	var fine := FastNoiseLite.new()
	fine.seed = 9
	fine.frequency = 2.6
	for y in h:
		for x in w:
			var at := box.position + (Vector2(x, y) + Vector2.ONE * 0.5) / TEXELS
			var patch := spots.get_noise_2dv(at)
			var small := fine.get_noise_2dv(at)
			var c := Color("7fa84c").lerp(Color("a3bd5a"), clampf(0.5 + patch * 1.1 + small * 0.25, 0, 1))
			var d := Farm.path(data, at) + 0.32 * patch + 0.20 * small
			var trod := Color("c9a56b").lerp(Color("b48a55"), clampf(0.5 + small * 1.2, 0, 1))
			c = c.lerp(Color("93a354"), 1.0 - smoothstep(0.0, 0.9, d))          # worn grass beside it
			c = c.lerp(trod, 1.0 - smoothstep(-0.16, 0.12, d))
			if d < -0.05 and fine.get_noise_2dv(at * 2.3 + Vector2(40, 7)) > 0.42:      # a pebble here and there
				c = c.lerp(Color("d9c8a2"), 0.7)
			var light := 0.0
			var from := Vector3(at.x, 0.01, at.y)
			for r in rays:
				light += 0.0 if _meets(from, r, solid, data["house"]["roof"]) else 1.0 / RAYS
			var close := 9.0                                                   # and dark where grass meets a wall
			for b: AABB in solid:
				if b.position.y < 0.1:
					var q := Vector2(clampf(at.x, b.position.x, b.end.x), clampf(at.y, b.position.z, b.end.z))
					close = minf(close, at.distance_to(q))
			light *= 0.55 + 0.45 * smoothstep(0.0, 0.55, close)
			out.set_pixel(x, y, Color(c.r, c.g, c.b, light))
	print("yard ", w, "x", h, " ", error_string(out.save_png("res://assets/ground/yard.png")))
	var f := FileAccess.open("res://assets/ground/yard.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"note": "tools/build_ground.gd drew yard.png from these places", "drawn_from": drawn_from(data)}) + "\n")

func _meets(from: Vector3, way: Vector3, solid: Array[AABB], roof: Dictionary) -> bool:
	for b in solid:
		if b.intersects_ray(from, way) != null:
			return true
	for side: float in [-1.0, 1.0]:            # the roof of the house: two slopes from the eaves to the ridge
		var n := Vector3(side * (float(roof["ridge_m"]) - float(roof["eave_m"])), roof["half_x"], 0.0)
		var t := (n.dot(Vector3(0, roof["ridge_m"], 0)) - n.dot(from)) / n.dot(way)
		if t > 0.0:
			var p := from + way * t
			if p.z > float(roof["z0"]) and p.z < float(roof["z1"]) and p.x * side >= 0.0 and p.x * side < float(roof["half_x"]):
				return true
	return false
