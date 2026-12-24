extends SceneTree
## Draws every open animation request (data/anim_requests.json) so Claude can
## look at the versions before Max does: one picture per request, the versions
## from A down with a dark band between them, each read left to right, big and
## crisp. A pose that holds is shown once. Prints each version's length; exits non-zero when one
## can't be drawn or two versions are the same.
##
## Run: godot --headless --path . --script res://tools/preview_requests.gd -- --out=<dir> [--file=<json>]

const AnimRequests := preload("res://scripts/core/anim_requests.gd")
const SCALE := 5
## The part of the 50x50 frame worth showing.
const CROP := Rect2i(5, 5, 40, 30)
const GRASS := Color("#67a752")
const GAP := 4
const PER_LINE := 8
## The dark band between two versions.
const BETWEEN := Color("#1c1824")
const BAND := 8


func _initialize() -> void:
	var out := ""
	var ok := true
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--file="):
			AnimRequests.use_live(FileAccess.get_file_as_string(a.trim_prefix("--file=")))
	if out == "":
		push_error("preview_requests: say where with --out=<dir>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	for r in AnimRequests.open_requests():
		var rows: Array = []
		var seen: Array[PackedByteArray] = []
		for v: Dictionary in r["versions"]:
			var d: Dictionary = AnimRequests.draw(r, v)
			for e: String in d["errors"]:
				push_error("%s %s: %s" % [r["id"], v["key"], e])
			if d["image"] == null:
				ok = false
				continue
			var img: Image = d["image"]
			if seen.has(img.get_data()):
				push_error("%s %s is the same as another version" % [r["id"], v["key"]])
				ok = false
			seen.append(img.get_data())
			print("%s %s: %d frames at %s fps, %.1f s (%s)" % [r["id"], v["key"], d["frames"], v["fps"], d["frames"] / float(v["fps"]), v.get("note", "")])
			rows.append(_poses(img))
		if rows.is_empty():
			continue
		var cell := CROP.size * SCALE + Vector2i(GAP, GAP)
		var lines := 0
		for poses: Array in rows:
			lines += ceili(float(poses.size()) / PER_LINE)
		var sheet := Image.create(PER_LINE * cell.x, lines * cell.y + (rows.size() - 1) * BAND, false, Image.FORMAT_RGBA8)
		sheet.fill(BETWEEN)
		var top := 0
		for poses: Array in rows:
			var h := ceili(float(poses.size()) / PER_LINE) * cell.y
			sheet.fill_rect(Rect2i(0, top, sheet.get_width(), h), GRASS)
			for i in poses.size():
				var f: Image = (poses[i] as Image).get_region(CROP)
				f.resize(CROP.size.x * SCALE, CROP.size.y * SCALE, Image.INTERPOLATE_NEAREST)
				sheet.blend_rect(f, Rect2i(Vector2i.ZERO, f.get_size()), Vector2i(i % PER_LINE * cell.x, top + i / PER_LINE * cell.y))
			top += h + BAND
		var path := "%s/%s.png" % [out, r["id"]]
		ok = sheet.save_png(path) == OK and ok
		print("wrote %s" % path)
	quit(0 if ok else 1)


## The frames of a sheet, a held one once.
static func _poses(sheet: Image) -> Array:
	var px := sheet.get_height()
	var out: Array = []
	for i in sheet.get_width() / px:
		var f := sheet.get_region(Rect2i(i * px, 0, px, px))
		if out.is_empty() or (out[-1] as Image).get_data() != f.get_data():
			out.append(f)
	return out
