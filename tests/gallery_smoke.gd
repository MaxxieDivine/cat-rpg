extends "res://tests/test_base.gd"
## The gallery in the real app:
## - by touch on a phone: title -> Scene select -> Gallery; no game starts;
##   a tile per outdoor area (thumb-sized, in the safe area, clear of the
##   corner buttons, none overlapping); a tap on Hunting Grounds starts a
##   game standing there with the Gallery button in the top right half; the
##   button brings the gallery back (the game is dropped); Back -> scene
##   select on the title;
## - cats by touch: the Cats tab shows every named cat (pages if needed),
##   a tap opens the cat's page (name, animations, portrait or "No painting
##   yet", Hear voice plays blips), Next / Previous flip through the cats,
##   Back returns to the tiles on that cat's page;
## - keyboard on a desktop: Enter on the focused tile visits it, Esc on the
##   cat page closes it, Esc on the tiles goes back to scene select;
## - gamepad: East goes back;
## - small phone: every tile fits and nothing overlaps;
## - animations by touch: the Animations tab shows each new animation beside
##   the ones it takes frames from (a stage each, side by side in the safe
##   area, crisp), all playing; Next / Previous flip through them; Slow
##   slows them; on a small phone too;
## - animation requests by touch: a page per request before those, versions
##   A, B, C side by side, all playing, a thumb-sized Pick button under
##   each; a pick is outlined, copied and worded for Claude, can be changed,
##   and is still there on coming back; the live file's list replaces the
##   build's while the gallery is open; on a small phone too;
## - with a display: each area tile gets a real drawing of its area, and
##   cats are drawn at whole device pixels per art pixel.
## With a display (--shots=<dir>) it saves screenshots (gallery_*).

const ScreenMetrics := preload("res://scripts/view/screen_metrics.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GalleryData := preload("res://scripts/core/gallery.gd")
const AnimRequests := preload("res://scripts/core/anim_requests.gd")
const GalleryView := preload("res://scripts/view/gallery.gd")
const TEST_PICKS := "user://test_gallery_picks.json"
const MAIN_SCENE := "res://scenes/app.tscn"

const TARGET_PHONE := ["target_phone", Vector2i(923, 411), 2.625, [0.0, 0.0, 0.0, 30.0], true]
const SMALL_PHONE := ["small_phone", Vector2i(667, 375), 2.0, [0.0, 0.0, 0.0, 0.0], true]
const DESKTOP := ["desktop", Vector2i(1280, 720), 1.0, [0.0, 0.0, 0.0, 0.0], false]


func before_each() -> void:
	GalleryView.last_tab = "areas"
	GalleryView.last_page = {"areas": 0, "cats": 0, "anims": 0}
	# No open requests unless a test puts some in.
	AnimRequests.reset()
	AnimRequests.use_live("{\"requests\": []}")
	AnimRequests.picks_path = TEST_PICKS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PICKS))


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PICKS))
	AnimRequests.picks_path = "user://anim_picks.json"
	AnimRequests.reset()
	ScreenMetrics.override_dpr = 0.0
	ScreenMetrics.override_insets_css = []
	ScreenMetrics.override_touch = -1
	ScreenMetrics.override_fullscreen = -1
	ScreenMetrics.fullscreen_requests = 0
	Settings.reset()


