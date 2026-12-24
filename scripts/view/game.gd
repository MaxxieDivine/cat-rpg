extends Control
## The game screen. The world renders into a small SubViewport (cheap on
## phones) shown at a whole-number scale k in device pixels: the camera zoom.
## Auto zoom (Settings.camera_zoom 0) picks the k at which the screen shows
## about `view.target_rows` world pixels top to bottom (within `view.rows`,
## 135..180); zoom 1 / 2 / 3 is that many times the largest scale at which
## the whole 480x270 base view fits (1 = the Milestone 3 view). The view
## then *expands* to fill the screen at that k (stretch aspect "expand"), so
## wider screens see more meadow and the world always reaches every edge.
## A Camera2D follows the cat with smoothing, in whole world pixels, limited
## to the meadow plus its forest border; past that the forest is drawn
## further out, so it never shows flat colour.
## Text, the dialogue box (its own pixel scale, see dialogue_box.gd) and
## touch controls are drawn on top, outside the world's SubViewport, so the
## camera zoom never changes them.
##
## Talking: Interact next to an NPC starts its conversation (DialogueManager
## autoload); the box shows it, movement is locked, the joystick hides and
## the camera eases so both cats sit above the box.
##
## Needs (Needs autoload, scripts/core/needs.gd): hunger and thirst tick
## down while the game runs (not on the title, not while paused) and show as
## two bars top-left (needs_hud.gd). Interact at the fresh-catch pile eats,
## at the pond's edge drinks; the nearest thing in range (cat, pile or pond)
## gets the paw prompt. "The pile is empty." and similar short lines show
## over Fern for needs_hud.message_s (`message`).
##
## Areas (data/areas.json, scripts/core/areas.gd): the game starts in the
## camp. Walking into an exit fades to black (travel.gd, tuning.json
## travel.fade_s), builds the other area's World and WorldView in the same
## SubViewport (load_area()), puts Fern at the exit's spawn and fades back
## in. Camera limits are set per area. Hunger, thirst (Needs), the area,
## spawn and what Fern carries (Player) are autoloads, so they carry over;
## flags, bonds and the time of day too.
##
## Passing out: when hunger or thirst reaches 0 (and no conversation, meal
## or fade is running), control locks, Fern sinks down, the screen fades to
## black, Player.collapse_message shows until a tap / key or a moment
## passes, she wakes at Player.recovery_area / recovery_spawn (her den in
## camp) with Needs restore values and nothing carried, and stretches before
## control comes back. travel.gd runs the sequence; it can't start twice.
##
## Hunting (Milestone 1.2): Crouch (held C / Ctrl / a shoulder button, or
## the touch toggle) stalks; Pounce (Space / E / South, or the touch button)
## leaps at a mouse in range, otherwise those keys interact as before.
## Carrying a mouse, interact at the pile delivers it, at Sorrel gives it,
## with nothing in focus eats it (the touch Eat button too). Squeaks get
## quieter with distance (hunt.hear_px). The World gets the Hunting
## autoload's tuning and the Player autoload's state on every area load.
##
## Naming: after the name-giver's own lines (data/names/naming.json
## "giver", Sorrel) the naming conversation follows; "Can I have a new
## name?" reaches an await node, the box closes and the Name Editor
## (name_editor.gd) opens over the paused world (no movement, no needs
## drain, no time of day). Confirm or Cancel resumes the conversation, whose
## reply uses the (new) {player_name}. The debug overlay opens the editor
## anywhere (open_name_editor()).
##
## Patrols (Patrols autoload, scripts/core/patrol.gd): talking to the
## deputy (data/patrols.json "deputy") rolls a patrol before the
## conversation starts (prepare_offer()); its choices set the flag `patrol`,
## acted on when it ends (after_talk()). Accepted, the mates walk to the
## camp entrance (world.json marker PatrolMeet) and wait; leaving through
## the entrance sets the patrol out, and from then on the mates follow Fern
## into every outdoor area (load_area() adds them behind her). Prey
## delivered to the pile counts for a hunting patrol; when the patrol is
## done the mates walk home. The goal shows under the needs bars.
##
## Story (Story autoload, scripts/core/story.gd, data/story.json): once
## enough border patrols are marked, Wick goes missing (load_area() leaves
## him out of every area) and the deputy's report tells the rogue news;
## then the story's goal shows when no patrol runs, and the deputy offers
## no patrols. Part B: the rogue Slate stands by the river in Hunting
## Grounds 2 (his layout "when"); after talking he walks off or bolts along
## Story.leave_plan() (or, bribed, takes Fern's prey), the story exit opens
## ("when" rogue_met, checked live: World.conditions = GameState's core)
## and the scent trail / arrow show (_story_into()). Part C: in the rogue
## camp (Wick is there, Story.absent() everywhere else) a barrier keeps
## Fern in the entrance pocket; the log's "Hide" spot plays the cutscene
## (hide_behind(), scripts/core/cutscene.gd, data/cutscenes/rogue_camp.json): no
## control, the camera follows the script, lines advance by tap / key /
## pad (_on_advance()); it sets rogue_camp_found.
##
## Rescuing Wick, Part A: telling the deputy sets told_rook ("Rest in the
## apprentices' den."); Fern's nest then offers "Sleep" (rest_in_nest()):
## she lies down, a line shows on black and she wakes at night (flag night:
## World.is_night, the view's night tint, in every area). At night the
## rogue camp's log hides her again (a short look at Wick and Slate, sets
## log_watched), then "Sneak to Wick" flips Story's coin (sneak()): the
## lucky cutscene (she wakes Wick, both sneak home) or the caught one
## (Slate drags her to the prisoner den). A cutscene's "then" is a fade
## somewhere with a line on black (travel.scene()). Walking out of the
## prisoner den is Part A's placeholder ("To be continued").
##
## Scene select (app.gd, scene_select.gd): jump_to() starts a new game and
## sets up a story point from data/scene_select.json. The gallery's area
## tiles (gallery.gd) use visit_area(): a new game in that area, no flags.
##
## The Gathering trip (2.17, data/story.json "gathering"): once the camp
## is rebuilt Larch's call plays (_check_story_scene()), night falls where
## Fern stands and the whole tribe walks to the camp entrance
## (_gathering_into()); leaving through it starts the trip, and the tribe
## follows her into every outdoor area. Walk-and-talk spots (layout
## "talks", _check_talks()) play once each: speech bubbles over the cats
## while she keeps walking (scripts/core/chatter.gd, speech_bubbles.gd), or
## a stop talk (a cutscene). An arrow bobs by the next exit.
##
## Time of day (scripts/core/day_cycle.gd): after the last of the three
## conversations, afternoon turns to dusk and night; the world view, the
## music and the ambience follow it. Sound (sound.gd) is created here, after
## tap-to-start, like the voice.

