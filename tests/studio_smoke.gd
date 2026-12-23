extends "res://tests/test_base.gd"
## Cat Studio (stage 1, the viewer) in the real app:
## - by touch on a phone: title -> Scene select -> Cat Studio; no game
##   starts; the stage shows Fern's first animation, crisp (whole device
##   pixels per art pixel, on whole pixels), every control thumb-sized, in
##   the safe area, clear of each other and the corner buttons; Pause stops
##   it, the frame buttons step (and pause), a strip tap jumps to a frame;
##   Next animation reaches the tail flick (a recipe, said so), Next cat
##   changes the cat; the toggles switch onion skin, feet line and grid;
##   Back -> scene select on the title;
## - keyboard on a desktop: Space, arrows, Page Down, O / F / G, Esc;
## - gamepad: South plays / pauses, shoulders change cat, East goes back;
## - small phone: everything fits;
## - it plays: frames advance at the animation's speed, a quarter with Slow;
## - Generate by touch: open the list, pick Drink, Generate animation plays a
##   draft, Toss drops it, Keep makes it one of Fern's animations (and the
##   game's), and the list and buttons fit a small phone.
## With a display (--shots=<dir>) it saves screenshots (studio_*).

const ScreenMetrics := preload("res://scripts/view/screen_metrics.gd")
const StudioData := preload("res://scripts/core/studio.gd")
const StudioView := preload("res://scripts/view/studio.gd")
const AnimGen := preload("res://scripts/core/anim_gen.gd")
const CatAnim := preload("res://scripts/view/cat_anim.gd")
const MAIN_SCENE := "res://scenes/app.tscn"
const TEST_KEPT := "user://test_studio_kept.json"

const TARGET_PHONE := ["target_phone", Vector2i(923, 411), 2.625, [0.0, 0.0, 0.0, 30.0], true]
const SMALL_PHONE := ["small_phone", Vector2i(667, 375), 2.0, [0.0, 0.0, 0.0, 0.0], true]
const DESKTOP := ["desktop", Vector2i(1280, 720), 1.0, [0.0, 0.0, 0.0, 0.0], false]


func before_each() -> void:
	StudioView.last_cat = ""
	StudioView.last_anim = ""
	AnimGen.kept_path = TEST_KEPT
	AnimGen.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_KEPT))


func after_each() -> void:
	ScreenMetrics.override_dpr = 0.0
	ScreenMetrics.override_insets_css = []
	ScreenMetrics.override_touch = -1
	ScreenMetrics.override_fullscreen = -1
	ScreenMetrics.fullscreen_requests = 0
	Settings.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_KEPT))
	AnimGen.kept_path = "user://studio_kept.json"
	AnimGen.reset()


