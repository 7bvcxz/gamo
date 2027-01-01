extends RefCounted
## GAMO Studio SDK, the adapter's helper (Step 30, architecture/ADAPTER_CONTRACT.md "carry"). An adapter gets it in attach():
## `ctx["carry"].new()`. It holds what the second and third adoption wrote twice: digests of a script's variables, an event ring,
## and a checkpoint of a whole scene that keeps no save. Nothing in it knows a game.
##
## The checkpoint (pack/unpack). A small game's state is its objects: the scene's nodes, the script objects they hold, and what
## those hold. pack() walks them from the given roots and writes every script variable to the bit, every engine property of a node
## that differs from its class's default, and every random generator's state. unpack() is given the same scene, rebuilt by the
## engine, and sets all of it. An object the rebuilt scene already has at the same place is reused, with the signals the game
## connected to it; one it does not have is made from its script.
##
## It carries or it refuses. What it cannot carry is an error that names the variable: a running tween, a thread, an object with no
## script. Three things are left alone and said to be: what the engine or the game made at start and only draws with or plays (a
## texture, a style, a sound: a resource with no path), the browser, and what the adapter names in `leave` with its reason.
## A bigger game makes its nodes as it goes, and a rebuilt scene does not have them. For one, `only: true` carries the given nodes and
## the objects they hold, and nothing of the tree. A variable that refers to any other node cannot be carried and has to be named in
## `leave`; a checkpoint that finds one that is not is refused with all of their names. The adapter first brings the rebuilt scene to
## the same screen by the game's own way in, and it does not say the picture is back. Of a view that is mostly picture, `keep` names the
## few variables that decide what a tap does ("view.gd": [names]); the others are left as the rebuilt view has them. `objects` are
## script objects to carry that no carried variable holds: given in the same order to pack and to unpack. `make` says how an object is made
## whose script asks for arguments (script path -> Callable); one that has no such way is refused at pack, not found out at unpack.
## What such a checkpoint leaves to the rebuilt view is asked about afterwards: look() before, look() after, apart() says what is not back.
##
## Nodes a draw gate hides are named in `shown`: their `visible` is the gate's, not the game's.
## A list or a dictionary that two variables share is one after an unpack too: the rules of a factory change a machine through one name and
## read it through another. Not seen, so an adoption must look for them: static variables, and a coroutine waiting in `await`.

const PLAIN_MAX := TYPE_COLOR          # bool … Color hold no object; the packed arrays are plain too
const NOT_PROPS := ["script", "owner", "name", "scene_file_path", "multiplayer", "unique_name_in_owner", "editor_description",
	"process_thread_group", "process_thread_group_order", "process_thread_messages", "auto_translate_mode",
	"playing", "stream_paused", "autoplay"]      # sound is wall time: which one started is the game's, where it is in it is not carried

# ---- digests ---------------------------------------------------------------------------------------------------------------

var _names: Dictionary = {}

## The script variables of an object, by name, in the script's order (cached per script).
func names_of(o: Object) -> Array:
	var s: Script = o.get_script()
	if not _names.has(s):
		var out: Array[StringName] = []
		for p in o.get_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				out.append(StringName(p["name"]))
		_names[s] = out
	return _names[s]

## True for a value that holds an object, a call or a signal anywhere in it.
func holds_object(v: Variant) -> bool:
	match typeof(v):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return true
		TYPE_ARRAY:
			var t := (v as Array).get_typed_builtin()
			if t != TYPE_NIL and t <= PLAIN_MAX:
				return false
			for x in v:
				if holds_object(x):
					return true
		TYPE_DICTIONARY:
			for k in v:
				if holds_object(k) or holds_object(v[k]):
					return true
	return false

## Sixteen hex digits over the bytes of the values, in order.
func digest(values: Array) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(values))
	return h.finish().hex_encode().left(16)

## A digest of every script variable of `o` that holds no object, but for the names left out: what a named projection does not
## name still shows in the state hash. It is of the values as they are now, never of what was asked before: one that holds nothing, or an
## empty list, says nothing, and one of objects is left out while it is one.
func rest(o: Object, left_out: Array = []) -> String:
	var values: Array = []
	for n in names_of(o):
		var v: Variant = o.get(n)
		match typeof(v):
			TYPE_NIL, TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
				continue
			TYPE_ARRAY, TYPE_DICTIONARY:
				if v.is_empty() or String(n) in left_out or _of_objects(v):
					continue
			_:
				if String(n) in left_out:
					continue
		values.append(n)
		values.append(v)
	return digest(values)

## Whether a list is one of objects, asked of its ends and its middle (a dictionary: of its first few): asking every element of a big one at
## every tick cost more than the tick. One object among plain values that this misses shows as a hash that is another in every session.
func _of_objects(v: Variant) -> bool:
	match typeof(v):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return true
		TYPE_ARRAY:
			var n: int = v.size()
			var t: int = (v as Array).get_typed_builtin()
			if n == 0 or t != TYPE_NIL and t <= PLAIN_MAX:
				return false
			return _of_objects(v[0]) or n > 1 and _of_objects(v[n - 1]) or n > 2 and _of_objects(v[n >> 1])
		TYPE_DICTIONARY:
			var seen := 0
			for k in v:
				if _of_objects(k) or _of_objects(v[k]):
					return true
				seen += 1
				if seen == 12:
					break
	return false

