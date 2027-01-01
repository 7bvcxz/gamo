extends "res://tests/test_theme.gd"
## Steps 58-60 (#291-#293): every theme that is finished, as a player gets it, its pack and all. That it is worn, whole, with its own music, sounds, shapes and
## plates; that what is written can be read on what it is written on, and no two states look alike; that its trees and houses stand where the rules' walls
## are, keep their outline far off and cost no more than they may; that its loops go round, title and field have their own piece and the player's volume
## holds; and that the same hands do the same in it, to the last number.
const Shapes := preload("res://src/view/shapes.gd")
const Plate := preload("res://themes/plate.gd")
const Farm := preload("res://src/view/farm.gd")
const Gear := preload("res://src/view/gear.gd")
const Looks := preload("res://tests/test_looks.gd")
var Marks: GDScript = load("res://src/view/landmarks.gd")
## What is written, and on what.
const WRITTEN := [["text.main", "glass.plate"], ["text.main", "glass.panel"], ["text.main", "glass.card"], ["text.main", "glass.page"], ["text.small", "glass.panel"], ["text.head", "glass.panel"], ["text.row", "glass.panel"],
	["gold.money", "glass.plate"], ["gold.main", "glass.plate"], ["gold.main", "glass.page"], ["good.gain", "glass.plate"], ["good.text", "glass.panel"], ["gold.ink", "gold.main"], ["title.ink", "title.first"], ["title.pale", "title.glass"], ["title.badge_ink", "title.pale"], ["text.cold", "glass.page"], ["text.cold", "glass.card"], ["title.stopped", "title.outline"], ["feast.text", "edge.text"]]      # (the last two: a price one cannot pay, #291's review)
## What has to be told from one another at a glance. The first of each is compared with all the others of its row.
const APART := [["lamp.good", "lamp.full", "lamp.idle", "lamp.off"], ["lamp.full", "lamp.waits", "lamp.off"], ["good.main", "warn.bad", "text.idle"], ["sign.can", "sign.cannot"], ["map.corn", "map.cut", "map.home"], ["map.me", "map.paper", "map.corn", "map.road"], ["map.gate", "map.gate_open", "map.paper"], ["gold.main", "glass.node", "glass.off"], ["good.done", "text.cold", "gold.main"], ["lamp.idle", "lamp.rests", "lamp.waits"]]
const READS := 4.5
var solids: Array = []                     # of the rules' world: {kind, x, z, size, turn, solid}
var only := OS.get_environment("THEME")

func run() -> void:
	var book: Array = JSON.parse_string(FileAccess.get_file_as_string(Wardrobe.CATALOGUE))["themes"]
	var finished: Array = book.filter(func(t: Dictionary) -> bool: return t["ready"] and t["id"] != "golden_harvest" and only in ["", t["id"]])
	plates()
	var told := await sitting(&"golden_harvest")
	for t: Dictionary in finished:
		await worn_and_heard(t)
		written(t["name"])
		shapes(t["name"])
		sounds(t["name"])
		ok(await sitting(StringName(t["id"])) == told and told.size() == 10, "%s: the same hands have the same farm after each of ten seconds" % t["name"])
		Look.wear(Dress.of(load(Profile.DEFAULT)))
	main = null
	await create_timer(0.3).timeout
	print("%d themes" % finished.size())
	print("%s dresses (%d checks)" % ["PASS" if failures == 0 and checks >= 3 + 12 * finished.size() and not finished.is_empty() else "FAILED", checks])
	quit(mini(failures, 100) if not finished.is_empty() else 99)

func add_themes() -> void:
	pass

