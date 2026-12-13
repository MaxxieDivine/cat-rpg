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
## - pixels: the arena on screen is the SubViewport at exactly k;
## - Part B, the fox: by keyboard, dodge the bite at the end of its tell and
##   swipe in the opening until it flees (its label shows every state), the
##   end panel, Enter = Again; by touch on a phone, lose: Fern backs off with
##   her line, the panel in the safe area, Again, Back to scene select; by
##   gamepad, South = Again, East = Back;
## - Part C, Wick: in by default, his label goes from ENGAGE to SWIPE as he
##   joins the fight, a lucky hit pops the interrupt word over the fox; with
##   the fox switched out by touch he follows Fern (FOLLOW).
## - Part D, the specials: by keyboard against the dummy, U with an empty
##   gauge does nothing but flash the gauge and pop "Gauge not full"; with a
##   full gauge U rakes and I pounces (names pop, the gauge goes down); pad
##   Y rakes; the cut-in hook shows the special's name mid-screen while the
##   fight is frozen; by touch on a phone, the Rake / Pounce buttons above
##   Dodge and the paw, dim with an empty gauge, lit with a segment, Pounce
##   leaps at the fox; on a small phone they fit the safe area and overlap
##   nothing.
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
	for a in ["move_left", "move_right", "move_up", "move_down", "swipe", "dodge", "run"]:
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
	var roster: Array = JsonData.load_dict("res://data/combat.json")["fighters"]
	for spec: Dictionary in roster:
		var fid: String = spec["id"]
		check_eq(sb.combat.is_enabled(fid), bool(spec.get("enabled", true)), "%s in / out as the data says" % fid)
		check_eq(sb.fighter_views[fid].visible, bool(spec.get("enabled", true)), "%s drawn only if in" % fid)
	check(sb.combat.is_enabled("fox") and not sb.combat.is_enabled("dummy"), "the fox fight by default (Part B)")
	check(sb.combat.is_enabled("wick") and sb.fighter_views["wick"].visible, "with Wick beside Fern (Part C)")
	check(sb.touch.visible and sb.touch.mode == "combat", "combat touch controls")
	check(not sb.world_view.player.visible, "the overworld Fern is hidden")
	check(sb.labels["fox"].visible, "labels on")
	check(sb.labels["fox"].text.contains("%d/%d" % [sb.combat.fighter("fox").health, sb.combat.fighter("fox").max_health()]), "the fox's label shows its health")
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
	check(sb.labels["fox"].visible and sb.labels["fox"].text.contains(sb.combat.fighter("fox").ai_state) and sb.combat.fighter("fox").ai_state != "", "its label shows its state (%s)" % sb.labels["fox"].text)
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
		for slot in [1, 2]:
			check(not r.intersects(sb.touch.special_rect(slot)), "%s clear of special %d's button" % [id, slot])
	var specials: Array[Rect2] = [sb.touch.special_rect(1), sb.touch.special_rect(2)]
	for slot in [1, 2]:
		var sr: Rect2 = specials[slot - 1]
		check(sb.touch.special_shown(slot), "special %d's button shows" % slot)
		check(app.metrics.safe_rect.encloses(sr), "special %d's button inside the safe area" % slot)
		check(sr.size.x >= 48.0, "special %d's button is a 48-unit target" % slot)
		for o in [sb.touch.button_rect(), sb.touch.crouch_rect()]:
			check(not sr.intersects(o), "special %d's button clear of swipe / dodge" % slot)
	check(not specials[0].intersects(specials[1]), "the two special buttons apart")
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


# --- Part B: the fox


## The fox's label as it goes (the states seen, in order, no repeats).
func _watch_label(sb: Control, seen: Array) -> void:
	var fox = sb.combat.fighter("fox")
	var l: Label = sb.labels["fox"]
	if l.visible and fox.ai_state != "" and l.text.contains(fox.ai_state) and (seen.is_empty() or seen[-1] != fox.ai_state):
		seen.append(fox.ai_state)


