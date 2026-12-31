extends RefCounted
## The way of corn, popcorn and money through the hub, piece by piece (#281). The rules move all of it in one tick: what goes into the machine is in it, and
## what is sold is paid, before anything is seen to move. Here is when each piece of it is seen to set out and to come, for the picture (goods.gd), the
## numbers on the glass (hud.gd) and the ear (sound.gd) alike: they follow one schedule, and nothing of it goes back into the rules. So nothing can be lost
## or had twice by walking away, by a pause, by a slow frame or by putting the farm away in the middle of it: what was still on its way is there already.
## The numbers are data/flow.json's.

const LEGS := {"loaded": "load", "popped": "drop", "collected": "take", "sold": "sell"}
const KEPT := 40                               # of these at once, the newest: more than ever are seen
static var _data: Dictionary = {}
static var _news: Array = []
static var _seen := 0
static var _on: Array = []                     # what is on its way: {leg, count, cents, who, seq, tick (it is told), wait (ticks until its first piece sets out)}

static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/flow.json"))
	return _data

static func leg(id: String) -> Dictionary:
	return data()["legs"][id]

## How many pieces are drawn for so many: each one of a few, and of many as many as say that it is more.
static func pieces(id: String, count: int) -> int:
	if id == "pay":
		return clampi(roundi(float(data()["coins"]["at_least"]) + float(data()["coins"]["each_doubling"]) * _doubled(count)), 1, int(leg(id)["most"]))
	var few := int(data()["one_each_up_to"])
	return count if count <= few else mini(int(leg(id)["most"]), few + roundi(5.0 * _doubled(count / float(few))))

static func _doubled(n: float) -> float:
	return log(maxf(1.0, n)) / log(2.0)

## So many pieces set out within so many ticks: [ticks, pieces]. Whole numbers, so that a piece and the count of the pieces never disagree by one.
static func _pace(id: String, of: int) -> Array:
	var row := leg(id)
	return [int(row["every"]), 1] if int(row["every"]) * of <= int(row["within"]) else [int(row["within"]), of]

## The tick after the first one's in which piece `k` of `of` sets out.
static func sets_out(id: String, k: int, of: int) -> int:
	var pace := _pace(id, of)
	return k * int(pace[0]) / int(pace[1])

## From the first that sets out to the last that has come.
static func lasts(id: String, count: int) -> int:
	var of := pieces(id, count)
	return sets_out(id, of - 1, of) + int(leg(id)["flies"])

## How many of the pieces have set out `age` ticks after the first could, and how many have come.
static func gone(id: String, of: int, age: int) -> int:
	if age < 0:
		return 0
	var pace := _pace(id, of)
	return mini(of, ((age + 1) * int(pace[1]) + int(pace[0]) - 1) / int(pace[0]))

static func come(id: String, of: int, age: int) -> int:
	return gone(id, of, age - int(leg(id)["flies"]))

## All that is on its way now, the oldest first.
static func on(rules: RefCounted) -> Array:
	if not is_same(rules.news, _news) or rules.news_count < _seen:
		_news = rules.news
		_seen = rules.news_count - rules.news.size()
		_on = []
	var more: int = mini(rules.news_count - _seen, rules.news.size())
	if more > 0:
		for n: Dictionary in rules.news.slice(-more):
			if LEGS.has(String(n["kind"])):
				_take_up(n)
		_seen = rules.news_count
	while not _on.is_empty() and (_on.size() > KEPT or rules.tick > int(_on[0]["over"])):
		_on.pop_front()
	return _on

