extends RefCounted
## Where every plant of an area is -- computed, never stored.
##
## An area holds exactly `count` plants in a `size` grid of cells. Plant id i
## (0 <= i < count) sits in cell (i * A + B) mod M, M = size.x * size.y, with A
## coprime to M: a bijection, so plants never share a cell and the choice of which
## cells are empty is spread evenly. Because it is a bijection with a closed-form
## inverse, a chunk asks "which plant, if any, is in each of my cells" in O(cells)
## -- no array of `count` anything exists, which is what lets an area hold 10^9.
##
## Everything is integer math; the multiply is done mod M by doubling so it can
## not overflow int64 for any M up to 2^61.

const Defs = preload("res://scripts/Defs.gd")


## a * b mod m for 0 <= a, b < m < 2^62, with no intermediate above 2m.
static func mulmod(a: int, b: int, m: int) -> int:
	var r: int = 0
	var x: int = a % m
	var y: int = b
	while y > 0:
		if y & 1:
			r += x
			if r >= m:
				r -= m
		x += x
		if x >= m:
			x -= m
		y >>= 1
	return r


static func gcd(a: int, b: int) -> int:
	while b != 0:
		var t: int = a % b
		a = b
		b = t
	return a


## Modular inverse of a mod m (a, m coprime), by the extended Euclid algorithm.
static func inverse(a: int, m: int) -> int:
	var t: int = 0
	var new_t: int = 1
	var r: int = m
	var new_r: int = a % m
	while new_r != 0:
		var q: int = r / new_r
		var tmp: int = t - q * new_t
		t = new_t
		new_t = tmp
		tmp = r - q * new_r
		r = new_r
		new_r = tmp
	if t < 0:
		t += m
	return t


## The multiplier for an area: near the golden ratio of M so neighbouring ids land
## far apart, nudged until it is coprime to M. Stable: same M, same answer.
static func multiplier(m: int) -> int:
	var a: int = int(float(m) * 0.6180339887) | 1
	while gcd(a, m) != 1:
		a += 2
	return a


static func stable_hash(a: int, b: int) -> int:
	var h: int = (a * 0x9E3779B1 + b * 0x85EBCA6B + 0x27D4EB2F) & 0x7FFFFFFF
	h = ((h >> 15) ^ h) * 0x2C1B3C6D & 0x7FFFFFFF
	h = ((h >> 12) ^ h) * 0x297A2D39 & 0x7FFFFFFF
	return (h >> 15) ^ h


## Everything a chunk needs about one area, built once.
static func area_info(area: Dictionary) -> Dictionary:
	var m: int = int(area["size"].x) * int(area["size"].y)
	var a: int = multiplier(m)
	return {"m": m, "a": a, "ainv": inverse(a, m), "b": stable_hash(int(area["seed"]), 1) % m, "count": int(area["count"]),
		"w": int(area["size"].x), "h": int(area["size"].y), "origin": area["origin"], "seed": int(area["seed"]), "id": int(area["id"])}


## The cell (x, y) of plant `i`, local to the area.
static func cell_of_plant(info: Dictionary, i: int) -> Vector2i:
	var c: int = (mulmod(i, info["a"], info["m"]) + int(info["b"])) % int(info["m"])
	return Vector2i(c % int(info["w"]), c / int(info["w"]))


## The plant id in local cell (x, y), or -1.
static func plant_in_cell(info: Dictionary, x: int, y: int) -> int:
	var m: int = info["m"]
	var c: int = y * int(info["w"]) + x
	var i: int = mulmod(((c - int(info["b"])) % m + m) % m, info["ainv"], m)
	return i if i < int(info["count"]) else -1


## World position of plant `i`: its cell's middle plus a jitter that depends only
## on (seed, i). Stable under chunking, reloading, and the order things are asked.
static func plant_pos(info: Dictionary, i: int) -> Vector2:
	var cell: Vector2i = cell_of_plant(info, i)
	var hx: int = stable_hash(int(info["seed"]), i * 2)
	var hy: int = stable_hash(int(info["seed"]), i * 2 + 1)
	var jx: float = (float(hx % 2001) / 1000.0 - 1.0) * Defs.JITTER
	var jy: float = (float(hy % 2001) / 1000.0 - 1.0) * Defs.JITTER
	return Vector2(float(info["origin"].x + cell.x) + 0.5 + jx, float(info["origin"].y + cell.y) + 0.5 + jy)


## Is plant `i` this area's golden plant of its block? One per block of GOLDEN.period ids, at a stable hashed place in the block.
static func is_golden(info: Dictionary, i: int) -> bool:
	return golden_ids(info).has(i)


## The area's golden source plants (Step 21): slot k lies in the k-th equal part of the plant ids, at a stable hashed place; nothing
## is rerolled and no plant looks different. Compact: at most 3 ids per area, no per-plant chance.
static func golden_ids(info: Dictionary) -> Array:
	var n: int = int(Defs.GOLDEN["slots"].get(int(info["id"]), 0))
	var out: Array = []
	var count: int = int(info["count"])
	for k in range(n):
		var lo: int = count * k / n
		var hi: int = count * (k + 1) / n
		out.append(lo + stable_hash(int(info["seed"]) ^ int(Defs.GOLDEN["salt"]), k) % maxi(hi - lo, 1))
	return out


## How many golden plants an area holds (its catalog slots).
static func golden_count(info: Dictionary) -> int:
	return int(Defs.GOLDEN["slots"].get(int(info["id"]), 0))


## Stable global id for a plant: survives saves, chunking and area order.
static func uid(area_id: int, i: int) -> int:
	return (area_id << 40) | i
