extends "res://tests/test_controls.gd"
## Step 56 (#289): themes. What a profile may say and what is refused; that everything drawn asks for its look by a name that every theme can answer to;
## a pack that is whole, cut off, damaged, of another theme or not there; one theme after the other over a game that is paused, with nothing of the rules,
## the save or the hands touched, and the same sitting to the last number whatever is worn; what is called off, and what comes only when the world stands;
## the player's setting, and what is given back.
## Themes of this test: tests/themes/grey.tres (every colour gone) and rough.tres (other shapes, plates and shaders), and a pack made here by tools/build_pack.py.
const Look := preload("res://src/theme/look.gd")
const Dress := preload("res://src/theme/dress.gd")
const Pack := preload("res://src/theme/pack.gd")
const Profile := preload("res://src/theme/profile.gd")
const Settings := preload("res://src/settings.gd")
const Wardrobe := preload("res://src/theme/wardrobe.gd")
const LEAST := 60
var folder := ""
var made := {}

func run() -> void:
	names()
	refusals()
	packs()
	settings()
	await on_and_off()
	await in_the_middle()
	await called_off()
	await what_does_not_come()
	await the_same_sitting()
	main = null
	await create_timer(0.3).timeout
	print("%s theme (%d checks)" % ["PASS" if failures == 0 and checks >= LEAST else "FAILED", checks])
	quit(mini(failures, 100) if checks >= LEAST else 99)

func scripts(of := "res://src") -> Array:
	var out := []
	for f: String in DirAccess.get_files_at(of):
		if f.get_extension() in ["gd", "gdshader", "gdshaderinc"]:
			out.append(of + "/" + f)
	for d: String in DirAccess.get_directories_at(of):
		out.append_array(scripts(of + "/" + d))
	return out

