extends "res://tests/kit.gd"
## Step 07: the rake and the vacuum. Which plants one use strikes, reckoned here a second time and in another way than the rules do it; what it does
## to them, compared over the whole table of the field; and how often.

const ROWS := {"rake": [3, 3, 3], "vacuum": [1, 3, 5, 7, 9]}

func _init() -> void:
	shapes()
	askew()
	strikes()
	three()
	pace()
	walls()
	done("tools", ["shapes", "askew", "strikes", "three", "pace", "walls"])

func holding(tool: String) -> RefCounted:
	var r: RefCounted = fresh()
	r.tools = {"rake": true, "vacuum": true}
	r.held = tool
	return r

## A plant with nothing but corn for 12 cells around it.
func deep_in(r: RefCounted) -> int:
	var f: RefCounted = r.field
	for id in range(0, f.hp.size(), 7):
		var all: bool = f.hp[id] > 0
		for dz in range(-12, 13, 3):
			for dx in range(-12, 13, 3):
				var o: int = id + dz * f.grid + dx
				all = all and o >= 0 and o < f.hp.size() and f.hp[o] > 0
		if all:
			return id
	return -1

func as_set(ids: Array) -> Dictionary:
	var out := {}
	for id in ids:
		out[id] = true
	return out

func shapes() -> void:
	var r := holding("rake")
	var g: int = r.field.grid
	var id := deep_in(r)
	ok(id > 0, "a plant deep in the corn")
	for tool: String in ROWS:
		r.held = tool
		ok(r.data[tool]["rows"].map(func(w: Variant) -> int: return int(w)) == ROWS[tool], "%s: the rows of the data are %s" % [tool, ROWS[tool]])
		for quarter in 4:                                    # to -z, -x, +z, +x
			r.yaw = PI * 0.5 * quarter
			var ahead: Vector2i = [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0)][quarter]
			var want: Array = []
			for k in ROWS[tool].size():
				for j in range(-(int(ROWS[tool][k]) / 2), int(ROWS[tool][k]) / 2 + 1):
					var c: Vector2i = ahead * k + Vector2i(ahead.y, ahead.x) * j
					want.append(id + c.y * g + c.x)
			var got: Array = r.footprint(id, r.data[tool]["rows"], r.ahead())
			ok(got[0] == id and got.size() == want.size() and as_set(got) == as_set(want), "%s, looking to %s: exactly the %d cells of its rows" % [tool, ahead, want.size()])
	part("shapes")

## Between the quarters the rows lie as the player looks: every middle inside, none outside, none twice, no hole.
func askew() -> void:
	var r := holding("rake")
	var g: int = r.field.grid
	var id := deep_in(r)
	for tool: String in ROWS:
		var rows: Array = ROWS[tool]
		var most := 0
		for w: int in rows:
			most += w
		var bad := ""
		var sizes := {}
		for turn in 360:
			r.yaw = deg_to_rad(turn + 0.37)
			var got: Array = r.footprint(id, r.data[tool]["rows"], r.ahead())
			sizes[got.size()] = int(sizes.get(got.size(), 0)) + 1
			var mine := as_set(got)
			if got.size() > most or mine.size() != got.size() or got[0] != id:
				bad = "%d degrees: %d cells" % [turn, got.size()]
			var look := Vector2(0, -1).rotated(-r.yaw)
			var farthest := 0.0
			for c: int in got:
				var at := Vector2(c % g - id % g, c / g - id / g)
				farthest = maxf(farthest, at.dot(look))
				if not _covers(at, look, rows):
					bad = "%d degrees: %s is outside" % [turn, at]
			for z in range(-7, 8):
				for x in range(-7, 8):
					var at := Vector2(x, z)
					if _covers(at, look, rows) and not mine.has(id + z * g + x) and (got.size() < most or at.dot(look) < farthest - 0.002):
						bad = "%d degrees: a hole at %s" % [turn, at]
		ok(bad == "", "%s, at 360 headings: no cell outside its rows, none twice, no hole %s" % [tool, bad])
		var least: int = sizes.keys().min()
		ok(sizes.keys().max() == most and least >= most * 0.7, "%s: from %d to %d cells, whichever way one looks" % [tool, least, sizes.keys().max()])
	part("askew")

func _covers(at: Vector2, look: Vector2, rows: Array) -> bool:
	var deep := at.dot(look)
	for k in rows.size():
		if deep >= k - 0.5 and deep < k + 0.5:
			return absf(at.dot(look.orthogonal())) <= int(rows[k]) / 2.0
	return false

