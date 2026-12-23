extends "res://tests/test_base.gd"
## The rogue raid, Part E (core, headless): the camp's places to clear (as
## many as the checklist counts, each tied to its debris or claw marks, all
## reachable), dragging debris aside (one press, its solid gone, the paths'
## damage mended with the last), smoothing scratched ground (a few presses,
## fading), prey for the pile (the deputy's hunting patrol, capped, the
## pile's damage mended at the total), the finishing scene (Larch's line,
## camp_rebuilt, every damage id intact, patrols again), presets and the
## save hook.

const Story := preload("res://scripts/core/story.gd")
const Areas := preload("res://scripts/core/areas.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameStateCore := preload("res://scripts/core/game_state.gd")
const Cutscene := preload("res://scripts/core/cutscene.gd")
const ScenePresets := preload("res://scripts/core/scene_presets.gd")
const PlayerState := preload("res://scripts/core/player_state.gd")
const Patrol := preload("res://scripts/core/patrol.gd")

var rb: Dictionary
var raid: Dictionary
var tuning: Dictionary
var strings: Dictionary
var story
var gs


func before_each() -> void:
	var cfg: Dictionary = JsonData.load_dict("res://data/story.json")
	rb = cfg["rebuild"]
	raid = cfg["raid"]
	tuning = JsonData.load_dict("res://data/tuning.json")
	strings = JsonData.load_dict("res://data/strings.json")
	story = Story.new()
	gs = GameStateCore.new()


func _preset(id: String) -> void:
	gs = GameStateCore.new()
	var p: Dictionary = ScenePresets.new().resolved(id)
	ScenePresets.apply_flags(p, gs)
	story = Story.new()
	if p.has("story"):
		story.load_save_data(p["story"])


## The camp as game.gd builds it while rebuilding (clear spots wanted unless
## cleared, cleared pieces gone).
func _camp():
	var w = Areas.new().load_world("camp", tuning, gs)
	w.player_state = PlayerState.new()
	if story.rebuilding(gs):
		for cs: Dictionary in w.clear_spots:
			if story.rebuild.is_cleared(cs["id"]):
				w.remove_piece(cs["id"])
			else:
				w.clear_wanted[cs["id"]] = story.rebuild.presses_on(cs["id"])
	return w


func _job(id: String) -> Dictionary:
	for r: Dictionary in story.rebuild.jobs():
		if r["id"] == id:
			return r
	return {}


func _clear_all(kind: String) -> void:
	var w = _camp()
	for cs: Dictionary in w.clear_spots:
		if cs["kind"] == kind:
			for i in cs["presses"]:
				story.rebuild.press(gs, cs["id"], kind, cs["presses"])


# --- E1: the places to clear


func test_clear_spots_match_the_checklist() -> void:
	_preset("rebuilding")
	var w = _camp()
	var layout: Dictionary = JsonData.load_dict("res://data/world.json")
	var pieces := {}
	for pr: Dictionary in layout["props"]:
		if pr.has("piece"):
			pieces[pr["piece"]] = int(pieces.get(pr["piece"], 0)) + 1
	for g: Dictionary in layout["ground"]:
		if g.has("piece"):
			pieces[g["piece"]] = int(pieces.get(g["piece"], 0)) + 1
	var by_kind := {}
	for cs: Dictionary in w.clear_spots:
		by_kind[cs["kind"]] = int(by_kind.get(cs["kind"], 0)) + 1
		check(pieces.has(cs["id"]), "%s clears something (props / decals with its piece)" % cs["id"])
		check(strings.has(str(rb["clear"][cs["kind"]]["label"])), "%s has a label" % cs["id"])
	for j: Dictionary in rb["jobs"]:
		if j.has("kind"):
			check_eq(by_kind.get(j["kind"], 0), int(j["total"]), "%s: one clear spot per checklist count" % j["id"])
	# Every debris prop and every claw mark belongs to a clear spot.
	for pr: Dictionary in layout["props"]:
		if str(pr.get("only_damaged", "")) == "paths":
			check(w.clear_by_id(str(pr.get("piece", ""))).size() > 0, "debris at %s has a clear spot" % [pr["pos"]])
	for g: Dictionary in layout["ground"]:
		if str(g.get("only_damaged", "")) == "ground":
			check(w.clear_by_id(str(g.get("piece", ""))).size() > 0, "claw marks at %s have a clear spot" % [g["pos"]])
	check_eq(str(strings["rebuild.job_ground"]), "Ground smoothed", "the new row's label")


func _reach(w, from: Vector2) -> Dictionary:
	var fp: Vector2 = w.player_footprint
	var seen := {}
	var key := func(p: Vector2) -> Vector2i: return Vector2i(roundi(p.x / 4.0), roundi(p.y / 4.0))
	var queue: Array[Vector2] = [Vector2(key.call(from)) * 4.0]
	seen[key.call(queue[0])] = true
	while not queue.is_empty():
		var p: Vector2 = queue.pop_back()
		for d in [Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
			var q: Vector2 = p + d
			var k: Vector2i = key.call(q)
			if seen.has(k):
				continue
			var r: Rect2 = w.footprint_rect(q, fp)
			if not w.bounds.encloses(r) or w.solids.any(func(s): return s.intersects(r)):
				continue
			seen[k] = true
			queue.append(q)
	return seen


func test_every_clear_spot_can_be_reached() -> void:
	_preset("rebuilding")
	var w = _camp()
	var seen := _reach(w, w.spawns["from_apprentices_den"]["pos"])
	for cs: Dictionary in w.clear_spots:
		var ok := false
		for k: Vector2i in seen:
			w.player_pos = Vector2(k) * 4.0
			w._update_focus()
			if w.focus_id == w.CLEAR_PREFIX + cs["id"]:
				ok = true
				break
		check(ok, "%s takes focus from somewhere Fern can stand" % cs["id"])


func test_clear_spots_only_while_rebuilding() -> void:
	_preset("raid_driving")
	var w = _camp()
	check(w.clear_wanted.is_empty(), "not during the raid")
	for cs: Dictionary in w.clear_spots:
		w.player_pos = (cs["rect"] as Rect2).get_center() + Vector2(0, 8)
		w._update_focus()
		check(not w.focus_id.begins_with(w.CLEAR_PREFIX), "%s no focus" % cs["id"])


func test_dragging_debris_aside() -> void:
	_preset("rebuilding")
	var w = _camp()
	var cs: Dictionary = w.clear_by_id("debris_1")
	var prop: Dictionary = {}
	for pr: Dictionary in w.props:
		if pr["piece"] == "debris_1":
			prop = pr
	check(not prop.is_empty(), "the debris is there")
	check(w._prop_solids.has(prop["rect"]), "and solid")
	w.player_pos = Vector2(cs["pos"].x, cs["pos"].y + 8)
	w._update_focus()
	check_eq(w.focus_id, "clear:debris_1", "the debris takes focus")
	check_eq(w.focus_kind(), "clear", "kind clear")
	w.player_state.carried_item = "bark"
	var ev: Array[Dictionary] = w.interact()
	check_eq(ev[0]["type"], "clearing", "dragging starts, even with bark in her mouth")
	check_eq(w.action, "drag", "busy dragging")
	var got: Array[Dictionary] = []
	var t := 0.0
	while t < 2.0 and got.is_empty():
		for e in w.step(1.0 / 30.0, Vector2.ZERO, false):
			if e["type"] == "clear":
				got.append(e)
		t += 1.0 / 30.0
	check_near(t, float(tuning["rebuild"]["drag_s"]), 0.1, "after drag_s")
	check(not got.is_empty() and got[0]["id"] == "debris_1" and got[0]["kind"] == "debris", "a clear event names it")
	var r: Dictionary = story.rebuild.press(gs, "debris_1", "debris", cs["presses"])
	check(r["done"] and not r["job_done"], "one press clears debris")
	w.remove_piece("debris_1")
	check(not w._prop_solids.has(prop["rect"]) and not w.solids.has(prop["rect"]), "no longer solid")
	check(w.pieces_gone.has("debris_1"), "gone")
	w._update_focus()
	check(w.focus_id != "clear:debris_1", "no focus once cleared")
	check_eq(_job("paths")["n"], 1, "Paths cleared 1 / 4")
	check(gs.damage.is_damaged("paths"), "the paths' damage stays until the last")
	for id in ["debris_2", "debris_3"]:
		story.rebuild.press(gs, id, "debris", 1)
	r = story.rebuild.press(gs, "debris_4", "debris", 1)
	check(r["job_done"], "the last finishes the job")
	check(not gs.damage.is_damaged("paths"), "the paths are mended")
	check_eq(_job("paths")["n"], 4, "4 / 4")
	r = story.rebuild.press(gs, "debris_4", "debris", 1)
	check(not r["done"], "a cleared spot can't be cleared twice")
	var w2 = Areas.new().load_world("camp", tuning, gs)
	check(not w2.props.any(func(p): return p["piece"].begins_with("debris")), "a fresh camp has no debris")


func test_smoothing_the_ground() -> void:
	_preset("rebuilding")
	var w = _camp()
	var cs: Dictionary = w.clear_by_id("scratch_1")
	check_eq(cs["kind"], "scratch", "scratched ground")
	check(cs["presses"] >= 2, "takes a few presses")
	w.player_pos = (cs["rect"] as Rect2).get_center() + Vector2(0, 4)
	w._update_focus()
	check_eq(w.focus_id, "clear:scratch_1", "the claw marks take focus")
	w.interact()
	check_eq(w.action, "smooth", "smoothing")
	check_near(w.action_total, float(tuning["rebuild"]["smooth_s"]), 0.01, "smooth_s a press")
	for i in cs["presses"] - 1:
		var r: Dictionary = story.rebuild.press(gs, "scratch_1", "scratch", cs["presses"])
		check(not r["done"], "press %d: not yet" % (i + 1))
		check_eq(r["n"], i + 1, "counted")
	var last: Dictionary = story.rebuild.press(gs, "scratch_1", "scratch", cs["presses"])
	check(last["done"] and not last["job_done"], "the last press smooths it")
	check_eq(_job("ground")["n"], 1, "Ground smoothed 1 / 3")
	_clear_all("scratch")
	check_eq(_job("ground")["n"], 3, "3 / 3")
	check(not gs.damage.is_damaged("ground"), "the ground is mended")
	var w2 = Areas.new().load_world("camp", tuning, gs)
	check(not w2.ground.any(func(g): return g["art"] == "decor.claw_marks"), "no claw marks now")


# --- E2: the pile


func test_prey_for_the_pile_and_the_patrol() -> void:
	_preset("rebuilding")
	var offer: Dictionary = story.rebuild_patrol(gs)
	check_eq(offer.get("kind", ""), "hunting", "the deputy has a hunting patrol")
	check_eq(offer.get("mates", []), rb["patrol"]["mates"], "with the team")
	check_eq(offer.get("prey_goal", 0), 5, "for the whole pile")
	check_eq(story.rebuild_patrol(gs, ["wick"]).get("mates", []), ["bram"], "never a cat that's away")
	var p = Patrol.new()
	p.set_offer(offer)
	check_eq(p.dialogue_flags()["patrol_offer"], "hunting", "the deputy's conversation sees it")
	check(p.dialogue_flags()["patrol_group"], "a group")
	p.accept()
	check(not story.rebuild.add_prey(gs), "one")
	p.delivered()
	story.rebuild.add_prey(gs)
	check_eq(story.rebuild_patrol(gs).get("prey_goal", 0), 3, "an offer now asks for what's left")
	check(gs.damage.is_damaged("pile"), "not full yet")
	story.rebuild.add_prey(gs)
	story.rebuild.add_prey(gs)
	check(story.rebuild.add_prey(gs), "the fifth fills it")
	check(not gs.damage.is_damaged("pile"), "the pile is mended")
	check(not story.rebuild.add_prey(gs), "no more counted")
	check_eq(_job("prey")["n"], 5, "Fresh-catch 5 / 5")
	check(story.rebuild_patrol(gs).is_empty(), "no patrol once it's full")
	var w = Areas.new().load_world("camp", tuning, gs)
	check_eq(w.pile["prey"], int(JsonData.load_dict("res://data/world.json")["fresh_catch"]["prey"]), "a whole pile again")
	check(not w.ground.any(func(g): return g["piece"] == rb["pile_bones"]), "no bones")
	_preset("morning_after")
	check(story.rebuild_patrol(gs).is_empty(), "no patrol before the rebuild")


func test_the_deputy_offers_it() -> void:
	var d: Dictionary = JsonData.load_dict("res://data/dialogue/rook.json")
	var branch: Array = d["nodes"]["start"]["branch"]
	var i_hunt := -1
	var i_remind := -1
	for i in branch.size():
		if branch[i]["next"] == "rebuild_hunt":
			i_hunt = i
		if branch[i]["next"] == "remind_rebuild":
			i_remind = i
	check(i_hunt >= 0 and i_hunt < i_remind, "the patrol before the reminder")
	check_eq(branch[i_hunt]["if"], {"raid": "rebuild", "patrol_offer": "hunting"}, "only while rebuilding with an offer")
	check(str(d["nodes"]["rebuild_hunt"]["text"]).contains("fresh-catch pile"), "about the pile")


# --- E3: finishing


func test_the_finishing_scene() -> void:
	_preset("rebuild_last_jobs")
	check(story.rebuild.all_whole(gs), "the dens are whole")
	check(not story.rebuild_done_due(gs), "not yet: paths, ground, pile")
	_clear_all("debris")
	_clear_all("scratch")
	for i in 4:
		story.rebuild.add_prey(gs)
	check(not story.rebuild_done_due(gs), "one prey short")
	story.rebuild.add_prey(gs)
	check(story.rebuild_done_due(gs), "every job done")
	check(gs.damage.damaged_ids().is_empty(), "every damage id mended by its job")
	gs.damage.damage("paths")
	story.finish_rebuild(gs)
	check(gs.damage.damaged_ids().is_empty(), "finish_rebuild makes sure")
	var speakers: Dictionary = JsonData.load_dict("res://data/speakers.json")
	speakers = speakers.get("speakers", speakers)
	var data: Dictionary = Cutscene.load_file(str(rb["done_cutscene"]))
	check(Cutscene.check(data, speakers, gs).is_empty(), "the file checks out: %s" % [Cutscene.check(data, speakers, gs)])
	var w = _camp()
	w.place_at_spawn("from_apprentices_den")
	var cs = Cutscene.new(data)
	var lines: Array[String] = []
	var assigned: Array = ["x"]
	var evs: Array[Dictionary] = cs.start(w, gs, w.player_pos)
	var t := 0.0
	while t < 60.0 and not cs.is_done():
		for ev in evs:
			if ev["type"] == "line":
				lines.append(str(ev["speaker"]) + ": " + gs.format_text(str(ev["text"])))
			if ev["type"] == "assign":
				assigned = ev["ids"]
		if not cs.line.is_empty():
			evs = cs.advance()
			continue
		w.step(1.0 / 30.0, Vector2.ZERO, false)
		evs = cs.step(1.0 / 30.0, w.player_pos)
		t += 1.0 / 30.0
	check(cs.is_done(), "it ends")
	var all := " ".join(lines)
	check(all.contains("larch: Our camp is whole again."), "Larch: whole again (%s)" % all)
	check(all.contains("larch: But those rogues are still in our forest, and they know the way in now."), "Larch: the rogues know the way in")
	check(assigned.is_empty(), "the job icons go")
	check_eq(gs.get_flag("raid"), "rebuilt", "raid = rebuilt")
	check_eq(gs.get_flag("camp_rebuilt"), true, "camp_rebuilt")
	check(not story.rebuilding(gs), "the rebuild is over")
	check(not story.rebuild_done_due(gs), "once")
	check_eq(story.goal_key(gs), "", "no goal")
	check(story.blocks_patrols(gs) and story.gathering_due(gs), "no patrols yet: Larch's call to the Gathering comes next (test_gathering.gd)")
	check(story.rebuild_patrol(gs).is_empty(), "the deputy's own patrols again")
	var w2 = Areas.new().load_world("camp", tuning, gs)
	check(not w2.props.any(func(p): return p["piece"] != ""), "no debris")
	check(not w2.ground.any(func(g): return g["piece"] != ""), "no claw marks or bones")
	check(w2.props.any(func(p): return p["art"] == "prop.den_fern"), "the dens intact")


# --- Scene select and the save hook


func test_presets() -> void:
	var sp = ScenePresets.new()
	for id in ["rebuild_last_jobs", "camp_rebuilt"]:
		check(sp.ids().has(id), "preset %s" % id)
	var areas := Areas.new()
	check(sp.check(areas.ids(), GameStateCore.new()).is_empty(), "presets check out: %s" % [sp.check(areas.ids(), GameStateCore.new())])
	_preset("rebuild_last_jobs")
	check(story.rebuilding(gs), "rebuilding")
	for d in ["den_apprentices", "den_warriors", "den_leader"]:
		check(not gs.damage.is_damaged(d), "%s whole" % d)
	for d in ["pile", "paths", "ground"]:
		check(gs.damage.is_damaged(d), "%s still to do" % d)
	check_eq(_job("branch")["n"], 6, "branches all brought")
	check_eq(_job("bark")["n"], 4, "bark all brought")
	_preset("camp_rebuilt")
	check(gs.damage.damaged_ids().is_empty(), "camp_rebuilt: nothing wrecked")
	check(not story.rebuilding(gs) and gs.get_flag("camp_rebuilt") == true, "camp_rebuilt: over")


func test_part_e_survives_save_and_load() -> void:
	_preset("rebuilding")
	story.rebuild.press(gs, "debris_2", "debris", 1)
	story.rebuild.press(gs, "scratch_3", "scratch", 3)
	story.rebuild.press(gs, "scratch_3", "scratch", 3)
	story.rebuild.add_prey(gs)
	story.rebuild.add_prey(gs)
	var blob := JSON.stringify({"state": gs.save_data(), "story": story.save_data()})
	var back: Dictionary = JSON.parse_string(blob)
	var gs2 := GameStateCore.new()
	gs2.load_save_data(back["state"])
	var s2 = Story.new()
	s2.load_save_data(back["story"])
	check(s2.rebuild.is_cleared("debris_2"), "cleared stays cleared")
	check_eq(s2.rebuild.presses_on("scratch_3"), 2, "half-smoothed")
	check_eq(s2.rebuild.prey_brought, 2, "prey brought")
	check_eq(s2.rebuild.jobs().map(func(r): return r["n"]), [0, 0, 1, 0, 2], "the checklist")
	# Finished, saved and loaded: the camp stays fixed.
	_preset("rebuild_last_jobs")
	_clear_all("debris")
	_clear_all("scratch")
	for i in 5:
		story.rebuild.add_prey(gs)
	story.finish_rebuild(gs)
	gs.apply_set({"raid": "rebuilt", "camp_rebuilt": true})
	blob = JSON.stringify({"state": gs.save_data(), "story": story.save_data()})
	back = JSON.parse_string(blob)
	gs2 = GameStateCore.new()
	gs2.load_save_data(back["state"])
	check(gs2.damage.damaged_ids().is_empty(), "loaded: nothing wrecked")
	check_eq(gs2.get_flag("camp_rebuilt"), true, "loaded: camp_rebuilt")
