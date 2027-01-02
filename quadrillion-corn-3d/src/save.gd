extends RefCounted
## One save, with its schema's number and the sum of what is in it. What a save does not have begins as in a new game (rules.gd from_save), so a new
## variable needs no new number. SCHEMA goes up when an old build would misread a new save or a new build an old one; READS are those that are read.
##
## Nothing of a player's is thrown away. The save before the last one stays beside it (.before) and is what a broken one falls back to. A broken save, one of
## a build that is newer than this, and a game that was begun anew are each put aside under a name of their own (.kept, .kept-2, …), never written over;
## and what cannot be put aside is not written over either: then this run is not saved.
##
## In a browser the save is in localStorage: what is written there is there. A file is not: the engine copies user:// to the browser's
## disk some frames later, and a tab that is closed has no later frame. A browser may refuse localStorage (a page inside another site's page);
## then the file is what there is.

## There are three saves, each a farm of its own (#252, #255): slot_path(1..3). One of them is played at a time, and only that one is written. The one save of
## the builds before (0.1.0–0.1.8) is moved into the first slot that is empty, once (move_in), and stays beside its old place as .kept.
const SLOTS := 3
const PATH := "user://quadrillion-corn-3d_save.json"       # the one save of the builds before there were slots
const QA_PATH := "user://quadrillion-corn-3d_qa.json"      # what is done with QA access is not the player's and never comes near their save
const SCHEMA := 8                          # 8: corn lies on the ground (#279): a build before it would lose it. 7: Homestead has hills, trees and roads (#274): every plant is where it was, the ground under it is not. 6: a farm begins in an enclosure (#265): a build before it would let the player out of it, and lose that it stood. 5: the world of regions (0.1.11, #264): the corn is written field by field and no longer cell by cell: a build before it would find no corn in it. 4: the starter field (0.1.3): a build before it would take the corn for another map's. 3: the corn is packed and the text has a sum. 2: the fields of Step 02, a byte for every cell
const READS: Array[int] = [2, 3, 4, 5, 6, 7, 8]
const BEFORE := ".before"
const RULES := "\"rules\":"                # what comes after it, but for the last bracket, is what the sum is of

static var _stuck: Dictionary = {}         # path -> true: what is there could not be read and not be put aside
static var _read_as: Dictionary = {}       # path -> the schema of what read() last took from there: main.gd keeps a copy of a save that an older build wrote

static func slot_path(n: int, qa := false) -> String:
	return "user://quadrillion-corn-3d_%s%d.json" % ["qa" if qa else "slot", n]

## `at` is when it is written, in seconds since 1970: for the list of saves only, and no rule ever sees it.
static func write(rules: Dictionary, path := PATH, at := 0) -> bool:
	if _stuck.has(path):
		return false
	var body := JSON.stringify(plain(rules), "", true, true)
	_move(path, path + BEFORE)
	return _keep(path, "{\"schema\":" + str(SCHEMA) + ",\"sum\":\"" + body.md5_text() + "\",\"at\":" + str(at) + "," + RULES + body + "}")

## The device's clock, in seconds since 1970: only ever to say when a save was written.
static func now() -> int:
	return int(Time.get_unix_time_from_system())

## What is in a place, for the list of saves. Nothing on the disk is changed by asking. "empty"; "good" with the rules, when it was written and whether it is
## the save before the last (what read() falls back to); "broken"; or "other": of a build that is newer than this. The last two can not be gone on with.
static func peek(path: String) -> Dictionary:
	var first := ""
	for place: String in [path, path + BEFORE]:
		var text := _text(place)
		if text == "":
			continue
		var got := _open(text)
		if got["is"] == "good":
			return {"is": "good", "rules": got["rules"], "at": got["at"], "before": place != path}
		if first == "":
			first = got["is"]
		if got["is"] == "other":
			break
	return {"is": "empty" if first == "" else first}

## The one save of the builds before there were slots goes into the first slot that is empty, as it is, with the save before it. Once: after that it lies
## beside its old place as .kept and its old place is empty. Where all three slots are taken it stays where it is, untouched. The slot, or 0.
static func move_in(qa := false) -> int:
	var old := QA_PATH if qa else PATH
	var text := _text(old)
	var before := _text(old + BEFORE)
	var one := text if text != "" else before
	if one == "":
		return 0
	var to := 0
	for n in range(1, SLOTS + 1):          # was it copied, and the game ended before the old one left its place? Then it is not copied a second time
		var there := slot_path(n, qa)
		if _text(there) == one or (_text(there) == "" and _text(there + BEFORE) == one):
			to = n
	if to == 0:
		for n in range(1, SLOTS + 1):
			if _text(slot_path(n, qa)) == "" and _text(slot_path(n, qa) + BEFORE) == "":
				to = n
				break
		if to == 0:
			return 0
		if text != "" and not _keep(slot_path(to, qa), text):
			return 0
		if before != "" and not _keep(slot_path(to, qa) + BEFORE, before):
			if text == "":
				return 0
	if not _put_aside(old, one):           # only when it lies beside its old place does it leave it
		return to
	_drop(old)
	_drop(old + BEFORE)
	return to