## Every name is known on both sides: whoever draws asks for one that is in the list, and the usual theme answers to all of them.
func names() -> void:
	var known: Dictionary = Profile.slots()
	var usual: Resource = load(Profile.DEFAULT)
	ok(usual.wrong().is_empty() and usual.state == "whole", "the usual theme is whole, and nothing is wrong with it: %s" % "; ".join(usual.wrong()))
	ok(usual.colours.keys().map(func(n: StringName) -> String: return String(n)) == known["colours"].keys() and usual.numbers.size() == known["numbers"].size(), "it has a colour for each of the %d names and all %d numbers" % [known["colours"].size(), known["numbers"].size()])
	# what an export writes empty, whatever is in the file: until #291 no theme had its own light in a browser, and a whole one could not be worn there at all
	var emptied := RegEx.create_from_string("@export[^\n]*: Packed\\w+Array = \\[")
	ok(scripts().all(func(path: String) -> bool: return emptied.search(FileAccess.get_file_as_string(path)) == null), "no list of a profile is one that the engine's export empties")
	var asked := {}
	var painted := {}
	var shapes := {}
	var called := RegEx.create_from_string("&\"([a-z]+\\.[a-z_]+)\"")
	var paints := RegEx.create_from_string("Look\\.paint\\(&\"([a-z_.]+)\"")
	var models := RegEx.create_from_string("Look\\.(?:model|shape)\\(&\"(\\w+)\"")
	var loose := []
	var plain := RegEx.create_from_string("Color\\((\"[0-9a-f]{6}\"|[0-9.]+, [0-9.]+, [0-9.]+)")
	const GLASS := ["hud", "hotbar", "keys", "guide", "upgrades", "upgrade_card", "map", "pause", "lab", "title", "touch", "bonuses", "sums", "sky", "water", "fuse"]
	for path: String in scripts():
		var text := FileAccess.get_file_as_string(path)
		for m in paints.search_all(text):
			painted[m.get_string(1)] = true
		for m in called.search_all(paints.sub(text, "", true)):
			asked[m.get_string(1)] = path
		for m in models.search_all(text):
			shapes[m.get_string(1)] = true
		if path.get_file().get_basename() in GLASS and path.ends_with(".gd"):
			for m in plain.search_all(text):
				if m.get_string(1) != "1, 1, 1":
					loose.append("%s: %s" % [path.get_file(), m.get_string()])
	var unknown := asked.keys().filter(func(n: String) -> bool: return not known["colours"].has(n) and not known["numbers"].has(n) and not known["paints"].has(n))
	ok(asked.size() > 180 and unknown.is_empty(), "%d names are asked for, and every one of them is in the list: %s" % [asked.size(), unknown])
	ok(painted.size() == known["paints"].size() and painted.keys().all(func(n: String) -> bool: return known["paints"].has(n)), "%d paints, the same as the list's" % painted.size())
	ok(shapes.keys().all(func(n: String) -> bool: return known["models"].has(n)) and shapes.size() > 50, "%d shapes have a name a theme can answer to" % shapes.size())
	ok(loose.is_empty(), "nothing on the glass, in the sky or on the water has a colour of its own: %s" % [loose.slice(0, 5)])
	var files: Dictionary = known["files"]
	ok(files["sounds"].all(func(n: String) -> bool: return ResourceLoader.exists("res://assets/sounds/%s.wav" % n)) and files["icons"].all(func(n: String) -> bool: return ResourceLoader.exists("res://assets/icons/%s.svg" % n)) and files["sounds"].size() == Array(DirAccess.get_files_at("res://assets/sounds")).filter(func(f: String) -> bool: return f.ends_with(".wav")).size(), "%d sounds, %d icons, %d pictures and %d pieces of music can be a theme's, and each is there in the usual one" % [files["sounds"].size(), files["icons"].size(), files["pictures"].size(), files["music"].size()])
	var book: Array = JSON.parse_string(FileAccess.get_file_as_string(Wardrobe.CATALOGUE))["themes"]
	ok(book.map(func(t: Dictionary) -> String: return t["name"]) == ["Golden Harvest", "Midnight Harvest", "Neon Corn", "Corn Laboratory", "Corn Odyssey", "Corn Sketchbook", "Pure Corn", "Monochrome", "Tiny Clay Farm"] and book[0]["ready"], "nine themes are named, and the usual one is ready")
	for t: Dictionary in book:
		if not ResourceLoader.exists(t["profile"]):
			ok(not t["ready"] and not t.has("pack"), "%s is not made yet, and the list says so" % t["name"])
			continue
		var p: Resource = load(t["profile"])
		ok(p.wrong().is_empty() and String(p.id) == t["id"] and (not t["ready"] or p.state == "whole") and (p.from_pack.is_empty() != t.has("pack")), "%s: its profile is right%s: %s" % [t["name"], "" if t["ready"] else ", and it is a draft", "; ".join(p.wrong())])
	var out := []
	ok(OS.execute("python3", ["-I", ProjectSettings.globalize_path("res://tools/build_pack.py"), "--check"], out) == 0, "and every pack is what its folder makes: %s" % String(out[0]).strip_edges().replace("\n", ", "))

func profile(with: Dictionary) -> Resource:
	var p := Profile.new()
	p.id = &"test"
	for k: String in with:
		p.set(k, with[k])
	return p

func refusals() -> void:
	ok(profile({}).wrong().is_empty(), "a profile that says nothing but its name is right: all of it is the usual theme's")
	for what: Array in [
		[{"format": 2}, "a format this game does not know"],
		[{"id": &""}, "one without a name"],
		[{"colours": {&"gold.mian": "ffffff"} as Dictionary[StringName, String]}, "a colour nobody asks for"],
		[{"colours": {&"gold.main": "yellowish"} as Dictionary[StringName, String]}, "a colour that is none"],
		[{"paints": {&"farm.blue": "0000ff"} as Dictionary[StringName, String]}, "a paint nobody uses"],
		[{"tones": {&"wood": {"tint": "ffffff", "keep": 1.5}} as Dictionary[StringName, Dictionary]}, "a tone out of its bounds"],
		[{"tones": {&"cheese": {"light": 1.0}} as Dictionary[StringName, Dictionary]}, "a matter that is none"],
		[{"tones": {&"wood": {"loud": 1.0}} as Dictionary[StringName, Dictionary]}, "a tone with a part that is none"],
		[{"numbers": {&"air.sun": NAN} as Dictionary[StringName, float]}, "a sun that is no number"],
		[{"numbers": {&"air.sun": 90.0} as Dictionary[StringName, float]}, "a sun that burns the picture out"],
		[{"style": PackedStringArray(["BLOOM"])}, "a style no shader knows"],
		[{"feel": {&"hit": {"from": "rules"}} as Dictionary[StringName, Dictionary]}, "a theme that would say when something is heard"],
		[{"feel": {&"hit": {"loud": 4.0}} as Dictionary[StringName, Dictionary]}, "one that is too loud"],
		[{"from_pack": PackedStringArray(["sounds/boom"])}, "a sound no slot is for"],
		[{"state": "whole"}, "one that calls itself whole and is empty"],
	]:
		var d: RefCounted = Dress.of(profile(what[0]))
		ok(not d.wrong.is_empty(), "%s is refused: %s" % [what[1], String(d.wrong[0]).left(90) if not d.wrong.is_empty() else "-"])
	ok(not Dress.of(profile({"from_pack": PackedStringArray(["sounds/tap"])})).wrong.is_empty(), "and one whose pack did not bring what it says")

