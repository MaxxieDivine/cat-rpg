extends Control
## The gallery (opened from scene select, app.gd open_screen("gallery")):
## a screen of tiles to look around the game quickly.
## - Areas: one tile per outdoor area (scripts/core/gallery.gd), showing a
##   small picture of the whole area like a map tile, with its name. A tap
##   asks app.gd to start a fresh game standing in that area
##   (visit_requested); the game then shows a "Gallery" button that comes
##   back here, on the same tab and page.
## - Cats: one tile per named cat, its resting pose animated, with its name.
##   A tap opens the cat's page: the cat big, a button per animation, the
##   portrait (or the placeholder face's colour while there's no painting),
##   name plate, Hear voice, and Previous / Next to flip through the cats.
## - Animations: one page per animation built from existing frames
##   (tools/compose_anim.gd; a cats.json anim with a "recipe"): the new
##   animation on a grass stage beside each animation it takes frames from,
##   all playing at game speed (walk and run at the player's speeds), with
##   the frame showing under each; Slow plays them at a quarter speed;
##   Previous / Next flip through them.
##   Before those come the animation requests (scripts/core/anim_requests.gd),
##   one page each: versions A, B, C side by side with a Pick button under
##   each; picking one copies the words to send Claude and shows them. On the
##   web the list is read again from the live file, so a new request shows up
##   without a new build.
## New areas, cats and animations show up by themselves: the lists come from
## areas.json, speakers.json and cats.json.
## Area pictures are drawn once per run, one per frame or two, by a real
## WorldView in a throwaway SubViewport, then kept (static `thumbs`). Until
## one is ready (and always in headless runs, which can't render) the tile
## shows the area's baked ground picture.
## Input: taps and clicks press tiles and buttons (all at least min_target
## tall); arrows / d-pad move the focus, Enter / Space / pad South press;
## Esc / pad East / pad Back go back (cat page -> cats -> scene select).
## Tiles that don't fit the screen go on pages (Previous / Next).

signal back_requested
signal visit_requested(area_id: String)

const GalleryData := preload("res://scripts/core/gallery.gd")
const AnimRequests := preload("res://scripts/core/anim_requests.gd")
const Areas := preload("res://scripts/core/areas.gd")
const World := preload("res://scripts/core/world.gd")
const WorldView := preload("res://scripts/view/world_view.gd")
const CatAnim := preload("res://scripts/view/cat_anim.gd")
const Voice := preload("res://scripts/view/voice.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const GameStrings := preload("res://scripts/core/game_strings.gd")

## Smallest tile widths (UI units) and the gap between tiles.
const AREA_TILE_MIN := 180.0
const CAT_TILE_MIN := 120.0
const TABS: Array[String] = ["areas", "cats", "anims"]
const GAP := 8.0
## The name strip under a tile's picture.
const NAME_H := 24.0
## Blips in "Hear voice" and the time between them (s).
const VOICE_BLIPS := 5
const VOICE_GAP_S := 0.11
## A one-shot animation on the cat page plays again after this pause (s).
const REPLAY_S := 0.8
## Speed of the Animations tab while Slow is on.
const SLOW_SPEED := 0.25
## Art px a stage must show above the feet (a pounce at its highest) and
## across (the tail to the nose).
const STAGE_ART_H := 22.0
const STAGE_ART_W := 40.0
## The caption strip at the top of a stage and the frame line at its foot.
const CAPTION_H := 22.0
const COUNTER_H := 20.0
## The picked version's outline and button.
const PICK_COLOUR := Color("#8fe07a")

## Area id -> the picture drawn of it (kept for the whole run).
static var thumbs: Dictionary = {}
## Where the gallery was last left, so coming back from a visit lands there.
static var last_tab := "areas"
static var last_page := {"areas": 0, "cats": 0, "anims": 0}
## The gallery waiting for the live requests file, and the browser's way in
## (JavaScriptBridge callbacks must be kept).
static var _open: WeakRef
static var _live_callback: JavaScriptObject

var metrics
var tuning: Dictionary
var palette: Dictionary
var data
var area_list: Array[Dictionary] = []
var cat_list: Array[Dictionary] = []
var anim_list: Array[Dictionary] = []
## "areas", "cats" or "anims" (on the anims tab `page` is the animation shown).
var tab := "areas"
var page := 0
var pages := 1
## The cat page shows cat_list[cat_index] (-1: the cat tiles show).
var cat_index := -1
## Set by app.gd while scene select is open over the gallery.
var held := false
var paused := false

var title_label: Label
var tab_buttons: Dictionary = {}
var back_button: Button
var prev_button: Button
var next_button: Button
var page_label: Label
## The tiles on the page showing now (Buttons named Tile_<id>).
var tiles: Array[Button] = []
## Cat page parts.
var cat_page: Control
var cat_stage: Panel
var cat_big: Sprite2D
var cat_name: Label
var portrait: TextureRect
var portrait_box: Panel
var portrait_note: Label
var anim_buttons: Array[Button] = []
var voice_button: Button
var cat_prev: Button
var cat_next: Button
var cat_count: Label
## Animations tab parts. stages: one per animation shown, the new one first:
## {"anim", "panel", "sprite", "caption", "counter", "speed" (px/s for a
## walked anim, else 0), "dist", "replay", "shown" (frame on the counter)}.
var anim_page: Control
var anim_title: Label
var slow_button: Button
var slow := false
var stages: Array[Dictionary] = []
## A Pick button per version on a request's page (empty on other pages).
var pick_buttons: Array[Button] = []
var voice: Node
## For tests: how many area pictures were drawn this run.
var thumbs_drawn := 0

var _font: Font
var _tile_cats: Array = []
var _areas_core
var _thumb_queue: Array[String] = []
var _thumb_busy := false
var _replay_t := -1.0
var _voice_left := 0
var _voice_t := 0.0
## Give the first tile the focus once tiles exist (keys / gamepad).
var _want_focus := true


func _ready() -> void:
	name = "Gallery"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tuning = JsonData.load_dict("res://data/tuning.json")
	palette = JsonData.load_dict("res://data/palette.json")
	var base_font := AssetCatalog.font("font.dialogue")
	if base_font != null:
		var fv := FontVariation.new()
		fv.base_font = base_font
		fv.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("liga"): 0}
		_font = fv
	_areas_core = Areas.new()
	data = GalleryData.new(_areas_core)
	area_list = data.areas()
	cat_list = data.cats()
	_load_anims()

	var dim := ColorRect.new()
	dim.name = "Backdrop"
	dim.color = Color(0.07, 0.06, 0.1, 0.94)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	title_label = _label("Title", 22)
	title_label.text = GameStrings.text("gallery.title")
	back_button = _button("Back", GameStrings.text("gallery.back"))
	back_button.pressed.connect(go_back)
	for t in TABS:
		var b := _button("Tab_" + t, GameStrings.text("gallery." + t))
		b.toggle_mode = true
		b.pressed.connect(func() -> void: show_tab(t))
		tab_buttons[t] = b
	prev_button = _button("Prev", GameStrings.text("gallery.prev"))
	prev_button.pressed.connect(func() -> void: show_page(page - 1))
	next_button = _button("Next", GameStrings.text("gallery.next"))
	next_button.pressed.connect(func() -> void: show_page(page + 1))
	page_label = _label("Page", 16)
	_build_cat_page()
	_build_anim_page()

	voice = Voice.new()
	add_child(voice)

	for a in area_list:
		if not thumbs.has(a["id"]):
			_thumb_queue.append(a["id"])
	tab = last_tab if last_tab in TABS else "areas"
	page = int(last_page.get(tab, 0))
	_refresh()
	_read_live_requests()


