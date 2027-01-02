extends Node
## Which themes there are, which one is worn, and how another comes (#289). One is asked for (wear); its pack is fetched if it has one; everything in it is
## looked at; and only then, and only while the world stands (on the title or paused), does main.gd put all of it on at once. Whatever goes wrong before
## that leaves the theme that is worn as it was, and `states` says why. Asking for another one, or cancel(), ends what was on its way.
## It knows nothing of the rules, and they nothing of it. A theme is the player's own setting (settings.gd) and in no save.

signal changed(id: StringName)              # something about this theme is another: for the page that shows them

const Look := preload("res://src/theme/look.gd")
const Dress := preload("res://src/theme/dress.gd")
const Pack := preload("res://src/theme/pack.gd")
const Profile := preload("res://src/theme/profile.gd")
const CATALOGUE := "res://data/themes.json"
const USUAL := &"golden_harvest"
const KEPT := 1                             # themes beside the usual and the worn one whose things are kept, for whoever goes to and fro
const AT_A_TIME := 6                        # milliseconds of opening things in one frame

var all: Array = []                         # the catalogue: {id, name, ready, profile, pack: {file, bytes, sha256}}
var wanted: StringName = USUAL              # the one that is on its way, or worn
var states: Dictionary = {}                 # id -> {"is": "" | "fetching" | "opening" | "waiting" | "making" | "failed", "part": 0 to 1, "why": ""}
var stands := func() -> bool: return true    # whether the world stands: main.gd says
var puts_on := Callable()                   # (dress, still_wanted: Callable) -> bool: main.gd's, it takes some frames
var fetched := 0                            # how many packs were fetched: for tests
var patience := 20.0                        # seconds without a byte after which nothing more is waited for
var took_ms := 0                            # from asking to wearing, the last time
var folder := ""                            # where the packs are: "" for where this build has them. A test says another
var _whole: Dress = null                    # the one that is on its way, once all of it is here
var _turn := 0                              # each asking has a number: whoever finds that it is not the last one ends
var _heard: Dictionary = {}                 # id -> its few seconds of music, once they were fetched
var _kept: Array = []                       # dresses, the one worn last at the end
var _unpacked: Dictionary = {}              # on a page: id -> {slot -> its sound}. A page keeps its own copy of every sound it was given for good, so each is made once and no more

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func read(from := CATALOGUE) -> void:
	all = JSON.parse_string(FileAccess.get_file_as_string(from))["themes"]
	for t: Dictionary in all:
		states[StringName(t["id"])] = {"is": "", "part": 0.0, "why": ""}

func entry(id: StringName) -> Dictionary:
	for t: Dictionary in all:
		if StringName(t["id"]) == id:
			return t
	return {}

func worn() -> StringName:
	return Look.worn().id

## Whether it can be asked for in this build. In one that is under test, a theme that is not finished can be, too.
func ready_to(id: StringName) -> bool:
	var t := entry(id)
	return bool(t.get("ready", false)) or (OS.is_debug_build() and t.has("profile") and ResourceLoader.exists(t["profile"]))

## Before anything is drawn: the player's own theme, if all of it is here already. If it has to be fetched first the game begins in the usual one, and it
## comes as soon as it can. One that this build does not know (a setting of a newer one) is the usual one, and the setting stays.
func begin(id: StringName) -> void:
	Look.wear(_usual())
	if id == USUAL or not ready_to(id):
		return
	if not entry(id).has("pack"):
		var d := Dress.of(load(entry(id)["profile"]))
		if d.wrong.is_empty():
			wanted = id
			Look.wear(d)
			return
		_say(id, "failed", 0.0, "; ".join(d.wrong))
		return
	wear.call_deferred(id)

static var _first: Dress = null
static func _usual() -> Dress:
	if _first == null:
		_first = Dress.of(load(Profile.DEFAULT))
	return _first

## Asks for a theme. What was on its way is given up; the one that is worn already is simply worn.
func wear(id: StringName) -> void:
	if not states.has(id) or not ready_to(id) or (id == wanted and String(states[id]["is"]) not in ["", "failed"]):
		return
	cancel()
	if id == worn():
		changed.emit(id)                       # it is the player's own from now on, also where another one was on its way or had not come
		return
	wanted = id
	_run(id, _turn)