## A pack out of the game's own files, by the tool that makes the real ones.
func packs() -> void:
	folder = ProjectSettings.globalize_path("user://packs_of_the_test/")
	for d: String in ["music", "sounds", "icons", "pictures"]:
		DirAccess.make_dir_recursive_absolute(folder + "in/" + d)
	for f: Array in [["music/title.ogg", "music/title.ogg"], ["music/rows.ogg", "music/title.ogg"], ["sounds/tap.wav", "sounds/pop_1.wav"], ["sounds/wind.wav", "sounds/sale.wav"], ["icons/corn.svg", "icons/coin.svg"], ["pictures/matter.png", "ground/matter.png"]]:
		DirAccess.copy_absolute(ProjectSettings.globalize_path("res://assets/" + String(f[1])), folder + "in/" + String(f[0]))
	var out := []
	var rc := OS.execute("python3", ["-I", ProjectSettings.globalize_path("res://tools/build_pack.py"), "--from", folder + "in", "--id", "packed", "--version", "0.1.0", "--out", folder + "packed.pack"], out, true)
	made = JSON.parse_string(out[0]) if rc == 0 else {}
	ok(rc == 0 and made["slots"].size() == 6, "the tool packs six things: %s" % String(out[0]).left(160))
	var bytes := FileAccess.get_file_as_bytes(folder + "packed.pack")
	var is_to_be := {"id": "packed", "version": "0.1.0", "sha256": made["sha256"]}
	var p: RefCounted = Pack.of(bytes, is_to_be)
	var things := {}
	for f: Dictionary in p.files:
		things[f["slot"]] = p.thing(f)
	ok(p.wrong == "" and things["music/title"] is AudioStreamOggVorbis and things["sounds/tap"] is AudioStreamWAV and things["icons/corn"].get_width() == 128 and (things["pictures/matter"] as Texture2DArray).get_layers() == 8, "and each comes out as what it is")
	ok(as_packed(things["sounds/tap"]), "a sound to the last bit")
	var cut := bytes.slice(0, bytes.size() - 1000)
	var hurt := bytes.duplicate()
	hurt[bytes.size() - 500] = hurt[bytes.size() - 500] ^ 255
	var other := bytes.duplicate()
	other[0] = 0
	for bad: Array in [[cut, "one that is cut off"], [hurt, "one with a byte that is another"], [other, "something that is no pack"], [PackedByteArray(), "nothing"], [bytes.slice(0, 40), "the first forty bytes"]]:
		ok(Pack.of(bad[0], is_to_be).wrong != "", "%s is refused: %s" % [bad[1], Pack.of(bad[0], is_to_be).wrong])
	# what no tool of ours makes, with the right sum of itself
	var open_too_far: PackedByteArray = altered(bytes, func(list: Dictionary) -> void: list["files"][0]["open"] = Pack.MOST_OPEN + 1)
	ok(Pack.of(open_too_far, {}).wrong.contains("larger"), "one that would be larger unpacked than a theme may be: %s" % Pack.of(open_too_far, {}).wrong)
	for odd: Variant in [null, [], "7", {}]:
		ok(Pack.of(altered(bytes, func(list: Dictionary) -> void: list["files"][1]["at"] = odd), {}).wrong != "", "%s for a number is refused" % [odd])
	var wav := FileAccess.get_file_as_bytes("res://assets/sounds/pop_1.wav")
	var large := Image.create_empty(Pack.LARGEST + 1, 2, false, Image.FORMAT_RGB8).save_png_to_buffer()
	for f: Array in [["wav", wav.slice(0, 44), "the head of a sound"], ["wav", wav.slice(0, wav.size() / 2), "half a sound"], ["ttf", wav, "a font that is a sound"], ["png", large, "a picture no phone can hold"]]:
		ok(Pack._made({"slot": "pictures/grain" if f[0] == "png" else "x/y", "kind": f[0]}, f[1]) == null, "%s cannot be opened" % f[2])
	ok(Pack._made({"slot": "sounds/tap", "kind": "wav"}, wav) != null and Pack._made({"slot": "fonts/text", "kind": "ttf"}, FileAccess.get_file_as_bytes("res://assets/fonts/NotoSansKR-subset.ttf")) != null, "a whole one can")
	# the same without the catalogue's word for it: the list inside is not believed either
	var loose: RefCounted = Pack.of(cut, {})
	ok(loose.wrong != "", "also when nobody says what it is to be: %s" % loose.wrong)
	loose = Pack.of(hurt, {})
	var seen := ""
	for f: Dictionary in loose.files:
		if loose.thing(f) == null:
			seen = loose.wrong
	ok(seen.contains("damaged"), "and the thing the wrong byte is in: %s" % seen)
	ok(Pack.of(bytes, {"id": "grey"}).wrong != "" and Pack.of(bytes, {"id": "packed", "version": "0.2.0"}).wrong != "", "the pack of another theme or of another version is not taken for it")