## The Animations tab's pages: open requests first, then the animations
## already built.
func _load_anims() -> void:
	anim_list.clear()
	for r in AnimRequests.open_requests():
		anim_list.append({"id": "request." + str(r["id"]), "cat": r["cat"], "anim": r["anim"], "name": _speaker_name(str(r["cat"])), "sources": [], "request": r})
	anim_list.append_array(data.new_anims())


func _speaker_name(cat: String) -> String:
	for c in cat_list:
		if str(c["id"]) == cat:
			return str(c["name"])
	return cat.capitalize()


## Asks for the live requests file. Only the web build does: it's the one
## that can be older than the newest request. No answer, no change. The
## browser fetches it (Godot's HTTPRequest can cut a gzipped answer short on
## the web, where it only knows the packed length).
func _read_live_requests() -> void:
	var url := AnimRequests.live_url()
	if not OS.has_feature("web") or url == "":
		return
	_open = weakref(self)
	if _live_callback == null:
		_live_callback = JavaScriptBridge.create_callback(_live_arrived)
		JavaScriptBridge.get_interface("window").catRpgLiveRequests = _live_callback
	JavaScriptBridge.eval(live_fetch_js(url), true)


static func live_fetch_js(url: String) -> String:
	return "fetch(%s, {cache: 'no-cache'}).then((r) => r.ok ? r.text() : '').then((t) => window.catRpgLiveRequests(t)).catch(() => {});" % JSON.stringify(url)


## The browser's answer; the gallery may have closed (or opened again) since.
static func _live_arrived(args: Array) -> void:
	var g: Object = _open.get_ref() if _open != null else null
	if g != null and not args.is_empty():
		g.take_live_requests(str(args[0]))


## The live requests file has arrived: shows its list, staying on the page
## being looked at if it's still there.
func take_live_requests(text: String) -> void:
	if not AnimRequests.use_live(text):
		return
	var old := current_anim()
	_load_anims()
	if tab != "anims":
		return
	for i in anim_list.size():
		if not old.is_empty() and anim_list[i]["id"] == old["id"]:
			page = i
	_remember()
	_refresh()


func _label(n: String, size: int) -> Label:
	var l := Label.new()
	l.name = n
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style(l, size)
	l.add_theme_color_override("font_color", _paper())
	add_child(l)
	return l


func _button(n: String, text: String) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	_style(b, 16)
	add_child(b)
	return b


func _style(c: Control, size: int) -> void:
	if _font != null:
		c.add_theme_font_override("font", _font)
	c.add_theme_font_size_override("font_size", size)


func _paper() -> Color:
	return Color(str(palette.get("ui", {}).get("paper", "#f6eedb")))


func _min_target() -> float:
	return float(tuning.get("touch", {}).get("min_target", 48))


# --- Tabs, pages, tiles -------------------------------------------------

## Shows the areas or the cats, from their first page (or the page last
## left on that tab).
func show_tab(t: String) -> void:
	if not t in TABS:
		return
	cat_index = -1
	if t != tab:
		tab = t
		page = int(last_page.get(t, 0))
	_remember()
	_refresh()
	_focus_first()


func show_page(p: int) -> void:
	page = clampi(p, 0, maxi(0, pages - 1))
	_remember()
	_refresh()
	_focus_first()