## Anywhere in the corn, any heading, plants of every health and gaps among them, and across borders: a strike does its damage to the standing plants
## of its footprint and to nothing else in the world.
func strikes() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 20261228
	for tool: String in ROWS:
		var r := holding(tool)
		var f: RefCounted = r.field
		var planted: Array = []
		for id in range(0, f.hp.size(), 3):
			if f.hp[id] > 0:
				planted.append(id)
		var wrong := ""
		var borders := 0
		var partial := 0
		var most := 0
		var used := 0
		for n in 150:
			var c: int = planted[dice.randi() % planted.size()]
			for dz in range(-9, 10):
				for dx in range(-9, 10):
					var o: int = c + dz * f.grid + dx
					if o >= 0 and o < f.hp.size() and f.hp[o] > 0:
						var roll := dice.randi() % 10
						if n % 3 != 0:                             # every third time the field is whole
							f.hp[o] = 0 if roll < 3 else [100, 60, 20, 40, 1][roll % 5]
						if absi(dz) <= 1 and absi(dx) <= 1:
							f.hp[o] = 0                            # where the player stands
			r.pos = Vector3(f.centre(c).x, 0.0, f.centre(c).y)
			r.yaw = dice.randf() * TAU
			r.pitch = -0.1
			r.tick += 1000
			var first: int = r.aimed()
			var before: PackedByteArray = f.hp.duplicate()
			var cut: PackedInt32Array = f.cut.duplicate()
			var corn: int = r.corn + r.falling.size() + r.field.lying      # what a rake cuts falls to the ground (#279)
			var struck: bool = r.strike()
			if first < 0:
				if struck or f.hp != before:
					wrong = "%d: a strike with nothing in reach" % n
				continue
			used += 1
			var hit := 0
			var fell := 0
			var of := {}
			for id: int in r.footprint(first, r.data[tool]["rows"], r.ahead()):
				if before[id] > 0:
					hit += 1
					of[f.cluster_of[id]] = true
					before[id] = maxi(0, before[id] - 40)
					if before[id] == 0:
						fell += 1
						cut[f.cluster_of[id] - 1] += 1
			most = maxi(most, hit)
			borders += 1 if of.size() > 1 else 0
			partial += 1 if hit < r.footprint(first, r.data[tool]["rows"], r.ahead()).size() else 0
			if not struck or f.hp != before or f.cut != cut or r.corn + r.falling.size() + r.field.lying != corn + fell or r.news[-1]["of"] != hit:
				wrong = "%d: %d hit, %d fell, %d corn" % [n, hit, fell, r.corn + r.falling.size() + r.field.lying - corn]
		ok(wrong == "", "%s: %d seeded strikes, each compared over the whole field %s" % [tool, used, wrong])
		ok(used > 100 and partial > 30 and borders > 0, "%s: %d of them on broken ground, %d across a border between fields" % [tool, partial, borders])
		ok(most <= (9 if tool == "rake" else 25), "%s: never more than %d at once" % [tool, most])
	part("strikes")

func three() -> void:
	for tool: String in ROWS:
		var r := holding(tool)
		_before_corn(r)
		var id: int = r.aimed()
		var seen: Array = []
		for i in 3:
			r.tick += 100
			r.strike()
			seen.append(r.field.hp[id])
		ok(seen == [60, 20, 0], "%s: a healthy plant needs three, like the hand's: %s" % [tool, seen])
		r = holding(tool)
		r.cents = 100000000
		r.buy("hand")
		ok(r.value(tool + ".damage") == 40, "%s: what the hand learns the tool does not" % tool)
	part("three")

## At the edge of the first field, looking into it.
func _before_corn(r: RefCounted) -> void:
	var f: RefCounted = r.field
	r.pos = Vector3(0.4, 0.0, float(r.data["world"]["hub"]["z0"]) + 0.5)
	r.yaw = 0.0
	r.pitch = -0.1
	ok(r.aimed() >= 0 and f.cluster_of[r.aimed()] == 1, "at the edge of the first field")

func pace() -> void:
	var times := {}
	for tool: String in ["hand", "rake", "vacuum"]:
		var r := holding(tool)
		_before_corn(r)
		var want: Dictionary = r.NOTHING.duplicate()
		want["harvest"] = true
		var at: Array = []
		for i in 400:
			var was: int = r.struck_at
			r.step(want)
			if r.struck_at != was and at.size() < 3:
				at.append(r.struck_at)
		times[tool] = at[1] - at[0]
		ok(at[2] - at[1] == times[tool], "%s: every %d ticks while the button is held" % [tool, times[tool]])
	ok(times["rake"] == 60 and times["hand"] == 2 * times["vacuum"], "the rake once a second, the vacuum twice as often as the hand")
	part("pace")

## No tool reaches through a wall: from any place in the house, whichever way one looks, nothing is struck.
func walls() -> void:
	for tool: String in ROWS:
		var r := holding(tool)
		var hits := 0
		for x in range(-5, 6):
			for z: float in [3.1, 6.0, 10.4]:
				for turn in 24:
					r.pos = Vector3(x, 0.0, z)
					r.yaw = TAU * turn / 24.0
					r.pitch = 0.0
					hits += r.targets().size()
		ok(hits == 0, "%s: nothing is reached from in the house" % tool)
	part("walls")
