extends SceneTree
## GAMO Studio SDK runner (Step 05: link, handshake, requests; the clock arrives in Step 07).
##
## Started as the main loop: `godot --path <session copy> --script <abs>/sdk/godot/studio/runner.gd`.
## The game's files are never changed: this script lives outside the game's res://.
## Natively the engine does not add the main scene when --script is given, so the runner instances
## it in _initialize (CLOCK_CONTRACT §2); in a Web QA build it adopts current_scene.
## Link: the runner connects OUT to the gateway's per-session loopback port, sends `hello` with the
## session token, waits for `welcome`, then answers `req` lines with `res` lines (NDJSON) and sends
## `evt` lines. Requests execute in _process, the same point natively and on the Web (ADR-0003).
## Watchdog: if the gateway link is lost (or never comes up) for 10 s, the runner quits — a killed
## gateway leaves no Godot behind (T-GW-ORPHAN).

const PROTOCOL := "1.0"
const SDK_VERSION := "0.1.0"
const WATCHDOG_MS := 10000
const MAX_LINE := 1048576

var _tcp := StreamPeerTCP.new()
var _buf := ""
var _token := ""
var _session := ""
var _state := "connecting"          # connecting -> hello_sent -> ready -> closing
var _last_link_ms := 0
var _frames := 0
var _physics_frames := 0
var _scene_path := ""
var _quit_at_frame := -1
var _requests := 0
var _malformed := 0

func _initialize() -> void:
	_token = OS.get_environment("GAMO_STUDIO_TOKEN")
	_session = OS.get_environment("GAMO_STUDIO_SESSION")
	var port := int(OS.get_environment("GAMO_STUDIO_PORT"))
	if current_scene == null:
		var main_path: String = ProjectSettings.get_setting("application/run/main_scene", "")
		if main_path != "":
			var packed := load(main_path) as PackedScene
			if packed != null:
				var game := packed.instantiate()
				root.add_child(game)
				current_scene = game
	_scene_path = _current_scene_path()
	_last_link_ms = Time.get_ticks_msec()
	if port <= 0 or _token == "":
		printerr("STUDIO runner: GAMO_STUDIO_PORT/GAMO_STUDIO_TOKEN missing; quitting")
		quit(4)
		return
	_tcp.connect_to_host("127.0.0.1", port)
	print("STUDIO runner %s session %s connecting to 127.0.0.1:%d" % [SDK_VERSION, _session, port])

func _physics_process(_delta: float) -> bool:
	_physics_frames += 1
	return false

func _process(_delta: float) -> bool:
	_frames += 1
	if _quit_at_frame >= 0 and _frames >= _quit_at_frame:
		quit(0)
		return true
	_tcp.poll()
	var status := _tcp.get_status()
	var now := Time.get_ticks_msec()
	if status == StreamPeerTCP.STATUS_CONNECTED:
		_last_link_ms = now
		if _state == "connecting":
			_send({"type": "hello", "protocol": PROTOCOL, "sdk": SDK_VERSION, "token": _token,
				"adapter": {"id": "none", "version": "0.0.0", "game_commit": OS.get_environment("GAMO_STUDIO_GAME_COMMIT")},
				"runtime": "native-headless" if DisplayServer.get_name() == "headless" else "native-rendered",
				"engine": Engine.get_version_info().string, "capabilities": ["ping", "probe", "capture.frame", "quit"]})
			_state = "hello_sent"
		_read_lines()
	elif status == StreamPeerTCP.STATUS_CONNECTING:
		pass
	else:
		if _state == "ready" or _state == "hello_sent":
			print("STUDIO runner: gateway link closed")
			_state = "lost"
	if now - _last_link_ms > WATCHDOG_MS and _state != "closing":
		print("STUDIO runner: watchdog: no gateway link for %d ms; quitting" % WATCHDOG_MS)
		quit(3)
		return true
	var path := _current_scene_path()
	if path != _scene_path and _state == "ready":
		_scene_path = path
		_event("scene_changed", {"scene": path})
	return false

func _current_scene_path() -> String:
	return current_scene.scene_file_path if current_scene != null else ""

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
			_event("ready", {"scene": _scene_path, "frames": _frames})
		"req":
			_requests += 1
			_request(m)
		_:
			_malformed += 1
			_send({"type": "res", "id": m.get("id"), "ok": false, "error": {"code": "E_SCHEMA", "message": "unexpected message type %s" % m["type"]}})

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
			_capture(id, String(args.get("path", "")))
		"quit":
			_state = "closing"
			_ok(id, {"frame": str(_frames)})
			_quit_at_frame = _frames + 2
		"block":
			# test hook for interrupted and timed-out requests: stall the main thread
			var ms := clampi(int(args.get("ms", 0)), 0, 30000)
			OS.delay_msec(ms)
			_ok(id, {"blocked_ms": ms})
		_:
			_send({"type": "res", "id": id, "ok": false, "error": {"code": "E_UNKNOWN_COMMAND", "message": "runner has no command %s" % m.get("cmd", "")}})

func _probe() -> Dictionary:
	return {
		"frames": str(_frames), "physics_frames": str(_physics_frames), "scene": _scene_path,
		"node_count": get_node_count(), "fps": Engine.get_frames_per_second(),
		"engine": Engine.get_version_info().string, "display_server": DisplayServer.get_name(),
		"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"user_data_dir": OS.get_user_data_dir(), "requests": _requests, "malformed": _malformed,
		"physics_ticks_per_second": Engine.physics_ticks_per_second,
	}

func _capture(id: String, path: String) -> void:
	if path == "" or not path.is_absolute_path():
		_send({"type": "res", "id": id, "ok": false, "error": {"code": "E_SCHEMA", "message": "capture.frame needs an absolute path"}})
		return
	if DisplayServer.get_name() == "headless":
		_send({"type": "res", "id": id, "ok": false, "error": {"code": "E_UNSUPPORTED", "message": "headless sessions have no renderer; start the session with runtime native-rendered"}})
		return
	await RenderingServer.frame_post_draw
	var frame := _frames
	var img := root.get_texture().get_image()
	if img == null:
		_send({"type": "res", "id": id, "ok": false, "error": {"code": "E_RUNTIME", "message": "viewport texture has no image"}})
		return
	var err := img.save_png(path)
	if err != OK:
		_send({"type": "res", "id": id, "ok": false, "error": {"code": "E_RUNTIME", "message": "save_png failed: %d" % err}})
		return
	_ok(id, {"path": path, "sha256": FileAccess.get_sha256(path), "width": img.get_width(), "height": img.get_height(), "frame": str(frame)})

func _ok(id: String, result: Dictionary) -> void:
	_send({"type": "res", "id": id, "ok": true, "result": result})

var _seq := 0
func _event(kind: String, data: Dictionary) -> void:
	_seq += 1
	_send({"type": "evt", "seq": str(_seq), "event": kind, "frame": str(_frames), "data": data})

func _send(msg: Dictionary) -> void:
	if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	_tcp.put_data((JSON.stringify(msg) + "\n").to_utf8_buffer())
