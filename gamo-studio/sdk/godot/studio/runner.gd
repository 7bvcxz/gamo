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
const SDK_VERSION := "0.2.3"
const WATCHDOG_MS := 10000
const MAX_LINE := 1048576

# --- link
var _tcp := StreamPeerTCP.new()
var _buf := PackedByteArray()
var _token := ""
var _session := ""
var _state := "connecting"          # connecting -> hello_sent -> ready -> closing
var _last_link_ms := 0
var _requests := 0
var _malformed := 0
var _seq := 0
var _quit_at_frame := -1
var _touch_screen := false            # a native session that is a touch device (Step 34): the engine reports a touchscreen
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
var _win_want := Vector2i.ZERO       # the window a headless session was asked for
var _win_kept := false
var _attach_frame_override := -1     # test hook: attach late (T-ADP-ATTACH control)
var _game_clock0 := 0
var _clock_at_ready_read := false

# --- scheduler
var _mode := "realtime"
var _physics_rate_project := -1     # the project's physics rate when Studio's launch rate replaced it (-1: unchanged)
var _speed_num := 1
var _speed_den := 1
var _speed_max := false
var _rate := 60
var _executed := 0                   # scheduler ticks run (= game ticks expected)
var _ran := 0                        # ticks this session ran itself: a checkpoint put back moves _executed and not this
var _changed_by_hand := false        # a game command, a test control or a checkpoint has set this session's state: at tick 0 it is not a fresh start any more (Step 29)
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
var _wall_running_us := 0           # wall time outside Studio pauses and holds (TIME_DOMAINS.md: wall-operational)
var _wall_paused_us := 0
var _wall_held_us := 0
var _last_iter_us := 0
var _attach_us := 0
var _studio_paused := false          # a Studio-owned pause (time.pause), distinct from a game hold (CLOCK §3)
var _paused_at_tick := -1
var _pause_us := 0                   # when the current Studio pause began (effective speed excludes it)
var _pending_pause: Array[String] = []   # pause requests answered at the end of the iteration, once the tick boundary is final
var _committed := false              # the next iteration runs a tick: decided (and its inputs applied) in _predecide
var _window: Array = []              # [[usec, ticks run here]] samples of the last second (effective_speed_window)
var _guard_violations := 0           # Engine.time_scale / physics rate changed under Studio (SDK guard, Step 08)
var _guard_last: Dictionary = {}
var _guard_base: Dictionary = {}
var _last_clock := 0                 # the game's clock at the end of the last iteration
var _hidden_ticks := 0               # game clock motion no scheduled tick explains (Step 07 review M-3, Step 08 review H-2)
var _reattach_jumps := 0             # re-attaches where the game's clock was not where the scheduler left it
var _rebases := 0                    # declared re-bases of the tick↔game-clock relation (leaving realtime, a fixture load or reset)
var _rebase_last: Dictionary = {}
var _rebase_on_reattach := ""        # a fixture asked the engine to reload the scene: its re-attach is a declared re-base, not a jump
var _rebase_expect := -1             # the clock that fixture said the reloaded game starts at (clock_rebase_to), or -1 (not stated)
var _rebase_wrong := 0               # declared re-bases whose game clock was not the one the fixture stated (part-2 review P9)
var _realtime_mismatches := 0        # mismatches counted while the game's own driver ran: never clock evidence (§10.5, part-1 review F5)
var _rt_mismatch_base := 0           # _mismatches when the current realtime segment began
var _pres_binding := "exact"         # the adapter's declared presentation binding (capabilities): tolerance is reported (part-1 review F7)
var _replay_command_failures := 0     # recorded game commands whose playback outcome differs from the recording's (Step 28 gameplay QA D4, round-2 D11)
var _wall_guarded := 0               # pointer gestures delivered under Studio's clock into game input the game decides by wall time
var _wall_guarded_last: Dictionary = {}
var _wall_guarded_seqs: Dictionary = {}   # counted once per input (an un-commit re-applies it)
var _impossible := 0                 # pointer gestures no hand can make: a finger pressed again without being lifted, or lifted without having been pressed (Step 34, review m4)
var _impossible_last: Dictionary = {}
var _impossible_seqs: Dictionary = {}
var _overtaken: Dictionary = {}      # _down_id -> lifts still to come of presses that a press went ahead of, to end a hold (re-check N1): the hand was right, the runner changed the order
var _down_known := true              # false after a checkpoint from before what is held down was written (Step 29): a lift may be of a finger it did not name
var _pres_binding_reason := ""
var _seg_run_us := 0                 # running wall time since the anchor (effective_speed: the segment)
var _run_total_us := 0               # running wall time, cumulative (the window samples it, not the wall clock)
var _wall_idle_us := 0               # step mode with nothing to run: idle, not running (Step 08 review M-3)
var _seed_ts_at: Dictionary = {}     # test hook: the game changes Engine.time_scale after a given tick
var _seed_rebase_window := false     # test hook: re-base between every commit and its tick (the window of the Step 08 commit bug)
var _uncommitted := 0                # committed ticks a barrier or hold stopped (their inputs re-queued)
var _late_inputs := 0                # realtime only: inputs applied after their tick had run (reported as input_late)
# --- Step 09: overrun policy, seeded workload, rendered acceleration
var _overrun := "degrade"            # degrade: run at the achievable rate and report; fail: stop past the bound (CLOCK §4)
var _debt_bound := 0                 # ticks of cumulative deficit (current debt + re-based) that "fail" allows; 0 = none
var _overrun_tripped := -1           # the tick at which the bound was passed
var _overrun_base := 0               # debt_rebased_ticks_total when the policy was set: the bound counts from there
var _degraded := 0                   # times degrade dropped a backlog past the bound
var _load_us := 0                    # test hook: wall time each tick costs (a seeded overload)
var _draw_hz := 0                    # rendered sessions: draw at most this many frames per wall second (0 = every iteration)
var _last_draw_us := 0
var _frames_skipped := 0
var _canvas_open := true             # the adapter's canvas is drawn (Step 29: draw_gate); false: its _draw callbacks are held back
var _canvas_gated_ticks := 0         # ticks whose frame nobody could see and whose canvas was not drawn either
var _audio_policy := "auto"          # auto: mute the master bus above 1x (no voice storm, no pitch-shifted claim); mute; play
var _audio_muted := false            # Studio holds the master bus silent (its own state, not the game's)
var _audio_game_db := 0.0            # the game's master volume while Studio holds it silent (restored on release)
var _audio_game_changes := 0         # volume changes the game made while Studio held the bus (kept, re-silenced)
const STUDIO_SILENT_DB := -80.0      # Studio silences with the master volume and never touches the game's mute (Step 10 delta N-2)
var _audible_unpaced := 0            # ticks run with sound on while not at real time (Step 10 review H-1: stays 0 under auto)
var _rec: Dictionary = {}            # a replay recording (Step 13): applied inputs, per-tick hashes with per-field sub-hashes
const REC_MAX_TICKS := 200000        # a recording holds at most this many ticks (then it stops, and says so)
var _snap_reqs: Array = []           # snapshot.take / snapshot.apply requests, handled at the next tick boundary before a commit (Step 12)
var _restore_wait: Dictionary = {}   # an apply waiting for a scene the adapter asked to rebuild (another level)
var _timeline := 0                    # applies so far: event seqs after a checkpoint are reused by the new run (review L-6)
var _restored_particles := false     # particles restarted by a restore: presentation is not exact for them (no engine API)
var _restored_bare := -1              # the tick of an apply whose adapter does not put the picture back (restore answers no `picture`), or -1
var _in_process_phase := false       # between the runner's _process and the next _physics_process (Step 11)
var _deferred_reads: Array = []      # reads that arrived after a tick's physics phase and before its idle phase
var _subs: Array = []                # events.subscribe long-polls [{id, seq, kinds, limit, deadline_us}]
var _bytes_in := 0
var _bytes_out := 0
var _reads := 0
var _reads_deferred := 0
var _events_delivered := 0
var _obs_work_ticks := 0             # ticks on which observation did work (trace rows, subscription checks); 0 when nothing observes
const READS := ["state.get", "state.hash", "events.since", "events.tail", "events.subscribe", "entity.list", "entity.inspect"]
const PAGE_MAX := 1000
const REC_MAX_EVENTS := 200000       # events a recording keeps (then counted as lost)
## What needs a scene waits for one like a read does (Step 30): a command that leaves for another scene is answered before that scene is there, and an advance
## sent after it was refused or not by how busy the machine was.
const NEEDS_A_SCENE := ["clock.advance", "input.send", "input.batch", "input.gesture", "env.send", "game.command", "snapshot.take", "control.seed"]
const DEFER_MS := 2000               # a read waits at most this long for a scene to attach (Step 11 delta NEW-1)
const DEFER_MAX := 256
const ANSWER_MAX_BYTES := 900000     # every answer stays under the 1 MiB wire limit (Step 11 review H-1)
const TRACE_MAX_ROWS := 20000        # the trace is a ring: older rows are dropped and counted (review H-1)
const SUBS_MAX := 64                 # pending subscriptions per session (review M-6)
var _src_tick := -1                  # the tick the last drawn frame showed, and the first drawn frame that showed it
var _last_captured_tick := -1      # the newest tick a capture of this session has shown (first capture of a tick = evidence)
var _src_frame := -1                 # (source frame id of every captured frame; Step 10 review M-5)
var _pres_cond := {}                 # conditions of the by-construction presentation claim (Step 10 review M-1, M-2)
var _gpu_draw_skipped := 0           # frames not drawn while GPU particles existed: they advance on drawn frames
var _step_budget := 0                # step mode: ticks still to run for the current advance
var _advance: Dictionary = {}        # pending time.advance {id, until, max, start, done_ticks}
var _inputs: Array = []              # [{tick, seq, kind, action, pressed, value, frames}]
var _input_seq := 0
var _env_frames_left := 0
var _seed_skip_tick := -1            # test hook: skip one tick's execution while counting it (NODROP control)
var _ignore_hold := false            # test hook: keep ticking while held (hold control)
## The runner's own test controls in force (Step 13 delta-3 D2: control.active listed only the adapter's, so a
## recording or a checkpoint taken over skip_tick, hold or barrier was called normal). Planted controls stay in
## force once set: turning them off does not remove what was planted.
var _runner_controls := {}
const _RUNNER_RULES := ["hold", "barrier", "skip_tick", "rebase_window", "game_mute", "game_volume", "volume_writer", "gpu_particles", "unseeded_particles", "physics_interpolation", "load", "time_scale"]
const _STICKY_CONTROLS := ["volume_writer", "gpu_particles", "unseeded_particles"]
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

## A touch device is one before the first line of the game, an autoload's static variables included (Step 34, review m1):
## DisplayServer.is_touchscreen_available() answers from this where the display has no touchscreen of its own.
func _init() -> void:
	if not OS.has_feature("web") and OS.get_environment("GAMO_STUDIO_DEVICE") == "touch":
		_touch_screen = true
		Input.emulate_touch_from_mouse = true

func _initialize() -> void:
	_web = OS.has_feature("web")
	if _web:
		_web_init()
	else:
		_token = OS.get_environment("GAMO_STUDIO_TOKEN")
		OS.unset_environment("GAMO_STUDIO_TOKEN")      # game code cannot read the session token (Step 05 review L-05-4)
		_test_hooks = OS.get_environment("GAMO_STUDIO_TEST_HOOKS") == "1"
		_session = OS.get_environment("GAMO_STUDIO_SESSION")
	# a headless window is 64x64 whatever the project says, so what the window decides (where a control is, what a tap hits) was
	# another game than the one a player sees; a session that names its viewport gets that window headless too (Step 30)
	var win := OS.get_environment("GAMO_STUDIO_VIEWPORT") if not _web and DisplayServer.get_name() == "headless" else ""
	if win.contains("x"):
		_win_want = Vector2i(int(win.get_slice("x", 0)), int(win.get_slice("x", 1)))
		root.size = _win_want
		# the window takes the engine's own headless size when it enters the tree, and the scene is made ready right after: it is given the
		# session's size between the two, or the game lays itself out by a window of 64 by 64 and is then told of another (Momonium's camera
		# kept the zoom of the first)
		root.tree_entered.connect(func() -> void: root.size = _win_want, CONNECT_ONE_SHOT)
	# Studio's clock owns the physics rate (TIME_DOMAINS §6): launched with --fixed-fps R, every engine frame must be exactly
	# one physics step, so the rate is R before any game code runs (Step 28: Corn's project rate is 60, its quantum 1/30).
	# A game that runs engine physics at another rate is refused by the eligibility lint (CLOCK_CONTRACT §6).
	var ffps := _launch_fixed_fps()
	if ffps > 0 and int(Engine.physics_ticks_per_second) != ffps:
		_physics_rate_project = int(Engine.physics_ticks_per_second)
		Engine.physics_ticks_per_second = ffps
	_rate = int(Engine.physics_ticks_per_second)
	var mode := _cfg("GAMO_STUDIO_MODE", "mode")
	if mode != "":
		_mode = mode
	# the engine's time knobs as launched, before any game code runs (review M-1 f): a game that changes
	# one in its _ready is a recorded violation
	_guard_base = {"time_scale": Engine.time_scale, "physics_ticks_per_second": Engine.physics_ticks_per_second, "max_physics_steps_per_frame": Engine.max_physics_steps_per_frame, "max_steps_at_launch": Engine.max_physics_steps_per_frame}
	if _cfg("GAMO_STUDIO_TEST_ATTACH_FRAME", "attach_frame") != "":
		_attach_frame_override = int(_cfg("GAMO_STUDIO_TEST_ATTACH_FRAME", "attach_frame"))
	var port := int(OS.get_environment("GAMO_STUDIO_PORT"))
	_load_adapter(_cfg("GAMO_STUDIO_ADAPTER", "adapter"))
	if not _web:
		# natively the hello (with the token) is sent BEFORE the game's scene exists, and the token is
		# then forgotten, so no game code ever runs while the runner holds it (Step 07 review M-4)
		if port <= 0 or _token == "":
			printerr("STUDIO runner: GAMO_STUDIO_PORT/GAMO_STUDIO_TOKEN missing; quitting")
			quit(4)
			return
		_tcp.connect_to_host("127.0.0.1", port)
		var waited := 0
		while _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and waited < 5000:
			OS.delay_msec(5)
			waited += 5
			_tcp.poll()
		if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			printerr("STUDIO runner: could not reach the gateway on 127.0.0.1:%d; quitting" % port)
			_token = ""
			quit(4)
			return
		_send_hello("native-headless" if DisplayServer.get_name() == "headless" else "native-rendered", OS.get_environment("GAMO_STUDIO_GAME_COMMIT"))
	if current_scene == null:
		var main_path: String = ProjectSettings.get_setting("application/run/main_scene", "")
		if main_path != "":
			var packed := load(main_path) as PackedScene
			if packed != null:
				var game := packed.instantiate()
				root.add_child(game)
				current_scene = game
	if _adapter != null and current_scene != null:
		# the game's clock right after its _ready, before any frame: the attach refuses only if it
		# moved from there (a game may start from a loaded save at a non-zero clock; review L-8).
		# Natively _ready runs after _initialize returns, so the clock is read on the scene's `ready`.
		if current_scene.is_node_ready():
			_read_clock_at_ready(current_scene)
		else:
			current_scene.ready.connect(_read_clock_at_ready.bind(current_scene), CONNECT_ONE_SHOT)
	if _mode != "realtime":
		paused = true                    # nothing runs before the first due tick
	if _mode == "engine-fixed-step":
		_studio_paused = true            # an engine-fixed-step clock starts paused at tick 0: time.advance or time.resume runs it (review B-1)
		_paused_at_tick = 0
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	_make_late_node()
	node_added.connect(_on_node_added)
	node_removed.connect(_on_node_removed)
	_last_link_ms = Time.get_ticks_msec()
	_anchor_us = Time.get_ticks_usec()
	_last_iter_us = _anchor_us
	if _web:
		print("STUDIO runner %s (web) session %s mode %s" % [SDK_VERSION, _session, _mode])
		return
	print("STUDIO runner %s session %s mode %s connecting to 127.0.0.1:%d" % [SDK_VERSION, _session, _mode, port])

func _read_clock_at_ready(scene: Node) -> void:
	_adapter.attach(scene, {"session": _session, "rate": _rate, "provisional": true, "mode": _mode, "carry": _carry()})
	if not _adapter.attached():
		return                           # told at the first frame (_attach_if_needed)
	_game_clock0 = _adapter.clock()
	_clock_at_ready_read = true

## A setting from the environment natively, from window.__gamoStudio on the Web.
func _cfg(env_name: String, key: String) -> String:
	if _web:
		return str(_web_cfg.get(key, "")) if _web_cfg.get(key) != null else ""
	return OS.get_environment(env_name)

func _web_init() -> void:
	var raw: Variant = JavaScriptBridge.eval("JSON.stringify(window.__gamoStudio || {})", true)
	var cfg: Variant = JSON.parse_string(str(raw))
	_web_cfg = cfg if cfg is Dictionary else {}
	# the page hands the token over once (a one-shot getter): if game code took it first, the hello
	# fails and the session fails visibly instead of being forgeable (review M-4)
	var tok: Variant = JavaScriptBridge.eval("(window.__gamoStudioTakeToken ? window.__gamoStudioTakeToken() : null) || ''", true)
	_token = str(tok) if tok != null else ""
	_session = str(_web_cfg.get("session", ""))
	_test_hooks = bool(_web_cfg.get("test_hooks", false))
	JavaScriptBridge.eval("window.__gamoStudioRunner = window.__gamoStudioRunner || {}", true)
	_js_cb = JavaScriptBridge.create_callback(_on_js_post)
	var holder: JavaScriptObject = JavaScriptBridge.get_interface("__gamoStudioRunner")
	holder.post = _js_cb
	# freeze the holder so no page script can replace post and read or answer requests (review M-4)
	JavaScriptBridge.eval("Object.freeze(window.__gamoStudioRunner); Object.defineProperty(window, '__gamoStudioRunner', {writable: false, configurable: false})", true)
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

## The adapter's helper (Step 30): the script beside this one, given to attach() as ctx["carry"]. An adapter that needs it says
## ctx["carry"].new(); it is loaded for every adapter, and costs nothing until it is asked.
func _carry() -> Script:
	return load((get_script() as Script).resource_path.get_base_dir() + "/carry.gd") as Script

# ------------------------------------------------------------------ main loop callbacks

## The runner's own time (Step 11 delta H-2): every iteration's two callbacks are timed, so a cost inside
## Studio (not the game, not the adapter's counted reads) shows in runtime.inspect and in T-OBS-COST.
var _runner_us := 0
var _runner_iterations := 0
func _physics_process(delta: float) -> bool:
	var t0 := Time.get_ticks_usec()
	var r := _physics_body(delta)
	_runner_us += Time.get_ticks_usec() - t0
	_runner_iterations += 1
	return r

func _physics_body(_delta: float) -> bool:
	if _win_want != Vector2i.ZERO and root.size != _win_want and not _win_kept:
		root.size = _win_want            # the engine takes its own size once, on the first frame: before the scene is attached
	elif _attached_scene != null:
		_win_kept = true              # from then on a size is the game's to change
	_physics_frames += 1
	_in_process_phase = false
	_tick_ran = false
	_account_wall()
	_link()
	_attach_if_needed()
	# reads that arrived between the last tick's physics and idle phases, answered now: every consumer of
	# that tick (physics and idle) has run and the next tick has not started (Step 11: no torn reads)
	_answer_deferred()
	if _adapter == null or _attached_scene == null:
		return false
	_check_guards()
	if _seed_rebase_window and _committed and _mode == "engine-fixed-step":
		_rebase(Time.get_ticks_usec())   # as if a speed change arrived right after the commit (deterministic T-CLK-COMMIT)
	_decide_tick()
	return false

## Wall time per iteration, split by what the clock was doing (TIME_DOMAINS.md: the wall domain is
## never scaled; game time is ticks). Paused and held intervals are excluded from effective speed.
func _account_wall() -> void:
	var now := Time.get_ticks_usec()
	var dt := now - _last_iter_us
	_last_iter_us = now
	if _attach_count == 0:
		return
	if _studio_paused and _advance.is_empty():
		_wall_paused_us += dt
		return
	if _mode == "step" and _advance.is_empty():
		_wall_idle_us += dt               # step mode with nothing to run is idle, not running (review M-3)
		return
	if not _held_reasons.is_empty():
		_wall_held_us += dt
		return
	_wall_running_us += dt
	_seg_run_us += dt
	_run_total_us += dt
	# the window samples running time, so a pause neither decays it nor counts in it (review M-3)
	if _window.is_empty() or _run_total_us - int(_window[-1][0]) >= 10000:
		_window.append([_run_total_us, _ran])     # not _executed: a checkpoint put back moves that one (-16.6x at 10x: the review of round 5's answers)
		while _window.size() > 2 and _run_total_us - int(_window[1][0]) >= 1000000:
			_window.pop_front()

## SDK guard (Step 08): under Studio's clock the engine's time knobs belong to Studio. A game that
## changes Engine.time_scale or the physics rate would scale or re-pace every rule behind the
## scheduler's back; it is recorded with the tick, and fails a running advance (E_CLOCK_GUARD).
func _check_guards() -> void:
	var now := {"time_scale": Engine.time_scale, "physics_ticks_per_second": Engine.physics_ticks_per_second, "max_physics_steps_per_frame": Engine.max_physics_steps_per_frame}
	if _guard_base.is_empty():
		_guard_base = now.duplicate()
		_guard_base["max_steps_at_launch"] = Engine.max_physics_steps_per_frame
	for k: String in now:
		if now[k] != _guard_base[k]:
			_guard_violations += 1           # every change is recorded, with the tick it was seen at
			_guard_last = {"knob": k, "was": _guard_base[k], "now": now[k], "tick": str(_executed), "mode": _mode}
			_guard_base[k] = now[k]
			_event("guard", _guard_last)
	var off := _guard_off()
	if off == "" or _mode == "realtime":
		return
	# under Studio's clock a knob that is off stops time at this boundary: the committed tick does not
	# run, a running advance fails, and an engine-fixed-step clock pauses (Step 08 review M-1)
	var advancing := not _advance.is_empty() and not _advance.has("finish")
	if _committed:
		_uncommit()
	_step_budget = 0
	if _mode == "engine-fixed-step" and (not _studio_paused or advancing):
		_studio_paused = true
		_paused_at_tick = _executed
		_pause_us = Time.get_ticks_usec()
	if advancing:
		var id: String = _advance["id"]
		_advance = {}
		_err(id, "E_CLOCK_GUARD", "Engine.%s is not what Studio's clock runs at (seen at tick %d): the run is not evidence (TIME_DOMAINS.md)" % [off, _executed])

## The first engine time knob that differs from what the scheduler runs at, or "".
func _guard_off() -> String:
	if Engine.time_scale != 1.0:
		return "time_scale"
	if Engine.physics_ticks_per_second != _rate:
		return "physics_ticks_per_second"
	if not _guard_base.is_empty() and Engine.max_physics_steps_per_frame != int(_guard_base["max_steps_at_launch"]):
		return "max_physics_steps_per_frame"
	return ""

func _process(delta: float) -> bool:
	var t0 := Time.get_ticks_usec()
	var r := _process_body(delta)
	_runner_us += Time.get_ticks_usec() - t0
	return r

func _process_body(_delta: float) -> bool:
	_frames += 1
	_in_process_phase = true
	if not _perf.is_empty():
		_perf_sample()
	if _audio_rec != null and _audio_rec.is_recording_active() and Time.get_ticks_msec() - int(_audio_rec_info["start_msec"]) > int(float(_audio_rec_info["max_seconds"]) * 1000.0):
		_audio_rec.set_recording_active(false)   # bounded: the recording stops at max_seconds and keeps what it has
	if _quit_at_frame >= 0 and _frames >= _quit_at_frame and Time.get_ticks_usec() >= _quit_after_us:
		quit(0)
		return true
	if _quit_at_frame >= 0:
		OS.delay_usec(2000)              # closing: no spin while the mixer lets go
	if _boundary_is_late():
		return false                     # this tick is not over: the game's own _process callbacks are its second half
	return _boundary()

