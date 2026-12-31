extends MultiMeshInstance3D
## Where a field ends (#273): a furrow round it with a low bank of turned earth on its outer side, and fieldstones that the plough brought up along it.
## All of it is read from which plant belongs to which field (field.cluster_of) and nothing else, so it lies exactly where the corn ends, and it says
## nothing of what a field gives: every edge is made alike. The furrow is a picture that ground.gdshader lays on the ground itself, so it follows every
## slope and lies in nothing. The stones are half in the ground: one walks over them, as over the ground.

const Shapes := preload("res://src/view/shapes.gd")
const FAR := 1.2                           # metres on either side of an edge that the picture knows
const EVERY := 3                           # of the edges (a cell long each), one in so many has a stone
const NEAR := 32.0                         # metres up to which stones are drawn
const TILE := 6.4                          # they are chosen anew when the player has come into another square of this size
const MOST := 320

var stones: Array[Transform3D] = []        # all of them
var _tile := Vector2i(1 << 20, 0)

## The edges of all fields: [a cell in a field, the way out of it]. Between two fields that touch it is there once.
static func of(field: RefCounted) -> Array:
	var g: int = field.grid
	var mine: PackedByteArray = field.cluster_of
	var out: Array = []
	for id in g * g:
		var k := mine[id]
		if k == 0:
			continue
		var x := id % g
		var y := id / g
		if x == g - 1 or mine[id + 1] != k:
			out.append([id, Vector2i.RIGHT])
		if y == g - 1 or mine[id + g] != k:
			out.append([id, Vector2i.DOWN])
		if x == 0 or mine[id - 1] == 0:
			out.append([id, Vector2i.LEFT])
		if y == 0 or mine[id - g] == 0:
			out.append([id, Vector2i.UP])
	return out

## How far every half cell is from the nearest edge: 128 on it, up to 255 within a field, down to 0 outside; FAR metres at either end.
static func picture(field: RefCounted, edges: Array) -> Image:
	var g: int = field.grid
	var cells := PackedByteArray()
	cells.resize(g * g)
	var mine: PackedByteArray = field.cluster_of
	for id in g * g:
		if mine[id] != 0:
			cells[id] = 255
	var image := Image.create_from_data(g, g, false, Image.FORMAT_L8, cells)
	image.resize(g * 2, g * 2, Image.INTERPOLATE_NEAREST)
	var dots := image.get_data()
	var half: float = field.cell * 0.5
	var reach := ceili(FAR / half)
	var n := g * 2
	var stamps := {}                                  # which way the edge lies from its cell -> the half cells round it, as steps in the picture, and how far each is, 0 to 127
	for way: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var steps := PackedInt32Array()
		var fars := PackedInt32Array()
		for along in range(-reach, 2 + reach):
			for off in range(2 - reach, 2 + reach):         # 2: the edge is at the far side of the cell's two halves
				var far := Vector2(off + 0.5 - 2.0, along + 0.5 - clampf(along + 0.5, 0.0, 2.0)).length() * half
				if far < FAR:
					var over := off if way.x + way.y > 0 else 1 - off
					steps.append(along * n + over if way.x != 0 else over * n + along)
					fars.append(int(127.0 * far / FAR))
		stamps[way] = [steps, fars]
	for e: Array in edges:
		var x: int = int(e[0]) % g * 2
		var y: int = int(e[0]) / g * 2
		if x < reach or y < reach or x >= n - reach - 2 or y >= n - reach - 2:
			continue                                         # no field comes that near to the end of the world
		var corner := y * n + x
		var steps: PackedInt32Array = stamps[e[1]][0]
		var fars: PackedInt32Array = stamps[e[1]][1]
		for i in steps.size():
			var at := corner + steps[i]
			var was := dots[at]
			if was > 127:
				if was > 128 + fars[i]:
					dots[at] = 128 + fars[i]
			elif was < 127 - fars[i]:
				dots[at] = 127 - fars[i]
	image = Image.create_from_data(n, n, false, Image.FORMAT_L8, dots)
	image.generate_mipmaps()
	return image

func build(rules: RefCounted, edges: Array, paint: Material) -> void:
	var f: RefCounted = rules.field
	stones = []
	for e: Array in edges:
		var dice := hash([e[0], e[1]])
		if dice % EVERY != 0:
			continue
		var out := Vector2(e[1])
		var beyond: int = int(e[0]) + int(e[1].x) + int(e[1].y) * int(f.grid)
		if rules.plan != null and rules.plan.ground[beyond] == rules.plan.WATER:
			continue                                         # a field that ends at the creek has its bank there
		var between: bool = beyond >= 0 and beyond < f.cluster_of.size() and f.cluster_of[beyond] != 0      # two fields touch: the stone lies on the line between them
		var at: Vector2 = f.centre(e[0]) + out * (f.cell * 0.5 + (0.0 if between else 0.24 + 0.22 * ((dice >> 4) % 100) / 100.0)) + out.orthogonal() * f.cell * 0.9 * (((dice >> 11) % 100) / 100.0 - 0.5)
		if in_the_way(rules, at):
			continue
		var size := 0.65 + 0.75 * pow(((dice >> 18) % 100) / 100.0, 2.0)
		stones.append(Transform3D(Basis(Vector3.UP, (dice >> 7) % 628 / 100.0).scaled(Vector3(size, size * (0.8 + 0.4 * ((dice >> 15) % 100) / 100.0), size)), Vector3(at.x, rules.ground(at) + 0.02, at.y)))
	var s := Shapes.new()
	s.of("stone")
	s.knob(Vector3.ZERO, Vector3(0.21, 0.14, 0.16), 8, 5, Color("b9b0a0"), 0.26, 3, 0.45)
	s.shade(0, func(p: Vector3, _out: Vector3, c: Color) -> Color: return c.darkened(0.35 * (1.0 - smoothstep(0.0, 0.12, p.y))))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = s.mesh(paint)
	multimesh.instance_count = mini(MOST, stones.size())
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1000, -100, -1000), Vector3(2000, 200, 2000))
	_tile = Vector2i(1 << 20, 0)

const ROOM := 0.75                       # metres about a place where a robot stands in which no stone lies
## Where a robot sleeps, is filled or empties itself: its wheels would stand in the stone.
static func in_the_way(rules: RefCounted, at: Vector2) -> bool:
	var stands: Array = [rules.shed_at(), rules.shed_at() - Vector2(0, 1.2)]
	for p: Array in [rules.data["porter"]["home"], rules.data["robot"]["intake"]] + rules.data["porter"]["at_tray"] + rules.data["porter"]["at_stall"]:
		stands.append(Vector2(p[0], p[1]))
	return stands.any(func(p: Vector2) -> bool: return p.distance_to(at) < ROOM)

## Those near the player, chosen when they have walked on a little.
func near(at: Vector2) -> void:
	var tile := Vector2i((at / TILE).floor())
	if tile == _tile:
		return
	_tile = tile
	var count := 0
	for t in stones:
		if count < multimesh.instance_count and at.distance_squared_to(Vector2(t.origin.x, t.origin.z)) < NEAR * NEAR:
			multimesh.set_instance_transform(count, t)
			count += 1
	multimesh.visible_instance_count = count