func _remember() -> void:
	last_tab = tab
	last_page[tab] = page


func items() -> Array[Dictionary]:
	match tab:
		"areas":
			return area_list
		"anims":
			return anim_list
	return cat_list


func open_area(id: String) -> void:
	_remember()
	visit_requested.emit(id)


## Opens the cat page for cat_list[i].
func open_cat(i: int) -> void:
	if cat_list.is_empty():
		return
	cat_index = posmod(i, cat_list.size())
	_refresh()
	if anim_buttons.size() > 0 and anim_buttons[0].visible:
		anim_buttons[0].grab_focus()


func close_cat() -> void:
	if cat_index < 0:
		return
	var i := cat_index
	cat_index = -1
	# The page holding the cat we were looking at.
	var per := _per_page()
	if per > 0:
		page = i / per
	_remember()
	_refresh()
	for t in tiles:
		if t.name == "Tile_" + str(cat_list[i]["id"]):
			t.grab_focus()


## Back: the cat page closes to the cat tiles; otherwise to scene select.
func go_back() -> void:
	if cat_index >= 0:
		close_cat()
		return
	_remember()
	back_requested.emit()


func _focus_first() -> void:
	if not tiles.is_empty():
		tiles[0].grab_focus()
	elif tab == "anims" and cat_index < 0 and is_inside_tree():
		# Keep the focus on Previous / Next / Slow while flipping.
		var owner := get_viewport().gui_get_focus_owner() as BaseButton
		if owner == null or not owner.is_visible_in_tree() or owner.disabled:
			(next_button if next_button.visible and not next_button.disabled else slow_button).grab_focus()


func _refresh() -> void:
	for b: String in tab_buttons:
		tab_buttons[b].set_pressed_no_signal(b == tab)
	var on_cat := cat_index >= 0
	cat_page.visible = on_cat
	if on_cat:
		_show_cat()
	_rebuild_tiles()
	anim_page.visible = tab == "anims" and not on_cat
	if anim_page.visible:
		_show_anim()
	layout(metrics)


func _clear_tiles() -> void:
	for t in tiles:
		remove_child(t)
		t.queue_free()
	tiles.clear()
	_tile_cats.clear()


## Tiles per page for the current tab and screen.
func _per_page() -> int:
	var g := _grid()
	return int(g["cols"]) * int(g["rows"])


func _rebuild_tiles() -> void:
	_clear_tiles()
	if tab == "anims":
		# No tiles: one animation per page.
		pages = maxi(1, anim_list.size())
		page = clampi(page, 0, pages - 1)
		return
	if cat_index >= 0 or metrics == null:
		return
	var list := items()
	var per := maxi(1, _per_page())
	pages = maxi(1, ceili(float(list.size()) / per))
	page = clampi(page, 0, pages - 1)
	for i in range(page * per, mini(list.size(), (page + 1) * per)):
		tiles.append(_area_tile(list[i]) if tab == "areas" else _cat_tile(list[i], i))


func _tile_base(id: String, text: String) -> Button:
	var b := Button.new()
	b.name = "Tile_" + id
	b.focus_mode = Control.FOCUS_ALL
	b.clip_contents = true
	b.tooltip_text = text
	add_child(b)
	var name_label := Label.new()
	name_label.name = "Name"
	name_label.text = text
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style(name_label, 15)
	name_label.add_theme_color_override("font_color", _paper())
	b.add_child(name_label)
	return b


func _area_tile(a: Dictionary) -> Button:
	var b := _tile_base(str(a["id"]), str(a["name"]))
	var pic := TextureRect.new()
	pic.name = "Picture"
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.texture = area_picture(str(a["id"]))
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if thumbs.has(a["id"]) else CanvasItem.TEXTURE_FILTER_LINEAR
	b.add_child(pic)
	b.move_child(pic, 0)
	var id := str(a["id"])
	b.pressed.connect(func() -> void: open_area(id))
	return b


## The picture an area's tile shows: its drawing, or its baked ground.
func area_picture(id: String) -> Texture2D:
	if thumbs.has(id):
		return thumbs[id]
	for a in area_list:
		if a["id"] == id and str(a["ground_art"]) != "":
			return AssetCatalog.texture(str(a["ground_art"]))
	return null


func _cat_tile(c: Dictionary, i: int) -> Button:
	var b := _tile_base(str(c["id"]), cat_display_name(c))
	var spr: Sprite2D = CatAnim.new()
	spr.name = "Cat"
	spr.setup(str(c["id"]))
	b.add_child(spr)
	_tile_cats.append(spr)
	b.pressed.connect(func() -> void: open_cat(i))
	return b


## A cat's name as the player sees it (renamed cats by their new name).
func cat_display_name(c: Dictionary) -> String:
	return GameState.format_text(str(c["name"]))


# --- The cat page --------------------------------------------------------

