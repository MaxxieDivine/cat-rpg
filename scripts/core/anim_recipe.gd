extends RefCounted
## Draws a cat animation from a recipe: which of the cat's own frames to show,
## for how long, and what to move by whole pixels. Used by
## tools/compose_anim.gd (bakes data/anim_recipes/ into art/cats/) and by the
## gallery, which draws the versions of an animation request
## (scripts/core/anim_requests.gd) on the spot. Plain data, no Nodes.
## preload(), no class_name.
##
## A recipe: {"cat": id, "anim": name, "fps": n, "steps": [step, ...]}. A step:
##   "from":    a source anim of the same cat (default "idle")
##   "frame":   which frame of it (default 0)
##   "ticks":   how many frames of the output it lasts (default 1; a sheet can't
##              hold frames for different lengths, so a frame is repeated)
##   Parts, only on idle frame 0 (every standing cat is drawn in the same
##   place there, so one recipe works on all of them):
##     "head":   [dx, dy], the head moves and the neck follows
##     "drop":   the shoulders sink this many px (0 to 2) with the head
##     "tongue": true shows a tongue pixel under the muzzle
##     "eyes":   "shut" closes the eye
##     "tail":   a shape from TAILS, or [[dx, dy], ...] pixels from the top of
##               the rump outward (dx < 0 is behind the cat, dy < 0 is up)
##     "paw":    [dx, dy], the near front leg reaches: its paw moves this far
##               and the leg bends after it
##   "regions": [{"rect": [x, y, w, h], "by": [dx, dy], "under": bool}, ...]
##              each moves the opaque pixels inside rect by whole pixels; they
##              leave their old place, and land on top of the frame (or under
##              what's there, with "under": true). Done in source frame space,
##              after the parts, in order, before the flip and the shift.
##   "flip":    mirror the frame left to right
##   "shift":   [dx, dy] whole pixels for the whole frame
##   "air":     the cat is off the ground in this step (the feet check skips it)
##   "move_px": how far the cat travels in the world during the step (not used
##              here; the preview and, later, the game read it)
##
## Pixels are only moved: no scaling, rotation, smoothing or new colours (but
## the tongue's red). The same recipe always draws the same frames. Checks
## (errors, no image): feet on feet_px unless "air"; nothing off the frame;
## only the cat's own colours; not too long.

const AnimGen := preload("res://scripts/core/anim_gen.gd")

const MAX_STEPS := 80
const MAX_FRAMES := 120
const PARTS: Array[String] = ["head", "drop", "tongue", "eyes", "tail", "paw"]
## The top of the rump on idle frame 0: tails start here.
const RUMP := Vector2i(20, 23)
## Where the tail hangs, the near front leg and the eye on idle frame 0.
const TAIL_RECT := Rect2i(12, 28, 8, 3)
const PAW_RECT := Rect2i(31, 28, 2, 4)
const EYE := Vector2i(33, 21)
const TAILS := {
	"level": [[-1, 1], [-2, 1], [-3, 1], [-4, 0], [-5, 0], [-6, 0]],
	"low": [[-1, 3], [-2, 4], [-3, 5], [-4, 5], [-5, 5], [-6, 4]],
	"up": [[-1, 1], [-2, 0], [-2, -1], [-2, -2], [-2, -3], [-3, -4], [-3, -5]],
	"up_back": [[-1, 1], [-2, 0], [-2, -1], [-3, -2], [-3, -3], [-4, -4], [-5, -4]],
	"up_front": [[-1, 1], [-2, 0], [-2, -1], [-2, -2], [-2, -3], [-2, -4], [-1, -5]],
	"hook": [[-1, 1], [-2, 0], [-2, -1], [-2, -2], [-2, -3], [-1, -4], [0, -4]],
}


