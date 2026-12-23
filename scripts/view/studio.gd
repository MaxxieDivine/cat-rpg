extends Control
## Cat Studio, stage 1: the viewer (opened from scene select, app.gd
## open_screen("studio")). Every cat's animations, frame by frame, big:
## - header: Back, the title, and Previous / <cat> / Next through every cat
##   in data/cats.json (scripts/core/studio.gd);
## - the stage (left): the animation's frames cropped to what they use, at
##   the biggest whole number of device pixels per art pixel that fits, on a
##   checkerboard, with the previous frame faint and blue behind (onion
##   skin), the feet line (the row the feet stand on) and a pixel grid;
##   a caption with the animation, frame, speed and where its frames come
##   from;
## - the right panel: Previous / <animation> / Next, Play / Pause, a frame
##   back and forward (both pause), Slow (a quarter speed), toggles for
##   onion skin, feet line and grid, and the colours the frame uses;
## - the frame strip (bottom): a button per frame (the page holding the
##   current one); a tap pauses on that frame.
## Every animation loops here, one-shots too; walked ones (walk, run) play at
## the frames per second the player's walk or run gives them.
## Keys: Space plays / pauses, Left / Right step a frame, Up / Down change
## the animation, Page Up / Page Down (or [ / ]) the cat, O / F / G toggle
## onion skin, feet line and grid, Esc goes back. Pad: d-pad as the arrows,
## South plays / pauses, shoulders change the cat, East / Back go back.
## Generate (the Generate toggle, or N): a list of animations the cat could
## use (data/anim_ideas.json, scripts/core/anim_gen.gd); tap one, then
## "Generate animation" drafts it from the cat's idle frame and plays it on
## the stage. Keep makes it one of the cat's animations (the game can play
## it); Toss drops it.
## See docs/systems/studio.md.

signal back_requested

