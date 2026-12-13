extends Control
## The combat sandbox (Combat sandbox milestone, Part A): a test screen
## where the only thing to do is fight. Opened from scene select ("Combat
## sandbox", data/scene_select.json "screens"); not part of the story and
## no new game (flags, needs, the area are left alone).
##
## The arena is a World (data/combat_arena.json: a clearing ringed by
## bushes, rocks and trees) drawn by a WorldView with Fern's own sprite
## hidden, in a SubViewport at the game's camera zoom (game.gd pick_zoom).
## The fight is scripts/core/combat.gd (fighters: scripts/core/fighter.gd,
## data/combat.json); each fighter is drawn by fighter_view.gd, y-sorted
## with the props, and its numbers are on that node for the remote
## Inspector.
##
## Controls are actions (game_input.gd): move (stick / WASD / arrows),
## swipe (J / Space / Enter, pad West, the touch paw button), dodge (K /
## Shift, pad South, the touch Dodge button). R resets, L shows / hides the
## labels, Esc / pad Back goes back to scene select. Buttons along the top
## (48 units, in from the safe area): Reset, Labels, one per fighter but
## Fern (in / out of the fight: resets it), Back.
##
## Over each fighter (labels on): its name and health, and an AI fighter's
## state. Hits pop the damage over the target (gold for a full-meter swipe,
## paper white for a weak one). Top left: Fern's health and attack meter.
##
## Part B, the end of a fight (combat.gd `outcome`): the fox flees off the
## arena ("win"), or Fern backs off with a short line over her head
## ("lose"). `END_PANEL_S` later the end panel shows: a title and Again
## (reset; Enter / Space / pad South) and Back (scene select; Esc / pad
## East / pad Back), 48-unit buttons in the middle of the safe area.
##
## Part C: Wick fights beside Fern on his own (fighter_ai.gd "ally"); his
## label shows FOLLOW / ENGAGE / SWIPE / BACK OFF / HIT / SIT OUT. When one
## of his hits cuts the fox's wind-up short, a word pops over the fox
## (`combat.interrupt`).
##
## Part D: the special gauge (combat.gd `gauge`, shared by the team) is the
## third bar top left, in segments (gold when a segment is full). U / pad Y
## / the touch button above Dodge casts special 1 (Raking claws), I / pad B
## / the button above the paw special 2 (Pounce); each pops its name over
## Fern. Without a full segment nothing happens but the gauge bar flashes
## and `combat.no_gauge` pops over her. A cut-in (combat.json "cutin_s" >
## 0) shows the special's name in the middle while the fight is frozen; a
## real cut-in animation can replace `cutin_label` later.

signal back_requested

