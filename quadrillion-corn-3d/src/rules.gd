extends RefCounted
## The rules, with no screen in them. One call of step() is one tick (a sixtieth of a second); what a player does arrives as an intent.
## Everything a rule needs is a variable of this object (and of `field`, the corn), so a save, a test and Studio see the player's game.
##
## Rules here never ask for the time of day, a frame's length or the global random generator. Every number is data (data/rules.json),
## and which of them the owner has confirmed is written in design/DESIGN.md.

const Field := preload("res://src/field.gd")
const WorldPlan := preload("res://src/world_plan.gd")
const Robot := preload("res://src/robot.gd")
const Porter := preload("res://src/porter.gd")
const TICKS_PER_SECOND := 60
const DT := 1.0 / TICKS_PER_SECOND
const MOST_NEWS := 640                 # three of the largest rockets, a plant each, and all that is picked up while they fall
const WHOLE := 10000                 # a bonus is counted in basis points, ten-thousandths: 0.3% is 30
const PARTS := 1000000000            # of a tick, in which what is left of a wait is counted

## What a player can want in one tick. `move`: x to the right, y forward, at most 1 long. `look`: radians to the left and up.
## `buy`: the name of an upgrade, or "". `tool`: the name of the one to take into the hand, or "".
const NOTHING := {"move": Vector2.ZERO, "look": Vector2.ZERO, "jump": false, "sprint": false, "harvest": false, "buy": "", "tool": "", "call": false, "rest": false, "rest_porter": false}

var data: Dictionary = {}            # data/rules.json
var field := Field.new()             # the corn
var solids: Array[Rect2] = []        # what never moves out of the way: walls, the machine, the stall, the stands, the dummies
var heights: PackedFloat32Array = [] # and how high each is: what is looked or thrown over it does not meet it

var tick := 0                        # ticks since the run began: the game's one clock
var pos := Vector3.ZERO              # the player's feet
var going := Vector2.ZERO            # metres a second over the ground
var runs := false                      # whether the last step was a run (#270). Not saved: it is what the hands ask for now
var over_fence := false                # and whether it began over a low fence, and which way one slips off its top. Not saved: found anew
var slips := Vector2.ZERO
var rising := 0.0                    # metres a second upwards
var yaw := 0.0                       # 0 looks to -z, growing to the left
var pitch := 0.0                     # up is positive
var walked := 0.0                    # metres walked: the step of the feet
var ready_at := 0                    # the tick from which the hand can strike again
var struck_at := -1000               # the tick of the last strike
var landed_at := -1000               # the tick a plant was last struck by one: what is thrown at the sky or shot at a dummy reaches none (#272)
var holding := false                 # whether the player wants to strike in this tick: the hand draws back before the next blow

var corn := 0                        # in the bag
var popcorn := 0                     # in the other bag
var falling: Array = []              # corn on its way to the ground (#279), the oldest first: [plant, the tick from which it lies there]. What lies is in `field`
var _none_at := Vector2.INF          # where it was last asked what lies about, and
var _none_in := 0.0                  # how far one can go from there before anything can be in reach: so it is not asked in every tick. Not saved
const ECON := 3                      # 3: each tool has upgrades of its own (#268). 2: ten corn are one popcorn (0.1.2). 1: they were ten, and "yield" added to them
var econ := ECON                     # the rules of money this run was last saved under
var came_from := ECON                # and those of the save it was read from: not saved. main.gd keeps a copy of an older one
var plan: RefCounted = null          # the world of regions (world_plan.gd), where the data asks for it (#257); null in the world of two rings, which is the one that is published
var carried := ""                    # the save was of another world ("rings") and its corn was carried over field by field: not saved, and main.gd keeps a copy of it
var old_land := false                # the save was of the map before the starter field: not saved, and main.gd keeps a copy of it too
var cents := 0                       # money, in hundredths
var hopper := 0                      # corn that waits in the machine for its turn: whole batches, and what the robot brought last when it had no more to cut
var popping_until := 0               # the tick what pops in the machine is done; 0: nothing pops
var popping := 0                     # batches that pop together
var tray := 0                        # popcorn that waits in the machine
var harvested := 0                   # plants cut in this run
var sold := 0                        # popcorn sold in this run

var made := 0                        # popcorn made in this run

var tools: Dictionary = {}           # tool -> true, for each that was paid. The hand is not in it: everyone has one
var held := "hand"                   # the tool in the hand
var spare := ""                      # the last tool held that has no key of its own (#296): the one place beside the five on the glass. "" until there is one
var lance_at := 0                    # the tick from which the solar lance has its light again (#297). Its own, and not ready_at: ten seconds are the lance's to wait, and not the hand's that is taken up meanwhile
var wave: Dictionary = {}            # the quake ring's wave while it goes out (#299): {x, z, y, fired}. Saved, as the disc is
var flung: Dictionary = {}           # the returning disc while it is out (#298): {x, z, dx, dz, gone_m, pass, fired, struck}. Empty: in the hand. Saved: a farm put away while it flies finds it flying
var queued := false                  # a press that came while the hand was busy, and waits for it. Saved: a farm put away in that fifth of a second goes on as if it had not been (tests/test_save.gd found it)
var spinning := false                # the orbit reapers turn (#297): a press sets them going and another stops them. Never saved: a farm that is opened finds them still
var reaped: Dictionary = {}          # plant -> the tick a reaper last went through it: each has its own rest, however many blades pass. Not saved either
var later: Dictionary = {}           # tool -> whether it was a gift, for what a save owns and this build does not have: kept, written back, never held. Not a variable of the run
var later_owned: Dictionary = {}     # and upgrade -> its level, the same way: what was bought for a tool of a later build is not lost on the way through this one
var guide := 0                       # how many of the first run's things are done (asks)
var asks: Array[String] = []         # what the first run asks for, in this order: GUIDE, and where the farm begins in an enclosure GUIDE_PEN after it. Not saved: it follows from the plan
var guide_last := ""                 # what was done last, for the screen; "" after a save was read. Not saved
var moved_at := 0                    # the tick of the last move towards what is asked, and
var _seen := 0                       # what it was known by. Not saved: who comes back has twenty seconds again
var guide_at := -100000              # the tick at which the last of them was done: the screen says so for a moment
var gifts: Dictionary = {}           # tool -> true: taken for nothing under the demo's rule. Saved; no rule reads it yet (RELEASE.md says what a paid game will do with it)
var looked := 0                      # the dearest tool the player has stood before with the money for it, by its price
var used := false                   # the button is down since it took a tool from its stand or turned a key: that press strikes nothing. Not saved
var ammo := 0                        # what an older farm had put into the gun (#282: until then one corn went in and was up to fifteen popcorn). It is paid for and is fired first; nothing ever adds to it
var clip := 0                        # the shots until the gun has to be made ready again. It is a pause and no store: what is fired is paid as it is fired
var shots: Array = []                # popcorn in the air: [x, y, z, and the metres a second along each, the tick it is gone]
var flying: Array = []               # the rockets in the air, the oldest first: {from: [x, y, z], way: [the metres a second along each], drop: what it falls by, fired: the tick}. All of it as it was at the launch
var qa := false                      # QA access: every tool can be held, none is owned by it. Never in a release (main.gd set_qa), never in the player's save

var zone := -1                       # the field the player is in, by its place in field.clusters; -1 in none. As of the end of the last tick
var zone_since := 0                  # the tick it became that
var found: Array = []                # the fields whose gift is known (#260), by their ids, in the order in which they were found. A gift is known when the player has stood in the field or within a hand's reach of its corn, or when the field was wholly cut from afar
var gives: Dictionary = {}           # field -> the stat it gives, as it was dealt when this farm began. Saved: reading a farm again deals nothing anew
var gifts_now: Array = []            # what each field gives, by its place in field.clusters: {field, stat, bp}. Not saved: it follows from `gives` and the data
var lasting: Dictionary = {}         # stat -> basis points from every field that is wholly cut. Not saved: it follows from the corn, so it cannot be given twice
var cleared_at: Dictionary = {}      # field -> the tick its last plant fell: for the show, and in which order. No rule asks it
var early := 0                       # parts of a tick (of PARTS) by which the last wait was longer than it had to be: the next is that much shorter
var small := 0                       # ten-thousandths of a cent that were earned and are not yet paid: the next sale pays them

var robot := false                    # whether the player has the harvest robot (#275), and
var bot: RefCounted = null           # the robot itself (robot.gd); null until then. Saved under its own name
var porter := false                  # and the delivery robot (#284), and
var porter_bot: RefCounted = null    # that one itself (porter.gd), in the same way
var ledger: Dictionary = {"done": [], "opened": [], "crossed": []}      # keys and gates (#258, #259): the fields that were wholly cut, each once and in their order; the gates a key was spent on; the gates that were then walked through. All else of keys and fences follows from these
var landmarks: Array = []            # the trees and large rocks of the world of regions (world_plan.landmarks), each a solid of `solids`. Not saved: they follow from the plan and the map
var fences: Array = []               # the pieces of fence and the gates' openings (world_plan.fences), as the plan lays them. Not saved
var fence_high := PackedFloat32Array()      # how high each stands now: tall, low, or nothing (an open gate). Not saved: it follows from the ledger
var pen: Dictionary = {}             # the enclosure a new farm begins in (world_plan.enclosure, #265); empty in the world of two rings. Not saved: it follows from the plan
var before_pen := false              # whether the save that was read is older than the enclosure: read, never written. main.gd keeps a copy of it
var pen_at := PEN_STANDS             # the tick the enclosure's key was turned; PEN_STANDS before that, PEN_GONE in a farm that is older than the enclosure
var owned: Dictionary = {}           # upgrade -> how many times it was bought
var named: Dictionary = {}           # the upgrades of the data by their name, and
var paged: Dictionary = {}           # their pages: made in begin(), never saved
var extra: Dictionary = {}           # what they add to a number of the data, by its key ("hand.damage" -> 10). Not saved: it follows from `owned`
var luck := RandomNumberGenerator.new()
var news: Array = []                 # what happened, for the screen and for Studio: {kind, tick, ...}; the last MOST_NEWS
var news_count := 0

func begin(rows: Dictionary, luck_seed: int) -> void:
	data = rows
	named = {}
	for u: Dictionary in data["upgrades"]:
		named[u["id"]] = u
	paged = {}
	for t: Dictionary in data["tabs"]:
		paged[t["id"]] = t
	econ = ECON
	came_from = ECON
	carried = ""
	plan = null
	if data["world"].get("layout", "rings") == "regions" and data.get("world_plan") is Dictionary:
		plan = WorldPlan.new()
		plan.read(data["world_plan"], data["world"]["hub"])
	field.plant(data["world"], int(data["plant"]["hp"]), plan)
	solids = []
	heights = []
	for w in data["walls"]:
		_solid(Rect2(float(w["x0"]), float(w["z0"]), float(w["x1"]) - float(w["x0"]), float(w["z1"]) - float(w["z0"])), 3.5)
	for id in ["machine", "stall"]:
		var b: Dictionary = data[id]
		_solid(Rect2(float(b["x"]) - float(b["half_x"]), float(b["z"]) - float(b["half_z"]), 2.0 * float(b["half_x"]), 2.0 * float(b["half_z"])), 2.4)
	for t in data["tools"]:
		if t.has("stand"):
			_solid(Rect2(stand(t) - Vector2.ONE * float(data["house"]["stand_half"]), Vector2.ONE * 2.0 * float(data["house"]["stand_half"])), 0.64)
	landmarks = plan.landmarks(field) if plan != null else []      # trees and large rocks (#262): each is a solid, as high as it stands over its own ground. Before the dummies, which are the last of the list (_ends)
	for l: Dictionary in landmarks:
		_solid(l["solid"], float(l["high"]) + ground((l["solid"] as Rect2).get_center()))
	if plan != null:                                 # the robot's shed, on the way to the house
		_solid(Rect2(shed_at() - Vector2(data["robot"]["shed_half"][0], data["robot"]["shed_half"][1]), 2.0 * Vector2(data["robot"]["shed_half"][0], data["robot"]["shed_half"][1])), 1.5)
	for d in data["dummies"]:
		_solid(Rect2(float(d["x"]) - float(d["half_m"]), float(d["z"]) - float(d["half_m"]), 2.0 * float(d["half_m"]), 2.0 * float(d["half_m"])), float(d["height_m"]))
	tick = 0
	pos = Vector3(float(data["spawn"]["x"]), 0.0, float(data["spawn"]["z"]))
	going = Vector2.ZERO
	rising = 0.0
	yaw = deg_to_rad(float(data["spawn"]["yaw_deg"]))
	pitch = 0.0
	walked = 0.0
	ready_at = 0
	struck_at = -1000
	landed_at = -1000
	holding = false
	corn = 0
	popcorn = 0
	cents = 0
	hopper = 0
	popping_until = 0
	tray = 0
	harvested = 0
	sold = 0
	made = 0
	popping = 0
	tools = {}
	gifts = {}
	spinning = false
	wave = {}
	flung = {}
	queued = false
	reaped = {}
	lance_at = 0
	later = {}                                     # (a farm that begins owns nothing of the one before it: the three slots share these rules, #296's review)
	later_owned = {}
	held = "hand"
	spare = ""
	looked = 0
	ammo = 0
	clip = 0
	shots = []
	flying = []
	falling = []
	_ask_anew()
	used = false
	robot = false
	bot = null
	porter = false
	porter_bot = null
	owned = {}
	extra = {}
	cleared_at = {}
	ledger = {"done": [], "opened": [], "crossed": []}
	found = []
	_deal(luck_seed)
	fences = plan.fences() if plan != null else []
	_fence_up()
	pen = plan.enclosure() if plan != null else {}
	pen_at = PEN_STANDS
	before_pen = false
	asks.assign(GUIDE + (GUIDE_PEN if not pen.is_empty() else []))
	early = 0
	small = 0
	_count_up()
	zone = here()
	zone_since = 0
	news = []
	news_count = 0
	luck.seed = luck_seed
	guide = 0
	guide_at = -100000
	guide_last = ""
	_near_at = Vector2.INF
	runs = false
	over_fence = false
	slips = Vector2.ZERO
	moved_at = 0
	_seen = 0
	_tell("begun", {})

func _solid(box: Rect2, high: float) -> void:
	solids.append(box)
	heights.append(high)

func step(want: Dictionary = NOTHING) -> void:
	tick += 1
	if want["buy"] != "":
		buy(want["buy"])
	if want["tool"] != "":
		hold(want["tool"])
	_turn(want["look"])
	_walk(want["move"], want.get("sprint", false))
	_jump(want["jump"])
	_enter()
	var pressed: bool = want["harvest"] and not holding
	holding = want["harvest"]
	queued = queued and holding                    # a button that was let go waits for nothing
	used = used and holding and not pressed
	_shop(pressed)
	_shed(pressed)
	if holding and not used and not _pen_gate(pressed) and not _gate(pressed):             # before a locked gate the hand has the gate to do, and nothing else
		strike(pressed)
	_pen_falls()
	_fly()
	_wave_goes()
	_disc_flies()
	_reap()
	_gather()
	if bot != null:
		_tell_robot(want)
		bot.step(self)
	_pop()
	_sell()
	if porter_bot != null:                          # after the player: of what both could take in this tick the player has had theirs
		_tell_porter(want)
		porter_bot.step(self)
	_guide()

## A number of the data as it is for this player now: "machine.ticks", "hand.damage", … Every rule that an upgrade may change asks here.
func value(key: String) -> int:
	return int(data[key.get_slice(".", 0)][key.get_slice(".", 1)]) + int(extra.get(key, 0))

# ---- the fields' bonuses: in a field its own, and for good once it is wholly cut ----------------------------------------------------

## What a field gives: {field, stat, bp}. The truth, for the rules. What a player may see of it is shown().
func buff(k: int) -> Dictionary:
	return gifts_now[k]

## What each field gives is dealt, once, when a farm begins (#260). In the world of two rings, as the data has it. In the world of regions the same
## gifts are shuffled over the fields (as many of each as the data has, and the first field keeps its own), so that a field's name, place or size
## says nothing about its gift. The shuffle has its own dice, made from the farm's seed: the rules' luck is not touched by it.
func _deal(luck_seed: int) -> void:
	gives = {}
	var stats: Array = []
	var ids: Array = []
	for b: Dictionary in data["buffs"]:
		gives[b["field"]] = b["stat"]
		if plan != null and not _starter(b["field"]):
			ids.append(b["field"])
			stats.append(b["stat"])
	if plan != null:
		var dice := RandomNumberGenerator.new()
		dice.seed = hash([luck_seed, "gifts"])
		for i in range(stats.size() - 1, 0, -1):          # Fisher and Yates
			var j := dice.randi_range(0, i)
			var t: String = stats[i]
			stats[i] = stats[j]
			stats[j] = t
		for i in ids.size():
			gives[ids[i]] = stats[i]
	_gifts()

func _starter(id: String) -> bool:
	return field.starter() >= 0 and field.clusters[field.starter()]["id"] == id

## What each field gives, from `gives`; a field the deal does not know gives what the data says.
func _gifts() -> void:
	gifts_now = []
	for c: Dictionary in field.clusters:
		var gift := {"field": c["id"], "stat": "", "bp": 0}
		for b: Dictionary in data["buffs"]:
			if b["field"] == c["id"]:
				gift = {"field": c["id"], "stat": String(gives.get(c["id"], b["stat"])), "bp": int(b["bp"])}
		gifts_now.append(gift)

