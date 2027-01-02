extends Control
## What lies over the world: how much of this field is cut, the money, what is in the bags, and where to go when it is not in sight. Pictures and
## numbers, no sentences. A plant's health and a tool's damage are never shown.

const Look := preload("res://src/theme/look.gd")
const Hotbar := preload("res://src/view/hotbar.gd")
const Bonuses := preload("res://src/view/bonuses.gd")
const Words := preload("res://src/words.gd")
const Guide := preload("res://src/view/guide.gd")
const Keys := preload("res://src/view/keys.gd")
const Told := preload("res://src/view/told.gd")
const Flow := preload("res://src/view/flow.gd")
const UNDER := 112.0                       # where the bags begin on a thumb's glass: under the field's two lines
const GAIN_STAYS := 90                     # ticks that what a sale brought stands beside the money
const HINT_AFTER := 20 * 60               # ticks without a first blow before the mouse is drawn (the repository's rule: help comes late, or never)

var field_box: Control = null
var field_icon: TextureRect = null
var field_text: Label = null
var field_gives: Label = null             # under the count, on the same plate: what the field gives, once that is known (#285)
var cash: Label = null
var corn_text: Label = null
var popcorn_box: Control = null
var popcorn_text: Label = null
var popcorn_icon: TextureRect = null
var _had := -1                             # the corn in the bag a tick ago, and
var _got_at := -1000                       # the tick at which there last came more
var corn_icon: TextureRect = null
var dot: ColorRect = null
var way: TextureRect = null
var hint: TextureRect = null
var _click: Texture2D = Look.icon("click")
var _hand: Texture2D = Look.icon("hand")
var bags: Control = null                  # the corn and the popcorn that are carried now: these two numbers and nothing else (the owner, 2026-12-31). What the machine does is seen on the machine, and how much can be carried in the upgrades
var upgrade: Button = null                # under the money, which it spends
var upgrade_key: Label = null
var bar: Control = null                   # hotbar.gd: the tools
var bonuses: Control = null               # bonuses.gd: what the field here gives, what is given for good, and the feast when one is done
var deal: Control = null                  # before a stand: a press takes what is on it, for this much
var deal_text: Label = null
var purse: Control = null                 # the row the money is in
var _plates := ""                         # where the plates behind the numbers were drawn last
var guide: Control = null                 # guide.gd: the first run's six things, under the upgrade button
var deal_free: Label = null                # beside the price while the demo gives the tools away
var map_button: Button = null             # under the money, left of the upgrades: the map of the whole world (#263). Only where there is a world of regions
var map_key: Label = null
var robot_button: Button = null           # left of the map: the robot is called to the field the player is in (#275). Only there, and only when it is not already at work in it
var robot_key: Label = null
var keys: Control = null                  # keys.gd: how far the next key is and the keys in the pocket, left of the money (the world of regions, #258)
var turn: PanelContainer = null            # before the enclosure's gate (#265): the key and a press, or what is still to be cut for it
var turn_icon: TextureRect = null
var turn_hand: TextureRect = null
var turn_text: Label = null
var _own_key: Texture2D = Look.icon("pen_key")
var _gold_key: Texture2D = Look.icon("key")
var _lock: Texture2D = Look.icon("lock")
var _corn: Texture2D = Look.icon("corn")
var gain: Label = null                    # what the last sale brought
var _still := {"corn": 0, "popcorn": 0, "tray": 0, "hopper": 0, "cents": 0}
var _hand_had := -1                        # how many popcorn were seen in the hand, and
var _took_at := -1000                      # the tick in which one more was, and
var _brim_at := -1000                      # in which it was the last that goes in
var _gained := 0                           # what the sales of the last moment brought together, and
var _gained_at := -1000                    # the tick of the last of them
var _sale_seen := 0                        # the news read for it
var plate_of_bags := Rect2()               # where the plate behind them was drawn
var plate_of_field := Rect2()              # and the one behind the field's block
var _spilt_at := -1000                     # the tick in which the bags last shook because a corn had no place in them
var _written: Array[Label] = []
var _swell := 0.0                          # how much larger the money is written while coins come