const World := preload("res://scripts/core/world.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const ScreenMetrics := preload("res://scripts/view/screen_metrics.gd")
const GameInput := preload("res://scripts/view/game_input.gd")
const WorldView := preload("res://scripts/view/world_view.gd")
const TouchControls := preload("res://scripts/view/touch_controls.gd")
const DialogueBox := preload("res://scripts/view/dialogue_box.gd")
const Voice := preload("res://scripts/view/voice.gd")
const Sound := preload("res://scripts/view/sound.gd")
const Gait := preload("res://scripts/core/gait.gd")
const DayCycle := preload("res://scripts/core/day_cycle.gd")
const NeedsHud := preload("res://scripts/view/needs_hud.gd")
const GameStrings := preload("res://scripts/core/game_strings.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const Areas := preload("res://scripts/core/areas.gd")
const Travel := preload("res://scripts/core/travel.gd")
const NameEditor := preload("res://scripts/view/name_editor.gd")
const Cutscene := preload("res://scripts/core/cutscene.gd")
const Meal := preload("res://scripts/core/meal.gd")
const Checklist := preload("res://scripts/view/checklist.gd")
const ScenePresets := preload("res://scripts/core/scene_presets.gd")
const Chatter := preload("res://scripts/core/chatter.gd")
const SpeechBubbles := preload("res://scripts/view/speech_bubbles.gd")

## The Name Editor opened or closed (app.gd hides the corner buttons under it).
signal naming_changed(open: bool)

var world
var areas
## Fades between areas and the passing-out sequence (scripts/core/travel.gd).
var travel
var tuning: Dictionary = {}
var metrics
## Device pixels per world pixel (whole number).
var view_scale := 1
## Inspector / remote-debugger hook: 0 = use Settings.camera_zoom, else that
## zoom (1..3, or any larger whole number to try).
@export var zoom_override := 0:
	set(v):
		zoom_override = maxi(0, v)
		if metrics != null:
			layout(metrics)
## Where the world is drawn, in UI units.
var view_rect := Rect2()
## World pixels the camera shows (SubViewport size).
var view_size := Vector2i(480, 270)
## The part of the world on screen (world pixels).
var camera_rect := Rect2()
var paused := false
## The scene select menu is up (app.gd): the world waits.
var held := false
## "touch" or "keys": the last kind of input used. Touch controls hide while
## the player uses a keyboard or gamepad.
var last_input := ""

var viewport: SubViewport
var world_view: Node2D
var camera: Camera2D
var view: Sprite2D
var touch: Control
var dialogue: Control
var name_editor: Control
var voice: Node
var sound: Node
var day
var needs_hud: Control
## A short line over Fern ("The pile is empty."), and seconds left.
var message: Label
## A place's name over its paw prompt (a den's doorway: "Apprentices' den").
var prompt_label: Label
## The patrol's goal under the needs bars ("Scent marks: 1 / 4").
var goal_label: Label
## The NPC Fern is talking to (the deputy's conversation ends a patrol
## offer or report).
var _talk_npc := ""
## Whether Fern had met the rogue before this conversation (its end makes
## him leave only the first time).
var _rogue_was_met := false
## The cutscene playing (scripts/core/cutscene.gd), or null. While it
## runs: no control, touch controls hidden, its lines in the dialogue box.
var cutscene = null
## The tribe's meal after the rogue meeting (scripts/core/meal.gd), or null
## (only in camp, only at meal time).
var meal = null
## Seconds of screen shake left (the raid's crash; cosmetic).
var _shake_t := 0.0
## The rogue Fern leapt at (frozen while the shove plays), or "".
var _shove_target := ""
## The den whose wake-up line is playing (its cats come out after), or "".
var _waking_den := ""
## The rebuild checklist (Part D), top right under the corner buttons.
var checklist: Control
## Walk-and-talk lines playing (scripts/core/chatter.gd) and the bubble
## that shows them (speech_bubbles.gd).
var chatter = Chatter.new()
var bubbles: Control
## A stop talk Fern reached while the tribe was still chatting: it starts
## when the chat ends (same area).
var _pending_talk: Dictionary = {}
var _held_lines: Array = []
## Where Fern stood when a fade "in place" started (a den made whole).
var _hold_pos := Vector2.INF
var _message_t := 0.0
## Distance walked when the last footstep played (world px).
var _step_at := 0.0
## Soft footsteps: which paws land when (core/gait.gd, synced to the sheets).
var gait := Gait.new()
## Who spoke the last line shown (a new speaker meows).
var _speaker := ""
## Where the camera centres (world px) while easing to / from a conversation.
var _cam_center := Vector2.INF
var _cam_easing := false
var _stick_y_held := false
## Black over everything while travelling, and the line shown on it after
## passing out (plus a "tap to continue" hint).
var fade: ColorRect
var fade_message: Label
var fade_hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameInput.ensure_actions()
	tuning = JsonData.load_dict("res://data/tuning.json")
	areas = Areas.new()
	travel = Travel.new(tuning)
	day = DayCycle.new(tuning.get("time_of_day", {}))
	_new_game_state()

	viewport = SubViewport.new()
	viewport.name = "WorldViewport"
	viewport.size = view_size
	viewport.disable_3d = true
	viewport.snap_2d_transforms_to_pixel = true
	viewport.snap_2d_vertices_to_pixel = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	camera = Camera2D.new()
	camera.name = "Camera"
	camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	viewport.add_child(camera)
	camera.make_current()
	load_area(areas.start_area(), "start")

	# A Sprite2D, not a TextureRect: Controls are snapped to whole UI units
	# (gui/common/snap_controls_to_pixels), which is a fraction of a device
	# pixel off at DPR 2 or 3. Sprites go exactly where we put them.
	view = Sprite2D.new()
	view.name = "View"
	view.texture = viewport.get_texture()
	view.centered = false
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(view)

	needs_hud = NeedsHud.new()
	needs_hud.configure(tuning)
	needs_hud.set_values(Needs.hunger(), Needs.thirst())
	Needs.needs_changed.connect(needs_hud.set_values)
	add_child(needs_hud)
	message = Label.new()
	message.name = "Message"
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var base_font := AssetCatalog.font("font.dialogue")
	if base_font != null:
		# Pixelify's "fi" ligature reads as an "A": off, as in the box.
		var fv := FontVariation.new()
		fv.base_font = base_font
		fv.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("liga"): 0}
		message.add_theme_font_override("font", fv)
	message.add_theme_color_override("font_color", Color(str(JsonData.load_dict("res://data/palette.json").get("ui", {}).get("paper", "#f6eedb"))))
	message.add_theme_color_override("font_outline_color", Color(0.11, 0.09, 0.14, 0.9))
	message.add_theme_constant_override("outline_size", 6)
	message.add_theme_font_size_override("font_size", int(tuning.get("needs_hud", {}).get("message_font", 18)))
	message.visible = false
	add_child(message)
	prompt_label = message.duplicate()
	prompt_label.name = "PromptLabel"
	prompt_label.add_theme_font_size_override("font_size", int(tuning.get("needs_hud", {}).get("label_font", 16)))
	add_child(prompt_label)
	goal_label = message.duplicate()
	goal_label.name = "PatrolGoal"
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	goal_label.add_theme_font_size_override("font_size", int(tuning.get("needs_hud", {}).get("goal_font", 16)))
	goal_label.add_theme_constant_override("outline_size", 5)
	add_child(goal_label)
	checklist = Checklist.new()
	checklist.setup(goal_label, int(tuning.get("needs_hud", {}).get("checklist_font", 15)))
	checklist.visible = false
	add_child(checklist)
	chatter.configure(tuning.get("chatter", {}))
	bubbles = SpeechBubbles.new()
	bubbles.name = "SpeechBubbles"
	add_child(bubbles)
	bubbles.configure(tuning.get("chatter", {}), JsonData.load_dict("res://data/palette.json").get("ui", {}), JsonData.load_dict("res://data/speakers.json"))

	touch = TouchControls.new()
	touch.name = "TouchControls"
	touch.configure(tuning.get("touch", {}))
	touch.interact_pressed.connect(_on_touch_interact)
	touch.pounce_pressed.connect(func() -> void:
		if not paused and not travel.busy():
			pounce())
	touch.eat_pressed.connect(func() -> void:
		if not paused and not travel.busy():
			eat_carried())
	touch.visible = ScreenMetrics.is_touch()
	add_child(touch)

	# Created here, after tap-to-start: no sound can play before it.
	voice = Voice.new()
	voice.jitter = float(tuning.get("dialogue", {}).get("pitch_jitter", 0.05))
	add_child(voice)
	sound = Sound.new()
	add_child(sound)
	sound.configure(tuning.get("audio", {}))
	sound.play_music("day")
	# After the touch controls: it gets taps first and swallows them.
	dialogue = DialogueBox.new()
	dialogue.name = "Dialogue"
	dialogue.configure(tuning.get("dialogue", {}), JsonData.load_dict("res://data/speakers.json"), voice)
	dialogue.advance_requested.connect(_on_advance)
	dialogue.choice_made.connect(_on_choice)
	dialogue.ui_event.connect(func(kind: String) -> void: sound.play(kind))
	add_child(dialogue)
	GameState.name_changed.connect(_on_name_changed)
	GameState.rank_changed.connect(_on_name_changed)
	DialogueManager.awaiting.connect(_on_awaiting)
	# Over the box: while open it takes every key, button and tap first.
	name_editor = NameEditor.new()
	name_editor.name = "NameEditor"
	name_editor.configure(tuning.get("name_editor", {}))
	name_editor.closed.connect(_on_name_editor_closed)
	name_editor.ui_event.connect(func(kind: String) -> void: sound.play(kind))
	add_child(name_editor)

	# Over everything on the game screen: the fade to black.
	fade = ColorRect.new()
	fade.name = "Fade"
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.visible = false
	add_child(fade)
	fade_message = _pixel_label("FadeMessage", int(tuning.get("collapse", {}).get("message_font", 20)))
	fade_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fade.add_child(fade_message)
	fade_hint = _pixel_label("FadeHint", int(tuning.get("needs_hud", {}).get("message_font", 18)) - 4)
	fade_hint.modulate = Color(1, 1, 1, 0.7)
	fade.add_child(fade_hint)


## A new game: fresh flags and bonds, nothing mid-conversation.
func _new_game_state() -> void:
	GameState.reset()
	DialogueManager.stop()
	Needs.reset()
	Player.reset(areas.start_area(), "start")
	Patrols.reset()
	Story.reset()


## Scene select: a new game set up at story point `id`
## (data/scene_select.json). False if there is no such preset or area.
func jump_to(id: String) -> bool:
	var p: Dictionary = ScenePresets.new().resolved(id)
	if p.is_empty() or not areas.has(str(p.get("area", ""))):
		push_warning("game: no scene preset '%s'" % id)
		return false
	return _start_at(p)


## The gallery (gallery.gd): a new game standing in area `id` at its start
## spot, with no story flags. False if there is no such area.
func visit_area(id: String) -> bool:
	if not areas.has(id):
		push_warning("game: no area '%s'" % id)
		return false
	return _start_at({"area": id, "spawn": "start"})


## A new game set up from a resolved scene preset (or the gallery's
## {"area", "spawn"}).
func _start_at(p: Dictionary) -> bool:
	_new_game_state()
	ScenePresets.apply_flags(p, GameState.state)
	var nd: Dictionary = p.get("needs", {})
	for which in ["hunger", "thirst"]:
		if nd.has(which):
			Needs.set_value(which, int(nd[which]))
	if p.has("story"):
		Story.load_save_data(p["story"])
	Patrols.sync()
	travel = Travel.new(tuning)
	day = DayCycle.new(tuning.get("time_of_day", {}))
	if p.has("time"):
		day.set_t(float(p["time"]))
	cutscene = null
	meal = null
	_speaker = ""
	_talk_npc = ""
	_message_t = 0.0
	_stop_chatter()
	if dialogue.is_open:
		dialogue.close()
	var area := str(p["area"])
	var spawn := str(p.get("spawn", "start"))
	load_area(area, spawn)
	if p.get("pos") is Array:
		world.player_pos = _vec(p["pos"])
		world.player_vel = Vector2.ZERO
		world.facing = 1 if int(p.get("facing", 1)) >= 0 else -1
		world.reset_trail()
		world._update_focus()
	world_view.pose = ""
	if p.has("wake"):
		# Arrive as if just waking: from black, with the line on it.
		travel.wake_from_black(GameState.format_text(GameStrings.text(str(p["wake"]))))
		world_view.pose = "down"
	touch.reset()
	_cam_center = Vector2.INF
	if metrics != null:
		_update_camera(0.0)
		world_view.camera_rect = camera_rect
		world_view.sync()
	_update_touch_visibility()
	_update_fade()
	_place_overlays()
	GameState.changed.emit()
	return true


## A centred Pixelify label in the paper colour (the "fi" ligature off, as
## in the dialogue box).
func _pixel_label(n: String, size: int) -> Label:
	var l := Label.new()
	l.name = n
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var base_font := AssetCatalog.font("font.dialogue")
	if base_font != null:
		var fv := FontVariation.new()
		fv.base_font = base_font
		fv.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("liga"): 0}
		l.add_theme_font_override("font", fv)
	l.add_theme_color_override("font_color", Color(str(JsonData.load_dict("res://data/palette.json").get("ui", {}).get("paper", "#f6eedb"))))
	l.add_theme_font_size_override("font_size", size)
	return l


