extends "res://tests/test_base.gd"
## The rogue raid, Part C (core, headless): the three dens (config, the
## warriors' den in camp, wake spots only during the raid), waking (flags,
## counts, who is in camp), the courage meter (drops only with cats near,
## faster with more, hissing and its cooldown, Slate last, bolting), a whole
## chase with the tribe under two minutes, Slate's line and the quick talk
## headless, the guards, resting into the morning, the presets, the save
## hook. Expected values from data/.

const Story := preload("res://scripts/core/story.gd")
const Areas := preload("res://scripts/core/areas.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameStateCore := preload("res://scripts/core/game_state.gd")
const Cutscene := preload("res://scripts/core/cutscene.gd")
const ScenePresets := preload("res://scripts/core/scene_presets.gd")
const RaidDrive := preload("res://scripts/core/raid_drive.gd")

var raid: Dictionary
var tuning: Dictionary
var strings: Dictionary
var camp: Dictionary
var story
var gs


func before_each() -> void:
	raid = JsonData.load_dict("res://data/story.json")["raid"]
	tuning = JsonData.load_dict("res://data/tuning.json")
	strings = JsonData.load_dict("res://data/strings.json")
	camp = JsonData.load_dict("res://data/world.json")
	story = Story.new()
	gs = GameStateCore.new()


func _preset(id: String) -> void:
	gs = GameStateCore.new()
	ScenePresets.apply_flags(ScenePresets.new().resolved(id), gs)


## The camp as game.gd builds it: absent cats out, woken cats at their den
## mouths (off the rock), awake.
func _camp():
	var w = Areas.new().load_world("camp", tuning, gs)
	for npc: Dictionary in w.npcs.duplicate():
		if story.absent(gs, npc["id"], "camp"):
			w.remove_npc(npc["id"])
	for id in story.awake_cats(gs):
		var d: Dictionary = story.den_of(id)
		var at := Vector2(d["mouth"][0], d["mouth"][1])
		var npc: Dictionary = w.npc_by_id(id)
		if npc.is_empty():
			for e: Dictionary in camp["npcs"]:
				if e["id"] == id:
					npc = w.add_npc(e, at)
		npc["perch"] = 0.0
		w.place_npc(id, at, 1)
	return w


# --- C1: the dens


func test_three_dens_to_wake() -> void:
	check_eq(story.dens().size(), 3, "three dens")
	var ids: Array = story.dens().map(func(d): return d["id"])
	for want in ["warriors", "leader", "apprentices"]:
		check(ids.has(want), "the %s den" % want)
	var w = Areas.new().load_world("camp", tuning)
	var spot_ids: Array = camp["spots"].map(func(s): return s["id"])
	for d: Dictionary in story.dens():
		check(spot_ids.has(d["spot"]), "%s: its wake spot" % d["id"])
		check(GameStateCore.new().is_known_flag(str(d["flag"])), "%s: its flag" % d["id"])
		check(strings.has(str(d["line"])), "%s: its line" % d["id"])
		check(w.bounds.has_point(Vector2(d["mouth"][0], d["mouth"][1])), "%s: its mouth in camp" % d["id"])
		for id in d["cats"]:
			check((raid["asleep"] as Array).has(id), "%s sleeps through the raid until woken" % id)
	check_eq(str(strings[story.den("leader")["line"]]).contains("invited"), true, "the leader's den has its own line")
	check_eq(GameStateCore.new().format_text(str(strings[story.den("warriors")["line"]])), "Rook! Bram! Rogues in camp!", "the warriors' line")
	# The warriors' den stands in camp, with a way in to its mouth.
	check(w.props.any(func(p): return p["art"] == "prop.den_warriors"), "the warriors' den is in camp")
	check(w.on_path(Vector2(story.den("warriors")["mouth"][0], story.den("warriors")["mouth"][1]), 6.0), "a path to it")


func test_wake_spots_only_during_the_raid() -> void:
	var plain = Areas.new().load_world("camp", tuning)
	for d: Dictionary in story.dens():
		check(not plain.is_open(plain.spot_by_id(str(d["spot"]))), "%s: closed in plain tests" % d["spot"])
	gs.set_flag("raid_night", true)
	gs.set_flag("night", true)
	gs.set_flag("raid", "outside")
	var w = Areas.new().load_world("camp", tuning, gs)
	check(not w.is_open(w.spot_by_id("wake_warriors")), "not before the shove")
	gs.set_flag("raid", "shoved")
	check(w.is_open(w.spot_by_id("wake_warriors")), "after the shove")
	# The wake prompt wins over the den door it stands on.
	for d: Dictionary in story.dens():
		var sp: Dictionary = w.spot_by_id(str(d["spot"]))
		w.player_pos = (sp["rect"] as Rect2).get_center() + Vector2(0, 7)
		w._update_focus()
		check_eq(w.focus_id, d["spot"], "%s has the prompt" % d["spot"])
		var evs: Array[Dictionary] = w.interact()
		check(evs.size() == 1 and evs[0]["type"] == "wake", "%s: a wake event" % d["spot"])
	story.wake_den(gs, "warriors")
	check(not w.is_open(w.spot_by_id("wake_warriors")), "a woken den's prompt goes")
	w.player_pos = (w.spot_by_id("warriors_den_door")["rect"] as Rect2).get_center() + Vector2(0, 7)
	w._update_focus()
	check_eq(w.focus_id, "warriors_den_door", "then just the door")


func test_waking_counts_and_who_is_up() -> void:
	_preset("raid_wake_tribe")
	check_eq(story.woken_count(gs), 0, "nobody up")
	check_eq(story.goal_key(gs), str(raid["goal_wake"]), "goal: wake the tribe")
	check_eq(story.goal_counts(gs), {"n": 0, "total": 3}, "0 / 3")
	check(not story.driving(gs), "not driving yet")
	for id in raid["asleep"]:
		check(story.absent(gs, str(id), "camp"), "%s asleep" % id)
	check(story.wake_den(gs, "wake_warriors"), "wakes by spot id")
	check(not story.wake_den(gs, "warriors"), "once")
	check(story.driving(gs), "driving once anyone is up")
	check_eq(story.goal_counts(gs), {"n": 1, "total": 3}, "1 / 3")
	for id in ["rook", "bram", "sorrel"]:
		check(not story.absent(gs, id, "camp"), "%s is up" % id)
	check(story.absent(gs, "larch", "camp"), "Larch still asleep")
	var w = _camp()
	check(not w.npc_by_id("rook").is_empty(), "Rook in camp at night (his layout says day only)")
	story.wake_den(gs, "leader")
	story.wake_den(gs, "apprentices")
	check(story.all_woken(gs), "all up")
	check_eq(story.goal_key(gs), str(raid["goal_driven"]), "goal: drive them out")
	check_eq(story.goal_counts(gs), {"n": 0, "total": 3}, "0 / 3 driven")
	check_eq(str(strings[raid["goal_driven"]]), "Rogues driven out: {n} / {total}", "goal text")


func test_wake_den_cutscene() -> void:
	var data: Dictionary = Cutscene.load_file(str(raid["den_cutscene"]))
	var speakers: Dictionary = JsonData.load_dict("res://data/speakers.json")
	speakers = speakers.get("speakers", speakers)
	for d: Dictionary in story.dens():
		var bound: Dictionary = Cutscene.bind(data, {"$line": gs.format_text(str(strings[d["line"]]))})
		check(Cutscene.check(bound, speakers, gs).is_empty(), "%s: checks out" % d["id"])
		check(bound["steps"].any(func(s): return s.get("sound", "") == "yowl"), "%s: a yowl" % d["id"])
		check(bound["steps"].any(func(s): return s.get("text", "") == gs.format_text(str(strings[d["line"]]))), "%s: the line" % d["id"])


# --- C2: courage


func test_courage_drops_only_with_cats_near() -> void:
	_preset("raid_driving")
	var w = _camp()
	var drive = RaidDrive.new(raid["courage"], raid["rogues"])
	# Nobody near: no change.
	drive.step(w, 1.0, [], true)
	for id in raid["rogues"]:
		check_eq(drive.courage_of(id), 1.0, "%s: nobody near, full courage" % id)
	# One cat next to rogue_b, then two.
	var rb: Vector2 = w.npc_by_id("rogue_b")["pos"]
	w.place_npc("bram", rb + Vector2(20, 0))
	drive._retarget = 99.0
	drive.step(w, 1.0, ["bram"], true)
	var one: float = 1.0 - drive.courage_of("rogue_b")
	check_near(one, float(raid["courage"]["per_cat"]), 0.001, "one cat: per_cat a second")
	w.place_npc("rook", rb + Vector2(-20, 0))
	var before: float = drive.courage_of("rogue_b")
	drive.step(w, 1.0, ["bram", "rook"], true)
	var two: float = before - drive.courage_of("rogue_b")
	check(two > one * 2.0, "two cats more than twice as fast (%.3f vs %.3f)" % [two, one])
	check_eq(drive.courage_of("slate"), 1.0, "the others untouched")


func test_hiss() -> void:
	_preset("raid_driving")
	var w = _camp()
	var drive = RaidDrive.new(raid["courage"], raid["rogues"])
	var evs: Array[Dictionary] = drive.hiss(w, "rogue_a", true)
	check(evs.size() == 1 and evs[0]["type"] == "hiss", "a hiss")
	check_near(drive.courage_of("rogue_a"), 1.0 - float(raid["courage"]["hiss_drop"]), 0.001, "a big drop")
	check(drive.hiss(w, "rogue_a", true).is_empty(), "nothing during the cooldown")
	drive.step(w, float(raid["courage"]["hiss_cooldown"]) + 0.01, [], true)
	check(not drive.hiss(w, "rogue_a", true).is_empty(), "again after the cooldown")
	drive.courage["rogue_a"] = 0.1
	drive.hiss_wait = 0.0
	evs = drive.hiss(w, "rogue_a", true)
	check(evs.any(func(e): return e["type"] == "bolt" and e["id"] == "rogue_a" and not e["last"]), "a hiss can break him")


func test_slate_goes_last() -> void:
	_preset("raid_driving")
	var w = _camp()
	var drive = RaidDrive.new(raid["courage"], raid["rogues"])
	drive.courage["slate"] = 0.05
	drive.hiss(w, "slate", true)
	check_near(drive.courage_of("slate"), float(raid["courage"]["last_floor"]), 0.001, "Slate holds while the others are in camp")
	for id in ["rogue_a", "rogue_b"]:
		drive.driven_out(id)
	drive.hiss_wait = 0.0
	drive.courage["slate"] = 0.1
	var evs: Array[Dictionary] = drive.hiss(w, "slate", false)
	check(evs.size() == 1, "not until the whole tribe is up (%s)" % [evs])
	drive.hiss_wait = 0.0
	evs = drive.hiss(w, "slate", true)
	check(evs.any(func(e): return e["type"] == "bolt" and e["last"]), "then he bolts, last")
	drive.driven_out("slate")
	check(drive.all_gone(), "all gone")


func test_helpers_close_in_and_stop_short() -> void:
	_preset("raid_driving")
	var w = _camp()
	var drive = RaidDrive.new(raid["courage"], raid["rogues"])
	drive.per_cat = 0.0
	var helpers: Array = story.awake_cats(gs)
	w.player_pos = Vector2(452, 330)
	for i in 30 * 12:
		drive.step(w, 1.0 / 30.0, helpers, true)
		w.step(1.0 / 30.0, Vector2.ZERO, false)
	for h in helpers:
		var hp: Vector2 = w.npc_by_id(h)["pos"]
		var nearest := INF
		for r in raid["rogues"]:
			nearest = minf(nearest, hp.distance_to(w.npc_by_id(r)["pos"]))
		check(nearest <= float(raid["courage"]["near_px"]), "%s stands near a rogue (%.0f px)" % [h, nearest])
		check(nearest >= 10.0, "%s stops short, no fighting (%.0f px)" % [h, nearest])


func test_a_whole_chase_takes_under_two_minutes() -> void:
	_preset("raid_driving")
	var w = _camp()
	var drive = RaidDrive.new(raid["courage"], raid["rogues"])
	var helpers: Array = story.awake_cats(gs)
	w.player_pos = Vector2(452, 330)
	var order: Array[String] = []
	var t := 0.0
	while t < 180.0 and not drive.all_gone():
		for ev in drive.step(w, 1.0 / 30.0, helpers, true):
			if ev["type"] == "bolt":
				order.append(ev["id"])
				drive.driven_out(ev["id"])
				if not ev["last"]:
					w.leave_npc(ev["id"], [w.markers["CampEntrance"], w.markers["CampOut"]], drive.run_speed)
		w.step(1.0 / 30.0, Vector2.ZERO, false)
		t += 1.0 / 30.0
	print("     raid chase without a hiss: %.0f s" % t)
	check(drive.all_gone(), "all driven out (%.0f s)" % t)
	check(t < 120.0, "without a single hiss, under two minutes (%.0f s)" % t)
	check(t > 30.0, "but long enough that hissing helps (%.0f s)" % t)
	check_eq(order[order.size() - 1], "slate", "Slate last (%s)" % [order])


# --- C3 / C4: Slate's line, the quick talk


func test_slate_leaves_and_the_quick_talk() -> void:
	_preset("raid_driving")
	var w = _camp()
	var speakers: Dictionary = JsonData.load_dict("res://data/speakers.json")
	speakers = speakers.get("speakers", speakers)
	var data: Dictionary = Cutscene.load_file(str(raid["driven_cutscene"]))
	check(Cutscene.check(data, speakers, gs).is_empty(), "the file checks out: %s" % [Cutscene.check(data, speakers, gs)])
	for id in ["rogue_a", "rogue_b"]:
		w.remove_npc(id)
	w.player_pos = Vector2(452, 300)
	var cs = Cutscene.new(data)
	var lines: Array[String] = []
	var evs: Array[Dictionary] = cs.start(w, gs, w.player_pos)
	var t := 0.0
	var slate_near_gate := false
	while t < 60.0 and not cs.is_done():
		for ev in evs:
			if ev["type"] == "line":
				lines.append(gs.format_text(str(ev["text"])))
				if ev["speaker"] == "slate":
					slate_near_gate = w.npc_by_id("slate")["pos"].distance_to(w.markers["CampEntrance"]) < 12.0
		if not cs.line.is_empty():
			evs = cs.advance()
			continue
		w.step(1.0 / 30.0, Vector2.ZERO, false)
		evs = cs.step(1.0 / 30.0, w.player_pos)
		t += 1.0 / 30.0
	check(cs.is_done(), "it ends")
	check(slate_near_gate, "Slate stops at the entrance for his line")
	check_eq(lines[0], "Run us out of your little camp, then. The forest is big, and you are few.", "his line")
	for want in ["Is anyone hurt?", "Only my pride.", "The pile's gone. The dens are torn open. The paths are a mess.",
			"We can't rebuild in the dark. Rest now. We start at first light.", "Rook, Bram, guard the entrance."]:
		check(lines.has(want), "says: %s" % want)
	for i in 30 * 12:
		w.step(1.0 / 30.0, Vector2.ZERO, false)
	check(w.npc_by_id("slate").is_empty(), "Slate gone")
	check_eq(gs.get_flag("rogues_in_territory"), true, "rogues_in_territory")
	check_eq(gs.get_flag("rogues_in_camp"), false, "out of camp")
	check_eq(gs.get_flag("raid"), "settled", "settled")
	check(w.npc_by_id("larch").is_empty() and w.npc_by_id("sorrel").is_empty() and w.npc_by_id("wick").is_empty(), "the others back to their dens")
	for id: String in raid["guards"]:
		check(w.npc_by_id(id)["pos"].distance_to(w.markers[raid["guards"][id]]) < 2.0, "%s on guard" % id)
	check_eq(story.goal_key(gs), str(raid["goal_rest"]), "goal: rest")
	for id in ["larch", "sorrel", "wick"]:
		check(story.absent(gs, id, "camp"), "after a reload %s is asleep" % id)
	for id: String in raid["guards"]:
		check(not story.absent(gs, id, "camp"), "after a reload %s guards" % id)


# --- C5: back to bed, morning


func test_rest_into_the_morning() -> void:
	_preset("raid_driving")
	story.start_raid(gs)
	gs.set_flag("raid", "settled")
	gs.set_flag("rogues_in_camp", false)
	gs.set_flag("rogues_in_territory", true)
	check(story.can_rest(gs), "she can rest")
	check_eq(story.sleep_message_key(gs), str(raid["rest_message"]), "the messy nest line")
	story.rest(gs)
	check_eq(gs.get_flag("raid"), "morning", "morning")
	check(not story.is_night(gs), "the tint off")
	check(not story.raid_on(gs), "the raid is over")
	check(gs.damage.is_damaged("den_apprentices") and gs.damage.is_damaged("paths"), "the damage stays")
	check(not story.absent(gs, "bram", "camp"), "the tribe about again")
	var w = Areas.new().load_world("camp", tuning, gs)
	check(w.npc_by_id("slate").is_empty(), "no rogues in camp")
	check(not story.can_rest(gs), "nothing more to sleep off")


# --- Scene select and the save hook


func test_presets() -> void:
	var sp = ScenePresets.new()
	for id in ["raid_wake_tribe", "raid_driving"]:
		check(sp.ids().has(id), "preset %s" % id)
	_preset("raid_wake_tribe")
	check_eq(gs.get_flag("raid"), "shoved", "wake_tribe: after the shove")
	for id in raid["damage"]:
		check(gs.damage.is_damaged(str(id)), "wake_tribe: %s wrecked" % id)
	check_eq(story.woken_count(gs), 0, "wake_tribe: nobody up")
	_preset("raid_driving")
	check(story.all_woken(gs), "driving: the tribe up")
	check(story.driving(gs), "driving")


func test_drive_survives_save_and_load() -> void:
	story.drive.courage["rogue_b"] = 0.3
	story.drive.driven_out("rogue_a")
	var back: Dictionary = JSON.parse_string(JSON.stringify(story.save_data()))
	var story2 = Story.new()
	story2.load_save_data(back)
	check_near(story2.drive.courage_of("rogue_b"), 0.3, 0.001, "courage")
	check_eq(story2.drive.gone, ["rogue_a"] as Array[String], "who has gone")
	story2.reset()
	check(story2.drive.gone.is_empty() and story2.drive.courage_of("slate") == 1.0, "a new game resets it")