func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	field_box = VBoxContainer.new()
	field_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field_box.add_theme_constant_override("separation", -2)
	field_box.position = Vector2(20, 16)
	add_child(field_box)
	var count := HBoxContainer.new()
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.add_theme_constant_override("separation", 10)
	field_box.add_child(count)
	field_icon = _icon("field", 44, count)
	field_text = _text(30, count)
	field_gives = _text(23, field_box)
	var right := _row(Control.PRESET_TOP_RIGHT, Vector2(-20, 16))
	purse = right
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	cash = _text(40, right)
	gain = _text(28, self)
	upgrade = Button.new()
	upgrade.icon = Look.icon("up")
	upgrade.expand_icon = true
	upgrade.flat = true
	upgrade.focus_mode = Control.FOCUS_NONE
	upgrade.size = Vector2(72, 72)
	add_child(upgrade)
	upgrade_key = _text(20, upgrade)
	upgrade_key.position = Vector2(-2, 56)
	map_button = Button.new()
	map_button.icon = Look.icon("map")
	map_button.expand_icon = true
	map_button.flat = true
	map_button.focus_mode = Control.FOCUS_NONE
	map_button.size = Vector2(64, 64)
	add_child(map_button)
	map_key = _text(20, map_button)
	map_key.position = Vector2(-2, 50)
	robot_button = Button.new()
	robot_button.icon = Look.icon("robot")
	robot_button.expand_icon = true
	robot_button.flat = true
	robot_button.focus_mode = Control.FOCUS_NONE
	robot_button.size = Vector2(64, 64)
	robot_button.visible = false
	add_child(robot_button)
	robot_key = _text(20, robot_button)
	robot_key.position = Vector2(-2, 50)
	bags = _row(Control.PRESET_BOTTOM_LEFT, Vector2(20, -76))
	corn_icon = _icon("corn", 52, bags)
	corn_icon.pivot_offset = Vector2(26, 26)
	corn_text = _text(30, bags)
	popcorn_box = HBoxContainer.new()
	popcorn_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bags.add_child(popcorn_box)
	popcorn_icon = _icon("popcorn", 52, popcorn_box)
	popcorn_icon.pivot_offset = Vector2(26, 26)
	popcorn_box.add_theme_constant_override("separation", 3)
	popcorn_text = _text(30, popcorn_box)
	dot = ColorRect.new()
	dot.size = Vector2(6, 6)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dot)
	way = _icon("arrow", 56, self)
	way.pivot_offset = Vector2(28, 28)
	hint = _icon("click", 84, self)
	deal = HBoxContainer.new()
	deal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(deal)
	_icon("coin", 56, deal)
	deal_text = _text(34, deal)
	deal_free = _text(26, deal)
	turn = PanelContainer.new()
	turn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(turn)
	var in_it := HBoxContainer.new()
	in_it.mouse_filter = Control.MOUSE_FILTER_IGNORE
	in_it.add_theme_constant_override("separation", 8)
	turn.add_child(in_it)
	turn_icon = _icon("pen_key", 54, in_it)
	turn_hand = _icon("click", 54, in_it)
	turn_text = _text(32, in_it)
	bonuses = Bonuses.new()
	add_child(bonuses)
	guide = Guide.new()
	add_child(guide)
	guide.build()
	bonuses.build()
	keys = Keys.new()
	add_child(keys)
	keys.build()
	bar = Hotbar.new()
	add_child(bar)
	bar.build(JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))["tools"])
	add_to_group("dressed")
	dress()

## What keeps the colours it was given: they are the worn theme's (#289).
func dress() -> void:
	Look.write(cash, Look.c(&"gold.money"))
	Look.write(gain, Look.c(&"good.gain"))
	Look.write(deal_free, Look.c(&"good.main"))
	for l: Label in _written:
		l.add_theme_color_override("font_outline_color", Look.c(&"edge.text", 0.9))
	var behind := Look.plate(&"key", Look.c(&"glass.plate", 0.80), 20)
	behind.set_content_margin_all(8)
	behind.content_margin_left = 16
	behind.content_margin_right = 16
	turn.add_theme_stylebox_override("panel", behind)

## All that is written of the field, also while the line of its gift is larger than its place: it swells when it is new.
func field_plate() -> Rect2:
	var all := field_box.get_rect()
	if field_gives.visible and field_gives.scale.x > 1.0:
		var line := Rect2(field_box.position + field_gives.position, field_gives.size)
		var more := field_gives.scale.x - 1.0
		all = all.merge(line.grow_individual(0.0, line.size.y * 0.5 * more, line.size.x * more, line.size.y * 0.5 * more))
	return all

