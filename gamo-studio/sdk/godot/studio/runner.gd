class_name GamoStudioRunner
extends SceneTree
## GAMO Studio SDK runner (Step 07): link, handshake, adapter, clock scheduler, input queue,
## projections and evidence. CLOCK_CONTRACT.md and ADAPTER_CONTRACT.md are normative.
##
## Started as the main loop: `godot --path <session copy> [--fixed-fps R] --script <abs>/runner.gd`.
## The game's files are never changed: this script and the adapter live outside the game's res://.
## Natively the runner instances the main scene in _initialize; in a Web QA build it adopts
## current_scene. The adapter (GAMO_STUDIO_ADAPTER, an absolute path) attaches in the runner's first
## MainLoop callback after _ready (CLOCK_CONTRACT §2); MainLoop callbacks run before any node's.
##
## Modes (CLOCK_CONTRACT §1, §6):
##   realtime            the game's own driver; the runner never pauses the tree. Ticks are counted
##                       (physics steps that were not held) and inputs are applied at their tick.
##   engine-fixed-step   launched with --fixed-fps R (= physics_ticks_per_second): every engine
##                       iteration is one physics tick and one _process of 1/R s. The runner gates the
##                       tree with `paused`, unpausing exactly the iterations that are due at the
##                       session speed (num/den, or max), and sleeps between due iterations.
##   step                like engine-fixed-step, but ticks run only for a time.advance request.
## Per tick T: (1) apply the inputs addressed to T (CLOCK §3), (2) ask hold(); held → the tick does not
## run and the frame counts as held; (3) otherwise, if due, unpause for this iteration: tick T runs.
## After a tick the game's own clock must have advanced by exactly one (T-CLK-NODROP); a mismatch is
## counted and reported, never hidden.

const PROTOCOL := "1.0"
const SDK_VERSION := "0.2.0"
const WATCHDOG_MS := 10000
const MAX_LINE := 1048576

# --- link
var _tcp := StreamPeerTCP.new()
var _buf := ""
var _token := ""
var _session := ""
var _state := "connecting"          # connecting -> hello_sent -> ready -> closing
var _last_link_ms := 0
var _requests := 0
var _malformed := 0
var _seq := 0
var _quit_at_frame := -1
var _test_hooks := false             # the `block` stall exists only in fixture sessions (GAMO_STUDIO_TEST_HOOKS=1)

# --- engine counters
var _frames := 0
var _physics_frames := 0

# --- adapter
var _adapter: Object = null
var _adapter_error := ""
var _attached_scene: Node = null
var _attach_count := 0
var _attach_refused := ""
var _attach_frame_override := -1     # test hook: attach late (T-ADP-ATTACH control)
var _game_clock0 := 0

# --- scheduler
var _mode := "realtime"
var _speed_num := 1
var _speed_den := 1
var _speed_max := false
var _rate := 60
var _executed := 0                   # scheduler ticks run (= game ticks expected)
var _exec_since_anchor := 0
var _anchor_us := 0
var _debt := 0
var _debt_rebased_total := 0
var _held_reasons: Array = []
var _held_frames := 0
var _held_frames_total := 0
var _ticks_while_held := 0
var _hold_clock := -1
var _tick_ran := false
var _clock_before := 0
var _mismatches := 0
var _barriers := 0
var _wall_running_us := 0
var _last_iter_us := 0
var _step_budget := 0                # step mode: ticks still to run for the current advance
var _advance: Dictionary = {}        # pending time.advance {id, until, max, start, done_ticks}
var _inputs: Array = []              # [{tick, seq, kind, action, pressed, value, frames}]
var _input_seq := 0
var _env_frames_left := 0
var _seed_skip_tick := -1            # test hook: skip one tick's execution while counting it (NODROP control)
var _ignore_hold := false            # test hook: keep ticking while held (hold control)
var _ignore_barrier := false

# --- capture and trace
var _capture: Dictionary = {}
var _trace: Dictionary = {}          # {every, rows}: observations after every Nth tick (T-LOOP-EQUIV v2)

# --- Web binding (ADR-0003 option D): the page posts request lines into _js_in through a
# JavaScriptBridge callback that only enqueues; they are handled in the runner's own callbacks,
# the same execution point as natively. Replies leave through window.__gamoStudioBridge.emit.
var _web := false
var _web_cfg: Dictionary = {}
var _js_in: Array[String] = []
var _js_cb: JavaScriptObject = null
var _js_bridge: JavaScriptObject = null

