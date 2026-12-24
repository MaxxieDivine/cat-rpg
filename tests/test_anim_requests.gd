extends "res://tests/test_base.gd"
## Animation recipes that move parts (scripts/core/anim_recipe.gd) and
## animation requests with versions to pick from (scripts/core/anim_requests.gd,
## data/anim_requests.json).

const AnimRecipe := preload("res://scripts/core/anim_recipe.gd")
const AnimRequests := preload("res://scripts/core/anim_requests.gd")
const AnimGen := preload("res://scripts/core/anim_gen.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const TEST_PICKS := "user://test_anim_picks.json"
const FPX := 50
const FEET := 32


func before_each() -> void:
	AnimRequests.reset()
	AnimRequests.picks_path = TEST_PICKS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PICKS))


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PICKS))
	AnimRequests.picks_path = "user://anim_picks.json"
	AnimRequests.reset()


func _sheet(cat: String, anim: String) -> Image:
	var img := AssetCatalog.texture("cat.%s.%s" % [cat, anim]).get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _draw(cat: String, steps: Variant) -> Dictionary:
	return AnimRecipe.draw({"cat": cat, "anim": "zz_test", "steps": steps}, FPX, FEET,
		func(from: String) -> Image: return _sheet(cat, from) if from in ["idle", "stretch"] else null)