func test_by_touch_on_a_phone() -> void:
	var app: Control = await _app(TARGET_PHONE)
	await _tap_button(app, _center(app.scene_button))
	check(app.scene_select.is_open, "scene select open")
	var b: Button = app.scene_select.get_node_or_null("Screen_studio")
	check(b != null and b.text == "Cat Studio", "a 'Cat Studio' button in scene select")
	if b == null:
		_close(app)
		return
	await _tap_button(app, _center(b))
	await _frames(3)
	var s: Control = app.studio
	check(s != null, "the Studio opened")
	check(app.game == null and app.title == null, "no game, no title")
	if s == null:
		_close(app)
		return
	var first: Dictionary = StudioData.new().cats()[0]
	check_eq(s.stats()["cat"], first["id"], "the first cat in cats.json")
	check_eq(s.stats()["anim"], first["anims"][0]["name"], "its first animation")
	check_eq(s.cat_label.text, GameState.format_text(str(first["name"])), "its name in the header")
	_check_layout(app, s, "phone")
	_check_crisp(app, s, "phone")
	check(s.stats()["k"] >= 8, "big: at least 8 device px per art px (%d)" % s.stats()["k"])
	check(s.onion_sprite.visible, "onion skin on")
	await _shot(app, "studio_phone")

	# Pause, step, strip.
	check(s.playing, "it plays")
	await _tap_button(app, _center(s.play_button))
	check(not s.playing, "Pause stops it")
	check_eq(s.play_button.text, "Play", "the button says Play")
	var f0: int = s.frame
	await _tap_button(app, _center(s.step_fwd))
	check_eq(s.frame, (f0 + 1) % s.stats()["frames"], "a frame forward")
	await _tap_button(app, _center(s.step_back))
	await _tap_button(app, _center(s.step_back))
	check_eq(s.frame, posmod(f0 - 1, s.stats()["frames"]), "two back")
	var thumb: Button = s.strip[2]
	check(thumb.visible, "a strip button for frame 3")
	await _tap_button(app, _center(thumb))
	check_eq(s.frame, s.strip_first + 2, "a strip tap shows that frame")
	check(thumb.button_pressed, "and marks it")
	check(not s.playing, "paused there")

	# To the tail flick by Next animation.
	var guard := 0
	while s.stats()["anim"] != "tail_flick" and guard < 20:
		await _tap_button(app, _center(s.anim_next))
		guard += 1
	check_eq(s.stats()["anim"], "tail_flick", "Next animation reaches the tail flick")
	check_eq(s.anim_label.text, "Tail flick", "named")
	check(s.source_label.text.contains("recipe"), "says it's built from a recipe")
	check_eq(s.stats()["frames"], 30, "30 frames")
	_check_layout(app, s, "phone tail flick")
	_check_crisp(app, s, "phone tail flick")
	await _shot(app, "studio_phone_tail_flick")

	# Toggles.
	await _tap_button(app, _center(s.grid_button))
	check(s.grid, "Grid on")
	await _tap_button(app, _center(s.onion_button))
	check(not s.onion and not s.onion_sprite.visible, "onion skin off")
	await _tap_button(app, _center(s.feet_button))
	check(not s.feet, "feet line off")
	await _shot(app, "studio_phone_grid")

	# Next cat.
	await _tap_button(app, _center(s.cat_next))
	var second: Dictionary = StudioData.new().cats()[1]
	check_eq(s.stats()["cat"], second["id"], "Next cat")
	check(s.source_label.text != "", "says where its frames come from")
	_check_layout(app, s, "phone second cat")

	await _tap_button(app, _center(s.back_button))
	await _frames(2)
	check(app.studio == null, "Back closes the Studio")
	check(app.title != null and app.scene_select.is_open, "the title with scene select open")
	_close(app)


func test_it_plays_at_the_animations_speed() -> void:
	var app: Control = await _studio(DESKTOP)
	var s: Control = app.studio
	s.show_cat(0, "idle")
	var fps: float = s.sheet["fps"]
	s._process(0.5 / fps)
	check_eq(s.frame, 0, "half a frame in: still frame 1")
	s._process(1.0 / fps)
	check_eq(s.frame, 1, "a frame later: frame 2")
	s.slow_button.button_pressed = true
	check(s.slow, "Slow on")
	s._process(1.0 / fps)
	check_eq(s.frame, 1, "slow: a frame's time is a quarter of a frame")
	s._process(3.0 / fps)
	check_eq(s.frame, 2, "four frames' time: one frame on")
	_close(app)


func test_keyboard_on_a_desktop() -> void:
	var app: Control = await _studio(DESKTOP)
	var s: Control = app.studio
	_check_layout(app, s, "desktop")
	_check_crisp(app, s, "desktop")
	check_eq(s.stats()["strip"][1], mini(s.stats()["frames"], s.strip_size()), "a strip button per frame that fits, from the first open")
	check(s.strip_size() > 10, "a desktop fits more than 10 (%d)" % s.strip_size())
	await _shot(app, "studio_desktop")
	await _key(KEY_SPACE)
	check(not s.playing, "Space pauses")
	var f0: int = s.frame
	await _key(KEY_RIGHT)
	check_eq(s.frame, (f0 + 1) % s.stats()["frames"], "Right: a frame on")
	await _key(KEY_LEFT)
	check_eq(s.frame, f0, "Left: back")
	await _key(KEY_DOWN)
	check_eq(s.anim_index, 1, "Down: next animation")
	await _key(KEY_UP)
	check_eq(s.anim_index, 0, "Up: back")
	await _key(KEY_PAGEDOWN)
	check_eq(s.cat_index, 1, "Page Down: next cat")
	await _key(KEY_PAGEUP)
	check_eq(s.cat_index, 0, "Page Up: back")
	await _key(KEY_PAGEUP)
	check_eq(s.cat_index, s.cat_list.size() - 1, "wraps round to the last cat")
	await _key(KEY_G)
	check(s.grid and s.grid_button.button_pressed, "G: grid on")
	await _key(KEY_O)
	check(not s.onion, "O: onion skin off")
	await _key(KEY_F)
	check(not s.feet, "F: feet line off")
	await _key(KEY_SPACE)
	check(s.playing, "Space plays again")
	await _key(KEY_ESCAPE)
	await _frames(2)
	check(app.studio == null, "Esc goes back")
	check(app.scene_select.is_open, "to scene select")
	_close(app)


