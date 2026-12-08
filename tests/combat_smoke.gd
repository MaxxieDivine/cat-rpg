extends "res://tests/test_base.gd"
## The combat sandbox (Part A) in the real app:
## - scene select (title button, by touch on a phone) opens "Combat
##   sandbox": no game starts, the arena, Fern and the dummy show, the
##   touch controls are in combat mode;
## - keyboard: walk up to the dummy, swipe (the dummy loses health, a
##   damage number pops), a quick second swipe does less, the meter shows,
##   dodge hops; R resets; L hides the labels; Esc goes back to scene select;
## - touch on a phone: joystick, the paw button swipes, Dodge dodges; the
##   buttons switch the fox and Wick in and the dummy out (labels show the
##   AI state), Reset, Back;
## - gamepad: West swipes, South dodges;
## - pixels: the arena on screen is the SubViewport at exactly k.
## With a display (--shots=<dir>) it saves screenshots (combat_*).

const ScreenMetrics := preload("res://scripts/view/screen_metrics.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const MAIN_SCENE := "res://scenes/app.tscn"

const TARGET_PHONE := ["target_phone", Vector2i(923, 411), 2.625, [0.0, 0.0, 0.0, 30.0], true]
const SMALL_PHONE := ["small_phone", Vector2i(667, 375), 2.0, [0.0, 0.0, 0.0, 0.0], true]
const DESKTOP := ["desktop", Vector2i(1280, 720), 1.0, [0.0, 0.0, 0.0, 0.0], false]

var strings: Dictionary


func before_each() -> void:
	strings = JsonData.load_dict("res://data/strings.json")


func after_each() -> void:
	ScreenMetrics.override_dpr = 0.0
	ScreenMetrics.override_insets_css = []
	ScreenMetrics.override_touch = -1
	ScreenMetrics.override_fullscreen = -1
	ScreenMetrics.fullscreen_requests = 0
	Settings.reset()
	for a in ["move_left", "move_right", "move_up", "move_down", "swipe", "dodge"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func test_scene_select_opens_the_sandbox_by_touch() -> void:
	var app: Control = await _app(TARGET_PHONE)
	await _tap_button(app, _center(app.scene_button))
	check(app.scene_select.is_open, "scene select open")
	var b: Button = app.scene_select.get_node_or_null("Screen_combat_sandbox")
	check(b != null and b.text == "Combat sandbox", "a 'Combat sandbox' button")
	if b == null:
		_close(app)
		return
	check(b.size.y >= 48.0, "thumb-sized")
	await _tap_button(app, _center(b))
	await _frames(3)
	var sb: Control = app.sandbox
	check(sb != null, "the sandbox opened")
	check(app.game == null, "no game started")
	check(app.title == null, "the title is gone")
	check(not app.scene_select.is_open, "menu closed")
	if sb == null:
		_close(app)
		return
	check(sb.combat.player() != null and sb.combat.player().id == "fern", "Fern fights")
	check(sb.combat.is_enabled("dummy"), "the dummy is up")
	check(sb.touch.visible and sb.touch.mode == "combat", "combat touch controls")
	check(sb.fighter_views["fern"].visible and sb.fighter_views["dummy"].visible, "both drawn")
	check(not sb.fighter_views["fox"].visible, "the fox is out (data says so)")
	check(not sb.world_view.player.visible, "the overworld Fern is hidden")
	check(sb.labels["dummy"].visible, "labels on")
	check(sb.labels["dummy"].text.contains("%d/%d" % [sb.combat.fighter("dummy").health, sb.combat.fighter("dummy").max_health()]), "the dummy's label shows its health")
	for id: String in sb.buttons:
		var btn: Button = sb.buttons[id]
		check(btn.size.y >= 48.0 and btn.size.x >= 48.0, "%s button is thumb-sized" % id)
		check(app.metrics.safe_rect.encloses(Rect2(btn.position, btn.size)), "%s button in the safe area" % id)
		check(not Rect2(btn.position, btn.size).intersects(Rect2(app.fullscreen_button.position, Vector2(48, 48))) or not app.fullscreen_button.visible, "%s clear of the fullscreen button" % id)
	await _shot(app, "combat_phone_start")
	_close(app)


func test_keyboard_swipe_meter_dodge_reset_labels_back() -> void:
	var app: Control = await _sandbox(DESKTOP)
	var sb: Control = app.sandbox
	var fern = sb.combat.player()
	var dummy = sb.combat.fighter("dummy")
	# Walk right up to the dummy.
	Input.action_press("move_right")
	await _until(func() -> bool: return dummy.pos.x - fern.pos.x <= 16.0, 4000)
	Input.action_release("move_right")
	await _frames(10)
	check(dummy.pos.x - fern.pos.x <= 17.0, "next to the dummy (%s)" % (dummy.pos.x - fern.pos.x))
	check_eq(fern.facing, 1, "facing it")
	var hp: int = dummy.health
	_key(KEY_J)
	await _until(func() -> bool: return dummy.health < hp, 1500)
	var full: int = hp - dummy.health
	check_eq(full, int(fern.stat("swipe_damage")), "J swipes for full damage")
	check(sb.numbers.size() >= 1, "a damage number pops")
	if not sb.numbers.is_empty():
		check_eq(sb.numbers[-1]["label"].text, str(full), "showing the damage")
	check(not fern.meter_full(), "the meter emptied")
	await _shot(app, "combat_desktop_swipe")
	# Quick second swipe (Space): weaker.
	await _until(func() -> bool: return fern.can_act(), 1000)
	hp = dummy.health
	_key(KEY_SPACE)
	await _until(func() -> bool: return dummy.health < hp, 1500)
	check(hp - dummy.health < full, "a swipe before the meter fills does less (%d < %d)" % [hp - dummy.health, full])
	check(sb.labels["dummy"].text.contains(str(dummy.health)), "the label follows")
	await _until(func() -> bool: return sb.numbers.is_empty(), 2000)
	check(sb.numbers.is_empty(), "numbers fade away")
	# Dodge back (K, no direction): a hop.
	await _until(func() -> bool: return fern.can_act(), 1000)
	var x: float = fern.pos.x
	_key(KEY_K)
	await _frames(2)
	check_eq(fern.state, "dodge", "K dodges")
	await _until(func() -> bool: return fern.state != "dodge", 1500)
	check(fern.pos.x < x - 10.0, "hopped back (%s -> %s)" % [x, fern.pos.x])
	# Shift dodges too, along the move direction.
	await _until(func() -> bool: return fern.dodge_cd <= 0.0, 1500)
	Input.action_press("move_up")
	await _frames(2)
	var y: float = fern.pos.y
	_key(KEY_SHIFT)
	await _frames(3)
	check_eq(fern.state, "dodge", "Shift dodges")
	Input.action_release("move_up")
	await _until(func() -> bool: return fern.state != "dodge", 1500)
	check(fern.pos.y < y - 10.0, "up")
	# R: everyone back.
	_key(KEY_R)
	await _frames(2)
	check_eq(fern.pos, fern.home, "R: Fern back at her start")
	check_eq(dummy.health, dummy.max_health(), "R: the dummy at full")
	# L: labels off and on.
	_key(KEY_L)
	await _frames(2)
	check(not sb.labels["dummy"].visible and not sb.labels["fern"].visible, "L hides the labels")
	_key(KEY_L)
	await _frames(2)
	check(sb.labels["dummy"].visible, "and shows them")
	check(sb.help.visible, "the key help shows on a PC")
	check(not sb.touch.visible, "no touch controls on a PC")
	await _check_view_pixels(app, "combat_desktop")
	# Esc: back to scene select (title behind).
	_key(KEY_ESCAPE)
	await _frames(3)
	check(app.sandbox == null, "Esc closes the sandbox")
	check(app.title != null and app.scene_select.is_open, "back to scene select")
	_close(app)


func test_touch_controls_and_fighter_buttons_on_a_phone() -> void:
	var app: Control = await _sandbox(TARGET_PHONE)
	var sb: Control = app.sandbox
	var fern = sb.combat.player()
	var dummy = sb.combat.fighter("dummy")
	var tc: Control = sb.touch
	# Joystick: thumb down on the left, push right.
	var start: Vector2 = tc.stick_rest
	_touch(app, 0, start, true)
	_drag(app, 0, start + Vector2(tc.stick_radius * 0.6, 0))
	await _until(func() -> bool: return dummy.pos.x - fern.pos.x <= 16.0, 4000)
	_touch(app, 0, start + Vector2(tc.stick_radius * 0.6, 0), false)
	await _frames(10)
	check(dummy.pos.x - fern.pos.x <= 17.0, "the stick walks Fern to the dummy")
	check(tc.ready_swipe, "the swipe button is lit (meter full)")
	var hp: int = dummy.health
	await _press(app, 1, tc.button_center)
	await _until(func() -> bool: return dummy.health < hp, 1500)
	check(dummy.health < hp, "the paw button swipes")
	check(not tc.ready_swipe, "and dims while the meter refills")
	await _shot(app, "combat_phone_hit")
	await _until(func() -> bool: return fern.can_act(), 1000)
	var x: float = fern.pos.x
	await _press(app, 2, tc.crouch_center)
	await _frames(2)
	check_eq(fern.state, "dodge", "the Dodge button dodges")
	await _frames(1)
	check(not tc.ready_dodge or fern.state == "dodge", "Dodge dims")
	await _until(func() -> bool: return fern.state != "dodge", 1500)
	check(fern.pos.x < x, "hopped back")
	# The fox in, the dummy out: labels show the fox's state.
	await _tap_button(app, _center(sb.buttons["fighter_fox"]))
	await _frames(2)
	check(sb.combat.is_enabled("fox"), "the fox is in")
	check(sb.fighter_views["fox"].visible, "drawn")
	check(sb.labels["fox"].visible and sb.labels["fox"].text.contains("IDLE"), "its label shows its state (%s)" % sb.labels["fox"].text)
	check(sb.buttons["fighter_fox"].button_pressed, "its button is lit (in)")
	check(sb.buttons["labels"].button_pressed, "Labels is lit (on)")
	await _tap_button(app, _center(sb.buttons["fighter_dummy"]))
	await _tap_button(app, _center(sb.buttons["fighter_wick"]))
	await _frames(2)
	check(not sb.combat.is_enabled("dummy") and not sb.fighter_views["dummy"].visible, "the dummy is out")
	check(sb.combat.is_enabled("wick") and sb.fighter_views["wick"].visible, "Wick is in")
	check_eq(fern.pos, fern.home, "switching resets the fight")
	await _shot(app, "combat_phone_roster")
	# Reset and Labels by touch.
	fern.health = 20
	await _tap_button(app, _center(sb.buttons["reset"]))
	check_eq(fern.health, fern.max_health(), "Reset")
	await _tap_button(app, _center(sb.buttons["labels"]))
	check(not sb.labels["fox"].visible, "Labels toggles them")
	check(not sb.buttons["labels"].button_pressed, "and goes dark")
	await _tap_button(app, _center(sb.buttons["back"]))
	await _frames(3)
	check(app.sandbox == null and app.scene_select.is_open, "Back: scene select")
	_close(app)


func test_small_phone_layout() -> void:
	var app: Control = await _sandbox(SMALL_PHONE)
	var sb: Control = app.sandbox
	var rects: Array[Rect2] = []
	for id: String in sb.buttons:
		var b: Button = sb.buttons[id]
		var r := Rect2(b.position, b.size)
		check(app.metrics.safe_rect.encloses(r), "%s inside the safe area" % id)
		for o in rects:
			check(not o.intersects(r), "%s doesn't overlap another button (%s vs %s)" % [id, r, o])
		rects.append(r)
		check(not r.intersects(sb.touch.button_rect()) and not r.intersects(sb.touch.crouch_rect()), "%s clear of the swipe / dodge buttons" % id)
	await _shot(app, "combat_small_phone")
	_close(app)


func test_gamepad_swipes_and_dodges() -> void:
	var app: Control = await _sandbox(DESKTOP)
	var sb: Control = app.sandbox
	var fern = sb.combat.player()
	var dummy = sb.combat.fighter("dummy")
	fern.pos = dummy.pos - Vector2(16, 0)
	var hp: int = dummy.health
	_pad(JOY_BUTTON_X)
	await _until(func() -> bool: return dummy.health < hp, 1500)
	check(dummy.health < hp, "West swipes")
	await _until(func() -> bool: return fern.can_act(), 1000)
	_pad(JOY_BUTTON_A)
	await _frames(2)
	check_eq(fern.state, "dodge", "South dodges")
	_close(app)


func test_inspector_numbers_change_the_fight() -> void:
	var app: Control = await _sandbox(DESKTOP)
	var sb: Control = app.sandbox
	var fv: Node2D = sb.fighter_views["fern"]
	var names := fv.get_property_list().map(func(p: Dictionary) -> String: return p["name"])
	for k in ["max_health", "move_speed", "swipe_damage", "windup_s", "active_s", "recover_s", "meter_refill_s", "dodge_px", "iframes_to_s", "dodge_cooldown_s", "knockback_px", "hitstun_s", "invuln_s"]:
		check(names.has(k), "Fern's node exports %s" % k)
	fv.set("swipe_damage", 42)
	check_eq(int(sb.combat.player().stat("swipe_damage")), 42, "setting it changes the fighter")
	check_eq(int(fv.get("swipe_damage")), 42, "and reads back")
	fv.set("hurtbox", Vector2(30, 10))
	check_eq(sb.combat.player().hurtbox().size, Vector2(30, 10), "vectors too")
	var fern = sb.combat.player()
	var dummy = sb.combat.fighter("dummy")
	fern.pos = dummy.pos - Vector2(16, 0)
	var hp: int = dummy.health
	_key(KEY_J)
	await _until(func() -> bool: return dummy.health < hp, 1500)
	check_eq(hp - dummy.health, 42, "the new number hits")
	_close(app)


# --- helpers


func _s(key: String) -> String:
	return str(strings[key])


func _center(c: Control) -> Vector2:
	return c.position + c.size / 2.0


## The app on its title screen.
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


## The app with the sandbox open (as scene select would).
func _sandbox(cfg_: Array) -> Control:
	var app: Control = await _app(cfg_)
	app.open_screen("combat_sandbox")
	await _frames(3)
	return app


func _close(app: Control) -> void:
	tree.root.remove_child(app)
	app.free()


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _until(cond: Callable, ms: int = 3000) -> void:
	var until := Time.get_ticks_msec() + ms
	while not cond.call() and Time.get_ticks_msec() < until:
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


func _press(app: Control, index: int, ui_pos: Vector2) -> void:
	_touch(app, index, ui_pos, true)
	await tree.process_frame
	_touch(app, index, ui_pos, false)
	await tree.process_frame


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		tree.root.push_input(ev)


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = pressed
		tree.root.push_input(ev)


func _shot(app: Control, name: String) -> void:
	if shots_dir == "" or is_headless():
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = tree.root.get_texture().get_image()
	var path := shots_dir.path_join("%s.png" % name)
	img.save_png(path)
	print("     shot: ", path)


## The arena on screen must be the SubViewport image scaled by exactly k.
func _check_view_pixels(app: Control, name: String) -> void:
	if is_headless():
		return
	var sb: Control = app.sandbox
	sb.paused = true
	sb.touch.visible = false
	sb.hud.visible = false
	sb.help.visible = false
	for id: String in sb.labels:
		sb.labels[id].visible = false
	for id: String in sb.buttons:
		sb.buttons[id].visible = false
	for n in sb.numbers:
		n["label"].visible = false
	app.volume_button.visible = false
	app.fullscreen_button.visible = false
	app.hud.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var src: Image = sb.viewport.get_texture().get_image()
	var shot: Image = tree.root.get_texture().get_image()
	var k: int = sb.view_scale
	var origin := Vector2i((sb.view_rect.position * app.metrics.px_per_unit).round())
	var bad := 0
	var checked := 0
	for y in range(0, src.get_height(), 3):
		for x in range(0, src.get_width(), 3):
			var c := src.get_pixel(x, y)
			for corner in [Vector2i(0, 0), Vector2i(k - 1, k - 1)]:
				var sp: Vector2i = origin + Vector2i(x, y) * k + corner
				if sp.x < 0 or sp.y < 0 or sp.x >= shot.get_width() or sp.y >= shot.get_height():
					continue
				checked += 1
				var s := shot.get_pixelv(sp)
				if absf(s.r - c.r) > 0.02 or absf(s.g - c.g) > 0.02 or absf(s.b - c.b) > 0.02:
					bad += 1
	check(checked > 1000, "%s: pixels checked" % name)
	check_eq(bad, 0, "%s: device pixels that don't match their world pixel (k=%d)" % [name, k])
	sb.paused = false
	sb.hud.visible = true
	for id: String in sb.buttons:
		sb.buttons[id].visible = true