func _pixels(img: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			n += 1 if img.get_pixel(x, y).a > 0.0 else 0
	return n


func _requests(list: Array) -> String:
	return JSON.stringify({"requests": list})


func _standing() -> Array:
	return (JsonData.load_dict("res://data/cats.json")["cats"] as Dictionary).keys().filter(func(c: String) -> bool:
		return AnimGen.can_generate(c))


func test_a_plain_step_is_the_frame_itself() -> void:
	var r := _draw("fern", [{"ticks": 2}, {"from": "stretch", "frame": 3}])
	check_eq(r["errors"], [], "draws")
	check_eq(r["frames"], 3, "ticks repeat the frame")
	var idle := _sheet("fern", "idle").get_region(Rect2i(0, 0, FPX, FPX))
	check((r["image"] as Image).get_region(Rect2i(FPX, 0, FPX, FPX)).get_data() == idle.get_data(), "no parts: idle frame 0")


## Every standing cat is drawn in the same place on idle frame 0, so the tail,
## the paw, the head and the eye are where the recipe code looks for them.
func test_parts_move_on_every_standing_cat() -> void:
	var cats := _standing()
	check(cats.size() >= 8, "Fern, the fox, Wick, Larch, Slate, Violet, a captive, a rogue")
	for cat: String in cats:
		var idle := _sheet(cat, "idle").get_region(Rect2i(0, 0, FPX, FPX))
		check(_pixels(idle, AnimRecipe.TAIL_RECT) >= 5, "%s: a tail hangs in TAIL_RECT" % cat)
		check(_pixels(idle, AnimRecipe.PAW_RECT) >= 7, "%s: a front leg stands in PAW_RECT" % cat)
		for shape: String in AnimRecipe.TAILS:
			var r := _draw(cat, [{"tail": shape}])
			if not check_eq(r["errors"], [], "%s: tail %s draws, in its own colours, feet down" % [cat, shape]):
				continue
			var f: Image = r["image"]
			for p: Array in AnimRecipe.TAILS[shape]:
				check(f.get_pixelv(AnimRecipe.RUMP + Vector2i(p[0], p[1])).a > 0.0, "%s: tail %s is drawn" % [cat, shape])
			if shape != "low":
				check_eq(_pixels(f, AnimRecipe.TAIL_RECT), 0, "%s: tail %s left its old place" % [cat, shape])
		var swat := _draw(cat, [{"head": [1, 2], "paw": [4, -3]}])
		check_eq(swat["errors"], [], "%s: a swat draws" % cat)
		check((swat["image"] as Image).get_pixel(36, FEET - 4).a > 0.0, "%s: the paw reaches out" % cat)
		var blink := _draw(cat, [{"eyes": "shut"}])
		check(blink["image"] != null and (blink["image"] as Image).get_pixelv(AnimRecipe.EYE) != idle.get_pixelv(AnimRecipe.EYE), "%s: the eye shuts" % cat)


func test_bad_recipes_say_why_and_draw_nothing() -> void:
	var bad := {
		"no steps": [], "not a list": "jump", "not an object": [3],
		"no such frame": [{"frame": 99}], "no such sheet": [{"from": "fly"}],
		"its own output": [{"from": "zz_test"}],
		"parts off idle 0": [{"from": "stretch", "tail": "up"}],
		"no such tail": [{"tail": "corkscrew"}], "tail off the frame": [{"tail": [[-1, 0], [-30, 0]]}],
		"half a pair": [{"paw": [2]}], "in the air, not said": [{"shift": [0, -3]}],
		"off the frame": [{"shift": [40, 0], "air": true}], "too long": [{"ticks": 100}, {"ticks": 100}],
		"odd regions": [{"regions": [4]}],
	}
	for what: String in bad:
		var r := _draw("fern", bad[what])
		check(not (r["errors"] as Array).is_empty() and r["image"] == null, "%s: an error, no image" % what)
	check_eq(_draw("fern", [{"shift": [0, -3], "air": true}])["errors"], [], "a hop marked air is fine")


func test_requests_in_the_data_draw_three_different_versions() -> void:
	for r in AnimRequests.open_requests():
		check_eq((r["versions"] as Array).map(func(v: Dictionary) -> String: return v["key"]), ["A", "B", "C"], "%s: versions A, B, C" % r["id"])
		check(r["label"] != "" and r["idea"] != "", "%s: a name and what was asked" % r["id"])
		var seen: Array[PackedByteArray] = []
		for v: Dictionary in r["versions"]:
			var d := AnimRequests.draw(r, v)
			if not check_eq(d["errors"], [], "%s %s draws" % [r["id"], v["key"]]):
				continue
			check(str(v.get("note", "")) != "", "%s %s says what's different" % [r["id"], v["key"]])
			var bytes := (d["image"] as Image).get_data()
			check(not seen.has(bytes), "%s %s isn't the same as another" % [r["id"], v["key"]])
			seen.append(bytes)


func test_open_requests_leave_out_picked_and_broken_ones() -> void:
	var v := [{"key": "A", "steps": [{}]}]
	check(AnimRequests.use_live(_requests([
		{"id": "ok", "cat": "wick", "anim": "zz_new", "label": "New", "versions": v},
		{"id": "done", "cat": "fern", "anim": "tail_flick", "versions": v},
		{"id": "who", "cat": "nobody", "anim": "zz_new", "versions": v},
		{"id": "none", "cat": "fern", "anim": "zz_new", "versions": []},
		{"id": "odd", "cat": "fern", "anim": "zz_new", "versions": "A"},
		"junk",
	])), "a new list is taken")
	check_eq(AnimRequests.open_requests().map(func(r: Dictionary) -> String: return r["id"]), ["ok"], "only the one still to pick")


func test_live_file_replaces_the_list_only_when_it_is_one() -> void:
	var url := AnimRequests.live_url()
	check(url.begins_with("https://raw.githubusercontent.com/") and url.ends_with("/data/anim_requests.json"), "the same file, on a branch")
	var before := AnimRequests.open_requests()
	for junk in ["", "404: Not Found", "[]", "{}", "{\"requests\": 4}", FileAccess.get_file_as_string(AnimRequests.PATH)]:
		check(not AnimRequests.use_live(junk), "ignored: %s" % junk.left(20))
	check_eq(AnimRequests.open_requests(), before, "the build's list stays")
	check(AnimRequests.use_live(_requests([])) or before.is_empty(), "an empty list is a list")
	check_eq(AnimRequests.open_requests(), [], "nothing to pick")
	check_eq(AnimRequests.live_url(), url, "still knows where to look")


func test_picks_are_remembered_and_worded_for_claude() -> void:
	check_eq(AnimRequests.picked("x"), "", "nothing picked yet")
	check(AnimRequests.pick("x", "B"), "saved")
	AnimRequests.pick("y", "A")
	AnimRequests.pick("x", "C")
	check_eq([AnimRequests.picked("x"), AnimRequests.picked("y")], ["C", "A"], "the last pick for each request")
	check_eq(AnimRequests.pick_text({"label": "Tail-up hello"}, "B"), "Tail-up hello B", "what Max tells Claude")
