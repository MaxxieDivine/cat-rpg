extends RefCounted
## The tribe's meal after the rogue meeting (the rogue raid, Part A): cats
## walk to the fresh-catch pile a group at a time (data/story.json
## raid.meal.groups), each takes one prey, eats it beside the pile for
## eat_s and walks home (its own behaviour again). Plain data, no Nodes;
## game.gd steps one in camp and tells the Story autoload who has eaten,
## so a camp reload carries on where it was. preload(), no class_name.
##
## The pile never drops below `reserve` while Fern hasn't eaten (prey kept
## for her); the meeting already stocked it for every eater plus that.
##
## Events from step(): {"type": "npc_ate", "id", "prey"} (took one),
## {"type": "meal_done"} (once, every group fed).

## Groups of npc ids, in turn.
var groups: Array = []
var reserve := 2
var eat_s := 3.0
var speed := 40.0
## Where each cat of a group stands to eat, beside the pile (x offsets).
var side_px: Array = [-20, 22]
## Cats that have eaten already (they're home).
var done: Array[String] = []
## Whether Fern has eaten (the reserve is hers until then).
var fern_ate := false
var _group := -1
## id -> {"phase": "walk" / "eat" / "home", "t": seconds left eating}
var _cats: Dictionary = {}
var _finished := false


func _init(cfg: Dictionary = {}, already: Array = []) -> void:
	groups = cfg.get("groups", [])
	reserve = int(cfg.get("reserve", 2))
	eat_s = float(cfg.get("eat_s", 3.0))
	speed = float(cfg.get("speed", 40.0))
	side_px = cfg.get("side_px", side_px)
	for id in already:
		done.append(str(id))


## Every cat in the groups (in order).
func eaters() -> Array[String]:
	var out: Array[String] = []
	for g in groups:
		for id in g:
			out.append(str(id))
	return out


func is_done() -> bool:
	return _finished


## Advances the meal in `world` (a World with a pile).
func step(world, dt: float) -> Array[Dictionary]:
	var ev: Array[Dictionary] = []
	if _finished or world.pile.is_empty():
		return ev
	if _cats.is_empty() or _group_finished():
		if not _start_next(world):
			_finished = true
			ev.append({"type": "meal_done"})
			return ev
	for id: String in _cats:
		var c: Dictionary = _cats[id]
		var npc: Dictionary = world.npc_by_id(id)
		if npc.is_empty():
			c["phase"] = "home"
			continue
		match c["phase"]:
			"walk":
				if str(npc.get("mode", "")) == "wait":
					c["phase"] = "eat"
					c["t"] = eat_s
					npc["facing"] = 1 if world.pile["pos"].x >= npc["pos"].x else -1
					var keep := 0 if fern_ate else reserve
					if int(world.pile["prey"]) > keep:
						world.pile["prey"] = int(world.pile["prey"]) - 1
					done.append(id)
					ev.append({"type": "npc_ate", "id": id, "prey": world.pile["prey"]})
			"eat":
				c["t"] = float(c["t"]) - dt
				if c["t"] <= 0.0:
					c["phase"] = "home"
					world.send_home(id)
	return ev


func _group_finished() -> bool:
	for id: String in _cats:
		if _cats[id]["phase"] != "home":
			return false
	return true


## Sends the next group with someone still hungry to the pile.
func _start_next(world) -> bool:
	while true:
		_group += 1
		_cats.clear()
		if _group >= groups.size():
			return false
		var i := 0
		for id in groups[_group]:
			var sid := str(id)
			if done.has(sid) or world.npc_by_id(sid).is_empty():
				continue
			var dx := float(side_px[i % side_px.size()])
			var at: Vector2 = world.pile["pos"] + Vector2(dx, 3.0 * float(i / side_px.size()))
			world.send_npc(sid, at, false, speed)
			_cats[sid] = {"phase": "walk", "t": 0.0}
			i += 1
		if not _cats.is_empty():
			return true
	return false
