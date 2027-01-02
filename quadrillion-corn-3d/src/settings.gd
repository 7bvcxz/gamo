extends RefCounted
## What a player has set for their own hands: how fast the head turns and which key does what. It is not part of a run: a new game keeps it.

const Save := preload("res://src/save.gd")
const PATH := "user://quadrillion-corn-3d_settings.json"
const LOOK_LEAST := 0.3
const LOOK_MOST := 3.0
const MOVES := ["move_forward", "move_left", "move_back", "move_right"]
const LOOKS := ["look_up", "look_left", "look_down", "look_right"]
## The keys of a new player, by the place of the key and not by its letter: WASD is where it is on every keyboard.
const KEYS := {
	"move_forward": KEY_W, "move_left": KEY_A, "move_back": KEY_S, "move_right": KEY_D, "jump": KEY_SPACE, "sprint": KEY_SHIFT, "harvest": KEY_F, "upgrade": KEY_TAB, "map": KEY_M, "robot": KEY_R,
	"tool_1": KEY_1, "tool_2": KEY_2, "tool_3": KEY_3, "tool_4": KEY_4, "tool_5": KEY_5,
	"tool_spare": KEY_6, "tools": KEY_Q,      # (#296) the last tool held that has no key of its own, and the page of all tools
	"look_up": KEY_I, "look_left": KEY_J, "look_down": KEY_K, "look_right": KEY_L,
}
const ARROWS := [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT]

var look := 1.0                            # times the ordinary speed of the mouse and the finger
var keys: Dictionary = KEYS.duplicate()    # action -> key
var sound := true
var loud := 1.0                            # how far the slider beside it is to the right
var music := true                          # the same two for the music, which is a thing of its own (#276)
var music_loud := 0.8
var buzz := true                           # a phone may shake a little at a blow
var calm := false                          # for whom a moving picture makes ill: no shaking, no dip at a landing, no wider view at a run (#288)
var theme := &"golden_harvest"              # how the game looks and sounds (#289): the player's own, and in no save
var swapped := false                       # for whoever has no mouse: the keys of walking turn the head, and the arrows walk

func read() -> void:
	calm = _asks_for_calm()
	var json := JSON.new()
	if json.parse(Save._text(PATH)) != OK or not json.data is Dictionary:
		return
	var got: Dictionary = json.data
	if got.get("look") is float:
		look = clampf(got["look"], LOOK_LEAST, LOOK_MOST)
	swapped = _yes(got.get("swapped"), false)
	if got.get("theme") is String and String(got["theme"]).is_valid_ascii_identifier():      # (a file from before there were themes has none)
		theme = StringName(got["theme"])
	sound = _yes(got.get("sound"), true)
	buzz = _yes(got.get("buzz"), true)
	calm = _yes(got.get("calm"), calm)
	if got.get("loud") is float:
		loud = clampf(got["loud"], 0.0, 1.0)
	music = _yes(got.get("music"), sound)      # who had silenced the game before there was music has silenced that too
	if got.get("music_loud") is float:
		music_loud = clampf(got["music_loud"], 0.0, 1.0)
	if got.get("keys") is Dictionary:
		var mine := KEYS.duplicate()
		for a in KEYS:
			if got["keys"].get(a) is float and int(got["keys"][a]) > 0:
				mine[a] = int(got["keys"][a])
		for a in KEYS:                         # an action that is newer than the file (the map, #263): where its key was already given to something else, it takes the next one that is free
			if not got["keys"].has(a) and mine.values().count(mine[a]) > 1:
				for spare: int in [KEY_M, KEY_N, KEY_B, KEY_G, KEY_V, KEY_COMMA, KEY_PERIOD, KEY_Q, KEY_6, KEY_Z, KEY_X, KEY_C, KEY_T, KEY_Y, KEY_U, KEY_O, KEY_P, KEY_H, KEY_7, KEY_8, KEY_9, KEY_0]:
					if not spare in mine.values():
						mine[a] = spare
						break
		var each := {}
		for a in mine:
			each[mine[a]] = true
		if each.size() == mine.size():     # a file with one key for two things is not believed
			keys = mine

## Whether the device was told to move its pages less: a new player's game begins so. Whoever then presses the button has the last word.
static func _asks_for_calm() -> bool:
	return OS.has_feature("web") and bool(JavaScriptBridge.eval("matchMedia('(prefers-reduced-motion: reduce)').matches", true))

## A yes or a no of the file. Anything else there is not believed: to compare a word with a yes ends the function, and what comes after it would not be read.
static func _yes(v: Variant, otherwise: bool) -> bool:
	return v if v is bool else otherwise

func write() -> void:
	Save._keep(PATH, JSON.stringify({"look": look, "swapped": swapped, "theme": String(theme), "sound": sound, "loud": loud, "music": music, "music_loud": music_loud, "buzz": buzz, "calm": calm, "keys": keys}))

## A key for an action. What had that key gets the one this action had: no key ever does two things, and none is lost.
func bind(action: String, key: Key) -> void:
	if key in ARROWS or key == KEY_ESCAPE or not keys.has(action):
		return                             # the arrows and Escape always do what they do
	for other in keys:
		if keys[other] == key:
			keys[other] = keys[action]
	keys[action] = key

## What the slider means to the ear: the middle is a quarter of the power.
func gain() -> float:
	return loud * loud if sound else 0.0

func music_gain() -> float:
	return music_loud * music_loud if music else 0.0

## The engine's own table of keys, made from this.
func apply() -> void:
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
	for i in 4:
		_add(MOVES[i], ARROWS[i] if swapped else keys[MOVES[i]])
		_add(LOOKS[i], keys[LOOKS[i]])
		_add(LOOKS[i], keys[MOVES[i]] if swapped else ARROWS[i])
	for action in keys:
		if not action in MOVES and not action in LOOKS:
			_add(action, keys[action])

static func _add(action: String, key: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	InputMap.action_add_event(action, e)

## What is written on that key of this keyboard.
static func name_of(key: Key) -> String:
	var knows := DisplayServer.get_name() in ["X11", "Wayland", "Windows", "macOS"]      # the others (a page, a phone) have no such call, and say so as an error
	var here := DisplayServer.keyboard_get_keycode_from_physical(key) if knows else key
	return OS.get_keycode_string(here if here != KEY_NONE else key)