## The patrol in a freshly loaded area: mates waiting at the camp entrance
## (gathering), or following Fern (out, in any outdoor area).
func _patrol_into(w) -> void:
	var cfg: Dictionary = Patrols.config()
	w.follow_gap = float(cfg.get("follow_gap", w.follow_gap))
	w.follow_speed = float(cfg.get("follow_speed", w.follow_speed))
	w.home_speed = float(cfg.get("home_speed", w.home_speed))
	if not Patrols.is_active():
		return
	_update_scent(w)
	var mates: Array = Patrols.mates()
	if Patrols.phase() == "gather":
		if w.id == str(cfg.get("camp", "camp")):
			for i in mates.size():
				w.place_npc(mates[i], meet_point(w, i), 1)
		return
	if w.is_indoors():
		return
	_follow_into(w, mates)


## Cats `ids` follow Fern in area `w`, lined up behind her (nearest first):
## cats this area doesn't have join as visitors.
func _follow_into(w, ids: Array) -> void:
	for i in ids.size():
		var id: String = ids[i]
		if w.npc_by_id(id).is_empty():
			w.add_follower(id, {"footprint": Vector2(16, 5)})
		else:
			w.follow(ids.slice(0, i + 1))
			var npc: Dictionary = w.npc_by_id(id)
			npc["pos"] = w._behind(i + 1)
			npc["rect"] = w.footprint_rect(npc["pos"], npc["footprint"])
			# Off the rock, up from a nap: a walking cat stands.
			npc["perch"] = 0.0
			if npc["behavior"] == "lie":
				npc["behavior"] = "stand"
	w.follow(ids)


## The Gathering trip in a freshly loaded area: the tribe walking to (or
## waiting at) the camp entrance once Larch has called them; on the way,
## following Fern in every outdoor area.
func _gathering_into(w) -> void:
	if not Story.gathering_on():
		return
	var cfg: Dictionary = Story.gathering()
	var tribe: Array[String] = Story.trip_tribe()
	if Story.tribe_waiting():
		if w.id != str(Patrols.config().get("camp", "camp")):
			return
		for i in tribe.size():
			var id := tribe[i]
			var at := meet_point(w, i)
			if Story.story.tribe_sent:
				_add_tribe_cat(w, id, at)
				w.npc_by_id(id)["facing"] = -1
				continue
			var npc: Dictionary = w.npc_by_id(id)
			_add_tribe_cat(w, id, npc["pos"] if not npc.is_empty() else _layout_pos(w.id, id))
			w.send_npc(id, at, false, float(cfg.get("walk_speed", 45)))
		Story.story.tribe_sent = true
		return
	if w.is_indoors():
		return
	w.follow_gap = float(cfg.get("follow_gap", w.follow_gap))
	_follow_into(w, tribe)


## Where cat `id` stands in area `area_id`'s layout (its pos, or the start
## of its pacing path).
func _layout_pos(area_id: String, id: String) -> Vector2:
	for e: Dictionary in areas.area_data(area_id).get("npcs", []):
		if e.get("id", "") == id:
			if e.has("pos"):
				return _vec(e["pos"])
			if e.get("path", []).size() > 0:
				return _vec(e["path"][0])
	return world.player_pos if world != null else Vector2.ZERO


## The story's marks in area `w`: the rogue's scent trail (threatened) or
## the arrow out of the territory (bribed).
func _story_into(w) -> void:
	w.trail_marks = Story.trail(w.id, w.size)
	w.way_mark = Story.way_mark(w.id)
	w.way_facing = 1
	# The Gathering trip: the arrow by the next exit.
	var arrow: Vector2 = Story.trip_arrow(w.id, w.exits)
	if arrow != Vector2.INF:
		w.way_mark = arrow


## The rogue's conversation ended with rogue_met newly set: he walks off,
## bolts, or (bribed) takes the prey and stays put.
func _rogue_leaves() -> void:
	var plan: Dictionary = Story.leave_plan()
	match plan["mode"]:
		"stay":
			if Player.carried_item() != "":
				Player.state.carried_item = ""
				say(GameStrings.text("story.took_prey"))
		_:
			world.leave_npc(Story.rogue_npc(), plan["route"], plan["speed"])
	_story_into(world)


## Tells the world which of its scent spots the patrol wants (marked or not).
func _update_scent(w) -> void:
	var wanted := {}
	for m: Dictionary in Patrols.patrol.active.get("marks", []):
		if m["area"] == w.id:
			wanted[m["id"]] = Patrols.patrol.is_marked(m["area"], m["id"])
	w.set_scent_wanted(wanted)


## Where patrol mate number `i` waits at the camp entrance (the PatrolMeet
## marker, then a step back and to the side for each).
func meet_point(w, i: int) -> Vector2:
	var cfg: Dictionary = Patrols.config()
	var at: Vector2 = w.markers.get(str(cfg.get("meet", "PatrolMeet")), w.player_pos)
	var gap := float(cfg.get("meet_gap", 18))
	return at + Vector2(-gap * i, 14.0 * (i % 2))


## Patrol events: speech lines, mates walking to the entrance or home.
func _handle_patrol(events: Array[Dictionary]) -> void:
	for ev in events:
		match ev["type"]:
			"patrol_start":
				say(GameStrings.text("patrol.started"))
				for i in (ev["mates"] as Array).size():
					world.send_npc(ev["mates"][i], meet_point(world, i))
			"patrol_out":
				say(GameStrings.text("patrol.out"))
			"patrol_mark":
				say(GameStrings.text("patrol.marked"))
				_update_scent(world)
			"patrol_report":
				# Enough border patrols: Wick goes missing; the deputy
				# tells the news at the report (data/story.json).
				Story.border_marked(Patrols.mates())
				say(GameState.format_text(GameStrings.text("patrol.all_marked")))
				if sound != null:
					sound.play("confirm")
			"patrol_done":
				say(GameStrings.text("patrol.done"))
				if sound != null:
					sound.play("confirm")
				for id in ev["mates"]:
					if world.npc_by_id(id).get("visitor", false):
						continue
					world.send_home(id)
				world.stop_following()
				world.set_scent_wanted({})
	_place_overlays()


## Builds area `id` (data/areas.json) in the world SubViewport with Fern at
## spawn `spawn_name` (its "start" if there is no such spawn), replacing the
## area shown now. Camera limits follow the area. Needs, Player, flags and
## the time of day are untouched.
func load_area(id: String, spawn_name: String) -> bool:
	# The raid night: stepping out of the den, the rogues are at work and
	# the camp is wrecked (data/story.json raid).
	var raid_starts: bool = id == Story.meeting_area() and Story.raid_ready()
	if raid_starts:
		Story.start_raid()
	var w = areas.load_world(id, tuning, GameState.state)
	if w == null:
		return false
	if not w.spawns.has(spawn_name):
		push_warning("game: area '%s' has no spawn '%s'; using start" % [id, spawn_name])
		spawn_name = "start"
	w.hunt_tuning = Hunting.tuning
	w.player_state = Player.state
	w.is_night = Story.is_night()
	w.place_at_spawn(spawn_name)
	# Story beats: a missing cat is in no area (Story autoload).
	for npc: Dictionary in w.npcs.duplicate():
		if Story.absent(npc["id"], id):
			w.remove_npc(npc["id"])
	_patrol_into(w)
	_gathering_into(w)
	_story_into(w)
	_raid_into(w)
	_rebuild_into(w)
	_stones_into(w)
	meal = null
	if Story.meal_time() and id == Story.meeting_area():
		_start_meal(w)
	if world_view != null:
		viewport.remove_child(world_view)
		world_view.queue_free()
	_carry_chatter(w)
	_pending_talk = {}
	_held_lines = []
	world = w
	world_view = WorldView.new()
	world_view.name = "WorldView"
	viewport.add_child(world_view)
	viewport.move_child(world_view, 0)
	world_view.night_tint = Color(str(Story.rescue().get("tint", "#d4dcff")))
	if Story.rebuilding():
		world_view.assigned = Story.rebuild_config().get("team", [])
	world_view.setup(world, tuning, day)
	world_view.rustled.connect(_on_rustle)
	var lim: Rect2 = world.camera_bounds()
	camera.limit_left = int(lim.position.x)
	camera.limit_top = int(lim.position.y)
	camera.limit_right = int(lim.end.x)
	camera.limit_bottom = int(lim.end.y)
	_step_at = world.distance
	_setup_gait()
	_cam_center = Vector2.INF
	_cam_easing = false
	Player.arrive(id, spawn_name)
	# "Stay out of sight..." on arriving in the rogue camp (layout on_arrive).
	var arrive: Dictionary = w.arrival()
	if not arrive.is_empty():
		say(GameState.format_text(GameStrings.text(str(arrive.get("message", "")))))
	if raid_starts:
		say(GameState.format_text(GameStrings.text(str(Story.raid().get("arrive", "story.raid_arrive")))))
	if metrics != null:
		_update_camera(0.0)
		world_view.camera_rect = camera_rect
		world_view.sync()
	return true


func layout(m) -> void:
	metrics = m
	var v: Dictionary = tuning.get("view", {})
	var base := _vec(v.get("base", [480, 270]))
	var max_view := _vec(v.get("max", [640, 400]))
	var screen_px := Vector2(m.px_size)
	view_scale = pick_zoom(v, screen_px, zoom_override if zoom_override > 0 else Settings.camera_zoom)
	# Expand: fill the whole screen at this scale (ceil, so no gap at the
	# edges), but never more than max_view (then letterbox, centred).
	var want := (screen_px / view_scale).ceil().min(max_view)
	view_size = Vector2i(want)
	viewport.size = view_size
	var size_px := Vector2(view_size) * view_scale
	var pos_px := ((screen_px - size_px) / 2.0).floor()
	view_rect = Rect2(m.px_to_ui(pos_px), m.px_to_ui(size_px))
	view.position = view_rect.position
	view.scale = Vector2(view_scale, view_scale) / m.px_per_unit
	touch.layout(m)
	dialogue.touch_rows = ScreenMetrics.is_touch()
	var fit := ScreenMetrics.integer_fit(base, screen_px)
	var safe_px: Rect2i = m.safe_rect_px()
	dialogue.layout(m, dialogue.pick_scale(screen_px, float(safe_px.size.x), screen_px.y - float(safe_px.end.y), fit, Settings.text_scale))
	name_editor.layout(m)
	# The needs bars: top-left, in from the corner like the buttons, below
	# the build / fps label while that is on.
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var top: Vector2 = m.safe_rect.position + Vector2(inset, inset * 0.5)
	if Settings.debug_overlay:
		top.y += 16.0
	needs_hud.layout(m, top)
	_layout_fade(m)
	_cam_center = Vector2.INF
	_update_camera(0.0)
	_place_overlays()


