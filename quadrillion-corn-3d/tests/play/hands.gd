extends RefCounted
## A pair of hands for a rendered run: it presses keys, moves the mouse and holds its button through the engine's own input, as a player's
## events arrive. It reads the rules only to know where to look, never writes them. What it shows is that the game can be played this way and
## how long that takes; it says nothing about whether a person has fun or understands.

const Throw := preload("res://tests/throw.gd")
var tree: SceneTree = null
var main: Node = null
var out := ""                                 # where pictures go; "" takes none
var log_rows: Array = []
var began_ms := 0
var _round := 0.0                              # which way round the head is turning to something behind it: -1, 1, or 0 when it is before the eyes
var _lately: Array = []                         # the head in the last frames of a walk, for the note of a slow one
var turn_speed := deg_to_rad(260.0)           # how fast this player's mouse turns, radians a second
var _down: Dictionary = {}

func _init(of: SceneTree, scene: Node, folder: String) -> void:
	tree = of
	main = scene
	out = folder
	began_ms = Time.get_ticks_msec()
	if scene.get("view") != null and "paced" in scene.view:      # a slow machine draws the corn coarser after a while: pictures are compared with each other
		scene.view.paced = false

func rules() -> RefCounted:
	return main.rules

func note(what: String, more := {}) -> void:
	var row := {"what": what, "game_s": snappedf(rules().tick / 60.0, 0.01), "wall_s": snappedf((Time.get_ticks_msec() - began_ms) / 1000.0, 0.01)}
	row.merge(more)
	log_rows.append(row)
	print("PLAY %s" % JSON.stringify(row))

## At least so many ticks, and two frames: what the hands do reaches the game with the next frame, and a slow frame has several ticks in it.
func ticks(n: int) -> void:
	var from := Engine.get_process_frames()
	for i in n:
		await tree.physics_frame
	while Engine.get_process_frames() < from + 2:
		await tree.physics_frame

var shots := 0                             # pictures taken, and those of them that are of one colour
var flat: Array = []