func _initialize() -> void:
	_web = OS.has_feature("web")
	if _web:
		_web_init()
	else:
		_token = OS.get_environment("GAMO_STUDIO_TOKEN")
		OS.unset_environment("GAMO_STUDIO_TOKEN")      # game code cannot read the session token (Step 05 review L-05-4)
		_test_hooks = OS.get_environment("GAMO_STUDIO_TEST_HOOKS") == "1"
		_session = OS.get_environment("GAMO_STUDIO_SESSION")
	_rate = int(Engine.physics_ticks_per_second)
	var mode := _cfg("GAMO_STUDIO_MODE", "mode")
	if mode != "":
		_mode = mode
	if _cfg("GAMO_STUDIO_TEST_ATTACH_FRAME", "attach_frame") != "":
		_attach_frame_override = int(_cfg("GAMO_STUDIO_TEST_ATTACH_FRAME", "attach_frame"))
	var port := int(OS.get_environment("GAMO_STUDIO_PORT"))
	if current_scene == null:
		var main_path: String = ProjectSettings.get_setting("application/run/main_scene", "")
		if main_path != "":
			var packed := load(main_path) as PackedScene
			if packed != null:
				var game := packed.instantiate()
				root.add_child(game)
				current_scene = game
	_load_adapter(_cfg("GAMO_STUDIO_ADAPTER", "adapter"))
	if _mode != "realtime":
		paused = true                    # nothing runs before the first due tick
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	_last_link_ms = Time.get_ticks_msec()
	_anchor_us = Time.get_ticks_usec()
	_last_iter_us = _anchor_us
	if _web:
		print("STUDIO runner %s (web) session %s mode %s" % [SDK_VERSION, _session, _mode])
		return
	if port <= 0 or _token == "":
		printerr("STUDIO runner: GAMO_STUDIO_PORT/GAMO_STUDIO_TOKEN missing; quitting")
		quit(4)
		return
	_tcp.connect_to_host("127.0.0.1", port)
	print("STUDIO runner %s session %s mode %s connecting to 127.0.0.1:%d" % [SDK_VERSION, _session, _mode, port])

## A setting from the environment natively, from window.__gamoStudio on the Web.
func _cfg(env_name: String, key: String) -> String:
	if _web:
		return str(_web_cfg.get(key, "")) if _web_cfg.get(key) != null else ""
	return OS.get_environment(env_name)

func _web_init() -> void:
	var raw: Variant = JavaScriptBridge.eval("JSON.stringify(window.__gamoStudio || {})", true)
	var cfg: Variant = JSON.parse_string(str(raw))
	_web_cfg = cfg if cfg is Dictionary else {}
	_token = str(_web_cfg.get("token", ""))
	_session = str(_web_cfg.get("session", ""))
	_test_hooks = bool(_web_cfg.get("test_hooks", false))
	JavaScriptBridge.eval("window.__gamoStudioRunner = window.__gamoStudioRunner || {}", true)
	_js_cb = JavaScriptBridge.create_callback(_on_js_post)
	var holder: JavaScriptObject = JavaScriptBridge.get_interface("__gamoStudioRunner")
	holder.post = _js_cb
	_js_bridge = JavaScriptBridge.get_interface("__gamoStudioBridge")

## The JavaScript side only enqueues; nothing runs here (ADR-0003 Web binding).
func _on_js_post(args: Array) -> void:
	if args.size() > 0:
		_js_in.append(str(args[0]))

func _load_adapter(path: String) -> void:
	if path == "":
		return
	var script := load(path) as Script
	if script == null:
		_adapter_error = "adapter script did not load: %s" % path
		return
	_adapter = script.new()
	for m in ["attach", "attached", "clock", "hold", "barrier", "project", "state_hash", "capabilities"]:
		if not _adapter.has_method(m):
			_adapter_error = "adapter lacks %s()" % m
			_adapter = null
			return

# ------------------------------------------------------------------ main loop callbacks

func _physics_process(_delta: float) -> bool:
	_physics_frames += 1
	_tick_ran = false
	_link()
	_attach_if_needed()
	if _adapter == null or _attached_scene == null:
		return false
	_decide_tick()
	return false

func _process(_delta: float) -> bool:
	_frames += 1
	if _quit_at_frame >= 0 and _frames >= _quit_at_frame:
		quit(0)
		return true
	_link()
	if _adapter != null and _attached_scene != null:
		_after_tick()
	if _watchdog():
		return true
	_pace()
	_predecide()
	return false

