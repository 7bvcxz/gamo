extends Node
## The music (#276): one piece on the title, another in the game, both written and played by tools/build_music.py. One of them sounds at a time: when the
## other is wanted the two change places over CROSS seconds, and a piece that was left goes on from where it was. Nothing in the rules knows of it.
##
## In a browser the game's sounds are samples that the page itself plays, each unpacked whole. Four minutes unpacked would be eighty megabytes, and a
## player of samples begins again from the start with a new copy whenever it is told to go on (lessons/web.md). So these two are streams: the engine mixes
## them as they go. `output_latency.web` in project.godot is how much of them lies ready, and a frame that takes longer than that is heard as a gap.

const PIECES := {"title": "res://assets/music/title.ogg", "rows": "res://assets/music/rows.ogg"}
const PEAK := {"title": 0.42, "rows": 0.33}     # of full scale: what each reaches at most, once it is packed (tools/build_music.py)
const CROSS := 1.8                              # seconds from one to the other, and from silence
const SOFT := 0.45                              # while the game is paused, of what it is otherwise

var gain := 1.0                                 # the player's own: 0 is silence
var wants := ""                                 # the piece that should sound, "" for none
var soft := false                               # the game stands: farther off
var hushed := false                             # nobody looks at the game: it stands still, and goes on from there
var mute_machine := DisplayServer.get_name() == "headless"      # without a screen there are no speakers either
var share := {}                                 # piece -> how far it is in, 0 to 1
var _players := {}
var _far := 1.0                                 # follows `soft`

func build() -> void:
	for id: String in PIECES:
		var p := AudioStreamPlayer.new()
		var s: AudioStreamOggVorbis = load(PIECES[id])
		s.loop = true
		p.stream = s
		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		p.volume_db = -80.0
		add_child(p)
		_players[id] = p
		share[id] = 0.0

func _exit_tree() -> void:
	for id: String in _players:
		_players[id].stop()                      # what still plays when the game ends is never given back

## Stands still at once, or goes on. Said to the players only when it changes.
func hush(yes: bool) -> void:
	if hushed == yes:
		return
	hushed = yes
	for id: String in _players:
		if _players[id].stream_paused != yes:
			_players[id].stream_paused = yes

func _process(delta: float) -> void:
	if hushed:
		return
	_far = move_toward(_far, SOFT if soft else 1.0, delta / 0.5)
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
	return sin(float(share[id]) * PI * 0.5) * gain * _far

## What the music may reach together with nothing else, of full scale: the sounds leave it that room (sound.gd).
func peak() -> float:
	var sum := 0.0
	for id: String in share:
		sum += level(id) * float(PEAK[id])
	return sum
