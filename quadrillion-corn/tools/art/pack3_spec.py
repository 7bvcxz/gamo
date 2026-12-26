#!/usr/bin/env python3
"""Writes tools/art/pack3_spec.json: which cells of the two Drive packs the game draws, and what was measured by eye on each.

All coordinates are pixels of the SOURCE SHEET, so they can be checked by opening the sheet. The builder (pack3.gd) turns them into
coordinates of the packed cell. Kept as Python because the list needs comments and JSON has none; run it, then pack3.gd.
  cell   id in the GridPack v03 manifest      rect   x, y, w, h (a v02 sheet, or a part of a v03 cell)
  cut    polygons removed (something painted in that the game must not claim)
  keep   polygons outside which everything is removed
  paint  [colour, polygon]: filled in, where a cut left something missing
  size   the resize of the source texels; the game draws a packed texel at 0.5 game px
  at     the anchor: feet, base, or the grip of a held tool
  to     where the tool points (its head or muzzle): the art's own direction, measured and not assumed
"""
import json, os
V3 = "gridpack_v03/"
V2 = "new_pack_v02/"
S = []
def add(name, src, size, at, **k): S.append(dict(name=name, src=src, size=size, at=at, **k))

# --- tools in the hand and in the world (#193, sheets 03 and 04)
H = "v03/03_handheld_tools"
add("tool/pitchfork", H, 0.42, [345, 182], cell="pitchfork", to=[428, 82])
add("tool/knife", H, 0.40, [855, 200], cell="knife", to=[958, 92])
add("tool/boomerang", H, 0.32, [152, 402], cell="boomerang", to=[152, 352],
    cut=[[[0, 340], [120, 340], [122, 349], [108, 362], [84, 380], [64, 396], [48, 412], [37, 432], [0, 432]]],
    why="the painted star trail is cut: it points one way while the boomerang spins")
add("tool/grenade", H, 0.40, [655, 436], cell="grenade_launcher", to=[572, 398])
add("tool/rake", H, 0.50, [622, 204], cell="rake", to=[626, 222], tail=[676, 52])
add("tool/vacuum", H, 0.42, [330, 462], cell="vacuum_cleaner", to=[322, 488], tail=[362, 384],
    keep=[[[345, 380], [349, 378], [371, 384], [368, 402], [363, 420], [360, 436], [359, 444], [373, 456], [373, 474], [356, 490], [290, 474], [290, 464],
           [302, 444], [321, 437], [328, 430], [331, 417], [339, 417], [346, 392]]],
    why="only the nozzle and its pipe: the canister is painted full of corn, which would be a false count")
L = "v03/04_large_tools"
add("tool/cannon", L, 0.50, [214, 466], cell="cannon", to=[150, 344],
    cut=[[[322, 400], [315, 406], [304, 414], [295, 412], [298, 418], [311, 426], [300, 432], [298, 480], [400, 480], [400, 383], [331, 385], [327, 393]]],
    why="the tray of cannonballs is cut: a painted stock of ammunition the game does not count")
add("tool/laser", L, 0.48, [790, 466], cell="laser_cannon", to=[668, 352])
add("fx/plane", L, 0.55, [245, 870], cell="airstrike", to=[200, 895],
    cut=[[[260, 911], [277, 914], [310, 922], [310, 990], [245, 990], [246, 935], [250, 933], [259, 927], [261, 920]]],
    why="the painted exhaust is cut: it trails downwards while the plane flies level")
add("fx/bomb", L, 0.44, [757, 966], cell="giant_bomb", to=[852, 748],
    cut=[[[645, 910], [669, 910], [675, 923], [683, 940], [698, 952], [722, 963], [755, 972], [778, 972], [805, 967], [825, 958], [842, 943], [853, 928],
          [863, 910], [890, 910], [890, 985], [645, 985]]],
    why="the leaves lying round its foot are cut: the bomb is carried and falls from the sky")

# --- fence, gate, key (#188, #193). No pack has them at the game's angle, so a FLAT piece is taken and sheared to the drawn edge at run time
F = "v03/09_fence_and_small_props"
add("fence/post", F, 0.80, [127, 479], cell="fence_post")
add("fence/rail", F, 0.80, [76, 217], rect=[76, 172, 106, 46], opaque_edges=True, why="between the posts of fence_short, sheared to the two slopes of the boundary")
B = "v03/08_buildings"
add("gate/door", B, 1.0, [724, 972], rect=[724, 883, 88, 89], opaque_edges=True, why="only the door of gate_locked: its roof cannot be sheared")
add("gate/leaf", B, 1.0, [208, 1482], to=[231, 1468], rect=[207, 1405, 27, 80], why="one open leaf of gate_open")
add("item/key", F, 0.72, [641, 456], cell="key", to=[620, 482])

