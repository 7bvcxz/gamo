extends SceneTree

## The numbers that a game keeps in its code, as data to read (Step 36, CONTENT.md §4b): of the scripts named on the command line
## (name=res://path) the constants, what each `static var` begins as, and those of the classes within them, as JSON. To load a script is to
## run what its constants and its static variables are made with, in a project that holds no game and no player's folder. Nothing can be written back.

func _init() -> void:
	var out: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		var name: String = a.get_slice("=", 0)
		out[name] = _of(load(a.substr(name.length() + 1)))
	print("STUDIO_CHECK " + JSON.stringify({"constants": out}, "", false, true))
	quit(0)


func _of(script: GDScript) -> Dictionary:
	var one: Dictionary = {}
	var map: Dictionary = script.get_script_constant_map()
	for k: Variant in map:
		var v: Variant = map[k]
		if v is GDScript and (v as GDScript).resource_path == "":       # a class within the script, not one it preloads
			var inner: Dictionary = _of(v)
			if not inner.is_empty():
				one[String(k)] = inner
		elif not v is Object:
			one[String(k)] = _plain(v)
	for p: Dictionary in script.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(p["name"]).begins_with("_"):      # a private one is a cache
			var v: Variant = script.get(p["name"])
			if not v is Object and not v is Callable:
				one[String(p["name"])] = _plain(v)
	return one


## A value as JSON has it; null for what is no data (a script, a scene, a picture).
func _plain(v: Variant) -> Variant:
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_STRING:
			return v
		TYPE_INT:
			return v if absi(v) <= 9007199254740991 else str(v)      # JSON's numbers are exact up to here
		TYPE_FLOAT:
			return v if is_finite(v) and (v == 0.0 or absf(v) > 1e-30) else String.num_scientific(v)
		TYPE_STRING_NAME, TYPE_NODE_PATH:
			return String(v)
		TYPE_VECTOR2, TYPE_VECTOR2I:
			return [v.x, v.y]
		TYPE_VECTOR3, TYPE_VECTOR3I:
			return [v.x, v.y, v.z]
		TYPE_RECT2, TYPE_RECT2I:
			return [v.position.x, v.position.y, v.size.x, v.size.y]
		TYPE_COLOR:
			return "#" + v.to_html()
		TYPE_DICTIONARY:
			var d: Dictionary = {}
			for k: Variant in v:
				var name: String = k if k is String else str(k)
				if d.has(name):                                          # 1 and "1" are two keys
					name = "%s:%s" % [type_string(typeof(k)), name]
				d[name] = _plain(v[k])
			return d
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return null
	if typeof(v) >= TYPE_ARRAY:
		var a: Array = []
		for e: Variant in v:
			a.append(_plain(e))
		return a
	return str(v)
