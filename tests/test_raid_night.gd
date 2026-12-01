extends "res://tests/test_base.gd"
## The rogue raid, Part B (core, headless): the damage states (core, the
## camp layout intact and wrecked, the save hook), waking on the raid night
## (the wake cutscene: sound, shake, line), stepping outside starts the raid
## (damage on, rogues in, the tribe asleep), the rogues' jobs and the shove
## (any rogue, the cutscene headless, the goal), debris never trapping Fern
## (every path end reachable with room to spare), the presets. Expected
## values from data/.

const Story := preload("res://scripts/core/story.gd")
const Areas := preload("res://scripts/core/areas.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameStateCore := preload("res://scripts/core/game_state.gd")
const Cutscene := preload("res://scripts/core/cutscene.gd")
const ScenePresets := preload("res://scripts/core/scene_presets.gd")
const CampDamage := preload("res://scripts/core/camp_damage.gd")
const World := preload("res://scripts/core/world.gd")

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


func _world(area: String = "camp"):
	return Areas.new().load_world(area, tuning, gs)


## The camp once Fern has stepped outside on the raid night.
func _raid_camp():
	_preset("raid_clearing")
	story.start_raid(gs)
	return _world()


func _prop(w, type: String) -> Dictionary:
	for pr: Dictionary in w.props:
		if pr["type"] == type:
			return pr
	return {}


## Runs `data` (a cutscene) in `w` headless, advancing every line.
func _play(w, data: Dictionary) -> Dictionary:
	var cs = Cutscene.new(data)
	var lines: Array[String] = []
	var kinds: Array[String] = []
	var evs: Array[Dictionary] = cs.start(w, gs, w.player_pos)
	var t := 0.0
	var path: Array[Vector2] = []
	while t < 40.0:
		for ev in evs:
			kinds.append(str(ev["type"]))
			if ev["type"] == "line":
				lines.append(gs.format_text(str(ev["text"])))
			if ev["type"] == "sound":
				kinds.append("sound:" + str(ev["name"]))
		if cs.is_done():
			break
		if not cs.line.is_empty():
			evs = cs.advance()
			continue
		for ev in w.step(1.0 / 30.0, Vector2.ZERO, false):
			pass
		path.append(w.player_pos)
		evs = cs.step(1.0 / 30.0, w.player_pos)
		t += 1.0 / 30.0
	check(cs.is_done(), "%s ran to the end" % data.get("id", ""))
	return {"lines": lines, "kinds": kinds, "path": path, "then": cs.then}


# --- B2: damage states


func test_damage_core() -> void:
	var d = CampDamage.new()
	check(not d.is_damaged("pile"), "intact by default")
	d.damage("pile")
	d.damage("paths")
	check(d.is_damaged("pile") and d.is_damaged("paths"), "damaged")
	check_eq(d.damaged_ids(), ["paths", "pile"] as Array[String], "listed")
	d.repair("pile")
	check(not d.is_damaged("pile"), "repaired")
	var back = CampDamage.new()
	back.load_save_data(JSON.parse_string(JSON.stringify(d.save_data())))
	check_eq(back.damaged_ids(), ["paths"] as Array[String], "through JSON")
	back.load_save_data({"pile": "melted", "paths": "damaged"})
	check_eq(back.damaged_ids(), ["paths"] as Array[String], "bad states dropped")


func test_every_raid_damage_id_is_in_the_camp() -> void:
	var ids: Array[String] = CampDamage.ids_in(camp)
	for id in raid["damage"]:
		check(ids.has(str(id)), "%s is a camp damageable" % id)
	var kinds := {}
	for d: Dictionary in camp["damageables"]:
		kinds[d["kind"]] = true
	for k in ["den", "pile", "paths", "ground"]:
		check(kinds.has(k), "something of kind %s" % k)
	# Everything that only shows when damaged names a real damage id.
	for key in ["props", "ground"]:
		for item: Dictionary in camp[key]:
			if item.has("only_damaged"):
				check(ids.has(str(item["only_damaged"])), "%s %s names a damageable" % [key, item.get("type", item.get("art"))])
			if item.get("damage") is Dictionary:
				check(ids.has(str(item["damage"]["id"])), "%s's damage id" % item["type"])


func test_camp_intact_and_wrecked() -> void:
	var intact = _world()
	check(_prop(intact, "debris").is_empty(), "no debris in a whole camp")
	check_eq(_prop(intact, "den_fern")["art"], "prop.den_fern", "the den whole")
	check_eq(_prop(intact, "lichen")["art"], "prop.lichen", "the lichen whole")
	check(int(intact.pile["prey"]) > 0, "prey on the pile")
	check(not intact.ground.any(func(g): return g["art"] == "decor.claw_marks"), "no claw marks")
	check_eq(intact.damageables.size(), camp["damageables"].size(), "the registry loads")
	var w = _raid_camp()
	for id in raid["damage"]:
		check(w.is_damaged(str(id)), "%s damaged" % id)
	check_eq(_prop(w, "den_fern")["art"], "prop.den_fern_torn", "the apprentices' den torn")
	check_eq(_prop(w, "lichen")["art"], "prop.lichen_torn", "the leader's den's lichen torn down")
	var debris: Array = w.props.filter(func(p): return str(p["type"]).begins_with("debris"))
	check(debris.size() >= 3, "debris on the paths (%d)" % debris.size())
	for p: Dictionary in debris:
		check(w.on_path(p["pos"]) or w.on_path(p["pos"] + Vector2(0, -6)) or w.on_path(p["pos"] + Vector2(0, 6)), "debris at %s lies on a path" % p["pos"])
	check_eq(w.pile["prey"], 0, "the pile emptied")
	check(w.ground.filter(func(g): return g["art"] == "decor.rogue_bones").size() >= 2, "bones by the pile")
	check(w.ground.filter(func(g): return g["art"] == "decor.claw_marks").size() >= 4, "claw marks across the clearing")
	check(w.ground.any(func(g): return str(g["art"]).begins_with("decor.fern_scraps")), "torn fern scattered")


func test_damage_survives_save_and_load() -> void:
	var w = _raid_camp()
	check(w.is_damaged("pile"), "wrecked")
	var blob := JSON.stringify({"state": gs.save_data(), "story": story.save_data()})
	var back: Dictionary = JSON.parse_string(blob)
	check(back["state"].has("camp_damage"), "saved in one place: camp_damage")
	var gs2 := GameStateCore.new()
	gs2.load_save_data(back["state"])
	for id in raid["damage"]:
		check(gs2.damage.is_damaged(str(id)), "%s still damaged after loading" % id)
	for f in ["raid_night", "night", "rogues_in_camp"]:
		check_eq(gs2.get_flag(f), true, "%s survives" % f)
	check_eq(gs2.get_flag("raid"), "outside", "raid survives")
	var w2 = Areas.new().load_world("camp", tuning, gs2)
	check_eq(_prop(w2, "den_fern")["art"], "prop.den_fern_torn", "the loaded camp looks wrecked")
	gs2.reset()
	check(gs2.damage.damaged_ids().is_empty(), "a new game is whole")


# --- B1: waking


func test_the_raid_wakes_fern() -> void:
	_preset("raid_wake")
	check(story.raid_waking(gs), "asleep on the raid night")
	check(story.is_night(gs), "night")
	var den = _world("apprentices_den")
	check(not den.npc_by_id("sleeper_a").is_empty() and not den.npc_by_id("sleeper_b").is_empty(), "the other apprentices asleep")
	den.place_at_spawn("nest")
	var r := _play(den, Cutscene.load_file(story.raid_cutscene("wake")))
	check(r["kinds"].has("sound:crash"), "a crash")
	check(r["kinds"].has("shake"), "the screen shakes")
	check(r["kinds"].find("sound:crash") < r["kinds"].find("line"), "the crash before the line")
	check_eq(r["lines"], ["A crash outside. Yowling. Something is tearing at the den walls."] as Array[String], "the line")
	check_eq(gs.get_flag("raid"), "woken", "woken")
	check(not story.raid_waking(gs) and story.raid_ready(gs), "ready to go out")
	check_eq(story.goal_key(gs), str(raid["goal_outside"]), "goal")
	check_eq(str(strings[raid["goal_outside"]]), "Go outside.", "goal text")


# --- B2 / B3: outside


func test_stepping_outside_starts_the_raid() -> void:
	_preset("raid_clearing")
	var before = _world()
	for id in raid["rogues"]:
		check(before.npc_by_id(str(id)).is_empty(), "no %s before she steps out" % id)
	check(story.raid_ready(gs), "woken")
	story.start_raid(gs)
	check_eq(gs.get_flag("raid"), "outside", "outside")
	check_eq(gs.get_flag("rogues_in_camp"), true, "rogues in camp")
	check_eq(story.goal_key(gs), str(raid["goal_stop"]), "goal: stop them")
	check(story.blocks_patrols(gs), "no patrols")
	var w = _world()
	for id in raid["rogues"]:
		check(not w.npc_by_id(str(id)).is_empty(), "%s in camp" % id)
	for id in raid["asleep"]:
		check(story.absent(gs, str(id), "camp"), "%s asleep in a den" % id)
	check(not story.absent(gs, "bram", "hunting_grounds"), "only in camp")
	check_eq(str(strings[raid["arrive"]]), "Rogues! They're wrecking the camp!", "the arrival line")


func test_three_rogues_at_work() -> void:
	var w = _raid_camp()
	var den_at: Vector2 = _prop(w, "den_fern")["pos"]
	var pile_at: Vector2 = w.pile["pos"]
	var slate: Dictionary = w.npc_by_id("slate")
	var dragger: Dictionary = w.npc_by_id("rogue_a")
	var scratcher: Dictionary = w.npc_by_id("rogue_b")
	check(slate["pos"].distance_to(den_at) < 60.0, "Slate at the apprentices' den (%s)" % slate["pos"])
	check_eq(slate["work"], "fern", "tearing ferns")
	check(not (slate["fidgets"] as Array).is_empty(), "yowling at it")
	check_eq(dragger["carry"], "life.mouse_carried", "one drags prey")
	var path: Array = dragger["path"]
	check(path[0].distance_to(pile_at) < path[path.size() - 1].distance_to(pile_at), "from the pile...")
	var entrance: Rect2 = w.exits.filter(func(e): return e["id"] == "to_hunting_grounds")[0]["rect"]
	check(path[path.size() - 1].distance_to(entrance.get_center()) < path[0].distance_to(entrance.get_center()), "...towards the entrance")
	check_eq(scratcher["work"], "dirt", "one scratches the ground")
	var marks: Array = w.ground.filter(func(g): return g["art"] == "decor.claw_marks")
	check(marks.any(func(g): return g["pos"].distance_to(scratcher["pos"]) < 40.0), "among the claw marks")
	# They keep at it.
	w.player_pos = Vector2(452, 330)
	var d0: float = dragger["distance"]
	var s0: float = slate["distance"]
	for i in 300:
		w.step(1.0 / 30.0, Vector2.ZERO, false)
	check(dragger["distance"] > d0 + 60.0, "the dragger keeps walking (%.0f px)" % (dragger["distance"] - d0))
	check(slate["distance"] > s0 + 5.0, "Slate keeps at the den")


func test_any_rogue_can_be_leapt_at() -> void:
	var w = _raid_camp()
	for id in raid["rogues"]:
		var npc: Dictionary = w.npc_by_id(str(id))
		w.player_pos = npc["pos"] + Vector2(22 if npc["pos"].x < 600 else -22, 2)
		w._update_focus()
		check_eq(w.focus_id, id, "%s has the paw prompt" % id)
		check_eq(w.focus_kind(), "npc", "%s is a cat in focus" % id)
		var evs: Array[Dictionary] = w.interact()
		check(evs.size() == 1 and evs[0]["type"] == "shove" and evs[0]["id"] == id, "interact at %s: a shove event (%s)" % [id, evs])
		check(not w.is_talking(), "no conversation")


# --- B4: the shove


func test_shove_cutscene() -> void:
	var data: Dictionary = Cutscene.load_file(story.raid_cutscene("shove"))
	var speakers: Dictionary = JsonData.load_dict("res://data/speakers.json")
	speakers = speakers.get("speakers", speakers)
	var errs: Array[String] = Cutscene.check(Cutscene.bind(data, {"$target": "rogue_b"}), speakers, gs)
	check(errs.is_empty(), "the file checks out: %s" % [errs])
	for target in raid["rogues"]:
		var w = _raid_camp()
		var npc: Dictionary = w.npc_by_id(str(target))
		npc["wait"] = 1.0e9
		var start: Vector2 = npc["pos"] + Vector2(30, 2)
		w.player_pos = start
		var r := _play(w, Cutscene.bind(data, {"$target": target}))
		var closest := INF
		for p: Vector2 in r["path"]:
			closest = minf(closest, p.distance_to(npc["pos"]))
		check(closest < 12.0, "%s: Fern leaps at him (%.0f px)" % [target, closest])
		check(w.player_pos.distance_to(npc["pos"]) > 30.0, "%s: and is thrown back" % target)
		check_eq(w.facing, 1 if npc["pos"].x >= w.player_pos.x else -1, "%s: facing him again" % target)
		check(r["kinds"].has("shake"), "%s: a shake" % target)
		check(r["lines"].has("Back to your nest, little one."), "%s: Slate's line (%s)" % [target, r["lines"]])
		check_eq(gs.get_flag("raid"), "shoved", "%s: shoved" % target)
		check_eq(story.goal_key(gs), str(raid["goal_wake"]), "%s: goal" % target)
		check(r["then"].is_empty(), "%s: straight on to waking the tribe (Part C)" % target)
	check_eq(str(strings[raid["goal_wake"]]), "Wake the tribe! ({n} / {total})", "goal text")
	check_eq(str(strings[raid["alone"]]), "You can't stop them alone. Wake the tribe!", "after that")


# --- Debris never traps Fern


## Cells (every `step` px) Fern can stand on with a footprint of `fp`,
## flood-filled from `from`, against the camp's fixed solids.
func _reach(w, from: Vector2, fp: Vector2, step: float = 4.0) -> Dictionary:
	var blocked := func(p: Vector2) -> bool:
		var r: Rect2 = w.footprint_rect(p, fp)
		if not w.bounds.encloses(r):
			return true
		for s: Rect2 in w._prop_solids:
			if s.intersects(r):
				return true
		return false
	var key := func(p: Vector2) -> Vector2i: return Vector2i(roundi(p.x / step), roundi(p.y / step))
	var seen := {}
	var start := Vector2(key.call(from)) * step
	var queue: Array[Vector2] = [start]
	seen[key.call(start)] = true
	while not queue.is_empty():
		var p: Vector2 = queue.pop_back()
		for d in [Vector2(step, 0), Vector2(-step, 0), Vector2(0, step), Vector2(0, -step)]:
			var q: Vector2 = p + d
			var k: Vector2i = key.call(q)
			if seen.has(k) or blocked.call(q):
				continue
			seen[k] = true
			queue.append(q)
	return seen


func test_debris_never_traps_fern() -> void:
	var w = _raid_camp()
	# Room for a cat twice Fern's width: gaps of two to three tiles.
	var wide: Vector2 = w.player_footprint * 2.0
	var seen := _reach(w, w.spawns["from_apprentices_den"]["pos"], wide)
	var key := func(p: Vector2) -> Vector2i: return Vector2i(roundi(p.x / 4.0), roundi(p.y / 4.0))
	var near := func(p: Vector2) -> bool:
		for dx in range(-3, 4):
			for dy in range(-3, 4):
				if seen.has(key.call(p) + Vector2i(dx, dy)):
					return true
		return false
	for line: PackedVector2Array in w.path_lines:
		for i in line.size():
			var p: Vector2 = line[i]
			if not w.bounds.grow(-12.0).has_point(p):
				continue
			check(near.call(p), "path point %s reachable with room to spare" % p)
	for e: Dictionary in w.exits:
		check(near.call((e["rect"] as Rect2).get_center() + Vector2(-12 if e["id"] == "to_hunting_grounds" else 0, 10 if e["id"] == "to_apprentices_den" else 0)), "exit %s reachable" % e["id"])
	check(near.call(w.pile["pos"] + Vector2(24, 0)), "the pile reachable")
	for p: Dictionary in w.props.filter(func(p): return str(p["type"]).begins_with("debris")):
		for s: Rect2 in w._prop_solids:
			if s == p["rect"] or s.intersects(p["rect"]):
				continue
			var gap := maxf(maxf(s.position.x - p["rect"].end.x, p["rect"].position.x - s.end.x), maxf(s.position.y - p["rect"].end.y, p["rect"].position.y - s.end.y))
			check(gap >= wide.x, "debris at %s leaves a wide gap (%.0f px to %s)" % [p["pos"], gap, s])


# --- Scene select


func test_presets() -> void:
	var sp = ScenePresets.new()
	for id in ["raid_wake", "raid_clearing"]:
		check(sp.ids().has(id), "preset %s" % id)
	_preset("raid_wake")
	check(story.raid_waking(gs), "raid_wake: asleep, about to wake")
	check_eq(sp.resolved("raid_wake")["area"], "apprentices_den", "raid_wake: in her den")
	check_eq(sp.resolved("raid_wake")["spawn"], "nest", "raid_wake: in her nest")
	_preset("raid_clearing")
	check(story.raid_ready(gs), "raid_clearing: steps out into the raid")
	check_eq(sp.resolved("raid_clearing")["area"], "camp", "raid_clearing: in camp")