## Decide at the END of an iteration whether the next one runs a tick, so the physics server is
## already active when the next iteration flushes its queries (Area2D signals of the previous step):
## the flush then happens exactly where it happens in an ungated run. The next iteration's first
## callback still applies inputs and asks hold()/barrier(), and may pause it after all.
##
## Inputs for tick T are applied HERE, at the end of the iteration before the one that runs T: Godot
## reports an action parsed during physics frame N as just-pressed in frame N+1, and one parsed after
## the physics step (here) as just-pressed in the next frame — so the edge lands exactly on tick T in
## every mode, and never in an iteration that runs no tick (measured: Step 07 order probe).
var _pending_realtime := false

func _predecide() -> void:
	if _adapter == null or _attached_scene == null or _state == "closing":
		return
	if _pending_realtime:
		_pending_realtime = false
		_mode = "realtime"
		paused = false
	if _mode == "realtime":
		_apply_inputs(_executed + 1)
		return
	var will := false
	if _env_frames_left == 0 and _held_reasons.is_empty():
		match _mode:
			"engine-fixed-step":
				will = _speed_max or _due(Time.get_ticks_usec()) > 0
			"step":
				will = _step_budget > 0
	if will or not _held_reasons.is_empty():
		_apply_inputs(_executed + 1)      # while held, inputs addressed to the held tick (e.g. the one that ends the hold) still arrive
	paused = not will

# ------------------------------------------------------------------ attach (CLOCK_CONTRACT §2, ADAPTER_CONTRACT §2)

func _attach_if_needed() -> void:
	if _adapter == null:
		return
	var scene := current_scene
	if scene == null or not is_instance_valid(scene) or not scene.is_node_ready():
		_attached_scene = null           # between scenes: no tick may run (barrier)
		return
	if scene == _attached_scene and _adapter.attached():
		return
	if _attach_frame_override >= 0 and _physics_frames < _attach_frame_override:
		return
	var first := _attach_count == 0
	_adapter.attach(scene, {"session": _session, "rate": _rate})
	_attached_scene = scene
	_attach_count += 1
	if first:
		_game_clock0 = _adapter.clock()
		if _game_clock0 != 0:
			# the game ticked before Studio observed it: refuse time commands (CLOCK_CONTRACT §2)
			_attach_refused = "clock_moved_before_attach (game clock %d at attach)" % _game_clock0
	_event("attached", {"scene": scene.scene_file_path, "count": _attach_count, "game_clock": _adapter.clock()})

# ------------------------------------------------------------------ scheduler

func _decide_tick() -> void:
	var now := Time.get_ticks_usec()
	if _env_frames_left > 0:
		_env_frames_left -= 1
		if not _ignore_hold:             # the hold control ignores this interval too (it must then be caught)
			_count_held(["environment"])
			if _mode != "realtime":
				paused = true
			return
	var reasons: Array = _adapter.hold()
	if _ignore_hold:
		reasons = []
	if not reasons.is_empty():
		_count_held(reasons)
		if _mode != "realtime":
			paused = true
		return
	if not _held_reasons.is_empty():
		_held_reasons = []
		_hold_clock = -1
		_rebase(now)                     # resume from a hold re-bases the anchor (CLOCK §4)
	var b: String = _adapter.barrier()
	if b != "" and not _ignore_barrier:
		_barriers += 1                   # the engine resolves it in this iteration; no tick runs
		if _mode != "realtime":
			paused = true
		return
	var run := false
	match _mode:
		"realtime":
			run = true
		"engine-fixed-step":
			run = _due(now) > 0
		"step":
			run = _step_budget > 0
	if run and _mode != "realtime" and _applied_through < _executed + 1:
		run = false                      # the inputs for this tick are applied at the end of this iteration; it runs in the next
	if run:
		_adapter_before_tick()
		_clock_before = _adapter.clock()
		_executed += 1
		_exec_since_anchor += 1
		if _mode == "step":
			_step_budget -= 1
		_tick_ran = true
		if _seed_skip_tick == _executed and _mode != "realtime":
			paused = true                # NODROP control: count the tick but do not run it
			return
	if _mode != "realtime":
		paused = not run

func _adapter_before_tick() -> void:
	if _adapter.has_method("before_tick"):
		_adapter.before_tick()

func _count_held(reasons: Array) -> void:
	if _held_reasons.is_empty():
		_hold_clock = _adapter.clock()
	_held_reasons = reasons
	_held_frames += 1
	_held_frames_total += 1