## A value inside nested dictionaries by its dotted path, as project() answers: {"value": it}, or {"error": why}.
func pick(from: Dictionary, path: String) -> Dictionary:
	var at: Variant = from
	for part in path.split("."):
		if not (at is Dictionary) or not (at as Dictionary).has(part):
			return {"error": "no field %s" % path}
		at = at[part]
	return {"value": at}

# ---- the event ring ----------------------------------------------------------------------------------------------------------

class Ring extends RefCounted:
	var rows: Array = []
	var count := 0
	var size := 2048
	func add(kind: String, tick: int, data: Dictionary) -> void:
		count += 1
		rows.append({"seq": count, "kind": kind, "tick": tick, "data": data})
		if rows.size() > size:
			rows.pop_front()
	func window() -> Dictionary:
		# `oldest`, as the runner reads it: under another name six games never said that events had been lost (the recheck of Step 36's answers)
		return {"oldest": int(rows[0]["seq"]) if not rows.is_empty() else count + 1, "last": count, "size": size}
	func since(seq: int) -> Array:
		var i := rows.size()
		while i > 0 and int(rows[i - 1]["seq"]) > seq:
			i -= 1
		return rows.slice(i)
	func clear() -> void:
		rows.clear()
		count = 0

# ---- the look of a screen: did all of it come back? ---------------------------------------------------------------------------

## What a screen that is not carried whole has to show again: where a finger lands (every control that takes one, with its place and
## whether it is asleep) and what its scripts remember (every plain variable). Written at a checkpoint and again after the restore, and
## compared by apart(): what is not back is named, so nobody plays on a screen that only looks like the one that was saved.
## `skip`: "File.gd" or "File.gd:variable" -> why it may differ (a clock of a picture, a cache). A node is known by its place in the tree.
func look(root: Node, skip: Dictionary) -> Dictionary:
	var out := {"tap": {}, "vars": {}}
	_look_at_node(root, String(root.name), skip, out)
	return out

