extends SceneTree
## Builds a new cat animation out of frames we already have, from a recipe in
## data/anim_recipes/<cat>_<anim>.json, and writes it in the usual sheet format
## (art/cats/<cat>_<anim>.png: frame_px square frames in a row, facing right,
## feet on row feet_px; see data/cats.json). What a recipe can say, and the
## checks it must pass, are in scripts/core/anim_recipe.gd, which draws it.
## It never writes over original art: a recipe may only write a sheet that no
## pack or recolour anim owns.
##
## Run: godot --headless --path . --script res://tools/compose_anim.gd [-- <recipe.json> ...]
## (no recipes given = every file in data/anim_recipes/). Then: godot --headless --path . --import

const JsonData := preload("res://scripts/core/json_data.gd")
const AnimRecipe := preload("res://scripts/core/anim_recipe.gd")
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
	var drawn := AnimRecipe.draw(recipe, fpx, feet, func(from: String) -> Image: return _sheet(cat, from))
	errors.append_array(drawn["errors"])
	res["image"] = drawn["image"]
	res["frames"] = drawn["frames"]
	return res


## One of the cat's sheets, straight from the PNG (null if there's none).
static func _sheet(cat: String, anim: String) -> Image:
	var path := ProjectSettings.globalize_path("res://art/cats/%s_%s.png" % [cat, anim])
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
	return img