func _due(now: int) -> int:
	if _speed_max:
		return 1
	var elapsed := now - _anchor_us
	var target := int(floor(float(elapsed) * _rate * _speed_num / (_speed_den * 1000000.0)))
	var due := target - _exec_since_anchor
	_debt = max(0, due - 1)
	return due

func _advance_active() -> bool:
	return not _advance.is_empty()

func _rebase(now: int) -> void:
	if _debt > 0:
		_debt_rebased_total += _debt
	_debt = 0
	_anchor_us = now
	_exec_since_anchor = 0

func _after_tick() -> void:
	if not _held_reasons.is_empty() and _hold_clock >= 0:
		var d: int = _adapter.clock() - _hold_clock
		if d > 0:
			_ticks_while_held += d       # must stay 0 (CLOCK §3); counted, never hidden
			_hold_clock = _adapter.clock()
	if _tick_ran:
		var after: int = _adapter.clock()
		if after != _clock_before + 1:
			_mismatches += 1
		if not _trace.is_empty() and _executed % int(_trace["every"]) == 0:
			_trace["rows"].append({"tick": str(_executed), "game_clock": str(after), "sha256": _adapter.state_hash(),
				"held_frames": _held_frames_total, "ticks_while_held": _ticks_while_held, "mismatches": _mismatches, "attach_count": _attach_count})
		if not _advance.is_empty():
			_advance["done"] = int(_advance["done"]) + 1
			if _until_met() or int(_advance["done"]) >= int(_advance["max"]):
				_finish_advance("until" if _until_met() else "ticks")
	elif not _advance.is_empty() and _mode == "step" and _step_budget <= 0 and _held_reasons.is_empty():
		_finish_advance("ticks")

func _until_met() -> bool:
	var u: Dictionary = _advance.get("until", {})
	if u.is_empty():
		return false
	var got: Dictionary = _adapter.project(String(u.get("path", "")))
	if not got.has("value"):
		return false
	var v: Variant = got["value"]
	var want: Variant = u.get("value")
	match String(u.get("op", "==")):
		"==": return v == want
		"!=": return v != want
		">=": return float(v) >= float(want)
		"<=": return float(v) <= float(want)
		">": return float(v) > float(want)
		"<": return float(v) < float(want)
	return false

func _finish_advance(reason: String) -> void:
	var id: String = _advance["id"]
	var res := _clock_view()
	res["executed_in_request"] = str(_advance["done"])
	res["stopped_by"] = reason
	_advance = {}
	_step_budget = 0
	_ok(id, res)

func _pace() -> void:
	# engine-fixed-step runs as fast as the engine can: wait for the next due tick instead of spinning
	if _mode == "engine-fixed-step" and not _speed_max and _adapter != null and _held_reasons.is_empty() and _capture.is_empty():
		var now := Time.get_ticks_usec()
		var next_due_us := _anchor_us + int(ceil(float(_exec_since_anchor + 1) * _speed_den * 1000000.0 / (_rate * _speed_num)))
		var wait := next_due_us - now
		if wait > 0:
			OS.delay_usec(mini(wait, 4000))
	elif _mode == "step" and _advance.is_empty() and _capture.is_empty():
		OS.delay_usec(2000)
	elif _mode != "realtime" and not _held_reasons.is_empty() and _env_frames_left == 0:
		OS.delay_usec(1000)

func _clock_view() -> Dictionary:
	var now := Time.get_ticks_usec()
	var wall_s := float(now - _anchor_us) / 1000000.0
	var eff := 0.0
	if wall_s > 0.0:
		eff = float(_exec_since_anchor) / wall_s / _rate
	return {
		"mode": _mode, "speed": "max" if _speed_max else "%d/%d" % [_speed_num, _speed_den], "rate_hz": _rate,
		"tick": str(_executed), "game_clock": str(_adapter.clock()) if _attached_scene else null,
		"held": {"reasons": _held_reasons, "frames": _held_frames_total, "ticks_while_held": _ticks_while_held},
		"debt_ticks": str(_debt), "debt_rebased_ticks_total": str(_debt_rebased_total), "effective_speed": snappedf(eff, 0.001),
		"clock_mismatches": _mismatches, "barriers": _barriers, "attached": _attached_scene != null, "attach_count": _attach_count,
		"attach_refused": _attach_refused, "scene": current_scene.scene_file_path if current_scene else "",
		"pending_inputs": _inputs.size(),
	}

# ------------------------------------------------------------------ inputs (CLOCK §3, §5)

var _applied_through := 0