# --- the farmer seen from behind (#188, #193): group 3 of v03, the only candidates that are the same farmer (hat, basket, boots). The
# pack stores them enlarged x1.72 from 120 px, so they are taken back to that size (nothing is lost) and drawn larger ("mag"). The basket's
# corn is found by its colour in every frame and pinned, as the chest pocket is in the front view: the body does not swim over the feet.
G = "v03/01_character_group_3"
for nm, cell, col, row in [("back_idle_0", "pose_group3_row1_1", 0, 0), ("back_idle_1", "pose_group3_row1_3", 2, 0), ("back_walk_0", "pose_group3_row2_1", 0, 1),
                           ("back_walk_1", "pose_group3_row2_2", 1, 1), ("back_walk_2", "pose_group3_row2_3", 2, 1), ("back_walk_3", "pose_group3_row3_4", 3, 2)]:
    add("char/" + nm, G, 0.6, [col * 256 + 119, row * 256 + 231], cell=cell, pin="corn", mag=round(1 / 0.6, 4))

# --- crops and products (#188, #193)
C = "v03/06_corn_items"
add("corn/golden", C, 0.80, [192, 106], cell="golden_ear_revealed", why="drawn only after the cut: nothing marks a golden plant before it (#189, #192)")
add("corn/pile_small", C, 0.62, [448, 236], cell="small_pile")
add("corn/pile_large", C, 0.62, [64, 364], cell="large_pile")
P = "v03/15_factory_products"
add("item/popcorn", P, 0.62, [446, 102], cell="plain_tub")
add("item/seasoned", P, 0.62, [318, 230], cell="spicy_tub")

# --- the depot, the machines and the robots, all from v02 sheet A so one site has one hand (#188)
A = "v02/A"
add("depot/crate_empty", A, 0.72, [560, 929], rect=[529, 866, 61, 66])
add("depot/crate_part", A, 0.72, [619, 929], rect=[590, 866, 59, 66])
add("depot/crate_full", A, 0.72, [678, 929], rect=[649, 866, 60, 66])
add("depot/pallet", "v03/13_logistics", 0.62, [128, 486], cell="pallet_single")
add("machine/popcorn", A, 1.25, [1098, 685], rect=[1044, 540, 110, 150])
add("machine/popcorn_on", A, 1.25, [1221, 685], rect=[1167, 560, 110, 130],
    paint=[[[165, 155, 148], [[1203.5, 570.5], [1223.8, 564], [1242.5, 570.5], [1240, 572], [1223.8, 567], [1206, 572]]],
           [[72, 62, 57], [[1206, 571.5], [1223.8, 566.5], [1240, 571.5], [1222.5, 576.5]]]],
    why="the painted steam is cut (the engine draws steam only while it pops) and the rim it hid is painted in")