const StudioData := preload("res://scripts/core/studio.gd")
const AnimGen := preload("res://scripts/core/anim_gen.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const GameStrings := preload("res://scripts/core/game_strings.gd")
const ScreenMetrics := preload("res://scripts/view/screen_metrics.gd")

const GAP := 8.0
## Speed while Slow is on.
const SLOW_SPEED := 0.25
## The onion skin: the previous frame in this colour.
const ONION := Color(0.35, 0.55, 1.0, 0.45)
const CHECK_A := Color("#f6eedb")
const CHECK_B := Color("#e9dcbd")
const FEET_LINE := Color("#d6603c")
## A toggle that is on, and the strip's current frame.
const ON_COLOUR := Color("#264c33")
const GRID := Color(0.11, 0.09, 0.14, 0.22)
## Space round the cat inside the stage panel (UI units) and the caption
## strips at its top and foot.
const STAGE_PAD := 8.0
const CAPTION_H := 22.0

## Where the Studio was last left (cat id, animation), so it opens there.
static var last_cat := ""
static var last_anim := ""

var metrics
var tuning: Dictionary
var data
var cat_list: Array[Dictionary] = []
var cat_index := 0
var anim_index := 0
## Shown frame, and whether it plays.
var frame := 0
var playing := true
var slow := false
var onion := true
var feet := true
var grid := false
## Set by app.gd while scene select is open over the Studio.
var held := false
var paused := false
## Device px per art px on the stage, and the part of each frame it shows.
var k := 1
var crop := Rect2i(0, 0, 50, 50)
## The current animation: {"texture", "image", "frames", "fps", "loops"}.
var sheet: Dictionary = {}
## The colours of the shown frame (studio.gd colours()).
var frame_colours: Array[Dictionary] = []

var back_button: Button
var title_label: Label
var cat_prev: Button
var cat_next: Button
var cat_label: Label
var stage: Panel
var board: Control
var onion_sprite: Sprite2D
var cat_sprite: Sprite2D
var overlay: Control
var caption: Label
var source_label: Label
var anim_prev: Button
var anim_next: Button
var anim_label: Label
var play_button: Button
var step_back: Button
var step_fwd: Button
var slow_button: Button
var onion_button: Button
var feet_button: Button
var grid_button: Button
var colours_label: Label
var gen_button: Button
## Generate mode: the idea list and Generate / Keep / Toss replace the
## colours.
var gen_mode := false
var idea_buttons: Array[Button] = []
## The idea picked in the list ("" = none).
var gen_idea := ""
## A draft is showing on the stage (not yet kept or tossed).
var draft := false
var draft_anim: Dictionary = {}
var make_button: Button
var keep_button: Button
var toss_button: Button
var gen_note: Label
var swatches: Array[ColorRect] = []
var strip: Array[Button] = []
var strip_first := 0

var _font: Font
var _time := 0.0
var _player: Dictionary = {}


func _ready() -> void:
	name = "Studio"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tuning = JsonData.load_dict("res://data/tuning.json")
	_player = tuning.get("player", {})
	var base_font := AssetCatalog.font("font.dialogue")
	if base_font != null:
		var fv := FontVariation.new()
		fv.base_font = base_font
		fv.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("liga"): 0}
		_font = fv
	data = StudioData.new()
	cat_list = data.cats()

	var dim := ColorRect.new()
	dim.name = "Backdrop"
	dim.color = Color(0.07, 0.06, 0.1, 0.96)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	back_button = _button("Back", GameStrings.text("studio.back"))
	back_button.pressed.connect(func() -> void: back_requested.emit())
	title_label = _label("Title", 22)
	title_label.text = GameStrings.text("studio.title")
	# Never trimmed: its width is its text's.
	title_label.clip_text = false
	title_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	cat_prev = _button("CatPrev", "<")
	cat_prev.pressed.connect(func() -> void: show_cat(cat_index - 1))
	cat_label = _label("CatName", 18)
	cat_next = _button("CatNext", ">")
	cat_next.pressed.connect(func() -> void: show_cat(cat_index + 1))

	stage = Panel.new()
	stage.name = "Stage"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.clip_contents = true
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#fffaf0")
	sb.set_corner_radius_all(6)
	stage.add_theme_stylebox_override("panel", sb)
	add_child(stage)
	board = Control.new()
	board.name = "Board"
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.draw.connect(_draw_board)
	stage.add_child(board)
	onion_sprite = _sheet_sprite("Onion")
	onion_sprite.modulate = ONION
	board.add_child(onion_sprite)
	cat_sprite = _sheet_sprite("Cat")
	board.add_child(cat_sprite)
	overlay = Control.new()
	overlay.name = "Overlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	board.add_child(overlay)
	caption = _stage_label("Caption")
	stage.add_child(caption)
	source_label = _stage_label("Source")
	stage.add_child(source_label)

	anim_prev = _button("AnimPrev", "<")
	anim_prev.pressed.connect(func() -> void: show_anim(anim_index - 1))
	anim_label = _label("AnimName", 18)
	anim_next = _button("AnimNext", ">")
	anim_next.pressed.connect(func() -> void: show_anim(anim_index + 1))
	play_button = _button("Play", "")
	play_button.pressed.connect(func() -> void: set_playing(not playing))
	step_back = _button("StepBack", "<|")
	step_back.pressed.connect(func() -> void: step_frame(-1))
	step_fwd = _button("StepForward", "|>")
	step_fwd.pressed.connect(func() -> void: step_frame(1))
	slow_button = _toggle("Slow", GameStrings.text("studio.slow"), slow)
	slow_button.toggled.connect(func(on: bool) -> void: slow = on)
	onion_button = _toggle("OnionSkin", GameStrings.text("studio.onion"), onion)
	onion_button.toggled.connect(func(on: bool) -> void:
		onion = on
		_show_frame())
	feet_button = _toggle("FeetLine", GameStrings.text("studio.feet"), feet)
	feet_button.toggled.connect(func(on: bool) -> void:
		feet = on
		overlay.queue_redraw())
	grid_button = _toggle("Grid", GameStrings.text("studio.grid"), grid)
	grid_button.toggled.connect(func(on: bool) -> void:
		grid = on
		overlay.queue_redraw())
	colours_label = _label("Colours", 16)
	colours_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	gen_button = _toggle("Generate", GameStrings.text("studio.gen.toggle"), gen_mode)
	gen_button.toggled.connect(set_generate)
	make_button = _button("MakeAnim", GameStrings.text("studio.gen.make"))
	make_button.pressed.connect(func() -> void: generate(gen_idea))
	keep_button = _button("Keep", GameStrings.text("studio.gen.keep"))
	keep_button.pressed.connect(keep_draft)
	toss_button = _button("Toss", GameStrings.text("studio.gen.toss"))
	toss_button.pressed.connect(toss_draft)
	gen_note = _label("GenNote", 14)
	gen_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	gen_note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	gen_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Clipped to the room left above the strip.
	gen_note.clip_text = true

	var start := 0
	for i in cat_list.size():
		if cat_list[i]["id"] == last_cat:
			start = i
	show_cat(start, last_anim)