## A dark, round plate behind each group of numbers: the same as behind what a field gives and what the first run asks for, so that all of it
## is one glass. The numbers stay where they were; over bright corn and a bright sky they are read as easily as over dark wood.
func _draw() -> void:
	var plate := Look.plate(&"numbers", Look.c(&"glass.plate", 0.52), 20)
	if field_text.text != "":
		plate_of_field = field_plate().grow_individual(8, 2, 14, 2)
		draw_style_box(plate, plate_of_field)
	plate_of_bags = _held().grow_individual(8, 4, 14, 4)
	draw_style_box(plate, plate_of_bags)
	var gold := Look.plate(&"money", Look.c(&"glass.plate", 0.52), 20, 2, Look.c(&"gold.edge", 0.55))
	draw_style_box(gold, purse.get_rect().grow_individual(14, 0, 10, 0))

## What is in the lower-left row and seen: the row itself is as wide as all it may ever hold. A row puts its things in their places after the tick in which
## a number changed, so the plate is drawn anew when these places are others, and not when the numbers are (#282: it stood behind half of them until one changed).
func _held() -> Rect2:
	var held := Rect2()
	for c: Control in bags.get_children():
		if c.visible:
			held = Rect2(bags.position + c.position, c.size) if held.size == Vector2.ZERO else held.merge(Rect2(bags.position + c.position, c.size))
	return held

## What is written on the keys that are shown here.
func name_keys(settings: RefCounted) -> void:
	upgrade_key.text = settings.name_of(settings.keys["upgrade"])
	guide.keys = {"hit": settings.name_of(settings.keys["harvest"]), "hand": upgrade_key.text}
	map_key.text = settings.name_of(settings.keys["map"])
	robot_key.text = settings.name_of(settings.keys["robot"])
	bar.keys = range(bar.slots.size()).map(func(i: int) -> String: return settings.name_of(settings.keys["tool_%d" % (i + 1)]))
	bar.spare_key = settings.name_of(settings.keys["tool_spare"])
	bar.more_key = settings.name_of(settings.keys["tools"])

func _row(corner: int, at: Vector2) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	row.set_anchors_and_offsets_preset(corner as Control.LayoutPreset)
	row.position += at
	return row

func _icon(id: String, side: float, parent: Control) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Look.icon(id)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(side, side)
	t.size = Vector2(side, side)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t

func _text(size_px: int, parent: Control) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_constant_override("outline_size", 9)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	_written.append(l)
	return l

const SHORT_FROM := 10000000              # from ten millions on, three digits and a letter
const STEPS := [["Qi", 1000000000000000000], ["Qa", 1000000000000000], ["T", 1000000000000], ["B", 1000000000], ["M", 1000000]]

## 1234567 -> 1,234,567; 12345678 -> 12.3M; 10^15 -> 1.00Qa. What is cut off is never rounded up: nobody is told they have what they have not.
static func number(n: int) -> String:
	if n >= SHORT_FROM or n <= -SHORT_FROM:
		var much := absi(n)
		for step: Array in STEPS:
			var one: int = step[1]
			if much >= one:
				var whole := much / one
				var part := much % one / (one / 1000)                 # thousandths of it
				return ("-" if n < 0 else "") + ("%d" % whole if whole >= 100 else ("%d.%d" % [whole, part / 100] if whole >= 10 else "%d.%02d" % [whole, part / 10])) + String(step[0])
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(-3)
	return ("-" if n < 0 else "") + s + out

static func money(cents: int) -> String:
	return "$" + number(cents / 100) + ("" if cents % 100 == 0 or cents / 100 >= SHORT_FROM else ".%02d" % (cents % 100))

var lit := false                           # something stands where the tool would strike: said by who draws it lit (main.gd), it is dear to ask twice
var call_out := false                      # there is something in the upgrades for this money
var _asked_with := -1
var _asked_at := 0

