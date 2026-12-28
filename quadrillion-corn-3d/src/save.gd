extends RefCounted
## One save, with its schema's number. What a save does not have begins as in a new game (rules.gd from_save), so a new variable needs no new
## number. SCHEMA goes up only when an old value would mean something else now; a save of another number, or a broken one, begins a new game
## and is kept beside it (.kept, .kept-2, …), never written over.
##
## In a browser the save is in localStorage: what is written there is there. A file is not: the engine copies user:// to the browser's
## disk some frames later, and a tab that is closed has no later frame. A browser may refuse localStorage (a page inside another site's page);
## then the file is what there is.

const PATH := "user://quadrillion-corn-3d_save.json"
const QA_PATH := "user://quadrillion-corn-3d_qa.json"      # what is done with QA access is not the player's and never comes near their save
const SCHEMA := 2                          # 2: the fields of Step 02; a plant of the test plot is not a plant of theirs

static func write(rules: Dictionary, path := PATH) -> bool:
	return _keep(path, JSON.stringify({"schema": SCHEMA, "rules": plain(rules)}, "", true, true))

static func read(path := PATH) -> Dictionary:
	var text := _text(path)
	if text == "":
		return {}
	var json := JSON.new()
	if json.parse(text) == OK and json.data is Dictionary:
		var got: Dictionary = json.data
		var schema: Variant = got.get("schema")
		if (schema is int or schema is float) and int(schema) == SCHEMA and got.get("rules") is Dictionary:
			return exact(got["rules"])
	var n := 1
	while _text(_kept(path, n)) != "" and _text(_kept(path, n)) != text:
		n += 1
	_keep(_kept(path, n), text)
	return {}

static func clear(path := PATH) -> void:
	var browser := _browser()
	if browser != null:
		browser.removeItem(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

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
	return {"is": str(v).left(60), "bytes": Marshalls.variant_to_base64(v)}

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
