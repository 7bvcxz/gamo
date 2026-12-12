extends SceneTree
## The animation curves are pure functions of progress, so their shape is a test.
const Kit = preload("res://tests/kit.gd")
const AnimLib = preload("res://scripts/Anim.gd")
var Anim: RefCounted = AnimLib.new()

func _initialize() -> void:
	var k := Kit.new("test_anim")
	for fn in ["ease_out_cubic", "ease_in_cubic", "ease_in_out", "ease_out_back"]:
		k.near(Anim.call(fn, 0.0), 0.0, 0.0001, "%s starts at 0" % fn)
		k.near(Anim.call(fn, 1.0), 1.0, 0.0001, "%s ends at 1" % fn)
		k.near(Anim.call(fn, -3.0), Anim.call(fn, 0.0), 0.0001, "%s clamps below" % fn)
		k.near(Anim.call(fn, 9.0), Anim.call(fn, 1.0), 0.0001, "%s clamps above" % fn)
	for fn in ["ease_out_cubic", "ease_in_cubic", "ease_in_out"]:
		var prev: float = -1.0
		var mono: bool = true
		for i in 101:
			var v: float = Anim.call(fn, float(i) / 100.0)
			if v < prev - 0.00001:
				mono = false
			prev = v
		k.ok(mono, "%s never goes backwards" % fn)
	var peak: float = 0.0
	for i in 101:
		peak = maxf(peak, Anim.ease_out_back(float(i) / 100.0))
	k.ok(peak > 1.05 and peak < 1.2, "ease_out_back overshoots a little then settles (peak %.3f)" % peak)
	# the bounce: starts at the top, ends on the ground, never below it, lands `bounces`+1 times
	k.near(Anim.bounce_height(0.0), 1.0, 0.001, "bounce starts at full height")
	k.near(Anim.bounce_height(1.0), 0.0, 0.001, "bounce ends at rest")
	var low: float = 1.0
	var contacts: int = 0
	var was_air: bool = true
	var peaks: Array = []
	var cur_peak: float = 0.0
	for i in 2001:
		var h: float = Anim.bounce_height(float(i) / 2000.0)
		low = minf(low, h)
		cur_peak = maxf(cur_peak, h)
		var air: bool = h > 0.004
		if was_air and not air and i > 0:
			contacts += 1
			peaks.append(cur_peak)
			cur_peak = 0.0
		was_air = air
	k.ok(low >= -0.0001, "the ball never sinks below the ground")
	k.ok(contacts >= 3, "it touches the ground at least 3 times (%d)" % contacts)
	var decaying: bool = true
	for i in range(1, peaks.size()):
		if float(peaks[i]) > float(peaks[i - 1]) + 0.01:
			decaying = false
	k.ok(decaying, "each bounce is lower than the one before")
	# wobble
	k.near(Anim.wobble(0.0), 0.0, 0.0001, "a wobble starts at rest")
	k.near(Anim.wobble(1.0), 0.0, 0.0001, "and ends at rest")
	var sign_changes: int = 0
	var last: float = 0.0
	var amp_early: float = 0.0
	var amp_late: float = 0.0
	for i in 1001:
		var w: float = Anim.wobble(float(i) / 1000.0)
		if i < 400:
			amp_early = maxf(amp_early, absf(w))
		if i > 700:
			amp_late = maxf(amp_late, absf(w))
		if last != 0.0 and w != 0.0 and signf(w) != signf(last):
			sign_changes += 1
		if w != 0.0:
			last = w
	k.ok(sign_changes >= 4, "it sways both ways (%d zero crossings)" % sign_changes)
	k.ok(amp_late < amp_early * 0.4, "and dies away (%.3f -> %.3f)" % [amp_early, amp_late])
	# arc and envelope
	var a := Vector2(10, 50)
	var b := Vector2(90, 20)
	k.eq(Anim.arc(a, b, 30.0, 0.0), a, "an arc starts at its start")
	k.eq(Anim.arc(a, b, 30.0, 1.0), b, "and ends at its end")
	k.ok(Anim.arc(a, b, 80.0, 0.5).y < minf(a.y, b.y), "lifted: the middle is above both ends")
	k.near(Anim.envelope(0.0, 0.2, 0.2), 0.0, 0.0001, "an envelope starts at 0")
	k.near(Anim.envelope(0.5, 0.2, 0.2), 1.0, 0.0001, "holds at 1")
	k.near(Anim.envelope(1.0, 0.2, 0.2), 0.0, 0.0001, "ends at 0")
	quit(k.finish())