func show_tick(rules: RefCounted, paused: bool, fingers := false) -> void:
	for_fingers(fingers)
	var c: int = rules.zone
	var icon: String = {"field": "field", "hub": "home", "outside": "outside"}[rules.where()]
	if field_icon.get_meta("is", "") != icon:
		field_icon.set_meta("is", icon)
		field_icon.texture = Look.icon(icon)
	_say(field_text, "%s / %s" % [number(rules.field.cut[c]), number(int(rules.field.clusters[c]["size"]))] if c >= 0 else "")
	Look.write(field_text, Look.c(&"gold.main") if c >= 0 and rules.cleared(c) else Look.c(&"text.main"))
	_say(field_gives, Bonuses.here(rules))
	field_gives.visible = field_gives.text != ""
	var gives := Look.c(&"gold.money") if c >= 0 and rules.cleared(c) else Look.c(&"good.gives")
	if Look.c(&"edge.text").get_luminance() > 0.5:       # dark words with a light rim: tinting the whole would smear the rim (#292's review)
		field_gives.modulate = Color.WHITE
		Look.write(field_gives, gives)
	else:
		Look.write(field_gives, Look.c(&"text.main"))      # (what a theme of light plates wrote into it must not stay: #293's review)
		field_gives.modulate = gives      # green while it counts here, gold when it is cut and counts everywhere
	field_gives.pivot_offset = Vector2(0.0, field_gives.size.y * 0.5)
	field_gives.scale = Vector2.ONE * bonuses.swell()
	field_box.size = Vector2.ZERO                          # as large as what is written, and no larger than that when it is less
	keys.show_tick(rules, purse, paused, fingers)
	map_button.visible = rules.keyed() and not rules.shut_in()      # the world of two rings has no map, and in the enclosure a farm begins in there is nothing yet to look up
	robot_button.visible = rules.robot_wanted() >= 0
	robot_button.pivot_offset = robot_button.size * 0.5
	robot_button.scale = Vector2.ONE * (1.06 + 0.08 * sin(rules.tick * 0.11) if robot_button.visible and rules.bot.work == "" else 1.0)      # it breathes while the robot has nothing to do
	bonuses.show_tick(rules, Rect2(field_box.position + field_gives.position, field_gives.size) if field_gives.visible else Rect2(), upgrade.get_rect().get_center(), paused)
	var plates := "%s %s %s %s %s" % [field_plate(), field_text.text != "", purse.get_rect(), _held(), size]
	if plates != _plates:
		_plates = plates
		queue_redraw()
	guide.show_tick(rules, Rect2(upgrade.position, upgrade.size), paused, fingers)
	_still = Flow.still(rules)                              # what is still on its way through the hub is seen on its way (#281)
	_show_money(rules)
	_say(corn_text, number(rules.corn + int(_still["corn"])))
	_show_full(rules)
	var in_hand: int = rules.popcorn + int(_still["popcorn"])
	_say(popcorn_text, number(in_hand))
	var laden: bool = in_hand >= rules.popcorn_carry()
	Look.write(popcorn_text, Look.c(&"warn.full") if laden else Look.c(&"text.main"))
	if in_hand > _hand_had and _hand_had >= 0:            # it jumps for each that comes in, and twice when no more go in
		_took_at = rules.tick
		if laden:
			_brim_at = rules.tick
	_hand_had = in_hand
	var took := clampi(rules.tick - _took_at, 0, 12)
	var brim := maxi(0, rules.tick - _brim_at)
	popcorn_icon.scale = Vector2.ONE * (1.0 + maxf(0.3 * (1.0 - took / 12.0), 0.3 * absf(sin(brim * PI / 14.0)) if brim < 28 else 0.0))
	upgrade.pivot_offset = upgrade.size * 0.5
	if rules.cents != _asked_with or rules.tick < _asked_at or rules.tick - _asked_at >= 10:      # of thirty upgrades, so not in every tick
		_asked_with = rules.cents
		_asked_at = rules.tick
		call_out = rules.data["upgrades"].any(func(u: Dictionary) -> bool: return rules.can_buy(u["id"]))
	upgrade.scale = Vector2.ONE * ((1.05 + 0.07 * sin(rules.tick * 0.11) if call_out else 1.0) + 0.35 * bonuses.arrived())      # it breathes while there is something in it for this money, and hops when what a field gave for good comes to it
	upgrade.modulate = Color.WHITE if call_out else Look.faded(&"text.idle", 0.6)
	dot.position = size * 0.5 - dot.size * 0.5
	dot.color = Look.c(&"gold.aim") if lit or (rules.held == "gun" and rules.ammo + rules.corn > 0) or (rules.held == "rocket" and rules.tick >= rules.ready_at) else Look.c(&"line.white", 0.75)
	_show_deal(rules)
	_show_turn(rules, fingers)
	bar.visible = not paused
	bar.show_tick(rules)
	corn_icon.modulate = Color.WHITE if _since(rules, "empty") > 20 else Look.c(&"warn.bad")      # the gun wants a corn and there is none
	if rules.corn > _had and _had >= 0:
		_got_at = rules.tick
	_had = rules.corn
	corn_icon.scale = Vector2.ONE * (1.0 + 0.35 * clampf(1.0 - (rules.tick - _got_at) / 12.0, 0.0, 1.0))      # a corn that came in jumps, whether it was cut into the bag or picked up
	hint.visible = rules.harvested == 0 and rules.landed_at < 0 and rules.tick > HINT_AFTER and not paused
	hint.texture = _hand if fingers else _click
	hint.position = size * 0.5 + Vector2(-42, 60 + 8.0 * sin(rules.tick * 0.1))

