extends Node
## Everything the game makes a sound with. Autoload `Audio`: the one global, because
## a sound is the one thing every system emits and none should own.
##
## Adapted from Motorio's Audio.gd, smaller: an event -> sound bank with variations,
## per-event cooldowns and polyphony caps, global priority stealing from a FIXED pool
## of voices, distance attenuation for sounds that happen somewhere in the world, a
## bed with sparse accents, persistent mute/volume, and a browser unlock that waits
## for a real user gesture. Presentation only: sounds follow simulation events and
## never delay or duplicate authoritative state.
##
## Buses are DECLARED in default_bus_layout.tres and never created at runtime: Godot's
## web build does not put buses added while running into the Web Audio graph, so a
## sound played on one is silent with no error (Motorio 2026-10-27).

const Settings = preload("res://scripts/Settings.gd")
const SETTINGS_PATH := Settings.DEFAULT_PATH
const POOL := 14                    # voices that exist, ever
const DIR := "res://assets/audio/"

## event -> the files that make it (one is picked per play, never the same twice in a row)
const BANK := {
	"hit": ["hit_1", "hit_2", "hit_3"], "swing": ["swing_1", "swing_2"], "step": ["step_1", "step_2", "step_3"],
	"drop": ["drop_1", "drop_2"], "pickup": ["pickup_1", "pickup_2", "pickup_3"], "sale": ["sale_1", "sale_2"],
	"key": ["key"], "upgrade": ["upgrade"], "gate": ["gate"], "pop": ["pop_1", "pop_2"],
	"ui_tap": ["ui_tap"], "ui_open": ["ui_open"], "ui_close": ["ui_close"], "leaf": ["leaf_1", "leaf_2"],
	"tool_pitchfork": ["tool_pitchfork"], "tool_knife": ["tool_knife"], "tool_boomerang": ["tool_boomerang"], "tool_grenade": ["tool_grenade"],
	"tool_cannon": ["tool_cannon"], "tool_laser": ["tool_laser"], "tool_airstrike": ["tool_airstrike"], "tool_giant_bomb": ["tool_giant_bomb"],
	"rake": ["rake"], "vacuum": ["vacuum"], "golden_found": ["golden_found"], "golden_pickup": ["golden_pickup"],
}
const BUS_OF := {
	"hit": "Character", "swing": "Character", "step": "Character",
	"drop": "SFX", "pickup": "SFX", "sale": "SFX", "key": "SFX", "pop": "Machine", "gate": "Machine",
	"upgrade": "UI", "ui_tap": "UI", "ui_open": "UI", "ui_close": "UI", "leaf": "Ambient",
	"tool_pitchfork": "Character", "tool_knife": "Character", "tool_boomerang": "Character", "tool_grenade": "Character", "tool_cannon": "Character",
	"tool_laser": "Character", "tool_airstrike": "Character", "tool_giant_bomb": "Character", "rake": "Character", "vacuum": "Character",
	"golden_found": "SFX", "golden_pickup": "SFX",
}
## cooldown (s) between two plays, polyphony cap, priority (higher wins a full pool),
## pitch jitter (+-), level in dB before the bus
const RULES := {
	"hit": {"cd": 0.05, "max": 2, "pri": 30, "pitch": 0.06, "db": -4.0},
	"swing": {"cd": 0.08, "max": 2, "pri": 30, "pitch": 0.05, "db": -8.0},
	"step": {"cd": 0.18, "max": 2, "pri": 10, "pitch": 0.08, "db": -16.0},
	"drop": {"cd": 0.04, "max": 3, "pri": 40, "pitch": 0.05, "db": -6.0},
	"pickup": {"cd": 0.03, "max": 4, "pri": 40, "pitch": 0.04, "db": -7.0},
	"sale": {"cd": 0.06, "max": 3, "pri": 70, "pitch": 0.0, "db": -6.0},
	"key": {"cd": 0.5, "max": 1, "pri": 90, "pitch": 0.0, "db": -3.0},
	"upgrade": {"cd": 0.15, "max": 2, "pri": 80, "pitch": 0.0, "db": -5.0},
	"gate": {"cd": 0.5, "max": 1, "pri": 70, "pitch": 0.0, "db": -4.0},
	"pop": {"cd": 0.03, "max": 4, "pri": 30, "pitch": 0.10, "db": -9.0},
	"ui_tap": {"cd": 0.05, "max": 2, "pri": 100, "pitch": 0.0, "db": -8.0},
	"ui_open": {"cd": 0.1, "max": 1, "pri": 100, "pitch": 0.0, "db": -8.0},
	"ui_close": {"cd": 0.1, "max": 1, "pri": 100, "pitch": 0.0, "db": -8.0},
	"leaf": {"cd": 3.0, "max": 1, "pri": 5, "pitch": 0.1, "db": -14.0},
	# a tool may swing five times a second: the heavy ones overlap themselves once at most, and never crowd out a sale or a golden ear
	"tool_pitchfork": {"cd": 0.08, "max": 2, "pri": 32, "pitch": 0.05, "db": -8.0},
	"tool_knife": {"cd": 0.08, "max": 2, "pri": 32, "pitch": 0.05, "db": -9.0},
	"tool_boomerang": {"cd": 0.10, "max": 2, "pri": 32, "pitch": 0.05, "db": -9.0},
	"tool_grenade": {"cd": 0.12, "max": 2, "pri": 34, "pitch": 0.05, "db": -8.0},
	"tool_cannon": {"cd": 0.14, "max": 2, "pri": 34, "pitch": 0.04, "db": -7.0},
	"tool_laser": {"cd": 0.12, "max": 2, "pri": 34, "pitch": 0.03, "db": -11.0},
	"tool_airstrike": {"cd": 0.20, "max": 2, "pri": 34, "pitch": 0.03, "db": -8.0},
	"tool_giant_bomb": {"cd": 0.25, "max": 2, "pri": 36, "pitch": 0.03, "db": -6.0},
	"rake": {"cd": 0.18, "max": 1, "pri": 28, "pitch": 0.06, "db": -11.0},
	"vacuum": {"cd": 0.24, "max": 1, "pri": 28, "pitch": 0.03, "db": -12.0},
	"golden_found": {"cd": 0.5, "max": 1, "pri": 95, "pitch": 0.0, "db": -4.0},
	"golden_pickup": {"cd": 0.2, "max": 1, "pri": 90, "pitch": 0.0, "db": -5.0},
}
## Sounds that happen somewhere are full volume inside NEAR world units of the
## listener, silent at FAR, and not started at all beyond it.
const NEAR := 4.0
const FAR := 22.0
const BEDS := ["Music", "Ambient", "SFX", "Character", "Machine", "UI"]
const BED_DB := -17.0               # the wind bed: quiet, it is atmosphere not an event
## The mix is budgeted, not limited: every file peaks at ~0.70 (build_sfx.py) and the
## bed at ~0.12, so the loudest the voices can add up to is KNOWN. A new sound that
## would take the sum past BUDGET is turned down to fit, or refused ('headroom') --
## so the output cannot clip however many events arrive. (A master limiter would
## do this too, but Godot's web build plays through browser samples, and bus effects
## do not reach those; the budget does not depend on it.)
const BUDGET := 0.90
const FILE_PEAK := 0.70
const BED_PEAK := 0.12

