extends "res://tests/test_base.gd"
## The rogue raid, Part C, in the real game:
## - keyboard (desktop): "Raid: wake the tribe": courage bars over the three
##   rogues, goal "Wake the tribe! (0 / 3)"; each den's wake prompt (label,
##   E): Fern's line, its cats come out (counter goes up); hissing at a rogue
##   drops his courage (and not again during the cooldown); "Rogues driven
##   out: n / 3"; the tribe closes in, the rogues bolt out through the
##   entrance, Slate last with his line, the quick talk, Rook and Bram on
##   guard, "Rest in the apprentices' den."; sleeping -> morning, the tint
##   off, the damage still there, the tribe home; the save hook;
## - touch on a phone: "Raid: driving them out", the paw button hisses;
## - gamepad: South wakes Larch (off his rock, out of the den);
## - a camp reload mid-chase keeps courage and who has gone.
## With a display (--shots=<dir>) it saves screenshots (raid_drive_*).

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


func test_wake_drive_and_rest_by_keyboard() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("raid_wake_tribe")
	_freeze_needs(70, 70)
	await _frames(3)
	check_eq(g.goal_label.text, "Wake the tribe! (0 / 3)", "goal")
	check_eq(g.world_view.courage.size(), 3, "courage bars over the three rogues")
	for id in ["rook", "bram", "sorrel", "larch", "wick"]:
		check(g.world.npc_by_id(id).is_empty(), "%s asleep in a den" % id)
	if not is_headless():
		await _settle()
		_save(await _screen(), "raid_drive_bars_desktop")
	# Hissing alone does nothing yet.
	await _go_to(g, "rogue_b")
	_key(KEY_E)
	await _frames(2)
	check_eq(g.message.text, _text("story.raid_alone"), "alone before anyone is up")
	# Wake every den, one after another.
	var n := 0
	for d: Dictionary in raid["dens"]:
		await _wake(app, d, "key")
		n += 1
		for id in d["cats"]:
			check(not g.world.npc_by_id(id).is_empty() and g.world_view.npc_nodes.has(id), "%s came out of the %s den" % [id, d["id"]])
		if n < 3:
			check_eq(g.goal_label.text, "Wake the tribe! (%d / 3)" % n, "counter")
		if d["id"] == "warriors":
			# Hiss at a rogue now: his courage drops, once per cooldown.
			await _go_to(g, "rogue_b")
			var before: float = Story.drive.courage_of("rogue_b")
			_key(KEY_E)
			await _frames(2)
			var after: float = Story.drive.courage_of("rogue_b")
			check(before - after >= float(raid["courage"]["hiss_drop"]) - 0.02, "a hiss scares him (%.2f -> %.2f)" % [before, after])
			await _until(func() -> bool: return not g.world.is_busy(), 2000)
			_key(KEY_E)
			await _frames(2)
			check(Story.drive.courage_of("rogue_b") > after - 0.1, "not again while it cools down")
	check_eq(g.goal_label.text, "Rogues driven out: 0 / 3", "then the rogues")
	check(not g.world.npc_by_id("larch")["perch"] > 0.0, "Larch is down off his rock")
	if not is_headless():
		await _frames(60)
		_save(await _screen(), "raid_drive_tribe_desktop")
	# The chase (at test speed).
	Story.drive.per_cat = 1.0
	g.world.player_pos = Vector2(452, 300)
	await _until(func() -> bool: return Story.drive.gone.size() >= 1, 15000)
	check(Story.drive.gone.size() >= 1 and not Story.drive.gone.has("slate"), "a rogue bolts first, not Slate (%s)" % [Story.drive.gone])
	await _until(func() -> bool: return g.in_cutscene(), 20000)
	check_eq(Story.drive.gone.size(), 3, "all three driven out")
	check(Story.drive.gone[2] == "slate", "Slate last")
	var r := await _play_scene(app, "key")
	check(r["lines"].contains("Run us out of your little camp, then. The forest is big, and you are few."), "Slate's line (%s)" % r["lines"])
	for want in ["Is anyone hurt?", "Only my pride.", "The pile's gone.", "We start at first light.", "guard the entrance."]:
		check(r["lines"].contains(want), "the quick talk: %s" % want)
	check_eq(GameState.get_flag("rogues_in_territory"), true, "rogues_in_territory")
	check_eq(GameState.get_flag("rogues_in_camp"), false, "out of camp")
	check_eq(GameState.get_flag("raid"), "settled", "settled")
	await _frames(2)
	check_eq(g.goal_label.text, _text("story.goal_rest"), "goal: rest")
	for id in ["slate", "rogue_a", "rogue_b"]:
		check(g.world.npc_by_id(id).is_empty(), "%s gone" % id)
	await _until(func() -> bool: return g.world.npc_by_id("larch").is_empty() and g.world.npc_by_id("sorrel").is_empty() and g.world.npc_by_id("wick").is_empty(), 12000)
	check(g.world.npc_by_id("larch").is_empty() and g.world.npc_by_id("sorrel").is_empty(), "the others back in their dens")
	await _until(func() -> bool: return str(g.world.npc_by_id("bram").get("mode", "")) == "wait", 8000)
	check(g.world.npc_by_id("rook")["pos"].distance_to(g.world.markers["GuardA"]) < 2.0, "Rook on guard")
	check(g.world.npc_by_id("bram")["pos"].distance_to(g.world.markers["GuardB"]) < 2.0, "Bram on guard")
	if not is_headless():
		await _settle()
		_save(await _screen(), "raid_drive_guards_desktop")
	# A reload keeps the guards.
	g.load_area("camp", "from_apprentices_den")
	await _frames(2)
	check(g.world.npc_by_id("rook")["pos"].distance_to(g.world.markers["GuardA"]) < 2.0, "after a reload: Rook on guard")
	check(g.world.npc_by_id("larch").is_empty() and g.world.npc_by_id("slate").is_empty(), "after a reload: Larch asleep, no rogues")
	# Sleep -> morning.
	g.load_area("apprentices_den", "inside")
	await _frames(2)
	g.world.player_pos = g.world.spawns["nest"]["pos"]
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check(g.prompt_label.visible and g.prompt_label.text == _text("story.sleep_label"), "Sleep")
	_key(KEY_E)
	await _until(func() -> bool: return g.travel.phase == "message", 5000)
	check_eq(g.fade_message.text, _text("story.raid_rest"), "a messy nest, sleep anyway")
	_key(KEY_E)
	await _wait_travel(g)
	check_eq(GameState.get_flag("raid"), "morning", "morning")
	check(not g.world.is_night, "the tint is off")
	g.load_area("camp", "from_apprentices_den")
	await _frames(2)
	check(not g.world.is_night, "morning in camp")
	check(g.world.props.any(func(p): return p["art"] == "prop.den_fern_torn"), "the damage stays")
	check(not g.world.npc_by_id("bram").is_empty() and not g.world.npc_by_id("larch").is_empty(), "the tribe about")
	check(g.world.npc_by_id("slate").is_empty(), "no rogues")
	if not is_headless():
		await _settle()
		_save(await _screen(), "raid_drive_morning_desktop")
	var saved := JSON.stringify({"state": GameState.state.save_data(), "story": Story.save_data()})
	GameState.reset()
	Story.reset()
	var back: Dictionary = JSON.parse_string(saved)
	GameState.state.load_save_data(back["state"])
	Story.load_save_data(back["story"])
	check_eq(GameState.get_flag("raid"), "morning", "loaded: morning")
	check(GameState.state.damage.is_damaged("den_apprentices"), "loaded: still wrecked")
	check_eq(Story.drive.gone.size(), 3, "loaded: all driven out")
	_close(app)