func _style(c: Control, size: int) -> void:
	if _font != null:
		c.add_theme_font_override("font", _font)
	c.add_theme_font_size_override("font_size", size)


func _paper() -> Color:
	return Color("#f6eedb")


func _label(n: String, size: int) -> Label:
	var l := Label.new()
	l.name = n
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	_style(l, size)
	l.add_theme_color_override("font_color", _paper())
	add_child(l)
	return l


func _stage_label(n: String) -> Label:
	var l := Label.new()
	l.name = n
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	_style(l, 14)
	l.add_theme_color_override("font_color", Color("#1c1824"))
	return l


## Buttons take taps and clicks only: keys and the pad drive the Studio
## directly (_unhandled_input), so nothing steals the arrows.
func _button(n: String, text: String) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	_style(b, 16)
	add_child(b)
	return b


func _toggle(n: String, text: String, on: bool) -> Button:
	var b := _button(n, text)
	b.toggle_mode = true
	b.set_pressed_no_signal(on)
	_on_look(b)
	return b


## A pressed toggle (or the strip's current frame) shows green, so on and
## off read at a glance.
func _on_look(b: Button) -> void:
	var on := StyleBoxFlat.new()
	on.bg_color = ON_COLOUR
	on.set_corner_radius_all(4)
	on.border_color = _paper()
	on.set_border_width_all(2)
	for st in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, on)
	b.add_theme_color_override("font_pressed_color", _paper())
	b.add_theme_color_override("font_hover_pressed_color", _paper())


func _sheet_sprite(n: String) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = n
	s.centered = false
	s.region_enabled = true
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return s


func _min_target() -> float:
	return float(tuning.get("touch", {}).get("min_target", 48))


# --- What shows ----------------------------------------------------------

func current_cat() -> Dictionary:
	if cat_list.is_empty():
		return {}
	return cat_list[clampi(cat_index, 0, cat_list.size() - 1)]


func current_anim() -> Dictionary:
	var anims: Array = current_cat().get("anims", [])
	if anims.is_empty():
		return {}
	return anims[clampi(anim_index, 0, anims.size() - 1)]


## Shows cat `i` (wraps round), on animation `anim` if it has one by that
## name, else its first.
func show_cat(i: int, anim: String = "") -> void:
	if cat_list.is_empty():
		return
	cat_index = posmod(i, cat_list.size())
	draft = false
	var c := current_cat()
	last_cat = str(c["id"])
	cat_label.text = GameState.format_text(str(c["name"]))
	var idx := 0
	var anims: Array = c["anims"]
	for j in anims.size():
		if anims[j]["name"] == anim:
			idx = j
	_refresh_ideas()
	show_anim(idx)


## Shows the current cat's animation `i` (wraps round) from its first frame.
func show_anim(i: int) -> void:
	var anims: Array = current_cat().get("anims", [])
	if anims.is_empty():
		return
	anim_index = posmod(i, anims.size())
	draft = false
	var a := current_anim()
	last_anim = str(a["name"])
	anim_label.text = anim_display(str(a["name"]))
	var tex: Texture2D
	if str(a["made"]) == "generated":
		tex = AnimGen.texture(str(current_cat()["id"]), str(a["name"]))
	else:
		tex = AssetCatalog.texture("cat.%s.%s" % [current_cat()["id"], a["name"]])
	_show_sheet(tex, a)
	source_label.text = _source_text(a)


## Puts a sheet on the stage from its first frame.
func _show_sheet(tex: Texture2D, a: Dictionary) -> void:
	var img: Image = tex.get_image() if tex != null else null
	var fpx: int = data.frame_px()
	sheet = {
		"texture": tex,
		"image": img,
		"frames": StudioData.frame_count(img, fpx),
		"fps": StudioData.play_fps(a, _player),
		"loops": int(a["loops"]),
	}
	crop = StudioData.used_rect(img, fpx, data.feet_px())
	cat_sprite.texture = tex
	onion_sprite.texture = tex
	_time = 0.0
	frame = 0
	if metrics != null:
		layout(metrics)
	_show_frame()