func _apply_inputs(tick: int) -> void:
	_applied_through = maxi(_applied_through, tick)
	while not _inputs.is_empty() and int(_inputs[0]["tick"]) <= tick:
		if _env_frames_left > 0:
			return                       # a pending environment interval delays the rest of this tick's inputs
		var e: Dictionary = _inputs.pop_front()
		match String(e["kind"]):
			"action":
				var ev := InputEventAction.new()
				ev.action = String(e["action"])
				ev.pressed = bool(e["pressed"])
				ev.strength = 1.0 if ev.pressed else 0.0
				Input.parse_input_event(ev)
				Input.flush_buffered_events()
			"focus":
				root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN if bool(e["value"]) else NOTIFICATION_APPLICATION_FOCUS_OUT)
				_env_frames_left = int(e.get("frames", 0))

func _schedule(e: Dictionary) -> void:
	_input_seq += 1
	e["seq"] = _input_seq
	_inputs.append(e)
	_inputs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tick"]) < int(b["tick"]) or (int(a["tick"]) == int(b["tick"]) and int(a["seq"]) < int(b["seq"])))

# ------------------------------------------------------------------ capture (frames read inside the engine after frame_post_draw)

func _on_post_draw() -> void:
	if _capture.is_empty():
		return
	var img := root.get_texture().get_image()
	var frame := Engine.get_frames_drawn()
	if _web and img != null:
		# wasm cannot write host files: the PNG travels as base64 and the gateway writes and hashes it
		var png := img.save_png_to_buffer()
		var hc := HashingContext.new()
		hc.start(HashingContext.HASH_SHA256)
		hc.update(png)
		_capture["got"].append({"png_base64": Marshalls.raw_to_base64(png), "sha256": hc.finish().hex_encode(), "frame": str(frame), "tick": str(_executed), "game_clock": str(_adapter.clock()) if _attached_scene else null, "width": img.get_width(), "height": img.get_height()})
		if _capture["got"].size() >= int(_capture["count"]):
			var wid: String = _capture["id"]
			var wgot: Array = _capture["got"]
			_capture = {}
			_ok(wid, {"frames": wgot})
		return
	var path := "%s/frame-%06d.png" % [_capture["dir"], int(_capture["got"].size())]
	if img == null or img.save_png(path) != OK:
		var id0: String = _capture["id"]
		_capture = {}
		_err(id0, "E_RUNTIME", "could not read or save the frame")
		return
	_capture["got"].append({"path": path, "sha256": FileAccess.get_sha256(path), "frame": str(frame), "tick": str(_executed), "game_clock": str(_adapter.clock()) if _attached_scene else null, "width": img.get_width(), "height": img.get_height()})
	if _capture["got"].size() >= int(_capture["count"]):
		var id: String = _capture["id"]
		var got: Array = _capture["got"]
		_capture = {}
		_ok(id, {"frames": got})

# ------------------------------------------------------------------ link and requests

func _link() -> void:
	if _web:
		_last_link_ms = Time.get_ticks_msec()
		if _state == "connecting":
			_send({"type": "hello", "protocol": PROTOCOL, "sdk": SDK_VERSION, "token": _token,
				"adapter": {"id": "none" if _adapter == null else "loaded", "version": "0.0.0", "game_commit": str(_web_cfg.get("game_commit", ""))},
				"runtime": "web", "engine": Engine.get_version_info().string, "capabilities": ["ping", "probe", "capture.frames", "clock", "input", "state", "quit"]})
			_state = "hello_sent"
		while not _js_in.is_empty():
			_handle(_js_in.pop_front())
		return
	_tcp.poll()
	var status := _tcp.get_status()
	if status == StreamPeerTCP.STATUS_CONNECTED:
		_last_link_ms = Time.get_ticks_msec()
		if _state == "connecting":
			_send({"type": "hello", "protocol": PROTOCOL, "sdk": SDK_VERSION, "token": _token,
				"adapter": {"id": "none" if _adapter == null else "loaded", "version": "0.0.0", "game_commit": OS.get_environment("GAMO_STUDIO_GAME_COMMIT")},
				"runtime": "native-headless" if DisplayServer.get_name() == "headless" else "native-rendered",
				"engine": Engine.get_version_info().string, "capabilities": ["ping", "probe", "capture.frame", "capture.frames", "clock", "input", "state", "quit"]})
			_state = "hello_sent"
		_read_lines()
	elif status != StreamPeerTCP.STATUS_CONNECTING and (_state == "ready" or _state == "hello_sent"):
		print("STUDIO runner: gateway link closed")
		_state = "lost"