## The bag is full: its number is orange for as long as it is. When it fills, the corn on it hops twice; when a corn that would have gone in falls to the
## ground, the whole of it shakes a little, and not again before a second has gone by.
func _show_full(rules: RefCounted) -> void:
	Look.write(corn_text, Look.c(&"warn.full") if rules.room() == 0 else Look.c(&"text.main"))
	var cut: Dictionary = Told.last(rules, "harvested")
	if rules.tick < _spilt_at:                             # another farm
		_spilt_at = -1000
	if cut.has("spills") and rules.tick - int(cut["tick"]) < 12 and int(cut["tick"]) > _spilt_at + 12 and rules.tick - _spilt_at >= 60:
		_spilt_at = rules.tick
	var vain: int = rules.tick - _spilt_at
	bags.pivot_offset = Vector2(26, bags.size.y * 0.5)
	bags.rotation = 0.05 * sin(vain * 1.15) * (1.0 - vain / 22.0) if vain < 22 else 0.0
	var filled := _since(rules, "full")
	bags.scale = Vector2.ONE * (1.0 + 0.16 * absf(sin(filled * PI / 14.0)) if filled < 28 else 1.0)

## Ticks since the last news of a kind; many when there was none lately.
static func _since(rules: RefCounted, kind: String) -> int:
	return Told.since(rules, kind)

## After a sale the sum that is written runs up to the real one while the coins come, and what came in stands beside it for a moment. Sales that follow each
## other closely are one sum: a bag that is sold in five goes, or what the robot brings meanwhile, does not write five.
func _show_money(rules: RefCounted) -> void:
	var out: int = -int(_still["cents"])                   # paid already, and not come yet
	if rules.news_count < _sale_seen:                      # another farm
		_sale_seen = 0
	for n: Dictionary in Told.fresh(rules, _sale_seen) if Told.since(rules, "sold") <= 1 else []:
		if String(n["kind"]) == "sold":
			_gained = int(n["cents"]) + (_gained if rules.tick - _gained_at < GAIN_STAYS and rules.tick >= _gained_at else 0)
			_gained_at = rules.tick
	_sale_seen = rules.news_count
	var age: int = rules.tick - _gained_at if rules.tick >= _gained_at else 1000
	_say(cash, money(rules.cents if out == 0 else (rules.cents - out) / 100 * 100))
	cash.pivot_offset = Vector2(cash.size.x, cash.size.y * 0.5)
	_swell = move_toward(_swell, 1.0 if out > 0 else 0.0, 0.10)
	cash.scale = Vector2.ONE * (1.0 + 0.20 * _swell)
	gain.visible = age < GAIN_STAYS
	if gain.visible:
		_say(gain, "+" + money(_gained))
		gain.position = Vector2(minf(size.x - 52.0 - cash.size.x * 1.2, keys.left() - 12.0) - gain.size.x, 24.0 - 10.0 * minf(1.0, age / 30.0))      # left of the money, and of the keys where there are keys
		gain.modulate.a = 1.0 - smoothstep(60.0, 90.0, age)

## Before a stand with something on it: a coin under the aim, bright when there is the money for it. What was refused shakes it.
func _show_deal(rules: RefCounted) -> void:
	var id: String = rules.robot_for_sale()
	var robot := id != ""
	id = id if robot else String(rules.offered())
	deal.visible = robot or (id != "" and not rules.owns(id))
	if not deal.visible:
		return
	var free: bool = not robot and rules.free_tools()      # a robot costs what it costs, in the demo too
	var cost := int(rules.data[id]["cents"] if robot else rules.tool(id)["cents"])
	var can: bool = free or rules.cents >= cost
	var since := _since(rules, "refused")
	_say(deal_text, money(cost))
	deal_free.visible = free                       # the price is what it will cost; here and now it is the player's for a press
	_say(deal_free, Words.say("demo_free"))
	Look.write(deal_text, Look.c(&"gold.money") if can else Look.c(&"text.main"))
	deal.modulate = Color.WHITE if can else Look.faded(&"text.cannot", 0.55, 0.9)
	deal.size = Vector2.ZERO
	deal.position = size * 0.5 + Vector2(-deal.size.x * 0.5 + (9.0 * sin(since * 1.1) * (1.0 - since / 24.0) if since < 24 else 0.0), (-150.0 if robot else 26.0) - (5.0 * absf(sin(rules.tick * 0.09)) if can else 0.0))      # over the robot's head, not on its face

