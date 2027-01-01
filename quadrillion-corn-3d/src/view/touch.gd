extends Control
## A phone's hands. The left thumb has a stick that comes to where it lands; the right one turns the head by dragging anywhere; two buttons strike
## and jump. Every finger has one job from the moment it lands until it leaves, so none does two things, whatever the others do. The striking thumb
## can also turn the head once it has moved a little: it is the same thumb, and corn is not always straight ahead. So can the jumping one.
## The walking thumb never turns the head, wherever it goes.

const Look := preload("res://src/theme/look.gd")
signal pause_wanted
signal button_wanted(what: String)        # a button of the page above: main.gd names them in `buttons`
signal wide_wanted                         # the whole glass, without the browser's bars

const REACH := 95.0                        # from the middle of the stick to full speed
const RUN_AT := 1.5                        # of that: the thumb went out over the ring, and runs (#270)
const WALK_AT := 1.2                       # and it walks again only when it is back here: a thumb that trembles at the edge does not change its mind
const OUT := 1.32                          # where the knob stands while it runs
const DEAD := 0.14                         # of that, in which nothing moves
const SLIP := 16.0                         # how far the striking thumb moves before it turns the head
const TURN := 0.0042                       # radians for one unit of the canvas
const LEAP := 300.0                        # farther than this in one event no finger moves: the place is taken, the head is not turned

var buttons: Dictionary = {}               # name -> Control: what lies over the world and is pressed, not played
var move := Vector2.ZERO                   # x to the right, y forward
var runs := false                          # the walking thumb is far out
var harvest := false
var _turned := Vector2.ZERO                # radians to the left and up since the last tick
var _jumps := false
var _taps := false
var _job: Dictionary = {}                  # finger -> "stick", "look", "harvest" or "jump"
var _from: Dictionary = {}                 # finger -> where it landed
var _slipped: Dictionary = {}              # the striking or jumping finger that has begun to turn
var _last: Dictionary = {}                 # finger -> where it was at its last event
var _looker := -1                          # the finger that turns the head now
var tracing := false                       # builds under test only: main.gd says
var trace: Array = []                      # the last events of the fingers: [finger, job, landed at, was at, is at, the engine's relative, turned by]
const TRACE_MAX := 400
var traced := 0                            # how many there were in all
var _base: TextureRect = null
var _knob: TextureRect = null
var _hand: TextureRect = null
var _jump: TextureRect = null
var _stop: TextureRect = null
var _wide: TextureRect = null
var widens := false                        # whether this page may have the whole glass: an iPhone's may not

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base = _picture("stick", REACH * 2.0)
	_knob = _picture("knob", 92.0)
	_hand = _picture("hand", 176.0)
	_jump = _picture("jump", 124.0)
	_stop = _picture("pause", 64.0)
	_wide = _picture("wide", 64.0)
	widens = OS.has_feature("web") and bool(JavaScriptBridge.eval("document.fullscreenEnabled === true"))      # what comes is a whole number
	visible = OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile")
	resized.connect(_place)
	resized.connect(func() -> void: _last.clear())         # the glass changed under the fingers: each begins from where it is next
	_place()

func _process(_delta: float) -> void:
	_wide.visible = widens and not DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