## Where a tick ends (Step 29, CLOCK_CONTRACT §6 "tick phase"). The main loop's _process runs BEFORE any node's _process
## (measured: loop physics, node physics, loop process, node process). A game whose rules run in the physics step (the
## reference, Corn's seam) has finished its tick by then. A game whose rules run in _process(delta) (Motorio) has not: its
## clock has not moved, a hash, a checkpoint or an `until` read there is half a tick old, and the next tick's inputs would
## reach it inside the present one. Its adapter says `tick_phase: "idle"`, and the same boundary runs after the last node's
## _process instead (the late node). Everything else is unchanged: one physics step, one idle phase, then the boundary.
## `deferred` (Step 30): the same, and the boundary is itself a deferred call made last, so what the nodes put off to the end of the
## frame (call_deferred, set_deferred) has run before it. A game that lays its controls out in such a call is asked where they are after
## it, as a player's next tap would find them. Scene timers and tweens still run after it (CLOCK_CONTRACT §6).
var _tick_idle := false
var _tick_deferred := false
var _late_node: Node = null

func _boundary_is_late() -> bool:
	return _tick_idle and _late_node != null and is_instance_valid(_late_node) and _late_node.is_inside_tree()

func _boundary() -> bool:
	_accounted = false
	_link()
	if _adapter != null and _attached_scene != null:
		_after_tick()
		if not _subs.is_empty():
			_check_subs()
	_accounted = true
	_answer_deferred()
	if _watchdog():
		return true
	_pace()
	_predecide()
	_gate_draw()
	return false

## Between two ticks (Step 29 review F3). The next tick's inputs are handed over at the boundary, and a game that acts on a key in
## its event handler has part of that tick done at once. So what reads the state, and what changes it (a game command, a test
## control), has one place: after the tick that ran is accounted for (its row recorded, its clock checked) and before the next
## one's inputs. A request that arrives anywhere else waits for it:
## - in the iteration's own boundary, before the accounting: a command answered there was in the row of a tick it came after;
## - at the start of an iteration whose inputs are already in: 229 of 704 reads held the next tick's key there, and a command ran
##   after the keys it was recorded before;
## - a read, in a game whose tick ends with the physics step: for the idle phase too, as since Step 11; then the next tick is not
##   committed while it waits if inputs are due for it (_predecide), so one iteration runs no tick.
const AT_BOUNDARY := ["game.command", "control.seed"]
var _accounted := true
var _iterations_held_for_reads := 0

func _must_wait(cmd: String) -> bool:
	if _mode == "realtime" or _attached_scene == null:
		return cmd in READS and _in_process_phase and _tick_ran      # the game's own driver runs: as before Step 29
	if _tick_ran:                        # in the boundary of the tick that ran: first its accounting; a read, in a physics-phase game, after its idle phase too
		return not _accounted or (_in_process_phase and cmd in READS)
	return _committed and not _last_applied.is_empty()   # at the start of an iteration: the next tick's inputs are in the game

func _answer_deferred() -> void:
	if _deferred_reads.is_empty():
		return
	var waiting := _deferred_reads
	_deferred_reads = []
	for m in waiting:
		_request(m)                      # still too early: it waits again, in its place

## Decide at the END of an iteration (the boundary, _boundary_is_late) whether the next one runs a tick, so the physics server is
## already active when the next iteration flushes its queries (Area2D signals of the previous step):
## the flush then happens exactly where it happens in an ungated run. The next iteration's first
## callback still applies inputs and asks hold()/barrier(), and may pause it after all.
##
## Inputs for tick T are applied HERE, at the end of the iteration before the one that runs T: Godot
## reports an action parsed during physics frame N as just-pressed in frame N+1, and one parsed after
## the physics step (here) as just-pressed in the next frame — so the edge lands exactly on tick T in
## every mode, and never in an iteration that runs no tick (measured: Step 07 order probe).
var _pending_realtime := false
var _quit_after_us := 0

func _predecide() -> void:
	if _adapter == null or _attached_scene == null or _state == "closing":
		return
	if _pending_realtime:
		_pending_realtime = false
		_mode = "realtime"
		_rt_mismatch_base = _mismatches    # this realtime segment's mismatches are set apart when it ends (F5)
		paused = false
		PhysicsServer2D.set_active(true)
		PhysicsServer3D.set_active(true)
		_apply_audio_policy()              # leaving Studio's clock gives the sound back as the game had it (review M-6)
		_adapter_mode()
	if _mode == "realtime":
		if _adapter.attached() and (_adapter.barrier() == "" or _ignore_barrier):
			# not into a barrier frame: its edge would expire before the tick (review H-3); while held, only what can end the hold
			var rt_held: bool = not _ignore_hold and not _adapter.hold().is_empty()
			_apply_inputs(_executed + 1, rt_held)
			_committed = not rt_held          # the game's driver will run the next tick unless a barrier or hold appears (then _uncommit)
		return
	if not _pending_pause.is_empty():
		_paused_at_tick = _executed        # the boundary is final: no tick is committed after this point
		if not _advance.is_empty() and not _advance.has("finish") and bool(_advance.get("pause_requested", false)):
			_finish_advance("paused")
		for pid in _pending_pause:
			_ok(pid, _clock_view())
		_pending_pause.clear()
	if not _advance.is_empty() and _advance.has("finish"):
		_complete_advance()                # answered here, at a final tick boundary, before anything is committed
	if _mode == "engine-fixed-step":
		_check_overrun()                   # before anything is committed: a tripped bound stops the clock at this boundary
	if not _adapter.attached():
		_committed = false
		_gate(false)                       # between scenes: nothing is committed until the next scene is attached
		return
	if not _snap_reqs.is_empty() or not _restore_wait.is_empty():
		# at a tick boundary with nothing committed: the last tick has run, the next has not, no input of it applied
		_handle_snapshots()
		if not _restore_wait.is_empty():
			_committed = false
			_gate(false)
			return
	# a pending barrier or a hold that began in this iteration's tick means the next iteration runs
	# no tick: commit nothing and keep the next tick's gesture edges for the iteration that runs it
	# (a tap at the first tick after a scene change was lost before; review H-3)
	if _adapter.barrier() != "" and not _ignore_barrier:
		_committed = false
		_gate(false)
		return
	var fresh_hold: Array = [] if _ignore_hold else _adapter.hold()
	var will := false
	if _env_frames_left == 0 and _held_reasons.is_empty() and fresh_hold.is_empty():
		if _mode == "step":
			will = _step_budget > 0
		elif not _advance.is_empty() and bool(_advance.get("paced", false)):
			will = _speed_max or _due(Time.get_ticks_usec()) > 0   # time.advance: at the session speed, paused or not
		elif _studio_paused:
			will = _step_budget > 0       # paused: only time.step runs ticks, as fast as the engine can
		elif _mode == "engine-fixed-step":
			will = _speed_max or _due(Time.get_ticks_usec()) > 0
	if will and not _deferred_reads.is_empty() and not _inputs.is_empty() and int(_inputs[0]["tick"]) <= _executed + 1:
		will = false                     # reads wait for this tick's idle phase: the next one's inputs stay out until they are answered
		_iterations_held_for_reads += 1
	if will:
		# unpaused BEFORE the inputs are parsed: Godot skips _input/_unhandled_input of paused nodes, so a
		# game that handles input in event callbacks got Studio's inputs only by chance (Step 07 delta N-1)
		paused = false
		_apply_inputs(_executed + 1)
	elif not _held_reasons.is_empty() or not fresh_hold.is_empty() or _env_frames_left > 0:
		_apply_inputs(_executed + 1, true)   # while held, what can end the hold (environment inputs, hold actions) still arrives
	_committed = will
	_gate(will)

## The iteration's own idle phase runs (nodes' _process, idle tweens, AnimationPlayers, CPU particles)
## exactly when a tick ran in this iteration, so every frame shows one tick in all its consumers; the
## next tick's physics needs an active physics server for the query flush at the start of the next
## iteration (Area2D signals of this tick), so the server's activity follows the commit. Before Step 10's
## review the whole tree followed the commit, and idle consumers drew one tick ahead while running (B-1).
## Step 12 checkpoints (SNAPSHOTS.md). A take answers the game's checkpoint and the runner's own pending
## work (queued inputs, held actions); an apply restores both, or nothing. Both happen here, at a tick
## boundary where nothing of the next tick is committed.
func _handle_snapshots() -> void:
	if not _restore_wait.is_empty():
		var w := _restore_wait
		_restore_wait = {}
		if _adapter.barrier() != "" or not _adapter.attached():
			_restore_wait = w                # the rebuilt scene is not ready yet
			return
		_apply_snapshot(String(w["id"]), w["data"], true)
	var reqs := _snap_reqs
	_snap_reqs = []
	for r in reqs:
		if not _restore_wait.is_empty():
			_snap_reqs.append(r)             # after the pending restore
			continue
		if String(r["kind"]) == "take":
			_take_snapshot(String(r["id"]), r["args"])
		else:
			_apply_snapshot(String(r["id"]), r["data"])

func _pressed_actions() -> Array:
	var out: Array = []
	for a in InputMap.get_actions():
		var n := String(a)
		if not n.begins_with("ui_") and Input.is_action_pressed(n):
			out.append({"action": n, "strength": Input.get_action_strength(n)})
	return out

## The keys, mouse buttons and actions Studio's inputs hold down now, in the order they went down. An action knows only that it is
## pressed; which keys press it decides what a release does (Step 29 review F4: D and Right held, D let go after a restore that
## pressed the action alone, and she stopped).
var _down: Array = []
var _began_on := {}                  # _down_id of a finger or a mouse button -> the control it was pressed on (its instance id; 0: on none)

static func _down_id(e: Dictionary) -> String:
	match String(e["kind"]):
		"action": return "action:" + String(e["action"])
		"key": return "key:%d" % int(e["keycode"])
		"mouse": return "mouse:%d" % int(e.get("button", MOUSE_BUTTON_LEFT))
		"touch": return "touch:%d" % int(e.get("index", 0))
	return ""

func _track_down(e: Dictionary, pressed: bool, on := -1) -> void:
	var k := _down_id(e)
	if k == "" or bool(e.get("moved", false)):
		return                           # where a finger was pressed is what is kept: the control it was pressed on gets its release
	_down = _down.filter(func(d: Dictionary) -> bool: return _down_id(d) != k)
	if pressed:
		var d := {}
		for f in ["kind", "action", "keycode", "button", "index", "x", "y", "is_mouse", "on_control"]:
			if e.has(f):
				d[f] = e[f]
		if k.begins_with("touch") and not d.has("is_mouse"):
			d["is_mouse"] = not _down.any(func(o: Dictionary) -> bool: return bool(o.get("is_mouse", false)))      # the engine lets one finger be the mouse too: the first, until it lifts
		if on >= 0:
			_began_on[k] = on
			d["on_control"] = on != 0
		_down.append(d)

func _down_event(d: Dictionary, pressed: bool) -> InputEvent:
	if String(d["kind"]) == "action":
		var a := InputEventAction.new()
		a.action = String(d["action"])
		a.pressed = pressed
		a.strength = 1.0 if pressed else 0.0
		return a
	return _gesture_event(d, pressed)

## What a checkpoint holds down is held down again through the engine's input, by the same events, and no node that stands with the tree sees
## one: they were pressed before the checkpoint. (A node that never pauses hears the press once more, on a control.) An action something else pressed is pressed as an action, as before.
## A finger or a mouse button is pressed again with the window's GUI listening (Step 30): the GUI remembers which control a press began
## on and gives that one the release. The tree stands meanwhile, so no control is told of the press. Without it a rebuilt scene never heard
## the finger lift: a kettle held down at the checkpoint went on heating until it burned.
func _hold_again(run: Dictionary) -> void:
	var was := root.gui_disable_input
	var stood := paused
	paused = true
	root.gui_disable_input = true
	for d in _down:
		_parse(_down_event(d, false))
	Input.flush_buffered_events()
	for a in InputMap.get_actions():
		if not String(a).begins_with("ui_"):
			Input.action_release(a)
	_down = []
	var held: Array = run.get("down", [])
	_down_known = run.has("down")
	_overtaken = {}
	var on_one := func(d: Dictionary) -> bool: return String(d["kind"]) in ["mouse", "touch"] and bool(d.get("on_control", true))
	for gui in [false, true]:            # those that met a control last: a window that listens no more forgets what was pressed on it
		for d in held:
			if on_one.call(d) != gui:
				continue                 # a press that met no control must meet none now
			root.gui_disable_input = not gui
			var also_mouse := Input.emulate_mouse_from_touch
			if String(d["kind"]) == "touch" and not bool(d.get("is_mouse", true)):
				Input.emulate_mouse_from_touch = false      # a second finger that stayed when the first lifted is no mouse: pressed alone it would become one
			_parse(_down_event(d, true))
			Input.flush_buffered_events()
			Input.emulate_mouse_from_touch = also_mouse
	for d in held:
		var pointer := String(d["kind"]) in ["mouse", "touch"]
		var under := control_under(root, Vector2(float(d["x"]), float(d["y"]))) if pointer and bool(d.get("on_control", false)) else null
		_track_down(d, true, -1 if not d.has("on_control") else under.get_instance_id() if under != null else 0 if not bool(d["on_control"]) else -1)
	root.gui_disable_input = was
	paused = stood
	for pa in run.get("pressed", []):
		if not Input.is_action_pressed(String(pa["action"])):
			Input.action_press(String(pa["action"]), float(pa.get("strength", 1.0)))

func _take_snapshot(id: String, args: Dictionary = {}) -> void:
	if not _held_reasons.is_empty():
		_err(id, "E_UNSUPPORTED", "snapshot refused: unsupported state: held: %s" % ", ".join(_held_reasons))
		return
	if _env_frames_left > 0:
		_err(id, "E_UNSUPPORTED", "snapshot refused: unsupported state: an environment interval is running (%d frames left)" % _env_frames_left)
		return
	if _adapter.barrier() != "" and not _ignore_barrier:
		_err(id, "E_UNSUPPORTED", "snapshot refused: unsupported state: barrier %s" % _adapter.barrier())
		return
	# a rollback capture (Step 12 review L-5): no physics step runs between the apply and the rollback, so a
	# pending area contact cannot fire twice — the adapter skips its geometric refusals (holds still refuse)
	var held_ui := _held_controls()
	if not held_ui.is_empty() and _adapter.has_method("snapshot"):
		# a GUI control's pressed state is the GUI's, not the game's: every apply rebuilds the scene, and the new
		# control never saw the press (Step 12 delta NEW-1) — refused, also for a rollback capture
		_err(id, "E_UNSUPPORTED", "snapshot refused: unsupported state: a GUI control is held (%s): its pressed state cannot be checkpointed" % ", ".join(held_ui))
		return
	for d in _down:
		var began: int = _began_on.get(_down_id(d), 0) if String(d["kind"]) in ["mouse", "touch"] and bool(d.get("on_control", false)) else 0
		if began != 0 and _adapter.has_method("snapshot"):
			# the window remembers which control a press began on and gives it the release. Pressed again after an apply, a finger meets what lies there then
			var now_there := control_under(root, Vector2(float(d["x"]), float(d["y"])))
			if now_there == null or now_there.get_instance_id() != began:
				_err(id, "E_UNSUPPORTED", "snapshot refused: unsupported state: a finger is still down on a control that is no longer under it: which one hears it lift cannot be given back")
				return
	var rollback := bool(args.get("for_rollback", false))
	var g: Dictionary
	if not _adapter.has_method("snapshot"):
		g = {"tick": _adapter.clock(), "read": (_adapter.project("game") as Dictionary).get("value", {})}      # a probe of a game that keeps nothing (Step 30): to be compared, never applied
	else:
		g = _adapter.snapshot({"for_rollback": rollback}) if _adapter.get_method_argument_count("snapshot") >= 1 else _adapter.snapshot()
	if g.has("error"):
		_err(id, "E_UNSUPPORTED", "snapshot refused: unsupported state: %s" % g["error"])
		return
	var files := _read_game_files(args.get("files", []))
	if files.has("error"):
		_err(id, "E_UNSUPPORTED", "snapshot refused: unsupported state: %s" % files["error"])
		return
	var answer := {"tick": str(_executed), "game_clock": str(_adapter.clock()), "state_hash": _adapter.state_hash(), "rate": _rate, "mode": _mode, "speed": _speed_text(),
		"runner": {"pending_inputs": _inputs.duplicate(true), "pressed": _pressed_actions(), "down": _down.duplicate(true), "input_seq": _input_seq, "env_frames_left": _env_frames_left},
		"game": g, "files": files["files"], "timeline": _timeline, "window": [root.size.x, root.size.y]}   # presentation is not part of a checkpoint: a restore derives it from the tick
	var size := JSON.stringify(answer, "", true, true).to_utf8_buffer().size()
	if size > ANSWER_MAX_BYTES:
		# one answer is one wire line (< 1 MiB): a larger checkpoint is refused with its size, not lost in a timeout (Step 12 delta NEW-4)
		_err(id, "E_UNSUPPORTED", "snapshot refused: the checkpoint is %d bytes, more than one answer carries (%d): the game's state, events or saves are too large" % [size, ANSWER_MAX_BYTES])
		return
	_ok(id, answer, true)

const GAME_FILES_MAX_BYTES := 524288    # raw bytes: base64 and the rest of the checkpoint must fit one answer (Step 12 delta NEW-4)

const HELD_SCAN_MAX := 4096

## The scene's GUI buttons held down right now (bounded walk).
func _held_controls() -> Array:
	# the whole tree under the root: the scene and the game's autoloads (a HUD can live in one: Step 12 delta-4)
	return held_controls_in(root, HELD_SCAN_MAX)

## The control a press at `p` (the viewport's own coordinates) begins on, as the engine's window finds it: the last one drawn of those that take a
## press, by canvas layer and then by place in the tree. Null: none. The engine does not say, so it is looked for the same way (static: tested on its own).
static func control_under(scene: Node, p: Vector2) -> Control:
	var tops: Array = []                # [layer, control], in the order of the tree
	var stack: Array = [[scene, 0]]
	while not stack.is_empty():
		var at: Array = stack.pop_back()
		var n: Node = at[0]
		var layer: int = at[1]
		if n is CanvasLayer:
			if not (n as CanvasLayer).visible:
				continue
			layer = (n as CanvasLayer).layer
		elif n is SubViewport or (n is CanvasItem and not (n as CanvasItem).visible):
			continue
		elif n is Control:
			tops.append([layer, tops.size(), n])
			continue
		var kids := n.get_children(true)
		kids.reverse()
		for c in kids:
			stack.append([c, layer])
	tops.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for i in range(tops.size() - 1, -1, -1):
		var hit := _hit_in(tops[i][2], p)
		if hit != null:
			return hit
	return null

static func _hit_in(n: CanvasItem, p: Vector2) -> Control:
	if not n.visible:
		return null
	var c := n as Control
	var inside := false
	if c != null:
		var local := c.get_global_transform_with_canvas().affine_inverse() * p
		inside = bool(c.call("_has_point", local)) if c.get_script() != null and c.has_method("_has_point") else Rect2(Vector2.ZERO, c.size).has_point(local)
	if c == null or inside or not c.clip_contents:
		var kids := n.get_children(true)
		for i in range(kids.size() - 1, -1, -1):
			if kids[i] is CanvasItem and not (kids[i] as CanvasItem).top_level:
				var hit := _hit_in(kids[i], p)
				if hit != null:
					return hit
	return c if inside and c.mouse_filter != Control.MOUSE_FILTER_IGNORE else null

## The buttons held down under `scene`, walking at most `limit` nodes; past the limit the answer says so, so a
## checkpoint is refused rather than guessed (static: tested on its own, tests/fixtures/held_controls_test.gd).
static func held_controls_in(scene: Node, limit: int) -> Array:
	var out: Array = []
	if scene == null:
		return out
	var stack: Array = [scene]
	var seen := 0
	while not stack.is_empty() and seen < limit:
		var n: Node = stack.pop_back()
		seen += 1
		# a held push button, and a held touch-screen button (a Node2D, not a Control: Step 12 delta-2 low); a
		# toggle's pressed state is its value, not a hold, and is not refused (stated in SNAPSHOTS.md)
		if (n is BaseButton and (n as BaseButton).is_pressed() and not (n as BaseButton).toggle_mode) or (n is TouchScreenButton and (n as TouchScreenButton).is_pressed()):
			out.append(String(n.name))
		for c in n.get_children():
			stack.append(c)
	if not stack.is_empty():
		out.append("(more than %d nodes: not every control could be checked)" % limit)   # fail closed: refused, not guessed
	return out
## The game's own save files at the checkpoint tick (Step 12 review M-6), read from this session's
## private user folder: content (base64) or null when the file does not exist. Preferences are never
## listed here (they are the player's settings and survive every load).
func _read_game_files(paths: Variant) -> Dictionary:
	var out := {}
	var total := 0
	if not (paths is Array):
		return {"files": out}
	for pth in paths:
		var ps := String(pth)
		if not ps.begins_with("user://") or ps.contains(".."):
			return {"error": "a game file outside user:// (%s)" % ps}
		if not FileAccess.file_exists(ps):
			out[ps] = null
			continue
		var b := FileAccess.get_file_as_bytes(ps)
		total += b.size()
		if total > GAME_FILES_MAX_BYTES:
			return {"error": "the game's save files are larger than %d bytes" % GAME_FILES_MAX_BYTES}
		out[ps] = Marshalls.raw_to_base64(b)
	return {"files": out}

## Put the game's save files back as they were at the checkpoint tick, only inside this session's private
## user folder (the gateway names it; a folder that is not it is refused before anything is written).
func _write_game_files(files: Variant, allowed_root: String) -> String:
	if not (files is Dictionary) or (files as Dictionary).is_empty():
		return ""
	if not _web:
		var udir := OS.get_user_data_dir()
		if allowed_root == "" or not udir.begins_with(allowed_root):
			return "the session's user folder %s is not inside its private data home; no file is written" % udir
	for pth in files:
		var ps := String(pth)
		if not ps.begins_with("user://") or ps.contains(".."):
			return "a game file outside user:// (%s)" % ps
		var v: Variant = files[pth]
		if v == null:
			if FileAccess.file_exists(ps):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(ps))
			continue
		var f := FileAccess.open(ps, FileAccess.WRITE)
		if f == null:
			return "cannot write %s" % ps
		f.store_buffer(Marshalls.base64_to_raw(String(v)))
		f.close()
	return ""

func _int_like(v: Variant) -> bool:
	# JSON numbers arrive as floats (160.0); ticks may also travel as strings
	return (v is int) or (v is float and float(v) == floorf(float(v)) and float(v) >= 0.0) or (v is String and String(v).is_valid_int())

## A checkpoint body the runner can apply, or why not (Step 12 review M-3: a malformed entry used to stop
## the apply with a script error and leave the gateway waiting 30 s).
func _snapshot_problem(data: Variant) -> String:
	if not (data is Dictionary):
		return "the checkpoint body is not an object"
	if not (data.get("game", null) is Dictionary):
		return "the checkpoint has no game section"
	var run: Variant = data.get("runner", {})
	if not (run is Dictionary):
		return "the runner section is not an object"
	if not (run.get("pending_inputs", []) is Array) or not (run.get("pressed", []) is Array):
		return "pending_inputs and pressed must be arrays"
	for e in run.get("pending_inputs", []):
		if not (e is Dictionary) or not e.has("tick") or not _int_like(e["tick"]) or not e.has("kind"):
			return "a pending input without a tick or a kind: %s" % str(e).left(120)
	for pa in run.get("pressed", []):
		if not (pa is Dictionary) or not InputMap.has_action(String(pa.get("action", ""))):
			return "a held action the game does not have: %s" % str(pa).left(120)
	if not str(data.get("tick", "")).is_valid_int():
		return "the checkpoint has no tick"
	return ""

## Whether this session's window is of the size of the one the checkpoint was taken in; true when it does not say (one made before Step 30).
func _same_window(data: Dictionary) -> bool:
	var w: Variant = data.get("window", null)
	return not (w is Array and w.size() == 2) or (int(w[0]) == root.size.x and int(w[1]) == root.size.y)