func anim_display(n: String) -> String:
	if GameStrings.has("gallery.anim." + n):
		return GameStrings.text("gallery.anim." + n)
	var i := AnimGen.idea(n)
	if not i.is_empty():
		return str(i["label"])
	return n.replace("_", " ").capitalize()


func _source_text(a: Dictionary) -> String:
	match str(a["made"]):
		"recipe":
			return GameStrings.text("studio.made.recipe")
		"generated":
			return GameStrings.text("studio.made.generated")
		"recolour":
			var from := str(a["from"])
			return GameStrings.text("studio.made.recolour", {"name": GameState.format_text(data.cat_name(from))})
	return GameStrings.text("studio.made.pack")


func set_playing(on: bool) -> void:
	playing = on
	if on:
		# Carry on from the frame showing.
		_time = (frame + 0.001) / maxf(0.1, float(sheet.get("fps", 8.0)))
	_update_buttons()


## Pauses and moves `d` frames (wraps round).
func step_frame(d: int) -> void:
	set_playing(false)
	go_to_frame(frame + d)


## Pauses on frame `f` (wraps round).
func go_to_frame(f: int) -> void:
	playing = false
	frame = posmod(f, int(sheet.get("frames", 1)))
	_show_frame()


func _show_frame() -> void:
	var n := int(sheet.get("frames", 1))
	var fpx: int = data.frame_px()
	frame = clampi(frame, 0, n - 1)
	cat_sprite.region_rect = Rect2(Vector2(crop.position) + Vector2(frame * fpx, 0), Vector2(crop.size))
	var prev := posmod(frame - 1, n)
	onion_sprite.visible = onion and n > 1
	onion_sprite.region_rect = Rect2(Vector2(crop.position) + Vector2(prev * fpx, 0), Vector2(crop.size))
	frame_colours = StudioData.colours(sheet.get("image"), fpx, frame)
	var a := draft_anim if draft else current_anim()
	var fps := float(sheet.get("fps", 8.0))
	var how := GameStrings.text("studio.loops") if int(sheet.get("loops", 0)) == 0 else GameStrings.text("studio.once", {"n": int(sheet["loops"])})
	caption.text = GameStrings.text("studio.caption", {
		"anim": anim_display(str(a.get("name", ""))),
		"n": frame + 1,
		"of": n,
		"fps": str(snappedf(fps, 0.1)).trim_suffix(".0"),
		"how": how,
	})
	colours_label.text = GameStrings.text("studio.colours", {"n": frame_colours.size()})
	_update_swatches()
	_update_strip()
	_update_buttons()
	overlay.queue_redraw()


func _update_buttons() -> void:
	play_button.text = GameStrings.text("studio.pause" if playing else "studio.play")


# --- Generate ------------------------------------------------------------

## Opens or closes the idea list (the colours show again when closed).
func set_generate(on: bool) -> void:
	gen_mode = on
	gen_button.set_pressed_no_signal(on)
	if not on and draft:
		toss_draft()
	_refresh_ideas()
	if metrics != null:
		layout(metrics)


