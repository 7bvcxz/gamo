extends "res://tests/test_controls.gd"
## Step 43 (#276): the two pieces of music. Their files: how long, how loud, and that each closes without a seam. Who plays when: one on the title, the
## other in the game, a change that never lets both stand at full, a piece that goes on from where it was, and nobody who begins twice. The player's own
## loudness, apart from the sounds' and kept. And that with the music the sounds still have their room and nothing clips.
## A headless Godot has a speaker of its own that takes the sound and throws it away: the players really play.
const RATE := 44100

func run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.quits = false
	root.add_child(main)
	main.music.mute_machine = false
	await ticks(3)
	for id: String in main.music.PIECES:
		await file(id)
	await turns()
	await stands()
	await left()
	await own_loudness()
	room()
	main.queue_free()
	await create_timer(0.4).timeout
	print("%s music (%d checks)" % ["PASS" if failures == 0 and checks >= 36 else "FAILED", checks])
	quit(mini(failures, 100) if checks >= 36 else 99)

func seconds(s: float) -> void:
	await create_timer(s).timeout

## The sound itself, taken from the file as the game would play it: from `at`, so many seconds.
func heard(id: String, at: float, s: float) -> PackedVector2Array:
	var p: AudioStreamPlayback = main.music._players[id].stream.instantiate_playback()
	p.start(at)
	var out := PackedVector2Array()
	while out.size() < int(s * RATE):
		out.append_array(p.mix_audio(AudioServer.get_mix_rate() / RATE * 1.0, 2048))
	p.stop()
	return out

func loudness(x: PackedVector2Array, from: int, n: int) -> float:
	var sum := 0.0
	for i in range(from, from + n):
		sum += x[i].length_squared()
	return sqrt(sum / (2.0 * n))

func file(id: String) -> void:
	var s: AudioStreamOggVorbis = main.music._players[id].stream
	var long := s.get_length()
	var bytes := FileAccess.get_file_as_bytes(main.music.PIECES[id]).size() if FileAccess.file_exists(main.music.PIECES[id]) else 0
	var wanted: Array = {"title": [60.0, 120.0], "rows": [180.0, 300.0]}[id]
	ok(long >= wanted[0] and long <= wanted[1] and s.loop, "%s is %.2f s long and goes round" % [id, long])
	ok(bytes > 100000 and bytes < 2000000, "%s is %d KB" % [id, bytes / 1024])
	# over the seam: a second before the end to two after it, in one go
	var x := heard(id, long - 1.0, 3.0)
	var seam := RATE
	var step := 0.0
	var usual := 0.0
	for i in range(1, x.size()):
		var d := (x[i] - x[i - 1]).abs()
		if absi(i - seam) < 400:
			step = maxf(step, maxf(d.x, d.y))
		else:
			usual = maxf(usual, maxf(d.x, d.y))
	ok(step > 0.0 and step <= usual, "%s: over the seam no step is larger than those of the music around it (%.4f, %.4f)" % [id, step, usual])
	var hole := INF
	for i in range(seam - 8820, seam + 8820, 2205):
		hole = minf(hole, loudness(x, i, 2205))
	ok(hole > 0.004, "%s: and nothing of it is silent (%.4f)" % [id, hole])
	var top := 0.0
	for at in range(0, int(long) - 5, 20):
		for v: Vector2 in heard(id, at, 4.0):
			top = maxf(top, maxf(absf(v.x), absf(v.y)))
		await process_frame
	ok(top > 0.4 * float(main.music.PEAK[id]) and top <= float(main.music.PEAK[id]), "%s reaches %.3f of full scale, and no more than %.2f" % [id, top, main.music.PEAK[id]])

func playing() -> Array:
	return main.music.PIECES.keys().filter(func(id: String) -> bool: return main.music._players[id].playing)

func players() -> int:
	return main.music.find_children("*", "AudioStreamPlayer", true, false).size()

func power() -> float:
	return pow(main.music.level("title"), 2.0) + pow(main.music.level("rows"), 2.0)

func turns() -> void:
	var m: Node = main.music
	await seconds(m.CROSS + 0.4)
	ok(main.titled and playing() == ["title"] and absf(m.level("title") - m.gain) < 0.001, "on the title the title's piece plays, and it alone: %s" % [playing()])
	main._into_the_game(true)
	var most := 0.0
	var both := false
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 6000:
		await process_frame
		most = maxf(most, power())
		both = both or playing().size() == 2
		if m.share["rows"] == 1.0:
			break
	ok(both and most <= m.gain * m.gain * 1.001, "into the game the two change places and are together never louder than one (%.3f of %.3f)" % [most, m.gain * m.gain])
	await seconds(0.3)
	ok(playing() == ["rows"], "then the game's piece plays alone: %s" % [playing()])
	await seconds(1.5)
	var at: float = m._players["rows"].get_playback_position()
	# out and in again, many times and faster than they can change
	for i in 12:
		main.to_title()
		await seconds(0.07)
		main._into_the_game(true)
		await seconds(0.07)
	ok(players() == 2 and power() <= m.gain * m.gain * 1.001, "twelve times out and in again: still two players, and no louder")
	await seconds(m.CROSS + 0.3)
	var now: float = m._players["rows"].get_playback_position()
	ok(playing() == ["rows"] and now > at and now < at + 12.0, "the piece went on where it was, it did not begin again (%.1f s, %.1f s)" % [at, now])