func test_areas_by_touch_visit_and_come_back() -> void:
	var app: Control = await _app(TARGET_PHONE)
	await _tap_button(app, _center(app.scene_button))
	check(app.scene_select.is_open, "scene select open")
	var b: Button = app.scene_select.get_node_or_null("Screen_gallery")
	check(b != null and b.text == "Gallery", "a 'Gallery' button in scene select")
	if b == null:
		_close(app)
		return
	await _tap_button(app, _center(b))
	await _frames(3)
	var g: Control = app.gallery
	check(g != null, "the gallery opened")
	check(app.game == null and app.title == null, "no game, no title")
	check(not app.scene_select.is_open, "menu closed")
	if g == null:
		_close(app)
		return
	check_eq(g.tab, "areas", "areas first")
	var expected: Array = GalleryData.new().areas().map(func(a: Dictionary) -> String: return a["id"])
	check_eq(g.stats()["tiles"], expected, "a tile per outdoor area, in walking order, on one page")
	_check_tiles(app, g, "phone areas")
	for t: Button in g.tiles:
		check((t.get_node("Picture") as TextureRect).texture != null, "%s shows a picture" % t.name)
	await _wait_thumbs(g)
	await _shot(app, "gallery_phone_areas")

	var tile := _tile(g, "hunting_grounds")
	check(tile != null, "a Hunting Grounds tile")
	if tile == null:
		_close(app)
		return
	check_eq((tile.get_node("Name") as Label).text, "Hunting Grounds", "named as in its layout")
	await _tap_button(app, _center(tile))
	await _frames(3)
	check(app.gallery == null, "the gallery made way")
	check(app.game != null, "a game started")
	if app.game == null:
		_close(app)
		return
	check_eq(Player.area(), "hunting_grounds", "standing in the Hunting Grounds")
	check_eq(app.game.world.id, "hunting_grounds", "its world is loaded")
	check(GameState.state.flags.is_empty() or not GameState.state.flags.values().has(true), "no story flags set")
	var gb: Button = app.gallery_button
	check(gb.visible, "the Gallery button shows")
	check(gb.size.y >= 48.0 and gb.size.x >= 48.0, "thumb-sized")
	check(app.metrics.safe_rect.encloses(Rect2(gb.position, gb.size)), "in the safe area")
	check(gb.position.x >= app.metrics.safe_rect.get_center().x, "in the right half (the joystick's half stays free)")
	check(not Rect2(gb.position, gb.size).intersects(Rect2(app.volume_button.position, Vector2(48, 48))), "clear of the volume button")
	await _shot(app, "gallery_phone_visit")
	await _tap_button(app, _center(gb))
	await _frames(3)
	check(app.game == null, "the game is dropped")
	check(app.gallery != null, "back in the gallery")
	if app.gallery == null:
		_close(app)
		return
	check(not app.gallery_button.visible, "no Gallery button in the gallery")
	check_eq(app.gallery.tab, "areas", "still on the areas")
	await _tap_button(app, _center(app.gallery.back_button))
	await _frames(2)
	check(app.gallery == null, "Back closes the gallery")
	check(app.title != null and app.scene_select.is_open, "the title with scene select open")
	_close(app)


func test_cats_by_touch_page_voice_flip_and_back() -> void:
	var app: Control = await _gallery(TARGET_PHONE)
	var g: Control = app.gallery
	await _tap_button(app, _center(g.tab_buttons["cats"]))
	await _frames(2)
	check_eq(g.tab, "cats", "the cats tab")
	var cats := GalleryData.new().cats()
	var shown: Array = []
	for p in g.pages:
		g.show_page(p)
		await _frames(1)
		_check_tiles(app, g, "phone cats page %d" % p)
		shown.append_array(g.stats()["tiles"])
	check_eq(shown, cats.map(func(c: Dictionary) -> String: return c["id"]), "every named cat across the pages")
	g.show_page(0)
	await _frames(2)
	_check_crisp_cats(app, g)
	await _shot(app, "gallery_phone_cats")
	# Find Violet's page with Next, by touch.
	var violet := cats.map(func(c: Dictionary) -> String: return c["id"]).find("violet")
	while _tile(g, "violet") == null and g.page < g.pages - 1:
		check(g.next_button.visible, "Next shows when there are more")
		await _tap_button(app, _center(g.next_button))
		await _frames(1)
	var tile := _tile(g, "violet")
	check(tile != null, "Violet has a tile")
	if tile == null:
		_close(app)
		return
	await _tap_button(app, _center(tile))
	await _frames(2)
	check_eq(g.cat_index, violet, "Violet's page")
	check(g.cat_page.visible, "the cat page shows")
	check(g.tiles.is_empty(), "the tiles make way")
	check_eq(g.cat_name.text, "Violet", "her name")
	check(g.portrait_note.visible and g.portrait.texture == null, "no painting yet: says so")
	var anims: Array = cats[violet]["anims"]
	check_eq(g.anim_buttons.size(), anims.size(), "a button per animation")
	for ab: Button in g.anim_buttons + [g.voice_button, g.cat_prev, g.cat_next]:
		check(ab.size.y >= 48.0, "%s thumb-sized" % ab.name)
		check(app.metrics.safe_rect.encloses(Rect2(ab.get_global_rect().position, ab.size)), "%s in the safe area" % ab.name)
	var meow: Button = g.cat_page.get_node_or_null("Anim_meow")
	check(meow != null, "a Meow button")
	if meow != null:
		await _tap_button(app, _center_global(meow))
		await _frames(2)
		check_eq(g.cat_big.anim, "meow", "Meow plays")
	var before: int = g.voice.blips_played
	await _tap_button(app, _center_global(g.voice_button))
	await _until(func() -> bool: return g.voice.blips_played >= before + GalleryView.VOICE_BLIPS, 3000)
	check_eq(g.voice.blips_played - before, GalleryView.VOICE_BLIPS, "Hear voice blips")
	await _shot(app, "gallery_phone_cat_page")
	await _tap_button(app, _center_global(g.cat_next))
	await _frames(2)
	check_eq(g.cat_index, (violet + 1) % cats.size(), "Next: the next cat")
	await _tap_button(app, _center_global(g.cat_prev))
	await _tap_button(app, _center_global(g.cat_prev))
	await _frames(2)
	check_eq(g.cat_index, posmod(violet - 1, cats.size()), "Previous twice: the one before")
	# Fern has a real portrait.
	g.open_cat(0)
	await _frames(2)
	check(g.portrait.texture != null and not g.portrait_note.visible, "Fern's portrait shows")
	check_eq(g.cat_name.text, GameState.get_player_name(), "Fern by the player's name")
	await _tap_button(app, _center(g.back_button))
	await _frames(2)
	check(g.cat_index == -1 and not g.cat_page.visible, "Back closes the cat page")
	check(_tile(g, "fern") != null, "on the page with Fern's tile")
	check(app.gallery != null, "still in the gallery")
	_close(app)


