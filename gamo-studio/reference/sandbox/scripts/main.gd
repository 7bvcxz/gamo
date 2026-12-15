extends Node2D
## GAMO Studio reference slice — one level of a tiny game, built in code so every rule is visible.
## Game time is `tick`: one per physics tick, never while held. No wall-clock read, no SceneTree
## pause, no RNG (CLOCK_CONTRACT §6 eligibility). Rules (the frame-loop inventory in
## reference/adapter/studio.json): menu toggle (gesture), modal input gate (player), dash with a
## cooldown (gesture + game-tick timer), coin pickup (Area2D signal -> event -> HUD), focus hold
## (environment), level exit (save + deferred scene change), coin spin (AnimationPlayer, presentation),
## a coin toast that lasts 1.5 s of WALL time (wall-guard; scripts/toast.gd), a level banner that HOLDS
## game time for 0.75 s of wall time when level 2 starts (scripts/banner.gd; the hold Studio must
## enforce), a seeded RNG drawing a sparkle every 60 ticks, and an autosave every 600 ticks (game-time
## cadence). Walls, coins and the exit are drawn so rendered evidence shows the level.

@export var level := 1

const SAVE_PATH := "user://progress.json"
const PREFS_PATH := "user://prefs.cfg"
const ARENA := Rect2(0, 0, 640, 360)
## Studio Step 17: the game's data — coins, blocks, the exit and its price, the player's balance, the landmark's
## asset, the UI strings — is read from the files the game ships with (data/content.json, data/strings.json),
## once per scene when it is built. Studio edits those files (content.apply); a running session keeps the values
## it was built with, so a change takes effect at the next session (restart), never part-way.
const CONTENT_PATH := "res://data/content.json"
const STRINGS_PATH := "res://data/strings.json"
var content: Dictionary = {}
var strings: Dictionary = {}
var level_data: Dictionary = {}
var coin_value := 1
var item_values := {}                # item id -> value (data: items); each coin is worth its item's value (Step 17 review M-3)
var wallet_max := 99                 # Step 18: how many coins the player can carry (data: player.wallet_max); a full wallet leaves a coin where it is
const TARGET_AT := Vector2(560, 180)
const START_AT := Vector2(60, 180)

var tick := 0
var coins := 0
var coins_total := 0
var menu_open := false
var focus_held := false
var changing := false
var events: Array[Dictionary] = []
var event_count := 0
var hud_refreshes := 0
var saves := 0
var dashes_before := 0
var player: CharacterBody2D
var hud: Label
var toast: Label
var banner: Label
var rng := RandomNumberGenerator.new()
var sparkles := 0
var autosaves := 0
var focus_events := 0
var hits := 0
var shots := 0
var marks := 0
var unhandled_pointer_presses := 0  # pointer presses no control took (a tap that ended the banner must not be one: Step 13 delta-3 L1)
# presentation (Step 10): bound to game time unless noted
var notice: Label                   # "DASH!" for NOTICE_TICKS game ticks after a dash (a game-time UI notice)
var notice_left := 0
var sparks: CPUParticles2D          # particles at the exit: fixed seed, processed only on ticks (the tree is paused otherwise)
var pulse: Polygon2D                # the exit's shader pulse: its uniform is set from the game tick (presentation-game)
var free_glow: Polygon2D            # a TIME-based glow on the target: engine time (presentation-free), hidden unless shown on purpose
var sfx: AudioStreamPlayer          # coin and dash sounds: the trigger is game time (an "sfx" event), playback wall time
var sfx_played := 0
var music: AudioStreamPlayer        # a quiet loop: playback is wall time (TIME_DOMAINS §4), muted by Studio unless at real time
var loader: Node                    # the background job that loads the next level (scripts/loader.gd)
var dash_button: Button              # the on-screen DASH button (Step 13: mouse and touch are the keyboard's equals)
var beacon: AnimatedSprite2D         # a moving landmark (Step 14): a textured sprite whose place and frame follow the tick
var beacon_anchor := Vector2(6, 6)   # the texel on the landmark's place (content landmark.anchor; the cell's centre by default)
## Drawn facing the other way (Step 16 delta N1, a test control): "anchor" flips the landmark about its anchor, as a game
## that turns its sprite should; "cell" flips it inside its cell, so an off-centre anchor jumps (the H-001 symptom)
var beacon_mirror := ""
var built_at_tick := 0              # the tick this level's scene was built at: presentation phases count from it
var last_load_polls := 0            # how many frames the previous level's threaded load took (wall, never game state)
var fade_tween: Tween               # an idle-process tween: the notice fades over 30 ticks (presentation-game, Step 10 review H-3)
var spin_tween: Tween               # a physics-process tween: the pulse quad turns (presentation-game)
const NOTICE_TICKS := 30