func shot(id: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await tree.process_frame
	await RenderingServer.frame_post_draw
	var seen := tree.root.get_texture().get_image()
	seen.save_jpg("%s/%s.jpg" % [out, id], 0.88)
	var dark := 1.0                                  # a picture of one colour shows nothing: a play that only takes pictures says at its end whether each has something in it
	var bright := 0.0
	for y in range(8, seen.get_height(), 37):
		for x in range(8, seen.get_width(), 41):
			var l := seen.get_pixel(x, y).get_luminance()
			dark = minf(dark, l)
			bright = maxf(bright, l)
	shots += 1
	if bright - dark < 0.12:
		flat.append(id)

## How much of the picture is this thing: the points (every second one of every second line) that are others while it is hidden, and the same before and after:
## the wind and the clouds go on, and what they move is not counted.
## A picture that is only taken says nothing: a check that counted what lay on the ground passed while none of it was drawn (#307).
func drawn(thing: Node3D) -> int:
	if DisplayServer.get_name() == "headless":
		return -1
	main.set_physics_process(false)
	main.set_process(false)
	var seen: Array[Image] = []
	for there: bool in [true, false, true]:
		thing.visible = there
		await tree.process_frame
		await tree.process_frame
		await RenderingServer.frame_post_draw
		seen.append(tree.root.get_texture().get_image())
	main.set_process(true)
	main.set_physics_process(true)
	var other := 0
	for y in range(0, seen[0].get_height(), 2):
		for x in range(0, seen[0].get_width(), 2):
			var with := seen[0].get_pixel(x, y)
			other += 1 if with == seen[2].get_pixel(x, y) and with != seen[1].get_pixel(x, y) else 0
	return other

func key(code: Key, down: bool) -> void:
	if bool(_down.get(code, false)) == down:
		return
	_down[code] = down
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func button(down: bool) -> void:
	if bool(_down.get("mouse", false)) == down:
		return
	_down["mouse"] = down
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = tree.root.get_visible_rect().size * 0.5
	e.global_position = e.position
	e.pressed = down
	Input.parse_input_event(e)

func mouse(by: Vector2) -> void:
	if DisplayServer.get_name() == "headless":        # there is no pointer to catch: a projection turns the head itself, everything else is pressed
		main._turned -= by * main.TURN_PER_PIXEL
		return
	var e := InputEventMouseMotion.new()
	e.position = tree.root.get_visible_rect().size * 0.5
	e.relative = by
	e.screen_relative = by
	Input.parse_input_event(e)

## A click on something that lies over the world, at a place of the canvas.
func click(at: Vector2) -> void:
	var there: Vector2 = tree.root.get_final_transform() * at
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = there
		e.global_position = there
		e.pressed = down
		Input.parse_input_event(e)
		await ticks(2)

## Through the title by real clicks, as every player comes into the game: the first of the menu (New Game, or Continue where there is a save), then the
## save it offers (the first empty one, or the one played last). True when the game runs after it.
func play() -> bool:
	if not main.titled:
		return true
	await ticks(4)
	var t: Control = main.title
	await click((t.buttons[t.menu()[0]] as Button).get_global_rect().get_center())
	await ticks(4)
	if t.usual() == 0:
		return false
	await click((t.cards[t.usual() - 1] as Button).get_global_rect().get_center())
	await ticks(2)
	return not main.titled and not main.paused

## Open the tree, buy one, and leave it open.
func buy(id: String) -> bool:
	if main.page != "upgrades":
		key(KEY_TAB, true)
		key(KEY_TAB, false)
		await ticks(40)
	await turn_page(String(rules().upgrade(id)["tab"]))
	for i in 90:                                      # it has grown and stands still: a player waits for what moves
		if main.tree._born.has(id) and main.tree._out(id) >= 1.0:
			break
		await ticks(1)
	while rules().tick < main.tree._deaf:             # and nobody buys two within a quarter of a second
		await ticks(1)
	var had: int = rules().level(id)
	await click(main.tree._nodes[id].get_global_rect().get_center())
	await ticks(3)
	return rules().level(id) == had + 1

## A click on a tab, if another page is open (#268).
func turn_page(tab: String) -> void:
	if main.tree._tab != tab:
		await click(main.tree._tabs[tab].get_global_rect().get_center())
		await ticks(20)

## The mouse over a node: its card comes, and nothing is bought.
func look_at_node(id: String) -> void:
	await turn_page(String(rules().upgrade(id)["tab"]))
	var e := InputEventMouseMotion.new()
	e.position = main.get_tree().root.get_final_transform() * main.tree._nodes[id].get_global_rect().get_center()
	e.global_position = e.position
	e.relative = Vector2(2, 0)
	Input.parse_input_event(e)
	await ticks(4)

## Escape takes a card away that a finger brought (#278), and then leads out of the page.
func close_page() -> void:
	for i in 2:
		if main.page != "":
			key(KEY_ESCAPE, true)
			key(KEY_ESCAPE, false)
			await ticks(3)

func let_go() -> void:
	for c in _down.keys():
		if c is String:
			button(false)
		else:
			key(c, false)

## One tick of turning towards a place on the ground (and a height over the ground there). True when it is looked at.
func turn_to(at: Vector2, height := 1.2) -> bool:
	var r := rules()
	var to: Vector2 = at - r.place()
	var yaw := atan2(-to.x, -to.y)
	return _turn(yaw, atan2(height + r.ground(at) - r.eye().y, maxf(to.length(), 0.3)))      # (#261: the ground there may be higher or lower than here)

func _turn(yaw: float, pitch: float) -> bool:
	var r := rules()
	var off := Vector2(wrapf(yaw - r.yaw, -PI, PI), pitch - r.pitch)
	# A turn takes a frame to arrive. With the shorter way round chosen anew each frame, a head that looked almost exactly away went left and right in turn
	# for ever (Step 22: a sitting stood still for 40 s at 13:55, the same in every run). The way round is chosen once and kept until the goal is before the eyes.
	if absf(off.x) < PI * 0.5:
		_round = 0.0
	else:
		if _round == 0.0:
			_round = signf(off.x) if off.x != 0.0 else 1.0
		if signf(off.x) != _round:
			off.x = _round * (TAU - absf(off.x))
	var step := (off * 0.6).limit_length(turn_speed / 60.0)      # not all of what is left: what is seen is a frame old, and a head that turns by all of it swings left and right for ever (Step 33)
	mouse(-step / main.TURN_PER_PIXEL)
	return off.length() < 0.04

## Turn until it is before the eyes; false when that takes longer than ten seconds.
func face(at: Vector2, height := 1.2, most := 600) -> bool:
	for i in most:
		if turn_to(at, height):
			return true
		await tree.physics_frame
	return false

## Walk to a place with the forward key, looking where one goes. False when it takes longer than `most` ticks.
func walk_to(at: Vector2, near := 0.5, most := 1200) -> bool:
	for i in most:
		if rules().place().distance_to(at) <= near:
			key(KEY_W, false)
			return true
		var looking := turn_to(at, 1.5)
		var to: Vector2 = at - rules().place()
		key(KEY_W, looking or absf(wrapf(atan2(-to.x, -to.y) - rules().yaw, -PI, PI)) < 0.6)
		_lately.append("%.3f %s%.3f" % [rules().yaw, "W " if bool(_down.get(KEY_W, false)) else "", wrapf(atan2(-to.x, -to.y) - rules().yaw, -PI, PI)])
		if _lately.size() > 14:
			_lately.pop_front()
		if i % 600 == 599:                     # ten seconds on one stretch: what the hands see is written down, for whoever has to find out why (lessons/testing.md 2026-12-29)
			var r := rules()
			var over: Control = tree.root.gui_get_hovered_control()
			note("slow", {"to": str(at), "at": str(r.place()), "yaw": snappedf(r.yaw, 0.01), "wants_yaw": snappedf(atan2(-to.x, -to.y), 0.01), "going": str(r.going), "tick": r.tick, "held": r.held, "blocked_ahead": r._deepest(r.place() + r.ahead() * 0.1) != Vector2.ZERO,
				"mouse": Input.mouse_mode, "deaf_until": main._deaf_until, "paused": main.paused, "page": main.page, "under_the_pointer": str(over.get_path()) if over != null else "", "focus": tree.root.has_focus(), "pitch": snappedf(r.pitch, 0.001), "buttons_down": Input.get_mouse_button_mask(), "dragging": tree.root.gui_is_dragging(),
				"yaw_and_what_is_left_to_turn_in_the_last_frames": _lately.duplicate(), "keys_focus": str(tree.root.gui_get_focus_owner().get_path()) if tree.root.gui_get_focus_owner() != null else "", "holds": main._holds, "turned_now": str(main._turned), "touch": main.touch.visible, "look_speed": main.settings.look})
		await tree.physics_frame
	key(KEY_W, false)
	return false

## Whether a wall or a building stands on the straight way from one place to the next: a wall is thinner than a cell.
func _walled(from: Vector2, to: Vector2) -> bool:
	return rules().solids.any(func(b: Rect2) -> bool:
		var near := b.grow(0.3)
		if near.has_point(from):               # from beside a wall the way leads out of it, and not along it: a way that began in a doorway ran inside the house's front wall to its end and out through it (Step 22)
			return near.has_point(to)
		return [0.25, 0.5, 0.75, 1.0].any(func(t: float) -> bool: return near.has_point(from.lerp(to, t))))

## Whether a fence of the world of regions stands between two neighbouring cells (#259): another region, unless it is through a gate that is open.
## The hands walk through gates; they do not plan a way over a fence.
func _fenced(a: int, b: int) -> bool:
	if rules().shut_in() and rules().in_pen(rules().field.centre(a)) != rules().in_pen(rules().field.centre(b)):
		return true                            # the enclosure a farm begins in (#265), until it is down
	var plan: RefCounted = rules().plan
	if plan != null and (not plan.walkable(b) or absf(plan.floor_at(rules().field.centre(a)) - plan.floor_at(rules().field.centre(b))) > plan.ground_is("step_m")):
		return true                            # rock, water, or a step that nobody takes (#261)
	if plan == null or plan.region_at(a) == plan.region_at(b):
		return false
	var g: int = plan.gate_between(a, b)
	return g < 0 or rules().gate_state(g) == rules().LOCKED

## Walk there by open ground: out of the corn by the way that was cut, and around the buildings, as a person who sees them would. With `closest`,
## where no open way leads there, as close to it as one does.
func go(at: Vector2, near := 0.5, most := 2400, closest := false) -> bool:
	var f: RefCounted = rules().field
	var goal := -1
	var from: int = f.at(rules().place())
	var before := {from: from}
	var todo: Array[int] = [from]
	var i := 0
	while i < todo.size() and goal < 0:
		var c := todo[i]
		i += 1
		if f.centre(c).distance_to(at) <= maxf(near - 0.3, 0.6):
			goal = c
			break
		for d: int in [1, -1, f.grid, -f.grid]:
			var n := c + d
			if before.has(n) or f.blocked(n % f.grid, n / f.grid) or _walled(f.centre(c), f.centre(n)) or _fenced(c, n):
				continue
			before[n] = c
			todo.append(n)
	if goal < 0 and closest:
		for c: int in todo:
			if goal < 0 or f.centre(c).distance_squared_to(at) < f.centre(goal).distance_squared_to(at):
				goal = c
		at = f.centre(goal)
		near = 0.5
	if goal < 0:
		note("no way", {"from": str(rules().place()), "to": str(at), "cells": todo.size()})
		return false
	var way: Array[int] = [goal]
	while way[0] != from:
		way.push_front(before[way[0]])
	# only the corners matter
	for k in range(1, way.size()):
		if k == way.size() - 1 or way[k + 1] - way[k] != way[k] - way[k - 1]:
			if not await walk_to(f.centre(way[k]), 0.3, most):
				note("stuck", {"at": str(rules().place()), "to": str(f.centre(way[k])), "corner": k, "of": way.size(), "paused": main.paused, "page": main.page, "titled": main.titled,
					"mouse": Input.mouse_mode, "yaw": snappedf(rules().yaw, 0.01), "w_down_before_this_frame": Input.is_physical_key_pressed(KEY_W), "focus": tree.root.has_focus(), "way": way.map(func(c: int) -> String: return "%.1f,%.1f" % [f.centre(c).x, f.centre(c).y])})
				return false
	return await walk_to(at, near, most)

func nearest_plant(from: Vector2) -> int:
	var f: RefCounted = rules().field
	var best := -1
	var least := INF
	var mid := Vector2i(f.column(from.x), f.column(from.y))
	for ring in range(0, 40):
		for cz in range(mid.y - ring, mid.y + ring + 1):
			for cx in range(mid.x - ring, mid.x + ring + 1):
				if maxi(absi(cx - mid.x), absi(cz - mid.y)) != ring or cx < 0 or cz < 0 or cx >= f.grid or cz >= f.grid:
					continue
				var id: int = cz * f.grid + cx
				if f.hp[id] > 0 and f.centre(id).distance_to(from) < least and (not rules().penned() or rules().open_land(id)):
					least = f.centre(id).distance_to(from)
					best = id
		if best >= 0 and least < ring * f.cell:
			break
	return best

## Cut corn until the bag holds `count`, with the button held down: look at the nearest plant, walk up to it, let the hand work.
func cut_until(count: int, most := 6000) -> bool:
	return await _cut(func() -> bool: return rules().corn >= count, most)

## Look at a plant, and walk only when it is before the eyes: who walks while a slow head still turns goes round a plant for ever (Step 32; in session.gd's own
## loop still in Step 33: three plants took a minute).
func step_up_to(id: int) -> void:
	if rules().held == "rocket":                       # it is thrown (#272): the look goes to where it is to come down, and the button when it is there
		var throw: Dictionary = Throw.next(rules(), id)
		var there := _turn(throw["yaw"], throw["pitch"])
		key(KEY_W, throw["walk"] and absf(wrapf(throw["yaw"] - rules().yaw, -PI, PI)) < 0.6)
		button(there and not throw["walk"])
		return
	turn_to(rules().field.centre(id), 1.2)
	var to: Vector2 = rules().field.centre(id) - rules().place()
	key(KEY_W, to.length() > 1.3 and absf(wrapf(atan2(-to.x, -to.y) - rules().yaw, -PI, PI)) < 0.6)

## To the nearest corn that lies (#279) within `far` metres: a step towards it. False when there is none, or none that can be had: then something else is done.
var _in_vain := {}                     # corn it stood over and did not get: behind a fence, or the bag is full
func step_to_lying(far: float) -> bool:
	var r := rules()
	if r.field.lying == 0 or r.room() == 0:
		return false
	for one: Array in r.field.lying_near(r.place(), far):
		var id: int = one[1]
		if one[0] <= r.pickup() * 0.8:
			_in_vain[id] = int(_in_vain.get(id, 0)) + 1
		if int(_in_vain.get(id, 0)) > 30:
			continue
		button(false)
		turn_to(r.field.centre(id), 0.4)
		var to: Vector2 = r.field.centre(id) - r.place()
		key(KEY_W, to.length() > 0.5 and absf(wrapf(atan2(-to.x, -to.y) - r.yaw, -PI, PI)) < 0.6)
		return true
	return false

## Cut `more` plants, whatever happens to the bag meanwhile: near the machine it empties by itself.
func cut_more(more: int, most := 900) -> bool:
	var to: int = rules().harvested + more
	return await _cut(func() -> bool: return rules().harvested >= to, most)

func _cut(enough: Callable, most: int) -> bool:
	button(true)
	for i in most:
		if enough.call():
			button(false)
			key(KEY_W, false)
			return true
		if rules().held == "rocket" or rules().aimed() < 0 or rules().field.hp[rules().aimed()] <= 0:
			var id := nearest_plant(rules().place())
			if id < 0:
				break
			step_up_to(id)
		else:
			key(KEY_W, false)
		await tree.physics_frame
	button(false)
	key(KEY_W, false)
	return false

## FIXTURE: a bag without a bound, for a play that is about something else. What it holds (#266) is played by pen.gd, first_sale.gd and session.gd.
## Every new game reads the data again (a QA run is one), so it is set in every frame.
func big_bag() -> void:
	var fill := func() -> void:
		if is_instance_valid(main) and not rules().data.is_empty():
			rules().data["player"]["carry"] = 1000000
			rules().data["player"]["popcorn"] = 1000000
	fill.call()
	tree.physics_frame.connect(fill)

func write(file: String, more := {}) -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	var all := {"rows": log_rows}
	all.merge(more)
	f.store_string(JSON.stringify(all, "  "))
	f.close()

## The end of a run. The audio thread lets go of what it played in its next mix: a run that ends sooner reports a resource still in use.
func end(failures: int) -> void:
	if shots > 0:
		print("%s %d pictures were taken, and there is something to be seen in each%s" % ["ok" if flat.is_empty() else "FAIL", shots, "" if flat.is_empty() else ": not in %s" % [flat]])
		failures += flat.size()
	main.queue_free()
	var from := Time.get_ticks_msec()                # by the wall: a run may be faster than that
	while Time.get_ticks_msec() - from < 400:
		await tree.process_frame
	tree.quit(failures)