add("machine/seasoner", A, 1.25, [1342, 680], rect=[1286, 556, 111, 128])
add("machine/seasoner_on", A, 1.25, [1465, 680], rect=[1407, 549, 116, 135])
for role, e, f in [("harvester", [530, 542, 138, 124], [530, 675, 140, 125]), ("collector", [684, 542, 145, 124], [684, 674, 148, 124]), ("hauler", [848, 543, 150, 128], [849, 677, 151, 127])]:
    for nm, r in [(role, e), (role + "_load", f)]:
        add("robot/" + nm, A, 0.8, [r[0] + r[2] // 2, r[1] + r[3] - 6], rect=r)

# --- scenery without a footprint (#188): stands outside the fence, or is low enough to walk over
for nm, cell, size, at in [("rock_a", "rock_large", 0.8, [896, 484]), ("rock_b", "rock_medium", 0.8, [128, 740]), ("bush_green", "bush_green", 0.8, [896, 740]),
                           ("bush_yellow", "bush_yellow", 0.8, [128, 996]), ("bush_orange", "bush_orange", 0.8, [382, 996]), ("bush_berries", "bush_berries", 0.8, [641, 996]),
                           ("flowers_white", "flowers_white", 0.7, [895, 997]), ("flowers_yellow", "flowers_yellow", 0.7, [127, 1254]), ("flowers_pink", "flowers_pink", 0.7, [383, 1254]),
                           ("sunflowers", "sunflowers", 0.8, [638, 1252]), ("pebbles", "pebbles", 0.7, [640, 741])]:
    add("deco/" + nm, F, size, at, cell=cell)
add("deco/tree_red", "v03/10_trees", 0.9, [386, 226], cell="tree_2")
add("deco/tree_yellow", "v03/10_trees", 0.9, [384, 484], cell="tree_6")

SRC = {"v02/A": V2 + "QC_AssetPack_v02_A.png"}
for s in S:
    if s["src"].startswith("v03/"): SRC.setdefault(s["src"], V3 + s["src"][4:] + ".png")

# --- what was looked at and not taken, by source id. "all" = every cell of the sheet
NO = [
    ("v03/01_character_group_1, _4", "all", "front views: the game has them in the supplied sheet, at a higher resolution"),
    ("v03/01_character_group_2", "all", "group 3 seen in a mirror; the game mirrors"),
    ("v03/01_character_group_3", "the other six poses", "a walk of four frames, as the front view has"),
    ("v03/02_tool_icons", "hand", "the hand has no card (the other ten are in assets/art/gridpack since 0.1.9)"),
    ("v03/03_handheld_tools", "hand", "a glove without an arm; the farmer's own hand is bare"),
    ("v03/05_crop_states_soil_reference", "all", "soil is painted into every crop state"),
    ("v03/06_corn_items", "normal_ear_upright, ear_ground_a..e", "the ear in the field is the supplied one (corn/drop); a second style of the same thing beside it reads as a different item"),
    ("v03/07_crop_containers", "all", "always full: the game shows counts"),
    ("v03/08_buildings", "house, greenhouse", "the farm has its supplied house; a greenhouse stands for nothing in the game"),
    ("v03/08_buildings", "sell_bin", "always full, and a blank sign; the sell crate is the supplied one"),
    ("v03/08_buildings", "gate_locked, gate_open", "roof, pillars and lanterns face the viewer and the game's edges slope 0.42 and 0.60; only door and leaf are used"),
    ("v03/09_fence_and_small_props", "fence_long, fence_corner_a, fence_corner_b", "flat, or at 30 degrees: neither slope is the game's"),
    ("v03/09_fence_and_small_props", "lamp, rock_small", "a lamp glows by day; the small rock is unreadable at game size"),
    ("v03/10_trees", "tree_1, tree_3, tree_4, tree_5, tree_7", "two are enough; each costs 20 to 40 KB of a 4 MB budget"),
    ("v03/11_projected_tiles_REFERENCE", "all", "projected for another angle; the pack itself says reference only"),
    ("v03/12_robots", "all", "the work poses have corn and soil painted in, and every robot a painted shadow under the engine's own; v02 has empty and loaded pairs without either"),
    ("v03/13_logistics", "basket_empty, basket_full", "the farmer's basket is part of the supplied farmer"),
    ("v03/13_logistics", "crate_empty, crate_full", "no half-full crate; v02 has all three"),
    ("v03/13_logistics", "pallet_stack, handcart", "stand for nothing in the game"),
    ("v03/14_factory_buildings", "all", "one picture each, with steam and popcorn painted in: idle and working cannot be told apart. v02 has a pair for both machines"),
    ("v03/15_factory_products", "raw_bowl, plain_bowl, plain_tub_small, butter_tub, cheese_tub, herb_tub", "the game has two products; one tub each"),
    ("v03/15_factory_products", "coins", "money is a number in this game"),
    ("v03/16_factory_props", "all", "stand for nothing in the game"),
    ("v03/17_fx_candidates", "all", "one frame each; the engine's rings follow the real radius of a hit, a picture cannot"),
    ("v02/A..F", "the farmer", "113 px tall, so enlarged x2.2 on a phone, and another farmer: no basket, thinner outline (evidence/step20-25/farmer-directions.png)"),
    ("v02/A", "gate, key, fence, rock, bushes, trees, flowers", "the same things are in v03 at a higher resolution"),
    ("v02/A, v02/C", "the four ground blocks", "blocks seen from the side; the ground is drawn from the top"),
    ("v02/B, v02/D, v02/E", "the flat ground tiles", "frayed edges on paper: opposite edges differ by 46 to 135 of 255 where neighbours differ by 2 to 11, so they do not tile; 84 px for four units is also a third of the present tile"),
    ("v02/A", "sickle, cutter, combine", "tools the owner replaced (#191)"),
    ("v02/A", "corn plants, golden plant", "the supplied corn stays; a sparkling plant would mark a golden one before the cut"),
    ("v02/A", "pallet, shed, container, conveyors, trays, stall, packer, box", "stand for nothing in the game"),
    ("v02/B..F", "the rest", "other renderings of sheet A's groups; robots, crates and machines are taken from one sheet so that one site has one hand"),
]
out = {"_doc": "Written by tools/art/pack3_spec.py; do not edit.", "sources": SRC, "sprites": S, "rejected": [dict(source=a, ids=b, reason=c) for a, b, c in NO]}
json.dump(out, open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "pack3_spec.json"), "w"), indent=1, ensure_ascii=False)
print(len(S), "sprites,", len(NO), "rejections")