func _ready() -> void:
	_ensure_actions()
	if Engine.has_meta("studio_ref_handoff"):
		var hand: Dictionary = Engine.get_meta("studio_ref_handoff")
		tick = int(hand["tick"])
		coins = int(hand["coins"])
		dashes_before = int(hand["dashes"])
		saves = int(hand["saves"])
		event_count = int(hand["event_count"])
		sparkles = int(hand["sparkles"])
		autosaves = int(hand["autosaves"])
		hits = int(hand["hits"])
		shots = int(hand["shots"])
		marks = int(hand["marks"])
		for e: Dictionary in hand["events"]:
			events.append(e)
		rng.seed = int(hand["rng_seed"])
		rng.state = int(hand["rng_state"])
		Engine.remove_meta("studio_ref_handoff")
		last_load_polls = int(Engine.get_meta("studio_ref_load_polls", 0))   # the loader's polls (wall), shown in the wall projection
	else:
		rng.seed = 20261214                # seeded: the same draws in every mode and at every speed
	built_at_tick = tick
	_load_content()
	_build()
	if level > 1:
		_begin_banner()

func _ensure_actions() -> void:
	var keys := {"move_left": KEY_LEFT, "move_right": KEY_RIGHT, "move_up": KEY_UP, "move_down": KEY_DOWN, "dash": KEY_SPACE, "menu": KEY_ESCAPE, "fire": KEY_F, "mark": KEY_M}
	for action: String in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
			var ev := InputEventKey.new()
			ev.physical_keycode = keys[action]
			InputMap.action_add_event(action, ev)

static func read_json(path: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not v is Dictionary:
		push_error("reference: %s is missing or is not a JSON object" % path)
		return {}
	return v

func _load_content() -> void:
	content = read_json(CONTENT_PATH)
	strings = read_json(STRINGS_PATH).get("strings", {})
	for l: Dictionary in content.get("levels", []):
		if int(l.get("level", 0)) == level:
			level_data = l
	if level_data.is_empty():
		push_error("reference: %s has no level %d" % [CONTENT_PATH, level])
	wallet_max = int(content.get("player", {}).get("wallet_max", wallet_max))
	for it: Dictionary in content.get("items", []):
		item_values[String(it.get("id", ""))] = int(it.get("value", 1))
		if String(it.get("id", "")) == "coin":
			coin_value = int(it.get("value", 1))

func _v2(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))

func _blocks() -> Array:
	var out: Array = []
	for b: Dictionary in level_data.get("blocks", []):
		var r: Array = b["rect"]
		out.append(Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])))
	return out

func _coin_positions() -> Array:
	var out: Array = []
	for c: Dictionary in level_data.get("coins", []):
		out.append(_v2(c["at"]))
	return out

## What a coin is worth: the value of its item (data: a level's coins name their item; Step 17 review M-3).
func coin_worth(coin_name: String) -> int:
	var i := int(coin_name.trim_prefix("Coin"))
	var cs: Array = level_data.get("coins", [])
	if coin_name.begins_with("Coin") and i >= 0 and i < cs.size():
		return int(item_values.get(String((cs[i] as Dictionary).get("item", "coin")), coin_value))
	return coin_value

## Where the exit leads: the scene of the level its `next` names (data; Step 17 review M-3: it was a constant).
func next_scene() -> String:
	var nv: Variant = (level_data.get("exit", {}) as Dictionary).get("next", null)
	var nxt := "" if nv == null else String(nv)   # a missing next is said and leads to the first level (Step 17 delta N-2)
	for l: Dictionary in content.get("levels", []):
		if String(l.get("id", "")) == nxt:
			return String(l.get("scene", "res://main.tscn"))
	push_error("reference: the exit leads to %s, which no level is" % nxt)
	return "res://main.tscn"

