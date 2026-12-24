extends "res://tests/test_base.gd"
## The Gathering trip, 2.17 (core, headless): Larch's call once the camp is
## rebuilt (the cutscene file, a headless run: gathering = called, night),
## the raid stays over at night, goals and no patrols on the trip, leaving
## camp starts it, the tribe and the arrow by the next exit, walk-and-talk
## spots (layout talks: found where Fern stands, only while their "when"
## matches, speakers real, lines short), the Hunting Grounds stop talk, the
## chatter's timing, presets and the save hook.

const Story := preload("res://scripts/core/story.gd")
const Areas := preload("res://scripts/core/areas.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameStateCore := preload("res://scripts/core/game_state.gd")
const Cutscene := preload("res://scripts/core/cutscene.gd")
const ScenePresets := preload("res://scripts/core/scene_presets.gd")
const PlayerState := preload("res://scripts/core/player_state.gd")
const Chatter := preload("res://scripts/core/chatter.gd")

var gcfg: Dictionary
var tuning: Dictionary
var strings: Dictionary
var speakers: Dictionary
var story
var gs


func before_each() -> void:
	gcfg = JsonData.load_dict("res://data/story.json")["gathering"]
	tuning = JsonData.load_dict("res://data/tuning.json")
	strings = JsonData.load_dict("res://data/strings.json")
	speakers = JsonData.load_dict("res://data/speakers.json")
	speakers = speakers.get("speakers", speakers)
	story = Story.new()
	gs = GameStateCore.new()


func _preset(id: String) -> void:
	gs = GameStateCore.new()
	var p: Dictionary = ScenePresets.new().resolved(id)
	ScenePresets.apply_flags(p, gs)
	story = Story.new()
	if p.has("story"):
		story.load_save_data(p["story"])


func _world(id: String):
	var w = Areas.new().load_world(id, tuning, gs)
	w.player_state = PlayerState.new()
	return w


## Runs cutscene `path` headless in `w`: the lines said ("speaker: text").
func _run(path: String, w) -> Array[String]:
	var data: Dictionary = Cutscene.load_file(path)
	var cs = Cutscene.new(data)
	var lines: Array[String] = []
	var evs: Array[Dictionary] = cs.start(w, gs, w.player_pos)
	var t := 0.0
	while t < 60.0 and not cs.is_done():
		for ev in evs:
			if ev["type"] == "line":
				lines.append(str(ev["speaker"]) + ": " + gs.format_text(str(ev["text"])))
		if not cs.line.is_empty():
			evs = cs.advance()
			continue
		w.step(1.0 / 30.0, Vector2.ZERO, false)
		evs = cs.step(1.0 / 30.0, w.player_pos)
		t += 1.0 / 30.0
	check(cs.is_done(), "%s ends" % path.get_file())
	return lines


# --- Larch's call


func test_the_call_is_due_once_the_camp_is_rebuilt() -> void:
	_preset("rebuild_last_jobs")
	check(not story.gathering_due(gs), "not while rebuilding")
	_preset("camp_rebuilt")
	check(story.gathering_due(gs), "due once camp_rebuilt")
	check(story.blocks_patrols(gs), "no patrols: the call comes first")
	check_eq(story.goal_key(gs), "", "no goal before the call")
	var data: Dictionary = Cutscene.load_file(str(gcfg["call_cutscene"]))
	check(Cutscene.check(data, speakers, gs).is_empty(), "the file checks out: %s" % [Cutscene.check(data, speakers, gs)])
	var w = _world("camp")
	w.player_pos = Vector2(452, 210)
	var lines := _run(str(gcfg["call_cutscene"]), w)
	var all := " | ".join(lines)
	check(all.contains("larch: Tonight the moon is full. The tribes meet at the Gathering, and they need to hear about these rogues."), "Max's first line (%s)" % all)
	check(all.contains("larch: %s, you're coming with us." % gs.get_cat_name("fern")), "and Fern is coming")
	check_eq(gs.get_flag("gathering"), "called", "gathering = called")
	check_eq(gs.get_flag("night"), true, "night")
	check(not story.gathering_due(gs), "once")
	check(story.tribe_waiting(gs), "the tribe waits")
	check_eq(data.get("then", {}).get("spawn", ""), "_here", "the fade keeps Fern where she stands")
	check(strings.has(str(data["then"]["message"])), "the line on black is a real string")
	check_eq(story.goal_key(gs), str(gcfg["goal_meet"]), "goal: meet the others")
	check_eq(str(strings[str(gcfg["goal_meet"])]), "Meet the others at the camp entrance.", "Max's goal text")


func test_the_raid_stays_over_on_the_trip_night() -> void:
	_preset("gathering_leaving")
	check(gs.get_flag("night") == true and gs.get_flag("raid_night") == true, "night, and the raid night flag still set from before")
	check(not story.raid_on(gs), "but the raid isn't on")
	check(not story.can_rest(gs), "no sleeping it away")
	for id in gcfg["tribe"]:
		check(not story.absent(gs, str(id), "camp"), "%s is about" % id)
	var w = _world("camp")
	check(w.npc_by_id("slate").is_empty(), "no rogues in camp")


# --- On the way


func test_leaving_camp_starts_the_trip() -> void:
	_preset("gathering_leaving")
	check(story.tribe_waiting(gs) and not story.on_trip(gs), "waiting")
	check(story.leave_camp(gs), "leaving starts it")
	check(story.on_trip(gs), "on the way")
	check(not story.leave_camp(gs), "once")
	check_eq(story.goal_key(gs), str(gcfg["goal_trip"]), "goal: head to the Gathering")
	check_eq(str(strings[str(gcfg["goal_trip"])]), "Head to the Gathering.", "goal text")
	check(story.blocks_patrols(gs), "no patrols on the trip")


func test_the_whole_tribe_goes() -> void:
	var tribe: Array[String] = story.trip_tribe()
	for id in ["larch", "rook", "wick", "bram", "sorrel"]:
		check(tribe.has(id), "%s goes" % id)
	check(not story.trip_tribe(["wick"]).has("wick"), "a cat the story keeps away doesn't")
	var cats: Dictionary = JsonData.load_dict("res://data/cats.json")
	cats = cats.get("cats", cats)
	for id in tribe:
		var c: Dictionary = cats.get(id, {})
		check(c.get("anims", c).has("walk"), "%s can walk" % id)


## Arriving at an area's west edge (no room behind her), the tribe stands
## spread out beside Fern while she waits, not in one heap on her; once she
## walks they fall in behind.
func test_no_heap_at_an_edge() -> void:
	var w = _world("hunting_grounds_2")
	w.follow_gap = float(gcfg["follow_gap"])
	w.place_at_spawn("from_hunting_grounds")
	var tribe := ["larch", "rook", "wick", "bram", "sorrel"]
	for i in tribe.size():
		w.add_follower(tribe[i], {"footprint": Vector2(16, 5)})
	w.reset_trail()
	for i in 120:
		w.step(1.0 / 60.0, Vector2.ZERO, false)
	var pts: Array[Vector2] = [w.player_pos]
	for id in tribe:
		pts.append(w.npc_by_id(id)["pos"])
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			var d: Vector2 = (pts[i] - pts[j]).abs()
			check(d.x >= 16.0 or d.y >= 8.0, "cats %d and %d aren't on top of each other (%s, %s)" % [i, j, pts[i], pts[j]])
	for i in 180:
		w.step(1.0 / 60.0, Vector2.RIGHT, false)
	for i in tribe.size():
		var slot: Vector2 = w.trail_point(w.follow_gap * (i + 1))
		check(w.npc_by_id(tribe[i])["pos"].distance_to(slot) < 20.0, "%s falls in behind her once she walks (%s, place %s)" % [tribe[i], w.npc_by_id(tribe[i])["pos"], slot])


func test_the_arrow_points_at_the_next_exit() -> void:
	_preset("gathering_leaving")
	for area_id: String in gcfg["next_exit"]:
		var w = _world(area_id)
		var at: Vector2 = story.trip_arrow(gs, area_id, w.exits)
		check(at != Vector2.INF, "an arrow in %s" % area_id)
		var exit: Dictionary = {}
		for e in w.exits:
			if e["id"] == gcfg["next_exit"][area_id]:
				exit = e
		check(not exit.is_empty(), "%s has %s" % [area_id, gcfg["next_exit"][area_id]])
		var r: Rect2 = exit["rect"]
		check(at.x < r.position.x and at.distance_to(r.get_center()) < 40.0, "%s: just before the exit (%s, %s)" % [area_id, at, r])
	check_eq(story.trip_arrow(gs, "hunting_grounds_2", _world("hunting_grounds_2").exits), Vector2.INF, "none in Hunting Grounds 2 yet")
	gs = GameStateCore.new()
	check_eq(story.trip_arrow(gs, "camp", _world("camp").exits), Vector2.INF, "none before the trip")


# --- Walk-and-talk


func test_talk_spots_play_only_on_the_trip() -> void:
	var expect := {"camp": ["setting_out"], "hunting_grounds": ["trip_chat_1", "trip_stop", "trip_chat_2"]}
	_preset("camp_rebuilt")
	for area_id: String in expect:
		var w = _world(area_id)
		for t in w.talks:
			w.player_pos = (t["rect"] as Rect2).get_center()
			check(w.talk_at_player().is_empty(), "%s:%s closed before the trip" % [area_id, t["id"]])
	_preset("gathering_leaving")
	var camp = _world("camp")
	check_eq(camp.talks.map(func(t): return t["id"]), expect["camp"], "camp's talk")
	camp.player_pos = (camp.talks[0]["rect"] as Rect2).get_center()
	check_eq(camp.talk_at_player().get("id", ""), "setting_out", "found where Fern stands")
	check(camp.talk_at_player(["setting_out"]).is_empty(), "not once done")
	camp.player_pos = Vector2(452, 210)
	check(camp.talk_at_player().is_empty(), "not elsewhere")
	gs.set_flag("gathering", "out")
	var hg = _world("hunting_grounds")
	check_eq(hg.talks.map(func(t): return t["id"]), expect["hunting_grounds"], "the Hunting Grounds' talks")
	for t in hg.talks:
		var r: Rect2 = t["rect"]
		check(r.position.y <= 0.0 and r.end.y >= hg.size.y, "%s spans the area, so she can't miss it" % t["id"])
		hg.player_pos = Vector2(r.get_center().x, 220)
		check_eq(hg.talk_at_player().get("id", ""), t["id"], "%s found" % t["id"])
	var stop: Array = hg.talks.filter(func(t): return t["cutscene"] != "")
	check_eq(stop.size(), 1, "one stop talk in the area")


func test_talk_lines_are_real_and_short() -> void:
	var states: Array[String] = []
	for v in JsonData.load_dict("res://data/state.json")["flags"]["gathering"]["values"]:
		states.append(str(v))
	for area_id in Areas.new().ids():
		var data: Dictionary = Areas.new().area_data(area_id)
		for t: Dictionary in data.get("talks", []):
			check(t.has("lines") != t.has("cutscene"), "%s: lines or a cutscene" % t["id"])
			for l: Dictionary in t.get("lines", []):
				var who := str(l.get("speaker", ""))
				check(speakers.has(who), "%s: speaker %s" % [t["id"], who])
				var text: String = gs.format_text(str(l.get("text", "")))
				check(text.length() <= 48, "%s: short enough for a bubble (%s)" % [t["id"], text])
				check(not text.contains("{"), "%s: no unknown placeholder (%s)" % [t["id"], text])
				check(not text.to_lower().contains("clan"), "tribe, never Clan")
			if t.has("cutscene"):
				var cd: Dictionary = Cutscene.load_file(str(t["cutscene"]))
				check(not cd.is_empty(), "%s: its cutscene loads" % t["id"])
				check(Cutscene.check(cd, speakers, gs).is_empty(), "%s: the cutscene checks out: %s" % [t["id"], Cutscene.check(cd, speakers, gs)])


func test_the_stop_talk_tells_of_the_gathering() -> void:
	_preset("gathering_hunting_grounds")
	var w = _world("hunting_grounds")
	var stop: Dictionary = w.talks.filter(func(t): return t["cutscene"] != "")[0]
	w.player_pos = Vector2((stop["rect"] as Rect2).get_center().x, 220)
	for id in story.trip_tribe():
		w.add_follower(id)
	var lines := _run(stop["cutscene"], w)
	var all := " | ".join(lines)
	check(lines.size() >= 6, "a real talk (%d lines)" % lines.size())
	for part in ["Four tribes", "truce", "Rustling Leaves", "Flapping Wings", "Stealthy Paws", "rogues"]:
		check(all.contains(part), "mentions %s (%s)" % [part, all])
	check(all.contains("larch:") and all.contains("rook:"), "Larch and Rook talk")
	check(not all.to_lower().contains("clan"), "tribe, never Clan")


func test_chatter_shows_one_line_after_another() -> void:
	var ch = Chatter.new(tuning["chatter"])
	var evs: Array[Dictionary] = ch.start([{"speaker": "larch", "text": "Is everyone here? Good."}, {"speaker": "rook", "text": "Stay close."}])
	check_eq(evs.size(), 1, "the first bubble at once")
	check_eq(evs[0]["speaker"], "larch", "Larch first")
	var first_s: float = evs[0]["s"]
	check(first_s >= float(tuning["chatter"]["min_s"]) and first_s <= float(tuning["chatter"]["max_s"]), "on screen long enough to read (%.1f s)" % first_s)
	check(ch.seconds_for("a much longer line than the other one, really") > ch.seconds_for("Hi."), "longer lines stay longer")
	var seen: Array[String] = []
	var t := 0.0
	while ch.is_running() and t < 20.0:
		for ev in ch.step(0.05):
			seen.append(ev["type"] + (":" + str(ev["speaker"]) if ev.has("speaker") else ""))
		t += 0.05
	check_eq(seen, ["bubble_end", "bubble:rook", "bubble_end", "end"], "then Rook, then done")
	ch.start([{"speaker": "wick", "text": "Hi."}])
	check_eq(ch.stop(), [{"type": "bubble_end"}] as Array[Dictionary], "stop hides it")
	check(not ch.is_running(), "stopped")


# --- Scene select and the save hook


func test_presets() -> void:
	var sp = ScenePresets.new()
	for id in ["gathering_leaving", "gathering_hunting_grounds"]:
		check(sp.ids().has(id), "preset %s" % id)
	check(sp.check(Areas.new().ids(), GameStateCore.new()).is_empty(), "presets check out: %s" % [sp.check(Areas.new().ids(), GameStateCore.new())])
	var labels: Array = sp.presets.map(func(p): return p.get("label", ""))
	check(labels.has("Gathering: leaving camp"), "Gathering: leaving camp")
	_preset("gathering_leaving")
	check(story.tribe_waiting(gs) and story.tribe_sent, "the tribe already at the entrance")
	check(gs.damage.damaged_ids().is_empty(), "the camp whole")
	_preset("gathering_hunting_grounds")
	check(story.on_trip(gs), "on the way")


func test_the_trip_survives_save_and_load() -> void:
	_preset("gathering_leaving")
	story.leave_camp(gs)
	story.mark_talk("hunting_grounds", "trip_chat_1")
	var blob := JSON.stringify({"state": gs.save_data(), "story": story.save_data()})
	var back: Dictionary = JSON.parse_string(blob)
	var gs2 := GameStateCore.new()
	gs2.load_save_data(back["state"])
	var s2 = Story.new()
	s2.load_save_data(back["story"])
	check(s2.on_trip(gs2), "still on the way")
	check(s2.tribe_sent, "the tribe set out")
	check(s2.talk_done("hunting_grounds", "trip_chat_1"), "a played talk stays played")
	check(not s2.talk_done("hunting_grounds", "trip_stop"), "others don't")
	s2.reset()
	check(not s2.tribe_sent and s2.talks_done.is_empty(), "a new game starts fresh")
