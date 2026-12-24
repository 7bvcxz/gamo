extends Node2D

## Orchestrator: owns game state, input routing, camera and the run timer.
## Simulation lives in Sim, drawing lives in the layers, so this file stays thin.

## RESULT is the end of a day, not the end of the game: the world, the factory
## and the warm radius all carry into the next morning.
## SETTINGS is a state rather than an overlay flag so that opening it stops the
## clock: sizing the UI should never cost the player warmth.
enum State { TITLE, OPENING, PLAY, SETTINGS, NIGHTFALL, DAYBREAK, GAMEOVER }
## Phases inside NIGHTFALL and DAYBREAK. Both run on one timer rather than a
## handful of booleans, so there is one place to read what the sequence is doing.
enum Phase { GATHER, GLOW, DAWN, SPILL }

const SHAKE_DECAY := 7.0
const RESCUE_SECONDS := 1.6

@onready var sim: Sim = $Sim
@onready var ground_layer: GroundLayer = $Ground
@onready var cold_fog: ColdFog = $ColdFog
@onready var world_layer: WorldLayer = $World
@onready var machine_layer: MachineLayer = $Machines
## Cats are nodes rather than a pass inside the machine layer, so that a cat's
## shadow, body, drill and gauge move because their parent moved. Its z sits
## between the machines and what the machines say about themselves.
@onready var cats_layer: Node2D = $Cats
@onready var fx: FxLayer = $Fx
@onready var player: PlayerActor = $Player
## The panel's row identifiers live on the HUD script, which has no class_name --
## so it is preloaded here to be read as constants rather than through a node.
const HudScript := preload("res://scripts/HUD.gd")

@onready var camera: Camera2D = $Player/Camera2D
@onready var hud: Control = $UI/HUD
@onready var audio: Node = $Audio
@onready var music: Node = $Music
@onready var touch: TouchControls = $UI/TouchControls
@onready var atmosphere: ColorRect = $Grade/Atmosphere

var state: int = State.TITLE
## The opening plays once, for a run that is actually new. A player who closed
## the tab in the middle of day four does not need to be told again that Earth
## is gone, and the save is the only thing that knows which of the two they are.
var resumed := false
## Which panel is up and how long it has been. Two numbers, because everything
## else about the scene -- the fade, the shake, the line -- is a function of
## them, and a function can be asked what it will do.
var cutscene_panel: int = 0
var cutscene_time: float = 0.0
## The panel whose sound has been played. A panel's cue plays once, as it
## arrives -- asked every frame, answered only when the panel changes.
var cutscene_cued: int = -1
## Seconds into coming to in the snow, or -1 when she is up. See Defs.WAKE_*.
var wake_time: float = -1.0
## How much of the HUD is drawn, 0..1: none while she comes to, fading in after.
var hud_reveal: float = 1.0
## Seconds into the case unfolding into the fire, or -1. See Defs.DEPLOY_*.
var deploy_time: float = -1.0
## A short slide out of a footprint that has just appeared under her.
var slide_time: float = -1.0
var slide_from := Vector2.ZERO
var slide_to := Vector2.ZERO

## The opening's four missions, and where the run is in them.
##
## Four rather than the twenty-two steps they were written as: a mission is the
## name of a situation, not the name of a step. "Investigate the kit" is an
## instruction; "get a fire going" is a predicament, and the player works out the
## steps because the situation makes them obvious.
##
## While any of them is outstanding the day clock does not run. The opening is
## about understanding rather than about hurrying, and the pressure it does need
## is already coming from her own temperature.
## Two, and then the game.
##
## There were four. The last two were "탐험할 방법을 찾자" and "주변을 탐색하자",
## and they were the game telling the player what to do at exactly the point it
## should have stopped: by then she has a fire, a hut, a pickaxe and a world, and
## being handed the next errand is what turns that into a checklist.
##
## What replaces them is not another mission but a **standing number** -- the
## next base upgrade and what it costs. It says what the game is for and nothing
## about how to get there, and the ways to get there are the whole game.
enum Mission { BASE, SURVIVE, DONE }
var mission: int = Mission.DONE

var time_left: float = Defs.DAY_SECONDS
var selected_index: int = 0
var build_dir := Vector2i.RIGHT
var shake: float = 0.0
var collapse_timer: float = -1.0
var run_seed: int = 0
var day_number: int = 1
var day_start_stones: int = 0
## What had been collected when the day began, so the morning report can say what
## the day itself brought in. A dictionary rather than one number: the report
## lists every material that moved.
var day_start_collected: Dictionary = {}
## Counts down on the game over card, and reaching zero is what returns to the
## title. One timer rather than a flag and a clock somewhere else.
var gameover_timer: float = 0.0
var rescued_tonight: bool = false
## The banner, as a stack rather than a single slot.
##
## It was one string and one timer, so three things happening in the same frame
## -- which is exactly what seeing copper does, opening the belt, the splitter
## and the generator at once -- left the player looking at the third one. Now
## they queue: newest at the bottom, each with its own life, oldest fading first.
##
## Four seconds rather than 2.4 since the feed moved to the bottom-left corner.
## In the middle of the screen a banner has to be waited out, so it had to be
## short; in the corner it is read when the eye gets there, and 2.4 seconds is
## often gone before it does.
const MESSAGE_LIFE := 4.0
## A machine opening is the one message that changes what she can do next, and
## 2.4 seconds is long enough to notice and not long enough to read while
## something else is happening. The plate is solid until the last second, which
## is the fade, so five here is four seconds of a message that is simply there.
const UNLOCK_MESSAGE_LIFE := 5.0
const MESSAGE_MAX := 4
var messages: Array[Dictionary] = []
## What the last one said. Kept because the save/HUD/test surface has always been
## able to ask "what does it say right now", and because an empty stack has to
## answer something.
var message: String = ""
var message_life: float = 0.0
var night_warned: bool = false
## Whether tonight's "go home" has been said to the crew. Cleared by the next
## morning -- either the sunrise while she stays up, or _begin_next_day.
var night_rest_sent: bool = false
## Her warmth as the ear last saw it, so the ambience can tell falling from
## steady (`_update_ambience`).
var last_warmth: float = 100.0
var build_held: bool = false
## True once a held Z has actually been swinging at a seam. Without it, letting
## go after mining runs the tap action -- and standing at the shelter mining the
## seam beside it would put her to bed.
var mine_swung: bool = false
## The swing frame the last time we looked, so the impact sound fires on the
## crossing rather than for every frame the pickaxe spends at the bottom.
var last_mine_frame: int = -1
## The walk frame a footfall was last played on, so one frame makes one sound.
var last_step_frame: int = -1
## Cats at the bowl get a bite sound on a slow timer of their own. Tying it to
## the chewing animation would fire three and a half times a second per cat,
## which is not a sound, it is a texture.
var nibble_timer: float = 0.0
const NIBBLE_INTERVAL := 0.44
var autosave_elapsed: float = 0.0
var blackout: float = 0.0
## True while the mine key is held. Hand mining is a hold, not a tap.
var mine_held: bool = false
## The machine whose throughput panel is open, or the invalid sentinel. Pinned to
## a cell rather than following what the player faces, so the numbers hold still
## while they are being read.
var meter_cell := Vector2i(9999, 9999)
## The nightfall/daybreak sequence.
var night_phase: int = Phase.GATHER
var night_timer: float = 0.0
## While this is >= 0 it decides how dark the world is drawn. The clock cannot:
## it is pinned at zero all through the sequence and back at a full day before
## the sun has actually come up.
var night_override: float = -1.0
## Extra camera pull-in during the sequence, eased rather than snapped.
var cinema_zoom: float = 1.0
## Which entry of Defs.DEBUG_SPEEDS is active. Never persisted: a save that came
## back at ten times speed would be a very confusing bug report.
var speed_index: int = 0
## Player's UI size multiplier, applied on top of the per-platform base.
var ui_scale: float = Defs.UI_SCALE_DEFAULT
## The same idea for the world: how large the game itself is drawn, which is the
## camera's zoom rather than anything the HUD does.
var game_scale: float = Defs.GAME_SCALE_DEFAULT
## The game scale the camera is showing this frame. It follows `game_scale`
## eased when the wheel or a key moved it (Factory Interaction Pass 01) -- a cut
## in zoom reads as a jump, a push reads as looking closer -- and snaps when the
## settings slider did, so a drag resizes the world under the finger.
var view_scale: float = Defs.GAME_SCALE_DEFAULT
var state_before_settings: int = State.TITLE
## The build gun's menu. Not a State: the world keeps running behind it, the way
## this genre's build menus do, and movement is on WASD so the arrow keys the
## menu wants are free.
var build_menu_open: bool = false
## The fire's own window: what she is putting in and what she can make out of it.
## One door rather than two -- everything the base does is behind the same key,
## on the same building, and the player never has to learn which press is which.
var base_menu_open: bool = false
## The machine window, and which machine it is about. A cell rather than a
## reference, for the same reason `meter_cell` is one: the machine can be torn
## down while the window is up, and a cell that no longer holds one is a closed
## window rather than a crash.
var machine_menu_open: bool = false
var machine_menu_cell := Vector2i(9999, 9999)
## Inside the hut. A window rather than a place: the world keeps running behind
## it, and what she does in there is choose one of four things.
var room_open: bool = false
## The crew is in the room with her, and the room is on the grid, so there is
## nothing here to hold: `sim.cats` are where they are and the cat nodes draw
## them. What is left is the two things the room itself has to remember.
## True from the moment she wakes until she opens the door: the cats are still
## inside, and letting them out is what starts their day.
var room_holds_cats: bool = false
## Going to bed, and coming out of it. `room_fade` is how black the room is: it
## rises while she settles and falls while she wakes, and the summary card lands
## in the middle of it where the light has already gone.
var room_sleeping: bool = false
var room_fade: float = 0.0
## The play log, and whether it is up.
##
## Everything the game has said out loud this session, newest first. Deliberately
## not saved: it is a record of *this sitting*, and a log that survives a reload
## is a document rather than a memory of what just happened.
##
## Fed from _notify, which is already the one door every banner goes through, so
## a message added later is in the log without anyone remembering to put it
## there -- the alternative is a second list beside the first, which is the
## arrangement this repository has watched go out of step every time.
const LOG_MAX := 240
var log_open: bool = false
## The quest list. A window over the world like the log, not a State: reading
## what you are working on is not a reason for the factory to stop.
var quest_open: bool = false
var play_log: Array[Dictionary] = []
## Which entry of Defs.BUILDABLE the cursor is on. Separate from selected_index,
## which is what the gun is actually loaded with -- browsing must not change what
## a stray Z would build.
var menu_index: int = 0

## --- The slot machine ---------------------------------------------------------
## A modal over the world like the build list, not a State: the factory should
## keep running while a player watches the reels, and stopping it would make a
## three-second animation into a three-second pause in production.
var gacha_open: bool = false
## The map, and how far in it is zoomed. Zoom is a run-long setting rather than
## something that resets when the card closes: a player who zoomed out to find a
## seam wants it still zoomed out when they check again a minute later.
var map_open: bool = false
var map_zoom: float = Defs.MAP_ZOOM_DEFAULT
## Which of Defs.GACHA_COUNTS the cursor is on.
var gacha_index: int = 0
## Seconds of reel left, or negative when they are not turning. The pull has
## already been paid for by the time this is positive.
var gacha_spin: float = -1.0
## How many cats the turning reels owe, so the roll can happen when they stop
## rather than being decided and then hidden for three seconds.
var gacha_pending: int = 0
## What the last pull produced, oldest first. Stays on screen until the next
## pull, which is what makes the reel area the result window as well.
var gacha_results: Array[int] = []

func _ready() -> void:
	randomize()
	# The manager holds the sequencer, so there is one place that decides between
	# a screen's score and a room's rather than two that overrule each other.
	audio.music = music
	# Engine.time_scale is global and survives a scene reload, so a run that ends
	# while sped up would hand the next one a ten-times world.
	Engine.time_scale = 1.0
	speed_index = 0
	sim.fuel_added.connect(_on_fuel_added)
	sim.item_delivered.connect(_on_item_delivered)
	sim.machine_worked.connect(_on_machine_worked)
	sim.recipe_produced.connect(_on_recipe_produced)
	sim.build_rejected.connect(_on_build_rejected)
	sim.warmth_changed.connect(_on_warmth_changed)
	sim.base_upgraded.connect(_on_base_upgraded)
	sim.cat_thawed.connect(_on_cat_thawed)
	world_layer.sim = sim
	ground_layer.sim = sim
	cold_fog.sim = sim
	machine_layer.sim = sim
	cats_layer.sim = sim
	hud.set("main", self)
	player.blocked = func(cell: Vector2i) -> bool: return sim.blocks_player(cell)
	player.belt_drift = func(cell: Vector2i) -> Vector2: return sim.belt_drift(cell)
	touch.main_controller = self
	touch.player = player
	atmosphere.set("main", self)
	load_settings()
	_start_run()
	if load_game():
		resumed = true
		_notify("이어서 진행합니다", Defs.COL_CORE)
	state = State.TITLE

## --- The opening ----------------------------------------------------------
## 처음부터. A new run is a new crash, and the story of how she got there is
## part of it -- a player who asked for the beginning asked for the beginning.
func _restart_from_the_top() -> void:
	_start_run()
	resumed = false
	cutscene_panel = 0
	cutscene_time = 0.0
	cutscene_cued = -1
	state = State.OPENING

## The title screen's menu.
##
## Any key used to start a game -- which meant the answer to "I want to change the
## controls first" and "I want to keep the run I was on" was the same keypress,
## and the second one was decided for the player by whether a save happened to
## exist. A menu says what the choices are and lets them be chosen.
##
## Continue is only in the list when there is something to continue, rather than
## present and refusing: a row that is usually greyed out teaches the player to
## skip past the row.
const MENU_CONTINUE := 0
const MENU_NEW := 1
const MENU_SETTINGS := 2
const MENU_QUIT := 3
const MENU_LABELS := ["이어하기", "처음부터", "설정", "종료"]

var title_index: int = 0

func title_menu() -> Array[int]:
	var rows: Array[int] = []
	if resumed:
		rows.append(MENU_CONTINUE)
	rows.append(MENU_NEW)
	rows.append(MENU_SETTINGS)
	# Quitting a browser tab is not something a page may do, and a row that does
	# nothing is worse than no row. On the web the game goes back to the fire
	# instead -- which is what "leave the menu" means when there is nowhere to go.
	if not OS.has_feature("web"):
		rows.append(MENU_QUIT)
	return rows

func title_step(direction: int) -> void:
	var rows: Array[int] = title_menu()
	if rows.is_empty():
		return
	title_index = wrapi(title_index + direction, 0, rows.size())
	audio.call("play", "select")

func title_choice() -> int:
	var rows: Array[int] = title_menu()
	if rows.is_empty():
		return MENU_NEW
	return rows[clampi(title_index, 0, rows.size() - 1)]

## Acts on whatever the cursor is on.
func title_confirm() -> void:
	match title_choice():
		MENU_CONTINUE:
			# The list, not the last autosave. There are thirty-one slots and the
			# game was picking one of them for the player -- whichever the timer
			# happened to have written last.
			audio.call("play", "confirm")
			state_before_settings = State.TITLE
			state = State.SETTINGS
			_open_slot_picker(2)
		MENU_SETTINGS:
			open_settings()
		MENU_QUIT:
			audio.call("play", "confirm")
			get_tree().quit()
		_:
			_start_new_run()

## A new game from the title, whether or not a save was sitting there.
##
## The save is cleared first. Choosing 처음부터 with a run in the file used to
## leave it in place, so the next launch offered to continue a game the player
## had already thrown away.
func _start_new_run() -> void:
	audio.call("play", "confirm")
	clear_save()
	resumed = false
	_start_run()
	cutscene_panel = 0
	cutscene_time = 0.0
	cutscene_cued = -1
	state = State.OPENING

func _process_cutscene(delta: float) -> void:
	if cutscene_cued != cutscene_panel and cutscene_panel < Defs.CUTSCENE_PANELS.size():
		cutscene_cued = cutscene_panel
		var panel: Dictionary = Defs.CUTSCENE_PANELS[cutscene_panel]
		audio.call("cue", String(panel.get("cue", "")), float(panel.get("wind", 0.0)))
	cutscene_time += delta
	if cutscene_time < Defs.cutscene_panel_seconds():
		return
	_advance_cutscene()

func _advance_cutscene() -> void:
	cutscene_panel += 1
	cutscene_time = 0.0
	if cutscene_panel >= Defs.CUTSCENE_PANELS.size():
		_end_cutscene()

## Straight into the run. No fanfare: the last panel is her waking in the snow
## and the first frame of play is the same thing, so anything between them would
## be an interruption of the one join the scene exists to make.
func _end_cutscene() -> void:
	cutscene_panel = 0
	cutscene_time = 0.0
	state = State.PLAY
	_begin_wake()

## She comes to where she landed: lying in the snow, a stir, up on her knees,
## standing. The last panel is her waking, and this is the same moment played
## rather than told -- so it starts the instant the story ends.
func _begin_wake() -> void:
	wake_time = 0.0
	hud_reveal = 0.0
	player.locked = true
	player.velocity = Vector2.ZERO
	player.collapse = Defs.wake_pose(0.0)

func waking() -> bool:
	return wake_time >= 0.0

func _update_wake(delta: float) -> void:
	var before: float = wake_time
	wake_time += delta
	player.locked = true
	player.velocity = Vector2.ZERO
	player.collapse = Defs.wake_pose(wake_time)
	player.prompt = ""
	# Her own sounds, and only hers: a stir, a breath as she pushes up, cloth as
	# she gets to her feet.
	for mark: Array in [[Defs.WAKE_LIE * 0.5, "rustle"], [Defs.WAKE_LIE + 0.1, "breath"],
			[Defs.WAKE_LIE + Defs.WAKE_SIT + Defs.WAKE_KNEEL, "rustle"]]:
		if before < float(mark[0]) and wake_time >= float(mark[0]):
			audio.call("play", String(mark[1]), 0.04)
	if wake_time >= Defs.WAKE_SECONDS:
		_end_wake()

## She is up, and the player has her. The HUD fades in from here.
func _end_wake() -> void:
	if wake_time < 0.0:
		return
	wake_time = -1.0
	player.collapse = 0.0
	player.locked = false

## A new world. The seed is drawn at random unless one is given -- which is how a
## test that failed on one world (it prints the seed) is looked at again.
func _start_run(seed_value: int = -1) -> void:
	run_seed = seed_value if seed_value >= 0 else randi()
	# The world this seed makes, not the one the last run had been shown: an old save switches the hidden route on for itself (Sim.from_save).
	sim.story_enabled = Defs.STORY_ON_MAIN_PATH
	sim.setup(run_seed)
	_forget_the_moment()
	missions_open.clear()
	missions_done.clear()
	base_seen.clear()
	quests_at.clear()
	quest_order = 0
	frozen_seen = false
	day_number = 1
	day_start_stones = 0
	day_start_collected.clear()
	time_left = Defs.DAY_SECONDS
	sim.begin_crash()
	mission = Mission.BASE
	# She wakes where she landed, beside the kit rather than on top of it.
	player.position = sim.core_centre()
	player.warmth = Defs.CRASH_WARMTH

## Everything of the moment, forgotten: what was open, held, playing, fading or about to be said.
##
## Both doors into a run come through here -- a new game (`_start_run`) and a save read back (`load_game`). Each used to keep a list of its
## own, and what one list had the other lacked: a save loaded from inside the hut kept the hut's keys, so B, 2, R, X and Z did nothing under
## an open sky; loaded during a dawn it kept the dawn. A variable that belongs to the moment is added here, once, and
## `tests/test_into_a_run.gd` names it if it is not. So a load in the same sitting is a load after a restart: the log is empty and the first
## tool is in her hand.
func _forget_the_moment() -> void:
	_clear_presentations()
	collapse_timer = -1.0
	gameover_timer = 0.0
	wake_time = -1.0
	hud_reveal = 1.0
	_first_work_heard = false
	deploy_time = -1.0
	slide_time = -1.0
	slide_from = Vector2.ZERO
	slide_to = Vector2.ZERO
	machine_layer.core_unfold = 1.0
	blackout = 0.0
	shake = 0.0
	autosave_elapsed = 0.0
	# Windows, and where their cursors were.
	meter_cell = Sim.NONE
	build_menu_open = false
	base_menu_open = false
	machine_menu_open = false
	machine_menu_cell = Sim.NONE
	room_open = false
	map_open = false
	log_open = false
	quest_open = false
	slot_list = []
	menu_index = 0
	selected_index = 0
	# What she had in her hand, and which way the gun was turned.
	tool_index = 0
	build_dir = Vector2i.RIGHT
	build_held = false
	mine_held = false
	mine_swung = false
	last_mine_frame = -1
	last_step_frame = -1
	nibble_timer = 0.0
	# A run that was reloaded or restarted mid-sequence would otherwise keep the
	# sky pinned at night and the player locked indoors -- and the room's fade to
	# black, which is drawn over the world: a new game started during a dawn
	# opened on the base under a dark disc (found by the presentation capture).
	room_fade = 0.0
	room_sleeping = false
	room_holds_cats = false
	night_override = -1.0
	night_phase = Phase.GATHER
	night_timer = 0.0
	night_warned = false
	night_rest_sent = false
	cinema_zoom = 1.0
	rescued_tonight = false
	last_warmth = 100.0
	# What was said, and what was about to be.
	message = ""
	message_life = 0.0
	messages.clear()
	play_log.clear()
	_said_produced.clear()
	quest_done_flash = 0.0
	quest_done_title = ""
	frozen_said = 0.0
	sign_label = 0.0
	sign_reading = false
	pickaxe_hint_until = 0.0
	# How long the hut has stood: the breath before the second mission is this
	# run's to take, and a run that began after another used to find it spent.
	shelter_age = 0.0
	_deposit_level_before = 0
	gacha_open = false
	gacha_index = 0
	gacha_spin = -1.0
	gacha_pending = 0
	gacha_results.clear()
	player.forget_the_moment()

## The goal, and only the goal: the rung of the ladder she is on.
##
## This card used to carry two different kinds of sentence. One is what to do
## next -- find the box, put the fire down, get the base to its next step. The
## other is what is happening right now: the sun is going down, there is a cat in
## her arms, the grid is short of power. They read the same and they are not the
## same, and the second kind kept evicting the first: a player who picked a cat
## up stopped being able to see what they were working towards until they put it
## down again.
##
## So the state lines moved out to `info_data`, which is drawn as its own card
## above this one. Both are on screen at once now, which is what they were
## competing for.
func objective_data() -> Dictionary:
	# The opening. Four rungs of its own, above the ordinary ladder, because
	# until they are done most of that ladder is about machines that cannot be
	# built yet and a base that does not exist.
	if sim.carried_kit == Defs.KIT_SHELTER:
		return _goal(Defs.mission_line("M2-HOLD"), "thing", Icons.THING_SHELTER)
	match mission:
		Mission.BASE:
			return _goal(Defs.mission_line("M1"), "thing", Icons.THING_KIT)
		Mission.SURVIVE:
			return _goal(Defs.mission_line("M2"), "thing", Icons.THING_KIT)
	# And from here the card stops being one line. What the player is working
	# towards is three things at once -- the fire, the animals, the factory -- and
	# a single line meant they took turns evicting each other. The card shows the
	# open rungs of all three, and the fire's own count moved onto the fire.
	return _goal("", "thing", Icons.THING_CORE)

## What is true right now and is not an errand. Empty when nothing is.
##
## Ordered by how much it costs to ignore. Freezing is seconds from a blackout
## that takes a quarter of the run's heat; night is a fifty second warning; a cat
## in her arms is not urgent at all but is the thing she is currently doing, and
## a card that says nothing while she carries one is a card she stops reading.
func info_data() -> Dictionary:
	# A playtest caught the old card reading "고양이 상자를 3개 모아 숙소로 가져가세요"
	# over a screen at 0% warmth with "의식이 흐려집니다 1.4초" written across it.
	if not indoors() and player.warmth <= Defs.FROST_STAGES[2]:
		# Before the fire exists there is no radius to get back inside, and
		# telling her to go somewhere that does not exist is worse than telling
		# her nothing.
		if not sim.base_placed:
			return _goal(Defs.mission_line("COLD-NOBASE"), "thing", Icons.THING_CORE)
		return _goal("몸이 얼고 있다.  온기 안으로 돌아가야 한다.", "thing", Icons.THING_CORE)
	if is_night():
		return _goal("밤이다.  숙소에 들어가 쉬어야겠다.", "thing", Icons.THING_SHELTER)
	if is_dusk():
		return _goal("해가 기운다.  곧 숙소로 돌아가야겠다.", "thing", Icons.THING_SHELTER)
	# Nothing else. What is in her arms is drawn in her arms, ice melting is drawn
	# melting, and the grid running slow is something a player who built the grid
	# can see -- three lines that described the screen and one that described a
	# number, all of them removed together in 1.0.5.
	return {}

## Everything that used to be below this line was an instruction ladder: build a
## miner, put a cat on it, build the exchanger, feed it, widen the circle, go and
## find copper, build a generator, run a belt. Thirteen rungs of being told what
## to do next.
##
## It is gone as of 0.20.72. By the time the hut is standing the player has a
## fire, a pickaxe, a world and every key they need, and being handed the next
## errand is exactly what turns that into a checklist.

func _goal(text: String, kind: String, id) -> Dictionary:
	return {"text": text, "kind": kind, "id": id}

func objective() -> String:
	return String(objective_data()["text"])

## The state line, or empty when the world has nothing to say.
func info() -> String:
	var row: Dictionary = info_data()
	return String(row["text"]) if row.has("text") else ""

## Picking a slot. The torch used to light itself here, which meant choosing it
## spent one -- and a player who pressed 3 to see what it was had burned thirty
## seconds of it before deciding. Taking it out and setting fire to it are two
## acts now: 3 puts it in her hand, Z lights it.
func _on_tool_selected() -> void:
	if TOOLS[tool_index] != TOOL_TORCH:
		return
	sim.learn("TORCH")
	if sim.torches <= 0 and sim.torch_left <= 0.0:
		_notify("%s이 없다.  불에서 하나 만들어야겠다." % Defs.TORCH_NAME,
			Defs.COL_TEXT_DIM)
		audio.call("play", "deny")

## Setting fire to it, which is what Z means while it is out.
func _light_torch() -> void:
	if sim.torch_left > 0.0:
		return
	sim.learn("LIGHT")
	if sim.light_torch():
		audio.call("play", "confirm")
		fx.ring(player.position, Defs.COL_CORE, Defs.RING_MEDIUM)
		_notify("%s에 불을 붙였다." % Defs.TORCH_NAME, Defs.COL_CORE)
	else:
		_notify("%s이 없다.  불에서 하나 만들어야겠다." % Defs.TORCH_NAME,
			Defs.COL_TEXT_DIM)
		audio.call("play", "deny")

## The toolbar. One tool for now -- the build gun -- but it is a list because the
## slot it lives in is a tool slot, not a machine slot: that is the whole point of
## the change. What the gun is loaded with is chosen in its menu, not by which
## number key was pressed last.
## The pickaxe is first because it is the first thing she owns: it comes out of
## the survival kit and everything in the opening is done with it. The gun used
## to be slot one from when the game began with a factory, which meant slot one
## was a tool she could not use for the first ten minutes.
const TOOL_PICKAXE := 0
const TOOL_BUILD_GUN := 1
const TOOL_TORCH := 2
const TOOLS: Array[int] = [TOOL_PICKAXE, TOOL_BUILD_GUN, TOOL_TORCH]
const TOOL_NAMES := ["곡괭이", "건물건설총", Defs.TORCH_NAME]

## A slot she does not have yet is not drawn and its number does nothing.
##
## Three empty slots on the first screen is three questions the game refuses to
## answer; one slot that becomes two the moment the first heat stone is in her
## hand is the game answering them in the order they come up.
##
## The number never moves. A slot that renumbers itself as others appear teaches
## a key and then takes it away.
func tool_unlocked(tool: int) -> bool:
	# Nothing works in the shelter. There is no seam to swing at, nowhere to put
	# a machine and no fog to burn a torch against, so the row is empty in there
	# and whatever was in her hands is out of them -- one place answers this, so
	# the hotbar, the verbs and the key prompts cannot disagree about it.
	if not Zone.has_world(zone()):
		return false
	match tool:
		TOOL_PICKAXE:
			# Picked up, not granted. The slot used to open on the lid being
			# lifted, so a tool she had not touched was already in her hand --
			# and the first thing the game ever gave the player arrived as a word
			# in the corner rather than as an object on the snow.
			return sim.has_pickaxe
		TOOL_BUILD_GUN:
			# Owning it is the whole condition. It used to also ask whether
			# anything was buildable, which was true the moment a stone was seen
			# -- and stopped being true in 1.0.8, when the miner started opening
			# on the gun being *held*. The two conditions then waited for each
			# other: no slot without a machine, no machine without the slot, and
			# a player with the gun in the snow who could never load it.
			return sim.has_gun
		TOOL_TORCH:
			return sim.torches > 0 or sim.torch_left > 0.0
	return false

## The slots she actually has, in order. Everything that draws or steps through
## the row reads this rather than TOOLS, so a locked tool cannot be reached by
## the arrow keys, by a tap, or by the number of a slot that is not there.
func unlocked_tools() -> Array[int]:
	var out: Array[int] = []
	for index in TOOLS.size():
		if tool_unlocked(TOOLS[index]):
			out.append(index)
	return out

var tool_index: int = 0

func holding_build_gun() -> bool:
	return TOOLS[tool_index] == TOOL_BUILD_GUN and tool_unlocked(TOOL_BUILD_GUN)

func holding_pickaxe() -> bool:
	return TOOLS[tool_index] == TOOL_PICKAXE and tool_unlocked(TOOL_PICKAXE)

## Selected *and* alight. Choosing the slot with an empty pack shows the slot and
## lights nothing, which is what tells the player they have run out.
## Whether a torch is alight. Not whether it is in her hand any more: once lit it
## keeps burning while she swings a pickaxe or puts a belt down, which is what
## makes the thirty seconds a length of time rather than a length of time spent
## holding one particular slot. Everything that asks "is there fire on her" --
## the fog, the thaw, the light on the ground -- asks this.
func holding_torch() -> bool:
	return sim.torch_left > 0.0

func selected_type() -> int:
	return Defs.BUILDABLE[selected_index]