func exit_at() -> Vector2:
	return _v2(level_data["exit"]["at"])

func exit_size() -> Vector2:
	return _v2(level_data["exit"]["size"])

func text(key: String, fallback: String) -> String:
	return String(strings.get(key, fallback))

func _build() -> void:
	var walls := [Rect2(0, 0, 640, 10), Rect2(0, 350, 640, 10), Rect2(0, 0, 10, 360), Rect2(630, 0, 10, 360)]
	walls.append_array(_blocks())
	for r: Rect2 in walls:
		var body := StaticBody2D.new()
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = r.size
		shape.shape = rect
		body.position = r.position + r.size / 2.0
		body.add_child(shape)
		add_child(body)
	for pos: Vector2 in _coin_positions():
		spawn_coin("Coin%d" % coins_total, pos)
		coins_total += 1
	var target := Area2D.new()          # a thin strip only bullets hit (Step 09: fast projectiles)
	target.name = "Target"
	target.position = TARGET_AT
	target.collision_layer = 0
	target.collision_mask = 2
	var ts := CollisionShape2D.new()
	var tr := RectangleShape2D.new()
	tr.size = Vector2(8, 340)
	ts.shape = tr
	target.add_child(ts)
	target.area_entered.connect(_on_target_hit)
	add_child(target)
	var exit := Area2D.new()
	exit.name = "Exit"
	exit.position = exit_at()
	var es := CollisionShape2D.new()
	var er := RectangleShape2D.new()
	er.size = exit_size()
	es.shape = er
	exit.add_child(es)
	exit.body_entered.connect(_on_exit)
	add_child(exit)
	_build_presentation()
	player = preload("res://scripts/player.gd").new()
	player.name = "Player"
	player.main = self
	player.configure(content.get("player", {}))
	player.position = START_AT
	player.dashes = dashes_before
	add_child(player)
	var layer := CanvasLayer.new()
	hud = Label.new()
	hud.position = Vector2(14, 12)
	layer.add_child(hud)
	# an on-screen DASH button (touch and mouse players): it presses the same action the keyboard does
	dash_button = Button.new()
	dash_button.name = "DashButton"
	dash_button.text = text("dash_button", "DASH")
	dash_button.position = Vector2(560, 306)
	dash_button.size = Vector2(70, 44)
	dash_button.focus_mode = Control.FOCUS_NONE
	dash_button.button_down.connect(_on_dash_button_down)
	dash_button.button_up.connect(_on_dash_button_up)
	layer.add_child(dash_button)
	toast = preload("res://scripts/toast.gd").new()
	toast.name = "Toast"
	toast.main = self
	toast.position = Vector2(14, 36)
	layer.add_child(toast)
	notice = Label.new()
	notice.name = "Notice"
	notice.position = Vector2(280, 300)
	notice.text = text("dash_notice", "DASH!")
	notice.visible = false
	layer.add_child(notice)
	banner = preload("res://scripts/banner.gd").new()
	banner.name = "Banner"
	banner.main = self
	banner.position = Vector2(270, 160)
	layer.add_child(banner)
	add_child(layer)
	queue_redraw()
	_refresh_hud()

func _spin_player() -> AnimationPlayer:
	var anim := Animation.new()
	anim.length = 1.0
	anim.loop_mode = Animation.LOOP_LINEAR
	var t := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t, NodePath(".:rotation"))   # relative to the AnimationPlayer's root node (the coin)
	anim.track_insert_key(t, 0.0, 0.0)
	anim.track_insert_key(t, 1.0, TAU)
	var lib := AnimationLibrary.new()
	lib.add_animation("spin", anim)
	var ap := AnimationPlayer.new()
	ap.name = "Spin"
	ap.add_animation_library("", lib)
	ap.autoplay = "spin"
	return ap