var unlocked: bool = false          # a real gesture has been seen
var started: bool = false           # the bed has been started (once)
var muted: bool = false
var volume: float = 0.8             # master, 0..1
var listener: Vector2 = Vector2.ZERO
var plays: int = 0                  # accepted plays, ever
var pool_size: int = POOL           # voices in use (a test shrinks it; the pool itself is fixed)
var rejected: Dictionary = {}       # reason -> count (cooldown, cap, far, locked, priority)
var last_by_event: Dictionary = {}  # event -> last variant index
var _streams: Dictionary = {}       # file -> AudioStream
var _voices: Array = []             # AudioStreamPlayer, fixed
var _meta: Array = []               # per voice: {event, pri, t, dist}
var _last_play: Dictionary = {}     # event -> time of the last accepted play
var _rng := RandomNumberGenerator.new()
var _bed: AudioStreamPlayer = null
var _leaf_t: float = 6.0
var _duck: Dictionary = {}          # bus -> {"db": target, "rate": dB/s}
var _bus_db: Dictionary = {}        # bus -> current extra dB (eased)


func _ready() -> void:
	_rng.seed = 20261212
	process_mode = Node.PROCESS_MODE_ALWAYS
	for ev in BANK:
		for f in BANK[ev]:
			_streams[f] = load(DIR + f + ".wav")
	_streams["wind_loop"] = load(DIR + "wind_loop.wav")
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_voices.append(p)
		_meta.append({"event": "", "pri": -1, "t": -10.0, "dist": 0.0, "amp": 0.0})
	for b in BEDS:
		_bus_db[b] = 0.0
	_load_settings()
	_apply_master()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# --- the gesture gate --------------------------------------------------------------------