func set_paused(p: bool) -> void:
	paused = p
	if p:
		touch.reset()


## Device pixels per world pixel for `screen_px` (tuning.json "view").
## `zoom` 0 = auto: the whole number k whose view height (screen / k) lies in
## `rows` and is closest to `target_rows` (if none does, the nearest k).
## `zoom` n > 0 = n times the largest k at which `base` fits the screen.
static func pick_zoom(v: Dictionary, screen_px: Vector2, zoom: int) -> int:
	var base := _vec(v.get("base", [480, 270]))
	if zoom > 0:
		return ScreenMetrics.integer_fit(base, screen_px) * zoom
	var target := float(v.get("target_rows", 160))
	var rows := _vec(v.get("rows", [135, 180]))
	var best := maxi(1, roundi(screen_px.y / target))
	var best_d := INF
	for k in range(1, int(screen_px.y / maxf(1.0, rows.x)) + 1):
		var h := screen_px.y / k
		if h >= rows.x and h <= rows.y and absf(h - target) < best_d:
			best_d = absf(h - target)
			best = k
	return best


## World pixels -> UI units.
func world_to_ui(p: Vector2) -> Vector2:
	return view_rect.position + (p - camera_rect.position) * view_rect.size / Vector2(view_size)


func is_talking() -> bool:
	return dialogue.is_open


## Follows the cat with smoothing (`view.camera_follow`). While talking,
## eases (`dialogue.camera_ease`) so the middle of the two cats sits in the
## middle of the world left visible above the dialogue box, then eases back.
## The camera sits on whole world pixels, and while it trails a walking cat
## its offset from her is rounded (not its position), so she never jitters
## by a pixel against the screen while the meadow scrolls under her.
func _update_camera(dt: float) -> void:
	var vs := Vector2(view_size)
	var target: Vector2 = world.camera_rect(vs).get_center()
	var rate := float(tuning.get("view", {}).get("camera_follow", 8))
	if world.is_talking():
		target = _talk_center()
		_cam_easing = true
	elif in_cutscene():
		# The scene's camera (or following Fern), lifted clear of the box.
		var p: Vector2 = cutscene.camera_point()
		if p != Vector2.INF:
			target = p
		if dialogue.is_open:
			target.y += _box_lift()
		_cam_easing = true
	if _cam_easing:
		rate = float(tuning.get("dialogue", {}).get("camera_ease", 10))
	if _cam_center == Vector2.INF or dt <= 0.0 or rate <= 0.0:
		_cam_center = target
	else:
		_cam_center = _cam_center.lerp(target, 1.0 - exp(-rate * dt))
	if _cam_easing and not world.is_talking() and _cam_center.distance_to(target) < 0.5:
		_cam_easing = false
	if _cam_center.distance_to(target) < 0.25:
		_cam_center = target
	var top_left: Vector2 = world.camera_rect(vs, _cam_center, false).position
	var anchor: Vector2 = world.player_pos.round()
	top_left = anchor + (top_left - world.player_pos).round()
	camera_rect = world.camera_rect(vs, top_left + vs / 2.0)
	camera.position = camera_rect.position
	# A short shake (the raid's crash): whole world pixels, cosmetic.
	camera.offset = Vector2.ZERO
	if _shake_t > 0.0:
		camera.offset = Vector2(randi_range(-2, 2), randi_range(-1, 1))


func _talk_center() -> Vector2:
	var npc: Dictionary = world.npc_by_id(world.talk_id)
	var feet: Vector2 = (world.player_pos + npc["pos"]) / 2.0
	var mid := feet - Vector2(0, 10)
	return mid + Vector2(0, _box_lift())


## How far down to move the camera's centre so a point at it shows in the
## middle of the screen above the dialogue box (world px).
func _box_lift() -> float:
	# World y of the box's top edge, if the camera were at the top (offset
	# within the view is all that matters).
	var box_top_view: float = (dialogue.box_rect.position.y - view_rect.position.y) * float(view_size.y) / view_rect.size.y
	var free_mid := clampf(box_top_view, 0.0, float(view_size.y)) / 2.0
	# A little lift, so heads clear the name plate and choices sit beside them.
	var lift := float(tuning.get("dialogue", {}).get("camera_lift_px", 6))
	return float(view_size.y) / 2.0 - free_mid + lift


static func _vec(a: Variant) -> Vector2:
	return Vector2(float(a[0]), float(a[1])) if a is Array and a.size() >= 2 else Vector2.ZERO


func _process(dt: float) -> void:
	if paused or held or metrics == null:
		return
	if naming():
		return  # the world waits behind the Name Editor
	var inp := GameInput.read(touch)
	if touch.stick_vector != Vector2.ZERO:
		_set_last_input("touch")
	# No control while fading or passed out.
	var locked: bool = travel.busy() or in_cutscene()
	_handle(world.step(dt, Vector2.ZERO if locked else inp["move"], false if locked else inp["run"], inp["crouch"] and not locked))
	if cutscene != null:
		_cutscene_events(cutscene.step(dt, world.camera_rect(Vector2(view_size)).get_center()))
	if meal != null:
		_handle_meal(meal.step(world, dt))
	_step_drive(dt)
	if world.action == "peel" and not _interact_held():
		world.cancel_peel()
		say(GameStrings.text("rebuild.hold_bark"))
	if travel.busy():
		_handle_travel(travel.step(dt))
	else:
		Needs.step(dt)
		_check_collapse()
		_check_story_scene()
		_check_talks()
	_step_chatter(dt)
	day.step(dt, GameState.state.flags, is_talking())
	_update_camera(dt)
	world_view.camera_rect = camera_rect
	world_view.sync(dt)
	_update_sound()
	_message_t = maxf(0.0, _message_t - dt)
	_shake_t = maxf(0.0, _shake_t - dt)
	_place_overlays()
	_update_fade()


## Story scenes that start by themselves: home with Wick, in camp, the
## rogue meeting (data/story.json raid). Waits for fades, talks and other
## scenes to finish.
func _check_story_scene() -> void:
	if in_cutscene() or is_talking() or world.is_talking() or world.is_busy() or world.is_leaping():
		return
	if world.id == Story.meeting_area() and Story.meeting_due():
		play_cutscene(Story.meeting_cutscene())
	elif world.id == Story.meeting_area() and Story.rebuild_meeting_due():
		# The morning after the raid: the rebuilding meeting.
		play_cutscene(str(Story.rebuild_config().get("meeting_cutscene", "")))
	elif world.id == Story.meeting_area() and Story.rebuild_done_due():
		# Every job done: Larch says the camp is whole (Part E).
		Story.finish_rebuild()
		play_cutscene(str(Story.rebuild_config().get("done_cutscene", "")))
	elif world.id == Story.meeting_area() and Story.gathering_due():
		# The camp is whole: tonight the moon is full (the Gathering, 2.17).
		play_cutscene(str(Story.gathering().get("call_cutscene", "")))
	elif world.id == str(Story.rescue().get("rest_area", "apprentices_den")) and Story.raid_waking():
		# The raid night: a crash wakes Fern in her nest.
		play_cutscene(Story.raid_cutscene("wake"))


## Shakes the screen for `seconds` (cosmetic).
func shake(seconds: float) -> void:
	_shake_t = maxf(_shake_t, seconds)


## Fern walked up to a rogue in the raid and pressed interact: she leaps at
## him and is shaken off (the shove cutscene, once); after that she knows
## she can't stop them alone.
func shove(ev: Dictionary) -> bool:
	if in_cutscene() or travel.busy():
		return false
	if Story.driving():
		return hiss(str(ev.get("id", "")))
	if GameState.get_flag("raid") != "outside":
		say(GameState.format_text(GameStrings.text(str(Story.raid().get("alone", "story.raid_alone")))))
		return false
	var data: Dictionary = Cutscene.load_file(Story.raid_cutscene("shove"))
	if data.is_empty():
		return false
	_shove_target = str(ev.get("id", ""))
	var npc: Dictionary = world.npc_by_id(_shove_target)
	if npc.has("path"):
		npc["wait"] = 1.0e9  # holds still while she leaps at him
		npc["moving"] = false
	return play_cutscene_data(Cutscene.bind(data, {"$target": _shove_target}))


## Fern hisses at rogue `id` (Part C, once anyone is up): his courage drops
## (raid_drive.gd hiss(); nothing while it cools down).
func hiss(id: String) -> bool:
	var npc: Dictionary = world.npc_by_id(id)
	if npc.is_empty():
		return false
	var evs: Array[Dictionary] = Story.drive.hiss(world, id, Story.all_woken())
	if evs.is_empty():
		return false
	world.facing = 1 if npc["pos"].x >= world.player_pos.x else -1
	world.player_vel = Vector2.ZERO
	world._begin_action("hiss", 0.35, npc["pos"])
	if sound != null:
		sound.play("hiss")
	_handle_drive(evs)
	return true


## Fern yowls into a den (a raid wake spot): its line, then its cats come
## out and join in (Part C).
func wake_den(ev: Dictionary) -> bool:
	if in_cutscene() or travel.busy():
		return false
	var d: Dictionary = Story.den(str(ev.get("spot", "")))
	if d.is_empty() or GameState.get_flag(str(d["flag"])):
		return false
	var data: Dictionary = Cutscene.load_file(str(Story.raid().get("den_cutscene", "")))
	if data.is_empty():
		return false
	_waking_den = str(d["id"])
	return play_cutscene_data(Cutscene.bind(data, {"$line": GameState.format_text(GameStrings.text(str(d["line"])))}))


## Den `den_id` is up: its cats come out of its mouth (they join in).
func _bring_out(den_id: String) -> void:
	if not Story.wake_den(den_id):
		return
	var d: Dictionary = Story.den(den_id)
	var mouth := _vec(d.get("mouth", [0, 0]))
	var i := 0
	for id in d.get("cats", []):
		_add_tribe_cat(world, str(id), mouth + Vector2(-8.0 + 8.0 * i, 2.0 * (i % 2)))
		i += 1
	_place_overlays()