## One button per idea the cat can still generate; the picked one shows
## green. The note says what to do next.
func _refresh_ideas() -> void:
	var cat_id := str(current_cat().get("id", ""))
	var list := AnimGen.ideas_for(cat_id)
	var ids: Array = list.map(func(i: Dictionary) -> String: return i["id"])
	if not ids.has(gen_idea):
		gen_idea = str(ids[0]) if not ids.is_empty() else ""
	while idea_buttons.size() < list.size():
		var b := _toggle("Idea%d" % idea_buttons.size(), "", false)
		var slot := idea_buttons.size()
		b.pressed.connect(func() -> void: pick_idea(slot))
		idea_buttons.append(b)
	for i in idea_buttons.size():
		var b := idea_buttons[i]
		b.visible = gen_mode and i < list.size()
		if i < list.size():
			b.text = str(list[i].get("short", list[i]["label"]))
			b.tooltip_text = str(list[i]["why"])
			b.set_meta("idea", str(list[i]["id"]))
			b.set_pressed_no_signal(str(list[i]["id"]) == gen_idea)
	var who := GameState.format_text(str(current_cat().get("name", "")))
	if gen_note.has_meta("kept"):
		# Just kept: the note says so until the next change.
		gen_note.remove_meta("kept")
	elif not AnimGen.can_generate(cat_id):
		gen_note.text = GameStrings.text("studio.gen.cant", {"name": who})
	elif draft:
		gen_note.text = GameStrings.text("studio.gen.look", {"why": str(AnimGen.idea(gen_idea).get("why", ""))})
	elif gen_idea != "":
		var it := AnimGen.idea(gen_idea)
		gen_note.text = GameStrings.text("studio.gen.picked", {"label": str(it["label"]), "why": str(it["why"])})
	elif list.is_empty():
		gen_note.text = GameStrings.text("studio.gen.all_done", {"name": who})
	else:
		gen_note.text = GameStrings.text("studio.gen.pick", {"name": who})
	_show_gen_buttons()


## Picks idea button `slot` (the list stays; nothing generates yet).
func pick_idea(slot: int) -> void:
	if slot < 0 or slot >= idea_buttons.size() or not idea_buttons[slot].visible:
		return
	gen_idea = str(idea_buttons[slot].get_meta("idea"))
	_refresh_ideas()


func _show_gen_buttons() -> void:
	var has_idea := gen_idea != ""
	make_button.visible = gen_mode and not draft and has_idea
	keep_button.visible = gen_mode and draft
	toss_button.visible = gen_mode and draft
	gen_note.visible = gen_mode
	colours_label.visible = not gen_mode
	# The viewer's toggles make room for the list while it's open.
	for t: Button in [onion_button, feet_button, grid_button]:
		t.visible = not gen_mode
	_update_swatches()


## Drafts idea `id` for the cat showing and plays it on the stage.
func generate(id: String) -> void:
	var cat_id := str(current_cat().get("id", ""))
	var img := AnimGen.draft(cat_id, id)
	if img == null:
		return
	gen_idea = id
	var sp := AnimGen.spec(id)
	draft_anim = {"name": id, "fps": float(sp["fps"]), "stride_px": 0.0, "loops": 0, "made": "draft", "from": ""}
	draft = true
	_show_sheet(ImageTexture.create_from_image(img), draft_anim)
	draft = true
	anim_label.text = anim_display(id)
	source_label.text = GameStrings.text("studio.made.draft")
	set_playing(true)
	_refresh_ideas()
	if metrics != null:
		layout(metrics)


## Keeps the draft: it becomes one of the cat's animations (saved on this
## device; the game plays it too) and the viewer shows it as one.
func keep_draft() -> void:
	if not draft:
		return
	var cat_id := str(current_cat().get("id", ""))
	var id := gen_idea
	if not AnimGen.keep(cat_id, id):
		gen_note.text = GameStrings.text("studio.gen.not_saved")
		return
	draft = false
	cat_list = data.cats()
	show_cat(cat_index, id)
	gen_note.text = GameStrings.text("studio.gen.kept", {"anim": anim_display(id), "name": GameState.format_text(str(current_cat()["name"]))})
	gen_note.set_meta("kept", true)
	_refresh_ideas()
	if metrics != null:
		layout(metrics)


## Drops the draft and goes back to the animation that was showing.
func toss_draft() -> void:
	if not draft:
		return
	draft = false
	show_anim(anim_index)
	_refresh_ideas()
	if metrics != null:
		layout(metrics)


# --- Drawing -------------------------------------------------------------

## The checkerboard under the cat: one square per art pixel.
func _draw_board() -> void:
	var u := _unit()
	for y in crop.size.y:
		for x in crop.size.x:
			board.draw_rect(Rect2(Vector2(x, y) * u, Vector2(u, u)), CHECK_A if (x + y) % 2 == 0 else CHECK_B)