func _build_cat_page() -> void:
	cat_page = Control.new()
	cat_page.name = "CatPage"
	cat_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cat_page.visible = false
	add_child(cat_page)
	cat_stage = Panel.new()
	cat_stage.name = "Stage"
	cat_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cat_stage.clip_contents = true
	var sb := StyleBoxFlat.new()
	var grass = palette.get("grass", "#67a752")
	sb.bg_color = Color(str(grass[0] if grass is Array else grass))
	sb.set_corner_radius_all(6)
	cat_stage.add_theme_stylebox_override("panel", sb)
	cat_page.add_child(cat_stage)
	cat_big = CatAnim.new()
	cat_big.name = "BigCat"
	cat_stage.add_child(cat_big)
	cat_name = Label.new()
	cat_name.name = "CatName"
	cat_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cat_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cat_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style(cat_name, 22)
	cat_page.add_child(cat_name)
	portrait_box = Panel.new()
	portrait_box.name = "PortraitBox"
	portrait_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cat_page.add_child(portrait_box)
	portrait = TextureRect.new()
	portrait.name = "Portrait"
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_box.add_child(portrait)
	portrait_note = Label.new()
	portrait_note.name = "PortraitNote"
	portrait_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	portrait_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	portrait_note.text = GameStrings.text("gallery.no_portrait")
	_style(portrait_note, 12)
	portrait_box.add_child(portrait_note)
	voice_button = _button("Voice", GameStrings.text("gallery.voice"))
	remove_child(voice_button)
	cat_page.add_child(voice_button)
	voice_button.pressed.connect(hear_voice)
	cat_prev = _button("CatPrev", GameStrings.text("gallery.prev"))
	remove_child(cat_prev)
	cat_page.add_child(cat_prev)
	cat_prev.pressed.connect(func() -> void: open_cat(cat_index - 1))
	cat_next = _button("CatNext", GameStrings.text("gallery.next"))
	remove_child(cat_next)
	cat_page.add_child(cat_next)
	cat_next.pressed.connect(func() -> void: open_cat(cat_index + 1))
	cat_count = Label.new()
	cat_count.name = "CatCount"
	cat_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cat_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cat_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style(cat_count, 16)
	cat_count.add_theme_color_override("font_color", _paper())
	cat_page.add_child(cat_count)


func current_cat() -> Dictionary:
	return cat_list[cat_index] if cat_index >= 0 and cat_index < cat_list.size() else {}


func _show_cat() -> void:
	var c := current_cat()
	if c.is_empty():
		return
	var id := str(c["id"])
	# A fresh sprite: CatAnim keeps the anims of the cat it was set up for.
	var old := cat_big
	cat_big = CatAnim.new()
	cat_big.name = "BigCat"
	cat_stage.add_child(cat_big)
	cat_stage.remove_child(old)
	old.queue_free()
	cat_big.setup(id)
	_replay_t = -1.0
	var color := Color(str(c["color"]))
	cat_name.text = cat_display_name(c)
	cat_name.add_theme_color_override("font_color", _paper())
	cat_name.add_theme_color_override("font_outline_color", color.darkened(0.3))
	cat_name.add_theme_constant_override("outline_size", 8)
	var key := str(c["portrait"])
	var tex: Texture2D = AssetCatalog.texture(key) if key != "" else null
	portrait.texture = tex
	portrait_note.visible = tex == null
	portrait_note.add_theme_color_override("font_color", Color("#1c1824") if color.get_luminance() > 0.45 else _paper())
	var sb := StyleBoxFlat.new()
	sb.bg_color = color if tex == null else color.lerp(_paper(), 0.45)
	sb.border_color = Color(str(palette.get("ui", {}).get("ink", "#1c1824")))
	sb.set_border_width_all(2)
	portrait_box.add_theme_stylebox_override("panel", sb)
	for b in anim_buttons:
		cat_page.remove_child(b)
		b.queue_free()
	anim_buttons.clear()
	for n: String in c["anims"]:
		var b := _button("Anim_" + n, GameStrings.text("gallery.anim." + n) if GameStrings.has("gallery.anim." + n) else n.capitalize())
		remove_child(b)
		cat_page.add_child(b)
		var anim_name := n
		b.toggle_mode = true
		b.pressed.connect(func() -> void: play_anim(anim_name))
		anim_buttons.append(b)
	cat_count.text = "%d / %d" % [cat_index + 1, cat_list.size()]
	play_anim(cat_big.rest)


## Plays one of the cat's animations on the cat page (one-shots repeat
## after a short pause).
func play_anim(n: String) -> void:
	if cat_big == null or not cat_big.has_anim(n):
		return
	cat_big.play(n, true)
	_replay_t = -1.0
	for b in anim_buttons:
		b.set_pressed_no_signal(b.name == "Anim_" + n)


## A few blips in the cat's voice (speakers.json), like the start of a line.
func hear_voice() -> void:
	if current_cat().is_empty():
		return
	_voice_left = VOICE_BLIPS
	_voice_t = 0.0


# --- The Animations tab ---------------------------------------------------

func _build_anim_page() -> void:
	anim_page = Control.new()
	anim_page.name = "AnimPage"
	anim_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anim_page.visible = false
	add_child(anim_page)
	anim_title = Label.new()
	anim_title.name = "AnimTitle"
	anim_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anim_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	anim_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style(anim_title, 22)
	anim_title.add_theme_color_override("font_color", _paper())
	anim_page.add_child(anim_title)
	slow_button = _button("Slow", GameStrings.text("gallery.slow"))
	remove_child(slow_button)
	anim_page.add_child(slow_button)
	slow_button.toggle_mode = true
	slow_button.toggled.connect(func(on: bool) -> void: slow = on)


func current_anim() -> Dictionary:
	if tab != "anims" or cat_index >= 0 or anim_list.is_empty():
		return {}
	return anim_list[clampi(page, 0, anim_list.size() - 1)]


func _anim_label(n: String) -> String:
	return GameStrings.text("gallery.anim." + n) if GameStrings.has("gallery.anim." + n) else n.capitalize()