## Which rows the build list is allowed to show, as indices into Defs.BUILDABLE.
##
## Everything unlocked, plus the ones whose condition the player can already read
## -- and nothing else. Indices rather than machine types because the gun's
## `selected_index` and the cursor's `menu_index` both point into BUILDABLE, and
## a second numbering of the same list is a second thing to keep in step.
## Machines the player has not yet seen in the open list, for the NEW tag.
## Session-local on purpose: it is a reading aid, not a fact about the run. A
## second run in the same sitting shows no NEW: the player has seen those rows.
var build_seen: Dictionary = {}
var new_in_menu: Dictionary = {}

func _mark_menu_seen() -> void:
	new_in_menu.clear()
	for index in Defs.BUILDABLE.size():
		var type: int = Defs.BUILDABLE[index]
		if not sim.is_unlocked(type):
			continue
		if not build_seen.has(type):
			new_in_menu[type] = true
		build_seen[type] = true

func build_list() -> Array[int]:
	var out: Array[int] = []
	for index in Defs.BUILDABLE.size():
		var type: int = Defs.BUILDABLE[index]
		if sim.is_unlocked(type) or Defs.machine_previewed(type):
			out.append(index)
	return out

## B opens and closes it, and so does Esc. Toggling rather than a separate close
## key because a menu that opens with one press and needs a different one to
## leave is a menu players get stuck in.
func toggle_build_menu() -> bool:
	if state != State.PLAY:
		return false
	var opening: bool = not build_menu_open
	close_windows("build" if opening else "")
	build_menu_open = opening
	if build_menu_open:
		var list: Array[int] = build_list()
		if list.is_empty():
			build_menu_open = false
			return false
		menu_index = selected_index if list.has(selected_index) else list[0]
		_mark_menu_seen()
	audio.call("play", "select")
	return true

## Inside the hut. The same four keys every other window here answers to, and
## the cursor walks the furniture in the order it is listed.
## Returns whether the room took the key, so the caller knows what is left to
## offer the rest of the game.
func _room_key(key: InputEventKey) -> bool:
	# The arrows walk her, which happens off the same actions the plateau reads,
	# so nothing here answers them. Z is the one verb.
	match key.keycode:
		KEY_Z, KEY_ENTER, KEY_KP_ENTER:
			room_confirm()
			return true
	return false

func _base_menu_key(key: InputEventKey) -> void:
	match key.keycode:
		KEY_ESCAPE, KEY_X:
			close_base_menu()
		KEY_UP, KEY_DOWN:
			var step: int = -1 if key.keycode == KEY_UP else 1
			menu_index = posmod(menu_index + step, maxi(1, base_rows().size()))
			audio.call("play", "select")
		KEY_Z, KEY_ENTER, KEY_KP_ENTER:
			_base_menu_confirm()

func _build_menu_key(key: InputEventKey) -> void:
	# The cursor walks the rows that are drawn, not the table behind them. It
	# used to step through Defs.BUILDABLE, which after the list started hiding
	# unknown machines would have parked it on a row nobody could see.
	var list: Array[int] = build_list()
	if list.is_empty():
		build_menu_open = false
		return
	var at: int = maxi(0, list.find(menu_index))
	match key.keycode:
		KEY_ESCAPE, KEY_X, KEY_B:
			build_menu_open = false
			audio.call("play", "select")
		KEY_UP, KEY_LEFT, KEY_W, KEY_A:
			menu_index = list[posmod(at - 1, list.size())]
			audio.call("play", "select")
		KEY_DOWN, KEY_RIGHT, KEY_S, KEY_D:
			menu_index = list[posmod(at + 1, list.size())]
			audio.call("play", "select")
		KEY_Z, KEY_ENTER, KEY_KP_ENTER:
			_load_build_gun(menu_index)
	if key.keycode >= KEY_1 and key.keycode < KEY_1 + list.size():
		_load_build_gun(list[key.keycode - KEY_1])

## --- The map ------------------------------------------------------------------
## What the player has seen, drawn small. Everything else is void: the fog is
## what makes walking somewhere worth anything, and a map that showed the whole
## plateau would answer the only question exploring asks.
## The log. Same shape as the map: one window at a time, because two of them
## would both claim the arrow keys.
## One window at a time, decided in one place.
##
## Each toggle used to close the others itself, which is four lists of "the ones
## that are not me" -- and the fourth window was added without being added to
## the other three, so opening the map left the log underneath it and both
## claimed the arrow keys. There is one list now and it is this function.
## Shuts every window except the one being opened.
##
## The shelter is not in this list. It was, when it was a panel drawn over the
## world -- and it stayed here after it became a place, which meant opening the
## map from her own hut put her back out on the plateau. A window is something
## you close; a room is somewhere you are, and the only way out of it is the
## door.
func close_windows(keep: String = "") -> void:
	if keep != "build":
		build_menu_open = false
	if keep != "base":
		base_menu_open = false
	if keep != "machine":
		machine_menu_open = false
	if keep != "map":
		map_open = false
	if keep != "log":
		log_open = false
	if keep != "quest":
		quest_open = false
	if keep != "gacha":
		close_gacha()
	if keep != "meter":
		meter_cell = Vector2i(9999, 9999)

func toggle_log() -> bool:
	if state != State.PLAY:
		return false
	var opening: bool = not log_open
	close_windows("log" if opening else "")
	log_open = opening
	audio.call("play", "select")
	return true

## Q. What she is working on and what she has already done, in one list.
func toggle_quests() -> bool:
	if state != State.PLAY:
		return false
	var opening: bool = not quest_open
	close_windows("quest" if opening else "")
	quest_open = opening
	audio.call("play", "select")
	return true

## One line of the record. `day` and the clock come from the run rather than from
## the wall, so reading the log back tells you when in the *game* it happened.
func note_log(text: String, colour: Color) -> void:
	if text.strip_edges().is_empty():
		return
	var entry := {
		"day": day_number, "clock": clock_text(), "text": text, "color": colour,
	}
	# A message repeated on the next frame is one event, not two. Popups already
	# refresh rather than stack for the same reason.
	if not play_log.is_empty() and String(play_log[0]["text"]) == text:
		play_log[0] = entry
		return
	play_log.push_front(entry)
	if play_log.size() > LOG_MAX:
		play_log.resize(LOG_MAX)

func toggle_map() -> bool:
	if state != State.PLAY:
		return false
	var opening: bool = not map_open
	close_windows("map" if opening else "")
	map_open = opening
	audio.call("play", "select")
	return true

func set_map_zoom(value: float) -> void:
	map_zoom = snappedf(clampf(value, Defs.MAP_ZOOM_MIN, Defs.MAP_ZOOM_MAX),
		Defs.MAP_ZOOM_STEP)

func _map_key(key: InputEventKey) -> void:
	match key.keycode:
		KEY_ESCAPE, KEY_X, KEY_M:
			map_open = false
			audio.call("play", "select")
		KEY_LEFT, KEY_A, KEY_MINUS:
			set_map_zoom(map_zoom - Defs.MAP_ZOOM_STEP)
			audio.call("play", "select")
		KEY_RIGHT, KEY_D, KEY_EQUAL:
			set_map_zoom(map_zoom + Defs.MAP_ZOOM_STEP)
			audio.call("play", "select")

## Drawn into the HUD's canvas, because that is where the card is.
##
## Cells rather than machines are the unit: the map's job is "have I been here
## and what is there", and at two pixels a cell a machine is a dot either way.
##
## The corner minimap is this same drawing, cut to a circle: `zoom` overrides the
## player's map zoom, `clip` is the circle's radius (nothing is drawn past it),
## and `seen_alpha` dims the explored ground so a small map over the world does
## not become a white disc. One drawing, so the two maps cannot disagree.
func draw_map(on: CanvasItem, view: Rect2, zoom: float = -1.0, clip: float = -1.0,
		seen_alpha: float = 1.0) -> void:
	# Map pixels per tile, and so per world pixel. The map is scaled in tiles
	# rather than cells so that the grid going finer did not zoom the map in.
	var scale: float = Defs.MAP_CELL_PX * (zoom if zoom > 0.0 else map_zoom)
	var k: float = scale / float(Grid.TILE)
	var centre: Vector2 = view.position + view.size * 0.5
	var here: Vector2i = sim.cell_of(player.position)
	var here_px: Vector2 = Grid.origin(here)
	# How many tiles fit, plus one so the edge row is drawn rather than clipped
	# into a gap the eye reads as unexplored.
	var reach := Vector2i(int(view.size.x / scale * 0.5) + 1,
		int(view.size.y / scale * 0.5) + 1)
	var block: float = maxf(scale * float(Sim.EXPLORED_CHUNK), 1.0)
	var dot: float = maxf(float(Grid.CELL) * k, 2.0)
	var inside := func(at: Vector2, extent: float) -> bool:
		return clip <= 0.0 or (at + Vector2(extent, extent) * 0.5).distance_to(centre) \
			<= clip - extent * 0.5

	var seen := Color(0.78, 0.83, 0.90, seen_alpha)
	for dy in range(-reach.y, reach.y + 1, Sim.EXPLORED_CHUNK):
		for dx in range(-reach.x, reach.x + 1, Sim.EXPLORED_CHUNK):
			var cell: Vector2i = here + Vector2i(dx, dy) * Grid.SCALE
			if not sim.is_explored(cell):
				continue
			var at: Vector2 = centre + (Grid.origin(cell) - here_px) * k
			if not inside.call(at, block):
				continue
			on.draw_rect(Rect2(at, Vector2(block, block)), seen)

	# Only what stands in explored ground. A seam nobody has been near must not
	# appear on the map because it happens to be inside the drawn area.
	for origin: Vector2i in sim.ore_nodes:
		if not sim.is_explored(origin):
			continue
		var at: Vector2 = centre + (sim.ore_centre(origin) - here_px) * k - Vector2.ONE * dot * 0.5
		if not inside.call(at, dot):
			continue
		on.draw_rect(Rect2(at, Vector2(dot, dot)), Defs.ITEM_COLORS[int(sim.ore_nodes[origin])])
	for cell: Vector2i in sim.machines:
		if not sim.is_explored(cell):
			continue
		var machine: Sim.Machine = sim.machines[cell]
		if machine.type == Defs.M_CORE:
			var hearth: float = maxf(scale * 2.0, 5.0)
			var fire: Vector2 = centre + (sim.core_centre() - here_px) * k
			if clip > 0.0 and fire.distance_to(centre) > clip - hearth:
				continue
			on.draw_circle(fire, hearth, Defs.COL_CORE)
			continue
		# The whole footprint, so a large building is a large mark -- but never
		# smaller than a dot, or a belt vanishes at the wide end of the zoom.
		var span: Rect2 = Grid.rect_px(sim.machine_rect(machine))
		var at: Vector2 = centre + (span.position - here_px) * k
		var size := Vector2(maxf(span.size.x * k, dot), maxf(span.size.y * k, dot))
		if not inside.call(at, maxf(size.x, size.y)):
			continue
		on.draw_rect(Rect2(at, size), Defs.COL_MACHINE_EDGE)
	# The edge of the fire's reach, drawn as the circle it actually is.
	#
	# Before this the map showed where she had been and what stood there, and the
	# one line that decides what she may touch was on neither -- so "can I take
	# that seam yet" could only be answered by walking to it. Drawn under Grim
	# and over the ground, because it is a boundary rather than a thing.
	if sim.base_placed:
		var core: Vector2 = centre + (sim.core_centre() - here_px) * k
		var radius: float = sim.warm_radius * scale
		var shade := Color(0.06, 0.07, 0.10, 0.55)
		var line := Color(Defs.COL_CORE.r, Defs.COL_CORE.g, Defs.COL_CORE.b, 0.85)
		if clip <= 0.0 or core.distance_to(centre) + radius <= clip:
			on.draw_arc(core, radius, 0.0, TAU, 96, shade, 3.0, true)
			on.draw_arc(core, radius, 0.0, TAU, 96, line, 1.6, true)
		else:
			# Past the minimap's edge the circle is cut, a segment at a time.
			var steps := 96
			var last: Vector2 = core + Vector2(radius, 0.0)
			for step in range(1, steps + 1):
				var next: Vector2 = core + Vector2.from_angle(TAU * float(step) / float(steps)) * radius
				if last.distance_to(centre) <= clip and next.distance_to(centre) <= clip:
					on.draw_line(last, next, line, 1.6, true)
				last = next

	# Grim last, over everything, because the one thing a map has to answer
	# instantly is where you are.
	on.draw_circle(centre, 4.0, Color(0.05, 0.06, 0.09, 0.9))
	on.draw_circle(centre, 2.6, Defs.COL_TEXT)

## --- The slot machine ---------------------------------------------------------
## G opens and closes it, and so does Esc, for the same reason B does the build
## list: a window you enter with one key and leave with another is a window
## players get stuck in.
func toggle_gacha() -> bool:
	if state != State.PLAY:
		return false
	# One gate, at the only door. The key, the pad and the on-screen button all
	# arrive here, so switching the feature off cannot leave one of the three
	# still open -- which is how a half-removed feature usually shows up.
	if not Defs.GACHA_ENABLED:
		return false
	if gacha_open:
		close_gacha()
		return true
	gacha_open = true
	# Two modals over the same world would both claim the keyboard.
	build_menu_open = false
	map_open = false
	meter_cell = Vector2i(9999, 9999)
	audio.call("play", "select")
	return true

## Closing mid-spin is allowed and costs nothing extra: the coins are already
## gone, and the reels finish in the background so the cats still arrive. A
## window that refuses to close is worse than one that resolves without you.
func close_gacha() -> void:
	if not gacha_open:
		return
	gacha_open = false
	audio.call("play", "select")

## Presses one of the three buttons. Charges immediately -- see Sim.begin_gacha
## for why -- and starts the reels; the grades are rolled when they stop.
func start_gacha(index: int) -> bool:
	if not gacha_open or gacha_spin >= 0.0:
		return false
	if index < 0 or index >= Defs.GACHA_COUNTS.size():
		return false
	gacha_index = index
	var count: int = Defs.GACHA_COUNTS[index]
	if not sim.begin_gacha(count):
		_notify("코인이 부족합니다", Defs.COL_DANGER)
		audio.call("play", "deny")
		return false
	gacha_pending = count
	gacha_spin = Defs.GACHA_SPIN_SECONDS
	gacha_results.clear()
	audio.call("play", "confirm")
	return true

## Runs whether or not the window is open, so closing it mid-spin still delivers.
func _update_gacha(delta: float) -> void:
	if gacha_spin < 0.0:
		return
	gacha_spin -= delta
	if gacha_spin > 0.0:
		return
	gacha_spin = -1.0
	gacha_results = sim.pull_gacha(gacha_pending)
	gacha_pending = 0
	var best: int = Defs.RARITY_O
	for grade: int in gacha_results:
		best = maxi(best, grade)
	# The rarest thing in the pull is what the moment is about, so the feedback
	# scales with it rather than with how many cats came out.
	if best >= Defs.RARITY_SR:
		_notify("%s 고양이!" % Defs.RARITY_NAMES[best], Defs.RARITY_COLORS[best])
		fx.ring(player.position, Defs.RARITY_COLORS[best], Defs.RING_MILESTONE)
		shake = maxf(shake, Defs.FX_LARGE)
		audio.call("play", "finish")
	else:
		_notify("고양이 %d마리를 맞이했습니다" % gacha_results.size(), Defs.COL_CORE)
		audio.call("play", "deliver")

## Keyboard while the window is up. Left and right pick the amount, Z pulls;
## the same three buttons the pointer taps, reachable without one.
func _gacha_key(key: InputEventKey) -> void:
	var count: int = Defs.GACHA_COUNTS.size()
	match key.keycode:
		KEY_ESCAPE, KEY_X, KEY_G:
			close_gacha()
		KEY_LEFT, KEY_A, KEY_UP, KEY_W:
			gacha_index = posmod(gacha_index - 1, count)
			audio.call("play", "select")
		KEY_RIGHT, KEY_D, KEY_DOWN, KEY_S:
			gacha_index = posmod(gacha_index + 1, count)
			audio.call("play", "select")
		KEY_Z, KEY_ENTER, KEY_KP_ENTER:
			start_gacha(gacha_index)

## Loading the gun. A locked machine can be looked at in the menu -- seeing what
## is coming is half of why the menu exists -- but it cannot be loaded.
func _load_build_gun(index: int) -> void:
	var type: int = Defs.BUILDABLE[index]
	if not sim.is_unlocked(type):
		_notify("%s%s 아직 만들 수 없다."
			% [Defs.MACHINE_NAMES[type], Defs.topic(Defs.MACHINE_NAMES[type])],
			Defs.COL_DANGER)
		audio.call("play", "select")
		return
	selected_index = index
	menu_index = index
	build_menu_open = false
	_notify("%s 장전" % Defs.MACHINE_NAMES[type], Defs.COL_CORE)
	audio.call("play", "confirm")

func day_fraction() -> float:
	return clampf(1.0 - time_left / Defs.DAY_SECONDS, 0.0, 1.0)

## How dark to draw the world, 0 morning to 1 deep night. Normally the clock
## decides, but the night sequence has to hold the sky at night while the clock
## reads zero and then walk it back to morning while the clock reads a full day.
func night_level() -> float:
	# The override first, and it is checked here as well as in `sky_night()`
	# rather than by delegating: the dawn sequence runs while she is standing in
	# the room, and a room that never darkens would swallow it. (Written the
	# other way round once. Two tests caught it, both saying the sunrise had no
	# sky in it.)
	if night_override >= 0.0:
		return night_override
	# Then the place. Everything that darkens the screen reads this one function,
	# so a room with a lit hearth in it says morning here and nothing else -- the
	# grade, the vignette, the HUD wash -- has to know the shelter exists.
	if not Zone.darkens(zone()):
		return 0.0
	return day_fraction()

## How dark it is *outside*, wherever she happens to be standing.
##
## Split from `night_level()` when the shelter stopped getting dark: the grade
## has to say morning in a lit room and the window in that room's wall has to
## say midnight, and those are two different questions about the same clock. A
## window that agrees with the lamps is a painting.
##
## The override comes first here because it is the game deliberately painting a
## sky -- the dawn runs while she is standing in the room, waking up in front of
## the bed -- and a scene that has taken the sky over outranks the clock.
func sky_night() -> float:
	if night_override >= 0.0:
		return night_override
	return day_fraction()

## True while the player is inside the hut: asleep, or waiting for the sun. They
## are a silhouette on the shelter wall then, not a figure standing in the snow.
## Whether the run is inside the going-to-bed sequence, in any of its phases.
##
## Wider than `indoors()`, which is only the two phases the door is shut in. The
## sequence starts with the cats still filing home and she is already inside for
## every frame of it, so anything asking "is she out in the weather" wants this.
## Which place's rules are in force this frame. One question, asked by everything
## that behaves differently indoors, so that adding a rule to the shelter is a
## line in `Zone.RULES` rather than a hunt for the systems that assumed snow.
##
## Read off where she is standing rather than off the flag that opened the door.
## They are the same thing in the game and were not in a test that teleported her
## onto the plateau with the flag still set -- and the rules this answers are all
## rules about her, so her cell is the honest question. (`sim.indoors` stays what
## the world *draws*, which is a different question with a different answer for
## the one frame the door is closing.)
func zone() -> int:
	if player == null or sim == null:
		return Zone.FIELD
	return Zone.of(Defs.in_room(player.cell()))

func sleeping_state() -> bool:
	return state == State.NIGHTFALL or state == State.DAYBREAK

func indoors() -> bool:
	match state:
		State.NIGHTFALL:
			return night_phase == Phase.GLOW
		State.DAYBREAK:
			return night_phase == Phase.DAWN
	return false

## Whether the camera leans in on the hut. Deliberately not the same as being
## indoors: the summary card is a full-screen panel that lands squarely on the
## shelter, so holding a close-up behind it would frame the one thing the card
## covers. The camera is out for the card and leans back in for the sunrise.
func cinema() -> bool:
	match state:
		State.NIGHTFALL:
			return night_phase == Phase.GLOW
		State.DAYBREAK:
			return night_phase == Phase.DAWN
	return false

func is_night() -> bool:
	return time_left <= Defs.NIGHT_SECONDS

func is_dusk() -> bool:
	return time_left <= Defs.DUSK_SECONDS

func shelter_position() -> Vector2:
	return sim.shelter_centre()

## Where the player stands when they wake: the doorstep, since the hut itself is
## solid and putting them inside it would leave them clipped into a structure.
func shelter_doorstep() -> Vector2:
	return sim.shelter_doorstep()

## Whether she is at the hut. Measured to its walls rather than to its middle:
## the hut is six cells by eight, and SHELTER_REACH was written from the middle
## of a hut one tile across -- half a tile of wall, and then the reach.
func shelter_nearby() -> bool:
	var span: Rect2 = Grid.rect_px(sim.shelter_rect())
	var nearest := Vector2(clampf(player.global_position.x, span.position.x, span.end.x),
		clampf(player.global_position.y, span.position.y, span.end.y))
	return player.global_position.distance_to(nearest) \
		<= Defs.SHELTER_REACH - float(Grid.TILE) * 0.5

## Out of anything that has just been built around her. The case unfolds into a
## base four tiles across while she is standing at it, and a body inside a wall
## is a body the collision can only let out, never keep out.
func _step_clear() -> void:
	player.position = sim.clear_point(player.position, Defs.PLAYER_RADIUS)
	_clear_cats()

## Every cat standing inside something, out of it -- except a cat on its own
## post, which is where it works (World Visual Pass 01), not stuck in a wall.
func _clear_cats() -> void:
	for cat: Sim.Cat in sim.cats:
		if cat == sim.carried_cat:
			continue
		if cat.has_job() and sim.post_anchor(sim.cell_of(cat.pos)) == cat.assigned:
			continue
		if sim.blocks_player(sim.cell_of(cat.pos)):
			cat.pos = sim.clear_point(cat.pos, 1.0)

## Is a window up? One predicate, because every part of the game that has to
## behave differently while one is open has to agree about when that is -- and
## the last time this was decided in two places, the build list took the arrow
## keys and Grim walked off anyway.
##
## The room is not one of them any more. It was, when it was a panel drawn over
## the world -- and it stayed in this list after it became a place, which meant
## walking into the hut switched her own legs off: the arrow keys are polled by
## the character and a modal is exactly what stops that poll.
func modal_open() -> bool:
	return build_menu_open or gacha_open or map_open or base_menu_open or log_open \
		or machine_menu_open

func _process(delta: float) -> void:
	# Pushed rather than pulled: the character polls Input directly, so it needs
	# to be told, and being told once a frame from here is what keeps the answer
	# in one place.
	# Windows, and everything that is not play. Movement is polled by the
	# character every frame rather than delivered as an event, so `handled` means
	# nothing to it -- this flag is the only thing that stops her feet. Settings
	# is a *state* rather than one of the windows in `modal_open()`, which is why
	# the arrow keys walked her around behind the settings card.
	player.modal = modal_open() or state != State.PLAY
	# Re-applied every frame because the platform base follows the touch pad,
	# which appears and disappears as the player switches between thumb and
	# keyboard mid-session.
	_apply_camera_zoom(delta)
	var view := _view_rect()
	var dark: float = night_level()
	world_layer.set_view(view)
	world_layer.night = dark
	ground_layer.night = dark
	ground_layer.sky_night = sky_night()
	ground_layer.view_rect = view
	cold_fog.view_rect = view
	cold_fog.night = dark
	# There is no weather indoors. The fog is a white sheet over everything past
	# the fire's reach, and the room is six hundred cells past it.
	cold_fog.visible = Zone.has_weather(zone())
	machine_layer.view_rect = view
	cats_layer.view_rect = view
	machine_layer.night = dark
	# The board's line rides on the effects layer, which is above the fog: the
	# machine layer is under it, and a direction that is only legible where she
	# can already see is not a direction.
	fx.sign_label = sign_label
	fx.sign_at = sim.prop_centre(sim.sign_cell) if sim.sign_cell != Sim.NONE \
		else Vector2.ZERO
	# Two tiles to the player's right, on the same ground line, so the generated
	machine_layer.shelter_glow = shelter_glow()
	machine_layer.shelter_sleepers = sim.cats.size() + 1
	machine_layer.base_alert = base_alert()
	machine_layer.craft_progress = craft_progress()
	machine_layer.cat_hint = sim.carried_cat != null
	machine_layer.focus_cell = target_cell() if state == State.PLAY else Vector2i(9999, 9999)
	machine_layer.pickaxe_hint = pickaxe_hint_cell()
	# A panel pinned to a machine the player has since demolished would keep
	# reporting a machine that no longer exists.
	if meter_cell != Vector2i(9999, 9999) and sim.machine_at(meter_cell) == null:
		meter_cell = Vector2i(9999, 9999)
	machine_layer.meter_cell = meter_cell

	_update_ambience(delta)
	_update_deploy(delta)
	_update_slide(delta)
	if not waking() and hud_reveal < 1.0:
		hud_reveal = minf(1.0, hud_reveal + delta / Defs.HUD_REVEAL_SECONDS)
	hud.modulate.a = hud_reveal
	player.overlay = hud_reveal
	_update_missions()
	if pickaxe_hint_until > 0.0:
		pickaxe_hint_until = maxf(0.0, pickaxe_hint_until - delta)
	if frozen_said > 0.0:
		frozen_said = maxf(0.0, frozen_said - delta)
	# Whatever the simulation opened this frame -- a cat delivering the last
	# material, a wreck giving up a core part. The pickup handlers each used to
	# ask after their own item, which is why opening a wreck could satisfy a
	# condition with nobody there to say so.
	_announce_unlocks(sim.take_unlocks())
	message_life = maxf(0.0, message_life - delta)
	for index in range(messages.size() - 1, -1, -1):
		messages[index]["life"] = float(messages[index]["life"]) - delta
		if float(messages[index]["life"]) <= 0.0:
			messages.remove_at(index)
	_update_hand_mining(delta)
	player.carrying_cat = sim.carried_cat != null
	# A slot can lock again -- the last torch burns out -- and being left holding
	# a tool she no longer has is a hand that does nothing when Z is pressed.
	if not tool_unlocked(TOOLS[tool_index]):
		var open_slots: Array[int] = unlocked_tools()
		tool_index = open_slots[0] if not open_slots.is_empty() else 0
	player.carrying_frozen = sim.carried_frozen
	player.carrying_kit = sim.carried_kit
	# Where she is standing, for anything the sim tips onto the snow. The sim
	# does not know where she is, and every one of these -- the case's contents,
	# the gun the fire hands over, the bin she just made -- lands under her feet
	# otherwise and is picked up on the frame it appears. Pushed every frame from
	# here rather than latched at each drop site, because three places latching
	# the same fact is three places to forget it.
	sim.drop_from = player.cell()
	# The carried cat rides in front of her, turning as she turns. Driven from
	# here because the sim does not know where the player is standing.
	if sim.carried_cat != null:
		sim.carry_at(player.position, Vector2(player.facing))
		player.carried_cat_pos = sim.carried_cat.pos
		player.carried_cat_heading = sim.carried_cat.heading
		player.carried_cat_rarity = sim.carried_cat.rarity
	if state == State.PLAY:
		autosave_elapsed += delta
		if autosave_elapsed >= AUTOSAVE_INTERVAL:
			autosave_elapsed = 0.0
			save_game(false)
	if shake > 0.0:
		shake = maxf(0.0, shake - SHAKE_DECAY * delta)
		camera.offset = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	else:
		camera.offset = Vector2.ZERO

	match state:
		State.PLAY: _process_play(delta)
		State.TITLE: pass
		State.OPENING: _process_cutscene(delta)
		State.NIGHTFALL: _process_nightfall(delta)
		State.DAYBREAK: _process_daybreak(delta)
		State.SETTINGS: pass
		State.GAMEOVER: _process_gameover(delta)

	# After the state machine, not before it. These two read the state, and
	# setting them first means they describe the frame that has just gone rather
	# than the one about to be drawn: on the frame the sequence steps from DAWN
	# to SPILL, the door opens on an empty doorstep because she was still being
	# hidden by the phase that ended a few lines ago. One frame, and a playtest
	# screenshot landed on it.
	#
	# The title is a hero shot: no player, no placement ghost, nothing that reads
	# as leftover debug UI in the one frame that sells the game.
	# Opening settings from the title must not spoil the hero shot, so visibility
	# follows the screen the panel was opened over rather than the panel itself.
	var showing: int = state_before_settings if state == State.SETTINGS else state
	var in_run: bool = showing != State.TITLE and showing != State.OPENING
	# Hidden while the hut is seen from outside -- but at dawn the room is open
	# and she is in it, in bed, and a morning that begins with her missing and
	# ends with her standing is a teleport (Quality Pass 01).
	player.visible = in_run and (not indoors() or (state == State.DAYBREAK and room_open))
	machine_layer.show_preview = state == State.PLAY and sim.base_placed
	# Ports show while they are the question: gun up, or one machine's window open.
	machine_layer.port_view = MachineLayer.PORTS_HIDDEN
	if state == State.PLAY and machine_menu_open:
		machine_layer.port_view = MachineLayer.PORTS_ONE
		var open_machine: Sim.Machine = sim.machine_at(machine_menu_cell)
		machine_layer.port_cell = open_machine.cell if open_machine != null else Sim.NONE
	elif state == State.PLAY and holding_build_gun():
		machine_layer.port_view = MachineLayer.PORTS_ALL

## What the frame sounds like, in one call to the audio manager.
##
## This function's whole job is the two numbers the manager cannot know -- how
## cold she is and how late it is -- plus the name of the screen. Which score
## plays, whether the beds are running at all and what a shut door does to them
## are the manager's, next to the table that says what is true in each place.
func _update_ambience(delta: float) -> void:
	var exposure: float = 0.0
	# The night sequence is where the cold stops, so the sound stops with it.
	#
	# The bed was read off her warmth alone, and she walks into the hut at
	# whatever she made it home on -- which is the lowest it gets all day. So the
	# cold was loudest at the exact moment she was finally safe.
	#
	# The whole sequence rather than `indoors()`, which is only the two phases the
	# door is actually shut in: the cats are still filing home during GATHER and
	# she is already inside for all of it.
	if not sleeping_state():
		exposure = clampf(1.0 - player.warmth / 100.0, 0.0, 1.0)
		if sim != null and not sim.is_warm(player.cell()):
			exposure = maxf(exposure, 0.45)
	# The ear is where she is. World sounds fade from here and are not played at
	# all out of earshot -- which is also what makes the factory fall silent in
	# the shelter, six hundred tiles from the fire. Her, not the camera: the
	# camera eases, and for the seconds after a door it is still somewhere
	# between the room and the fire.
	audio.set("listener", player.position)
	var inside: int = 0
	if sim != null and zone() == Zone.HOME:
		for cat: Sim.Cat in sim.cats:
			if Defs.in_room(Grid.cell_at(cat.pos)):
				inside += 1
	audio.set("cats_inside", inside)
	# Whether the cold is taking her right now: out in the snow, off the fire's
	# ground, and her warmth lower than it was a frame ago. The one thing the
	# repeating chill asks (World Visual Pass 01) -- climbing warmth, the hut,
	# sleep and a paused game all answer no.
	var cooling: bool = state == State.PLAY and not sleeping_state() and sim != null \
		and Zone.freezes(zone()) and not sim.is_warm(player.cell()) \
		and player.warmth < last_warmth - 0.0001
	last_warmth = player.warmth
	audio.call("apply", screen_name(), zone(), exposure, day_fraction(), delta, cooling)
	_update_work_sounds(delta)