## The grid and the feet line, over the cat.
func _draw_overlay() -> void:
	var u := _unit()
	var size := Vector2(crop.size) * u
	if grid:
		for x in range(1, crop.size.x):
			overlay.draw_line(Vector2(x * u, 0), Vector2(x * u, size.y), GRID, -1.0)
		for y in range(1, crop.size.y):
			overlay.draw_line(Vector2(0, y * u), Vector2(size.x, y * u), GRID, -1.0)
	if feet:
		var fy: float = (data.feet_px() - crop.position.y) * u
		# Three device px thick, over the top of the feet row.
		var w := 3.0 / maxf(1.0, metrics.px_per_unit.y if metrics != null else 1.0)
		overlay.draw_dashed_line(Vector2(0, fy + w / 2.0), Vector2(size.x, fy + w / 2.0), FEET_LINE, w, u * 1.5)


## UI units per art pixel on the stage.
func _unit() -> float:
	var ppu: float = metrics.px_per_unit.y if metrics != null else 1.0
	return k / ppu


# --- Swatches and the frame strip ----------------------------------------

func _update_swatches() -> void:
	while swatches.size() < frame_colours.size():
		var r := ColorRect.new()
		r.name = "Swatch%d" % swatches.size()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(r)
		swatches.append(r)
	for i in swatches.size():
		var r := swatches[i]
		r.visible = not gen_mode and i < frame_colours.size()
		if r.visible:
			r.color = frame_colours[i]["color"]
			r.tooltip_text = frame_colours[i]["hex"]
	if metrics != null:
		_place_swatches()


## Frames per strip page.
func strip_size() -> int:
	if metrics == null:
		return 1
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var w: float = metrics.safe_rect.size.x - inset * 2.0
	return maxi(1, int(floorf((w + 4.0) / (_min_target() + 4.0))))


func _update_strip() -> void:
	var n := int(sheet.get("frames", 1))
	var per := strip_size()
	strip_first = (frame / per) * per
	var count := mini(per, n - strip_first)
	while strip.size() < count:
		var b := Button.new()
		b.name = "Frame%d" % strip.size()
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		_style(b, 12)
		_on_look(b)
		var s := _sheet_sprite("Thumb")
		b.add_child(s)
		var slot := strip.size()
		b.pressed.connect(func() -> void: go_to_frame(strip_first + slot))
		add_child(b)
		strip.append(b)
	var fpx: int = data.frame_px()
	for i in strip.size():
		var b := strip[i]
		b.visible = i < count
		if not b.visible:
			continue
		var f := strip_first + i
		b.set_pressed_no_signal(f == frame)
		var s := b.get_node("Thumb") as Sprite2D
		s.texture = sheet.get("texture")
		s.region_rect = Rect2(Vector2(crop.position) + Vector2(f * fpx, 0), Vector2(crop.size))
	if metrics != null:
		_place_strip()


# --- Layout --------------------------------------------------------------