const World := preload("res://scripts/core/world.gd")
const Combat := preload("res://scripts/core/combat.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameStrings := preload("res://scripts/core/game_strings.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const ScreenMetrics := preload("res://scripts/view/screen_metrics.gd")
const GameInput := preload("res://scripts/view/game_input.gd")
const WorldView := preload("res://scripts/view/world_view.gd")
const TouchControls := preload("res://scripts/view/touch_controls.gd")
const FighterView := preload("res://scripts/view/fighter_view.gd")
const GameScreen := preload("res://scripts/view/game.gd")
const Sound := preload("res://scripts/view/sound.gd")
const ARENA_PATH := "res://data/combat_arena.json"
## Seconds a damage number floats.
const NUMBER_S := 0.7
## UI units it rises in that time.
const NUMBER_RISE := 18.0
## Seconds from the end of a fight to the end panel.
const END_PANEL_S := 1.4
## Seconds the gauge bar flashes after a special it couldn't pay for.
const DENIED_FLASH_S := 0.45

var tuning: Dictionary = {}
var palette: Dictionary = {}
var arena
var combat
var metrics
var view_scale := 1
var view_size := Vector2i(480, 270)
var view_rect := Rect2()
var camera_rect := Rect2()
var paused := false
## Scene select is up over the sandbox (app.gd): the fight waits.
var held := false
var labels_on := true
var last_input := ""

var viewport: SubViewport
var camera: Camera2D
var world_view: Node2D
var view: Sprite2D
var touch: Control
var sound: Node
var hud: Control
## id -> FighterView
var fighter_views: Dictionary = {}
## id -> Label over the fighter.
var labels: Dictionary = {}
## Damage numbers: {"label", "t", "at" (world px)}.
var numbers: Array[Dictionary] = []
var buttons: Dictionary = {}
var help: Label
## The end panel (Part B) and what's in it.
var end_panel: Control
var end_title: Label
var end_buttons: Dictionary = {}
## Fern's "I have to back off" line over her head after a loss.
var say_label: Label
## Seconds since the fight ended (-1 while it's on).
var end_t := -1.0
## The gauge bar flashes after a denied special (seconds left).
var denied_t := 0.0
## The cut-in hook's placeholder: the special's name, mid-screen.
var cutin_label: Label
var _font: Font
var _cam_center := Vector2.INF


func _ready() -> void:
	name = "CombatSandbox"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameInput.ensure_actions()
	tuning = JsonData.load_dict("res://data/tuning.json")
	palette = JsonData.load_dict("res://data/palette.json")
	var base_font := AssetCatalog.font("font.dialogue")
	if base_font != null:
		var fv := FontVariation.new()
		fv.base_font = base_font
		fv.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("liga"): 0}
		_font = fv
	arena = World.new(JsonData.load_dict(ARENA_PATH), tuning)
	combat = Combat.new({}, arena)

	viewport = SubViewport.new()
	viewport.name = "ArenaViewport"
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
	world_view = WorldView.new()
	world_view.name = "Arena"
	world_view.show_player = false
	viewport.add_child(world_view)
	world_view.setup(arena, tuning)
	for f in combat.roster:
		var fv: Node2D = FighterView.new()
		world_view.add_sorted(fv)
		fv.setup(f, palette)
		fv.show_meter = f.control == "player"
		fighter_views[f.id] = fv

	view = Sprite2D.new()
	view.name = "View"
	view.texture = viewport.get_texture()
	view.centered = false
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(view)

	hud = Control.new()
	hud.name = "CombatHud"
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.draw.connect(_draw_hud)
	add_child(hud)
	for f in combat.roster:
		var l := _label("Label_" + str(f.id), 14)
		labels[f.id] = l
	help = _label("Help", 13)
	help.text = GameStrings.text("combat.help")
	help.modulate = Color(1, 1, 1, 0.75)

	touch = TouchControls.new()
	touch.name = "TouchControls"
	touch.configure(tuning.get("touch", {}))
	touch.mode = "combat"
	touch.interact_pressed.connect(func() -> void:
		_set_last_input("touch")
		_swipe())
	touch.dodge_pressed.connect(func() -> void:
		_set_last_input("touch")
		_dodge(GameInput.read_move(touch)))
	touch.special_pressed.connect(func(slot: int) -> void:
		_set_last_input("touch")
		_special(slot))
	touch.visible = ScreenMetrics.is_touch()
	add_child(touch)

	for which in ["reset", "labels"]:
		_button(which, GameStrings.text("combat." + which))
	for f in combat.roster:
		if f.control != "player":
			_button("fighter_" + str(f.id), "")
	_button("back", GameStrings.text("combat.back"))
	say_label = _label("Say", 14)
	say_label.visible = false
	cutin_label = _label("Cutin", 24)
	cutin_label.visible = false
	_build_end_panel()
	buttons["reset"].pressed.connect(reset)
	buttons["labels"].pressed.connect(toggle_labels)
	buttons["back"].pressed.connect(func() -> void: back_requested.emit())
	for f in combat.roster:
		if buttons.has("fighter_" + str(f.id)):
			var fid: String = f.id
			buttons["fighter_" + fid].pressed.connect(func() -> void: toggle_fighter(fid))
	_refresh_buttons()

	sound = Sound.new()
	add_child(sound)
	sound.configure(tuning.get("audio", {}))
	sound.play_music("day")
	_sync_views(0.0)