## Called by Main for every real user input. The first one unlocks audio (browsers
## refuse to sound before it); later ones are free. The bed starts exactly once.
func gesture() -> void:
	if not unlocked:
		unlocked = true
		_web_resume()
	if not started:
		start()


func start() -> void:
	if started:
		return
	started = true
	_bed = AudioStreamPlayer.new()
	_bed.bus = &"Ambient"
	var w: AudioStream = _streams["wind_loop"]
	if w is AudioStreamWAV:
		var wav := (w as AudioStreamWAV).duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
		_bed.stream = wav
	else:
		_bed.stream = w
	_bed.volume_db = BED_DB
	add_child(_bed)
	_bed.play()


## Focus back, tab visible again: make sure the context is running; never restart
## the bed (a second start would double it).
func resume() -> void:
	_web_resume()
	if started and _bed != null and not _bed.playing:
		_bed.play()


func _web_resume() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(){ try { const c = (window.godotAudioContext || (window.GodotAudio && window.GodotAudio.ctx)); if (c && c.state !== 'running') c.resume(); } catch (e) {} })()", true)


# --- playing --------------------------------------------------------------------------------

func _reject(reason: String) -> bool:
	rejected[reason] = int(rejected.get(reason, 0)) + 1
	return false


## A sound with no place (UI, the player's own). Returns true if it was started.
func play(event: String) -> bool:
	return _play(event, 0.0)


## A sound that happens at a world position: attenuated by distance from the
## listener, not started at all past FAR.
func play_at(event: String, world_pos: Vector2) -> bool:
	var d: float = world_pos.distance_to(listener)
	if d >= FAR:
		return _reject("far")
	return _play(event, d)


func _attenuation_db(dist: float) -> float:
	if dist <= NEAR:
		return 0.0
	var t: float = clampf((dist - NEAR) / (FAR - NEAR), 0.0, 1.0)
	return linear_to_db(maxf(1.0 - t, 0.001))


func _play(event: String, dist: float) -> bool:
	if not BANK.has(event):
		return _reject("unknown")
	if not unlocked:
		return _reject("locked")
	var rule: Dictionary = RULES[event]
	var now: float = _now()
	if now - float(_last_play.get(event, -10.0)) < float(rule["cd"]):
		return _reject("cooldown")
	# polyphony: at the cap, a nearer/newer play replaces the farthest voice of this
	# event if it is closer, else it is dropped
	var of_event: Array = []
	var free: int = -1
	for i in pool_size:
		if _voices[i].playing and _meta[i]["event"] == event:
			of_event.append(i)
		if free < 0 and not _voices[i].playing:
			free = i
	var slot: int = -1
	if of_event.size() >= int(rule["max"]):
		var far_i: int = of_event[0]
		for i: int in of_event:
			if float(_meta[i]["dist"]) > float(_meta[far_i]["dist"]):
				far_i = i
		if float(_meta[far_i]["dist"]) > dist:
			slot = far_i
		else:
			return _reject("cap")
	elif free >= 0:
		slot = free
	else:
		# the pool is full: steal the lowest-priority voice if this one outranks it
		var low: int = 0
		for i in pool_size:
			if int(_meta[i]["pri"]) < int(_meta[low]["pri"]) or (int(_meta[i]["pri"]) == int(_meta[low]["pri"]) and float(_meta[i]["t"]) < float(_meta[low]["t"])):
				low = i
		if int(_meta[low]["pri"]) < int(rule["pri"]):
			slot = low
		else:
			return _reject("priority")
	# headroom: the voices sounding now (minus the one being replaced) plus the bed
	var sum: float = _bed_amp()
	for i in pool_size:
		if i != slot and _voices[i].playing:
			sum += float(_meta[i]["amp"])
	var level_db: float = float(rule["db"]) + _attenuation_db(dist)
	var amp: float = FILE_PEAK * db_to_linear(level_db)
	var room: float = BUDGET - sum
	if room < 0.03:
		return _reject("headroom")
	if amp > room:
		level_db += linear_to_db(room / amp)
		amp = room
	# a variant that is not the last one played
	var files: Array = BANK[event]
	var idx: int = _rng.randi() % files.size()
	if files.size() > 1 and idx == int(last_by_event.get(event, -1)):
		idx = (idx + 1) % files.size()
	last_by_event[event] = idx
	var p: AudioStreamPlayer = _voices[slot]
	p.stream = _streams[files[idx]]
	p.bus = StringName(BUS_OF[event])
	p.volume_db = level_db
	p.pitch_scale = 1.0 + _rng.randf_range(-1.0, 1.0) * float(rule["pitch"])
	p.play()
	_meta[slot] = {"event": event, "pri": int(rule["pri"]), "t": now, "dist": dist, "amp": amp}
	_last_play[event] = now
	plays += 1
	return true