func _apply_snapshot(id: String, data: Dictionary, rebuilt: bool = false) -> void:
	var problem := _snapshot_problem(data)
	if problem != "":
		_err(id, "E_SCHEMA", problem)
		return
	var g: Dictionary = data.get("game", {})
	# every apply rebuilds the scene first (Step 12 review B-2): a scene that ran on from the checkpoint keeps
	# physics-server state no setter rewinds (contacts, a body's place in the broadphase); the adapter asks for
	# the rebuild through the game's own hand-off and the checkpoint is applied again into the new scene
	if rebuilt:
		# the window lets go of the control its pointer lies on, before the game's own buttons are told that they are held: told after, they would hear it leave
		var listens := not root.gui_disable_input
		root.gui_disable_input = true
		root.gui_disable_input = not listens
	var r: Dictionary = _adapter.restore(g, {"rebuilt": rebuilt, "other_window": not _same_window(data)}) if _adapter.get_method_argument_count("restore") >= 2 else _adapter.restore(g)
	if r.has("reload") and rebuilt:
		# the scene was just rebuilt for this checkpoint and the adapter asks again: a level this build does not
		# have would loop forever (Step 12 delta NEW-3)
		_err(id, "E_CHECK_FAILED", "the adapter asked to rebuild the scene again after rebuilding it (%s): the checkpoint names a scene this build cannot make" % String(r["reload"]))
		return
	if r.has("reload"):
		_last_clock = int(g.get("tick", 0))  # the rebuilt scene starts at the checkpoint's clock (no re-attach jump)
		_restore_wait = {"id": id, "data": data}
		change_scene_to_file.call_deferred(String(r["reload"]))
		return
	if not bool(r.get("ok", false)):
		_err(id, "E_CHECK_FAILED", "the adapter could not restore the checkpoint: %s" % String(r.get("error", "unknown")))
		return
	var ferr := _write_game_files(data.get("files", {}), String(data.get("allowed_root", "")))
	if ferr != "":
		_err(id, "E_CHECK_FAILED", "the game's files could not be restored: %s" % ferr)
		return
	var tick := int(String(data.get("tick", "0")))
	var run: Dictionary = data.get("runner", {})
	_changed_by_hand = true
	_executed = tick
	_applied_through = tick
	_last_applied = []
	_committed = false
	_inputs = []
	for e in run.get("pending_inputs", []):
		var d: Dictionary = e
		d["tick"] = int(d["tick"])
		d["seq"] = int(d.get("seq", 0))
		_inputs.append(d)
	_inputs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tick"]) < int(b["tick"]) or (int(a["tick"]) == int(b["tick"]) and int(a["seq"]) < int(b["seq"])))
	_input_seq = maxi(_input_seq, int(run.get("input_seq", 0)))
	_env_frames_left = int(run.get("env_frames_left", 0))
	_hold_again(run)
	_last_applied = []
	_last_clock = _adapter.clock()
	_game_clock0 = _last_clock - _executed
	_paused_at_tick = _executed
	_src_tick = -1
	_last_captured_tick = -1
	_gpu_draw_skipped = 0
	_restored_particles = not _particles.is_empty()
	_restored_bare = -1 if bool(r.get("picture", false)) else _executed
	if _restored_bare < 0:
		_redraw_all()                    # what is painted in _draw was painted from the scene as it was built, a frame before its state was set
	_rebase(Time.get_ticks_usec())
	# a new timeline (Step 12 review L-6): event seqs after the checkpoint are reused by the new run, so a
	# cursor from before the apply is refused and pending subscriptions are answered as rewound
	_timeline += 1
	for sub in _subs:
		_ok(String(sub["id"]), {"events": [], "next_seq": int(sub["seq"]), "rewound": true, "timeline": _timeline, "tick": str(_executed)})
	_subs = []
	_ok(id, {"tick": str(_executed), "game_clock": str(_last_clock), "state_hash": _adapter.state_hash(), "presentation": _adapter.project("presentation"), "timeline": _timeline, "picture": _restored_bare < 0, "picture_why": String(r.get("why", "")) if _restored_bare >= 0 else ""})

## The picture after an apply (Step 29 re-check N1). Studio rebuilds the scene and the adapter sets its state; what is drawn is a
## third thing: a camera, a sprite's frame, a layer's view are set by the game's own frame code, and none has run. Measured on both
## games: at the restored tick nearly every pixel was another one, and one tick on a camera that eases was still elsewhere. An
## adapter that puts those back answers `picture: true` from restore(), and everything is painted again here. Without it the frames
## say so: `restored_not_drawn` until a tick has run, `restored_picture` from then on (what eases or is baked is not the run's).
func _redraw_all() -> void:
	var stack: Array = [current_scene]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is CanvasItem:
			(n as CanvasItem).queue_redraw()
		for c in n.get_children(true):
			stack.append(c)

func _gate(will: bool) -> void:
	paused = not _tick_ran
	PhysicsServer2D.set_active(will)
	PhysicsServer3D.set_active(will)

# ------------------------------------------------------------------ attach (CLOCK_CONTRACT §2, ADAPTER_CONTRACT §2)

func _attach_if_needed() -> void:
	if _adapter == null:
		return
	var scene := current_scene
	if scene == null or not is_instance_valid(scene) or scene.is_queued_for_deletion() or not scene.is_node_ready():
		# between scenes: no tick may run (barrier). One that is on its way out is no scene to attach to: every adapter says no to it, which was
		# taken for an attach() that fails, and the session lost its adapter for good (T-OBS-BOUNDS, Step 30's own final run)
		_attached_scene = null
		return
	if scene == _attached_scene and _adapter.attached():
		return
	if _attach_frame_override >= 0 and _physics_frames < _attach_frame_override:
		return
	var first := _attach_count == 0
	_adapter.attach(scene, {"session": _session, "rate": _rate, "mode": _mode, "carry": _carry()})
	if not _adapter.attached():
		# an error inside attach() ends it and nothing else: every later call then failed on every frame, and the session hung (Step 30)
		_adapter_error = "its attach() did not take the scene %s: read the session's log for the script error" % scene.scene_file_path
		_adapter = null
		push_error("STUDIO adapter: %s" % _adapter_error)
		return
	_apply_audio_policy()
	var caps: Dictionary = _adapter.capabilities() if _adapter.has_method("capabilities") else {}
	_hold_actions = caps.get("hold_actions", [])
	_pres_binding = String(caps.get("presentation_binding", "exact"))
	_tick_idle = String(caps.get("tick_phase", "physics")) in ["idle", "deferred"]
	_tick_deferred = String(caps.get("tick_phase", "physics")) == "deferred"
	_pres_binding_reason = String(caps.get("presentation_reason", ""))
	_attached_scene = scene
	_restored_bare = -1                  # a scene the game built itself (the next level): the straight run builds it too
	_attach_count += 1
	_canvas_open = true                  # a new scene is shown: the gate closes it again at the end of this iteration
	_scan_presentation()
	if first:
		_attach_us = Time.get_ticks_usec()
		_last_iter_us = _attach_us
		var at_attach: int = _adapter.clock()
		if at_attach != _game_clock0:
			# the game ticked between its _ready and Studio's first callback: refuse time commands (CLOCK §2)
			_attach_refused = "clock_moved_before_attach (game clock %d after _ready, %d at attach)" % [_game_clock0, at_attach]
	if not first:
		var c: int = _adapter.clock()
		# where the scheduler left the clock: the last clock seen under Studio's clock; under the game's own
		# driver the old scene may tick in the barrier frame and its hand-off drops that tick, so the
		# expectation there is the clock at attach plus the ticks the runner counted
		var expect: int = _last_clock if _mode != "realtime" else _game_clock0 + _executed
		if _rebase_on_reattach != "":
			# a reload the session itself asked for (a fixture: load a save): the new scene's clock is the save's, by
			# declaration — the expected clock is re-based to it, never counted as hidden time (part-1 review F6) — but only
			# to the clock the fixture stated: a game that is not there moved by itself (part-2 review P9), counted as hidden
			_check_rebase_to(_rebase_on_reattach, _rebase_expect, c)
			_declare_rebase(_rebase_on_reattach, expect, c, _rebase_expect)
			_rebase_on_reattach = ""
			_rebase_expect = -1
		elif not _restore_wait.is_empty():
			pass                             # rebuilt for a checkpoint, at whatever clock the game starts with: no tick runs until it is applied, and applying it checks the clock (Step 30)
		elif c != expect:
			# a re-attach must find the game's clock where the scheduler left it (CLOCK §2, review H-2)
			_reattach_jumps += 1
			_hidden_ticks += absi(c - expect)
			_mismatches += 1
			_event("reattach_clock_jump", {"was": expect, "now": c, "tick": str(_executed)})
	_last_clock = _adapter.clock()
	_event("attached", {"scene": scene.scene_file_path, "count": _attach_count, "game_clock": _adapter.clock()})

## A declared re-base of the tick↔game-clock relation (CLOCK_CONTRACT §11, part-1 review F5/F6): the game's clock is
## `now` by declaration — the game's own driver ran (realtime), or a fixture the session asked for loaded a save or reset
## the game. The expected clock follows it (game clock − tick is the new offset), it is counted and reported (`rebases`,
## a clock_rebase event), and it is never hidden time. Every tick after it must again move the clock by exactly one.
func _declare_rebase(reason: String, was: int, now: int, expected: int = -1) -> void:
	_game_clock0 = now - _executed
	_last_clock = now
	if _hold_clock >= 0:
		_hold_clock = now
	_rebases += 1
	_rebase_last = {"reason": reason, "was": str(was), "now": str(now), "tick": str(_executed)}
	if expected >= 0:
		_rebase_last["expected"] = str(expected)
	_event("clock_rebase", _rebase_last)

## Leaving the game's own driver (part-1 review F5). In realtime every engine iteration counts as a tick and one that
## does not move the game's clock by exactly one counts as a mismatch: right for a driver that ticks once per physics step
## (the reference), wrong for one that paces its ticks on the wall clock (Corn: 30 a wall second while the engine
## iterates as fast as it can). A realtime segment is never clock evidence (§10.5): its mismatches are set apart
## (`realtime_mismatches`), and the relation is re-based from the game's clock now, so the Studio clock after it is judged
## exactly. The realtime tick of this iteration is that segment's, not the next clock's.
func _leave_realtime() -> void:
	var seg := _mismatches - _rt_mismatch_base
	if seg > 0:
		_realtime_mismatches += seg
		_mismatches -= seg
	_tick_ran = false
	if _adapter == null or _attached_scene == null or not _adapter.attached():
		return
	var c: int = _adapter.clock()
	var was := _game_clock0 + _executed
	if c != was:
		_declare_rebase("realtime", was, c)
	_last_clock = c

## A game command (a fixture) that moved the game's clock by declaration: `reloading` — the scene is being reloaded and its
## re-attach is the re-base; else the clock moved in this scene (a reset) and is re-based now. A tick that ran in this
## iteration before the command is judged against the clock it reached before it (`before`).
func _command_rebase(reason: String, before: int, reloading: bool, expect_to: int = -1) -> void:
	if reloading:
		_rebase_on_reattach = reason
		_rebase_expect = expect_to
		return
	var c: int = _adapter.clock()
	_check_rebase_to(reason, expect_to, c)
	if _tick_ran:
		if before != _clock_before + 1:
			_mismatches += 1
			if before > _clock_before + 1 and _mode != "realtime":
				_hidden_ticks += before - _clock_before - 1
		_clock_before = c - 1            # the tick is judged above; _after_tick must not judge it again against the re-based clock
	_declare_rebase(reason, before, c, expect_to)

## A declared re-base trusts the game's clock only as far as the fixture stated it (part-2 review P9: an adapter whose reset
## also ran three ticks was re-based to 3 and passed). A fixture names the clock the game must be at after it
## (`clock_rebase_to`: a reset 0, a load the save's tick); any other clock is counted as hidden ticks and a mismatch, and the
## verdict fails. A fixture that states none is re-based as before (and says so: `rebase_last.expected` is absent). Under
## the game's own driver (realtime) the reloaded game may tick by itself before the re-attach: realtime is never clock
## evidence (§10.5), so the check is Studio's clock's only.
func _check_rebase_to(reason: String, expect_to: int, now: int) -> void:
	if expect_to < 0 or now == expect_to or _mode == "realtime":
		return
	_rebase_wrong += 1
	_mismatches += 1
	_hidden_ticks += absi(now - expect_to)
	_event("clock_rebase_mismatch", {"reason": reason, "expected": str(expect_to), "now": str(now), "tick": str(_executed)})

## What the by-construction presentation claim needs (PRESENTATION.md §1): particles with a fixed seed,
## no physics interpolation, and GPU particles drawn every tick (they advance on drawn frames, so a draw
## cap or skipped frames move them off their tick). Scanned at attach and before each capture; a game that
## breaks a condition is told (session.verdict, capture.frames) instead of being trusted (review M-1, M-2).
func _scan_presentation() -> void:
	# once at attach: particles already in the tree join the live set (later ones arrive through node_added)
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		_on_node_added(n)
		for c in n.get_children():
			stack.append(c)
	_pres_cond = _live_conditions()

## Particles enter and leave the tree at any time (an emitter spawned at a dash): they are tracked as they
## come and go, so a skipped draw is counted the moment a GPU emitter exists and the report reads the
## live set (Step 10 delta N-3: a scan at attach and capture missed an emitter spawned in between).
var _particles: Dictionary = {}      # instance id -> node

func _has_gpu_particles() -> bool:
	for n in _particles.values():
		if is_instance_valid(n) and (n is GPUParticles2D or n is GPUParticles3D):
			return true
	return false

func _on_node_added(n: Node) -> void:
	if n is GPUParticles2D or n is GPUParticles3D or n is CPUParticles2D or n is CPUParticles3D:
		_particles[n.get_instance_id()] = n

func _on_node_removed(n: Node) -> void:
	_particles.erase(n.get_instance_id())

func _live_conditions() -> Dictionary:
	var unseeded: Array = []
	var gpu := 0
	for k in _particles.keys():
		var n: Node = _particles[k]
		if not is_instance_valid(n):
			_particles.erase(k)
			continue
		if n is GPUParticles2D or n is GPUParticles3D:
			gpu += 1
		if not bool(n.get("use_fixed_seed")):
			unseeded.append(str(root.get_path_to(n)) if n.is_inside_tree() else str(n.name))
	return {"unseeded_particles": unseeded, "gpu_particles": gpu, "physics_interpolation": bool(physics_interpolation)}

func _presentation_exact() -> Dictionary:
	_pres_cond = _live_conditions()
	var reasons: Array = []
	if not (_pres_cond.get("unseeded_particles", []) as Array).is_empty():
		reasons.append("unseeded_particles")
	if bool(_pres_cond.get("physics_interpolation", false)):
		reasons.append("physics_interpolation")
	if _gpu_draw_skipped > 0:
		reasons.append("gpu_particles_skipped_draws")
	if _restored_particles:
		reasons.append("restored_particles")
	if _restored_bare >= 0:
		reasons.append("restored_not_drawn" if _executed == _restored_bare else "restored_picture")
	if _mode == "realtime":
		reasons.append("realtime")
	if _pres_binding == "tolerance":
		reasons.append("adapter_tolerance")   # the adapter declares wall-time presentation it cannot bind (Corn's HUD flashes, notices: part-1 review F7)
	return {"exact": reasons.is_empty(), "reasons": reasons, "conditions": _pres_cond, "gpu_draw_skipped": _gpu_draw_skipped,
		"binding": {"level": _pres_binding, "reason": _pres_binding_reason}}

# ------------------------------------------------------------------ scheduler

func _decide_tick() -> void:
	var now := Time.get_ticks_usec()
	if _env_frames_left > 0:
		_env_frames_left -= 1
		if not _ignore_hold:             # the hold control ignores this interval too (it must then be caught)
			_uncommit()
			_count_held(["environment"])
			if _mode != "realtime":
				paused = true
			return
	var reasons: Array = _adapter.hold()
	if _ignore_hold:
		reasons = []
	if not reasons.is_empty():
		_uncommit()
		_count_held(reasons)
		if _mode != "realtime":
			paused = true
		return
	if not _held_reasons.is_empty():
		_held_reasons = []
		_hold_clock = -1
		_window.clear()
		_rebase(now)                     # resume from a hold re-bases the anchor (CLOCK §4)
	var b: String = _adapter.barrier()
	if b != "" and not _ignore_barrier:
		_uncommit()
		_barriers += 1                   # the engine resolves it in this iteration; no tick runs
		if _mode != "realtime":
			paused = true
		return
	var run := false
	if _mode == "realtime":
		run = true
	else:
		run = _committed                 # decided at the end of the previous iteration, inputs applied there
	_committed = false
	if run and _mode != "realtime" and _applied_through < _executed + 1:
		run = false                      # never run a tick whose inputs were not applied (cannot happen: _predecide applies them)
	if run:
		_adapter_before_tick()
		var pre: int = _adapter.clock()
		if _mode != "realtime" and pre != _last_clock:
			# the game's clock moved since the end of the last iteration without a tick (game code in a
			# frame callback, a timer): hidden time, counted before this tick absorbs it (review H-2)
			_hidden_ticks += absi(pre - _last_clock)
			_mismatches += 1
		_last_clock = pre
		_clock_before = pre
		_executed += 1
		_ran += 1
		_exec_since_anchor += 1
		if _step_budget > 0 and (_mode == "step" or _studio_paused):
			_step_budget -= 1
		_tick_ran = true
		for pa in _preview_anims:
			if is_instance_valid(pa["sprite"]):
				_place_animation(pa)            # the clip's frame for this tick (Step 16): the frame drawn after it shows it
		# counted once per tick: here, if the bus was audible at the tick's start, else by _late_frame if the game made
		# it audible during its frame (the answer of an advance is sent before the last tick's late frame)
		_tick_audible = false
		if (_hold_silence() or _bus_audible()) and not _real_time():
			_audible_unpaced += 1
			_tick_audible = true
		if _seed_skip_tick == _executed and _mode != "realtime":
			paused = true                # NODROP control: count the tick but do not run it
			return
	if _mode != "realtime":
		paused = not run

## The committed tick did not run after all: a barrier or a hold appeared in this iteration's physics
## flush (an Area2D signal from the previous tick starts a scene change or a hold — the runner cannot
## know it when it commits). Its action inputs are undone (the inverse event, parsed while the tree is
## held) and queued again, so they are applied once more right before the tick really runs and their
## edges land on it (Step 07 review H-3; measured: without this, a tap at the first tick of level 2
## was pressed but not just-pressed when the tick ran).
func _uncommit() -> void:
	if not _committed:
		return
	_committed = false
	if _mode != "realtime":
		paused = true                    # the inverse events must reach no game handler (Step 07 delta N-1)
	for k in range(_last_applied.size() - 1, -1, -1):
		var e: Dictionary = _last_applied[k]
		if String(e["kind"]) == "game":
			# a recorded game command (D4) has taken effect through the adapter before the tick: there is no inverse event,
			# and applying it again would take it twice. It stays applied, before the tick that really runs, as when it was
			# recorded (between ticks). Round-2 D13: it fell through to the action branch, a script error aborted the
			# un-commit after the tick's later presses were inverted and before they were queued again: they were lost
			continue
		if bool(e.get("moved", false)):
			_gesture_deliver(_move_event(e, true))   # back to where it was: the finger is still down
			continue
		_track_down(e, not bool(e["pressed"]))
		if String(e["kind"]) == "key":
			Input.parse_input_event(_gesture_event(e, not bool(e["pressed"])))   # paused: the input map takes it, no game handler (N-1)
			continue
		if String(e["kind"]) in ["mouse", "touch"]:
			# a GUI control that took the press must see its release, or it stays pressed and the re-applied press
			# is not an edge (Step 13 review H3); released far from every control, the press is cancelled
			# (button_up, never the click's `pressed`), as when a finger slides off a button
			var inv_ev := _gesture_event(e, not bool(e["pressed"]))
			if inv_ev is InputEventMouseButton:
				(inv_ev as InputEventMouseButton).position = Vector2(-100000, -100000)
				(inv_ev as InputEventMouseButton).global_position = Vector2(-100000, -100000)
			elif inv_ev is InputEventScreenTouch:
				(inv_ev as InputEventScreenTouch).position = Vector2(-100000, -100000)
			_gesture_deliver(inv_ev)
			continue
		var inv := InputEventAction.new()
		inv.action = String(e["action"])
		inv.pressed = not bool(e["pressed"])
		inv.strength = 1.0 if inv.pressed else 0.0
		Input.parse_input_event(inv)
	Input.flush_buffered_events()
	for e in _last_applied:
		if String(e["kind"]) != "game":   # taken once (D13): never queued again
			_inputs.append(e)
	_inputs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tick"]) < int(b["tick"]) or (int(a["tick"]) == int(b["tick"]) and int(a["seq"]) < int(b["seq"])))
	_applied_through = mini(_applied_through, _executed)
	_last_applied = []
	_uncommitted += 1

func _adapter_before_tick() -> void:
	if _load_us > 0:
		OS.delay_usec(_load_us)          # the seeded workload: this tick costs _load_us of wall time
	if _adapter.has_method("before_tick"):
		_adapter.before_tick()

## Overrun policy (CLOCK §4): with "fail" and a bound, a cumulative deficit past the bound stops the
## clock at a tick boundary and fails a running advance with E_CLOCK_OVERRUN; "degrade" keeps running
## at the achievable rate. Ticks are never dropped either way — the deficit is wall pacing.
func _check_overrun() -> void:
	if _overrun != "fail" or _overrun_tripped >= 0 or _mode != "engine-fixed-step" or _speed_max:
		return
	if _studio_paused and not bool(_advance.get("paced", false)):
		return                           # a stopped clock owes nothing: only a running clock can fall behind
	_due(Time.get_ticks_usec())          # the current debt, not the previous iteration's (Step 09 review L-3)
	var cum := _debt + _debt_rebased_total - _overrun_base
	if cum <= _bound():
		return
	_overrun_tripped = _executed
	_event("overrun", {"tick": str(_executed), "debt_ticks": str(_debt), "debt_rebased_ticks_total": str(_debt_rebased_total), "bound": _bound()})
	if not _advance.is_empty() and not _advance.has("finish"):
		var id: String = _advance["id"]
		_advance = {}
		_step_budget = 0
		_err(id, "E_CLOCK_OVERRUN", "the clock fell %d ticks behind at tick %d (bound %d, policy fail): effective speed %.3fx — nothing was dropped" % [cum, _executed, _bound(), float(_exec_since_anchor) / maxf(0.001, float(Time.get_ticks_usec() - _anchor_us) / 1000000.0) / _rate])
	_studio_paused = true                # stopped here, whatever was running
	_paused_at_tick = _executed
	_pause_us = Time.get_ticks_usec()

## Rendered acceleration: at a speed above the draw rate the engine still runs one tick per
## iteration but draws only `_draw_hz` frames per wall second (RenderingServer.render_loop_enabled),
## so simulation steps and rendered frames are distinct and both are reported. A capture draws every
## iteration (its frames show consecutive ticks) unless it is `natural`, which keeps the draw rate and
## captures the frames the screen showed (Step 14); headless draws nothing; the Web draws every browser frame unless a draw rate
## was asked for (Step 29: a frame not drawn there is a tick that costs no picture; still at most one tick a browser frame).
func _gate_draw() -> void:
	if _web and _draw_hz <= 0:
		if not _canvas_open:
			RenderingServer.render_loop_enabled = true
			_gate_canvas(true)
		return
	if DisplayServer.get_name() == "headless":
		_gate_canvas(_mode == "realtime")    # nothing is ever drawn here: the canvas can stay closed under Studio's clock
		return
	if _draw_hz <= 0 or (not _capture.is_empty() and not bool(_capture.get("natural", false))) or _mode == "realtime":
		if not RenderingServer.render_loop_enabled:
			RenderingServer.render_loop_enabled = true
		_gate_canvas(true)
		return
	var now := Time.get_ticks_usec()
	var draw := now - _last_draw_us >= 1000000 / _draw_hz
	RenderingServer.render_loop_enabled = draw
	# a stopped clock draws the same picture again: its canvas stays open (a re-open redraws all of it)
	_gate_canvas(draw or paused or not _committed)
	if draw:
		_last_draw_us = now
	else:
		_frames_skipped += 1
		if _tick_ran and _has_gpu_particles():
			_gpu_draw_skipped += 1           # a tick whose frame is not drawn: GPU particles skip its step (paused frames do not count)

## The canvas gate (Step 29, ADAPTER_CONTRACT §2 `draw_gate`). RenderingServer.render_loop_enabled stops the renderer, not the
## game: every CanvasItem that queued a redraw still runs its _draw, drawn or not, headless included. A game that paints itself
## in _draw pays for a picture nobody sees on every tick (Motorio: 4.7 ms of a 5.6 ms tick). An adapter whose _draw code writes
## nothing a rule reads may take `draw_gate(open)`: closed, it holds its canvas back; open, it shows it again, and showing it
## queues a redraw of all of it, so the frame about to be drawn is painted from the state of its own tick. Without the method
## nothing changes. It is asked only when the answer changes, and a new scene starts open.
func _gate_canvas(open: bool) -> void:
	if _adapter == null or _attached_scene == null or not _adapter.has_method("draw_gate"):
		return
	if open != _canvas_open:
		_adapter.draw_gate(open)
		_canvas_open = open
	if not open and _tick_ran:
		_canvas_gated_ticks += 1