func test_gamepad() -> void:
	var app: Control = await _studio(DESKTOP)
	var s: Control = app.studio
	await _pad(JOY_BUTTON_A)
	check(not s.playing, "South pauses")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	check_eq(s.cat_index, 1, "right shoulder: next cat")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	check_eq(s.anim_index, 1, "d-pad down: next animation")
	await _pad(JOY_BUTTON_B)
	await _frames(2)
	check(app.studio == null, "East goes back")
	_close(app)


func test_small_phone_fits_every_cat() -> void:
	var app: Control = await _studio(SMALL_PHONE)
	var s: Control = app.studio
	for i in s.cat_list.size():
		s.show_cat(i)
		for j in (s.current_cat()["anims"] as Array).size():
			s.show_anim(j)
			await _frames(1)
			_check_layout(app, s, "small phone %s.%s" % [s.stats()["cat"], s.stats()["anim"]])
			_check_crisp(app, s, "small phone %s.%s" % [s.stats()["cat"], s.stats()["anim"]])
	s.show_cat(0, "pounce")
	await _frames(2)
	await _shot(app, "studio_small_phone_pounce")
	_close(app)


func test_generate_by_touch() -> void:
	for cfg_ in [TARGET_PHONE, SMALL_PHONE]:
		AnimGen.reset()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_KEPT))
		var app: Control = await _studio(cfg_)
		var s: Control = app.studio
		s.show_cat(0, "idle")
		await _frames(1)
		var what := str(cfg_[0])
		check_eq(s.stats()["cat"], "fern", "%s: Fern" % what)
		await _tap_button(app, _center(s.gen_button))
		await _frames(1)
		check(s.stats()["generate"], "%s: Generate opens the list" % what)
		check_eq(s.stats()["ideas"], AnimGen.ideas_for("fern").map(func(i: Dictionary) -> String: return i["id"]), "%s: every idea Fern can make" % what)
		var drink: Button = null
		for b: Button in s.idea_buttons:
			if b.visible and str(b.get_meta("idea")) == "drink":
				drink = b
		check(drink != null and drink.text == "Drink", "%s: a Drink button" % what)
		if drink == null:
			_close(app)
			continue
		await _tap_button(app, _center(drink))
		check_eq(s.stats()["idea"], "drink", "%s: Drink picked" % what)
		check(s.make_button.visible, "%s: Generate animation shows" % what)
		_check_layout(app, s, "%s generate list" % what)
		await _tap_button(app, _center(s.make_button))
		await _frames(2)
		check(s.stats()["draft"], "%s: a draft plays" % what)
		check(s.stats()["playing"], "%s: playing" % what)
		check(s.stats()["frames"] > 20, "%s: with its frames (%d)" % [what, s.stats()["frames"]])
		check(s.keep_button.visible and s.toss_button.visible, "%s: Keep and Toss" % what)
		_check_layout(app, s, "%s draft" % what)
		_check_crisp(app, s, "%s draft" % what)
		await _shot(app, "studio_%s_draft_drink" % what)
		await _tap_button(app, _center(s.toss_button))
		check(not s.stats()["draft"], "%s: Toss drops it" % what)
		check_eq(s.stats()["kept"], [], "%s: nothing kept" % what)
		check_eq(s.stats()["anim"], "idle", "%s: back on idle" % what)
		await _tap_button(app, _center(s.make_button))
		await _frames(1)
		await _tap_button(app, _center(s.keep_button))
		await _frames(1)
		check_eq(s.stats()["kept"], ["drink"], "%s: Keep keeps it" % what)
		check_eq(s.stats()["anim"], "drink", "%s: now one of Fern's animations" % what)
		check(not s.stats()["ideas"].has("drink"), "%s: off the list" % what)
		check(s.source_label.text.contains("Generated"), "%s: said where it came from" % what)
		_check_layout(app, s, "%s kept" % what)
		await _shot(app, "studio_%s_kept_drink" % what)
		var sprite := CatAnim.new()
		sprite.setup("fern")
		check(sprite.has_anim("drink"), "%s: the game's Fern can play it" % what)
		sprite.free()
		_close(app)


func test_opens_where_it_was_left() -> void:
	var app: Control = await _studio(DESKTOP)
	app.studio.show_cat(2)
	app.studio.show_anim(1)
	var where: Dictionary = app.studio.stats()
	app.close_sandbox()
	await _frames(2)
	app.open_screen("studio")
	await _frames(2)
	check_eq(app.studio.stats()["cat"], where["cat"], "the same cat")
	check_eq(app.studio.stats()["anim"], where["anim"], "the same animation")
	_close(app)