## The factory's continuous sounds: every cat at work taps now and then, and a
## running generator hums. What is heard of them -- the nearest few, faded by
## distance, nothing from the shelter -- is the audio manager's to decide.
func _update_work_sounds(delta: float) -> void:
	var working: Dictionary = {}
	var humming: Array = []
	if sim != null and Zone.has_world(zone()) and state != State.TITLE and state != State.OPENING:
		for cat: Sim.Cat in sim.cats:
			if cat.state == Defs.CAT_WORKING:
				working[cat.get_instance_id()] = cat.pos
		for cell: Vector2i in sim.machines:
			var machine: Sim.Machine = sim.machines[cell]
			if machine.type == Defs.M_GENERATOR and machine.operated:
				humming.append(sim.machine_centre_at(cell))
	audio.call("work", "cat_tap", working, delta)
	audio.call("set_emitters", "hum", humming, delta)

## What is being drawn, as a name the audio manager can look up. Settings is not
## a screen of its own here: it is drawn over whatever it was opened from, and it
## should sound like it too.
func screen_name() -> String:
	var showing: int = state_before_settings if state == State.SETTINGS else state
	match showing:
		State.TITLE: return "title"
		State.OPENING: return "opening"
		State.GAMEOVER: return "gameover"
		State.NIGHTFALL, State.DAYBREAK: return "night"
	return "play"

## Slots, not one file. A single save meant every session overwrote the last one
## and a bad decision was permanent; three is enough to keep a known-good run
## while trying something.
##
## Slot 0 is the autosave, so the timed write can never land on a slot the player
## put something in deliberately. clear_save() still empties every slot, because
## the thing it exists for -- 처음부터 -- means all of it.
##
## Thirty of them plus the autosave. More than fit on a card, so the list
## scrolls; the cost of an unused slot is a file that was never written, which is
## nothing.
const SAVE_SLOTS := 31
## Renamed with the game (2026-08-14). Saves written before that are not
## reachable anyway: Godot derives the user data directory from
## `config/name`, so changing "Motorio: One Shot" to "Motorio" moves the whole
## directory regardless of what the files inside are called. The schema check on
## load is what makes that safe -- an unrecognised file starts a new run rather
## than half-restoring one.
const SAVE_PATH := "user://motorio_save.cfg"
## Nine as of 1.0.34, because iron changed the world rather than the file.
##
## `ore` is not saved -- `load_game` calls `sim.setup(seed)` and regenerates it,
## then puts the player's machines back on top. Adding a third ore therefore
## rewrites the ground under a run in progress: a belt laid at 21 cells, a
## frozen cat, a piece of wreck can all end up standing on a seam that did not
## exist when they were placed, which is a state the generator itself would
## never produce. The schema check is the mechanism this repository already has
## for exactly that, and it is what the number moved for when iron was *removed*
## at id 5 a version ago.
# 10 (2026-09-01): the golden-path rework. One kit search instead of two, the
# shelter and the tools made at the fire, and -- over the next phases -- the
# copper, debris and iron rings moving. A save from before answers old
# questions; the schema check turns it into a safe new game.
# 12 (2026-09-26): Grid v2. Every cell coordinate in the file is on a lattice
# twice as fine, the base and the hut are footprints many cells across, and the
# seams are generated on the new lattice. An 11 is never read as a 12 and never
# overwritten: it is copied aside first (`backup_old_save`) and migrated
# (`SaveMigration`).
# 13 (2026-09-28): ore nodes. A seam is two cells by two, generated per node, so
# the ground under a running save can differ; a 12 is copied aside and settled
# (`SaveMigration.settle_nodes`) rather than thrown away.
const SAVE_SCHEMA := 13
const SaveMigration := preload("res://scripts/SaveMigration.gd")
## What the last load of an older save did to it, for the one line the player is
## told and for the tests that check it. Empty when nothing was migrated.
var migration_report: Dictionary = {}

## Where a save written under another schema is kept before anything can write
## over it. One per slot and schema, never overwritten once made.
static func backup_path(slot: int, schema: int) -> String:
	return slot_path(slot).trim_suffix(".cfg") + "_v%d.bak.cfg" % schema

## Copies a slot aside if it holds a save from another schema. Returns the
## backup's path, or "" when there was nothing to keep. A save is somebody's run:
## a schema change used to mean the next autosave wrote straight over it.
func backup_old_save(slot: int = 0) -> String:
	var config := ConfigFile.new()
	if config.load(slot_path(slot)) != OK:
		return ""
	var schema: int = int(config.get_value("motorio", "schema", -1))
	if schema == SAVE_SCHEMA:
		return ""
	var path: String = backup_path(slot, schema)
	if not FileAccess.file_exists(path):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(slot_path(slot)),
			ProjectSettings.globalize_path(path))
	return path

static func slot_path(slot: int) -> String:
	return SAVE_PATH if slot <= 0 else "user://motorio_save_%d.cfg" % slot
const AUTOSAVE_INTERVAL := 30.0

func _process_play(delta: float) -> void:
	# Coming to in the snow. Nothing else runs -- no cold, no clock, no prompt --
	# until she is on her feet: the moment is hers.
	if waking():
		_update_wake(delta)
		return
	# The world decides what may be touched, and a torch in her hand is half of
	# that answer. It is set here because the world does not know what she is
	# holding and this is the one place that knows both.
	sim.torch_lit = holding_torch()
	_update_footsteps()
	# Where Grim has been is what the map is allowed to show. Marked from here
	# rather than inside the character, because the character does not know about
	# the world and this is the one place that has both.
	sim.mark_explored(sim.cell_of(player.position), Defs.SIGHT_RADIUS)
	sim.walked += Grid.tiles(player.velocity.length() * delta)
	if player.velocity.length() > PlayerActor.SPEED * 1.2:
		sim.learn("RUN")
	player.prompt = active_prompt()
	player.main_keys = prompt_keys(player.prompt)
	# The clock is held until the opening is over. Thirteen minutes of tutorial
	# is four days at this length: the summary card would interrupt it four
	# times, and the first night would arrive at 3:00 -- before there is anywhere
	# to sleep, which is the thing the second mission is about.
	if mission == Mission.DONE and Zone.clock_runs(zone()):
		time_left = maxf(0.0, time_left - delta)
	sim.tick(delta)
	_update_craft(delta)
	if sim.shelter_placed and shelter_age < 999.0:
		shelter_age += delta
	_update_nibbles(delta)
	_update_gacha(delta)
	_collect_and_adopt()
	_update_warmth(delta)
	_update_kit_search(delta)
	_update_miner_unlock()
	_update_room(delta)
	_update_sign_label(delta)
	_update_debris(delta)
	_update_thaw(delta)
	_update_torch(delta)
	_update_torch_light()
	_update_preview()
	# The one line in the game that tells her where to go, said to someone who is
	# already there. It is not spent, only held: the flag stays down until she is
	# out under the sky again, which is the only place the sentence means
	# anything.
	if not night_warned and is_night() and Zone.darkens(zone()):
		night_warned = true
		_notify("해가 진다.  숙소로 돌아가야 한다.", Defs.COL_DANGER)
		audio.call("play", "alarm")
	# Night sends the crew home even for a player who stays out to watch it, and
	# morning sends them back to their posts. What keeps running is what runs on
	# the grid -- night is when powered automation earns its keep.
	if mission == Mission.DONE and Zone.has_world(zone()):
		if is_night() and not night_rest_sent:
			night_rest_sent = true
			sim.rest_cats()
		elif not is_night() and night_rest_sent:
			night_rest_sent = false
			sim.rouse_cats()
	# Running out of night entirely means the cats come and get you.
	if mission == Mission.DONE and time_left <= 0.0:
		_carried_home()
	_advance_mission()
	# After both mission systems have moved, so a quest that opened and
	# finished on the same frame is still stamped and still gets its tick.
	_update_quest_log(delta)

## Crates are picked up simply by walking over them, and carrying three to the
## shelter adopts a cat. No extra verb to learn.
## Picked up simply by walking over it. Announced with the running stock so the
## player learns that loose items and the base ledger are the same thing.
func _collect_ground() -> void:
	# The tile she is on, and then the belt running under her feet. A belt's
	# cargo used to slide past untouched, which is the one place in this game
	# where something she can see and stand on cannot be taken.
	# What fell out of the case first: it is on the same tiles and it is the one
	# thing in the opening the player is meant to walk into.
	if not Zone.has_world(zone()):
		# There is no ore under floorboards -- but there is under the world cells
		# the room happens to sit on, because rock is procedural and exists
		# everywhere. Six hundred cells from the fire nothing is reachable, so
		# every step across her own floor answered "frozen to the ground", with
		# the sound and the log line, once every three seconds.
		return
	# The ground she is standing on is a tile of it, the size a cell was: what
	# lies anywhere on those cells is underfoot.
	var underfoot: Array[Vector2i] = Grid.near_block(player.position)
	for here: Vector2i in underfoot:
		if _frozen_out_there(here):
			_say_frozen(here)
			return
	for here: Vector2i in underfoot:
		var drop: int = sim.collect_drop(here)
		if drop >= 0:
			_announce_drop(drop)
			return
	var item_type: int = -1
	for here: Vector2i in underfoot:
		item_type = sim.collect_ground_at(here)
		if item_type >= 0:
			break
	# A belt only under her own feet: lines run side by side a cell apart, and
	# walking along one must not empty the next.
	if item_type < 0:
		item_type = sim.collect_belt_at(player.cell())
	if item_type < 0:
		return
	var held: int = int(sim.stock.get(item_type, 0))
	fx.popup(player.position + Vector2(0, -22),
		"%s %d" % [Defs.ITEM_NAMES[item_type], held], Defs.ITEM_COLORS[item_type], true)
	fx.ring(player.position, Defs.ITEM_COLORS[item_type], Defs.RING_SMALL)
	audio.call("play", "deliver")
	_announce_unlocks(sim.note_resource_seen(item_type))

## Picking up one of the things from the case.
##
## This is where the player learns what each of them is, so it is said once,
## plainly, with what to do next -- and only for the two that are tools, because
## a kit in her arms already says what it wants through the objective card.
func _announce_drop(kind: int) -> void:
	fx.ring(player.position, Defs.COL_CORE, Defs.RING_MEDIUM)
	fx.burst(player.position, Defs.COL_CORE, 12)
	audio.call("play", "confirm")
	match kind:
		Sim.DROP_KIT_BASE:
			_notify("긴급기지키트를 들었다.", Defs.COL_CORE)
		Sim.DROP_KIT_SHELTER:
			_notify("긴급숙소키트를 들었다.", Defs.COL_CORE)
		Sim.DROP_FOOD_BIN:
			_notify("사료 상자를 들었다.", Defs.COL_CORE)
		Sim.DROP_GUN:
			_notify("건물건설총  ·  2번", Defs.COL_CORE)
		Sim.DROP_PICKAXE:
			_notify("곡괭이  ·  1번", Defs.COL_CORE)
			pickaxe_hint_until = Defs.PICKAXE_HINT_SECONDS

## A new machine appearing in the hotbar is a real milestone, so it gets the
## banner and the confirm sting rather than a silent slot.
##
## One line and a small ring (Quality Pass 01). It was a banner with an
## exclamation mark, the milestone ring, a burst and the milestone shake -- the
## screen celebrating over the player. The build list's NEW mark is where the
## new machine is actually found.
func _announce_unlocks(opened: Array[int]) -> void:
	for type: int in opened:
		_notify("새 설계  ·  %s" % Defs.MACHINE_NAMES[type], Defs.COL_CORE, UNLOCK_MESSAGE_LIFE)
		fx.ring(player.position, Defs.COL_CORE, Defs.RING_MEDIUM)
		audio.call("play", "finish")

## Working a seam by hand. Held rather than tapped, so the player feels the ten
## seconds they are about to automate away.
## A bite from whoever is at the bowl. One sound however many cats are eating --
## the voice pool would happily play four at once and the result is not four cats
## eating, it is a noise.
func _update_nibbles(delta: float) -> void:
	var eating := false
	for cat: Sim.Cat in sim.cats:
		if cat.state == Defs.CAT_EATING:
			eating = true
			break
	if not eating:
		nibble_timer = 0.0
		return
	nibble_timer -= delta
	if nibble_timer > 0.0:
		return
	nibble_timer = NIBBLE_INTERVAL * randf_range(0.85, 1.25)
	audio.call("play", "nibble", 0.18)

## --- What her hands meet (Grid v2) --------------------------------------------
## A cell is half a tile since Grid v2, and "the cell in front of her" would have
## halved every reach in the game. What she can touch is the probe instead --
## `Grid.probe`, as deep and as wide as the old front cell -- and the thing she
## is facing is the nearest cell of it that has something on it.

## Whether there is anything on a cell her hands could mean.
func _has_something(cell: Vector2i) -> bool:
	return sim.machine_at(cell) != null or sim.has_ore(cell) \
		or sim.frozen_key(cell) != Sim.NONE or sim.debris_key(cell) != Sim.NONE \
		or sim.is_sign(cell) or sim.is_kit(cell) or sim.in_shelter(cell) \
		or sim.in_food_bin(cell) or sim.cat_on(cell) != null or sim.ground.has(cell) \
		or sim.drops.has(cell) or sim.village_piece(cell) >= 0 or sim.has_rock(cell) \
		or sim.shards.has(cell)

## The cell Z acts on: the nearest cell ahead with something on it, or simply
## the next cell over when there is nothing there.
func target_cell() -> Vector2i:
	var cells: Array[Vector2i] = player.reach_cells()
	for cell: Vector2i in cells:
		if _has_something(cell):
			return cell
	return cells[0] if not cells.is_empty() else player.facing_cell()

## The first cell ahead a predicate says yes to, or NONE.
func _reach_find(test: Callable) -> Vector2i:
	for cell: Vector2i in player.reach_cells():
		if test.call(cell):
			return cell
	return Sim.NONE

## The cells under her body, which nothing may be built on.
##
## Two pixels inside the collision box. Her box is eighteen pixels and a cell
## sixteen, so standing centred in the cell beside a footprint puts one pixel of
## her over its edge -- and a refusal for a pixel is a refusal for nothing: the
## mover lets a body out of a structure it overlaps.
func body_cells() -> Array[Vector2i]:
	var r: float = Defs.PLAYER_RADIUS - 2.0
	var low: Vector2i = Grid.cell_at(player.position - Vector2(r, r))
	var high: Vector2i = Grid.cell_at(player.position + Vector2(r, r))
	var out: Array[Vector2i] = []
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			out.append(Vector2i(x, y))
	return out

## Where a building of this size goes if she puts it down now: in front of her,
## near edge on the next cell. Returns the anchor for a footprint with the
## default anchor rule.
func ahead_anchor(size: Vector2i) -> Vector2i:
	var rect: Rect2i = Grid.ahead(player.position, player.facing, size)
	return rect.position + Grid.default_anchor(size)

## Where the gun would put a machine of `type`: its anchor cell.
##
## A mining post goes on a seam -- its anchor *is* the seam (ORE_ANCHOR) -- so it
## is aimed at the nearest seam ahead whose footprint would not land on her. Any
## other machine is laid down in front of her like anything she carries.
func build_anchor(type: int) -> Vector2i:
	if Defs.machine_mines(type):
		var post: Vector2i = _post_target(type)
		if post != Sim.NONE:
			return post
	var size: Vector2i = Grid.rotated(Defs.machine_size(type), build_dir)
	var rect: Rect2i = Grid.ahead(player.position, player.facing, size)
	var local: Vector2i = Defs.machine_anchor(type)
	if local == Grid.AUTO:
		return rect.position + Grid.default_anchor(size)
	return rect.position + Grid.rotate_local(local, Defs.machine_size(type), build_dir)

## The node a mining post would be put on: the one she is facing -- the first
## node the probe meets, whichever of its cells -- as its origin, which is where
## a post over it is anchored. NONE when there is none in reach.
##
## Never the next one along. When a four by four post round a seam would have
## landed on her, this used to walk on down the probe to the first seam whose
## post would not -- in a field laid out a post apart, the seam *behind* the one
## she was facing, and there usually heat stone. So she faced copper and built
## on heat stone, and "the copper post puts out heat stone" was a post honestly
## mining the node it stood on (World Visual Pass 01). The probe meets at most
## one node (they stand two cells apart), and a post that would land on her is
## shown on that node, red, until she steps back.
func _post_target(_type: int) -> Vector2i:
	for probed: Vector2i in Grid.probe(player.position, player.facing, Grid.SCALE + 1):
		var node: Vector2i = sim.ore_origin_at(probed)
		if node != Sim.NONE:
			return node
	return Sim.NONE

## Where a swing at this cell lands on screen: the middle of the node for a seam
## (the node is the thing, whichever quarter she aimed at), the cell otherwise.
func _swing_centre(cell: Vector2i) -> Vector2:
	return sim.ore_centre(cell) if sim.has_ore(cell) else sim.cell_centre(cell)

## Which seam a swing lands on: the one being faced, or the one underfoot.
##
## Ore used to be solid, so walking into a seam stopped you against it and left
## you facing it -- "face a seam and hold Z" described what happened by itself.
## It is terrain now and you walk onto it instead, which put the first thing the
## game asks for out of reach: press W at the starting seam and you are standing
## on it, facing the empty tile beyond. Thirteen seconds of holding Z did
## nothing, and the objective card sat there repeating the instruction.
##
## Facing still wins, so a player standing on one seam can deliberately mine the
## next one over.
func _hand_target() -> Vector2i:
	var facing: Vector2i = _reach_find(func(cell: Vector2i) -> bool:
		return sim.can_hand_mine(cell))
	if facing != Sim.NONE:
		return facing
	# Underfoot: any cell of the ground she is standing on -- unless she is
	# looking at another node. Standing on the edge of a heat stone node with a
	# copper node three cells ahead, the copper is out of reach and this used to
	# swing at the heat stone under her: she faced copper, held Z and got heat
	# stone ("copper ore gives heat stone", Factory Interaction Pass 01; 571 of
	# 25,000 copper-facing stances in six worlds). A node she is looking at is the
	# one she means; out of reach, the answer is to step closer, not a different
	# node.
	var looking_at: Vector2i = _node_in_view()
	for cell: Vector2i in Grid.near_block(player.position):
		if sim.can_hand_mine(cell):
			var under: Vector2i = sim.ore_origin_at(cell)
			if looking_at != Sim.NONE and under != looking_at:
				return Sim.NONE
			return cell
	return player.cell()

## How far ahead she can be said to be looking at a node, in cells: past her
## reach, up to where a node reads as "the one in front of her".
const NODE_VIEW_CELLS := 6

## The node she is looking at along her facing, near enough to mean it, or NONE.
func _node_in_view() -> Vector2i:
	for cell: Vector2i in Grid.probe(player.position, player.facing, NODE_VIEW_CELLS):
		var node: Vector2i = sim.ore_origin_at(cell)
		if node != Sim.NONE:
			return node
	return Sim.NONE

## A boot landing, on the frames where the drawing puts one down.
##
## Fired on the frame changing rather than on a timer: the cadence has to be the
## legs', and a timer drifts against them the moment the run plays at fourteen
## frames a second instead of ten. Indoors and out of play are silent -- she is
## not on the snow then.
func _update_footsteps() -> void:
	var frame: int = player.step_frame
	if state != State.PLAY or indoors() or frame < 0:
		last_step_frame = -1
		return
	if frame == last_step_frame:
		return
	last_step_frame = frame
	if frame in PlayerActor.STEP_FRAMES:
		audio.call("play", "step_run" if player.step_running else "step")

func _update_hand_mining(delta: float) -> void:
	if state != State.PLAY or player.locked or sim.hands_full():
		sim.cancel_hand_mine()
		player.mining = 0.0
		last_mine_frame = -1
		return
	# Asked in this order: finding what she is aiming at looks through the ground
	# ahead of her, and there is no need to look while she is not swinging.
	var facing: Vector2i = _hand_target() if holding_pickaxe() and mine_held else Sim.NONE
	if facing == Sim.NONE or not sim.can_hand_mine(facing):
		sim.cancel_hand_mine()
		player.mining = 0.0
		last_mine_frame = -1
		return
	mine_swung = true
	# Steel on stone, once per swing, on the frame the head reaches the ground.
	var frame: int = int(player.mine_frame)
	if frame == PlayerActor.MINE_IMPACT_FRAME and last_mine_frame != frame:
		audio.call("play", "pick")
		var kind: int = sim.ore_type_at(facing)
		fx.burst(_swing_centre(facing), Defs.ITEM_COLORS[kind] if kind >= 0 else Defs.ITEM_COLORS[Defs.ITEM_STONE], 3)
	last_mine_frame = frame
	var produced: int = sim.hand_mine(facing, delta)
	player.mining = sim.hand_fraction()
	if produced < 0:
		return
	# Drops at the player's feet rather than into an invisible pocket, so the
	# thing they made is a thing in the world that a cat can come and fetch.
	var at: Vector2i = player.cell()
	if not sim.drop_item(at, produced):
		at = facing + (facing - player.cell())
		if not sim.drop_item(at, produced):
			sim.stock[produced] = int(sim.stock.get(produced, 0)) + 1
	var spot: Vector2 = _swing_centre(facing)
	fx.popup(spot + Vector2(0, -18),
		"+1 %s" % Defs.ITEM_NAMES[produced], Defs.ITEM_COLORS[produced], true)
	fx.burst(spot, Defs.ITEM_COLORS[produced], 9)
	fx.ring(spot, Defs.ITEM_COLORS[produced], Defs.RING_SMALL)
	audio.call("play", "build")
	shake = maxf(shake, Defs.FX_SMALL)
	_announce_unlocks(sim.note_resource_seen(produced))

func _collect_and_adopt() -> void:
	_collect_ground()
	_collect_shard()

## Crystal, off the snow. Announced with the running total because there is a
## fixed number of these in the world and no way to make more: the number in her
## pack is the only thing that says how much of the energy line is left.
func _collect_shard() -> void:
	var found := false
	for here: Vector2i in Grid.near_block(player.position):
		if sim.collect_shard_at(here):
			found = true
			break
	if not found:
		return
	var held: int = int(sim.stock.get(Defs.ITEM_CRYSTAL, 0))
	fx.popup(player.position + Vector2(0, -22),
		"%s %d" % [Defs.ITEM_NAMES[Defs.ITEM_CRYSTAL], held],
		Defs.ITEM_COLORS[Defs.ITEM_CRYSTAL], true)
	fx.ring(player.position, Defs.ITEM_COLORS[Defs.ITEM_CRYSTAL], Defs.RING_MEDIUM)
	fx.burst(player.position, Defs.ITEM_COLORS[Defs.ITEM_CRYSTAL], 9)
	audio.call("play", "alloy")
	_announce_unlocks(sim.note_resource_seen(Defs.ITEM_CRYSTAL))

## Whether any ice near the core is on its way out. Read by the objective card,
## which is why it asks the simulation rather than remembering a flag: a cat put
## down and picked up again has to stop counting.
## "기지 업그레이드 03  ·  열석 15" -- the step the fire is working towards and
## the number of stones it is short by. No verb, no key, no route.
##
## Counted in heat stones because that is what the player is carrying, and heat
## rather than stones is the thing the base actually measures: an energy crystal
## is worth the same and the sum has to include it.
## How far the fire is from its next step, in heat stones.
##
## Counted from the start of this step rather than from the start of the run, and
## shown as have-of-need rather than as what is missing: a number that ticks down
## says how much is left, a number that fills says how far you have come, and one
## of those is worth carrying another stone for.
##
## Returns an empty array at the top, where there is no next step to count to.
## The fire's have/need, for the window row: stones in the pack against stones
## the next rung wants. `upgrade_progress` below is the other pair -- stones
## already *in* the fire against the rung -- and the window shows this one
## because the question at the window is "can I pay".
func fuel_progress() -> Array[int]:
	return [int(sim.stock.get(Defs.ITEM_HEATSTONE, 0)), sim.stones_to_next()]

func upgrade_progress() -> Array[int]:
	var out: Array[int] = []
	var next_level: Dictionary = Defs.next_base_level(sim.stones_in)
	if next_level.is_empty():
		return out
	var floor_stones: int = int(Defs.BASE_LEVELS[sim.base_level]["stones"])
	out.append(sim.stones_in - floor_stones)
	out.append(int(next_level["stones"]) - floor_stones)
	return out

## --- The quest list ---------------------------------------------------------
## One read model over the three mission systems, and the only thing any UI asks.
##
## The Q window, the line under the resource ledger and the completion tick all
## read `quests()`. They used to have nowhere to read from: the opening's state
## was an enum nobody could enumerate, the tracked rungs were a latch pair, and
## the "0/3" the player saw was recomputed inline in the HUD from `sim` rather
## than from `fuel_progress()` -- two copies of one number, one of them drawn.
##
## Nothing here stores progress. Every field is derived on the call, so a quest
## cannot disagree with the world that produced it.
const QUEST_LOCKED := 0
const QUEST_ACTIVE := 1
const QUEST_DONE := 2

## When each quest finished, as a counter rather than a clock: the window lists
## completions in the order they happened, and a wall clock would need a schema
## and would read wrong across a reload anyway. Saved with a default, so an older
## save loads with its finished quests simply unordered.
var quests_at: Dictionary = {}
var quest_order := 0
## The tick that holds the quest line for a breath when one finishes, so the
## next quest does not simply appear in its place with nothing having happened.
## Two seconds, then the line goes back to whatever is open. Not saved -- it is
## a two-second animation, and a save that restores one is a save carrying a
## frame of UI.
var quest_done_flash: float = 0.0
var quest_done_title: String = ""

func quests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in Defs.QUESTS:
		var state: int = _quest_state(row)
		if state == QUEST_LOCKED:
			continue
		var id: String = String(row["id"])
		var span: Array[int] = _quest_progress(id)
		out.append({
			"id": id,
			"title": _quest_title(row, state),
			"state": state,
			"current": span[0] if span.size() == 2 else 0,
			"target": span[1] if span.size() == 2 else 0,
			"order": int(quests_at.get(id, 0)),
		})
	return out

func active_quests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in quests():
		if int(row["state"]) == QUEST_ACTIVE:
			out.append(row)
	return out

## Finished, most recent first -- a list read top-down should open on the thing
## that just happened.
func done_quests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in quests():
		if int(row["state"]) == QUEST_DONE:
			out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["order"]) > int(b["order"]))
	return out

## Where this row's state is read from. No third answer: a quest is either the
## opening's enum or the latch pair, and the table says which.
func _quest_state(row: Dictionary) -> int:
	match int(row["src"]):
		Defs.QUEST_SRC_OPENING:
			var step: int = int(row["step"])
			if mission > step:
				return QUEST_DONE
			return QUEST_ACTIVE if mission == step else QUEST_LOCKED
		Defs.QUEST_SRC_TRACKED:
			var id: String = String(row["id"])
			if bool(missions_done.get(id, false)):
				return QUEST_DONE
			return QUEST_ACTIVE if bool(missions_open.get(id, false)) else QUEST_LOCKED
	return QUEST_LOCKED

## The sentence, taken from wherever it already lives rather than written again.
## A finished quest speaks in the past tense, because a checklist of things still
## phrased as instructions reads as work outstanding.
func _quest_title(row: Dictionary, state: int) -> String:
	if state == QUEST_DONE:
		return String(row.get("done", ""))
	if int(row["src"]) == Defs.QUEST_SRC_OPENING:
		return Defs.mission_line(String(row["line"]))
	return String(Defs.mission_row(String(row["id"])).get("line", String(row["id"])))

## How far along, as have/need, or an empty array when the quest has no count.
##
## One arm per quest, like every other condition table in this file. BASE2 reads
## `upgrade_progress()`, which has been sitting here correct and unread since it
## was written -- the number on screen was a second, inline copy.
func _quest_progress(id: String) -> Array[int]:
	match id:
		"BASE2": return upgrade_progress()
	return [] as Array[int]

## Stamps the order a quest finished in. Called from the two places that can
## finish one, so the window's ordering cannot drift from the state.
func _note_quest_done(id: String) -> void:
	if quests_at.has(id):
		return
	quest_order += 1
	quests_at[id] = quest_order

## Run once a frame, after the two systems have moved. Cheap: three rows.
func _update_quest_log(delta: float = 0.0) -> void:
	if quest_done_flash > 0.0:
		quest_done_flash = maxf(0.0, quest_done_flash - delta)
	for row: Dictionary in Defs.QUESTS:
		if _quest_state(row) != QUEST_DONE:
			continue
		var id: String = String(row["id"])
		if quests_at.has(id):
			continue
		_note_quest_done(id)
		# The tick reuses the line the quest was already on rather than a popup
		# in the middle of the screen. The whole point of this corner is that it
		# is read by glancing, and a banner is a thing that has to be waited out.
		quest_done_flash = Defs.QUEST_FLASH_SECONDS
		quest_done_title = _quest_title(row, QUEST_DONE)

## --- The three tracks -------------------------------------------------------
## Which rungs have appeared, and which are behind us. Both are saved: a mission
## that reopened on load would tell a player who has ten cats to go and look for
## life on the planet.
var missions_open: Dictionary = {}
var missions_done: Dictionary = {}
## The first time a frozen cat is inside the light. Latched rather than asked
## every frame, because the cat it refers to may be picked up and carried away --
## and "you have seen one" does not become false again.
var frozen_seen := false