func _count_held(reasons: Array) -> void:
	if _held_reasons.is_empty():
		_hold_clock = _adapter.clock()
	_held_reasons = reasons
	_held_frames += 1
	_held_frames_total += 1

## floor(elapsed_us × rate × num / (den × 10^6)) in int64, split so no product overflows (rate ≤ 10^4,
## num, den ≤ 10^4: the largest product is < 10^17). Cross-checked against BigInt (T-CLK-ACCUM).
static func target_ticks(elapsed_us: int, rate: int, num: int, den: int) -> int:
	if elapsed_us <= 0:
		return 0
	var r := rate * num
	var d := den * 1000000
	return (elapsed_us / d) * r + ((elapsed_us % d) * r) / d

func _due(now: int) -> int:
	if _speed_max:
		return 1
	var target := target_ticks(now - _anchor_us, _rate, _speed_num, _speed_den)
	var due := target - _exec_since_anchor
	_debt = max(0, due - 1)
	if _overrun == "degrade" and _debt > _bound():
		# backpressure (Step 09 review B-1): past the bound the backlog of wall pacing is dropped and
		# reported, so the clock runs at the achievable rate and never repays a long overload in a burst
		# above the requested speed. No tick is dropped: ticks still run one after another.
		_rebase(now)
		_degraded += 1
		return 1 if not _committed else 0
	return due

## The debt bound in ticks: the one set with time.set, else 100 ms of ticks at the requested speed (at
## least 2) — so "fail" always has a bound and "degrade" never catches up more than 100 ms in a burst.
func _bound() -> int:
	if _debt_bound > 0:
		return _debt_bound
	return maxi(2, int(ceil(float(_rate * _speed_num) / float(_speed_den) * 0.1)))

func _advance_active() -> bool:
	return not _advance.is_empty()

func _rebase(now: int) -> void:
	if _debt > 0:
		_debt_rebased_total += _debt
	_debt = 0
	_anchor_us = now
	_seg_run_us = 0
	# a tick already committed for the next iteration still runs (its inputs are applied): it is the
	# new anchor's tick 0, so a re-base never drops or delays a committed tick (Step 08)
	_exec_since_anchor = -1 if _committed else 0

func _after_tick() -> void:
	if not _held_reasons.is_empty() and _hold_clock >= 0:
		var d: int = _adapter.clock() - _hold_clock
		if d > 0:
			_ticks_while_held += d       # must stay 0 (CLOCK §3); counted, never hidden
			_hold_clock = _adapter.clock()
	var now_clock: int = _adapter.clock()
	if not _tick_ran and _mode != "realtime" and now_clock != _last_clock and _held_reasons.is_empty():
		# the game's clock moved in an iteration that ran no tick (a node running while paused, a
		# timer firing on frames): hidden game time, counted and reported, never absorbed (review M-3)
		_hidden_ticks += absi(now_clock - _last_clock)
		_mismatches += 1
	_last_clock = now_clock
	if _tick_ran and not _seed_ts_at.is_empty() and _executed >= int(_seed_ts_at["tick"]):
		Engine.time_scale = float(_seed_ts_at["value"])
		_seed_ts_at = {}
	if _tick_ran and not _rec.is_empty():
		_record_tick()
	if _tick_ran:
		var after: int = _adapter.clock()
		if after != _clock_before + 1:
			_mismatches += 1
			if after > _clock_before + 1 and _mode != "realtime":
				_hidden_ticks += after - _clock_before - 1   # the tick moved the clock by more than one
		if not _trace.is_empty() and _executed % int(_trace["every"]) == 0:
			_obs_work_ticks += 1
			_trace["rows"].append({"seq": int(_trace["next_seq"]), "tick": str(_executed), "game_clock": str(after), "sha256": _adapter.state_hash(),
				"held_frames": _held_frames_total, "ticks_while_held": _ticks_while_held, "mismatches": _mismatches, "attach_count": _attach_count})
			_trace["next_seq"] = int(_trace["next_seq"]) + 1
			if (_trace["rows"] as Array).size() > TRACE_MAX_ROWS:
				var drop := TRACE_MAX_ROWS / 10      # amortised: a tenth at a time
				_trace["rows"] = (_trace["rows"] as Array).slice(drop)
		if not _advance.is_empty() and not _advance.has("finish") and _executed > int(_advance.get("start_tick", -1)):
			# only ticks after the request count: a tick that ran in this iteration before the request was
			# read is not the request's (Step 08 review H-1: at max, 12 of 25 advances ran one tick short)
			_advance["done"] = int(_advance["done"]) + 1
			if _until_met() or int(_advance["done"]) >= int(_advance["max"]):
				_finish_advance("until" if _until_met() else "ticks")
	elif not _advance.is_empty() and not _advance.has("finish") and not bool(_advance.get("paced", false)) and (_mode == "step" or _studio_paused) and _step_budget <= 0 and _held_reasons.is_empty():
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

## An advance ends at a tick boundary: the reason is recorded now, the answer is sent at the end of
## the iteration (_predecide) once no tick can be in flight. In engine-fixed-step the clock then
## stays paused at exactly the last tick of the request (Step 08: an advance is an exact amount of
## game time; time.resume lets it run free again).
func _finish_advance(reason: String) -> void:
	_advance["finish"] = reason
	if reason == "until":
		_advance["until_met_at_tick"] = _executed
	_step_budget = 0
	if _mode == "engine-fixed-step" and not _studio_paused:
		_studio_paused = true
		_pause_us = Time.get_ticks_usec()

func _complete_advance() -> void:
	var reason: String = _advance["finish"]
	var id: String = _advance["id"]
	if _studio_paused:
		_paused_at_tick = _executed
	var res := _clock_view()
	res["executed_in_request"] = str(_advance["done"])
	res["stopped_by"] = reason
	var req_us := Time.get_ticks_usec() - int(_advance.get("start_us", Time.get_ticks_usec()))
	res["request"] = {"ticks": str(_advance["done"]), "wall_ms": snappedf(float(req_us) / 1000.0, 0.01), "from_tick": str(_advance.get("start_tick", 0)),
		"effective_speed": snappedf(float(_advance["done"]) / (float(req_us) / 1000000.0) / _rate, 0.001) if req_us > 0 else 0.0}
	if _advance.has("until_met_at_tick"):
		res["until_met_at_tick"] = str(_advance["until_met_at_tick"])
	_advance = {}
	_step_budget = 0
	_apply_audio_policy()
	_ok(id, res)

func _pace() -> void:
	# engine-fixed-step runs as fast as the engine can: wait for the next due tick instead of spinning
	if _mode == "engine-fixed-step" and (not _studio_paused or bool(_advance.get("paced", false))) and not _speed_max and _adapter != null and _held_reasons.is_empty() and _capture.is_empty():
		var now := Time.get_ticks_usec()
		var next_due_us := _anchor_us + int(ceil(float(_exec_since_anchor + 1) * _speed_den * 1000000.0 / (_rate * _speed_num)))
		var wait := next_due_us - now
		if wait > 0:
			# sleep until the next due tick (up to 20 ms): at 1x every iteration then runs a tick, so the tree
			# is not paused between ticks and sound plays in wall time (Step 10 review H-2). Requests are read
			# once per iteration: a read waits at most one tick.
			OS.delay_usec(mini(wait, 20000))
	elif (_mode == "step" or _studio_paused) and _advance.is_empty() and _capture.is_empty():
		OS.delay_usec(2000)
	elif _mode != "realtime" and not _held_reasons.is_empty() and _env_frames_left == 0:
		OS.delay_usec(1000)

func _speed_text() -> String:
	if _speed_max:
		return "max"
	return str(_speed_num) if _speed_den == 1 else "%d/%d" % [_speed_num, _speed_den]

## Game seconds for the executed ticks as a reduced rational "num/den" (TIME_DOMAINS.md: game time is ticks).
func _game_seconds() -> String:
	var a := _executed
	var b := _rate
	while b != 0:
		var t := a % b
		a = b
		b = t
	var g := maxi(a, 1)
	return str(_executed / g) if _rate / g == 1 else "%d/%d" % [_executed / g, _rate / g]

func _clock_view() -> Dictionary:
	var now := Time.get_ticks_usec()
	var wall_s := float(_seg_run_us) / 1000000.0   # running time since the anchor: pauses, holds and idle do not count
	var eff := 0.0
	if wall_s > 0.0:
		eff = float(maxi(_exec_since_anchor, 0)) / wall_s / _rate
	var eff_session := 0.0
	if _wall_running_us > 0:
		eff_session = float(_ran) / (float(_wall_running_us) / 1000000.0) / _rate
	var eff_window := 0.0
	if _window.size() >= 2 and int(_window[-1][0]) - int(_window[0][0]) > 0:
		eff_window = float(int(_window[-1][1]) - int(_window[0][1])) / (float(int(_window[-1][0]) - int(_window[0][0])) / 1000000.0) / _rate
	var target := -1
	if _mode == "engine-fixed-step" and not _speed_max and not _studio_paused:
		target = target_ticks(now - _anchor_us, _rate, _speed_num, _speed_den)
	return {
		"mode": _mode, "speed": _speed_text(), "requested_speed": _speed_text(), "rate_hz": _rate,
		"paused": _studio_paused, "paused_at_tick": str(_paused_at_tick) if _studio_paused else null,
		"target_ticks_since_anchor": str(target) if target >= 0 else null, "executed_since_anchor": str(maxi(_exec_since_anchor, 0)),
		"effective_speed_session": snappedf(eff_session, 0.001), "effective_speed_window": snappedf(eff_window, 0.001),
		"simulated": {"ticks": str(_executed), "ran_here": str(_ran), "seconds": _game_seconds()},
		"wall": {"since_attach_ms": str((now - _attach_us) / 1000) if _attach_count > 0 else "0", "running_ms": str(_wall_running_us / 1000),
			"paused_ms": str(_wall_paused_us / 1000), "held_ms": str(_wall_held_us / 1000), "idle_ms": str(_wall_idle_us / 1000), "unix_ms": str(int(Time.get_unix_time_from_system() * 1000.0))},
		"guards": {"violations": _guard_violations, "last": _guard_last if not _guard_last.is_empty() else null, "time_scale": Engine.time_scale, "off": _guard_off() if _guard_off() != "" else null},
		"tick": str(_executed), "game_clock": str(_adapter.clock()) if _attached_scene else null, "changed_by_hand": _changed_by_hand,
		"held": {"reasons": _held_reasons, "frames": _held_frames_total, "ticks_while_held": _ticks_while_held},
		"debt_ticks": str(_debt), "debt_rebased_ticks_total": str(_debt_rebased_total), "effective_speed": snappedf(eff, 0.001),
		"clock_mismatches": _mismatches, "hidden_ticks": _hidden_ticks, "reattach_jumps": _reattach_jumps, "game_clock_at_attach": str(_game_clock0),
		"rebases": _rebases, "rebases_off_target": _rebase_wrong, "rebase_last": _rebase_last if not _rebase_last.is_empty() else null, "realtime_mismatches": _realtime_mismatches,
		"wall_guarded_inputs": _wall_guarded, "wall_guarded_last": _wall_guarded_last if not _wall_guarded_last.is_empty() else null, "impossible_inputs": _impossible, "impossible_last": _impossible_last if not _impossible_last.is_empty() else null, "replay_command_failures": _replay_command_failures, "uncommitted": _uncommitted, "late_inputs": _late_inputs,
		"overrun": {"policy": _overrun, "debt_bound_ticks": _bound(), "bound_set": _debt_bound > 0, "degraded": _degraded, "tripped_at_tick": str(_overrun_tripped) if _overrun_tripped >= 0 else null, "load_us": _load_us},
		"audio": {"policy": _audio_policy, "master_muted": _audio_muted, "bus_muted": AudioServer.is_bus_mute(0), "bus_volume_db": snappedf(AudioServer.get_bus_volume_db(0), 0.01),
			"game_volume_db": snappedf(_audio_game_db if _audio_muted else AudioServer.get_bus_volume_db(0), 0.01), "game_changes_while_silenced": _audio_game_changes, "audible_unpaced_ticks": _audible_unpaced},
		"presentation": _presentation_exact(),
		"render": {"draw_hz": _draw_hz, "frames_drawn": str(Engine.get_frames_drawn()), "frames_skipped": _frames_skipped, "iterations": str(_frames), "canvas_open": _canvas_open, "canvas_gated_ticks": str(_canvas_gated_ticks)}, "barriers": _barriers, "attached": _attached_scene != null, "attach_count": _attach_count,
		"attach_refused": _attach_refused, "scene": current_scene.scene_file_path if current_scene else "",
		"pending_inputs": _inputs.size(),
	}

# ------------------------------------------------------------------ inputs (CLOCK §3, §5)

var _applied_through := 0
var _hold_actions: Array = []
var _last_applied: Array = []         # the action inputs applied for the committed tick (undone if that tick does not run)        # actions that may end a game hold (the adapter's capabilities().hold_actions)

## A gesture the game itself says ends the current hold (a tap to continue: the adapter's gesture_ends_hold,
## Step 13 delta N1) is delivered inside the hold, where the game consumes it; every other gesture waits through
## the hold as an action does (review H3), so its edge lands on the tick that runs.
func _gesture_ends_hold(e: Dictionary) -> bool:
	if not String(e["kind"]) in ["mouse", "touch", "key"] or _adapter == null or not _adapter.has_method("gesture_ends_hold"):
		return false
	return bool(_adapter.gesture_ends_hold(e))

## Apply the inputs addressed to ticks up to `tick`. While the game holds, only environment inputs
## (and actions the adapter declares as hold-ending, capabilities().hold_actions) are applied — they
## are what can end a hold — and every other action waits for the frame that runs its tick, so its
## just-pressed edge lands on that tick (Step 07 review H-3); `_applied_through` then stays where it
## is, so inputs for the held tick are still accepted.
func _apply_inputs(tick: int, held := false) -> void:
	if not held:
		_applied_through = maxi(_applied_through, tick)
		_last_applied = []
		if _adapter.has_method("before_inputs"):
			_adapter.before_inputs(tick)     # Step 29: a game whose event handlers draw from the global generator has it pinned to the tick here
	var i := 0
	while i < _inputs.size() and int(_inputs[i]["tick"]) <= tick:
		if _env_frames_left > 0:
			return                       # a pending environment interval delays the rest of this tick's inputs
		var e: Dictionary = _inputs[i]
		# a gesture waits through a hold like an action does (Step 13 review H3: its edge was lost in a paused tree)
		if held and String(e["kind"]) in ["action", "key", "mouse", "touch"] and not (String(e["kind"]) == "action" and _hold_actions.has(String(e["action"]))) and not _gesture_ends_hold(e):
			i += 1
			continue
		_inputs.remove_at(i)
		match String(e["kind"]):
			"action":
				var ev := InputEventAction.new()
				ev.action = String(e["action"])
				ev.pressed = bool(e["pressed"])
				ev.strength = 1.0 if ev.pressed else 0.0
				Input.parse_input_event(ev)
				Input.flush_buffered_events()
				_track_down(e, ev.pressed)
				if not held:
					_last_applied.append(e)
					if int(e["tick"]) < tick:
						# realtime only (the game's own driver ran the tick first, e.g. right after it ended its
						# own hold): applied late, recorded with both ticks — never silently (CLOCK §11)
						_late_inputs += 1
						_event("input_late", {"action": String(e["action"]), "pressed": bool(e["pressed"]), "addressed_tick": int(e["tick"]), "applied_for_tick": tick})
			"key", "mouse", "touch":
				# gesture level (Step 13): a keyboard, mouse or touch event through the game's own input handling
				# (the input map turns a key into its action; a button takes the mouse; touch emulates the mouse);
				# delivered with the pause lifted, so a GUI control takes it as in a running game (review H3)
				if _mode != "realtime" and String(e["kind"]) in ["mouse", "touch"] and not bool(e.get("moved", false)) and _adapter.has_method("wall_guarded_input"):
					# a gesture the game itself decides by wall time (Corn: its synthetic-mouse guard, its reset confirmation's
					# arming: TIME_DOMAINS wall-guard) has an outcome that depends on the speed. It is delivered as it would be,
					# and counted and reported, never silent (Step 28 part 2): such a run is not speed-independent evidence
					var why := String(_adapter.wall_guarded_input(e))
					if why != "" and not _wall_guarded_seqs.has(int(e.get("seq", 0))):
						_wall_guarded_seqs[int(e.get("seq", 0))] = true
						_wall_guarded += 1
						_wall_guarded_last = {"tick": str(tick), "kind": String(e["kind"]), "why": why}
						_event("input_wall_guarded", _wall_guarded_last)
				if String(e["kind"]) != "key" and not bool(e.get("moved", false)):
					var was_down := _down.any(func(d: Dictionary) -> bool: return _down_id(d) == _down_id(e))
					var id := _down_id(e)
					var excused := false
					if was_down and bool(e["pressed"]) and held and _inputs.any(func(o: Dictionary) -> bool: return not bool(o.get("pressed", true)) and not bool(o.get("moved", false)) and _down_id(o) == id):
						_overtaken[id] = int(_overtaken.get(id, 0)) + 1      # its lift waits behind the hold that this press ends
						excused = true
					elif not was_down and not bool(e["pressed"]) and int(_overtaken.get(id, 0)) > 0:
						_overtaken[id] = int(_overtaken[id]) - 1
						excused = true
					if was_down == bool(e["pressed"]) and (was_down or _down_known) and not excused and not _impossible_seqs.has(int(e.get("seq", 0))):
						_impossible_seqs[int(e.get("seq", 0))] = true
						_impossible += 1
						_impossible_last = {"tick": str(tick), "kind": String(e["kind"]), "why": "%s was %s" % ["finger %d" % int(e.get("index", 0)) if String(e["kind"]) == "touch" else "mouse button %d" % int(e.get("button", MOUSE_BUTTON_LEFT)), "pressed again without having been lifted" if was_down else "lifted without having been pressed"]}
						_event("input_impossible", _impossible_last)
				var press := String(e["kind"]) != "key" and bool(e["pressed"]) and not bool(e.get("moved", false))
				var under := control_under(root, Vector2(float(e["x"]), float(e["y"]))) if press else null      # before the press: what it does may put another there
				_gesture_deliver(_gesture_event(e, bool(e["pressed"])))
				_track_down(e, bool(e["pressed"]), (under.get_instance_id() if under != null else 0) if press else -1)
				if not held:
					_last_applied.append(e)
			"fixture":
				# a labelled privileged edit at its tick (fixture replays only; refused at scheduling otherwise); its own
				# arguments are the ones control.seed got — `at` is the tick it named (Step 13 review M2)
				var fa := {"value": e.get("value", null)}
				if e.get("at", null) != null:
					fa["tick"] = e["at"]
				_seed_apply(String(e["rule"]), bool(e.get("on", true)), fa)
			"focus":
				root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN if bool(e["value"]) else NOTIFICATION_APPLICATION_FOCUS_OUT)
				_env_frames_left = int(e.get("frames", 0))
			"game":
				# a recorded game command (Step 28 gameplay QA D4) at its tick, before the tick's other inputs, through the
				# adapter as game.command ran it. Its outcome is compared with the recording's (round-2 D11): taken then and
				# refused now, or the other way, is a divergence, counted and reported; refused both times is the recording.
				# A recording made before `done` was kept took every command it recorded (a refusal was not told apart)
				var gc: Variant = _adapter.command(String(e.get("name", "")), e.get("args", {}) as Dictionary)
				var want: bool = bool(e.get("done", true))
				var got: bool = not (gc is Dictionary and ((gc as Dictionary).has("error") or (gc as Dictionary).get("done", true) == false))
				if (gc is Dictionary and (gc as Dictionary).has("error")) or got != want:
					_replay_command_failures += 1
					_event("replay_command_failed", {"tick": tick, "name": String(e.get("name", "")), "recorded_done": want, "answer": gc})
				if not held:
					_last_applied.append(e)
		if not _rec.is_empty() and String(_rec["stopped"]) == "":
			# the recording is the input schedule (Step 13 review H1): every input once, at its tick, in queue order
			# (sorted by tick and seq when read). Held or not; one taken back by an un-commit and applied again is
			# the same input (the scheduler re-creates the take-back when the schedule is played). An input that was
			# pending when the recording began is the start checkpoint's, not the recording's (review B1).
			var sq := int(e.get("seq", 0))
			if not ((_rec["skip_seqs"] as Dictionary).has(sq) or (sq > 0 and (_rec["seen_seqs"] as Dictionary).has(sq))):
				if sq > 0:
					(_rec["seen_seqs"] as Dictionary)[sq] = true
				var r := e.duplicate()
				r["applied_tick"] = tick
				(_rec["inputs"] as Array).append(r)

## One recorded tick: the canonical hash (first 16 hex) and a short hash of each top-level field of the
## canonical projection, so a divergence names the field it began in (Step 13).
var _row_keys: Array = []             # the canonical projection's keys in order, and each as the head of its field in the JSON text
var _row_heads: Array = []

func _record_tick() -> void:
	if String(_rec["stopped"]) != "":
		return
	if (_rec["ticks"] as Array).size() >= REC_MAX_TICKS:
		_rec["stopped"] = "limit"            # bounded: the recording ends here and says so — inputs too (review L5)
		_rec["end_tick"] = _executed
		return
	# the game's events, drained every tick from the seq the recording began at (review M4: read once at the
	# end, a 256-event ring had dropped two thirds of a long run)
	var w := _event_window()
	var evs: Array = _adapter.events_since(int(_rec["event_seq"])) if int(w.get("last", -1)) != int(_rec["event_seq"]) and _adapter.has_method("events_since") else []
	var oldest := int(w.get("oldest", int(_rec["event_seq"]) + 1))
	if oldest > int(_rec["event_seq"]) + 1:
		_rec["events_lost"] = int(_rec["events_lost"]) + oldest - int(_rec["event_seq"]) - 1
	var clock_now: int = _adapter.clock() if not evs.is_empty() else 0
	for ev in evs:
		if (_rec["events"] as Array).size() < REC_MAX_EVENTS:
			# `at` is Studio's tick; `tick` is the game's own clock, which a load or a reset inside the recording moves (Step 28 QA round 5).
			# What happens between two ticks (a command, a finger on the HUD, a sound played late) the game stamps with the one before: said, as `early`
			var row := {"seq": int(ev.get("seq", 0)), "tick": ev.get("tick"), "at": _executed, "kind": ev.get("kind"), "data": ev.get("data", null)}
			if int(ev.get("tick", clock_now)) == clock_now - 1:
				row["early"] = true
			(_rec["events"] as Array).append(row)
		else:
			_rec["events_lost"] = int(_rec["events_lost"]) + 1
		_rec["event_seq"] = int(ev.get("seq", int(_rec["event_seq"])))
	if not evs.is_empty() or oldest > int(_rec["event_seq"]) + 1:
		_rec["event_seq"] = maxi(int(_rec["event_seq"]), int(w.get("last", int(_rec["event_seq"]))))
	if (_executed - int(_rec["start_tick"])) % int(_rec["every"]) != 0:
		return
	var all: Dictionary = _adapter.project("all")
	var subs := {}
	var whole := ""
	if bool(_rec.get("rest", true)):
		for k in all.keys():
			subs[k] = JSON.stringify(all[k], "", true, true).sha256_text().substr(0, 8)
		whole = JSON.stringify(all, "", true)
	else:
		# the lab's recordings compare the hash and name the fields that differ, against each other only: one serialisation gives
		# both (Step 29). Put together from its fields in key order it is the text state.hash hashes (T-REC-ONE-TEXT)
		if _row_keys.size() != all.size() or not all.has_all(_row_keys):
			_row_keys = all.keys()
			_row_keys.sort()
			_row_heads = _row_keys.map(func(k: Variant) -> String: return JSON.stringify(String(k)) + ":")
		var parts := PackedStringArray()
		for i in _row_keys.size():
			var piece := JSON.stringify(all[_row_keys[i]], "", true)
			subs[_row_keys[i]] = piece.hash()      # names the field; the row's hash decides
			parts.append(_row_heads[i] + piece)
		whole = "{" + ",".join(parts) + "}"
	var row := {"tick": _executed, "hash": whole.sha256_text().substr(0, 16), "fields": subs}
	if not (_rec["tolerance_paths"] as Array).is_empty():
		# the values a tolerance profile compares (only the declared paths: values, not just hashes), and each
		# field's hash with its declared paths taken out — what must still be equal (Step 13 review M1)
		var vals := {}
		var groups := {}
		var with_rest: bool = _rec.get("rest", true)
		for row_path in _rec["path_parts"]:
			# a path inside the canonical projection is read from the one just taken: asking the adapter again builds all of it
			# again, once per path per tick (Step 29: 25 paths were 3 ms of a tick); only a path outside it is asked for. The
			# paths are taken apart once, when the recording begins (37 of them were 60 us of every tick)
			var path: String = row_path[0]
			var parts: PackedStringArray = row_path[1]
			var cur: Variant = all
			var there := true
			for part in parts:
				if cur is Dictionary and (cur as Dictionary).has(part):
					cur = cur[part]
				else:
					there = false
					break
			if not there:
				cur = _adapter.project(path).get("value", null)
			# the value as it is in this tick: an adapter that hands out one of the game's own dictionaries had every row show how that one ended (Popcorn's
			# outcomes; a matrix's save and resume, read halfway, was "not equal" for it, and every other cell compared the end with the end)
			vals[path] = (cur as Dictionary).duplicate(true) if cur is Dictionary else (cur as Array).duplicate(true) if cur is Array else cur
			if with_rest and parts.size() > 1:
				var top := parts[0]
				if not groups.has(top):
					groups[top] = []
				(groups[top] as Array).append(path.substr(top.length() + 1))
		var rest := {}
		for top in groups:
			var c: Variant = all.get(top, null)
			if c is Dictionary:
				# a copy as deep as the deepest path taken out of it (Step 29: ten deep copies were a third of a recorded tick)
				c = (c as Dictionary).duplicate((groups[top] as Array).any(func(x: String) -> bool: return x.contains(".")))
				for sub in groups[top]:
					_erase_path(c, String(sub))
			rest[top] = JSON.stringify(c, "", true, true).sha256_text().substr(0, 8)
		row["values"] = vals
		if with_rest:
			row["rest"] = rest
	(_rec["ticks"] as Array).append(row)
	_obs_work_ticks += 1