## Puts tribe cat `id` (from the area's layout) at `at`, awake and waiting
## (the raid: off the rock, out of its den).
func _add_tribe_cat(w, id: String, at: Vector2) -> void:
	var npc: Dictionary = w.npc_by_id(id)
	if npc.is_empty():
		for e: Dictionary in areas.area_data(w.id).get("npcs", []):
			if e.get("id", "") == id:
				npc = w.add_npc(e, at)
				break
		if npc.is_empty():
			return
		if world_view != null and w == world:
			world_view.add_npc(npc)
	npc["perch"] = 0.0
	npc["behavior"] = "stand" if npc["behavior"] == "lie" else npc["behavior"]
	w.place_npc(id, at, 1)


## The raid in a freshly loaded camp: awake cats at their den mouths
## (driving), or the guards at the entrance (after the quick talk).
func _raid_into(w) -> void:
	if not Story.raid_on() or w.id != Story.meeting_area():
		return
	match GameState.get_flag("raid"):
		"shoved":
			for d: Dictionary in Story.dens():
				if not GameState.get_flag(str(d["flag"])):
					continue
				var mouth := _vec(d.get("mouth", [0, 0]))
				var i := 0
				for id in d.get("cats", []):
					_add_tribe_cat(w, str(id), mouth + Vector2(-8.0 + 8.0 * i, 2.0 * (i % 2)))
					i += 1
		"settled":
			var g: Dictionary = Story.guards()
			for id: String in g:
				_add_tribe_cat(w, id, w.markers.get(str(g[id]), w.player_pos))
				w.npc_by_id(id)["facing"] = -1


## Stepping stones in a freshly loaded area: finds already taken (their
## found_<item> flags) stay gone.
func _stones_into(w) -> void:
	if w.stones == null:
		return
	for st: Dictionary in w.stones.list:
		if st["find"] != "" and bool(GameState.get_flag("found_" + str(st["find"]))):
			w.stones.found[st["find"]] = true


## The rebuild in a freshly loaded area: the pickups not yet taken (Part
## D); the places still to clear, cleared ones gone, half-smoothed ground
## faded, and the pile holding what has been brought (Part E).
func _rebuild_into(w) -> void:
	w.pickups_wanted = {}
	w.clear_wanted = {}
	if not Story.rebuilding():
		return
	for pk: Dictionary in w.pickups:
		if not Story.rebuild.is_taken(w.id, pk["id"]):
			w.pickups_wanted[pk["id"]] = true
	for cs: Dictionary in w.clear_spots:
		var id: String = cs["id"]
		if Story.rebuild.is_cleared(id):
			w.remove_piece(id)
			continue
		w.clear_wanted[id] = Story.rebuild.presses_on(id)
		w.set_piece_alpha(id, 1.0 - float(Story.rebuild.presses_on(id)) / float(cs["presses"]))
	if not w.pile.is_empty() and w.is_damaged(str(Story.rebuild.job("prey").get("damage", "pile"))):
		w.pile["prey"] = mini(Story.rebuild.prey_brought, int(w.pile["max"]))
		if Story.rebuild.prey_brought > 0:
			w.remove_piece(str(Story.rebuild_config().get("pile_bones", "")))
	w._update_focus()


## A press on a place to clear (Part E): debris is dragged aside at once
## (Fern keeps a branch if her mouth is free and a den still wants one);
## scratched ground takes a few presses, its marks fading with each.
func clear_spot(ev: Dictionary) -> void:
	var cs: Dictionary = world.clear_by_id(str(ev.get("id", "")))
	if cs.is_empty():
		return
	var kind: String = cs["kind"]
	var texts: Dictionary = Story.rebuild_config().get("clear", {}).get(kind, {})
	var r: Dictionary = Story.clear_press(cs["id"], kind, int(cs["presses"]))
	if not r["done"]:
		world.set_piece_alpha(cs["id"], 1.0 - float(r["n"]) / float(r["of"]))
		world.clear_wanted[cs["id"]] = r["n"]
		say(GameStrings.text(str(texts.get("press", ""))).replace("{n}", str(r["n"])).replace("{of}", str(r["of"])))
		return
	world.remove_piece(cs["id"])
	var key := str(texts.get("done", ""))
	if kind == "debris" and world.carrying() == "" and _den_wants("branch"):
		Player.state.carried_item = "branch"
		key = str(texts.get("kept", key))
	if sound != null:
		sound.play("confirm" if r["job_done"] else "drop")
	say(GameStrings.text(key))


## Some torn den still needs `item`.
func _den_wants(item: String) -> bool:
	for d: Dictionary in Story.rebuild.dens():
		if Story.rebuild.needs_left(str(d["id"])).has(item):
			return true
	return false


## Prey reached the pile while rebuilding (Part E): it counts, and the
## bones the rogues left go with the first.
func _rebuild_prey() -> void:
	if not Story.rebuilding():
		return
	Story.rebuild_prey()
	world.remove_piece(str(Story.rebuild_config().get("pile_bones", "")))


## Fern at a den's repair spot: drops what she carries if the den needs it;
## the last thing makes it whole (a short fade, the den intact).
func repair(ev: Dictionary) -> bool:
	var spot := str(ev.get("spot", ""))
	var item: String = world.carrying()
	if item == "":
		say(GameStrings.text("rebuild.bring"))
		return false
	var r: String = Story.deliver_material(spot, item)
	match r:
		"not_needed", "none":
			say(GameStrings.text("rebuild.not_needed"))
			return false
	Player.state.carried_item = ""
	if sound != null:
		sound.play("drop")
	if r == "placed":
		say(GameStrings.text("rebuild.placed"))
		return true
	# Whole again: fade, and the camp comes back with that den mended.
	if sound != null:
		sound.play("confirm")
	_hold_pos = world.player_pos
	if travel.scene(world.id, "_here", GameState.format_text(GameStrings.text(str(Story.rebuild_config().get("den_whole", "rebuild.den_whole")))), false, false):
		_after_travel_start()
	return true


## Is the interact button held (keys, pad, or the paw button)? Peeling
## bark needs it held.
func _interact_held() -> bool:
	for a in ["interact", "pounce"]:
		if InputMap.has_action(a) and Input.is_action_pressed(a):
			return true
	return touch.paw_held()


## Courage: tribe cats close in, rogues bolt (Part C).
func _step_drive(dt: float) -> void:
	if not Story.driving() or world.id != Story.meeting_area() or in_cutscene() or travel.busy():
		world_view.courage = _courage_shown()
		return
	var helpers: Array = Story.awake_cats().filter(func(id): return not world.npc_by_id(id).is_empty())
	_handle_drive(Story.drive.step(world, dt, helpers, Story.all_woken()))
	world_view.courage = _courage_shown()


## Rogue id -> courage for the bars (while the rogues are in camp after the
## shove), else {}.
func _courage_shown() -> Dictionary:
	var out := {}
	if GameState.get_flag("raid") != "shoved" or not GameState.get_flag("rogues_in_camp") or world.id != Story.meeting_area():
		return out
	for id in Story.drive.at_work(world):
		out[id] = Story.drive.courage_of(id)
	return out


## A rogue's courage broke: he runs out through the entrance; the last one
## (Slate) stops there for his parting line and the quick talk follows.
func _handle_drive(events: Array[Dictionary]) -> void:
	for ev in events:
		if ev["type"] != "bolt":
			continue
		var id := str(ev["id"])
		Story.drive.driven_out(id)
		GameState.changed.emit()
		if sound != null:
			sound.play("yowl")
		if ev.get("last", false):
			play_cutscene(str(Story.raid().get("driven_cutscene", "")))
			continue
		var route: Array = []
		for m in Story.raid().get("entrance", []):
			route.append(world.markers.get(str(m), world.player_pos))
		world.leave_npc(id, route, Story.drive.run_speed)


## Plays cutscene `path` where Fern stands (no hiding). False if no file.
func play_cutscene(path: String) -> bool:
	return play_cutscene_data(Cutscene.load_file(path))


## Plays cutscene `data` (a cutscene file's contents).
func play_cutscene_data(data: Dictionary) -> bool:
	if in_cutscene() or travel.busy():
		return false
	if data.is_empty():
		return false
	world.player_vel = Vector2.ZERO
	world.running = false
	world.focus_id = ""
	touch.reset()
	_message_t = 0.0
	cutscene = Cutscene.new(data)
	_cutscene_events(cutscene.start(world, GameState.state, world.camera_rect(Vector2(view_size)).get_center()))
	_update_touch_visibility()
	_place_overlays()
	return true


## The meal after the rogue meeting in area `w`: the pile stocked for every
## eater plus Fern's share (minus what was taken), the cats that haven't
## eaten yet queue up for it.
func _start_meal(w) -> void:
	if w.pile.is_empty():
		return
	w.pile["prey"] = Story.meeting_prey(int(w.pile["prey"]), int(w.pile["max"]))
	meal = Meal.new(Story.meal_config(), Story.story.meal_done)
	meal.fern_ate = bool(GameState.get_flag("meal_eaten"))


func _handle_meal(events: Array[Dictionary]) -> void:
	for ev in events:
		match ev["type"]:
			"npc_ate":
				Story.npc_ate(ev["id"])
			"meal_done":
				meal = null


## Bedtime after the meeting but Fern hasn't eaten: she must eat first
## (already full counts as eaten).
func _needs_meal_first() -> bool:
	if not Story.bedtime() or GameState.get_flag("meal_eaten"):
		return false
	if Needs.needs.is_full():
		Story.fern_ate(false)
		return false
	return true


## Hunger or thirst at 0 makes Fern pass out, once: not mid-conversation or
## mid-meal (those finish first), and never while a fade already runs.
func _check_collapse() -> void:
	if Needs.needs.collapsed() and not is_talking() and not in_cutscene() and not world.is_talking() and not world.is_busy() and not world.is_leaping():
		collapse()


## Starts passing out (false if a fade or collapse is already running).
func collapse() -> bool:
	if not travel.collapse(Player.recovery_area, Player.recovery_spawn):
		return false
	world.player_vel = Vector2.ZERO
	world.running = false
	world_view.pose = "down"
	touch.reset()
	_update_touch_visibility()
	_update_fade()
	return true