func _watchdog() -> bool:
	if _web:
		return false                     # the page is the session: closing it ends the game
	if Time.get_ticks_msec() - _last_link_ms > WATCHDOG_MS and _state != "closing":
		print("STUDIO runner: watchdog: no gateway link for %d ms; quitting" % WATCHDOG_MS)
		_shutdown(3)
		return true
	return false

func _read_lines() -> void:
	var n := _tcp.get_available_bytes()
	if n > 0:
		var got := _tcp.get_data(n)
		if got[0] == OK:
			_buf += (got[1] as PackedByteArray).get_string_from_utf8()
	while true:
		var i := _buf.find("\n")
		if i < 0:
			if _buf.length() > MAX_LINE:
				_malformed += 1
				_buf = ""
				_send({"type": "res", "id": null, "ok": false, "error": {"code": "E_SCHEMA", "message": "line longer than %d bytes" % MAX_LINE}})
			return
		var line := _buf.substr(0, i)
		_buf = _buf.substr(i + 1)
		if line.strip_edges() != "":
			_handle(line)

func _handle(line: String) -> void:
	var msg: Variant = JSON.parse_string(line)
	if typeof(msg) != TYPE_DICTIONARY or not (msg as Dictionary).has("type"):
		_malformed += 1
		_send({"type": "res", "id": null, "ok": false, "error": {"code": "E_SCHEMA", "message": "not a protocol message"}})
		return
	var m := msg as Dictionary
	match String(m["type"]):
		"welcome":
			_state = "ready"
			_event("ready", {"scene": current_scene.scene_file_path if current_scene else "", "frames": _frames, "adapter": _adapter != null, "adapter_error": _adapter_error})
		"req":
			_requests += 1
			_request(m)
		_:
			_malformed += 1
			_send({"type": "res", "id": m.get("id"), "ok": false, "error": {"code": "E_SCHEMA", "message": "unexpected message type %s" % m["type"]}})

func _need_adapter(id: String) -> bool:
	if _adapter == null:
		_err(id, "E_UNSUPPORTED", "no adapter for this project%s" % ("" if _adapter_error == "" else ": " + _adapter_error))
		return false
	if _attach_refused != "":
		_err(id, "E_SESSION", _attach_refused)
		return false
	if _attached_scene == null:
		_err(id, "E_SESSION", "reattaching (a scene change is in progress)")
		return false
	return true

func _request(m: Dictionary) -> void:
	var id: Variant = m.get("id")
	if typeof(id) != TYPE_STRING or _state != "ready":
		_send({"type": "res", "id": id, "ok": false, "error": {"code": "E_SCHEMA" if typeof(id) != TYPE_STRING else "E_SESSION", "message": "request id must be a string" if typeof(id) != TYPE_STRING else "not ready"}})
		return
	var args: Dictionary = m.get("args", {}) if typeof(m.get("args", {})) == TYPE_DICTIONARY else {}
	match String(m.get("cmd", "")):
		"ping":
			_ok(id, {"frame": str(_frames), "physics_frame": str(_physics_frames), "msec": str(Time.get_ticks_msec())})
		"probe":
			_ok(id, _probe())
		"capture.frame":
			_capture_one(id, String(args.get("path", "")))
		"capture.frames":
			if DisplayServer.get_name() == "headless":
				_err(id, "E_UNSUPPORTED", "headless sessions have no renderer; start the session with runtime native-rendered")
			elif not _capture.is_empty():
				_err(id, "E_SESSION", "a capture is already running")
			else:
				_capture = {"id": id, "dir": String(args.get("dir", "")), "count": clampi(int(args.get("count", 10)), 1, 600), "got": []}
		"clock.state":
			if _need_adapter(id): _ok(id, _clock_view())
		"clock.set":
			if _need_adapter(id): _clock_set(id, args)
		"clock.advance":
			if _need_adapter(id): _clock_advance(id, args)
		"input.send":
			if _need_adapter(id): _input_send(id, args)
		"env.send":
			if _need_adapter(id): _env_send(id, args)
		"state.get":
			if _need_adapter(id): _ok(id, {"tick": str(_executed), "state": _adapter.project(String(args.get("select", "all")))})
		"state.hash":
			if _need_adapter(id): _ok(id, {"tick": str(_executed), "game_clock": str(_adapter.clock()), "sha256": _adapter.state_hash()})
		"events.since":
			if _need_adapter(id): _ok(id, {"events": _adapter.events_since(int(args.get("seq", 0))) if _adapter.has_method("events_since") else []})
		"control.seed":
			if _need_adapter(id): _seed(id, args)
		"trace.start":
			if _need_adapter(id):
				_trace = {"every": maxi(1, int(args.get("every", 1))), "rows": []}
				_ok(id, {"every": int(_trace["every"])})
		"trace.get":
			if _need_adapter(id): _ok(id, {"rows": _trace.get("rows", []), "tick": str(_executed)})
		"clock.stop":
			if not _advance.is_empty():
				_finish_advance("stopped")
			_ok(id, {"stopped": true})
		"quit":
			_state = "closing"
			_ok(id, {"frame": str(_frames)})
			_shutdown(0)
		"block":
			if not _test_hooks:
				_err(id, "E_UNKNOWN_COMMAND", "runner has no command block (test hooks are off)")
				return
			var ms := clampi(int(args.get("ms", 0)), 0, 30000)
			OS.delay_msec(ms)
			_ok(id, {"blocked_ms": ms})
		_:
			_err(id, "E_UNKNOWN_COMMAND", "runner has no command %s" % m.get("cmd", ""))