func test_hiss_by_touch_on_a_phone() -> void:
	var app: Control = await _start(TARGET_PHONE)
	var g: Control = app.game
	g.jump_to("raid_driving")
	_freeze_needs(70, 70)
	await _frames(3)
	for id in ["rook", "bram", "sorrel", "larch", "wick"]:
		check(not g.world.npc_by_id(id).is_empty(), "%s is up" % id)
	check_eq(g.goal_label.text, "Rogues driven out: 0 / 3", "goal")
	await _frames(40)
	if not is_headless():
		_save(await _screen(), "raid_drive_bars_phone")
	await _go_to(g, "rogue_b")
	check(g.touch.visible and g.touch.highlight, "the paw button is lit at a rogue")
	var before: float = Story.drive.courage_of("rogue_b")
	await _paw_button(app)
	check(Story.drive.courage_of("rogue_b") < before - 0.2, "the paw button hisses")
	if not is_headless():
		await _frames(4)
		_save(await _screen(), "raid_drive_hiss_phone")
	_close(app)


func test_wake_larch_by_gamepad() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("raid_wake_tribe")
	_freeze_needs(70, 70)
	await _frames(3)
	await _wake(app, Story.den("leader"), "pad")
	var larch: Dictionary = g.world.npc_by_id("larch")
	check(not larch.is_empty(), "Larch is out")
	check(larch["perch"] <= 0.0 and larch["pos"].distance_to(Vector2(raid["dens"][1]["mouth"][0], raid["dens"][1]["mouth"][1])) < 30.0, "at his den mouth, off the rock (%s)" % larch["pos"])
	_close(app)