## The bed's contribution to the sum (0 until it has started).
func _bed_amp() -> float:
	return BED_PEAK * db_to_linear(BED_DB) if (_bed != null and _bed.playing) else 0.0


## The largest the output could be right now (before the master volume): the
## voices' peaks added up. The tests pin this under BUDGET.
func peak_sum() -> float:
	var sum: float = _bed_amp()
	for i in POOL:
		if _voices[i].playing:
			sum += float(_meta[i]["amp"])
	return sum


## How many voices are sounding right now, optionally for one event.
func active(event: String = "") -> int:
	var n: int = 0
	for i in pool_size:
		if _voices[i].playing and (event == "" or _meta[i]["event"] == event):
			n += 1
	return n


## A new game: every sounding one-shot stops and the duck eases back. Mute, volume and the settings file are not touched.
func stop_voices() -> void:
	for i in POOL:
		if _voices[i].playing:
			_voices[i].stop()
	for bus in _duck.keys():
		_duck[bus] = {"db": 0.0, "rate": 60.0}


# --- mix, mute, volume ------------------------------------------------------------------------

## Ease a bus down (or back) by `db` over `secs`: the menu ducks the world.
func duck(bus: String, db: float, secs: float) -> void:
	_duck[bus] = {"db": db, "rate": absf(db - float(_bus_db.get(bus, 0.0))) / maxf(secs, 0.01)}


func _process(delta: float) -> void:
	for bus in _duck:
		var cur: float = float(_bus_db[bus])
		var tgt: float = float(_duck[bus]["db"])
		var step: float = float(_duck[bus]["rate"]) * delta
		cur = move_toward(cur, tgt, step)
		_bus_db[bus] = cur
		var i: int = AudioServer.get_bus_index(bus)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, cur)
	# sparse accents over the bed: a leaf, now and then, not a loop
	if started and unlocked and not muted:
		_leaf_t -= delta
		if _leaf_t <= 0.0:
			_leaf_t = _rng.randf_range(7.0, 16.0)
			play("leaf")


func set_muted(m: bool) -> void:
	muted = m
	_apply_master()
	_save_settings()


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_apply_master()
	_save_settings()


func _apply_master() -> void:
	var i: int = AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(i, muted)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume, 0.0001)))


func _save_settings() -> void:
	# merge, never overwrite: the language lives in the same file (Settings.write keeps every other key)
	Settings.write("audio", "muted", muted)
	Settings.write("audio", "volume", volume)


func _load_settings() -> void:
	muted = bool(Settings.read("audio", "muted", false))
	volume = clampf(float(Settings.read("audio", "volume", 0.8)), 0.0, 1.0)


func _exit_tree() -> void:
	# stop what is sounding before the engine tears down (a playing stream at exit is
	# a leak warning, and a stuck voice in a browser tab that was navigated away)
	for v: AudioStreamPlayer in _voices:
		v.stop()
	if _bed != null:
		_bed.stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		resume()