func stands() -> void:
	var m: Node = main.music
	main.set_paused(true)
	await seconds(0.8)
	ok(playing() == ["rows"] and absf(m.level("rows") - m.gain * m.SOFT) < 0.001, "while the game stands the music is farther off (%.2f of what it was)" % (m.level("rows") / m.gain))
	main.set_paused(false)
	await seconds(0.8)
	ok(absf(m.level("rows") - m.gain) < 0.001, "and near again when it goes on")
	# a phone that puts the game away: at once, and the same place when it is back (nobody calls _process meanwhile: the main scene does here)
	main.set_process(false)
	main.notification(main.NOTIFICATION_APPLICATION_PAUSED)
	ok(m.hushed and m._players["rows"].stream_paused, "put away, the music stands still at once")
	await seconds(0.3)
	var at: float = m._players["rows"].get_playback_position()
	await seconds(0.6)
	ok(absf(m._players["rows"].get_playback_position() - at) < 0.05, "and does not run on")
	main.set_process(true)
	await seconds(0.4)
	ok(not m.hushed and not m._players["rows"].stream_paused and m._players["rows"].get_playback_position() > at and playing() == ["rows"], "back in the hand it goes on from there")

## Exit in a browser: the game says that its page may be closed, and nothing plays on in it. Back to the title, the piece is back.
func left() -> void:
	var m: Node = main.music
	main.to_title()
	await seconds(m.CROSS + 0.3)
	ok(playing() == ["title"], "back on the title its piece plays")
	main.title.stop()
	await seconds(m.CROSS + 0.3)
	ok(main.title.state == "stopped" and playing().is_empty(), "after Exit nothing plays on in the page that may be closed: %s" % [playing()])
	main.title.home.pressed.emit()
	await seconds(m.CROSS + 0.3)
	ok(main.title.state == "menu" and playing() == ["title"], "and from there back on the title it plays again: %s" % [playing()])
	main._into_the_game(true)
	await seconds(m.CROSS + 0.3)

func own_loudness() -> void:
	var m: Node = main.music
	var s: RefCounted = main.settings
	main.set_paused(true)
	await ticks(2)
	var sheet: Control = main.sheet
	ok(sheet.music_loud.is_visible_in_tree() and sheet._music.is_visible_in_tree() and sheet.loud.is_visible_in_tree(), "the pause page has a slider and a button for the music, beside those of the sounds")
	sheet.music_loud.value = 0.5
	await ticks(2)
	ok(is_equal_approx(m.gain, 0.25) and is_equal_approx(main.sound.gain, s.gain()) and s.gain() == 1.0, "the music's slider in the middle is a quarter, and the sounds stay as they were")
	sheet.loud.value = 0.0
	await ticks(2)
	ok(main.sound.gain == 0.0 and is_equal_approx(m.gain, 0.25), "the sounds' slider at nothing leaves the music")
	sheet._music.pressed.emit()
	await seconds(0.4)
	ok(m.gain == 0.0 and playing().is_empty() and sheet.music_loud.value == 0.0, "the music's button silences it: nothing plays that nobody hears")
	var again: RefCounted = main.Settings.new()
	again.read()
	ok(not again.music and is_equal_approx(again.music_loud, 0.5) and not again.sound, "the two are kept, each for itself")
	sheet._music.pressed.emit()
	await seconds(0.4)
	ok(is_equal_approx(m.gain, 0.25) and playing() == ["rows"], "pressed again, it is back as loud as it was")
	sheet.music_loud.value = 0.0
	await ticks(2)
	sheet._music.pressed.emit()
	await ticks(2)
	ok(s.music and s.music_loud == 0.5, "slid to nothing and then turned on, it is heard")
	# a settings file of the versions before: who had silence keeps it, who had sound gets music
	for was in [true, false]:
		Save._keep(s.PATH, JSON.stringify({"look": 1.0, "sound": was, "loud": 0.7}))
		var old: RefCounted = main.Settings.new()
		old.read()
		ok(old.music == was and old.music_gain() == (0.8 * 0.8 if was else 0.0), "settings from before there was music, with the sound %s: the music is too" % ("on" if was else "off"))
	# a file somebody wrote in: what is no yes and no no is not believed, and all that comes after it is read
	Save._keep(s.PATH, JSON.stringify({"look": 1.0, "sound": 1, "swapped": "yes", "buzz": null, "music": "loud", "music_loud": 0.35, "keys": {"map": KEY_G}}))
	var odd: RefCounted = main.Settings.new()
	odd.read()
	ok(odd.sound and odd.music and odd.buzz and not odd.swapped and is_equal_approx(odd.music_loud, 0.35) and odd.keys["map"] == KEY_G, "a settings file with words for yes and no: these are as they were at first, the rest is read")
	sheet.loud.value = 1.0
	sheet.music_loud.value = 1.0
	await ticks(2)
	main.set_paused(false)
	await seconds(main.music.CROSS + 0.2)

const Save := preload("res://src/save.gd")

## Both at their loudest: what the music can reach is taken from the room of the sounds, and a blow still has its own.
func room() -> void:
	var m: Node = main.music
	var s: Node = main.sound
	main._process(0.0)
	ok(is_equal_approx(m.gain, 1.0) and absf(s.beside - float(m.PEAK["rows"])) < 0.01, "the sounds know how much of full scale is the music's (%.2f)" % s.beside)
	for i in 40:
		s.play("boom", 1.0)
		s.play("cut_1", 0.62)
	ok(s.peak() * s.gain + s.beside <= s.BRIM + 0.001 and s.peak() > 0.5, "everything at once and the music: %.2f of full scale" % (s.peak() * s.gain + s.beside))
	for v: AudioStreamPlayer in s._voices:
		v.stop()
	var least: float = (minf(s.MOST, s.BRIM - s.beside) - s.peak()) / s.PEAK
	ok(least >= 1.0, "and one burst of a rocket, the loudest there is, is not made softer for it (%.2f)" % least)