func layout(m) -> void:
	metrics = m
	var safe: Rect2 = m.safe_rect
	var tall := _min_target()
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var left := safe.position.x + inset
	var w := safe.size.x - inset * 2.0
	var top := safe.position.y + inset * 0.5
	# Header: Back, the title, then < cat > (the corner buttons keep the top
	# right).
	back_button.size = Vector2(maxf(tall * 2.0, back_button.get_combined_minimum_size().x + 16.0), tall)
	back_button.position = m.snap(Vector2(left, top))
	var x := back_button.position.x + back_button.size.x + GAP
	title_label.size = Vector2(title_label.get_combined_minimum_size().x + 16.0, tall)
	title_label.position = m.snap(Vector2(x, top))
	x += title_label.size.x + GAP
	var corner := 2.0 * tall + 2.0 * inset
	var gen_w := maxf(tall, gen_button.get_combined_minimum_size().x + 16.0)
	var cat_w := clampf(safe.end.x - corner - x - 2.0 * (tall + GAP) - gen_w - GAP * 2.0, tall * 2.0, 220.0)
	for c: Control in [cat_prev, cat_label, cat_next]:
		c.size = Vector2(cat_w if c == cat_label else tall, tall)
		c.position = m.snap(Vector2(x, top))
		x += c.size.x + GAP
	# Generate, after the cat it makes animations for.
	gen_button.size = Vector2(gen_w, tall)
	gen_button.position = m.snap(Vector2(x + GAP, top))
	# The frame strip along the foot.
	var strip_y := safe.end.y - inset * 0.5 - tall
	var mid_top := top + tall + GAP + 4.0
	var mid_h := strip_y - GAP - mid_top
	# The stage (left) and the panel (right).
	var stage_w := floorf(minf(mid_h * 1.3, w * 0.5))
	stage.position = m.snap(Vector2(left, mid_top))
	stage.size = Vector2(stage_w, mid_h)
	var ppu: float = m.px_per_unit.y
	var avail := Vector2(stage_w - STAGE_PAD * 2.0, mid_h - CAPTION_H * 2.0 - STAGE_PAD) * ppu
	k = ScreenMetrics.integer_fit(Vector2(crop.size), avail)
	var u := _unit()
	var bsize := Vector2(crop.size) * u
	board.size = bsize
	board.position = m.snap(stage.position + Vector2((stage_w - bsize.x) / 2.0, CAPTION_H + (mid_h - CAPTION_H * 2.0 - bsize.y) / 2.0)) - stage.position
	for s: Sprite2D in [onion_sprite, cat_sprite]:
		s.position = Vector2.ZERO
		s.scale = Vector2(k, k) / m.px_per_unit
	overlay.size = bsize
	caption.position = Vector2(STAGE_PAD, 0)
	caption.size = Vector2(stage_w - STAGE_PAD * 2.0, CAPTION_H)
	source_label.position = Vector2(STAGE_PAD, mid_h - CAPTION_H)
	source_label.size = Vector2(stage_w - STAGE_PAD * 2.0, CAPTION_H)
	board.queue_redraw()
	overlay.queue_redraw()
	# Right panel rows: < anim >; play controls; toggles; colours.
	var px := left + stage_w + GAP * 2.0
	var pw := left + w - px
	var y := mid_top
	anim_prev.size = Vector2(tall, tall)
	anim_prev.position = m.snap(Vector2(px, y))
	anim_label.size = Vector2(maxf(tall, pw - 2.0 * (tall + GAP)), tall)
	anim_label.position = m.snap(Vector2(px + tall + GAP, y))
	anim_next.size = Vector2(tall, tall)
	anim_next.position = m.snap(Vector2(px + pw - tall, y))
	y += tall + GAP
	y = _flow([play_button, step_back, step_fwd, slow_button], px, y, pw, tall)
	var list_y := y
	y = _flow([onion_button, feet_button, grid_button], px, y, pw, tall)
	colours_label.size = Vector2(pw, 24.0)
	colours_label.position = m.snap(Vector2(px, y))
	_place_swatches()
	if gen_mode:
		# The list takes the toggles' and the colours' place.
		y = list_y
		var shown: Array = idea_buttons.filter(func(b: Button) -> bool: return b.visible)
		if not shown.is_empty():
			y = _flow(shown, px, y, pw, tall)
		var acts: Array = [keep_button, toss_button] if draft else ([make_button] if make_button.visible else [])
		if not acts.is_empty():
			y = _flow(acts, px, y, pw, tall)
		var room := strip_y - GAP - y
		gen_note.visible = room >= 18.0
		gen_note.position = m.snap(Vector2(px, y))
		gen_note.size = Vector2(pw, maxf(0.0, room))
	# The strip's size depends on the screen: rebuild it, then place it.
	_update_strip()


## Places buttons left to right from (x, y), wrapping inside width w; returns
## the y under them. Each is at least `tall` square, or wide enough for its
## text.
func _flow(buttons: Array, x: float, y: float, w: float, tall: float) -> float:
	var cx := x
	for b: Button in buttons:
		var bw := maxf(tall, b.get_combined_minimum_size().x + 16.0)
		if b == play_button:
			bw = maxf(bw, tall * 1.75)
		if cx > x and cx + bw > x + w:
			cx = x
			y += tall + GAP
		b.size = Vector2(bw, tall)
		b.position = metrics.snap(Vector2(cx, y))
		cx += bw + GAP
	return y + tall + GAP


func _place_swatches() -> void:
	var x: float = colours_label.position.x
	var y: float = colours_label.position.y + colours_label.size.y + 4.0
	var w: float = colours_label.size.x
	var n := maxi(1, frame_colours.size())
	var side := clampf(floorf((w + 4.0) / n) - 4.0, 8.0, 28.0)
	for i in swatches.size():
		swatches[i].size = Vector2(side, side)
		swatches[i].position = metrics.snap(Vector2(x + i * (side + 4.0), y))


