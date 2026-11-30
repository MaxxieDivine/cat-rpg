extends "res://tests/test_base.gd"
## The rogue raid and rebuilding camp, Part A, in the real game:
## - keyboard (desktop): home with Wick, Larch calls the meeting by
##   himself; the tribe walks under the rock and Fern stands in the crowd;
##   every line by E; then the goal "Eat something, then rest.", the tribe
##   walks to the pile in turn and the pile goes down; the nest says to eat
##   first; Fern eats from the pile (normal interact); "Rest in the
##   apprentices' den."; sleeping in the nest -> the sleep line on black ->
##   the raid night begins (Part B: raid_night_smoke.gd); the flags survive
##   the save hook;
## - touch on a phone: the meeting by taps, eating by the paw button;
## - gamepad: the meeting by South;
## - the "After the meeting" preset: in the clearing, ready to eat.
## With a display (--shots=<dir>) it saves screenshots (raid_*).

const ScreenMetrics := preload("res://scripts/view/screen_metrics.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const MAIN_SCENE := "res://scenes/app.tscn"

const TARGET_PHONE := ["target_phone", Vector2i(923, 411), 2.625, [0.0, 0.0, 0.0, 30.0], true]
const DESKTOP := ["desktop", Vector2i(1280, 720), 1.0, [0.0, 0.0, 0.0, 0.0], false]

var tuning: Dictionary
var strings: Dictionary
var raid: Dictionary


func before_each() -> void:
	tuning = JsonData.load_dict("res://data/tuning.json")
	strings = JsonData.load_dict("res://data/strings.json")
	raid = JsonData.load_dict("res://data/story.json")["raid"]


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
	for a in ["move_left", "move_right", "move_up", "move_down", "run", "interact", "crouch"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _text(key: String) -> String:
	return GameState.format_text(str(strings[key]))


# --- The meeting, the meal, bedtime


func test_meeting_meal_and_bedtime_by_keyboard() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("home_with_wick")
	_freeze_needs(50, 70)
	await _frames(3)
	check(g.in_cutscene(), "Larch calls the meeting as Fern walks in")
	check(not g.touch.visible and not g.goal_label.visible, "nothing else on screen")
	var r := await _watch_meeting(app, "key", "raid_meeting_desktop")
	check(r["lines"].contains("Gather beneath the rock") and r["lines"].contains("Eat. Sleep. We meet again at dawn."), "every line (%s)" % r["lines"])
	check(r["gathered"], "the tribe gathered below the rock, Fern in the crowd")
	check_eq(GameState.get_flag("rogue_meeting"), true, "rogue_meeting")
	await _frames(2)
	check(g.goal_label.visible and g.goal_label.text == _text("story.goal_eat"), "goal: eat (%s)" % g.goal_label.text)
	check(g.meal != null, "the tribe goes to eat")
	var start: int = g.world.pile["prey"]
	check(start >= 6, "the pile stocked for everyone (%d)" % start)
	_hurry_meal(g)
	await _until(func() -> bool: return Story.story.meal_done.size() >= 2, 8000)
	check(Story.story.meal_done.size() >= 2, "the first two ate (%s)" % [Story.story.meal_done])
	check(int(g.world.pile["prey"]) < start, "prey taken from the pile")
	if not is_headless():
		_save(await _screen(), "raid_meal_desktop")
	# Bed before eating: not yet.
	g.load_area("apprentices_den", "inside")
	await _frames(2)
	g.world.player_pos = g.world.spawns["nest"]["pos"]
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check_eq(g.world.focus_id, "my_nest", "the nest")
	check(g.prompt_label.visible and g.prompt_label.text == _text("story.sleep_label"), "Sleep")
	_key(KEY_E)
	await _frames(2)
	check(not g.travel.busy() and g.message.visible and g.message.text == _text("story.eat_first"), "eat first (%s)" % g.message.text)
	# Back to the pile: the meal carries on, Fern eats.
	g.load_area("camp", "from_apprentices_den")
	await _frames(2)
	check(g.meal != null, "the meal carries on after a reload")
	_hurry_meal(g)
	await _until(func() -> bool: return g.meal == null, 10000)
	check(g.meal == null, "everyone ate (%s)" % [Story.story.meal_done])
	var left: int = g.world.pile["prey"]
	check(left >= int(raid["meal"]["reserve"]), "prey left for Fern (%d)" % left)
	g.world.player_pos = g.world.pile["pos"] + Vector2(22, 3)
	await _frames(2)
	check_eq(g.world.focus_id, g.world.PILE_ID, "the pile has focus")
	_key(KEY_E)
	await _frames(2)
	check_eq(g.world.pile["prey"], left - 1, "Fern took one")
	check(Needs.needs.hunger > 50, "and ate it")
	check_eq(GameState.get_flag("meal_eaten"), true, "meal_eaten")
	await _frames(2)
	check_eq(g.goal_label.text, _text("story.goal_rest"), "goal: rest")
	# Bedtime.
	await _until(func() -> bool: return not g.world.is_busy(), 3000)
	g.load_area("apprentices_den", "inside")
	await _frames(2)
	g.world.player_pos = g.world.spawns["nest"]["pos"]
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	_key(KEY_E)
	await _frames(2)
	check(g.travel.busy(), "she curls up")
	await _until(func() -> bool: return g.travel.phase == "message", 5000)
	check_eq(g.fade_message.text, _text("story.raid_sleep"), "she drifts off")
	if not is_headless():
		_save(await _screen(), "raid_bedtime_desktop")
	_key(KEY_E)
	await _wait_travel(g)
	check_eq(g.world.id, "apprentices_den", "wakes in the den")
	check(g.world.player_pos.distance_to(g.world.spawns["nest"]["pos"]) < 1.0, "in her nest")
	check_eq(GameState.get_flag("raid_night"), true, "raid_night")
	check(g.world.is_night, "the raid night (Part B: raid_night_smoke.gd)")
	await _frames(3)
	check(g.in_cutscene(), "the raid wakes her")
	# The save hook.
	var saved := JSON.stringify({"state": GameState.state.save_data(), "story": Story.save_data()})
	GameState.reset()
	Story.reset()
	var back: Dictionary = JSON.parse_string(saved)
	GameState.state.load_save_data(back["state"])
	Story.load_save_data(back["story"])
	for k in ["rogue_meeting", "meal_eaten", "raid_night"]:
		check_eq(GameState.get_flag(k), true, "loaded %s" % k)
	check_eq(GameState.get_flag("rescue"), "rescued", "loaded: Wick rescued")
	check(not Story.meeting_due() and not Story.can_rest(), "loaded: the day is over")
	_close(app)


func test_meeting_by_touch_and_eating_by_the_paw_button() -> void:
	var app: Control = await _start(TARGET_PHONE)
	var g: Control = app.game
	g.jump_to("home_with_wick")
	_freeze_needs(40, 70)
	await _frames(3)
	check(g.in_cutscene(), "the meeting")
	var r := await _watch_meeting(app, "touch", "raid_meeting_phone")
	check(r["n"] >= 9 and r["lines"].contains("I should have listened sooner"), "every line by taps (%d: %s)" % [r["n"], r["lines"]])
	check(r["gathered"], "gathered")
	await _frames(2)
	check(g.touch.visible, "touch controls back")
	check_eq(g.goal_label.text, _text("story.goal_eat"), "goal: eat")
	g.world.player_pos = g.world.pile["pos"] + Vector2(22, 3)
	await _frames(3)
	check(g.touch.highlight, "the paw button is lit at the pile")
	var before: int = g.world.pile["prey"]
	await _paw_button(app)
	check_eq(g.world.pile["prey"], before - 1, "ate one")
	check_eq(GameState.get_flag("meal_eaten"), true, "meal_eaten")
	await _frames(2)
	check_eq(g.goal_label.text, _text("story.goal_rest"), "goal: rest")
	if not is_headless():
		await _settle()
		_save(await _screen(), "raid_ate_phone")
	_close(app)


func test_meeting_by_gamepad() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("home_with_wick")
	_freeze_needs(70, 70)
	await _frames(3)
	var r := await _watch_meeting(app, "pad", "")
	check(r["lines"].contains("twice as many") and r["lines"].contains("We meet again at dawn"), "every line by South (%s)" % r["lines"])
	check_eq(GameState.get_flag("rogue_meeting"), true, "rogue_meeting")
	await _frames(5)
	check(not g.in_cutscene(), "the meeting plays once")
	_close(app)


func test_after_meeting_preset() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("after_meeting")
	await _frames(3)
	check(not g.in_cutscene(), "no meeting again")
	check(g.world.zones["GatherArea"].grow(4.0).has_point(g.world.player_pos), "standing in the clearing")
	check(g.meal != null, "the tribe is off to eat")
	check_eq(g.goal_label.text, _text("story.goal_eat"), "ready to eat")
	if not is_headless():
		await _settle()
		_save(await _screen(), "raid_after_meeting_desktop")
	_close(app)


# --- helpers


## Plays the meeting by `how` ("key" / "pad" / "touch"), checking once the
## gathering is done (the line after it) that everyone stands in the
## GatherArea facing the rock; saves `shot` then.
func _watch_meeting(app: Control, how: String, shot: String) -> Dictionary:
	var g: Control = app.game
	var box: Control = g.dialogue
	var lines: Array[String] = []
	var gathered := false
	var until := Time.get_ticks_msec() + 60000
	while g.in_cutscene() and Time.get_ticks_msec() < until:
		if box.is_open:
			var t := GameState.format_text(str(box.line.get("text", "")))
			if lines.is_empty() or lines[lines.size() - 1] != t:
				lines.append(t)
				if t.contains("is home") and not gathered:
					gathered = _check_gathered(g)
					if shot != "" and not is_headless():
						await _frames(20)
						_save(await _screen(), shot)
			match how:
				"key":
					_key(KEY_E)
				"pad":
					_pad(JOY_BUTTON_A)
				"touch":
					await _tap_at(app, app.metrics.safe_rect.get_center() - Vector2(0, 40))
		await _frames(3)
	check(not g.in_cutscene(), "the meeting ends (%s)" % how)
	return {"lines": " | ".join(lines), "n": lines.size(), "gathered": gathered}


func _check_gathered(g: Control) -> bool:
	var w = g.world
	var zone: Rect2 = w.zones["GatherArea"].grow(1.0)
	var rock: Vector2 = w.markers["MeetingSpot"]
	var ok: bool = zone.has_point(w.player_pos) and w.facing == (1 if rock.x >= w.player_pos.x else -1)
	for id in ["bram", "sorrel", "wick"]:
		var npc: Dictionary = w.npc_by_id(id)
		ok = ok and not npc.is_empty() and zone.has_point(npc["pos"]) and int(npc["facing"]) == (1 if rock.x >= npc["pos"].x else -1)
		ok = ok and g.world_view.npc_nodes.has(id)
	ok = ok and w.npc_by_id("larch")["pos"] == rock
	return ok


## The meal at test speed (cats walk fast, eat quickly).
func _hurry_meal(g: Control) -> void:
	if g.meal == null:
		return
	g.meal.speed = 300.0
	g.meal.eat_s = 0.2
	for npc: Dictionary in g.world.npcs:
		if str(npc.get("mode", "")) == "goto":
			npc["goto_speed"] = 300.0
	g.world.home_speed = 300.0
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