## Builds the stages for the animation on this page: the new one, then
## each animation it takes frames from.
func _show_anim() -> void:
	for st in stages:
		anim_page.remove_child(st["panel"])
		(st["panel"] as Node).queue_free()
	stages.clear()
	for b in pick_buttons:
		anim_page.remove_child(b)
		b.queue_free()
	pick_buttons.clear()
	var a := current_anim()
	if a.is_empty():
		anim_title.text = ""
		return
	anim_title.add_theme_color_override("font_color", _paper())
	anim_title.text = "%s: %s" % [GameState.format_text(str(a["name"])), _anim_label(str(a["anim"]))]
	var request: Dictionary = a.get("request", {})
	var versions := {}
	var names: Array[String] = []
	if request.is_empty():
		names.append(str(a["anim"]))
		names.append_array(a["sources"])
	else:
		for v: Dictionary in request["versions"]:
			var sp := AnimRequests.anim_spec(request, v)
			if not sp.is_empty():
				versions[str(v["key"])] = {"spec": sp, "note": str(v.get("note", ""))}
				names.append(str(v["key"]))
	var grass = palette.get("grass", "#67a752")
	var player: Dictionary = tuning.get("player", {})
	for i in names.size():
		var n: String = names[i]
		var panel := Panel.new()
		panel.name = "Stage_" + n
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.clip_contents = true
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(str(grass[0] if grass is Array else grass))
		sb.set_corner_radius_all(6)
		if i == 0 and request.is_empty():
			sb.border_color = _paper()
			sb.set_border_width_all(2)
		panel.add_theme_stylebox_override("panel", sb)
		anim_page.add_child(panel)
		var spr: Sprite2D = CatAnim.new()
		spr.name = "Cat"
		spr.setup(str(a["cat"]))
		panel.add_child(spr)
		var caption := _stage_label("Caption", 15)
		if versions.has(n):
			spr.anims[n] = versions[n]["spec"]
			caption.text = "%s: %s" % [n, versions[n]["note"]]
			caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			caption.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			var b := _button("Pick_" + n, "")
			remove_child(b)
			anim_page.add_child(b)
			b.pressed.connect(func() -> void: pick_version(n))
			pick_buttons.append(b)
		else:
			caption.text = GameStrings.text("gallery.anim_new" if i == 0 else "gallery.anim_from", {"name": _anim_label(n)})
		panel.add_child(caption)
		var counter := _stage_label("Counter", 12)
		panel.add_child(counter)
		var speed := 0.0
		if spr.has_anim(n) and float(spr.anims[n]["stride_px"]) > 0.0:
			speed = float(player.get("run_speed" if n == "run" else "walk_speed", 70))
		spr.play(n, true)
		stages.append({"anim": n, "panel": panel, "sprite": spr, "caption": caption, "counter": counter, "speed": speed, "dist": 0.0, "replay": -1.0, "shown": -1})
		_update_counter(stages[-1])
	if not request.is_empty():
		_show_pick()


## A tap on a version's Pick button: remembers it on this device, copies the
## words for Claude and shows them.
func pick_version(key: String) -> void:
	var request: Dictionary = current_anim().get("request", {})
	if request.is_empty():
		return
	AnimRequests.pick(str(request["id"]), key)
	DisplayServer.clipboard_set(AnimRequests.pick_text(request, key))
	_show_pick()


## The request page's title, outlines and buttons for the version picked on
## this device (none yet: "pick one").
func _show_pick() -> void:
	var a := current_anim()
	var request: Dictionary = a["request"]
	var key := AnimRequests.picked(str(request["id"]))
	var known := stages.any(func(st: Dictionary) -> bool: return st["anim"] == key)
	if known:
		anim_title.text = GameStrings.text("gallery.request_picked", {"words": AnimRequests.pick_text(request, key)})
	else:
		anim_title.text = GameStrings.text("gallery.request_title", {"cat": GameState.format_text(str(a["name"])), "name": request["label"]})
	anim_title.add_theme_color_override("font_color", PICK_COLOUR if known else _paper())
	for i in pick_buttons.size():
		var st := stages[i]
		var on: bool = st["anim"] == key
		pick_buttons[i].text = GameStrings.text("gallery.picked" if on else "gallery.pick", {"key": st["anim"]})
		for c in ["font_color", "font_hover_color", "font_focus_color"]:
			pick_buttons[i].add_theme_color_override(c, PICK_COLOUR if on else _paper())
		var sb: StyleBoxFlat = (st["panel"] as Panel).get_theme_stylebox("panel")
		sb.border_color = PICK_COLOUR
		sb.set_border_width_all(3 if on else 0)


func _stage_label(n: String, size: int) -> Label:
	var l := Label.new()
	l.name = n
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style(l, size)
	l.add_theme_color_override("font_color", _paper())
	l.add_theme_color_override("font_outline_color", Color(str(palette.get("ui", {}).get("ink", "#1c1824"))))
	l.add_theme_constant_override("outline_size", 6)
	return l


## Time-driven anims step (one-shots play again after REPLAY_S); walked
## anims (walk, run) show the frame for the distance the player would cover.
func _step_stages(dt: float) -> void:
	for st in stages:
		var spr: Sprite2D = st["sprite"]
		var n: String = st["anim"]
		if float(st["speed"]) > 0.0:
			st["dist"] = float(st["dist"]) + float(st["speed"]) * dt
			spr.show_stride(n, st["dist"])
		else:
			spr.step(dt)
			if spr.finished():
				if float(st["replay"]) < 0.0:
					st["replay"] = REPLAY_S
				st["replay"] = float(st["replay"]) - dt
				if float(st["replay"]) <= 0.0:
					spr.play(n, true)
					st["replay"] = -1.0
		_update_counter(st)