func _clock_set(id: String, args: Dictionary) -> void:
	var mode := String(args.get("mode", _mode))
	if not mode in ["realtime", "engine-fixed-step", "step"]:
		_err(id, "E_SCHEMA", "unknown mode %s" % mode)
		return
	if mode != "realtime" and Engine.get_physics_frames() > 0 and not _fixed_fps():
		_err(id, "E_UNSUPPORTED", "%s needs the session to be launched with --fixed-fps %d" % [mode, _rate])
		return
	var speed := String(args.get("speed", "1"))
	if speed == "max":
		_speed_max = true
	else:
		var parts := speed.split("/")
		var num := int(parts[0])
		var den := int(parts[1]) if parts.size() > 1 else 1
		if num <= 0 or den <= 0:
			_err(id, "E_SCHEMA", "speed must be a positive rational num/den or max")
			return
		_speed_max = false
		_speed_num = num
		_speed_den = den
	if mode == "realtime" and _mode != "realtime":
		_pending_realtime = true          # switch at the end of this iteration, after this tick's inputs are applied (_predecide)
		_rebase(Time.get_ticks_usec())
		_ok(id, _clock_view())
		return
	_mode = mode
	_rebase(Time.get_ticks_usec())       # a speed or mode change re-bases the anchor (CLOCK §4)
	_ok(id, _clock_view())

func _fixed_fps() -> bool:
	return OS.get_cmdline_args().has("--fixed-fps") or OS.get_environment("GAMO_STUDIO_FIXED_FPS") != "" or bool(_web_cfg.get("fixed_fps", false))

func _clock_advance(id: String, args: Dictionary) -> void:
	if not _advance.is_empty():
		_err(id, "E_SESSION", "an advance is already running")
		return
	var ticks := int(args.get("ticks", 0))
	var until: Dictionary = args.get("until", {}) if typeof(args.get("until", {})) == TYPE_DICTIONARY else {}
	var max_ticks := int(args.get("max_ticks", ticks if ticks > 0 else 100000))
	if ticks <= 0 and until.is_empty():
		_err(id, "E_SCHEMA", "clock.advance needs ticks > 0 or until")
		return
	if _mode == "realtime":
		_err(id, "E_UNSUPPORTED", "advance needs step or engine-fixed-step mode (the game's own driver owns time in realtime)")
		return
	_advance = {"id": id, "until": until, "max": max_ticks if until.is_empty() else max_ticks, "done": 0}
	if not until.is_empty() and _until_met():
		_finish_advance("until")
		return
	if _mode == "step":
		_step_budget = max_ticks

func _input_send(id: String, args: Dictionary) -> void:
	var action := String(args.get("action", ""))
	if not InputMap.has_action(action):
		_err(id, "E_SCHEMA", "the game has no input action %s" % action)
		return
	var at := int(args.get("tick", _applied_through + 1))
	if at <= _applied_through:
		_err(id, "E_TICK_PAST", "inputs for tick %d were already applied (tick %d has run; inputs are applied up to %d)" % [at, _executed, _applied_through])
		return
	var kind := String(args.get("kind", "tap"))
	match kind:
		"press":
			_schedule({"tick": at, "kind": "action", "action": action, "pressed": true})
		"release":
			_schedule({"tick": at, "kind": "action", "action": action, "pressed": false})
		"tap", "hold":
			var hold_ticks := maxi(1, int(args.get("hold_ticks", 1)))
			_schedule({"tick": at, "kind": "action", "action": action, "pressed": true})
			_schedule({"tick": at + hold_ticks, "kind": "action", "action": action, "pressed": false})
		_:
			_err(id, "E_SCHEMA", "kind must be tap, hold, press or release")
			return
	_ok(id, {"at_tick": str(at), "pending": _inputs.size()})

