extends "res://tests/test_base.gd"
## The rogue raid, Part D (core, headless): the rebuilding meeting (due in
## the morning, the gather step, the team assigned, raid = rebuild), the
## checklist rows, what each den needs and taking deliveries (whole ->
## damage repaired), carrying a material (one thing, not food: not eaten,
## not on the pile), pickups in both hunting grounds (enough of each, all
## reachable, taken ones stay gone), peeling bark (hold, cancel), repair
## spots only while rebuilding, presets and the save hook.

const Story := preload("res://scripts/core/story.gd")
const Areas := preload("res://scripts/core/areas.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameStateCore := preload("res://scripts/core/game_state.gd")
const Cutscene := preload("res://scripts/core/cutscene.gd")
const ScenePresets := preload("res://scripts/core/scene_presets.gd")
const PlayerState := preload("res://scripts/core/player_state.gd")
const NeedsCore := preload("res://scripts/core/needs.gd")

var rb: Dictionary
var tuning: Dictionary
var strings: Dictionary
var story
var gs


func before_each() -> void:
	rb = JsonData.load_dict("res://data/story.json")["rebuild"]
	tuning = JsonData.load_dict("res://data/tuning.json")
	strings = JsonData.load_dict("res://data/strings.json")
	story = Story.new()
	gs = GameStateCore.new()


func _preset(id: String) -> void:
	gs = GameStateCore.new()
	ScenePresets.apply_flags(ScenePresets.new().resolved(id), gs)


func _world(area: String):
	var w = Areas.new().load_world(area, tuning, gs)
	w.player_state = PlayerState.new()
	if story.rebuilding(gs):
		for pk: Dictionary in w.pickups:
			if not story.rebuild.is_taken(area, pk["id"]):
				w.pickups_wanted[pk["id"]] = true
	return w


func _focus_on(w, pos: Vector2) -> void:
	w.player_pos = pos
	w._update_focus()


# --- D1: the meeting


func test_the_rebuilding_meeting() -> void:
	_preset("morning_after")
	check(story.rebuild_meeting_due(gs), "due the morning after")
	check(story.blocks_patrols(gs), "no patrols before it")
	var speakers: Dictionary = JsonData.load_dict("res://data/speakers.json")
	speakers = speakers.get("speakers", speakers)
	var data: Dictionary = Cutscene.load_file(str(rb["meeting_cutscene"]))
	check(Cutscene.check(data, speakers, gs).is_empty(), "the file checks out: %s" % [Cutscene.check(data, speakers, gs)])
	check(data["steps"].any(func(s): return s.has("gather")), "reuses the gather step")
	var w = _world("camp")
	w.place_at_spawn("from_apprentices_den")
	var cs = Cutscene.new(data)
	var lines: Array[String] = []
	var assigned: Array = []
	var evs: Array[Dictionary] = cs.start(w, gs, w.player_pos)
	var t := 0.0
	while t < 60.0 and not cs.is_done():
		for ev in evs:
			if ev["type"] == "line":
				lines.append(gs.format_text(str(ev["text"])))
			if ev["type"] == "assign":
				assigned = ev["ids"]
		if not cs.line.is_empty():
			evs = cs.advance()
			continue
		w.step(1.0 / 30.0, Vector2.ZERO, false)
		evs = cs.step(1.0 / 30.0, w.player_pos)
		t += 1.0 / 30.0
	check(cs.is_done(), "it ends")
	for want in ["Last night they took our food and tore at our home. They didn't take our courage.",
			"We rebuild today. Branches and bark for the dens. The paths need clearing.", "And the fresh-catch pile is empty.",
			"Apprentice, you're with the gathering team."]:
		check(" | ".join(lines).contains(want), "says: %s" % want)
	check_eq(assigned, rb["team"], "Rook picks the gathering team (circled icons)")
	check(assigned.has("fern"), "Fern is on it")
	check_eq(gs.get_flag("raid"), "rebuild", "rebuilding")
	check(not story.rebuild_meeting_due(gs), "once")
	check_eq(story.goal_key(gs), str(rb["goal"]), "goal")
	check_eq(str(strings[rb["goal"]]), "Rebuild the camp.", "goal text")
	check(story.blocks_patrols(gs), "no patrols while rebuilding")
	for i in 30 * 15:
		w.step(1.0 / 30.0, Vector2.ZERO, false)
	for id in ["bram", "sorrel", "wick"]:
		check_eq(str(w.npc_by_id(id).get("mode", "")), "", "%s back to its own spot" % id)


# --- D2: the checklist


func test_checklist_rows() -> void:
	var rows: Array[Dictionary] = story.rebuild.jobs()
	var want := {"branch": 6, "bark": 4, "paths": 4, "ground": 3, "prey": 5}
	check_eq(rows.map(func(r): return r["id"]), ["branch", "bark", "paths", "ground", "prey"], "every job, in order")
	for r in rows:
		check_eq(r["n"], 0, "%s starts at 0" % r["id"])
		check_eq(r["total"], want[r["id"]], "%s total" % r["id"])
		check(strings.has(str(r["label"])), "%s has a label" % r["id"])
	check_eq(str(strings["rebuild.job_branch"]), "Branches", "label text")
	story.rebuild.deliver(gs, "apprentices", "branch")
	check_eq(story.rebuild.jobs()[0]["n"], 1, "a branch brought counts")


# --- D6: repairing dens


func test_dens_take_what_they_need() -> void:
	_preset("rebuilding")
	var r = story.rebuild
	for d: Dictionary in rb["dens"]:
		check(gs.damage.is_damaged(str(d["damage"])), "%s is torn" % d["id"])
	check_eq(r.needs_left("repair_apprentices"), {"branch": 2, "bark": 1}, "by spot id")
	check_eq(r.deliver(gs, "apprentices", "mouse"), "not_needed", "not prey")
	check_eq(r.deliver(gs, "apprentices", "branch"), "placed", "a branch")
	check_eq(r.deliver(gs, "apprentices", "branch"), "placed", "another")
	check_eq(r.deliver(gs, "apprentices", "branch"), "not_needed", "no third")
	check_eq(r.needs_left("apprentices"), {"bark": 1}, "only bark left")
	check(gs.damage.is_damaged("den_apprentices"), "still torn")
	check_eq(r.deliver(gs, "apprentices", "bark"), "whole", "the last piece")
	check(not gs.damage.is_damaged("den_apprentices"), "repaired")
	check_eq(gs.get_flag("fixed_apprentices"), true, "its flag")
	check(not r.all_whole(gs), "the others still torn")
	var w = _world("camp")
	check(w.props.any(func(p): return p["art"] == "prop.den_fern"), "the camp shows it whole")
	check(w.props.any(func(p): return p["art"] == "prop.den_warriors_torn"), "the warriors' den still torn")
	for item in ["branch", "branch", "bark", "bark"]:
		r.deliver(gs, "warriors", item)
	for item in ["branch", "branch", "bark"]:
		r.deliver(gs, "leader", item)
	check(r.all_whole(gs), "all whole")
	check_eq(r.jobs()[0]["n"], 6, "6 branches")
	check_eq(r.jobs()[1]["n"], 4, "4 bark")


func test_repair_spots_only_while_rebuilding() -> void:
	var plain = Areas.new().load_world("camp", tuning)
	for d: Dictionary in rb["dens"]:
		check(not plain.is_open(plain.spot_by_id(str(d["spot"]))), "%s closed in plain tests" % d["spot"])
	_preset("rebuilding")
	var w = _world("camp")
	w.player_state.carried_item = "branch"
	for d: Dictionary in rb["dens"]:
		var sp: Dictionary = w.spot_by_id(str(d["spot"]))
		check(w.is_open(sp), "%s open while rebuilding" % d["spot"])
		_focus_on(w, (sp["rect"] as Rect2).get_center() + Vector2(0, 7))
		check_eq(w.focus_id, d["spot"], "%s has the prompt" % d["spot"])
		var evs: Array[Dictionary] = w.interact()
		check(evs.size() == 1 and evs[0]["type"] == "repair", "%s: carrying a branch -> repair" % d["spot"])
	gs.set_flag("fixed_warriors", true)
	check(not w.is_open(w.spot_by_id("repair_warriors")), "gone once whole")


# --- D3: carrying a material


func test_carrying_a_material() -> void:
	_preset("rebuilding")
	var w = _world("hunting_grounds")
	var pk: Dictionary = w.pickup_by_id("branch_1")
	_focus_on(w, pk["pos"] + Vector2(14, 0))
	check_eq(w.focus_id, w.PICKUP_PREFIX + "branch_1", "the branch has the prompt")
	check_eq(w.focus_kind(), "pickup", "a pickup")
	var evs: Array[Dictionary] = w.interact()
	check(evs.any(func(e): return e["type"] == "pickup" and e["item"] == "branch"), "picked up")
	check_eq(w.carrying(), "branch", "carrying a branch")
	check(not w.carrying_prey(), "not prey")
	check(not w.pickups_wanted.has("branch_1"), "gone from the ground")
	for i in 20:
		w.step(1.0 / 30.0, Vector2.ZERO, false)
	var other: Dictionary = w.pickup_by_id("branch_2")
	_focus_on(w, other["pos"] + Vector2(14, 0))
	evs = w.interact()
	check(evs.size() == 1 and evs[0]["key"] == "rebuild.mouth_full", "one thing at a time")
	check_eq(w.carrying(), "branch", "still the first branch")
	var n = NeedsCore.new(tuning.get("needs", {}))
	n.hunger = 20
	check(w.eat_carried(n).is_empty(), "a branch isn't eaten")
	_focus_on(w, Vector2(50, 400))
	check(w.focus_id == "" and w.interact(n).is_empty(), "nothing happens with nothing in focus")
	check_eq(n.hunger, 20, "still hungry")
	w.crouching = true
	check(w.pounce_target().is_empty(), "no pouncing while carrying")
	var camp = _world("camp")
	camp.player_state = w.player_state
	_focus_on(camp, camp.pile["pos"] + Vector2(22, 0))
	evs = camp.interact()
	check(evs.size() == 1 and evs[0]["key"] == "rebuild.not_prey", "not for the pile")
	var ps = w.player_state
	ps.drop_carried()
	check_eq(ps.carried_item, "", "passing out drops it")


func test_peeling_bark() -> void:
	_preset("rebuilding")
	var w = _world("hunting_grounds_2")
	var pk: Dictionary = w.pickup_by_id("bark_1")
	check(float(pk["hold_s"]) >= 1.0 and float(pk["hold_s"]) <= 2.0, "a 1-2 s hold")
	_focus_on(w, pk["pos"] + Vector2(12, 0))
	check_eq(w.focus_id, w.PICKUP_PREFIX + "bark_1", "the bark has the prompt")
	var evs: Array[Dictionary] = w.interact()
	check(evs.size() == 1 and evs[0]["type"] == "peeling", "peeling")
	check_eq(w.action, "peel", "busy peeling")
	check_near(w.action_total, float(pk["hold_s"]), 0.01, "for hold_s")
	w.step(0.5, Vector2.ZERO, false)
	check(w.cancel_peel(), "let go early")
	check_eq(w.carrying(), "", "nothing taken")
	check(w.pickups_wanted.has("bark_1"), "still there")
	w.interact()
	var got := false
	for i in 60:
		for ev in w.step(1.0 / 30.0, Vector2.ZERO, false):
			got = got or (ev["type"] == "pickup" and ev["item"] == "bark")
	check(got and w.carrying() == "bark", "held all the way: a strip of bark")


# --- D4 / D5: the pickups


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
			if not w.bounds.encloses(r) or w._prop_solids.any(func(s): return s.intersects(r)):
				continue
			seen[k] = true
			queue.append(q)
	return seen


func test_enough_pickups_and_all_reachable() -> void:
	_preset("rebuilding")
	var counts := {"branch": 0, "bark": 0}
	for area in ["hunting_grounds", "hunting_grounds_2"]:
		var w = _world(area)
		var seen := _reach(w, w.spawns["start"]["pos"] if w.spawns.has("start") else w.player_pos)
		for pk: Dictionary in w.pickups:
			counts[pk["item"]] += 1
			# Somewhere within its talk radius Fern can stand.
			var ok := false
			for k: Vector2i in seen:
				var p := Vector2(k) * 4.0
				w.player_pos = p
				if w.distance_to_rect(pk["rect"]) <= pk["talk_radius"]:
					ok = true
					break
			check(ok, "%s %s can be reached" % [area, pk["id"]])
			check(w.bounds.has_point(pk["pos"]), "%s %s inside the area" % [area, pk["id"]])
	check(counts["branch"] >= story.rebuild.total_needed("branch") + 2, "more branches than needed (%d)" % counts["branch"])
	check(counts["bark"] >= story.rebuild.total_needed("bark"), "enough bark (%d)" % counts["bark"])


func test_pickups_only_while_rebuilding_and_taken_stay_gone() -> void:
	var w = _world("hunting_grounds")
	check(w.pickups_wanted.is_empty(), "none before the rebuild")
	_preset("rebuilding")
	story.rebuild.take("hunting_grounds", "branch_1")
	w = _world("hunting_grounds")
	check(not w.pickups_wanted.has("branch_1"), "taken stays gone")
	check(w.pickups_wanted.has("branch_2"), "the rest are there")


# --- Scene select and the save hook


func test_presets() -> void:
	var sp = ScenePresets.new()
	for id in ["morning_after", "rebuilding"]:
		check(sp.ids().has(id), "preset %s" % id)
	_preset("morning_after")
	check(story.rebuild_meeting_due(gs) and not story.is_night(gs), "morning_after: the meeting next, daylight")
	check(gs.damage.is_damaged("den_apprentices"), "morning_after: still wrecked")
	_preset("rebuilding")
	check(story.rebuilding(gs), "rebuilding")


func test_rebuild_survives_save_and_load() -> void:
	_preset("rebuilding")
	story.rebuild.deliver(gs, "apprentices", "branch")
	for item in ["branch", "branch", "bark"]:
		story.rebuild.deliver(gs, "leader", item)
	story.rebuild.take("hunting_grounds_2", "bark_2")
	var blob := JSON.stringify({"state": gs.save_data(), "story": story.save_data()})
	var back: Dictionary = JSON.parse_string(blob)
	var gs2 := GameStateCore.new()
	gs2.load_save_data(back["state"])
	var s2 = Story.new()
	s2.load_save_data(back["story"])
	check_eq(gs2.get_flag("raid"), "rebuild", "raid")
	check_eq(gs2.get_flag("fixed_leader"), true, "a whole den")
	check(not gs2.damage.is_damaged("den_leader") and gs2.damage.is_damaged("den_apprentices"), "damage as it was")
	check_eq(s2.rebuild.brought_of("apprentices", "branch"), 1, "what was brought")
	check(s2.rebuild.is_taken("hunting_grounds_2", "bark_2"), "what was taken")
	check_eq(s2.rebuild.jobs()[0]["n"], 3, "the checklist")