## The end panel: a dark box with the outcome and Again / Back. Hidden
## until a fight has been over for END_PANEL_S.
func _build_end_panel() -> void:
	end_panel = Panel.new()
	end_panel.name = "EndPanel"
	var box := StyleBoxFlat.new()
	box.bg_color = Color(str(palette.get("ink", "#1c1824")), 0.88)
	box.border_color = Color(str(palette.get("ui", {}).get("paper_dark", "#bdb39c")))
	box.set_border_width_all(2)
	box.set_corner_radius_all(4)
	end_panel.add_theme_stylebox_override("panel", box)
	end_panel.visible = false
	add_child(end_panel)
	end_title = _label("Title", 18)
	remove_child(end_title)
	end_panel.add_child(end_title)
	for which in ["again", "back"]:
		var b := Button.new()
		b.name = "End_" + which
		b.text = GameStrings.text("combat." + which)
		b.focus_mode = Control.FOCUS_NONE
		if _font != null:
			b.add_theme_font_override("font", _font)
		b.add_theme_font_size_override("font_size", 16)
		end_panel.add_child(b)
		end_buttons[which] = b
	end_buttons["again"].pressed.connect(reset)
	end_buttons["back"].pressed.connect(func() -> void: back_requested.emit())


func _place_end_panel() -> void:
	if metrics == null:
		return
	var safe: Rect2 = metrics.safe_rect
	var tall := float(tuning.get("touch", {}).get("min_target", 48))
	var bw := maxf(tall * 2.2, 100.0)
	var gap := 16.0
	end_title.reset_size()
	var w := maxf(end_title.size.x + 32.0, bw * 2.0 + gap + 32.0)
	var h := 16.0 + end_title.size.y + 12.0 + tall + 16.0
	end_panel.size = Vector2(w, h)
	end_panel.position = metrics.snap(safe.get_center() - end_panel.size / 2.0)
	end_title.position = Vector2(roundf((w - end_title.size.x) / 2.0), 16.0)
	var y := 16.0 + end_title.size.y + 12.0
	var x := roundf((w - bw * 2.0 - gap) / 2.0)
	for which in ["again", "back"]:
		var b: Button = end_buttons[which]
		b.size = Vector2(bw, tall)
		b.position = Vector2(x, y)
		x += bw + gap


## Shows the end panel for the fight's outcome.
func show_end_panel() -> void:
	end_title.text = GameStrings.text("combat.win" if combat.outcome == "win" else "combat.lose", {"name": display_name("fern")})
	end_panel.visible = true
	touch.reset()
	touch.visible = false
	_place_end_panel()


func end_panel_open() -> bool:
	return end_panel != null and end_panel.visible


