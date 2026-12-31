extends RefCounted
## What the rules told last of each kind of news, for all that draws or sounds. The rules keep the last few hundred; twenty questions like "how long ago
## was the bag full" walked through all of them in every tick, and that was a third of a tick's work (#275). Here each piece of news is read once.
## A game begun anew, or read from a save, has another list: then all is read again.
static var _news: Array = []
static var _seen := 0
static var _last := {}                         # kind -> the last news of it

static func _read(rules: RefCounted) -> void:
	if not is_same(rules.news, _news) or rules.news_count < _seen:
		_news = rules.news
		_seen = 0
		_last = {}
	if _seen != rules.news_count:
		for n: Dictionary in fresh(rules, _seen):
			_last[String(n["kind"])] = n
		_seen = rules.news_count

## The news after the one numbered `seen`, the oldest first.
static func fresh(rules: RefCounted, seen: int) -> Array:
	var more: int = mini(rules.news_count - seen, rules.news.size())
	return rules.news.slice(-more) if more > 0 else []

## The last news of a kind, or nothing.
static func last(rules: RefCounted, kind: String) -> Dictionary:
	_read(rules)
	return _last.get(kind, {})

## Ticks since the last news of a kind; many when there was none.
static func since(rules: RefCounted, kind: String) -> int:
	_read(rules)
	return rules.tick - int(_last[kind]["tick"]) if _last.has(kind) else 100000
