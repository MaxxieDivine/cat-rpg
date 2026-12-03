extends SceneTree
## Bakes the dialogue portraits data/portraits.json lists: crops each source
## painting (art/portraits/src/, a .gdignore folder) to the head, clears a
## background painted into the source if asked, mirrors it to face the text and
## shrinks it to `size` px with hard alpha. Deterministic, so
## tests/test_cats.gd can check the PNGs are fresh.
## Run: godot --headless --path . --script res://tools/make_portraits.gd
## Then: godot --headless --path . --import

const JsonData := preload("res://scripts/core/json_data.gd")
const DATA := "res://data/portraits.json"


func _initialize() -> void:
	var ok := true
	var cfg: Dictionary = JsonData.load_dict(DATA)
	for id: String in cfg["portraits"]:
		var img := bake(cfg, id)
		if img == null:
			push_error("make_portraits: can't read the source of %s" % id)
			ok = false
			continue
		var path := "res://art/portraits/%s.png" % id
		var err := img.save_png(ProjectSettings.globalize_path(path))
		print("make_portraits: wrote %s err=%d" % [path, err])
		ok = ok and err == OK
	quit(0 if ok else 1)


static func config() -> Dictionary:
	return JsonData.load_dict(DATA)


static func bake(cfg: Dictionary, id: String) -> Image:
	var p: Dictionary = cfg["portraits"][id]
	var src := Image.load_from_file(ProjectSettings.globalize_path(str(p["src"])))
	if src == null or src.is_empty():
		return null
	src.convert(Image.FORMAT_RGBA8)
	match str(p.get("clear", "")):
		"checker":
			clear_background(src, false)
		"black":
			clear_background(src, true, int(p.get("clear_below", 16)))
	var c: Array = p["crop"]
	var img := src.get_region(Rect2i(int(c[0]), int(c[1]), int(c[2]), int(c[3])))
	if p.get("flip", false):
		img.flip_x()
	var size := int(cfg.get("size", 30))
	img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	var cut := float(cfg.get("alpha_cut", 0.43))
	var contrast := float(cfg.get("contrast", 1.0))
	for y in size:
		for x in size:
			var col := img.get_pixel(x, y)
			if col.a < cut:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var rgb := Vector3(col.r, col.g, col.b)
			rgb = ((rgb - Vector3.ONE * 0.5) * contrast + Vector3.ONE * 0.5).clamp(Vector3.ZERO, Vector3.ONE)
			# Whole 8-bit steps so the PNG round-trips exactly.
			img.set_pixel(x, y, Color8(roundi(rgb.x * 255), roundi(rgb.y * 255), roundi(rgb.z * 255), 255))
	return img


## Background pixels joined to the image's edge become transparent, for a
## source with no real alpha: light grey (a painted checkerboard) or, with
## `black`, near-black (every channel under `below`, default 16: darker than
## the cat's outline; a black cat needs a lower one). The
## outline stops the fill, so whiskers, teeth and the outline stay.
static func clear_background(img: Image, black: bool, below: int = 16) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var stack := PackedInt32Array()
	for x in w:
		stack.append(x)
		stack.append((h - 1) * w + x)
	for y in h:
		stack.append(y * w)
		stack.append(y * w + w - 1)
	while not stack.is_empty():
		var i := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if seen[i]:
			continue
		seen[i] = 1
		var x := i % w
		var y := i / w
		var col := img.get_pixel(x, y)
		var lo := minf(col.r, minf(col.g, col.b))
		var hi := maxf(col.r, maxf(col.g, col.b))
		if black:
			if hi >= float(below) / 255.0:
				continue
		elif lo <= 165.0 / 255.0 or hi - lo >= 10.0 / 255.0:
			continue
		img.set_pixel(x, y, Color(0, 0, 0, 0))
		if x > 0: stack.append(i - 1)
		if x < w - 1: stack.append(i + 1)
		if y > 0: stack.append(i - w)
		if y < h - 1: stack.append(i + w)