## The pack with something else in its list.
func altered(bytes: PackedByteArray, how: Callable) -> PackedByteArray:
	var long := bytes.decode_u32(4)
	var list: Dictionary = JSON.parse_string(bytes.slice(8, 8 + long).get_string_from_utf8())
	how.call(list)
	var head := JSON.stringify(list).to_utf8_buffer()
	var out := bytes.slice(0, 8)
	out.encode_u32(4, head.size())
	return out + head + bytes.slice(8 + long)

## The tap of the test's pack is the usual theme's first pop: its samples, as they are in the file.
func as_packed(s: AudioStreamWAV) -> bool:
	var raw := FileAccess.get_file_as_bytes("res://assets/sounds/pop_1.wav")
	return s.data.size() > 2000 and s.data == raw.slice(raw.size() - s.data.size())

func settings() -> void:
	const PATH := Settings.PATH
	var s := Settings.new()
	s.read()
	ok(s.theme == &"golden_harvest", "a player who never chose has the usual theme")
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"look": 1.4, "swapped": true, "sound": true, "loud": 0.5, "music": false, "music_loud": 0.8, "buzz": true, "calm": false, "keys": Settings.KEYS}))      # as 0.1.12 writes it
	f.close()
	s = Settings.new()
	s.read()
	ok(s.theme == &"golden_harvest" and s.look == 1.4 and s.swapped and not s.music, "who comes from 0.1.12 has it too, and everything they had set")
	s.theme = &"grey"
	s.write()
	s = Settings.new()
	s.read()
	ok(s.theme == &"grey" and s.look == 1.4, "and it is kept")
	for bad: Variant in [7, "../../etc", "", null, {}]:
		f = FileAccess.open(PATH, FileAccess.WRITE)
		f.store_string(JSON.stringify({"theme": bad, "look": 1.4}))
		f.close()
		s = Settings.new()
		s.read()
		ok(s.theme == &"golden_harvest" and s.look == 1.4, "%s for a theme is not believed, and the rest is read" % [bad])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

## The scene, with the test's own themes in its catalogue.
func begin(titled := false) -> void:
	Look.wear(Dress.of(load(Profile.DEFAULT)))
	main = load("res://scenes/main.tscn").instantiate()
	main.title_first = titled
	main.world_open = true
	main.quits = false
	root.add_child(main)
	add_themes()
	await ticks(3)