func _label(n: String, size: int) -> Label:
	var l := Label.new()
	l.name = n
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(str(palette.get("ui", {}).get("paper", "#f6eedb"))))
	l.add_theme_color_override("font_outline_color", Color(0.11, 0.09, 0.14, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	add_child(l)
	return l


func _button(id: String, text: String) -> Button:
	var b := Button.new()
	b.name = "Button_" + id
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = id == "labels" or id.begins_with("fighter_")
	if _font != null:
		b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 14)
	add_child(b)
	buttons[id] = b
	return b


## Labels and the fighters are toggles: pressed (lit) = on / in the fight.
func _refresh_buttons() -> void:
	buttons["labels"].set_pressed_no_signal(labels_on)
	for f in combat.roster:
		var key := "fighter_" + str(f.id)
		if buttons.has(key):
			buttons[key].text = display_name(f.id)
			buttons[key].set_pressed_no_signal(combat.is_enabled(f.id))


static func display_name(id: String) -> String:
	if id == "fern":
		return GameState.get_player_name()
	if GameState.state.cats.has(id):
		return GameState.get_cat_name(id)
	return id.capitalize()


## Everyone back to full health at their starting spots.
func reset() -> void:
	combat.reset()
	end_t = -1.0
	denied_t = 0.0
	end_panel.visible = false
	say_label.visible = false
	cutin_label.visible = false
	touch.visible = last_input == "touch" or (last_input == "" and ScreenMetrics.is_touch())
	for n in numbers:
		n["label"].queue_free()
	numbers.clear()
	touch.reset()
	_cam_center = Vector2.INF
	_sync_views(0.0)


func toggle_labels() -> void:
	labels_on = not labels_on
	_refresh_buttons()
	_place_labels()


## Switches a fighter in or out of the fight (the fight resets).
func toggle_fighter(id: String) -> void:
	combat.set_enabled(id, not combat.is_enabled(id))
	_refresh_buttons()
	reset()


func layout(m) -> void:
	metrics = m
	var v: Dictionary = tuning.get("view", {})
	var max_view := GameScreen._vec(v.get("max", [640, 400]))
	var screen_px := Vector2(m.px_size)
	view_scale = GameScreen.pick_zoom(v, screen_px, Settings.camera_zoom)
	view_size = Vector2i((screen_px / view_scale).ceil().min(max_view))
	viewport.size = view_size
	var size_px := Vector2(view_size) * view_scale
	var pos_px := ((screen_px - size_px) / 2.0).floor()
	view_rect = Rect2(m.px_to_ui(pos_px), m.px_to_ui(size_px))
	view.position = view_rect.position
	view.scale = Vector2(view_scale, view_scale) / m.px_per_unit
	touch.layout(m)
	_place_buttons()
	_place_end_panel()
	_cam_center = Vector2.INF
	_update_camera(0.0)
	_sync_views(0.0)


func set_paused(p: bool) -> void:
	paused = p
	if p:
		touch.reset()


## The buttons along the top: right of the health / meter bars, left of the
## corner buttons (fullscreen, volume), at least min_target tall.
func _place_buttons() -> void:
	var safe: Rect2 = metrics.safe_rect
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var tall := float(tuning.get("touch", {}).get("min_target", 48))
	var order: Array[String] = ["reset", "labels"]
	for f in combat.roster:
		if buttons.has("fighter_" + str(f.id)):
			order.append("fighter_" + str(f.id))
	order.append("back")
	var gap := 6.0
	var x0 := safe.position.x + inset + _bars_width() + 12.0
	var x1 := safe.end.x - inset - 2.0 * tall - 8.0
	var w := clampf((x1 - x0 - gap * (order.size() - 1)) / order.size(), tall, tall * 2.0)
	var y := safe.position.y + inset * 0.5
	var x := x0
	for id in order:
		var b: Button = buttons[id]
		b.size = Vector2(w, tall)
		b.position = metrics.snap(Vector2(x, y))
		x += b.size.x + gap
	help.visible = not ScreenMetrics.is_touch()
	help.reset_size()
	help.position = metrics.snap(Vector2(safe.get_center().x - help.size.x / 2.0, safe.end.y - help.size.y - 4.0))


func _bars_width() -> float:
	return 110.0


func _process(dt: float) -> void:
	if paused or held or metrics == null:
		return
	var move := GameInput.read_move(touch)
	if touch.stick_vector != Vector2.ZERO:
		_set_last_input("touch")
	var events: Array[Dictionary] = combat.step(dt, move)
	_handle(events)
	denied_t = maxf(0.0, denied_t - dt)
	if cutin_label.visible and not combat.is_frozen():
		cutin_label.visible = false
	if end_t >= 0.0:
		end_t += dt
		if end_t >= END_PANEL_S and not end_panel.visible:
			show_end_panel()
	_update_camera(dt)
	_sync_views(dt)
	_step_numbers(dt)


func _swipe() -> void:
	if not paused and not held:
		combat.swipe()


func _dodge(dir: Vector2) -> void:
	if not paused and not held:
		combat.dodge(dir)


## Casts Fern's special in `slot` (1 or 2), if the gauge can pay for it
## (combat.gd says why not with a "special_denied" event).
func _special(slot: int) -> void:
	if not paused and not held:
		combat.special(slot)


## A special's name (strings.json combat.special_<id>).
static func special_name(which: String) -> String:
	return GameStrings.text("combat.special_" + which)


func _handle(events: Array[Dictionary]) -> void:
	for ev in events:
		match ev["type"]:
			"swipe":
				sound.play("rustle", 0.0 if ev.get("full", false) else -6.0)
			"dodge":
				sound.play("pounce")
			"hit":
				sound.play("drop", 0.0 if ev.get("full", false) else -5.0)
				_pop_number(ev)
			"flee":
				sound.play("rustle")
			"interrupt":
				_pop_word(str(ev["id"]), GameStrings.text("combat.interrupt"))
			"special":
				sound.play("hiss" if ev["special"] == "rake" else "pounce")
				if combat.cutin_s() <= 0.0:
					# (With a cut-in its name shows mid-screen instead.)
					_pop_word(str(ev["id"]), special_name(str(ev["special"])) + "!", 15)
			"special_denied":
				denied_t = DENIED_FLASH_S
				sound.play("cancel")
				_pop_word(str(ev["id"]), GameStrings.text("combat.no_gauge"))
			"segment":
				sound.play("confirm")
			"cutin":
				cutin_label.text = special_name(str(ev["special"]))
				cutin_label.visible = true
				_place_cutin()
			"end":
				end_t = 0.0
				sound.play("confirm" if ev["outcome"] == "win" else "cancel")
				if ev["outcome"] == "lose":
					say_label.text = GameStrings.text("combat.retreat_line")
					say_label.visible = true


## A damage number over the target, rising and fading.
func _pop_number(ev: Dictionary) -> void:
	var l := _label("Damage", 18 if ev.get("full", false) else 14)
	l.text = str(ev["damage"])
	if ev.get("full", false):
		l.add_theme_color_override("font_color", _gold())
	l.reset_size()
	var f = combat.fighter(str(ev["id"]))
	# Above the head and its label.
	var head: Vector2 = f.pos - Vector2(0, 40) if f != null else ev["pos"]
	numbers.append({"label": l, "t": 0.0, "at": head + Vector2(randf_range(-4, 4), 0)})
	_place_number(numbers[-1])


## A word over a fighter's head (an interrupted wind-up), rising and
## fading like a damage number, a little higher so both can show.
func _pop_word(id: String, text: String, size: int = 13) -> void:
	var f = combat.fighter(id)
	if f == null:
		return
	var l := _label("Word", size)
	l.text = text
	l.reset_size()
	numbers.append({"label": l, "t": 0.0, "at": f.pos - Vector2(0, 50)})
	_place_number(numbers[-1])


func _step_numbers(dt: float) -> void:
	for n in numbers.duplicate():
		n["t"] += dt
		if n["t"] >= NUMBER_S:
			n["label"].queue_free()
			numbers.erase(n)
		else:
			_place_number(n)


func _place_number(n: Dictionary) -> void:
	var l: Label = n["label"]
	var k := float(n["t"]) / NUMBER_S
	l.position = metrics.snap(world_to_ui(n["at"]) - Vector2(l.size.x / 2.0, l.size.y + NUMBER_RISE * k)) if metrics != null else Vector2.ZERO
	l.modulate.a = 1.0 - k * k


## The camera eases after Fern (or the middle of the fight without her),
## on whole world pixels, inside the arena and its forest.
func _update_camera(dt: float) -> void:
	var vs := Vector2(view_size)
	var p = combat.player()
	var target: Vector2 = p.pos if p != null else arena.size / 2.0
	target = target.clamp(arena.bounds.position, arena.bounds.end)
	var rate := float(tuning.get("view", {}).get("camera_follow", 8))
	if _cam_center == Vector2.INF or dt <= 0.0:
		_cam_center = target
	else:
		_cam_center = _cam_center.lerp(target, 1.0 - exp(-rate * dt))
	camera_rect = arena.camera_rect(vs, _cam_center)
	camera.position = camera_rect.position


func world_to_ui(p: Vector2) -> Vector2:
	return view_rect.position + (p - camera_rect.position) * view_rect.size / Vector2(view_size)


func _sync_views(dt: float) -> void:
	var p = combat.player()
	if p != null:
		# The arena's bushes rustle and canopies fade for Fern.
		arena.player_pos = p.pos
		arena.player_vel = p.vel
		arena.facing = p.facing
	world_view.camera_rect = camera_rect
	world_view.sync(dt)
	for id: String in fighter_views:
		var fv: Node2D = fighter_views[id]
		fv.visible = combat.is_enabled(id)
		if fv.visible:
			fv.sync(dt)
	if p != null:
		touch.ready_swipe = p.meter_full()
		touch.ready_dodge = p.dodge_cd <= 0.0 and not p.is_down()
		touch.ready_special = combat.can_afford(p) and not combat.is_over()
		var names: Array[String] = []
		for slot in [1, 2]:
			var which: String = p.special_for(slot)
			names.append(GameStrings.text("combat.special_short_" + which) if which != "" else "")
		touch.special_labels = names
	_place_labels()
	hud.queue_redraw()


## Labels over heads; one that would overlap a label already placed moves
## up above it (two fighters side by side stay readable).
func _place_labels() -> void:
	var placed: Array[Rect2] = []
	for id: String in labels:
		var l: Label = labels[id]
		var f = combat.fighter(id)
		l.visible = labels_on and combat.is_enabled(id) and metrics != null and not f.gone
		if not l.visible:
			continue
		var key := "combat.label_ai" if f.control == "ai" else "combat.label"
		l.text = GameStrings.text(key, {"name": display_name(id), "hp": f.health, "max": f.max_health(), "state": f.ai_state})
		l.reset_size()
		var head: Vector2 = f.pos - Vector2(0, 30 + roundf(f.lift_px()))
		var at := world_to_ui(head) - Vector2(l.size.x / 2.0, l.size.y)
		var r := Rect2(at, l.size)
		for i in placed.size():
			for o in placed:
				if o.intersects(r):
					r.position.y = o.position.y - r.size.y
		placed.append(r)
		l.position = metrics.snap(r.position)
	_place_say(placed)


## Fern's line after a loss, over her head (above her label if it shows).
func _place_say(placed: Array[Rect2]) -> void:
	var p = combat.player()
	if not say_label.visible or p == null or metrics == null:
		return
	say_label.reset_size()
	var at := world_to_ui(p.pos - Vector2(0, 30)) - Vector2(say_label.size.x / 2.0, say_label.size.y)
	var r := Rect2(at, say_label.size)
	for o in placed:
		if o.intersects(r):
			r.position.y = o.position.y - r.size.y
	say_label.position = metrics.snap(r.position)


## The cut-in's name, centred a quarter of the way down the safe area
## (over the fight, clear of Fern, who the camera keeps in the middle).
func _place_cutin() -> void:
	if metrics == null:
		return
	cutin_label.reset_size()
	var safe: Rect2 = metrics.safe_rect
	var at := Vector2(safe.get_center().x, safe.position.y + safe.size.y * 0.27)
	cutin_label.position = metrics.snap(at - cutin_label.size / 2.0)


## Top left: Fern's health, her attack meter and the team's special gauge
## (one block per segment).
func _draw_hud() -> void:
	if metrics == null:
		return
	var p = combat.player()
	if p == null:
		return
	var ui: Dictionary = palette.get("ui", {})
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var at: Vector2 = metrics.safe_rect.position + Vector2(inset, inset * 0.5 + 6.0)
	var w := _bars_width()
	var font: Font = _font if _font != null else get_theme_default_font()
	var rows := [
		[GameStrings.text("combat.health"), float(p.health) / float(p.max_health()), Color(str(ui.get("hunger", "#d8465a")))],
		[GameStrings.text("combat.meter"), p.meter, _gold() if p.meter_full() else Color(str(ui.get("paper_dark", "#bdb39c")))],
	]
	for r in rows:
		hud.draw_string_outline(font, at + Vector2(0, 11), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.11, 0.09, 0.14, 0.9))
		hud.draw_string(font, at + Vector2(0, 11), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(str(ui.get("paper", "#f6eedb"))))
		var bar := Rect2(at + Vector2(0, 14), Vector2(w, 7))
		hud.draw_rect(bar.grow(1.5), Color(str(palette.get("ink", "#1c1824"))))
		hud.draw_rect(bar, Color(str(ui.get("bar_back", "#3a3446"))))
		hud.draw_rect(Rect2(bar.position, Vector2(roundf(w * clampf(r[1], 0.0, 1.0)), bar.size.y)), r[2])
		at.y += 26.0
	_draw_gauge(at, w, font, ui)