func _erase_path(d: Dictionary, path: String) -> void:
	var parts := path.split(".")
	var cur: Variant = d
	for k in parts.size() - 1:
		if not (cur is Dictionary) or not (cur as Dictionary).has(parts[k]):
			return
		cur = cur[parts[k]]
	if cur is Dictionary:
		(cur as Dictionary).erase(parts[-1])

## Deliver a gesture through the game's GUI and input map. A Control in a paused tree drops GUI input,
## and between ticks Studio keeps the tree paused (an iteration that ran no tick, e.g. the one that ends a
## hold): the pause is lifted for the delivery only, so a click reaches the button as it would in a
## running game (Step 13 review H3: the click at the first tick of level 2 was lost). No node processes
## during a flush; the button's handlers run, as they would.
func _gesture_deliver(ev: InputEvent) -> void:
	var was := paused
	paused = false
	_parse(ev)
	Input.flush_buffered_events()
	paused = was

## An event as it is. On a native touch device the engine would make a touch of every mouse (that is how it comes to report a touchscreen):
## a mouse Studio sends stays one.
func _parse(ev: InputEvent) -> void:
	if not (_touch_screen and ev is InputEventMouse):
		Input.parse_input_event(ev)
		return
	Input.flush_buffered_events()
	Input.emulate_touch_from_mouse = false
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	Input.emulate_touch_from_mouse = true

## The pointer or the finger moving while it is down: from where it was, by dx and dy, to x and y.
func _move_event(e: Dictionary, back := false) -> InputEvent:
	var by := root.get_final_transform().basis_xform(Vector2(float(e["dx"]), float(e["dy"])))
	var to := root.get_final_transform() * Vector2(float(e["x"]), float(e["y"]))
	if String(e["kind"]) == "mouse":
		var m := InputEventMouseMotion.new()
		m.position = to - by if back else to
		m.global_position = m.position
		m.relative = -by if back else by
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		return m
	var t := InputEventScreenDrag.new()
	t.index = int(e.get("index", 0))
	t.position = to - by if back else to
	t.relative = -by if back else by
	return t

## A gesture event from a recorded entry (pressed or its inverse).
func _gesture_event(e: Dictionary, pressed: bool) -> InputEvent:
	if bool(e.get("moved", false)):
		return _move_event(e)
	match String(e["kind"]):
		"key":
			var k := InputEventKey.new()
			k.physical_keycode = int(e["keycode"])
			k.keycode = int(e["keycode"])
			k.pressed = pressed
			return k
		"mouse":
			var m := InputEventMouseButton.new()
			m.button_index = int(e.get("button", MOUSE_BUTTON_LEFT))
			# positions are the game's viewport (canvas) coordinates, the ones entity answers give; the event
			# is in window coordinates, so the stretch transform is applied (a 640x360 game in a 960x540 window)
			m.position = root.get_final_transform() * Vector2(float(e["x"]), float(e["y"]))
			m.global_position = m.position
			m.pressed = pressed
			m.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
			return m
		_:
			var t := InputEventScreenTouch.new()
			t.index = int(e.get("index", 0))
			t.position = root.get_final_transform() * Vector2(float(e["x"]), float(e["y"]))
			t.pressed = pressed
			return t

## Insert in (tick, seq) order by binary search: a batch of 10,000 inputs used to cost O(n² log n) and
## block the runner for minutes (Step 09 review H-3).
func _schedule(e: Dictionary) -> void:
	_input_seq += 1
	e["seq"] = _input_seq
	var t := int(e["tick"])
	var lo := 0
	var hi := _inputs.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if int(_inputs[mid]["tick"]) <= t:   # seq only grows, so equal ticks go after the ones already queued
			lo = mid + 1
		else:
			hi = mid
	_inputs.insert(lo, e)

# ------------------------------------------------------------------ capture (frames read inside the engine after frame_post_draw)

func _first_capture() -> bool:
	var first := _executed != _last_captured_tick
	_last_captured_tick = _executed
	return first

func _on_post_draw() -> void:
	var frame := Engine.get_frames_drawn()
	if _executed != _src_tick:
		_src_tick = _executed
		_src_frame = frame
	if _capture.is_empty():
		return
	# every drawn frame while a capture runs is one entry: a frame the capture did not read is a gap the
	# gateway finds in the frame ids; a frame it could not read is recorded as failed, never substituted
	var k := int(_capture["seen"])
	_capture["seen"] = k + 1
	if _test_hooks and (_capture["skip"] as Array).has(k):
		return                           # test hook: a capture that misses a drawn frame (Step 14 gap detection)
	var img: Image = null if (_test_hooks and (_capture["fail"] as Array).has(k)) else root.get_texture().get_image()
	var entry := {"frame": str(frame), "source_frame": str(_src_frame), "tick": str(_executed), "game_clock": str(_adapter.clock()) if _attached_scene else null}
	entry.merge(_frame_meta())
	if _capture.get("with_state", false) and _attached_scene and _adapter != null:
		# paired state (Step 14): the canonical hash and the last event of the tick the frame shows
		entry["state_hash"] = _adapter.state_hash()
		entry["last_event_seq"] = int(_event_window().get("last", -1))
	if img != null and not img.is_empty() and not (_capture["redact"] as Array).is_empty():
		img.convert(Image.FORMAT_RGBA8)
		for b in _capture["redact"]:
			if b is Dictionary:
				img.fill_rect(Rect2i(int(b.get("x", 0)), int(b.get("y", 0)), int(b.get("w", 0)), int(b.get("h", 0))), Color(0, 0, 0, 1))
		entry["redacted"] = (_capture["redact"] as Array).size()
	if img == null or img.is_empty():
		entry["failed"] = true
		entry["reason"] = "the viewport texture gave no image"
	elif _web:
		# wasm cannot write host files: the PNG travels as base64 and the gateway writes and hashes it
		var png := img.save_png_to_buffer()
		_capture["bytes"] = int(_capture["bytes"]) + png.size()
		var hc := HashingContext.new()
		hc.start(HashingContext.HASH_SHA256)
		hc.update(png)
		entry.merge({"png_base64": Marshalls.raw_to_base64(png), "sha256": hc.finish().hex_encode(), "first_capture_of_tick": _first_capture(), "width": img.get_width(), "height": img.get_height()})
	else:
		var path := "%s/frame-%06d.png" % [_capture["dir"], int(_capture["got"].size())]
		if img.save_png(path) != OK:
			entry["failed"] = true
			entry["reason"] = "save_png failed"
		else:
			entry.merge({"path": path, "sha256": FileAccess.get_sha256(path), "first_capture_of_tick": _first_capture(), "width": img.get_width(), "height": img.get_height()})
			var fa := FileAccess.open(path, FileAccess.READ)
			if fa != null:
				_capture["bytes"] = int(_capture["bytes"]) + fa.get_length()
				fa.close()
	(_capture["got"] as Array).append(entry)
	_capture["bytes"] = int(_capture["bytes"]) + JSON.stringify(entry).length()   # the manifest's line for this frame counts too
	# a hard bound (Step 14 review M4): the set stops at the evidence budget left, and says so; on the Web the
	# pictures travel inside the answer, which stops at 48 MiB of PNG
	var stopped := ""
	if int(_capture["max_bytes"]) > 0 and int(_capture["bytes"]) >= int(_capture["max_bytes"]):
		stopped = "the evidence budget (%d bytes) was reached after %d frames" % [int(_capture["max_bytes"]), _capture["got"].size()]
	elif _web and int(_capture["bytes"]) >= 48 * 1024 * 1024:
		stopped = "48 MiB of pictures in one Web answer after %d frames" % _capture["got"].size()
	if _capture["got"].size() >= int(_capture["count"]) or stopped != "":
		var id: String = _capture["id"]
		var got: Array = _capture["got"]
		var dir: String = _capture["dir"]
		var force_file := bool(_capture.get("answer_file", false))   # test hooks: the file path, without a set that large (delta L5)
		_capture = {}
		var answer := {"frames": got, "presentation": _presentation_exact()}
		if stopped != "":
			answer["stopped"] = stopped
		# an answer larger than one wire line goes to a file beside the frames (Step 14 review L5); Web answers are not line-bound
		if not _web and (force_file or JSON.stringify(answer).to_utf8_buffer().size() > ANSWER_MAX_BYTES - 65536):
			var f := FileAccess.open(dir + "/frames.runner.json", FileAccess.WRITE)
			if f != null:
				f.store_string(JSON.stringify(got))
				f.close()
				answer["frames"] = []
				answer["frames_file"] = dir + "/frames.runner.json"
		_ok(id, answer)

## What a frame is a picture of (Step 14): the transforms from the world and from the UI to the image's
## pixels, the sizes, the device pixel ratio, the window's state, and the textured sprites and animations
## on screen with the UI that covers them. Read at post-draw, so it describes the drawn frame.
func _frame_meta() -> Dictionary:
	var ct := root.get_canvas_transform()
	var ft := root.get_final_transform()
	var dpr := DisplayServer.screen_get_scale()
	if _web:
		var d: Variant = JavaScriptBridge.eval("window.devicePixelRatio", true)
		dpr = float(d) if d != null else dpr
	var mode := DisplayServer.window_get_mode()
	return {"world_to_image": _xf(ft * ct), "ui_to_image": _xf(ft), "canvas_transform": _xf(ct), "stretch_transform": _xf(ft),
		"viewport_size": [root.size.x, root.size.y], "content_size": [root.content_scale_size.x, root.content_scale_size.y],
		"window_size": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y], "dpr": dpr,
		"window": {"minimized": mode == DisplayServer.WINDOW_MODE_MINIMIZED, "mode": mode, "focused": DisplayServer.window_is_focused()},
		"visuals": _visuals(ft)}

# ------------------------------------------------------------------ asset preview (Step 15)
var _preview_layer: CanvasLayer = null

## Draw a region of a PNG (Studio's store, an absolute host path) above the game at a scale, loaded at
## runtime (ImageTexture, mipmaps as asked): the real-scale preview of an atlas sprite. Never touches the
## game's nodes; the layer is Studio's (internal to root) and cleared by preview.clear.
func _preview_sprite(id: String, args: Dictionary) -> void:
	if _web:
		_err(id, "E_UNSUPPORTED", "asset previews load a host file: native rendered sessions only")
		return
	var file := String(args.get("file", ""))
	if file == "" or not file.is_absolute_path() or not FileAccess.file_exists(file):
		_err(id, "E_PATH", "no PNG at %s" % file)
		return
	var img := Image.load_from_file(file)
	if img == null or img.is_empty():
		_err(id, "E_SCHEMA", "not a readable image")
		return
	var mip := bool(args.get("mipmaps", true))
	if mip:
		img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	if _preview_layer == null or not is_instance_valid(_preview_layer):
		_preview_layer = CanvasLayer.new()
		_preview_layer.name = "StudioPreview"
		_preview_layer.layer = 120
		root.add_child(_preview_layer, false, Node.INTERNAL_MODE_BACK)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.centered = false
	var r: Array = args.get("region", [0, 0, img.get_width(), img.get_height()])
	sp.region_enabled = true
	sp.region_rect = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	var sc := float(args.get("scale", 1.0))
	sp.scale = Vector2(sc, sc)
	var at: Array = args.get("position", [0, 0])
	sp.position = Vector2(float(at[0]), float(at[1]))
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if mip else (CanvasItem.TEXTURE_FILTER_NEAREST if String(args.get("filter", "linear")) == "nearest" else CanvasItem.TEXTURE_FILTER_LINEAR)
	_preview_layer.add_child(sp)
	var ft := root.get_final_transform()
	var img_rect := ft * Rect2(sp.position, Vector2(float(r[2]), float(r[3])) * sc)
	_ok(id, {"drawn_rect": [img_rect.position.x, img_rect.position.y, img_rect.size.x, img_rect.size.y], "stretch": _xf(ft), "scale": sc, "mipmaps": mip})

# ------------------------------------------------------------------ animation preview (Step 16)
var _preview_anims: Array = []   # [{id, sprite, tool, backdrop, frames, start, loop, at, scale, mirror, rule, hold}]
var _preview_seq := 0

## Play a clip above the game, driven by game ticks (not wall time): the frame shown at tick t is the clip's
## phase at t (durations in ticks); its cell is placed so its anchor lands on `at` (mirrored about the anchor,
## or by the rule asked — `cell` is the defect class behind Quadrillion Corn H-001, for negative fixtures);
## a tool is drawn with its grip on the frame's grip point. Updated in the iteration a tick runs.
func _preview_animation(id: String, args: Dictionary) -> void:
	if _web:
		_err(id, "E_UNSUPPORTED", "animation previews load a host file: native rendered sessions only")
		return
	var file := String(args.get("file", ""))
	if file == "" or not file.is_absolute_path() or not FileAccess.file_exists(file):
		_err(id, "E_PATH", "no PNG at %s" % file)
		return
	var img := Image.load_from_file(file)
	if img == null or img.is_empty():
		_err(id, "E_SCHEMA", "not a readable image")
		return
	img.generate_mipmaps()
	var frames: Array = args.get("frames", []) if args.get("frames", []) is Array else []
	if frames.is_empty():
		_err(id, "E_SCHEMA", "a clip needs frames")
		return
	if _preview_layer == null or not is_instance_valid(_preview_layer):
		_preview_layer = CanvasLayer.new()
		_preview_layer.name = "StudioPreview"
		_preview_layer.layer = 120
		root.add_child(_preview_layer, false, Node.INTERNAL_MODE_BACK)
	var bd: Dictionary = args.get("backdrop", {}) if args.get("backdrop", {}) is Dictionary else {}
	var cr: ColorRect = null
	if not bd.is_empty():
		# a flat backdrop under the clip: what differs from it in the picture is the clip (the game keeps running behind)
		var br: Array = bd.get("rect", [0, 0, 0, 0])
		var bc: Array = bd.get("color", [0, 255, 0])
		cr = ColorRect.new()
		cr.position = Vector2(float(br[0]), float(br[1]))
		cr.size = Vector2(float(br[2]), float(br[3]))
		cr.color = Color8(int(bc[0]), int(bc[1]), int(bc[2]))
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_preview_layer.add_child(cr)
	var sp := Sprite2D.new()
	sp.texture = ImageTexture.create_from_image(img)
	sp.centered = false
	sp.region_enabled = true
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_preview_layer.add_child(sp)
	var tool_sp: Sprite2D = null
	var tool: Dictionary = args.get("tool", {}) if args.get("tool", {}) is Dictionary else {}
	if not tool.is_empty():
		var timg := Image.load_from_file(String(tool.get("file", "")))
		if timg == null or timg.is_empty():
			_err(id, "E_SCHEMA", "the tool image is not readable")
			return
		timg.generate_mipmaps()
		tool_sp = Sprite2D.new()
		tool_sp.texture = ImageTexture.create_from_image(timg)
		tool_sp.centered = false
		tool_sp.region_enabled = true
		tool_sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_preview_layer.add_child(tool_sp)
	_preview_seq += 1
	var a := {"id": _preview_seq, "sprite": sp, "tool": tool_sp, "backdrop": cr, "tool_args": tool, "frames": frames, "start": int(args.get("start_tick", _executed)), "loop": bool(args.get("loop", true)),
		"at": args.get("at", [320, 180]), "scale": float(args.get("scale", 1.0)), "mirror": bool(args.get("mirror", false)), "rule": String(args.get("rule", "anchor")),
		"hold": int(args.get("hold", -1))}   # hold: one frame drawn still (the reference renders a capture compares with)
	_preview_anims.append(a)
	_place_animation(a)
	_ok(id, {"id": a["id"], "start_tick": str(a["start"]), "frames": frames.size(), "stretch": _xf(root.get_final_transform())})

## What the engine drew for a clip at this tick (the state trace beside the pixels).
func _anim_state(a: Dictionary) -> Dictionary:
	var sp: Sprite2D = a["sprite"]
	var drawn := -1
	for i in (a["frames"] as Array).size():
		var fr: Array = (a["frames"][i] as Dictionary)["region"]
		if sp.region_rect == Rect2(float(fr[0]), float(fr[1]), float(fr[2]), float(fr[3])):
			drawn = i
			break
	var d := {"id": a["id"], "drawn_frame": drawn, "position": [sp.position.x, sp.position.y], "flip": sp.flip_h, "scale": sp.scale.x,
		"region": [sp.region_rect.position.x, sp.region_rect.position.y, sp.region_rect.size.x, sp.region_rect.size.y]}
	var t: Variant = a["tool"]
	if t != null and is_instance_valid(t):
		d["tool"] = {"position": [(t as Sprite2D).position.x, (t as Sprite2D).position.y], "flip": (t as Sprite2D).flip_h}
	return d

func _anim_phase(a: Dictionary) -> int:
	if int(a.get("hold", -1)) >= 0:
		return clampi(int(a["hold"]), 0, (a["frames"] as Array).size() - 1)
	var durs: Array = (a["frames"] as Array).map(func(f: Variant) -> int: return maxi(1, int((f as Dictionary).get("duration", 1))))
	var total := 0
	for d in durs:
		total += int(d)
	var t := _executed - int(a["start"])
	if t < 0:
		return 0
	if bool(a["loop"]):
		t = t % total
	elif t >= total:
		return durs.size() - 1
	for i in durs.size():
		if t < int(durs[i]):
			return i
		t -= int(durs[i])
	return durs.size() - 1

func _place_animation(a: Dictionary) -> void:
	var f: Dictionary = a["frames"][_anim_phase(a)]
	var r: Array = f["region"]
	var anchor: Array = f.get("anchor", [0, 0])
	var sc := float(a["scale"])
	var at: Array = a["at"]
	var sp: Sprite2D = a["sprite"]
	sp.region_rect = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	sp.scale = Vector2(sc, sc)
	var x := float(at[0]) - float(anchor[0]) * sc
	if bool(a["mirror"]):
		sp.flip_h = true
		if String(a["rule"]) == "anchor":
			x = float(at[0]) + (float(anchor[0]) - float(r[2])) * sc   # the anchor stays where it is
	else:
		sp.flip_h = false
	sp.position = Vector2(x, float(at[1]) - float(anchor[1]) * sc)
	var tool_sp: Sprite2D = a["tool"]
	if tool_sp != null and f.has("grip"):
		var t: Dictionary = a["tool_args"]
		var tr: Array = t.get("region", [0, 0, 0, 0])
		var tg: Array = t.get("grip", [0, 0])
		var grip: Array = f["grip"]
		tool_sp.region_rect = Rect2(float(tr[0]), float(tr[1]), float(tr[2]), float(tr[3]))
		tool_sp.scale = Vector2(sc, sc)
		# the hand in the world: where the frame's grip point is drawn (mirrored about the drawn cell)
		var gx := sp.position.x + (float(r[2]) - float(grip[0]) if sp.flip_h else float(grip[0])) * sc
		var gy := sp.position.y + float(grip[1]) * sc
		tool_sp.flip_h = sp.flip_h
		var tgx := (float(tr[2]) - float(tg[0]) if tool_sp.flip_h else float(tg[0])) * sc
		tool_sp.position = Vector2(gx - tgx, gy - float(tg[1]) * sc)

func _int_list(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for x in v:
			out.append(int(x))
	return out

# ------------------------------------------------------------------ audio recording (Step 14)
const AUDIO_MAX_SECONDS := 600.0
var _audio_rec: AudioEffectRecord = null
var _capture_fault: Dictionary = {}       # test hooks: drawn frames the next capture misses or fails to read
var _audio_rec_info: Dictionary = {}

## Performance recording (Step 21, QA_GATES.md §6): every frame's wall duration (the time since the previous
## frame began, so the frame rate is 1e6 / that), and every `every` frames the engine's counters — process and
## physics time, nodes and objects, draw calls, objects and primitives drawn, texture and video memory, static
## memory. Bounded by max_frames; frames past the bound are counted, not kept. Wall time: a measurement, never a rule.
const PERF_MAX_FRAMES := 40000
var _perf: Dictionary = {}

func _perf_start(id: String, args: Dictionary) -> void:
	if not _perf.is_empty():
		_err(id, "E_SESSION", "a performance recording is already running")
		return
	var max_frames := clampi(int(args.get("max_frames", PERF_MAX_FRAMES)), 1, PERF_MAX_FRAMES)
	var every := clampi(int(args.get("every", 30)), 1, 3600)
	_perf = {"max": max_frames, "every": every, "last_us": Time.get_ticks_usec(), "start_us": Time.get_ticks_usec(), "start_tick": _executed,
		"start_frames": _frames, "frame_us": [], "ticks": [], "counters": [], "beyond": 0, "n": 0}   # Arrays: a packed array in a Dictionary is copied on every cast
	_ok(id, {"start_tick": str(_executed), "max_frames": max_frames, "every": every, "rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"display_server": DisplayServer.get_name()})

func _perf_sample() -> void:
	var now := Time.get_ticks_usec()
	var n := int(_perf["n"]) + 1
	_perf["n"] = n
	if (_perf["frame_us"] as Array).size() >= int(_perf["max"]):
		_perf["beyond"] = int(_perf["beyond"]) + 1
	else:
		(_perf["frame_us"] as Array).append(now - int(_perf["last_us"]))
		(_perf["ticks"] as Array).append(_executed)
		if n % int(_perf["every"]) == 0:
			(_perf["counters"] as Array).append([n, _executed, int(Performance.get_monitor(Performance.TIME_PROCESS) * 1e6), int(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1e6),
				int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
				int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)), int(Performance.get_monitor(Performance.MEMORY_STATIC))])
	_perf["last_us"] = now

func _perf_stop(id: String) -> void:
	if _perf.is_empty():
		_err(id, "E_SESSION", "no performance recording is running")
		return
	var p := _perf
	_perf = {}
	var fu: Array = p["frame_us"]
	var tk: Array = p["ticks"]
	_ok(id, {"start_tick": str(p["start_tick"]), "end_tick": str(_executed), "frames": int(p["n"]), "frames_beyond_bound": int(p["beyond"]),
		"wall_us": Time.get_ticks_usec() - int(p["start_us"]), "frame_us": fu, "ticks": tk, "every": int(p["every"]),
		"counters_columns": ["frame", "tick", "process_us", "physics_us", "nodes", "objects", "draw_calls", "drawn_objects", "primitives", "texture_bytes", "video_bytes", "static_bytes"],
		"counters": p["counters"], "rendering_driver": RenderingServer.get_current_rendering_driver_name(), "display_server": DisplayServer.get_name()}, true)

## Records the game's mix on the master bus (an AudioEffectRecord added last in its chain, so before the
## master fader: Studio's silence, which is the fader, does not silence the recording). Wall-time audio.
func _audio_start(id: String, args: Dictionary) -> void:
	if _web:
		_err(id, "E_UNSUPPORTED", "audio recording is native only: on the Web, Godot plays sounds as browser samples that bypass the bus effects a recording needs")
		return
	if _audio_rec != null:
		_err(id, "E_SESSION", "an audio recording is already running")
		return
	_audio_rec = AudioEffectRecord.new()
	_audio_rec.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, _audio_rec)
	_audio_rec.set_recording_active(true)
	_audio_rec_info = {"start_tick": _executed, "start_msec": Time.get_ticks_msec(), "max_seconds": clampf(float(args.get("max_seconds", AUDIO_MAX_SECONDS)), 0.1, AUDIO_MAX_SECONDS)}
	_ok(id, {"start_tick": str(_executed), "driver": AudioServer.get_driver_name() if AudioServer.has_method("get_driver_name") else null, "mix_rate": AudioServer.get_mix_rate()})