## What is on its way does not come. What is worn stays.
func cancel() -> void:
	_turn += 1                                # (whoever fetches it looks each frame whether it is still wanted)
	_whole = null
	if wanted != worn():
		var was := wanted
		wanted = worn()
		if states.has(was):
			_say(was, "")

## Whether all of it is here: to wear it nothing has to be fetched.
func is_here(id: StringName) -> bool:
	return not entry(id).has("pack") or _kept.any(func(d: Dress) -> bool: return d.id == id)

## Some seconds of a theme's music, for who wants to hear it before they put it on: [the sound, the second it begins at, what it reaches of full scale],
## or [] when it did not come. The usual one's is in the game; another's is a small file of its own and is fetched when it is asked for, not before.
func some_music(id: StringName, still: Callable) -> Array:
	var h: Dictionary = entry(id).get("hear", {})
	if h.has("piece"):
		return [_usual().music(h["piece"]), float(h["at"]), _usual().peak(h["piece"])]
	if h.is_empty():
		return []
	if not _heard.has(id):
		var bytes: PackedByteArray = await _bytes(h, still, func(_part: float) -> void: pass)
		if bytes.is_empty() or bytes.size() != int(h["bytes"]) or Pack.hash_of(bytes) != String(h["sha256"]):
			return []
		_heard[id] = AudioStreamOggVorbis.load_from_buffer(bytes)
	return [_heard[id], 0.0, float(h["peak"])] if _heard[id] != null else []

func busy() -> bool:
	return wanted != worn()

func _say(id: StringName, what: String, part := 0.0, why := "") -> void:
	states[id] = {"is": what, "part": part, "why": why}
	changed.emit(id)

## main.gd's word, how much of the world is made in it.
func grows(part: float) -> void:
	if busy():
		_say(wanted, "making", part)

func _run(id: StringName, turn: int, dress: Dress = null) -> void:
	var since := Time.get_ticks_msec()
	for d: Dress in _kept:
		if d.id == id:
			dress = d
	if id == USUAL:
		dress = _usual()
	if dress == null:
		dress = await _made(id, turn)
		if turn != _turn:
			return
	if dress == null or not dress.wrong.is_empty():
		_fail(id, "it cannot be worn" if dress == null else "; ".join(dress.wrong))
		return
	_whole = dress
	if not stands.call():
		_say(id, "waiting", 1.0)
		while not stands.call():
			await get_tree().process_frame
			if turn != _turn:
				return
	_say(id, "making")
	var still := func() -> bool: return turn == _turn and stands.call()
	var on: bool = await puts_on.call(dress, still)
	if turn != _turn:
		return
	if not on:                                # the world went on in the meantime: it comes the next time it stands, and what was opened is kept until then
		_run(id, turn, dress)
		return
	took_ms = Time.get_ticks_msec() - since
	_came(dress)

func _came(dress: Dress) -> void:
	_whole = null
	_keep(dress)
	print("theme: %s is worn" % dress.id)      # as _fail says that one is not: a look at the build that is played reads it from the page's console (tests/e2e/live.mjs)
	_say(dress.id, "")

## Whether what is on its way is fetched or opened just now: it is all here in a moment, most of the time.
func comes_soon() -> bool:
	return busy() and String(states[wanted]["is"]) in ["fetching", "opening"]

## A farm is opened, and its world is made anew in any case: whatever is on its way and all here comes with it, instead of at the next pause. `wears` puts
## it on, at once.
func along(wears: Callable) -> void:
	var dress := _whole
	if dress == null or not busy():
		return
	_turn += 1                                # who was making it for the picture that is gone now ends
	wears.call(dress)
	_came(dress)

func _fail(id: StringName, why: String) -> void:
	_whole = null
	wanted = worn()
	print("theme: %s is not worn: %s" % [id, why])
	_say(id, "failed", 0.0, why)

