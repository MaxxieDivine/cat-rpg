extends "res://tests/test_base.gd"
## The playtester (tools/playtest/, docs/systems/playtester.md), without
## playing: every scenario file uses known steps, targets and presets; the
## config has every threshold; the route finder plans a way across camp
## that Fern can really walk; and the report turns numbers into the right
## findings (a cut-off bubble, a follower behind, cats in a heap, all well).

const JsonData := preload("res://scripts/core/json_data.gd")
const Areas := preload("res://scripts/core/areas.gd")
const GameStateCore := preload("res://scripts/core/game_state.gd")
const Pathfinder := preload("res://tools/playtest/pathfinder.gd")
const Report := preload("res://tools/playtest/report.gd")
const DIR := "res://data/playtests"


func _consts() -> Dictionary:
	return (load("res://tools/playtest/playtest.gd") as GDScript).get_script_constant_map()


func _scenarios() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json") and f != "config.json":
			var d := JsonData.load_dict(DIR.path_join(f))
			d["file"] = f
			out.append(d)
	return out


func test_scenarios_are_valid() -> void:
	var presets: Array = JsonData.load_dict("res://data/scene_select.json").get("presets", []).map(func(p): return str(p.get("id", "")))
	var c := _consts()
	var ids: Array[String] = []
	var list := _scenarios()
	check(list.size() >= 2, "there are scenarios (%d)" % list.size())
	for sc in list:
		var f: String = sc["file"]
		check(str(sc.get("id", "")) != "" and str(sc.get("label", "")) != "", "%s has an id and a label" % f)
		check(not ids.has(str(sc.get("id", ""))), "%s: id is unique" % f)
		ids.append(str(sc.get("id", "")))
		check_eq(f.get_basename(), str(sc.get("id", "")), "%s: the file is named after its id" % f)
		check(presets.has(str(sc.get("preset", ""))), "%s: preset '%s' is in scene_select.json" % [f, sc.get("preset", "")])
		for st in sc.get("styles", ["walk"]):
			check(["walk", "trot"].has(st), "%s: style %s is walk or trot" % [f, st])
		check(not (sc.get("steps", []) as Array).is_empty(), "%s has steps" % f)
		for step: Dictionary in sc.get("steps", []):
			var kind := str(step.get("do", ""))
			check(c["STEPS"].has(kind), "%s: step '%s' is known" % [f, kind])
			if kind == "go":
				var to: Dictionary = step.get("to", {})
				check(to.size() >= 1 and c["TARGETS"].has(str(to.keys()[0])), "%s: go has a known target (%s)" % [f, to])
			if kind == "talk":
				check(str(step.get("npc", "")) != "", "%s: talk names a cat" % f)


func test_config_has_every_threshold() -> void:
	var cfg := JsonData.load_dict(DIR.path_join("config.json"))
	for k in ["body_px", "read_cps", "read_pad_s", "settle_s", "lag_body", "lag_min_s", "stuck_s", "heap_px", "heap_cats", "heap_min_s", "bubble_far_body", "bubble_offscreen_s", "long_lock_s", "silent_lock_s", "typing_slow_s", "fade_long_s", "logic_ms_warn", "shot_every_s", "shot_delay_s", "max_shots"]:
		check(cfg.has(k), "config.json has %s" % k)


func test_route_across_camp_is_walkable() -> void:
	var w = Areas.new().load_world("camp", JsonData.load_dict("res://data/tuning.json"), GameStateCore.new())
	var pf = Pathfinder.new(w)
	var from: Vector2 = Vector2(676, 220)  # world.json spawn from_hunting (the entrance)
	var to: Vector2 = w.markers.get("MeetingSpot", Vector2(200, 200))
	var route: Array[Vector2] = pf.route(from, to)
	check(route.size() >= 1, "a route from the entrance to Larch's rock (%d points)" % route.size())
	var prev := from
	for p in route:
		check(pf.walkable(p), "waypoint %s is walkable" % p)
		check(pf.clear_line(prev, p) or prev.distance_to(p) < 6.0, "straight walk %s -> %s is clear" % [prev, p])
		prev = p
	if not route.is_empty():
		check(route[route.size() - 1].distance_to(to) < 16.0, "it ends by the rock (%s)" % route[route.size() - 1])
	# Every solid is avoided: no waypoint stands in one.
	for s: Rect2 in w.solids:
		for p in route:
			check(not s.has_point(p), "waypoint %s is not inside a solid %s" % [p, s])


