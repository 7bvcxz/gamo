extends RefCounted
## What a keyed sprite must be (#188, #193): nothing see-through inside it that is not in the drawing, no paper left on its edge, a margin
## round it for filtering. Used by tests/unit/test_art.gd on the shipped atlas; the hole in the first popcorn machine (0.1.4 to 0.1.13)
## passed every check of that time because nobody asked for holes.

const MARGIN := 2


## Sees through the BODY: transparent pixels from which the sprite is met in all four directions within `near` pixels. A gap between the
## tines of a fork is wider than that or open to one side; the speckle a paper key leaves is not.
static func holes(im: Image, near: int = 5) -> int:
	var n: int = 0
	var w: int = im.get_width()
	var h: int = im.get_height()
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			if im.get_pixel(x, y).a > 0.1:
				continue
			var met: int = 0
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				for s in range(1, near + 1):
					var p := Vector2i(x, y) + d * s
					if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h:
						break
					if im.get_pixelv(p).a > 0.5:
						met += 1
						break
			if met == 4:
				n += 1
	return n


## The share of the outline that is almost white: what is left of the paper round a keyed sprite.
static func pale_edge(im: Image) -> float:
	var edge: int = 0
	var pale: int = 0
	for y in range(1, im.get_height() - 1):
		for x in range(1, im.get_width() - 1):
			var c: Color = im.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var out: bool = false
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if im.get_pixel(x + d.x, y + d.y).a < 0.1:
					out = true
			if out:
				edge += 1
				if minf(c.r, minf(c.g, c.b)) > 0.72:
					pale += 1
	return float(pale) / float(maxi(edge, 1))


## The narrowest transparent border.
static func margin(im: Image) -> int:
	var u: Rect2i = im.get_used_rect()
	return mini(mini(u.position.x, u.position.y), mini(im.get_width() - u.end.x, im.get_height() - u.end.y))
