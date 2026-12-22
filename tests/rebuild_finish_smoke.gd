extends "res://tests/test_base.gd"
## The rogue raid, Part E, in the real game:
## - keyboard (desktop): "Rebuild: last jobs": the checklist (dens done,
##   paths, ground and fresh-catch to go); debris ringed, "Clear the path",
##   E drags it aside (busy a moment, then gone and no longer solid,
##   "Dragged aside.", Paths cleared 1 / 4); scratched ground ("Smooth the
##   ground"): each press fades the claw marks, the last makes them go;
##   Rook offers the hunting patrol for the pile (Bram and Wick), "On my
##   way."; prey on the pile: the bones go with the first, the pile fills,
##   the checklist counts; the rest done: Larch's scene plays by itself
##   (gather, "Our camp is whole again."...), then no checklist, no goal,
##   no icons, camp_rebuilt; the camp reloads whole;
## - touch on a phone: "Rebuilding": debris by the paw button with nothing
##   in her mouth keeps a branch for a den; the ground smoothed by three
##   paw presses;
## - gamepad: South drags debris aside.
## With a display (--shots=<dir>) it saves screenshots (rebuild_e_*).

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
	Patrols.reset()
	Player.state.carried_item = ""
	for a in ["move_left", "move_right", "move_up", "move_down", "run", "interact", "crouch"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _text(key: String) -> String:
	return GameState.format_text(str(strings[key]))


func _row(g: Control, i: int) -> String:
	return str(g.checklist.rows[i].text)


func test_paths_ground_pile_and_finish_by_keyboard() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("rebuild_last_jobs")
	_freeze_needs(70, 70)
	await _frames(3)
	check(not g.in_cutscene(), "no scene yet")
	check(g.checklist.visible, "the checklist")
	check(_row(g, 0).begins_with("Branches 6 / 6") and _row(g, 1).begins_with("Bark 4 / 4"), "the dens' rows done (%s, %s)" % [_row(g, 0), _row(g, 1)])
	check(_row(g, 2).begins_with("Paths cleared 0 / 4"), "Paths cleared 0 / 4 (%s)" % _row(g, 2))
	check(_row(g, 3).begins_with("Ground smoothed 0 / 3"), "Ground smoothed 0 / 3")
	check(_row(g, 4).begins_with("Fresh-catch 0 / 5"), "Fresh-catch 0 / 5")
	check(g.world_view.clear_rings.has("debris_1") and g.world_view.clear_rings["debris_1"].visible, "the debris is ringed")
	if not is_headless():
		await _settle()
		_save(await _screen(), "rebuild_e_last_jobs_desktop")
	# Debris.
	await _go_clear(g, "debris_1")
	check_eq(g.prompt_label.text, _text("rebuild.debris_label"), "the Clear the path label")
	var sprites: Array = g.world_view.piece_nodes.get("debris_1", [])
	check(sprites.size() >= 1 and sprites.all(func(n): return n.visible), "the debris drawn")
	_key(KEY_E)
	await _frames(2)
	check_eq(g.world.action, "drag", "dragging it aside")
	await _until(func() -> bool: return Story.rebuild.is_cleared("debris_1"), 3000)
	await _frames(2)
	check(sprites.all(func(n): return not n.visible), "gone from the path")
	check(not g.world_view.clear_rings["debris_1"].visible, "its ring too")
	check_eq(g.message.text, _text("rebuild.cleared"), "Dragged aside.")
	check_eq(g.world.carrying(), "", "the dens need no branch now: nothing kept")
	check(_row(g, 2).begins_with("Paths cleared 1 / 4"), "Paths cleared 1 / 4 (%s)" % _row(g, 2))
	# The ground.
	await _go_clear(g, "scratch_2")
	check_eq(g.prompt_label.text, _text("rebuild.scratch_label"), "the Smooth the ground label")
	var marks: Array = g.world_view.piece_nodes.get("scratch_2", [])
	check_eq(marks.size(), 2, "two claw marks there")
	var alphas: Array[float] = []
	for i in 3:
		await _until(func() -> bool: return not g.world.is_busy(), 2000)
		_key(KEY_E)
		await _until(func() -> bool: return Story.rebuild.presses_on("scratch_2") == i + 1, 3000)
		await _frames(2)
		alphas.append(marks[0].modulate.a if marks[0].visible else 0.0)
		if i == 0 and not is_headless():
			_save(await _screen(), "rebuild_e_smoothing_desktop")
	check(alphas[0] < 1.0 and alphas[1] < alphas[0], "the marks fade with each press (%s)" % [alphas])
	check(marks.all(func(n): return not n.visible), "smooth after the last")
	check_eq(g.message.text, _text("rebuild.smoothed"), "Smooth again.")
	check(_row(g, 3).begins_with("Ground smoothed 1 / 3"), "Ground smoothed 1 / 3")
	# Rook's hunting patrol for the pile.
	var rook: Dictionary = g.world.npc_by_id("rook")
	check(not rook.is_empty(), "Rook is in camp")
	g.world.player_pos = rook["pos"] + Vector2(-16, 2)
	await _until(func() -> bool: return not g.message.visible, 4000)
	await _frames(2)
	check_eq(g.world.focus_id, "rook", "Rook has the prompt")
	_key(KEY_E)
	var said: Array[String] = []
	var until := Time.get_ticks_msec() + 15000
	while g.is_talking() and Time.get_ticks_msec() < until:
		if g.dialogue.is_open:
			var t := GameState.format_text(str(g.dialogue.line.get("text", "")))
			if said.is_empty() or said[said.size() - 1] != t:
				said.append(t)
		_key(KEY_E)
		await _frames(3)
	var all := " | ".join(said)
	check(all.contains("fresh-catch pile won't fill itself"), "Rook: the pile (%s)" % all)
	check(all.contains(GameState.get_cat_name("bram")) and all.contains(GameState.get_cat_name("wick")), "with Bram and Wick")
	check(Patrols.is_active() and Patrols.patrol.kind() == "hunting", "a hunting patrol")
	check_eq(int(Patrols.patrol.active["prey_goal"]), 5, "for five prey")
	# Prey on the pile.
	await _until(func() -> bool: return not g.is_talking() and not g.message.visible, 4000)
	var bones: Array = g.world_view.piece_nodes.get(str(rb["pile_bones"]), [])
	check(bones.size() >= 2 and bones.all(func(n): return n.visible), "bones by the empty pile")
	check_eq(int(g.world.pile["prey"]), 0, "the pile is empty")
	for i in 5:
		Player.state.carried_item = "mouse"
		g.world.player_pos = g.world.pile["pos"] + Vector2(20, 2)
		await _until(func() -> bool: return not g.world.is_busy(), 2000)
		g.world._update_focus()
		await _frames(1)
		check_eq(g.world.focus_id, g.world.PILE_ID, "the pile has the prompt (%d)" % i)
		if i == 0:
			check(g.world_view.mouth.visible and g.world_view.mouth.get_meta("art", "life.mouse_carried") == "life.mouse_carried", "the prey in her mouth")
			if not is_headless():
				await _settle()
				_save(await _screen(), "rebuild_e_prey_desktop")
		_key(KEY_E)
		await _frames(2)
		check_eq(g.world.carrying(), "", "delivered (%d)" % i)
		if i == 0:
			check(bones.all(func(n): return not n.visible), "the bones go with the first")
	check_eq(int(g.world.pile["prey"]), 5, "the pile holds five")
	check_eq(g.world_view.pile.frame, 5, "drawn with five on it")
	check_eq(Story.rebuild.prey_brought, 5, "five brought")
	check(not Patrols.is_active(), "the patrol is done")
	# The rest, then Larch.
	for cs: Dictionary in g.world.clear_spots:
		while not Story.rebuild.is_cleared(cs["id"]):
			g.clear_spot({"id": cs["id"]})
	await _until(func() -> bool: return not g.message.visible, 4000)
	check(_row(g, 2).begins_with("Paths cleared 4 / 4") and _row(g, 3).begins_with("Ground smoothed 3 / 3"), "every row full")
	await _until(func() -> bool: return g.in_cutscene(), 3000)
	check(g.in_cutscene(), "Larch's scene starts by itself")
	check(not g.checklist.visible, "no checklist over it")
	var lines: Array[String] = []
	until = Time.get_ticks_msec() + 60000
	var shot := false
	while g.in_cutscene() and Time.get_ticks_msec() < until:
		if g.dialogue.is_open:
			var t := GameState.format_text(str(g.dialogue.line.get("text", "")))
			if lines.is_empty() or lines[lines.size() - 1] != t:
				lines.append(t)
				if t.contains("whole again") and not shot and not is_headless():
					shot = true
					await _frames(10)
					_save(await _screen(), "rebuild_e_larch_desktop")
			_key(KEY_E)
		await _frames(2)
	all = " | ".join(lines)
	check(all.contains("Our camp is whole again.") and all.contains("they know the way in now."), "Larch's line (%s)" % all)
	check_eq(GameState.get_flag("camp_rebuilt"), true, "camp_rebuilt")
	check_eq(GameState.get_flag("raid"), "rebuilt", "raid = rebuilt")
	await _frames(3)
	check(not g.checklist.visible, "the checklist is gone")
	check(not g.goal_label.visible, "no goal (%s)" % g.goal_label.text)
	check(g.world_view.assigned.is_empty(), "no job icons")
	check(GameState.state.damage.damaged_ids().is_empty(), "nothing wrecked")
	g.load_area("hunting_grounds", "from_camp")
	await _frames(2)
	g.load_area("camp", "from_hunting")
	await _frames(3)
	check(not g.in_cutscene(), "the scene plays once")
	check(not g.world.props.any(func(p): return p["piece"] != ""), "the camp stays whole: no debris")
	check(not g.world.ground.any(func(p): return p["piece"] != ""), "no claw marks or bones")
	if not is_headless():
		await _settle()
		_save(await _screen(), "rebuild_e_whole_desktop")
	_close(app)


func test_debris_and_ground_by_touch() -> void:
	var app: Control = await _start(TARGET_PHONE)
	var g: Control = app.game
	g.jump_to("rebuilding")
	_freeze_needs(70, 70)
	await _frames(3)
	check(g.checklist.visible, "the checklist")
	check(g.checklist.get_global_rect().end.y < app.metrics.safe_rect.end.y - 100.0, "five rows still clear of the paw buttons (%s)" % [g.checklist.get_global_rect()])
	await _go_clear(g, "debris_3")
	check(g.touch.highlight, "the paw button lit")
	if not is_headless():
		await _settle()
		_save(await _screen(), "rebuild_e_debris_phone")
	await _paw_button(app)
	await _until(func() -> bool: return Story.rebuild.is_cleared("debris_3"), 3000)
	await _frames(2)
	check_eq(g.world.carrying(), "branch", "a den still needs branches: she keeps one")
	check_eq(g.message.text, _text("rebuild.kept_branch"), "This branch is still good.")
	Player.state.carried_item = ""
	await _go_clear(g, "scratch_1")
	for i in 3:
		await _until(func() -> bool: return not g.world.is_busy(), 2000)
		await _paw_button(app)
		await _until(func() -> bool: return Story.rebuild.presses_on("scratch_1") == i + 1, 3000)
		if i == 1 and not is_headless():
			await _frames(2)
			_save(await _screen(), "rebuild_e_smoothing_phone")
	check(Story.rebuild.is_cleared("scratch_1"), "three paw presses smooth it")
	check(g.checklist.rows[3].text.begins_with("Ground smoothed 1 / 3"), "counted")
	_close(app)


func test_debris_by_gamepad() -> void:
	var app: Control = await _start(DESKTOP)
	var g: Control = app.game
	g.jump_to("rebuild_last_jobs")
	_freeze_needs(70, 70)
	await _frames(3)
	await _go_clear(g, "debris_4")
	_pad(JOY_BUTTON_A)
	await _until(func() -> bool: return Story.rebuild.is_cleared("debris_4"), 3000)
	check(Story.rebuild.is_cleared("debris_4"), "South drags it aside")
	_close(app)


# --- helpers


func _go_clear(g: Control, id: String) -> void:
	var cs: Dictionary = g.world.clear_by_id(id)
	var r: Rect2 = cs["rect"]
	g.world.player_pos = Vector2(r.get_center().x, r.end.y + 6.0) if cs["kind"] == "debris" else r.get_center() + Vector2(0, 4)
	g.world.player_vel = Vector2.ZERO
	await _until(func() -> bool: return not g.message.visible and not g.world.is_busy(), 4000)
	g.world._update_focus()
	await _frames(2)
	check_eq(g.world.focus_id, g.world.CLEAR_PREFIX + id, "%s has the prompt" % id)
	var paw: Sprite2D = g.world_view.paw
	var paw_feet: Vector2 = paw.position + Vector2(paw.texture.get_width() / 2.0, paw.texture.get_height())
	check(paw.visible and paw_feet.distance_to(r.get_center()) < 30.0, "%s: the paw prompt over it (%s vs %s)" % [id, paw_feet, r.get_center()])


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
