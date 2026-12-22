extends "res://tests/test_base.gd"
## The rogue raid, Part D, in the real game:
## - keyboard (desktop): "Morning after the raid": the rebuilding meeting
##   plays by itself (the tribe gathers, Rook picks the team: circled
##   icons); goal "Rebuild the camp.", the checklist; a branch in the
##   hunting grounds (label, E, carried in her mouth, mouth full); the
##   apprentices' den's repair spot ("Needs 2 branches, 1 bark"), placing it,
##   the checklist counts; bark: letting go early cancels, holding peels
##   (the ring); the last piece: a fade, the den whole, Fern where she was;
##   the save hook;
## - touch on a phone: "Rebuilding": the checklist folds and unfolds by
##   tapping its header, a branch by the paw button, bark by holding it,
##   no Eat button for a branch;
## - gamepad: South delivers at the warriors' den.
## With a display (--shots=<dir>) it saves screenshots (rebuild_*).

const ScreenMetrics := preload("res://scripts/view/screen_metrics.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const MAIN_SCENE := "res://scenes/app.tscn"

const TARGET_PHONE := ["target_phone", Vector2i(923, 411), 2.625, [0.0, 0.0, 0.0, 30.0], true]
const DESKTOP := ["desktop", Vector2i(1280, 720), 1.0, [0.0, 0.0, 0.0, 0.0], false]

var tuning: Dictionary
var strings: Dictionary
var rb: Dictionary


func before_each() -> void:
	tuning = JsonData.load_dict("res://data/tuning.json")
	strings = JsonData.load_dict("res://data/strings.json")
	rb = JsonData.load_dict("res://data/story.json")["rebuild"]


func after_each() -> void:
	ScreenMetrics.override_dpr = 0.0
	ScreenMetrics.override_insets_css = []
	ScreenMetrics.override_touch = -1
	ScreenMetrics.override_fullscreen = -1
	ScreenMetrics.fullscreen_requests = 0
	Needs.hunger_every_s = float(tuning["needs"]["hunger_every_s"])
	Needs.thirst_every_s = float(tuning["needs"]["thirst_every_s"])
	Settings.reset()
	Story.reset()
	Player.state.carried_item = ""
	for a in ["move_left", "move_right", "move_up", "move_down", "run", "interact", "crouch"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _text(key: String) -> String:
	return GameState.format_text(str(strings[key]))


func test_meeting_gather_and_repair_by_keyboard() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("morning_after")
	_freeze_needs(70, 70)
	await _frames(3)
	check(g.in_cutscene(), "the rebuilding meeting starts by itself")
	check(not g.world.is_night, "in daylight")
	var assigned_seen := false
	var lines: Array[String] = []
	var until := Time.get_ticks_msec() + 60000
	while g.in_cutscene() and Time.get_ticks_msec() < until:
		if g.dialogue.is_open:
			var t := GameState.format_text(str(g.dialogue.line.get("text", "")))
			if lines.is_empty() or lines[lines.size() - 1] != t:
				lines.append(t)
				if t.contains("gathering team"):
					assigned_seen = g.world_view.assigned.has("fern") and g.world_view.patrol_marks["fern"].visible \
						and g.world_view.patrol_marks["fern"].get_meta("key", "") == "ui.patrol_picked"
					if not is_headless():
						await _frames(10)
						_save(await _screen(), "rebuild_meeting_desktop")
			_key(KEY_E)
		await _frames(2)
	var all := " | ".join(lines)
	check(all.contains("They didn't take our courage.") and all.contains("the fresh-catch pile is empty"), "Larch's lines (%s)" % all)
	check(assigned_seen, "Rook picks Fern: the circled icon over her")
	check_eq(GameState.get_flag("raid"), "rebuild", "rebuilding")
	await _frames(2)
	check_eq(g.goal_label.text, _text(str(rb["goal"])), "goal")
	check(g.checklist.visible, "the checklist")
	check(g.checklist.rows[0].text.begins_with("Branches 0 / 6"), "Branches 0 / 6 (%s)" % g.checklist.rows[0].text)
	check(g.checklist.rows[3].text.begins_with("Ground smoothed 0 / 3"), "Ground smoothed 0 / 3")
	check(g.checklist.rows[4].text.begins_with("Fresh-catch 0 / 5"), "Fresh-catch 0 / 5")
	# A branch from the hunting grounds.
	g.load_area("hunting_grounds", "from_camp")
	await _frames(2)
	check(g.world_view.pickup_nodes.has("branch_1") and g.world_view.pickup_nodes["branch_1"]["item"].visible, "branches lie there, ringed")
	await _go_pickup(g, "branch_1")
	check_eq(g.prompt_label.text, _text("rebuild.branch_label"), "the Branch label")
	if not is_headless():
		_save(await _screen(), "rebuild_branch_desktop")
	_key(KEY_E)
	await _frames(2)
	check_eq(g.world.carrying(), "branch", "carrying a branch")
	check(g.world_view.mouth.visible and g.world_view.mouth.get_meta("art", "") == "item.branch_carried", "in her mouth")
	await _until(func() -> bool: return not g.world.is_busy(), 2000)
	await _go_pickup(g, "branch_2")
	_key(KEY_E)
	await _frames(2)
	check_eq(g.message.text, _text("rebuild.mouth_full"), "mouth full")
	# Home to the apprentices' den.
	g.load_area("camp", "from_hunting")
	await _frames(2)
	await _go_spot(g, "repair_apprentices")
	check_eq(g.prompt_label.text, "Needs 2 branches, 1 bark", "what it needs")
	_key(KEY_E)
	await _frames(2)
	check_eq(g.world.carrying(), "", "placed")
	check_eq(g.message.text, _text("rebuild.placed"), "worked into the wall")
	check(g.checklist.rows[0].text.begins_with("Branches 1 / 6"), "Branches 1 / 6 (%s)" % g.checklist.rows[0].text)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check_eq(g.prompt_label.text, "Needs 1 branch, 1 bark", "less to go")
	Player.state.carried_item = "branch"
	_key(KEY_E)
	await _frames(2)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check_eq(g.prompt_label.text, "Needs 1 bark", "only bark now")
	# Bark: let go early, then hold.
	g.load_area("hunting_grounds", "from_camp")
	await _frames(2)
	await _go_pickup(g, "bark_1")
	check_eq(g.prompt_label.text, _text("rebuild.peel_label"), "Peel bark")
	_hold_e(true)
	await _until(func() -> bool: return g.world.action == "peel", 2000)
	await _frames(5)
	_hold_e(false)
	await _frames(3)
	check(g.world.action != "peel" and g.world.carrying() == "", "letting go stops the peel")
	check_eq(g.message.text, _text("rebuild.hold_bark"), "hold to peel")
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	_hold_e(true)
	await _until(func() -> bool: return g.world.action == "peel", 2000)
	await _frames(20)
	if not is_headless():
		_save(await _screen(), "rebuild_peel_desktop")
	await _until(func() -> bool: return g.world.carrying() == "bark", 4000)
	_hold_e(false)
	check_eq(g.world.carrying(), "bark", "held: a strip of bark")
	# The last piece.
	g.load_area("camp", "from_hunting")
	await _frames(2)
	await _go_spot(g, "repair_apprentices")
	var stood: Vector2 = g.world.player_pos
	_key(KEY_E)
	await _until(func() -> bool: return g.travel.phase == "message", 4000)
	check_eq(g.fade_message.text, _text("rebuild.den_whole"), "the den is whole again")
	_key(KEY_E)
	await _wait_travel(g)
	check_eq(g.world.id, "camp", "still in camp")
	check(g.world.player_pos.distance_to(stood) < 1.0, "where she stood")
	check(g.world.props.any(func(p): return p["art"] == "prop.den_fern"), "the den intact")
	var dm: Node = g.world_view.find_child("Damageable_den_apprentices", true, false)
	check(dm != null and not dm.damaged, "its Damageable shows it whole")
	check(g.world.spot_by_id("repair_apprentices").is_empty() or not g.world.is_open(g.world.spot_by_id("repair_apprentices")), "no repair spot now")
	if not is_headless():
		await _settle()
		_save(await _screen(), "rebuild_den_whole_desktop")
	var saved := JSON.stringify({"state": GameState.state.save_data(), "story": Story.save_data()})
	GameState.reset()
	Story.reset()
	var back: Dictionary = JSON.parse_string(saved)
	GameState.state.load_save_data(back["state"])
	Story.load_save_data(back["story"])
	check_eq(GameState.get_flag("fixed_apprentices"), true, "loaded: whole")
	check(Story.rebuild.is_taken("hunting_grounds", "branch_1"), "loaded: the branch stays taken")
	check_eq(Story.rebuild.jobs()[0]["n"], 2, "loaded: the checklist")
	_close(app)


func test_checklist_and_gathering_by_touch() -> void:
	var app: Control = await _start(TARGET_PHONE)
	var g: Control = app.game
	g.jump_to("rebuilding")
	_freeze_needs(70, 70)
	await _frames(3)
	check(g.checklist.visible and g.checklist.open, "the checklist, open")
	check(g.checklist.get_global_rect().position.x > app.metrics.safe_rect.get_center().x, "on the right (clear of the joystick)")
	if not is_headless():
		await _settle()
		_save(await _screen(), "rebuild_checklist_phone")
	var hdr: Rect2 = g.checklist.header.get_global_rect()
	await _tap_button(app, hdr.get_center())
	check(not g.checklist.open and not g.checklist.rows[0].visible, "a tap folds it")
	check_eq(g.touch.stick_vector, Vector2.ZERO, "the joystick didn't move")
	await _tap_button(app, g.checklist.header.get_global_rect().get_center())
	check(g.checklist.open and g.checklist.rows[0].visible, "another unfolds it")
	g.load_area("hunting_grounds_2", "from_hunting_grounds")
	await _frames(2)
	await _go_pickup(g, "branch_2")
	check(g.touch.highlight, "the paw button lit")
	await _paw_button(app)
	check_eq(g.world.carrying(), "branch", "paw: a branch")
	check(not g.touch.carrying, "no Eat button for a branch")
	Player.state.carried_item = ""
	await _until(func() -> bool: return not g.world.is_busy() and not g.message.visible, 4000)
	await _go_pickup(g, "bark_1")
	var tc: Control = g.touch
	_touch(app, 1, tc.button_center, true)
	await _until(func() -> bool: return g.world.carrying() == "bark", 4000)
	_touch(app, 1, tc.button_center, false)
	check_eq(g.world.carrying(), "bark", "holding the paw peels bark")
	if not is_headless():
		await _frames(4)
		_save(await _screen(), "rebuild_bark_phone")
	_close(app)


func test_deliver_by_gamepad() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("rebuilding")
	_freeze_needs(70, 70)
	await _frames(3)
	Player.state.carried_item = "bark"
	await _go_spot(g, "repair_warriors")
	check_eq(g.prompt_label.text, "Needs 2 branches, 2 bark", "the warriors' den needs more")
	_pad(JOY_BUTTON_A)
	await _frames(2)
	check_eq(g.world.carrying(), "", "South places it")
	check_eq(Story.rebuild.brought_of("warriors", "bark"), 1, "counted")
	_close(app)


# --- helpers


## E held down (a key-down event starts the peel; the action stays held)
## or let go.
func _hold_e(down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_E
	ev.keycode = KEY_E
	ev.pressed = down
	tree.root.push_input(ev)
	if down:
		Input.action_press("interact")
	else:
		Input.action_release("interact")


func _go_pickup(g: Control, id: String) -> void:
	var pk: Dictionary = g.world.pickup_by_id(id)
	g.world.player_pos = pk["pos"] + Vector2(12, 1)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check_eq(g.world.focus_id, g.world.PICKUP_PREFIX + id, "%s has the prompt" % id)


func _go_spot(g: Control, id: String) -> void:
	var sp: Dictionary = g.world.spot_by_id(id)
	g.world.player_pos = (sp["rect"] as Rect2).get_center() + Vector2(0, 7)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check_eq(g.world.focus_id, id, "%s has the prompt" % id)


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = pressed
		tree.root.push_input(ev)


func _freeze_needs(h: int, t: int) -> void:
	Needs.hunger_every_s = 0.0
	Needs.thirst_every_s = 0.0
	Needs.set_value("hunger", h)
	Needs.set_value("thirst", t)


func _place_near_exit(g: Control, to: String) -> void:
	var w = g.world
	for e: Dictionary in w.exits:
		if e["to"] == to:
			var r: Rect2 = e["rect"]
			var side := -1.0 if r.get_center().x > w.size.x / 2.0 else 1.0
			w.player_pos = Vector2(r.get_center().x + side * 30.0, r.end.y - 6.0)
			w.player_vel = Vector2.ZERO
			w.exits_armed = true


func _walk_until_area(app: Control, action: String, area: String) -> void:
	var g: Control = app.game
	Input.action_press(action)
	await _until(func() -> bool: return g.world.id == area, 5000)
	Input.action_release(action)
	check_eq(g.world.id, area, "walked into %s" % area)


func _wait_travel(g: Control) -> void:
	await _until(func() -> bool: return not g.travel.busy(), 6000)
	await tree.process_frame
	check(not g.travel.busy(), "the fade finishes")


func _tap_at(app: Control, ui: Vector2) -> void:
	_touch(app, 5, ui, true)
	await tree.process_frame
	_touch(app, 5, ui, false)
	await tree.process_frame


## A tap on an ordinary button: what touch-to-mouse emulation sends it.
func _tap_button(app: Control, ui: Vector2) -> void:
	var px: Vector2 = app.metrics.ui_to_px(ui)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = px
		ev.global_position = px
		ev.device = InputEvent.DEVICE_ID_EMULATION
		tree.root.push_input(ev)
		await tree.process_frame


func _paw_button(app: Control) -> void:
	var tc: Control = app.game.touch
	_touch(app, 1, tc.button_center, true)
	_touch(app, 1, tc.button_center, false)
	await _frames(2)


func _until(cond: Callable, ms: int = 3000) -> void:
	var until := Time.get_ticks_msec() + ms
	while not cond.call() and Time.get_ticks_msec() < until:
		await tree.process_frame


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _settle() -> void:
	await _frames(30)


## The app on its title screen (`debug`: the debug overlay on).
func _app(cfg_: Array, debug: bool) -> Control:
	ScreenMetrics.override_dpr = cfg_[2]
	ScreenMetrics.override_insets_css = cfg_[3]
	ScreenMetrics.override_touch = 1 if cfg_[4] else 0
	ScreenMetrics.override_fullscreen = 0
	ScreenMetrics.fullscreen_requests = 0
	Settings.debug_overlay = debug
	tree.root.size = Vector2i((Vector2(cfg_[1]) * float(cfg_[2])).round())
	await tree.process_frame
	var app: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	tree.root.add_child(app)
	await tree.process_frame
	await tree.process_frame
	return app


func _start(cfg_: Array) -> Control:
	var app: Control = await _app(cfg_, false)
	app.start_game()
	await tree.process_frame
	await tree.process_frame
	return app


func _close(app: Control) -> void:
	DialogueManager.stop()
	tree.root.remove_child(app)
	app.free()


func _touch(app: Control, index: int, ui_pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = pressed
	ev.position = app.metrics.ui_to_px(ui_pos)
	tree.root.push_input(ev)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		tree.root.push_input(ev)


func _screen() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return tree.root.get_texture().get_image()


func _save(img: Image, name: String) -> void:
	if shots_dir != "":
		var path := shots_dir.path_join("%s.png" % name)
		img.save_png(path)
		print("     shot: ", path)