func _look_at_node(n: Node, at: String, skip: Dictionary, out: Dictionary) -> void:
	var s: Script = n.get_script()
	var file := s.resource_path.get_file() if s != null else ""
	if n is Control:
		if not (n as Control).visible:
			at += "(hidden)"
		elif (n as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE and (n as Control).is_visible_in_tree():
			var r := (n as Control).get_global_rect()
			out["tap"][at] = [snappedf(r.position.x, 0.01), snappedf(r.position.y, 0.01), snappedf(r.size.x, 0.01), snappedf(r.size.y, 0.01), n is BaseButton and (n as BaseButton).disabled]
	if s != null and not skip.has(file):
		var kept := {}
		for sn in names_of(n):
			var v: Variant = n.get(sn)
			if (v is Array or v is Dictionary) and v.is_empty():
				continue                     # nothing in it, as nothing at all: what it will hold may be controls
			if not skip.has("%s:%s" % [file, sn]) and typeof(v) != TYPE_NIL and not holds_object(v):
				kept[String(sn)] = str(v) if v is bool or v is int or v is String else digest([v])
		if not kept.is_empty():
			out["vars"]["%s %s" % [at, file]] = kept
	var i := 0
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue                         # gone when this frame is over: no part of the screen, and it moves no other's place
		_look_at_node(c, "%s/%d%s" % [at, i, (c.get_script() as Script).resource_path.get_file().trim_suffix(".gd") if c.get_script() != null else c.get_class()], skip, out)
		i += 1

## Containers place their children in a deferred call; a screen that has just been shown again is laid out here, at once.
func lay_out(root: Node) -> void:
	for twice in 2:                        # a second time: a list in a scroll knows its height when what is in it has its own
		var stack: Array = [root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is Control:
				(n as Control).update_minimum_size()      # a wrapped text keeps the height it had at the width it had
			if n is Container and (n as Container).is_visible_in_tree():
				n.notification(Container.NOTIFICATION_PRE_SORT_CHILDREN)
				n.notification(Container.NOTIFICATION_SORT_CHILDREN)
			var below := n.get_children(true)
			below.reverse()
			stack.append_array(below)

## Where every control of a screen lies in its parent, how small it may be, how far a scroll is, and the words on a label or a button: by its place in the tree. A screen is laid out by what it
## said at the time, and a label that has grown since, or a row that was wider before, stays where that left it: laid out anew it lies elsewhere.
func places(root: Node) -> Dictionary:
	var out := {}
	_each_control(root, String(root.name), func(c: Control, at: String) -> void: out[at] = _lies(c))
	return out

## Puts every control back where it lay, and says how many it had to move. A container that is told a new size places what is in it once more, in a call
## it puts off: the caller asks again behind that call, until nothing moves (what cannot be moved, being larger now than it was, is not counted).
func put(root: Node, was: Dictionary) -> int:
	var moved := [0]
	_each_control(root, String(root.name), func(c: Control, at: String) -> void:
		if not was.has(at) or _lie_alike(_lies(c), was[at]):
			return
		var w: Array = was[at]
		var before := _lies(c)
		if w[-1] is String and (c is Label or c is Button):
			c.text = w[-1]                   # first: how large it is follows from what it says
		c.custom_minimum_size = Vector2(w[4], w[5])
		c.position = Vector2(w[0], w[1])
		c.size = Vector2(w[2], w[3])
		if c is ScrollContainer and w.size() == 12:       # its bars as they were too: how far it may go is asked anew only when it is laid out
			for k in 2:
				var bar: ScrollBar = (c as ScrollContainer).get_h_scroll_bar() if k == 0 else (c as ScrollContainer).get_v_scroll_bar()
				bar.max_value = w[8 + k]
				bar.page = w[10 + k]
				bar.value = w[6 + k]
		if not _lie_alike(before, _lies(c)):
			moved[0] += 1)
	return moved[0]

func _lies(c: Control) -> Array:
	var out := [c.position.x, c.position.y, c.size.x, c.size.y, c.custom_minimum_size.x, c.custom_minimum_size.y]
	if c is Label or c is Button:
		return out + [c.text]
	if not c is ScrollContainer:
		return out
	var h: ScrollBar = (c as ScrollContainer).get_h_scroll_bar()
	var v: ScrollBar = (c as ScrollContainer).get_v_scroll_bar()
	return out + [h.value, v.value, h.max_value, v.max_value, h.page, v.page]

func _lie_alike(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i] is String or b[i] is String:
			if str(a[i]) != str(b[i]):
				return false
		elif absf(float(a[i]) - float(b[i])) > 0.001:
			return false
	return true

## Every control that is shown, and those that are not but whose parent is (what is in them is laid out when they open), a parent before what is in it.
func _each_control(n: Node, at: String, tell: Callable) -> void:
	if n is Control:
		tell.call(n, at)
	if n is CanvasItem and not (n as CanvasItem).visible or n is CanvasLayer and not (n as CanvasLayer).visible:
		return
	var i := 0
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		_each_control(c, "%s/%d%s" % [at, i, (c.get_script() as Script).resource_path.get_file().trim_suffix(".gd") if c.get_script() != null else c.get_class()], tell)
		i += 1

## What differs between two looks: [what it is].
func apart(was: Dictionary, now: Dictionary) -> Array:
	var out: Array = []
	for k in was["tap"]:
		if not (now["tap"] as Dictionary).has(k):
			out.append("no %s to touch" % k)
		elif JSON.stringify(was["tap"][k]) != JSON.stringify(now["tap"][k]):
			out.append("%s at %s, was at %s" % [k, now["tap"][k], was["tap"][k]])
	for k in now["tap"]:
		if not (was["tap"] as Dictionary).has(k):
			out.append("%s is there to touch and was not" % k)
	for k in was["vars"]:
		if not (now["vars"] as Dictionary).has(k):
			if not String(k).contains("(hidden)"):         # what is in a closed panel is made when it opens
				out.append("no %s" % k)
			continue
		for n in was["vars"][k]:
			if JSON.stringify(was["vars"][k][n]) != JSON.stringify((now["vars"][k] as Dictionary).get(n)):
				out.append("%s:%s is %s, was %s" % [k.get_slice(" ", 1), n, (now["vars"][k] as Dictionary).get(n), was["vars"][k][n]])
	for k in now["vars"]:
		if not (was["vars"] as Dictionary).has(k) and not String(k).contains("(hidden)"):
			out.append("%s is there and was not" % k)
	return out

# ---- pack --------------------------------------------------------------------------------------------------------------------

var _nodes: Array = []             # every node of the roots' trees, in tree order
var _node_index: Dictionary = {}   # instance id -> index
var _objects: Array = []           # script objects reached, in the order they were reached
var _object_index: Dictionary = {}
var _leave: Dictionary = {}        # "File.gd:variable" -> why
var _problem := ""
var _only := false
var _loose: Array = []             # "File.gd:variable" that refers to a node that is not carried, and is not in `leave`
var _keep: Dictionary = {}         # "File.gd" -> the variables carried of it, when not all are
var _shown: Array = []             # the nodes the adapter's draw gate hides: visible in truth, whatever they say now
var _scripts: Dictionary = {}      # script -> its key ("res://a.gd" or "res://a.gd::Inner")
var _by_key: Dictionary = {}       # the key -> script
var _boxes: Dictionary = {}        # content hash -> [[a list or dictionary, how many hold it, its number when more than one does]]
var _shared: Array = []            # what each shared one says, by its number
var _rebuilt: Array = []           # scripts whose objects the rebuilt scene always has, made by itself with their arguments
var _wants: Dictionary = {}        # script -> whether its _init asks for arguments
var _seen: Dictionary = {}         # script objects whose variables were already looked through for shared ones

func _reset(roots: Array, opts: Dictionary) -> void:
	_nodes = []
	_node_index = {}
	_objects = []
	_object_index = {}
	_leave = opts.get("leave", {})
	_shown = opts.get("shown", [])
	_keep = opts.get("keep", {})
	_only = bool(opts.get("only", false))
	_make = opts.get("make", {})
	_rebuilt = opts.get("rebuilt", [])
	_loose = []
	_problem = ""
	_boxes = {}
	_shared = []
	_seen = {}
	for r in roots:
		if _only:
			_node_index[r.get_instance_id()] = _nodes.size()
			_nodes.append(r)
			_key_of(r.get_script())
		else:
			_walk(r)

func _walk(n: Node) -> void:
	_node_index[n.get_instance_id()] = _nodes.size()
	_nodes.append(n)
	if n.get_script() != null:
		_key_of(n.get_script())
	for c in n.get_children(true):
		_walk(c)

## A name for a script that the same build finds again: its path, or its place among the constants of one that has a path.
func _key_of(s: Script) -> String:
	if _scripts.has(s):
		return _scripts[s]
	if s.resource_path != "" and not s.resource_path.contains("::"):
		_learn(s, s.resource_path)
	if _scripts.has(s):
		return _scripts[s]
	return ""

func _learn(s: Script, key: String) -> void:
	if _scripts.has(s):
		return
	_scripts[s] = key
	_by_key[key] = s
	var consts := s.get_script_constant_map()
	for n in consts:
		if consts[n] is Script:
			var inner: Script = consts[n]
			_learn(inner, inner.resource_path if inner.resource_path != "" and not inner.resource_path.contains("::") else "%s::%s" % [key, n])
	var base := s.get_base_script()
	if base != null:
		_learn(base, base.resource_path if base.resource_path != "" else "%s::<base>" % key)

func _fail(why: String) -> void:
	if _problem == "":
		_problem = why

func pack(roots: Array, opts: Dictionary = {}) -> Dictionary:
	_reset(roots, opts)
	var tree: SceneTree = (roots[0] as Node).get_tree()
	for t in tree.get_processed_tweens() if not _only else []:
		if t.is_running():
			return {"error": "a tween is running: what it is about to do is the engine's and cannot be carried"}
	for n in _nodes:
		if n.get_script() != null:
			_look_through(n)
	for o in opts.get("objects", []):
		_look_through(o)
	var out := {"tree": [], "props": {}, "vars": {}, "objects": [], "looking_at": {}, "timers": {}}
	for i in _nodes.size():
		var n: Node = _nodes[i]
		(out["tree"] as Array).append([n.get_class(), _key_of(n.get_script()) if n.get_script() != null else ""])
		var p := _props(n) if not _only else {}
		if not p.is_empty():
			out["props"][str(i)] = p
		if n is Camera2D and not _only:
			out["looking_at"][str(i)] = _bytes((n as Camera2D).get_screen_center_position() - (n as Camera2D).offset)
		if n is Timer and not (n as Timer).is_stopped():
			out["timers"][str(i)] = _bytes((n as Timer).time_left)
	for i in _nodes.size():
		if (_nodes[i] as Node).get_script() != null:
			out["vars"]["n%d" % i] = _vars(_nodes[i])
	out["given"] = (opts.get("objects", []) as Array).map(func(o: Object) -> Variant: return _ref(o, "objects"))
	var at := 0
	while at < _objects.size():
		var o: Object = _objects[at]
		out["vars"]["o%d" % at] = _vars(o)
		at += 1
	for o in _objects:
		(out["objects"] as Array).append([_key_of(o.get_script()), _wires(o)])
	if not _loose.is_empty():
		_loose.sort()
		return {"error": "variables that refer to nodes that are not carried, and are not in `leave`: %s" % ", ".join(_loose)}
	if _problem != "":
		return {"error": _problem}
	out["shared"] = _shared
	return out

# ---- lists and dictionaries that more than one variable holds ------------------------------------------------------------------

## Every list and dictionary that is reached from the variables of `o`, and of the script objects they hold, each counted once a holder.
func _look_through(o: Object) -> void:
	var id := o.get_instance_id()
	if _seen.has(id):
		return
	_seen[id] = true
	var file := _file(o)
	for sn in names_of(o):
		var n := String(sn)
		if _leave.has("%s:%s" % [file, n]) or (_keep.has(file) and not (n in _keep[file])):
			continue
		_count(o.get(n))

func _count(v: Variant) -> void:
	if v is Object:
		if is_instance_valid(v) and not (v is Node) and not (v is Resource and (v as Resource).resource_path != "") and v.get_script() != null and not (v is Script):
			_look_through(v)
		return
	if not (v is Array or v is Dictionary) or _only_made(v) and holds_object(v):
		return
	if v.is_read_only():
		return                           # a constant of a script: nobody can change it, so who else holds it says nothing (Windup's dolls)
	var box := _box(v)
	if not box.is_empty():
		box[1] += 1
		return
	(_boxes.get_or_add(hash(v), []) as Array).append([v, 1, -1])
	if v is Array:
		if (v as Array).is_typed() and (v as Array).get_typed_builtin() <= PLAIN_MAX:
			return                       # numbers, words, places: nothing in it can be shared
		for x in v:
			_count(x)
	else:
		for k in v:
			_count(k)
			_count(v[k])

func _box(v: Variant) -> Array:
	for b in _boxes.get(hash(v), []):
		if typeof(b[0]) == typeof(v) and is_same(b[0], v):
			return b
	return []

## Whether a value is, or holds, one that is shared.
func _has_shared(v: Variant) -> bool:
	if v is Array or v is Dictionary:
		var box := _box(v)
		if not box.is_empty() and int(box[1]) > 1:
			return true
		if v is Array:
			for x in v:
				if _has_shared(x):
					return true
		else:
			for k in v:
				if _has_shared(k) or _has_shared(v[k]):
					return true
	return false

## A value as text. One that is large (a field of 300,000 plants is two arrays of as many bytes) is pressed together first, and says so with a "z" and
## its length before a colon, which no base64 has: a checkpoint of such a game was over a megabyte and was refused (quadrillion-corn-3d, #295).
const PRESSED_FROM := 4096

func _bytes(v: Variant) -> String:
	var raw := var_to_bytes(v)
	if raw.size() >= PRESSED_FROM:
		return "z%d:%s" % [raw.size(), Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_ZSTD))]
	return Marshalls.raw_to_base64(raw)