## Whether the gift of a field is known to the player.
func known(k: int) -> bool:
	return field.clusters[k]["id"] in found

## What a player may be shown of a field's gift: the gift once it is known, and until then nothing. Everything on the glass and on a map asks here.
func shown_gift(k: int) -> Dictionary:
	return buff(k) if known(k) else {"field": field.clusters[k]["id"], "stat": "", "bp": 0}

## A field's gift becomes known, once. `how`: "contact" (the player is in it, or at its corn) or "done" (its last plant fell, from wherever).
func _find(k: int, how: String) -> void:
	if known(k):
		return
	found.append(field.clusters[k]["id"])
	_tell("found", {"field": field.clusters[k]["id"], "stat": buff(k)["stat"], "bp": int(buff(k)["bp"]), "how": how})

func cleared(k: int) -> bool:
	return field.cut[k] >= int(field.clusters[k]["size"])

## What the field the player is in adds while it stands. A cleared one adds nothing here: what it gave is in `lasting`.
func local(stat: String) -> int:
	return int(buff(zone)["bp"]) if zone >= 0 and not cleared(zone) and buff(zone)["stat"] == stat else 0

## All of a stat's basis points that count now: "harvest", "price" or "walk".
func bonus(stat: String) -> int:
	return int(lasting.get(stat, 0)) + local(stat)

## What the fields that are done give, in the order in which they were done: the page of upgrades has its rows in that order (sums.gd).
func _count_up() -> void:
	lasting = {}
	for k: int in _as_they_fell():
		if buff(k)["stat"] != "":
			lasting[buff(k)["stat"]] = int(lasting.get(buff(k)["stat"], 0)) + int(buff(k)["bp"])

## The fields that are done, in the order in which they were, as far as that is known.
func _as_they_fell() -> Array:
	var late: Array = range(field.clusters.size()).filter(cleared)
	late.sort_custom(func(a: int, b: int) -> bool:
		var at_a := int(cleared_at.get(field.clusters[a]["id"], 0))
		var at_b := int(cleared_at.get(field.clusters[b]["id"], 0))
		return at_a < at_b or (at_a == at_b and a < b))
	return late

func _enter() -> void:
	var now := here()
	if now != zone:
		zone = now
		zone_since = tick
	if zone >= 0:
		_find(zone, "contact")

## Until the next blow: so many ticks at the harvest speed there is now, which the tree and the fields add to, whatever is in the hand. 0.3% of a second is a fifth of a tick, so what a whole tick is too long is
## kept and taken off the next wait. Blow after blow is as fast as the bonus says to the tick, and never faster.
func _wait(ticks: int) -> void:
	if tick > ready_at:
		early = 0                                  # the hand rested: nothing is saved up by that
	var exact := ticks * PARTS * WHOLE / (WHOLE + bonus("harvest") + (value("player.harvest_pct") - 100) * 100) - early
	var whole := (exact + PARTS - 1) / PARTS
	early = whole * PARTS - exact
	ready_at = tick + whole

## A price with its bonus, in whole cents. What is less than a cent is kept for the next sale: selling one by one or all at once pays the same.
## `by_hand`: the player sells it. What a field adds only where the player stands is no part of what somebody else sells at the stall meanwhile.
func _pay(plain: int, by_hand := true) -> int:
	var more := bonus("price") if by_hand else int(lasting.get("price", 0))
	var parts := plain % WHOLE * more + small
	small = parts % WHOLE
	return plain + plain / WHOLE * more + parts / WHOLE

# ---- upgrades: money makes a number of the data better, for good ------------------------------------------------------------------

func upgrade(id: String) -> Dictionary:
	return named.get(id, {})

func level(id: String) -> int:
	return int(owned.get(id, 0))

## The page of an upgrade ("common", or a tool's), and whether that page can be used: a tool's upgrades are for who has the tool (#268).
func tab_open(tab: String) -> bool:
	var t: Dictionary = paged.get(tab, {})
	return _is_there(t) and (not t.has("tool") or usable(String(t["tool"])))

## The pages there are. One with a `when` is there only once that variable of this run is true: until then nothing says that it will be.
func tabs() -> Array:
	return data["tabs"].filter(_is_there)

func _is_there(t: Dictionary) -> bool:
	if t.is_empty() or (t.has("when") and not (get(String(t["when"])) is bool and get(String(t["when"])))):
		return false
	# the page of a tool beyond the five first is there once the tool is the player's, and not before (#296): nineteen tabs with locks on fourteen are no way
	# to find one's own. The five keep their tabs, locked or not, as they had them
	return not t.has("tool") or tool(String(t["tool"])).has("key") or usable(String(t["tool"]))

## Whether the player has come so far that it is there at all. What is not shown cannot be bought. What was bought is always there.
func shown(id: String) -> bool:
	var u := upgrade(id)
	if u.is_empty():
		return false
	if level(id) > 0:
		return true
	if not tab_open(String(u["tab"])):
		return false
	if not _is_there(u):                                 # (it is about something this run has not got yet: the second robot)
		return false
	if u.has("with") and not u["with"].any(usable):      # it is about what these tools leave: who has none of them has no use for it
		return false
	for n in u["needs"]:
		if level(n) < int(u["needs"][n]):
			return false
	return true

## What the next one costs, in hundredths; -1 when there is no next one.
func price(id: String) -> int:
	var all: Array = upgrade(id).get("cents", [])
	return int(all[level(id)]) if level(id) < all.size() else -1

## Asked of every upgrade in every frame (the button that calls out): what is dear is left out first.
func can_buy(id: String) -> bool:
	var cost := price(id)
	return cost >= 0 and cents >= cost and shown(id) and tab_open(String(upgrade(id)["tab"]))

func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	var paid := price(id)
	var offered := id == "bag" and mission() == "bag"
	cents -= paid
	owned[id] = level(id) + 1
	_add_up()
	_tell("bought", {"id": id, "level": level(id), "cents": paid})
	if offered:                                    # said as done, like a step; it is none
		guide_last = "bag"
		guide_at = tick
		_tell("guided", {"done": "bag", "step": guide})
	return true

func _add_up() -> void:
	extra = {}
	for u in data["upgrades"]:
		for key in u["adds"]:
			for i in level(u["id"]):
				extra[key] = int(extra.get(key, 0)) + int(u["adds"][key][i])

## Until 0.1.11 one upgrade, "grip" for $250, made the rake, the vacuum and the hand stronger. Now each has its own (#268). Who paid for the one has all
## three, once: a run saved since then says so itself (`econ`).
const GRIP_WAS := 25000
func _split_grip() -> void:
	if level("grip") > 0:
		for id: String in ["fist", "nozzle"]:
			owned[id] = maxi(level(id), 1)
		_add_up()

## The rows of cells a tool strikes, as they are for this player: each `wide` cells wider, and `deep` more of them, which go on as the last two do.
func rows(id: String) -> Array:
	return disc(value(id + ".across")) if data[id].has("across") else rows_of(id, value(id + ".wide"), value(id + ".deep"))

## A round patch so many cells across, row by row: each cell whose middle lies in the circle (the owner, 2026-12-31: a burst is round). 9 across are 69 cells.
## An odd number: its middle is a cell.
static func disc(across: int) -> Array:
	var out: Array = []
	for j in across:
		var off := j - (across - 1) * 0.5
		out.append(2 * floori(sqrt(across * across * 0.25 - off * off)) + 1)
	return out

func rows_of(id: String, wide: int, deep: int) -> Array:
	var out: Array = data[id]["rows"].map(func(w: float) -> int: return int(w) + wide)
	for i in deep:
		out.append(2 * int(out[-1]) - int(out[-2]))
	return out

# ---- the first run: six things, one at a time ---------------------------------------------------------------------------------------

const GUIDE := ["hit", "one", "ten", "pop", "sell", "hand"]      # what the first run asks for, in this order
const GUIDE_TEN := 10
const GUIDE_PEN := ["field", "gate"]                                 # and, where the farm begins in an enclosure (#265): the whole first field, and its gate

## Whether one of the six is done. Each is read from what has really happened in this farm, never from a press or an open page: a blow that
## reached a plant, a plant that fell, ten of them, a popcorn that was made here and taken out, one that was sold, the first hand that was paid.
func guide_done(what: String) -> bool:
	match what:
		"hit":
			return landed_at >= 0 or harvested > 0
		"one":
			return harvested >= 1
		"ten":
			return harvested >= GUIDE_TEN
		"pop":
			return made - tray >= 1 or sold >= 1
		"sell":
			return sold >= 1
		"hand":
			return level("hand") >= 1
		"field":
			return pen_key() or not penned()
		"gate":
			return not penned()
	return true

## How many of the six are behind the player. It only ever grows; several at once in one tick are one step each, and the tick of the last is kept
## for the screen. Whatever order things are done in, and with whatever tool, the next one shown is the first that is not done.
func _guide() -> void:
	while guide < asks.size() and guide_done(asks[guide]):
		guide += 1
		guide_at = tick
		guide_last = asks[guide - 1]
		_tell("guided", {"done": guide_last, "step": guide})
	if guide < asks.size():
		var seen := hash(_so_far())
		if seen != _seen:
			_seen = seen
			moved_at = tick

## What the first run asks for now: "" when all of them are done.
func guide_now() -> String:
	return asks[guide] if guide < asks.size() else ""

const HELP_AFTER := 20 * TICKS_PER_SECOND                            # without a move towards what is asked: then there is more help (the repository's rule)
const BAG_FOR := 40 * TICKS_PER_SECOND                               # so long is the first bag offered

## The mission on the screen: the step — or the first bag (#269), for a while, once the hand is bought and the money for it is there. That one is an
## offer and no step: the field goes on being counted under it, and it goes by itself when it is not taken.
func mission() -> String:
	var now := guide_now()
	return "bag" if now == "field" and level("bag") == 0 and tick - guide_at < BAG_FOR and can_buy("bag") else now

## What moves towards the mission of now, in numbers. When none of them has changed for twenty seconds the player is stuck.
func _so_far() -> Array:
	var now := mission()
	match now:
		"hit", "one", "ten", "field":
			return [now, harvested, landed_at]
		"pop":
			return [now, corn / 10, hopper, tray, popping_until]
	return [now]

func stuck() -> bool:
	return guide < asks.size() and tick - moved_at >= HELP_AFTER

## The standing plant nearest to the player in the field a farm begins with, or -1: where a player who is stuck is led.
func nearest_left() -> int:
	var k := pen_field() if plan != null else field.starter()
	var best := -1
	var least := INF
	for id: int in (field.cells_of(k) if k >= 0 else PackedInt32Array()):
		if field.standing(id):
			var far: float = place().distance_squared_to(field.centre(id))
			if far < least:
				least = far
				best = id
	return best

# ---- tools: paid once in the house, for good -----------------------------------------------------------------------------------

func tool(id: String) -> Dictionary:
	for t in data["tools"]:
		if t["id"] == id:
			return t
	return {}

func stand(t: Dictionary) -> Vector2:
	return Vector2(float(t["stand"][0]), float(t["stand"][1]))

func owns(id: String) -> bool:
	return id == "hand" or tools.has(id)

## Whether it can be taken into the hand: it is the player's, or this is a QA run.
func usable(id: String) -> bool:
	return owns(id) or (qa and not tool(id).is_empty())

func hold(id: String) -> bool:
	if id == held or not usable(id):
		return false
	var was := held
	held = id
	queued = false                                 # a press that waited was for the tool that is put away: the one taken up has not been pressed
	if spinning:                                   # what is put away stands still
		spinning = false
		_tell("roll" if was == "harvest_roller" else "orbit", {"on": false, "of": was})
	if not tool(id).has("key"):
		spare = id
	ready_at = maxi(ready_at, tick + int(data["house"]["draw_ticks"]))      # nothing is gained by changing in the middle of a blow
	_tell("held", {"id": id})
	return true

## How a tool finds what it strikes and when (`act` in the data). Whatever the way, what happens to a plant that is struck is one thing for all of them
## (_blow): nothing of a region that is not open loses anything; a plant that dies counts for its field, its gift and its key there and then; its corn
## goes into the bag while there is room if the tool gathers, and else falls where it stood and lies there until somebody comes by (#279). A full bag
## stops no tool. A new way is added here, in targets() or strike(), and to tests/test_arsenal.gd, which holds every tool of the data to this.
const ACTS: Array[String] = ["blow", "rows", "shoot", "blast", "beam", "orbit", "arc", "disc", "chain", "quake", "roll", "fan"]

## The tool that has this key of the five (1-5), or "".
func keyed_tool(key: int) -> String:
	for t in data["tools"]:
		if int(t.get("key", 0)) == key:
			return t["id"]
	return ""

## The tools that have a key and a place on the glass of their own, in the order of their keys.
func quick() -> Array:
	var all: Array = data["tools"].filter(func(t: Dictionary) -> bool: return t.has("key"))
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["key"]) < int(b["key"]))
	return all.map(func(t: Dictionary) -> String: return t["id"])

## The next usable tool in the order of the slots, or the one before it: for a wheel.
func next_tool(way: int) -> String:
	var all: Array = data["tools"].map(func(t: Dictionary) -> String: return t["id"]).filter(usable)
	return all[posmod(all.find(held) + way, all.size())]

func in_house() -> bool:
	var h: Dictionary = data["house"]
	return Rect2(float(h["x0"]), float(h["z0"]), float(h["x1"]) - float(h["x0"]), float(h["z1"]) - float(h["z0"])).has_point(place())

## The tool whose stand the player is before and looks at, or "".
func offered() -> String:
	var best := ""
	if not in_house():
		return best
	var most := -INF
	for t in data["tools"]:
		if t.has("stand"):
			var to := stand(t) - place()
			var straight := to.normalized().dot(ahead())
			var much := straight - 0.05 * to.length()       # of two in one line the one in front is meant, and not the one that stands behind it (#296: with eighteen stands they stand in rows)
			if to.length() <= float(data["house"]["reach_m"]) and straight > 0.8 and much > most:
				most = much
				best = t["id"]
	return best

## A press before a stand takes what is on it, if there is the money. A button that was already down when the player came there buys nothing.
func _shop(pressed: bool) -> void:
	if not in_house():
		return
	for t in data["tools"]:
		if cents >= int(t["cents"]):
			looked = maxi(looked, int(t["cents"]))
	if free_tools() and guide >= asks.size():       # all of them can be taken: once one has been in the house since the first run was done, the arrow rests
		looked = data["tools"].map(func(t: Dictionary) -> int: return int(t["cents"])).max()
	var id := offered() if pressed else ""
	if id == "" or owns(id):
		return
	var cost := 0 if free_tools() else int(tool(id)["cents"])
	if cents < cost:
		_tell("refused", {"id": id, "cents": cost})
		used = true                                  # the press was the stand's: the tool in the hand does nothing with it (a disc was thrown through the shop, the QA of #298)
		return
	cents -= cost
	tools[id] = true
	if free_tools():
		gifts[id] = true                             # taken in the demo, for nothing: a paid game to come can tell them from those that were paid
	used = true
	_tell("got", {"id": id, "cents": cost})
	hold(id)

## The demo's rule (data `policy.tools`): "demo" and every tool on a stand is the player's for a press before it, whatever is in the purse. The price
## stays written on it. "paid", or anything else, and it costs what is written. Nothing but this function asks, and nothing but the data answers:
## a QA run, a debug build or a save cannot make a paid game give tools away.
func free_tools() -> bool:
	return data.get("policy", {}).get("tools", "paid") == "demo"

## Whether there is a tool in the house that can be paid and has not been looked at since it could.
func tempts() -> bool:
	if free_tools():                                 # after the first sale, until one has been there
		return guide >= asks.size() and data["tools"].any(func(t: Dictionary) -> bool: return not owns(t["id"]) and int(t["cents"]) > looked)
	return data["tools"].any(func(t: Dictionary) -> bool: return not owns(t["id"]) and cents >= int(t["cents"]) and int(t["cents"]) > looked)

# ---- the body ----------------------------------------------------------------------------------------------------------------

func place() -> Vector2:
	return Vector2(pos.x, pos.z)

func ahead() -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))

func eye() -> Vector3:
	return pos + Vector3(0.0, float(data["player"]["eye_m"]), 0.0)

func _turn(by: Vector2) -> void:
	yaw = wrapf(yaw + by.x, -PI, PI)
	var most := deg_to_rad(float(data["player"]["pitch_max_deg"]))
	pitch = clampf(pitch + by.y, -most, most)

const ON := 0.001                    # metres within which the feet are on the ground where the ground has a height: a place is kept in 32 bits and a height is worked out in 64, and the two are never quite the same number

## How high what one stands on is at a place: the ground, or a bridge's deck (#261). 0 everywhere in the world of two rings, which is level.
func ground(p: Vector2) -> float:
	return plan.floor_at(p) if plan != null else 0.0

## How high the ground is under a plant.
func base_of(id: int) -> float:
	return field.base(id)

## Whether nobody can walk in a cell: corn stands there, the world ends, or (#261) it is ground that is not for walking: rock, water.
func _closed(cx: int, cz: int) -> bool:
	return field.blocked(cx, cz) or (plan != null and not plan.walkable(cz * field.grid + cx))

