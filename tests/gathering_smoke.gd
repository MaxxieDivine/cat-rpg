extends "res://tests/test_base.gd"
## The Gathering trip, 2.17, in the real game:
## - keyboard (desktop): "Camp rebuilt": Larch's call plays by itself
##   ("Tonight the moon is full..." / "..., you're coming with us."), the
##   fade, night where Fern stood, the goal "Meet the others at the camp
##   entrance.", the arrow by the entrance, the whole tribe walking there;
##   walking into them: speech bubbles over Larch, then Rook, then Wick
##   while she keeps walking; out through the entrance: the five follow her
##   into the Hunting Grounds ("Head to the Gathering."), the first bubbles
##   over Sorrel while she walks; the stop talk locks control, plays every
##   line and hands control back; on into Hunting Grounds 2 with the tribe
##   ("To be continued...");
## - touch on a phone: "Gathering: leaving camp": the joystick walks her
##   into the tribe, the bubble stays inside the safe area; the stop talk
##   advances by taps;
## - gamepad: "Gathering: Hunting Grounds": South advances the stop talk.
## With a display (--shots=<dir>) it saves screenshots (gathering_*).

const ScreenMetrics := preload("res://scripts/view/screen_metrics.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const MAIN_SCENE := "res://scenes/app.tscn"

const TARGET_PHONE := ["target_phone", Vector2i(923, 411), 2.625, [0.0, 0.0, 0.0, 30.0], true]
const DESKTOP := ["desktop", Vector2i(1280, 720), 1.0, [0.0, 0.0, 0.0, 0.0], false]
const TRIBE := ["larch", "rook", "wick", "bram", "sorrel"]

var tuning: Dictionary
var strings: Dictionary


func before_each() -> void:
	tuning = JsonData.load_dict("res://data/tuning.json")
	strings = JsonData.load_dict("res://data/strings.json")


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
	Patrols.reset()
	Player.state.carried_item = ""
	for a in ["move_left", "move_right", "move_up", "move_down", "run", "interact", "crouch"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _text(key: String) -> String:
	return GameState.format_text(str(strings[key]))


func test_call_set_out_and_walk_by_keyboard() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("camp_rebuilt")
	_freeze_needs(70, 70)
	await _until(func() -> bool: return g.in_cutscene(), 3000)
	check(g.in_cutscene(), "Larch's call starts by itself")
	var lines := await _play_lines(g, func() -> void: _key(KEY_E), "gathering_call_desktop", "moon is full")
	var all := " | ".join(lines)
	check(all.contains("Tonight the moon is full. The tribes meet at the Gathering, and they need to hear about these rogues."), "Max's first line (%s)" % all)
	check(all.contains("%s, you're coming with us." % GameState.get_cat_name("fern")), "Fern is coming")
	check_eq(GameState.get_flag("gathering"), "called", "gathering = called")
	await _until(func() -> bool: return g.travel.busy(), 2000)
	check(g.travel.busy(), "a fade to night")
	await _until(func() -> bool: return g.fade_message.visible, 3000)
	check_eq(g.fade_message.text, _text("story.gathering_dusk"), "the line on black")
	await _until(func() -> bool: return not g.travel.busy(), 8000)
	await _frames(3)
	check(g.world.is_night, "night")
	check_eq(g.world.id, "camp", "still in camp")
	check(g.world.player_pos.distance_to(Vector2(452, 210)) < 60.0, "where she stood (%s)" % g.world.player_pos)
	check(g.goal_label.visible and g.goal_label.text == _text("story.goal_meet"), "Meet the others at the camp entrance. (%s)" % g.goal_label.text)
	check(g.world_view.way_arrow.visible, "the arrow is up")
	check(g.world.way_mark.x > 660.0, "by the entrance (%s)" % g.world.way_mark)
	for id in TRIBE:
		check(not g.world.npc_by_id(id).is_empty(), "%s is in camp" % id)
	await _until(func() -> bool: return TRIBE.all(func(id): return not g.world.npc_by_id(id).get("moving", false) and g.world.npc_by_id(id)["pos"].x > 560.0), 12000)
	for i in TRIBE.size():
		var npc: Dictionary = g.world.npc_by_id(TRIBE[i])
		check(npc["pos"].distance_to(g.meet_point(g.world, i)) < 3.0, "%s waits at the entrance (%s)" % [TRIBE[i], npc["pos"]])
	if not is_headless():
		await _settle()
		_save(await _screen(), "gathering_waiting_desktop")
	# Walking into them: bubbles, and she keeps walking.
	g.world.player_pos = Vector2(540, 222)
	g.world.reset_trail()
	Input.action_press("move_right")
	await _until(func() -> bool: return g.bubbles.visible, 3000)
	check(g.bubbles.visible, "a speech bubble")
	check_eq(g.bubbles.speaker, "larch", "over Larch first")
	check_eq(g.bubbles.text(), "Is everyone here? Good.", "his line")
	_check_over(g, "larch")
	check(not g.dialogue.is_open and not g.in_cutscene(), "no dialogue box")
	var x0: float = g.world.player_pos.x
	await _frames(6)
	check(g.world.player_pos.x > x0 + 2.0, "walking never stops for it")
	Input.action_release("move_right")
	if not is_headless():
		await _frames(4)
		_save(await _screen(), "gathering_bubble_desktop")
	await _until(func() -> bool: return g.bubbles.speaker == "rook", 6000)
	check_eq(g.bubbles.speaker, "rook", "then Rook")
	await _until(func() -> bool: return g.bubbles.speaker == "wick", 6000)
	check(g.bubbles.text().contains(GameState.get_cat_name("fern")), "Wick names her (%s)" % g.bubbles.text())
	# Out through the entrance.
	g.world.player_pos = Vector2(690, 216)
	g.world.reset_trail()
	Input.action_press("move_right")
	await _until(func() -> bool: return g.travel.busy(), 3000)
	Input.action_release("move_right")
	check(not g.bubbles.visible, "no bubble over the fade")
	await _until(func() -> bool: return not g.travel.busy() and g.world.id == "hunting_grounds", 5000)
	await _frames(3)
	check_eq(GameState.get_flag("gathering"), "out", "on the way")
	check_eq(g.world.followers(), TRIBE, "the whole tribe follows her")
	check(g.world.is_night, "night out here too")
	check_eq(g.goal_label.text, _text("story.goal_trip"), "Head to the Gathering.")
	check(g.world_view.way_arrow.visible and g.world.way_mark.x > 880.0, "the arrow by the far exit")
	# Wick's line from camp carries on out here (the tribe walks on with
	# her), then the first bubbles in the Hunting Grounds.
	await _until(func() -> bool: return g.bubbles.visible, 3000)
	check_eq(g.bubbles.speaker, "wick", "Wick's camp line goes on after the fade")
	Input.action_press("move_right")
	await _until(func() -> bool: return g.bubbles.visible and g.bubbles.speaker == "sorrel", 12000)
	check_eq(g.bubbles.speaker, "sorrel", "then Sorrel first of the Hunting Grounds' lines")
	Input.action_release("move_right")
	await _frames(2)
	_check_over(g, "sorrel")
	if not is_headless():
		await _frames(10)
		_save(await _screen(), "gathering_hunting_bubble_desktop")
	# The stop talk.
	g.world.player_pos = Vector2(420, 220)
	g.world.reset_trail()
	Input.action_press("move_right")
	await _until(func() -> bool: return g.in_cutscene(), 5000)
	Input.action_release("move_right")
	check(g.in_cutscene(), "the stop talk")
	check(not g.bubbles.visible, "no bubble over the box")
	lines = await _play_lines(g, func() -> void: _key(KEY_E), "gathering_stop_talk_desktop", "Four tribes")
	all = " | ".join(lines)
	check(all.contains("truce") and all.contains("Stealthy Paws") and all.contains("rogues"), "the talk (%s)" % all)
	await _frames(3)
	check(not g.in_cutscene(), "control comes back")
	x0 = g.world.player_pos.x
	Input.action_press("move_right")
	await _frames(10)
	Input.action_release("move_right")
	check(g.world.player_pos.x > x0 + 2.0, "and she walks on")
	# On to Hunting Grounds 2.
	g.world.player_pos = Vector2(925, 210)
	g.world.reset_trail()
	Input.action_press("move_right")
	await _until(func() -> bool: return g.travel.busy(), 3000)
	Input.action_release("move_right")
	await _until(func() -> bool: return not g.travel.busy() and g.world.id == "hunting_grounds_2", 5000)
	await _frames(3)
	check_eq(g.world.followers(), TRIBE, "the tribe comes too")
	check_eq(g.message.text, _text("story.trip_continues"), "to be continued")
	if not is_headless():
		await _settle()
		_save(await _screen(), "gathering_hunting_2_desktop")
	# Back: the talks played once.
	g.load_area("hunting_grounds", "from_hunting_grounds_2")
	g.world.player_pos = Vector2(400, 220)
	g.world.reset_trail()
	await _frames(2)
	g.world.player_pos = Vector2(455, 220)
	await _frames(4)
	check(not g.in_cutscene(), "the stop talk plays once")
	_close(app)


func test_setting_out_by_touch_on_a_phone() -> void:
	var app: Control = await _start(TARGET_PHONE)
	var g: Control = app.game
	g.jump_to("gathering_leaving")
	_freeze_needs(70, 70)
	await _frames(3)
	check(g.world.is_night, "night")
	for i in TRIBE.size():
		check(g.world.npc_by_id(TRIBE[i])["pos"].distance_to(g.meet_point(g.world, i)) < 1.0, "%s already waiting" % TRIBE[i])
	var tc: Control = g.touch
	var start: Vector2 = tc.stick_rest
	_touch(app, 0, start, true)
	_drag(app, 0, start + Vector2(tc.stick_radius * 0.7, 0))
	await _until(func() -> bool: return g.bubbles.visible, 4000)
	check(g.bubbles.visible, "the joystick walks her into the tribe: a bubble")
	var x0: float = g.world.player_pos.x
	await _frames(6)
	check(g.world.player_pos.x > x0, "still walking")
	_touch(app, 0, start, false)
	await _frames(2)
	var box: Rect2 = g.bubbles.box_rect()
	check(app.metrics.safe_rect.encloses(box), "inside the safe area (%s in %s)" % [box, app.metrics.safe_rect])
	check(not box.intersects(Rect2(tc.button_center - Vector2(40, 40), Vector2(80, 80))), "clear of the paw button")
	if not is_headless():
		await _frames(6)
		_save(await _screen(), "gathering_bubble_phone")
	# The stop talk by taps.
	g.jump_to("gathering_hunting_grounds")
	await _frames(3)
	check_eq(g.world.followers(), TRIBE, "the tribe follows")
	if not is_headless():
		await _settle()
		_save(await _screen(), "gathering_hunting_phone")
	g.world.player_pos = Vector2(445, 220)
	await _until(func() -> bool: return g.in_cutscene(), 3000)
	check(g.in_cutscene(), "the stop talk")
	var lines := await _play_lines(g, func() -> void:
		var c: Vector2 = app.metrics.safe_rect.get_center()
		_touch(app, 1, c, true)
		_touch(app, 1, c, false), "gathering_stop_talk_phone", "Four tribes")
	check(lines.size() >= 6, "every line by taps (%d)" % lines.size())
	check(not g.in_cutscene(), "control back")
	_close(app)


func test_stop_talk_by_gamepad() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("gathering_hunting_grounds")
	_freeze_needs(70, 70)
	await _frames(3)
	g.world.player_pos = Vector2(445, 220)
	await _until(func() -> bool: return g.in_cutscene(), 3000)
	var lines := await _play_lines(g, func() -> void: _pad(JOY_BUTTON_A), "", "")
	check(lines.size() >= 6, "South advances every line (%d)" % lines.size())
	check(not g.in_cutscene(), "control back")
	_close(app)


# --- helpers


## The bubble's tail sits over cat `id`.
func _check_over(g: Control, id: String) -> void:
	var npc: Dictionary = g.world.npc_by_id(id)
	var feet: Vector2 = g.world_to_ui(npc["pos"])
	var box: Rect2 = g.bubbles.box_rect()
	check(absf(box.get_center().x - feet.x) < box.size.x / 2.0 + 4.0, "%s: the bubble is over her or him (%s vs %s)" % [id, box, feet])
	check(box.end.y < feet.y, "%s: above the head" % id)


## Plays the cutscene running now with `press`, returning its lines; saves
## screenshot `shot` (if given) at the first line containing `at`.
func _play_lines(g: Control, press: Callable, shot: String, at: String) -> Array[String]:
	var lines: Array[String] = []
	var until := Time.get_ticks_msec() + 60000
	var shot_done := shot == ""
	while g.in_cutscene() and Time.get_ticks_msec() < until:
		if g.dialogue.is_open:
			var t := GameState.format_text(str(g.dialogue.line.get("text", "")))
			if lines.is_empty() or lines[lines.size() - 1] != t:
				lines.append(t)
				if not shot_done and t.contains(at):
					shot_done = true
					if not is_headless():
						await _frames(40)
						_save(await _screen(), shot)
			press.call()
		await _frames(3)
	return lines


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


func _until(cond: Callable, ms: int = 3000) -> void:
	var until := Time.get_ticks_msec() + ms
	while not cond.call() and Time.get_ticks_msec() < until:
		await tree.process_frame


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _settle() -> void:
	await _frames(30)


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


func _drag(app: Control, index: int, ui_pos: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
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