func _value(text: String) -> Variant:
	var at := text.find(":")
	if at > 0:                                 # (a base64 text may begin with a z, but has no colon)
		return bytes_to_var(Marshalls.base64_to_raw(text.substr(at + 1)).decompress(int(text.substr(1, at - 1)), FileAccess.COMPRESSION_ZSTD))
	return bytes_to_var(Marshalls.base64_to_raw(text))

## The connections of an object's own signals. The game made them; a rebuilt object must have as many.
func _wires(o: Object) -> int:
	var n := 0
	for s in o.get_signal_list():
		n += o.get_signal_connection_list(s["name"]).size()
	return n

func _file(o: Object) -> String:
	return _key_of(o.get_script()).get_file()

func _vars(o: Object) -> Dictionary:
	var out := {}
	var file := _file(o)
	for n in _keep.get(file, []):
		if not (StringName(n) in names_of(o)):
			_fail("`keep` names %s:%s, which the script does not have" % [file, n])
	for sn in names_of(o):
		var n := String(sn)
		var where := "%s:%s" % [file, n]
		if _leave.has(where) or (_keep.has(file) and not (n in _keep[file])):
			continue
		var v: Variant = o.get(n)
		if _only and _refers_out(v):
			if not (where in _loose):
				_loose.append(where)
			continue
		out[n] = _enc(v, where)
	return out