## `fast`: the hand asks to run (#270). It is faster by `sprint_pct`, on top of whatever the upgrades and the fields gave; it costs nothing and is
## never used up.
func _walk(move: Vector2, fast := false) -> void:
	var p: Dictionary = data["player"]
	runs = fast and move != Vector2.ZERO
	var f := ahead()
	var aim_for := (Vector2(-f.y, f.x) * move.x + f * move.y).limit_length(1.0) * float(p["walk_mps"]) * value("player.walk_pct") / 100.0 * (WHOLE + bonus("walk")) / WHOLE * (value("player.sprint_pct") / 100.0 if runs else 1.0)
	going = going.move_toward(aim_for, float(p["accel_mps2"]) * DT)
	var was := place()
	var top := _fence_top(was) if plan != null and pos.y > ground(was) + ON else -INF      # over a low fence, with the body on both sides of its line (#270)
	over_fence = top > -INF
	if over_fence and rising <= 0.0 and pos.y <= top + ON:
		_slips(was)
	else:
		slips = Vector2.ZERO
	if going == Vector2.ZERO:
		return
	var meant := was + going * DT
	var now := _slide(was, meant, INF if over_fence else pos.y)
	if plan != null and (not _passes(was, now) or (penned() and not in_pen(now) and in_pen(was))):     # the fences are solid and stop the body themselves; this asks the regions, whatever the body did
		now = was
	if plan != null and not plan.flat:             # the ground has a height (#261): `pos.y` is how high the feet are in the world, not over the ground
		var on_it := pos.y <= ground(was) + ON and rising <= 0.0
		var g := ground(now)
		if g > pos.y + plan.ground_is("step_m"):   # a step up that nobody takes in one stride: a wall, on foot and in the air
			now = was
			g = ground(was)
		if on_it and pos.y - g <= plan.ground_is("snap_m"):      # the feet follow the ground up and down; where it falls away faster than that, one falls (_jump)
			pos.y = g
	if over_fence:                                 # its top may rise with the ground it stands on: the feet are never under it while the body is over it
		pos.y = maxf(pos.y, _fence_top(now))
	walked += was.distance_to(now)
	var push := now - meant                        # what a wall stopped is gone, or it would push again when the wall is. A push is never a speed (#270): out of a thing the body is set right, not thrown
	var went := (now - was) / DT
	going = went if went.length_squared() <= going.length_squared() + 0.0001 else going - push.normalized() * minf(0.0, going.dot(push.normalized()))
	pos.x = now.x
	pos.z = now.y

func _jump(wants: bool) -> void:
	var p: Dictionary = data["player"]
	var g := ground(place())                        # 0 in the world of two rings: there this is what it always was
	if pos.y <= g + (0.0 if plan == null or plan.flat else ON) and rising <= 0.0:
		pos.y = g
		if rising < 0.0:                           # the ground came up to meet who was falling (a jump up a slope): that is a landing too
			rising = 0.0
			_tell("landed", {})
		if not wants:
			return
		rising = float(p["jump_mps"])
		_tell("jumped", {})
	rising -= float(p["gravity_mps2"]) * DT
	var top := _fence_top(place()) if rising < 0.0 and plan != null else -INF
	var above := pos.y >= top - ON
	pos.y += rising * DT
	if above and pos.y <= top:                     # the feet come down on a low fence: they stay on its top, and slip off it (_slips)
		pos.y = top
		rising = 0.0
	if pos.y <= g:
		pos.y = g
		rising = 0.0
		_tell("landed", {})

## Where a body that wants to go to `to` ends. Standing corn fills its cell from the ground to the sky: nobody jumps over it, and where it is
## cut the cell is open to its edges. The deepest contact is answered first, so a row of plants is a flat wall and its joints cannot be felt.
## `feet`: how high they are, for a low fence stops nobody who is over it; INF: over every one of them.
func _slide(from: Vector2, to: Vector2, feet: float) -> Vector2:
	var p := to
	for i in 4:
		var out := _deepest(p, feet)
		if out == Vector2.ZERO:
			return p
		p += out
	if _deepest(p, feet).length() < 0.001:
		return p
	for q: Vector2 in [Vector2(to.x, from.y), Vector2(from.x, to.y)]:
		if _deepest(q, feet) == Vector2.ZERO:
			return q
	return from

# On the top of a low fence (#270). Until Step 37 whoever came down on one was set beside it within a tick, 0.4 m away, and the way of that tick was
# taken for speed: 24 m/s, and up to 6.7 m over the ground. Now the feet stay on the top for the few steps it takes to slip off it.
const OVERLAP := 0.005                 # metres of the body that are over the fence before it is on it: beside a fence it touches it

## How high the top of the low fence is that the body is over at a place, or -INF: over none.
func _fence_top(p: Vector2) -> float:
	var r := float(data["player"]["radius_m"]) - OVERLAP
	var low: float = plan.fence("low_m") + 0.001
	var out := -INF
	_look_near(p)
	for i in _near_fences:
		var rect: Rect2 = fences[i]["rect"]
		if fence_high[i] > 0.0 and fence_high[i] <= low and rect.grow(r).has_point(p):
			var near := p.clamp(rect.position, rect.end)
			if near.distance_squared_to(p) < r * r:
				out = maxf(out, ground(near) + fence_high[i])
	return out

## Off the top, to one side, and to the same side until the body is off it. The hands may still walk along it or faster over it, but not stay.
func _slips(at: Vector2) -> void:
	if slips == Vector2.ZERO:
		slips = _way_off(at)
	var least: float = plan.fence("slip_mps")
	if slips != Vector2.ZERO and going.dot(slips) < least:
		going += slips * (least - going.dot(slips))

## Which way is off: the nearest free place beside it to where the body will be in a moment, straight to one of the four sides. A place is free when
## nothing stands in it, the way to it meets nothing but low fences, and the player may be in its region. None: nothing pushes, and one walks on it.
func _way_off(at: Vector2) -> Vector2:
	var out := Vector2.ZERO
	var least := INF
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var ease_of: float = going.dot(way) * plan.fence("lean_s")
		for i in range(1, 14):
			var q := at + way * i * 0.1
			if i * 0.1 - ease_of >= least or _deepest(q, INF) != Vector2.ZERO or not _may_be(at, q):
				break
			if _fence_top(q) == -INF:
				least = i * 0.1 - ease_of
				out = way
				break
	return out

func _may_be(from: Vector2, to: Vector2) -> bool:
	var a: int = plan.region_at(field.at(from))
	var b: int = plan.region_at(field.at(to))
	return a == b or (b >= 0 and plan.gate_of(a, b) >= 0 and gate_state(plan.gate_of(a, b)) == CROSSED)

## The way out of the thing the body is deepest in, or nothing.
func _deepest(p: Vector2, feet := pos.y) -> Vector2:
	var r := float(data["player"]["radius_m"])
	var out := Vector2.ZERO
	for cz in range(field.column(p.y - r), field.column(p.y + r) + 1):
		for cx in range(field.column(p.x - r), field.column(p.x + r) + 1):
			if _closed(cx, cz):
				out = _deeper(out, p, Rect2((cx - field.grid / 2) * field.cell, (cz - field.grid / 2) * field.cell, field.cell, field.cell), r)
	_look_near(p)
	for i in _near_solids:
		out = _deeper(out, p, solids[i], r)
	var low: float = plan.fence("low_m") + 0.001 if plan != null else 0.0
	for i in _near_fences:                             # a tall fence whatever the body does; a low one unless the feet are over it, by the ground the fence stands on there
		var rect: Rect2 = fences[i]["rect"]
		if fence_high[i] > low or (fence_high[i] > 0.0 and rect.grow(r).has_point(p) and feet - ground(p.clamp(rect.position, rect.end)) < fence_high[i]):
			out = _deeper(out, p, rect, r)
	if pen_at != PEN_GONE:                             # the enclosure's fence: whoever jumps is stopped by it as well as who walks
		for piece: Dictionary in pen.get("pieces", []):
			if _pen_stops(piece):
				out = _deeper(out, p, piece["rect"], r)
	return out

# Which solids and fences are near enough to be met: asked of all of them once, and then only when the place is so far from where that was asked.
# There are some three hundred, and a walking body asks four or five times in a tick (#270: 0.2 ms of every one).
const NEAR := 2.0                      # metres from where it was asked, for which the answer holds
var _near_at := Vector2.INF
var _near_solids := PackedInt32Array()
var _near_fences := PackedInt32Array()

func _look_near(p: Vector2) -> void:
	if _near_at.distance_squared_to(p) <= NEAR * NEAR:
		return
	_near_at = p
	_near_solids.clear()
	_near_fences.clear()
	var far := NEAR + float(data["player"]["radius_m"]) + 0.1
	for i in solids.size():
		if solids[i].grow(far).has_point(p):
			_near_solids.append(i)
	for i in fences.size():
		if (fences[i]["rect"] as Rect2).grow(far).has_point(p):
			_near_fences.append(i)

func _deeper(out: Vector2, p: Vector2, box: Rect2, r: float) -> Vector2:
	var near := p.clamp(box.position, box.end)
	var away := p - near
	var d := away.length()
	if d >= r:
		return out
	if d < 0.00001:                                # the middle is inside: out by the nearest side
		var sides := [Vector2(box.position.x - r - p.x, 0.0), Vector2(box.end.x + r - p.x, 0.0), Vector2(0.0, box.position.y - r - p.y), Vector2(0.0, box.end.y + r - p.y)]
		sides.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared())
		return sides[0] if (sides[0] as Vector2).length_squared() > out.length_squared() else out
	return away / d * (r - d) if r - d > out.length() else out

# ---- the hand ----------------------------------------------------------------------------------------------------------------

## How far a tool reaches. A rocket that is thrown harder is aimed as much farther (#268).
func reach_of(id: String) -> float:
	return float(data[id].get("reach_m", 0.0))

## The plant a strike would hit first, or -1: the one that is looked at, else the one the body stands against and looks towards. Without the second, who
## walks on with the button held is stopped by a plant half beside the way, and the hand finds nothing to do.
func aimed() -> int:
	var id := sighted(reach_of(held))
	if id >= 0 and _behind(id):
		id = -1
	return id if id >= 0 else _in_the_way()

## Whether something solid stands between the eye and a plant that is looked at.
func _behind(id: int) -> bool:
	var far := place().distance_to(field.centre(id))
	var at := eye() + Vector3(ahead().x, tan(pitch), ahead().y) * far
	return not _meets(eye(), at).is_empty()

## The first solid thing on the way from one point to another: {i: which of `solids`, at: where}, or nothing.
func _meets(from: Vector3, to: Vector3) -> Dictionary:
	var out := {}
	var least := INF
	var under := 0.0 if plan == null or plan.flat else 12.0      # where the ground has a height a solid may stand lower than 0 (a rock on the sand): it reaches down that far
	for i in solids.size():
		var box := AABB(Vector3(solids[i].position.x, -under, solids[i].position.y), Vector3(solids[i].size.x, heights[i] + under, solids[i].size.y))
		var at: Variant = from if box.has_point(from) else box.intersects_segment(from, to)
		if at != null and from.distance_to(at) < least:
			least = from.distance_to(at)
			out = {"i": i, "at": at}
	for i in fences.size():                            # a fence, as high as it stands now: -1 is no solid of the list, and no dummy
		if fence_high[i] <= 0.0:
			continue
		var r: Rect2 = fences[i]["rect"]
		var box := AABB(Vector3(r.position.x, -100.0, r.position.y), Vector3(r.size.x, 2000.0, r.size.y))      # where the way meets the fence's line; whether it meets the fence is asked of the ground it stands on there
		var at: Variant = from if box.has_point(from) else box.intersects_segment(from, to)
		if at != null:
			var foot := ground(Vector2((at as Vector3).x, (at as Vector3).z))
			if (at as Vector3).y < foot or (at as Vector3).y > foot + fence_high[i]:
				at = null
		if at != null and from.distance_to(at) < least:
			least = from.distance_to(at)
			out = {"i": -1, "fence": i, "at": at}
	var roof := _roof_met(from, to)
	if roof != Vector3.INF and from.distance_to(roof) < least:
		least = from.distance_to(roof)
		out = {"i": -1, "at": roof}
	if pen_at != PEN_GONE:
		for piece: Dictionary in pen.get("pieces", []):
			if _pen_stops(piece):
				var r: Rect2 = piece["rect"]
				var box := AABB(Vector3(r.position.x, 0.0, r.position.y), Vector3(r.size.x, float(pen["tall"]), r.size.y))
				var at: Variant = from if box.has_point(from) else box.intersects_segment(from, to)
				if at != null and from.distance_to(at) < least:
					least = from.distance_to(at)
					out = {"i": -1, "at": at}
	return out

## Where a way goes through the house's roof or the boards under its two ends, from without or from within; INF where it does not. The walls end at the
## eaves, and nobody can walk up there: it is only for what flies (#272).
func _roof_met(from: Vector3, to: Vector3) -> Vector3:
	var h: Dictionary = data["house"]
	var r: Dictionary = h["roof"]
	if maxf(from.y, to.y) < float(r["eave_m"]) or minf(from.y, to.y) > float(r["ridge_m"]) or maxf(from.z, to.z) < float(r["z0"]) or minf(from.z, to.z) > float(r["z1"]):
		return Vector3.INF
	var fall := (float(r["ridge_m"]) - float(r["eave_m"])) / float(r["half_x"])      # what the roof comes down on a metre
	var best := Vector3.INF
	for side: float in [-1.0, 1.0]:
		var a := from.y - float(r["ridge_m"]) + fall * side * from.x      # how far over this slope each end is
		var b := to.y - float(r["ridge_m"]) + fall * side * to.x
		if a != b and a * b <= 0.0:
			var at := from.lerp(to, a / (a - b))
			if side * at.x >= 0.0 and side * at.x <= float(r["half_x"]) and at.z >= float(r["z0"]) and at.z <= float(r["z1"]) and from.distance_to(at) < from.distance_to(best):
				best = at
	for z: float in [float(h["z0"]), float(h["z1"])]:
		if from.z != to.z and (from.z - z) * (to.z - z) <= 0.0:
			var at := from.lerp(to, (from.z - z) / (from.z - to.z))
			if at.y >= float(r["eave_m"]) and at.y <= float(r["ridge_m"]) - fall * absf(at.x) and from.distance_to(at) < from.distance_to(best):
				best = at
	return best

## The standing plant that touches the body, or nearly, in front of it; the nearest one.
func _in_the_way() -> int:
	var from := place()
	var most := float(data["player"]["radius_m"]) + float(data["hand"]["touch_m"])
	var high := pos.y + float(data["player"]["eye_m"]) + tan(pitch) * most      # where the look is at that distance, in the world's height: asked of each plant by the ground it stands on
	var tall := float(data["plant"]["height_m"])
	var best := -1
	for cz in range(field.column(from.y - most), field.column(from.y + most) + 1):
		for cx in range(field.column(from.x - most), field.column(from.x + most) + 1):
			if cx < 0 or cz < 0 or cx >= field.grid or cz >= field.grid or field.hp[cz * field.grid + cx] == 0:
				continue
			var corner := Vector2(cx - field.grid / 2, cz - field.grid / 2) * field.cell
			var to := from.clamp(corner, corner + Vector2.ONE * field.cell) - from
			var over := high - base_of(cz * field.grid + cx)
			if over < 0.0 or over > tall:              # who looks at the sky or at the own feet strikes nothing
				continue
			if to.length() < most and to.normalized().dot(ahead()) > 0.5 and open_land(cz * field.grid + cx):
				most = to.length()
				best = cz * field.grid + cx
	return best

## The first standing plant that the line of sight enters within reach, at a height where there is plant, or -1.
func sighted(reach := 0.0) -> int:
	if reach == 0.0:
		reach = float(data["hand"]["reach_m"])
	var dir := ahead()
	var from := place()
	var slope := tan(pitch)
	var high := pos.y + float(data["player"]["eye_m"])
	var tall := float(data["plant"]["height_m"])
	var level: bool = plan == null or plan.flat
	var cx := field.column(from.x)
	var cz := field.column(from.y)
	var sx := 1 if dir.x > 0.0 else -1
	var sz := 1 if dir.y > 0.0 else -1
	var edge := func(c: int, s: int) -> float: return (c - field.grid / 2 + (1 if s > 0 else 0)) * field.cell
	var tx: float = (edge.call(cx, sx) - from.x) / dir.x if absf(dir.x) > 0.000001 else INF
	var tz: float = (edge.call(cz, sz) - from.y) / dir.y if absf(dir.y) > 0.000001 else INF
	var into := 0.0
	while into <= reach:
		var leaves := minf(tx, tz)
		if cx < 0 or cz < 0 or cx >= field.grid or cz >= field.grid:
			return -1
		if field.hp[cz * field.grid + cx] > 0:
			var base := base_of(cz * field.grid + cx)  # the plant stands on the ground there, and the look is in the world's height
			var a := high + slope * into
			var b := high + slope * leaves
			if minf(a, b) <= base + tall and maxf(a, b) >= base:
				return cz * field.grid + cx if open_land(cz * field.grid + cx) else -1      # corn of a region that is locked is seen and not aimed at, and nothing behind it either
		if high + slope * leaves < (0.0 if level else plan.height(from + dir * leaves)):      # the ground ends the line of sight: level ground, or a hill that stands in it
			return -1
		into = leaves
		if tx < tz:
			cx += sx
			tx += field.cell / absf(dir.x)
		else:
			cz += sz
			tz += field.cell / absf(dir.y)
	return -1

## The plants that one use of the held tool strikes now, the one that is aimed at first. Each kind of tool (`act` in the data) has its own way to
## find them; what happens to them is the same for all (strike). A tool whose way is not made yet finds none.
func targets() -> Array:
	match String(tool(held).get("act", "")):
		"blow":
			var id := aimed()
			return [] if id < 0 else [id] + _beside(id, value("hand.targets") - 1)
		"rows":
			var id := aimed()
			return [] if id < 0 else footprint(id, rows(held), ahead()).filter(strikeable)
	return []