func _audio_stop(id: String, args: Dictionary) -> void:
	if _audio_rec == null:
		_err(id, "E_SESSION", "no audio recording is running")
		return
	var path := String(args.get("path", ""))
	if path == "" or not path.is_absolute_path():
		_err(id, "E_SCHEMA", "capture.audio.stop needs an absolute path")
		return
	_audio_rec.set_recording_active(false)
	var wav := _audio_rec.get_recording()
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _audio_rec:
			AudioServer.remove_bus_effect(0, i)
			break
	var info := _audio_rec_info
	_audio_rec = null
	_audio_rec_info = {}
	var wall := float(Time.get_ticks_msec() - int(info["start_msec"])) / 1000.0
	if wav == null:
		_err(id, "E_RUNTIME", "the recording is empty (no audio was mixed)")
		return
	var err := wav.save_to_wav(path)
	if err != OK:
		_err(id, "E_RUNTIME", "save_to_wav failed: %d" % err)
		return
	var frames := wav.data.size() / (4 if wav.stereo else 2)
	_ok(id, {"path": path, "sha256": FileAccess.get_sha256(path), "mix_rate": wav.mix_rate, "stereo": wav.stereo, "audio_frames": frames,
		"seconds": float(frames) / float(wav.mix_rate), "wall_seconds": wall, "start_tick": str(info["start_tick"]), "end_tick": str(_executed),
		"master_db": AudioServer.get_bus_volume_db(0), "studio_silenced": AudioServer.get_bus_volume_db(0) <= STUDIO_SILENT_DB + 0.5,
		"truncated": wall > float(info["max_seconds"])})

func _xf(t: Transform2D) -> Array:
	return [t.x.x, t.x.y, t.y.x, t.y.y, t.origin.x, t.origin.y]

const VISUALS_MAX := 64
const VISUALS_WALK_MAX := 2048     # nodes walked per frame; a larger tree is reported as walked in part (Step 14 delta L9)
## The textured sprites, animated sprites and playing animations of the scene with their image rects,
## and which visible UI controls (canvas layers) cover them — bounded, in tree order.
func _visuals(ft: Transform2D) -> Array:
	var out: Array = []
	var ui: Array = []
	var scene := current_scene
	if scene == null:
		return out
	var stack: Array = [scene]
	var visited := 0
	var truncated := false
	while not stack.is_empty() and visited < VISUALS_WALK_MAX:
		var n: Node = stack.pop_back()
		visited += 1
		for i in range(n.get_child_count() - 1, -1, -1):
			stack.append(n.get_child(i))
		# what may draw over a sprite (Step 14 review M2): any visible Control that paints (the drawing classes, or a
		# script with its own _draw), and Node2D drawings (Polygon2D, sprites, a script's _draw), each with its draw
		# order — canvas layer, absolute z, tree order — so only what is drawn later counts as covering
		if n is CanvasItem and (n as CanvasItem).is_visible_in_tree() and n.get_viewport() == root and ui.size() < VISUALS_MAX * 4:
			var ci := n as CanvasItem
			var key := _draw_key(ci, visited)
			if n is Control:
				var c := n as Control
				var paints := c is Label or c is BaseButton or c is Panel or c is PanelContainer or c is TextureRect or c is ColorRect or c is NinePatchRect or c is RichTextLabel or c is LineEdit or c is TextEdit or c is Range or c is ItemList or c is Tree or c is TabBar or _draws_itself(c)
				if paints and c.size.x > 0.0 and c.size.y > 0.0:
					ui.append({"name": String(c.name), "rect": ft * c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size), "key": key})
			elif n is Polygon2D or (n is Node2D and _draws_itself(n)):
				var r := _item_rect(n as CanvasItem)
				if r.size != Vector2.ZERO:
					ui.append({"name": String(n.name), "rect": ft * (n as CanvasItem).get_global_transform_with_canvas() * r, "key": key})
		elif ui.size() >= VISUALS_MAX * 4:
			truncated = true
		if n is Control:
			continue
		if out.size() >= VISUALS_MAX:
			continue
		var v := {}
		if n is AnimatedSprite2D and (n as AnimatedSprite2D).is_visible_in_tree() and (n as AnimatedSprite2D).sprite_frames != null:
			var a := n as AnimatedSprite2D
			var tex := a.sprite_frames.get_frame_texture(a.animation, a.frame)
			v = {"kind": "animated_sprite", "animation": String(a.animation), "frame": a.frame, "texture": _tex_source(tex), "region": _tex_region(tex),
				"rect": ft * a.get_global_transform_with_canvas() * _centered(tex, a.centered, a.offset)}
		elif n is Sprite2D and (n as Sprite2D).is_visible_in_tree() and (n as Sprite2D).texture != null:
			var sp := n as Sprite2D
			v = {"kind": "sprite", "texture": _tex_source(sp.texture), "region": _tex_region(sp.texture), "frame": sp.frame,
				"rect": ft * sp.get_global_transform_with_canvas() * sp.get_rect()}
		elif n is AnimationPlayer and (n as AnimationPlayer).is_playing():
			var ap := n as AnimationPlayer
			var target: Node = ap.get_node_or_null(ap.root_node)
			v = {"kind": "animation", "animation": String(ap.current_animation), "position": snappedf(ap.current_animation_position, 0.000001),
				"target": String(scene.get_path_to(target)) if target != null else null}
		if not v.is_empty():
			v["node"] = String(scene.get_path_to(n))
			# drawn mirrored (Step 16 delta N1): a flip, or a transform whose x axis points left (a negative scale)
			if n is Sprite2D or n is AnimatedSprite2D:
				var fh: bool = (n as Sprite2D).flip_h if n is Sprite2D else (n as AnimatedSprite2D).flip_h
				v["flip_h"] = fh
				v["mirrored"] = fh != ((n as Node2D).get_global_transform_with_canvas().x.x < 0.0)
			# a sprite animated by its region (Studio's previews, many games' sheets): the region it draws now (delta N4)
			if n is Sprite2D and (n as Sprite2D).region_enabled:
				var rr := (n as Sprite2D).region_rect
				v["region_rect"] = [rr.position.x, rr.position.y, rr.size.x, rr.size.y]
			if n is CanvasItem:
				v["_key"] = _draw_key(n as CanvasItem, visited)
				# a drawn sprite covers what was drawn before it, too
				if v.has("rect"):
					ui.append({"name": String(n.name), "rect": v["rect"], "key": v["_key"]})
			out.append(v)
	# the walk stopped before the end of the tree: what it did not reach is neither listed nor checked for cover
	var walk_cut := not stack.is_empty()
	var img_rect := Rect2(Vector2.ZERO, Vector2(root.size))
	for v in out:
		if v.has("rect"):
			var r: Rect2 = v["rect"]
			var cov: Array = []
			for u in ui:
				if _drawn_after(u["key"], v["_key"]) and (u["rect"] as Rect2).intersects(r):
					cov.append(u["name"])
			v["on_screen"] = img_rect.intersects(r)
			v["covered_by"] = cov          # bounding boxes drawn later in the frame (canvas layer, z, tree order): a box, not a pixel test
			v["rect"] = [r.position.x, r.position.y, r.size.x, r.size.y]
		v.erase("_key")
	if truncated or out.size() >= VISUALS_MAX or walk_cut:
		# the lists stop at their bound and say so (review L9), and so does the walk (delta L9: it stopped silently)
		out.append({"kind": "truncated", "limit": VISUALS_MAX, "walk_limit": VISUALS_WALK_MAX, "walk_cut": walk_cut, "nodes_walked": visited})
	return out

## Where an item is in the frame's draw order: canvas layer, absolute z index, tree order.
func _draw_key(ci: CanvasItem, order: int) -> Array:
	var layer := 0
	var cl := ci.get_canvas_layer_node()
	if cl != null:
		layer = cl.layer
	var z := 0
	var c: Node = ci
	while c is CanvasItem:
		z += (c as CanvasItem).z_index
		if not (c as CanvasItem).z_as_relative:
			break
		c = c.get_parent()
	return [layer, z, order]

func _drawn_after(a: Array, b: Array) -> bool:
	for i in 3:
		if int(a[i]) != int(b[i]):
			return int(a[i]) > int(b[i])
	return false

func _draws_itself(n: Node) -> bool:
	var sc: Script = n.get_script()
	return sc != null and sc.has_method("_draw")

## A drawing's local rect: a polygon's bounds, else a sprite's rect, else nothing measurable (a script's _draw has none).
func _item_rect(ci: CanvasItem) -> Rect2:
	if ci is Polygon2D and (ci as Polygon2D).polygon.size() > 0:
		var pts := (ci as Polygon2D).polygon
		var r := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			r = r.expand(q)
		return r
	if ci is Sprite2D and (ci as Sprite2D).texture != null:
		return (ci as Sprite2D).get_rect()
	return Rect2()

func _tex_source(t: Texture2D) -> Variant:
	if t == null:
		return null
	if t is AtlasTexture and (t as AtlasTexture).atlas != null:
		return (t as AtlasTexture).atlas.resource_path if (t as AtlasTexture).atlas.resource_path != "" else "(generated)"
	return t.resource_path if t.resource_path != "" else "(generated)"

func _tex_region(t: Texture2D) -> Variant:
	if t is AtlasTexture:
		var r := (t as AtlasTexture).region
		return [r.position.x, r.position.y, r.size.x, r.size.y]
	return null

func _centered(t: Texture2D, centered: bool, offset: Vector2) -> Rect2:
	var size := t.get_size() if t != null else Vector2.ZERO
	return Rect2((-size / 2.0 if centered else Vector2.ZERO) + offset, size)

# ------------------------------------------------------------------ link and requests

## The hello carries the token once; the runner forgets it right after (review M-4).
func _send_hello(runtime: String, game_commit: String) -> void:
	var caps := ["ping", "probe", "capture.frames", "clock", "input", "state", "quit"]
	if runtime != "web":
		caps.insert(2, "capture.frame")
	_send({"type": "hello", "protocol": PROTOCOL, "sdk": SDK_VERSION, "token": _token,
		"adapter": {"id": "none" if _adapter == null else "loaded", "version": "0.0.0", "game_commit": game_commit},
		"runtime": runtime, "engine": Engine.get_version_info().string, "capabilities": caps})
	_token = ""
	_state = "hello_sent"

