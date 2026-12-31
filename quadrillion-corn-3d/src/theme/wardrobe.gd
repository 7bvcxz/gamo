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
const PATIENCE := 20.0                      # seconds without a byte after which nothing more is waited for
const AT_A_TIME := 6                        # milliseconds of opening things in one frame

var all: Array = []                         # the catalogue: {id, name, ready, profile, pack: {file, bytes, sha256}}
var wanted: StringName = USUAL              # the one that is on its way, or worn
var states: Dictionary = {}                 # id -> {"is": "" | "fetching" | "opening" | "waiting" | "making" | "failed", "part": 0 to 1, "why": ""}
var stands := func() -> bool: return true    # whether the world stands: main.gd says
var puts_on := Callable()                   # (dress, still_wanted: Callable) -> bool: main.gd's, it takes some frames
var fetched := 0                            # how many packs were fetched: for tests
var took_ms := 0                            # from asking to wearing, the last time
var folder := ""                            # where the packs are: "" for where this build has them. A test says another
var _turn := 0                              # each asking has a number: whoever finds that it is not the last one ends
var _kept: Array = []                       # dresses, the one worn last at the end
var _request: HTTPRequest = null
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
		return
	wanted = id
	_run(id, _turn)

## What is on its way does not come. What is worn stays.
func cancel() -> void:
	_turn += 1
	if _request != null:
		_request.cancel_request()
		_request.queue_free()
		_request = null
	if wanted != worn():
		var was := wanted
		wanted = worn()
		if states.has(was):
			_say(was, "")

func busy() -> bool:
	return wanted != worn()

func _say(id: StringName, what: String, part := 0.0, why := "") -> void:
	states[id] = {"is": what, "part": part, "why": why}
	changed.emit(id)

func _run(id: StringName, turn: int) -> void:
	var since := Time.get_ticks_msec()
	var dress: Dress = null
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
	if not stands.call():
		_say(id, "waiting", 1.0)
		while not stands.call():
			await get_tree().process_frame
			if turn != _turn:
				return
	_say(id, "making", 1.0)
	var still := func() -> bool: return turn == _turn and stands.call()
	var on: bool = await puts_on.call(dress, still)
	if turn != _turn:
		return
	if not on:                                # the world went on in the meantime: it comes the next time it stands
		_run(id, turn)
		return
	_keep(dress)
	took_ms = Time.get_ticks_msec() - since
	_say(id, "")

func _fail(id: StringName, why: String) -> void:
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
	var bytes := await _bytes(id, t["pack"], turn)
	if turn != _turn:
		return null
	if bytes.is_empty():
		return _no_dress("its pack did not come")
	var is_to_be := {"id": String(id), "sha256": t["pack"]["sha256"]}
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

## A pack's bytes: out of the build itself, where it is played from a disk; on a page from beside the page, where the browser keeps it for the next time.
func _bytes(id: StringName, pack: Dictionary, turn: int) -> PackedByteArray:
	var from := folder if folder != "" else ("res://packs/" if not OS.has_feature("web") else String(JavaScriptBridge.eval("new URL('packs/', location.href).href", true)))
	if not from.begins_with("http"):
		await get_tree().process_frame
		return FileAccess.get_file_as_bytes(from + String(pack["file"]))
	var request := HTTPRequest.new()
	_request = request
	add_child(request)
	request.body_size_limit = Pack.MOST
	var came := []                              # [result, code, body] when it is over
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void: came.append_array([result, code, body]))
	if request.request(from + String(pack["file"])) != OK:
		came = [HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray()]
	var had := 0
	var new_at := Time.get_ticks_msec()
	while came.is_empty():
		await get_tree().process_frame
		if turn != _turn:
			return PackedByteArray()            # cancel() has put the request away
		var has := request.get_downloaded_bytes()
		if has != had:
			had = has
			new_at = Time.get_ticks_msec()
			_say(id, "fetching", clampf(float(has) / maxf(1.0, float(pack["bytes"])), 0.0, 1.0))
		elif Time.get_ticks_msec() - new_at > PATIENCE * 1000.0:
			request.cancel_request()
			came = [HTTPRequest.RESULT_TIMEOUT, 0, PackedByteArray()]
	request.queue_free()
	_request = null
	fetched += 1
	return came[2] if came[0] == HTTPRequest.RESULT_SUCCESS and came[1] == 200 else PackedByteArray()