func add_themes() -> void:
	var w: Node = main.wardrobe
	w.folder = folder
	var packed := profile({"id": &"packed", "from_pack": PackedStringArray(made["slots"])})
	ResourceSaver.save(packed, "user://packed.tres")
	for t: Dictionary in [{"id": "grey", "profile": "res://tests/themes/grey.tres"}, {"id": "rough", "profile": "res://tests/themes/rough.tres"}, {"id": "packed", "profile": "user://packed.tres", "pack": made}, {"id": "gone", "profile": "user://packed.tres", "pack": {"file": "nobody.pack", "bytes": 10, "sha256": ""}}, {"id": "no_profile", "profile": "res://themes/nobody.tres"}, {"id": "badly", "ready": true, "profile": "user://badly.tres"}]:
		t["ready"] = true
		t["name"] = t["id"]
		w.all.append(t)
		w.states[StringName(t["id"])] = {"is": "", "part": 0.0, "why": ""}
	ResourceSaver.save(profile({"id": &"badly", "numbers": {&"air.sun": 90.0} as Dictionary[StringName, float]}), "user://badly.tres")

func done() -> void:
	main.queue_free()
	await create_timer(0.25).timeout

func until(what: Callable, frames := 1500) -> bool:
	for i in frames:
		if what.call():
			return true
		await process_frame
	return false

func worn() -> StringName:
	return main.wardrobe.worn()

func idle() -> bool:
	return not main.wardrobe.busy()

func letters() -> String:
	return JSON.stringify(main.rules.to_save(), "", true, true)

func nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))

## One after the other over a paused game.
func on_and_off() -> void:
	await begin()
	var r: RefCounted = main.rules
	r.corn = 7
	r.cents = 4321
	await ticks(30)
	main.set_paused(true)
	await ticks(3)
	var before := letters()
	var tick: int = r.tick
	var had := nodes()
	var usual_corn: Texture2D = main.hud.corn_icon.texture
	var usual_atlas: Texture2D = (usual_corn as AtlasTexture).atlas
	var first: Node = main.view
	main.wardrobe.wear(&"grey")
	ok(worn() == &"golden_harvest" and main.wardrobe.busy() and main.view == first, "asked for, it is not there at once: what was seen is still seen")
	ok(await until(idle) and worn() == &"grey", "and then it is worn, %d ms after it was asked for" % main.wardrobe.took_ms)
	ok(main.view != first and not is_instance_valid(first) and main.view.get_index() == 0, "all of the old picture is gone, and the new one is in its place")
	ok(letters() == before and r.tick == tick and main.paused, "nothing in the farm is another: not a tick, not a cent, and the game is paused as it was")
	var c: Color = Look.c(&"gold.main")
	ok(main.sheet._shade.color == Look.c(&"glass.pause", 0.62) and is_equal_approx(main.sheet._shade.color.r, main.sheet._shade.color.b), "and so is the page that is open while it changes")
	ok(is_equal_approx(c.r, c.g) and main.hud.cash.get_theme_color("font_color") == Look.c(&"gold.money"), "what is written on the glass is in its colours")
	ok(main.hud.corn_icon.texture == usual_corn and (usual_corn as AtlasTexture).atlas != usual_atlas, "and the picture on it is the same thing with another drawing in it")
	var walls: String = var_to_str(r.solids)
	var stands: String = var_to_str(main.view._stands.keys().map(func(id: String) -> Vector3: return main.view._stands[id]["at"]))
	r.news = []
	main.wardrobe.wear(&"rough")
	await until(idle)
	ok(r.news.is_empty(), "nobody is told anything of it: %s" % [r.news])
	var house: Mesh = main.view._homes[0].mesh
	ok(worn() == &"rough" and main.view.get_children().any(func(n: Node) -> bool: return n is MeshInstance3D and n.mesh != null and n.mesh.get_surface_count() > 0 and n.mesh.surface_get_material(0) is ShaderMaterial and (n.mesh.surface_get_material(0) as ShaderMaterial).shader.code.contains("#define INK")), "another over that one: its shaders draw otherwise")
	ok(var_to_str(r.solids) == walls and walls.length() > 1000 and var_to_str(main.view._stands.keys().map(func(id: String) -> Vector3: return main.view._stands[id]["at"])) == stands and letters() == before, "its shapes are others and the rules' walls the same")
	main.wardrobe.wear(&"packed")
	await until(idle)
	ok(worn() == &"packed" and as_packed(main.sound._files["tap"]), "one with a pack: a tap is heard by its own sound")
	ok(main.sound._files["pop_2"] == load("res://assets/sounds/pop_2.wav"), "and what it did not bring by the usual one")
	ok(main.music._players["rows"].stream == Look.worn().music("rows") and main.music._players["rows"].stream != load("res://assets/music/rows.ogg") and main.music._players["rows"].stream.loop, "its music is its own, and goes round")
	main.wardrobe.wear(&"golden_harvest")
	await until(idle)
	ok(worn() == &"golden_harvest" and (usual_corn as AtlasTexture).atlas == usual_atlas and letters() == before, "and back to the usual one")
	var least := nodes()
	for i in 6:
		main.wardrobe.wear([&"grey", &"packed", &"golden_harvest"][i % 3])
		await until(idle)
	for i in 12:                              # (what is made ready beforehand is there for four frames)
		await process_frame
	ok(absi(nodes() - least) <= 4 and absi(nodes() - had) <= 8, "nine changes later there are as many nodes as at the beginning: %d, %d, %d" % [had, least, nodes()])
	ok(main.wardrobe._kept.size() <= Wardrobe.KEPT + 1, "and no more than %d themes' things are kept" % (Wardrobe.KEPT + 1))
	ok(main.music.find_children("*", "AudioStreamPlayer", true, false).size() <= 3, "of the music never more than two pieces and one that goes")
	main.set_paused(false)
	await ticks(20)
	ok(r.tick == tick + 20 or r.tick == tick + 19 or r.tick == tick + 21, "the game goes on where it was: %d and %d" % [tick, r.tick])
	await done()

