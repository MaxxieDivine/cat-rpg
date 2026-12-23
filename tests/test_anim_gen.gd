extends "res://tests/test_base.gd"
## Cat Studio's Generate (scripts/core/anim_gen.gd): animations drafted from
## a cat's idle frame keep the frame size, the feet on the feet row and the
## cat's own colours; Keep / Toss on this device; kept animations show up as
## the cat's animations in the Studio and the game.

const AnimGen := preload("res://scripts/core/anim_gen.gd")
const StudioData := preload("res://scripts/core/studio.gd")
const CatAnim := preload("res://scripts/view/cat_anim.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const TEST_KEPT := "user://test_anim_gen_kept.json"


func before_each() -> void:
	AnimGen.reset()
	AnimGen.kept_path = TEST_KEPT
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_KEPT))


func after_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_KEPT))
	AnimGen.kept_path = "user://studio_kept.json"
	AnimGen.reset()


func _idle(cat: String) -> Image:
	return AssetCatalog.texture("cat.%s.idle" % cat).get_image()


func _colours(img: Image, x0: int, w: int) -> Dictionary:
	var out := {}
	for y in img.get_height():
		for x in range(x0, x0 + w):
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				out[c.to_html(false)] = true
	return out


func test_ideas_from_data() -> void:
	var d := JsonData.load_dict("res://data/anim_ideas.json")
	var ids: Array = AnimGen.ideas().map(func(i: Dictionary) -> String: return i["id"])
	check_eq(ids, (d["ideas"] as Array).map(func(i: Dictionary) -> String: return i["id"]), "every idea, in order")
	check(ids.has("drink"), "drinking is on the list")
	for i: Dictionary in AnimGen.ideas():
		check(str(i.get("label", "")) != "" and str(i.get("why", "")) != "", "%s: a label and a reason" % i["id"])


func test_only_standing_cats_can_generate() -> void:
	check(AnimGen.can_generate("fern"), "Fern stands (idle)")
	check(not AnimGen.can_generate("bram"), "Bram only sits")
	check_eq(AnimGen.ideas_for("bram"), [], "no ideas for Bram")
	check_eq(AnimGen.ideas_for("fern").size(), AnimGen.ideas().size(), "every idea for Fern")


func test_every_draft_keeps_size_feet_and_colours() -> void:
	var cats := JsonData.load_dict("res://data/cats.json")
	var fpx := int(cats["frame_px"])
	var feet := int(cats["feet_px"])
	for cat: String in cats["cats"]:
		if not AnimGen.can_generate(cat):
			continue
		var idle := _idle(cat)
		var allowed := _colours(idle, 0, fpx)
		allowed[AnimGen.TONGUE.to_html(false)] = true
		for i: Dictionary in AnimGen.ideas():
			var sheet := AnimGen.generate(idle, fpx, i)
			var ticks := 0
			for st: Array in i["steps"]:
				ticks += int(st[4])
			check_eq(sheet.get_width(), fpx * ticks, "%s.%s: one frame per tick" % [cat, i["id"]])
			check_eq(sheet.get_height(), fpx, "%s.%s: frame height" % [cat, i["id"]])
			for f in ticks:
				var u := sheet.get_region(Rect2i(f * fpx, 0, fpx, fpx)).get_used_rect()
				check_eq(u.end.y, feet, "%s.%s frame %d: feet on the feet row" % [cat, i["id"], f])
				check(u.position.x > 0 and u.end.x < fpx and u.position.y > 0, "%s.%s frame %d: inside the frame" % [cat, i["id"], f])
			for hex: String in _colours(sheet, 0, sheet.get_width()):
				check(allowed.has(hex), "%s.%s: only the cat's colours (and the tongue), not #%s" % [cat, i["id"], hex])


func test_drink_lowers_the_head_and_laps() -> void:
	var idle := _idle("fern")
	var sheet := AnimGen.generate(idle, 50, AnimGen.idea("drink"))
	var first := sheet.get_region(Rect2i(0, 0, 50, 50))
	check_eq(first.get_data(), idle.get_region(Rect2i(0, 0, 50, 50)).get_data(), "starts on the idle frame")
	var lowest_top := 0
	var tongue := 0
	for f in sheet.get_width() / 50:
		var fr := sheet.get_region(Rect2i(f * 50, 0, 50, 50))
		# The top of the head: the highest opaque pixel in front of the body.
		var u := fr.get_region(Rect2i(33, 0, 17, 50)).get_used_rect()
		lowest_top = maxi(lowest_top, u.position.y)
		if _colours(fr, 0, 50).has(AnimGen.TONGUE.to_html(false)):
			tongue += 1
	check(lowest_top >= idle.get_used_rect().position.y + 6, "the head goes down to the water (%d)" % lowest_top)
	check_eq(tongue, 4, "four laps with the tongue out")


func test_keep_and_toss_on_this_device() -> void:
	check_eq(AnimGen.kept_for("fern"), [], "nothing kept yet")
	check(AnimGen.keep("fern", "drink"), "Keep saves")
	check(AnimGen.keep("fern", "drink"), "keeping twice is fine")
	check_eq(AnimGen.kept_for("fern"), ["drink"], "kept once")
	check(not AnimGen.keep("bram", "drink"), "Bram can't keep one")
	check(not AnimGen.keep("fern", "fly"), "no such idea")
	check_eq(AnimGen.ideas_for("fern").map(func(i: Dictionary) -> String: return i["id"]).has("drink"), false, "a kept idea leaves the list")
	check(AnimGen.toss("fern", "drink"), "Toss saves")
	check_eq(AnimGen.kept_for("fern"), [], "gone again")


func test_kept_animation_is_one_of_the_cats_animations() -> void:
	AnimGen.keep("fern", "drink")
	var fern: Dictionary = StudioData.new().cats()[0]
	var by_name := {}
	for a: Dictionary in fern["anims"]:
		by_name[a["name"]] = a
	check(by_name.has("drink"), "the Studio lists Fern's drink")
	check_eq(str(by_name.get("drink", {}).get("made", "")), "generated", "as generated")
	var sprite := CatAnim.new()
	sprite.setup("fern")
	check(sprite.has_anim("drink"), "the game's cat sprite can play it")
	sprite.play("drink")
	check_eq(int(sprite.anims["drink"]["frames"]), AnimGen.texture("fern", "drink").get_width() / 50, "with every frame")
	sprite.free()
	var fox := CatAnim.new()
	fox.setup("fox")
	check(not fox.has_anim("drink"), "only for the cat it was kept for")
	fox.free()