func _update_counter(st: Dictionary) -> void:
	var spr: Sprite2D = st["sprite"]
	var f: int = spr.current_frame()
	if f == int(st["shown"]):
		return
	st["shown"] = f
	var a: Dictionary = spr.anims.get(st["anim"], {})
	var fps: float = float(a.get("fps", 8.0))
	if float(st["speed"]) > 0.0:
		fps = float(st["speed"]) / float(a["stride_px"])
	(st["counter"] as Label).text = GameStrings.text("gallery.anim_frame", {"fps": str(snappedf(fps, 0.1)).trim_suffix(".0"), "n": f + 1, "of": int(a.get("frames", 1))})


func _place_anim_page(m) -> void:
	var safe: Rect2 = m.safe_rect
	var tall := _min_target()
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var top := safe.position.y + inset * 0.5 + tall + GAP + 4.0
	var left := safe.position.x + inset
	var w := safe.size.x - inset * 2.0
	anim_page.position = Vector2.ZERO
	anim_page.size = m.ui_size
	var by := safe.end.y - inset * 0.5 - tall
	# Slow sits at the right of the footer (Previous / n / Next are centred).
	var sw := maxf(tall * 2.0, slow_button.get_combined_minimum_size().x + 16.0)
	slow_button.size = Vector2(sw, tall)
	slow_button.position = m.snap(Vector2(left + w - sw, by))
	anim_title.position = m.snap(Vector2(left, top))
	anim_title.size = Vector2(w, 30)
	var stop := top + 30.0 + GAP
	var h := by - GAP - stop
	if not pick_buttons.is_empty():
		# The Pick buttons go under the stages, above the footer.
		h -= tall + GAP
	var n := maxi(1, stages.size())
	var stw := floorf((w - GAP * (n - 1)) / n)
	var ppu: float = m.px_per_unit.y
	var inner := h - CAPTION_H - COUNTER_H - 8.0
	var k := maxi(1, int(minf(inner * ppu / STAGE_ART_H, stw * ppu / STAGE_ART_W)))
	for i in stages.size():
		var st: Dictionary = stages[i]
		var panel: Panel = st["panel"]
		panel.position = m.snap(Vector2(left + i * (stw + GAP), stop))
		panel.size = Vector2(stw, h)
		var cap: Label = st["caption"]
		cap.position = Vector2(4, 2)
		cap.size = Vector2(stw - 8.0, CAPTION_H if pick_buttons.is_empty() else h * 0.4)
		var cnt: Label = st["counter"]
		cnt.position = Vector2(4, h - COUNTER_H - 2.0)
		cnt.size = Vector2(stw - 8.0, COUNTER_H)
		var spr: Sprite2D = st["sprite"]
		spr.scale = Vector2(k, k) / m.px_per_unit
		# Feet a little above the frame line, the cat centred.
		var feet := panel.position + Vector2(stw / 2.0, h - COUNTER_H - 6.0)
		spr.position = m.snap(feet) - panel.position
		if i < pick_buttons.size():
			pick_buttons[i].size = Vector2(stw, tall)
			pick_buttons[i].position = m.snap(Vector2(left + i * (stw + GAP), stop + h + GAP))


# --- Layout --------------------------------------------------------------

## The tile grid for this tab in the space between the header and footer:
## {"rect", "cols", "rows", "tile" (size), "footer" (pages needed)}. The
## biggest tiles that fit every item on one page; when even the smallest
## don't, as many as fit, on pages.
func _grid() -> Dictionary:
	if metrics == null:
		return {"rect": Rect2(), "cols": 1, "rows": 1, "tile": Vector2.ZERO, "footer": false}
	var safe: Rect2 = metrics.safe_rect
	var tall := _min_target()
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var top := safe.position.y + inset * 0.5 + tall + GAP + 4.0
	var left := safe.position.x + inset
	var w := safe.size.x - inset * 2.0
	var n := maxi(1, items().size())
	var min_w := AREA_TILE_MIN if tab == "areas" else CAT_TILE_MIN
	var ratio := 0.45 if tab == "areas" else 0.75
	var max_cols := clampi(int((w + GAP) / (min_w + GAP)), 1, 5)
	# Everything on one page, as big as it gets.
	var h := maxf(tall, safe.end.y - inset * 0.5 - top)
	for cols in range(1, max_cols + 1):
		var tw := (w - GAP * (cols - 1)) / cols
		var th := maxf(tall + NAME_H, tw * ratio + NAME_H)
		var rows := ceili(float(n) / cols)
		if rows * th + (rows - 1) * GAP <= h:
			return {"rect": Rect2(left, top, w, h), "cols": cols, "rows": rows, "tile": Vector2(tw, th), "footer": false}
	# Pages: the smallest tiles, a footer for Previous / Next.
	h = maxf(tall, safe.end.y - inset * 0.5 - tall - GAP - top)
	var tw := (w - GAP * (max_cols - 1)) / max_cols
	var th := maxf(tall + NAME_H, tw * ratio + NAME_H)
	var rows := maxi(1, int((h + GAP) / (th + GAP)))
	if rows == 1:
		th = minf(th, h)
	return {"rect": Rect2(left, top, w, h), "cols": max_cols, "rows": rows, "tile": Vector2(tw, th), "footer": true}