## As on a screen: how bright, and how much brighter one is than the other.
static func bright(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b

static func reads(a: Color, b: Color) -> float:
	var x := bright(a)
	var y := bright(b)
	return (maxf(x, y) + 0.05) / (minf(x, y) + 0.05)

## Ten plates on the glass were sixty draw calls: a plate is one.
func plates() -> void:
	var code: String = (Plate as GDScript).source_code
	ok(code.count("RenderingServer.canvas_item_add") == 1, "a drawn plate is given to the screen in one piece")
	var b: StyleBox = Plate.new()
	for what: Array in [["line", Color.WHITE], ["inner", Color.WHITE], ["glow", Color(0, 0, 0, 0.4)], ["reach", 4.0], ["screws", Color.WHITE], ["bars", Color(1, 1, 1, 0.1)], ["dash", Color.WHITE], ["twice", true], ["shake", 0.8]]:
		b.set(what[0], what[1])
	for corner: String in ["round", "cut", "notch", "square", "wave"]:
		b.set("corner", corner)
		b.set("_at", PackedVector2Array())
		b.set("_hue", PackedColorArray())
		b.set("_tri", PackedInt32Array())
		b.call("_work_out", Rect2(10, 20, 180, 60))
		var at: PackedVector2Array = b.get("_at")
		var tri: PackedInt32Array = b.get("_tri")
		var far := Rect2(10, 20, 180, 60).grow(8.0)
		ok(at.size() == (b.get("_hue") as PackedColorArray).size() and tri.size() % 3 == 0 and tri.size() > 300 and Array(tri).all(func(i: int) -> bool: return i < at.size()) and Array(at).all(func(p: Vector2) -> bool: return far.has_point(p)), "%s corners: %d triangles, none outside the plate and its glow" % [corner, tri.size() / 3])

## From the title, by the wardrobe; into a farm and back; the player's volume.
func worn_and_heard(t: Dictionary) -> void:
	var id := StringName(t["id"])
	var says: String = t["name"]
	await begin(true)
	await ticks(20)
	ok(main.music.wants == "title", "%s: the title has its music" % says)
	main.wardrobe.wear(id)
	ok(await until(idle, 6000) and worn() == id and Look.worn().wrong.is_empty() and Look.worn().profile.state == "whole", "%s is worn, %d ms after it was asked for" % [says, main.wardrobe.took_ms])
	var dress: RefCounted = Look.worn()
	var usual: RefCounted = Dress.of(load(Profile.DEFAULT))
	for piece: String in ["title", "rows"]:
		var own: AudioStreamOggVorbis = main.music._players[piece].stream
		ok(own == dress.music(piece) and own != usual.music(piece) and own.loop and own.get_length() > 60.0 and float(dress.peak(piece)) in [dress.profile.peaks.get(StringName(piece), -1.0)], "%s: %s is its own, goes round after %.0f s, and it is known how loud it can be (%.2f)" % [says, piece, own.get_length(), dress.peak(piece)])
	# what is multiplied onto a picture to put it back never turns it black (#292's review: the themes of light plates have dark words)
	var black := []
	for n: StringName in [&"text.idle", &"text.cannot", &"text.tab", &"text.tab_shut", &"text.dim"]:
		var by: Color = Look.faded(n, 0.5)
		if by.get_luminance() <= 0.35 and by.a > 0.9:
			black.append(String(n))
	var code := ""
	for f: String in ["hud", "upgrades", "hotbar", "upgrade_card", "lab", "title", "bonuses", "keys", "guide"]:
		code += FileAccess.get_file_as_string("res://src/view/%s.gd" % f)
	code += FileAccess.get_file_as_string("res://src/view/map.gd")
	var drawn := RegEx.create_from_string("draw_texture_rect\\([^\\n]*Look\\.c\\(&\"text\\.").search_all(code).size() + int(code.contains("draw_circle(there, 15.0, Look.c(&\"text."))      # (rims of pale rounds may be of that colour: bonuses.gd, keys.gd)
	var kept := FileAccess.get_file_as_string("res://src/view/style.gdshaderinc").contains("abs(turned)") and FileAccess.get_file_as_string("res://src/view/paint.gdshader").contains("abs(dot(NORMAL, VIEW))") and FileAccess.get_file_as_string("res://src/view/title.gd").contains("absf(PALE.get_luminance() - ink.get_luminance())") and FileAccess.get_file_as_string("res://tests/play/theme_preview.gd").contains("for i in 45:")
	ok(drawn == 0 and kept, "%s: no picture or round is drawn in the colour of words (%d), and what was mended for light plates and for the ink is still there" % [says, drawn])
	ok(Look.number(&"air.around") <= 0.9 or Look.c(&"sky.low").get_luminance() < 0.3, "%s: by day the light around is no more than 0.9 (%.2f): at 1.4 two thirds of a picture are burnt out" % [says, Look.number(&"air.around")])
	var light: bool = Look.c(&"text.main").get_luminance() < 0.5
	ok(Look.inked() == (Look.c(&"text.main") if light else Color.WHITE) and FileAccess.get_file_as_string("res://src/view/world_view.gd").contains("minf(c.b * much, 1.0)"), "%s: white pictures on the glass are %s, and no colour of the ground goes past the top" % [says, "in the colour of words" if light else "white"])
	if id == &"monochrome":
		ok(Look.marked(&"gold.main").get_luminance() < 0.8 and Look.marked(&"gold.touch").get_luminance() < 0.8, "%s: what is marked is not white as the unmarked is" % says)

		var hues := []
		for n: StringName in (dress.profile.colours as Dictionary).keys():
			var c: Color = Look.c(n)
			if maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) > 0.012:
				hues.append(String(n))
		for n: StringName in (dress.profile.paints as Dictionary).keys():
			var c := Color(String(dress.profile.paints[n]))
			if maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) > 0.012:
				hues.append(String(n))
		var rocket: RefCounted = Look.model(&"tool_rocket", func() -> RefCounted: return Shapes.new(), [])
		ok(hues.is_empty() and Look.c(&"ground.grass").s < 0.02 and rocket.corners() >= 4 * 14 * 6, "%s: nothing it names has a hue, what it does not name has none either, and the rocket has its four rings: %s" % [says, hues])
	var tints := RegEx.create_from_string("modulate = [^\\n]*Look\\.c\\(&\"text\\.").search_all(code).size() + int(not code.contains("Look.faded(&\"text.cannot\", 0.4, 0.80)"))
	ok(black.is_empty() and tints == 0, "%s: a picture that is put back grows pale and never black: %s, and %d places still multiply by the colour of words" % [says, black, tints])
	ok(dress.music("title") != dress.music("rows"), "%s: the title and the field have each a piece of their own" % says)
	var lies: StyleBox = Look.plate(&"panel", Color.WHITE, 12.0, 4)
	ok(lies.get_script() == Plate and lies.get_margin(SIDE_LEFT) == 4.0 and lies.get_margin(SIDE_TOP) == 4.0, "%s: its plates are its own, and what stands on one stands where it does on the usual one" % says)
	main.choose(1, true)
	await until(func() -> bool: return not main.titled, 3000)
	await ticks(4)
	solids = main.rules.landmarks
	ok(main.music.wants == "rows" and worn() == id, "%s: and in the farm the other piece is asked for" % says)
	for i in 400:
		await process_frame
		if float(main.music.share["rows"]) == 1.0:
			break
	var full: float = main.music.level("rows")
	main.settings.music_loud = 0.5
	main.music.gain = main.settings.music_gain()
	await ticks(2)
	var half: float = main.music.level("rows")
	main.music.gain = 0.0
	for i in 60:
		await process_frame
	ok(full > 0.5 and half < full and half > 0.0 and main.music.level("rows") == 0.0 and main.music.peak() == 0.0, "%s: the player's volume holds for it: %.2f, %.2f, and nothing when it is off" % [says, full, half])
	ok(main.sound._files.size() == Profile.slots()["files"]["sounds"].size() - 1 and main.sound._wind.stream == dress.sound("wind") and main.sound._files.keys().all(func(n: String) -> bool: return main.sound._files[n] == dress.sound(n)), "%s: every one of %d sounds is the one it has for it, and the wind" % [says, main.sound._files.size()])
	await done()
	Look.wear(dress)