## Whether a value refers to a node that is not carried, or to what only the engine can make.
func _refers_out(v: Variant) -> bool:
	match typeof(v):
		TYPE_OBJECT:
			if v == null or not is_instance_valid(v):
				return false
			if v is Node:
				return not _node_index.has(v.get_instance_id())
			if v is WeakRef:
				return _refers_out((v as WeakRef).get_ref())
			return v.get_script() == null and not (v is RandomNumberGenerator) and not (v is Resource and (v as Resource).resource_path != "")
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return true
		TYPE_ARRAY:
			for x in v:
				if _refers_out(x):
					return true
		TYPE_DICTIONARY:
			for k in v:
				if _refers_out(k) or _refers_out(v[k]):
					return true
	return false

## A value as JSON: {"b": bytes} when it holds no object; else what it is a reference to, or a container of those.
func _enc(v: Variant, where: String) -> Variant:
	if (v is Array or v is Dictionary) and not (holds_object(v) and _only_made(v)):
		var box := _box(v)
		if not box.is_empty() and int(box[1]) > 1:
			if int(box[2]) < 0:
				box[2] = _shared.size()
				_shared.append(null)
				_shared[box[2]] = _enc_in(v, where)
			return {"h": box[2]}
	return _enc_in(v, where)

func _enc_in(v: Variant, where: String) -> Variant:
	if not holds_object(v) and not _has_shared(v):
		return {"b": _bytes(v)}
	match typeof(v):
		TYPE_ARRAY:
			if holds_object(v) and _only_made(v):
				return {"kept": _shape(v)}
			var list: Array = []
			for x in v:
				list.append(_enc(x, where))
			return {"a": list, "t": [(v as Array).get_typed_builtin(), String((v as Array).get_typed_class_name()), _kind(v.get_typed_script(), where)]} if (v as Array).is_typed() else {"a": list}
		TYPE_DICTIONARY:
			if holds_object(v) and _only_made(v):
				return {"kept": _shape(v)}
			var pairs: Array = []
			for k in v:
				pairs.append([_enc(k, where), _enc(v[k], where)])
			var d: Dictionary = v
			return {"d": pairs, "t": [d.get_typed_key_builtin(), String(d.get_typed_key_class_name()), _kind(d.get_typed_key_script(), where), d.get_typed_value_builtin(), String(d.get_typed_value_class_name()), _kind(d.get_typed_value_script(), where)]} if d.is_typed() else {"d": pairs}
		TYPE_CALLABLE:
			var c: Callable = v
			if c.is_null():
				return {"b": _bytes(null)}
			if c.is_custom() or c.get_object() == null:
				_fail("%s holds a function written in place or bound: it cannot be carried" % where)
				return null
			return {"c": [_ref(c.get_object(), where), String(c.get_method())]}
		TYPE_OBJECT:
			return _ref(v, where)
	_fail("%s holds a %s: it cannot be carried" % [where, type_string(typeof(v))])
	return null