static func _take_up(n: Dictionary) -> void:
	var id: String = LEGS[n["kind"]]
	var count := int(n.get("count", n.get("corn", 0)))
	if count <= 0:
		return
	var it := {"leg": id, "count": count, "of": pieces(id, count), "who": String(n.get("who", "player")), "seq": int(n["seq"]), "cents": 0, "begins": int(n["tick"])}
	# popcorn is taken from the tray when it has come down there, and is sold when it is in the hand: also where all of it is done in one tick. Where more
	# was there already, that goes first and nobody waits
	var before: String = {"take": "drop", "sell": "take"}.get(id, "")
	var coming := 0
	var till := 0
	for o: Dictionary in _on:
		if o["leg"] == before and int(o["ends"]) > int(n["tick"]) and (id == "take" or o["who"] == it["who"]):
			coming += int(o["count"])
			till = maxi(till, int(o["ends"]))
	if count <= coming:
		it["begins"] = mini(till, int(n["tick"]) + int(data()["waits_most"]))
	it["ends"] = int(it["begins"]) + lasts(id, count)
	it["over"] = int(it["ends"]) + (int(data()["lies_on_the_counter"]) + int(data()["into_the_bags"]) if id == "sell" else 0)
	_put(it)
	if id == "sell":                                   # it is paid as the first of it lies on the counter
		var paid := {"leg": "pay", "count": count, "of": pieces("pay", count), "who": it["who"], "seq": it["seq"], "cents": int(n["cents"]), "begins": int(it["begins"]) + int(leg("sell")["flies"])}
		paid["ends"] = int(paid["begins"]) + lasts("pay", count)
		paid["over"] = paid["ends"]
		_put(paid)

static func _put(it: Dictionary) -> void:
	var at := _on.size()
	while at > 0 and int(_on[at - 1]["over"]) > int(it["over"]):
		at -= 1
	_on.insert(at, it)

## What the numbers on the glass, the tray and the trough still have to say otherwise than the rules, for what is on its way: how much more (or, below
## nought, less) of each is seen than there is. Never so much less that less than nothing would be seen. Asked by three in a tick, and answered once.
static func still(rules: RefCounted) -> Dictionary:
	var asked := [rules.get_instance_id(), rules.tick, rules.news_count]
	if asked == _asked:
		return _still
	_asked = asked
	var off := {"corn": 0, "popcorn": 0, "tray": 0, "hopper": 0, "cents": 0}
	for it: Dictionary in on(rules):
		var age: int = rules.tick - int(it["begins"])
		var count := int(it["count"])
		var of := int(it["of"])
		var left := count - count * gone(it["leg"], of, age) / of      # has not set out
		var out := count - count * come(it["leg"], of, age) / of       # has not come
		var own: bool = it["who"] == "player"
		match String(it["leg"]):
			"load":
				off["corn"] += left if own else 0
				off["hopper"] -= out
			"drop":
				off["tray"] -= out
			"take":
				off["tray"] += left
				off["popcorn"] -= out if own else 0
			"sell":
				off["popcorn"] += left if own else 0
			"pay":
				off["cents"] -= int(int(it["cents"]) * (1.0 - _runs(it, age)))
	_still = {"corn": off["corn"]}
	for what: String in ["popcorn", "tray", "hopper", "cents"]:
		_still[what] = maxi(int(off[what]), -int(rules.get(what)))
	return _still

static var _asked: Array = []
static var _still: Dictionary = {}

## The money runs up from the first coin that comes to the last.
static func _runs(it: Dictionary, age: int) -> float:
	var flies := int(leg("pay")["flies"])
	return smoothstep(flies * 0.6, float(int(it["ends"]) - int(it["begins"])) + 4.0, float(age))

## How many pieces of a leg come in this very tick, and which of its pieces the first of them is: for the ear. [leg, who, nth, of, count]
static func arrivals(rules: RefCounted) -> Array:
	var out: Array = []
	for it: Dictionary in on(rules):
		var age: int = rules.tick - int(it["begins"])
		var now := come(it["leg"], it["of"], age)
		var was := come(it["leg"], it["of"], age - 1)
		if now > was:
			out.append([it["leg"], it["who"], was, int(it["of"]), int(it["count"])])
	return out