func _picture(id: String, side: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Look.icon(id)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.size = Vector2(side, side)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	return t

## The part of the canvas that no notch or rounded corner covers.
func room() -> Rect2:
	var all := Rect2(Vector2.ZERO, size)
	if not OS.has_feature("mobile"):
		return all                          # a browser has already kept its page out of them
	var window := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	if window.x <= 0.0 or window.y <= 0.0 or safe.size.x <= 0:
		return all
	return Rect2(Vector2(safe.position) / window * size, Vector2(safe.size) / window * size).intersection(all)

func _place() -> void:
	var r := room()
	_middle(_hand, Vector2(r.end.x - 130.0, r.end.y - 140.0))
	_middle(_jump, Vector2(r.end.x - 108.0, r.end.y - 312.0))
	_middle(_stop, Vector2(r.position.x + r.size.x * 0.5, r.position.y + 48.0))
	_middle(_wide, Vector2(r.position.x + r.size.x * 0.5 + 100.0, r.position.y + 48.0))
	if not "stick" in _job.values():
		_rest_stick()

func _rest_stick() -> void:
	var at := Vector2(room().position.x + 170.0, room().end.y - 170.0)
	_middle(_base, at)
	_middle(_knob, at)
	_base.modulate = Color(1, 1, 1, 0.45)
	_knob.modulate = Color(1, 1, 1, 0.55)

static func _middle(t: TextureRect, at: Vector2) -> void:
	t.position = at - t.size * 0.5

static func _on(t: TextureRect, at: Vector2, more := 1.15) -> bool:
	return at.distance_to(t.position + t.size * 0.5) <= t.size.x * 0.5 * more

## Which job a finger gets where it lands; "" when there is none left for it.
func job_at(at: Vector2) -> String:
	for id: String in buttons:
		if (buttons[id] as Control).is_visible_in_tree() and (buttons[id] as Control).get_global_rect().grow(8.0).has_point(at):
			return "button:" + id
	if _on(_stop, at, 1.4):
		return "pause"
	if _wide.visible and _on(_wide, at, 1.4):
		return "wide"
	if _on(_hand, at) and not "harvest" in _job.values():
		return "harvest"
	if _on(_jump, at) and not "jump" in _job.values():
		return "jump"
	if at.x < size.x * 0.45:
		return "stick" if not "stick" in _job.values() else ""
	return "look" if not "look" in _job.values() else ""

## A finger's event. True when it was one and this took it.
func take(event: InputEvent) -> bool:
	var touch := event as InputEventScreenTouch
	var drag := event as InputEventScreenDrag
	if touch != null:
		visible = true
		if touch.pressed and not touch.canceled:
			_land(touch.index, touch.position)
		else:
			var job := String(_job.get(touch.index, ""))
			_leave(touch.index)
			if not touch.canceled and job != "" and job_at(touch.position) == job:      # as the finger leaves, and only where it landed
				if job == "wide":
					wide_wanted.emit()          # a browser gives nothing for a finger that only lands
				elif job.begins_with("button:"):
					button_wanted.emit(job.trim_prefix("button:"))
		return true
	if drag != null:
		_drag(drag.index, drag.position, drag.relative)
		return true
	return false

func _land(finger: int, at: Vector2) -> void:
	_leave(finger)                          # a finger that was never told to have left
	var job := job_at(at)
	if job == "":
		return
	if job == "pause":
		pause_wanted.emit()
		return
	_job[finger] = job
	_from[finger] = at
	_last[finger] = at
	_note(finger, at, at, Vector2.ZERO, Vector2.ZERO)
	match job:
		"stick":
			_middle(_base, at)
			_middle(_knob, at)
			_base.modulate.a = 0.9
			_knob.modulate.a = 1.0
		"harvest":
			harvest = true
			_taps = true
			_hand.modulate = Look.marked(&"gold.touch")
		"jump":
			_jumps = true
			_jump.modulate = Look.marked(&"gold.touch")

func _note(finger: int, was: Vector2, at: Vector2, by: Vector2, took: Vector2) -> void:
	if tracing:
		traced += 1
		trace.append([finger, _job.get(finger, ""), _from.get(finger, at), was, at, by, took])
		if trace.size() > TRACE_MAX:
			trace = trace.slice(TRACE_MAX / 2)

## The last events as JSON, places to a hundredth of a unit. Nothing of the player is in it: numbers of fingers and places on the glass.
func trace_text() -> String:
	return JSON.stringify(trace.map(func(r: Array) -> Array: return [r[0], r[1]] + r.slice(2).map(func(v: Vector2) -> Array: return [snappedf(v.x, 0.01), snappedf(v.y, 0.01)])))

## A finger that moved. Where it is now against where it was itself: the engine's `relative` is not asked. On the Web it is measured from
## another finger's place whenever only one of several moves (traced in Step 14: 1,100 to 1,500 units in one event, half a turn of the head).
func _drag(finger: int, at: Vector2, by: Vector2) -> void:
	var job := String(_job.get(finger, ""))
	if job == "":
		return
	var was: Vector2 = _last.get(finger, at)        # a finger without a last place only gets one now
	_last[finger] = at
	var took := Vector2.ZERO
	match job:
		"stick":
			var far := at.distance_to(_from[finger]) / REACH
			runs = far >= (WALK_AT if runs else RUN_AT)
			_base.modulate = Look.marked(&"gold.touch", 0.9) if runs else Color(1, 1, 1, 0.9)
			_knob.modulate = Look.marked(&"gold.touch") if runs else Color.WHITE
			var off := (at - (_from[finger] as Vector2)).limit_length(REACH * (OUT if runs else 1.0))
			_middle(_knob, (_from[finger] as Vector2) + off)
			var much := off.length() / REACH
			move = Vector2.ZERO if much < DEAD else Vector2(off.x, -off.y).normalized() * minf(1.0, (much - DEAD) / (0.9 - DEAD))
		"look", "harvest", "jump":
			if job != "look" and not _slipped.has(finger):
				if at.distance_to(_from[finger]) > SLIP:
					_slipped[finger] = true         # from here on it turns; the way up to here is not made up for
			elif (at - was).length() <= LEAP and _owns(finger):
				took = -(at - was) * TURN
				_turned += took
	_note(finger, was, at, by, took)

## One finger turns the head at a time: the one that began first, until it leaves. Then the next one that moves, from where it is.
func _owns(finger: int) -> bool:
	if _looker == -1:
		_looker = finger
	return _looker == finger

func _leave(finger: int) -> void:
	match _job.get(finger, ""):
		"stick":
			move = Vector2.ZERO
			runs = false
			_rest_stick()
		"harvest":
			harvest = false
			_hand.modulate = Color.WHITE
		"jump":
			_jump.modulate = Color.WHITE
	_job.erase(finger)
	_from.erase(finger)
	_last.erase(finger)
	_slipped.erase(finger)
	if _looker == finger:
		_looker = -1

## The pictures where the fingers are, whatever they were before.
func show_now() -> void:
	visible = visible or not _job.is_empty()
	_hand.modulate = Look.marked(&"gold.touch") if harvest else Color.WHITE
	_jump.modulate = Look.marked(&"gold.touch") if "jump" in _job.values() else Color.WHITE
	_place()
	var thumb: Variant = _job.find_key("stick")
	if thumb != null:
		_middle(_base, _from[thumb])
		_middle(_knob, (_from[thumb] as Vector2) + Vector2(move.x, -move.y) * REACH * (OUT if runs else 1.0))
		_base.modulate.a = 0.9
		_knob.modulate.a = 1.0

## Every finger is forgotten: the game was paused, or put away in the middle of a touch, and nobody will tell when they leave.
func let_go() -> void:
	for f in _job.keys():
		_leave(f)
	_turned = Vector2.ZERO
	_jumps = false
	_taps = false

func turned() -> Vector2:
	var t := _turned
	_turned = Vector2.ZERO
	return t

## Whether to strike in this tick: also for a tap that came and went between two.
func strikes() -> bool:
	var s := harvest or _taps
	_taps = false
	return s

func jumps() -> bool:
	var j := _jumps or "jump" in _job.values()
	_jumps = false
	return j