func test_keyboard_dodge_the_bite_swipe_the_opening_and_win() -> void:
	var app: Control = await _sandbox(DESKTOP, true)
	var sb: Control = app.sandbox
	var fern = sb.combat.player()
	var fox = sb.combat.fighter("fox")
	check(sb.fighter_views["fox"].cat != null, "the fox is drawn with its sheets")
	# One more full swipe sends it running.
	fox.health = int(floorf(fox.max_health() * fox.fstat("flee_below"))) + 4
	var seen: Array = []
	var dodged := false
	var tell_shook := false
	var until := Time.get_ticks_msec() + 20000
	while not sb.combat.is_over() and Time.get_ticks_msec() < until:
		_watch_label(sb, seen)
		var to: Vector2 = fox.pos - fern.pos
		if fox.state == "windup":
			if sb.fighter_views["fox"].shake() != 0.0:
				tell_shook = true
			if fox.state_t > fox.fstat("windup_s") - 0.1 and fern.can_act():
				Input.action_release("move_right")
				Input.action_release("move_left")
				_key(KEY_K)
				dodged = true
		elif fox.ai_state == "RECOVER" and dodged:
			var right := to.x > 0.0
			if absf(to.x) > 20.0:
				Input.action_press("move_right" if right else "move_left")
			else:
				Input.action_release("move_right")
				Input.action_release("move_left")
				if fern.meter_full() and fern.can_act():
					_key(KEY_J)
		else:
			Input.action_release("move_right")
			Input.action_release("move_left")
		await tree.process_frame
	Input.action_release("move_right")
	Input.action_release("move_left")
	_watch_label(sb, seen)
	check_eq(sb.combat.outcome, "win", "won by dodging and swiping in the opening (states %s)" % [seen])
	check_eq(fern.health, fern.max_health(), "without being bitten")
	for st in ["CHASE", "WINDUP", "BITE", "RECOVER", "FLEE"]:
		check(seen.has(st), "the label showed %s" % st)
	check(seen.find("WINDUP") < seen.find("BITE") and seen.find("BITE") < seen.find("RECOVER"), "tell, bite, opening in order")
	check(tell_shook, "the tell shakes before the bite")
	check(not sb.end_panel_open(), "no panel at once")
	await _until(func() -> bool: return fox.gone, 4000)
	check(fox.gone and not sb.fighter_views["fox"].visible, "the fox ran off the edge and is gone")
	check(not sb.labels["fox"].visible, "its label too")
	await _until(func() -> bool: return sb.end_panel_open(), 3000)
	check(sb.end_panel_open(), "the end panel")
	check_eq(sb.end_title.text, _s("combat.win"), "it says you won")
	check(not sb.touch.visible, "no touch controls behind it")
	await _shot(app, "combat_fox_win_desktop")
	_key(KEY_J)
	await _frames(2)
	check(sb.combat.is_over() and sb.end_panel_open(), "J (swipe) doesn't press Again by accident")
	_key(KEY_ENTER)
	await _frames(2)
	check(not sb.end_panel_open(), "Enter: Again")
	check_eq(sb.combat.outcome, "", "a new fight")
	check(not fox.gone and fox.health == fox.max_health(), "the fox is back at full")
	_close(app)


func test_touch_lose_back_off_and_back_on_a_phone() -> void:
	var app: Control = await _sandbox(TARGET_PHONE, true)
	var sb: Control = app.sandbox
	var fern = sb.combat.player()
	var fox = sb.combat.fighter("fox")
	fern.health = 1
	await _until(func() -> bool: return sb.combat.is_over(), 10000)
	check_eq(sb.combat.outcome, "lose", "bitten at 1 health: lost")
	check(fern.is_down(), "Fern is down, not dead")
	check(sb.say_label.visible and sb.say_label.text == _s("combat.retreat_line"), "she says she backs off")
	var d0: float = fern.pos.distance_to(fox.pos)
	await _until(func() -> bool: return sb.end_panel_open(), 3000)
	check(fern.pos.distance_to(fox.pos) > d0 + 4.0, "and backs away from the fox")
	check(sb.end_panel_open(), "the end panel")
	check_eq(sb.end_title.text, GameStrings_text("combat.lose", {"name": sb.display_name("fern")}), "it says she backed off")
	check(not sb.touch.visible, "touch controls hidden behind it")
	var panel := Rect2(sb.end_panel.position, sb.end_panel.size)
	check(app.metrics.safe_rect.encloses(panel), "the panel is in the safe area")
	for which in ["again", "back"]:
		var b: Button = sb.end_buttons[which]
		check(b.size.x >= 48.0 and b.size.y >= 48.0, "%s is thumb-sized" % which)
	await _shot(app, "combat_fox_lose_phone")
	# Again by touch, lose again, then Back.
	await _tap_button(app, _center_global(sb.end_buttons["again"]))
	await _frames(2)
	check(not sb.end_panel_open() and sb.combat.outcome == "", "Again resets")
	check(sb.touch.visible, "touch controls back")
	check(not sb.say_label.visible, "the line is gone")
	fern.health = 1
	await _until(func() -> bool: return sb.end_panel_open(), 12000)
	await _tap_button(app, _center_global(sb.end_buttons["back"]))
	await _frames(3)
	check(app.sandbox == null, "Back closes the sandbox")
	check(app.scene_select != null and app.scene_select.is_open, "to scene select")
	_close(app)