## The script a typed container asks for, by its key; "" for none.
func _kind(s: Variant, where: String) -> String:
	if s == null:
		return ""
	var k := _key_of(s)
	if k == "":
		_fail("%s holds a list of a script with no name" % where)
	return k

func _ref(o: Object, where: String) -> Variant:
	if o == null or not is_instance_valid(o):
		return {"b": _bytes(null)}
	var id := o.get_instance_id()
	if o is Node:
		if not _node_index.has(id):
			_fail("%s holds a node that is not in the scene (%s)" % [where, o.get_class()])
			return null
		return {"n": _node_index[id]}
	if o is WeakRef:
		return {"w": _ref((o as WeakRef).get_ref(), where)}
	if o is RandomNumberGenerator:
		return {"g": [str((o as RandomNumberGenerator).seed), str((o as RandomNumberGenerator).state)]}
	if o is Script:
		var k := _key_of(o)
		if k == "":
			_fail("%s holds a script with no name" % where)
		return {"s": k}
	if o is Resource and (o as Resource).resource_path != "":
		return {"r": (o as Resource).resource_path}
	if o.get_script() == null:
		if _made(o):
			return {"kept": o.get_class()}
		_fail("%s holds a %s, which has no script and no path: it cannot be carried" % [where, o.get_class()])
		return null
	if not _object_index.has(id):
		if _key_of(o.get_script()) == "":
			_fail("%s holds an object of a script with no name" % where)
			return null
		if _asks(o.get_script()) and not _make.has(_key_of(o.get_script())) and not (_key_of(o.get_script()) in _rebuilt):
			# said when it is saved, not when somebody needs it back (Step 30 review C1: every checkpoint after a Momo's first stroll was
			# written without a word, and none could be restored)
			_fail("%s holds a %s, whose script cannot be made without arguments: say how it is made (`make`), or that the rebuilt scene always has it there (`rebuilt`)" % [where, _key_of(o.get_script())])
			return null
		_object_index[id] = _objects.size()
		_objects.append(o)
	return {"o": _object_index[id]}

## Whether a script's _init asks for arguments that have no default.
func _asks(s: Script) -> bool:
	if not _wants.has(s):
		_wants[s] = false
		for m in s.get_script_method_list():
			if String(m["name"]) == "_init":
				_wants[s] = (m["args"] as Array).size() > (m["default_args"] as Array).size()
				break
	return _wants[s]

## What the engine or the game made at start and only draws with or plays: left as the rebuilt scene has it, by kind.
func _made(o: Object) -> bool:
	return o is Texture or o is Image or o is Material or o is Shader or o is StyleBox or o is Font or o is AudioStream or o is Theme \
		or o is Gradient or o is Curve or o is Mesh or o.is_class("JavaScriptObject") or o is LabelSettings or o is AudioEffect

func _only_made(v: Variant) -> bool:
	if v is Object:
		return v.get_script() == null and _made(v) and not (v is Resource and (v as Resource).resource_path != "")
	if v is Array:
		for x in v:
			if x is Object and not _only_made(x) or (x is Array or x is Dictionary) and holds_object(x) and not _only_made(x):
				return false
		return true
	if v is Dictionary:
		for k in v:
			if holds_object(k) or (v[k] is Object and not _only_made(v[k])) or (v[k] is Array or v[k] is Dictionary) and holds_object(v[k]) and not _only_made(v[k]):
				return false
		return true
	return true

## What a container of made things looks like: a rebuilt scene must have one of the same shape.
func _shape(v: Variant) -> String:
	if v is Array:
		return "%d things" % (v as Array).size()
	var names: Array = []
	for k in v:
		names.append(str(k))
	names.sort()
	return "%d things: %s" % [names.size(), digest(names)]