## Whether a rung is ready to appear. One `match`, so a condition cannot be
## written twice and drift; this repository has a record of a rule spread across
## nine handlers with six of them missing it.
## How long the shelter has stood. The board's first rung waits out a short
## breath of freedom after it -- the canonical order is build, look around, and
## *then* the thought -- and `finish_tutorial` fast-forwards it, because a world
## that starts past the opening is past the pause too.
var shelter_age: float = 0.0

func _mission_ready(id: String) -> bool:
	match id:
		"BASE2": return sim.shelter_placed and shelter_age >= Defs.THOUGHT_DELAY
	return false

## And whether it is behind us.
func _mission_finished(id: String) -> bool:
	match id:
		"BASE2": return sim.base_level >= 1
	return false

## Whether the fire wears a "!": its window is holding something she has never
## had in front of her.
##
## Two kinds of thing can be in there -- the thought that opens the ladder, and
## a recipe that was not on the list the last time she looked -- and both are
## answered the same way, by opening the window, because that is where the
## answer is. So there is one ledger and one rule rather than a flag per kind: a
## new craft row needs no code here to raise the "!", which is the whole point.
##
## Without it the fire grew a shelter kit, then a pickaxe, then a torch, and
## said nothing about any of them. A recipe nobody knows they have is a recipe
## that does not exist.
var base_seen: Dictionary = {}

## What the window is holding right now, by id.
func base_offers() -> Array[String]:
	var out: Array[String] = []
	if not sim.base_placed:
		return out
	if sim.base_level < 1 and bool(missions_open.get("BASE2", false)) \
			and not bool(missions_done.get("BASE2", false)):
		out.append("thought")
	for row: Dictionary in base_rows():
		if String(row["kind"]) == "craft":
			out.append(String(Defs.BASE_CRAFTS[int(row["craft"])]["id"]))
	return out

func base_alert() -> bool:
	for id: String in base_offers():
		if not base_seen.has(id):
			return true
	return false

## Everything on the list right now counts as looked at. Called when the window
## opens, so the "!" is answered by the act that answers it.
func mark_base_seen() -> void:
	for id: String in base_offers():
		base_seen[id] = true

## Run once a frame. Opens what is ready and closes what is done, in that order,
## so a rung whose conditions are both true at once still appears before it is
## struck through -- a mission the player never saw is a mission that may as well
## not have existed.
func _update_missions() -> void:
	# Held while she is inside. Every objective is a thing to do out on the
	# plateau, and a new one announced over a dark room is a banner nobody reads:
	# it is drawn under a fade she is asleep behind. Nothing is lost -- the board
	# opens the rung on the first frame she is back out in it.
	if not Zone.has_world(zone()):
		return
	if not frozen_seen:
		frozen_seen = sim.frozen_in_warmth()
	for row: Dictionary in Defs.MISSIONS:
		var id: String = String(row["id"])
		if bool(missions_done.get(id, false)):
			continue
		if not bool(missions_open.get(id, false)):
			if not _mission_ready(id):
				continue
			missions_open[id] = true
			# The line itself, not its track: "기지" in front of a thought is a
			# filing label, and the feed is read at a glance.
			_notify("새 임무 · %s" % String(row["line"]), Defs.COL_CORE)
			audio.call("play", "confirm")
			continue
		if _mission_finished(id):
			missions_done[id] = true
			_notify("임무 완료 · %s" % String(row["line"]), Defs.COL_BELT_RIM)
			audio.call("play", "finish")

## What the card shows: every open rung, in track order.
func open_missions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in Defs.MISSIONS:
		var id: String = String(row["id"])
		if bool(missions_open.get(id, false)) and not bool(missions_done.get(id, false)):
			out.append(row)
	return out

func _thawing_nearby() -> bool:
	for cell: Vector2i in sim.frozen_cats:
		if sim.can_thaw(cell):
			return true
	return false

## How long the pickaxe points at a seam after she picks it up.
##
## Long enough to walk there, short enough that it is not a permanent marker on
## one arbitrary tile.
var pickaxe_hint_until: float = 0.0
## The base's level when the current deposit began, so the signals it raises can
## tell a deposit that grew the fire from one that did not.
var _deposit_level_before: int = 0
## Whether this run has heard its first cat go to work. Not saved: a loaded run
## has long since had its first automation.
var _first_work_heard: bool = false

## Which seam it is pointing at, or a sentinel. The nearest one to her when the
## tool arrives: pointing at a seam she cannot see is pointing at nothing.
func pickaxe_hint_cell() -> Vector2i:
	if pickaxe_hint_until <= 0.0:
		return Vector2i(9999, 9999)
	var best := Vector2i(9999, 9999)
	var closest: float = 1e20
	for cell: Vector2i in sim.ore_nodes:
		if int(sim.ore_nodes[cell]) != Defs.ITEM_HEATSTONE:
			continue
		var distance: float = sim.ore_centre(cell).distance_to(player.position)
		if distance < closest:
			closest = distance
			best = cell
	return best

## The moment the ice finishes. The rest of the game announces things with a
## line of text; this one gets the ring, the shake and a voice, because it is the
## first cat and the design calls it the most expensive three seconds in the
## game. The camera move and the music change that belong with it are still to
## come -- this is the mechanism, not yet the whole scene.
## The base going up a step. This is the only thing that grows the circle now,
## so it is the moment the world gets bigger -- and it has to look like one.
## The fire growing a size (Quality Pass 01).
##
## It used to write "기지 N단계" over the fire, on top of "열석 +N" and "+N"
## from the same deposit -- three labels stacked in the middle of the screen for
## under a second, with two fanfares under them. Nothing of it could be read. Now
## the world says it: the fire swells and brightens, the heat's edge runs out to
## its new radius, the small level plate under the fire flashes to its new
## number, and the fire's own sound. One short line in the corner, for the record.
func _on_base_upgraded(_level: int, radius: float) -> void:
	var at: Vector2 = sim.core_centre()
	fx.ring(at, Defs.COL_CORE, Grid.px(radius))
	fx.burst(at, Defs.COL_CORE, 10)
	machine_layer.core_pulse = 1.0
	machine_layer.level_flash = 1.0
	shake = maxf(shake, Defs.FX_SMALL)
	audio.call("play_at", "level", at)
	_notify("불이 더 커졌다.", Defs.COL_CORE)
	# The gun does not come from here any more. The first copper opens its craft
	# row -- DISCOVER pays for AUTOMATE -- and `_update_craft` hands it over.

## A machine finished something. The first time the game makes a material rather
## than digging one is a milestone the size of the first belt, and it happens on
## a tile the player may not be looking at -- so it is said once, out loud, and
## after that it is a sound and a mark on the machine.
##
## Not persisted. Saying it again next session costs a line; keeping a flag in
## the save file for one sentence costs a schema.
var _said_produced: Dictionary = {}

func _on_recipe_produced(cell: Vector2i, item_type: int, amount: int) -> void:
	var at: Vector2 = sim.cell_centre(cell)
	fx.popup(at + Vector2(0, -20), "+%d %s" % [amount, Defs.ITEM_NAMES[item_type]],
		Defs.ITEM_COLORS[item_type], true)
	fx.ring(at, Defs.ITEM_COLORS[item_type], Defs.RING_SMALL)
	# A small piece of metal, at the machine. It was the two-note 'alloy' --
	# a reward sound -- for every plate, which is how a factory became a noise.
	audio.call("play_at", "clink", at)
	if not _said_produced.has(item_type):
		_said_produced[item_type] = true
		fx.burst(at, Defs.ITEM_COLORS[item_type], 12)
		shake = maxf(shake, Defs.FX_SMALL)
		# The particle is asked for, not written down. 철판 takes 을 and the next
		# thing this machine makes may not, and a fixed one is wrong for every
		# word it does not happen to fit.
		var made: String = String(Defs.ITEM_NAMES[item_type])
		_notify("%s%s 만들었다." % [made, Defs.object_of(made)], Defs.COL_CORE,
			UNLOCK_MESSAGE_LIFE)

## A cat put to work (Quality Pass 01). It used to be the build thunk -- the
## sound of a machine being placed -- for the moment an animal starts working.
## Now it is the cat's own first tap, a few sparks at the post, and, the first
## time in a run, the small reward: the first automation is the moment the game
## is about, and it was the quietest one in it.
func _cat_starts_work(at: Vector2) -> void:
	fx.ring(at, Defs.COL_CORE, 26.0)
	fx.burst(at, Defs.COL_BRASS, 8)
	audio.call("play_at", "cat_tap", at, 0.04)
	if not _first_work_heard:
		_first_work_heard = true
		fx.ring(at, Defs.COL_CORE, Defs.RING_LARGE)
		audio.call("play", "finish")

func _on_cat_thawed(total: int, at: Vector2) -> void:
	fx.popup(at + Vector2(0, -30), "먀?", Defs.COL_CAT_FACE, true)
	fx.ring(at, Defs.COL_CORE, Defs.RING_LARGE)
	fx.burst(at, Defs.COL_CAT_FACE, 14)
	# The ice letting go, as bits of it (Quality Pass 01).
	fx.burst(at, Defs.COL_ICE, 10)
	audio.call("play_at", "frost", at, 0.05)
	shake = maxf(shake, Defs.FX_SMALL)
	audio.call("play", "meow")
	# The first one is told what to do with it. After that the meow, the ring and
	# a cat standing where a block was are the whole message -- a running count
	# of the crew is a number the player can see by looking at the crew.
	if total == 1:
		_notify("고양이가 깨어났다.", Defs.COL_CORE)

## Which mission the run is on, recomputed from the world rather than advanced
## by whoever happened to do the thing. A flag set at the moment of an action is
## a flag that can be set twice, or missed when the action happens some other
## way -- and every one of these has more than one way to happen.
## Z held on the survival kit. A hold rather than a press because opening it is
## the first thing she does on this planet and it should take a moment -- and
## because the same key, held, is how everything else in this game is worked at.
func _update_kit_search(delta: float) -> void:
	if not _facing_kit() or not mine_held or player.locked:
		sim.kit_progress = 0.0
		return
	sim.kit_progress += delta / Defs.KIT_SEARCH_SECONDS
	# This hold is doing something, so letting go of it is not a tap. Without
	# this the release that ended the search acted on what she was now facing --
	# the base the case had just become -- and opened the workbench over the
	# moment the fire first lit (Quality Pass 01).
	mine_swung = true
	if sim.kit_progress < 1.0:
		return
	sim.kit_progress = 0.0
	var was_placed: bool = sim.base_placed
	sim.search_kit()
	if sim.base_placed and not was_placed:
		_begin_deploy()

## The case unfolding into the fire (Quality Pass 01).
##
## It used to appear: three rings and a burst at once, the biggest shake in the
## opening, the fanfare, and a line of text -- a spawn with celebrations on it.
## Now it is a small event in the world with an order to it: a latch, the case
## opening out to its full size with a creak, then the fire catching -- a warm
## rush, one ring, the light coming up. The heat is real from the first frame
## (the circle is simulated at once; only its painting spreads), so nothing about
## the show can cost her warmth.
func _begin_deploy() -> void:
	deploy_time = 0.0
	machine_layer.core_unfold = 0.0
	_slide_clear()
	audio.call("play_at", "latch", sim.core_centre())
	note_log("상자가 기지가 되었다 · 온기가 퍼진다", Defs.COL_CORE)

func _update_deploy(delta: float) -> void:
	if deploy_time < 0.0:
		return
	var before: float = deploy_time
	deploy_time += delta
	machine_layer.core_unfold = clampf(deploy_time / Defs.DEPLOY_SECONDS, 0.0, 1.0)
	var at: Vector2 = sim.core_centre()
	if before < Defs.DEPLOY_CREAK and deploy_time >= Defs.DEPLOY_CREAK:
		audio.call("play_at", "creak", at)
	if before < Defs.DEPLOY_LIGHT and deploy_time >= Defs.DEPLOY_LIGHT:
		audio.call("play_at", "whoomp", at)
		fx.ring(at, Defs.COL_CORE, Defs.RING_LARGE)
		fx.burst(at, Defs.COL_CORE, 10)
		shake = maxf(shake, Defs.FX_SMALL)
		_notify("불이 붙었다.  따뜻하다.", Defs.COL_CORE)
	if deploy_time >= Defs.DEPLOY_SECONDS:
		deploy_time = -1.0
		machine_layer.core_unfold = 1.0

## Out of what is now a building: stepped out of, rather than put down outside
## it. Same place `_step_clear` puts her, reached in a fraction of a second.
func _slide_clear() -> void:
	slide_from = player.position
	slide_to = sim.clear_point(player.position, Defs.PLAYER_RADIUS)
	slide_time = 0.0 if slide_from.distance_to(slide_to) > 0.5 else -1.0
	_clear_cats()

func _update_slide(delta: float) -> void:
	if slide_time < 0.0:
		return
	slide_time = minf(slide_time + delta, Defs.SLIDE_SECONDS)
	var u: float = slide_time / Defs.SLIDE_SECONDS
	player.velocity = Vector2.ZERO
	player.position = slide_from.lerp(slide_to, 1.0 - (1.0 - u) * (1.0 - u))
	if slide_time >= Defs.SLIDE_SECONDS:
		slide_time = -1.0

## The build gun's first recipe.
##
## Not a material she has seen -- a tool in her hand and the stone to pay for
## what it makes. Seeing one heat stone used to open the miner, so the gun came
## out of the case already loaded and the build list's first line was a machine
## the player had no reason for. Now the list is empty until she picks the gun
## up with five stones, which is the moment both halves of "build a miner" are
## true at once.
func _update_miner_unlock() -> void:
	# The gun arrives loaded: crafting it unlocks the miner and points the gun at
	# it in the same breath (`_update_craft`). This keeps only the safety net --
	# a save from a state where one happened without the other.
	if sim.is_unlocked(Defs.M_MINER) or not sim.has_gun:
		return
	sim.unlocked[Defs.M_MINER] = true

## Going to bed, one frame at a time.
##
## She walks onto the bed with her own legs -- the mover is the same one that
## crosses the plateau -- and the room goes dark once she is on it.
func _update_room(delta: float) -> void:
	if not room_open:
		return
	if room_fade > 0.0 and not room_sleeping:
		room_fade = maxf(0.0, room_fade - delta / Defs.ROOM_WAKE_FADE)
	if not room_sleeping:
		return
	var bed: Vector2 = room_sleep_point()
	player.position = player.position.move_toward(bed, PlayerActor.SPEED * delta)
	player.facing = Vector2i.DOWN
	if player.position.distance_to(bed) > 1.0:
		return
	room_fade = minf(1.0, room_fade + delta / Defs.ROOM_SLEEP_FADE)
	# Lying down as the light goes: the same pose she wakes out of.
	player.collapse = minf(1.0, room_fade * 1.6)
	if room_fade < 1.0:
		return
	room_sleeping = false
	_finish_run()

## The cell she lies down on.
## Where she lies down: the head of the bed rather than its middle.
##
## The bed is one cell wide and two deep, and half of two is one -- which put her
## on the foot of it, half off the picture. The pillow is the top cell.
func _room_bed_cell() -> Vector2i:
	var piece: Dictionary = Defs.ROOM_PIECES[_room_piece_index(Defs.ROOM_BED)]
	return Vector2i(piece["cell"])

## And where she actually comes to rest: half a cell down the bed from the head
## of it.
##
## The pillow cell centre put her shoulders level with the pillow and her legs
## off the top half of a two-cell bed, which reads as lying on the headboard.
## Half a tile is the whole of the correction -- the bed is two cells and this
## is a quarter of the way down it.
func room_sleep_point() -> Vector2:
	return Defs.room_centre(_room_bed_cell()) + Vector2(0.0, float(Grid.TILE) * 0.5)

func _room_piece_index(id: int) -> int:
	for index in Defs.ROOM_PIECES.size():
		if int(Defs.ROOM_PIECES[index]["id"]) == id:
			return index
	return 0

## Taking a piece of the ship apart. Z held on it, the same as the case.## Taking a piece of the ship apart. Z held on it, the same as the case.
##
## Every material goes straight into the pack rather than onto the snow. Fifteen
## items tipped out at eleven tiles would be fifteen cells of ground to walk
## back and forth over, and the walk out there was already the price.
func _update_debris(delta: float) -> void:
	if state != State.PLAY or player.locked or not mine_held:
		sim.cancel_debris()
		return
	var cell: Vector2i = _reach_find(func(ahead: Vector2i) -> bool:
		return sim.debris_key(ahead) != Sim.NONE)
	if cell == Sim.NONE:
		sim.cancel_debris()
		return
	var piece: Vector2i = sim.debris_key(cell)
	# The same rule as the kit: a hold that is working is not a tap.
	mine_swung = true
	if not sim.search_debris(cell, delta):
		return
	var found: Dictionary = sim.open_debris(cell)
	if found.is_empty():
		return
	var at: Vector2 = sim.prop_centre(piece)
	fx.ring(at, Defs.COL_CORE, Defs.RING_MEDIUM)
	fx.burst(at, Defs.ITEM_COLORS[Defs.ORE_TIERS[Defs.ORE_TIERS.size() - 1]], 9)
	audio.call("play", "alloy")
	var parts: Array[String] = []
	for item_type: int in Defs.COUNTED_ITEMS:
		if not found.has(item_type):
			continue
		var count: int = int(found[item_type])
		parts.append("%s %d" % [Defs.ITEM_SHORT[item_type], count])
	_notify("%s 분해 · %s" % [Defs.DEBRIS_NAME, "  ·  ".join(parts)], Defs.COL_CORE)
	# The core part gets its own line and its own colour. It is the reason to
	# cross the snow, and a player who reads one grey summary learns that debris
	# gives scrap.
	# And anything the registry calls important flies to her out of the wreck --
	# the same arrival a tool made at the fire gets, because it is the same kind
	# of moment. Stones and copper in the same wreck do not: they are the heap.
	for item_type: int in found:
		if Defs.item_presentation(item_type) != Defs.PRESENT_IMPORTANT:
			continue
		var kind: int = item_type
		present_to_hand(at, func(canvas: CanvasItem, rect: Rect2) -> void:
			Icons.draw_item(canvas, rect, kind), Defs.ITEM_COLORS[kind], -1,
			"%s +%d" % [Defs.ITEM_NAMES[kind], int(found[kind])])

## Whether she is at the kit with something still in it.
##
## Distance rather than facing. Everything else in this game is aimed -- you
## face a seam, a machine, a cat -- and that is right for a world full of tiles
## that look alike. The kit is the first thing the player ever touches, there is
## exactly one of it, and there is nothing else within three tiles it could be
## confused with. Requiring the correct facing there buys nothing and costs a
## player standing next to a glowing case pressing a key that does nothing.
##
## Found exactly that way: the browser run walked to the kit, held Z, and the
## game did nothing, because the last arrow pressed had been Down.
const KIT_REACH := 1.4
func _facing_kit() -> bool:
	if not sim.can_search_kit() or sim.hands_full():
		return false
	return player.position.distance_to(sim.prop_centre(sim.kit_cell)) \
		<= Grid.px(KIT_REACH)

## Once lit, it burns. Putting it away used to stop the clock, which made the
## torch a thing you turned on and off rather than a thing you set fire to -- and
## meant the fog cleared and closed as she switched tools.
func _update_torch(delta: float) -> void:
	if sim.torch_left <= 0.0:
		return
	var before: float = sim.torch_left
	sim.burn_torch(delta)
	if before > 0.0 and sim.torch_left <= 0.0:
		_notify("%s이 꺼졌다." % Defs.TORCH_NAME, Defs.COL_TEXT_DIM)
		audio.call("play", "deny")
		fx.ring(player.position, Defs.COL_TEXT_DIM, Defs.RING_MEDIUM)

## Melting a frozen thing out of the ground.
##
## The torch has to stay in her hand and Z has to stay down for the whole five
## seconds; letting go of either loses them. That is what keeps the torch a
## decision -- thirty seconds of burn spent six at a time -- instead of a key
## that is simply held while walking past.
func _update_thaw(delta: float) -> void:
	if state != State.PLAY or player.locked or sim.hands_full():
		sim.cancel_thaw()
		return
	var cell: Vector2i = _reach_find(func(ahead: Vector2i) -> bool:
		return _frozen_to_lift(ahead))
	if not mine_held or not holding_torch() or cell == Sim.NONE:
		sim.cancel_thaw()
		return
	var at: Vector2 = sim.prop_centre(sim.frozen_key(cell)) \
		if sim.frozen_key(cell) != Sim.NONE else sim.cell_centre(cell)
	mine_swung = true
	if not sim.thaw_ground(cell, delta):
		# Steam off the ice while it works, so the seconds look like they are
		# doing something to the thing rather than to a bar.
		if randf() < delta * 6.0:
			fx.burst(at, Defs.COL_ICE, 1)
		return
	fx.ring(at, Defs.COL_CORE, Defs.RING_MEDIUM)
	fx.popup(at + Vector2(0, -20.0), "땅이 놓아주었다", Defs.COL_CORE, true)
	note_log("지면을 녹였다  ·  이제 들 수 있다", Defs.COL_CORE)
	# She has done it once, so the game stops suggesting it.
	sim.learn("THAWED")
	audio.call("play", "finish")

## Where the torch's hole in the fog is, in viewport pixels. Computed here
## because this is the one place that has both the character and the camera; the
## fog knows about neither.
func _update_torch_light() -> void:
	if cold_fog == null:
		return
	# Two layers, one number. The fog opens a hole and the ground lights what is
	# under it; either without the other is a black disc or a lit patch nobody
	# can see through.
	var radius: float = Grid.px(Defs.TORCH_SIGHT) if holding_torch() else 0.0
	cold_fog.torch_at = player.global_position
	cold_fog.torch_radius = radius
	ground_layer.torch_at = player.global_position
	ground_layer.torch_radius = radius

## --- The key over her head --------------------------------------------------
## Which prompt is showing, or "". The first one in the table that is wanted and
## not yet learned; only ever one, because two of them is a menu.
## The key caps a prompt draws. The table's are canonical and the documentation
## page lists those; TOOL is the one that has to say what she actually owns,
## because a slot she does not have is a key that does nothing.
func prompt_keys(id: String) -> Array:
	var row: Dictionary = Defs.key_prompt(id)
	if row.is_empty():
		return []
	if id != "TOOL":
		return row["keys"]
	var keys: Array = []
	for index: int in unlocked_tools():
		keys.append(str(index + 1))
	return keys

func active_prompt() -> String:
	# `room_open` is named here rather than folded into `modal_open()`, because
	# the two questions stopped being the same one when the shelter became a
	# place: a window is something she cannot walk under, and she walks around in
	# there. What is true of the shelter is that none of these keys exist in it --
	# there is no ore to mine and nothing to build on a floor.
	if state != State.PLAY or modal_open() or player.locked:
		return ""
	# Every one of these keys is about the world: mining ore, placing a machine,
	# lighting a torch against fog. None of them exist on a wooden floor.
	if not Zone.has_world(zone()):
		return ""
	for row: Dictionary in Defs.KEY_PROMPTS:
		var id: String = String(row["id"])
		var status: Dictionary = _prompt_status(id)
		if bool(status["done"]) or not bool(status["want"]):
			continue
		return id
	return ""

## Whether a prompt applies and whether it is finished with, in one branch each.
##
## Both together on purpose. Written as two functions they are two lists keyed by
## the same ids, and this repository has watched that arrangement go out of step
## every time it has been tried.
##
## `done` is read off the world wherever the world remembers -- the kit has been
## opened, a cat exists, a machine is standing. Only walking, switching tools,
## lighting a torch and running leave no trace, and those four are the only ones
## that ask `has_learned`.
func _prompt_status(id: String) -> Dictionary:
	var cats_working := false
	for cat: Sim.Cat in sim.cats:
		if cat.has_job():
			cats_working = true
			break
	match id:
		"KIT":
			return {"want": _facing_kit(), "done": not sim.can_search_kit()}
		"PLACE":
			return {"want": sim.carried_kit != Defs.KIT_NONE, "done": sim.shelter_placed}
		"THAW":
			return {"want": sim.carried_frozen, "done": not sim.cats.is_empty()}
		"DEBRIS":
			var wreck: Vector2i = _reach_find(func(ahead: Vector2i) -> bool:
				return sim.debris_key(ahead) != Sim.NONE)
			return {"want": wreck != Sim.NONE and sim.can_touch(wreck),
				"done": sim.debris_searched > 0}
		"MELT":
			return {"want": not sim.hands_full() and holding_torch()
				and _reach_find(_frozen_to_lift) != Sim.NONE, "done": false}
		"FROZEN":
			return {"want": not sim.hands_full() and _frozen_within_reach(),
				"done": not sim.cats.is_empty()}
		"CATPLACE":
			return {"want": sim.carried_cat != null, "done": cats_working}
		"CATLIFT":
			return {"want": not sim.hands_full() and not cats_working
				and _idle_cat_within_reach(), "done": cats_working}
		"RECIPE":
			# Standing in front of a machine that has a choice in it. From the
			# outside a manufacturer making plates and one making wire are the
			# same box, so the only way to learn the window exists is to be told
			# the key while looking at the thing it opens -- once.
			var facing: Sim.Machine = sim.machine_at(target_cell())
			return {"want": facing != null and facing.type != Defs.M_GENERATOR
				and machine_has_window(facing),
				"done": sim.has_learned("RECIPE")}
		"HANDFEED":
			# At a generator with heat stone in the bag. Once she has put
			# something into a machine by hand, she knows the key.
			var drum: Sim.Machine = sim.machine_at(target_cell())
			return {"want": drum != null and drum.type == Defs.M_GENERATOR
				and int(sim.stock.get(Defs.GENERATOR_FUEL, 0)) > 0,
				"done": sim.has_learned("HANDFEED")}
		"FUEL":
			return {"want": sim.base_placed and sim.has_fuel()
				and sim.is_base(target_cell()),
				"done": int(sim.delivered.get(Defs.ITEM_HEATSTONE, 0)) > 0}
		"ROTATE":
			# Only for the machines that have a facing. A belt rotated is a belt
			# pointing somewhere else; a generator rotated is the same generator.
			return {"want": holding_build_gun() and sim.is_unlocked(selected_type())
				and selected_type() in Defs.DIRECTIONAL_MACHINES,
				"done": sim.has_learned("ROTATE")}
		"SIGN":
			return {"want": sim.is_sign(target_cell()),
				"done": sim.has_learned("SIGN")}
		"MINE":
			return {"want": holding_pickaxe() and sim.can_hand_mine(_hand_target()),
				"done": int(sim.stock.get(Defs.ITEM_HEATSTONE, 0)) > 0
					or int(sim.delivered.get(Defs.ITEM_HEATSTONE, 0)) > 0}
		"TORCH":
			return {"want": sim.torches > 0 and sim.torch_left <= 0.0
				and TOOLS[tool_index] != TOOL_TORCH,
				"done": sim.has_learned("TORCH")}
		"LIGHT":
			return {"want": TOOLS[tool_index] == TOOL_TORCH and sim.torch_left <= 0.0
				and sim.torches > 0,
				"done": sim.has_learned("LIGHT")}
		"TOOL":
			# Only once there is more than one slot. Telling her the number keys
			# switch tools while she owns exactly one tool is telling her nothing.
			return {"want": unlocked_tools().size() > 1, "done": sim.has_learned("TOOL")}
		"BUILD":
			# The canonical moment for [B]: the first energy core is in the
			# pack and the list has just grown its second machine. Before that
			# the gun arrives already loaded and the menu is one row deep --
			# a key tutorial for a list of one is noise.
			return {"want": sim.held_items.has(Defs.ITEM_ENERGY_CORE)
				and sim.is_unlocked(Defs.M_GENERATOR),
				"done": sim.machine_count(Defs.M_GENERATOR) > 0 or build_menu_open}
		"RUN":
			return {"want": sim.walked >= Defs.PROMPT_WALK_RUN, "done": sim.has_learned("RUN")}
		"MOVE":
			return {"want": true, "done": sim.walked >= Defs.PROMPT_WALK_LEARNED}
	return {"want": false, "done": true}

## Both of these gate a prompt that says "Z 안기", so both ask whether the ground
## would actually let go. Offering the verb over something still frozen down is
## how a prompt becomes a key that does nothing.
## Both of these gate a prompt that says "Z 안기", so both ask about the cell the
## key actually acts on -- the one she is facing, and only that one. They used to
## ask about a circle a tile and a half wide, which offered the verb for a cat
## she was standing beside rather than looking at.
func _frozen_within_reach() -> bool:
	return _reach_find(func(cell: Vector2i) -> bool:
		return sim.frozen_key(cell) != Sim.NONE and sim.can_lift(cell)) != Sim.NONE

func _idle_cat_within_reach() -> bool:
	return _reach_find(func(cell: Vector2i) -> bool:
		var cat: Sim.Cat = sim.cat_on(cell)
		return cat != null and not cat.has_job() and sim.can_lift(cell)) != Sim.NONE

func _anything_buildable() -> bool:
	for type: int in Defs.BUILDABLE:
		if sim.is_unlocked(type):
			return true
	return false

func _advance_mission() -> void:
	var was: int = mission
	match mission:
		Mission.BASE:
			if sim.base_placed:
				mission = Mission.SURVIVE
		Mission.SURVIVE:
			if sim.shelter_placed:
				mission = Mission.DONE
	if mission == was:
		return
	if mission == Mission.DONE:
		_notify("살아남았다.  이제 하루가 흐른다.", Defs.COL_CORE)
		audio.call("play", "finish")
	else:
		audio.call("play", "confirm")

## Everything the opening builds, at once. The game after the tutorial is the
## game this repository already had, so anything that wants that world -- a save
## from before the opening existed, a test, a debug key -- asks for it here
## rather than reproducing the four missions by hand.
func finish_tutorial() -> void:
	# Past the opening means past waking up in it.
	_end_wake()
	hud_reveal = 1.0
	if not sim.base_placed:
		# Through the same door the opening uses. Hand-placing it here put the
		# base wherever she happened to be standing, and the base's cell is
		# the centre every ring in the world is measured from.
		sim.deploy_base()
		_step_clear()
	if not sim.shelter_placed:
		sim.shelter_placed = true
		sim.shelter_cell = sim.core_cell + Defs.SHELTER_CELL
		sim.food_cell = sim.shelter_cell + Defs.FOOD_CELL
		sim.carried_kit = Defs.KIT_NONE
	sim.kit_searched = 1
	shelter_age = 999.0
	# The tools are made at the fire now, so a world that starts past the opening
	# has to hand them over here -- `kit_searched` alone never meant she was
	# holding anything.
	sim.has_gun = true
	sim.has_pickaxe = true
	sim.drops.clear()
	mission = Mission.DONE
	player.warmth = 100.0