func _draw_gauge(at: Vector2, w: float, font: Font, ui: Dictionary) -> void:
	var name_col := Color(str(ui.get("paper", "#f6eedb")))
	if denied_t > 0.0 and int(denied_t / 0.075) % 2 == 0:
		name_col = Color(str(ui.get("hunger", "#d8465a")))
	var title := GameStrings.text("combat.gauge")
	hud.draw_string_outline(font, at + Vector2(0, 11), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.11, 0.09, 0.14, 0.9))
	hud.draw_string(font, at + Vector2(0, 11), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, name_col)
	var n: int = combat.segments
	var gap := 3.0
	var seg_w := floorf((w - gap * (n - 1)) / n)
	for i in n:
		var bar := Rect2(at + Vector2(i * (seg_w + gap), 14), Vector2(seg_w, 7))
		var fill := clampf(combat.gauge - float(i), 0.0, 1.0)
		hud.draw_rect(bar.grow(1.5), Color(str(palette.get("ink", "#1c1824"))))
		hud.draw_rect(bar, Color(str(ui.get("bar_back", "#3a3446"))))
		var col := _gold() if fill >= 1.0 else Color(str(ui.get("thirst", "#5aa0d8")))
		hud.draw_rect(Rect2(bar.position, Vector2(roundf(seg_w * fill), bar.size.y)), col)