## The cells a tool with `rows` covers from the aimed plant on: row after row away from the player, each as many cells wide as the data says, laid
## the way that is looked, `f`, and not the way the grid lies. A cell is covered when its middle is, so there is no hole in it and no cell twice, and
## never more cells than the rows have: turned askew a few more middles may lie inside, and then the farthest are left out.
func footprint(first: int, rows: Array, f: Vector2) -> Array:
	var most := 0
	var wide := 0
	for w in rows:
		most += int(w)
		wide = maxi(wide, int(w))
	var span := ceili(Vector2(rows.size(), wide * 0.5 + 0.5).length())
	var cx := first % field.grid
	var cz := first / field.grid
	var found: Array = []
	for dz in range(-span, span + 1):
		for dx in range(-span, span + 1):
			if (dx == 0 and dz == 0) or cx + dx < 0 or cz + dz < 0 or cx + dx >= field.grid or cz + dz >= field.grid:
				continue
			var deep := dx * f.x + dz * f.y                 # in cells, from the aimed plant away from the player
			var side := absf(dz * f.x - dx * f.y)
			var row := floori(deep + 0.5)
			if row >= 0 and row < rows.size() and side <= int(rows[row]) * 0.5:
				found.append([roundi(deep * 1024.0), roundi(side * 1024.0), first + dz * field.grid + dx])
	found.sort()
	return [first] + found.slice(0, most - 1).map(func(c: Array) -> int: return c[2])

## One use of the held tool, if it is ready and something is in reach. With nothing in reach it stays ready: walking up to a plant with the button
## held strikes at the moment it can be reached.
func strike(pressed := true) -> bool:
	if tick < ready_at:
		queued = queued or pressed                     # a press while the hand is still busy with taking the tool up is not lost: it counts when the hand is free, if the button is still down
		return false
	pressed = pressed or queued
	queued = false
	match String(tool(held).get("act", "")):
		"shoot":
			return _shoot(pressed)
		"blast":
			return _launch()
		"beam":
			return _beam(pressed)
		"arc":
			return _sweep()
		"disc":
			return _throw_disc(pressed)
		"chain":
			return _spark()
		"orbit", "roll":
			return _orbit(pressed)
		"quake":
			return _quake(pressed)
		"fan":
			return _burst_petals()
	var all := targets()
	if all.is_empty():
		return false
	all = in_order(all, cell_of(all[0]))
	_wait(value(held + ".cooldown_ticks"))
	struck_at = tick
	for id: int in all:
		_blow(id, {"plant": id, "first": all[0], "of": all.size(), "by": held, "yaw": yaw})
	return true

# ---- the solar lance (#297): one pulse of light, long and narrow, the way the player looks at that moment ------------------------------
# It is there for one tick and is over: nothing sweeps, nothing follows anything. Every plant whose middle lies within half its width of the line, at
# a height where the light passes through the plant, is struck once. Corn does not stop it. What does: the ground, water, a wall, a fence that stands,
# the enclosure, and the line where a region begins that is not open.

## Where a pulse from the eye ends: how far the tool reaches, or where it is stopped before that.
func beam_end() -> Vector3:
	var look := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var to := eye() + look * Vector3(0.0, 0.0, -float(value("solar_lance.range_m")))
	var end: Vector3 = _stopped(eye(), to).get("at", to)
	if plan == null:
		return end
	var parts := maxi(1, ceili(eye().distance_to(end) / (field.cell * 0.5)))      # to the border of what is open, and not a step into what is not
	var last := eye()
	for i in parts:
		var now := eye().lerp(end, float(i + 1) / parts)
		var id := field.at(Vector2(now.x, now.z))
		if id < 0 or not unlocked(plan.region_at(id)):
			return last
		last = now
	return end

## The standing plants a pulse from `from` to `to` goes through, so wide, the nearest first. A plant is in it once.
func lane(from: Vector3, to: Vector3, wide: float) -> Array:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var tall := float(data["plant"]["height_m"])
	var half := wide * 0.5
	var span := ceili(half / field.cell) + 1
	var seen := {}
	var found: Array = []
	var walls := _solids_about(Rect2(a, Vector2.ZERO).expand(b).grow(half + field.cell))      # what could stand beside the lane: asked once, and not of every plant (in an open field there is nothing)
	var parts := maxi(1, ceili(a.distance_to(b) / (field.cell * 0.5)))
	for i in parts + 1:
		var p := a.lerp(b, float(i) / parts)
		var cx := field.column(p.x)
		var cz := field.column(p.y)
		for dz in range(-span, span + 1):
			for dx in range(-span, span + 1):
				var x := cx + dx
				var z := cz + dz
				if x < 0 or z < 0 or x >= field.grid or z >= field.grid or seen.has(z * field.grid + x):
					continue
				var id := z * field.grid + x
				seen[id] = true
				if not strikeable(id):
					continue
				var c := field.centre(id)
				var along := 0.0 if a == b else (c - a).dot(b - a) / (b - a).length_squared()
				if along < 0.0 or along > 1.0:              # beside the light and not behind its beginning or beyond its end: what stopped it stops its sides too
					continue
				var on := a.lerp(b, along)
				if c.distance_to(on) > half:
					continue
				var level := lerpf(from.y, to.y, along)
				var high := level - base_of(id)            # where the light is over this plant's own ground
				if high < 0.0 or high > tall:
					continue
				if not walls.is_empty() and _between(walls, on, c, level):      # a wall beside the lane: the light does not go round it
					continue
				found.append([roundi(along * 1048576.0), id])
	found.sort()
	return found.map(func(f: Array) -> int: return f[1])

## What is solid and stands in a piece of the ground: [where, from how high, to how high], for every wall, stand, tree, rock, fence that stands and
## piece of the enclosure there. The roof is not asked: nothing grows under it.
func _solids_about(about: Rect2) -> Array:
	var out: Array = []
	var under := 0.0 if plan == null or plan.flat else 12.0
	for i in solids.size():
		if about.intersects(solids[i]):
			out.append([solids[i], -under, heights[i]])
	for i in fences.size():
		var r: Rect2 = fences[i]["rect"]
		if fence_high[i] > 0.0 and about.intersects(r):
			var foot := ground(r.get_center())
			out.append([r, foot - 1.0, foot + fence_high[i]])
	if pen_at != PEN_GONE:
		for piece: Dictionary in pen.get("pieces", []):
			if _pen_stops(piece) and about.intersects(piece["rect"]):
				out.append([piece["rect"], 0.0, float(pen["tall"])])
	return out

## Whether one of these stands between two places of the ground, at this height.
static func _between(walls: Array, from: Vector2, to: Vector2, level: float) -> bool:
	for w: Array in walls:
		if level < float(w[1]) or level > float(w[2]):
			continue
		var r: Rect2 = w[0]
		if r.has_point(from) or r.has_point(to) or AABB(Vector3(r.position.x, -1.0, r.position.y), Vector3(r.size.x, 2.0, r.size.y)).intersects_segment(Vector3(from.x, 0.0, from.y), Vector3(to.x, 0.0, to.y)) != null:
			return true
	return false

func _beam(pressed: bool) -> bool:
	if not pressed or tick < lance_at:                # a press is a pulse: a button that is held, or was down when the lance was taken up, gives no second one
		return false
	var end := beam_end()
	var from := eye()
	lance_at = tick + value("solar_lance.cooldown_ticks")
	_wait(int(data["solar_lance"]["after_ticks"]))       # a moment in which the hand does nothing else
	struck_at = tick
	var all := lane(from, end, value("solar_lance.width_cm") / 100.0)
	_tell("beam", {"from": [from.x, from.y, from.z], "to": [end.x, end.y, end.z], "of": all.size(), "wide": value("solar_lance.width_cm")})
	for id: int in all:
		_blow(id, {"plant": id, "first": all[0], "of": all.size(), "by": "solar_lance", "yaw": yaw})
	return true

# ---- the harvest roller (#299): a drum that turns before the player, and cuts a lane as the player walks --------------------------------------------
# Set going with a press and stopped with another, as the reapers are: nobody holds a button to walk. While it turns, every few ticks it strikes
# what stands in the narrow place before the feet, each plant with a rest of its own. It pushes nobody and steers nobody: where the lane goes
# is where the player walks. Nothing through a wall, nothing of land that is not open; put away, it stands still.

## The plants under the drum now, the nearest first.
func under_roller() -> Array:
	var near := float(data["harvest_roller"]["near_cm"]) / 100.0
	var far := value("harvest_roller.far_cm") / 100.0
	var half := value("harvest_roller.width_cm") / 200.0
	var from := place()
	var dir := ahead()
	var side := Vector2(-dir.y, dir.x)
	var level := pos.y + 0.5
	var tall := float(data["plant"]["height_m"])
	var walls := _solids_about(Rect2(from, Vector2.ZERO).grow(far + half + field.cell))
	var found: Array = []
	var reach := far + half
	for cz in range(field.column(from.y - reach), field.column(from.y + reach) + 1):
		for cx in range(field.column(from.x - reach), field.column(from.x + reach) + 1):
			if cx < 0 or cz < 0 or cx >= field.grid or cz >= field.grid:
				continue
			var id := cz * field.grid + cx
			if not strikeable(id):
				continue
			var to := field.centre(id) - from
			var along := to.dot(dir)
			var over := level - base_of(id)
			if along < near or along > far or absf(to.dot(side)) > half or over < 0.0 or over > tall:
				continue
			if not walls.is_empty() and _between(walls, from, field.centre(id), level):
				continue
			found.append([roundi(along * 64.0), id])
	found.sort()
	return found.map(func(f: Array) -> int: return f[1])

func _roll() -> void:
	if tick % maxi(1, value("harvest_roller.every_ticks")) != 0:
		return
	var rest := value("harvest_roller.cooldown_ticks")
	for id: Variant in reaped.keys():
		if tick - int(reaped[id]) >= rest:
			reaped.erase(id)
	var all: Array = under_roller().filter(func(id: int) -> bool: return not reaped.has(id))
	for id: int in all:
		reaped[id] = tick
		_blow(id, {"plant": id, "first": all[0], "of": all.size(), "by": "harvest_roller", "yaw": yaw})

# ---- the quake ring (#299): one wave that goes out from where the player stood, along the ground ---------------------------------------------------
# A press and the ground shakes once: a ring that grows from the player's feet at an even speed, as far as the tool reaches. A plant is struck in
# the tick in which the ring passes its middle, once. The wave stays on the ground it began on: what stands much higher or lower is not reached;
# and it does not pass anything solid, nor into land that is not open. One wave at a time; it lifts nothing and moves nobody.

func _quake(_pressed: bool) -> bool:
	if not wave.is_empty():                           # one at a time. A button that is held shakes again when the tool has rested, as a hand that is held strikes again
		return false
	wave = {"x": place().x, "z": place().y, "y": pos.y, "fired": tick}
	_wait(value("quake_ring.cooldown_ticks"))
	struck_at = tick
	_tell("quake", {"x": place().x, "z": place().y, "reach": value("quake_ring.radius_cm")})
	return true

## How far out the ring is, so many ticks after it began.
func wave_at(ticks: int) -> float:
	return minf(value("quake_ring.radius_cm") / 100.0, maxf(0.0, ticks) * value("quake_ring.speed_cmps") / 100.0 * DT)

func _is_wave(w: Dictionary) -> bool:
	for k: String in ["x", "z", "y", "fired"]:
		if not (w.get(k) is float or w.get(k) is int) or not is_finite(float(w[k])):
			return false
	var edge: float = field.grid * field.cell * 0.5 + 20.0
	return absf(float(w["x"])) <= edge and absf(float(w["z"])) <= edge and int(w["fired"]) <= tick and tick - int(w["fired"]) <= 3600

## The plants the ring passes between two of its widths, the nearest first, then by their number.
func ring_between(inner: float, outer: float) -> Array:
	var from := Vector2(float(wave["x"]), float(wave["z"]))
	var level := float(wave["y"]) + 0.5
	var step := float(data["quake_ring"]["step_m"])
	var walls := _solids_about(Rect2(from, Vector2.ZERO).grow(outer + field.cell))
	var found: Array = []
	for cz in range(field.column(from.y - outer), field.column(from.y + outer) + 1):
		for cx in range(field.column(from.x - outer), field.column(from.x + outer) + 1):
			if cx < 0 or cz < 0 or cx >= field.grid or cz >= field.grid:
				continue
			var id := cz * field.grid + cx
			if not strikeable(id):
				continue
			var away := field.centre(id).distance_to(from)
			if away <= inner or away > outer or absf(base_of(id) - float(wave["y"])) > step:
				continue
			if not walls.is_empty() and _between(walls, from, field.centre(id), level):
				continue
			found.append([roundi(away * 64.0), id])
	found.sort()
	return found.map(func(f: Array) -> int: return f[1])

func _wave_goes() -> void:
	if wave.is_empty():
		return
	var age := tick - int(wave["fired"])
	var outer := wave_at(age)
	var all := ring_between(wave_at(age - 1) if age > 0 else -1.0, outer)
	for id: int in all:
		_blow(id, {"plant": id, "first": all[0], "of": all.size(), "by": "quake_ring", "yaw": yaw})
	if outer >= value("quake_ring.radius_cm") / 100.0:
		wave = {}

# ---- the petal burst (#299): one fan of petals before the player -----------------------------------------------------------------------------------
# A press and a handful of petals fly out at once, each along a lane of its own, spread evenly over the fan: nearer than a petal's width to one
# of the lanes, and no farther than they reach, a plant is struck, once, however many lanes it is near. No lane goes on, none follows anything.

## The directions of the lanes, from the right to the left.
func petal_lanes() -> Array:
	var n: int = maxi(1, value("petal_burst.lanes"))
	var half := deg_to_rad(value("petal_burst.spread_deg")) * 0.5
	var out: Array = []
	for i in n:
		out.append(ahead().rotated(lerpf(-half, half, i / float(n - 1)) if n > 1 else 0.0))
	return out

## The plants one burst strikes: the nearest first, then by their number.
func petals() -> Array:
	var far := value("petal_burst.reach_cm") / 100.0
	var wide := float(data["petal_burst"]["petal_cm"]) / 100.0
	var from := place()
	var lanes := petal_lanes()
	var level := pos.y + 0.9
	var tall := float(data["plant"]["height_m"])
	var walls := _solids_about(Rect2(from, Vector2.ZERO).grow(far + field.cell))
	var found: Array = []
	for cz in range(field.column(from.y - far), field.column(from.y + far) + 1):
		for cx in range(field.column(from.x - far), field.column(from.x + far) + 1):
			if cx < 0 or cz < 0 or cx >= field.grid or cz >= field.grid:
				continue
			var id := cz * field.grid + cx
			if not strikeable(id):
				continue
			var to := field.centre(id) - from
			var over := level - base_of(id)
			if to.length() > far or over < 0.0 or over > tall:
				continue
			var on_one := false
			for dir: Vector2 in lanes:
				var along := to.dot(dir)
				if along > 0.2 and absf(to.cross(dir)) <= wide:
					on_one = true
					break
			if not on_one or (not walls.is_empty() and _between(walls, from, field.centre(id), level)):
				continue
			found.append([roundi(to.length() * 64.0), id])
	found.sort()
	return found.map(func(f: Array) -> int: return f[1])

func _burst_petals() -> bool:
	_wait(value("petal_burst.cooldown_ticks"))
	struck_at = tick
	var all := petals()
	_tell("petals", {"of": all.size(), "yaw": yaw, "lanes": value("petal_burst.lanes"), "spread": value("petal_burst.spread_deg"), "reach": value("petal_burst.reach_cm")})
	for id: int in all:
		_blow(id, {"plant": id, "first": all[0], "of": all.size(), "by": "petal_burst", "yaw": yaw})
	return true

# ---- the crescent scythe (#298): one broad sweep before the player ------------------------------------------------------------------------
# A band of a ring: from a little before the feet to as far as the blade reaches, as wide as its arc. Not the rake's square and not the vacuum's
# fan of rows: round, shallow and wide. Every plant whose middle is in it is struck once, nothing behind something solid.

## The plants one sweep strikes, the nearest first, then from the right to the left as the blade goes.
func swath() -> Array:
	var near := value("crescent_scythe.inner_cm") / 100.0
	var far := value("crescent_scythe.reach_cm") / 100.0
	var half := deg_to_rad(value("crescent_scythe.arc_deg")) * 0.5
	var from := place()
	var dir := ahead()
	var level := pos.y + 0.9
	var tall := float(data["plant"]["height_m"])
	var walls := _solids_about(Rect2(from, Vector2.ZERO).grow(far + field.cell))
	var found: Array = []
	for cz in range(field.column(from.y - far), field.column(from.y + far) + 1):
		for cx in range(field.column(from.x - far), field.column(from.x + far) + 1):
			if cx < 0 or cz < 0 or cx >= field.grid or cz >= field.grid:
				continue
			var id := cz * field.grid + cx
			if not strikeable(id):
				continue
			var to := field.centre(id) - from
			var away := to.length()
			if away < near or away > far or absf(dir.angle_to(to)) > half:
				continue
			var over := level - base_of(id)
			if over < 0.0 or over > tall or (not walls.is_empty() and _between(walls, from, field.centre(id), level)):
				continue
			found.append([roundi(away * 64.0), roundi(dir.angle_to(to) * 4096.0), id])
	found.sort()
	return found.map(func(f: Array) -> int: return f[2])