func test_keyboard_visit_and_escape() -> void:
	var app: Control = await _gallery(DESKTOP)
	var g: Control = app.gallery
	_check_tiles(app, g, "desktop areas")
	await _frames(2)
	check(not g.tiles.is_empty() and g.tiles[0].has_focus(), "the first tile has the focus")
	await _key(KEY_ENTER)
	await _frames(3)
	check(app.game != null, "Enter visits the area")
	check_eq(Player.area(), GalleryData.new().areas()[0]["id"], "the first area (camp)")
	check(app.gallery_button.visible, "the Gallery button shows")
	await _shot(app, "gallery_desktop_visit")
	app.open_screen("gallery")
	await _frames(2)
	g = app.gallery
	g.show_tab("cats")
	g.open_cat(1)
	await _frames(1)
	await _key(KEY_ESCAPE)
	await _frames(1)
	check(app.gallery != null and g.cat_index == -1, "Esc closes the cat page only")
	check_eq(g.tab, "cats", "on the cats")
	await _key(KEY_ESCAPE)
	await _frames(2)
	check(app.gallery == null and app.scene_select.is_open, "Esc again: scene select")
	_close(app)


func test_gamepad_east_goes_back() -> void:
	var app: Control = await _gallery(DESKTOP)
	await _pad(JOY_BUTTON_B)
	await _frames(2)
	check(app.gallery == null and app.scene_select.is_open, "East: scene select")
	_close(app)


func test_small_phone_tiles_fit() -> void:
	var app: Control = await _gallery(SMALL_PHONE)
	var g: Control = app.gallery
	_check_tiles(app, g, "small phone areas")
	g.show_tab("cats")
	await _frames(1)
	_check_tiles(app, g, "small phone cats")
	g.open_cat(2)
	await _frames(2)
	for c: Control in [g.cat_stage, g.portrait_box, g.cat_name] + g.anim_buttons + [g.voice_button, g.cat_prev, g.cat_next]:
		check(app.metrics.safe_rect.grow(0.5).encloses(c.get_global_rect()), "%s fits the safe area" % c.name)
	await _shot(app, "gallery_small_phone_cat_page")
	_close(app)