## In the middle of everything: corn on the ground, popcorn in the machine, a robot at work, a rocket in the air, keys held down.
func in_the_middle() -> void:
	await begin()
	var r: RefCounted = main.rules
	r.qa = true
	r.guide = r.asks.size()
	r.cents = 9000000
	r.own_robot()
	r.porter = true
	r.corn = 30
	r.hold("rocket")
	to_corn()
	r.pos.z += 5.0
	r.pitch = 0.3
	key(KEY_F, true)
	key(KEY_W, true)
	for i in 200:
		await physics_frame
		if r.flying.size() == 1 and r.tick > int(r.flying[0]["fired"]) + 4:
			break
	key(KEY_F, false)
	main.set_paused(true)
	await ticks(2)
	var flies: int = r.flying.size()
	ok(flies == 1, "a rocket is on its way")
	var before := letters()
	var eye: Transform3D = main.view.camera.transform
	main.wardrobe.wear(&"rough")
	key(KEY_W, false)                         # let go while the other one is made
	key(KEY_F, true)                          # and another pressed on the page: it is the page's
	await until(idle)
	ok(worn() == &"rough" and r.flying.size() == flies and letters() == before, "another theme while it flies: it is where it was, and everything else is")
	ok(main.view.camera.transform.is_equal_approx(eye), "and the eye looks from there to there")
	ok(main.view.robot != null and main.view.porter != null and main.sound.workers != null, "both robots are drawn")
	var at: Vector3 = r.pos
	main._go_on()
	await ticks(15)                           # (they were on their way, and come to a stand)
	at = r.pos
	await ticks(20)
	ok(r.pos.distance_to(at) < 0.001 and r.flying.size() + r.news.filter(func(n: Dictionary) -> bool: return n["kind"] == "fired").size() <= 2, "a key that was let go meanwhile walks nobody, and one that was pressed on the page fires nothing (%.2f m)" % r.pos.distance_to(at))
	key(KEY_F, false)
	await ticks(90)
	ok(r.flying.is_empty() and r.harvested > 0, "the rocket bursts after it, and cuts %d" % r.harvested)
	ok(main.view.workers.size() == 2 and main.sound.workers == main.view.workers, "and the robots are heard from the new picture")
	await done()

