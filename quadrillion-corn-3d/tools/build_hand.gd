extends SceneTree
## Makes the player's hand: a leather work glove as ONE skin, in three poses. Every finger, the thumb, the palm and the wrist are rounded forms
## that are melted into each other where they meet (a smooth minimum of their distances), so there is no seam, no open end and no part stuck
## into another. The skin is then taken off that form on a fine grid (surface nets), with a normal in every corner from the form itself.
## The sleeve and the two cuffs are cloth and leather laid over it, and are added as plain rings.
##   godot --headless --path . --script res://tools/build_hand.gd          writes assets/hand/{open,grip,pole}.res and says how many triangles
## Made here from numbers, by this project. No model, scan or picture from anywhere else is in it. A build-time tool: the game only reads the files.

const Shapes := preload("res://src/view/shapes.gd")
const CELL := 0.0076                       # metres along one side of a cell of the grid
const GLOVE := Color(0.86, 0.65, 0.40, 0.92)
const PALM := Color(0.80, 0.60, 0.38, 1.0)       # the inside is suede: darker, and dull
const PAD := Color(0.66, 0.42, 0.22, 0.85)       # what is sewn on over the knuckles and the thumb
const CUFF := Color("a86a3a")
const SLEEVE := Color("4478b5")

# ---- a pose: where every bone is -----------------------------------------------------------------------------------------------------------

## The four fingers' knuckles in the palm's own space: x along the knuckles (the thumb's side is -x), y out of the back of the hand, -z along the fingers.
const KNUCKLES := [Vector3(-0.049, 0.006, -0.108), Vector3(-0.0165, 0.010, -0.118), Vector3(0.016, 0.008, -0.114), Vector3(0.047, 0.003, -0.102)]
const LONG := [[0.052, 0.034, 0.028], [0.058, 0.038, 0.030], [0.054, 0.035, 0.028], [0.042, 0.028, 0.024]]
const THICK := [0.0142, 0.0146, 0.0140, 0.0128]

var caps: Array = []                       # [a, b, ra, rb, group]: a rounded bar. group 0 is the palm and wrist, 1 to 4 the fingers, 5 the thumb
var balls: Array = []                      # [centre, radii, group]: a rounded lump
var pads: Array = []                       # [centre, radii]: leather sewn on: coloured, and a little raised

func pose(curl: Array, spread: Array, thumb: Array, closed := false) -> void:
	caps = []
	balls = []
	pads = []
	var wrist := Vector3(0.0, -0.002, -0.004)
	for i in 4:                                    # the palm: a bar to each knuckle, melted together
		caps.append([wrist + Vector3(-0.022 + i * 0.016, 0, 0), KNUCKLES[i], 0.0215, 0.0195, 0])
	balls.append([Vector3(-0.036, -0.012, -0.046), Vector3(0.027, 0.021, 0.040), 0])      # the ball of the thumb
	balls.append([Vector3(0.042, -0.010, -0.048), Vector3(0.021, 0.019, 0.044), 0])       # and the heel on the other side
	if closed:                                     # what is held fills the hand: no light shines through between the fingers and the palm
		balls.append([Vector3(-0.004, -0.024, -0.096), Vector3(0.060, 0.022, 0.022), 0])
	caps.append([Vector3(0.0, -0.002, -0.012), Vector3(0.004, -0.010, 0.090), 0.0325, 0.0300, 0])      # the wrist, into the cuff
	for i in 4:
		var way := Basis(Vector3.UP, deg_to_rad(float(spread[i]))) * Vector3(0, 0, -1)
		var at: Vector3 = KNUCKLES[i]
		var r: float = THICK[i]
		var turned := 0.0
		pads.append([at + Vector3(0, 0.0165, 0.004), Vector3(0.0125, 0.006, 0.014)])
		for j in 3:
			turned += deg_to_rad(float(curl[i][j]))
			var d := Basis(Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(float(spread[i]))), -turned) * way
			var to: Vector3 = at + d * float(LONG[i][j])
			caps.append([at, to, r, r * 0.93, i + 1])
			balls.append([at, Vector3.ONE * r * (1.07 if j == 0 else 0.99), i + 1])                              # a joint is a little thicker than the bone
			at = to
			r *= 0.93
	var t0 := Vector3(-0.046, -0.010, -0.030)
	var d0 := (Basis.from_euler(Vector3(deg_to_rad(float(thumb[0])), deg_to_rad(float(thumb[1])), 0.0)) * Vector3(0, 0, -1)).normalized()
	var t1 := t0 + d0 * 0.050
	var d1 := (d0 + Vector3(float(thumb[2]), float(thumb[3]), float(thumb[4]))).normalized()
	var t2 := t1 + d1 * 0.040
	caps.append([t0, t1, 0.0195, 0.0170, 5])
	caps.append([t1, t2, 0.0170, 0.0148, 5])
	balls.append([t1, Vector3.ONE * 0.0178, 5])
	pads.append([t1 + (d0 + d1).normalized().cross(Vector3(1, 0, -1)).normalized() * 0.013, Vector3(0.012, 0.007, 0.015)])