func _sweep() -> bool:
	_wait(value("crescent_scythe.cooldown_ticks"))      # it is swung whether it meets anything or not: the swing is what is seen
	struck_at = tick
	var all := swath()
	_tell("swept", {"of": all.size(), "yaw": yaw})
	for id: int in all:
		_blow(id, {"plant": id, "first": all[0], "of": all.size(), "by": "crescent_scythe", "yaw": yaw})
	return true

# ---- the returning disc (#298): thrown the way the player looks, along the ground, and it comes back ------------------------------------------
# One at a time. It flies straight out as far as it reaches, or to the first thing that stops it (something solid, ground it cannot be over, the
# border of what is open), and then back to wherever the player is by then, straight, at the same speed, and is caught. It seeks nothing on its
# way. Each plant it passes is struck once on the way out and once on the way back, and no more: the two ways have their own lists. It cannot be
# out for longer than the data says: then it is in the hand again, wherever it was.

func _throw_disc(pressed: bool) -> bool:
	if not pressed or not flung.is_empty():
		return false
	var dir := ahead()                                # it leaves from where the player stands: begun a step ahead it was already beyond a wall or a fence that the player stood against (the QA of #298)
	flung = {"x": place().x, "z": place().y, "dx": dir.x, "dz": dir.y, "gone_m": 0.0, "pass": 0, "fired": tick, "struck": []}
	_wait(int(data["returning_disc"]["after_ticks"]))
	struck_at = tick
	_tell("disc", {"what": "thrown"})
	return true

## How high the disc flies at a place: its height over the ground, and over the water where the ground is under water.
func _disc_high(at: Vector2) -> float:
	return _surface(Vector3(at.x, 0.0, at.y)) + float(data["returning_disc"]["height_m"])

## Whether a saved disc is one: a save that was damaged has none, and the tool is in the hand.
func _is_disc(f: Dictionary) -> bool:
	for k: String in ["x", "z", "dx", "dz", "gone_m", "pass", "fired"]:
		if not (f.get(k) is float or f.get(k) is int) or not is_finite(float(f[k])):
			return false
	var edge: float = field.grid * field.cell * 0.5 + 20.0
	return int(f["pass"]) in [0, 1] and f.get("struck") is Array and absf(float(f["x"])) <= edge and absf(float(f["z"])) <= edge and absf(Vector2(float(f["dx"]), float(f["dz"])).length() - 1.0) < 0.01 \
		and float(f["gone_m"]) >= 0.0 and int(f["fired"]) <= tick and tick - int(f["fired"]) <= int(data["returning_disc"]["most_ticks"]) + 1

func disc_at() -> Vector2:
	return Vector2(float(flung["x"]), float(flung["z"]))

func _disc_flies() -> void:
	if flung.is_empty():
		return
	var step := value("returning_disc.speed_cmps") / 100.0 * DT
	var at := disc_at()
	var level := _disc_high(at)
	if tick - int(flung["fired"]) > int(data["returning_disc"]["most_ticks"]):
		flung = {}                                      # lost its way home behind something: it is in the hand again
		_tell("disc", {"what": "back"})
		return
	var next := at
	if int(flung["pass"]) == 0:
		next = at + Vector2(float(flung["dx"]), float(flung["dz"])) * step
		var id := field.at(next)
		var shut: bool = id < 0 or (plan != null and not unlocked(plan.region_at(id))) or (penned() and not in_pen(next))
		var met := _meets(Vector3(at.x, level, at.y), Vector3(next.x, _disc_high(next), next.y))
		if shut or not met.is_empty() or float(flung["gone_m"]) + step > value("returning_disc.range_cm") / 100.0:
			flung["pass"] = 1                           # it turns where it is, and what it struck on the way out it may strike again on the way back
			flung["struck"] = []
			_tell("disc", {"what": "turns"})
			return
		flung["gone_m"] = float(flung["gone_m"]) + step
	else:
		var home := place() - at
		if home.length() <= step + 0.5:
			flung = {}
			_tell("disc", {"what": "back"})
			return
		next = at + home.normalized() * step
		if not _meets(Vector3(at.x, level, at.y), Vector3(next.x, _disc_high(next), next.y)).is_empty():
			return                                     # something solid between it and the player: it waits there until the way is free, or until its time is up
	flung["x"] = next.x
	flung["z"] = next.y
	var wide := value("returning_disc.radius_cm") / 100.0
	var tall := float(data["plant"]["height_m"])
	var hit: Array = flung["struck"]
	var found: Array = []
	var walls := _solids_about(Rect2(next, Vector2.ZERO).grow(wide + field.cell))      # its rim reaches over nothing solid: what stands behind a wall it flies along is not struck
	for cz in range(field.column(next.y - wide), field.column(next.y + wide) + 1):
		for cx in range(field.column(next.x - wide), field.column(next.x + wide) + 1):
			if cx < 0 or cz < 0 or cx >= field.grid or cz >= field.grid:
				continue
			var id := cz * field.grid + cx
			if not strikeable(id) or hit.has(id) or field.centre(id).distance_to(next) > wide:
				continue
			var over := _disc_high(next) - base_of(id)
			if over >= 0.0 and over <= tall and (walls.is_empty() or not _between(walls, next, field.centre(id), _disc_high(next))):
				found.append(id)
	found.sort()
	for id: int in found:
		hit.append(id)
		_blow(id, {"plant": id, "first": found[0], "of": found.size(), "by": "returning_disc", "yaw": yaw, "pass": flung["pass"]})

# ---- the chain spark (#298): one plant that is aimed at, and from it to its neighbours ----------------------------------------------------------
# The first is the plant the player aims at, within the tool's reach. From each plant that is struck the spark goes on to the nearest plant that
# was not struck yet, no farther than a jump, and so on for as many jumps as the data says: the nearest by distance, and of two equally near the one
# with the lower number. No plant twice, none behind something solid, none of land that is not open.

## The plants one spark strikes, in the order in which it reaches them; nothing when nothing is aimed at.
func chain() -> Array:
	var first := sighted(float(data["chain_spark"]["reach_m"]))
	if first < 0 or not strikeable(first) or _behind(first):
		return []
	var out: Array = [first]
	var jump := value("chain_spark.jump_cm") / 100.0
	var span := ceili(jump / field.cell)
	var walls := _solids_about(Rect2(field.centre(first), Vector2.ZERO).grow(jump * (value("chain_spark.jumps") + 1)))
	for n in value("chain_spark.jumps"):
		var last: int = out[-1]
		var c := field.centre(last)
		var level := base_of(last) + 1.0
		var best := -1
		var least := INF
		for dz in range(-span, span + 1):
			for dx in range(-span, span + 1):
				var x := last % field.grid + dx
				var z := last / field.grid + dz
				if x < 0 or z < 0 or x >= field.grid or z >= field.grid:
					continue
				var id := z * field.grid + x
				if out.has(id) or not strikeable(id):
					continue
				var away := field.centre(id).distance_to(c)
				if away > jump or (not walls.is_empty() and _between(walls, c, field.centre(id), level)):
					continue
				if away < least - 0.0001 or (absf(away - least) <= 0.0001 and id < best):
					least = away
					best = id
		if best < 0:
			break
		out.append(best)
	return out

func _spark() -> bool:
	var all := chain()
	if all.is_empty():
		return false
	_wait(value("chain_spark.cooldown_ticks"))
	struck_at = tick
	_tell("spark", {"plants": all, "of": all.size()})
	for id: int in all:
		_blow(id, {"plant": id, "first": all[0], "of": all.size(), "by": "chain_spark", "yaw": yaw})
	return true

# ---- the orbit reapers (#297): blades that go round the player while they are in the hand and set going ------------------------------------
# A press sets them going and another stops them; putting them away stops them, and a farm that is opened finds them still. While they turn, whoever
# walks cuts: every few ticks the nearest plants within their ring are struck, each with a rest of its own between two blows, and never more of them in
# a tick than the data says. They reach what the body could reach: nothing beyond something solid, nothing of a region that is not open, nothing the
# blades are not level with. The player walks where they walk, and no faster.

func _orbit(pressed: bool) -> bool:
	if not pressed:
		return false
	spinning = not spinning
	_wait(int(data["house"]["draw_ticks"]))
	_tell("roll" if held == "harvest_roller" else "orbit", {"on": spinning, "of": held})
	return true

func _reap() -> void:
	if not spinning:
		return
	if held == "harvest_roller":
		_roll()
		return
	if held != "orbit_reapers":                       # (held by another way than hold(): a save that was read)
		spinning = false
		return
	if tick % maxi(1, value("orbit_reapers.every_ticks")) != 0:
		return
	var rest := value("orbit_reapers.cooldown_ticks")
	for id: Variant in reaped.keys():
		if tick - int(reaped[id]) >= rest:
			reaped.erase(id)
	var ring := value("orbit_reapers.radius_cm") / 100.0
	var from := place()
	var level := pos.y + float(data["orbit_reapers"]["height_m"])      # where the blades are
	var tall := float(data["plant"]["height_m"])
	var near: Array = []
	for cz in range(field.column(from.y - ring), field.column(from.y + ring) + 1):
		for cx in range(field.column(from.x - ring), field.column(from.x + ring) + 1):
			if cx < 0 or cz < 0 or cx >= field.grid or cz >= field.grid:
				continue
			var id := cz * field.grid + cx
			if reaped.has(id) or not strikeable(id):
				continue
			var c := field.centre(id)
			var over := level - base_of(id)
			if c.distance_to(from) > ring or over < 0.0 or over > tall:
				continue
			near.append([roundi(c.distance_squared_to(from) * 4096.0), id])
	near.sort()
	var done := 0
	for n: Array in near:
		if done >= value("orbit_reapers.most"):
			break
		var id: int = n[1]
		var c := field.centre(id)
		if not _meets(Vector3(from.x, level, from.y), Vector3(c.x, level, c.y)).is_empty():      # a wall, a fence or a stand between: the blades do not go through it
			continue
		reaped[id] = tick
		done += 1
		_blow(id, {"plant": id, "first": int(near[0][1]), "of": 1, "by": "orbit_reapers", "yaw": yaw})

# ---- the bag (#266): corn only, and never more of it than carry() ---------------------------------------------------------------
# It says how much is carried, and never what may be cut: with a full bag every tool strikes, wears down and cuts as it always does, and what has no place
# falls where it was cut (#279, as the owner put it on 2026-12-31; until then a hand and a vacuum stood still before a plant whose corn had no place).

func carry() -> int:
	return value("player.carry")

## A farm of 0.1.11 and before had a bag without a bound. It has every size that costs no more than the dearest thing it ever paid for: who bought at that
## price would have had the bag as well. What is in the bag above that stays in it (room() is 0 until it is brought to the machine).
func _older_bag() -> void:
	var most := 0
	for u: Dictionary in data["upgrades"]:
		if level(u["id"]) > 0:
			most = maxi(most, GRIP_WAS if u["id"] == "grip" else int(u["cents"][level(u["id"]) - 1]))
	for t: Dictionary in data["tools"]:
		if tools.has(t["id"]) and not gifts.has(t["id"]):
			most = maxi(most, int(t["cents"]))
	for u: Dictionary in data["upgrades"]:
		if u["id"] == "bag":
			owned["bag"] = maxi(level("bag"), u["cents"].filter(func(c: float) -> bool: return int(c) <= most).size())
	_add_up()

## How many more go in. None while an older farm holds more than the bag is for: nothing is taken from it, and nothing is added.
func room() -> int:
	return maxi(0, carry() - corn)

## A plant's cell: its column and its row.
func cell_of(id: int) -> Vector2i:
	return Vector2i(id % field.grid, id / field.grid)

## The plants one use of a tool strikes, nearest to where it lands first (whole cells, and of two as near the one with the smaller number: the same
## everywhere). In this order they are cut, and as long as there is room their corn goes into the bag.
func in_order(all: Array, middle: Vector2i) -> Array:
	var order := all.map(func(id: int) -> Array: return [(cell_of(id) - middle).length_squared(), id])
	order.sort()
	return order.map(func(o: Array) -> int: return o[1])

## The one way in which a plant is struck, whatever strikes it. `what` is for the screen: the plant, the first and the number of those struck together.
func _blow(id: int, what: Dictionary) -> void:
	if not open_land(id):                          # whatever found it: no plant of a locked region loses anything
		return
	var damage := value(String(what["by"]) + ".damage")
	landed_at = tick
	if field.hit(id, damage):
		var spills := room() == 0 and not to_ground(what["by"])       # it would have been in the bag
		if spills:
			what["spills"] = true
		if spills or to_ground(what["by"]):
			what["falls"] = true
			falling.append([id, tick + int(data["plant"]["land_ticks"])])
		_tell("harvested", what)
		if not what.has("falls"):
			_into_the_bag()
		_fallen(id)
	else:
		_tell("hit", what)

func _into_the_bag() -> void:
	corn += 1
	if corn == carry():
		_tell("full", {"carry": corn})

# ---- corn on the ground (#279) ---------------------------------------------------------------------------------------------------
# A rake and a rocket cut the plant, and its corn falls where it stood; so does what a hand and a vacuum cut when the bag is full. The cut counts there and
# then, for its field, its gift and its key; the corn is the player's when they come by and there is a place in the bag. Until then it lies, however long
# that is: it does not rot, and nothing else takes it.

## Whether all that a tool cuts falls to the ground, and nothing of it into the bag.
func to_ground(id: String) -> bool:
	return tool(id).get("corn", "") == "ground"

## From how far the player picks up what lies.
func pickup() -> float:
	return value("player.pickup_cm") / 100.0

const LOOK := 1.6                      # metres beyond that, for which is looked too

## What has come down lies, and what lies near enough goes into the bag: the nearest first, no more of it in one tick than a hand could take, and none that
## a fence, a wall, water or rock is before. It costs next to nothing where nothing lies, with a full bag, and as long as one is on the way to it.
func _gather() -> void:
	var down: Array = []
	while not falling.is_empty() and tick >= int(falling[0][1]):
		var id: int = falling.pop_front()[0]
		if field.lay(id):
			down.append(id)
	if not down.is_empty():
		_none_at = Vector2.INF
		_near_from = Vector2.INF
		_tell("lies", {"plants": down})
	if field.lying == 0 or room() == 0:
		return
	var here := place()
	var reach := pickup()
	if here.distance_to(_none_at) + reach < _none_in:
		return
	if here.distance_to(_near_from) > LOOK or _near_reach != reach:      # what lies about, with where it lies: looked up anew every few steps
		_near_from = here
		_near_reach = reach
		_near_lie = field.lying_near(here, reach + LOOK).map(func(one: Array) -> Array: return [one[1], field.centre(one[1])])
	var most := int(data["player"]["pickup_most"])
	var next := reach + LOOK - here.distance_to(_near_from)      # the nearest that is out of reach: until one has come so much nearer there is nothing to do
	var any := false
	var best: Array = []                             # the nearest that can be had, `most` of them at the most
	for one: Array in _near_lie:
		if field.lies[one[0]] == 0:
			continue
		var d := here.distance_to(one[1])
		if d > reach:
			next = minf(next, d - 0.01)
			continue
		any = true
		if (best.size() < most or [d, one[0]] < best[-1]) and open_land(one[0]) and not _kept_off(here, one[0], one[1]):
			best.append([d, one[0]])
			best.sort()
			best.resize(mini(best.size(), most))
	for one: Array in best:
		if room() > 0 and field.pick(one[1]):
			_tell("picked", {"plant": one[1]})
			_into_the_bag()
	_none_at = here
	_none_in = 0.0 if any else next

## Whatever was looked up about the ground is of another farm, or of another place: a farm that is begun or read asks for itself (one object of the rules
## plays every farm: main.gd).
func _ask_anew() -> void:
	_none_at = Vector2.INF
	_none_in = 0.0
	_near_from = Vector2.INF
	_near_reach = 0.0
	_near_lie = []
	_about_at = Vector2.INF
	_about_reach = 0.0
	_about = []

var _near_from := Vector2.INF          # where it was last looked what lies about, for which reach, and
var _near_reach := 0.0
var _near_lie: Array = []              # what did: [the plant's cell, its middle]. None of these is saved: they only spare the asking

## The same as _shut_off, remembered for as long as nobody moves: what lies behind a fence is in reach in every tick, and is not had in any of them.
func _kept_off(here: Vector2, id: int, at: Vector2) -> bool:
	var now := hash([here, fence_high, tick if pen_at != PEN_GONE else 0])
	if now != _kept_when:
		_kept_when = now
		_kept = {}
	if not _kept.has(id):
		_kept[id] = _shut_off(here, at)
	return _kept[id]

var _kept_when := 0
var _kept := {}