func called_off() -> void:
	await begin()
	main.wardrobe.wear(&"grey")
	await until(func() -> bool: return main.wardrobe.states[&"grey"]["is"] == "waiting", 60)
	ok(main.wardrobe.states[&"grey"]["is"] == "waiting" and worn() == &"golden_harvest", "asked for while the game goes on, it waits: a world that moves is not changed")
	main.set_paused(true)
	await until(func() -> bool: return main.wardrobe.states[&"grey"]["is"] == "making", 60)
	await process_frame
	await process_frame
	main._go_on()                             # in the middle of making it
	await ticks(20)
	ok(worn() == &"golden_harvest" and main.wardrobe.states[&"grey"]["is"] == "waiting", "the game goes on before it is whole: nobody sees half of it, and it waits")
	main.set_paused(true)
	main.wardrobe.wear(&"golden_harvest")
	main.wardrobe._kept = []
	main.wardrobe.wear(&"packed")
	await until(func() -> bool: return main.wardrobe.states[&"packed"]["is"] == "making", 60)
	var opened: RefCounted = main.wardrobe._whole
	main._go_on()
	await ticks(10)
	ok(main.wardrobe._whole == opened and opened != null and main.wardrobe.states[&"packed"]["is"] == "waiting", "what was opened for it is kept, and not fetched and opened once more")
	main.wardrobe.wear(&"grey")
	await ticks(3)
	main.set_paused(true)
	await until(idle)
	ok(worn() == &"grey", "at the next pause it comes")
	main.wardrobe.wear(&"rough")
	for i in 4:
		await process_frame
	main.wardrobe.cancel()
	await ticks(20)
	ok(worn() == &"grey" and idle() and main.wardrobe.states[&"rough"]["is"] == "" and Look.now.id == &"grey", "called off while it is made, the one before stays, all of it")
	main.wardrobe.wear(&"rough")
	main.wardrobe.wear(&"packed")
	main.wardrobe.wear(&"golden_harvest")
	main.wardrobe.wear(&"packed")
	await until(idle)
	await ticks(10)
	ok(worn() == &"packed" and main.wardrobe.all.all(func(t: Dictionary) -> bool: return main.wardrobe.states[StringName(t["id"])]["is"] == ""), "of four that are asked for one after the other the last is worn")
	ok(main.settings.theme == &"packed", "and it is the player's setting now")
	ok(root.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.get_script() == main.WorldView).size() == 1, "there is one world")
	# another save is chosen while it is made
	main.to_title()
	main.wardrobe.wear(&"rough")
	await process_frame
	await process_frame
	main.enter(true)
	await ticks(10)
	ok(not main.titled and worn() == &"rough" and idle() and main.view.is_inside_tree() and main.settings.theme == &"rough", "a farm opened meanwhile opens in it: its world is made anew anyway")
	ok(root.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.get_script() == main.WorldView).size() == 1, "and there still is one world")
	main.wardrobe._kept = []
	main.to_title()
	main.wardrobe.wear(&"packed")             # its pack is not opened yet
	main.enter(true)
	await until(func() -> bool: return main.wardrobe.states[&"packed"]["is"] == "waiting", 300)
	ok(worn() == &"rough" and main.wardrobe.wanted == &"packed" and main.wardrobe.states[&"packed"]["is"] == "waiting", "one that is not all here yet waits for the next time the world stands")
	main.to_title()
	await until(idle)
	ok(worn() == &"packed", "and comes then")
	main.wardrobe.wear(&"rough")
	await until(idle)
	ok(worn() == &"rough" and main.titled and main.view._still, "back on the title the other one comes, and the title's eye goes on round the farm")
	await done()

