extends RefCounted
## What works by itself, in words that belong to no one machine (#283): how fast it goes, whether its tool runs, how much it carries, and what it has just
## done. The picture (robot_view.gd) and the ear (sound.gd, data/voices.json) both follow these words and not the rules' own, so a second robot (#284) and
## a theme with other sounds or another body need no second telling. It is read off the rules once a tick and gives nothing back to them: whether anybody
## looks or listens is nothing to the robot. What is eased here is eased for the eye and the ear only.

const TOPPLES := 31                        # ticks from a plant that is cut to its corn in the crate: when world_view.gd shows it there (FALL_TICKS, less its last three)
const TIPS := 16                           # ticks in which its crate goes up, and down again
const BEFORE := 22                         # ticks before it pours that it begins to
const SWIFT := 5.6                         # metres a second at which it is as fast as it will ever be

var kind := "harvester"                    # whose voices these are, in data/voices.json: "harvester" or "porter" (#284)
var here := false                          # there is one: bought
var at := Vector3.ZERO                     # where it is heard: the middle of its body
var doing := "asleep"                      # asleep, idle, goes, cuts, carries, waits, home, rests; and of the porter: takes, sells, blocked
var goes := 0.0                            # how fast it drives, 0 to 1 of the fastest there is
var works := 0.0                           # how fast its tool runs, 0 to 1
var leans := 0.0                           # -1 it brakes, 1 it sets off
var steers := 0.0                          # -1 to the right, 1 to the left
var laden := 0.0                           # how full its crate is, 0 to 1
var tips := 0.0                            # how far its crate is up to be emptied, or its bucket to be filled, 0 to 1
var rolled := 0.0                          # the way its wheels have gone, in metres
var turned := 0.0                          # and its tool, in radians
var said: Array[String] = []               # what it has just done: wakes, rests, cuts, loads, tips, pours, full, waits, home; takes, sells, blocked
var since: Dictionary = {}                 # each of these -> the tick it was last done in
var _tick := -1
var _news := 0
var _yaw := 0.0
var _up_until := 0
var _lands: Array[int] = []                # ticks in which a corn it cut comes down in the crate

## Everything as it is now, and nothing as if it had just been done: a farm was read, or begun, or many ticks have gone by unseen.
func resync(rules: RefCounted) -> void:
	_tick = -1
	said = []
	since = {}
	_lands = []
	goes = 0.0
	works = 0.0
	leans = 0.0
	steers = 0.0
	tips = 0.0
	_up_until = 0
	take(rules)

func ago(what: String) -> int:
	return _tick - int(since.get(what, -100000))

func take(rules: RefCounted) -> void:
	if rules.tick == _tick:
		return
	var follows: bool = _tick >= 0 and rules.tick == _tick + 1
	_tick = rules.tick
	said = []
	var its := "robot" if kind == "harvester" else "porter"
	var b: RefCounted = rules.bot if kind == "harvester" else rules.porter_bot
	var was := doing
	var had := here
	here = b != null
	if not here:
		doing = "asleep"
		_news = rules.news_count
		return
	at = Vector3(b.at.x, rules.ground(b.at) + 0.45, b.at.y)
	doing = b.doing(rules)
	laden = clampf(float(b.cargo) / rules.value(its + ".carry"), 0.0, 1.0)
	var round_it := absf(angle_difference(_yaw, b.yaw)) / deg_to_rad(rules.value(its + ".turn_dps") / 60.0) if follows else 0.0      # its motor turns it on the spot, too
	var pace := maxf(clampf(b.moved * 60.0 / SWIFT, 0.0, 1.0), 0.22 * minf(1.0, round_it))
	var runs: bool = doing == "cuts" and b.aim >= 0      # (only the harvester cuts)
	if not follows:
		goes = pace
		works = 1.0 if runs else 0.0
		_yaw = b.yaw
		_news = rules.news_count
		return
	leans = lerpf(leans, clampf((pace - goes) * 3.0, -1.0, 1.0), 0.22)
	goes = move_toward(goes, pace, 0.045)
	works = move_toward(works, 1.0 if runs else 0.0, 0.07 if runs else 0.028)      # it is quickly there and runs out slowly
	steers = lerpf(steers, clampf(angle_difference(_yaw, b.yaw) / deg_to_rad(rules.value(its + ".turn_dps") / 60.0), -1.0, 1.0), 0.25)
	_yaw = b.yaw
	rolled = fposmod(rolled + b.moved, 1000.0)
	turned = fposmod(turned + 0.42 * works, TAU)
	for n: Dictionary in rules.news.slice(-mini(rules.news_count - _news, rules.news.size())) if rules.news_count > _news else []:
		if kind == "harvester" and String(n["kind"]) == "mown":
			_say("cuts")
			_lands.append(_tick + TOPPLES)
		elif kind == "porter":
			if String(n.get("who", "")) == "porter":
				_say("takes" if String(n["kind"]) == "collected" else "sells")
		elif String(n["kind"]) == "loaded" and String(n.get("who", "")) == "robot":
			_say("pours")
			_up_until = _tick + (12 if tips > 0.3 else 30)          # it had to wait before the machine, and pours the moment there is room
	_news = rules.news_count
	while not _lands.is_empty() and _lands[0] <= _tick:
		_lands.pop_front()
		_say("loads")
	if kind == "porter":                                # its neck is up as long as it takes or sells
		_up_until = _tick + 2 if b.there and b.goal != "home" and doing in ["takes", "sells"] else 0
	elif b.state == "road" and b.along <= 0.0 and b.cargo > 0 and not b.waits and b.ready > _tick and b.ready - _tick <= BEFORE:
		_up_until = _tick + 2
	if _tick < _up_until and tips == 0.0:
		_say("tips")
	tips = move_toward(tips, 1.0 if _tick < _up_until else 0.0, 1.0 / TIPS)
	if not had:
		_say("wakes")
	elif doing != was:
		if doing == "rests":
			_say("rests")
		elif was == "rests":
			_say("wakes")
		elif doing in ["waits", "blocked"]:
			_say(doing)
		elif doing == "idle":
			_say("home")
		elif was == "idle":
			_say("wakes")
		elif doing == "carries" and b.cargo >= rules.value(its + ".carry"):
			_say("full")

func _say(what: String) -> void:
	said.append(what)
	since[what] = _tick