## Whether something stands between two places on the ground that no arm reaches over: a wall, a building, a tree, a fence that is shut, and ground nobody
## can walk on (water, rock). A fence one can jump over is none.
func _shut_off(from: Vector2, to: Vector2) -> bool:
	if _about_at.distance_to(from) > LOOK or _about_reach != pickup():      # which there are about: found anew every few steps
		_about_at = from
		_about_reach = pickup()
		_about = []
		for i in solids.size():
			if solids[i].grow(LOOK + _about_reach).has_point(from):
				_about.append([solids[i], -1])
		for i in fences.size():
			if (fences[i]["rect"] as Rect2).grow(LOOK + _about_reach).has_point(from):
				_about.append([fences[i]["rect"], i])
		_about_rough = false
		if plan != null:
			var far := ceili((LOOK + _about_reach) / field.cell)
			var mid := field.at(from)
			for dz in range(-far, far + 1):
				for dx in range(-far, far + 1):
					if not _about_rough and not plan.walkable(mid + dz * field.grid + dx):
						_about_rough = true
	for a: Array in _about:
		if (int(a[1]) < 0 or fence_high[a[1]] > plan.fence("low_m") + 0.01) and _crosses(from, to, a[0]):
			return true
	if _about_rough:
		var steps := ceili(from.distance_to(to) / (field.cell * 0.5))
		for i in range(1, steps + 1):
			if not plan.walkable(field.at(from.lerp(to, float(i) / steps))):
				return true
	if pen_at != PEN_GONE:
		for piece: Dictionary in pen.get("pieces", []):
			if _pen_stops(piece) and _crosses(from, to, piece["rect"]):
				return true
	return false

var _about_at := Vector2.INF           # where it was last asked what stands about, for which reach, and
var _about_reach := 0.0
var _about: Array = []                 # what does: [its ground, the piece of fence it is or -1], and
var _about_rough := false              # whether there is any ground about that nobody can walk on

static func _crosses(from: Vector2, to: Vector2, box: Rect2) -> bool:
	if box.has_point(to):
		return true
	return AABB(Vector3(box.position.x, -1.0, box.position.y), Vector3(box.size.x, 2.0, box.size.y)).intersects_segment(Vector3(from.x, 0.0, from.y), Vector3(to.x, 0.0, to.y)) != null

## What follows from a plant that fell, whoever cut it: it is counted, and a field that was wholly cut gives what it gives, once.
func _fallen(id: int) -> void:
	harvested += 1
	if bot != null:
		bot.fell(self, id)
	if porter_bot != null:
		porter_bot.fell(self, id)
	var k := field.cluster_of[id] - 1
	if cleared(k):                                 # that was its last plant: no other can be, so this is once
		_find(k, "done")                               # cut from afar and never stood in: what it gave is known now, and not before
		cleared_at[field.clusters[k]["id"]] = tick
		_count_up()
		_tell("cleared", {"field": field.clusters[k]["id"], "stat": buff(k)["stat"], "bp": int(buff(k)["bp"])})
		_done(k)
		if pen_key() and k == pen_field():         # the enclosure's own key, and no other's: it is had once, for this field, and is gone when it was turned
			_tell("pen_key", {"plant": id})

# ---- the harvest robot (#275) ------------------------------------------------------------------------------------------------------
# One, bought once at its shed beside the house, with money that was earned: the demo's rule for the tools is not about it. What it does with its
# time is in robot.gd; here is what it shares with the player: the corn, the machine, and the money it is bought with.

func shed_at() -> Vector2:
	return Vector2(float(data["robot"]["shed"][0]), float(data["robot"]["shed"][1]))

## Whether the player stands before the shed, looks at it, and the robot in it is not theirs yet.
func robot_offered() -> bool:
	if plan == null or robot or penned():
		return false
	return _before(shed_at(), float(data["robot"]["reach_m"]))

func _before(what: Vector2, reach_m: float) -> bool:
	var to := what - place()
	return to.length() <= reach_m and to.normalized().dot(ahead()) > 0.75

## Which of the two robots a press would buy here: "robot", "porter", or "" for none.
func robot_for_sale() -> String:
	return "robot" if robot_offered() else ("porter" if porter_offered() else "")

func _shed(pressed: bool) -> void:
	var id := robot_for_sale() if pressed else ""
	if id == "":
		return
	used = true
	var cost := int(data[id]["cents"])
	if cents < cost:
		_tell("refused", {"id": id, "cents": cost})
		return
	cents -= cost
	if id == "robot":
		own_robot()
	else:
		own_porter()
	_tell("got", {"id": id, "cents": cost})

## The robot is the player's: it stands in its shed and looks about for work.
func own_robot() -> void:
	robot = true
	bot = Robot.new()
	bot.begin(self)

## The field the robot would be sent to if it were called now: the one the player is in, when it can work there and does not already. -1: none.
func robot_wanted() -> int:
	return zone if bot != null and zone >= 0 and bot.can_work(self, zone) and (bot.work != field.clusters[zone]["id"] or bot.rests) else -1

func _tell_robot(want: Dictionary) -> void:
	if want.get("rest", false):
		bot.rests = not bot.rests
		_tell("robot_rests" if bot.rests else "robot_goes", {})
	if want.get("call", false) and robot_wanted() >= 0:
		var id: String = field.clusters[zone]["id"]
		bot.send(self, id)
		_tell("called", {"field": id})

## The robot strikes a plant. True when it fell: its corn is the robot's.
func robot_strikes(id: int) -> bool:
	if not strikeable(id):
		return false
	var at: Vector2 = bot.at
	if not field.hit(id, value("robot.damage")):
		_tell("nibbled", {"plant": id, "at": [at.x, at.y]})
		return false
	_tell("mown", {"plant": id, "first": id, "by": "robot", "of": 1, "yaw": bot.yaw, "at": [at.x, at.y]})
	_fallen(id)
	return true

func robot_pours(count: int) -> void:
	hopper += count
	_tell("loaded", {"corn": count, "who": "robot"})

# ---- the delivery robot (#284) -------------------------------------------------------------------------------------------------------
# The second one: it comes to its place beside the machine, with its price, when the first one is bought: by then the player has carried popcorn to the
# stall by hand for long enough to know what it is for. What it does is in porter.gd; what it takes and what it sells goes through the same two
# functions as the player's (from_the_tray, over_the_counter), so nothing is there twice and nothing is lost between them.

func porter_at() -> Vector2:
	return Vector2(float(data["porter"]["home"][0]), float(data["porter"]["home"][1]))

## Whether it stands there at all, bought or not.
func porter_here() -> bool:
	return plan != null and robot

func porter_offered() -> bool:
	return porter_here() and not porter and not penned() and _before(porter_at(), float(data["porter"]["reach_m"]))

func own_porter() -> void:
	porter = true
	porter_bot = Porter.new()
	porter_bot.begin(self)

func _tell_porter(want: Dictionary) -> void:
	if want.get("rest_porter", false):
		porter_bot.rests = not porter_bot.rests
		_tell("robot_rests" if porter_bot.rests else "robot_goes", {})

func porter_takes(room_for: int) -> int:
	var takes := from_the_tray(room_for)
	if takes > 0:
		_tell("collected", {"count": takes, "left": tray, "who": "porter"})
	return takes

func porter_sells(count: int) -> int:
	var paid := over_the_counter(count, false)
	_tell("sold", {"count": count, "cents": paid, "who": "porter"})
	return paid

## Whether there is popcorn in the machine's tray, or will be without anybody bringing more corn.
func machine_works() -> bool:
	return tray > 0 or popping_until != 0 or hopper >= value("machine.corn")

# ---- keys (#258) -------------------------------------------------------------------------------------------------------------
# In the world of regions a gate is opened with a key, and a key is had for fields that are wholly cut. There is one ledger: the fields that were
# done, each once, and the gates that were opened. Points, the keys made, the keys spent and the keys in the pocket are counted from it and are
# written nowhere, so none of them can be had twice: not by coming back, not by reading a save again, not by a last blow that is struck twice.
# A key is not money: nothing sells one and nothing buys one, luck has no part in it, and QA access gives none.

## After a save was read (#260): the deal and what is known of it. A farm that was saved with its deal keeps it, whatever the dice would say today.
## A farm from before there was a deal has what the data says, as it always had. What is known: the save's own list, of fields that are there, each
## once. A farm from before gifts were hidden has no list: there every field that the player has cut in is known (they stood in it, and at that
## time saw its gift from afar anyway), and the others are for finding. A field that stands wholly cut is known in any case.
func _read_gifts(s: Dictionary) -> void:
	var dealt: Variant = s.get("gives")
	var ok: bool = dealt is Dictionary
	var want := {}
	var got := {}
	for b: Dictionary in data["buffs"]:
		want[b["stat"]] = int(want.get(b["stat"], 0)) + 1
		if ok and not (dealt.get(b["field"]) is String):
			ok = false
		elif ok:
			got[dealt[b["field"]]] = int(got.get(dealt[b["field"]], 0)) + 1
	gives = {}
	for b: Dictionary in data["buffs"]:                 # a deal that is no deal (a stat that is none, more of one than there are) is not taken
		gives[b["field"]] = String(dealt[b["field"]]) if ok and got == want else String(b["stat"])
	_gifts()
	var had: Variant = s.get("found")
	var all: Array = []
	for id: Variant in (had if had is Array else []):
		if id is String and not id in all and field.clusters.any(func(c: Dictionary) -> bool: return c["id"] == id):
			all.append(id)
	for k in field.clusters.size():
		var id: String = field.clusters[k]["id"]
		if not id in all and (cleared(k) or (not had is Array and field.cut[k] > 0)):
			all.append(id)
	found = all

## Whether there are keys in this world at all.
func keyed() -> bool:
	return plan != null and not plan.key_needs().is_empty()

## The field is wholly cut: it is written down, once. `quiet`: read from a save and not seen happening.
func _done(k: int, quiet := false) -> void:
	var id: String = field.clusters[k]["id"]
	if not keyed() or id in ledger["done"]:
		return
	var had := keys_made()
	(ledger["done"] as Array).append(id)
	if plan.key_points(id) > 0 and not quiet:
		var g := gauge()
		_tell("point", {"field": id, "points": points(), "have": g["have"], "need": g["need"], "key": keys_made() > had})
	for n in range(had, keys_made()):
		if not quiet and not shut_in():            # in the enclosure nobody is shown a key for a gate they cannot get to: it is shown when the enclosure is down (_pen_falls)
			_tell("key", {"nth": n + 1, "keys": keys_held(), "gate": plan.gates[n]["id"]})

## The points of all fields that were done.
func points() -> int:
	var sum := 0
	if keyed():
		for id: String in ledger["done"]:
			sum += plan.key_points(id)
	return sum

## The keys that were ever made: one each time the points reach what the next one costs. What is over counts for the one after it.
func keys_made() -> int:
	var made := 0
	if keyed():
		var left := points()
		for need: int in plan.key_needs():
			if left < need:
				break
			left -= need
			made += 1
	return made

func keys_spent() -> int:
	return (ledger["opened"] as Array).size()

## The keys in the pocket.
func keys_held() -> int:
	return maxi(0, keys_made() - keys_spent())

## How far the next key is: {have, need, nth}. When every key was made: {have 0, need 0, nth 0}; what is cut after that counts for nothing.
func gauge() -> Dictionary:
	if keyed():
		var left := points()
		var needs: Array[int] = plan.key_needs()
		for n in needs.size():
			if left < needs[n]:
				return {"have": left, "need": needs[n], "nth": n + 1}
			left -= needs[n]
	return {"have": 0, "need": 0, "nth": 0}

## The gate that is opened next: its place in plan.gates, or -1 when all are open. The gates are opened in their order and in no other.
func next_gate() -> int:
	return keys_spent() if keyed() and keys_spent() < plan.gates.size() else -1

func gate_open(id: String) -> bool:
	return id in ledger["opened"]

# ---- fences and gates (#259) -------------------------------------------------------------------------------------------------------
# A fence stands on every boundary of a region. It is never harmed by anything. A gate between two regions is LOCKED until a key is turned in it,
# OPEN from then on, and CROSSED once the player has walked through it into the region behind. Until then the fence on that boundary is tall and
# nobody gets over it; from then on it stands low, and a jump clears it anywhere along it, both ways. Its gate stays open. The fence round the
# world, and the fence between two regions that have no gate between them, stay tall for ever. The three states are in the ledger and nowhere else.
const LOCKED := 0
const OPEN := 1
const CROSSED := 2

## The state of a gate, by its place in plan.gates.
func gate_state(g: int) -> int:
	var id: String = plan.gates[g]["id"]
	return CROSSED if id in ledger["crossed"] else (OPEN if id in ledger["opened"] else LOCKED)

## How high every piece stands, from the ledger.
func _fence_up() -> void:
	fence_high.resize(fences.size())
	for i in fences.size():
		var f: Dictionary = fences[i]
		var state: int = gate_state(f["gate"]) if int(f["gate"]) >= 0 else LOCKED
		if f["opening"]:
			fence_high[i] = plan.fence("tall_m") if state == LOCKED else 0.0
		else:
			fence_high[i] = plan.fence("low_m") if state == CROSSED else plan.fence("tall_m")

## Whether a region is one the player may be in: the first, and every one whose gate was opened. By its place in plan.regions.
func unlocked(region: int) -> bool:
	return plan == null or (plan.chain_place(region) >= 0 and plan.chain_place(region) <= keys_spent())

## Whether a cell's corn can be aimed at and struck: everywhere in the world of two rings; in the world of regions not in a region that is locked,
## and while the enclosure stands nothing outside it.
func open_land(id: int) -> bool:
	return plan == null or (unlocked(plan.region_at(id)) and (not penned() or in_pen(field.centre(id))))

func strikeable(id: int) -> bool:
	return field.standing(id) and open_land(id)

## Whether the regions let the body go from one place to the next. The fences stop it before this is asked (they are solid); this is the rule
## itself, and it holds whatever the body did to get there: too fast, through a seam, over a corner. From a region into another only by their gate
## when it is open, or over their fence when the gate was crossed and the feet are above what is left of the fence. Out of the world never.
func _passes(was: Vector2, now: Vector2) -> bool:
	var a: int = plan.region_at(field.at(was))
	var b: int = plan.region_at(field.at(now))
	if a == b or a < 0:                            # (from outside the world, where nobody should be, every way leads back in)
		return true
	var g: int = plan.gate_of(a, b)
	if b < 0 or g < 0 or gate_state(g) == LOCKED:
		return false
	var gate: Dictionary = plan.gates[g]
	var along: float = (was.y + now.y) * 0.5 if gate["along"] == "z" else (was.x + now.x) * 0.5
	if along > float(gate["first"]) * plan.cell and along < float(gate["after"]) * plan.cell:
		if gate_state(g) == OPEN:                  # through the open gate, for the first time: from now on its fence can be jumped
			(ledger["crossed"] as Array).append(gate["id"])
			_fence_up()
			_tell("crossed", {"gate": gate["id"], "from": plan.regions[a]["id"], "to": plan.regions[b]["id"]})
		return true
	return gate_state(g) == CROSSED and (over_fence or pos.y - ground((was + now) * 0.5) >= plan.fence("low_m"))

## The locked gate the player stands before and looks at: its place in plan.gates, or -1.
func gate_faced() -> int:
	if plan == null:
		return -1
	var reach: float = plan.fence("reach_m")
	for i in fences.size():
		var f: Dictionary = fences[i]
		if not f["opening"] or gate_state(f["gate"]) != LOCKED:
			continue
		var r: Rect2 = f["rect"]
		var to := place().clamp(r.position, r.end) - place()
		if to.length() <= reach and (to.length() < 0.4 or to.normalized().dot(ahead()) > 0.6):
			return int(f["gate"])
	return -1

## Before a locked gate the hand does nothing but this: a press turns a key in it, if there is one and it is this gate's turn. A button that was
## already down when the player came there turns nothing, and a press without a key costs nothing: the gate says no. True before a locked gate.
func _gate(pressed: bool) -> bool:
	var g := gate_faced()
	if g < 0:
		return false
	if pressed:
		var id: String = plan.gates[g]["id"]
		if not open_gate(id):
			var need := gauge()
			_tell("locked", {"gate": id, "keys": keys_held(), "have": need["have"], "need": need["need"], "next": g == next_gate()})
	return true

# ---- the enclosure a new farm begins in (#265) -------------------------------------------------------------------------------------
# A high fence round the first field, the machine and the stall. Nothing breaks it and nobody gets over it. Its key is the player's when the first
# field is wholly cut: that is read off the field and written nowhere, so it cannot be had twice, and it is no key of the regions' (ledger). It is
# turned with a press before the gate, never by itself; from that tick the pieces fall one after the other, and what has fallen is gone for good.
# The tick is all that is saved of it: a farm that is left in the middle of the fall goes on with it.
const PEN_STANDS := -1
const PEN_GONE := -100000

## Whether the enclosure stands: its key was not turned yet.
func penned() -> bool:
	return pen_at == PEN_STANDS and not pen.is_empty()

## Whether it stands or is still falling: until then nothing of the world outside is shown on the glass.
func shut_in() -> bool:
	return not pen.is_empty() and pen_at != PEN_GONE and (penned() or tick < pen_down())

func in_pen(p: Vector2) -> bool:
	return not pen.is_empty() and (pen["rect"] as Rect2).has_point(p)

func pen_field() -> int:
	return field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == pen.get("field", ""))

## Whether the enclosure's key is in the pocket.
func pen_key() -> bool:
	return penned() and cleared(pen_field())

## The tick a piece begins to fall, and the one in which the last lies.
func pen_falls_at(piece: Dictionary) -> int:
	return pen_at + int(pen["turn"]) + int(piece["order"]) * int(pen["step"])

func pen_down() -> int:
	return pen_falls_at({"order": int(pen["pieces"].size()) / 2}) + int(pen["fall"])

func _pen_stops(piece: Dictionary) -> bool:
	return pen_at == PEN_STANDS or tick < pen_falls_at(piece) + int(pen["safe"])

