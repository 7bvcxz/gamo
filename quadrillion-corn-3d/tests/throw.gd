extends RefCounted
## How somebody throws a rocket who has thrown a few (#272): for the tests' own players. The game itself aims at nothing and shows no line.

## Where a rocket would be stopped that is fired now: {at, by, ticks}, or {} where it leaves the world. By the rules' own flight and the rules' own collision.
static func lands(r: RefCounted) -> Dictionary:
	var look := Basis.from_euler(Vector3(r.pitch, r.yaw, 0.0))
	var from: Vector3 = r.eye() + look * Vector3(0.16, -0.12, -0.8)
	var way := look * Vector3(0.0, 0.0, -float(r.data["rocket"]["speed_mps"]) * r.value("rocket.speed_pct") / 100.0)
	var f := {"from": [from.x, from.y, from.z], "way": [way.x, way.y, way.z], "drop": float(r.data["rocket"]["drop_mps2"]), "fired": 0}
	var met: Dictionary = r._stopped(r.eye(), from)
	var n := 0
	while met.is_empty() and n < int(r.data["rocket"]["life_ticks"]):
		n += 1
		met = r._stopped(r.rocket_at(f, n - 1), r.rocket_at(f, n))
	if not met.is_empty():
		met["ticks"] = n
	return met

## The flatter of the two pitches at which one comes down so many metres away and so much higher (or lower) than the ground here; the flattest there is
## where that is too far. The nose is 0.8 m before the eye, along the look.
static func pitch_for(r: RefCounted, metres: float, higher := 0.0) -> float:
	var v: float = float(r.data["rocket"]["speed_mps"]) * r.value("rocket.speed_pct") / 100.0
	var g := float(r.data["rocket"]["drop_mps2"])
	var tall := float(r.data["player"]["eye_m"]) - 0.12
	var pitch := -0.1
	for i in 6:                                        # the nose moves with the pitch: a few rounds and it stands
		var x := maxf(0.05, metres - 0.8 * cos(pitch))
		var y := higher - tall - 0.8 * sin(pitch)
		var under := v * v * v * v - g * (g * x * x + 2.0 * y * v * v)
		pitch = atan((v * v - sqrt(maxf(0.0, under))) / (g * x))
	return clampf(pitch, -1.45, PI * 0.25)

## How a player with the rocket goes on: {yaw, pitch: where to look, walk: whether to go nearer, near: whether one that is thrown now comes down well}.
## The nearest plant is at the near edge of what falls, so that no part of the patch is spent on ground that is bare already.
static func next(r: RefCounted, id: int) -> Dictionary:
	var to: Vector2 = r.field.centre(id) - r.place()
	var half: float = (r.rows("rocket").size() / 2) * r.field.cell
	var far := to.length() + half * 0.9
	var level := 9.0                                   # about as far as one flies that is thrown level: so far a player sees what they do
	var yaw := atan2(-to.x, -to.y)
	var at: Vector2 = r.place() + Vector2(-sin(yaw), -cos(yaw)) * minf(far, level + half)
	return {"yaw": yaw, "pitch": pitch_for(r, minf(far, level + half), r.ground(at) - r.pos.y), "walk": far > level + half}