func _link() -> void:
	if _web:
		_last_link_ms = Time.get_ticks_msec()
		if _state == "connecting":
			_send_hello("web", str(_web_cfg.get("game_commit", "")))
		while not _js_in.is_empty():
			_handle(_js_in.pop_front())
		return
	_tcp.poll()
	var status := _tcp.get_status()
	if status == StreamPeerTCP.STATUS_CONNECTED:
		# the watchdog measures a lost link: stamped while connected and again after every request handled, so
		# the time spent answering a long request is not taken for a lost link (Step 09 delta D-6)
		_last_link_ms = Time.get_ticks_msec()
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
			_bytes_in += (got[1] as PackedByteArray).size()
			_buf.append_array(got[1] as PackedByteArray)     # bytes until the line is whole: a character that lies across two reads was lost (AUDIT M3)
	while true:
		var i := _buf.find(10)
		if i < 0:
			if _buf.size() > MAX_LINE:
				_malformed += 1
				_buf.clear()
				_send({"type": "res", "id": null, "ok": false, "error": {"code": "E_SCHEMA", "message": "line longer than %d bytes" % MAX_LINE}})
			return
		var line := _buf.slice(0, i).get_string_from_utf8()
		_buf = _buf.slice(i + 1)
		if line.strip_edges() != "":
			_handle(line)
			_last_link_ms = Time.get_ticks_msec()   # the time spent answering a request is not a lost link (Step 09 review H-3)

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
	var cmd := String(m.get("cmd", ""))
	if cmd in READS or cmd in NEEDS_A_SCENE:
		if _adapter != null and _attached_scene == null and _adapter_error == "" and _attach_refused == "" and _state != "closing":
			# a scene change in progress: answered once the next scene is attached (review L-9) — but never forever
			# (Step 11 delta NEW-1): a read waits at most 2 s, at most 256 wait, and each is counted once
			if not m.has("_deferred_at"):
				if _deferred_reads.size() >= DEFER_MAX:
					_err(String(id), "E_SESSION", "no scene is attached and %d reads already wait for one" % DEFER_MAX)
					return
				m["_deferred_at"] = Time.get_ticks_msec()
				_reads_deferred += 1
			elif Time.get_ticks_msec() - int(m["_deferred_at"]) > DEFER_MS:
				_err(String(id), "E_SESSION", "no scene has been attached for %d ms: the game is between scenes (or has none)" % DEFER_MS)
				return
			_deferred_reads.append(m)
			return
	if cmd in READS:
		if _must_wait(cmd):
			# a tick ran in this iteration and its idle phase (animation, tweens, particles) has not, or the next tick's
			# inputs are in: answered between the two ticks (Step 11, snapshot consistency; Step 29 review F3)
			if not m.has("_deferred_at"):
				m["_deferred_at"] = Time.get_ticks_msec()
				_reads_deferred += 1
			_deferred_reads.append(m)
			return
		_reads += 1
	elif cmd in AT_BOUNDARY and _adapter != null and _attached_scene != null and _must_wait(cmd):
		_deferred_reads.append(m)
		return
	match cmd:
		"ping":
			_ok(id, {"frame": str(_frames), "physics_frame": str(_physics_frames), "msec": str(Time.get_ticks_msec())})
		"probe":
			_ok(id, _probe())
		"capture.frame":
			_capture_one(id, String(args.get("path", "")), bool(args.get("observer", false)))
		"game.command":
			# a game's own command (studio.json `commands`, Step 27): the adapter calls the game's handler and answers
			if _adapter == null or not _adapter.has_method("command"):
				_err(id, "E_UNSUPPORTED", "this game's adapter has no commands")
				return
			var c_before: int = _adapter.clock() if _attached_scene != null and _adapter.attached() else _last_clock
			var gr: Variant = _adapter.command(String(args.get("name", "")), args.get("args", {}) as Dictionary)
			if gr is Dictionary and (gr as Dictionary).has("error"):
				_err(id, String(gr["error"]), String(gr.get("message", "")))
			else:
				_changed_by_hand = true
				if gr is Dictionary and String((gr as Dictionary).get("clock_rebase", "")) != "":
					_command_rebase(String(gr["clock_rebase"]), c_before, bool(gr.get("reloading", false)), int(gr.get("clock_rebase_to", -1)))
				if not _rec.is_empty() and String(_rec["stopped"]) == "":
					# a replay records the game's commands as inputs (ARCHITECTURE §3.2; Step 28 gameplay QA D4: a recording of earned
					# play held its keys and none of its 107 cards, and played back diverged at the first card). The command ran
					# between ticks, before the next tick's inputs: it is that tick's first entry (seq 0), and a playback calls it
					# there through the adapter. A fixture command (a save loaded, a reset, a new world) sets a state no input made: it is recorded,
					# labelled, and refused at playback
					# The entry keeps whether the game took it (`done`, round-2 D11): a card the wallet could not pay is refused
					# then and is refused again at playback, which is the recording, not a divergence
					var se := String(args.get("side_effect", "input"))
					var taken: bool = not (gr is Dictionary and (gr as Dictionary).get("done", true) == false)
					(_rec["inputs"] as Array).append({"tick": _executed + 1, "applied_tick": _executed + 1, "seq": 0, "kind": "game", "name": String(args.get("name", "")), "args": args.get("args", {}), "side_effect": se, "done": taken})
					if se == "fixture":
						_rec["fixture"] = true
				_ok(id, gr if gr is Dictionary else {"value": gr})
		"capture.cancel":
			# the gateway stopped waiting (Step 14 review M3): the capture ends here; the files it wrote are the gateway's to remove.
			# Only the capture the cancel names (its token) is stopped: a late cancel never stops a capture another
			# client started in between (Step 14 delta N4)
			var want := String(args.get("token", ""))
			var mine := not _capture.is_empty() and (want == "" or String(_capture.get("token", "")) == want)
			var n := (_capture["got"] as Array).size() if mine else 0
			var other := not _capture.is_empty() and not mine
			if mine:
				_capture = {}
			_ok(id, {"cancelled": mine, "frames_written": n, "another_capture_running": other})
		"capture.frames":
			if DisplayServer.get_name() == "headless":
				_err(id, "E_UNSUPPORTED", "headless sessions have no renderer; start the session with runtime native-rendered")
			elif not _capture.is_empty():
				_err(id, "E_SESSION", "a capture is already running")
			elif bool(args.get("natural", false)) and _draw_hz > 0 and _mode != "realtime" and float(clampi(int(args.get("count", 10)), 1, 600)) / float(_draw_hz) > float(args.get("max_seconds", 95)):
				# a natural capture at a slow draw rate would outlive its request (Step 14 review M3): refused up front
				_err(id, "E_SCHEMA", "%d frames at %d drawn frames a second take %.0f s, more than one capture waits (%s s): fewer frames, or a higher draw_hz" % [int(args.get("count", 10)), _draw_hz, float(args.get("count", 10)) / float(_draw_hz), str(args.get("max_seconds", 95))])
			else:
				_capture = {"id": id, "token": String(args.get("token", "")), "dir": String(args.get("dir", "")), "count": clampi(int(args.get("count", 10)), 1, 600), "got": [], "seen": 0,
					"bytes": 0, "max_bytes": int(args.get("max_bytes", 0)), "redact": args.get("redact", []) if args.get("redact", []) is Array else [],
					"with_state": bool(args.get("with_state", false)),
					# natural: keep the session's draw rate — the frames the screen showed at this speed, ticks apart (Step 14)
					"natural": bool(args.get("natural", false)),
					# test hooks (fixture sessions only): the k-th drawn frame is missed, or its read fails (Step 14 negative tests)
					"skip": _int_list(_capture_fault.get("skip_frames", [])), "fail": _int_list(_capture_fault.get("fail_frames", [])), "answer_file": bool(_capture_fault.get("answer_file", false))}
				_capture_fault = {}
		"preview.sprite":
			_preview_sprite(id, args)
		"preview.animation":
			_preview_animation(id, args)
		"preview.state":
			_ok(id, {"tick": str(_executed), "animations": _preview_anims.map(func(pa: Dictionary) -> Dictionary: return _anim_state(pa))})
		"preview.remove":
			# one clip off the screen (animation.stop; a capture removes only its own clips: Step 16 review)
			var rid := int(args.get("id", -1))
			var keep: Array = []
			var removed := 0
			for pa in _preview_anims:
				if rid < 0 or int(pa["id"]) == rid:
					for k in ["sprite", "tool", "backdrop"]:
						if pa.get(k) != null and is_instance_valid(pa[k]):
							(pa[k] as Node).queue_free()
					removed += 1
				else:
					keep.append(pa)
			_preview_anims = keep
			_ok(id, {"removed": removed})
		"preview.clear":
			if _preview_layer != null and is_instance_valid(_preview_layer):
				_preview_layer.queue_free()
			_preview_layer = null
			_preview_anims = []
			_ok(id, {"cleared": true})
		"capture.fault":
			# test hooks only (fixture sessions): the next capture misses or fails to read the k-th drawn frame
			if not _test_hooks:
				_err(id, "E_UNSUPPORTED", "capture faults are test hooks (a fixture session with GAMO_STUDIO_TEST_HOOKS=1)")
			else:
				_capture_fault = {"skip_frames": _int_list(args.get("skip_frames", [])), "fail_frames": _int_list(args.get("fail_frames", [])), "answer_file": bool(args.get("answer_file", false))}
				# a scene larger than the visuals walk (Step 14 delta L9): plain nodes, drawing nothing
				var planted := 0
				if current_scene != null:
					for i in clampi(int(args.get("plant_nodes", 0)), 0, 10000):
						var pn := Node.new()
						pn.name = "StudioPlanted_node_%d" % i
						current_scene.add_child(pn)
						planted += 1
				var fa := _capture_fault.duplicate()
				fa["planted"] = planted
				_ok(id, fa)
		"capture.audio.start":
			_audio_start(id, args)
		"capture.audio.stop":
			_audio_stop(id, args)
		"perf.start":
			_perf_start(id, args)
		"perf.stop":
			_perf_stop(id)
		"clock.state":
			if _need_adapter(id): _ok(id, _clock_view())
		"clock.set":
			if _need_adapter(id): _clock_set(id, args)
		"clock.pause":
			if _need_adapter(id):
				if _mode == "realtime":
					_err(id, "E_UNSUPPORTED", "pause needs engine-fixed-step or step mode: in realtime the game's own driver owns time")
				elif _studio_paused and (_advance.is_empty() or _advance.has("finish")):
					_ok(id, _clock_view())
				else:
					if not _advance.is_empty() and not _advance.has("finish"):
						# a pause during an advance ends it at the next boundary (Step 09 review M-1); finished there,
						# after the tick already committed in this iteration has run and been counted (delta D-2)
						_advance["pause_requested"] = true
					_studio_paused = true
					_pause_us = Time.get_ticks_usec()
					_pending_pause.append(id)   # answered at the end of this iteration, at a final tick boundary
		"clock.resume":
			if _need_adapter(id):
				if _overrun == "fail" and _overrun_tripped >= 0:
					_err(id, "E_CLOCK_OVERRUN", "the overrun bound was passed at tick %d: time.set --overrun (fail or degrade) resets it before the clock runs again" % _overrun_tripped)
					return
				if _studio_paused:
					_studio_paused = false
					_paused_at_tick = -1
					_window.clear()
					_rebase(Time.get_ticks_usec())   # resume re-bases: no catch-up burst for the paused interval (CLOCK §4)
				_ok(id, _clock_view())
		"clock.advance":
			if _need_adapter(id): _clock_advance(id, args)
		"input.send":
			if _need_adapter(id): _input_send(id, args)
		"input.batch":
			if _need_adapter(id): _input_batch(id, args)
		"env.send":
			if _need_adapter(id): _env_send(id, args)
		"input.gesture":
			if _need_adapter(id): _gesture_send(id, args)
		"state.get":
			if _need_adapter(id):
				var bound := clampi(int(args.get("max_bytes", ANSWER_MAX_BYTES)), 64, ANSWER_MAX_BYTES)
				var res := {"tick": str(_executed), "game_clock": str(_adapter.clock()), "game_seconds": _game_seconds(), "generation": _attach_count,
					"presentation_tick": str(_executed) if _mode != "realtime" else null, "mode": _mode}
				var sels: Array = args.get("selects", []) if args.get("selects", []) is Array else []
				if sels.is_empty():
					var st: Dictionary = _adapter.project(String(args.get("select", "all")))
					if String(args.get("select", "all")) == "all":
						var b := _bounded(st, bound)
						res["state"] = b["value"]
						res.merge(b["meta"])
					else:
						if st.has("value"):
							var b2 := _bounded(st["value"], bound)
							st = {"value": b2["value"]}
							res.merge(b2["meta"])
						res["state"] = st
				else:
					var many := {}
					for sel in sels.slice(0, 8):  # several paths of one tick in one answer (review L-10)
						many[String(sel)] = _adapter.project(String(sel))
					var b3 := _bounded(many, bound)
					res["states"] = b3["value"]
					res.merge(b3["meta"])
				_ok(id, res)
		"state.hash":
			if _need_adapter(id): _ok(id, {"tick": str(_executed), "game_clock": str(_adapter.clock()), "sha256": _adapter.state_hash()})
		"events.since":
			if _need_adapter(id) and _seq_known(id, int(args.get("seq", 0))): _ok(id, _events_page(int(args.get("seq", 0)), args.get("kinds", []), clampi(int(args.get("limit", PAGE_MAX)), 1, PAGE_MAX)))
		"events.tail":
			if _need_adapter(id): _ok(id, _events_tail(args.get("kinds", []), clampi(int(args.get("limit", 100)), 1, PAGE_MAX)))
		"events.subscribe":
			if args.has("timeline") and int(args["timeline"]) != _timeline:
				_err(id, "E_SCHEMA", "the session was rewound by a checkpoint (timeline %d) after this cursor (timeline %d): event seqs were reused; start again from events.tail" % [_timeline, int(args["timeline"])])
			elif _need_adapter(id) and _seq_known(id, int(args.get("seq", 0))):
				if _subs.size() >= SUBS_MAX:
					_err(id, "E_SESSION", "at most %d pending subscriptions per session" % SUBS_MAX)
					return
				var sub := {"id": id, "seq": int(args.get("seq", 0)), "kinds": args.get("kinds", []), "limit": clampi(int(args.get("limit", 100)), 1, PAGE_MAX),
					"deadline_us": Time.get_ticks_usec() + clampi(int(args.get("wait_ms", 0)), 0, 25000) * 1000}
				if not _answer_sub(sub, false):
					_subs.append(sub)        # answered when an event arrives or at the deadline (no polling)
		"entity.list":
			if _need_adapter(id):
				if not _adapter.has_method("entities"):
					_err(id, "E_UNSUPPORTED", "the adapter lists no entities")
					return
				var off := maxi(0, int(args.get("offset", 0)))
				var lim := clampi(int(args.get("limit", 100)), 1, PAGE_MAX)
				var after := String(args.get("after_id", ""))
				var page: Dictionary
				if after != "" and _adapter.has_method("entities_after"):
					page = _adapter.entities_after(String(args.get("kind", "")), after, lim)   # a cursor over a live set (review L-2)
					off = int(page.get("offset", 0))
				elif after != "":
					# an adapter with no cursor of its own lists its ids in their order: the page after this one is found in the whole list, never the first again
					var whole: Dictionary = _adapter.entities(String(args.get("kind", "")), 0, 1000000)
					var rows: Array = whole.get("items", [])
					while off < rows.size() and String(rows[off]["id"]) <= after:
						off += 1
					page = {"items": rows.slice(off, off + lim), "total": rows.size()} if not whole.has("error") else whole
				else:
					page = _adapter.entities(String(args.get("kind", "")), off, lim)
				if page.has("error"):
					_err(id, "E_UNSUPPORTED", "the adapter cannot list them: %s" % page["error"])     # it was an empty list before: "there is nothing" (Step 30)
					return
				var items: Array = page.get("items", [])
				if items.size() > lim:
					items = items.slice(0, lim)   # an adapter that returns more than a page is cut, and says so
				var total := int(page.get("total", items.size()))
				var bounded := _bounded({"items": items}, ANSWER_MAX_BYTES - 4096)
				_ok(id, {"tick": str(_executed), "generation": _attach_count, "scene": current_scene.scene_file_path if current_scene else "", "items": bounded["value"].get("items", items),
					"offset": off, "limit": lim, "total": str(total), "truncated": off + items.size() < total or bool(bounded["meta"].get("truncated", false))})
		"entity.inspect":
			if _need_adapter(id):
				if not _adapter.has_method("entity"):
					_err(id, "E_UNSUPPORTED", "the adapter inspects no entities")
					return
				var eid := String(args.get("id", ""))
				# ids are scoped to the scene they were listed in: a caller that names the generation it saw is told
				# when the scene has changed since (a level change reuses names; review M-2)
				var gen := int(args.get("generation", -1))
				if gen >= 0 and gen != _attach_count:
					_ok(id, {"tick": str(_executed), "id": eid, "found": false, "scene_changed": true, "generation": _attach_count, "state": {}})
					return
				var e: Dictionary = _adapter.entity(eid)
				_ok(id, {"tick": str(_executed), "id": eid, "found": not e.is_empty(), "generation": _attach_count, "scene": current_scene.scene_file_path if current_scene else "", "state": e})
		"runtime.inspect":
			_ok(id, _runtime_view())
		"replay.rec.start":
			if _need_adapter(id):
				if _mode == "realtime":
					_err(id, "E_UNSUPPORTED", "a replay is recorded under Studio's clock (step or engine-fixed-step)")
					return
				var skip := {}
				if bool(args.get("skip_pending", true)):
					for pe in _inputs:
						skip[int(pe.get("seq", 0))] = true
				var path_parts: Array = []
				for tp in (args.get("tolerance_paths", []) if args.get("tolerance_paths", []) is Array else []):
					path_parts.append([String(tp), String(tp).split(".")])
				_rec = {"path_parts": path_parts, "start_tick": _executed, "inputs": [], "ticks": [], "fixture": false, "stopped": "", "every": maxi(1, int(args.get("every", 1))),
					"tolerance_paths": args.get("tolerance_paths", []) if args.get("tolerance_paths", []) is Array else [],
					"rest": bool(args.get("rest", true)), "skip_seqs": skip, "seen_seqs": {}, "events": [], "events_lost": 0, "event_seq": int(_event_window().get("last", 0)), "mode": _mode}
				_ok(id, {"start_tick": str(_executed), "pending_inputs": _inputs.size(), "mode": _mode})
		"replay.rec.stop":
			if _rec.is_empty():
				_err(id, "E_SESSION", "no recording")
				return
			_rec["stopped"] = "stopped" if String(_rec["stopped"]) == "" else String(_rec["stopped"])
			_ok(id, {"end_tick": str(_rec.get("end_tick", _executed)), "inputs": (_rec["inputs"] as Array).size(), "ticks": (_rec["ticks"] as Array).size(), "fixture": bool(_rec["fixture"]), "stopped": _rec["stopped"],
				"events": (_rec["events"] as Array).size(), "events_lost": int(_rec["events_lost"]), "mode": _rec["mode"]})
		"replay.rec.get":
			if _rec.is_empty():
				_err(id, "E_SESSION", "no recording")
				return
			var what := String(args.get("what", "ticks"))
			var src: Array = _rec["ticks"]
			if what == "inputs":
				# sorted by tick and seq, and STABLY: entries that share both (game commands and fixture edits are seq 0, several
				# cards can be bought in one tick) keep the order they happened in, the same order on every page (Godot's
				# sort_custom is not stable; Step 28 gameplay QA D4)
				var deco: Array = []
				var rin: Array = _rec["inputs"]
				for k in rin.size():
					deco.append([rin[k], k])
				deco.sort_custom(func(a: Array, b: Array) -> bool:
					var ta := int(a[0]["tick"]); var tb := int(b[0]["tick"])
					if ta != tb: return ta < tb
					var sa := int(a[0].get("seq", 0)); var sb := int(b[0].get("seq", 0))
					if sa != sb: return sa < sb
					return int(a[1]) < int(b[1]))
				src = deco.map(func(x: Array) -> Dictionary: return x[0])
			elif what == "events":
				src = _rec["events"]
			var since := maxi(0, int(args.get("since", 0)))
			var lim := clampi(int(args.get("limit", 2000)), 1, 5000)
			# bounded in bytes too (review M6): a page stops before the answer would pass ANSWER_MAX_BYTES
			var page: Array = []
			var used := 2048
			for k in range(since, mini(src.size(), since + lim)):
				var b := JSON.stringify(src[k]).to_utf8_buffer().size() + 2
				if used + b > ANSWER_MAX_BYTES and not page.is_empty():
					break
				used += b
				page.append(src[k])
			_ok(id, {"what": what, "since": since, "items": page, "total": src.size(), "next": since + page.size(), "truncated": since + page.size() < src.size(), "start_tick": str(_rec["start_tick"]), "fixture": bool(_rec["fixture"])})
		"replay.rec.clear":
			_rec = {}
			_ok(id, {"cleared": true})
		"replay.inputs":
			# the recorded inputs of a replay, scheduled at their ticks in their recorded order (Step 13 playback)
			if _need_adapter(id):
				var entries: Array = args.get("entries", []) if args.get("entries", []) is Array else []
				# a privileged edit plays only in a fixture session, whatever the replay says it is (Step 13 review H2)
				if not _test_hooks and entries.any(func(x: Variant) -> bool: return x is Dictionary and String((x as Dictionary).get("kind", "")) == "fixture"):
					_err(id, "E_PERMISSION", "this replay carries privileged edits (fixture entries): it plays only in a fixture session")
					return
				var gfix: Variant = null
				for x in entries:
					if x is Dictionary and String((x as Dictionary).get("kind", "")) == "game" and String((x as Dictionary).get("side_effect", "")) == "fixture":
						gfix = x
						break
				if gfix != null:
					_err(id, "E_UNSUPPORTED", "this replay carries a game fixture command (%s at tick %s): it sets a state that no input made (a save loaded, a reset, a new world), which a playback does not repeat as a tick input; play from a checkpoint taken after it" % [String(gfix.get("name", "")), str(gfix.get("tick", "?"))])
					return
				var n := 0
				for raw in entries:
					var e: Dictionary = (raw as Dictionary).duplicate()
					e.erase("seq")
					e.erase("applied_tick")
					e["tick"] = int(e["tick"])
					if int(e["tick"]) <= _applied_through:
						_err(id, "E_TICK_PAST", "a replay input for tick %d: inputs are applied up to %d" % [int(e["tick"]), _applied_through])
						return
					for k in ["keycode", "button", "index", "frames"]:
						if e.has(k): e[k] = int(e[k])
					_schedule(e)
					n += 1
				_ok(id, {"scheduled": n, "pending": _inputs.size()})
		"snapshot.take", "snapshot.apply":
			if _need_adapter(id):
				if (not _adapter.has_method("snapshot") or not _adapter.has_method("restore")) and not (cmd == "snapshot.take" and bool(args.get("probe", false))):
					_err(id, "E_UNSUPPORTED", "the adapter takes no checkpoints")
				elif _mode == "realtime":
					_err(id, "E_UNSUPPORTED", "checkpoints need Studio's clock (step or engine-fixed-step): under the game's own driver there is no tick boundary to capture or restore at")
				elif cmd == "snapshot.apply" and (not (_studio_paused or _mode == "step") or not _advance.is_empty() or _step_budget > 0):
					_err(id, "E_SESSION", "a checkpoint is applied to a paused clock with no advance running (time.pause first)")
				elif cmd == "snapshot.apply" and not _rec.is_empty() and String(_rec["stopped"]) == "":
					_err(id, "E_SESSION", "a replay is being recorded, and a recording is one run from its start to its end: stop it before a checkpoint is put back")
				else:
					_snap_reqs.append({"id": id, "kind": "take" if cmd == "snapshot.take" else "apply", "data": args.get("snapshot", {}), "args": args})
		"control.seed":
			if _need_adapter(id): _seed(id, args)
		"files.read":
			# the game's own files of THIS session (Step 18 scenario assertions): read only, user:// only, from the
			# session's private folder (the gateway names it; another folder is refused)
			var froot := String(args.get("allowed_root", ""))
			if not _web and (froot == "" or not OS.get_user_data_dir().begins_with(froot)):
				_err(id, "E_PATH", "the session's user folder is not inside its private data home: nothing is read")
			else:
				var fr := _read_game_files(args.get("paths", []))
				if fr.has("error"):
					_err(id, "E_PATH", String(fr["error"]))
				else:
					_ok(id, fr)
		"control.active":
			# the fixture controls in force (Step 13 delta R2): a recording refuses to start over them
			# the adapter's controls and the runner's own (Step 13 delta-3 D2)
			if _need_adapter(id):
				var act: Array = (_adapter.active_controls() if _adapter.has_method("active_controls") else []).duplicate()
				for r in _runner_controls.keys():
					if not (r in act):
						act.append(r)
				_ok(id, {"active": act})
		"trace.start":
			if _need_adapter(id):
				_trace = {"every": maxi(1, int(args.get("every", 1))), "rows": [], "next_seq": 1}
				_ok(id, {"every": int(_trace["every"]), "ring": TRACE_MAX_ROWS})
		"trace.get":
			if _need_adapter(id):
				var since := int(args.get("since", 0))
				var last_row := int(_trace.get("next_seq", 1)) - 1
				if since > last_row:
					_err(id, "E_SCHEMA", "row %d is past the last trace row %d (Step 11 delta NEW-6)" % [since, last_row])
				else:
					_ok(id, _trace_page(since, clampi(int(args.get("limit", 1000)), 1, 2000)))
		"clock.stop":
			if not _advance.is_empty() and not _advance.has("finish"):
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
	if mode != _mode and not _advance.is_empty() and not _advance.has("finish"):
		# a mode change under a running advance left it unanswered (step: no budget; realtime: never completed);
		# refused before anything changes (Step 09 delta D-1)
		_err(id, "E_SESSION", "a time.advance is running: change the mode after it ends (time.pause ends it at a tick boundary)")
		return
	if mode == "realtime" and mode != _mode and not _rec.is_empty() and String(_rec["stopped"]) == "":
		_err(id, "E_SESSION", "a replay is being recorded under Studio's clock: stop the recording before switching to realtime (Step 13 review L6)")
		return
	if mode != "realtime" and Engine.get_physics_frames() > 0 and not _fixed_fps():
		_err(id, "E_UNSUPPORTED", "%s needs the session to be launched with --fixed-fps %d" % [mode, _rate])
		return
	if args.has("overrun"):
		var ov := String(args.get("overrun"))
		if not ov in ["degrade", "fail"]:
			_err(id, "E_SCHEMA", "overrun must be degrade or fail")
			return
		_overrun = ov
		_overrun_tripped = -1
		_overrun_base = _debt_rebased_total + _debt   # a deficit from before the policy was set is not counted
	if args.has("debt_bound_ticks") and args.get("debt_bound_ticks") != null:
		_debt_bound = maxi(0, int(args.get("debt_bound_ticks")))
	if args.has("draw_hz") and args.get("draw_hz") != null:
		_draw_hz = clampi(int(args.get("draw_hz")), 0, 1000)
	if args.has("audio") and args.get("audio") != null:
		var ap := String(args.get("audio"))
		if not ap in ["auto", "mute", "play"]:
			_err(id, "E_SCHEMA", "audio must be auto, mute or play")
			return
		_audio_policy = ap
	var phase := _phase(Time.get_ticks_usec())   # progress toward the next tick at the old speed (kept across the change)
	var old_speed := _speed_text()
	var old_mode := _mode
	var speed := String(args.get("speed", _speed_text()))
	if speed == "max":
		_speed_max = true
	else:
		var parsed := parse_speed(speed)
		if parsed.has("error"):
			_err(id, "E_SCHEMA", String(parsed["error"]))
			return
		_speed_max = false
		_speed_num = int(parsed["num"])
		_speed_den = int(parsed["den"])
	if mode != "realtime" and _pending_realtime:
		_pending_realtime = false        # a switch to realtime asked for and taken back before it happened: the clock never left
		if mode == "engine-fixed-step" and not _studio_paused:
			_studio_paused = true          # and an engine-fixed-step clock is paused again, as any switch into it is (review B-1)
			_paused_at_tick = _executed
			_pause_us = Time.get_ticks_usec()
	if mode == "realtime" and _mode != "realtime":
		_studio_paused = false
		_paused_at_tick = -1
		_pending_realtime = true          # switch at the end of this iteration, after this tick's inputs are applied (_predecide)
		_rebase(Time.get_ticks_usec())
		_ok(id, _clock_view())
		return
	if mode != _mode and _mode == "realtime":
		_mode = mode                     # leaving the game's own driver: its committed tick does not run (Step 07 delta N-3)
		_uncommit()
		_mode = "realtime"
		_leave_realtime()
	if mode != _mode:
		if mode == "engine-fixed-step" and not _studio_paused:
			_studio_paused = true          # switching into engine-fixed-step never starts time: time.advance or time.resume does (review B-1)
			_paused_at_tick = _executed
			_pause_us = Time.get_ticks_usec()
		elif mode == "step":
			_studio_paused = false
			_paused_at_tick = -1
	_mode = mode
	_apply_audio_policy()
	if mode != old_mode:
		_adapter_mode()
	if mode == old_mode and _speed_text() == old_speed:
		_ok(id, _clock_view())           # nothing about time changed: no re-base (idempotent; review M-2)
		return
	var now := Time.get_ticks_usec()
	_rebase(now)                         # a speed or mode change re-bases the anchor (CLOCK §4)
	if phase > 0.0 and not _speed_max and _mode == "engine-fixed-step" and not _studio_paused:
		# the partial tick in progress is carried at the new speed, not dropped (review M-2)
		_anchor_us = now - int(phase * float(_speed_den) * 1000000.0 / float(_rate * _speed_num))
	_ok(id, _clock_view())

## Audio playback policy (TIME_DOMAINS.md §4, Step 10): which sound plays at which tick is game time
## and stays in the event trace; the sound itself plays in wall time. Above 1x "auto" mutes the master
## bus — Studio never pitch-shifts or time-stretches, and 20 times the triggers per wall second would be
## a voice storm. "play" keeps the sound (it overlaps); "mute" always mutes.
## Ticks run at real time: the game's own driver, or engine-fixed-step at exactly 1x outside time.step.
func _real_time() -> bool:
	return _mode == "realtime" or (_mode == "engine-fixed-step" and not _speed_max and _speed_num == _speed_den and _step_budget <= 0)

func _apply_audio_policy() -> void:
	# "auto" plays sound only where ticks run at real time: realtime, and engine-fixed-step at exactly 1x
	# not inside time.step; step mode, time.step and max run ticks unpaced (hundreds of x), other speeds
	# would chop or crowd the sound (Step 10 review H-1: step mode ran 496 triggers/s unmuted)
	var mute := _audio_policy == "mute" or (_audio_policy == "auto" and not _real_time())
	if mute == _audio_muted:
		return
	if mute:
		_audio_game_db = AudioServer.get_bus_volume_db(0)   # the game's own setting, restored on release (review M-6)
		AudioServer.set_bus_volume_db(0, STUDIO_SILENT_DB)
	else:
		AudioServer.set_bus_volume_db(0, _audio_game_db)
	_audio_muted = mute

## While Studio holds the bus silent, a volume change by the game is its new setting: kept for the release
## and silenced again. The game's own mute is never written by Studio, so a mute or unmute the game makes
## at any speed stays the game's (Step 10 delta N-2).
func _hold_silence() -> bool:
	if not _audio_muted:
		return false
	var v := AudioServer.get_bus_volume_db(0)
	if absf(v - STUDIO_SILENT_DB) > 0.001:
		_audio_game_db = v
		_audio_game_changes += 1
		AudioServer.set_bus_volume_db(0, STUDIO_SILENT_DB)
		return true                      # the game had made the bus audible: it was, until now
	return false

## After every node's frame (a last-priority node, Step 11 review of N-2): a game that sets its volume in its
## own _process is silenced again within the same frame, and a tick in which the bus was found audible at
## either point counts as audible — the counter tells what the bus did, not what Studio intended.
var _tick_audible := false

func _late_frame() -> void:
	var heard := _hold_silence() or _bus_audible()
	if _tick_ran and not _real_time() and heard and not _tick_audible:
		_audible_unpaced += 1
	_tick_audible = false
	if _boundary_is_late():
		if _tick_deferred:
			_put_off.call_deferred(LATE_ROUNDS)
		else:
			_late_boundary()

## Under `deferred` the boundary waits for what the frame put off, and for what that puts off in turn (a call made in a deferred call joins
## the end of the same queue): so many rounds, which is as deep as a tick may nest them (CLOCK_CONTRACT §6).
const LATE_ROUNDS := 3
func _put_off(rounds: int) -> void:
	if rounds > 0:
		_put_off.call_deferred(rounds - 1)
	else:
		_late_boundary()

func _late_boundary() -> void:
	_in_process_phase = false            # every consumer of this tick has run: a read is answered now, not deferred
	var t0 := Time.get_ticks_usec()
	_boundary()                          # a watchdog that ends the session has already asked the tree to quit
	_runner_us += Time.get_ticks_usec() - t0

func _make_late_node() -> void:
	var gs := GDScript.new()
	gs.source_code = "extends Node\nvar runner: Object\nfunc _process(_d: float) -> void:\n\trunner._late_frame()\n"
	gs.reload()
	var n := Node.new()
	n.set_script(gs)
	n.set("runner", self)
	n.name = "StudioLateFrame"
	n.process_mode = Node.PROCESS_MODE_ALWAYS
	n.process_priority = 1 << 30
	_late_node = n
	root.add_child.call_deferred(n, false, Node.INTERNAL_MODE_BACK)   # internal: root.get_children() is the game's (Step 11 delta NEW-5)

## What the master bus would let through right now (not what Studio intends).
func _bus_audible() -> bool:
	return not AudioServer.is_bus_mute(0) and AudioServer.get_bus_volume_db(0) > -60.0

## Progress toward the next due tick, in [0, 1): only for a running engine-fixed-step clock.
func _phase(now: int) -> float:
	if _mode != "engine-fixed-step" or _speed_max or _studio_paused:
		return 0.0
	var exact := float(now - _anchor_us) * _rate * _speed_num / (_speed_den * 1000000.0)
	# a committed tick (it runs next, its inputs are applied) has already used its share of progress:
	# counting it again made every re-base add a tick — 116 ticks/s at "1x" under a storm of speed changes
	var done := maxi(_exec_since_anchor, 0) + (1 if _committed else 0)
	return clampf(exact - float(done), 0.0, 0.999999)

## The same grammar and bounds as src/core/clock.mjs parseSpeed: N, N/D or a decimal, reduced,
## numerator and denominator ≤ 10000, between 1/1000x and 1000x. "0" is a pause, not a speed.
static func parse_speed(text: String) -> Dictionary:
	if text == "0" or text == "0/1" or text == "pause":
		return {"error": "speed 0 is a pause: use time.pause"}
	var num := 0
	var den := 1
	var re_frac := RegEx.create_from_string("^([1-9][0-9]{0,9})(?:/([1-9][0-9]{0,9}))?$")
	var re_dec := RegEx.create_from_string("^([0-9]{1,6})\\.([0-9]{1,4})$")
	var m := re_frac.search(text)
	if m != null:
		num = int(m.get_string(1))
		den = int(m.get_string(2)) if m.get_string(2) != "" else 1
	else:
		m = re_dec.search(text)
		if m == null:
			return {"error": "speed %s is not a rational (N, N/D, a decimal) or max" % text}
		var frac := m.get_string(2)
		den = int(pow(10, frac.length()))
		num = int(m.get_string(1)) * den + int(frac)
	if num == 0:
		return {"error": "speed 0 is a pause: use time.pause"}
	var a := num
	var b := den
	while b != 0:
		var t := a % b
		a = b
		b = t
	num /= a
	den /= a
	if num > 10000 or den > 10000:
		return {"error": "speed %s = %d/%d: numerator and denominator must be <= 10000 once reduced" % [text, num, den]}
	if num * 1000 < den:
		return {"error": "speed %s is below 1/1000x" % text}
	if num > den * 1000:
		return {"error": "speed %s is above 1000x" % text}
	return {"num": num, "den": den}

## The rate Studio launched the engine with: GAMO_STUDIO_FIXED_FPS natively, the page's fixed_fps on the Web, else the number after
## --fixed-fps; 0 if none. (Step 28 part 2: on the Web the engine consumes --fixed-fps and the script never saw it, so Corn's
## physics rate stayed 60 under a 30 fps clock — two physics steps a frame, every tick counted hidden; the page now says the rate.)
func _launch_fixed_fps() -> int:
	if OS.get_environment("GAMO_STUDIO_FIXED_FPS") != "":
		return int(OS.get_environment("GAMO_STUDIO_FIXED_FPS"))
	if _web:
		var w: Variant = _web_cfg.get("fixed_fps", false)
		if (typeof(w) == TYPE_INT or typeof(w) == TYPE_FLOAT) and int(w) > 1:
			return int(w)
	var args := OS.get_cmdline_args()
	var i := args.find("--fixed-fps")
	return int(args[i + 1]) if i >= 0 and i + 1 < args.size() else 0