## Presentation consumers (Step 10, TIME_DOMAINS.md §2): particles and an AnimationPlayer advance with
## the tree's frames, which under engine-fixed-step are exactly the ticks; the exit pulse reads the game
## tick through a shader uniform; the free glow uses shader TIME (engine time) and is the control.
func _build_presentation() -> void:
	# the field: a flat strip on a canvas layer below the game, under the landmark's path (Step 14 review M2: a Control
	# drawn BELOW a sprite must not be reported as covering it). A strip, not the whole screen: a full-screen fill cost
	# a third of the rendered tick rate under software GL (Step 14 delta N0)
	var field_layer := CanvasLayer.new()
	field_layer.name = "FieldLayer"
	field_layer.layer = -1
	var field := ColorRect.new()
	field.name = "Field"
	field.color = Color(0.09, 0.1, 0.12)
	field.position = Vector2(0, 318)
	field.size = Vector2(640, 20)
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field_layer.add_child(field)
	add_child(field_layer)
	sparks = CPUParticles2D.new()
	sparks.name = "Sparks"
	sparks.position = exit_at()
	sparks.amount = 16
	sparks.lifetime = 1.0
	sparks.use_fixed_seed = true
	sparks.seed = 1234
	sparks.direction = Vector2.UP
	sparks.spread = 45.0
	sparks.initial_velocity_min = 30.0
	sparks.initial_velocity_max = 60.0
	sparks.gravity = Vector2(0, 40)
	sparks.color = Color(0.5, 1.0, 0.6)
	sparks.emitting = true
	add_child(sparks)
	pulse = _quad(exit_at(), Vector2(28, 70), "shader_type canvas_item;\nuniform float game_time = 0.0;\nvoid fragment() { COLOR = vec4(0.4, 1.0, 0.5, 0.25 + 0.25 * sin(game_time * 6.0)); }\n")
	pulse.name = "Pulse"
	(pulse.material as ShaderMaterial).set_shader_parameter("game_time", 0.0)
	add_child(pulse)
	_build_free_glow()
	_build_beacon()
	sfx = AudioStreamPlayer.new()
	sfx.name = "Sfx"
	sfx.max_polyphony = 4
	sfx.stream = _beep()
	add_child(sfx)
	music = AudioStreamPlayer.new()
	music.name = "Music"
	music.volume_db = -30.0
	music.stream = _loop()
	add_child(music)                    # starts at the first dash (a game event), so a run without input quits with nothing playing
	loader = preload("res://scripts/loader.gd").new()
	loader.name = "Loader"
	loader.main = self
	add_child(loader)
	spin_tween = create_tween().set_loops()
	spin_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	spin_tween.tween_property(pulse, "rotation", TAU, 2.0).from(0.0)

## The landmark (Studio Step 14): a 12x12 sprite from res://assets/beacon.png (two frames of a 24x12 atlas)
## crossing the bottom of the screen at 3 px a tick; it passes under the DASH button (a UI layer above it).
## Its place and frame are presentation drawn from the tick, so a capture can be checked pixel by pixel.
const BEACON_Y := 328.0
func beacon_at(t: int) -> Vector2:
	return Vector2(20.0 + float((t * 3) % 600), BEACON_Y)

func beacon_frame(t: int) -> int:
	return (t / 15) % 2

func _build_beacon() -> void:
	var mark: Dictionary = content.get("landmark", {})
	var tex: Texture2D = load(String(mark.get("asset", "res://assets/beacon.png")))
	beacon_tex = tex
	var frames := SpriteFrames.new()
	frames.add_animation("blink")
	for i in int(mark.get("frames", 2)):
		var a := AtlasTexture.new()
		a.atlas = tex
		a.region = Rect2(12 * i, 0, 12, 12)
		frames.add_frame("blink", a)
	frames.set_animation_speed("blink", 0.0)
	var anc: Variant = mark.get("anchor", null)
	if anc is Array and (anc as Array).size() == 2:
		beacon_anchor = Vector2(float(anc[0]), float(anc[1]))
	beacon = AnimatedSprite2D.new()
	beacon.name = "Beacon"
	beacon.sprite_frames = frames
	beacon.animation = "blink"
	beacon.centered = false             # the anchor texel lands on the landmark's place (for the default, as centred)
	_place_beacon()
	add_child(beacon)

## The test controls draw it other ways (Step 16 deltas): mirrored by flip_h about the anchor ("anchor") or inside its
## cell ("cell"), mirrored by a negative x scale ("scale"), or as a Sprite2D animated by its region ("region").
var beacon_tex: Texture2D = null
var beacon_region: Sprite2D = null