## An exit was walked into: fade out, load the other area, fade in. Out of
## camp through the entrance, a gathered patrol sets out.
func _on_exit(ev: Dictionary) -> void:
	if not areas.has(ev["to"]):
		push_warning("game: exit '%s' leads to unknown area '%s'" % [ev["id"], ev["to"]])
		return
	if world.id == Story.prison_area() and _prison_placeholder():
		return
	var cfg: Dictionary = Patrols.config()
	if world.id == str(cfg.get("camp", "camp")) and ev["id"] == str(cfg.get("entrance_exit", "")):
		Patrols.left_camp()
		Story.leave_camp()
	if travel.go(ev["to"], ev["spawn"]):
		touch.reset()
		_update_touch_visibility()
		_update_fade()


## Part A's stand-in for escaping the prisoner den (Part D): walking out
## shows "To be continued" on black and goes home; morning.
func _prison_placeholder() -> bool:
	var rs: Dictionary = Story.rescue()
	var to: Array = rs.get("escape_to", ["camp", "start"])
	if not travel.scene(str(to[0]), str(to[1]), GameState.format_text(GameStrings.text(str(rs.get("escape_message", "")))), false, false):
		return false
	Story.escape_placeholder()
	_after_travel_start()
	return true


## Sleeping in her nest (told the deputy, not night yet): she lies down,
## "You can't stop thinking about Wick..." on black, and wakes at night.
func rest_in_nest() -> bool:
	if not Story.can_rest() or travel.busy() or _needs_meal_first():
		return false
	var rs: Dictionary = Story.rescue()
	if not travel.scene(str(rs.get("rest_area", "apprentices_den")), str(rs.get("rest_spawn", "nest")), GameState.format_text(GameStrings.text(Story.sleep_message_key()))):
		return false
	Story.rest()
	world.player_vel = Vector2.ZERO
	world.running = false
	world_view.pose = "down"
	_after_travel_start()
	return true


## A fade started: no control, no touch controls, the overlay up.
func _after_travel_start() -> void:
	touch.reset()
	_message_t = 0.0
	_update_touch_visibility()
	_update_fade()
	_place_overlays()


func _handle_travel(events: Array[Dictionary]) -> void:
	for ev in events:
		match ev["type"]:
			"load":
				# Lines from before the fade are gone; the new area's arrival
				# line ("Stay out of sight...") stays.
				_message_t = 0.0
				if ev["collapsed"]:
					# Carried home: rested, needs restored, nothing in her mouth.
					Needs.needs.restore()
					Needs.refresh()
					Player.drop_carried()
					Player.state.collapses += 1
				if ev["spawn"] == "_here":
					# A fade in place (a den made whole): same spot after.
					var at := _hold_pos
					var face: int = world.facing
					load_area(ev["area"], "start")
					if at != Vector2.INF:
						world.player_pos = at
						world.facing = face
						world.reset_trail()
						world._update_focus()
						_cam_center = Vector2.INF
						_update_camera(0.0)
					_hold_pos = Vector2.INF
				elif ev["collapsed"] and ev["area"] == world.id:
					world.place_at_spawn(ev["spawn"])
					Player.arrive(ev["area"], world_spawn_name(ev["spawn"]))
					_cam_center = Vector2.INF
					_update_camera(0.0)
				else:
					load_area(ev["area"], ev["spawn"])
				if ev["collapsed"] or (ev.get("kind", "") == "scene" and travel.wakes()):
					world_view.pose = "down"
			"wake":
				world_view.pose = "wake"
			"message_done":
				world_view.pose = ""
			"done":
				_update_touch_visibility()
		_place_overlays()


func world_spawn_name(n: String) -> String:
	return n if world.spawns.has(n) else "start"


## Debug overlay helper: sets hunger or thirst (e.g. to 5, to test passing out).
func debug_set_need(which: String, value: int) -> void:
	Needs.set_value(which, value)


## Debug overlay helper: a mouse at the prey spot nearest Fern (if free).
func debug_spawn_mouse() -> bool:
	if world.hunt == null:
		return false
	return not world.hunt.spawn_at(world.hunt.nearest_spot(world.player_pos)).is_empty()


## Leaps at the mouse in range (if any).
func pounce() -> bool:
	if is_talking() or travel.busy():
		return false
	var ev: Array[Dictionary] = world.pounce()
	_handle(ev)
	return not ev.is_empty()


## Eats the carried mouse (the touch Eat button).
func eat_carried() -> void:
	if is_talking() or travel.busy():
		return
	_handle(world.eat_carried(Needs.needs))
	Needs.refresh()


func _layout_fade(m) -> void:
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var safe: Rect2 = m.safe_rect
	var w := minf(safe.size.x - 32.0, 520.0)
	fade_message.size = Vector2(w, 0)
	fade_message.custom_minimum_size = Vector2(w, 0)
	fade_hint.custom_minimum_size = Vector2(w, 0)


## The black overlay follows travel.black(); after passing out, the message
## (and a hint) shows on it.
func _update_fade() -> void:
	if fade == null:
		return
	var a: float = travel.black()
	fade.visible = a > 0.0
	fade.color = Color(0, 0, 0, a)
	var show_msg: bool = travel.phase == "message"
	fade_message.visible = show_msg
	fade_hint.visible = show_msg and travel.phase_time() >= travel.min_message_s
	if show_msg and metrics != null:
		fade_message.text = Player.collapse_message if travel.kind == "collapse" else travel.message
		var touchy: bool = last_input == "touch" or (last_input == "" and ScreenMetrics.is_touch())
		fade_hint.text = GameStrings.text("collapse.continue_touch" if touchy else "collapse.continue_keys")
		var safe: Rect2 = metrics.safe_rect
		fade_message.reset_size()
		fade_hint.reset_size()
		var c := safe.get_center()
		fade_message.position = metrics.snap(c - Vector2(fade_message.size.x / 2.0, fade_message.size.y))
		fade_hint.position = metrics.snap(Vector2(c.x - fade_hint.size.x / 2.0, c.y + 18.0))


## Footsteps every few px walked (grass or path), ambience for the time of
## day and the pond.
func _update_sound() -> void:
	if sound == null:
		return
	# Stalking is quieter.
	var hush := -12.0 if world.crouching else 0.0
	var moving: bool = world.speed() >= world_view.idle_speed and not world.is_busy()
	if sound.footstep_style() == "soft":
		# One soft pad per paw, when the drawn paw lands.
		var paws := gait.step(world.distance, world.running)
		if moving:
			for paw in paws:
				sound.paw_step(world.surface(), paw, world.running, hush)
	else:
		var every := float(tuning.get("audio", {}).get("footstep_px", 14))
		if world.distance - _step_at >= every and not world.is_busy():
			_step_at = world.distance
			if moving:
				sound.footstep(world.surface(), hush)
	sound.set_indoors(world.is_indoors())
	if world.is_night:
		sound.set_time(0.0, 1.0)
	else:
		sound.set_time(day.day_amount(), day.night_amount())
	var r := float(world.pond.get("lap_radius", 40)) if not world.pond.is_empty() else 1.0
	sound.set_pond_near(1.0 - clampf(world.pond_distance() / r, 0.0, 1.0))


## The stride lengths come from Fern's walk / run sheets (frames x
## stride_px), so the paws land with the drawn legs.
func _setup_gait() -> void:
	var anims: Dictionary = world_view.player.anims if world_view.player != null else {}
	var w: Dictionary = anims.get("walk", {})
	var r: Dictionary = anims.get("run", {})
	gait.configure(tuning.get("audio", {}).get("gait", {}),
		float(w.get("frames", 8)) * float(w.get("stride_px", 4.5)),
		float(r.get("frames", 8)) * float(r.get("stride_px", 7.0)))
	gait.reset(world.distance)


