extends RefCounted
## Driving the rogues out of camp (the rogue raid, Part C): a courage meter
## per rogue, the mouse alert meter in reverse. Plain data, no Nodes; the
## Story core owns one (`drive`), so courage and who has gone survive an
## area reload and the save hook. Every number is in data/story.json
## raid.courage (the Story autoload exports the rates for the Inspector).
## preload(), no class_name.
##
## step(world, dt, helpers, last_may_go):
##   - each tribe cat in `helpers` walks up to the nearest rogue still at
##     work and stops stand_px away (re-aimed every retarget_s; no fighting);
##   - a rogue's courage falls per second by per_cat * n ^ crowd, n = helpers
##     within near_px (more cats, faster);
##   - `last` (Slate) holds at last_floor while another rogue is in camp or
##     `last_may_go` is false (the whole tribe isn't up yet): he goes last;
##   - at 0 a "bolt" event: game.gd sends him out through the entrance.
## hiss(world, id): Fern hisses at a rogue in range: courage - hiss_drop,
##   then hiss_cooldown seconds before the next one counts.

var near_px := 48.0
var per_cat := 0.012
var crowd := 1.2
var hiss_drop := 0.28
var hiss_cooldown := 1.2
var stand_px := 24.0
var chase_speed := 60.0
var retarget_s := 0.8
var run_speed := 120.0
var last := "slate"
var last_floor := 0.25

## The rogues (npc ids) this drive is about.
var rogues: Array[String] = []
## id -> 0..1
var courage: Dictionary = {}
## Rogues driven out (in order).
var gone: Array[String] = []
## Seconds until Fern's next hiss counts.
var hiss_wait := 0.0
var _retarget := 0.0


func _init(cfg: Dictionary = {}, ids: Array = []) -> void:
	configure(cfg)
	reset(ids)


func configure(cfg: Dictionary) -> void:
	near_px = float(cfg.get("near_px", near_px))
	per_cat = float(cfg.get("per_cat", per_cat))
	crowd = float(cfg.get("crowd", crowd))
	hiss_drop = float(cfg.get("hiss_drop", hiss_drop))
	hiss_cooldown = float(cfg.get("hiss_cooldown", hiss_cooldown))
	stand_px = float(cfg.get("stand_px", stand_px))
	chase_speed = float(cfg.get("chase_speed", chase_speed))
	retarget_s = float(cfg.get("retarget_s", retarget_s))
	run_speed = float(cfg.get("run_speed", run_speed))
	last = str(cfg.get("last", last))
	last_floor = float(cfg.get("last_floor", last_floor))


func reset(ids: Array = []) -> void:
	rogues.clear()
	courage.clear()
	gone.clear()
	for id in ids:
		rogues.append(str(id))
		courage[str(id)] = 1.0
	hiss_wait = 0.0
	_retarget = 0.0


func courage_of(id: String) -> float:
	return float(courage.get(id, 0.0))


## Rogues still in camp and not on their way out.
func at_work(world) -> Array[String]:
	var out: Array[String] = []
	for id in rogues:
		if gone.has(id) or courage_of(id) <= 0.0:
			continue
		var npc: Dictionary = world.npc_by_id(id)
		if npc.is_empty() or world.is_leaving(id):
			continue
		out.append(id)
	return out


## How many of `helpers` (npc ids in `world`) stand within near_px of `at`.
func helpers_near(world, at: Vector2, helpers: Array) -> int:
	var n := 0
	for h in helpers:
		var npc: Dictionary = world.npc_by_id(str(h))
		if not npc.is_empty() and (npc["pos"] as Vector2).distance_to(at) <= near_px:
			n += 1
	return n


func step(world, dt: float, helpers: Array, last_may_go: bool) -> Array[Dictionary]:
	var ev: Array[Dictionary] = []
	hiss_wait = maxf(0.0, hiss_wait - dt)
	var working := at_work(world)
	if working.is_empty():
		return ev
	_retarget -= dt
	if _retarget <= 0.0:
		_retarget = retarget_s
		_aim(world, helpers, working)
	for id in working:
		var npc: Dictionary = world.npc_by_id(id)
		var n := helpers_near(world, npc["pos"], helpers)
		if n > 0:
			courage[id] = courage_of(id) - per_cat * pow(float(n), crowd) * dt
		_hold_last(id, working, last_may_go)
		if courage_of(id) <= 0.0:
			courage[id] = 0.0
			ev.append({"type": "bolt", "id": id, "last": id == last})
	return ev


## Fern hisses at rogue `id`. Events: {"type": "hiss", "id", "courage"}
## (and a "bolt" if that broke him), or [] while cooling down.
func hiss(world, id: String, last_may_go: bool) -> Array[Dictionary]:
	var ev: Array[Dictionary] = []
	if hiss_wait > 0.0 or not at_work(world).has(id):
		return ev
	hiss_wait = hiss_cooldown
	courage[id] = courage_of(id) - hiss_drop
	_hold_last(id, at_work(world), last_may_go)
	ev.append({"type": "hiss", "id": id, "courage": courage_of(id)})
	if courage_of(id) <= 0.0:
		courage[id] = 0.0
		ev.append({"type": "bolt", "id": id, "last": id == last})
	return ev


## The rogue has left the camp.
func driven_out(id: String) -> void:
	if not gone.has(id):
		gone.append(id)
	courage[id] = 0.0


func all_gone() -> bool:
	for id in rogues:
		if not gone.has(id):
			return false
	return not rogues.is_empty()


func _hold_last(id: String, working: Array, last_may_go: bool) -> void:
	if id != last:
		return
	var others := working.filter(func(o): return o != id).size() > 0
	if others or not last_may_go:
		courage[id] = maxf(courage_of(id), last_floor)


## Each helper walks up to the nearest rogue at work, spread out round it.
func _aim(world, helpers: Array, working: Array[String]) -> void:
	var count := {}
	for h in helpers:
		var npc: Dictionary = world.npc_by_id(str(h))
		if npc.is_empty():
			continue
		var best := ""
		var best_d := INF
		for id in working:
			var d: float = (npc["pos"] as Vector2).distance_to(world.npc_by_id(id)["pos"])
			if d < best_d:
				best = id
				best_d = d
		if best == "":
			continue
		var i := int(count.get(best, 0))
		count[best] = i + 1
		var rp: Vector2 = world.npc_by_id(best)["pos"]
		var side := 1.0 if (npc["pos"] as Vector2).x >= rp.x else -1.0
		if i >= 2:
			side = -side  # the third and fourth come from the other side
		var dy: float = [0.0, -10.0, 0.0, -10.0, 10.0][i % 5]
		var to := (rp + Vector2(side * stand_px, dy)).round()
		to.x = clampf(to.x, world.bounds.position.x + 8.0, world.bounds.end.x - 8.0)
		to.y = clampf(to.y, world.bounds.position.y + 8.0, world.bounds.end.y - 8.0)
		if (npc["pos"] as Vector2).distance_to(to) > 3.0:
			world.send_npc(str(h), to, false, chase_speed)


func save_data() -> Dictionary:
	return {"courage": courage.duplicate(), "gone": gone.duplicate()}


func load_save_data(d: Dictionary) -> void:
	var c: Dictionary = d.get("courage", {})
	for id in rogues:
		if c.has(id):
			courage[id] = clampf(float(c[id]), 0.0, 1.0)
	gone.clear()
	for id in d.get("gone", []):
		if rogues.has(str(id)):
			gone.append(str(id))
