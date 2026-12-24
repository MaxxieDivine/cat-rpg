extends RefCounted
## Cat Studio, Generate (scripts/view/studio.gd): new cat animations drafted
## from a cat's standing idle frame, so a tap in the Studio makes one with no
## drawing. Ideas, their poses and the animations kept for the game are in
## data/anim_ideas.json. Plain data, no Nodes. preload(), no class_name.
##
## A pose moves the head (the block at the top right of the cat, which faces
## right) forward and down by whole pixels, optionally lowers the shoulders
## and shows a tongue pixel, and fills the neck between shoulders and head
## in the cat's own colours (sampled from the frame), so every frame keeps
## the cat's palette (the tongue red is Fern's, from the pack's lick sheet).
##
## Kept animations: data/anim_ideas.json "kept" (in the game for everyone)
## plus user://studio_kept.json (kept on this device with the Studio's Keep
## button). cat_anim.gd and the Studio list them as ordinary animations of
## their cat; the frames are generated when first needed.

const JsonData := preload("res://scripts/core/json_data.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const IDEAS_PATH := "res://data/anim_ideas.json"
const CATS_PATH := "res://data/cats.json"
const TONGUE := Color("#a83e3e")
## The animation a draft starts from.
const SOURCE_ANIM := "idle"

## Where Keep saves on this device (tests point it elsewhere).
static var kept_path := "user://studio_kept.json"
static var _ideas: Dictionary = {}
static var _cats: Dictionary = {}
static var _textures: Dictionary = {}


static func _data() -> Dictionary:
	if _ideas.is_empty():
		_ideas = JsonData.load_dict(IDEAS_PATH)
	return _ideas


static func _cats_json() -> Dictionary:
	if _cats.is_empty():
		_cats = JsonData.load_dict(CATS_PATH)
	return _cats


## Forget cached data and textures (tests; after Keep / Toss).
static func reset() -> void:
	_ideas = {}
	_cats = {}
	_textures = {}


## [{"id", "label", "why", "fps", "steps"}] in data order.
static func ideas() -> Array:
	return _data().get("ideas", [])


static func idea(id: String) -> Dictionary:
	for i: Dictionary in ideas():
		if str(i["id"]) == id:
			return i
	return {}


## Whether a cat can generate: it has a standing idle animation.
static func can_generate(cat_id: String) -> bool:
	return _cats_json().get("cats", {}).get(cat_id, {}).get("anims", {}).has(SOURCE_ANIM)


## The ideas a cat can still generate (not already one of its animations).
static func ideas_for(cat_id: String) -> Array:
	if not can_generate(cat_id):
		return []
	var have: Dictionary = _cats_json().get("cats", {}).get(cat_id, {}).get("anims", {})
	var mine := kept_for(cat_id)
	return ideas().filter(func(i: Dictionary) -> bool: return not have.has(i["id"]) and not mine.has(i["id"]))


# --- Drafting -------------------------------------------------------------

## The animation sheet for `idea` drafted from frame 0 of `idle` (square
## `fpx` frames in a row): one frame per tick, so it plays at idea["fps"].
static func generate(idle: Image, fpx: int, the_idea: Dictionary) -> Image:
	var src := idle.get_region(Rect2i(0, 0, fpx, fpx))
	src.convert(Image.FORMAT_RGBA8)
	var poses: Array[Image] = []
	for st: Array in the_idea.get("steps", []):
		var p := pose(src, int(st[0]), int(st[1]), int(st[2]) == 1, int(st[3]))
		for t in maxi(1, int(st[4])):
			poses.append(p)
	if poses.is_empty():
		poses.append(src)
	var sheet := Image.create(fpx * poses.size(), fpx, false, Image.FORMAT_RGBA8)
	for i in poses.size():
		sheet.blit_rect(poses[i], Rect2i(0, 0, fpx, fpx), Vector2i(i * fpx, 0))
	return sheet


## One pose from a standing frame: head moved (dx, dy), shoulders lowered
## `drop` px, a tongue pixel under the muzzle if `tongue`. (0, 0, no tongue,
## no drop) is the frame unchanged.
static func pose(src: Image, dx: int, dy: int, tongue: bool, drop: int) -> Image:
	var f := src.duplicate() as Image
	if dx == 0 and dy == 0 and not tongue and drop == 0:
		return f
	var used := src.get_used_rect()
	if used.size == Vector2i.ZERO:
		return f
	var right := used.end.x - 1
	var top := used.position.y
	# The head: the 6x7 block at the cat's top right.
	var head_rect := Rect2i(right - 5, top - 1, 6, 7)
	var hx0 := head_rect.position.x
	var head := src.get_region(head_rect)
	# The cat's own colours for the neck: its top edge, body and belly.
	var col := hx0 - 2
	var outline := Color.TRANSPARENT
	var oy := top
	for y in range(top, src.get_height()):
		if src.get_pixel(col, y).a > 0.0:
			outline = src.get_pixel(col, y)
			oy = y
			break
	var body := src.get_pixel(col, mini(oy + 2, src.get_height() - 1))
	var belly := src.get_pixel(hx0 + 3, top + 7)
	if belly.a == 0.0:
		belly = body
	# Lift the head off (its chin and chest edge stay where it joins the
	# body).
	for y in range(head_rect.position.y, head_rect.end.y):
		for x in range(head_rect.position.x, head_rect.end.x):
			if x >= hx0 + 2 or y < top + 4:
				f.set_pixel(x, y, Color.TRANSPARENT)
	if drop > 0:
		var sh := Rect2i(hx0 - 5, top - 1, 8, 11)
		var part := f.get_region(sh)
		f.fill_rect(sh, Color.TRANSPARENT)
		f.blend_rect(part, Rect2i(Vector2i.ZERO, sh.size), sh.position + Vector2i(0, drop))
	var hx := hx0 + dx
	var hy := head_rect.position.y + dy
	# The neck: from the shoulders (top + 4 to top + 9) to under the head.
	var top0 := top + 4 + drop
	var bot0 := top + 9 + drop
	var x0 := hx0 - 2
	var x1 := hx + 2
	for x in range(x0, x1 + 1):
		var t := float(x - x0) / float(maxi(1, x1 - x0))
		var ytop := roundi(lerpf(top0, hy + 3, t))
		var ybot := roundi(lerpf(bot0, hy + 6, t))
		for y in range(ytop, ybot + 1):
			_put(f, x, y, body)
		_put(f, x, ytop, outline)
		_put(f, x, ybot, belly)
	f.blend_rect(head, Rect2i(Vector2i.ZERO, head_rect.size), Vector2i(hx, hy))
	if tongue:
		_put(f, hx + 4, hy + 7, TONGUE)
	return f


static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


## A cat's draft sheet for idea `id`, from its idle art (null if it can't).
static func draft(cat_id: String, id: String) -> Image:
	var the_idea := idea(id)
	if the_idea.is_empty() or not can_generate(cat_id):
		return null
	var tex := AssetCatalog.texture("cat.%s.%s" % [cat_id, SOURCE_ANIM])
	if tex == null or AssetCatalog.is_placeholder(tex):
		return null
	var fpx := int(_cats_json().get("frame_px", 50))
	return generate(tex.get_image(), fpx, the_idea)


## A kept animation's texture (generated once, then cached).
static func texture(cat_id: String, id: String) -> Texture2D:
	var key := "%s.%s" % [cat_id, id]
	if not _textures.has(key):
		var img := draft(cat_id, id)
		_textures[key] = ImageTexture.create_from_image(img) if img != null else AssetCatalog.placeholder()
	return _textures[key]


## cats.json-style spec for a kept animation: {"fps", "loops"} (a one-shot
## by default, so the game can wait for it to finish; the Studio loops it).
static func spec(id: String) -> Dictionary:
	return {"fps": float(idea(id).get("fps", 10.0)), "loops": int(idea(id).get("loops", 1))}


# --- Keep / Toss -----------------------------------------------------------

## Animations kept for cat `cat_id`, in the game for everyone first, then on
## this device; only ideas that still exist and that the cat can generate.
static func kept_for(cat_id: String) -> Array[String]:
	var out: Array[String] = []
	if not can_generate(cat_id):
		return out
	for k: Dictionary in _data().get("kept", []) + _device_kept():
		var id := str(k.get("anim", ""))
		if str(k.get("cat", "")) == cat_id and not idea(id).is_empty() and not out.has(id):
			out.append(id)
	return out


## Whether `id` is kept for everyone (data/anim_ideas.json), not only here.
static func kept_in_game(cat_id: String, id: String) -> bool:
	for k: Dictionary in _data().get("kept", []):
		if str(k.get("cat", "")) == cat_id and str(k.get("anim", "")) == id:
			return true
	return false


static func _device_kept() -> Array:
	if not FileAccess.file_exists(kept_path):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(kept_path))
	return parsed if parsed is Array else []


## Keeps a draft on this device: from now on it's one of the cat's
## animations (the Studio lists it, cat_anim.gd can play it). Returns
## whether it saved.
static func keep(cat_id: String, id: String) -> bool:
	if idea(id).is_empty() or not can_generate(cat_id):
		return false
	var list := _device_kept()
	for k: Dictionary in list:
		if str(k.get("cat", "")) == cat_id and str(k.get("anim", "")) == id:
			return true
	list.append({"cat": cat_id, "anim": id})
	return _save(list)


## Takes a kept animation off this device (one kept for everyone stays).
static func toss(cat_id: String, id: String) -> bool:
	var list := _device_kept().filter(func(k: Dictionary) -> bool:
		return not (str(k.get("cat", "")) == cat_id and str(k.get("anim", "")) == id))
	_textures.erase("%s.%s" % [cat_id, id])
	return _save(list)


static func _save(list: Array) -> bool:
	var fa := FileAccess.open(kept_path, FileAccess.WRITE)
	if fa == null:
		return false
	fa.store_string(JSON.stringify(list))
	fa.close()
	return true
