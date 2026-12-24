extends RefCounted
## Animation requests (data/anim_requests.json): an animation Max asked for,
## in versions A, B, C to compare and pick from in the gallery's Animations
## tab. Each version is drawn from its steps when the gallery needs it
## (scripts/core/anim_recipe.gd); none of them is in the game until Claude
## turns the picked one into a recipe animation. Plain data, no Nodes.
## preload(), no class_name.
##
## The list comes from the build, or from use_live(text): the same file on
## the anim-requests branch, which the gallery reads on the web. A pick is
## remembered on this device only (picks_path) so the gallery can show it;
## Max tells Claude the words from pick_text().

const JsonData := preload("res://scripts/core/json_data.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const AnimRecipe := preload("res://scripts/core/anim_recipe.gd")
const PATH := "res://data/anim_requests.json"
const CATS_PATH := "res://data/cats.json"
## More than this many requests or versions isn't a list to pick from.
const MAX_REQUESTS := 12
const MAX_VERSIONS := 3

## Where picks are kept on this device (tests point it elsewhere).
static var picks_path := "user://anim_picks.json"
static var _data: Dictionary = {}
static var _cats: Dictionary = {}
static var _textures: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JsonData.load_dict(PATH)
	return _data


static func _cats_json() -> Dictionary:
	if _cats.is_empty():
		_cats = JsonData.load_dict(CATS_PATH)
	return _cats


## Back to the build's list (tests).
static func reset() -> void:
	_data = {}
	_cats = {}
	_textures = {}


static func live_url() -> String:
	return str(data().get("live_url", ""))


## Takes the list from `text` (the live file). Returns whether it changed;
## anything that isn't a requests file is ignored.
static func use_live(text: String) -> bool:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return false
	var d: Dictionary = json.data
	if not d.get("requests", null) is Array or JSON.stringify(d["requests"]) == JSON.stringify(data().get("requests", [])):
		return false
	var url := live_url()
	_data = {"live_url": url, "requests": d["requests"]}
	_textures = {}
	return true


## The requests still open: [{"id", "cat", "anim", "label", "idea",
## "versions": [{"key", "note", "fps", "steps"}]}]. Left out: a cat we don't
## have, an anim the cat already has (it was picked), broken entries.
static func open_requests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Variant in data().get("requests", []):
		if not r is Dictionary or out.size() >= MAX_REQUESTS:
			continue
		var spec: Dictionary = _cats_json().get("cats", {}).get(str(r.get("cat", "")), {})
		var anim := str(r.get("anim", ""))
		if str(r.get("id", "")) == "" or spec.is_empty() or anim == "" or spec.get("anims", {}).has(anim):
			continue
		var versions: Array = []
		if r.get("versions", null) is Array:
			versions = (r["versions"] as Array).filter(func(v: Variant) -> bool:
				return v is Dictionary and str(v.get("key", "")) != "" and v.get("steps", null) is Array).slice(0, MAX_VERSIONS)
		if versions.is_empty():
			continue
		out.append({
			"id": str(r["id"]), "cat": str(r["cat"]), "anim": anim,
			"label": str(r.get("label", anim.capitalize())).left(40),
			"idea": str(r.get("idea", "")).left(120),
			"versions": versions,
		})
	return out


## Draws one version: {image, frames, errors}.
static func draw(request: Dictionary, version: Dictionary) -> Dictionary:
	var cat := str(request["cat"])
	return AnimRecipe.draw({"anim": request["anim"], "steps": version["steps"]},
		int(_cats_json().get("frame_px", 50)), int(_cats_json().get("feet_px", 32)),
		func(from: String) -> Image: return _sheet(cat, from))


static func _sheet(cat: String, anim: String) -> Image:
	if not _cats_json().get("cats", {}).get(cat, {}).get("anims", {}).has(anim):
		return null
	var tex := AssetCatalog.texture("cat.%s.%s" % [cat, anim])
	if tex == null or AssetCatalog.is_placeholder(tex):
		return null
	var img := tex.get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


## A version as cat_anim.gd keeps an animation: {"texture", "frames", "fps",
## "stride_px", "loops"}, drawn once. {} if it can't be drawn.
static func anim_spec(request: Dictionary, version: Dictionary) -> Dictionary:
	var key := "%s.%s" % [request["id"], version["key"]]
	if not _textures.has(key):
		var r := draw(request, version)
		for e: String in r["errors"]:
			push_warning("anim_requests: %s: %s" % [key, e])
		_textures[key] = {} if r["image"] == null else {
			"texture": ImageTexture.create_from_image(r["image"]),
			"frames": int(r["frames"]),
			"fps": clampf(float(version.get("fps", 10.0)), 1.0, 30.0),
			"stride_px": 0.0,
			"loops": 1,
		}
	return _textures[key]


# --- Picks ----------------------------------------------------------------

static func _picks() -> Dictionary:
	if not FileAccess.file_exists(picks_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(picks_path))
	return parsed if parsed is Dictionary else {}


## The version picked on this device ("" for none).
static func picked(request_id: String) -> String:
	return str(_picks().get(request_id, ""))


static func pick(request_id: String, key: String) -> bool:
	var p := _picks()
	p[request_id] = key
	var fa := FileAccess.open(picks_path, FileAccess.WRITE)
	if fa == null:
		return false
	fa.store_string(JSON.stringify(p))
	fa.close()
	return true


## What Max sends Claude: "Tail-up hello B".
static func pick_text(request: Dictionary, key: String) -> String:
	return "%s %s" % [request["label"], key]