func over(c: Color, below: Color) -> Color:
	return below.lerp(Color(c, 1.0), c.a)

func written(says: String) -> void:
	var behind: Array = [Look.c(&"ground.home"), Look.c(&"sky.low"), Look.c(&"ground.earth")]
	var poor := []
	for w: Array in WRITTEN:
		var text := Look.c(StringName(w[0]))
		var least := 99.0
		for b: Color in behind:
			least = minf(least, reads(text, over(Color(Look.c(StringName(w[1])), 0.86), b)))
		if least < READS:
			poor.append("%s on %s %.1f" % [w[0], w[1], least])
	ok(poor.is_empty(), "%s: everything that is written can be read on what it is written on: %s" % [says, poor])
	var alike := []
	for row: Array in APART:
		var a := Look.c(StringName(row[0]))
		for n: String in row.slice(1):
			var b := Look.c(StringName(n))
			if Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.16:
				alike.append("%s and %s" % [row[0], n])
	ok(alike.is_empty(), "%s: no state looks like another: %s" % [says, alike])

func triangles(s: RefCounted) -> int:
	return s.corners() / 3

func shapes(says: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	var most := {"oak": [2000, 400, 120], "great_oak": [3500, 800, 160], "pine": [900, 300, 150], "palm": [1600, 600, 90], "boulder": [700, 150, 70], "windmill": [2400, 1200, 330], "lighthouse": [3600, 2000, 540]}
	var wrong := []
	var cost := []
	var names: Array = Shapes.looks()["matters"].keys()
	for kind: String in most:
		if not Look.worn().made.has(StringName(kind)):
			continue
		var made: Array = range(3).map(func(level: int) -> RefCounted: return Look.model(StringName(kind), Callable(Marks, kind).bind(level), [level]))
		var box := AABB(made[0]._at[0], Vector3.ZERO)
		for s: RefCounted in made:
			for p: Vector3 in s._at:
				box = box.expand(p)
		var seen: Array = made.map(func(s: RefCounted) -> PackedByteArray: return Looks.outline(s, box))
		for level in [1, 2]:
			var both := 0
			var either := 0
			for i in seen[0].size():
				both += seen[0][i] & seen[level][i]
				either += seen[0][i] | seen[level][i]
			if both / float(either) < ([0.50, 0.34] if kind == "palm" else [0.66, 0.50])[level - 1]:
				wrong.append("%s %d: %.0f%% of its outline" % [kind, level, 100.0 * both / either])
		for level in 3:
			if triangles(made[level]) > most[kind][level]:
				cost.append("%s %d: %d of %d" % [kind, level, triangles(made[level]), most[kind][level]])
		var passes: Array = ["leaves", "needles", "frond", "leaf"] + (["lit"] if kind in ["oak", "great_oak", "pine", "palm"] else [])      # (what shines in a crown is no wall)
		var most_out := 0.0
		for l: Dictionary in solids.filter(func(d: Dictionary) -> bool: return d["kind"] == kind):      # as tests/test_looks.gd has it of the usual ones
			var solid: Rect2 = l["solid"]
			var turned := Basis(Vector3.UP, float(l["turn"])).scaled(Vector3.ONE * float(l["size"]))
			for i in made[0]._at.size():
				var at: Vector3 = turned * made[0]._at[i]
				if at.y > 0.35 and at.y < 1.5 and not names[int(made[0]._which[i].x)] in passes:
					var from := Vector2(at.x + float(l["x"]), at.z + float(l["z"]))
					most_out = maxf(most_out, maxf(maxf(solid.position.x - from.x, from.x - solid.end.x), maxf(solid.position.y - from.y, from.y - solid.end.y)))
		if most_out > 0.60:
			wrong.append("%s stands out of its wall by %.2f m at the height of a body" % [kind, most_out])
	for s: Array in [["house", Farm.house.bind(data), [data], 9000], ["house_far", Farm.house_from_afar.bind(data), [data], 2200], ["machine", Farm.machine, [], 5000], ["stall", Farm.stall, [], 4800]]:
		var is_now := triangles(Look.model(StringName(s[0]), s[1], s[2]))
		if is_now > s[3]:
			cost.append("%s: %d of %d" % [s[0], is_now, s[3]])
	for id: String in ["rake", "vacuum", "gun", "rocket"]:
		var is_now: int = (Gear.mesh(id, null) as ArrayMesh).get_faces().size() / 3
		if is_now > 4800:
			cost.append("%s: %d of 4800" % [id, is_now])
	ok(wrong.is_empty(), "%s: what it makes stands where the walls are and keeps its outline far off: %s" % [says, wrong])
	ok(cost.is_empty(), "%s: and costs no more than it may: %s" % [says, cost])
	# one walks in at the front of the house: nothing of it hangs or stands there
	var house: RefCounted = Look.model(&"house", Farm.house.bind(data), [data])
	var door := AABB(Vector3(-1.9, 0.25, 1.4), Vector3(3.8, 1.75, 1.6))
	var there := 0
	for p: Vector3 in house._at:
		there += int(door.has_point(p))
	var usual: int = Array((Farm.house(data) as RefCounted)._at).filter(func(p: Vector3) -> bool: return door.has_point(p)).size()
	ok(there <= usual, "%s: the way into the shop is free (%d corners there, %d in the usual house)" % [says, there, usual])

func sounds(says: String) -> void:
	var dress: RefCounted = Look.worn()
	var usual: RefCounted = Dress.of(load(Profile.DEFAULT))
	var wrong := []
	for n: String in Profile.slots()["files"]["sounds"]:
		var own: AudioStreamWAV = dress.sound(n)
		var was: AudioStreamWAV = usual.sound(n)
		var most := 0
		for i in range(0, own.data.size() - 1, 2):
			most = maxi(most, absi(own.data.decode_s16(i)))
		if own == was or most < 1300 or most > 16500:
			wrong.append("%s: %s" % [n, "the usual one" if own == was else "up to %.3f" % (most / 32768.0)])
		if own.loop_mode != was.loop_mode or (own.loop_mode != AudioStreamWAV.LOOP_DISABLED and (own.get_length() < 0.4 or own.loop_begin != 0 or own.loop_end < int(own.get_length() * own.mix_rate * 0.98))):
			wrong.append("%s goes round otherwise" % n)
		if own.loop_mode == AudioStreamWAV.LOOP_DISABLED and own.get_length() > maxf(was.get_length() * 2.5, 0.5):
			wrong.append("%s: %.1f s and not %.1f" % [n, own.get_length(), was.get_length()])
	ok(wrong.is_empty(), "%s: all its sounds are its own, can be heard, are never too loud, and go round where they should: %s" % [says, wrong])

## Ten seconds of the same hands.
func sitting(id: StringName) -> PackedStringArray:
	var worn_now: RefCounted = Look.worn()
	Look.wear(worn_now if worn_now.id == id else Dress.of(load(Profile.DEFAULT)))
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = false
	main.smooth = false
	main.stamps = false
	main.luck_seed = 77
	main.world_open = true
	root.add_child(main)
	main.set_physics_process(false)
	if Look.worn().id != id:
		await main.put_on(worn_now)
	main.new_game(true)
	var r: RefCounted = main.rules
	r.guide = r.asks.size()
	r.qa = true
	r.cents = 9000000
	r.own_robot()
	var told: PackedStringArray = []
	for n in 600:
		var hands: Dictionary = r.NOTHING.duplicate()
		hands["move"] = Vector2(sin(n * 0.013), 1.0 if n % 200 < 140 else -0.4)
		hands["look"] = Vector2(0.004 * sin(n * 0.05), 0.0)
		hands["harvest"] = n % 40 < 25
		hands["tool"] = ["hand", "rake", "vacuum", "gun", "rocket"][n / 120] if n % 120 == 0 else ""
		r.step(hands)
		main.view.show_tick()
		main.hud.show_tick(r, false, false)
		if n % 60 == 59:
			told.append(JSON.stringify(r.to_save(), "", true, true).sha256_text())
	main.set_paused(true)
	await done()
	return told