func _props(n: Node) -> Dictionary:
	var out := {}
	var cls := n.get_class()
	for p in n.get_property_list():
		var u := int(p["usage"])
		var name := String(p["name"])
		if (u & PROPERTY_USAGE_STORAGE) == 0 or (u & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0 or name in NOT_PROPS or name.begins_with("metadata/"):
			continue
		var v: Variant = n.get(name)
		if v is Resource:
			if (v as Resource).resource_path != "" and not (v as Resource).resource_path.contains("::"):
				out[name] = {"r": (v as Resource).resource_path}
			continue
		if holds_object(v) or (name == "visible" and n in _shown):
			continue
		var normal: Variant = ClassDB.class_get_property_default_value(cls, name)
		if typeof(normal) == typeof(v) and normal == v:
			continue
		out[name] = {"b": _bytes(v)}
	return out

# ---- unpack ------------------------------------------------------------------------------------------------------------------

var _objects_in: Array = []        # what each saved object is in this scene, or null
var _saved: Dictionary = {}
var _shared_in: Dictionary = {}    # the number of a shared list or dictionary -> the one that stands for it here
var _make: Dictionary = {}
var _taken: Dictionary = {}        # instance ids already standing for a saved object

## Sets a packed scene into the same scene rebuilt. An empty string, or why not. `opts.make`: script key -> Callable, for an object
## whose script cannot be made without arguments.
func unpack(roots: Array, data: Dictionary, opts: Dictionary = {}) -> String:
	_reset(roots, opts)
	_saved = data
	_shared_in = {}
	_taken = {}
	var tree: Array = data["tree"]
	if tree.size() != _nodes.size():
		return "the scene has %d nodes, the checkpoint's had %d" % [_nodes.size(), tree.size()]
	for i in tree.size():
		var n: Node = _nodes[i]
		var key := _key_of(n.get_script()) if n.get_script() != null else ""
		if n.get_class() != String(tree[i][0]) or key != String(tree[i][1]):
			return "node %d is a %s (%s), the checkpoint's was a %s (%s)" % [i, n.get_class(), key, tree[i][0], tree[i][1]]
	_objects_in = []
	_objects_in.resize((data["objects"] as Array).size())
	var given: Array = opts.get("objects", [])
	for i in given.size():
		var id := int(data["given"][i]["o"])
		if _object(id, given[i], "objects") != given[i]:
			return "object %d given to unpack is not the kind the checkpoint has there" % i
	for i in _nodes.size():
		if (_nodes[i] as Node).get_script() != null:
			_set_vars(_nodes[i], data["vars"].get("n%d" % i, {}))
	for i in _objects_in.size():
		if _problem != "":
			break
		if _objects_in[i] == null:
			return "object %d of the checkpoint (%s) is held by nothing" % [i, data["objects"][i][0]]
		_set_vars(_objects_in[i], data["vars"]["o%d" % i])
	if _problem != "":
		return _problem
	for i in _objects_in.size() if not _only else 0:     # with `only` the screen's connections to them are the rebuilt screen's
		var want := int(data["objects"][i][1])
		var have := _wires(_objects_in[i])
		if have != want:
			return "%s has %d connected signals, the checkpoint's had %d: the game connects it somewhere a rebuilt scene does not" % [data["objects"][i][0], have, want]
	for i in _nodes.size() if not _only else 0:
		_set_props(_nodes[i], data["props"].get(str(i), {}))
	for i in data["timers"]:
		var t: Timer = _nodes[int(i)]
		var wait := t.wait_time
		t.start(float(_value(String(data["timers"][i]))))
		t.wait_time = wait
	for i in data["looking_at"]:
		_look_at(_nodes[int(i)], _value(String(data["looking_at"][i])))
	return _problem

## A camera that eases has a place of its own, which no property gives: it is taken there, told to be there, and let go again.
func _look_at(camera: Camera2D, at: Vector2) -> void:
	var own := camera.position
	camera.global_position = at
	camera.reset_smoothing()
	camera.force_update_scroll()
	camera.position = own

func _set_props(n: Node, saved: Dictionary) -> void:
	var cls := n.get_class()
	for p in n.get_property_list():
		var u := int(p["usage"])
		var name := String(p["name"])
		if (u & PROPERTY_USAGE_STORAGE) == 0 or (u & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0 or name in NOT_PROPS or name.begins_with("metadata/"):
			continue
		if name == "visible" and n in _shown:
			continue
		var now: Variant = n.get(name)
		if saved.has(name):
			var want: Variant = load(String(saved[name]["r"])) if saved[name].has("r") else _value(String(saved[name]["b"]))
			if typeof(now) != typeof(want) or now != want:
				n.set(name, want)
		elif not (now is Resource) and not holds_object(now):
			var normal: Variant = ClassDB.class_get_property_default_value(cls, name)
			if typeof(normal) == typeof(now) and normal != now:
				n.set(name, normal)

func _set_vars(o: Object, saved: Dictionary) -> void:
	var file := _file(o)
	for sn in names_of(o):
		var n := String(sn)
		var where := "%s:%s" % [file, n]
		if _leave.has(where) or (_keep.has(file) and not (n in _keep[file])):
			continue
		if not saved.has(n):
			_fail("the checkpoint has no %s" % where)
			return
		var now: Variant = o.get(n)
		var got: Array = _dec(saved[n], now, where)
		if _problem != "":
			return
		if not got[0]:
			continue                         # left as the rebuilt scene has it
		var v: Variant = got[1]
		# a typed array or dictionary takes only its own kind: fill one of the kind the variable has
		if v is Array and now is Array and (now as Array).is_typed() and not (v as Array).is_same_typed(now):
			var a: Array = (now as Array).duplicate()
			a.assign(v)
			v = a
		elif v is Dictionary and now is Dictionary and (now as Dictionary).is_typed() and not (v as Dictionary).is_same_typed(now):
			var d: Dictionary = (now as Dictionary).duplicate()
			d.assign(v)
			v = d
		o.set(n, v)
	for n in saved:
		if not (StringName(n) in names_of(o)):
			_fail("the checkpoint names %s:%s, which this build does not have" % [file, n])
			return

## [true, the value] or [false] for what is left as it is.
func _dec(e: Variant, now: Variant, where: String) -> Array:
	if e.has("b"):
		return [true, _value(String(e["b"]))]
	if e.has("kept"):
		var shape: String = "nothing" if now == null else (now.get_class() if now is Object else _shape(now))
		if shape != String(e["kept"]):
			_fail("%s is %s here and was %s: it is made at start and cannot be carried" % [where, shape, e["kept"]])
		return [false]
	if e.has("n"):
		return [true, _nodes[int(e["n"])]]
	if e.has("r"):
		var r := load(String(e["r"]))
		if r == null:
			_fail("%s: this build has no %s" % [where, e["r"]])
		return [true, r]
	if e.has("w"):
		var held: Variant = (now as WeakRef).get_ref() if now is WeakRef else null
		var to := _dec(e["w"], held, where)
		return [false] if to[0] and held != null and to[1] == held else [true, weakref(to[1])]
	if e.has("s"):
		return [true, _script(String(e["s"]), where)]
	if e.has("g"):
		var g: RandomNumberGenerator = now if now is RandomNumberGenerator else RandomNumberGenerator.new()
		g.seed = String(e["g"][0]).to_int()
		g.state = String(e["g"][1]).to_int()
		return [true, g]
	if e.has("o"):
		return [true, _object(int(e["o"]), now, where)]
	if e.has("c"):
		var got := _dec(e["c"][0], null, where)
		return [true, Callable(got[1], StringName(String(e["c"][1])))]
	if e.has("h"):
		var number := int(e["h"])
		if not _shared_in.has(number):
			var one := _dec(_saved["shared"][number], now, where)
			_shared_in[number] = one[1]
		return [true, _shared_in[number]]
	if e.has("a"):
		var list: Array = []
		if e.has("t"):
			var k: Array = e["t"]
			list = Array([], int(k[0]), StringName(String(k[1])), _script(String(k[2]), where) if String(k[2]) != "" else null)
		var i := 0
		for x in e["a"]:
			var here: Variant = now[i] if now is Array and i < (now as Array).size() else null
			var got := _dec(x, here, where)
			list.append(got[1] if got[0] else here)
			i += 1
		return [true, list]
	if e.has("d"):
		var d := {}
		if e.has("t"):
			var k: Array = e["t"]
			d = Dictionary({}, int(k[0]), StringName(String(k[1])), _script(String(k[2]), where) if String(k[2]) != "" else null, int(k[3]), StringName(String(k[4])), _script(String(k[5]), where) if String(k[5]) != "" else null)
		for pair in e["d"]:
			var k: Variant = _dec(pair[0], null, where)[1]
			var here: Variant = now.get(k) if now is Dictionary else null
			var got := _dec(pair[1], here, where)
			d[k] = got[1] if got[0] else here
		return [true, d]
	_fail("%s: the checkpoint says something this SDK does not know" % where)
	return [false]

func _script(key: String, where: String) -> Script:
	if not _by_key.has(key):
		var path := key.get_slice("::", 0)
		if ResourceLoader.exists(path):
			_key_of(load(path))
	if not _by_key.has(key):
		_fail("%s: this build has no script %s" % [where, key])
		return null
	return _by_key[key]

## The saved object `i` in this scene: the one at the same place if it is of the same script and stands for no other, else a new one.
func _object(i: int, now: Variant, where: String) -> Object:
	if _objects_in[i] != null:
		return _objects_in[i]
	var key := String(_saved["objects"][i][0])
	if now is Object and now.get_script() != null and _key_of(now.get_script()) == key and not _taken.has(now.get_instance_id()):
		_taken[now.get_instance_id()] = true
		_objects_in[i] = now
		return now
	var o: Object = null
	if _make.has(key):
		o = (_make[key] as Callable).call()
	else:
		var s := _script(key, where)
		if s == null:
			return null
		if not _bare(s):
			_fail("%s: a %s cannot be made without its arguments; the adapter names how (opts.make)" % [where, key])
			return null
		o = s.new()
	_taken[o.get_instance_id()] = true
	_objects_in[i] = o
	return o

## Whether a script can be made with no arguments.
func _bare(s: Script) -> bool:
	for m in s.get_script_method_list():
		if String(m["name"]) == "_init":
			return (m["args"] as Array).size() <= (m["default_args"] as Array).size()
	return true

## A digest of everything pack() carries but the picture: two runs with the same one are the same run.
func fingerprint(roots: Array, opts: Dictionary = {}) -> String:
	var p := pack(roots, opts)
	if p.has("error"):
		return "none: %s" % p["error"]
	for k in ["props", "looking_at"]:
		p.erase(k)
	return JSON.stringify(p, "", true, true).sha256_text()