# ---- the form: how far a place is from the skin (inside it is less than nothing) ----------------------------------------------------------

static func _cap(p: Vector3, c: Array) -> float:
	var a: Vector3 = c[0]
	var ab: Vector3 = (c[1] as Vector3) - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return (p - a - ab * t).length() - lerpf(c[2], c[3], t)

static func _ball(p: Vector3, b: Array) -> float:
	var r: Vector3 = b[1]
	var q := (p - (b[0] as Vector3)) / r
	var k0 := q.length()
	var k1 := (q / r).length()
	return k0 * (k0 - 1.0) / k1 if k1 > 0.000001 else -minf(r.x, minf(r.y, r.z))

static func _melt(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25

## The parts of one group are melted into each other softly; a finger is melted into the palm, and the thumb more so (that is the web between them);
## but two fingers only touch, with a fold between them, or a closed hand would be a mitten.
func far(p: Vector3) -> float:
	var of := [1000.0, 1000.0, 1000.0, 1000.0, 1000.0, 1000.0]
	for c: Array in caps:
		of[c[4]] = _melt(of[c[4]], _cap(p, c), 0.008)
	for b: Array in balls:
		if p.distance_squared_to(b[0]) < 0.006:
			of[b[2]] = _melt(of[b[2]], _ball(p, b), 0.006)
	var palm: float = of[0]
	for q: Array in pads:
		if p.distance_squared_to(q[0]) < 0.002:
			palm = minf(palm, 1000.0)
	var out := palm
	for g in range(1, 5):
		out = minf(out, _melt(of[g], palm, 0.011))
	out = minf(out, _melt(of[5], palm, 0.024))
	for q: Array in pads:                           # sewn on: the skin stands out by a millimetre and a half there
		if p.distance_squared_to(q[0]) < 0.002:
			out = _melt(out, _ball(p, [q[0], q[1], 0]) + 0.0045, 0.004)
	return out

func slope(p: Vector3) -> Vector3:
	const E := 0.0009
	return Vector3(far(p + Vector3(E, 0, 0)) - far(p - Vector3(E, 0, 0)), far(p + Vector3(0, E, 0)) - far(p - Vector3(0, E, 0)), far(p + Vector3(0, 0, E)) - far(p - Vector3(0, 0, E))).normalized()

## Leather on the back, suede inside, and the sewn pads: by where the skin looks and what is near.
func colour(p: Vector3, n: Vector3) -> Color:
	var c := GLOVE.lerp(PALM, smoothstep(0.15, -0.55, n.y))
	for q: Array in pads:
		var d := _ball(p, [q[0], q[1], 0])
		c = c.lerp(PAD, 1.0 - smoothstep(0.0025, 0.0055, d))
	return c

# ---- the skin: surface nets ---------------------------------------------------------------------------------------------------------------

func skin(lo: Vector3, hi: Vector3, turn: Basis, shift: Vector3) -> Array:
	var n := Vector3i(((hi - lo) / CELL).ceil()) + Vector3i.ONE
	var edge_of_the_box := 0                       # the skin must not reach the box it is looked for in: there it would be cut open
	var d := PackedFloat32Array()
	d.resize(n.x * n.y * n.z)
	for z in n.z:
		for y in n.y:
			for x in n.x:
				d[(z * n.y + y) * n.x + x] = far(lo + Vector3(x, y, z) * CELL)
				if d[(z * n.y + y) * n.x + x] < 0.0 and (x == 0 or y == 0 or z == 0 or x == n.x - 1 or y == n.y - 1 or z == n.z - 1):
					edge_of_the_box += 1
	if edge_of_the_box > 0:
		push_error("the form reaches the edge of its box at %d places: make the box larger" % edge_of_the_box)
	var at := PackedVector3Array()
	var of := {}                                   # cell -> its corner's number
	const EDGES := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]
	for z in n.z - 1:
		for y in n.y - 1:
			for x in n.x - 1:
				var v: Array[float] = []
				var inside := 0
				for k in 8:
					v.append(d[((z + (k >> 2)) * n.y + y + ((k >> 1) & 1)) * n.x + x + (k & 1)])
					inside += 1 if v[k] < 0.0 else 0
				if inside == 0 or inside == 8:
					continue
				var sum := Vector3.ZERO
				var cuts := 0
				for e: Array in EDGES:
					if (v[e[0]] < 0.0) != (v[e[1]] < 0.0):
						var t: float = v[e[0]] / (v[e[0]] - v[e[1]])
						sum += Vector3(e[0] & 1, (e[0] >> 1) & 1, e[0] >> 2).lerp(Vector3(e[1] & 1, (e[1] >> 1) & 1, e[1] >> 2), t)
						cuts += 1
				of[(z * n.y + y) * n.x + x] = at.size()
				at.append(lo + (Vector3(x, y, z) + sum / cuts) * CELL)
	for round in 2:                                # each corner is pulled onto the skin itself: the grid's steps are gone
		for i in at.size():
			at[i] -= slope(at[i]) * far(at[i])
	var index := PackedInt32Array()
	var steps := [1, n.x, n.x * n.y]
	for z in range(1, n.z - 1):
		for y in range(1, n.y - 1):
			for x in range(1, n.x - 1):
				var here := (z * n.y + y) * n.x + x
				for axis in 3:
					var a := d[here]
					var b := d[here + steps[axis]]
					if (a < 0.0) == (b < 0.0):
						continue
					var u: int = steps[(axis + 1) % 3]
					var w: int = steps[(axis + 2) % 3]
					var q := [here, here - u, here - u - w, here - w]      # the four cells round this edge
					if not q.all(func(c: int) -> bool: return of.has(c)):
						continue
					var four: Array = q.map(func(c: int) -> int: return of[c])
					if a < 0.0:
						four.reverse()
					index.append_array(PackedInt32Array([four[0], four[1], four[2], four[0], four[2], four[3]]))
	var normal := PackedVector3Array()
	var tint := PackedColorArray()
	for i in at.size():
		var nn := slope(at[i])
		normal.append(turn * nn)
		tint.append(colour(at[i], nn))
		at[i] = turn * at[i] + shift
	return [at, normal, tint, index]