## A full meter / a full-meter hit: the palette's butterfly gold.
func _gold() -> Color:
	return Color(str(palette.get("butterfly", ["#f6d25a"])[0]))


func _set_last_input(kind: String) -> void:
	if kind == last_input:
		return
	last_input = kind
	touch.visible = kind == "touch" or (kind == "" and ScreenMetrics.is_touch())
	if not touch.visible:
		touch.reset()


func _unhandled_input(event: InputEvent) -> void:
	if paused or held:
		return
	if end_panel_open() and not event.is_echo():
		if event.is_action_pressed("ui_accept") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A):
			reset()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B, JOY_BUTTON_BACK]:
			get_viewport().set_input_as_handled()
			back_requested.emit()
			return
	if event is InputEventKey or event is InputEventJoypadButton:
		if event.is_pressed() and not event.is_echo():
			_set_last_input("keys")
	if event.is_echo():
		return
	if event.is_action_pressed("swipe"):
		_swipe()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dodge"):
		_dodge(GameInput.read_move(touch))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("special_1"):
		_special(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("special_2"):
		_special(2)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		match event.physical_keycode:
			KEY_R:
				reset()
			KEY_L:
				toggle_labels()
			KEY_ESCAPE:
				back_requested.emit()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK:
		back_requested.emit()


## Numbers for scripted checks (window.catRpgStats.combat on the web).
func stats() -> Dictionary:
	var out := {}
	for f in combat.fighters():
		out[f.id] = {"hp": f.health, "state": f.state, "ai": f.ai_state, "meter": snappedf(f.meter, 0.01), "pos": [f.pos.x, f.pos.y], "gone": f.gone}
	out["outcome"] = combat.outcome
	out["gauge"] = snappedf(combat.gauge, 0.01)
	out["end_panel"] = end_panel_open()
	return out