## Whether the player stands before the enclosure's gate and looks at it, with no corn to strike there.
func pen_faced() -> bool:
	if not penned():
		return false
	var r: Rect2 = pen["pieces"][0]["rect"]
	var to := place().clamp(r.position, r.end) - place()
	return to.length() <= float(pen["reach"]) and (to.length() < 0.4 or to.normalized().dot(ahead()) > 0.6) and aimed() < 0

## A press before the enclosure's gate turns its key, or says that there is none. True before it: the hand does nothing else there.
func _pen_gate(pressed: bool) -> bool:
	if not pen_faced():
		return false
	if pressed and not open_pen():
		_tell("pen_locked", {"left": int(field.clusters[pen_field()]["size"]) - field.cut[pen_field()]})
	return true

## The enclosure's key is turned in its gate: true when this call did it. Once in a farm.
func open_pen() -> bool:
	if not pen_key():
		return false
	pen_at = tick
	used = true
	_tell("pen_turned", {})
	return true

## What falls in this tick. When the last piece lies the enclosure is gone, and the keys of the regions that were made meanwhile are shown.
func _pen_falls() -> void:
	if pen_at < 0 or pen.is_empty():
		return
	for i in pen["pieces"].size():
		if tick == pen_falls_at(pen["pieces"][i]) + int(pen["fall"]):
			_tell("pen_fell", {"piece": i})
	if tick == pen_down():
		_tell("pen_down", {})
		if keyed():
			for n in range(keys_spent(), keys_made()):
				_tell("key", {"nth": n + 1, "keys": keys_held(), "gate": plan.gates[n]["id"]})

## After a save was read. One that is older than the enclosure has none, but for a farm in which nothing was done yet: that is a new one. Nobody
## who has been outside is shut in, and nobody who is shut in stands outside.
func _read_pen(s: Dictionary) -> void:
	if pen.is_empty():
		return
	before_pen = not s.has("pen_at")
	if before_pen:
		pen_at = PEN_STANDS if harvested == 0 and made == 0 and cents == 0 and tools.is_empty() else PEN_GONE
		if pen_at == PEN_GONE and guide >= GUIDE.size():      # its first run was over before there was an enclosure: nothing is said about that
			guide = asks.size()
			guide_at = -100000
	elif pen_at < PEN_STANDS or pen_at > tick or (pen_at == PEN_STANDS and (not tools.is_empty() or not (ledger["opened"] as Array).is_empty() or range(field.cut.size()).any(func(k: int) -> bool: return field.cut[k] > 0 and k != pen_field()))):
		pen_at = PEN_GONE
	if penned() and (not in_pen(place()) or _deepest(place()).length() > 0.01):      # (who leans on the boards is in them by a rounding)
		_to_spawn()

## Beside the thing one stands in, by its nearest side; before the house if that is no place to stand either.
func _out_of_it() -> void:
	_near_at = Vector2.INF
	for i in 8:
		var out := _deepest(place())
		if out.length() < 0.001:                       # (what is left of the last step's rounding)
			break
		pos.x += out.x
		pos.z += out.y
	pos.y = ground(place())
	going = Vector2.ZERO
	rising = 0.0
	if _deepest(place()).length() >= 0.001 or not plan.walkable(field.at(place())):
		_to_spawn()

func _to_spawn() -> void:
	pos = Vector3(float(data["spawn"]["x"]), 0.0, float(data["spawn"]["z"]))
	yaw = deg_to_rad(float(data["spawn"].get("yaw_deg", 0.0)))
	pitch = 0.0
	going = Vector2.ZERO
	rising = 0.0

## A key is turned in a gate. Only the next gate takes one, and only once: true when this call opened it.
func open_gate(id: String) -> bool:
	var n := next_gate()
	if n < 0 or plan.gates[n]["id"] != id or keys_held() < 1:
		return false
	(ledger["opened"] as Array).append(id)
	used = true
	_fence_up()
	_tell("gate", {"gate": id, "to": plan.gates[n]["to"], "keys": keys_held()})
	return true

## After a save was read: the ledger is made to agree with the corn and with the plan. A field that stands cut and is not written down is written
## down now (a farm that is older than the keys, or one that was carried from another map): once, and without a show. Nothing is taken away: a
## field that was done stays done, a gate that was opened stays open, also where the plan asks for more today than it did.
func _reconcile(s: Dictionary) -> void:
	var done: Array = []
	var opened: Array = []
	if keyed():
		var had: Variant = ledger.get("done")
		var were: Variant = ledger.get("opened")
		for id: Variant in (had if had is Array else []):
			if id is String and not id in done and field.clusters.any(func(c: Dictionary) -> bool: return c["id"] == id):
				done.append(id)
		for g: Dictionary in plan.gates:               # the gates in their order: one that is open behind one that is not was never opened
			if not (were is Array and g["id"] in were):
				break
			opened.append(g["id"])
	var crossed: Array = []
	var went: Variant = ledger.get("crossed")
	for id: String in opened:                          # a gate that was not opened was never walked through
		if went is Array and id in went:
			crossed.append(id)
	ledger = {"done": done, "opened": opened, "crossed": crossed}
	_fence_up()
	if plan != null and (not unlocked(plan.region_at(field.at(place()))) or not plan.walkable(field.at(place()))):      # the save has the player in a region that is locked, outside the world, or on ground nobody walks on (rock, water): back before the door
		pos = Vector3(float(data["spawn"]["x"]), 0.0, float(data["spawn"]["z"]))
		yaw = deg_to_rad(float(data["spawn"].get("yaw_deg", 0.0)))
		going = Vector2.ZERO
		rising = 0.0
	if plan != null:
		pos.y = maxf(pos.y, ground(place()))       # a farm that was saved when the ground was level stands on the ground as it is now, and not in it
	for k: int in _as_they_fell():
		_done(k, true)
	_read_pen(s)
	if plan != null and landmarks.any(func(l: Dictionary) -> bool: return (l["solid"] as Rect2).has_point(place())):
		_out_of_it()                                # a tree or a rock stands now where the player stood (#274): they stand beside it
	if plan != null and solids.any(func(b: Rect2) -> bool: return b.has_point(place())):      # a building stands now where the player stood (the house was moved back, #265)
		_to_spawn()

# ---- popcorn and rockets -----------------------------------------------------------------------------------------------------

## The gun (#282): one shot is one corn out of the bag, taken in the tick in which it is fired and at no other time. After `gun.shots` of them it is made
## ready again, which takes a moment and no corn. What an older farm had loaded was paid for: it is fired first, each of it once. Finished popcorn is never
## touched.
func _shoot(pressed: bool) -> bool:
	if ammo + corn == 0:
		if pressed:
			_tell("empty", {})
		return false
	if clip == 0:
		clip = value("gun.shots")
		ready_at = tick + value("gun.load_ticks")
		_tell("armed", {"shots": clip})
		return true
	clip -= 1
	var paid := ammo == 0
	if paid:
		corn -= 1
	else:
		ammo -= 1
	ready_at = tick + value("gun.cooldown_ticks")
	struck_at = tick
	var look := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var from := eye() + look * Vector3(0.12, -0.14, -0.70)
	var end := eye() + look * Vector3(0.0, 0.0, -20.0)
	end = _meets(eye(), end).get("at", end)          # to what is in the middle of the picture, and a little up for what it drops on the way
	var way := (end - from).normalized() * float(data["gun"]["speed_mps"])
	way.y += float(data["gun"]["drop_mps2"]) * 0.5 * from.distance_to(end) / float(data["gun"]["speed_mps"])
	_tell("shot", {"left": clip, "paid": paid})
	if not _ends(eye(), from):
		shots.append([from.x, from.y, from.z, way.x, way.y, way.z, tick + int(data["gun"]["life_ticks"])])
	return true

# ---- the rocket (#272) ---------------------------------------------------------------------------------------------------------------
# It is thrown and not steered. Where the eye looked, how fast it leaves and what it weighs are taken once, at the launch; after that nothing that is
# looked at, held, bought or stood on moves it. Where it is follows from that and from the ticks that went by, so a farm that is read back shows it in
# the same place and it lands on the same cell. It asks for nothing to aim at: it can be thrown at the sky, and comes down.

## A rocket leaves. One that has no room to leave (a wall before the nose) bursts there. With `most` in the air the tool stays ready.
func _launch() -> bool:
	if flying.size() >= int(data["rocket"]["most"]):
		return false
	var look := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var from := eye() + look * Vector3(0.16, -0.12, -0.8)
	var way := look * Vector3(0.0, 0.0, -float(data["rocket"]["speed_mps"]) * value("rocket.speed_pct") / 100.0)
	_wait(value("rocket.cooldown_ticks"))
	struck_at = tick
	_tell("fired", {})
	var one := {"from": [from.x, from.y, from.z], "way": [way.x, way.y, way.z], "drop": float(data["rocket"]["drop_mps2"]), "fired": tick}
	var met := _stopped(eye(), from)
	if met.is_empty():
		flying.append(one)
	else:
		_burst(one, met)
	return true

## Where a rocket is so many ticks after it was fired.
static func rocket_at(f: Dictionary, ticks: float) -> Vector3:
	var t := ticks * DT
	return Vector3(f["from"][0], f["from"][1], f["from"][2]) + Vector3(f["way"][0], f["way"][1], f["way"][2]) * t - Vector3(0.0, 0.5 * float(f["drop"]) * t * t, 0.0)

## Whether what flies from one point to the next comes to the ground, to water or to something solid on the way, and where: {at, by}, or nothing. Corn
## stops nothing here. The whole way is asked and not only its end: however fast it flies, nothing is jumped over.
func _stopped(from: Vector3, to: Vector3) -> Dictionary:
	var met := _meets(from, to)
	var end: Vector3 = met.get("at", to)
	var parts := maxi(1, ceili(from.distance_to(end) / (field.cell * 0.5)))
	var over := from
	for i in parts:
		var now := from.lerp(end, float(i + 1) / parts)
		if now.y <= _surface(now):
			for n in 10:                               # between the last place over the ground and the first under it
				var mid := over.lerp(now, 0.5)
				if mid.y <= _surface(mid):
					now = mid
				else:
					over = mid
			return {"at": now, "by": "water" if _surface(now) > ground(Vector2(now.x, now.z)) else "ground"}
		over = now
	if met.is_empty():
		return {}
	return {"at": end, "by": "wall" if _dummy_met(met) < 0 else "dummy", "i": met["i"]}

## What lies under a point: the ground, a bridge's deck, or the water over the ground.
func _surface(p: Vector3) -> float:
	var high := ground(Vector2(p.x, p.z))
	return high if plan == null or plan.flat else maxf(high, plan.ground_is("water_m"))

## Which of the dummies was met (_meets), or -1: they are the last of the solids.
func _dummy_met(met: Dictionary) -> int:
	return int(met["i"]) - (solids.size() - data["dummies"].size()) if int(met["i"]) >= 0 else -1

## It bursts where it was stopped, once: it is no longer in `flying` when this is called. What stands in the cells round the one it came down on is
## struck, if it may be: the land and the regions' locks are asked now, as they are when it lands, and not as they were when it left.
func _burst(f: Dictionary, met: Dictionary) -> void:
	var at: Vector3 = met["at"]
	var mid := Vector2i(field.column(at.x), field.column(at.z))
	var all := in_order(patch(mid, rows("rocket")).filter(strikeable), mid)
	var way := atan2(-float(f["way"][0]), -float(f["way"][2]))
	if met["by"] == "dummy":
		_tell("bonk", {"id": data["dummies"][_dummy_met(met)]["id"], "at": [at.x, at.y, at.z], "yaw": way})
	_tell("blast", {"at": [at.x, at.y, at.z], "by": met["by"], "of": all.size(), "flight": f})
	for id: int in all:
		var off := Vector2(cell_of(id) - mid)                                    # each is pushed away from the burst, and the one under it the way the rocket flew
		_blow(id, {"plant": id, "first": all[0], "of": all.size(), "by": "rocket", "from": [at.x, at.z], "yaw": atan2(-off.x, -off.y) if off != Vector2.ZERO else way})

## The cells of a patch with its middle on one cell: row after row from the north, each as wide as `rows` says.
func patch(mid: Vector2i, wide: Array) -> Array:
	var out: Array = []
	for j in wide.size():
		for i in int(wide[j]):
			var c := mid + Vector2i(i - int(wide[j]) / 2, j - wide.size() / 2)
			if c.x >= 0 and c.y >= 0 and c.x < field.grid and c.y < field.grid:
				out.append(c.y * field.grid + c.x)
	return out

## What is in the air goes on by one tick. A rocket that leaves the world, or has flown longer than any throw lasts, is gone without a sound.
func _fly() -> void:
	var aloft := flying
	flying = []
	var edge: float = field.grid * field.cell * 0.5 + 20.0
	for f: Dictionary in aloft:
		var gone := tick - int(f["fired"])
		if gone <= 0:
			flying.append(f)
			continue
		var now := rocket_at(f, gone)
		var met := _stopped(rocket_at(f, gone - 1), now)
		if not met.is_empty():
			_burst(f, met)
		elif gone < int(data["rocket"]["life_ticks"]) and absf(now.x) < edge and absf(now.z) < edge:
			flying.append(f)
	var left: Array = []
	for s: Array in shots:
		var from := Vector3(s[0], s[1], s[2])
		var to := from + Vector3(s[3], s[4], s[5]) * DT
		if not _ends(from, to) and tick < int(s[6]):
			left.append([to.x, to.y, to.z, s[3], float(s[4]) - float(data["gun"]["drop_mps2"]) * DT, s[5], s[6]])
	shots = left

## Whether a popcorn that flies from one point to the next is stopped on the way: by a wall, a dummy, corn or the ground. It harms nothing.
func _ends(from: Vector3, to: Vector3) -> bool:
	var met := _meets(from, to)
	var at: Vector3 = met.get("at", to)
	var by := ""
	for part: float in [0.0, 0.5, 1.0]:              # a tick is half a cell long: no plant is jumped over
		var p := from.lerp(at, part)
		var cell := field.at(Vector2(p.x, p.z))
		if field.standing(cell) and p.y - base_of(cell) < float(data["plant"]["height_m"]):
			at = p
			by = "corn"
			break
	if by == "" and not met.is_empty():
		var dummy := _dummy_met(met)                 # a fence is a wall: it harms nothing, and nothing harms it
		by = "wall" if dummy < 0 else "dummy"
		if dummy >= 0:
			_tell("bonk", {"id": data["dummies"][dummy]["id"], "at": [at.x, at.y, at.z], "yaw": atan2(from.x - to.x, from.z - to.z)})
	var floor := ground(Vector2(to.x, to.z))
	if by == "" and to.y <= floor:
		by = "ground"
		at = from.lerp(to, clampf((from.y - floor) / maxf(from.y - to.y, 0.0001), 0.0, 1.0))
	if by == "":
		return false
	_tell("spent", {"at": [at.x, at.y, at.z], "by": by, "way": [to.x - from.x, to.y - from.y, to.z - from.z]})
	return true

## The standing plants next to one, those nearest to the player first: what a wider hand takes along.
func _beside(id: int, most: int) -> Array:
	var near: Array = []
	if most <= 0:
		return near
	for dz: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			var other := id + dz * field.grid + dx
			if (dx != 0 or dz != 0) and strikeable(other):
				near.append([place().distance_squared_to(field.centre(other)), other])
	near.sort()
	return near.slice(0, most).map(func(n: Array) -> int: return n[1])

# ---- the hub: nobody presses anything, being there is enough ---------------------------------------------------------------------

func at_building(id: String) -> bool:
	var b: Dictionary = data[id]
	return place().distance_to(Vector2(float(b["x"]), float(b["z"]))) <= zone_of(id)

## How near is near enough to a building: its own ring, and what the player has bought on top of it.
func zone_of(id: String) -> float:
	return float(data[id]["zone_m"]) + value(id + ".reach_cm") / 100.0

## How many popcorn the player carries, and how many more go in (#280). They have a place of their own: corn takes none of it, and they take none of the
## corn's. What is over the number, in a farm from before there was one, stays in the hand until it is sold, and no more goes in until then.
func popcorn_carry() -> int:
	return value("player.popcorn")

func popcorn_room() -> int:
	return maxi(0, popcorn_carry() - popcorn)

## Popcorn out of the machine, for whoever has come for it with so many places: how many they are. What there is no place for waits in the machine, however
## much it is, and the machine goes on.
func from_the_tray(room_for: int) -> int:
	var takes := clampi(room_for, 0, tray)
	tray -= takes
	return takes

## Popcorn over the counter, whoever brings it: it is paid there and then. The hundredths of a dollar it brought.
func over_the_counter(count: int, by_hand := true) -> int:
	var paid := _pay(count * value("stall.cents"), by_hand)
	cents += paid
	sold += count
	return paid

## The machine works by itself, near or far: a batch at a time, from what waits in it. Whoever comes by puts in from the bag what makes whole
## batches with what waits there (what is over stays in the bag) and takes what is done.
func _pop() -> void:
	var batch := value("machine.corn")
	if popping_until != 0 and tick >= popping_until:
		popping_until = 0
		var out := popping * value("machine.popcorn")
		popping = 0
		tray += out
		made += out
		_tell("popped", {"count": out})
	if at_building("machine"):
		var takes := from_the_tray(popcorn_room())
		if takes > 0:
			popcorn += takes
			_tell("collected", {"count": takes, "left": tray, "who": "player"})
			if popcorn_room() == 0:
				_tell("popcorn_full", {"carry": popcorn, "left": tray})
		var lacks := posmod(-hopper, batch)           # less than a batch may wait in it, from the robot: the bag makes it whole
		var whole := lacks + (corn - lacks) / batch * batch if corn >= lacks else 0
		if whole > 0:
			corn -= whole
			hopper += whole
			_tell("loaded", {"corn": whole, "who": "player"})
	if popping_until == 0 and hopper >= batch:
		popping = mini(hopper / batch, value("machine.pots"))
		hopper -= popping * batch
		popping_until = tick + value("machine.ticks")
		_tell("popping", {"corn": popping * batch})

