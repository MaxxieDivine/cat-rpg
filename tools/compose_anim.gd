extends SceneTree
## Builds a new cat animation out of frames we already have, from a recipe in
## data/anim_recipes/<cat>_<anim>.json, and writes it in the usual sheet format
## (art/cats/<cat>_<anim>.png: frame_px square frames in a row, facing right,
## feet on row feet_px; see data/cats.json).
##
## A recipe: {"cat": id, "anim": name, "fps": n, "steps": [step, ...]}. A step:
##   "from":    a source anim of the same cat (art/cats/<cat>_<from>.png)
##   "frame":   which frame of it
##   "ticks":   how many frames of the output it lasts (default 1; a sheet can't
##              hold frames for different lengths, so a frame is repeated)
##   "regions": [{"rect": [x, y, w, h], "by": [dx, dy], "under": bool}, ...]
##              each moves the opaque pixels inside rect by whole pixels; they
##              leave their old place, and land on top of the frame (or under
##              what's there, with "under": true). Done in source frame space,
##              in order, before the flip and the shift.
##   "flip":    mirror the frame left to right
##   "shift":   [dx, dy] whole pixels for the whole frame
##   "air":     the cat is off the ground in this step (the feet check skips it)
##   "move_px": how far the cat travels in the world during the step (not used
##              here; the preview and, later, the game read it)
##
## Pixels are only copied: no scaling, rotation, smoothing or new colours. The
## same recipe always bakes the same PNG. It never writes over original art:
## a recipe may only write a sheet that no pack or recolour anim owns.
## Checks (errors, the sheet isn't written): every frame's feet on feet_px
## unless "air"; nothing pushed off the frame edge; only source colours.
##
## Run: godot --headless --path . --script res://tools/compose_anim.gd [-- <recipe.json> ...]
## (no recipes given = every file in data/anim_recipes/). Then: godot --headless --path . --import

const JsonData := preload("res://scripts/core/json_data.gd")
const RECIPES_DIR := "res://data/anim_recipes"
const CATS_PATH := "res://data/cats.json"


func _initialize() -> void:
	var paths: Array[String] = []
	for a: String in OS.get_cmdline_user_args():
		paths.append(a if a.begins_with("res://") else "res://" + a)
	if paths.is_empty():
		paths = recipe_paths()
	var ok := not paths.is_empty()
	for p in paths:
		var r := bake_file(p)
		for e: String in r["errors"]:
			push_error("compose_anim: %s: %s" % [p, e])
		if not r["errors"].is_empty():
			ok = false
			continue
		var out: String = r["out"]
		var err: int = (r["image"] as Image).save_png(ProjectSettings.globalize_path(out))
		print("compose_anim: wrote %s (%d frames) err=%d" % [out, r["frames"], err])
		ok = ok and err == OK
	quit(0 if ok else 1)


## Every recipe file, sorted.
static func recipe_paths() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(RECIPES_DIR):
		if f.ends_with(".json"):
			out.append("%s/%s" % [RECIPES_DIR, f])
	out.sort()
	return out


## Bakes one recipe. Returns {image, out, frames, errors}.
static func bake_file(path: String) -> Dictionary:
	var recipe := JsonData.load_dict(path)
	var cats := JsonData.load_dict(CATS_PATH)
	return bake(recipe, cats)