func what_does_not_come() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))
	await begin(true)
	for bad: Array in [[&"gone", "whose pack is not there"], [&"no_profile", "without a profile"], [&"badly", "with a sun out of its bounds"]]:
		main.wardrobe.wear(bad[0])
		await until(idle)
		var how: Dictionary = main.wardrobe.states[bad[0]]
		ok(worn() == &"golden_harvest" and how["is"] == "failed" and how["why"] != "" and main.settings.theme == &"golden_harvest", "a theme %s: the usual one stays, and it is said why: %s" % [bad[1], how["why"]])
	var bytes := FileAccess.get_file_as_bytes(folder + "packed.pack")
	bytes[bytes.size() - 300] = bytes[bytes.size() - 300] ^ 255
	var f := FileAccess.open("user://packs_of_the_test/hurt.pack", FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	for t: Dictionary in main.wardrobe.all:
		if t["id"] == "gone":
			t["pack"] = {"file": "hurt.pack", "bytes": bytes.size(), "sha256": made["sha256"]}
	var tap: AudioStream = main.sound._files["tap"]
	main.wardrobe.wear(&"gone")
	await until(idle)
	ok(worn() == &"golden_harvest" and main.wardrobe.states[&"gone"]["is"] == "failed" and main.sound._files["tap"] == tap and Look.now.id == &"golden_harvest", "a damaged pack: nothing of it is worn, not one sound: %s" % main.wardrobe.states[&"gone"]["why"])
	main.wardrobe.wear(&"packed")
	await until(idle)
	ok(worn() == &"packed", "and after it one that is whole comes")
	await done()
	# the setting of the next time
	var s := Settings.new()
	s.read()
	ok(s.theme == &"packed", "it was kept")
	s.theme = &"of_a_newer_build"
	s.write()
	await begin(true)
	ok(worn() == &"golden_harvest" and main.settings.theme == &"of_a_newer_build", "a theme this build does not know: the game begins in the usual one, and the setting stays for the build that does")
	await done()
	s.theme = &"golden_harvest"
	s.write()

## The same hands on the same farm, in three themes and in one that is changed on the way: every number of the rules is the same after every second.
func the_same_sitting() -> void:
	var sittings := {}
	for what: String in ["golden_harvest", "grey", "rough", "changed"]:
		Look.wear(Dress.of(load(Profile.DEFAULT)))
		main = load("res://scenes/main.tscn").instantiate()
		main.title_first = false
		main.smooth = false
		main.stamps = false
		main.luck_seed = 77
		main.world_open = true
		root.add_child(main)
		main.set_physics_process(false)
		if what in ["grey", "rough"]:
			await main.put_on(Dress.of(load("res://tests/themes/%s.tres" % what)))
		main.new_game(true)
		var r: RefCounted = main.rules
		r.guide = r.asks.size()
		r.qa = true
		r.cents = 9000000
		r.own_robot()
		var told: PackedStringArray = []
		for n in 900:
			var hands: Dictionary = r.NOTHING.duplicate()
			hands["move"] = Vector2(sin(n * 0.013), 1.0 if n % 200 < 140 else -0.4)
			hands["look"] = Vector2(0.004 * sin(n * 0.05), 0.0)
			hands["harvest"] = n % 40 < 25
			hands["jump"] = n % 170 == 0
			hands["tool"] = ["hand", "rake", "vacuum", "gun", "rocket"][n / 180] if n % 180 == 0 else ""
			r.step(hands)
			main.view.show_tick()
			main.hud.show_tick(r, false, false)
			if what == "changed" and n in [200, 500]:
				await main.put_on(Dress.of(load("res://tests/themes/%s.tres" % ["grey", "rough"][0 if n == 200 else 1])))
			if n % 60 == 59:
				told.append(JSON.stringify(r.to_save(), "", true, true).sha256_text())
		sittings[what] = told
		if what == "golden_harvest":
			ok(r.harvested > 20, "a quarter of a minute of five tools and a robot cuts %d plants" % r.harvested)
		main.set_paused(true)
		await done()
	ok(sittings["golden_harvest"].size() == 15 and sittings.values().all(func(t: PackedStringArray) -> bool: return t == sittings["golden_harvest"]), "in every theme, and with two changes on the way, the farm is the same to the last number after each of fifteen seconds")
	ok(not letters_of_theme(), "and no save says a word of a theme")
	Look.wear(Dress.of(load(Profile.DEFAULT)))

func letters_of_theme() -> bool:
	var r: RefCounted = load("res://src/rules.gd").new()
	r.begin(JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json")), 5)
	return JSON.stringify(r.to_save()).contains("theme")
