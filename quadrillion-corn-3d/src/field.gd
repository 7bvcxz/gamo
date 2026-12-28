extends RefCounted
## The corn. The world is a square grid of cells; a cell belongs to one cluster or to none, and has a standing plant or has not.
## A plant is a number in a table, never a node: a hundred thousand of them cost two bytes each. A plant's id is its cell's place in
## the table (`cz * grid + cx`), and it never changes.

var grid := 0                              # cells along one side of the world
var cell := 1.0                            # metres along one side of a cell
var full := 100                            # what a plant that nobody touched has
var cluster_of := PackedByteArray()        # by plant id: 0 for none, else the cluster's number (its place in `clusters` plus one)
var hp := PackedByteArray()                # by plant id: 0 where nothing stands
var clusters: Array = []                   # {id, size, x, z}: what was planted. Never changes in a run
var cut := PackedInt32Array()              # by the cluster's place: how many of its plants are harvested

func plant(world: Dictionary, plant_hp: int) -> void:
	grid = int(world["grid"])
	cell = float(world["cell_m"])
	full = plant_hp
	cluster_of = PackedByteArray()
	cluster_of.resize(grid * grid)
	clusters = []
	_test_plot(world)
	hp = PackedByteArray()
	hp.resize(grid * grid)
	for i in hp.size():
		if cluster_of[i] != 0:
			hp[i] = full
	cut = PackedInt32Array()
	cut.resize(clusters.size())

## Step 01's fixture, not the map: one square of corn with the hub cut out of its middle.
func _test_plot(world: Dictionary) -> void:
	var plot: Dictionary = world["test_plot"]
	var half := int(plot["half_cells"])
	var count := 0
	for cz in range(grid / 2 - half, grid / 2 + half):
		for cx in range(grid / 2 - half, grid / 2 + half):
			if not in_hub(world["hub"], centre(cz * grid + cx)):
				cluster_of[cz * grid + cx] = 1
				count += 1
	clusters.append({"id": String(plot["id"]), "size": count, "x": 0.0, "z": 0.0})

static func in_hub(hub: Dictionary, at: Vector2) -> bool:
	return at.x > float(hub["x0"]) and at.x < float(hub["x1"]) and at.y > float(hub["z0"]) and at.y < float(hub["z1"])

# ---- places ------------------------------------------------------------------------------------------------------------------
# On the ground a place is a Vector2: x is the world's x, y is the world's z.

func column(metres: float) -> int:
	return floori(metres / cell) + grid / 2

## The cell a place is in, or -1 outside the world.
func at(place: Vector2) -> int:
	var cx := column(place.x)
	var cz := column(place.y)
	return cz * grid + cx if cx >= 0 and cz >= 0 and cx < grid and cz < grid else -1

func centre(id: int) -> Vector2:
	return Vector2((id % grid - grid / 2 + 0.5) * cell, (id / grid - grid / 2 + 0.5) * cell)

func standing(id: int) -> bool:
	return id >= 0 and hp[id] > 0

## Whether nobody can walk there: a plant stands there, or the world ends. An empty cell is open whatever stood in it before.
func blocked(cx: int, cz: int) -> bool:
	return cx < 0 or cz < 0 or cx >= grid or cz >= grid or hp[cz * grid + cx] > 0

# ---- harvest -----------------------------------------------------------------------------------------------------------------

## One blow on one plant. The only place where a plant loses anything. True when it fell: then it counts for its cluster, once.
func hit(id: int, damage: int) -> bool:
	if not standing(id):
		return false
	hp[id] = maxi(0, hp[id] - damage)
	if hp[id] > 0:
		return false
	cut[cluster_of[id] - 1] += 1
	return true