# ---- the sleeve and the cuffs, and the file ------------------------------------------------------------------------------------------------

func _arm(s: RefCounted, elbow: Vector3, wrist: Vector3, r: float) -> void:
	var way := (wrist - elbow).normalized()
	s.of("cloth")
	s.pipe(elbow, wrist - way * 0.05, r * 1.75, r * 1.16, 20, SLEEVE)
	s.bar(wrist - way * 0.088, wrist - way * 0.045, r * 1.33, r * 1.36, 20, SLEEVE.lightened(0.22))      # the sleeve is turned up
	s.of("hide")
	s.bar(wrist - way * 0.052, wrist + way * 0.030, r * 1.12, r * 1.05, 20, CUFF)
	s.bar(wrist - way * 0.014, wrist + way * 0.008, r * 1.17, r * 1.16, 20, CUFF.lightened(0.30))

## One mesh: the skin, turned and moved to where the game holds it, and the arm from the wrist back to an elbow nobody sees.
func make(name: String, turn: Basis, shift: Vector3, elbow: Vector3, lo: Vector3, hi: Vector3) -> void:
	var got := skin(lo, hi, turn, shift)
	var wrist: Vector3 = turn * Vector3(0.003, -0.008, 0.070) + shift
	var s := Shapes.new()
	_arm(s, elbow, wrist, 0.0400)
	var cloth: ArrayMesh = s.mesh()
	var arm: Array = cloth.surface_get_arrays(0)
	var at: PackedVector3Array = got[0]
	var normal: PackedVector3Array = got[1]
	var tint: PackedColorArray = got[2]
	var index: PackedInt32Array = got[3]
	var skin_triangles := index.size() / 3
	var base := at.size()
	var metres := PackedVector2Array()                    # the skin has no grain: its folds are its shape
	metres.resize(base)
	var which := metres.duplicate()
	metres.append_array(arm[Mesh.ARRAY_TEX_UV])
	which.append_array(arm[Mesh.ARRAY_TEX_UV2])
	at.append_array(arm[Mesh.ARRAY_VERTEX])
	normal.append_array(arm[Mesh.ARRAY_NORMAL])
	tint.append_array(arm[Mesh.ARRAY_COLOR])
	for i: int in arm[Mesh.ARRAY_INDEX]:
		index.append(base + i)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = at
	a[Mesh.ARRAY_NORMAL] = normal
	a[Mesh.ARRAY_COLOR] = tint
	a[Mesh.ARRAY_TEX_UV] = metres
	a[Mesh.ARRAY_TEX_UV2] = which
	a[Mesh.ARRAY_INDEX] = index
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var err := ResourceSaver.save(m, "res://assets/hand/%s.res" % name, ResourceSaver.FLAG_COMPRESS)
	print("HAND %s: %d corners, %d triangles (%d of them the skin), saved %s" % [name, at.size(), index.size() / 3, skin_triangles, "ok" if err == OK else "FAILED"])