static func bake(recipe: Dictionary, cats: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var res := {"image": null, "out": "", "frames": 0, "errors": errors}
	if recipe.is_empty() or not recipe.has("cat") or not recipe.has("anim") or not recipe.has("steps"):
		errors.append("a recipe needs cat, anim and steps")
		return res
	var fpx := int(cats.get("frame_px", 50))
	var feet := int(cats.get("feet_px", 32))
	var cat: String = recipe["cat"]
	var anim: String = recipe["anim"]
	var out := "res://art/cats/%s_%s.png" % [cat, anim]
	res["out"] = out
	# Never write over original art: a pack sheet or a recolour belongs to
	# its anim in cats.json; only an anim that names this recipe may be ours.
	var owned: Dictionary = cats.get("cats", {}).get(cat, {}).get("anims", {}).get(anim, {})
	if not owned.is_empty() and not owned.has("recipe"):
		errors.append("%s is original art (cats.json %s.%s has no \"recipe\"); pick another name" % [out, cat, anim])
		return res
	var sources := {}
	var palette := {}
	var frames: Array[Image] = []
	for i in (recipe["steps"] as Array).size():
		var step: Dictionary = recipe["steps"][i]
		var from: String = step.get("from", "")
		if from == anim:
			errors.append("step %d: a recipe can't read its own output" % i)
			continue
		if not sources.has(from):
			var src_path := "res://art/cats/%s_%s.png" % [cat, from]
			var img := Image.load_from_file(ProjectSettings.globalize_path(src_path))
			if img == null or img.is_empty():
				errors.append("step %d: no sheet %s" % [i, src_path])
				continue
			img.convert(Image.FORMAT_RGBA8)
			sources[from] = img
			_add_colours(img, palette)
		var sheet: Image = sources[from]
		var n := sheet.get_width() / fpx
		var fi := int(step.get("frame", 0))
		if fi < 0 or fi >= n:
			errors.append("step %d: %s has frames 0..%d, not %d" % [i, from, n - 1, fi])
			continue
		var frame := sheet.get_region(Rect2i(fi * fpx, 0, fpx, fpx))
		for reg: Dictionary in step.get("regions", []):
			_move_region(frame, reg, i, errors)
		if step.get("flip", false):
			frame.flip_x()
		var sh: Array = step.get("shift", [0, 0])
		frame = _shifted(frame, int(sh[0]), int(sh[1]), i, errors)
		var used := frame.get_used_rect()
		if used.size == Vector2i.ZERO:
			errors.append("step %d: the frame is empty" % i)
		elif not step.get("air", false) and used.end.y != feet:
			errors.append("step %d: feet on row %d, not %d (mark it \"air\" if she's off the ground)" % [i, used.end.y, feet])
		for t in maxi(1, int(step.get("ticks", 1))):
			frames.append(frame)
	if not errors.is_empty():
		return res
	var outimg := Image.create(fpx * frames.size(), fpx, false, Image.FORMAT_RGBA8)
	for k in frames.size():
		outimg.blit_rect(frames[k], Rect2i(0, 0, fpx, fpx), Vector2i(k * fpx, 0))
	var extra := {}
	_add_colours(outimg, extra)
	for c: String in extra:
		if not palette.has(c):
			errors.append("colour %s isn't in the source sheets" % c)
	res["image"] = outimg
	res["frames"] = frames.size()
	return res


## Moves the opaque pixels inside reg.rect by reg.by, in place.
static func _move_region(frame: Image, reg: Dictionary, i: int, errors: Array[String]) -> void:
	var r: Array = reg.get("rect", [])
	var by: Array = reg.get("by", [0, 0])
	if r.size() != 4 or by.size() != 2:
		errors.append("step %d: a region needs rect [x, y, w, h] and by [dx, dy]" % i)
		return
	var rect := Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
	var d := Vector2i(int(by[0]), int(by[1]))
	var under: bool = reg.get("under", false)
	var picked: Array = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if x < 0 or y < 0 or x >= frame.get_width() or y >= frame.get_height():
				continue
			var c := frame.get_pixel(x, y)
			if c.a > 0.0:
				picked.append([Vector2i(x, y), c])
	for p: Array in picked:
		frame.set_pixelv(p[0], Color(0, 0, 0, 0))
	for p: Array in picked:
		var to: Vector2i = p[0] + d
		if to.x < 0 or to.y < 0 or to.x >= frame.get_width() or to.y >= frame.get_height():
			errors.append("step %d: a region pixel moved off the frame" % i)
			return
		if under and frame.get_pixelv(to).a > 0.0:
			continue
		frame.set_pixelv(to, p[1])


static func _shifted(frame: Image, dx: int, dy: int, i: int, errors: Array[String]) -> Image:
	if dx == 0 and dy == 0:
		return frame
	var used := frame.get_used_rect()
	var moved := Rect2i(used.position + Vector2i(dx, dy), used.size)
	if not Rect2i(Vector2i.ZERO, frame.get_size()).encloses(moved):
		errors.append("step %d: the shift pushes her off the frame" % i)
		return frame
	var out := Image.create(frame.get_width(), frame.get_height(), false, Image.FORMAT_RGBA8)
	out.blit_rect(frame, used, moved.position)
	return out


static func _add_colours(img: Image, into: Dictionary) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				into[c.to_html(true)] = true