func _place_beacon() -> void:
	if beacon:
		beacon.position = beacon_at(tick)
		beacon.frame = beacon_frame(tick)
		beacon.flip_h = beacon_mirror == "anchor" or beacon_mirror == "cell"
		beacon.scale = Vector2(-1.0 if beacon_mirror == "scale" else 1.0, 1.0)   # x axis pointing left: the anchor stays put
		var ax := beacon_anchor.x
		if beacon_mirror == "anchor":
			ax = 12.0 - beacon_anchor.x      # mirrored about the anchor: the anchor stays on the place
		beacon.offset = -Vector2(ax, beacon_anchor.y)
		beacon.visible = beacon_mirror != "region"
		if beacon_mirror == "region" and beacon_region == null:
			beacon_region = Sprite2D.new()
			beacon_region.name = "BeaconRegion"
			beacon_region.texture = beacon_tex
			beacon_region.region_enabled = true
			beacon_region.centered = false
			add_child(beacon_region)
		if beacon_region:
			beacon_region.visible = beacon_mirror == "region"
			beacon_region.position = beacon_at(tick)
			beacon_region.region_rect = Rect2(12 * beacon_frame(tick), 0, 12, 12)
			beacon_region.offset = -beacon_anchor

## The control: a glow on shader TIME (engine time, presentation-free), hidden unless shown on purpose.
func _build_free_glow() -> void:
	free_glow = _quad(TARGET_AT, Vector2(16, 340), "shader_type canvas_item;\nvoid fragment() { COLOR = vec4(1.0, 0.4, 0.4, 0.3 + 0.3 * sin(TIME * 5.0)); }\n")
	free_glow.name = "FreeGlow"
	free_glow.visible = false
	add_child(free_glow)

## A 2-second quiet looping tone (no asset files in the reference).
func _loop() -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 11025
	var n := 22050
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(2000.0 * sin(TAU * 220.0 * float(i) / 11025.0)))
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w

func _quad(at: Vector2, size: Vector2, code: String) -> Polygon2D:
	var q := Polygon2D.new()
	q.position = at
	q.polygon = PackedVector2Array([-size / 2.0, Vector2(size.x / 2.0, -size.y / 2.0), size / 2.0, Vector2(-size.x / 2.0, size.y / 2.0)])
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	q.material = m
	return q

## A 60 ms beep made in code (no asset files in the reference).
func _beep() -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	var n := 1323
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(8000.0 * sin(TAU * 880.0 * float(i) / 22050.0)))
	w.data = data
	return w

## A sound for a game event: the trigger is recorded at the game tick; Studio's audio policy decides
## whether it is heard (TIME_DOMAINS.md §4).
func play_sfx(sound: String) -> void:
	sfx_played += 1
	sfx.play()
	_event("sfx", {"sound": sound})

func _draw() -> void:
	var walls := [Rect2(0, 0, 640, 10), Rect2(0, 350, 640, 10), Rect2(0, 0, 10, 360), Rect2(630, 0, 10, 360)]
	walls.append_array(_blocks())
	for r: Rect2 in walls:
		draw_rect(r, Color(0.3, 0.45, 0.7))
	draw_rect(Rect2(exit_at() - exit_size() / 2.0, exit_size()), Color(0.3, 0.8, 0.4))
	draw_rect(Rect2(TARGET_AT - Vector2(4, 170), Vector2(8, 340)), Color(0.8, 0.3, 0.3, 0.6))

func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE and music != null:
		# the loop is still playing when the game quits: release it here, or the mixer holds its playback
		# past exit and Godot reports it leaked (a quit at any frame, e.g. --quit-after)
		music.stop()
		music.stream = null
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		focus_held = true
		focus_events += 1
		_event("focus", {"held": true})
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		focus_held = false
		focus_events += 1
		_event("focus", {"held": false})

## An event-driven rule (most gamo games handle input in callbacks, not by polling): each "mark"
## press counts once, stamped with the game tick it arrived at (Step 07 delta N-1).
func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed():
		unhandled_pointer_presses += 1
	if event.is_action_pressed("mark") and not event.is_echo():
		marks += 1
		_event("mark", {"marks": marks})

## The level banner holds game time in wall time: the game pauses its tree, the banner (which runs
## while paused) ends the hold. A declared hold (studio.json hold_reasons "banner").
func _begin_banner() -> void:
	banner.begin("LEVEL %d" % level)
	get_tree().paused = true
	_event("banner", {"holding": true})