func _update_warmth(delta: float) -> void:
	_update_collapse(delta)
	# Indoors is the warmest place she has. The room is six hundred cells from
	# the fire, so `is_warm` says no and she was freezing to death in her own
	# hut -- with the bar ticking down behind the sofa.
	if not Zone.freezes(zone()):
		player.warmth = minf(100.0, player.warmth + Defs.COLD_RECOVER * delta)
		return
	# Before the fire exists there is nowhere to be warm and nowhere to be
	# carried to, so the ordinary rules -- which are all about a base -- do not
	# apply. She loses a degree every two seconds wherever she stands, which is
	# eighty seconds of looking around, and hitting zero means coming to again
	# in the snow rather than waking up at a base that has not been built.
	if not sim.base_placed:
		player.warmth = maxf(0.0, player.warmth - Defs.CRASH_DRAIN * delta)
		if player.warmth <= 0.0:
			_freeze_to_death()
		return
	# A lit torch is a fire she is carrying, so it holds the cold off wherever she
	# is standing. That is what makes it the thing exploration is bought with:
	# thirty seconds of light *and* thirty seconds of not freezing, and when it
	# goes out both stop at once.
	if holding_torch():
		return
	var warm: bool = sim.is_warm(player.cell())
	if warm and not is_night():
		player.warmth = minf(100.0, player.warmth + Defs.COLD_RECOVER * delta)
	elif warm:
		# The core still helps at night, but it no longer keeps you alive: this is
		# what makes going indoors a decision rather than an option.
		var shelter_help: float = 0.35 if shelter_nearby() else 1.0
		player.warmth = maxf(0.0, player.warmth - Defs.NIGHT_DRAIN * shelter_help * delta)
		if player.warmth <= 0.0:
			_carried_home()
	else:
		var night_extra: float = Defs.NIGHT_DRAIN if is_night() else 0.0
		player.warmth = maxf(0.0, player.warmth - (Defs.COLD_DRAIN + night_extra) * delta)
		if player.warmth <= 0.0:
			if is_night():
				_carried_home()
			else:
				_begin_rescue()

## Warmth hitting zero does not end anything immediately. The player stays on
## their feet for a few seconds -- long enough to run for the shelter -- and only
## then collapses and is carried home.
func _begin_rescue() -> void:
	# Guarding on the timer alone was not enough. Once the fall starts the timer
	# is already negative, and _update_warmth re-checks warmth every frame right
	# after running the collapse -- so it re-armed the full grace period the
	# instant the player went down. The result was one frame of falling every
	# five seconds and a day that never ended.
	if collapse_timer >= 0.0 or player.collapse > 0.0 or blackout > 0.0:
		return
	collapse_timer = Defs.COLLAPSE_GRACE
	shake = 3.0
	# The warm radius, not the shelter. This is the daytime path -- _update_warmth
	# only calls it when it is not night -- and what cancels the collapse is
	# warmth above zero, which the radius restores at 26 a second from anywhere
	# inside it. The shelter is one building at one end of that circle, and in
	# daylight running for it is usually the longer way to the same rescue. The
	# objective card was already saying "온기 반경 안으로 돌아가세요" at the same
	# moment, so the two most urgent lines on screen named different places.
	# No number: the countdown is under her, in the one chip allowed in the middle
	# of the screen. This line is what she thinks.
	_notify("의식이 흐려진다.  어서 온기 안으로 가야 한다.", Defs.COL_DANGER)
	fx.ring(player.position, Defs.COL_DANGER, 44.0)
	audio.call("play", "alarm")

func _update_collapse(delta: float) -> void:
	# Once the fall has begun the grace timer is already negative, so the guard
	# has to consider both: checking the timer alone froze the player mid-fall.
	var falling: bool = player.collapse > 0.0
	if collapse_timer < 0.0 and not falling:
		return
	if player.warmth > 0.0 and not falling:
		# Made it somewhere warm in time.
		collapse_timer = -1.0
		_notify("몸이 다시 따뜻해졌다.", Defs.COL_CORE)
		return
	collapse_timer -= delta
	if collapse_timer > 0.0:
		return
	# Grace is over: fall, then wake up in the morning.
	player.locked = true
	player.velocity = Vector2.ZERO
	player.collapse = clampf(player.collapse + delta / Defs.COLLAPSE_FALL, 0.0, 1.0)
	if player.collapse < 1.0:
		return
	# Down, and the world darkens before the morning arrives.
	blackout = clampf(blackout + delta / Defs.BLACKOUT_SECONDS, 0.0, 1.0)
	if blackout < 1.0:
		return
	collapse_timer = -1.0
	player.collapse = 0.0
	rescued_tonight = true
	# No fine. The banked heat used to lose a quarter of itself here, and once the
	# bank became "stones already burnt into the circle" there was nothing left to
	# take that would not shrink the reach -- and the circle is the one thing in
	# this game that must never go backwards. Losing the rest of the day is the
	# cost, and it was always the larger one.
	_notify("쓰러졌다…", Defs.COL_DANGER)
	_finish_run()



func _update_preview() -> void:
	# What she is carrying, as the ground it would cover. The hut is six cells by
	# eight now, and "stand clear of the fire" is a rule about all of them.
	machine_layer.carry_rect = Rect2i()
	machine_layer.carry_problems = {}
	if state == State.PLAY and not indoors():
		match sim.carried_kit:
			Defs.KIT_SHELTER:
				var hut: Vector2i = kit_anchor()
				machine_layer.carry_rect = Grid.footprint(hut, Defs.SHELTER_SIZE)
				machine_layer.carry_problems = sim.shelter_problems(hut, body_cells())
			Defs.KIT_FOOD:
				var bin: Vector2i = kit_anchor()
				machine_layer.carry_rect = Grid.footprint(bin, Defs.FOOD_BIN_SIZE)
				machine_layer.carry_problems = sim.food_problems(bin, body_cells())
	# The placement ghost belongs to the build gun. Holding the pickaxe and still
	# being shown where a miner would go says Z will place one, and it will not.
	if not holding_build_gun():
		machine_layer.preview_cell = Vector2i(9999, 9999)
		return
	var type: int = selected_type()
	var cell: Vector2i = build_anchor(type)
	machine_layer.preview_cell = cell
	machine_layer.preview_type = type
	machine_layer.preview_dir = build_dir
	var reason: String = sim.can_build(type, cell, build_dir, body_cells())
	machine_layer.preview_valid = reason == ""
	machine_layer.preview_affordable = sim.can_afford(type) and sim.is_unlocked(type)
	# The whole footprint, and which of its cells are the trouble.
	machine_layer.preview_rect = Defs.machine_footprint(type, cell, build_dir)
	machine_layer.preview_problems = sim.footprint_problems(type, cell, build_dir, body_cells())
	# Aimed at a machine that is already standing: a reclaim target, not an error.
	var standing: Sim.Machine = sim.machine_at(target_cell())
	machine_layer.preview_occupied = standing != null and standing.type != Defs.M_CORE
	machine_layer.preview_standing = sim.machine_rect(standing) if standing != null else Rect2i()

func _view_rect() -> Rect2:
	var size: Vector2 = get_viewport_rect().size / maxf(camera.zoom.x, 0.01)
	return Rect2(camera.get_screen_center_position() - size * 0.5, size)