func test_animations_by_touch_new_beside_old() -> void:
	var app: Control = await _gallery(TARGET_PHONE)
	var g: Control = app.gallery
	await _tap_button(app, _center(g.tab_buttons["anims"]))
	await _frames(2)
	check_eq(g.tab, "anims", "the Animations tab")
	var list := GalleryData.new().new_anims()
	check(list.size() >= 3, "Fern's three new animations are listed")
	check_eq(g.pages, list.size(), "a page per new animation")
	check(g.tiles.is_empty(), "no tiles on this tab")
	for i in list.size():
		var a: Dictionary = list[i]
		var want: Array = [a["anim"]]
		want.append_array(a["sources"])
		check_eq(g.stats()["anim"], a["id"], "page %d shows %s" % [i, a["id"]])
		check_eq(g.stats()["stages"], want, "%s: the new one first, then what it's made from" % a["id"])
		_check_stages(app, g, "phone %s" % a["id"])
		var before: Array = g.stages.map(func(st: Dictionary) -> int: return (st["sprite"] as Sprite2D).current_frame())
		await _until(func() -> bool:
			for j in g.stages.size():
				if (g.stages[j]["sprite"] as Sprite2D).current_frame() == before[j]:
					return false
			return true, 4000)
		for j in g.stages.size():
			check((g.stages[j]["sprite"] as Sprite2D).current_frame() != before[j], "%s: %s plays" % [a["id"], g.stages[j]["anim"]])
		check(str((g.stages[0]["counter"] as Label).text).contains("/"), "%s: the frame shows" % a["id"])
		await _shot(app, "gallery_phone_anim_%s" % str(a["anim"]))
		if i < list.size() - 1:
			check(g.next_button.visible and not g.next_button.disabled, "Next to the next animation")
			await _tap_button(app, _center(g.next_button))
			await _frames(2)
	check(g.next_button.disabled, "Next stops at the last")
	await _tap_button(app, _center(g.prev_button))
	await _frames(2)
	check_eq(g.page, list.size() - 2, "Previous goes back one")
	# Slow: a quarter of the speed.
	g.show_page(0)
	await _frames(1)
	await _tap_button(app, _center(g.slow_button))
	await _frames(1)
	check(g.slow and g.slow_button.button_pressed, "Slow is on")
	var spr: Sprite2D = g.stages[0]["sprite"]
	spr.play(spr.anim, true)
	g._step_stages(0.0)
	g._process(1.0 / float(spr.anims[spr.anim]["fps"]) * 2.0)
	check_eq(spr.current_frame(), 0, "two frames' time moves a slowed animation half a frame")
	await _tap_button(app, _center(g.slow_button))
	await _frames(1)
	check(not g.slow, "Slow off again")
	# Back to the tab after a trip to scene select.
	await _key(KEY_ESCAPE)
	await _frames(2)
	check(app.gallery == null and app.scene_select.is_open, "Esc: scene select")
	app.open_screen("gallery")
	await _frames(3)
	check_eq(app.gallery.tab, "anims", "the gallery opens on the Animations tab again")
	_close(app)


func test_small_phone_animations_fit() -> void:
	var app: Control = await _gallery(SMALL_PHONE)
	var g: Control = app.gallery
	g.show_tab("anims")
	for p in g.pages:
		g.show_page(p)
		await _frames(1)
		_check_stages(app, g, "small phone page %d" % p)
	await _shot(app, "gallery_small_phone_anim")
	_close(app)


## Two made-up requests, with notes as long as real ones.
func _two_requests() -> String:
	var versions := [
		{"key": "A", "note": "Tail straight up, a quiver and a nod", "fps": 10, "steps": [{"ticks": 3}, {"tail": "level"}, {"tail": "up", "ticks": 4}]},
		{"key": "B", "note": "Calm: the tail curls into a hook, then a slow blink", "fps": 8, "steps": [{"ticks": 3}, {"tail": "hook", "eyes": "shut", "ticks": 4}]},
		{"key": "C", "note": "Excited: little hops with the tail swishing", "fps": 12, "steps": [{"ticks": 3}, {"tail": "up", "shift": [0, -2], "air": true, "ticks": 4}]},
	]
	return JSON.stringify({"requests": [
		{"id": "fern_hello", "cat": "fern", "anim": "zz_hello", "label": "Tail-up hello", "idea": "x", "versions": versions},
		{"id": "wick_hello", "cat": "wick", "anim": "zz_hello", "label": "Wick says hello", "idea": "x", "versions": versions},
	]})


