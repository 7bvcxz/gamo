extends Node
## The music (#276): one piece on the title, another in the game, both written and played by tools/build_music.py. One of them sounds at a time: when the
## other is wanted the two change places over CROSS seconds, and a piece that was left goes on from where it was. Nothing in the rules knows of it.
##
## In a browser the game's sounds are samples that the page itself plays, each unpacked whole. Four minutes unpacked would be eighty megabytes, and a
## player of samples begins again from the start with a new copy whenever it is told to go on (lessons/web.md). So these two are streams: the engine mixes
## them as they go. `output_latency.web` in project.godot is how much of them lies ready, and a frame that takes longer than that is heard as a gap.

const Look := preload("res://src/theme/look.gd")
const PIECES: Array[String] = ["title", "rows"]
# What each reaches at most, of full scale, once it is packed, is the theme's to say (`peaks`; tools/build_music.py for the usual one).
const CROSS := 1.8                              # seconds from one to the other, and from silence
const SOFT := 0.45                              # while the game is paused, of what it is otherwise

var gain := 1.0                                 # the player's own: 0 is silence
var wants := ""                                 # the piece that should sound, "" for none
var soft := false                               # the game stands: farther off
var hushed := false                             # nobody looks at the game: it stands still, and goes on from there
var mute_machine := DisplayServer.get_name() == "headless"      # without a screen there are no speakers either
var share := {}                                 # piece -> how far it is in, 0 to 1
var _players := {}
var _peaks := {}
var _leaving := []                              # of the theme that was worn before: [its player, how far it is in, its peak], until it is silent
var _far := 1.0                                 # follows `soft`
const TRY := 10.0                               # seconds of another theme's music, for who wants to hear it first (#290)
const TRY_CROSS := 0.6                          # and from what sounds to it, and back
signal tried                                    # it is over by itself
var try_left := 0.0                             # seconds that are still to come
var _try: AudioStreamPlayer = null
var _try_in := 0.0                              # how far it is in: what sounds otherwise is out as far
var _try_peak := 0.0

func build() -> void:
	for id: String in PIECES:
		_put(id)

func _put(id: String) -> void:
	var p := AudioStreamPlayer.new()
	var s: AudioStreamOggVorbis = Look.worn().music(id)
	s.loop = true
	p.stream = s
	p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	p.volume_db = -80.0
	add_child(p)
	_players[id] = p
	_peaks[id] = float(Look.worn().peak(id))
	share[id] = 0.0

## Another theme is worn (#289): what sounded goes in the time any change takes, and that theme's own comes. Of three themes in a row the first is
## silent at once: never more than one is on its way out.
func dress() -> void:
	for id: String in PIECES:
		var p: AudioStreamPlayer = _players[id]
		if p.stream == Look.worn().music(id):
			continue
		if p.playing and float(share[id]) > 0.0:
			while not _leaving.is_empty():
				_free_first()
			_leaving.append([p, float(share[id]), float(_peaks[id])])
		else:
			p.stop()
			p.queue_free()
		_put(id)

func _free_first() -> void:
	var p: AudioStreamPlayer = _leaving.pop_front()[0]
	p.stop()
	p.queue_free()

## Some seconds of other music in the place of what sounds, by itself, whatever the volume is: nothing where the player has silenced it.
func try_out(stream: AudioStream, at: float, peak_of: float) -> void:
	var was := _try_in                      # one after another: what sounds otherwise stays as far out as it is, and does not come back for a moment
	end_try(true)
	if gain <= 0.0:
		return
	_try = AudioStreamPlayer.new()
	_try.stream = stream
	_try.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_try.volume_db = -80.0
	add_child(_try)
	_try_peak = peak_of
	_try_in = was
	try_left = TRY
	if not mute_machine:
		_try.play(at)

## No more of it: softly, or at once.
func end_try(at_once := false) -> void:
	try_left = 0.0
	if at_once and _try != null:
		_try.stop()
		_try.queue_free()
		_try = null
		_try_in = 0.0

func trying() -> bool:
	return try_left > 0.0

func _exit_tree() -> void:
	if _try != null:
		_try.stop()
	for id: String in _players:
		_players[id].stop()                      # what still plays when the game ends is never given back
	for l: Array in _leaving:
		l[0].stop()

## Stands still at once, or goes on. Said to the players only when it changes.
func hush(yes: bool) -> void:
	if hushed == yes:
		return
	hushed = yes
	for id: String in _players:
		if _players[id].stream_paused != yes:
			_players[id].stream_paused = yes
	for l: Array in _leaving:
		l[0].stream_paused = yes
	if _try != null:
		_try.stream_paused = yes

func _process(delta: float) -> void:
	if hushed:
		return
	_far = move_toward(_far, SOFT if soft else 1.0, delta / 0.5)
	if _try != null:
		var went_on := try_left > 0.0
		try_left = maxf(0.0, try_left - delta) if gain > 0.0 else 0.0
		_try_in = move_toward(_try_in, 1.0 if try_left > TRY_CROSS else 0.0, delta / TRY_CROSS)
		_try.volume_db = linear_to_db(maxf(0.0001, sin(_try_in * PI * 0.5) * gain))
		if try_left == 0.0 and _try_in == 0.0:
			end_try(true)
		if went_on and try_left == 0.0:
			tried.emit()
	for l: Array in _leaving:
		l[1] = move_toward(l[1], 0.0, delta / CROSS)
		l[0].volume_db = linear_to_db(maxf(0.0001, _level(l[1])))
	if not _leaving.is_empty() and float(_leaving[0][1]) == 0.0:
		_free_first()
	for id: String in _players:
		var on: bool = id == wants and gain > 0.0
		share[id] = move_toward(share[id], 1.0 if on else 0.0, delta / (CROSS if gain > 0.0 else 0.15))
		var p: AudioStreamPlayer = _players[id]
		if on and not p.playing and not mute_machine:
			p.play(float(p.get_meta("left_at", 0.0)))
		p.volume_db = linear_to_db(maxf(0.0001, level(id)))
		if share[id] == 0.0 and p.playing:
			p.set_meta("left_at", p.get_playback_position())
			p.stop()

## How loud a piece is now, of its own file. The two parts of a change add up to one in power.
func level(id: String) -> float:
	return _level(share[id])

func _level(part: float) -> float:
	return sin(part * PI * 0.5) * gain * _far * cos(_try_in * PI * 0.5)

## What the music may reach together with nothing else, of full scale: the sounds leave it that room (sound.gd).
func peak() -> float:
	var sum := 0.0
	for id: String in share:
		sum += level(id) * float(_peaks[id])
	for l: Array in _leaving:
		sum += _level(l[1]) * float(l[2])
	return sum + sin(_try_in * PI * 0.5) * gain * _try_peak
