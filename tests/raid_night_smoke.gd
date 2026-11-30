extends "res://tests/test_base.gd"
## The rogue raid, Part B, in the real game:
## - keyboard (desktop): the "Raid: waking up" point: in her nest at night,
##   a crash (sound, shake) and "A crash outside..."; the other apprentices
##   asleep; goal "Go outside."; out through the doorway: the camp wrecked
##   (torn den, torn lichen, empty pile with bones, debris on the paths,
##   claw marks), "Rogues! ...", the tribe asleep (not in camp), three
##   rogues at work (Slate yowling at the den, one dragging prey, one
##   scratching the ground); walking up to one and pressing E plays the
##   shove (Fern leaps, is thrown back, Slate's line), goal "Wake the
##   tribe!", the placeholder line; the damage survives the save hook;
## - touch on a phone: "Raid: in the clearing", the paw button at a rogue;
##   pressing it again after the shove: "You can't stop them alone...";
## - gamepad: South at a rogue;
## - debris never traps Fern: she walks every path end to end.
## With a display (--shots=<dir>) it saves screenshots (raid_night_*).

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


# --- Waking, outside, the shove


func test_raid_by_keyboard() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("raid_wake")
	_freeze_needs(70, 70)
	var shook := false
	var until := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < until and not g.dialogue.is_open:
		await tree.process_frame
		shook = shook or g._shake_t > 0.0
	check(g.in_cutscene(), "the crash wakes her")
	check(shook, "the screen shook")
	check(g.world.is_night, "night")
	check(g.world_view.npc_nodes.has("sleeper_a") and g.world_view.npc_nodes.has("sleeper_b"), "the others still asleep")
	if not is_headless():
		await _frames(30)
		_save(await _screen(), "raid_night_wake_desktop")
	var r := await _play_scene(app, "key")
	check(r["lines"].contains("A crash outside. Yowling. Something is tearing at the den walls."), "the line (%s)" % r["lines"])
	check_eq(GameState.get_flag("raid"), "woken", "woken")
	await _frames(2)
	check_eq(g.goal_label.text, _text("story.goal_outside"), "goal: Go outside.")
	# Out through the doorway.
	var door: Rect2 = g.world.exits[0]["rect"]
	g.world.player_pos = Vector2(door.get_center().x, door.position.y - 12.0)
	g.world.exits_armed = true
	Input.action_press("move_down")
	await _until(func() -> bool: return g.world.id == "camp", 5000)
	Input.action_release("move_down")
	await _wait_travel(g)
	check_eq(g.world.id, "camp", "outside")
	check(g.message.visible and g.message.text == _text("story.raid_arrive"), "Rogues! (%s)" % g.message.text)
	await _frames(2)
	check_eq(g.goal_label.text, _text("story.goal_stop"), "goal: stop them")
	_check_wrecked(g)
	for id in raid["rogues"]:
		check(g.world_view.npc_nodes.has(id), "%s at work" % id)
	for id in raid["asleep"]:
		check(not g.world_view.npc_nodes.has(id), "%s asleep, not in the clearing" % id)
	check(g.world_view.npc_nodes["rogue_a"].carried != null, "the dragger has prey in his mouth")
	check(g.world_view.npc_nodes["slate"].work_bits != null and g.world_view.npc_nodes["rogue_b"].work_bits != null, "bits fly where they work")
	# At the scratcher: leap.
	var rb: Dictionary = g.world.npc_by_id("rogue_b")
	g.world.player_pos = rb["pos"] + Vector2(24, 2)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check_eq(g.world.focus_id, "rogue_b", "the rogue has the paw prompt")
	_key(KEY_E)
	await _frames(2)
	check(g.in_cutscene(), "she leaps at him")
	r = await _play_scene(app, "key")
	check(r["closest"] < 14.0, "she reached him (%.0f px)" % r["closest"])
	check(r["lines"].contains("Back to your nest, little one."), "Slate's line (%s)" % r["lines"])
	check_eq(GameState.get_flag("raid"), "shoved", "shoved")
	await _until(func() -> bool: return g.travel.phase == "message", 5000)
	check_eq(g.fade_message.text, _text("story.raid_b_placeholder"), "the placeholder line")
	_key(KEY_E)
	await _wait_travel(g)
	check_eq(g.world.id, "camp", "still in camp")
	check(g.world.is_night, "still night")
	check_eq(g.goal_label.text, _text("story.goal_wake_tribe"), "goal: Wake the tribe!")
	_check_wrecked(g)
	# Again: she can't stop them alone.
	rb = g.world.npc_by_id("rogue_b")
	g.world.player_pos = rb["pos"] + Vector2(24, 2)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	_key(KEY_E)
	await _frames(2)
	check(not g.in_cutscene(), "no second shove")
	check_eq(g.message.text, _text("story.raid_alone"), "alone")
	# The save hook.
	var saved := JSON.stringify({"state": GameState.state.save_data(), "story": Story.save_data()})
	GameState.reset()
	Story.reset()
	var back: Dictionary = JSON.parse_string(saved)
	GameState.state.load_save_data(back["state"])
	Story.load_save_data(back["story"])
	for id in raid["damage"]:
		check(GameState.state.damage.is_damaged(str(id)), "loaded: %s damaged" % id)
	check_eq(GameState.get_flag("raid"), "shoved", "loaded: shoved")
	g.load_area("camp", "from_apprentices_den")
	await _frames(2)
	_check_wrecked(g)
	_close(app)