static func read(path := PATH) -> Dictionary:
	for place: String in [path, path + BEFORE]:
		var text := _text(place)
		if text == "":
			continue
		var got := _open(text)
		if got["is"] == "good":
			_read_as[path] = int(got["schema"])
			return got["rules"]
		if not _put_aside(path, text):
			_stuck[path] = true
			return {}
		_drop(place)
		if got["is"] == "other":           # of another build: the one before it is older than what the player last saw, and is not passed off as theirs
			return {}
	return {}

## A game that is begun anew leaves the old one beside it.
static func put_away(path := PATH) -> void:
	var text := _text(path)
	if text != "" and not _put_aside(path, text):
		_stuck[path] = true
		return
	clear(path)

static func clear(path := PATH) -> void:
	_stuck.erase(path)
	_drop(path)
	_drop(path + BEFORE)

## "good" with what is in it, "broken", or "other": whole, and of a schema that is not read here.
static func _open(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {"is": "broken"}
	var got: Dictionary = json.data
	var schema: Variant = got.get("schema")
	if not (schema is int or schema is float) or not got.get("rules") is Dictionary:
		return {"is": "broken"}
	if got.get("sum") is String and text.substr(text.find(RULES) + RULES.length()).trim_suffix("}").md5_text() != got["sum"]:
		return {"is": "broken"}
	var at: Variant = got.get("at")
	return {"is": "good", "rules": exact(got["rules"]), "at": int(at) if at is int or at is float else 0, "schema": int(schema)} if int(schema) in READS else {"is": "other"}

## Whether what read() last took from this place was written by a build before this one's schema. Such a save is written anew in this build's shape at the
## first leaving, and the save before the last (.before) is written over at the second: without a copy under a name of its own, the farm as the older
## build left it was gone for good after two leavings, and the older build cannot read the new one (found by the QA of 0.1.13, #295).
static func older(path := PATH) -> bool:
	return int(_read_as.get(path, SCHEMA)) < SCHEMA

## A copy of the save as it is, beside it: before a newer build changes what is in it.
static func copy_aside(path := PATH) -> void:
	var text := _text(path)
	if text != "":
		_put_aside(path, text)

## Beside the save, under the first name that is free; once, if the same is there already.
static func _put_aside(path: String, text: String) -> bool:
	var n := 1
	while _text(_kept(path, n)) != "" and _text(_kept(path, n)) != text:
		n += 1
	return _keep(_kept(path, n), text)

static func _kept(path: String, n: int) -> String:
	return "%s.kept%s" % [path, "" if n == 1 else "-%d" % n]

# ---- where it is ---------------------------------------------------------------------------------------------------------------

## Asked of the page's window, and not by its own name: where the browser refuses, the first is null and the second is an error in the middle of the game.
static func _browser() -> JavaScriptObject:
	return JavaScriptBridge.get_interface("window").localStorage if OS.has_feature("web") else null

static func _text(path: String) -> String:
	var browser := _browser()
	if browser != null:
		var v: Variant = browser.getItem(path)
		return v if v is String else ""
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

## A file is written beside its place and moved into it: a crash in the middle leaves the save that was there.
static func _keep(path: String, text: String) -> bool:
	var browser := _browser()
	if browser != null:
		browser.setItem(path, text)
		return browser.getItem(path) == text
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return DirAccess.rename_absolute(path + ".new", path) == OK

static func _move(from: String, to: String) -> void:
	var browser := _browser()
	if browser != null:
		var text := _text(from)
		if text != "":
			_keep(to, text)
	elif FileAccess.file_exists(from):
		DirAccess.rename_absolute(from, to)

static func _drop(path: String) -> void:
	var browser := _browser()
	if browser != null:
		browser.removeItem(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

# ---- every kind of value, exactly ------------------------------------------------------------------------------------------------
# JSON knows no whole numbers (above 2^53 it rounds them), no vectors and not every float. Smaller whole numbers, texts, yes and no, and lists and tables of them are written as
# they are, to be read by a person; anything else as its bytes, with what it is beside them.

static func plain(v: Variant) -> Variant:
	if (v is int and v > -(1 << 53) and v < 1 << 53) or v is String or v is bool or v == null:
		return v
	if v is Array and not v.is_typed():
		return v.map(plain)
	if v is Dictionary and not v.is_typed() and v.keys().all(func(k: Variant) -> bool: return k is String and k != "bytes"):
		var out := {}
		for k in v:
			out[k] = plain(v[k])
		return out
	return {"is": type_string(typeof(v)) if typeof(v) >= TYPE_PACKED_BYTE_ARRAY else str(v).left(60), "bytes": Marshalls.variant_to_base64(v)}

static func exact(v: Variant) -> Variant:
	if v is float:
		return int(v)                    # a bare number was a whole one
	if v is Array:
		return v.map(exact)
	if v is Dictionary:
		if v.get("bytes") is String:
			return Marshalls.base64_to_variant(v["bytes"])
		var out := {}
		for k in v:
			out[k] = exact(v[k])
		return out
	return v