func _unhandled_input(event: InputEvent) -> void:
	# Mining is a hold, so both edges matter and neither should be swallowed by
	# the state machine below. It hangs off the build key, because mining is now
	# what the build key does while the pickaxe is the held tool -- C only opens
	# the meter.
	if event.is_action_pressed("build"):
		mine_held = true
	elif event.is_action_released("build"):
		mine_held = false
	if event.is_action_pressed("mine"):
		toggle_meter()
	# Mouse first: the settings gear and its slider are the only pointer targets
	# in the game, and a desktop player has no pad to route them through.
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		# The wheel is the zoom keys. Same step, same limits, same meaning for
		# Shift -- it calls the same function, because a second implementation of
		# "how big is the world" is a second set of limits to keep in step.
		if button.pressed and (button.button_index == MOUSE_BUTTON_WHEEL_UP
				or button.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var direction: float = Defs.UI_SCALE_STEP \
				if button.button_index == MOUSE_BUTTON_WHEEL_UP else -Defs.UI_SCALE_STEP
			# Ctrl+wheel is the world too, whatever Shift says (see `_zoom_key`).
			zoom_by(direction, button.shift_pressed and not button.ctrl_pressed)
			get_viewport().set_input_as_handled()
			return
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				if touch_hud(button.position):
					get_viewport().set_input_as_handled()
					return
			else:
				touch_hud_release()
		if state == State.SETTINGS:
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion and (hud.dragging_slider >= 0
			or bool(hud.dragging_map_zoom)):
		touch_hud_drag((event as InputEventMouseMotion).position)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and not event.is_pressed() and event.is_action_released("build"):
		# The pickaxe still puts a carried cat down -- being unable to let go of
		# a cat because of which tool is selected would be a trap -- but it does
		# not build.
		if build_held and not mine_swung:
			_primary_action()
		build_held = false
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	var key := event as InputEventKey
	# The panel is modal: while it is open the only keys that mean anything are
	# the ones that close it and the ones that nudge the slider.
	if state == State.SETTINGS and int(hud.slot_picker) > 0:
		# The slot list owns the panel while it is up.
		match key.keycode:
			KEY_ESCAPE, KEY_X:
				close_slot_picker()
			KEY_UP, KEY_W:
				hud.slot_index = posmod(int(hud.slot_index) - 1, SAVE_SLOTS)
				audio.call("play", "select")
			KEY_DOWN, KEY_S:
				hud.slot_index = posmod(int(hud.slot_index) + 1, SAVE_SLOTS)
				audio.call("play", "select")
			KEY_Z, KEY_ENTER, KEY_KP_ENTER:
				confirm_slot(int(hud.slot_index))
		get_viewport().set_input_as_handled()
		return
	if state == State.SETTINGS:
		# Left and right walk the strip; up and down walk whatever the chosen tab
		# put underneath it. Two axes for two things, which is what the strip
		# bought: the old panel had one cursor over a single list and the arrow
		# keys had to mean "move the cursor" and "move the slider" at once.
		var tabs: Array[int] = hud.settings_tabs()
		var rows: Array[int] = hud.settings_rows()
		var cursor: int = clampi(int(hud.settings_row), 0, maxi(0, rows.size() - 1))
		var kind: int = rows[cursor] if not rows.is_empty() else -1
		var slider: int = hud.settings_slider_of(kind)
		if key.keycode == KEY_ESCAPE or key.keycode == KEY_X:
			close_settings()
		elif key.keycode == KEY_UP or key.keycode == KEY_DOWN:
			if not rows.is_empty():
				var step: int = -1 if key.keycode == KEY_UP else 1
				hud.settings_row = posmod(cursor + step, rows.size())
				audio.call("play", "select")
		elif slider >= 0 and (key.keycode == KEY_MINUS or key.keycode == KEY_EQUAL):
			# The zoom pair still nudges the scale it is sitting on. The arrows
			# belong to the strip now, so this is the way to move a slider
			# without leaving the tab it is on.
			_nudge_slider(slider, Defs.UI_SCALE_STEP if key.keycode == KEY_EQUAL
				else -Defs.UI_SCALE_STEP)
		elif key.keycode == KEY_LEFT or key.keycode == KEY_RIGHT:
			settings_step(-1 if key.keycode == KEY_LEFT else 1)
		elif key.keycode == KEY_Z or key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
			settings_choose(hud.settings_tab_kind() if not tabs.is_empty() else -1)
		get_viewport().set_input_as_handled()
		return
	# The build menu owns the keyboard while it is up. Placed before the state
	# match so a keypress cannot both move the cursor and build something.
	if log_open and state == State.PLAY:
		if key.keycode == KEY_ESCAPE or key.keycode == KEY_X or key.keycode == KEY_L:
			log_open = false
			audio.call("play", "select")
		get_viewport().set_input_as_handled()
		return
	# The quest list owns the keyboard the same way, and swallows the key either
	# way: Esc in front of an open window closes the window and does not also
	# open settings behind it.
	if quest_open and state == State.PLAY:
		if key.keycode == KEY_ESCAPE or key.keycode == KEY_X or key.keycode == KEY_Q:
			quest_open = false
			audio.call("play", "select")
		get_viewport().set_input_as_handled()
		return
	if base_menu_open and state == State.PLAY:
		_base_menu_key(key)
		get_viewport().set_input_as_handled()
		return
	if machine_menu_open and state == State.PLAY:
		_machine_menu_key(key)
		get_viewport().set_input_as_handled()
		return
	if build_menu_open and state == State.PLAY:
		_build_menu_key(key)
		get_viewport().set_input_as_handled()
		return
	# And so does the slot machine, for the same reason: Z pulls in there, and a
	# Z that both pulled and placed a belt would be a key doing two jobs.
	if gacha_open and state == State.PLAY:
		_gacha_key(key)
		get_viewport().set_input_as_handled()
		return
	# And the map, where left and right are the zoom rather than two steps west.
	if map_open and state == State.PLAY:
		_map_key(key)
		get_viewport().set_input_as_handled()
		return
	# The shelter routes last of all, and unlike the windows above it does not
	# swallow everything. Three of these keys are about the run rather than about
	# the plateau -- the settings, the map and the record -- and there is no
	# reason a player standing in their own hut cannot open them. What is
	# swallowed is the plateau's verbs: there is nothing in here to mine, build
	# on or demolish, and a key that does nothing is better than a key that does
	# something somewhere she cannot see.
	if room_open and state == State.PLAY:
		if not _room_key(key):
			match key.keycode:
				KEY_ESCAPE: escape_pressed()
				KEY_M: toggle_map()
				KEY_L: toggle_log()
				_: _zoom_key(key)
		get_viewport().set_input_as_handled()
		return

	match state:
		State.TITLE:
			if key.keycode == KEY_ESCAPE:
				return
			# Up and down move the cursor; everything else takes the row it is on.
			# "Any key" is still the answer for a player who does not read the
			# menu, and the row it lands on is the one they most likely want --
			# 이어하기 when there is a run to come back to, 처음부터 when there
			# is not.
			if key.keycode == KEY_UP or key.keycode == KEY_W:
				title_step(-1)
			elif key.keycode == KEY_DOWN or key.keycode == KEY_S:
				title_step(1)
			else:
				title_confirm()
			get_viewport().set_input_as_handled()
			return
		State.OPENING:
			# Any key moves on; Escape leaves the whole thing. Two verbs rather
			# than one because "I have seen this" and "I want the next picture"
			# are different requests and the second one is the common one.
			if key.keycode == KEY_ESCAPE:
				_end_cutscene()
			else:
				_advance_cutscene()
			get_viewport().set_input_as_handled()
			return
		State.NIGHTFALL, State.DAYBREAK:
			# The sequence plays itself and is over in seconds. Only the debug
			# speed stays live, so a tester who has watched it forty times can
			# wind it forward instead of sitting through it.
			if event.is_action_pressed("debug_speed"):
				cycle_debug_speed()
			get_viewport().set_input_as_handled()
			return

	if key.keycode == KEY_ESCAPE:
		# Settings, not a separate pause screen. Opening settings already stops
		# the world, so a second stopped screen was one more thing to build,
		# explain and keep consistent for no behaviour anyone was missing.
		# Through `escape_pressed`, so an open quest list closes first.
		escape_pressed()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("debug_unlock"):
		debug_unlock_all()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F5:
		debug_crowd()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F6:
		debug_belt_loop()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F7:
		debug_rescue()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F8:
		debug_spill()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F11:
		# The room, without waiting for night and then walking to the door with
		# fifty seconds of night left. Checking something should not cost most of
		# a day, and at ten times speed the walk *is* most of the night.
		open_room()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F1:
		# The fire's window, without walking onto the one cell it can be opened
		# from. Every automated pass over this window has begun with a dance of
		# timed arrow presses to land on that cell, and the dance is wrong about
		# as often as it is right -- which shows up as a screenshot of snow.
		#
		# F1 was also the key this repository's browser harnesses had been
		# pressing for several sessions believing it unlocked the world. It did
		# nothing at all. Now it does something.
		if state == State.PLAY and sim.base_placed and not modal_open():
			_open_base_menu()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F12:
		debug_village()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F10:
		debug_debris()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_F9:
		debug_pad()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_QUOTELEFT:
		toggle_debug_overlay()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("debug_scenario"):
		debug_scenario()
		get_viewport().set_input_as_handled()
		return
	if _zoom_key(key):
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_L:
		toggle_log()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_Q:
		toggle_quests()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_B:
		toggle_build_menu()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_G:
		toggle_gacha()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_M:
		toggle_map()
		get_viewport().set_input_as_handled()
		return
	if key.keycode >= KEY_1 and key.keycode < KEY_1 + TOOLS.size():
		var picked: int = key.keycode - KEY_1
		if not tool_unlocked(TOOLS[picked]):
			return
		tool_index = picked
		sim.learn("TOOL")
		_on_tool_selected()
		audio.call("play", "select")
		get_viewport().set_input_as_handled()
		return
	# Test the event itself rather than the Input singleton. is_action_just_pressed
	# is frame-scoped, so inside an event handler it can silently drop a press
	# when two arrive in one frame -- which reads to the player as a dead key.
	if event.is_action_pressed("rotate"):
		rotate_pressed()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("build"):
		# Nothing happens on the press. Z acts on release, because letting go is
		# what separates a tap from a swing: a Z held at a seam has been mining
		# and must not also do the tap action when it ends.
		#
		# It used to be measured here as well -- held past 0.4 seconds the ghost
		# turned a quarter turn instead of building, which made one key mean two
		# things, and the second arrived by accident because a Z held a moment
		# too long on a belt is a very ordinary way to press a key. That went in
		# 1.0.25; the timer and its flag went in 1.0.29. R turns, and only R.
		build_held = true
		mine_swung = false
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("debug_speed"):
		cycle_debug_speed()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("recipe"):
		_cycle_recipe()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("demolish"):
		_try_demolish()
		get_viewport().set_input_as_handled()

## True on any screen where the only sensible action is "continue", so a tap
## anywhere is accepted instead of demanding a precise button press.
## Screens where the whole display is the button.
##
## The opening belongs here and was missing from it. `touch_primary` has always
## known what to do with a tap during the cutscene -- advance a panel -- but
## nothing on a phone ever called it, because this is the test that decides
## whether a tap becomes one. So the caption said 화면을 눌러 넘기기 and tapping
## the screen did nothing; the panels advanced on their own timer and the player
## sat through all seven with no way to hurry them.
func touch_anywhere_starts() -> bool:
	return state == State.TITLE or state == State.OPENING

## Touch handling for the on-screen HUD: picking a machine and rotating it are
## keyboard-only otherwise, which left the game unplayable on a phone.
func touch_hud(position: Vector2) -> bool:
	# The HUD draws itself scaled, so its published rects are in its own space.
	# Hit-testing raw viewport coordinates against them silently misses by the
	# scale factor, which is exactly the bug that made the pad feel dead.
	var local: Vector2 = hud_local(position)
	# The title's menu, after the chrome below. A tap on a row takes that row; a
	# tap on empty sky takes the row the cursor is on, which is what
	# "화면을 눌러 시작" meant and still means for anyone who does not aim.
	#
	# The settings button is excluded rather than ordered around, because it is
	# checked further down and a menu that swallowed every tap swallowed that one
	# -- so the only way into the options from a cold start stopped working.
	if state == State.TITLE and not (hud.settings_button_rect as Rect2).has_point(local):
		var row: int = int(hud.call("title_menu_at", local))
		if row >= 0:
			title_index = row
		title_confirm()
		return true
	if state == State.SETTINGS and int(hud.slot_picker) > 0:
		var slot: int = int(hud.call("slot_row_at", local))
		if slot >= 0:
			hud.slot_index = slot
			confirm_slot(slot)
		else:
			close_slot_picker()
		return true
	if state == State.SETTINGS:
		# While the panel is up it owns every touch, so a stray tap cannot fall
		# through onto the world behind it.
		# The slider first: its hit area is deliberately taller than its row so a
		# drag that starts a little above or below the track still turns the
		# knob, and a tap inside it means "drag me" rather than "confirm me".
		var slider: int = int(hud.call("slider_at", local))
		if slider >= 0:
			hud.call("begin_slider_drag", slider)
			_apply_slider(slider, local.x)
			return true
		var row: int = int(hud.call("settings_row_at", local))
		# The way out first: it is a small rectangle in the card's corner, and a
		# tap that lands on it must not also be read as a tap on whatever row
		# happens to sit underneath.
		if (hud.settings_close_rect as Rect2).has_point(local):
			close_settings()
			return true
		if row >= 0:
			hud.settings_row = row
			return true
		var tab: int = hud.settings_tab_at(local)
		if tab >= 0:
			var tabs: Array[int] = hud.settings_tabs()
			hud.settings_tab = tabs[tab]
			hud.settings_row = 0
			settings_choose(tabs[tab])
		return true
	if (hud.settings_button_rect as Rect2).has_point(local):
		escape_pressed()
		return true
	if state != State.PLAY:
		return false
	if map_open:
		# The card owns the screen while it is up. Dragging the track sets the
		# zoom; a tap anywhere off the card closes it, which is how every other
		# window here behaves.
		if bool(hud.call("map_slider_at", local)):
			hud.call("begin_map_drag")
			_apply_map_zoom(local.x)
			return true
		if not (hud.map_card_rect as Rect2).has_point(local):
			map_open = false
			audio.call("play", "select")
		return true
	if (hud.map_button_rect as Rect2).has_point(local):
		toggle_map()
		return true
	if (hud.log_button_rect as Rect2).has_point(local):
		toggle_log()
		return true
	if log_open:
		if not (hud.log_card_rect as Rect2).has_point(local):
			log_open = false
			audio.call("play", "select")
		return true
	if quest_open:
		if not (hud.quest_card_rect as Rect2).has_point(local):
			quest_open = false
			audio.call("play", "select")
		return true
	if room_open:
		# Tapping a piece walks nothing: the pad drives her feet and its action
		# button is Z. A tap on the HUD in here is a tap on nothing.
		return true
	if machine_menu_open:
		# The same contract, and reached first because this window is opened by
		# standing in front of a machine -- the tool row underneath is exactly
		# what a phone tap would otherwise hit.
		var machine_row: int = int(hud.call("machine_menu_row_at", local))
		if machine_row >= 0:
			menu_index = machine_row
			_machine_menu_confirm()
		elif not (hud.call("machine_menu_rect") as Rect2).has_point(local):
			close_machine_menu()
		return true
	if base_menu_open:
		# The same contract every other window here has, and the one this window
		# did not: a tap picks a row or closes it, and nothing falls through.
		# Without it the fire's window opened on a phone and then could not be
		# used -- the cursor is the arrow keys and there are none, so every tap
		# went past it to the tool row and the pad, and the pad re-opened it.
		var base_row: int = int(hud.call("base_menu_row_at", local))
		if base_row >= 0:
			menu_index = base_row
			_base_menu_confirm()
		elif not (hud.call("base_menu_rect") as Rect2).has_point(local):
			close_base_menu()
		return true
	if build_menu_open:
		# The menu owns the screen while it is up: a tap picks a row or closes it,
		# and nothing falls through to the world behind.
		var row: int = int(hud.call("build_menu_row_at", local))
		if row >= 0:
			_load_build_gun(row)
		else:
			build_menu_open = false
			audio.call("play", "select")
		return true
	if gacha_open:
		# Same contract as the build list: the window owns every tap while it is
		# up, so a miss closes it rather than building something underneath.
		var pull: int = int(hud.call("gacha_button_at", local))
		if pull >= 0:
			start_gacha(pull)
		elif not (hud.gacha_card_rect as Rect2).has_point(local):
			close_gacha()
		return true
	if (hud.gacha_button_rect as Rect2).has_point(local):
		toggle_gacha()
		return true
	# The round map in the corner opens the full one. A phone has no M key, and
	# the corner map is exactly the thing a thumb reaches for when it wants more.
	if bool(hud.call("minimap_visible")) and (hud.minimap_rect as Rect2).has_point(local):
		toggle_map()
		return true
	for index in hud.hotbar_rects.size():
		if (hud.hotbar_rects[index] as Rect2).has_point(local):
			# The row holds tools, so a tap picks a tool. It used to hold machines
			# and this line still set selected_index -- which is the machine the
			# build gun is loaded with, indexed into a different and longer list.
			# The keyboard was moved to tool_index when the pickaxe arrived and
			# this was not, so on a phone the pickaxe could not be picked up at
			# all: the first thing the game asks for is crystal, hand mining
			# checks holding_pickaxe() before anything else, and there was no way
			# to hold it. Tapping also silently re-loaded the gun.
			#
			# Tapping the tool you already hold opens what that tool chooses from,
			# which for the gun is the build list -- otherwise a phone has no way
			# to reach it, there being no B key to press.
			if tool_index == index and index == TOOL_BUILD_GUN:
				toggle_build_menu()
				return true
			tool_index = index
			audio.call("play", "select")
			return true
	# Only while it is drawn: the chip is laid out always, so a thumb on empty
	# snow above the hotbar must not turn a machine it cannot see.
	if bool(hud.call("direction_visible")) and (hud.direction_rect as Rect2).has_point(local):
		build_dir = Vector2i(-build_dir.y, build_dir.x)
		audio.call("play", "select")
		return true
	return false

## Viewport coordinates into HUD-local ones.
func hud_local(position: Vector2) -> Vector2:
	return position / maxf(hud.scale.x, 0.01)

func _nudge_slider(row: int, delta: float) -> void:
	if row == 0:
		set_ui_scale(ui_scale + delta)
	else:
		set_game_scale(game_scale + delta)

## One row's worth of slider, so touch, drag and the keyboard share a path.
func _apply_slider(row: int, local_x: float) -> void:
	if (hud.slider_track_rects[row] as Rect2).size.x <= 0.0:
		hud.call("end_slider_drag")      # the tab it was on has gone from under the finger
		return
	var value: float = float(hud.call("slider_value_at", row, local_x))
	if row == 0:
		set_ui_scale(value)
	else:
		set_game_scale(value)

## Dragging the slider keeps updating the value; the pad forwards drags here.
func touch_hud_drag(position: Vector2) -> bool:
	if bool(hud.dragging_map_zoom):
		_apply_map_zoom(hud_local(position).x)
		return true
	if state != State.SETTINGS or hud.dragging_slider < 0:
		return false
	_apply_slider(hud.dragging_slider, hud_local(position).x)
	return true

func touch_hud_release() -> void:
	hud.call("end_slider_drag")
	hud.call("end_map_drag")

## Where along the track the pointer is, as a zoom.
func _apply_map_zoom(x: float) -> void:
	var track: Rect2 = hud.map_slider_rect
	if track.size.x <= 0.0:
		return
	var fraction: float = clampf((x - track.position.x) / track.size.x, 0.0, 1.0)
	set_map_zoom(Defs.MAP_ZOOM_MIN + fraction * (Defs.MAP_ZOOM_MAX - Defs.MAP_ZOOM_MIN))

## Entry points for the mobile buttons, so touch and keyboard run through the
## same code rather than drifting apart.
## Z, on a pad, meaning exactly what Z means on a keyboard.
##
## It used to mean less: the pad sent only the press, so mining -- which is a
## hold on the build key -- was impossible with it, and a separate 캐기 button
## did the holding *and* opened the throughput panel. Two buttons each doing half
## of two different jobs, and neither matching the keys the game teaches.
##
## Both edges now, and the hold is set before the action runs, which is the order
## _unhandled_input uses for the keyboard.
func touch_primary(pressed: bool = true) -> void:
	mine_held = pressed and state == State.PLAY
	if not pressed:
		return
	match state:
		State.TITLE:
			title_confirm()
		State.OPENING:
			_advance_cutscene()
		State.SETTINGS:
			close_settings()
		State.PLAY:
			# Route through the same entry point the keyboard uses. Calling
			# _try_build directly meant touch players could never pick up or
			# place a cat, which makes the game unplayable on a phone.
			_primary_action()

## The pad's C. It opens the throughput panel and nothing else, the way C does on
## a keyboard -- it used to start a dig as well, which is why the pad had a verb
## the keyboard did not.
func touch_meter() -> void:
	toggle_meter()

## The mine key does double duty: on a seam it digs, and on a machine it opens
## that machine's throughput panel. The two never overlap in practice -- a cell
## with a miner on it is one the player has already stopped digging by hand --
## and giving the readout its own key would have meant a sixth binding to teach.
##
## Returns true when the press was spent on the panel, so the caller knows not to
## start a dig with it.
func toggle_meter() -> bool:
	if meter_cell != Vector2i(9999, 9999):
		meter_cell = Vector2i(9999, 9999)
		audio.call("play", "select")
		return true
	if state != State.PLAY or player.locked:
		return false
	var machine: Sim.Machine = sim.machine_at(target_cell())
	if machine == null:
		return false
	meter_cell = machine.cell
	audio.call("play", "select")
	return true

func touch_secondary() -> void:
	match state:
		State.PLAY:
			_try_demolish()
		State.SETTINGS:
			close_settings()

## One key, in priority order. Carrying a cat takes precedence over building so
## a full-handed player can always put the cat down.
## How long before the frozen-ground line will say itself again.
##
## Quietly, over the object, and then silent for a while. The same sentence three
## times in a row is read as a broken game rather than as a hint, and Z is a key
## players hold.
const FROZEN_SAY_AGAIN := 3.0
var frozen_said: float = 0.0

## Something out there that she can see and cannot have.
##
## Said once, at the thing, rather than through the message banner: the banner is
## for what just happened, and this is what did not.
## How long the board's line takes to appear and to go, and how far she can step
## before it does. A cell and a half rather than exactly one: she reads it from
## the cell in front of it, and a threshold drawn exactly on the spot she is
## standing flickers with the half-pixel her feet are on.
const SIGN_LABEL_FADE := 0.30
const SIGN_LABEL_REACH := 1.5
## Whether the board is currently saying its line, and how brightly.
var sign_label: float = 0.0
var sign_reading: bool = false

## What the sign says, said at the sign, and left there.
##
## Over the object rather than in the banner at the top, like every other line
## that belongs to a thing in the world: the banner is for what just happened,
## and this is a board somebody nailed up.
##
## It used to be a popup, which rises and fades in about a second -- long enough
## to notice and not long enough to read, on the one piece of directions the game
## gives. It stays now for as long as she is standing at the board.
func _read_sign(cell: Vector2i) -> void:
	sim.learn("SIGN")
	sign_reading = true
	note_log(Defs.SIGN_LINE, Defs.COL_CORE)
	audio.call("play", "select")

## Walking away puts it out, over a third of a second rather than in one frame:
## the line is attached to the board, and things attached to the world do not
## blink out of it.
func _update_sign_label(delta: float) -> void:
	if sim.sign_cell == Vector2i(9999, 9999):
		sign_reading = false
	elif player.position.distance_to(sim.prop_centre(sim.sign_cell)) \
			> Grid.px(SIGN_LABEL_REACH):
		sign_reading = false
	sign_label = move_toward(sign_label, 1.0 if sign_reading else 0.0,
		delta / SIGN_LABEL_FADE)

func _say_frozen(cell: Vector2i) -> void:
	if frozen_said > 0.0:
		return
	frozen_said = FROZEN_SAY_AGAIN
	fx.popup(sim.cell_centre(cell) + Vector2(0, -20.0),
		"땅과 얼어붙었다", Defs.COL_ICE, true)
	fx.ring(sim.cell_centre(cell), Defs.COL_ICE, Defs.RING_SMALL)
	note_log("땅과 얼어붙었다  ·  온기로 녹여야 할 것 같다", Defs.COL_ICE)
	audio.call("play", "deny")
	_hint_torch()

## The second line, the first few times: there is a way to do this.
##
## Three times at most, and never once she has melted anything with a torch -- a
## hint that keeps arriving after it has been taken is the game not listening.
## Counted in the save, because the count belongs to this player rather than to
## this session.
func _hint_torch() -> void:
	if sim.has_learned("THAWED") or sim.torch_hints >= Defs.TORCH_HINTS_MAX:
		return
	sim.torch_hints += 1
	_notify("횃불로 녹일 수 있을 것 같다...", Defs.COL_CORE)

## Whether the cell she is facing holds something the fire cannot reach yet.
##
## Only things that could otherwise be taken. Empty snow is not frozen out of
## reach, it is empty, and saying so at every step across the plateau would make
## the line meaningless before she ever meets a thing it is about.
## The same beat as the frozen line, but with the answer in it. She is holding
## the answer already, so this is not a refusal -- it is an instruction.
func _say_thaw(cell: Vector2i) -> void:
	if frozen_said > 0.0:
		return
	frozen_said = FROZEN_SAY_AGAIN
	fx.popup(sim.cell_centre(cell) + Vector2(0, -20.0), "땅과 얼어붙었다", Defs.COL_ICE, true)
	note_log("Z를 누르고 있으면 횃불로 지면을 녹인다  ·  %d초" % int(Defs.THAW_GROUND_SECONDS),
		Defs.COL_CORE)

func _frozen_out_there(cell: Vector2i) -> bool:
	if sim.can_touch(cell):
		return false
	return sim.has_ore(cell) or sim.has_rock(cell) or sim.ground.has(cell) \
		or sim.frozen_key(cell) != Sim.NONE or sim.shards.has(cell) or sim.drops.has(cell) \
		or sim.debris_key(cell) != Sim.NONE

## What she is facing has to go into her arms, and the ground has not let go of
## it yet. A torch makes this reachable but not liftable; the five seconds do.
func _frozen_to_lift(cell: Vector2i) -> bool:
	return sim.is_liftable(cell) and not sim.can_lift(cell)

func _primary_action() -> void:
	# The plateau's verbs, and only there. Inside the shelter Z means the piece of
	# furniture she is facing, and on a phone this is the only way that press
	# arrives -- the pad has no keyboard to route through `_room_key`.
	#
	# It is also how "땅과 얼어붙었다" came to answer the bed. Z *pressed* went to
	# the room; Z *released* came here, because the release branch that lets a
	# tapped build key act as a press runs before the room ever sees the event.
	# What it found was the cell in front of her, six hundred cells from the fire,
	# with procedural rock under it and nothing able to reach it.
	if room_open:
		room_confirm()
		return
	if modal_open():
		return
	if sleep_available():
		open_room()
		return
	# The torch in her hand and no flame on it: Z is a match. Above the rest
	# because it is the only thing that slot can mean -- there is no swing, no
	# placement and nothing to pick up with a torch out.
	if TOOLS[tool_index] == TOOL_TORCH and sim.torch_left <= 0.0:
		_light_torch()
		return
	var cell: Vector2i = target_cell()
	# Before anything else this key can mean: what is out there is frozen into
	# the ground, and no verb applies to it until the fire reaches that far.
	#
	# Except the gun, when it can build here: the rules let a post go down on a
	# node past the circle, and a post is aimed *at* its node now, so the cell in
	# front of her is the frozen ore itself. The gun that has said what it means
	# outranks what the ground is doing (the Z rule in AGENTS.md).
	if _frozen_out_there(cell) and not _gun_builds_here():
		_say_frozen(cell)
		return
	# Reachable, because of the torch, but still frozen into the ground. A press
	# is not the verb here -- the key has to stay down -- so say which one is.
	if _frozen_to_lift(cell):
		if holding_torch():
			_say_thaw(cell)
		else:
			_say_frozen(cell)
		return
	# The kit answers Z by being held rather than pressed, so a press at it is
	# not a build, a pick-up or anything else. Wreckage is the same verb: a tap
	# on it must not fall through and put a belt down on top of it.
	if _facing_kit() or sim.debris_key(cell) != Sim.NONE:
		return
	# The signpost. It has one answer and it is a sentence -- nothing to take,
	# nothing to build on, and no second press that does something else.
	if sim.is_sign(cell):
		_read_sign(cell)
		return
	if sim.carried_kit != Defs.KIT_NONE:
		_place_kit(cell)
		return
	# Facing the fire. Nothing can be built on the core, so Z here used to do
	# nothing at all -- which is where the heat that had been mined by hand sat
	# for good, because the only doorway into the core was a belt or a cat.
	if sim.is_base(cell):
		_open_base_menu()
		return
	# A production machine. Above the build gun on purpose: a player standing in
	# front of their manufacturer with the gun out is far more likely to be
	# asking it what it makes than to be trying to build on top of it.
	#
	# Any of them, not only the ones with a choice. The assembler has one recipe
	# and the window is still the only place that says 철판 0/2 · 전선 4/4 -- which
	# is the whole answer to "both lines are running and nothing is coming out",
	# and the first question this machine will ever be asked.
	var facing: Sim.Machine = sim.machine_at(cell)
	if facing != null and machine_has_window(facing):
		_open_machine_menu(facing.cell)
		return
	# A frozen cat answers Z before anything else. She has both arms round it,
	# so there is nothing else the press could mean.
	if sim.carried_frozen:
		# A block a tile across, set down in front of her.
		var spot: Vector2i = Grid.ahead(player.position, player.facing, Defs.PROP_SIZE).position
		if not sim.put_down_frozen(spot):
			audio.call("play", "deny")
		elif sim.can_thaw(spot):
			_notify("얼음이 녹기 시작한다...", Defs.COL_CORE)
			fx.ring(sim.prop_centre(spot), Defs.COL_CORE, 26.0)
			audio.call("play", "confirm")
		else:
			# Allowed, and said out loud. Setting it down out here is a real move
			# -- she can leave it and come back with a shorter walk -- but a
			# player who thinks they have finished the errand would stand and
			# watch nothing happen.
			_notify("기지 가까이에 두면 녹을 것 같다.", Defs.COL_TEXT_DIM)
			audio.call("play", "remove")
		return
	if sim.carried_cat != null:
		var post: Vector2i = _reach_find(func(ahead: Vector2i) -> bool:
			return sim.post_anchor(ahead) != Sim.NONE)
		if post == Sim.NONE:
			post = cell
		var on_machine: bool = sim.machine_at(post) != null
		if sim.place_cat(post):
			_notify("고양이를 채굴장에 앉혔다." if on_machine
				else "고양이가 광맥을 파기 시작했다.", Defs.COL_CORE)
			_cat_starts_work(sim.machine_centre_at(post))
		elif sim.drop_cat(sim.cell_centre(cell)):
			_notify("고양이를 내려놓았다.", Defs.COL_TEXT_DIM)
			audio.call("play", "remove")
		return
	# ...unless she is holding the pickaxe and aiming at a bare seam, in which
	# case the press is a swing. Z lifts cats before it does anything else, and
	# the third cat in a working factory spends its whole day walking between the
	# miners and the core -- across the seams. Pressing Z to mine while it passed
	# lifted it instead, and _update_hand_mining cancels the swing outright while
	# a cat is being carried, so the player got no progress, an armful of cat and
	# an objective card telling them to go put it somewhere.
	#
	# Only bare ore. A cat standing on a miner is standing on ore too, and taking
	# it off to reassign it has to keep working.
	# The gun outranks the cat. Z lifts cats before it does anything else, which
	# is right when her hands are the tool -- but a player holding the build gun
	# at a cell they can build on has said what they mean, and a cat wandering
	# across the seam they are aiming at is not a change of mind.
	# The ice outranks everything, including the tool in her hand.
	#
	# It used to lose to a swing: a pickaxe aimed at a seam beat picking the block
	# up, on the same reasoning that keeps a cat from being lifted off a seam the
	# player is mining. But a block of ice is not a cat wandering past -- it does
	# not move, it is the one thing on this map that becomes a worker, and a
	# player who walks to one and presses Z has said exactly what they mean. What
	# they got instead was a swing at the seam underneath it.
	#
	# The gun is below this rather than above it because it never competes: ice
	# is a structure, so every cell holding a block already refuses to be built
	# on, and `can_build` says so before this line is reached.
	var ice: Vector2i = sim.frozen_key(cell)
	if sim.pick_up_frozen(cell):
		# No banner. The block is in her arms on screen and she is visibly slower
		# for it, and a line of text saying so is a caption under a picture.
		fx.ring(sim.prop_centre(ice), Defs.COL_ICE, 22.0)
		audio.call("play", "select")
		return
	if _gun_builds_here():
		_try_build()
		return
	var target: Vector2i = _hand_target()
	var mining_here: bool = holding_pickaxe() and sim.can_hand_mine(target) \
		and sim.machine_at(target) == null
	var lift: Vector2i = _reach_find(func(ahead: Vector2i) -> bool:
		return sim.cat_on(ahead) != null)
	if lift != Sim.NONE:
		cell = lift
	if not mining_here and sim.pick_up_cat(cell):
		if not sim.has_learned("CATHINT"):
			sim.learn("CATHINT")
			_notify("도와주고 싶은 것 같다.", Defs.COL_TEXT_DIM, UNLOCK_MESSAGE_LIFE)
		_notify("고양이를 안았다.", Defs.COL_BELT_RIM)
		fx.ring(sim.cell_centre(cell), Defs.COL_BELT_RIM, 22.0)
		audio.call("play", "select")
		return
	# Nothing here refuses the press for facing a structure. A miner is built
	# *onto* ore, and ore is a structure, so a "구조물은 들 수 없습니다" guard
	# ahead of this line made the game's central placement impossible. Ore has no
	# pick-up verb to protect anyway -- Z takes cats, X takes machines -- so
	# can_build's own reason is both sufficient and more useful.
	if not holding_build_gun():
		return
	_try_build()

## R. One rule for one key (Factory Interaction Pass 01): facing a standing
## machine that has a facing, R turns *it* -- ports and all, keeping what it
## holds; otherwise R turns the placement ghost, as it always has. Aimed at a
## standing machine the ghost is not drawn anyway (it is a reclaim target), so a
## turn there could only ever have been invisible.
func rotate_pressed() -> void:
	var standing: Sim.Machine = sim.machine_at(target_cell()) if state == State.PLAY else null
	if standing != null and standing.type in Defs.DIRECTIONAL_MACHINES:
		if sim.rotate_machine(standing.cell):
			fx.ring(sim.machine_centre(standing), Defs.COL_MACHINE_EDGE, Defs.RING_SMALL)
			audio.call("play", "select")
		else:
			audio.call("play", "deny")
		sim.learn("ROTATE")
		return
	build_dir = Vector2i(-build_dir.y, build_dir.x)
	sim.learn("ROTATE")
	audio.call("play", "select")

## Whether Z with the gun out would build right now: held, aimed where the rules
## allow, affordable and opened.
func _gun_builds_here() -> bool:
	return holding_build_gun() and sim.can_build(selected_type(), build_anchor(selected_type()),
		build_dir, body_cells()) == "" \
		and sim.can_afford(selected_type()) and sim.is_unlocked(selected_type())

## Putting down the base or the shelter. Both refuse for reasons the player
## cannot see from the tile alone, so a refusal says which one it was -- a
## placement that silently does nothing is the same experience as a broken key.
## Walking up to the fire. Putting fuel in and making something out of it are
## both what "going to the base" means, so both are behind the one press -- but
## as two rows rather than one automatic action and one choice.
##
## The first version deposited on open, and it was wrong for a reason the window
## itself made obvious: a torch is made of the same heat stone the fire burns, so
## opening the window spent the material the window exists to spend. Every visit
## ended with a red cost and nothing to pay it with.
## Whether the fire has grown enough to make anything. Asked in one place, so the
## window and whatever else wants to know cannot disagree.
func crafts_open() -> bool:
	return Defs.base_level_shown(sim.base_level) >= Defs.BASE_CRAFT_LEVEL

func base_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	# Always. It used to appear only when she was carrying something burnable,
	# which meant the one line that says what the fire wants was missing at
	# exactly the moment the player had nothing and needed to know what to go and
	# get. It says the number either way and refuses when she is short.
	rows.append({"kind": "fuel"})
	# And nothing else until the fire is at 3단계. Before that this window is one
	# line -- the thing it is for -- rather than three, two of them answers to
	# problems she has not met yet.
	# Each recipe has its own rung now. The list used to open all at once at
	# 3단계, so the bin -- a box of fish for cats she may not have met -- arrived
	# beside the torch, which is the answer to the thing that is actually killing
	# her at that point.
	var level: int = Defs.base_level_shown(sim.base_level)
	for index in Defs.BASE_CRAFTS.size():
		var craft: Dictionary = Defs.BASE_CRAFTS[index]
		if level < int(craft["level"]):
			continue
		if not _craft_state(String(craft.get("when", ""))):
			continue
		if _craft_state(String(craft.get("until", "__never__"))):
			continue
		# Made once and made: out of the list, into the window's "만든 것" line.
		if bool(craft.get("one_time", false)) and craft_done(String(craft["id"])):
			continue
		rows.append({"kind": "craft", "craft": index})
	return rows

## Whether a one-time thing exists yet, asked of the world rather than remembered
## -- so it is right after a load without a single new key in the save. The kit
## counts from the moment it lies by the fire: "이미 만든 긴급숙소 키트" sitting on
## the list as if it were still to be made was the thing this answers.
func craft_done(id: String) -> bool:
	match id:
		"shelter":
			return sim.shelter_placed or sim.carried_kit == Defs.KIT_SHELTER \
				or _drop_lies(Sim.DROP_KIT_SHELTER)
		"pickaxe": return sim.has_pickaxe
		"gun": return sim.has_gun
		"food_bin": return sim.food_placed or sim.bin_in_hand()
	return false

func _drop_lies(kind: int) -> bool:
	for cell: Vector2i in sim.drops:
		if int(sim.drops[cell]) == kind:
			return true
	return false

## The one-time things already made that the fire could have made by now, in the
## table's order -- the window's footer.
func crafts_made() -> Array[int]:
	var out: Array[int] = []
	var level: int = Defs.base_level_shown(sim.base_level)
	for index in Defs.BASE_CRAFTS.size():
		var craft: Dictionary = Defs.BASE_CRAFTS[index]
		if not bool(craft.get("one_time", false)) or level < int(craft["level"]):
			continue
		if craft_done(String(craft["id"])):
			out.append(index)
	return out

## What a row is right now. NEW is not a state but a mark on top of one: a row
## can be new and too expensive at once.
enum Craft { AVAILABLE, LOCKED, CRAFTING, DONE }

func craft_status(index: int) -> int:
	var craft: Dictionary = Defs.BASE_CRAFTS[clampi(index, 0, Defs.BASE_CRAFTS.size() - 1)]
	var id: String = String(craft["id"])
	if craft_making == id:
		return Craft.CRAFTING
	if bool(craft.get("one_time", false)) and craft_done(id):
		return Craft.DONE
	# The fire makes one timed thing at a time, so while it is busy the others wait.
	if craft_making != "" and float(craft.get("seconds", 0.0)) > 0.0:
		return Craft.LOCKED
	if not sim.can_craft(id):
		return Craft.LOCKED
	return Craft.AVAILABLE

## Rows that were not on the list the last time she looked. Snapshotted when the
## window opens, because opening it is what marks them seen -- asked afterwards,
## every row would already be old.
var base_fresh: Dictionary = {}

func craft_is_new(id: String) -> bool:
	return base_fresh.has(id)

## The predicates a craft row may name. One match, so a condition cannot be
## written twice and drift -- and "" is the row that is always on.
func _craft_state(name: String) -> bool:
	match name:
		"": return true
		"shelter_placed": return sim.shelter_placed
		"has_pickaxe": return sim.has_pickaxe
		"has_gun": return sim.has_gun
		"copper_held": return sim.held_items.has(Defs.ITEM_COPPER)
	return false

func _open_base_menu() -> void:
	base_fresh.clear()
	for id: String in base_offers():
		if not base_seen.has(id):
			base_fresh[id] = true
	mark_base_seen()
	close_windows("base")
	base_menu_open = true
	menu_index = _base_first_row()
	audio.call("play", "select")

## Where the cursor starts: on the newest thing the fire can make, if there is
## one -- that is why she walked over -- otherwise on the first row. It used to be
## the first row always, which on the first visit is the upgrade she cannot yet
## pay for, lit in red, above the free kit the window was opened to show.
func _base_first_row() -> int:
	var rows: Array[Dictionary] = base_rows()
	for index in rows.size():
		if String(rows[index]["kind"]) != "craft":
			continue
		var id: String = String(Defs.BASE_CRAFTS[int(rows[index]["craft"])]["id"])
		if craft_is_new(id):
			return index
	return 0

## The machine window. Opened by facing a machine that has something to choose,
## which today is any machine the recipe system drives -- a belt has no menu and
## a miner's only decision is the seam under it.
func _open_machine_menu(cell: Vector2i) -> void:
	close_windows("machine")
	machine_menu_open = true
	machine_menu_cell = cell
	sim.learn("RECIPE")
	var machine: Sim.Machine = sim.machine_at(cell)
	var rows: Array[Dictionary] = machine_rows()
	# Open on the row it is already making, so the window says what this machine
	# is before it asks what it should be.
	menu_index = 0
	if machine != null:
		var running: Dictionary = sim.recipe_of(machine)
		for index in rows.size():
			if rows[index] == running:
				menu_index = index
	audio.call("play", "select")

func close_machine_menu() -> void:
	if not machine_menu_open:
		return
	machine_menu_open = false
	machine_menu_cell = Vector2i(9999, 9999)
	audio.call("play", "select")

## Whether Z at this machine opens its window: anything the recipe system
## drives, and the generator, whose window is where fuel goes in by hand.
func machine_has_window(machine: Sim.Machine) -> bool:
	if machine == null:
		return false
	if machine.type == Defs.M_GENERATOR:
		return true
	return Defs.machine_uses_recipes(machine.type) \
		and not Defs.recipes_for_machine(machine.type).is_empty()

## How many a "some" row moves: one press, a handful, or all that fits.
const HAND_COUNTS: Array[int] = [1, 5, -1]

## The window's rows. Everything this machine could be told to make, read from
## the recipe registry so a recipe added later appears without this file being
## edited -- and then what she can do with her hands (Factory Interaction Pass
## 01): put in what it takes, and take out what it made. A generator has no
## recipe, so its window is only the fuel: one, five, or all that fits.
##
## Transfer rows carry a "kind"; recipe rows are the recipe dictionaries
## themselves, which is what the cursor compares against to open on the one
## that is running.
func machine_rows() -> Array[Dictionary]:
	var machine: Sim.Machine = sim.machine_at(machine_menu_cell)
	if machine == null:
		return []
	var rows: Array[Dictionary] = []
	if machine.type == Defs.M_GENERATOR:
		for count: int in HAND_COUNTS:
			rows.append({"kind": "insert", "item": Defs.GENERATOR_FUEL, "count": count})
		return rows
	rows.append_array(Defs.recipes_for_machine(machine.type))
	for item_type: int in sim.hand_inputs(machine):
		rows.append({"kind": "insert", "item": item_type, "count": -1})
	rows.append({"kind": "take"})
	return rows

func _machine_menu_key(key: InputEventKey) -> void:
	match key.keycode:
		KEY_ESCAPE, KEY_X, KEY_B:
			close_machine_menu()
		KEY_UP, KEY_DOWN:
			var step: int = -1 if key.keycode == KEY_UP else 1
			menu_index = posmod(menu_index + step, maxi(1, machine_rows().size()))
			audio.call("play", "select")
		KEY_ENTER, KEY_Z, KEY_SPACE:
			_machine_menu_confirm()

func _machine_menu_confirm() -> void:
	var machine: Sim.Machine = sim.machine_at(machine_menu_cell)
	var rows: Array[Dictionary] = machine_rows()
	if machine == null or rows.is_empty():
		close_machine_menu()
		return
	var row: Dictionary = rows[clampi(menu_index, 0, rows.size() - 1)]
	# Hands, not a choice: the window stays open, because the next press is
	# usually the same one again.
	if row.has("kind"):
		_machine_transfer(machine, row)
		return
	if sim.set_recipe(machine, String(row["key"])):
		var made: String = Defs.item_name(int((row["outputs"] as Array)[0]["item"]))
		_notify("이제 %s%s 만든다." % [made, Defs.object_of(made)], Defs.COL_CORE)
		fx.ring(sim.cell_centre(machine_menu_cell), Defs.COL_CORE, Defs.RING_SMALL)
		audio.call("play", "build")
	else:
		audio.call("play", "select")
	close_machine_menu()

## One transfer row pressed. Said as what happened, in the world's words, and
## refused with the reason when nothing could move.
func _machine_transfer(machine: Sim.Machine, row: Dictionary) -> void:
	var centre: Vector2 = sim.machine_centre(machine)
	if String(row["kind"]) == "take":
		var taken: Dictionary = sim.take_by_hand(machine)
		if taken.is_empty():
			audio.call("play", "deny")
			return
		var parts: Array[String] = []
		for item_type: int in taken:
			parts.append("%s %d" % [Defs.ITEM_SHORT[item_type], int(taken[item_type])])
		_notify("꺼냈다 · %s" % " · ".join(parts), Defs.COL_CORE)
		fx.ring(centre, Defs.COL_CORE, Defs.RING_SMALL)
		audio.call("play", "select")
		return
	var item_type: int = int(row["item"])
	var moved: int = sim.insert_by_hand(machine, item_type, int(row["count"]))
	if moved <= 0:
		var name: String = Defs.item_name(item_type)
		if int(sim.stock.get(item_type, 0)) <= 0:
			_notify("%s%s 없다." % [name, Defs.subject(name)], Defs.COL_TEXT_DIM)
		else:
			_notify("더 들어가지 않는다.", Defs.COL_TEXT_DIM)
		audio.call("play", "deny")
		return
	sim.learn("HANDFEED")
	_notify("%s %d개를 넣었다." % [Defs.item_name(item_type), moved], Defs.COL_CORE)
	fx.ring(centre, Defs.COL_CORE, Defs.RING_SMALL)
	audio.call("play", "confirm")

func close_base_menu() -> void:
	if not base_menu_open:
		return
	base_menu_open = false
	audio.call("play", "select")

## Whichever row the cursor is on.
func _base_menu_confirm() -> void:
	var rows: Array[Dictionary] = base_rows()
	if rows.is_empty():
		return
	var row: Dictionary = rows[clampi(menu_index, 0, rows.size() - 1)]
	if String(row["kind"]) == "fuel":
		_deposit_at_core()
		# The row it was on has just gone, so the cursor lands on the craft list
		# rather than on whatever slid into its place.
		menu_index = 0
		return
	craft_selected(int(row["craft"]))

## Making something at the fire. A table rather than a branch, so the third thing
## the base can make is a row and not a rewrite.
## What the fire is in the middle of making, or "" when it is idle. Not saved:
## the longest make is three seconds, every timed make is free, and a queue that
## survives a save is a queue that needs a schema.
var craft_making: String = ""
var craft_left: float = 0.0
## And how long it was going to take, so the fire can show a ring rather than
## announce itself. Without the total there is only a countdown, and a countdown
## is a number -- which is the thing this HUD pass is getting rid of.
var craft_total: float = 0.0

## How far through the current make the fire is, 0 when it is idle. The machine
## layer draws this on the core with the same ring hand mining uses.
func craft_progress() -> float:
	if craft_making == "" or craft_total <= 0.0:
		return 0.0
	return clampf(1.0 - craft_left / craft_total, 0.0, 1.0)

func craft_selected(index: int = 0) -> void:
	var craft: Dictionary = Defs.BASE_CRAFTS[clampi(index, 0, Defs.BASE_CRAFTS.size() - 1)]
	var id: String = String(craft["id"])
	var seconds: float = float(craft.get("seconds", 0.0))
	if seconds > 0.0:
		if craft_making != "":
			_notify("아직 만드는 중이다.", Defs.COL_TEXT_DIM)
			audio.call("play", "deny")
			return
		craft_making = id
		craft_left = seconds
		craft_total = seconds
		craft_tick_at = seconds - CRAFT_TICK
		close_base_menu()
		# No banner. The fire wears a closing ring for exactly as long as this
		# takes, in the place the thing is being made -- a line of text in the
		# corner saying "만드는 중..." was a caption on a picture the game was
		# already capable of drawing. And a small tick, once a second, so the
		# ear knows the fire is working while the eye is elsewhere.
		audio.call("play", "tick")
		return
	# Whether the torch already has a slot on screen. The first torch makes the
	# slot appear, so it waits for the torch to land; the fifth does not hide a
	# slot the player is already using.
	var had_slot: bool = tool_unlocked(TOOL_TORCH)
	var made: bool = sim.craft_torch() if id == "torch" else sim.craft_food_bin()
	if not made:
		var reason: String = "이미 있다" \
			if id == "food_bin" and (sim.food_placed or sim.bin_in_hand()) \
			else "재료가 모자라다"
		_notify("%s  ·  %s" % [String(craft["name"]), reason], Defs.COL_TEXT_DIM)
		audio.call("play", "deny")
		return
	var tail: String = "  (%d개)" % sim.torches if id == "torch" else ""
	var line: String = "%s%s 만들었다.%s" % [String(craft["name"]),
		Defs.object_of(String(craft["name"])), tail]
	_land_craft(craft, line, not had_slot)

## The timed makes, landing. The pop -- the ring, the sound, the thing existing
## -- happens at the fire for objects and at her for tools, because a tool lands
## in her hand.
## Seconds between the fire's working ticks, and when the next one is due (in
## seconds left on the make). Presentation only: the make takes exactly as long
## as the table says whether or not anything ticks.
const CRAFT_TICK := 1.0
var craft_tick_at: float = 0.0

func _update_craft(delta: float) -> void:
	if craft_making == "":
		return
	craft_left -= delta
	if craft_left > 0.0:
		if craft_left <= craft_tick_at:
			craft_tick_at -= CRAFT_TICK
			audio.call("play", "tick")
		return
	var id: String = craft_making
	craft_making = ""
	craft_left = 0.0
	craft_total = 0.0
	var craft: Dictionary = {}
	for row: Dictionary in Defs.BASE_CRAFTS:
		if String(row["id"]) == id:
			craft = row
	# The ring filled: the logic lands this frame, exactly as it always did --
	# the tool is owned and in her hand the moment the make ends, so nothing that
	# reads the world waits on an animation. What follows is only what the
	# player sees and hears.
	match id:
		"shelter":
			if sim.craft_shelter_kit():
				_land_craft(craft, "긴급숙소 키트가 나왔다.  들고 가서 세우면 된다.")
		"pickaxe":
			if sim.craft_pickaxe():
				_equip(TOOL_PICKAXE)
				# The mark over the nearest seam. It was only set by picking the old
				# pickaxe up off the snow, so the one made at the fire -- the only
				# way to get it now -- never showed where to use it.
				pickaxe_hint_until = Defs.PICKAXE_HINT_SECONDS
				_land_craft(craft, "곡괭이가 손에 들어왔다.")
		"gun":
			if sim.craft_build_gun():
				_equip(TOOL_BUILD_GUN)
				sim.unlocked[Defs.M_MINER] = true
				selected_index = Defs.BUILDABLE.find(Defs.M_MINER)
				menu_index = maxi(selected_index, 0)
				_land_craft(craft, "건물건설총이 손에 들어왔다.  채굴장을 세울 수 있다.")

## --- Arrivals -------------------------------------------------------------------
## A made thing leaving the fire: the ring's pulse and a small pop at the fire,
## then either the object flying into her hands (a tool, a torch) or tipping out
## onto the snow beside the fire (a kit, a bin). The table says which (`landing`).
func _land_craft(craft: Dictionary, line: String, reveal: bool = true) -> void:
	var fire: Vector2 = sim.core_centre()
	WorldProgress.complete(fx, fire, Defs.COL_CORE, Grid.px(0.46))
	audio.call("play", "pop")
	var key: String = String(craft.get("icon", ""))
	var icon := func(canvas: CanvasItem, rect: Rect2) -> void:
		Icons.draw_thing(canvas, rect, key)
	if String(craft.get("landing", "")) == "hand":
		present_to_hand(fire, icon, Defs.COL_CORE, _tool_for_craft(String(craft["id"])), line,
			reveal)
		return
	# Onto the snow: one piece arcs from the fire to where it now lies, so the eye
	# is taken to the thing it is about to be told to pick up.
	for cell: Vector2i in sim.drops:
		var kind: int = int(sim.drops[cell])
		if kind == Sim.DROP_KIT_SHELTER or kind == Sim.DROP_FOOD_BIN:
			fx.stream(fire, sim.cell_centre(cell), Defs.COL_CORE, 1)
	_notify(line, Defs.COL_CORE)

## Which tool slot a craft fills, or -1.
func _tool_for_craft(id: String) -> int:
	match id:
		"pickaxe": return TOOL_PICKAXE
		"gun": return TOOL_BUILD_GUN
		"torch": return TOOL_TORCH
	return -1

## Tools whose slot is waiting for the thing in the air to land. The slot is
## already hers -- `tool_unlocked` says so and Z already works -- but the hotbar
## draws it only when the object reaches her, so the slot appearing and the
## pickaxe arriving are one event rather than two.
var presenting_tools: Dictionary = {}

func present_to_hand(from: Vector2, icon: Callable, tint: Color, tool: int = -1,
		line: String = "", reveal: bool = true) -> void:
	if tool >= 0 and reveal:
		presenting_tools[tool] = true
	fx.acquire(from, player, icon, tint, func() -> void:
		if tool >= 0:
			presenting_tools.erase(tool)
			hud.call("pulse_slot", TOOLS.find(tool))
		audio.call("play", "chime")
		if line != "":
			_notify(line, Defs.COL_CORE))

## Everything in flight between one run and the next: things in the air, the
## window's NEW marks, and the fire's current make. None of it is saved -- the
## make is at most three seconds -- so a new run or a load starts with an idle
## fire. (It used not to: a make started before "처음부터" finished in the new
## world, three seconds in, out of a fire that had never been asked.)
func _clear_presentations() -> void:
	presenting_tools.clear()
	base_fresh.clear()
	craft_making = ""
	craft_left = 0.0
	craft_total = 0.0
	craft_tick_at = 0.0
	if fx != null:
		fx.clear_flights()

## Puts a tool in her hand by name, if she owns it.
func _equip(tool: int) -> void:
	var index: int = TOOLS.find(tool)
	if index >= 0 and tool_unlocked(tool):
		tool_index = index
		_on_tool_selected()

## Handing the fuel over, and showing it go in. The pieces fly out of her arms
## and are pulled into the core, because "the number in the corner changed" is
## not a thing happening -- and this is the action the whole first ten minutes
## is built around.
func _deposit_at_core() -> void:
	if not sim.has_fuel():
		_notify("넣을 열석이 없다.", Defs.COL_TEXT_DIM)
		audio.call("play", "deny")
		return
	# Short of the next step. Refused rather than half-paid: a fire that takes two
	# of the three stones it wants has spent the material and moved nothing, and
	# the player cannot see where it went.
	if not sim.can_feed_base():
		_notify("불이 아직 받아들이지 않는다.  열석이 %d개 더 필요하다."
			% (sim.stones_to_next() - int(sim.stock.get(Defs.ITEM_HEATSTONE, 0))),
			Defs.COL_TEXT_DIM)
		audio.call("play", "deny")
		return
	_deposit_level_before = sim.base_level
	var moved: Dictionary = sim.deposit_fuel()
	var target: Vector2 = sim.core_centre()
	var parts: Array[String] = []
	for item_type: int in moved:
		var count: int = int(moved[item_type])
		fx.stream(player.position + Vector2(0, -10.0), target,
			Defs.ITEM_COLORS[item_type], mini(count, 8))
		parts.append("%s %d" % [Defs.ITEM_NAMES[item_type], count])
	# The stones going in are the picture (the stream), the fire catching is the
	# sound. The "열석 +N" label that stood over the fire is gone: `_on_fuel_added`
	# already says +N, and on a deposit that grows the fire it says nothing.
	fx.ring(target, Defs.COL_CORE, Defs.RING_MEDIUM)
	shake = maxf(shake, Defs.FX_QUIET)
	audio.call("play_at", "whoomp", target)
	_notify("불에 넣었다  ·  %s" % " · ".join(parts), Defs.COL_CORE)

## Where the thing in her arms would stand if she put it down now: its anchor,
## with the footprint laid down in front of her.
func kit_anchor() -> Vector2i:
	match sim.carried_kit:
		Defs.KIT_FOOD:
			return ahead_anchor(Defs.FOOD_BIN_SIZE)
		Defs.KIT_SHELTER:
			return ahead_anchor(Defs.SHELTER_SIZE)
	return target_cell()

func _place_kit(_cell: Vector2i) -> void:
	var kit: int = sim.carried_kit
	var cell: Vector2i = kit_anchor()
	if kit == Defs.KIT_FOOD:
		if sim.place_food_bin(cell):
			_step_clear()
			_notify("사료 상자를 놓았다.", Defs.COL_CORE)
			fx.ring(Grid.rect_centre(sim.food_rect()), Defs.COL_CORE, Defs.RING_MEDIUM)
			audio.call("play", "finish")
			return
		if not sim.can_touch(cell):
			_notify("여기는 불이 닿지 않는다.", Defs.COL_TEXT_DIM)
		else:
			_notify("여기에는 놓을 수 없다.", Defs.COL_TEXT_DIM)
	elif kit == Defs.KIT_SHELTER:
		if sim.place_shelter(cell):
			_step_clear()
			_notify("잘 곳을 세웠다.  밤에는 여기서 쉬면 된다.", Defs.COL_CORE)
			fx.ring(Grid.rect_centre(sim.shelter_rect()), Defs.COL_CORE, Defs.RING_LARGE)
			audio.call("play", "finish")
			return
		if sim.shelter_too_close(cell):
			_notify("불에 너무 가깝다.  조금 떨어진 곳에 세워야겠다.", Defs.COL_TEXT_DIM)
		elif not sim.shelter_warm(cell):
			_notify("여기는 불이 닿지 않는다.  불 가까이에 세워야겠다.", Defs.COL_TEXT_DIM)
		else:
			_notify("여기에는 세울 수 없다.", Defs.COL_TEXT_DIM)
	audio.call("play", "deny")

func _try_build() -> void:
	if player.locked:
		return
	var type: int = selected_type()
	var cell: Vector2i = build_anchor(type)
	if sim.build(type, cell, build_dir, body_cells()):
		var at: Vector2 = sim.machine_centre_at(cell)
		fx.ring(at, Defs.machine_color(type), Defs.RING_MEDIUM)
		fx.burst(at, Defs.machine_color(type), 8)
		shake = maxf(shake, Defs.FX_MEDIUM)
		audio.call("play", "build")

## Switching a belt to its next tier.
## Steps through the debug time multipliers. Engine.time_scale is global, so this
## moves the whole game at once rather than just the simulation.
## --- Zoom keys -----------------------------------------------------------------
## The two keys next to each other on every layout: minus shrinks, equals grows.
## Shift moves the same pair from the world to the HUD, which is why they are one
## function -- the pair has to stay a pair, and splitting it across two handlers
## is how one of them ends up bound and the other forgotten.
##
## Read from `physical_keycode`, not `keycode`. Shift turns minus into underscore
## and equals into plus, so the character the key produces is not the key: a
## handler written against KEY_MINUS simply stops firing the moment Shift is
## held, which is exactly when the HUD binding is wanted. The numpad's own pair
## is accepted too, and it does not change under Shift.
##
## One step is the same step the settings sliders move in, so nudging with the
## keyboard and dragging the slider land on the same values.
func _zoom_key(key: InputEventKey) -> bool:
	var physical: int = key.physical_keycode
	var direction: float = 0.0
	if physical == KEY_MINUS or physical == KEY_KP_SUBTRACT:
		direction = -Defs.UI_SCALE_STEP
	elif physical == KEY_EQUAL or physical == KEY_KP_ADD:
		direction = Defs.UI_SCALE_STEP
	else:
		return false
	# Ctrl is the world, always: Ctrl++ is Ctrl+Shift+= on most keyboards, and
	# a factory player reaching for the browser's zoom chord means the map.
	zoom_by(direction, key.shift_pressed and not key.ctrl_pressed)
	return true

## One step of zoom, in or out, whether it arrived on a key or under a thumb on
## the wheel. Split out so the two inputs cannot drift apart: a wheel that ran
## its own arithmetic would be a second set of limits, a second step size and a
## second answer to what Shift means.
func zoom_by(direction: float, ui: bool) -> void:
	if is_zero_approx(direction):
		return
	if ui:
		set_ui_scale(ui_scale + direction)
		_notify("화면 UI 크기 %d%%" % int(round(ui_scale * 100.0)), Defs.COL_MACHINE_EDGE)
	else:
		set_game_scale(game_scale + direction, true)
		_notify("게임 화면 크기 %d%%" % int(round(game_scale * 100.0)), Defs.COL_MACHINE_EDGE)
	audio.call("play", "select")

## The factory debug overlay (Factory Interaction Pass 01). Its own key because
## every F key is taken; ` is where debug consoles live in most games.
func toggle_debug_overlay() -> bool:
	machine_layer.debug_overlay = not machine_layer.debug_overlay
	_notify("공장 디버그 %s" % ("켬" if machine_layer.debug_overlay else "끔"), Defs.COL_DANGER)
	return machine_layer.debug_overlay

func cycle_debug_speed() -> int:
	speed_index = (speed_index + 1) % Defs.DEBUG_SPEEDS.size()
	Engine.time_scale = Defs.DEBUG_SPEEDS[speed_index]
	_notify("디버그 %.0f배속" % Defs.DEBUG_SPEEDS[speed_index],
		Defs.COL_DANGER if speed_index > 0 else Defs.COL_TEXT_DIM)
	audio.call("play", "select")
	return speed_index

func debug_speed() -> float:
	return Defs.DEBUG_SPEEDS[speed_index]

## Opens everything and fills the bank. The second debug tool, and the one that
## makes the mid-game reachable for inspection at all: half the interface only
## exists once a machine is unlocked, so screens like the build list could not be
## looked at without playing to them first.
func debug_unlock_all() -> void:
	# A fire first. Half of what this key grants needs somewhere to be delivered
	# to, and a world with every machine unlocked and no core is a world where
	# none of them can be looked at doing their job.
	if not sim.base_placed:
		# Through the same door the opening uses. Hand-placing it here put the
		# base wherever she happened to be standing, and the base's cell is
		# the centre every ring in the world is measured from.
		sim.deploy_base()
		_step_clear()
	for type: int in Defs.BUILDABLE:
		sim.unlocked[type] = true
	for item_type: int in Defs.COUNTED_ITEMS:
		sim.stock[item_type] = 500
	# Torches too. They are a craft rather than a stock item, so filling the bank
	# left the one tool that decides what is reachable out past the fire still
	# behind a trip to the base menu -- and this key exists so that looking at
	# something does not cost a playthrough.
	sim.torches = maxi(sim.torches, 5)
	# And a crew. Everything else this key grants can be checked from a
	# screenshot the moment it is pressed; cats cannot, because getting one means
	# walking out to a frozen one and carrying it home at half speed, and that is
	# most of a twelve minute day. Verifying anything about how a cat is drawn
	# meant playing the game to the point of having one, several times, and the
	# day kept running out first.
	sim.grant_cats(maxi(0, Defs.DEBUG_CATS - sim.cats.size()))
	# And coins. There is no way to earn one yet, so without this the slot machine
	# is a window with three buttons that all refuse -- and a 0.5% grade cannot be
	# looked at by anyone at all.
	sim.coins = maxi(sim.coins, Defs.DEBUG_COINS)
	# And the pickaxe, which is not in BUILDABLE and so was the one thing "unlock
	# everything" did not unlock. Its slot opens on the kit being emptied, so a
	# debug world starts with the kit behind her -- otherwise the key grants every
	# machine in the game and leaves her unable to break a rock.
	sim.kit_searched = maxi(sim.kit_searched, 2)
	sim.has_gun = true
	sim.has_pickaxe = true
	_notify("디버그 전체 해금", Defs.COL_DANGER)
	audio.call("play", "confirm")

## The standard scenario in one key: two miners on the first two starter seams
## facing north, a cat working each, a third left idle. TESTS.md calls this
## `real test`, and building it by hand is a dozen timed key holds -- one hold
## that lands Grim a cell off puts a cat on the ore instead of the miner, and the
## run afterwards looks exactly like a game that will not produce. A test rig
## that fails the way a bug fails is worse than no rig.
##
## North matters and is the reason this key exists at all rather than a scatter
## of miners. A miner emits into the cell it faces; on adjacent seams facing east
## the left one emits into the right one and the right one into the third seam,
## so both jam. Facing north they drop onto open floor for the idle cat to haul.
func debug_scenario() -> void:
	debug_unlock_all()
	# And the opening, which holds the day's clock at 05:00 until it is over. A
	# scenario key that leaves the clock stopped cannot be used to look at
	# anything that happens later in a day -- dusk, night, the morning card --
	# and every check of those had to be done by playing the tutorial first.
	finish_tutorial()
	# Whatever Grim was holding goes down first, or assigning it below would drop
	# it silently and leave the player carrying a cat that is standing elsewhere.
	if sim.carried_cat != null:
		sim.drop_cat(player.position)
	var north := Vector2i(0, -1)
	for index in 2:
		var cell: Vector2i = sim.core_cell + Sim.STARTER_PATCH[index]
		if sim.machine_at(cell) == null:
			sim.build(Defs.M_MINER, cell, north)
	# Through the same door the player uses, so this cannot drift away from what
	# carrying a cat over and putting it down actually does.
	for cell: Vector2i in sim.idle_miner_cells():
		var spare: Sim.Cat = null
		for cat: Sim.Cat in sim.cats:
			if not cat.has_job():
				spare = cat
				break
		if spare == null:
			break
		sim.carried_cat = spare
		sim.place_cat(cell)
	_notify("디버그 시나리오 · 채굴장 2대 · 고양이 배치", Defs.COL_DANGER)
	audio.call("play", "confirm")

## Shows the touch pad on a machine that says it has no touchscreen.
##
## The pad appears when `DisplayServer.is_touchscreen_available()` says so, which
## is the right rule for players and a wall for testing: a desktop browser with
## touch emulation turned on still answers no, so every automated pass over the
## phone controls was running against a screen that had none of them. The choice
## was to test the pad through a key or not to test it, and an untested pad is
## how "the base does nothing on mobile" survived to a player.
##
## Only the visibility. Everything downstream -- the buttons, the joystick, the
## default UI scale -- already reads `touch.visible` rather than asking the
## display again, so this is the same pad a phone gets.
func debug_pad() -> void:
	if touch == null:
		return
	touch.call("set_controls_visible", not touch.visible)
	load_settings()
	_notify("디버그 터치 패드 %s" % ("켬" if touch.visible else "끔"), Defs.COL_DANGER)
	audio.call("play", "select")

## A belt that ends in the open, and a boulder to break, both within a step.
##
## Both of these are easy to state and awkward to reach. A dead end needs a belt
## laid where nothing is, which is the one place the player has no reason to lay
## one; a boulder needs walking until a boulder happens to be in front of her.
## Assembling either by timed key holds puts the arrangement slightly wrong about
## as often as it puts it right, and a slightly wrong arrangement produces
## nothing -- which on screen is indistinguishable from the feature not working.
##
## So the key builds the arrangement through the same doors the player uses
## (`build`, `drop_item`) and moves her to it. `test_debug` pins what it leaves
## behind, because a debug key that quietly stops staging what it promises sends
## the next look at the wrong conclusion.
func debug_spill() -> void:
	debug_unlock_all()
	if sim.carried_cat != null:
		sim.drop_cat(player.position)
	# Warm and lit first. What this stages is a thing to *look* at, and the first
	# version of this key put her at 31% warmth inside white fog, where a working
	# feature and a missing one look exactly alike.
	sim.stones_in = maxi(sim.stones_in, int(Defs.BASE_LEVELS[-1]["stones"]))
	sim._refresh_radius()
	player.warmth = 100.0

	# The run used to be anchored to the nearest boulder, because the boulder was
	# the one thing here that could not be moved. There are no boulders as of
	# 1.0.28, so the anchor is a fixed offset from the fire -- which is what the
	# boulder was standing in for anyway: somewhere near enough to walk to and
	# far enough that the arrangement is not sitting on the base.
	# Offsets in tiles, turned into cells. Nine tiles east rather than six: the
	# run starts six tiles back from here and one down, which was the tile under
	# a fire one tile across, and is inside a base four tiles across (Grid v2).
	var anchor: Vector2i = sim.core_cell + Vector2i(9, 0) * Grid.SCALE

	# A run of belt one row below it, ending in the open a couple of cells short
	# of her -- so the pile it makes and where she is standing are on the same
	# screen at the same zoom.
	var start_cell: Vector2i = anchor + Vector2i(-6, 1) * Grid.SCALE
	var run := 4 * Grid.SCALE
	for index in run + 2 * Grid.SCALE:
		var cell: Vector2i = start_cell + Vector2i(index, 0)
		sim.remove_machine(cell)
		sim.erase_ore_at(cell)
		sim.ground.erase(cell)
		sim.ground_stack.erase(cell)
		sim.mined_rocks[Grid.tile_of(cell)] = true
	var built := 0
	for index in run:
		if sim.build(Defs.M_BELT, start_cell + Vector2i(index, 0), Vector2i.RIGHT):
			built += 1
	# Loaded from the back, spaced the way the mover spaces them: appending at the
	# same `t` makes the spacing rule clamp them into one place, and one item does
	# not show a pile.
	var belt: Sim.Machine = sim.machine_at(start_cell)
	var seeded := 0
	if belt != null:
		for index in 6:
			belt.items.append({"type": Defs.ITEM_HEATSTONE,
				"t": 1.0 - float(index) * Defs.belt_gap_cells()})
			seeded += 1
	# The carried material back to nothing, against the 500 of everything the
	# unlock key grants. What this key stages is a pile of heat stone arriving,
	# and six arriving does not show on a counter that already reads 500.
	sim.stock[Defs.ITEM_HEATSTONE] = 0

	# One cell west of the anchor, looking east, so she is beside the open end
	# rather than on top of it.
	player.position = sim.cell_centre(anchor + Vector2i(-1, 0))
	for prop_set: Dictionary in [sim.frozen_cats, sim.debris]:
		for origin: Vector2i in prop_set.keys():
			if sim.prop_rect(origin).intersects(Rect2i(start_cell - Vector2i(2, 2),
					Vector2i(run + 3 * Grid.SCALE + 4, 5))):
				prop_set.erase(origin)
	player.facing = Vector2i.RIGHT
	tool_index = TOOL_PICKAXE
	_notify("디버그 쏟기 · 벨트 %d칸 · 자원 %d개" % [built, seeded], Defs.COL_DANGER)
	audio.call("play", "confirm")

## A closed rectangle of belt, so every turn a belt can make is on screen at once.
##
## Belts pick between a straight tile and a corner by looking at what feeds them,
## which means the picture depends on the neighbours rather than on the belt --
## and a rule like that is only really checked by laying belts down and looking.
## Doing that by hand takes a couple of dozen presses each time, and a run built
## by timed key holds fails in ways that look exactly like the game being broken.
##
## A loop rather than a line because it contains all four corner cases, both
## handednesses, and a straight run in each direction, which is everything the
## drawing can get wrong. `test_belt` pins the choice; this is for looking at the
## seams, which no assertion is going to judge.
func debug_belt_loop() -> void:
	debug_unlock_all()
	var origin: Vector2i = sim.core_cell + Vector2i(-3, 3) * Grid.SCALE
	var span := Vector2i(6, 4) * Grid.SCALE
	# Clockwise: east along the top, south down the right, west along the bottom,
	# north up the left. Each belt points the way the loop travels, so the corners
	# are made by the neighbours rather than by anything stored here.
	var runs: Array[Array] = [
		[Vector2i(0, 0), Vector2i(1, 0), span.x],
		[Vector2i(span.x, 0), Vector2i(0, 1), span.y],
		[Vector2i(span.x, span.y), Vector2i(-1, 0), span.x],
		[Vector2i(0, span.y), Vector2i(0, -1), span.y],
	]
	var built := 0
	for run: Array in runs:
		var at: Vector2i = origin + (run[0] as Vector2i)
		var step: Vector2i = run[1]
		for _index in int(run[2]):
			sim.remove_machine(at)
			# Ore too. The first run of this landed half built because seams sat
			# under it, and a tool that sometimes produces the arrangement it
			# promises is worse than no tool: a gap in the loop looks exactly
			# like a corner the drawing failed to make.
			sim.erase_ore_at(at)
			if sim.build(Defs.M_BELT, at, step):
				built += 1
			at += step
	_notify("디버그 벨트 고리 · %d칸" % built, Defs.COL_DANGER)
	audio.call("play", "confirm")

## The crowded version: eight cats and a miner on every seam that will take one.
##
## The standard scenario is three cats, which is the arrangement to watch when
## asking whether a factory runs. It is the wrong one for asking whether cats
## come apart while they walk -- that needs traffic, several animals crossing at
## once, some working and some off to eat. Separate key rather than a bigger
## `debug_scenario`, because `real test` is defined as three.
func debug_crowd() -> void:
	debug_unlock_all()
	if sim.carried_cat != null:
		sim.drop_cat(player.position)
	var north := Vector2i(0, -1)
	# Any seam, not a named resource. This read ITEM_CRYSTAL, and the day crystal
	# moved out to the middle of the game the key silently built nothing -- the
	# crowd it exists to make was eight cats standing around. A debug key that
	# quietly stops working is worse than one that is missing.
	for cell: Vector2i in sim.ore_nodes.keys():
		if sim.machine_at(cell) != null:
			continue
		if sim.ore_tiles_from_core(cell) > 6.0:
			continue
		sim.build(Defs.M_MINER, cell, north)
	sim.grant_cats(maxi(0, 8 - sim.cats.size()))
	for cell: Vector2i in sim.idle_miner_cells():
		var spare: Sim.Cat = null
		for cat: Sim.Cat in sim.cats:
			if not cat.has_job():
				spare = cat
				break
		if spare == null:
			break
		sim.carried_cat = spare
		sim.place_cat(cell)
	_notify("디버그 혼잡 · 고양이 %d마리" % sim.cats.size(), Defs.COL_DANGER)

## One frozen cat, on the tile she is facing.
##
## Checking the rescue in a browser meant walking four tiles east, one north,
## turning to face east and pressing Z -- and when any of that landed her half a
## tile off, Z fell through to the build gun and the run looked exactly like a
## rescue that does not work. It happened on the first attempt. The world is
## seeded per run, so the walk cannot be written down once and trusted.
##
## The whole flow after this point is real: she carries it at half speed, has to
## get it within two tiles of the core, and the ice takes its twelve seconds.
func debug_rescue() -> void:
	if sim.carried_frozen:
		_notify("이미 안고 있습니다", Defs.COL_TEXT_DIM)
		return
	var cell: Vector2i = Grid.ahead(player.position, player.facing, Defs.PROP_SIZE).position
	var free := true
	for covered: Vector2i in Grid.cells_in(sim.prop_rect(cell)):
		if sim.is_structure(covered):
			free = false
	if not free:
		cell = player.cell() + Vector2i(1, 0)
	sim.frozen_cats[cell] = 0.0
	_notify("디버그 구조 · 얼어붙은 고양이를 앞에 두었습니다", Defs.COL_DANGER)
	fx.ring(sim.prop_centre(cell), Defs.COL_ICE, 22.0)

## All five pieces of the ship, in a row in front of her.
##
## Five rather than one because the five shapes are the whole point of five
## generated pictures, and looking at them one run at a time means walking to
## the eleventh ring five times over. Checking something should not cost more
## than building it did.
func debug_debris() -> void:
	var step: Vector2i = player.facing
	if step == Vector2i.ZERO:
		step = Vector2i(1, 0)
	# Sideways from her, so a row of five does not run away over the horizon in
	# the direction she happens to be looking.
	var across := Vector2i(-step.y, step.x)
	var origin: Vector2i = Grid.ahead(player.position, step, Defs.PROP_SIZE).position
	for shape in Defs.DEBRIS_SHAPES:
		sim.debris[origin + across * (shape - 2) * Grid.SCALE] = shape
	_notify("디버그 · 로켓잔해 %d조각을 앞에 두었습니다" % Defs.DEBRIS_SHAPES, Defs.COL_DANGER)

## To the signpost, with a torch lit.
##
## 냥마을 is forty-three cells out through white fog, which is a two-minute walk
## and a torch each way -- and the third time a check costs that, the check stops
## happening. This puts her at the board with the light on, which is where the
## walk was going to end anyway.
func debug_village() -> void:
	# The hidden route, made visible for the look this key is for.
	if not sim.story_enabled:
		sim.story_enabled = true
		sim._generate_village()
	debug_unlock_all()
	sim.torches = maxi(sim.torches, 5)
	# And the fire fed until its circle covers the walk. Written as stones rather
	# than as a radius, because the radius is derived from them and recomputed
	# every time the fire is touched -- a radius assigned here is back to seven
	# on the next frame, which is what the first version of this key did.
	#
	# Not a shortcut past the design: the fog is what makes the trail worth
	# having, and this is the run where the fire is big enough to have reached
	# out here. A check that can only be made two cells at a time is a check
	# nobody makes twice.
	while sim.warm_radius < 60.0 and sim.stones_in < 100000:
		sim.stones_in += 100
		sim._refresh_radius()
	player.position = sim.prop_centre(sim.sign_cell) + Vector2(0.0, float(Grid.TILE))
	player.facing = Vector2i(0, -1)
	sim.mark_explored(sim.sign_cell, Defs.SIGHT_RADIUS)
	_notify("디버그 · 표지판 앞입니다", Defs.COL_DANGER)

func _cycle_recipe() -> void:
	if player.locked:
		return
	var cell: Vector2i = target_cell()
	var machine = sim.machine_at(cell)
	if machine == null:
		return
	cell = machine.cell
	if machine.type == Defs.M_BELT:
		var tier: int = sim.cycle_belt_tier(cell)
		if tier < 0:
			_notify("구리광석이 모자라다.", Defs.COL_DANGER)
			audio.call("play", "deny")
			return
		_notify("%s · %.0f배 속도" % [Defs.BELT_TIERS[tier]["name"], Defs.BELT_TIERS[tier]["speed"]],
			Defs.COL_CORE)
		fx.ring(sim.cell_centre(cell), Defs.COL_BELT_RIM, Defs.RING_MEDIUM)
		audio.call("play", "build")
		return
	# The belt tier is all F does now. The exchanger was the only other machine
	# with something to switch, and its two recipes went with it.

func _try_demolish() -> void:
	if player.locked:
		return
	# Both hands are busy. Letting X pull up a machine while a cat is being
	# carried was the one way to hold two things at once.
	if sim.carried_cat != null:
		_notify("고양이를 안고 있어서 손이 모자라다.", Defs.COL_TEXT_DIM)
		audio.call("play", "deny")
		return
	var cell: Vector2i = target_cell()
	var standing: Sim.Machine = sim.machine_at(cell)
	if standing != null:
		cell = standing.cell
	if sim.demolish(cell):
		var at: Vector2 = Grid.centre(cell)
		fx.burst(at, Defs.COL_TEXT_DIM, 5)
		audio.call("play", "remove")
	else:
		_notify("거둘 설비가 없다.", Defs.COL_TEXT_DIM)

func _on_fuel_added(amount: int, cell: Vector2i, item_type: int) -> void:
	var at: Vector2 = sim.machine_centre_at(cell)
	fx.ring(at, Defs.COL_CORE, Defs.RING_SMALL)
	# A small +N, unless this deposit grew the fire: then the fire's own swell
	# and its level plate are the answer, and a number over it is one label too
	# many. (`_refresh_radius` runs before this signal, so the level has moved.)
	if sim.base_level <= _deposit_level_before:
		fx.popup(at, "+%d" % amount, Defs.ITEM_COLORS[item_type])

## Something reached the core. Quieter than feeding the fire, and it says what
## arrived rather than "+5" -- the number belonged to a burn that no longer
## happens here, and a delivery that still shouted the heat figure would be the
## old behaviour with the effect removed.
func _on_item_delivered(item_type: int, cell: Vector2i) -> void:
	var at: Vector2 = Grid.centre(cell)
	fx.popup(at, Defs.ITEM_SHORT[item_type], Defs.ITEM_COLORS[item_type])
	fx.ring(at, Defs.ITEM_COLORS[item_type], Defs.RING_SMALL)
	# At the core, not everywhere: the factory is heard from where she stands,
	# and not at all from the shelter.
	audio.call("play_at", "deliver", at)

## A rig finished a piece of work: a small clink at it. Heard only nearby, a few
## at a time (Audio.RULES), and never in the shelter.
func _on_machine_worked(cell: Vector2i, _type: int) -> void:
	audio.call("play_at", "clink", sim.machine_centre_at(cell))

func _on_build_rejected(reason: String, cell: Vector2i) -> void:
	# One channel only. Showing the same reason both here and in the centre
	# banner produced two overlapping copies of the same string.
	fx.popup(Grid.origin(cell) + Vector2(float(Grid.CELL) * 0.5, -8.0), reason,
		Color8(255, 154, 143), true)
	fx.ring(Grid.centre(cell), Defs.COL_DANGER, 14.0)
	audio.call("play", "deny")

func _on_warmth_changed(radius: float) -> void:
	if state != State.PLAY:
		return
	# The panel already carries this number. Printing it in the world drew it
	# straight across the core at 1.22:1, defacing the one hero object.
	fx.ring(sim.core_centre(), Defs.COL_CORE, Grid.px(radius) * 0.12)

## The clock as the status panel says it, so a log line and the screen agree.
func clock_text() -> String:
	var seconds: int = int(ceil(maxf(time_left, 0.0)))
	return "%02d:%02d" % [seconds / 60, seconds % 60]

## `life` is per message rather than one constant for all of them: an unlock
## has to outlast a refusal, and a single number cannot say both.
func _notify(text: String, color: Color, life: float = MESSAGE_LIFE) -> void:
	# Repeats refresh rather than stack. Something said twice in two frames is one
	# event, which is the same rule the log already keeps.
	for entry: Dictionary in messages:
		if String(entry["text"]) == text:
			entry["life"] = life
			message = text
			message_life = life
			note_log(text, color)
			return
	messages.append({"text": text, "color": color, "life": life})
	# Four is what fits above the hotbar without becoming a wall of text. The
	# oldest goes, because the newest is the one the player has not read.
	while messages.size() > MESSAGE_MAX:
		messages.pop_front()
	message = text
	message_life = life
	hud.set("message_color", color)
	note_log(text, color)

## --- Persistence ----------------------------------------------------------
## The run seed is stored, so the same world is rebuilt and only the player's
## changes need to travel in the file.
func save_game(announce: bool = true, slot: int = 0) -> bool:
	var config := ConfigFile.new()
	config.set_value("motorio", "schema", SAVE_SCHEMA)
	# The slot list has to be readable without loading a run, so what the picker
	# shows lives beside the state rather than inside it.
	config.set_value("motorio", "card", {
		"saved_at": Time.get_unix_time_from_system(),
		"day": day_number,
		"stones": sim.stones_in,
		"machines": _slot_thumbnail(),
	})
	config.set_value("motorio", "state", {
		"seed": run_seed,
		"day": day_number,
		"time_left": time_left,
		"day_start_stones": day_start_stones,
		"day_start_collected": day_start_collected,
		"px": player.position.x,
		"py": player.position.y,
		"warmth": player.warmth,
		"mission": mission,
		# Which rungs have appeared and which are behind us. A track that reopened
		# on load would tell a player with ten cats to go and look for life.
		"missions_open": missions_open,
		"missions_done": missions_done,
		# And what the fire's window has already shown her, so a reload does not
		# hang a "!" over a recipe she made an hour ago.
		"base_seen": base_seen,
		# Which quests are finished is already in missions_open/missions_done and in
		# the enum; this is only the order they finished in, so the window lists
		# them the way they happened. Optional on load -- an older save comes back
		# with its finished quests simply unordered, which is why the schema does
		# not move for it.
		"quests_at": quests_at,
		"quest_order": quest_order,
		"frozen_seen": frozen_seen,
		"sim": sim.to_save(),
	})
	# Never over a run from another schema without keeping it first.
	backup_old_save(slot)
	if config.save(slot_path(slot)) != OK:
		return false
	if announce:
		_notify("저장했습니다", Defs.COL_CORE)
	return true

## The picture on a save slot: the factory's own shape, as cells and colours.
##
## Not a screenshot. Capturing the viewport needs a renderer, which headless has
## none of -- the repository already has a lesson about assuming otherwise -- and
## a PNG of a screen is kilobytes per slot. The factory layout is the thing that
## actually distinguishes one run from another, and it is already in the save;
## this is a few dozen bytes and draws itself.
func _slot_thumbnail() -> Array:
	var cells: Array = []
	for cell: Vector2i in sim.machines:
		var machine = sim.machines[cell]
		var offset: Vector2i = cell - sim.core_cell
		# Only what fits the little window, so a distant outpost cannot stretch
		# the drawing until the base is a single dot.
		if absf(float(offset.x)) > 24.0 or absf(float(offset.y)) > 24.0:
			continue
		cells.append([offset.x, offset.y, machine.type])
		if cells.size() >= 220:
			break
	return cells

var slot_list: Array[Dictionary] = []

## What is in each slot, for the picker. Empty slots come back with exists false
## rather than being skipped, so the list always shows every slot a player has.
##
## It opens every slot's file, so the list on screen is not this but `slot_list`: what it said when the list was opened, or after a save
## into it. Drawn from here, the picker read thirty-one files every time it was painted (#230).
func slot_cards() -> Array[Dictionary]:
	var cards: Array[Dictionary] = []
	for slot in SAVE_SLOTS:
		var config := ConfigFile.new()
		# "stones", not "heat": that is the key `save_game` writes and the key the
		# slot row reads. It was spelled "heat" here and nowhere else, so every
		# slot in the picker has been drawing 열석 0개 -- one word, in the one
		# place no test looked, on the screen whose whole job is telling two saves
		# apart. The name for this is the one the game settled on in 1.0.5, when
		# heat stopped being a currency and the stones themselves became the count.
		var card := {"slot": slot, "exists": false, "day": 0, "stones": 0,
			"saved_at": 0.0, "machines": []}
		var schema: int = int(config.get_value("motorio", "schema", -1)) \
			if config.load(slot_path(slot)) == OK else -1
		# A run from before Grid v2 is still a run: it is listed, and loading it
		# migrates it. Its little map is in tiles, so it is drawn at the scale of
		# cells like every other card.
		if schema == SAVE_SCHEMA or SaveMigration.reads(schema):
			var stored: Dictionary = config.get_value("motorio", "card", {})
			card["exists"] = true
			card["day"] = int(stored.get("day", 0))
			card["stones"] = int(stored.get("stones", 0))
			card["saved_at"] = float(stored.get("saved_at", 0.0))
			var shape: Array = stored.get("machines", [])
			if schema == SaveMigration.FROM:
				var scaled: Array = []
				for row: Array in shape:
					scaled.append([int(row[0]) * Grid.SCALE, int(row[1]) * Grid.SCALE, row[2]])
				shape = scaled
			card["machines"] = shape
		cards.append(card)
	return cards

## "8월 6일 14:32". Local time, because a player reading their own save list is
## not thinking in UTC.
static func slot_when(saved_at: float) -> String:
	if saved_at <= 0.0:
		return ""
	var when: Dictionary = Time.get_datetime_dict_from_unix_time(
		int(saved_at) + Time.get_time_zone_from_system().get("bias", 0) * 60)
	return "%d월 %d일  %02d:%02d" % [int(when["month"]), int(when["day"]),
		int(when["hour"]), int(when["minute"])]

func load_game(slot: int = 0) -> bool:
	var config := ConfigFile.new()
	if config.load(slot_path(slot)) != OK:
		return false
	# A schema change means the shape of the data moved; starting fresh is safer
	# than half-restoring a run into a game that no longer matches it -- but the
	# old file is kept, never written over.
	#
	# The one exception is the schema right before Grid v2, which is read through
	# SaveMigration: the same world, counted on a finer grid. Copied aside first
	# all the same.
	var schema: int = int(config.get_value("motorio", "schema", -1))
	migration_report = {}
	if schema != SAVE_SCHEMA and not SaveMigration.reads(schema):
		backup_old_save(slot)
		return false
	var data: Dictionary = config.get_value("motorio", "state", {})
	if data.is_empty():
		return false
	var pending: Dictionary = {}
	if schema != SAVE_SCHEMA:
		backup_old_save(slot)
	if schema == SaveMigration.FROM:
		pending = SaveMigration.convert(data)
		data = pending["state"]
	run_seed = int(data.get("seed", run_seed))
	# As for a new run, but for a save that had been shown the hidden route: its village is part of the world from the start, before what the
	# player has moved since is put where they left it.
	sim.story_enabled = Defs.STORY_ON_MAIN_PATH or bool((data.get("sim", {}) as Dictionary).get("story_enabled", false))
	sim.setup(run_seed)
	sim.from_save(data.get("sim", {}))
	if not pending.is_empty():
		migration_report = SaveMigration.settle(sim, pending)
	SaveMigration.settle_nodes(sim, migration_report, schema)
	_forget_the_moment()
	day_number = int(data.get("day", 1))
	time_left = float(data.get("time_left", Defs.DAY_SECONDS))
	day_start_stones = int(data.get("day_start_stones", 0))
	day_start_collected = data.get("day_start_collected", {})
	player.position = Vector2(float(data.get("px", 0.0)), float(data.get("py", 0.0)))
	# A run saved while she was indoors comes back outdoors. `indoors` is a
	# moment rather than a fact about the world, so it is not saved -- and
	# loading into the room without it would put her in an unlit void six hundred
	# cells from anything, with the door drawn by a layer that is switched off.
	var was_inside: bool = Defs.in_room(player.cell())
	if was_inside:
		player.position = shelter_doorstep()
	player.warmth = float(data.get("warmth", 100.0))
	mission = int(data.get("mission", Mission.DONE))
	missions_open = data.get("missions_open", {})
	missions_done = data.get("missions_done", {})
	base_seen = data.get("base_seen", {})
	quests_at = data.get("quests_at", {})
	quest_order = int(data.get("quest_order", 0))
	frozen_seen = bool(data.get("frozen_seen", false))
	# And the crew goes where the door would have sent it. Going in had stood every
	# cat down, and only going out put them back to work: a run saved in the hut
	# -- the autosave does it by itself -- came back with nobody at their posts for
	# the rest of the day, and one saved while they woke with all of them asleep in
	# broad daylight (#230's review).
	if was_inside:
		sim.leave_room(shelter_doorstep(), not is_night())
	elif not is_night():
		sim.rouse_cats()
	if schema != SAVE_SCHEMA:
		# Out of whatever grew round her, and told what happened -- once.
		_step_clear()
		var line: String = SaveMigration.describe(migration_report)
		if line != "":
			_notify(line, Defs.COL_CORE, MESSAGE_LIFE * 3.0)
		print("SAVE MIGRATION v%d -> v%d: %s" % [schema, SAVE_SCHEMA, str(migration_report)])
	return true

func clear_save() -> void:
	for slot in SAVE_SLOTS:
		# A run from before a schema change is not this game's to throw away:
		# it is copied aside first, and the copies are never cleared.
		backup_old_save(slot)
		DirAccess.remove_absolute(slot_path(slot))
	# And nothing to come back to. `resumed` is what the title menu asks when it
	# decides whether to offer 이어하기, and deleting the file without clearing it
	# left the menu offering to continue a run whose save had just been thrown
	# away -- and taking that row dropped the player into whatever happened to be
	# in memory.
	resumed = false

## --- Settings -------------------------------------------------------------
## Kept in its own file, deliberately. UI size is a property of the player's
## screen, not of the run, so it must survive both "new game" and a save schema
## bump -- neither of which should ever hand someone back an unreadable HUD.
const SETTINGS_PATH := "user://motorio_settings.cfg"

func set_ui_scale(value: float) -> void:
	var wanted: float = Defs.quantise_ui_scale(value)
	if is_equal_approx(wanted, ui_scale):
		return
	ui_scale = wanted
	touch.set_pad_scale(ui_scale)
	save_settings()

func set_game_scale(value: float, eased: bool = false) -> void:
	var wanted: float = Defs.quantise_game_scale(value)
	if is_equal_approx(wanted, game_scale):
		return
	game_scale = wanted
	# Applied immediately rather than on the next frame, so dragging the slider
	# shows the world resizing under the panel while the finger is still down.
	# The wheel and the keys ease instead; the frame's camera update gets there.
	if not eased:
		_apply_camera_zoom()
	save_settings()

## Touch and desktop want different amounts of world on screen: the phone's
## logical viewport is three times taller than the layout was drawn for, so at
## 1:1 it shows a vast area at postage-stamp size.
func _apply_camera_zoom(delta: float = 0.0) -> void:
	var touch_pad: bool = touch != null and touch.visible
	var base: float = Defs.GAME_SCALE_TOUCH_BASE if touch_pad else Defs.GAME_SCALE_DESKTOP_BASE
	# The hut is a single tile, so at play zoom the shadows in its window are a
	# few pixels. The sequence leans in; eased rather than snapped, because a cut
	# in zoom reads as a glitch where a push reads as attention.
	var want: float = Defs.NIGHT_CAMERA_ZOOM if cinema() else 1.0
	if delta > 0.0:
		cinema_zoom = lerpf(cinema_zoom, want, clampf(delta * Defs.NIGHT_CAMERA_LERP, 0.0, 1.0))
	else:
		cinema_zoom = want
	if delta > 0.0:
		view_scale = lerpf(view_scale, game_scale, clampf(delta * Defs.ZOOM_EASE, 0.0, 1.0))
		if absf(view_scale - game_scale) < 0.002:
			view_scale = game_scale
	else:
		view_scale = game_scale
	var zoom: float = maxf(base * view_scale * cinema_zoom, 0.05)
	camera.zoom = Vector2(zoom, zoom)

func save_settings() -> bool:
	var config := ConfigFile.new()
	config.set_value("settings", "ui_scale", ui_scale)
	config.set_value("settings", "game_scale", game_scale)
	return config.save(SETTINGS_PATH) == OK

func load_settings() -> void:
	# Defaults are per platform: a phone needs everything enlarged just to be
	# legible, a desktop wants the HUD out of the way of the factory. Chosen from
	# the same test the pad uses to decide whether to show itself, so the two can
	# never disagree about which kind of device this is.
	var touch_device: bool = touch != null and touch.visible
	ui_scale = Defs.UI_SCALE_DEFAULT if touch_device else Defs.UI_SCALE_DEFAULT_DESKTOP
	game_scale = Defs.GAME_SCALE_DEFAULT if touch_device else Defs.GAME_SCALE_DEFAULT_DESKTOP
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		ui_scale = Defs.quantise_ui_scale(
			float(config.get_value("settings", "ui_scale", ui_scale)))
		game_scale = Defs.quantise_game_scale(
			float(config.get_value("settings", "game_scale", game_scale)))
	touch.set_pad_scale(ui_scale)
	_apply_camera_zoom()

## Esc, and what it means depends on what is on top of what.
##
## An overlay in front of the world answers Esc first and answers it alone -- the
## quest list closes and the settings panel does not open behind it. Pressing Esc
## again then opens settings, because by then nothing is in front of the world.
## One rule, checked here rather than at each caller, so the touch button and the
## key cannot disagree about which layer Esc is talking to.
func escape_pressed() -> void:
	if quest_open:
		quest_open = false
		audio.call("play", "select")
		return
	open_settings()

func open_settings() -> void:
	if state == State.SETTINGS:
		return
	state_before_settings = state
	state = State.SETTINGS
	build_held = false
	touch.release_all()
	audio.call("play", "select")

## Wipes the save and starts a fresh day one. Asked twice on purpose: it is the
## only button in the game that can destroy hours of factory, it now sits on the
## panel Esc opens rather than behind a menu, and a mis-tap has no undo.
## What a row does when it is confirmed. The two scales do nothing: they are
## adjusted with left and right, and Z on one is a keypress that would otherwise
## have to mean something.
func settings_activate(kind: int) -> void:
	match kind:
		HudScript.ROW_SAVE: settings_save()
		HudScript.ROW_LOAD: settings_load()
		HudScript.ROW_TITLE: settings_to_title()
		HudScript.ROW_CLOSE: close_settings()

## Along the strip. Wraps, because six icons in a row is a loop a thumb walks
## rather than a list with ends to bump into.
func settings_step(direction: int) -> void:
	var tabs: Array[int] = hud.settings_tabs()
	if tabs.is_empty():
		return
	var at: int = posmod(hud.settings_tab_index() + direction, tabs.size())
	hud.settings_tab = tabs[at]
	hud.settings_row = 0
	audio.call("play", "select")

## What an icon does when it is chosen. Save, load, main menu and quit act at
## once; the two that have something to show -- the scales and the guide -- have
## already shown it by being selected, so choosing them again does nothing.
func settings_choose(tab: int) -> void:
	match tab:
		HudScript.TAB_SAVE: settings_save()
		HudScript.TAB_LOAD: settings_load()
		HudScript.TAB_TITLE: settings_to_title()
		HudScript.TAB_QUIT: settings_quit()

## Out of the game entirely.
##
## Quitting a browser tab is not something a page may do, which is why the title
## menu hides its own 종료 row on the web -- here the icon is hidden the same way,
## by `settings_tabs`, rather than being drawn and refusing.
func settings_quit() -> void:
	if OS.has_feature("web"):
		close_settings()
		return
	audio.call("play", "confirm")
	get_tree().quit()

## Out of the run and back to the front door.
##
## The panel used to offer 처음부터 instead, which threw the run away from inside
## the run. The title menu already has that, and it also has 이어하기 -- so the
## way out is to the place where both of those live rather than to one of them.
func settings_to_title() -> void:
	hud.slot_picker = 0
	hud.restart_armed = 0.0
	hud.call("end_slider_drag")
	build_menu_open = false
	base_menu_open = false
	machine_menu_open = false
	room_open = false
	map_open = false
	log_open = false
	state = State.TITLE
	state_before_settings = State.TITLE
	title_index = 0
	audio.call("play", "confirm")

func settings_restart() -> void:
	if hud.restart_armed <= 0.0:
		hud.restart_armed = 4.0
		audio.call("play", "select")
		return
	hud.restart_armed = 0.0
	clear_save()
	_restart_from_the_top()
	state_before_settings = State.PLAY
	hud.call("end_slider_drag")
	_notify("처음부터 시작합니다", Defs.COL_DANGER)
	audio.call("play", "confirm")

## Both buttons open the same list. Which slot holds what is exactly the thing
## you need to see whether you are about to write over one or read one.
func settings_save() -> void:
	_open_slot_picker(1)

func settings_load() -> void:
	_open_slot_picker(2)

func _open_slot_picker(mode: int) -> void:
	slot_list = slot_cards()
	hud.slot_picker = mode
	hud.restart_armed = 0.0
	# Never start on the autosave: for saving it is the slot the timer owns, and
	# for loading it is the one the player did not choose.
	hud.slot_index = 1
	audio.call("play", "select")

func close_slot_picker() -> void:
	hud.slot_picker = 0
	slot_list = []
	audio.call("play", "select")
	# Opened from the title there is no settings panel behind it to fall back to
	# -- 이어하기 goes straight to the list -- so cancelling returns to the menu
	# the player pressed it from.
	if state_before_settings == State.TITLE:
		state = State.TITLE

## Confirming a slot. Saving writes and stays put so the list visibly updates;
## loading drops straight into the restored run, because a menu you have to close
## yourself after it has already done the thing is a menu in the way.
func confirm_slot(slot: int) -> void:
	if hud.slot_picker == 1:
		if save_game(false, slot):
			slot_list = slot_cards()
			hud.saved_flash = 2.0
			audio.call("play", "confirm")
		else:
			_notify("저장에 실패했습니다", Defs.COL_DANGER)
		return
	if not load_game(slot):
		_notify("빈 슬롯입니다", Defs.COL_DANGER)
		audio.call("play", "select")
		return
	hud.slot_picker = 0
	hud.call("end_slider_drag")
	hud.call("end_map_drag")
	state = State.PLAY
	state_before_settings = State.PLAY
	_notify("%d일차부터 이어서 진행합니다" % day_number, Defs.COL_CORE)
	audio.call("play", "confirm")

func close_settings() -> void:
	if state != State.SETTINGS:
		return
	hud.restart_armed = 0.0
	hud.slot_picker = 0
	state = state_before_settings
	hud.call("end_slider_drag")
	audio.call("play", "confirm")

func day_stones() -> int:
	return sim.stones_in - day_start_stones

## What the day brought in, material by material, in the order the counters use.
## Only what actually moved: a row reading zero is a line the reader has to
## check before ignoring.
func day_collected() -> Array:
	var out: Array = []
	for item_type: int in Defs.COUNTED_ITEMS:
		var gained: int = int(sim.collected.get(item_type, 0)) \
			- int(day_start_collected.get(item_type, 0))
		if gained > 0:
			out.append([item_type, gained])
	return out

## Falling asleep outside: the cats bring you in, and the night ends anyway, but
## the day is scored as it stood.
## Zero warmth before there is a base. Nothing rescues her because there is
## nothing to rescue her -- she simply comes round again at the crash site, cold
## and with the same eighty seconds. The opening cannot be lost; it can only be
## made to take longer, which is what the temperature is there to say.
## Freezing before the fire is lit. It used to wake her up at the crash site with
## her forty degrees back, which made the opening's one danger a thing that
## happened to the bar and not to her -- she could stand in the snow forever.
##
## The save goes with her. A run that ended must not be sitting behind 이어하기
## on the title screen a moment later.
func _freeze_to_death() -> void:
	if state == State.GAMEOVER:
		return
	state = State.GAMEOVER
	gameover_timer = Defs.GAMEOVER_SECONDS
	player.locked = true
	player.velocity = Vector2.ZERO
	close_windows("")
	clear_save()
	shake = maxf(shake, Defs.FX_LARGE)
	fx.ring(player.position, Defs.COL_FROST_TINT, Defs.RING_LARGE)
	audio.call("play", "alarm")
	music.call("play_score", "title")

## The card holds for five seconds and then the title comes back. No key skips
## it: the one screen in this game that says a run is over is the one screen a
## player is most likely to be mashing a key at.
func _process_gameover(delta: float) -> void:
	gameover_timer = maxf(0.0, gameover_timer - delta)
	if gameover_timer > 0.0:
		return
	settings_to_title()
	resumed = false

func gameover_fraction() -> float:
	return clampf(1.0 - gameover_timer / Defs.GAMEOVER_SECONDS, 0.0, 1.0)

func _carried_home() -> void:
	rescued_tonight = true
	_sleep()

func sleep_available() -> bool:
	return state == State.PLAY and is_night() and shelter_nearby()

## Going inside. She is put through the door and the room is where she is: her
## own legs, her own animation, her own collision from there on.
func open_room(at: Vector2i = Defs.ROOM_ENTRY, facing := Vector2i(0, -1),
		arriving: bool = true) -> void:
	close_windows("room")
	room_open = true
	player.position = Defs.room_centre(at)
	player.velocity = Vector2.ZERO
	player.facing = facing
	sim.enter_room(at, arriving)
	audio.call("play", "confirm")

## Out through the door. If it is morning the cats come out with her and go back
## to the posts they had -- which is why the door is where their day starts.
func close_room() -> void:
	if not room_open:
		return
	room_open = false
	room_sleeping = false
	room_fade = 0.0
	player.position = shelter_doorstep()
	player.velocity = Vector2.ZERO
	# At night the crew stays in, asleep; the morning lets them out.
	sim.leave_room(shelter_doorstep(), not night_rest_sent)
	if room_holds_cats:
		room_holds_cats = false
		fx.ring(shelter_doorstep(), Defs.COL_CORE, 46.0)
	audio.call("play", "select")

## Which piece of furniture she is facing, or -1. The cell comes from the same
## place it does outside -- she is standing on the grid in here.
func room_facing_piece() -> int:
	if not room_open:
		return -1
	# The nearest piece ahead. The room is laid out in tiles and a cell is half
	# of one, so the next cell over can still be the tile she is standing on.
	for cell: Vector2i in player.reach_cells():
		var index: int = Defs.room_piece_on(Defs.world_to_room(cell))
		if index >= 0:
			return index
	return -1

## Z, inside. The door lets her out and the bed ends the night; everything else
## is furniture, and furniture that answers a key with a sentence is a caption.
func room_confirm() -> void:
	# The cats first, and by the same calls the plateau uses. What she can do
	# with a cat cannot depend on which room she is standing in -- they are the
	# same animals, walking with the same legs, and an armful of cat carried
	# through the door and then not put down would be a rule the player has to
	# learn twice.
	var cell: Vector2i = target_cell()
	if sim.carried_cat != null:
		if sim.drop_cat(sim.cell_centre(cell)):
			_notify("고양이를 내려놓았다.", Defs.COL_TEXT_DIM)
			audio.call("play", "remove")
		else:
			audio.call("play", "deny")
		return
	var lift: Vector2i = _reach_find(func(ahead: Vector2i) -> bool:
		return sim.cat_on(ahead) != null)
	if lift != Sim.NONE:
		cell = lift
	if sim.pick_up_cat(cell):
		_notify("고양이를 안았다.", Defs.COL_BELT_RIM)
		fx.ring(sim.cell_centre(cell), Defs.COL_BELT_RIM, 22.0)
		audio.call("play", "select")
		return
	var index: int = room_facing_piece()
	if index < 0:
		return
	match int(Defs.ROOM_PIECES[index]["id"]):
		Defs.ROOM_DOOR:
			close_room()
		Defs.ROOM_BED:
			# She lies down; the room stays. `_update_room` walks her onto the
			# bed, fades the light and only then ends the day -- and everyone
			# else drops off on the frame she starts.
			if room_sleeping:
				return
			room_sleeping = true
			player.locked = true
			player.velocity = Vector2.ZERO
			sim.sleep_cats()
			audio.call("play", "confirm")

func _sleep() -> void:
	if state != State.PLAY:
		return
	player.locked = true
	player.velocity = Vector2.ZERO
	player.position = shelter_doorstep()
	audio.call("play", "confirm")
	fx.ring(shelter_position(), Defs.COL_CORE, 52.0)
	_begin_nightfall()

# --- The night sequence ------------------------------------------------------
## Bedtime is not a cut to a summary card. The workforce walks home, the lamp
## goes on with everyone's shadows on the wall, and the hut spends five seconds
## turning from night to morning. It is the only moment the game asks nothing of
## the player, which is what makes it the moment they see what they built.
##
## Both halves are strictly bounded. Every phase advances on a timer as well as
## on its condition, so a cat that cannot reach the hut cannot hold the night
## open forever.

func _begin_nightfall() -> void:
	state = State.NIGHTFALL
	night_phase = Phase.GATHER
	night_timer = 0.0
	night_override = 1.0
	meter_cell = Vector2i(9999, 9999)
	player.locked = true
	player.velocity = Vector2.ZERO
	player.position = shelter_doorstep()
	sim.send_cats_home()

func _process_nightfall(delta: float) -> void:
	# The factory keeps running while its workers walk out on it. _tick_cats
	# clears `operated` every frame, so the machines go quiet one at a time as
	# each cat leaves -- the day ending is something the player watches happen
	# rather than something that is announced.
	sim.tick(delta)
	night_timer += delta
	match night_phase:
		Phase.GATHER:
			if sim.cats_all_home() or night_timer >= Defs.NIGHT_GATHER_MAX:
				sim.force_cats_home()
				night_phase = Phase.GLOW
				night_timer = 0.0
				fx.ring(shelter_position(), Defs.COL_CORE, 40.0)
				audio.call("play", "confirm")
		Phase.GLOW:
			if night_timer >= Defs.NIGHT_GLOW_SECONDS:
				_finish_run()

## 0 when the hut is just a building, 1 when it is full and lit. Drives the
## window, the light spilling onto the snow and the shadows on the wall.
func shelter_glow() -> float:
	match state:
		State.NIGHTFALL:
			if night_phase != Phase.GLOW:
				return 0.0
			return clampf(night_timer / 0.5, 0.0, 1.0)
		State.DAYBREAK:
			if night_phase != Phase.DAWN:
				return 0.0
			# Fades out as the sun comes up: a lamp still burning at dawn reads as
			# a bug rather than as a light.
			return clampf(1.0 - night_timer / Defs.DAWN_SECONDS, 0.0, 1.0)
	return 0.0

func _process_daybreak(delta: float) -> void:
	sim.tick(delta)
	night_timer += delta
	# The room lightens across the whole sunrise rather than after it. Opening it
	# at the end meant six seconds of black and then a fade, which is a loading
	# screen with a sun behind it.
	if room_open and room_fade > 0.0:
		room_fade = maxf(0.0, room_fade - delta / Defs.DAWN_SECONDS)
	match night_phase:
		Phase.DAWN:
			night_override = clampf(1.0 - night_timer / Defs.DAWN_SECONDS, 0.0, 1.0)
			# Up with the light: still for most of the dawn, then the same
			# stir-kneel-stand she came to in the snow with, ending on her feet
			# beside the pillow as the sun is up.
			var rise: float = night_timer - (Defs.DAWN_SECONDS - Defs.BED_RISE_SECONDS)
			if room_open:
				player.collapse = Defs.wake_pose(Defs.WAKE_LIE + maxf(rise, -1.0)) if rise > 0.0 else 1.0
				if rise > 0.0 and rise - delta <= 0.0:
					audio.call("play", "rustle", 0.04)
			if night_timer >= Defs.DAWN_SECONDS:
				night_phase = Phase.SPILL
				night_timer = 0.0
				night_override = 0.0
				# The cats stay in until she opens the door. Their day starting
				# is a thing she does rather than a thing that has happened
				# while the screen was dark.
				audio.call("play", "confirm")
		Phase.SPILL:
			# Out of bed: a couple of steps to where the morning starts, rather
			# than being there already.
			if room_open:
				player.collapse = 0.0
				var u: float = clampf(night_timer / Defs.BED_STEP_SECONDS, 0.0, 1.0)
				player.position = room_sleep_point().lerp(Defs.room_centre(Defs.ROOM_WAKE),
					1.0 - (1.0 - u) * (1.0 - u))
			if night_timer >= Defs.DAWN_SPILL_SECONDS:
				night_override = -1.0
				player.locked = false
				state = State.PLAY
				# Waking up happens where she went to sleep. The room opens with
				# her in front of the bed and the crew still in it -- the door is
				# what lets the day out, and that is her first move of it.

## Which score belongs to the screen that is showing, decided in one place.
##
## Driven from the state each frame instead of from the transitions. There are
## eleven assignments to `state` in this file and a hook added to each of them is
## a hook that will be missing from the twelfth -- the same shape of bug as the
## cat walking states, which were listed at the draw call and were short by two.
## Dusk, not game over. The factory keeps everything it built.
##
## No records are kept. A best-day and a best-total were tracked here until
## 2026-08-14, when the shape of the game was settled as long-form rather than
## score attack -- and a high score is the one piece of furniture that cannot be
## in a game like that without telling the player to replay the day.
## The night hands straight to the morning. The summary card is gone
## (2026-09-01): a modal that pauses the world every cycle is a progression
## interrupt, and what it said now goes to the log as "오늘의 기록" -- readable
## when wanted, never in the way.
func _finish_run() -> void:
	save_game(false)
	audio.call("play", "finish")
	var parts: Array[String] = []
	for row: Array in day_collected():
		parts.append("%s +%d" % [Defs.ITEM_SHORT[int(row[0])], int(row[1])])
	# Written before _begin_next_day wipes the night's flags: how the day ended
	# belongs to this line, and this line is the only place it is said now.
	var how: String = "고양이들이 데려왔다" if rescued_tonight else "숙소에서 잤다"
	note_log("%d일차 기록 · %s · 고양이 %d마리%s" % [day_number, how, sim.cats.size(),
		("  ·  " + " · ".join(parts)) if not parts.is_empty() else ""], Defs.COL_TEXT_DIM)
	_begin_next_day()

func _begin_next_day() -> void:
	day_number += 1
	day_start_stones = sim.stones_in
	day_start_collected = sim.collected.duplicate()
	time_left = Defs.DAY_SECONDS
	night_warned = false
	night_rest_sent = false
	rescued_tonight = false
	player.collapse = 0.0
	collapse_timer = -1.0
	blackout = 0.0
	player.warmth = 100.0
	# Morning starts where she went to sleep: inside, in front of the bed, with
	# the crew still in the room and the light not yet up.
	player.position = shelter_doorstep()
	room_holds_cats = true
	# Not arriving: she is waking up in the room she went to sleep in, and so is
	# everybody else.
	open_room(Defs.ROOM_WAKE, Vector2i(1, 0), false)
	room_fade = 1.0
	# In bed, where she lay down (Quality Pass 01). She used to be hidden for the
	# whole dawn and appear standing on the floor when the door opened.
	player.position = room_sleep_point()
	player.facing = Vector2i.DOWN
	player.collapse = 1.0
	# Still locked and still indoors: the clock has been reset to a full day but
	# the sun has not come up yet, which is exactly what night_override is for.
	player.locked = true
	night_override = 1.0
	state = State.DAYBREAK
	night_phase = Phase.DAWN
	night_timer = 0.0