func test_requests_by_touch_pick_a_version() -> void:
	AnimRequests.use_live(_two_requests())
	var built := GalleryData.new().new_anims().size()
	var app: Control = await _gallery(TARGET_PHONE)
	var g: Control = app.gallery
	await _tap_button(app, _center(g.tab_buttons["anims"]))
	await _frames(2)
	check_eq(g.pages, built + 2, "a page per request, then the built ones")
	check_eq(g.stats()["request"], "fern_hello", "requests come first")
	check_eq(g.stats()["stages"], ["A", "B", "C"], "three versions side by side")
	check(g.anim_title.text.contains("Tail-up hello"), "named")
	_check_stages(app, g, "phone request")
	_check_picks(app, g, "phone request")
	var before: Array = g.stages.map(func(st: Dictionary) -> int: return (st["sprite"] as Sprite2D).current_frame())
	await _until(func() -> bool:
		for j in 3:
			if (g.stages[j]["sprite"] as Sprite2D).current_frame() == before[j]:
				return false
		return true, 4000)
	for j in 3:
		check((g.stages[j]["sprite"] as Sprite2D).current_frame() != before[j], "version %s plays" % g.stages[j]["anim"])
	await _shot(app, "gallery_phone_request")
	await _tap_button(app, _center(g.pick_buttons[1]))
	await _frames(1)
	check_eq(g.stats()["picked"], "B", "a tap picks B")
	check_eq(g.anim_title.text, "Tell Claude: Tail-up hello B", "says what to tell Claude")
	check_eq(g.pick_buttons.map(func(b: Button) -> String: return b.text), ["Pick A", "Picked B", "Pick C"], "the button says so")
	await _shot(app, "gallery_phone_request_picked")
	await _tap_button(app, _center(g.pick_buttons[2]))
	check_eq(g.stats()["picked"], "C", "a pick can be changed")
	await _tap_button(app, _center(g.next_button))
	await _frames(2)
	check_eq([g.stats()["request"], g.stats()["picked"]], ["wick_hello", ""], "Next: the other request, not picked")
	check_eq(g.pick_buttons.size(), 3, "its own Pick buttons")
	await _shot(app, "gallery_phone_request_wick")
	await _tap_button(app, _center(g.next_button))
	await _frames(2)
	check_eq([g.stats()["request"], g.pick_buttons.size()], ["", 0], "then the built animations, nothing to pick")
	_check_stages(app, g, "phone built after requests")
	g.show_page(0)
	await _frames(1)
	check_eq(g.anim_title.text, "Tell Claude: Tail-up hello C", "the pick is still there")
	# The live file arrives while looking: Fern's is done, Wick's stays.
	g.show_page(1)
	var d: Dictionary = JSON.parse_string(_two_requests())
	d["requests"] = [d["requests"][1]]
	g.take_live_requests(JSON.stringify(d))
	await _frames(1)
	check_eq([g.pages, g.page, g.stats()["request"]], [built + 1, 0, "wick_hello"], "still on Wick's request")
	g.take_live_requests("404: Not Found")
	check_eq(g.pages, built + 1, "an error page changes nothing")
	# The browser's answer goes to the gallery that's open, or nowhere.
	GalleryView._open = weakref(g)
	GalleryView._live_arrived(["{\"requests\": []}"])
	await _frames(1)
	check_eq(g.pages, built, "the live list is empty: only the built ones")
	_close(app)
	GalleryView._live_arrived([_two_requests()])
	check_eq(AnimRequests.open_requests().size(), 0, "too late: the gallery has closed")
	check(GalleryView.live_fetch_js(AnimRequests.live_url()).begins_with("fetch(\"https://raw.githubusercontent.com/"), "the browser fetches the live file")


func test_small_phone_requests_fit() -> void:
	AnimRequests.use_live(_two_requests())
	var app: Control = await _gallery(SMALL_PHONE)
	var g: Control = app.gallery
	g.show_tab("anims")
	await _frames(1)
	_check_stages(app, g, "small phone request")
	_check_picks(app, g, "small phone request")
	await _shot(app, "gallery_small_phone_request")
	_close(app)


## A thumb-sized Pick button under each version, in the safe area, clear of
## the footer.
func _check_picks(app: Control, g: Control, what: String) -> void:
	check_eq(g.pick_buttons.size(), g.stages.size(), "%s: a Pick button per version" % what)
	for i in g.pick_buttons.size():
		var b: Button = g.pick_buttons[i]
		var r := b.get_global_rect()
		var stage: Rect2 = (g.stages[i]["panel"] as Panel).get_global_rect()
		check(r.size.y >= 48.0 and r.size.x >= 48.0, "%s: %s thumb-sized" % [what, b.name])
		check(app.metrics.safe_rect.grow(0.5).encloses(r), "%s: %s in the safe area" % [what, b.name])
		check(r.position.y >= stage.end.y and absf(r.get_center().x - stage.get_center().x) < 2.0, "%s: %s under its version" % [what, b.name])
		for o: Control in [g.slow_button, g.prev_button, g.next_button]:
			check(not o.visible or not r.intersects(o.get_global_rect()), "%s: %s clear of %s" % [what, b.name, o.name])
		var cap: Label = g.stages[i]["caption"]
		check(cap.get_line_count() <= 3, "%s: the note fits over the cat" % what)