func _on_rustle(_kind: String) -> void:
	if sound != null:
		sound.play("rustle")


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_set_last_input("touch")
	elif (event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed():
		_set_last_input("keys")
	if travel != null and travel.phase == "message" and not paused and _is_continue(event):
		travel.confirm()
		get_viewport().set_input_as_handled()


## A tap, a real click, Interact / Enter or a gamepad button (not emulated
## mouse events from touch, so a tap counts once).
func _is_continue(event: InputEvent) -> bool:
	if event.is_echo() or not event.is_pressed():
		return false
	if event is InputEventScreenTouch:
		return true
	if event is InputEventMouseButton:
		return event.device != InputEvent.DEVICE_ID_EMULATION
	if event is InputEventJoypadButton:
		return true
	return event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")


func _unhandled_input(event: InputEvent) -> void:
	if paused or held or travel.busy() or naming():
		return
	if is_talking():
		_dialogue_input(event)
		return
	if in_cutscene():
		return
	# Pounce shares Interact's keys: a mouse in range wins.
	if event.is_action_pressed("pounce") and not event.is_echo() and world.can_pounce():
		pounce()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact") and not event.is_echo():
		interact()
		get_viewport().set_input_as_handled()


## Keyboard / gamepad while the box is open: Interact finishes or advances,
## up/down pick a choice (the left stick counts once per push).
func _dialogue_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event is InputEventJoypadMotion:
		if event.axis == JOY_AXIS_LEFT_Y:
			if absf(event.axis_value) > 0.6 and not _stick_y_held:
				_stick_y_held = true
				dialogue.move_selection(1 if event.axis_value > 0.0 else -1)
			elif absf(event.axis_value) < 0.3:
				_stick_y_held = false
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact"):
		dialogue.press()
	elif event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"):
		dialogue.move_selection(-1)
	elif event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"):
		dialogue.move_selection(1)
	else:
		return
	get_viewport().set_input_as_handled()


func _on_touch_interact() -> void:
	if not paused and not travel.busy():
		interact()


## Interacts with whatever has focus: talks to a cat, eats from the pile or
## drinks at the pond.
func interact() -> void:
	if is_talking() or travel.busy() or in_cutscene():
		return
	_handle(world.interact(Needs.needs))
	Needs.refresh()
	world_view.sync()
	_place_overlays()


## World events: conversations, eating and drinking (sounds), short lines.
func _handle(events: Array[Dictionary]) -> void:
	for ev in events:
		match ev["type"]:
			"talk":
				_talk_npc = str(ev.get("id", ""))
				# Choices may depend on what Fern carries ("I brought you prey.").
				GameState.set_flag("carrying", world.carrying() != "")
				_rogue_was_met = bool(GameState.get_flag("rogue_met"))
				if _talk_npc == Patrols.deputy():
					Patrols.prepare_offer()
				_show(DialogueManager.start(ev["dialogue"], DialogueManager.follow_up_for(_talk_npc)))
			"eat":
				if sound != null:
					sound.play("eat")
				if ev.get("carried", false):
					say(GameStrings.text("hunt.ate"))
				if Story.meal_time():
					Story.fern_ate(not ev.get("carried", false))
					if meal != null:
						meal.fern_ate = true
			"pounce":
				if sound != null:
					sound.play("pounce")
			"catch":
				if sound != null:
					sound.play("catch")
			"miss", "mouse_flee":
				if sound != null:
					sound.play("flee", _distance_db(ev.get("pos", world.player_pos)))
			"squeak":
				var db := _distance_db(ev["pos"])
				if sound != null and db > -60.0:
					sound.play("squeak", db)
			"deliver":
				if sound != null:
					sound.play("drop")
				say(GameStrings.text("hunt.delivered"))
				_rebuild_prey()
				_handle_patrol(Patrols.delivered())
			"give":
				if sound != null:
					sound.play("drop")
			"drink":
				if sound != null:
					sound.play("drink")
			"message":
				if str(ev.get("spot", "")) == _rest_spot() and Story.can_rest() and _needs_meal_first():
					say(GameState.format_text(GameStrings.text(str(Story.raid().get("eat_first", "story.eat_first")))))
					continue
				if str(ev.get("spot", "")) == _rest_spot() and rest_in_nest():
					continue
				if ev["key"] == "needs.not_hungry" and Story.meal_time():
					# Already full: that counts as having eaten.
					Story.fern_ate(false)
				say(GameState.format_text(GameStrings.text(ev["key"])))
			"exit":
				_on_exit(ev)
			"marking":
				if sound != null:
					sound.play("rustle")
			"scent":
				_handle_patrol(Patrols.mark(world.id, ev["id"]))
			"npc_left":
				world_view.remove_npc(ev["id"])
			"hide":
				hide_behind(ev)
			"sneak":
				sneak(ev)
			"shove":
				shove(ev)
			"wake":
				wake_den(ev)
			"repair":
				repair(ev)
			"pickup":
				Story.rebuild.take(world.id, str(ev["id"]))
				GameState.changed.emit()
				if sound != null:
					sound.play("rustle")
				var it: Dictionary = Story.rebuild_config().get("items", {}).get(ev["item"], {})
				say(GameStrings.text(str(it.get("picked", ""))))
			"peeling", "clearing":
				if sound != null:
					sound.play("rustle")
			"hop":
				if sound != null:
					sound.play("pounce")
			"hop_land":
				world_view.landed(str(ev["id"]))
				if sound != null:
					sound.play("step_path" if ev.get("bank", false) else "pond_lap")
			"found":
				GameState.set_flag("found_" + str(ev["item"]), true)
				if sound != null:
					sound.play("catch")
				say(GameState.format_text(GameStrings.text("river.found_" + str(ev["item"]))))
			"clear":
				clear_spot(ev)


## Quieter with distance from Fern; -80 dB (silent) past hunt.hear_px.
func _distance_db(p: Vector2) -> float:
	var hear := float(tuning.get("hunt", {}).get("hear_px", 260))
	var d: float = world.player_pos.distance_to(p)
	if d > hear:
		return -80.0
	return -18.0 * d / maxf(1.0, hear)


## Shows a short line over Fern for a moment (needs_hud.message_s).
func say(text: String) -> void:
	message.text = text
	_message_t = float(tuning.get("needs_hud", {}).get("message_s", 1.8))
	_place_overlays()


func _on_advance() -> void:
	if in_cutscene() and not cutscene.line.is_empty():
		_cutscene_events(cutscene.advance())
		return
	_show(DialogueManager.advance())


func in_cutscene() -> bool:
	return cutscene != null


## Fern's nest spot in her den (sleeping there starts the night).
func _rest_spot() -> String:
	return str(Story.rescue().get("rest_spot", "my_nest"))


## Hiding behind the rogue camp's log (a spot with "event": "hide"): Fern
## crouches there and the overheard talk plays (Story.cutscene_path()).
## Only once; afterwards there's nothing more to hear.
func hide_behind(ev: Dictionary) -> bool:
	if in_cutscene() or travel.busy():
		return false
	var path: String = Story.cutscene_path()
	if Story.sneaking():
		# Back at night: a look at Wick and his guard from cover.
		path = Story.night_cutscene("watch")
	elif not Story.can_hide():
		say(GameStrings.text("story.hide_again"))
		return false
	return _play_from_cover(ev, path)


## Leaving the log at night (Part A's coin flip, Story.fate()): the lucky
## or the caught cutscene; each ends in a fade ("then").
func sneak(ev: Dictionary) -> bool:
	if in_cutscene() or travel.busy() or not Story.sneaking():
		return false
	return _play_from_cover(ev, Story.night_cutscene(Story.fate()))


## Fern crouches at the cover spot's `at` and cutscene `path` plays.
func _play_from_cover(ev: Dictionary, path: String) -> bool:
	var data: Dictionary = Cutscene.load_file(path)
	if data.is_empty():
		return false
	world.player_pos = ev.get("at", world.player_pos)
	world.player_vel = Vector2.ZERO
	world.facing = 1
	world.hiding = true
	world.focus_id = ""
	world.reset_trail()
	touch.reset()
	_message_t = 0.0
	cutscene = Cutscene.new(data)
	_cutscene_events(cutscene.start(world, GameState.state, world.camera_rect(Vector2(view_size)).get_center()))
	_update_touch_visibility()
	_place_overlays()
	return true


## Cutscene events: its lines in the dialogue box, the box closing between
## them, the end (control back).
func _cutscene_events(events: Array[Dictionary]) -> void:
	for ev in events:
		match ev["type"]:
			"line":
				_show(ev)
			"line_done":
				if dialogue.is_open:
					_speaker = ""
					dialogue.close()
			"sound":
				if sound != null:
					sound.play(str(ev["name"]))
			"shake":
				shake(float(ev["s"]))
			"assign":
				world_view.assigned = ev["ids"]
			"end":
				_speaker = ""
				if dialogue.is_open:
					dialogue.close()
				var then: Dictionary = cutscene.then
				cutscene = null
				world.hiding = false
				if _shove_target != "":
					var rogue: Dictionary = world.npc_by_id(_shove_target)
					if rogue.has("path"):
						rogue["wait"] = float(rogue["pause"])
					_shove_target = ""
				if _waking_den != "":
					var den_id := _waking_den
					_waking_den = ""
					_bring_out(den_id)
				GameState.changed.emit()
				if Story.on_trip() and not world.is_indoors():
					# A stop talk on the trip is over: the tribe follows again.
					world.follow(Story.trip_tribe())
				if meal == null and Story.meal_time() and world.id == Story.meeting_area():
					# The meeting is over: the tribe goes to eat.
					_start_meal(world)
				if not then.is_empty():
					# Off somewhere through a fade (the prisoner den, home;
					# "_here": the same spot, after the fade).
					if str(then.get("spawn", "")) == "_here":
						_hold_pos = world.player_pos
					var text := GameState.format_text(GameStrings.text(str(then["message"]))) if then.has("message") else ""
					if travel.scene(str(then.get("area", world.id)), str(then.get("spawn", "start")), text, bool(then.get("lie", false)), bool(then.get("wake", false))):
						world.hiding = true
						if bool(then.get("lie", false)):
							world_view.pose = "down"
						_after_travel_start()
	if not events.is_empty():
		_update_touch_visibility()
		_place_overlays()


func _on_choice(index: int) -> void:
	_show(DialogueManager.choose(index))


func _show(ev: Dictionary) -> void:
	if ev["type"] == "await":
		# The conversation waits on a screen (_on_awaiting opens it); the
		# box steps aside, the talk lock stays.
		_speaker = ""
		dialogue.close()
	elif ev["type"] == "line":
		if ev["speaker"] != _speaker:
			_speaker = ev["speaker"]
			world_view.speak(_speaker)
		dialogue.show_selection = last_input != "touch" and not touch.visible
		var rows: bool = last_input == "touch" or (last_input == "" and ScreenMetrics.is_touch())
		if dialogue.touch_rows != rows:
			dialogue.touch_rows = rows
		dialogue.show_line(ev)
	else:
		_speaker = ""
		dialogue.close()
		world.end_talk()
		var who := _talk_npc
		_talk_npc = ""
		if who == Patrols.deputy():
			_handle_patrol(Patrols.after_talk())
		if who == Story.rogue_npc() and not _rogue_was_met and GameState.get_flag("rogue_met"):
			_rogue_leaves()
	_update_touch_visibility()
	_place_overlays()


## True while the Name Editor is up (the world is paused behind it).
func naming() -> bool:
	return name_editor != null and name_editor.is_open


## Opens the Name Editor. `from_dialogue`: a conversation waits on it and
## resumes when it closes. Not during a fade or while it is already open.
func open_name_editor(from_dialogue: bool = false) -> bool:
	if naming() or travel.busy():
		return false
	if not from_dialogue and (is_talking() or world.is_talking()):
		return false
	world.player_vel = Vector2.ZERO
	world.running = false
	touch.reset()
	name_editor.touch_mode = last_input == "touch" or (last_input == "" and ScreenMetrics.is_touch())
	name_editor.open(from_dialogue)
	_update_touch_visibility()
	naming_changed.emit(true)
	return true


## A cat was renamed or re-ranked: its name plate follows.
func _on_name_changed(_id: String, _value: String) -> void:
	dialogue.refresh_name()


func _on_awaiting(screen: String) -> void:
	if screen == "name_editor":
		open_name_editor(true)


func _on_name_editor_closed(confirmed: bool) -> void:
	naming_changed.emit(false)
	if name_editor.from_dialogue and DialogueManager.is_waiting():
		_show(DialogueManager.resume(confirmed))
	_update_touch_visibility()
	_place_overlays()


func _set_last_input(kind: String) -> void:
	if kind == last_input:
		return
	last_input = kind
	_update_touch_visibility()
	_place_overlays()


## Touch controls: on touch devices (or after touch input), hidden while a
## keyboard is used and while a conversation is open (a tap advances then).
func _update_touch_visibility() -> void:
	var show := last_input == "touch" or (last_input == "" and ScreenMetrics.is_touch())
	if is_talking() or naming() or in_cutscene() or (travel != null and travel.busy()):
		show = false
	if touch.visible != show:
		touch.visible = show
		touch.reset()


func _place_overlays() -> void:
	if metrics == null:
		return
	# The paw button lights up when someone is in range (the world view
	# shows the paw-print prompt over them).
	touch.highlight = world.focus_id != "" and not world.is_talking() and not world.is_busy() and not world.is_leaping()
	touch.hunt_buttons = world.hunt != null
	touch.can_pounce = world.can_pounce()
	touch.carrying = world.carrying_prey()
	_place_prompt_label()
	_place_goal()
	_place_checklist()
	_place_bubble()
	message.visible = _message_t > 0.0 and not is_talking()
	if message.visible:
		# Over Fern's head, kept inside the safe area.
		message.modulate.a = clampf(_message_t / 0.3, 0.0, 1.0)
		message.reset_size()
		var head := world_to_ui(world.player_pos - Vector2(0, 26))
		var pos := head - Vector2(message.size.x / 2.0, message.size.y)
		var safe: Rect2 = metrics.safe_rect
		pos.x = clampf(pos.x, safe.position.x, maxf(safe.position.x, safe.end.x - message.size.x))
		pos.y = clampf(pos.y, safe.position.y, maxf(safe.position.y, safe.end.y - message.size.y))
		message.position = metrics.snap(pos)


## Walk-and-talk: Fern stepped into a talk spot (layout "talks") she
## hasn't played yet: its lines as speech bubbles while she walks on, or
## its stop talk (a cutscene). Each plays once (Story.talks_done).
func _check_talks() -> void:
	if world.talks.is_empty() or in_cutscene() or is_talking() or world.is_talking() or travel.busy():
		return
	if not _pending_talk.is_empty():
		if not chatter.is_running():
			var talk := _pending_talk
			_pending_talk = {}
			Story.story.mark_talk(world.id, talk["id"])
			play_cutscene(str(talk["cutscene"]))
			if not _held_lines.is_empty():
				# Shown once the stop talk is over (bubbles wait under it).
				_chatter_events(chatter.start(_held_lines))
				_held_lines = []
		return
	var done: Array = []
	for t: Dictionary in world.talks:
		if Story.story.talk_done(world.id, t["id"]):
			done.append(t["id"])
	var talk: Dictionary = world.talk_at_player(done)
	if talk.is_empty():
		return
	if talk["cutscene"] != "":
		if chatter.is_running():
			# The line being said finishes first; the rest waits for after.
			_pending_talk = talk
			_held_lines = chatter.lines.slice(1)
			chatter.lines = chatter.lines.slice(0, 1)
			return
		Story.story.mark_talk(world.id, talk["id"])
		play_cutscene(talk["cutscene"])
		return
	Story.story.mark_talk(world.id, talk["id"])
	var lines: Array = []
	for l: Dictionary in talk["lines"]:
		var who := str(l.get("speaker", ""))
		# Only cats that are here say their line.
		if who == world_view.PLAYER_ID or not world.npc_by_id(who).is_empty():
			lines.append({"speaker": who, "text": GameState.format_text(str(l.get("text", "")))})
	if lines.is_empty():
		return
	if chatter.is_running():
		chatter.lines.append_array(lines)  # after what is being said now
	else:
		_chatter_events(chatter.start(lines))


## Runs the walk-and-talk lines (paused while a conversation, a cutscene,
## a fade or the Name Editor is up).
func _step_chatter(dt: float) -> void:
	if not chatter.is_running() or bubbles == null:
		return
	if in_cutscene() or is_talking() or travel.busy():
		return
	bubbles.tick(dt)
	_chatter_events(chatter.step(dt))


func _chatter_events(events: Array[Dictionary]) -> void:
	if bubbles == null:
		return
	for ev in events:
		match ev["type"]:
			"bubble":
				bubbles.show_line(str(ev["speaker"]), str(ev["text"]), float(ev["s"]))
			"bubble_end", "end":
				bubbles.hide_line()


## On the Gathering trip the tribe walks on with Fern, so what they are
## saying carries into the next area (the bubble waits out the fade); lines
## of cats who aren't there are dropped. Otherwise a new area stops it.
func _carry_chatter(w) -> void:
	if not chatter.is_running():
		_stop_chatter()
		return
	if not Story.gathering_on() or w.is_indoors():
		_stop_chatter()
		return
	var here := func(l: Dictionary) -> bool:
		var who := str(l.get("speaker", ""))
		return who == WorldView.PLAYER_ID or not w.npc_by_id(who).is_empty()
	if chatter.lines.all(here):
		return
	var kept: Array = chatter.lines.filter(here)
	_stop_chatter()
	if not kept.is_empty():
		_chatter_events(chatter.start(kept))


func _stop_chatter() -> void:
	chatter.stop()
	if bubbles != null:
		bubbles.hide_line()


## Where a speaker's head is (world px): Fern, or a cat in this area
## (INF if it isn't here).
func _head_of(who: String) -> Vector2:
	var head := float(tuning.get("chatter", {}).get("head_px", 24))
	if who == world_view.PLAYER_ID:
		return world.player_pos - Vector2(0, head)
	var npc: Dictionary = world.npc_by_id(who)
	if npc.is_empty():
		return Vector2.INF
	return npc["pos"] - Vector2(0, head + world_view.marks_height(who))


## The walk-and-talk bubble over its speaker (hidden under a conversation,
## a cutscene, a fade or the Name Editor).
func _place_bubble() -> void:
	if bubbles == null:
		return
	var at := _head_of(bubbles.speaker) if bubbles.showing() else Vector2.INF
	bubbles.visible = bubbles.showing() and at != Vector2.INF and not is_talking() and not in_cutscene() and not naming() and not (travel != null and travel.busy())
	if bubbles.visible:
		bubbles.place(world_to_ui(at), metrics.safe_rect, metrics.snap)


## The patrol's goal (or with no patrol, the story's: "Investigate the
## rogue scent by the river."), just under the needs bars (not over the
## Name Editor or a fade).
func _place_goal() -> void:
	var text: String = Patrols.goal_text()
	if text == "":
		text = Story.goal_text()
	goal_label.visible = text != "" and not naming() and not in_cutscene() and not (travel != null and travel.busy())
	if not goal_label.visible:
		return
	if goal_label.text != text:
		goal_label.text = text
	goal_label.reset_size()
	goal_label.position = metrics.snap(needs_hud.hud_rect.position + Vector2(0, needs_hud.hud_rect.size.y + 2.0))


## The rebuild checklist (while rebuilding; not over cutscenes, talks,
## fades or the Name Editor).
func _place_checklist() -> void:
	checklist.visible = Story.rebuilding() and not naming() and not in_cutscene() and not is_talking() and not (travel != null and travel.busy())
	if not checklist.visible:
		return
	var jobs: Array = []
	for j: Dictionary in Story.rebuild.jobs():
		jobs.append({"label": GameStrings.text(str(j["label"])), "n": j["n"], "total": j["total"]})
	checklist.set_jobs(GameStrings.text("rebuild.title"), jobs)
	var safe: Rect2 = metrics.safe_rect
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var top := float(tuning.get("needs_hud", {}).get("checklist_top", 70))
	checklist.place(Vector2(safe.end.x - inset, safe.position.y + top), metrics.snap)


## "Needs 2 branches, 1 bark" for a den's repair spot.
func _needs_text(spot_id: String) -> String:
	var left: Dictionary = Story.rebuild.needs_left(spot_id)
	var items: Dictionary = Story.rebuild_config().get("items", {})
	var parts: Array[String] = []
	for item: String in left:
		var it: Dictionary = items.get(item, {})
		var key := str(it.get("one" if int(left[item]) == 1 else "many", item))
		parts.append(GameStrings.text(key).replace("{n}", str(left[item])))
	return GameStrings.text("rebuild.needs").replace("{list}", ", ".join(parts))


## The focused place's name (a spot's `label`) just over its paw prompt,
## while the prompt shows and no line is being said.
func _place_prompt_label() -> void:
	var sp: Dictionary = world.spot_by_id(world.focus_id)
	var key: String = str(sp.get("label", ""))
	var text := ""
	if world.focus_id == _rest_spot() and world.id == str(Story.rescue().get("rest_area", "")) and Story.can_rest():
		key = str(Story.rescue().get("rest_label", "story.sleep_label"))
	if str(sp.get("event", "")) == "repair":
		text = _needs_text(sp["id"])
	elif world.focus_kind() == "pickup":
		var pk: Dictionary = world.pickup_by_id(world.focus_id.trim_prefix(world.PICKUP_PREFIX))
		key = str(Story.rebuild_config().get("items", {}).get(pk.get("item", ""), {}).get("label", ""))
	elif world.focus_kind() == "clear":
		var cs: Dictionary = world.clear_by_id(world.focus_id.trim_prefix(world.CLEAR_PREFIX))
		key = str(Story.rebuild_config().get("clear", {}).get(cs.get("kind", ""), {}).get("label", ""))
	if text == "" and key != "":
		text = GameState.format_text(GameStrings.text(key))
	var paw: Sprite2D = world_view.paw
	prompt_label.visible = text != "" and paw.visible and _message_t <= 0.0 and not in_cutscene() and not (travel != null and travel.busy())
	if not prompt_label.visible:
		return
	prompt_label.text = text
	prompt_label.reset_size()
	var top := world_to_ui(paw.position + Vector2(paw.texture.get_width() / 2.0, -1.0))
	var pos := top - Vector2(prompt_label.size.x / 2.0, prompt_label.size.y)
	var safe: Rect2 = metrics.safe_rect
	pos.x = clampf(pos.x, safe.position.x, maxf(safe.position.x, safe.end.x - prompt_label.size.x))
	pos.y = clampf(pos.y, safe.position.y, maxf(safe.position.y, safe.end.y - prompt_label.size.y))
	prompt_label.position = metrics.snap(pos)