func _place_strip() -> void:
	var safe: Rect2 = metrics.safe_rect
	var tall := _min_target()
	var inset := float(tuning.get("ui", {}).get("button_inset", 12))
	var y: float = safe.end.y - inset * 0.5 - tall
	var x: float = safe.position.x + inset
	var ppu: float = metrics.px_per_unit.y
	var tk := ScreenMetrics.integer_fit(Vector2(crop.size), Vector2(tall - 6.0, tall - 6.0) * ppu)
	for i in strip.size():
		var b := strip[i]
		b.size = Vector2(tall, tall)
		b.position = metrics.snap(Vector2(x + i * (tall + 4.0), y))
		var s := b.get_node("Thumb") as Sprite2D
		s.scale = Vector2(tk, tk) / metrics.px_per_unit
		var ts := Vector2(crop.size) * tk / ppu
		s.position = metrics.snap(b.position + (b.size - ts) / 2.0) - b.position


# --- Running -------------------------------------------------------------

func set_paused(p: bool) -> void:
	paused = p


func _process(dt: float) -> void:
	if paused or held or not playing or sheet.is_empty():
		return
	_time += dt * (SLOW_SPEED if slow else 1.0)
	var f := StudioData.frame_at(_time, float(sheet["fps"]), int(sheet["frames"]), 0)
	if f != frame:
		frame = f
		_show_frame()


func _unhandled_input(event: InputEvent) -> void:
	if paused or held or event.is_echo():
		return
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	var handled := true
	if event.is_action_pressed("ui_cancel") or (pad != null and pad.pressed and pad.button_index in [JOY_BUTTON_B, JOY_BUTTON_BACK]):
		# Handled first: going back frees the Studio.
		get_viewport().set_input_as_handled()
		back_requested.emit()
		return
	if key != null and key.pressed:
		match key.keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				set_playing(not playing)
			KEY_LEFT:
				step_frame(-1)
			KEY_RIGHT:
				step_frame(1)
			KEY_UP:
				show_anim(anim_index - 1)
			KEY_DOWN:
				show_anim(anim_index + 1)
			KEY_PAGEUP, KEY_BRACKETLEFT:
				show_cat(cat_index - 1)
			KEY_PAGEDOWN, KEY_BRACKETRIGHT:
				show_cat(cat_index + 1)
			KEY_O:
				onion_button.button_pressed = not onion
			KEY_F:
				feet_button.button_pressed = not feet
			KEY_G:
				grid_button.button_pressed = not grid
			KEY_N:
				gen_button.button_pressed = not gen_mode
			_:
				handled = false
	elif pad != null and pad.pressed:
		match pad.button_index:
			JOY_BUTTON_A:
				set_playing(not playing)
			JOY_BUTTON_DPAD_LEFT:
				step_frame(-1)
			JOY_BUTTON_DPAD_RIGHT:
				step_frame(1)
			JOY_BUTTON_DPAD_UP:
				show_anim(anim_index - 1)
			JOY_BUTTON_DPAD_DOWN:
				show_anim(anim_index + 1)
			JOY_BUTTON_LEFT_SHOULDER:
				show_cat(cat_index - 1)
			JOY_BUTTON_RIGHT_SHOULDER:
				show_cat(cat_index + 1)
			_:
				handled = false
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


## For tests and catRpgStats.
func stats() -> Dictionary:
	return {
		"cat": str(current_cat().get("id", "")),
		"anim": str(current_anim().get("name", "")),
		"frame": frame,
		"frames": int(sheet.get("frames", 0)),
		"playing": playing,
		"slow": slow,
		"onion": onion,
		"feet": feet,
		"grid": grid,
		"colours": frame_colours.size(),
		"k": k,
		"crop": [crop.position.x, crop.position.y, crop.size.x, crop.size.y],
		"strip": [strip_first, strip.filter(func(b: Button) -> bool: return b.visible).size()],
		"generate": gen_mode,
		"idea": gen_idea,
		"draft": draft,
		"ideas": idea_buttons.filter(func(b: Button) -> bool: return b.visible).map(func(b: Button) -> String: return str(b.get_meta("idea"))),
		"kept": AnimGen.kept_for(str(current_cat().get("id", ""))),
	}
