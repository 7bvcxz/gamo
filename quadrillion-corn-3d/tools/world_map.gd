extends SceneTree
## Draws the world's plan as a picture: design/world_plan.svg (#257). It is made from the plan itself (data/world_regions.json) and from the corn that
## the game's own generator plants on it, so it can not say anything else than the game does.     godot --headless --path . --script res://tools/world_map.gd
## An original schematic of this project: regions, fields, gates, lanes, and the ground that is kept for hills, rock, trees, water and bridges.

const S := 2.0                             # picture units for a cell
const THEME := {"homestead": "#e9e6b4", "hills": "#cfe6a6", "ridge": "#ddd6c6", "coast": "#cfe9dc"}
const GROUND := {1: "#e6cf9a", 2: "#7fae6a", 3: "#8c8a86", 4: "#6fb6e0", 5: "#9a6b3f", 6: "#f1e2b4", 7: "#f4ecd2"}
const SIZE := {100: "#f7d774", 3000: "#f2c94c", 5000: "#eda63a", 7000: "#e2812e", 10000: "#cf5c2a"}

func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	var plan: RefCounted = load("res://src/world_plan.gd").new()
	plan.read(JSON.parse_string(FileAccess.get_file_as_string("res://data/world_regions.json")), data["world"]["hub"])
	var f: RefCounted = load("res://src/field.gd").new()
	f.plant(data["world"], 100, plan)
	var x0 := 9999
	var z0 := 9999
	var x1 := -9999
	var z1 := -9999
	for r: Dictionary in plan.regions:
		x0 = mini(x0, int(r["rect"][0]))
		z0 = mini(z0, int(r["rect"][1]))
		x1 = maxi(x1, int(r["rect"][2]))
		z1 = maxi(z1, int(r["rect"][3]))
	var pad := 14
	var w := (x1 - x0 + pad * 2) * S
	var h := (z1 - z0 + pad * 2) * S + 86.0
	var o := PackedStringArray()
	o.append("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 %d %d' width='%d' height='%d' font-family='sans-serif'>" % [w, h, w, h])
	o.append("<rect width='100%%' height='100%%' fill='#f6f3ea'/>")
	o.append("<g transform='translate(%s %s) scale(%s)'>" % [(pad - x0) * S, (pad - z0) * S, S])
	for r: Dictionary in plan.regions:
		var q: Array = r["rect"]
		o.append("<rect x='%d' y='%d' width='%d' height='%d' fill='%s'/>" % [q[0], q[1], int(q[2]) - int(q[0]), int(q[3]) - int(q[1]), THEME[r["theme"]]])
	# the ground that is kept, row by row in runs
	for row in range(z0, z1):
		var col := x0
		while col < x1:
			var kind: int = plan.ground[plan.id(col, row)]
			var to := col
			while to < x1 and plan.ground[plan.id(to, row)] == kind:
				to += 1
			if kind != 0 and plan.region_of[plan.id(col, row)] != 0:
				o.append("<rect x='%d' y='%d' width='%d' height='1.05' fill='%s'/>" % [col, row, to - col, GROUND[kind]])
			col = to
	# the corn
	for row in range(z0, z1):
		var col := x0
		while col < x1:
			var k: int = f.cluster_of[plan.id(col, row)]
			var to := col
			while to < x1 and f.cluster_of[plan.id(to, row)] == k:
				to += 1
			if k != 0:
				o.append("<rect x='%d' y='%d' width='%d' height='1.05' fill='%s'/>" % [col, row, to - col, SIZE[int(f.clusters[k - 1]["size"])]])
			col = to
	# what will rise (Step 28): hills as rings, the ridge by its name
	for t: Dictionary in plan.data["terrain"]:
		if t["kind"] == "hill":
			for part: float in [1.0, 0.66, 0.33]:
				o.append("<circle cx='%s' cy='%s' r='%s' fill='none' stroke='#5c7a3a' stroke-width='0.5' stroke-dasharray='2 2' opacity='0.7'/>" % [t["at"][0], t["at"][1], float(t["radius"]) * part])
	# buildings of the hub
	var c := float(plan.cell)
	for b: Array in [["house", data["house"]["x0"], data["house"]["z0"], data["house"]["x1"], data["house"]["z1"], "#8a5a32"],
			["machine", float(data["machine"]["x"]) - 1.0, float(data["machine"]["z"]) - 1.0, float(data["machine"]["x"]) + 1.0, float(data["machine"]["z"]) + 1.0, "#c0392b"],
			["stall", float(data["stall"]["x"]) - 1.4, float(data["stall"]["z"]) - 0.9, float(data["stall"]["x"]) + 1.4, float(data["stall"]["z"]) + 0.9, "#1f7a5c"]]:
		o.append("<rect x='%s' y='%s' width='%s' height='%s' fill='%s'/>" % [float(b[1]) / c, float(b[2]) / c, (float(b[3]) - float(b[1])) / c, (float(b[4]) - float(b[2])) / c, b[5]])
	o.append("<circle cx='%s' cy='%s' r='1.6' fill='#d62828'/>" % [float(data["spawn"]["x"]) / c, float(data["spawn"]["z"]) / c])
	# the boundaries: every region's outline is a fence; a gate is a gap in it
	for r: Dictionary in plan.regions:
		var q: Array = r["rect"]
		o.append("<rect x='%d' y='%d' width='%d' height='%d' fill='none' stroke='#4a3520' stroke-width='1.6'/>" % [q[0], q[1], int(q[2]) - int(q[0]), int(q[3]) - int(q[1])])
	for g: Dictionary in plan.gates:
		var a := Vector2(float(g["at"]), float(g["first"])) if g["along"] == "z" else Vector2(float(g["first"]), float(g["at"]))
		var b := Vector2(float(g["at"]), float(g["after"])) if g["along"] == "z" else Vector2(float(g["after"]), float(g["at"]))
		o.append("<line x1='%s' y1='%s' x2='%s' y2='%s' stroke='#ffd23f' stroke-width='3.2'/>" % [a.x, a.y, b.x, b.y])
		var mid := (a + b) * 0.5
		o.append("<circle cx='%s' cy='%s' r='4.2' fill='#ffd23f' stroke='#4a3520' stroke-width='0.8'/><text x='%s' y='%s' font-size='4.6' text-anchor='middle' font-weight='bold' fill='#4a3520'>%s</text>" % [mid.x, mid.y, mid.x, mid.y + 1.6, String(g["id"]).substr(1)])
	# names
	for i in plan.regions.size():
		var r: Dictionary = plan.regions[i]
		var q: Array = r["rect"]
		o.append("<text x='%d' y='%d' font-size='9' font-weight='bold' fill='#3a2a18' opacity='0.85'>%d  %s · %s</text>" % [int(q[0]) + 7, int(q[1]) + 14, plan.data["chain"].find(r["id"]) + 1, r["name"]["en"], r["name"]["ko"]])
	for k in f.clusters.size():
		var cl: Dictionary = f.clusters[k]
		var box: Array = cl["box"]
		var mx: float = (int(box[0]) + int(box[2])) * 0.5 - int(plan.half)
		var mz: float = (int(box[1]) + int(box[3])) * 0.5 - int(plan.half)
		if int(cl["size"]) >= 3000:
			o.append("<text x='%s' y='%s' font-size='7.5' text-anchor='middle' font-weight='bold' fill='#3a1c08'>%s</text><text x='%s' y='%s' font-size='6' text-anchor='middle' fill='#3a1c08'>%s</text>" % [mx, mz, cl["id"], mx, mz + 7.5, _thousands(int(cl["size"]))])
	for e: Dictionary in plan.data["reserved"]:
		if e["kind"] in ["rock", "water", "trees", "bridge"] and (int(e["rect"][2]) - int(e["rect"][0])) * (int(e["rect"][3]) - int(e["rect"][1])) >= 16:
			var q: Array = e["rect"]
			var words: String = {"rock": "rock", "water": "water", "trees": "trees", "bridge": "bridge"}[e["kind"]]
			o.append("<text x='%s' y='%s' font-size='4.6' text-anchor='middle' fill='#20303a' opacity='0.8'>%s</text>" % [(int(q[0]) + int(q[2])) * 0.5, (int(q[1]) + int(q[3])) * 0.5 + 1.5, words])
	o.append("</g>")
	# legend
	var y := (z1 - z0 + pad * 2) * S + 8.0
	var x := 16.0
	o.append("<text x='%s' y='%s' font-size='13' font-weight='bold' fill='#3a2a18'>Quadrillion Corn (3D) — world plan %s (draft, #257). North is up. One cell is 0.8 m.</text>" % [x, y + 10, plan.data["id"]])
	y += 26.0
	for item: Array in [["#f2c94c", "3,000"], ["#eda63a", "5,000"], ["#e2812e", "7,000"], ["#cf5c2a", "10,000"], ["#f7d774", "first field 100"], ["#e6cf9a", "kept for walking"], ["#7fae6a", "trees"], ["#8c8a86", "rock"], ["#6fb6e0", "water"], ["#9a6b3f", "bridge"], ["#f1e2b4", "sand"], ["#ffd23f", "gate (1→2→3)"]]:
		o.append("<rect x='%s' y='%s' width='14' height='10' fill='%s' stroke='#4a3520' stroke-width='0.4'/><text x='%s' y='%s' font-size='10' fill='#3a2a18'>%s</text>" % [x, y, item[0], x + 18, y + 9, item[1]])
		x += 26.0 + String(item[1]).length() * 5.6
		if x > w - 120.0:
			x = 16.0
			y += 16.0
	o.append("<line x1='%s' y1='%s' x2='%s' y2='%s' stroke='#3a2a18' stroke-width='2'/><text x='%s' y='%s' font-size='10' fill='#3a2a18'>50 m</text>" % [w - 150, h - 14, w - 150 + 50.0 / c * S, h - 14, w - 150 + 50.0 / c * S + 6, h - 10])
	o.append("</svg>")
	var out := FileAccess.open("res://design/world_plan.svg", FileAccess.WRITE)
	out.store_string("\n".join(o))
	out.close()
	print("world plan drawn: %d fields, %d plants, mark %d" % [f.clusters.size(), Array(f.cut).size(), plan.mark()])
	quit()

func _thousands(n: int) -> String:
	var s := str(n)
	return s.left(-3) + "," + s.right(3) if s.length() > 3 else s
