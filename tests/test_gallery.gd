extends "res://tests/test_base.gd"
## The gallery's lists (scripts/core/gallery.gd): every outdoor area in
## walking order and every named cat, straight from the data, so a new area
## or cat shows up with no gallery edit.

const GalleryData := preload("res://scripts/core/gallery.gd")
const Areas := preload("res://scripts/core/areas.gd")
const JsonData := preload("res://scripts/core/json_data.gd")


func test_every_outdoor_area_and_no_den() -> void:
	var areas := Areas.new()
	var ids: Array = GalleryData.new(areas).areas().map(func(a: Dictionary) -> String: return a["id"])
	for id in areas.ids():
		var d: Dictionary = areas.area_data(id)
		check_eq(ids.has(id), d.has("size") and not d.has("interior"), "%s listed only if outdoor" % id)
	check(not ids.has("apprentices_den") and not ids.has("prisoner_den"), "no dens")
	var seen := {}
	for id in ids:
		check(not seen.has(id), "%s listed once" % id)
		seen[id] = true


func test_areas_in_walking_order_from_camp() -> void:
	var ids: Array = GalleryData.new().areas().map(func(a: Dictionary) -> String: return a["id"])
	check_eq(ids.slice(0, 4), ["camp", "hunting_grounds", "hunting_grounds_2", "rogue_camp"], "camp, then out along the exits")


func test_area_entries_carry_name_size_and_ground() -> void:
	for a in GalleryData.new().areas():
		check(str(a["name"]) != "" and a["name"] != a["id"], "%s has its layout name" % a["id"])
		check(a["size"] is Vector2 and a["size"].x > 0.0, "%s has a size" % a["id"])
		check(str(a["ground_art"]).begins_with("ground."), "%s has a ground picture" % a["id"])


func test_a_new_area_appears_by_itself() -> void:
	# A made-up areas.json with one more outdoor area joined to camp, and an
	# area no exit reaches: both listed, reachable first.
	var data := JsonData.load_dict("res://data/areas.json")
	data["areas"]["zz_lonely"] = {"file": "res://data/rogue_camp.json"}
	var ids: Array = GalleryData.new(Areas.new(data)).areas().map(func(a: Dictionary) -> String: return a["id"])
	check(ids.has("zz_lonely"), "a new outdoor area is listed")
	check_eq(ids[-1], "zz_lonely", "an area no exit reaches comes last")


func test_named_cats_in_speaker_order() -> void:
	var speakers := JsonData.load_dict("res://data/speakers.json")
	var cats := JsonData.load_dict("res://data/cats.json")["cats"] as Dictionary
	var list := GalleryData.new().cats()
	var ids: Array = list.map(func(c: Dictionary) -> String: return c["id"])
	var expected: Array = []
	for id: String in speakers:
		if cats.has(id):
			expected.append(id)
	check_eq(ids, expected, "every speaker with art, in speakers.json order")
	check_eq(ids[0], "fern", "Fern first")
	check(ids.has("violet"), "Violet (no portrait yet) is in")
	for extra in ["fox", "sleeper_a", "rogue_a", "captive_a"]:
		check(not ids.has(extra), "%s (no speaker) left out" % extra)
	for c in list:
		var anims: Array = (cats[c["id"]]["anims"] as Dictionary).keys()
		check_eq(c["anims"], anims, "%s: every animation, resting pose first" % c["id"])
		check(Color.html_is_valid(str(c["color"])), "%s has a colour" % c["id"])


func test_a_new_cat_appears_by_itself() -> void:
	var speakers := JsonData.load_dict("res://data/speakers.json")
	var cats := JsonData.load_dict("res://data/cats.json")
	speakers["zz_new"] = {"name": "Newcat", "color": "#aabbcc", "voice": {"pitch": 1.1}}
	cats["cats"]["zz_new"] = {"anims": {"idle": {"file": "Idle", "fps": 7}}}
	var ids: Array = GalleryData.new(null, speakers, cats).cats().map(func(c: Dictionary) -> String: return c["id"])
	check(ids.has("zz_new"), "a new named cat is listed")


func test_new_animations_with_what_they_are_made_from() -> void:
	var cats := JsonData.load_dict("res://data/cats.json")["cats"] as Dictionary
	var list := GalleryData.new().new_anims()
	var by_id := {}
	for a in list:
		by_id[a["id"]] = a
	check_eq(by_id.get("fern.stalk", {}).get("sources", []), ["walk"], "stalk is made from the walk")
	check_eq(by_id.get("fern.pounce", {}).get("sources", []), ["idle", "stretch", "run"], "pounce: idle, stretch, run")
	check_eq(by_id.get("fern.tail_flick", {}).get("sources", []), ["idle"], "tail flick: idle")
	var expected := 0
	for id: String in cats:
		for n: String in cats[id]["anims"]:
			if cats[id]["anims"][n].has("recipe"):
				expected += 1
				check(by_id.has("%s.%s" % [id, n]), "%s.%s (a recipe) is listed" % [id, n])
	check_eq(list.size(), expected, "only recipe animations")
	check(not by_id.has("fern.walk"), "the pack's own animations aren't")


func test_a_new_animation_appears_by_itself() -> void:
	var cats := JsonData.load_dict("res://data/cats.json")
	cats["cats"]["wick"]["anims"]["zz_wave"] = {"recipe": "res://data/anim_recipes/fern_tail_flick.json", "fps": 10}
	var ids: Array = GalleryData.new(null, {}, cats).new_anims().map(func(a: Dictionary) -> String: return a["id"])
	check(ids.has("wick.zz_wave"), "a new recipe animation is listed")
