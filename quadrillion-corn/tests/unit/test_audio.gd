extends SceneTree
## The audio manager's rules, headless (the Dummy audio driver): declared buses,
## the gesture gate, cooldowns, polyphony caps, the farthest voice giving way,
## priority stealing from a fixed pool, variation without repeats, distance
## attenuation, persistent mute/volume, ducking, a stress run that must not grow.
const Kit = preload("res://tests/kit.gd")
const AudioLib = preload("res://scripts/Audio.gd")

const POOL_FULL := 14

func _initialize() -> void:
	_run()

func _run() -> void:
	var k := Kit.new("test_audio")
	# a private manager so a test never depends on the autoload's state
	var a: Node = AudioLib.new()
	root.add_child(a)
	await process_frame
	# --- buses are declared, never created ---------------------------------------------
	for b in ["Master", "Music", "Ambient", "SFX", "Character", "Machine", "UI"]:
		k.ok(AudioServer.get_bus_index(b) >= 0, "bus %s is declared in default_bus_layout.tres" % b)
	var bus_count: int = AudioServer.bus_count
	k.eq(bus_count, 7, "exactly the seven declared buses exist")
	for ev in a.BANK:
		k.ok(a.BUS_OF.has(ev) and AudioServer.get_bus_index(a.BUS_OF[ev]) >= 0, "event %s plays on a declared bus" % ev)
		k.ok(a.RULES.has(ev), "event %s has a rule" % ev)
		for f in a.BANK[ev]:
			k.ok(ResourceLoader.exists("res://assets/audio/%s.wav" % f), "%s.wav exists" % f)
	# --- the gesture gate -------------------------------------------------------------------
	k.ok(not a.play("ui_tap"), "before a real gesture nothing sounds")
	k.eq(int(a.rejected.get("locked", 0)), 1, "the refusal is counted as 'locked'")
	var children0: int = a.get_child_count()
	a.gesture()
	k.ok(a.unlocked and a.started, "a gesture unlocks and starts the bed")
	var children1: int = a.get_child_count()
	a.gesture()
	a.gesture()
	k.eq(a.get_child_count(), children1, "later gestures do not start the bed again")
	k.eq(children1, children0 + 1, "the bed is one player")
	a.resume()
	k.eq(a.get_child_count(), children1, "resume does not add a second bed")
	# --- cooldown ---------------------------------------------------------------------------
	a._last_play.clear()
	k.ok(a.play("ui_tap"), "the first tap sounds")
	k.ok(not a.play("ui_tap"), "an immediate second tap is held by the cooldown")
	k.ok(int(a.rejected.get("cooldown", 0)) >= 1, "counted as 'cooldown'")
	# --- polyphony cap and the farthest voice giving way -------------------------------------
	a.listener = Vector2.ZERO
	for i in 4:
		a._last_play.clear()
		k.ok(a.play_at("pickup", Vector2(18.0, 0.0)), "pickup %d (far) sounds" % i)
	k.eq(a.active("pickup"), 4, "pickup is capped at 4 voices")
	a._last_play.clear()
	k.ok(a.play_at("pickup", Vector2(2.0, 0.0)), "a nearer pickup replaces the farthest voice")
	k.eq(a.active("pickup"), 4, "still 4 voices")
	a._last_play.clear()
	k.ok(not a.play_at("pickup", Vector2(21.0, 0.0)), "a pickup farther than every sounding one is dropped")
	k.ok(int(a.rejected.get("cap", 0)) >= 1, "counted as 'cap'")
	# --- distance ----------------------------------------------------------------------------
	k.ok(not a.play_at("drop", Vector2(a.FAR + 1.0, 0.0)), "beyond FAR a sound is not started")
	k.ok(int(a.rejected.get("far", 0)) >= 1, "counted as 'far'")
	k.near(a._attenuation_db(a.NEAR), 0.0, 0.001, "inside NEAR there is no attenuation")
	k.ok(a._attenuation_db((a.NEAR + a.FAR) * 0.5) < -3.0, "halfway it is clearly quieter")
	k.ok(a._attenuation_db(a.FAR - 0.1) < a._attenuation_db((a.NEAR + a.FAR) * 0.5), "and monotonically quieter toward FAR")
	# --- priority stealing from a fixed pool ----------------------------------------------------
	var b2: Node = AudioLib.new()
	root.add_child(b2)
	await process_frame
	b2.gesture()
	# the pool is a count of voices; shrink what is in use to four so it can fill
	b2.pool_size = 4
	for f in [["step", 2], ["leaf", 1], ["hit", 1]]:
		for i in int(f[1]):
			b2._last_play.clear()
			b2.play(f[0])
	k.eq(b2.active(), 4, "the (shrunk) pool is full (%d)" % b2.active())
	b2._last_play.clear()
	k.ok(b2.play("key"), "a high-priority key steals a voice from the full pool")
	k.eq(b2.active(), 4, "stealing keeps the pool full, not larger")
	k.ok(b2._meta[0]["event"] == "key" or b2._meta[1]["event"] == "key" or b2._meta[2]["event"] == "key" or b2._meta[3]["event"] == "key", "the key took a voice")
	b2._last_play.clear()
	k.ok(not b2.play("step"), "a low-priority step does not steal from a full pool")
	k.ok(int(b2.rejected.get("priority", 0)) + int(b2.rejected.get("cap", 0)) >= 1, "the refusal is counted")
	# --- headroom: a sound that would clip is turned down or refused ----------------------
	var hr: Node = AudioLib.new()
	root.add_child(hr)
	await process_frame
	hr.gesture()
	hr._last_play.clear()
	hr.play("key")
	var one: float = hr.peak_sum()
	k.ok(one > 0.3 and one < hr.BUDGET, "one key is well inside the budget (%.2f)" % one)
	var before_key: float = hr._voices[0].volume_db
	for ev in ["sale", "upgrade", "gate", "hit", "pop", "drop", "pickup", "swing"]:
		hr._last_play.clear()
		hr.play(ev)
		k.ok(hr.peak_sum() <= hr.BUDGET + 0.0001, "after %s the voices still add up to <= the budget (%.3f)" % [ev, hr.peak_sum()])
	k.ok(int(hr.rejected.get("headroom", 0)) >= 1, "a pile of loud sounds hits the budget and is refused ('headroom')")
	hr.pool_size = POOL_FULL
	for n2: Node in [hr]:
		for v: AudioStreamPlayer in n2._voices:
			v.stop()
		if n2._bed != null:
			n2._bed.stop()
		n2.queue_free()
	# --- variation: never the same sample twice in a row ------------------------------------------
	var c: Node = AudioLib.new()
	root.add_child(c)
	await process_frame
	c.gesture()
	var prev: int = -1
	var repeats: int = 0
	var played: int = 0
	for i in 80:
		c._last_play.clear()
		for v: AudioStreamPlayer in c._voices:
			v.stop()                 # let the last one finish: the cap is not what is under test
		if not c.play("hit"):
			continue
		played += 1
		var idx: int = int(c.last_by_event["hit"])
		if idx == prev:
			repeats += 1
		prev = idx
	k.ok(played >= 20, "enough hits sounded to judge (%d)" % played)
	k.eq(repeats, 0, "%d hits: no variant is struck twice in a row" % played)
	# --- mute and volume persist -----------------------------------------------------------------------
	var saved_volume: float = a.volume
	var saved_muted: bool = a.muted
	a.set_volume(0.4)
	a.set_muted(true)
	var d: Node = AudioLib.new()
	d._load_settings()
	k.near(d.volume, 0.4, 0.0001, "the volume is read back from the settings file")
	k.ok(d.muted, "mute is read back")
	k.ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "mute reaches the Master bus")
	a.set_volume(7.0)
	k.near(a.volume, 1.0, 0.0001, "volume is clamped to 1")
	a.set_volume(-3.0)
	k.near(a.volume, 0.0, 0.0001, "volume is clamped to 0")
	d.free()
	# restore: a test that saves settings must leave them as it found them (AGENTS lesson)
	a.set_volume(saved_volume)
	a.set_muted(saved_muted)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(a.SETTINGS_PATH))
	# --- ducking eases ----------------------------------------------------------------------------------
	a.duck("Ambient", -12.0, 0.2)
	for i in 30:
		a._process(0.05)
	k.near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambient")), -12.0, 0.01, "a duck reaches its target")
	a.duck("Ambient", 0.0, 0.2)
	for i in 30:
		a._process(0.05)
	k.near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambient")), 0.0, 0.01, "and comes back")
	# --- stress: 6000 plays must not grow anything or exceed a cap ----------------------------------------
	var s: Node = AudioLib.new()
	root.add_child(s)
	await process_frame
	s.gesture()
	var kids: int = s.get_child_count()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var events: Array = s.BANK.keys()
	var worst_active: int = 0
	var worst_sum: float = 0.0
	var cap_broken: String = ""
	for i in 6000:
		var ev: String = events[rng.randi() % events.size()]
		if i % 2 == 0:
			s._last_play.clear()
		s.play_at(ev, Vector2(rng.randf_range(-25.0, 25.0), rng.randf_range(-25.0, 25.0)))
		worst_active = maxi(worst_active, s.active())
		worst_sum = maxf(worst_sum, s.peak_sum())
		if s.active(ev) > int(s.RULES[ev]["max"]):
			cap_broken = ev
	k.ok(worst_active <= s.POOL, "6000 plays: never more than POOL voices (%d)" % worst_active)
	k.eq(cap_broken, "", "6000 plays: no event ever exceeded its own cap")
	k.ok(worst_sum <= s.BUDGET + 0.0001, "6000 plays: the voices can never add up past the budget (worst %.3f <= %.2f): no clipping" % [worst_sum, s.BUDGET])
	k.eq(s.get_child_count(), kids, "6000 plays: no node was created")
	k.eq(AudioServer.bus_count, bus_count, "6000 plays: no bus was created")
	k.ok(s.plays > 20 and int(s.rejected.get("headroom", 0)) > 100, "the stress run played sounds (%d) and the budget refused the rest (%d headroom)" % [s.plays, int(s.rejected.get("headroom", 0))])
	# release everything the test made: a leaked player at exit is an engine warning,
	# and the runner counts warnings as failures
	for n: Node in [a, b2, c, s]:
		for v: AudioStreamPlayer in n._voices:
			v.stop()
		if n._bed != null:
			n._bed.stop()
		n.queue_free()
	# the audio thread lets go of a stopped stream a mix later (Motorio 2026-10-26)
	await create_timer(0.35).timeout
	await process_frame
	quit(k.finish())