## The usual one is always here. Of the others the worn one is, and KEPT more: the things of the rest are given back.
func _keep(dress: Dress) -> void:
	_kept.erase(dress)
	if dress.id != USUAL:
		_kept.append(dress)
	while _kept.size() > KEPT + (1 if dress.id != USUAL else 0):
		_kept.pop_front()

func _made(id: StringName, turn: int) -> Dress:
	var t := entry(id)
	var profile: Resource = load(t["profile"]) if ResourceLoader.exists(t["profile"]) else null
	if profile == null:
		return null
	if not t.has("pack"):
		return Dress.of(profile)
	_say(id, "fetching")
	var bytes: PackedByteArray = await _bytes(t["pack"], func() -> bool: return turn == _turn, func(part: float) -> void: _say(id, "fetching", part))
	if turn != _turn:
		return null
	if bytes.is_empty():
		return _no_dress("its pack did not come")
	var is_to_be := {"id": String(id), "version": profile.version, "sha256": t["pack"]["sha256"]}
	var pack := Pack.of(bytes, is_to_be)
	bytes = PackedByteArray()
	var things := {}
	var began := Time.get_ticks_msec()
	for f: Dictionary in pack.files if pack.wrong == "" else []:
		var known: Resource = _unpacked.get(id, {}).get(f["slot"])
		things[f["slot"]] = pack.thing(f) if known == null else known
		if pack.wrong != "":
			break
		if Time.get_ticks_msec() - began >= AT_A_TIME:
			_say(id, "opening", float(things.size()) / pack.files.size())
			await get_tree().process_frame
			if turn != _turn:
				return null
			began = Time.get_ticks_msec()
	pack.close()
	if pack.wrong != "":
		return _no_dress(pack.wrong)
	if OS.has_feature("web"):
		_unpacked[id] = {}
		for slot: String in things:
			if slot.begins_with("sounds/"):
				_unpacked[id][slot] = things[slot]
	return Dress.of(profile, things)

static func _no_dress(why: String) -> Dress:
	var d := Dress.new()
	d.wrong.append(why)
	return d

## A file of a theme, {file, bytes}: out of the build itself, where it is played from a disk; on a page from beside the page, where the browser keeps it for
## the next time. `still` is asked in each frame whether it is wanted yet, `says` is told how much of it is here. Nothing at all when it did not come.
func _bytes(pack: Dictionary, still: Callable, says: Callable) -> PackedByteArray:
	var from := folder if folder != "" else ("res://packs/" if not OS.has_feature("web") else String(JavaScriptBridge.eval("new URL('packs/', location.href).href", true)))
	if not from.begins_with("http"):
		await get_tree().process_frame
		return FileAccess.get_file_as_bytes(from + String(pack["file"]))
	var request := HTTPRequest.new()
	add_child(request)
	request.body_size_limit = Pack.MOST
	request.accept_gzip = false                 # a browser has unpacked what a server sent pressed together, and the answer still says it is: GitHub Pages sends a pack so, and read a second time nothing came of it and no theme could be worn there (0.1.13, #295)
	request.download_chunk_size = 1 << 20       # what it reads in one frame. As it comes it is 64 KB: fifty frames for a pack that has been in the browser's store all along
	var came := []                              # [result, code, body] when it is over
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void: came.append_array([result, code, body]))
	if request.request(from + String(pack["file"])) != OK:
		came = [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray()]
	var had := 0
	var quiet := 0.0                        # seconds of the game's own frames, and not of the clock: a page nobody looks at has none, and nothing reads what came
	while came.is_empty():
		await get_tree().process_frame
		if not still.call():
			request.cancel_request()
			request.queue_free()
			return PackedByteArray()
		var here := request.get_downloaded_bytes()
		if here != had:
			had = here
			quiet = 0.0
			says.call(clampf(float(here) / maxf(1.0, float(pack["bytes"])), 0.0, 1.0))
			continue
		quiet += minf(get_process_delta_time(), 1.0)
		if quiet > patience:
			request.cancel_request()
			came = [HTTPRequest.RESULT_TIMEOUT, 0, PackedByteArray()]
	request.queue_free()
	fetched += 1
	return came[2] if came[0] == HTTPRequest.RESULT_SUCCESS and came[1] == 200 else PackedByteArray()