func test_pages_when_tiles_dont_fit() -> void:
	var app: Control = await _gallery(SMALL_PHONE)
	var g: Control = app.gallery
	g.show_tab("cats")
	# Many more cats than fit: the same list four times over.
	var many: Array[Dictionary] = []
	for i in 4:
		many.append_array(g.cat_list)
	g.cat_list = many
	g.show_page(0)
	await _frames(1)
	check(g.pages > 1, "more than one page")
	check(g.prev_button.visible and g.next_button.visible and g.page_label.visible, "Previous / page / Next show")
	check(g.prev_button.disabled and not g.next_button.disabled, "on the first page only Next works")
	check_eq(g.page_label.text, "1 / %d" % g.pages, "page 1 of N")
	_check_tiles(app, g, "small phone page 1")
	for b: Button in [g.prev_button, g.next_button]:
		check(b.size.y >= 48.0 and app.metrics.safe_rect.grow(0.5).encloses(Rect2(b.position, b.size)), "%s thumb-sized in the safe area" % b.name)
	var seen: int = g.tiles.size()
	await _tap_button(app, _center(g.next_button))
	await _frames(1)
	check_eq(g.page, 1, "Next: page 2")
	_check_tiles(app, g, "small phone page 2")
	while g.page < g.pages - 1:
		seen += g.tiles.size()
		g.show_page(g.page + 1)
		await _frames(1)
	seen += g.tiles.size()
	check_eq(seen, many.size(), "every tile on some page")
	check(g.next_button.disabled, "last page: Next is off")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	check_eq(g.page, g.pages - 2, "left shoulder: back a page")
	await _shot(app, "gallery_small_phone_pages")
	_close(app)


func test_area_pictures_are_drawn() -> void:
	if is_headless():
		return
	GalleryView.thumbs.clear()
	var app: Control = await _gallery(DESKTOP)
	var g: Control = app.gallery
	await _wait_thumbs(g)
	for a in GalleryData.new().areas():
		check(GalleryView.thumbs.has(a["id"]), "%s drawn" % a["id"])
		var tex: Texture2D = GalleryView.thumbs.get(a["id"])
		if tex != null:
			check_eq(Vector2(tex.get_size()), a["size"], "%s drawn whole, one pixel per world pixel" % a["id"])
			var img := tex.get_image()
			var c := img.get_pixel(img.get_width() / 2, img.get_height() / 2)
			check(c.a > 0.99 and c != Color.BLACK, "%s's picture isn't blank" % a["id"])
		var tile := _tile(g, a["id"])
		if tile != null:
			check_eq((tile.get_node("Picture") as TextureRect).texture, tex, "%s's tile shows it" % a["id"])
	check(g.get_children().filter(func(n: Node) -> bool: return n is SubViewport).is_empty(), "no drawing viewports left behind")
	await _shot(app, "gallery_desktop_areas")
	_close(app)


# --- helpers

## Tiles: thumb-sized, in the safe area, below the header, clear of the
## corner buttons and of each other.
func _check_tiles(app: Control, g: Control, what: String) -> void:
	check(not g.tiles.is_empty(), "%s: tiles show" % what)
	var rects: Array[Rect2] = []
	var header_bottom: float = g.back_button.position.y + g.back_button.size.y
	for t: Button in g.tiles:
		var r := Rect2(t.position, t.size)
		check(r.size.y >= 48.0 and r.size.x >= 48.0, "%s: %s thumb-sized" % [what, t.name])
		check(app.metrics.safe_rect.grow(0.5).encloses(r), "%s: %s in the safe area" % [what, t.name])
		check(r.position.y >= header_bottom, "%s: %s below the header" % [what, t.name])
		if app.fullscreen_button.visible:
			check(not r.intersects(Rect2(app.fullscreen_button.position, Vector2(48, 48))), "%s: %s clear of the fullscreen button" % [what, t.name])
		check(not r.intersects(Rect2(app.volume_button.position, Vector2(48, 48))), "%s: %s clear of the volume button" % [what, t.name])
		if g.prev_button.visible:
			check(not r.intersects(Rect2(g.prev_button.position, g.prev_button.size)), "%s: %s clear of Previous" % [what, t.name])
		for o in rects:
			check(not r.grow(-0.5).intersects(o), "%s: %s overlaps no other tile" % [what, t.name])
		rects.append(r)
	for b: Button in [g.back_button, g.tab_buttons["areas"], g.tab_buttons["cats"]]:
		check(b.size.y >= 48.0, "%s: %s thumb-sized" % [what, b.name])
		check(not Rect2(b.position, b.size).intersects(Rect2(app.volume_button.position, Vector2(48, 48))), "%s: %s clear of the volume button" % [what, b.name])


