extends Control
## A speech bubble over a cat's head for walk-and-talk lines
## (scripts/core/chatter.gd): paper with an ink edge in the speaker's colour
## (data/speakers.json), a little tail down to the speaker, the line in
## Pixelify (drawn here, wrapped at bubble_width). Drawn in UI units on top of the game (not in the world's
## SubViewport), so the camera zoom never shrinks it. game.gd calls
## show_line() / hide_line() from the chatter's events and place() every
## frame with the speaker's head in UI units.

const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const JsonData := preload("res://scripts/core/json_data.gd")

## Widest a bubble's text gets before it wraps (UI units).
var max_text_w := 210.0
var pad := Vector2(7, 4)
var tail := Vector2(10, 7)
var font_size := 15
## Seconds to fade in / out.
var fade_s := 0.18

var paper := Color("#f6eedb")
var ink := Color("#2a2430")
var speakers: Dictionary = {}

## Who is speaking now ("" = nothing showing).
var speaker := ""
var font: Font
var _text := ""
var _text_size := Vector2.ZERO
var _t_left := 0.0
var _fade_in := 0.0
## Where the tail points (UI units: the top of the speaker's head).
var _point := Vector2.ZERO
var _border := Color("#2a2430")
var _box := Rect2()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## `cfg`: tuning.json "chatter" (bubble_width, bubble_font, fade_s).
func configure(cfg: Dictionary, palette_ui: Dictionary, speaker_data: Dictionary) -> void:
	max_text_w = float(cfg.get("bubble_width", max_text_w))
	font_size = int(cfg.get("bubble_font", font_size))
	fade_s = float(cfg.get("fade_s", fade_s))
	paper = Color(str(palette_ui.get("paper", "#f6eedb")))
	ink = Color(str(palette_ui.get("ink", "#2a2430")))
	speakers = speaker_data
	if font == null:
		var base_font := AssetCatalog.font("font.dialogue")
		if base_font != null:
			# Pixelify's "fi" ligature reads as an "A": off, as in the box.
			var fv := FontVariation.new()
			fv.base_font = base_font
			fv.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("liga"): 0}
			font = fv
		else:
			font = ThemeDB.fallback_font


## Shows `text` over `who` for `seconds`.
func show_line(who: String, text: String, seconds: float) -> void:
	speaker = who
	_t_left = seconds
	_fade_in = 0.0
	var sp: Dictionary = speakers.get(who, {})
	_border = Color(str(sp.get("color", ink.to_html()))).darkened(0.25)
	_text = text
	# One line if it fits, else wrapped at max_text_w (drawn in _draw()).
	var one: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 2.0
	var w := minf(one, max_text_w)
	var h: float = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, w, font_size).y
	_text_size = Vector2(ceilf(w), ceilf(h))
	visible = true
	queue_redraw()


func hide_line() -> void:
	speaker = ""
	visible = false


func showing() -> bool:
	return speaker != ""


func text() -> String:
	return _text if showing() else ""


## Counts down the fade (game.gd calls it every frame while it shows).
func tick(dt: float) -> void:
	if not showing():
		return
	_t_left = maxf(0.0, _t_left - dt)
	_fade_in = minf(fade_s, _fade_in + dt)
	var a := 1.0
	if fade_s > 0.0:
		a = minf(_fade_in / fade_s, clampf(_t_left / fade_s, 0.0, 1.0))
	modulate.a = a


## Puts the bubble with its tail on `head` (UI units), kept inside `safe`.
## `snap`: metrics.snap (whole UI pixels).
func place(head: Vector2, safe: Rect2, snap: Callable) -> void:
	if not showing():
		return
	var body := _text_size + pad * 2.0
	var pos := head - Vector2(body.x / 2.0, body.y + tail.y)
	pos.x = clampf(pos.x, safe.position.x, maxf(safe.position.x, safe.end.x - body.x))
	pos.y = clampf(pos.y, safe.position.y, maxf(safe.position.y, safe.end.y - body.y - tail.y))
	pos = snap.call(pos)
	position = pos
	size = body + Vector2(0, tail.y)
	_point = head - pos
	_box = Rect2(Vector2.ZERO, body)
	queue_redraw()


## The bubble's rect in UI units (tests).
func box_rect() -> Rect2:
	return Rect2(position + _box.position, _box.size)


func _draw() -> void:
	if not showing():
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = paper
	sb.border_color = _border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	draw_style_box(sb, _box)
	# The tail: from the box's bottom edge toward the speaker's head.
	var cx := clampf(_point.x, _box.position.x + 8.0, _box.end.x - 8.0)
	var bottom := _box.end.y - 2.0
	var tip := Vector2(clampf(_point.x, cx - tail.x, cx + tail.x), bottom + tail.y)
	var pts := PackedVector2Array([Vector2(cx - tail.x / 2.0, bottom), Vector2(cx + tail.x / 2.0, bottom), tip])
	draw_colored_polygon(pts, _border)
	var inner := PackedVector2Array([Vector2(cx - tail.x / 2.0 + 2.5, bottom), Vector2(cx + tail.x / 2.0 - 2.5, bottom), tip.lerp(Vector2(cx, bottom), 0.4)])
	draw_colored_polygon(inner, paper)
	var ascent := font.get_ascent(font_size)
	draw_multiline_string(font, pad + Vector2(0, ascent), _text, HORIZONTAL_ALIGNMENT_CENTER, _text_size.x, font_size, -1, ink)