func _sell() -> void:
	if popcorn == 0 or not at_building("stall"):
		return
	var count := popcorn
	popcorn = 0
	_tell("sold", {"count": count, "cents": over_the_counter(count), "who": "player"})

## Where the player is, for the count at the top: "hub", "field" (in one, or with a plant of one in reach) or "outside" (beyond the fields, or on ground
## between them that is nobody's). A field that is only near is not named.
func where() -> String:
	if here() >= 0:
		return "field"
	return "hub" if field.in_hub(data["world"]["hub"], place()) else "outside"

## The cluster the player is in or has a plant of within a hand's reach, by its place in field.clusters; -1 in the hub or between fields. It is the
## body that is asked, not the eye: standing on the field's ground, or a plant of it that the bare hand could strike from here (1.9 m, looked at,
## with nothing solid between: no wall, no fence), or one that touches the body. Never a field of a region that is locked. A tool that reaches
## further does not make this reach further: what a field gives while one is "in" it, and that its gift becomes known (#260), hang on this.
func here() -> int:
	var id := field.at(place())
	if id >= 0 and field.cluster_of[id] != 0 and open_land(id):
		return field.cluster_of[id] - 1
	id = sighted()                                 # as far as a hand reaches, whatever is in it
	if id >= 0 and _behind(id):
		id = -1
	if id < 0:
		id = _in_the_way()
	return field.cluster_of[id] - 1 if id >= 0 else -1

func _tell(kind: String, what: Dictionary) -> void:
	news_count += 1
	what["kind"] = kind
	what["tick"] = tick
	what["seq"] = news_count
	news.append(what)
	if news.size() > MOST_NEWS:
		news.pop_front()

# ---- the save: every variable that is not data -------------------------------------------------------------------------------

## The variables of a run, by name. A new variable of the rules is added here and is saved: tests/test_rules.gd names the one that is not.
## A save from before it was there keeps what a new game gives it.
const SAVED: Array[String] = ["tick", "pos", "going", "rising", "yaw", "pitch", "walked", "ready_at", "struck_at", "landed_at", "holding", "corn", "popcorn", "cents",
	"hopper", "popping_until", "popping", "tray", "harvested", "sold", "made", "owned", "tools", "gifts", "held", "spare", "lance_at", "queued", "flung", "wave", "looked", "ammo", "clip", "shots", "flying", "falling",
	"zone", "zone_since", "cleared_at", "early", "small", "econ", "guide", "guide_at", "ledger", "found", "gives", "pen_at", "robot", "porter"]

func to_save() -> Dictionary:
	var out := {"luck_seed": str(luck.seed), "luck_state": str(luck.state), "map": field.mark()}
	if plan == null:
		out["corn_now"] = field.hp.compress(FileAccess.COMPRESSION_ZSTD)
		if field.lying > 0:
			out["lies_now"] = field.lies.compress(FileAccess.COMPRESSION_ZSTD)
	else:                                           # the world of regions: every field's plants in the field's own order, whatever the map (progress())
		out["world"] = plan.data["id"]
		var packed := {}
		var all := progress(field)
		for id: String in all:
			packed[id] = (all[id] as PackedByteArray).compress(FileAccess.COMPRESSION_ZSTD)
		out["fields"] = packed
		if field.lying > 0:                         # and what lies there, for the fields where something does
			var lie := {}
			for k in field.clusters.size():
				var there := field.lying_of(k)
				if not there.is_empty():
					lie[field.clusters[k]["id"]] = there.compress(FileAccess.COMPRESSION_ZSTD)
			out["lying"] = lie
	for k in SAVED:
		out[k] = get(k)
	if not later_owned.is_empty():
		out["owned"] = (owned as Dictionary).duplicate()
		for id: String in later_owned:
			out["owned"][id] = later_owned[id]
	if not later.is_empty():                       # what a later build's save owned is in this build's save too: nothing of the player's is dropped on the way through an older build
		out["tools"] = (tools as Dictionary).duplicate()
		out["gifts"] = (gifts as Dictionary).duplicate()
		for id: String in later:
			out["tools"][id] = true
			if later[id]:
				out["gifts"][id] = true
	if bot != null:
		out["bot"] = bot.to_save(self)
	if porter_bot != null:
		out["porter_bot"] = porter_bot.to_save(self)
	return out

## Called on a run that has just begun. What the save does not have, or has as another kind of value, stays as it began: it is never half read.
func from_save(s: Dictionary) -> void:
	for k in SAVED:
		if s.has(k):
			set(k, _like(s[k], get(k)))
	var had: Dictionary = owned                    # a save may have an upgrade that is no more, or more of one than there are
	owned = {}
	for u in data["upgrades"]:
		if had.get(u["id"]) is int or had.get(u["id"]) is float:
			owned[u["id"]] = clampi(int(had[u["id"]]), 0, u["cents"].size())
	later_owned = {}
	for id: Variant in had:                        # one this build does not know: kept as it came (a whole number, and a name and not a path)
		if id is String and upgrade(id).is_empty() and (had[id] is int or had[id] is float) and int(had[id]) > 0 and id.is_valid_ascii_identifier():
			later_owned[id] = int(had[id])
	_add_up()
	var paid: Dictionary = tools
	tools = {}
	for t in data["tools"]:
		if t["id"] != "hand" and paid.get(t["id"]) is bool and paid[t["id"]]:
			tools[t["id"]] = true
	var given: Dictionary = gifts
	later = {}                                     # a tool this build does not have (a save of a build after it, #296): it stays the player's, and is written back as it came
	for id: Variant in paid:
		if id is String and id != "hand" and tool(id).is_empty() and paid[id] is bool and paid[id] and id.is_valid_ascii_identifier():
			later[id] = given.get(id) is bool and given[id]
	gifts = {}
	for id: String in tools:
		if given.get(id) is bool and given[id]:
			gifts[id] = true
	if not s.has("pen_at"):
		_older_bag()
	if int(s.get("econ", 1)) < 3:
		_split_grip()
	if not usable(held):
		held = "hand"
	if spare != "" and (not usable(spare) or tool(spare).has("key")):
		spare = ""
	ammo = clampi(ammo, 0, value("gun.shots"))
	clip = clampi(clip if s.has("clip") else ammo, 0, value("gun.shots"))      # an older farm: what was loaded is ready to fly, each of it once (#282)
	shots = shots.filter(func(p: Variant) -> bool: return p is Array and p.size() == 7 and p.all(func(n: Variant) -> bool: return n is float or n is int))
	if not flung.is_empty() and not _is_disc(flung):
		flung = {}
	if not wave.is_empty() and not _is_wave(wave):
		wave = {}
	flying = flying.filter(_flies).slice(0, int(data["rocket"]["most"]))      # one that an older build left in the air (#272: it flew to a plant) is not there: `_like` has put it away
	if popping_until != 0 and popping == 0:
		popping = 1                                # a save from before there were pots
	if not s.has("landed_at"):
		landed_at = struck_at                      # before #272 a strike was a strike at a plant (all but the gun's)
	if not s.has("guide"):                         # a save from before there was a first run: what is done is done, and nothing is said about it
		guide = 0
		while guide < GUIDE.size() and guide_done(GUIDE[guide]):
			guide += 1
		guide_at = -100000
	guide = clampi(guide, 0, asks.size())
	moved_at = tick
	came_from = clampi(econ, 1, ECON) if s.has("econ") else 1
	if came_from < 2:                              # begun when a batch was ten popcorn, and one more for each "yield": what was already in the pot is
		var out := popping * (10 + level("yield"))    # finished as it was promised. Corn that only waits is corn, and popcorn that is done stays done
		tray += out
		made += out
		popping = 0
		popping_until = 0
	econ = ECON
	var plants: Variant = s.get("field_hp")        # a byte for every cell: a save of schema 2
	if plan != null:
		plants = null                               # the world of regions reads the corn field by field
		_carry(s)
	elif s.get("corn_now") is PackedByteArray and not s["corn_now"].is_empty():
		plants = s["corn_now"].decompress(field.hp.size(), FileAccess.COMPRESSION_ZSTD)
	old_land = false
	if plants is PackedByteArray and plants.size() == field.hp.size() and s.get("map", field.mark()) == field.mark():
		_regrow(plants)                            # else it is the corn of another map, and that of this one stands as in a new game
	elif plants is PackedByteArray and plants.size() == field.hp.size() and field.starter() >= 0 and s.get("map") == field.mark_before_starter():
		old_land = true                            # the map of 0.1.2 and before: every field is where it was, and the starter field is new and whole
		var grown: PackedByteArray = plants.duplicate()
		for i in grown.size():
			if field.cluster_of[i] == field.starter() + 1:
				grown[i] = field.full
		_regrow(grown)
	if old_land and field.cluster_of[maxi(0, field.at(place()))] == field.starter() + 1:      # where the player stood, the starter field stands now: back before the door
		pos = Vector3(float(data["spawn"]["x"]), 0.0, float(data["spawn"]["z"]))
		going = Vector2.ZERO
		rising = 0.0
	if s.get("luck_seed") is String and s.get("luck_state") is String:
		luck.seed = String(s["luck_seed"]).to_int()
		luck.state = String(s["luck_state"]).to_int()
	for k: String in ["tick", "corn", "popcorn", "cents", "hopper", "popping", "popping_until", "tray", "harvested", "sold", "made"]:
		set(k, maxi(0, int(get(k))))
	early = clampi(early, 0, PARTS - 1)
	small = clampi(small, 0, WHOLE - 1)
	_read_lying(s)
	_read_gifts(s)
	_count_up()
	var when: Dictionary = cleared_at
	cleared_at = {}
	for k in field.clusters.size():
		var id: String = field.clusters[k]["id"]
		if cleared(k):
			cleared_at[id] = int(when[id]) if when.get(id) is int or when.get(id) is float else 0
	_reconcile(s)
	robot = robot and plan != null
	bot = null
	if robot:
		bot = Robot.new()
		bot.begin(self)
		bot.from_save(self, s["bot"] if s.get("bot") is Dictionary else {})
	porter = porter and porter_here()
	porter_bot = null
	if porter:
		porter_bot = Porter.new()
		porter_bot.begin(self)
		porter_bot.from_save(self, s["porter_bot"] if s.get("porter_bot") is Dictionary else {})
	zone = clampi(zone, -1, field.clusters.size() - 1)       # as it was, though it may have changed since: the next tick sees that, in both games

## The corn as it was, and the counts from it: they are never read from a file, so they cannot disagree with the plants.
# ---- from one map to another (#257) ------------------------------------------------------------------------------------------------
# A field keeps its name and its number of plants on every map. Its plants have an order of their own (field.cells_of: row by row from the north), and
# the n-th plant of f05 on one map is the n-th plant of f05 on the other. What was cut and what was half cut is carried so, plant for plant: every field
# has as many standing, as many struck and as many cut as before, a field that was cleared is cleared, and nothing is counted twice. Where in the
# field the cut plants stand is another matter: the field has another shape. A cell's number is never carried from one map to another.

## Every field's plants in the field's own order: {field's id: a byte for each plant}.
static func progress(of: RefCounted) -> Dictionary:
	var out := {}
	for k in of.clusters.size():
		out[of.clusters[k]["id"]] = of.plants_of(k)
	return out

## Puts every field's plants where the field is on this map. A field the other map does not have, or has with another number of plants, stands whole.
## The fields' ids that were taken.
func take_progress(got: Dictionary) -> Array:
	var taken: Array = []
	for k in field.clusters.size():
		var id: String = field.clusters[k]["id"]
		var cells: PackedInt32Array = field.cells_of(k)
		if not got.get(id) is PackedByteArray or (got[id] as PackedByteArray).size() != cells.size():
			continue
		var hp: PackedByteArray = got[id]
		field.cut[k] = 0
		for i in cells.size():
			field.hp[cells[i]] = mini(hp[i], field.full)
			if hp[i] == 0:
				field.cut[k] += 1
		taken.append(id)
	return taken

## The corn of a save, in the world of regions. A save of this world has it field by field. A save of the world of rings (0.1.x, and what is published
## now) has a byte for every cell of that map: that map is laid once more as it was, the save's corn is put on it, and each field is read off it.
func _carry(s: Dictionary) -> void:
	var got := {}
	if s.get("fields") is Dictionary:
		for id: String in s["fields"]:
			var k := field.clusters.find_custom(func(c: Dictionary) -> bool: return c["id"] == id)
			if k >= 0 and s["fields"][id] is PackedByteArray:
				got[id] = (s["fields"][id] as PackedByteArray).decompress(int(field.clusters[k]["size"]), FileAccess.COMPRESSION_ZSTD)
	else:
		var rings := Field.new()
		rings.plant(data["world"], field.full)
		var plants: Variant = s.get("field_hp")
		if s.get("corn_now") is PackedByteArray and not s["corn_now"].is_empty():
			plants = s["corn_now"].decompress(rings.hp.size(), FileAccess.COMPRESSION_ZSTD)
		if not plants is PackedByteArray or plants.size() != rings.hp.size():
			return
		var before: bool = rings.starter() >= 0 and s.get("map") == rings.mark_before_starter()      # the map of 0.1.2: the first field is new, and whole
		if s.get("map", rings.mark()) != rings.mark() and not before:
			return                                  # the corn of a map nobody knows: this world's stands as in a new game
		for i in rings.hp.size():
			rings.hp[i] = 0 if rings.cluster_of[i] == 0 else (rings.full if before and rings.cluster_of[i] == rings.starter() + 1 else mini(plants[i], rings.full))
		got = progress(rings)
		carried = "rings"
	take_progress(got)
	if carried != "" or field.standing(field.at(place())) or not plan.walkable(field.at(place())):      # where the player stood is another place now: back before the door
		pos = Vector3(float(data["spawn"]["x"]), 0.0, float(data["spawn"]["z"]))
		yaw = deg_to_rad(float(data["spawn"].get("yaw_deg", 0.0)))
		pitch = 0.0
		going = Vector2.ZERO
		rising = 0.0

## What lies on the ground, as the save has it. Corn lies only where a plant of a field was cut, one on a cell; a save from before anything lay (#279) has
## none, for there all that was cut had gone into the bag. What was still falling falls on; it lies already if its cell cannot be known again.
func _read_lying(s: Dictionary) -> void:
	field.bare()
	if plan == null:
		var all: Variant = s["lies_now"].decompress(field.lies.size(), FileAccess.COMPRESSION_ZSTD) if s.get("lies_now") is PackedByteArray and not s["lies_now"].is_empty() else null
		if all is PackedByteArray and all.size() == field.lies.size() and s.get("map") == field.mark():
			for id in all.size():
				if all[id] != 0:
					field.lay(id)
	elif s.get("lying") is Dictionary and carried == "":
		for k in field.clusters.size():
			var got: Variant = s["lying"].get(field.clusters[k]["id"])
			var cells: PackedInt32Array = field.cells_of(k)
			var there: PackedByteArray = got.decompress(cells.size(), FileAccess.COMPRESSION_ZSTD) if got is PackedByteArray and not got.is_empty() else PackedByteArray()
			for i in there.size() if there.size() == cells.size() else 0:
				if there[i] != 0:
					field.lay(cells[i])
	var were: Array = falling
	falling = []
	var seen := {}
	for f: Variant in were:
		if f is Array and f.size() == 2 and f.all(_is_number) and field.can_lie(int(f[0])) and not seen.has(int(f[0])):
			seen[int(f[0])] = true
			falling.append([int(f[0]), clampi(int(f[1]), tick, tick + int(data["plant"]["land_ticks"]))])
	_ask_anew()

## The region the player stands in: its id, or "" in the world of rings and outside every region.
func region() -> String:
	if plan == null:
		return ""
	var r: int = plan.region_at(field.at(place()))
	return String(plan.regions[r]["id"]) if r >= 0 else ""

func _regrow(hp: PackedByteArray) -> void:
	field.hp = hp.duplicate()
	field.cut.fill(0)
	for i in hp.size():
		var c := field.cluster_of[i]
		if c == 0:
			field.hp[i] = 0
		elif hp[i] == 0:
			field.cut[c - 1] += 1

## Whether something that a save says is in the air can be: a rocket as _launch() makes one, fired not long ago.
func _flies(f: Variant) -> bool:
	if not f is Dictionary or not ["from", "way"].all(func(k: String) -> bool: return f.get(k) is Array and f[k].size() == 3 and f[k].all(_is_number)) or not _is_number(f.get("drop")) or not _is_number(f.get("fired")):
		return false
	return float(f["drop"]) > 0.0 and int(f["fired"]) <= int(tick) and int(tick) - int(f["fired"]) < int(data["rocket"]["life_ticks"])

static func _is_number(n: Variant) -> bool:
	return (n is float or n is int) and is_finite(float(n))

## The saved value where it is of the kind the game has there, else what the game began with. A number is a number: one that was whole when it was
## saved and is a fraction in the game now (or the other way round) is still the player's.
func _like(got: Variant, mine: Variant) -> Variant:
	if got is int and mine is float:
		return float(got)
	if got is float and mine is int:
		return int(got)
	return got if mine == null or typeof(got) == typeof(mine) else mine