func _env_send(id: String, args: Dictionary) -> void:
	var kind := String(args.get("kind", ""))
	if kind != "focus":
		_err(id, "E_SCHEMA", "environment input kind must be focus")
		return
	var at := int(args.get("tick", _applied_through + 1))
	if at <= _applied_through:
		_err(id, "E_TICK_PAST", "inputs for tick %d were already applied (inputs are applied up to %d)" % [at, _applied_through])
		return
	_schedule({"tick": at, "kind": "focus", "value": bool(args.get("value", true)), "frames": clampi(int(args.get("frames", 0)), 0, 100000)})
	_ok(id, {"at_tick": str(at), "pending": _inputs.size()})

func _seed(id: String, args: Dictionary) -> void:
	var rule := String(args.get("rule", ""))
	var on := bool(args.get("on", true))
	match rule:
		"hold":
			_ignore_hold = on
		"barrier":
			_ignore_barrier = on
		"skip_tick":
			_seed_skip_tick = int(args.get("tick", -1)) if on else -1
		_:
			if _adapter.has_method("seed_bypass"):
				_adapter.seed_bypass(rule, on)
			else:
				_err(id, "E_UNSUPPORTED", "no bypass control %s" % rule)
				return
	_ok(id, {"rule": rule, "on": on})

func _probe() -> Dictionary:
	return {
		"frames": str(_frames), "physics_frames": str(_physics_frames), "scene": current_scene.scene_file_path if current_scene else "",
		"node_count": get_node_count(), "fps": Engine.get_frames_per_second(),
		"engine": Engine.get_version_info().string, "display_server": DisplayServer.get_name(),
		"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"user_data_dir": OS.get_user_data_dir(), "requests": _requests, "malformed": _malformed,
		"physics_ticks_per_second": Engine.physics_ticks_per_second, "adapter": _adapter != null, "adapter_error": _adapter_error,
		"mode": _mode, "fixed_fps": _fixed_fps(), "web": _web,
		"game_scenes": root.get_children().filter(func(n: Node) -> bool: return n.scene_file_path != "").size(),
	}

func _capture_one(id: String, path: String) -> void:
	if path == "" or not path.is_absolute_path():
		_err(id, "E_SCHEMA", "capture.frame needs an absolute path")
		return
	if DisplayServer.get_name() == "headless":
		_err(id, "E_UNSUPPORTED", "headless sessions have no renderer; start the session with runtime native-rendered")
		return
	await RenderingServer.frame_post_draw
	var frame := _frames
	var img := root.get_texture().get_image()
	if img == null:
		_err(id, "E_RUNTIME", "viewport texture has no image")
		return
	var err := img.save_png(path)
	if err != OK:
		_err(id, "E_RUNTIME", "save_png failed: %d" % err)
		return
	_ok(id, {"path": path, "sha256": FileAccess.get_sha256(path), "width": img.get_width(), "height": img.get_height(), "frame": str(frame), "tick": str(_executed)})

## Shutdown frees the scene and waits a few frames before quitting so exit logs no leaks (ADAPTER_CONTRACT §2, T-RUN-EXIT).
func _shutdown(code: int) -> void:
	_state = "closing"
	paused = false
	if current_scene:
		current_scene.queue_free()
	_adapter = null
	_attached_scene = null
	_quit_at_frame = _frames + 3
	if code != 0:
		quit(code)

func _ok(id: String, result: Dictionary) -> void:
	_send({"type": "res", "id": id, "ok": true, "result": result})

func _err(id: String, code: String, message: String) -> void:
	_send({"type": "res", "id": id, "ok": false, "error": {"code": code, "message": message}})

func _event(kind: String, data: Dictionary) -> void:
	_seq += 1
	_send({"type": "evt", "seq": str(_seq), "event": kind, "frame": str(_frames), "data": data})

func _send(msg: Dictionary) -> void:
	if _web:
		if _js_bridge != null:
			_js_bridge.emit(JSON.stringify(msg))
		return
	if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	_tcp.put_data((JSON.stringify(msg) + "\n").to_utf8_buffer())
