extends RefCounted
## Easing and the small animation curves the feedback uses. Pure functions of time:
## no tweens, no timers, no state -- the same `t` always gives the same pose, which
## is what lets a test pin an animation's shape and lets presentation follow the
## simulation without drifting from it.
##
## `t` is always 0..1 progress through the effect; every curve returns 0 at 0 and
## 1 at 1 unless it says otherwise.


static func clamp01(t: float) -> float:
	return clampf(t, 0.0, 1.0)


static func ease_out_cubic(t: float) -> float:
	var u: float = 1.0 - clamp01(t)
	return 1.0 - u * u * u


static func ease_in_cubic(t: float) -> float:
	var u: float = clamp01(t)
	return u * u * u


static func ease_in_out(t: float) -> float:
	var u: float = clamp01(t)
	return u * u * (3.0 - 2.0 * u)


## Overshoots past 1 and settles: a pop-in.
static func ease_out_back(t: float) -> float:
	var u: float = clamp01(t) - 1.0
	var c: float = 1.70158
	return 1.0 + (c + 1.0) * u * u * u + c * u * u


## A dropped ball's height above the ground: released at the top (1.0), falls,
## then bounces `bounces` times, each `decay` as high as the last, and rests (0.0).
## Returns the HEIGHT, not progress.
static func bounce_height(t: float, bounces: int = 3, decay: float = 0.45) -> float:
	var u: float = clamp01(t)
	if u >= 1.0:
		return 0.0
	# arc 0 is the fall; the rest are bounces. Durations follow the square root of
	# the height, as under gravity, so small bounces are quick.
	var arcs: Array = []
	var total: float = 0.0
	var h: float = 1.0
	arcs.append([1.0, 1.0])
	total += 1.0
	h = decay
	for i in bounces:
		var dur: float = 2.0 * sqrt(h)
		arcs.append([dur, h])
		total += dur
		h *= decay
	var at: float = u * total
	for i in arcs.size():
		var dur2: float = float(arcs[i][0])
		if at <= dur2:
			var f: float = at / dur2
			if i == 0:
				return 1.0 - f * f
			return float(arcs[i][1]) * (1.0 - (2.0 * f - 1.0) * (2.0 * f - 1.0))
		at -= dur2
	return 0.0


## A decaying sway: a plant hit and ringing back to rest. `swings` full cycles.
## Returns -1..1 (the angle factor); 0 at t=0 and t=1.
static func wobble(t: float, swings: float = 2.5) -> float:
	var u: float = clamp01(t)
	return sin(u * swings * TAU) * pow(1.0 - u, 1.6)


## Position along a quadratic arc from a to b with the control point lifted by
## `lift` px (up is negative y); the path itself peaks about half of `lift` above
## the straight line. An item flying to the basket.
static func arc(a: Vector2, b: Vector2, lift: float, t: float) -> Vector2:
	var u: float = clamp01(t)
	var c: Vector2 = (a + b) * 0.5 + Vector2(0.0, -lift)
	return (a * (1.0 - u) * (1.0 - u)) + (c * 2.0 * (1.0 - u) * u) + (b * u * u)


## Fade envelope: in over `fade_in`, hold, out over `fade_out` (fractions of 1).
static func envelope(t: float, fade_in: float, fade_out: float) -> float:
	var u: float = clamp01(t)
	var a: float = 1.0 if fade_in <= 0.0 else clampf(u / fade_in, 0.0, 1.0)
	var b: float = 1.0 if fade_out <= 0.0 else clampf((1.0 - u) / fade_out, 0.0, 1.0)
	return minf(a, b)
