extends Control
## The rebuild checklist (the rogue raid, Part D): a small panel under the
## corner buttons, top right, listing every job and its count ("Branches
## 2 / 6"); finished jobs are dimmed. Tapping or clicking its header folds
## it away (on a phone it would otherwise cover part of the screen) and
## back. Pixelify labels like the goal line; game.gd fills it (set_jobs())
## and places it (place()). The header takes ordinary mouse clicks, which
## touches send through emulation (the touch controls ignore that corner).

signal toggled(open: bool)

## Folded away: only the header shows.
var open := true
var header: Label
var rows: Array[Label] = []
var _title := ""
var _done_color := Color(0.75, 0.75, 0.7)
var _color := Color.WHITE


## Builds the labels from `template` (the goal label: font, outline).
func setup(template: Label, font_size: int) -> void:
	name = "Checklist"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_color = template.get_theme_color("font_color")
	_done_color = _color.darkened(0.35)
	header = template.duplicate()
	header.name = "Header"
	header.visible = true
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_theme_font_size_override("font_size", font_size)
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.gui_input.connect(_on_header_input)
	add_child(header)


## Fills the rows: [{"label" (text), "n", "total"}].
func set_jobs(title: String, jobs: Array) -> void:
	_title = title
	while rows.size() < jobs.size():
		var l: Label = header.duplicate()
		l.name = "Row%d" % rows.size()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		rows.append(l)
	for i in rows.size():
		var l := rows[i]
		l.visible = open and i < jobs.size()
		if i >= jobs.size():
			continue
		var j: Dictionary = jobs[i]
		var done := int(j["n"]) >= int(j["total"]) and int(j["total"]) > 0
		l.text = "%s %d / %d" % [j["label"], int(j["n"]), int(j["total"])]
		l.add_theme_color_override("font_color", _done_color if done else _color)
	header.text = "%s %s" % [_title, "[-]" if open else "[+]"]


func toggle() -> void:
	open = not open
	for l in rows:
		l.visible = open
	header.text = "%s %s" % [_title, "[-]" if open else "[+]"]
	toggled.emit(open)


## Right-aligned with its top-right corner at `top_right` (UI units),
## rows stacked under the header.
func place(top_right: Vector2, snap: Callable) -> void:
	var y := 0.0
	var w := 0.0
	header.reset_size()
	w = header.size.x
	for l in rows:
		if l.visible:
			l.reset_size()
			w = maxf(w, l.size.x)
	position = snap.call(top_right - Vector2(w, 0))
	size = Vector2(w, 0)
	header.position = Vector2(w - header.size.x, 0)
	y = header.size.y
	for l in rows:
		if not l.visible:
			continue
		l.position = Vector2(w - l.size.x, y)
		y += l.size.y - 2.0
	size.y = y


func _on_header_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		toggle()
		header.accept_event()