## Draws `recipe`. `sheet_of` gives the RGBA8 sheet of one of the cat's anims
## (anim name -> Image, null if there's none). Returns {image, frames, errors}.
static func draw(recipe: Dictionary, frame_px: int, feet_px: int, sheet_of: Callable) -> Dictionary:
	var errors: Array[String] = []
	var res := {"image": null, "frames": 0, "errors": errors}
	var steps: Variant = recipe.get("steps", null)
	if not steps is Array or (steps as Array).is_empty():
		errors.append("a recipe needs steps")
		return res
	if (steps as Array).size() > MAX_STEPS:
		errors.append("more than %d steps" % MAX_STEPS)
		return res
	var sources := {}
	var palette := {}
	var frames: Array[Image] = []
	for i in (steps as Array).size():
		if not steps[i] is Dictionary:
			errors.append("step %d isn't an object" % i)
			continue
		var step: Dictionary = steps[i]
		var from := str(step.get("from", AnimGen.SOURCE_ANIM))
		if from == str(recipe.get("anim", "")):
			errors.append("step %d: a recipe can't read its own output" % i)
			continue
		if not sources.has(from):
			var img: Image = sheet_of.call(from)
			if img == null or img.is_empty():
				errors.append("step %d: no sheet for %s" % [i, from])
				continue
			sources[from] = img
			_add_colours(img, palette)
		var sheet: Image = sources[from]
		var n := sheet.get_width() / frame_px
		var fi := int(step.get("frame", 0))
		if fi < 0 or fi >= n:
			errors.append("step %d: %s has frames 0..%d, not %d" % [i, from, n - 1, fi])
			continue
		var frame := sheet.get_region(Rect2i(fi * frame_px, 0, frame_px, frame_px))
		if PARTS.any(func(p: String) -> bool: return step.has(p)):
			if from != AnimGen.SOURCE_ANIM or fi != 0:
				errors.append("step %d: parts only move on %s frame 0" % [i, AnimGen.SOURCE_ANIM])
				continue
			frame = _pose_parts(frame, step, i, errors)
			if step.get("tongue", false):
				palette[AnimGen.TONGUE.to_html(true)] = true
		var regions: Variant = step.get("regions", [])
		if not regions is Array or not (regions as Array).all(func(r: Variant) -> bool: return r is Dictionary):
			errors.append("step %d: regions is a list of {rect, by}" % i)
			continue
		for reg: Dictionary in regions:
			_move_region(frame, reg, i, errors)
		if step.get("flip", false):
			frame.flip_x()
		var sh := _pair(step.get("shift", [0, 0]), "shift", i, errors)
		frame = _shifted(frame, sh.x, sh.y, i, errors)
		var used := frame.get_used_rect()
		if used.size == Vector2i.ZERO:
			errors.append("step %d: the frame is empty" % i)
		elif not step.get("air", false) and used.end.y != feet_px:
			errors.append("step %d: feet on row %d, not %d (mark it \"air\" if she's off the ground)" % [i, used.end.y, feet_px])
		for t in clampi(int(step.get("ticks", 1)), 1, MAX_FRAMES):
			frames.append(frame)
		if frames.size() > MAX_FRAMES:
			errors.append("more than %d frames" % MAX_FRAMES)
			return res
	if not errors.is_empty():
		return res
	var out := Image.create(frame_px * frames.size(), frame_px, false, Image.FORMAT_RGBA8)
	for k in frames.size():
		out.blit_rect(frames[k], Rect2i(0, 0, frame_px, frame_px), Vector2i(k * frame_px, 0))
	var extra := {}
	_add_colours(out, extra)
	for c: String in extra:
		if not palette.has(c):
			errors.append("colour %s isn't in the source sheets" % c)
	if errors.is_empty():
		res["image"] = out
		res["frames"] = frames.size()
	return res


## Idle frame 0 with the step's parts moved.
static func _pose_parts(src: Image, step: Dictionary, i: int, errors: Array[String]) -> Image:
	var f := src.duplicate() as Image
	if str(step.get("eyes", "")) == "shut":
		f.set_pixelv(EYE, f.get_pixelv(EYE + Vector2i.LEFT))
	var head := _pair(step.get("head", [0, 0]), "head", i, errors)
	var drop := clampi(int(step.get("drop", 0)), 0, 2)
	f = AnimGen.pose(f, head.x, head.y, bool(step.get("tongue", false)), drop)
	if step.has("tail"):
		_pose_tail(f, src, step["tail"], i, errors)
	if step.has("paw"):
		var by := _pair(step["paw"], "paw", i, errors)
		f.fill_rect(PAW_RECT, Color.TRANSPARENT)
		for r in PAW_RECT.size.y:
			# The leg bends: each row down it goes more of the way.
			var share := float(r + 1) / PAW_RECT.size.y
			for x in PAW_RECT.size.x:
				var at := PAW_RECT.position + Vector2i(x, r)
				var c := src.get_pixelv(at)
				if c.a > 0.0:
					_put(f, at + Vector2i(roundi(by.x * share), roundi(by.y * share)), c, "paw", i, errors)
	return f


## Lifts the hanging tail off and draws it in another shape, in its own
## colours from root to tip.
static func _pose_tail(f: Image, src: Image, shape: Variant, i: int, errors: Array[String]) -> void:
	var points: Array = []
	if shape is Array:
		points = shape
	elif TAILS.has(str(shape)):
		points = TAILS[str(shape)]
	else:
		errors.append("step %d: no tail shape \"%s\"" % [i, shape])
		return
	var colours: Array[Color] = []
	for y in range(TAIL_RECT.position.y, TAIL_RECT.end.y):
		for x in range(TAIL_RECT.end.x - 1, TAIL_RECT.position.x - 1, -1):
			var c := src.get_pixel(x, y)
			if c.a > 0.0:
				colours.append(c)
	if colours.is_empty() or points.size() < 2:
		errors.append("step %d: a tail needs at least 2 pixels" % i)
		return
	f.fill_rect(TAIL_RECT, Color.TRANSPARENT)
	for k in points.size():
		var p := _pair(points[k], "tail", i, errors)
		_put(f, RUMP + p, colours[k * (colours.size() - 1) / (points.size() - 1)], "tail", i, errors)


static func _put(f: Image, at: Vector2i, c: Color, what: String, i: int, errors: Array[String]) -> void:
	if Rect2i(Vector2i.ZERO, f.get_size()).has_point(at):
		f.set_pixelv(at, c)
	else:
		errors.append("step %d: the %s goes off the frame" % [i, what])


static func _pair(v: Variant, what: String, i: int, errors: Array[String]) -> Vector2i:
	if v is Array and (v as Array).size() == 2 and (v[0] is float or v[0] is int) and (v[1] is float or v[1] is int):
		return Vector2i(int(v[0]), int(v[1]))
	errors.append("step %d: %s needs [dx, dy]" % [i, what])
	return Vector2i.ZERO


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
