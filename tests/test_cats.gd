extends "res://tests/test_base.gd"
## The animated cats (data/cats.json, art/cats/ from the Pet Cats Pack) and
## the animator (scripts/view/cat_anim.gd).

const JsonData := preload("res://scripts/core/json_data.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const CatAnim := preload("res://scripts/view/cat_anim.gd")
const ComposeAnim := preload("res://tools/compose_anim.gd")

## Animations each behaviour (world.json) needs.
const NEEDS := {"sit": [], "lie": ["lie_down"], "pace": ["idle", "walk"], "stand": []}


func _cats() -> Dictionary:
	return JsonData.load_dict("res://data/cats.json")


func test_every_sheet_loads_with_whole_frames_and_feet_on_the_row() -> void:
	AssetCatalog.reset()
	var d := _cats()
	var fpx := int(d["frame_px"])
	for id: String in d["cats"]:
		for anim: String in d["cats"][id]["anims"]:
			var key := "cat.%s.%s" % [id, anim]
			var tex := AssetCatalog.texture(key)
			if not check(not AssetCatalog.is_placeholder(tex), "%s loads (run tools/import_cats.gd)" % key):
				continue
			check_eq(tex.get_height(), fpx, "%s is one row of %d px frames" % [key, fpx])
			check_eq(tex.get_width() % fpx, 0, "%s: whole frames" % key)
			check_eq(tex.get_image().get_used_rect().end.y, int(d["feet_px"]), "%s: feet on row %d" % [key, d["feet_px"]])


func test_fern_and_every_npc_cat_have_what_they_need() -> void:
	var cats: Dictionary = _cats()["cats"]
	for a in ["idle", "walk", "run", "meow"]:
		check(cats["fern"]["anims"].has(a), "Fern has %s" % a)
	var w := JsonData.load_dict("res://data/world.json")
	for npc: Dictionary in w["npcs"]:
		if not check(cats.has(npc["id"]), "%s is in cats.json" % npc["id"]):
			continue
		for a: String in NEEDS[npc.get("behavior", "stand")]:
			check(cats[npc["id"]]["anims"].has(a), "%s (%s) has %s" % [npc["id"], npc["behavior"], a])
	for id: String in cats:
		for f: String in cats[id].get("fidgets", []):
			var a: Dictionary = cats[id]["anims"].get(f, {})
			check(int(a.get("loops", 0)) > 0, "%s fidget %s is a one-shot" % [id, f])


func test_one_shots_finish_and_loops_wrap() -> void:
	var c := CatAnim.new()
	c.setup("fern")
	check_eq(c.anim, "idle", "starts in the resting pose")
	var idle: Dictionary = c.anims["idle"]
	c.step((idle["frames"] + 1) / idle["fps"])
	check_eq(c.current_frame(), 1, "idle loops back to the start")
	check(not c.finished(), "a loop never finishes")
	c.play("meow", true)
	var meow: Dictionary = c.anims["meow"]
	c.step((meow["frames"] - 0.5) / meow["fps"])
	check(not c.finished(), "meow still playing")
	c.step(1.0 / meow["fps"])
	check(c.finished(), "meow finished")
	check_eq(c.current_frame(), meow["frames"] - 1, "a finished one-shot holds its last frame")
	c.show_stride("walk", c.anims["walk"]["stride_px"] * 3.0)
	check_eq([c.anim, c.current_frame()], ["walk", 3], "walk frame follows distance")
	c.hold("run", -1)
	check_eq(c.current_frame(), c.anims["run"]["frames"] - 1, "hold(-1) shows the last frame")
	check_eq(c.region_rect.size, Vector2(c.frame_px, c.frame_px), "shows one frame")
	c.free()


## Recoloured placeholder cats (cats.json "recolor") match what
## tools/recolor_cats.gd bakes from their source sheets.
func test_recoloured_cats_are_fresh() -> void:
	var Recolor = load("res://tools/recolor_cats.gd")
	var cats: Dictionary = _cats()["cats"]
	for id: String in cats:
		for a: String in cats[id]["anims"]:
			var rc: Dictionary = Recolor.recolor_for(cats[id], a)
			if rc.is_empty():
				continue
			var want: Image = Recolor.bake(rc, a)
			var have := Image.load_from_file(ProjectSettings.globalize_path("res://art/cats/%s_%s.png" % [id, a]))
			if not check(want != null and have != null and not have.is_empty(), "%s %s: both sheets exist" % [id, a]):
				continue
			have.convert(Image.FORMAT_RGBA8)
			check_eq(have.get_data(), want.get_data(), "%s %s is fresh (run tools/recolor_cats.gd)" % [id, a])


## Dialogue portraits (data/portraits.json) match what
## tools/make_portraits.gd bakes, and every speakers.json portrait key loads.
func test_portraits_are_fresh_and_load() -> void:
	var Make = load("res://tools/make_portraits.gd")
	var cfg: Dictionary = Make.config()
	var size := int(cfg["size"])
	for id: String in cfg["portraits"]:
		var want: Image = Make.bake(cfg, id)
		var have := Image.load_from_file(ProjectSettings.globalize_path("res://art/portraits/%s.png" % id))
		if not check(want != null and have != null and not have.is_empty(), "%s: source and portrait exist" % id):
			continue
		have.convert(Image.FORMAT_RGBA8)
		check_eq(have.get_size(), Vector2i(size, size), "%s: %d px square" % [id, size])
		check_eq(have.get_data(), want.get_data(), "%s portrait is fresh (run tools/make_portraits.gd)" % id)
	var speakers: Dictionary = JsonData.load_dict("res://data/speakers.json")
	var portrait_px := int(JsonData.load_dict("res://data/tuning.json")["dialogue"]["portrait_px"])
	for sp: String in speakers:
		var key := str(speakers[sp].get("portrait", ""))
		if key == "":
			continue
		var tex: Texture2D = AssetCatalog.texture(key)
		check(tex != null and tex.get_width() == portrait_px - 2, "%s: portrait %s fills the square inside its border" % [sp, key])


## Sheets built by tools/compose_anim.gd match their recipes (run the tool
## after changing one), and the tool never writes over original art.
func test_composed_sheets_are_fresh_and_originals_safe() -> void:
	var cats := _cats()
	var n := 0
	for id: String in cats["cats"]:
		for anim: String in cats["cats"][id]["anims"]:
			var a: Dictionary = cats["cats"][id]["anims"][anim]
			if not a.has("recipe"):
				continue
			n += 1
			var r: Dictionary = ComposeAnim.bake_file(str(a["recipe"]))
			if not check((r["errors"] as Array).is_empty(), "%s.%s bakes: %s" % [id, anim, r["errors"]]):
				continue
			check_eq(r["out"], "res://art/cats/%s_%s.png" % [id, anim], "%s.%s: its recipe names it" % [id, anim])
			var on_disk := Image.load_from_file(ProjectSettings.globalize_path(r["out"]))
			on_disk.convert(Image.FORMAT_RGBA8)
			check(on_disk.get_data() == (r["image"] as Image).get_data(), "%s.%s is fresh (run tools/compose_anim.gd)" % [id, anim])
			check_eq(int(a.get("fps", 0)) > 0, true, "%s.%s is time-driven" % [id, anim])
	check(n >= 3, "Fern's new animations have recipes")
	var bad := JsonData.load_dict("res://data/anim_recipes/fern_stalk.json")
	bad["anim"] = "walk"
	var r: Dictionary = ComposeAnim.bake(bad, cats)
	check(not (r["errors"] as Array).is_empty() and r["image"] == null, "a recipe can't write over the pack's walk")