func layout(m) -> void:
	metrics = m
	if m == null:
		return
	var safe: Rect2 = m.safe_rect
	var tall := _min_target()
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var y := safe.position.y + inset * 0.5
	# Header: Back on the left, the tabs in the middle; the corner buttons
	# (fullscreen, volume) keep the top right.
	back_button.size = Vector2(maxf(tall * 2.0, back_button.get_combined_minimum_size().x + 16.0), tall)
	back_button.position = m.snap(Vector2(safe.position.x + inset, y))
	var tw := maxf(tall * 2.2, 110.0)
	var tabs_w := tw * TABS.size() + GAP * (TABS.size() - 1)
	var tx := safe.get_center().x - tabs_w / 2.0
	tx = maxf(tx, back_button.position.x + back_button.size.x + GAP)
	for t in TABS:
		var b: Button = tab_buttons[t]
		b.size = Vector2(tw, tall)
		b.position = m.snap(Vector2(tx, y))
		tx += tw + GAP
	title_label.visible = false
	if cat_index < 0 and tab != "anims" and tiles.is_empty() and not items().is_empty():
		_rebuild_tiles()
	var g := _grid()
	var r: Rect2 = g["rect"]
	var cols: int = g["cols"]
	var ts: Vector2 = g["tile"]
	for i in tiles.size():
		var b := tiles[i]
		var c := i % cols
		var row := i / cols
		b.position = m.snap(r.position + Vector2(c * (ts.x + GAP), row * (ts.y + GAP)))
		b.size = ts
		_place_tile(b, ts)
	if _want_focus and not tiles.is_empty() and is_inside_tree():
		_want_focus = false
		tiles[0].grab_focus()
	# Footer: Previous / page / Next, only when there's more than one page.
	var show_pages := cat_index < 0 and pages > 1
	prev_button.visible = show_pages
	next_button.visible = show_pages
	page_label.visible = show_pages
	if show_pages:
		var by := safe.end.y - inset * 0.5 - tall
		var bw := maxf(tall * 2.2, 110.0)
		prev_button.size = Vector2(bw, tall)
		next_button.size = Vector2(bw, tall)
		page_label.size = Vector2(80, tall)
		var cx := safe.get_center().x
		page_label.position = m.snap(Vector2(cx - 40.0, by))
		prev_button.position = m.snap(Vector2(cx - 40.0 - GAP - bw, by))
		next_button.position = m.snap(Vector2(cx + 40.0 + GAP, by))
		page_label.text = "%d / %d" % [page + 1, pages]
		prev_button.disabled = page <= 0
		next_button.disabled = page >= pages - 1
	if cat_index >= 0:
		_place_cat_page(m)
	elif tab == "anims":
		_place_anim_page(m)
		if _want_focus and is_inside_tree():
			_want_focus = false
			_focus_first()


func _place_tile(b: Button, ts: Vector2) -> void:
	var name_label: Label = b.get_node("Name")
	name_label.position = Vector2(4, ts.y - NAME_H - 2.0)
	name_label.size = Vector2(ts.x - 8.0, NAME_H)
	var pic_h := ts.y - NAME_H - 6.0
	var pic := b.get_node_or_null("Picture") as TextureRect
	if pic != null:
		pic.position = Vector2(4, 4)
		pic.size = Vector2(ts.x - 8.0, pic_h - 2.0)
	var spr := b.get_node_or_null("Cat") as Sprite2D
	if spr != null:
		# Whole device pixels per art pixel, so the cat stays crisp.
		var ppu: float = metrics.px_per_unit.y
		var k := maxi(1, int(pic_h * ppu / 36.0))
		spr.scale = Vector2(k, k) / metrics.px_per_unit
		var feet := Vector2(ts.x / 2.0, pic_h - 2.0)
		spr.position = _snap_local(b, feet)


## A tile-local point that lands on a whole device pixel on screen.
func _snap_local(parent: Control, p: Vector2) -> Vector2:
	var global := parent.position + p
	return metrics.snap(global) - parent.position


func _place_cat_page(m) -> void:
	var safe: Rect2 = m.safe_rect
	var tall := _min_target()
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var top := safe.position.y + inset * 0.5 + tall + GAP + 4.0
	var bottom := safe.end.y - inset * 0.5
	var left := safe.position.x + inset
	var w := safe.size.x - inset * 2.0
	cat_page.position = Vector2.ZERO
	cat_page.size = m.ui_size
	# Footer: Previous / n of N / Next.
	var by := bottom - tall
	var bw := maxf(tall * 2.2, 110.0)
	var cx := safe.get_center().x
	cat_count.size = Vector2(80, tall)
	cat_count.position = m.snap(Vector2(cx - 40.0, by))
	cat_prev.size = Vector2(bw, tall)
	cat_prev.position = m.snap(Vector2(cx - 40.0 - GAP - bw, by))
	cat_next.size = Vector2(bw, tall)
	cat_next.position = m.snap(Vector2(cx + 40.0 + GAP, by))
	var h := by - GAP - top
	# The stage (left half) and the details (right half).
	var stage_w := floorf((w - GAP) * 0.5)
	cat_stage.position = m.snap(Vector2(left, top))
	cat_stage.size = Vector2(stage_w, h)
	var ppu: float = m.px_per_unit.y
	var k := maxi(1, int(h * 0.8 * ppu / 34.0))
	cat_big.scale = Vector2(k, k) / m.px_per_unit
	var feet := cat_stage.position + Vector2(stage_w / 2.0, h * 0.86)
	cat_big.position = m.snap(feet) - cat_stage.position
	var dx := left + stage_w + GAP
	var dw := w - stage_w - GAP
	cat_name.position = m.snap(Vector2(dx, top))
	cat_name.size = Vector2(dw, 32)
	var buttons: Array[Button] = anim_buttons.duplicate()
	buttons.append(voice_button)
	var per_row := maxi(1, int((dw + GAP) / (96.0 + GAP)))
	var rows := ceili(float(buttons.size()) / per_row)
	var abw := (dw - GAP * (per_row - 1)) / per_row
	var buttons_h := rows * tall + (rows - 1) * GAP
	var ptop := top + 32.0 + GAP
	var side := floorf(minf(dw, by - GAP - buttons_h - GAP - ptop))
	# The portrait square: whole device pixels per portrait pixel.
	var tex := portrait.texture
	var pside := side
	if tex != null:
		var art := float(tex.get_width())
		var pk := maxi(1, int((side - 4.0) * ppu / art))
		pside = pk * art / ppu + 4.0
	pside = maxf(pside, 0.0)
	portrait_box.position = m.snap(Vector2(dx + (dw - pside) / 2.0, ptop))
	portrait_box.size = Vector2(pside, pside)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.set_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	portrait_note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	var ay := portrait_box.position.y + pside + GAP
	for i in buttons.size():
		var b := buttons[i]
		b.size = Vector2(abw, tall)
		b.position = m.snap(Vector2(dx + (i % per_row) * (abw + GAP), ay + (i / per_row) * (tall + GAP)))