## Every control thumb-sized (the swatches aside), in the safe area, clear
## of the corner buttons and of each other; the stage too; the cat inside
## the stage.
func _check_layout(app: Control, s: Control, what: String) -> void:
	var safe: Rect2 = app.metrics.safe_rect.grow(0.5)
	var controls: Array[Control] = [s.back_button, s.cat_prev, s.cat_next, s.anim_prev, s.anim_next, s.play_button, s.step_back, s.step_fwd, s.slow_button, s.gen_button]
	for b: Button in [s.onion_button, s.feet_button, s.grid_button] + s.idea_buttons + [s.make_button, s.keep_button, s.toss_button]:
		if b.visible:
			controls.append(b)
	for b: Button in s.strip:
		if b.visible:
			controls.append(b)
	var rects: Array[Rect2] = []
	for c in controls:
		var r := c.get_global_rect()
		check(r.size.y >= 48.0 and r.size.x >= 48.0, "%s: %s thumb-sized" % [what, c.name])
		check(safe.encloses(r), "%s: %s in the safe area" % [what, c.name])
		for o: Control in [app.fullscreen_button, app.volume_button]:
			if o.visible:
				check(not r.intersects(Rect2(o.position, Vector2(48, 48))), "%s: %s clear of %s" % [what, c.name, o.name])
		rects.append(r)
	var stage_r: Rect2 = s.stage.get_global_rect()
	check(safe.encloses(stage_r), "%s: the stage in the safe area" % what)
	rects.append(stage_r)
	rects.append(s.cat_label.get_global_rect())
	rects.append(s.anim_label.get_global_rect())
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			check(not rects[i].grow(-0.5).intersects(rects[j].grow(-0.5)), "%s: %d and %d don't overlap" % [what, i, j])
	if s.gen_note.visible:
		var nr: Rect2 = s.gen_note.get_global_rect()
		check(safe.encloses(nr), "%s: the note in the safe area" % what)
		check(nr.end.y <= s.strip[0].get_global_rect().position.y + 0.5, "%s: the note above the strip" % what)
	var board_r := Rect2(s.board.global_position, s.board.size)
	check(stage_r.grow(0.5).encloses(board_r), "%s: the cat inside the stage" % what)
	for sw: ColorRect in s.swatches:
		if sw.visible:
			check(safe.encloses(sw.get_global_rect()), "%s: %s in the safe area" % [what, sw.name])
			check(not sw.get_global_rect().intersects(Rect2(s.strip[0].position, Vector2(4000, 48))), "%s: %s above the strip" % [what, sw.name])


## Whole device pixels per art pixel, the board on a whole device pixel.
func _check_crisp(app: Control, s: Control, what: String) -> void:
	var k: float = s.cat_sprite.scale.y * app.metrics.px_per_unit.y
	check(absf(k - roundf(k)) < 0.01 and k >= 1.0, "%s: whole device px per art px (%s)" % [what, k])
	var px: Vector2 = app.metrics.ui_to_px(s.board.global_position)
	check(px.distance_to(px.round()) < 0.02, "%s: the board on a whole device pixel" % what)


func _studio(cfg_: Array) -> Control:
	var app: Control = await _app(cfg_)
	app.open_screen("studio")
	await _frames(3)
	return app


func _app(cfg_: Array) -> Control:
	ScreenMetrics.override_dpr = cfg_[2]
	ScreenMetrics.override_insets_css = cfg_[3]
	ScreenMetrics.override_touch = 1 if cfg_[4] else 0
	ScreenMetrics.override_fullscreen = 0
	ScreenMetrics.fullscreen_requests = 0
	Settings.debug_overlay = false
	tree.root.size = Vector2i((Vector2(cfg_[1]) * float(cfg_[2])).round())
	await tree.process_frame
	var app: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	tree.root.add_child(app)
	await tree.process_frame
	await tree.process_frame
	return app


func _close(app: Control) -> void:
	tree.root.remove_child(app)
	app.free()


func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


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


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		tree.root.push_input(ev)
		await tree.process_frame


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = pressed
		tree.root.push_input(ev)
		await tree.process_frame


func _shot(app: Control, name: String) -> void:
	if shots_dir == "" or is_headless():
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = tree.root.get_texture().get_image()
	var path := shots_dir.path_join("%s.png" % name)
	img.save_png(path)
	print("     shot: ", path)