func test_gamepad_again_and_back_on_the_end_panel() -> void:
	var app: Control = await _sandbox(DESKTOP, true)
	var sb: Control = app.sandbox
	sb.combat.player().health = 1
	await _until(func() -> bool: return sb.end_panel_open(), 12000)
	check(sb.end_panel_open(), "lost: the panel")
	_pad(JOY_BUTTON_A)
	await _frames(2)
	check(not sb.end_panel_open() and sb.combat.outcome == "", "South: Again")
	sb.combat.player().health = 1
	await _until(func() -> bool: return sb.end_panel_open(), 12000)
	_pad(JOY_BUTTON_B)
	await _frames(3)
	check(app.sandbox == null, "East: Back")
	_close(app)


func test_wick_joins_the_fight_and_follows_with_the_fox_out() -> void:
	var app: Control = await _app(TARGET_PHONE)
	app.open_screen("combat_sandbox")
	await _frames(3)
	var sb: Control = app.sandbox
	var c = sb.combat
	var wick = c.fighter("wick")
	var fox = c.fighter("fox")
	check(c.is_enabled("wick") and sb.buttons["fighter_wick"].button_pressed, "Wick is in, his button lit")
	# Every hit of his interrupts, so the word shows quickly.
	wick.stats["interrupt_chance"] = 1.0
	var seen: Array = []
	var flinch := false
	var until := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < until and not (flinch and seen.has("SWIPE")):
		var l: Label = sb.labels["wick"]
		if l.visible and wick.ai_state != "" and l.text.contains(wick.ai_state) and (seen.is_empty() or seen[-1] != wick.ai_state):
			seen.append(wick.ai_state)
		for n in sb.numbers:
			if n["label"].text == _s("combat.interrupt"):
				flinch = true
		if seen.has("SWIPE") and not flinch and fox.health < fox.max_health() * 0.5:
			break
		await tree.process_frame
	check(seen.has("ENGAGE") and seen.has("SWIPE"), "his label shows him joining in and swiping (%s)" % [seen])
	check(fox.last_hit_by != "", "the fox has been hit")
	check(flinch, "a hit in the fox's wind-up pops '%s'" % _s("combat.interrupt"))
	await _shot(app, "combat_wick_phone")
	# The fox out: Wick follows Fern.
	await _tap_button(app, _center(sb.buttons["fighter_fox"]))
	await _frames(2)
	check(not c.is_enabled("fox"), "the fox is out")
	await _until(func() -> bool: return wick.ai_state == "FOLLOW", 2000)
	check_eq(wick.ai_state, "FOLLOW", "Wick follows")
	check(sb.labels["wick"].text.contains("FOLLOW"), "his label says so")
	_close(app)


func test_keyboard_specials_on_the_dummy() -> void:
	var app: Control = await _sandbox(DESKTOP)
	var sb: Control = app.sandbox
	var c = sb.combat
	var fern = c.player()
	var dummy = c.fighter("dummy")
	Input.action_press("move_right")
	await _until(func() -> bool: return dummy.pos.x - fern.pos.x <= 16.0, 4000)
	Input.action_release("move_right")
	await _frames(10)
	# Empty gauge: U does nothing but say why.
	c.gauge = 0.0
	var hp: int = dummy.health
	_key(KEY_U)
	await _frames(2)
	check(not fern.is_special(), "U with an empty gauge: no rake")
	check(sb.denied_t > 0.0, "the gauge bar flashes")
	var words: Array = sb.numbers.map(func(n: Dictionary) -> String: return n["label"].text)
	check(words.has(_s("combat.no_gauge")), "and '%s' pops over Fern (%s)" % [_s("combat.no_gauge"), words])
	check_eq(dummy.health, hp, "the dummy untouched")
	await _shot(app, "combat_desktop_no_gauge")
	# Fill it: U rakes.
	c.gauge = 2.0
	await _until(func() -> bool: return fern.can_act(), 1000)
	_key(KEY_U)
	await _frames(2)
	check_eq(fern.state, "rake", "U rakes")
	check_near(c.gauge, 1.0, 0.02, "one segment spent")
	words = sb.numbers.map(func(n: Dictionary) -> String: return n["label"].text)
	check(words.has(_s("combat.special_rake") + "!"), "its name pops (%s)" % [words])
	await _frames(20)
	await _shot(app, "combat_desktop_rake")
	await _until(func() -> bool: return fern.state != "rake", 2000)
	check(hp - dummy.health >= int(fern.stat("rake_damage")) * int(fern.stat("rake_hits")), "the dummy took every strike (%d)" % (hp - dummy.health))
	check(sb.stats().has("gauge"), "catRpgStats.combat has the gauge")
	# I pounces (at the dummy: step back first).
	Input.action_press("move_left")
	await _until(func() -> bool: return dummy.pos.x - fern.pos.x >= 60.0, 3000)
	Input.action_release("move_left")
	await _until(func() -> bool: return fern.can_act(), 1000)
	var x: float = fern.pos.x
	_key(KEY_I)
	await _frames(2)
	check_eq(fern.state, "pounce", "I pounces")
	await _frames(10)
	await _shot(app, "combat_desktop_pounce")
	await _until(func() -> bool: return fern.state != "pounce", 2000)
	check(fern.pos.x > x + 10.0, "leapt at the dummy (%s -> %s)" % [x, fern.pos.x])
	check(c.gauge < 0.1, "the gauge is spent")
	# Pad Y: special 1.
	c.gauge = 1.0
	await _until(func() -> bool: return fern.can_act(), 1500)
	_pad(JOY_BUTTON_Y)
	await _frames(2)
	check_eq(fern.state, "rake", "pad Y rakes")
	check(sb.help.text.contains("U") and sb.help.text.contains("I"), "the key help names U and I")
	_close(app)


