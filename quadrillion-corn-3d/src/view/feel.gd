extends RefCounted
## What each thing that happens is for the ear, the hand and the eye: data/feel.json (#288). One place says that a blow is heard so loud, that a phone
## answers it for so many thousandths of a second and that the eye dips at a landing, and one says what is the most of anything at once. What happens, and
## when, is the rules' own and is asked of nobody here. A theme (#289) may give an event other sounds by its name.

const Look := preload("res://src/theme/look.gd")
static var _table: Dictionary = {}

static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string("res://data/feel.json"))
	return Look.worn().feel(_table)

## {sounds, loud, high, varies, buzz_ms, from} of an event, what is not said left out. Nothing for one that is neither heard nor felt.
static func event(kind: String) -> Dictionary:
	return table()["events"].get(kind, {})

## The most of something at once.
static func budget(id: String) -> int:
	return int(table()["budgets"][id])

## How much something moves the picture; `calm` for whom a moving picture makes ill.
static func eye(id: String, calm: bool) -> float:
	return float(table()["eye"][id]) * (float(table()["calm"].get(id, 1.0)) if calm else 1.0)