# --- Running -------------------------------------------------------------

func set_paused(p: bool) -> void:
	paused = p


func _process(dt: float) -> void:
	if paused:
		return
	for spr in _tile_cats:
		if is_instance_valid(spr):
			spr.step(dt)
	if cat_index >= 0 and cat_big != null:
		cat_big.step(dt)
		if cat_big.finished():
			if _replay_t < 0.0:
				_replay_t = REPLAY_S
			_replay_t -= dt
			if _replay_t <= 0.0:
				cat_big.play(cat_big.anim, true)
				_replay_t = -1.0
	if anim_page.visible:
		_step_stages(dt * (SLOW_SPEED if slow else 1.0))
	if _voice_left > 0:
		_voice_t -= dt
		if _voice_t <= 0.0:
			voice.blip(current_cat().get("voice", {}))
			_voice_left -= 1
			_voice_t = VOICE_GAP_S
	if not _thumb_busy and not _thumb_queue.is_empty():
		_draw_next_thumb()


## Draws the next area's picture in a throwaway SubViewport: the real
## WorldView of a fresh World (cats that are always there, nobody who only
## shows at a story point), the whole area at one world pixel per pixel.
func _draw_next_thumb() -> void:
	if DisplayServer.get_name() == "headless":
		_thumb_queue.clear()
		return
	var id: String = _thumb_queue.pop_front()
	var size := Vector2.ZERO
	for a in area_list:
		if a["id"] == id:
			size = a["size"]
	var d: Dictionary = _areas_core.area_data(id)
	if d.is_empty() or size == Vector2.ZERO:
		return
	_thumb_busy = true
	d["id"] = id
	d["npcs"] = (d.get("npcs", []) as Array).filter(func(n: Dictionary) -> bool:
		return (n.get("when", {}) as Dictionary).is_empty())
	var w = World.new(d, tuning)
	var vp := SubViewport.new()
	vp.name = "Thumb_" + id
	vp.size = Vector2i(size)
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.snap_2d_transforms_to_pixel = true
	vp.snap_2d_vertices_to_pixel = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera2D.new()
	cam.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	vp.add_child(cam)
	cam.make_current()
	var wv: Node2D = WorldView.new()
	wv.show_player = false
	vp.add_child(wv)
	wv.setup(w, tuning)
	wv.camera_rect = Rect2(Vector2.ZERO, size)
	wv.sync(0.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(vp):
		return
	var img := vp.get_texture().get_image()
	remove_child(vp)
	vp.queue_free()
	_thumb_busy = false
	if img == null or img.is_empty():
		return
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	thumbs[id] = tex
	thumbs_drawn += 1
	for t in tiles:
		if t.name == "Tile_" + id:
			var pic := t.get_node_or_null("Picture") as TextureRect
			if pic != null:
				pic.texture = tex
				pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _unhandled_input(event: InputEvent) -> void:
	if paused or held:
		return
	if event.is_echo():
		return
	var back := event.is_action_pressed("ui_cancel")
	if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B, JOY_BUTTON_BACK]:
		back = true
	if back:
		get_viewport().set_input_as_handled()
		go_back()
		return
	# Shoulders flip pages / cats.
	if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		var d := -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
		get_viewport().set_input_as_handled()
		if cat_index >= 0:
			open_cat(cat_index + d)
		else:
			show_page(page + d)


## For tests and catRpgStats.
func stats() -> Dictionary:
	return {
		"tab": tab,
		"page": page,
		"pages": pages,
		"tiles": tiles.map(func(t: Button) -> String: return str(t.name).trim_prefix("Tile_")),
		"cat": str(current_cat().get("id", "")),
		"anim": str(current_anim().get("id", "")),
		"stages": stages.map(func(st: Dictionary) -> String: return str(st["anim"])),
		"slow": slow,
		"request": str(current_anim().get("request", {}).get("id", "")),
		"picked": AnimRequests.picked(str(current_anim().get("request", {}).get("id", ""))),
		"thumbs": thumbs.keys(),
	}