func test_the_cut_in_hook_shows_the_name_while_frozen() -> void:
	var app: Control = await _sandbox(DESKTOP)
	var sb: Control = app.sandbox
	var c = sb.combat
	c.data["cutin_s"] = 0.4
	c.gauge = 1.0
	_key(KEY_I)
	await _frames(2)
	check(c.is_frozen(), "the fight freezes for the cut-in")
	check(sb.cutin_label.visible and sb.cutin_label.text == _s("combat.special_pounce"), "its name shows mid-screen (%s)" % sb.cutin_label.text)
	check(app.metrics.safe_rect.encloses(Rect2(sb.cutin_label.position, sb.cutin_label.size)), "inside the safe area")
	await _shot(app, "combat_desktop_cutin")
	await _until(func() -> bool: return not c.is_frozen(), 2000)
	await _frames(2)
	check(not sb.cutin_label.visible, "and goes once it's over")
	check(c.player().state in ["pounce", "land"], "then she pounces")
	_close(app)


func test_touch_special_buttons_on_a_phone() -> void:
	var app: Control = await _sandbox(TARGET_PHONE, true)
	var sb: Control = app.sandbox
	var c = sb.combat
	var tc: Control = sb.touch
	var fern = c.player()
	var fox = c.fighter("fox")
	await _frames(2)
	check(tc.special_shown(1) and tc.special_shown(2), "Rake and Pounce buttons show")
	check_eq(tc.special_labels, [_s("combat.special_short_rake"), _s("combat.special_short_pounce")] as Array[String], "labelled")
	check(tc.special_rect(1).get_center().x < tc.special_rect(2).get_center().x, "Rake above Dodge, Pounce above the paw")
	c.gauge = 0.0
	await _frames(2)
	check(not tc.ready_special, "dim with an empty gauge")
	await _press(app, 3, tc.special_rect(1).get_center())
	await _frames(1)
	check(not fern.is_special() and sb.denied_t > 0.0, "a tap says why and does nothing")
	await _shot(app, "combat_phone_specials_dim")
	c.gauge = 1.0
	await _frames(2)
	check(tc.ready_special, "lit with a segment")
	await _shot(app, "combat_phone_specials_lit")
	var d0: float = fern.pos.distance_to(fox.pos)
	await _press(app, 4, tc.special_rect(2).get_center())
	check(fern.state == "pounce" or fern.state == "land", "Pounce leaps (%s)" % fern.state)
	await _frames(8)
	await _shot(app, "combat_phone_pounce")
	await _until(func() -> bool: return fern.state != "pounce", 2000)
	check(fern.pos.distance_to(fox.pos) < d0, "at the fox (%.0f -> %.0f px)" % [d0, fern.pos.distance_to(fox.pos)])
	check(not tc.ready_special, "the buttons dim again")
	_close(app)


static func GameStrings_text(key: String, vars: Dictionary) -> String:
	return preload("res://scripts/core/game_strings.gd").text(key, vars)


func _center_global(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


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


## The app with the sandbox open (as scene select would), set up as in
## Part A: Fern and the dummy, the fox out (unless `fox`).
func _sandbox(cfg_: Array, fox := false) -> Control:
	var app: Control = await _app(cfg_)
	app.open_screen("combat_sandbox")
	await _frames(3)
	var c = app.sandbox.combat
	c.enabled["dummy"] = not fox
	c.enabled["fox"] = fox
	c.enabled["wick"] = false
	app.sandbox._refresh_buttons()
	app.sandbox.reset()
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