## A game whose rules run in its own frame loop takes its ticks from Studio's clock only under it: the adapter is told the
## clock mode at attach (ctx.mode) and on every change (Step 28, Corn's clock seam). Optional: adapters without it ignore modes.
func _adapter_mode() -> void:
	if _adapter != null and _attached_scene != null and _adapter.has_method("clock_mode"):
		_adapter.clock_mode(_mode)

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
	if _guard_off() != "":
		_err(id, "E_CLOCK_GUARD", "Engine.%s is not what Studio's clock runs at: refusing to advance (TIME_DOMAINS.md)" % _guard_off())
		return
	if _overrun == "fail" and _overrun_tripped >= 0:
		_err(id, "E_CLOCK_OVERRUN", "the overrun bound was passed at tick %d: time.set --overrun (fail or degrade) resets it before the next advance" % _overrun_tripped)
		return
	if bool(args.get("step", false)) and _mode != "step" and not _studio_paused:
		_err(id, "E_SESSION", "time.step needs step mode or a paused clock (time.pause); use time.advance to advance at the session speed")
		return
	if not until.is_empty() and not _adapter.project(String(until.get("path", ""))).has("value"):
		_err(id, "E_SCHEMA", "until: the state has no field %s (state.get --select all lists them)" % String(until.get("path", "")))
		return
	var stepping := bool(args.get("step", false)) or _mode == "step"
	_advance = {"id": id, "until": until, "max": max_ticks, "done": 0, "start_us": Time.get_ticks_usec(), "start_tick": _executed, "paced": not stepping}
	if not stepping and _studio_paused:
		_studio_paused = false            # a paced advance runs the clock (it is not paused while it runs) and pauses again at its end
		_paused_at_tick = -1
		_rebase(Time.get_ticks_usec())    # its anchor starts now (no catch-up)
	if not until.is_empty() and _until_met():
		_finish_advance("until")
		return
	if stepping:
		_step_budget = max_ticks        # step mode or time.step: ticks run as fast as the engine can, then stop
	_apply_audio_policy()

## Many tick-addressed inputs in one round trip (ADR-0003 batched inputs; review L-6). All or none:
## every entry is checked before any is scheduled.
func _input_batch(id: String, args: Dictionary) -> void:
	var items: Array = args.get("inputs", []) if typeof(args.get("inputs", [])) == TYPE_ARRAY else []
	if items.is_empty() or items.size() > 10000:
		_err(id, "E_SCHEMA", "input.batch needs 1..10000 inputs")
		return
	var plan: Array = []
	for it in items:
		if typeof(it) == TYPE_DICTIONARY and it.has("device"):
			# a gesture in the batch (Step 29): a key, a click or a touch, in the order the batch gives, with its hold
			var g := _gesture_plan(it)
			if g.has("error"):
				_err(id, String(g["code"]), String(g["error"]))
				return
			plan.append_array(g["plan"])
			continue
		if typeof(it) != TYPE_DICTIONARY or not InputMap.has_action(String(it.get("action", ""))):
			_err(id, "E_SCHEMA", "every input needs an action the game has: %s" % str(it))
			return
		var at := int(it.get("tick", 0))
		if at <= _applied_through:
			_err(id, "E_TICK_PAST", "an input for tick %d: inputs are applied up to %d" % [at, _applied_through])
			return
		var kind := String(it.get("kind", "tap"))
		var a := String(it["action"])
		match kind:
			"press":
				plan.append({"tick": at, "kind": "action", "action": a, "pressed": true})
			"release":
				plan.append({"tick": at, "kind": "action", "action": a, "pressed": false})
			"tap", "hold":
				var n := maxi(1, int(it.get("hold_ticks", 1)))
				plan.append({"tick": at, "kind": "action", "action": a, "pressed": true})
				plan.append({"tick": at + n, "kind": "action", "action": a, "pressed": false})
			_:
				_err(id, "E_SCHEMA", "unknown input kind %s" % kind)
				return
	for e in plan:
		_schedule(e)
	_ok(id, {"accepted": items.size(), "pending": _inputs.size(), "first_tick": str(int(items[0].get("tick", 0)))})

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

## A gesture (Step 13): a key by name, a mouse button at a viewport position, or a touch, pressed at a tick
## and released after hold_ticks (durations are ticks; a wall duration is converted by the caller).
func _gesture_send(id: String, args: Dictionary) -> void:
	var g := _gesture_plan(args)
	if g.has("error"):
		_err(id, String(g["code"]), String(g["error"]))
		return
	for e in g["plan"]:
		_schedule(e)
	_ok(id, {"at_tick": str(g["at"]), "pending": _inputs.size()})

## The entries one gesture is (its press, its release), or why it is refused.
func _gesture_plan(args: Dictionary) -> Dictionary:
	var at := int(args.get("tick", _applied_through + 1))
	if at <= _applied_through:
		return {"code": "E_TICK_PAST", "error": "inputs for tick %d were already applied (inputs are applied up to %d)" % [at, _applied_through]}
	var e := {"kind": String(args.get("device", "key"))}
	match String(e["kind"]):
		"key":
			var code := OS.find_keycode_from_string(String(args.get("key", "")))
			if code == KEY_NONE:
				return {"code": "E_SCHEMA", "error": "no key named %s" % String(args.get("key", ""))}
			e["keycode"] = int(code)
		"mouse", "touch":
			e["x"] = float(args.get("x", 0.0))
			e["y"] = float(args.get("y", 0.0))
			if String(e["kind"]) == "mouse":
				e["button"] = MOUSE_BUTTON_LEFT
			else:
				e["index"] = int(args.get("index", 0))
		_:
			return {"code": "E_SCHEMA", "error": "device must be key, mouse or touch"}
	var kind := String(args.get("kind", "tap"))
	var plan: Array = []
	var press := e.duplicate()
	press["tick"] = at
	press["pressed"] = true
	if kind != "release":
		plan.append(press)
	# a drag (Step 30): where the finger or the pointer is at ticks after its press, an event for each; it lets go at the last place
	for mv in args.get("moves", []):
		var m := e.duplicate()
		m["tick"] = at + int(mv[0])
		m["pressed"] = true
		m["moved"] = true
		m["dx"] = float(mv[1]) - float(e["x"])
		m["dy"] = float(mv[2]) - float(e["y"])
		m["x"] = float(mv[1])
		m["y"] = float(mv[2])
		e["x"] = m["x"]
		e["y"] = m["y"]
		plan.append(m)
	if kind == "tap" or kind == "hold" or kind == "release":
		var rel := e.duplicate()
		rel["tick"] = at + (0 if kind == "release" else maxi(1, int(args.get("hold_ticks", 1))))
		rel["pressed"] = false
		plan.append(rel)
	return {"at": at, "plan": plan}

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
	var why := _seed_apply(rule, on, args)
	if why != "":
		_err(id, "E_UNSUPPORTED", why)
		return
	_changed_by_hand = true
	if rule in _RUNNER_RULES:
		if on:
			_runner_controls[rule] = true
		elif not (rule in _STICKY_CONTROLS):
			_runner_controls.erase(rule)
	if not _rec.is_empty():
		# a privileged edit during a recording: kept as a labelled fixture entry at the next tick, and the replay is a fixture replay (Step 13)
		(_rec["inputs"] as Array).append({"tick": _executed + 1, "applied_tick": _executed + 1, "seq": 0, "kind": "fixture", "rule": rule, "on": on, "value": args.get("value", null), "at": args.get("tick", null)})
		_rec["fixture"] = true
	_ok(id, {"rule": rule, "on": on})

## Apply one test control; an empty string when done, else why not.
func _seed_apply(rule: String, on: bool, args: Dictionary) -> String:
	match rule:
		"hold":
			_ignore_hold = on
		"barrier":
			_ignore_barrier = on
		"skip_tick":
			_seed_skip_tick = int(args.get("tick", -1)) if on else -1
		"rebase_window":
			if not _test_hooks:
				return "rebase_window is a test control (test hooks are off)"
			_seed_rebase_window = on
		"game_mute":
			# test hooks only: the game mutes its own master bus (a settings toggle), as a game would (review M-6)
			if not _test_hooks:
				return "game_mute is a test control (test hooks are off)"
			AudioServer.set_bus_mute(0, on)
		"game_volume":
			if not _test_hooks:
				return "game_volume is a test control (test hooks are off)"
			AudioServer.set_bus_volume_db(0, float(args.get("value", 0.0)) if on else 0.0)   # the game's settings slider
		"volume_writer":
			# test hooks only: a game node that sets the master volume in its own _process every frame (Step 11 review of N-2)
			if not _test_hooks:
				return "volume_writer is a test control (test hooks are off)"
			if on and current_scene != null:
				var gs := GDScript.new()
				gs.source_code = "extends Node\nfunc _process(_d: float) -> void:\n\tAudioServer.set_bus_volume_db(0, 0.0)\n"
				gs.reload()
				var w := Node.new()
				w.set_script(gs)
				w.name = "StudioPlanted_volume_writer"
				current_scene.add_child(w)
		"gpu_particles", "unseeded_particles", "physics_interpolation":
			# test hooks only: plant what breaks the by-construction claim, to prove Studio says so (review M-1, M-2)
			if not _test_hooks:
				return "%s is a test control (test hooks are off)" % rule
			_plant(rule, on)
		"load":
			if not _test_hooks:
				return "load is a test control (test hooks are off)"
			_load_us = clampi(int(float(args.get("value", 0.0)) * 1000.0), 0, 1000000) if on else 0
		"time_scale":
			# test hooks only: proves the guard fires and that Engine.time_scale alone is not acceleration
			if not _test_hooks:
				return "time_scale is a test control (test hooks are off)"
			if on and int(args.get("tick", 0)) > 0:
				_seed_ts_at = {"tick": int(args.get("tick")), "value": float(args.get("value", 1.0))}   # as if the game did it after that tick
			else:
				Engine.time_scale = float(args.get("value", 1.0)) if on else 1.0
		_:
			if _adapter.has_method("seed_bypass"):
				_adapter.seed_bypass(rule, on, args)   # a control with a value (Step 18: coins) reads it from args
			else:
				return "no bypass control %s" % rule
	return ""

func _plant(rule: String, on: bool) -> void:
	if rule == "physics_interpolation":
		physics_interpolation = on
	elif on and current_scene != null:
		var p: Node2D
		if rule == "gpu_particles":
			var g := GPUParticles2D.new()
			g.use_fixed_seed = true
			g.seed = 7
			g.amount = 64
			g.lifetime = 2.0
			var m := ParticleProcessMaterial.new()
			m.direction = Vector3(1, -1, 0)
			m.spread = 60.0
			m.initial_velocity_min = 40.0
			m.initial_velocity_max = 120.0
			m.gravity = Vector3(0, 40, 0)
			m.scale_min = 4.0
			m.scale_max = 6.0
			g.process_material = m
			p = g
		else:
			var c := CPUParticles2D.new()   # no fixed seed: a different picture every run
			c.amount = 64
			c.lifetime = 2.0
			c.direction = Vector2(1, -1)
			c.spread = 60.0
			c.initial_velocity_min = 40.0
			c.initial_velocity_max = 120.0
			c.scale_amount_min = 4.0
			c.scale_amount_max = 6.0
			p = c
		p.name = "StudioPlanted_" + rule
		p.position = Vector2(200, 120)
		current_scene.add_child(p)
	elif current_scene != null and current_scene.has_node("StudioPlanted_" + rule):
		current_scene.get_node("StudioPlanted_" + rule).free()
	# no scan here: a game spawning an emitter triggers none either (the live set follows the tree)

## A page of the trace ring after `since` (row seq): bounded rows, with what the ring dropped (review H-1).
func _trace_page(since: int, limit: int) -> Dictionary:
	var rows: Array = _trace.get("rows", [])
	var out: Array = []
	var truncated := false
	for r in rows:
		if int(r["seq"]) <= since:
			continue
		if out.size() >= limit:
			truncated = true
			break
		out.append(r)
	var oldest := int(rows[0]["seq"]) if not rows.is_empty() else int(_trace.get("next_seq", 1))
	return {"tick": str(_executed), "rows": out, "next": int(out[-1]["seq"]) if not out.is_empty() else since, "truncated": truncated,
		"oldest_seq": oldest, "last_seq": int(_trace.get("next_seq", 1)) - 1, "lost": maxi(0, oldest - since - 1), "every": int(_trace.get("every", 0))}

func _event_window() -> Dictionary:
	return _adapter.event_window() if _adapter.has_method("event_window") else {}

## A page of the game's events after `seq` (Step 11): filtered by kind, at most `limit`, with the ring's
## window — `lost` counts events after `seq` that the game's bounded buffer no longer holds.
func _events_page(seq: int, kinds: Variant, limit: int) -> Dictionary:
	var all: Array = _adapter.events_since(seq) if _adapter.has_method("events_since") else []
	var w := _event_window()
	var ks: Array = kinds if kinds is Array else []
	var out: Array = []
	var next := seq
	var truncated := false
	for e in all:
		if not ks.is_empty() and not ks.has(String(e.get("kind", ""))):
			next = int(e["seq"])
			continue
		if out.size() >= limit:
			truncated = true
			break
		out.append(e)
		next = int(e["seq"])
	var oldest := int(w.get("oldest", seq + 1))
	if all.is_empty() and oldest - 1 > next:
		next = oldest - 1                    # everything after seq was lost: continue from the window, not from seq (review L-3)
	# an event's data is the game's: a page is cut to stay under the wire limit, and says so (review M-6)
	var size := 0
	for k in out.size():
		var eb := JSON.stringify(out[k]).to_utf8_buffer().size()
		if eb > EVENT_MAX_BYTES:
			# one event larger than a page: a stub with its size, so a cursor can pass it (Step 11 delta NEW-2)
			var e: Dictionary = out[k]
			out[k] = {"seq": e.get("seq"), "tick": e.get("tick"), "kind": e.get("kind"), "oversized": true, "bytes": eb}
			eb = 200
		size += eb
		if size > ANSWER_MAX_BYTES - 65536:
			next = int(out[k - 1]["seq"]) if k > 0 else seq
			out = out.slice(0, k)
			truncated = true
			break
	# the game's own buffer may also have turned over before the adapter read it (Corn's 64-entry telemetry log at 8 ticks a
	# frame, Step 27 review): each such turnover after `seq` is reported, never silent; its size is unknown (at least 0)
	var gaps := 0
	for g in (w.get("gap_seqs", []) as Array):
		if int(g) >= seq:
			gaps += 1
	return {"tick": str(_executed), "events": out, "next_seq": next, "last_seq": int(w.get("last", next)), "oldest_seq": oldest,
		"truncated": truncated, "lost": maxi(0, oldest - seq - 1), "upstream_gaps": gaps, "timeline": _timeline}

## A sequence past the last event is refused: a forged or stale cursor would otherwise wait for events it
## has already skipped (review M-3).
func _seq_known(id: String, seq: int) -> bool:
	var last := int(_event_window().get("last", seq))
	if seq > last:
		_err(id, "E_SCHEMA", "sequence %d is past the last event %d (a cursor of another run or a mistyped one)" % [seq, last])
		return false
	return true

const EVENT_MAX_BYTES := 262144     # one event bigger than this travels as a stub with its size
## A string cut to at most `max_bytes` of UTF-8, never inside a character.
func _utf8_cut(s: String, max_bytes: int) -> String:
	var b := s.to_utf8_buffer()
	if b.size() <= max_bytes:
		return s
	var n := maxi(0, max_bytes)
	while n > 0 and (b[n] & 0xC0) == 0x80:
		n -= 1
	return b.slice(0, n).get_string_from_utf8()

## A value of at most `bound` bytes as JSON: itself, its one-level summary, or the summary cut to the keys
## that fit — with what was cut said (Step 11 review H-1, M-5).
func _bounded(v: Variant, bound: int) -> Dictionary:
	var text := JSON.stringify(v, "", true, true)
	if text.to_utf8_buffer().size() <= bound:
		return {"value": v, "meta": {"truncated": false}}
	var summary: Variant = v
	if v is Dictionary:
		var d := {}
		for k in (v as Dictionary).keys():
			var x: Variant = v[k]
			d[k] = {"_type": "array", "_length": (x as Array).size()} if x is Array else ({"_type": "object", "_keys": (x as Dictionary).size()} if x is Dictionary else ({"_type": "string", "_bytes": (x as String).to_utf8_buffer().size()} if x is String and (x as String).length() > 256 else x))
		summary = d
	elif v is Array:
		summary = {"_type": "array", "_length": (v as Array).size()}
	elif v is String:
		summary = _utf8_cut(v as String, bound / 2)
	var meta := {"truncated": true, "detail": "summary"}
	if summary is Dictionary and JSON.stringify(summary, "", true, true).to_utf8_buffer().size() > bound:
		var keys: Array = (summary as Dictionary).keys()
		keys.sort()
		var cut := {}
		var used := 64
		for k in keys:
			var piece := JSON.stringify({k: summary[k]}, "", true, true).to_utf8_buffer().size()
			if used + piece > bound:
				break
			cut[k] = summary[k]
			used += piece
		meta["keys_total"] = keys.size()
		meta["keys_returned"] = cut.size()
		summary = cut
	return {"value": summary, "meta": meta}

func _events_tail(kinds: Variant, limit: int) -> Dictionary:
	var w := _event_window()
	var all: Array = _adapter.events_since(maxi(0, int(w.get("oldest", 1)) - 1)) if _adapter.has_method("events_since") else []
	var ks: Array = kinds if kinds is Array else []
	var picked: Array = all.filter(func(e: Dictionary) -> bool: return ks.is_empty() or ks.has(String(e.get("kind", ""))))
	var tail: Array = picked.slice(maxi(0, picked.size() - limit))
	# the newest events that fit under the wire limit, in bytes (Step 11 delta NEW-2: the tail had no bound)
	var keep: Array = []
	var size := 0
	var cut := false
	for k in range(tail.size() - 1, -1, -1):
		var e: Dictionary = tail[k]
		var eb := JSON.stringify(e).to_utf8_buffer().size()
		if eb > EVENT_MAX_BYTES:
			e = {"seq": e.get("seq"), "tick": e.get("tick"), "kind": e.get("kind"), "oversized": true, "bytes": eb}
			eb = 200
		if size + eb > ANSWER_MAX_BYTES - 65536:
			cut = true
			break
		size += eb
		keep.push_front(e)
	return {"tick": str(_executed), "events": keep, "last_seq": int(w.get("last", 0)), "oldest_seq": int(w.get("oldest", 1)),
		"truncated": picked.size() > limit or cut, "timeline": _timeline}

func _answer_sub(sub: Dictionary, final: bool) -> bool:
	var page := _events_page(int(sub["seq"]), sub["kinds"], int(sub["limit"]))
	if (page["events"] as Array).is_empty() and int(page["lost"]) == 0 and not final:
		sub["seq"] = int(page["next_seq"])   # events of other kinds are passed once, not scanned again every iteration
		return false
	page["timed_out"] = (page["events"] as Array).is_empty() and int(page["lost"]) == 0
	page["cursor"] = page["next_seq"]
	_events_delivered += (page["events"] as Array).size()
	_ok(String(sub["id"]), page)
	return true

## Pending subscriptions are checked once per iteration, and read the game only when its last event
## sequence passed theirs; with no subscription this costs nothing.
func _check_subs() -> void:
	var now := Time.get_ticks_usec()
	var last := int(_event_window().get("last", -1))
	var keep: Array = []
	if _tick_ran:
		_obs_work_ticks += 1
	for sub in _subs:
		var due := now >= int(sub["deadline_us"])
		if (last > int(sub["seq"]) or last < 0) and _answer_sub(sub, due):
			continue
		if due:
			_answer_sub(sub, true)
			continue
		keep.append(sub)
	_subs = keep

func _runtime_view() -> Dictionary:
	return {"tick": str(_executed), "mode": _mode, "speed": _speed_text(), "frames": str(_frames), "physics_frames": str(_physics_frames),
		"requests": _requests, "malformed": _malformed, "reads": _reads, "reads_deferred": _reads_deferred, "bytes_in": str(_bytes_in), "bytes_out": str(_bytes_out),
		"events_delivered": _events_delivered, "subscriptions": _subs.size(), "deferred_reads_pending": _deferred_reads.size(), "iterations_held_for_reads": _iterations_held_for_reads,
		"trace": {"on": not _trace.is_empty(), "every": int(_trace.get("every", 0)), "rows": (_trace.get("rows", []) as Array).size()},
		"observation_work_ticks": _obs_work_ticks, "pending_inputs": _inputs.size(), "capture_active": not _capture.is_empty(),
		"root_children": root.get_children().map(func(n: Node) -> String: return String(n.name)),
		"runner_us": str(_runner_us), "runner_iterations": str(_runner_iterations), "runner_us_per_iteration": snappedf(float(_runner_us) / maxf(1.0, float(_runner_iterations)), 0.01),
		"node_count": get_node_count(), "static_memory_bytes": str(OS.get_static_memory_usage()), "fps": Engine.get_frames_per_second(),
		"event_window": _event_window() if _adapter != null and _attached_scene != null else {}, "attached": _attached_scene != null, "web": _web,
		"adapter_read_calls": _adapter.read_counts() if _adapter != null and _adapter.has_method("read_counts") else null}

func _probe() -> Dictionary:
	return {
		"frames": str(_frames), "physics_frames": str(_physics_frames), "scene": current_scene.scene_file_path if current_scene else "",
		"node_count": get_node_count(), "fps": Engine.get_frames_per_second(),
		"engine": Engine.get_version_info().string, "display_server": DisplayServer.get_name(),
		"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"user_data_dir": OS.get_user_data_dir(), "requests": _requests, "malformed": _malformed,
		"physics_ticks_per_second": Engine.physics_ticks_per_second, "adapter": _adapter != null, "adapter_error": _adapter_error,
		"mode": _mode, "fixed_fps": _fixed_fps(), "web": _web, "token_held": _token != "", "physics_rate_project": _physics_rate_project,
		"physics_step_api": ClassDB.class_has_method("PhysicsServer2D", "step") or ClassDB.class_has_method("PhysicsServer3D", "step"),
		"max_physics_steps_per_frame": Engine.max_physics_steps_per_frame,
		"hold_actions": _hold_actions,
		"touchscreen": DisplayServer.is_touchscreen_available(),
		"game_scenes": root.get_children().filter(func(n: Node) -> bool: return n.scene_file_path != "").size(),
	}

## observer (Step 23 re-review N4): a look by someone who is not the session's owner — never the tick's evidence, so the
## record of the newest captured tick stays as the owner left it.
func _capture_one(id: String, path: String, observer: bool = false) -> void:
	if _web:
		_err(id, "E_UNSUPPORTED", "capture.frame writes a host file: on the Web use capture.frames (the gateway writes the runner's PNG bytes)")
		return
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
	# the game's own clock at the drawn frame (read after the draw: no tick runs between the draw and here). In realtime it is not
	# the runner's tick: a game such as Corn keeps its own wall-clock accumulator (Step 27)
	var gclock: Variant = str(_adapter.clock()) if _adapter != null and _adapter.has_method("clock") else null
	_ok(id, {"path": path, "to_image": {"world": _xf(root.get_final_transform() * root.get_canvas_transform()), "screen": _xf(root.get_final_transform())}, "sha256": FileAccess.get_sha256(path), "width": img.get_width(), "height": img.get_height(), "frame": str(frame), "tick": str(_executed), "game_clock": gclock,
		"first_capture_of_tick": (false if observer else _first_capture()), "observer": observer, "presentation": _presentation_exact()})   # a single capture counts as the tick's evidence too (Step 10 delta N-4); the verdict rides along (Step 12 review M-1)

## Shutdown frees the scene and waits a few frames before quitting so exit logs no leaks (ADAPTER_CONTRACT §2, T-RUN-EXIT).
func _shutdown(code: int) -> void:
	_state = "closing"
	paused = true                        # the game gets no unobserved frames while the session closes (review L-4)
	if current_scene:
		current_scene.queue_free()
	_adapter = null
	_attached_scene = null
	_quit_at_frame = _frames + 3
	_quit_after_us = Time.get_ticks_usec() + 250000   # and 250 ms (wall-operational): a sound still playing is released by the mixer first
	if code != 0:
		quit(code)

func _ok(id: String, result: Dictionary, full := false) -> void:
	_send({"type": "res", "id": id, "ok": true, "result": result}, full)

func _err(id: String, code: String, message: String) -> void:
	_send({"type": "res", "id": id, "ok": false, "error": {"code": code, "message": message}})

func _event(kind: String, data: Dictionary) -> void:
	_seq += 1
	_send({"type": "evt", "seq": str(_seq), "event": kind, "frame": str(_frames), "data": data})

## Full precision only for checkpoint payloads (Step 12 review L-1): a checkpoint's floats must round-trip
## exactly; every other answer keeps the short form readers compare against the declared grids.
func _send(msg: Dictionary, full := false) -> void:
	if _web:
		if _js_bridge != null:
			_js_bridge.emit(JSON.stringify(msg, "", true, full))
		return
	if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	var buf := (JSON.stringify(msg, "", true, full) + "\n").to_utf8_buffer()
	_bytes_out += buf.size()
	_tcp.put_data(buf)