func test_reload_mid_chase_keeps_courage() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("raid_driving")
	_freeze_needs(70, 70)
	await _frames(3)
	Story.drive.courage["rogue_b"] = 0.4
	Story.drive.per_cat = 0.0
	Story.drive.driven_out("rogue_a")
	g.load_area("camp", "from_apprentices_den")
	await _frames(3)
	check(g.world.npc_by_id("rogue_a").is_empty(), "a rogue driven out stays out")
	check(absf(Story.drive.courage_of("rogue_b") - 0.4) < 0.01, "courage kept")
	check_eq(g.goal_label.text, "Rogues driven out: 1 / 3", "count kept")
	for id in ["rook", "bram", "sorrel", "larch", "wick"]:
		check(not g.world.npc_by_id(id).is_empty(), "%s still up" % id)
	_close(app)


# --- helpers


func _go_to(g: Control, id: String) -> void:
	var npc: Dictionary = g.world.npc_by_id(id)
	if npc.has("path"):
		npc["wait"] = 99.0
	g.world.player_pos = npc["pos"] + Vector2(22 if npc["pos"].x < 600 else -22, 2)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check_eq(g.world.focus_id, id, "%s has the paw prompt" % id)


func _wake(app: Control, d: Dictionary, how: String) -> void:
	var g: Control = app.game
	var sp: Dictionary = g.world.spot_by_id(str(d["spot"]))
	g.world.player_pos = (sp["rect"] as Rect2).get_center() + Vector2(0, 7)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check_eq(g.world.focus_id, d["spot"], "%s: the wake prompt" % d["id"])
	var label := _text(str(d["spot"]).replace("wake_", "story.wake_") + "_label")
	check(g.prompt_label.visible and g.prompt_label.text == label, "%s: label %s (%s)" % [d["id"], label, g.prompt_label.text])
	match how:
		"key":
			_key(KEY_E)
		"pad":
			_pad(JOY_BUTTON_A)
	await _frames(2)
	check(g.in_cutscene(), "%s: Fern yowls" % d["id"])
	var r := await _play_scene(app, how)
	check(r["lines"].contains(_text(str(d["line"]))), "%s: the line (%s)" % [d["id"], r["lines"]])
	check_eq(GameState.get_flag(str(d["flag"])), true, "%s: woken" % d["id"])


func _play_scene(app: Control, how: String) -> Dictionary:
	var g: Control = app.game
	var box: Control = g.dialogue
	var lines: Array[String] = []
	var until := Time.get_ticks_msec() + 40000
	while g.in_cutscene() and Time.get_ticks_msec() < until:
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
	return {"lines": " | ".join(lines)}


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