func _initialize() -> void:
	var only := OS.get_environment("HAND")
	# open: at rest and when it strikes. A little curled, as a hand is that holds nothing; the fingers a little apart.
	if only in ["", "open"]:
		pose([[9, 13, 9], [7, 12, 8], [10, 14, 9], [15, 18, 11]], [8.0, 2.0, -4.5, -12.0], [8.0, 47.0, 0.32, -0.10, -0.18])
		make("open", Basis.IDENTITY, Vector3.ZERO, Vector3(0.06, -0.15, 0.66), Vector3(-0.135, -0.075, -0.265), Vector3(0.085, 0.050, 0.135))
	# closed round a grip that stands upright in it (the vacuum's, the gun's, the rocket's): the knuckles one above the other, the palm to the
	# left, the thumb laid round the other side. The grip is at (-0.012, -0.02, -0.036) of the hand's place (gear.gd IN_HAND puts each tool's there).
	var closed := [[60, 88, 50], [64, 90, 52], [66, 90, 52], [68, 88, 50]]
	var round := [-44.0, 10.0, 0.95, -0.20, -0.10]
	var upright := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))
	if only in ["", "grip"]:
		pose(closed, [2.0, 0.0, -2.0, -4.0], round, true)
		make("grip", upright, Vector3(0.010, -0.020, 0.064), Vector3(0.13, -0.39, 1.48), Vector3(-0.125, -0.110, -0.190), Vector3(0.085, 0.055, 0.135))
	# closed round a pole that points ahead and a little up (the rake's handle): the same hand laid over it from above, the back of the hand up and
	# to the right, the thumb's side towards the player. The arm comes from below on the right.
	if only in ["", "pole"]:
		pose(closed, [2.0, 0.0, -2.0, -4.0], round, true)
		var along := (Vector3(0, 0.09, -0.58) - Vector3(0, -0.12, 0.46)).normalized()
		var arm := (Vector3(0.62, -0.50, 0.0) - along * Vector3(0.62, -0.50, 0.0).dot(along)).normalized()
		var over := Basis(along, arm.cross(along).normalized(), arm)
		var bar := Vector3(0.0, -0.022, -0.100)              # where the pole lies in the closed hand, in its own space
		var through := Vector3(0, -0.12, 0.46) + along * 0.44      # and where on the handle the hand is
		make("pole", over, through - over * bar, through + (arm * 0.75 + Vector3(0.08, -0.22, 0.62)).normalized() * 1.2, Vector3(-0.125, -0.110, -0.190), Vector3(0.085, 0.055, 0.135))
	quit()