func banner_done() -> void:
	get_tree().paused = false
	_event("banner", {"holding": false})

func _physics_process(_delta: float) -> void:
	if focus_held or changing:
		return                          # the world waits while the next level loads (a background job): no tick is lost in the hand-off
	tick += 1
	_place_beacon()
	if pulse:
		(pulse.material as ShaderMaterial).set_shader_parameter("game_time", float(tick) / 60.0)
	if notice_left > 0:
		notice_left -= 1
		notice.visible = notice_left > 0
	if tick % 60 == 0 and rng.randi_range(0, 3) == 0:
		sparkles += 1
		_event("sparkle", {"sparkles": sparkles})
	if tick % 600 == 0:
		_autosave()
	if Input.is_action_just_pressed("menu"):
		menu_open = not menu_open
		_event("menu", {"open": menu_open})
		_write_prefs()
		_refresh_hud()

func event(kind: String, data: Dictionary) -> void:
	_event(kind, data)
	if kind == "dash":
		notice_left = NOTICE_TICKS
		notice.visible = true
		notice.modulate.a = 1.0
		if fade_tween:
			fade_tween.kill()
		fade_tween = create_tween()           # idle process: one step per frame, i.e. per tick under engine-fixed-step
		fade_tween.tween_property(notice, "modulate:a", 0.0, float(NOTICE_TICKS) / 60.0)
		play_sfx("dash")
		if not music.playing:
			music.play()

func _event(kind: String, data: Dictionary) -> void:
	event_count += 1
	events.append({"tick": tick, "kind": kind, "data": data})
	if events.size() > 256:
		events.pop_front()

func _on_coin(_body: Node2D, coin: Area2D) -> void:
	if not is_instance_valid(coin) or coin.is_queued_for_deletion():
		return
	var worth := coin_worth(String(coin.name))
	if coins + worth > wallet_max:
		# a full wallet: the coin stays, once per touch (Step 18 full-inventory scenario)
		_event("wallet_full", {"name": String(coin.name), "coins": coins, "wallet_max": wallet_max})
		return
	coins += worth
	_event("coin", {"name": String(coin.name), "coins": coins})
	play_sfx("coin")
	coin.queue_free()
	_refresh_hud()
	toast.show_toast(text("coin_toast", "+1 coin"))

func _on_exit(_body: Node2D) -> void:
	if changing or coins < _coins_needed():
		return
	changing = true
	_save()
	_event("exit", {"level": level})
	Engine.set_meta("studio_ref_handoff", {"tick": tick, "coins": coins, "dashes": player.dashes, "saves": saves, "event_count": event_count,
		"sparkles": sparkles, "autosaves": autosaves, "rng_seed": rng.seed, "rng_state": rng.state, "hits": hits, "shots": shots, "marks": marks,
		"events": events.duplicate(true)})     # the event history continues across the reload (evidence spans scenes)
	loader.begin(next_scene())   # a background job: the scene changes when the load is done

## The player fired: a bullet starts at the player and flies right (a rule: a projectile is game state).
func fire(at: Vector2) -> void:
	shots += 1
	spawn_bullet("Bullet%d" % shots, at)
	_event("fire", {"shots": shots, "x": snappedf(at.x, 0.01)})

func _on_dash_button_down() -> void:
	Input.action_press("dash")

func _on_dash_button_up() -> void:
	Input.action_release("dash")

func spawn_coin(n: String, at: Vector2) -> void:
	var coin := Area2D.new()
	coin.name = n
	coin.position = at
	var cs := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	cs.shape = circle
	coin.add_child(cs)
	var gem := Polygon2D.new()       # visible, and turned by the spin animation (rendered evidence)
	gem.polygon = PackedVector2Array([Vector2(-8, 0), Vector2(0, -10), Vector2(8, 0), Vector2(0, 10)])
	gem.color = Color(1.0, 0.85, 0.2)
	coin.add_child(gem)
	coin.body_entered.connect(_on_coin.bind(coin))
	coin.add_child(_spin_player())
	add_child(coin)

func spawn_bullet(n: String, at: Vector2) -> void:
	var b := preload("res://scripts/bullet.gd").new()
	b.name = n
	b.position = at
	add_child(b)