## Before a gate that is locked, the enclosure's or a region's (#273): with its key, the key and a press; without it, a lock and how far its key is, in corn
## of the first field or in fields that are done. A press without the key shakes it. Only before the gate itself: from afar its lock is all there is.
func _show_turn(rules: RefCounted, fingers: bool) -> void:
	var own: bool = rules.pen_faced()
	var g: int = -1 if own else rules.gate_faced()
	turn.visible = own or g >= 0
	if not turn.visible:
		return
	var next: bool = own or g == rules.next_gate()          # the keys fit the gates in their order
	var has: bool = rules.pen_key() if own else next and rules.keys_held() > 0
	turn_icon.texture = (_own_key if own else _gold_key) if has else _lock
	turn_hand.visible = next
	turn_hand.texture = (_hand if fingers else _click) if has else (_corn if own else _gold_key)
	turn_text.visible = next and not has
	if own:
		var k: int = rules.pen_field()
		_say(turn_text, "%d/%d" % [rules.field.cut[k], int(rules.field.clusters[k]["size"])])
	elif next:
		var gauge: Dictionary = rules.gauge()
		_say(turn_text, "%d/%d" % [gauge["have"], gauge["need"]])
	var since := _since(rules, "pen_locked" if own else "locked")
	turn.size = Vector2.ZERO
	turn.position = size * 0.5 + Vector2(-turn.size.x * 0.5 + (9.0 * sin(since * 1.1) * (1.0 - since / 24.0) if since < 24 else 0.0), -130.0 - turn.size.y - (6.0 * absf(sin(rules.tick * 0.09)) if has else 0.0))      # above the lock: it is lower than the eyes, so that nothing it says is ever drawn over the keyhole

## The left thumb has the lower corner: then the bags are under the field's count.
func for_fingers(yes: bool) -> void:
	bags.position = Vector2(20, UNDER) if yes else Vector2(20, size.y - 76)      # a thumb's glass: under the count and what the field gives
	upgrade.size = Vector2.ONE * (92.0 if yes else 72.0)
	upgrade.position = Vector2(size.x - upgrade.size.x - 14.0, 72.0)
	upgrade_key.visible = not yes
	map_button.size = Vector2.ONE * (80.0 if yes else 64.0)
	map_button.position = Vector2(upgrade.position.x - map_button.size.x - (16.0 if yes else 14.0), 72.0 + (upgrade.size.y - map_button.size.y) * 0.5)
	map_key.visible = not yes
	robot_button.size = map_button.size
	robot_button.position = map_button.position - Vector2(robot_button.size.x + (16.0 if yes else 14.0), 0.0)
	robot_key.visible = not yes
	bar.place(size, yes)

func _say(l: Label, words: String) -> void:
	if l.text != words:                                # a label that is told the same lays itself out again all the same
		l.text = words

## The arrow at the rim: where the wanted building is when it is not in sight.
func point(view: Node3D, to: Variant, gold := false) -> void:
	way.modulate = Look.marked(&"gold.main") if gold else Color.WHITE      # gold: to the gate the key in the pocket opens
	if to == null:
		way.visible = false
		return
	var seen: Vector3 = (view.camera as Camera3D).global_transform.affine_inverse() * (to as Vector3)
	var at: Vector2 = view.on_glass(to) if seen.z < -0.1 else Vector2.ZERO      # on the glass as the player sees it, also where it shows the game on its side
	var room := Rect2(Vector2.ZERO, size).grow(-90.0)
	way.visible = seen.z >= -0.1 or not room.has_point(at)
	if not way.visible:
		return
	var out := Vector2(seen.x, -seen.y * 0.4).normalized()
	if seen.z >= -0.1:
		out = Vector2(signf(seen.x) if absf(seen.x) > 0.01 else 1.0, 0.15).normalized()
	var half := room.size * 0.5
	var far := minf(half.x / maxf(absf(out.x), 0.001), half.y / maxf(absf(out.y), 0.001))
	way.position = size * 0.5 + out * far - way.pivot_offset
	way.rotation = out.angle()
