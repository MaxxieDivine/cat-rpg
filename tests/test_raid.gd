extends "res://tests/test_base.gd"
## The rogue raid and rebuilding camp, Part A (core, headless): when the
## meeting is due, the gather step (slots in the GatherArea, everyone facing
## the rock), the meeting cutscene run headless (lines, flag), the meal
## (groups in turn, the pile never below Fern's reserve, cats go home), the
## goals (eat, then rest), bedtime (raid_night, the placeholder line),
## Rook's and Wick's lines, no patrols, the presets, and the flags and meal
## through the save hook. Expected values from data/.

const Story := preload("res://scripts/core/story.gd")
const Areas := preload("res://scripts/core/areas.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const Dialogue := preload("res://scripts/core/dialogue.gd")
const GameStateCore := preload("res://scripts/core/game_state.gd")
const Cutscene := preload("res://scripts/core/cutscene.gd")
const ScenePresets := preload("res://scripts/core/scene_presets.gd")
const Meal := preload("res://scripts/core/meal.gd")

var raid: Dictionary
var tuning: Dictionary
var strings: Dictionary
var story
var gs


func before_each() -> void:
	raid = JsonData.load_dict("res://data/story.json")["raid"]
	tuning = JsonData.load_dict("res://data/tuning.json")
	strings = JsonData.load_dict("res://data/strings.json")
	story = Story.new()
	gs = GameStateCore.new()


func _home_with_wick() -> void:
	ScenePresets.apply_flags(ScenePresets.new().resolved("home_with_wick"), gs)


func _world(area: String = "camp"):
	return Areas.new().load_world(area, tuning, gs)


func _talk(file: String) -> Array[String]:
	var d = Dialogue.new(gs)
	var lines: Array[String] = []
	var line: Dictionary = d.start(JsonData.load_dict(file))
	for i in 20:
		if line.get("type", "") != "line":
			break
		lines.append(gs.format_text(str(line["text"])))
		line = d.choose(0) if not (line.get("choices", []) as Array).is_empty() else d.advance()
	return lines


## Runs cutscene `path` in `w` headless, advancing every line; returns the
## lines said (formatted).
func _play(w, path: String, max_s: float = 60.0) -> Array[String]:
	var cs = Cutscene.new(Cutscene.load_file(path))
	var lines: Array[String] = []
	var evs: Array[Dictionary] = cs.start(w, gs, w.player_pos)
	var t := 0.0
	while t < max_s:
		for ev in evs:
			if ev["type"] == "line":
				lines.append(gs.format_text(str(ev["text"])))
		if cs.is_done():
			break
		if not cs.line.is_empty():
			evs = cs.advance()
			continue
		w.step(1.0 / 30.0, Vector2.ZERO, false)
		evs = cs.step(1.0 / 30.0, w.player_pos)
		t += 1.0 / 30.0
	check(cs.is_done(), "%s ran to the end (%.1f s)" % [path, t])
	return lines


# --- A1: when it starts


func test_the_meeting_is_due_once_home_with_wick() -> void:
	check(not story.meeting_due(gs), "not in a new game")
	_home_with_wick()
	check(story.meeting_due(gs), "home with Wick")
	check_eq(story.meeting_area(), "camp", "in camp")
	check(story.blocks_patrols(gs), "no patrols before the meeting")
	gs.set_flag("rogue_meeting", true)
	check(not story.meeting_due(gs), "only once")
	var other := GameStateCore.new()
	ScenePresets.apply_flags(ScenePresets.new().resolved("rest"), other)
	other.set_flag("rescue", "escaped")
	check(not story.meeting_due(other), "not after the placeholder escape (Wick isn't home)")


func test_larch_and_the_tribe_are_in_camp() -> void:
	_home_with_wick()
	var w = _world()
	for id in ["larch", "rook", "bram", "sorrel", "wick"]:
		check(not w.npc_by_id(id).is_empty(), "%s in camp" % id)
	check(not story.absent(gs, "wick", "camp"), "Wick isn't missing any more")
	check_eq(w.npc_by_id("larch")["pos"], Vector2(w.markers["MeetingSpot"]), "Larch on the rock")


# --- A2: gathering


func test_gather_slots() -> void:
	var zone := Rect2(404, 184, 96, 40)
	var slots: Array[Vector2] = Cutscene.gather_slots(zone, 6)
	check_eq(slots.size(), 6, "six slots")
	for p in slots:
		check(zone.grow(0.5).has_point(p), "slot %s inside the zone" % p)
	for i in slots.size():
		for j in range(i + 1, slots.size()):
			check(slots[i].distance_to(slots[j]) >= 18.0, "slots %d and %d apart" % [i, j])
	check(absf(slots[0].x - zone.get_center().x) <= Cutscene.GATHER_GAP.x * 0.5, "the first slot (Fern's) is in the middle")
	check_eq(slots[0].y, slots[1].y, "front row first")
	check(slots[5].y > slots[0].y, "then a row behind")


func test_gather_step_walks_everyone_to_the_rock() -> void:
	_home_with_wick()
	var w = _world()
	w.place_at_spawn("from_hunting")
	var cs = Cutscene.new({"id": "g", "steps": [{"gather": ["bram", "sorrel", "wick"], "zone": "GatherArea", "toward": "MeetingSpot", "fern": true, "speed": 60}]})
	cs.start(w, gs, w.player_pos)
	check(cs.is_running(), "waits while they walk")
	var t := 0.0
	while cs.is_running() and t < 30.0:
		w.step(1.0 / 30.0, Vector2.ZERO, false)
		cs.step(1.0 / 30.0, w.player_pos)
		t += 1.0 / 30.0
	check(cs.is_done(), "everyone arrived (%.1f s)" % t)
	var zone: Rect2 = w.zones["GatherArea"]
	var rock: Vector2 = w.markers["MeetingSpot"]
	check(zone.grow(1.0).has_point(w.player_pos), "Fern in the crowd (%s)" % w.player_pos)
	check_eq(w.facing, 1 if rock.x >= w.player_pos.x else -1, "Fern faces the rock")
	for id in ["bram", "sorrel", "wick"]:
		var npc: Dictionary = w.npc_by_id(id)
		check(zone.grow(1.0).has_point(npc["pos"]), "%s gathered (%s)" % [id, npc["pos"]])
		check_eq(npc["facing"], 1 if rock.x >= npc["pos"].x else -1, "%s faces the rock" % id)
		check_eq(str(npc["mode"]), "wait", "%s waits there" % id)
		check(npc["pos"].distance_to(w.player_pos) >= 18.0, "%s beside Fern, not on her" % id)


func test_meeting_cutscene() -> void:
	var data: Dictionary = Cutscene.load_file(str(raid["meeting_cutscene"]))
	var speakers: Dictionary = JsonData.load_dict("res://data/speakers.json")
	speakers = speakers.get("speakers", speakers)
	var errs: Array[String] = Cutscene.check(data, speakers, gs)
	check(errs.is_empty(), "the file checks out: %s" % [errs])
	check(data["steps"].any(func(s): return s.has("gather")), "uses the gather step")
	_home_with_wick()
	var w = _world()
	w.place_at_spawn("from_hunting")
	var lines := _play(w, str(raid["meeting_cutscene"]))
	var all := " | ".join(lines)
	for want in ["Gather beneath the rock, everyone.", "Wick is home. He was taken by rogues camped just past the river.",
			"Patrol times.", "Which elders can't run.", "twice as many", "...I should have listened sooner.",
			"These rogues can't stay near our home.", "once we've eaten and rested", "Eat. Sleep. We meet again at dawn."]:
		check(all.contains(want), "says '%s'" % want)
	check_eq(gs.get_flag("rogue_meeting"), true, "sets rogue_meeting")
	check(w.zones["GatherArea"].grow(1.0).has_point(w.player_pos), "Fern ends in the crowd")
	check(story.meal_time(gs), "then the meal")


# --- A4: the meal


func test_the_pile_is_stocked_for_everyone() -> void:
	var cfg: Dictionary = raid["meal"]
	var eaters := 0
	for g in cfg["groups"]:
		eaters += (g as Array).size()
	var want: int = mini(8, maxi(5, eaters + int(cfg["reserve"])))
	check_eq(story.meeting_prey(5, 8), want, "every eater plus Fern's share")
	check(story.meeting_prey(5, 8) >= eaters + int(cfg["reserve"]), "enough for all")
	story.npc_ate("bram")
	check_eq(story.meeting_prey(5, 8), want - 1, "minus what was taken")
	story.fern_ate(gs, true)
	check_eq(story.meeting_prey(5, 8), want - 2, "Fern's bite too")


func test_the_tribe_eats_in_turn_and_leaves_fern_some() -> void:
	gs.set_flag("rogue_meeting", true)
	var w = _world()
	w.pile["prey"] = story.meeting_prey(int(w.pile["prey"]), int(w.pile["max"]))
	var start: int = w.pile["prey"]
	var meal = Meal.new(raid["meal"])
	var order: Array[String] = []
	var both_out := false
	var done := false
	var t := 0.0
	while t < 120.0 and not done:
		for ev in meal.step(w, 1.0 / 30.0):
			if ev["type"] == "npc_ate":
				order.append(ev["id"])
				story.npc_ate(ev["id"])
			if ev["type"] == "meal_done":
				done = true
		var walking := 0
		for id in ["wick", "bram"]:
			if str(w.npc_by_id(id).get("mode", "")) == "goto":
				walking += 1
		both_out = both_out or walking == 2
		w.step(1.0 / 30.0, Vector2.ZERO, false)
		t += 1.0 / 30.0
	check(done, "the meal ends (%.1f s)" % t)
	var by_group: Array = order.slice(0, 2)
	by_group.sort()
	check_eq(by_group, ["bram", "wick"], "the first pair ate first (%s)" % [order])
	check_eq(order.slice(2), ["sorrel", "rook"] as Array[String], "then the others, in turn")
	check(both_out, "two at a time (the first group)")
	check_eq(w.pile["prey"], start - order.size(), "one prey each")
	check(int(w.pile["prey"]) >= int(raid["meal"]["reserve"]), "some left for Fern")
	for i in 900:
		w.step(1.0 / 30.0, Vector2.ZERO, false)
	for id in meal.eaters():
		check_eq(str(w.npc_by_id(id).get("mode", "")), "", "%s home again" % id)
	check(t < 90.0, "under a minute and a half (%.1f s)" % t)


func test_the_reserve_is_kept_for_fern() -> void:
	var w = _world()
	w.pile["prey"] = 2
	var meal = Meal.new(raid["meal"])
	for i in 3600:
		meal.step(w, 1.0 / 30.0)
		w.step(1.0 / 30.0, Vector2.ZERO, false)
		if meal.is_done():
			break
	check_eq(w.pile["prey"], 2, "never below the reserve while Fern hasn't eaten")
	var again = Meal.new(raid["meal"], ["wick", "bram", "sorrel"])
	check_eq(again.eaters().size(), 4, "every eater listed")
	var w2 = _world()
	w2.pile["prey"] = 6
	for i in 3600:
		again.step(w2, 1.0 / 30.0)
		w2.step(1.0 / 30.0, Vector2.ZERO, false)
		if again.is_done():
			break
	check_eq(w2.pile["prey"], 5, "a reload carries on: only Rook still to eat")


func test_eating_goals() -> void:
	gs.set_flag("rescue", "rescued")
	gs.set_flag("rogue_meeting", true)
	check_eq(story.goal_key(gs), str(raid["goal_eat"]), "eat first")
	check_eq(str(strings[raid["goal_eat"]]), "Eat something, then rest.", "goal text")
	story.fern_ate(gs, false)
	check_eq(gs.get_flag("meal_eaten"), true, "meal_eaten")
	check_eq(story.goal_key(gs), str(raid["goal_rest"]), "then rest")
	check_eq(str(strings[raid["goal_rest"]]), "Rest in the apprentices' den.", "goal text")
	check(story.blocks_patrols(gs), "no patrols tonight")


func test_fern_eats_from_the_pile_during_the_meal() -> void:
	const NeedsCore := preload("res://scripts/core/needs.gd")
	gs.set_flag("rogue_meeting", true)
	var w = _world()
	w.pile["prey"] = story.meeting_prey(int(w.pile["prey"]), int(w.pile["max"]))
	var n = NeedsCore.new(tuning.get("needs", {}))
	n.hunger = 30
	w.player_pos = w.pile["pos"] + Vector2(20, 2)
	w._update_focus()
	check_eq(w.focus_id, w.PILE_ID, "the pile has focus")
	var before: int = w.pile["prey"]
	var evs: Array[Dictionary] = w.interact(n)
	check(evs.any(func(e): return e["type"] == "eat"), "the normal interact eats")
	check_eq(w.pile["prey"], before - 1, "one prey fewer")


# --- A5: bedtime


func test_bedtime() -> void:
	gs.set_flag("rescue", "rescued")
	check(not story.can_rest(gs), "no bedtime before the meeting")
	gs.set_flag("rogue_meeting", true)
	check(story.can_rest(gs), "bedtime after the meeting")
	check_eq(story.sleep_message_key(gs), str(raid["sleep_message"]), "the sleep line")
	check_eq(str(strings[raid["sleep_message"]]), "The camp settles. You curl up in your nest and drift off...", "line text")
	story.rest(gs)
	check_eq(gs.get_flag("raid_night"), true, "raid_night")
	check_eq(gs.get_flag("night"), true, "the raid night (Part B, test_raid_night.gd)")
	check(not story.can_rest(gs), "once")
	check(not story.meal_time(gs), "the meal is over")
	check(story.raid_waking(gs), "asleep until the raid wakes her")
	check(story.blocks_patrols(gs), "no patrols tonight")


func test_rook_and_wick_after_the_rescue() -> void:
	_home_with_wick()
	gs.set_flag("rogue_meeting", true)
	var lines := _talk("res://data/dialogue/rook.json")
	check(lines.size() == 1 and lines[0].contains("Eat, then sleep"), "Rook sends Fern to eat (%s)" % [lines])
	lines = _talk("res://data/dialogue/wick.json")
	check_eq(lines, ["Thanks. I owe you one."] as Array[String], "Wick thanks her")
	gs.set_flag("raid_night", true)
	lines = _talk("res://data/dialogue/wick.json")
	check(not lines.has("Thanks. I owe you one."), "only that evening")


# --- Scene select and the save hook


func test_presets() -> void:
	var sp = ScenePresets.new()
	for id in ["home_with_wick", "after_meeting"]:
		check(sp.ids().has(id), "preset %s" % id)
	gs = GameStateCore.new()
	ScenePresets.apply_flags(sp.resolved("home_with_wick"), gs)
	check(story.meeting_due(gs), "home_with_wick: the meeting is next")
	check(not story.absent(gs, "wick", "camp"), "home_with_wick: Wick in camp")
	check(not story.is_night(gs), "home_with_wick: day")
	check_eq(sp.resolved("home_with_wick")["area"], "camp", "in camp")
	gs = GameStateCore.new()
	ScenePresets.apply_flags(sp.resolved("after_meeting"), gs)
	check(story.meal_time(gs) and not story.meeting_due(gs), "after_meeting: ready to eat")
	check_eq(story.goal_key(gs), str(raid["goal_eat"]), "after_meeting: goal")
	var p: Dictionary = sp.resolved("after_meeting")
	var w = _world()
	check(w.zones["GatherArea"].grow(4.0).has_point(Vector2(p["pos"][0], p["pos"][1])), "after_meeting: in the clearing")


func test_raid_flags_survive_save_and_load() -> void:
	_home_with_wick()
	gs.set_flag("rogue_meeting", true)
	story.npc_ate("wick")
	story.npc_ate("bram")
	story.fern_ate(gs, true)
	story.rest(gs)
	var blob := JSON.stringify({"state": gs.save_data(), "story": story.save_data()})
	var back: Dictionary = JSON.parse_string(blob)
	var gs2 := GameStateCore.new()
	gs2.load_save_data(back["state"])
	var story2 = Story.new()
	story2.load_save_data(back["story"])
	for f in ["rogue_meeting", "meal_eaten", "raid_night"]:
		check_eq(gs2.get_flag(f), true, "%s survives" % f)
	check_eq(gs2.get_flag("rescue"), "rescued", "wick_rescued survives")
	check_eq(story2.meal_taken, 3, "the meal's prey count survives")
	check_eq(story2.meal_done, ["wick", "bram"] as Array[String], "who ate survives")