## Restoring a checkpoint (Studio Step 12): everything drawn from the game clock is put where it would be
## after `tick` — coin spins, the pulse turn and uniform, the notice fade. Particles cannot be set to a past
## simulation state (no engine API); they restart, as if emitting since the level began.
func restore_presentation() -> void:
	_place_beacon()
	var elapsed := float(tick - built_at_tick) / 60.0
	for c in get_children():
		if String(c.name).begins_with("Coin") and c.has_node("Spin"):
			var ap := c.get_node("Spin") as AnimationPlayer
			ap.play("spin")
			ap.seek(fmod(elapsed, 1.0), true)
	if spin_tween:
		spin_tween.kill()
	spin_tween = create_tween().set_loops()
	spin_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	spin_tween.tween_property(pulse, "rotation", TAU, 2.0).from(0.0)
	spin_tween.custom_step(fmod(elapsed, 2.0))
	(pulse.material as ShaderMaterial).set_shader_parameter("game_time", float(tick) / 60.0)
	if fade_tween:
		fade_tween.kill()
	notice.visible = notice_left > 0
	var alpha := maxf(0.0, float(notice_left - 1) / float(NOTICE_TICKS))
	notice.modulate.a = alpha
	if alpha > 0.0:
		fade_tween = create_tween()
		fade_tween.tween_property(notice, "modulate:a", 0.0, alpha * float(NOTICE_TICKS) / 60.0)
	sparks.preprocess = elapsed
	sparks.restart()

## The areas a collision object overlaps right now, by geometry (a physics query on the current transforms).
## An enter signal is delivered at the start of the next physics step, so a contact made in the tick just run
## shows here before the area's own list has it (Studio Step 12: such a pending signal cannot be checkpointed).
func overlapping_now(node: CollisionObject2D, mask: int = 0xFFFFFFFF) -> Array:
	var out: Array = []
	var space := get_world_2d().direct_space_state
	for owner_id in node.get_shape_owners():
		for i in node.shape_owner_get_shape_count(owner_id):
			var q := PhysicsShapeQueryParameters2D.new()
			q.shape = node.shape_owner_get_shape(owner_id, i)
			q.transform = node.global_transform * node.shape_owner_get_transform(owner_id)
			q.collide_with_areas = true
			q.collide_with_bodies = false
			q.collision_mask = mask
			q.exclude = [node.get_rid()]
			for hit: Dictionary in space.intersect_shape(q, 32):
				var c: Object = hit["collider"]
				if c is Node and not (c as Node).is_queued_for_deletion():
					out.append(String((c as Node).name))
	return out

## A level restored through the hand-off starts its "LEVEL n" banner; the checkpoint was taken after it.
func end_banner_now() -> void:
	banner.holding = false
	banner.visible = false
	get_tree().paused = false

func _on_target_hit(area: Area2D) -> void:
	if not is_instance_valid(area) or area.is_queued_for_deletion():
		return
	hits += 1
	_event("hit", {"hits": hits, "x": snappedf(area.position.x, 0.01)})
	area.queue_free()

## The exit's price (content: levels[].exit.price_coins, counted over the run): the exit opens at that many coins.
func _coins_needed() -> int:
	return int(level_data["exit"]["price_coins"])

func _save() -> void:
	saves += 1
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"level": level, "tick": tick, "coins": coins, "saves": saves}))
		f.close()

## Autosave on a game-time cadence (every 600 ticks: CLOCK §8 — at 20x, 20 times the writes per wall second).
func _autosave() -> void:
	autosaves += 1
	var f := FileAccess.open("user://autosave.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"level": level, "tick": tick, "coins": coins}))
		f.close()

## The player's preference (Step 12 review L-8): the game remembers how often the menu was opened in
## user://prefs.cfg. It is a setting, not progress: a checkpoint never contains it, a rewind never undoes it.
func _write_prefs() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PREFS_PATH)
	cfg.set_value("ui", "menu_toggles", int(cfg.get_value("ui", "menu_toggles", 0)) + 1)
	cfg.save(PREFS_PATH)

func _refresh_hud() -> void:
	hud_refreshes += 1
	if hud:
		hud.text = "level %d   coins %d   tick %d%s" % [level, coins, tick, "   MENU" if menu_open else ""]
