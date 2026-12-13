## Step 20 (#188): build the runtime atlas `assets/art/pack2.png` + `pack2.json` from the keyed v02 cells (tools/art/pack_cells.gd).
## Only cells that were inspected and accepted are listed in SPRITES (source sheet, cell number, display scale). Everything else in the packs
## stays a tracked gap (docs: design/ART_PIPELINE.md "Step 20"). Draw scale is the project's (0.5 game px per texel); `scale` below is the
## resize applied to the source cell so the sprite's on-screen size is right (<=1 downscales, >1 is a mild upscale and is recorded).
##   godot --headless --path . --script res://tools/art/pack2.gd
extends SceneTree

const SRC := "res://art_src/new_pack_v02/"
const OUT := "res://assets/art/"
const SHEET := "A"
const SHEET_SHA := "d148fbb3fad3e7ddeb03aadfd08963327191f477038b656aea22fd617d25a963"
# name, cell, resize scale
const SPRITES := [
	["robot/harvester", 51, 0.8], ["robot/harvester_load", 62, 0.8],
	["robot/collector", 52, 0.8], ["robot/collector_load", 63, 0.8],
	["robot/hauler", 53, 0.8], ["robot/hauler_load", 64, 0.8],
	["machine/popcorn", 54, 1.25], ["machine/popcorn_on", 55, 1.25],
	["machine/seasoner", 56, 1.25], ["machine/seasoner_on", 57, 1.25],
]
const PAD := 3
const ATLAS_W := 1024


func _initialize() -> void:
	var dir: String = ProjectSettings.globalize_path(SRC + "cells/" + SHEET)
	var imgs: Array = []
	for s: Array in SPRITES:
		var im := Image.load_from_file("%s/%02d.png" % [dir, int(s[1])])
		if im == null:
			push_error("missing cell %d" % int(s[1]))
			quit(1)
			return
		var k: float = float(s[2])
		im.resize(maxi(1, int(round(im.get_width() * k))), maxi(1, int(round(im.get_height() * k))), Image.INTERPOLATE_LANCZOS)
		_bleed(im)
		imgs.append(im)
	# shelf pack
	var x: int = PAD
	var y: int = PAD
	var shelf_h: int = 0
	var rects: Array = []
	for im: Image in imgs:
		if x + im.get_width() + PAD > ATLAS_W:
			x = PAD
			y += shelf_h + PAD
			shelf_h = 0
		rects.append(Rect2i(x, y, im.get_width(), im.get_height()))
		x += im.get_width() + PAD
		shelf_h = maxi(shelf_h, im.get_height())
	var H: int = 1
	while H < y + shelf_h + PAD:
		H *= 2
	var atlas := Image.create(ATLAS_W, H, false, Image.FORMAT_RGBA8)
	var sprites: Dictionary = {}
	for i in imgs.size():
		var im: Image = imgs[i]
		var r: Rect2i = rects[i]
		atlas.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), r.position)
		var used: Rect2i = im.get_used_rect()
		var nm: String = SPRITES[i][0]
		# anchor: bottom centre of the opaque content (the feet / the base of the machine)
		sprites[nm] = {"atlas": "pack2", "rect": [r.position.x, r.position.y, r.size.x, r.size.y],
			"anchor": [r.size.x / 2, used.end.y - 3], "content": [r.position.x + used.position.x, r.position.y + used.position.y, used.size.x, used.size.y],
			"source": {"sheet": "QC_AssetPack_v02_%s.png" % SHEET, "sha256": SHEET_SHA, "cell": int(SPRITES[i][1]), "resize": float(SPRITES[i][2])}}
	atlas.save_png(ProjectSettings.globalize_path(OUT + "pack2.png"))
	var f := FileAccess.open(ProjectSettings.globalize_path(OUT + "pack2.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"atlas": {"file": "assets/art/pack2.png", "size": [ATLAS_W, H]}, "sprites": sprites}, "  "))
	f.close()
	print("pack2: %d sprites, atlas %dx%d" % [imgs.size(), ATLAS_W, H])
	quit(0)


## Transparent pixels next to the sprite get the neighbouring colour (alpha stays 0) so linear/mipmap filtering does not pull in dark fringes.
func _bleed(im: Image) -> void:
	var w: int = im.get_width()
	var h: int = im.get_height()
	for pass_i in 3:
		var src: Image = im.duplicate()
		for y in h:
			for x in w:
				if src.get_pixel(x, y).a > 0.0:
					continue
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + d.x
					var ny: int = y + d.y
					if nx >= 0 and ny >= 0 and nx < w and ny < h:
						var c: Color = src.get_pixel(nx, ny)
						if c.a > 0.0 and pass_i == 0 or (c.a == 0.0 and (c.r + c.g + c.b) > 0.0):
							im.set_pixel(x, y, Color(c.r, c.g, c.b, 0.0))
							break
