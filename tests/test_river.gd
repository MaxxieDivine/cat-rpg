extends "res://tests/test_base.gd"
## The river crossing (core, headless): stepping stones (scripts/core/stones.gd)
## in data/river_crossing.json. Fern can't wade in; every stone is inside the
## level, water stones are in the water and bank stones on clear land; the
## stones join both banks, with one dead end (the gravel bar and its catmint);
## a hop goes to the stone nearest the aim and lands on it exactly; on a
## stone the stick only aims; the find is picked up once.

const Areas := preload("res://scripts/core/areas.gd")
const Stones := preload("res://scripts/core/stones.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameStateCore := preload("res://scripts/core/game_state.gd")
const World := preload("res://scripts/core/world.gd")
const DT := 1.0 / 60.0
const AREA := "river_crossing"

var areas
var tuning: Dictionary


func before_each() -> void:
	areas = Areas.new()
	tuning = JsonData.load_dict("res://data/tuning.json")


func _world():
	return areas.load_world(AREA, tuning, GameStateCore.new())


func _pos(w, id: String) -> Vector2:
	return w.stones.by_id(id)["pos"]


## Fern aims at stone `id` and hops there. Returns every event until she
## lands, or [] (and a failed check) if the hop wasn't offered.
func _hop_to(w, id: String) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var dir: Vector2 = (_pos(w, id) - w.player_pos).normalized()
	events.append_array(w.step(DT, dir, false))
	if not check_eq(w.focus_id, w.STONE_PREFIX + id, "aiming at %s offers it" % id):
		return []
	events.append_array(w.interact())
	for i in 120:
		if not w.is_leaping():
			break
		events.append_array(w.step(DT, Vector2.ZERO, false))
	check(not w.is_leaping(), "the hop to %s ends" % id)
	check(w.player_pos.distance_to(_pos(w, id)) < 0.01, "Fern lands exactly on %s" % id)
	return events


## Fern stands on land right by the south bank stone.
func _at_south_bank(w) -> void:
	w.place_at_spawn("start")
	w.player_pos = _pos(w, "south_bank") + Vector2(0, 6)


func test_river_layout() -> void:
	var w = _world()
	if not check(w != null and w.stones != null, "the river crossing loads, with stones"):
		return
	var pts: PackedVector2Array = w.stream["points"]
	check(pts[0].x <= 0.0 and pts[pts.size() - 1].x >= w.size.x, "the river runs edge to edge")
	check(w.exits.is_empty(), "a test area: no exits (Scene select only)")
	var banks := 0
	for st: Dictionary in w.stones.list:
		var p: Vector2 = st["pos"]
		var r: Rect2 = World.footprint_rect(p, w.player_footprint)
		check(w.bounds.encloses(r), "%s is inside the level" % st["id"])
		if st["bank"]:
			banks += 1
			check(not w.in_stream(p, 2.0), "bank stone %s is on land" % st["id"])
			check(not w.solids.any(func(s: Rect2) -> bool: return s.intersects(r)), "bank stone %s is clear to stand on" % st["id"])
		else:
			check(w.in_stream(p), "%s is in the water" % st["id"])
		for o: Dictionary in w.stones.list:
			if o["id"] != st["id"]:
				check(p.distance_to(o["pos"]) >= 20.0, "%s and %s don't overlap" % [st["id"], o["id"]])
	check_eq(banks, 2, "one bank stone each side")
	check(w.stones.by_id("gravel_bar")["find"] == "catmint", "the gravel bar holds the catmint")
	check(w.in_stream(Vector2(300, 200)), "the middle of the level is water")


func test_stones_join_both_banks_with_one_dead_end() -> void:
	var w = _world()
	var s = w.stones
	# No near misses: every pair is clearly in reach or clearly out of it.
	for a: Dictionary in s.list:
		for b: Dictionary in s.list:
			var d: float = (a["pos"] as Vector2).distance_to(b["pos"])
			check(d <= s.reach or d >= s.reach + 4.0, "%s-%s is clearly in or out of reach (%.1f)" % [a["id"], b["id"], d])
	# Breadth first from the south bank.
	var seen := {"south_bank": true}
	var queue: Array = ["south_bank"]
	while not queue.is_empty():
		var id: String = queue.pop_front()
		for n: Dictionary in s.neighbours(s.by_id(id)):
			if not seen.has(n["id"]):
				seen[n["id"]] = true
				queue.append(n["id"])
	check(seen.size() == s.list.size(), "every stone can be reached (%s)" % [seen.keys()])
	check(seen.has("north_bank"), "the north bank can be reached")
	# The gravel bar is a dead end: one way in, no bank next to it.
	var bar: Array = s.neighbours(s.by_id("gravel_bar")).map(func(n): return n["id"])
	check_eq(bar, ["w2"], "the gravel bar is reached only from the stone before it")
	var fork: Array = s.neighbours(s.by_id("fork")).map(func(n): return n["id"])
	fork.sort()
	check_eq(fork, ["s2", "s3", "w1"], "the fork: back, the way across, the wrong way")


func test_cant_wade_in() -> void:
	var w = _world()
	var bank: float = w.stream["bank"]
	for x in [40.0, 160.0, 220.0, 300.0, 420.0, 560.0]:
		w.place_at_spawn("start")
		w.player_pos = Vector2(x, w.stream_y(x) + 90.0)
		for i in 240:
			w.step(DT, Vector2.UP, true)
		check(not w.in_stream(w.player_pos, -bank), "walking north at x=%d stops before the water (%s)" % [x, w.player_pos])
		w.player_pos = Vector2(x, w.stream_y(x) - 90.0)
		for i in 240:
			w.step(DT, Vector2.DOWN, true)
		check(not w.in_stream(w.player_pos, -bank), "walking south at x=%d stops before the water (%s)" % [x, w.player_pos])


func test_no_hop_away_from_a_bank_stone() -> void:
	var w = _world()
	w.place_at_spawn("start")
	w.player_pos = Vector2(480, w.stream_y(480) + 80.0)
	for i in 60:
		w.step(DT, Vector2.UP, false)
	check(not w.focus_id.begins_with(w.STONE_PREFIX), "only a bank stone is a place to hop from")
	check(w.interact().is_empty(), "interact does nothing there")


func test_hop_across() -> void:
	var w = _world()
	_at_south_bank(w)
	w.step(DT, Vector2.UP, false)
	check_eq(w.focus_kind(), "stone", "by the bank stone, facing the water, a stone takes focus")
	for id in ["s1", "s2", "fork", "s3", "s4", "s5"]:
		var ev := _hop_to(w, id)
		check(ev.any(func(e): return e["type"] == "hop"), "a hop event for %s" % id)
		check(ev.any(func(e): return e["type"] == "hop_land" and e["id"] == id), "a landing event for %s" % id)
		check_eq(w.stones.perch, id, "Fern stands on %s" % id)
		# On a stone the stick only aims.
		var before: Vector2 = w.player_pos
		for i in 30:
			w.step(DT, Vector2.RIGHT, true)
		check(w.player_pos == before, "on %s, pushing the stick doesn't move her" % id)
	_hop_to(w, "north_bank")
	check_eq(w.stones.perch, "", "on the north bank she walks again")
	var at: Vector2 = w.player_pos
	for i in 30:
		w.step(DT, Vector2.UP, false)
	check(w.player_pos.y < at.y - 5.0, "and walks on up the bank")


func test_hop_back() -> void:
	var w = _world()
	_at_south_bank(w)
	_hop_to(w, "s1")
	_hop_to(w, "s2")
	_hop_to(w, "s1")
	_hop_to(w, "south_bank")
	check_eq(w.stones.perch, "", "back on the south bank")


func test_aim_at_open_water_offers_nothing() -> void:
	var w = _world()
	_at_south_bank(w)
	for id in ["s1", "s2", "fork"]:
		_hop_to(w, id)
	# Down-right from the fork: only water.
	w.step(DT, Vector2(0.6, 1).normalized(), false)
	check_eq(w.focus_id, "", "no stone that way: nothing to hop to")
	check(w.interact().is_empty(), "interact does nothing")
	check_eq(w.stones.perch, "fork", "still on the fork")
	# Straight up from the fork: the wrong way (w1); up-right: across (s3).
	w.step(DT, Vector2.UP, false)
	check_eq(w.focus_id, w.STONE_PREFIX + "w1", "straight up is the wrong way")
	w.step(DT, Vector2(1, -0.5).normalized(), false)
	check_eq(w.focus_id, w.STONE_PREFIX + "s3", "up and right is the way across")


func test_wrong_way_finds_catmint_once() -> void:
	var w = _world()
	_at_south_bank(w)
	for id in ["s1", "s2", "fork", "w1", "w2"]:
		_hop_to(w, id)
	var ev := _hop_to(w, "gravel_bar")
	var found := ev.filter(func(e): return e["type"] == "found")
	check_eq(found.size(), 1, "landing on the gravel bar finds something")
	if not found.is_empty():
		check_eq(found[0]["item"], "catmint", "catmint")
	check(w.stones.found.get("catmint", false), "it's marked found")
	_hop_to(w, "w2")
	ev = _hop_to(w, "gravel_bar")
	check(not ev.any(func(e): return e["type"] == "found"), "only the first time")
	for id in ["w2", "w1", "fork", "s3", "s4", "s5", "north_bank"]:
		_hop_to(w, id)
	check_eq(w.stones.perch, "", "and back to the fork and across")


func test_stones_core() -> void:
	var s = Stones.new([
		{"id": "a", "pos": [0, 0], "bank": true},
		{"id": "b", "pos": [30, 0]},
		{"id": "c", "pos": [0, 30]},
		{"id": "far", "pos": [200, 0]},
	], {"reach": 40, "board_px": 10, "cone_deg": 50})
	check(s.target(Vector2(30, 30), Vector2.RIGHT).is_empty(), "not by a bank stone: nothing")
	check_eq(s.target(Vector2(2, 0), Vector2.RIGHT).get("id", ""), "b", "aim right: b")
	check_eq(s.target(Vector2(2, 0), Vector2.DOWN).get("id", ""), "c", "aim down: c")
	check(s.target(Vector2(2, 0), Vector2.LEFT).is_empty(), "aim left: nothing in reach")
	check(s.target(Vector2(2, 0), Vector2.ZERO).is_empty(), "no aim: nothing")
	check_eq(s.land("b"), "", "landing on b finds nothing")
	check_eq(s.perch, "b", "she stands on b")
	check_eq(s.target(Vector2(30, 0), Vector2.LEFT).get("id", ""), "a", "from b, back to the bank")
	s.land("a")
	check_eq(s.perch, "", "a bank stone: walking again")