func _obs(extra: Dictionary) -> Dictionary:
	var o := {"t": 60.0, "free_s": 40.0, "walked_body": 30.0, "areas": ["camp"], "events": [], "locks": [], "scenes": [], "bubbles": [], "follow": {}, "heaps": {}, "transitions": [], "talks_missed": [], "needs_start": [80, 80], "needs_end": [70, 70], "logic_ms_avg": 1.0, "logic_ms_max": 1.5}
	o.merge(extra, true)
	return o


func _texts(f: Array[Dictionary], level: String) -> String:
	return " | ".join(f.filter(func(x): return x["level"] == level).map(func(x): return x["text"]))


func test_report_turns_numbers_into_findings() -> void:
	var cfg := JsonData.load_dict(DIR.path_join("config.json"))
	var bad := {"status": "done", "obs": _obs({
		"bubbles": [{"t": 3.0, "area": "camp", "speaker": "larch", "text": "Is everyone here?", "shown_s": 1.0, "meant_s": 2.5, "visible_s": 1.0, "offscreen_s": 0.0, "far_s": 0.0, "max_dist": 2.0, "cut": true, "why": "Fern left camp", "unheard": 2}],
		"follow": {"hunting_grounds": {"rook": {"max_lag": 3.4, "lag_s": 2.0, "worst_s": 2.0, "worst_at": 10.0, "offscreen_s": 0.0, "avg_dist": 2.0, "max_dist": 4.0}}},
		"heaps": {"hunting_grounds_2": {"max_cats": 6, "s": 5.0, "worst_s": 5.0}},
	})}
	var f: Array[Dictionary] = Report.findings(bad, cfg)
	var warns := _texts(f, "warn")
	check(warns.contains("cut off after 1.0 of 2.5 s because Fern left camp") and warns.contains("The 2 lines after it never showed"), "a cut-off bubble (%s)" % warns)
	check(warns.contains("fell behind their place in line: up to 3.4 body lengths, for up to 2.0 s"), "a follower behind (%s)" % warns)
	check(warns.contains("6 cats (Fern counted) stood on top of each other"), "a heap (%s)" % warns)
	var good := {"status": "done", "obs": _obs({
		"bubbles": [{"t": 3.0, "area": "camp", "speaker": "larch", "text": "Is everyone here?", "shown_s": 2.5, "meant_s": 2.5, "visible_s": 2.5, "offscreen_s": 0.0, "far_s": 0.0, "max_dist": 2.0, "cut": false, "unheard": 0}],
		"follow": {"hunting_grounds": {"rook": {"max_lag": 1.2, "lag_s": 0.0, "worst_s": 0.0, "worst_at": 0.0, "offscreen_s": 0.0, "avg_dist": 2.0, "max_dist": 3.0}}},
		"transitions": [{"from": "camp", "to": "hunting_grounds", "t": 5.0, "fade_s": 0.6, "followers_before": 5, "followers_after": 5}],
	})}
	f = Report.findings(good, cfg)
	check_eq(_texts(f, "warn"), "", "no warnings when all is well")
	var oks := _texts(f, "ok")
	check(oks.contains("kept their places in line") and oks.contains("Every follower arrived") and oks.contains("All 1 speech bubbles") and oks.contains("Every step finished"), "the all-clear lines (%s)" % oks)
	var skipped: Array[Dictionary] = Report.findings({"status": "skipped"}, cfg)
	check(skipped.is_empty(), "a skipped run has no findings")
