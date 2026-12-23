extends "res://tests/test_base.gd"
## Cat Studio's data (scripts/core/studio.gd): every cat and animation from
## cats.json with where its frames come from, the part of a sheet worth
## showing, a frame's colours and which frame plays when.

const StudioData := preload("res://scripts/core/studio.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")


func _img(key: String) -> Image:
	var tex := AssetCatalog.texture(key)
	return tex.get_image() if tex != null else null


func test_every_cat_and_animation_in_cats_json_order() -> void:
	var cats_json := JsonData.load_dict("res://data/cats.json")
	var list := StudioData.new().cats()
	var ids: Array = list.map(func(c: Dictionary) -> String: return c["id"])
	check_eq(ids, (cats_json["cats"] as Dictionary).keys(), "every cat, in cats.json order (extras too)")
	for c in list:
		var names: Array = (c["anims"] as Array).map(func(a: Dictionary) -> String: return a["name"])
		check_eq(names, (cats_json["cats"][c["id"]]["anims"] as Dictionary).keys(), "%s: every animation in order" % c["id"])


func test_names_from_speakers_or_the_id() -> void:
	var d := StudioData.new()
	check_eq(d.cat_name("wick"), JsonData.load_dict("res://data/speakers.json")["wick"]["name"], "a speaker's name")
	check_eq(d.cat_name("sleeper_a"), "Sleeper A", "an extra: its id in words")


func test_where_frames_come_from() -> void:
	var by_id := {}
	for c in StudioData.new().cats():
		for a: Dictionary in c["anims"]:
			by_id["%s.%s" % [c["id"], a["name"]]] = a
	check_eq(by_id["fern.idle"]["made"], "pack", "Fern's idle is pack art")
	check_eq(by_id["fern.tail_flick"]["made"], "recipe", "the tail flick is a recipe")
	check_eq(by_id["fox.idle"]["made"], "recolour", "the fox is a recolour")
	check_eq(by_id["fox.idle"]["from"], "fern", "of Fern")
	check_eq(by_id["bram.walk"]["made"], "recolour", "Bram's walk is recoloured on its own")
	check_eq(by_id["bram.walk"]["from"], "wick", "from Wick's")
	check_eq(by_id["bram.sit"]["made"], "pack", "his sit is pack art")


func test_play_speed_for_timed_and_walked_anims() -> void:
	var player := {"walk_speed": 70.0, "run_speed": 125.0}
	check_near(StudioData.play_fps({"name": "idle", "fps": 7.0}, player), 7.0, 0.001, "fps as given")
	check_near(StudioData.play_fps({"name": "walk", "stride_px": 3.5}, player), 20.0, 0.001, "walk: walk speed / stride")
	check_near(StudioData.play_fps({"name": "run", "stride_px": 5.0}, player), 25.0, 0.001, "run: run speed / stride")


func test_frame_at_loops_and_one_shots() -> void:
	check_eq(StudioData.frame_at(0.0, 10.0, 4, 0), 0, "starts on frame 0")
	check_eq(StudioData.frame_at(0.25, 10.0, 4, 0), 2, "10 fps: frame 2 at 0.25 s")
	check_eq(StudioData.frame_at(0.45, 10.0, 4, 0), 0, "loops round")
	check_eq(StudioData.frame_at(9.0, 10.0, 4, 1), 3, "a one-shot stops on its last frame")


func test_used_rect_holds_every_frame_and_the_feet_row() -> void:
	var cats_json := JsonData.load_dict("res://data/cats.json")
	var fpx := int(cats_json["frame_px"])
	var feet := int(cats_json["feet_px"])
	for key in ["cat.fern.idle", "cat.fern.pounce", "cat.sorrel.sleep"]:
		var img := _img(key)
		check(img != null, "%s loads" % key)
		if img == null:
			continue
		var r := StudioData.used_rect(img, fpx, feet)
		check(Rect2i(0, 0, fpx, fpx).encloses(r), "%s: inside the frame" % key)
		check(r.position.y <= feet and r.end.y > feet, "%s: reaches the feet row" % key)
		check(r.size.x < fpx or r.size.y < fpx, "%s: smaller than the whole frame" % key)
		for f in StudioData.frame_count(img, fpx):
			var u := img.get_region(Rect2i(f * fpx, 0, fpx, fpx)).get_used_rect()
			if u.size != Vector2i.ZERO:
				check(r.encloses(u), "%s frame %d: all of it shows" % [key, f])


func test_used_rect_of_an_empty_sheet_is_the_frame() -> void:
	var img := Image.create(100, 50, false, Image.FORMAT_RGBA8)
	check_eq(StudioData.used_rect(img, 50, 32), Rect2i(0, 0, 50, 50), "nothing drawn: the whole frame")
	check_eq(StudioData.frame_count(img, 50), 2, "two frames")


func test_colours_of_a_frame_lightest_first() -> void:
	var img := _img("cat.fern.idle")
	if img == null:
		check(false, "Fern's idle loads")
		return
	var cols := StudioData.colours(img, 50, 0)
	check_eq(cols.size(), 10, "Fern's first idle frame uses 10 colours")
	var total := 0
	for i in cols.size():
		total += int(cols[i]["count"])
		check(str(cols[i]["hex"]).length() == 7 and str(cols[i]["hex"]).begins_with("#"), "#rrggbb")
		if i > 0:
			check((cols[i - 1]["color"] as Color).get_luminance() >= (cols[i]["color"] as Color).get_luminance(), "lightest first")
	var opaque := 0
	for y in 50:
		for x in 50:
			if img.get_pixel(x, y).a8 > 0:
				opaque += 1
	check_eq(total, opaque, "every opaque pixel counted once")


func test_a_new_cat_appears_by_itself() -> void:
	var cats_json := JsonData.load_dict("res://data/cats.json")
	cats_json["cats"]["zz_new"] = {"recolor": {"from": "wick", "map": {}}, "anims": {"idle": {"fps": 7}}}
	var list := StudioData.new(cats_json).cats()
	check_eq(list[-1]["id"], "zz_new", "listed last")
	check_eq(list[-1]["anims"][0]["made"], "recolour", "a recolour of Wick")
