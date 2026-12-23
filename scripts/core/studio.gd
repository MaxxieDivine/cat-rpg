extends RefCounted
## Cat Studio, stage 1 (scripts/view/studio.gd): what the viewer shows, read
## from the data the game already has, so a new cat or animation appears
## with no Studio edit. Plain data, no Nodes. preload(), no class_name.
##
## Cats: every cat in data/cats.json, in its order (named cats and the
## extras: the fox, sleepers, captives, rogues), each with its name (the
## speaker name from data/speakers.json, which may hold a {name_<id>}
## placeholder, else the id in words) and its animations in cats.json order:
## speed (fps, or stride_px for walked anims), loops, and where the frames
## come from ("pack", "recolour" of another cat, "recipe", or "generated":
## kept in the Studio's Generate, made from the idle frame by anim_gen.gd).
## Frames: the part of a sheet worth looking at (used_rect) and the colours
## a frame uses (colours), both from an Image so they run headless.

const JsonData := preload("res://scripts/core/json_data.gd")
const AnimGen := preload("res://scripts/core/anim_gen.gd")
const CATS_PATH := "res://data/cats.json"
const SPEAKERS_PATH := "res://data/speakers.json"

var _cats: Dictionary
var _speakers: Dictionary


func _init(cats: Dictionary = {}, speakers: Dictionary = {}) -> void:
	_cats = cats if not cats.is_empty() else JsonData.load_dict(CATS_PATH)
	_speakers = speakers if not speakers.is_empty() else JsonData.load_dict(SPEAKERS_PATH)


func frame_px() -> int:
	return int(_cats.get("frame_px", 50))


func feet_px() -> int:
	return int(_cats.get("feet_px", frame_px()))


## [{"id", "name", "anims": [{"name", "fps", "stride_px", "loops", "made"
## ("pack" / "recolour" / "recipe"), "from" (the recoloured cat's id, else
## "")}]}] in cats.json order. Cats with no animations are left out.
func cats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var specs: Dictionary = _cats.get("cats", {})
	for id: String in specs:
		var spec: Dictionary = specs[id]
		var cat_from := str(spec.get("recolor", {}).get("from", ""))
		var anims: Array[Dictionary] = []
		for n: String in spec.get("anims", {}):
			var a: Dictionary = spec["anims"][n]
			var made := "pack"
			var from := ""
			if a.has("recipe"):
				made = "recipe"
			elif a.has("recolor"):
				made = "recolour"
				from = str(a["recolor"].get("from", ""))
			elif cat_from != "":
				made = "recolour"
				from = cat_from
			anims.append({
				"name": n,
				"fps": float(a.get("fps", 0.0)),
				"stride_px": float(a.get("stride_px", 0.0)),
				"loops": int(a.get("loops", 0)),
				"made": made,
				"from": from,
			})
		# Kept in Generate (scripts/core/anim_gen.gd): made from the idle frame.
		for n: String in AnimGen.kept_for(id):
			if specs[id].get("anims", {}).has(n):
				continue
			var sp := AnimGen.spec(n)
			anims.append({"name": n, "fps": float(sp["fps"]), "stride_px": 0.0, "loops": int(sp["loops"]), "made": "generated", "from": ""})
		if anims.is_empty():
			continue
		out.append({"id": id, "name": cat_name(id), "anims": anims})
	return out


## The cat's speaker name (may hold a {name_<id>} placeholder), else its id
## in words ("sleeper_a" -> "Sleeper a").
func cat_name(id: String) -> String:
	var sp: Dictionary = _speakers.get(id, {})
	if sp.has("name"):
		return str(sp["name"])
	return id.replace("_", " ").capitalize()


## Frames per second an animation plays at: its fps, or for a walked anim
## (stride_px) the frames the player's walk (run for "run") covers.
static func play_fps(anim: Dictionary, player: Dictionary) -> float:
	var stride := float(anim.get("stride_px", 0.0))
	if stride > 0.0:
		var speed := float(player.get("run_speed" if anim.get("name", "") == "run" else "walk_speed", 70.0))
		return speed / stride
	return maxf(0.1, float(anim.get("fps", 8.0)))


## Number of frames in a sheet of square frame_px frames in a row.
static func frame_count(img: Image, fpx: int) -> int:
	if img == null or fpx <= 0:
		return 1
	return maxi(1, img.get_width() / fpx)


## The part of every frame worth showing, in frame-local px: all the
## frames' opaque pixels together, grown by `margin` and always reaching the
## feet row, kept inside the frame. Shows the whole frame for an empty sheet.
static func used_rect(img: Image, fpx: int, feet: int, margin: int = 2) -> Rect2i:
	var full := Rect2i(0, 0, fpx, fpx)
	if img == null or img.is_empty():
		return full
	var r := Rect2i()
	var any := false
	for f in frame_count(img, fpx):
		var u := img.get_region(Rect2i(f * fpx, 0, fpx, mini(fpx, img.get_height()))).get_used_rect()
		if u.size == Vector2i.ZERO:
			continue
		r = u if not any else r.merge(u)
		any = true
	if not any:
		return full
	r = r.grow(margin)
	# The feet line sits under row feet - 1: keep a row below it in view.
	r = r.merge(Rect2i(r.position.x, feet, r.size.x, 1))
	return r.intersection(full)


## The colours frame `f` uses: [{"color", "hex" ("#rrggbb"), "count"
## (pixels)}], lightest first (ties by hex), fully transparent pixels left
## out.
static func colours(img: Image, fpx: int, f: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if img == null or img.is_empty():
		return out
	var counts := {}
	var x0 := f * fpx
	for y in mini(fpx, img.get_height()):
		for x in range(x0, mini(x0 + fpx, img.get_width())):
			var c := img.get_pixel(x, y)
			if c.a8 == 0:
				continue
			var hex := "#" + c.to_html(false)
			counts[hex] = int(counts.get(hex, 0)) + 1
	for hex: String in counts:
		out.append({"color": Color(hex), "hex": hex, "count": counts[hex]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var la: float = (a["color"] as Color).get_luminance()
		var lb: float = (b["color"] as Color).get_luminance()
		if not is_equal_approx(la, lb):
			return la > lb
		return str(a["hex"]) < str(b["hex"]))
	return out


## The frame shown `t` seconds into an animation of `frames` frames at
## `fps`: loops forever, or for a one-shot (`loops` > 0) stops on its last
## frame.
static func frame_at(t: float, fps: float, frames: int, loops: int) -> int:
	var n := maxi(1, frames)
	var f := int(floorf(maxf(0.0, t) * fps))
	if loops > 0:
		f = mini(f, n * loops - 1)
	return f % n