## Each cat tile's sprite covers a whole number of device pixels per art
## pixel and sits on a whole device pixel.
func _check_crisp_cats(app: Control, g: Control) -> void:
	for t: Button in g.tiles:
		var spr := t.get_node_or_null("Cat") as Sprite2D
		if spr == null:
			continue
		var k: float = spr.scale.y * app.metrics.px_per_unit.y
		check(absf(k - roundf(k)) < 0.01 and k >= 1.0, "%s: whole device pixels per art pixel (%s)" % [t.name, k])
		var px: Vector2 = app.metrics.ui_to_px(t.position + spr.position)
		check(px.distance_to(px.round()) < 0.02, "%s: on a whole device pixel" % t.name)


## The Animations tab's stages: in the safe area under the title, side by
## side without overlapping, clear of the footer, the cats crisp.
func _check_stages(app: Control, g: Control, what: String) -> void:
	check(not g.stages.is_empty(), "%s: stages show" % what)
	var rects: Array[Rect2] = []
	var header_bottom: float = g.back_button.position.y + g.back_button.size.y
	for st: Dictionary in g.stages:
		var panel: Panel = st["panel"]
		var r := panel.get_global_rect()
		check(app.metrics.safe_rect.grow(0.5).encloses(r), "%s: %s in the safe area" % [what, panel.name])
		check(r.position.y >= header_bottom, "%s: %s below the header" % [what, panel.name])
		check(r.size.x >= 48.0 and r.size.y >= 80.0, "%s: %s big enough to see" % [what, panel.name])
		for b: Control in [g.slow_button, g.prev_button, g.next_button]:
			if b.visible:
				check(not r.intersects(b.get_global_rect()), "%s: %s clear of %s" % [what, panel.name, b.name])
		for o in rects:
			check(not r.grow(-0.5).intersects(o), "%s: %s overlaps no other stage" % [what, panel.name])
		rects.append(r)
		var spr: Sprite2D = st["sprite"]
		var k: float = spr.scale.y * app.metrics.px_per_unit.y
		check(absf(k - roundf(k)) < 0.01 and k >= 1.0, "%s: %s whole device pixels per art pixel (%s)" % [what, panel.name, k])
		var px: Vector2 = app.metrics.ui_to_px(panel.position + spr.position)
		check(px.distance_to(px.round()) < 0.02, "%s: %s on a whole device pixel" % [what, panel.name])
	for b: Control in [g.slow_button] + g.tab_buttons.values():
		check(b.size.y >= 48.0, "%s: %s thumb-sized" % [what, b.name])
		check(app.metrics.safe_rect.grow(0.5).encloses(b.get_global_rect()), "%s: %s in the safe area" % [what, b.name])
		check(not b.get_global_rect().intersects(Rect2(app.volume_button.position, Vector2(48, 48))), "%s: %s clear of the volume button" % [what, b.name])
		if app.fullscreen_button.visible:
			check(not b.get_global_rect().intersects(Rect2(app.fullscreen_button.position, Vector2(48, 48))), "%s: %s clear of the fullscreen button" % [what, b.name])


func _tile(g: Control, id: String) -> Button:
	for t: Button in g.tiles:
		if t.name == "Tile_" + id:
			return t
	return null


func _wait_thumbs(g: Control) -> void:
	if is_headless():
		return
	var n := GalleryData.new().areas().size()
	await _until(func() -> bool: return GalleryView.thumbs.size() >= n and not g._thumb_busy, 8000)
	await _frames(2)


## The app with the gallery open (as scene select would).
func _gallery(cfg_: Array) -> Control:
	var app: Control = await _app(cfg_)
	app.open_screen("gallery")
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
	return c.position + c.size / 2.0


func _center_global(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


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