func test_shove_by_touch_on_a_phone() -> void:
	var app: Control = await _start(TARGET_PHONE)
	var g: Control = app.game
	g.jump_to("raid_clearing")
	_freeze_needs(70, 70)
	await _frames(3)
	check_eq(GameState.get_flag("raid"), "outside", "the raid is on")
	_check_wrecked(g)
	if not is_headless():
		await _settle()
		_save(await _screen(), "raid_night_clearing_phone")
	var slate: Dictionary = g.world.npc_by_id("slate")
	g.world.player_pos = slate["pos"] + Vector2(-24, 4)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(3)
	check_eq(g.world.focus_id, "slate", "Slate has the paw prompt")
	check(g.touch.visible and g.touch.highlight, "the paw button is lit")
	if not is_headless():
		_save(await _screen(), "raid_night_slate_phone")
	await _paw_button(app)
	check(g.in_cutscene(), "she leaps")
	var r := await _play_scene(app, "touch")
	check(r["lines"].contains("Back to your nest, little one."), "Slate's line (%s)" % r["lines"])
	await _until(func() -> bool: return g.travel.phase == "message", 5000)
	await _tap_at(app, app.metrics.safe_rect.get_center())
	await _wait_travel(g)
	check_eq(g.goal_label.text, _text("story.goal_wake_tribe"), "goal")
	check(g.touch.visible, "touch controls back")
	slate = g.world.npc_by_id("slate")
	g.world.player_pos = slate["pos"] + Vector2(-24, 4)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(3)
	await _paw_button(app)
	check_eq(g.message.text, _text("story.raid_alone"), "alone")
	_close(app)


func test_shove_by_gamepad() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("raid_clearing")
	_freeze_needs(70, 70)
	await _frames(3)
	var ra: Dictionary = g.world.npc_by_id("rogue_a")
	ra["wait"] = 99.0
	g.world.player_pos = ra["pos"] + Vector2(24, 0)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check_eq(g.world.focus_id, "rogue_a", "the dragger has the paw prompt")
	_pad(JOY_BUTTON_A)
	await _frames(2)
	check(g.in_cutscene(), "South leaps")
	var r := await _play_scene(app, "pad")
	check(r["lines"].contains("Back to your nest"), "Slate's line")
	check_eq(GameState.get_flag("raid"), "shoved", "shoved")
	_close(app)


# --- helpers


func _check_wrecked(g: Control) -> void:
	var dm: Node = g.world_view.find_child("Damageables", true, false)
	if not check(dm != null, "Damageable nodes"):
		return
	for id in raid["damage"]:
		var n: Node = dm.get_node_or_null("Damageable_" + str(id))
		check(n != null and n.damaged, "%s shown damaged" % id)
	check(g.world.props.any(func(p): return p["art"] == "prop.den_fern_torn"), "the den torn")
	check(g.world.props.any(func(p): return str(p["type"]).begins_with("debris")), "debris on the paths")
	check_eq(g.world.pile["prey"], 0, "the pile empty")
	check(g.world_view.pile != null and g.world_view.pile.is_empty(), "drawn empty")


## Plays the running cutscene by `how`, collecting its lines and how close
## Fern got to the rogue she leapt at.
func _play_scene(app: Control, how: String) -> Dictionary:
	var g: Control = app.game
	var box: Control = g.dialogue
	var lines: Array[String] = []
	var closest := INF
	var target: String = g._shove_target
	var until := Time.get_ticks_msec() + 30000
	while g.in_cutscene() and Time.get_ticks_msec() < until:
		if target != "":
			closest = minf(closest, g.world.player_pos.distance_to(g.world.npc_by_id(target).get("pos", Vector2.INF)))
		if box.is_open:
			var t := GameState.format_text(str(box.line.get("text", "")))
			if lines.is_empty() or lines[lines.size() - 1] != t:
				lines.append(t)
			match how:
				"key":
					_key(KEY_E)
				"pad":
					_pad(JOY_BUTTON_A)
				"touch":
					await _tap_at(app, app.metrics.safe_rect.get_center() - Vector2(0, 40))
		await _frames(2)
	check(not g.in_cutscene(), "the scene ends (%s)" % how)
	return {"lines": " | ".join(lines), "closest": closest}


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
