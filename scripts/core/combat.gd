extends RefCounted
## The combat sandbox's fight (Combat sandbox milestone, Part A): the
## fighters (scripts/core/fighter.gd) in an arena (the bounds and solids of
## a World built from data/combat_arena.json). Plain data, no Nodes, so it
## runs headless. The view sends orders (move, swipe, dodge), step() moves
## everyone, resolves hits and returns events; the view only shows them.
## preload(), no class_name.
##
## data/combat.json: "defaults" (every fighter's numbers), "kinds" (what
## each kind changes: fern, wick, fox, dummy), "fighters" (the roster: id,
## kind, team, control, pos, facing, enabled). A fighter that isn't enabled
## isn't in the fight; set_enabled() switches one on / off and resets.
##
## AI fighters (control "ai") are moved by scripts/core/fighter_ai.gd (Part
## B: the fox; Part C: Wick, the player's ally), with the fight's seeded
## RNG (data "seed"; reset() reseeds it, so every fight from a reset plays
## out the same for the same inputs).
##
## The fight ends (Part B) when the player is down ("lose": she backs off a
## few steps away from the foes) or every AI foe has fled ("win": at its
## `flee_below` it runs off the arena's edge, through the bushes, and is
## `gone` once `FLED_PX` past it). An ally going down doesn't end it: he
## sits out at the arena's edge (Part C). After the end the player takes no
## more orders; `outcome` says how it went until reset().
##
## Events: {"type": "swipe", "id", "full"} (a swipe's active frames start),
## {"type": "hit", "by", "id", "damage", "full", "pos", "reset"} (reset: the
## dummy went back to full), {"type": "dodge", "id"}, {"type": "down", "id"},
## {"type": "flee", "id"} (starts running), {"type": "fled", "id"} (off the
## arena), {"type": "end", "outcome": "win" / "lose"}, {"type": "interrupt",
## "by", "id"} (Part C: an ally's hit cut the target's wind-up short).

const Fighter := preload("res://scripts/core/fighter.gd")
const FighterAI := preload("res://scripts/core/fighter_ai.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const PATH := "res://data/combat.json"
## Longest move in one go (world px): nothing tunnels through a thin solid.
const MAX_STEP_PX := 2.0
const MAX_DT := 0.1
## A fleeing fighter this far past the arena's bounds is gone (world px).
const FLED_PX := 40.0

var data: Dictionary = {}
## Every fighter in the roster (enabled or not), in roster order.
var roster: Array = []
## id -> enabled.
var enabled: Dictionary = {}
var bounds := Rect2(0, 0, 400, 240)
var solids: Array[Rect2] = []
## Events from orders given between steps (a dodge).
var _pending: Array[Dictionary] = []
## The AI's dice (seeded from data "seed"; reset() starts it over).
var rng := RandomNumberGenerator.new()
## "" while fighting, then "win" or "lose" (until reset()).
var outcome := ""


func _init(combat_data: Dictionary = {}, arena = null) -> void:
	data = combat_data if not combat_data.is_empty() else JsonData.load_dict(PATH)
	if arena != null:
		bounds = arena.bounds
		solids = arena.solids.duplicate()
	var defaults: Dictionary = data.get("defaults", {})
	var kinds: Dictionary = data.get("kinds", {})
	for spec: Dictionary in data.get("fighters", []):
		var k := str(spec.get("kind", spec.get("id", "")))
		var st := defaults.duplicate(true)
		st.merge(kinds.get(k, {}), true)
		var f = Fighter.new(spec, st)
		roster.append(f)
		enabled[f.id] = bool(spec.get("enabled", true))
	rng.seed = int(data.get("seed", 1))


## The fighters in the fight now.
func fighters() -> Array:
	return roster.filter(func(f) -> bool: return enabled.get(f.id, false))


func fighter(id: String):
	for f in roster:
		if f.id == id:
			return f
	return null


## The fighter the player moves (Fern), or null.
func player():
	for f in fighters():
		if f.control == "player":
			return f
	return null


func is_enabled(id: String) -> bool:
	return enabled.get(id, false)


## Switches a fighter in or out; the fight resets.
func set_enabled(id: String, on: bool) -> void:
	if fighter(id) == null:
		return
	enabled[id] = on
	reset()


## Everyone back to full health at their start.
func reset() -> void:
	for f in roster:
		f.reset()
	rng.seed = int(data.get("seed", 1))
	outcome = ""
	_pending.clear()


func is_over() -> bool:
	return outcome != ""


## The AI fighters on the other side from the player (the fox).
func foes() -> Array:
	var p = player()
	return fighters().filter(func(f) -> bool: return f.control == "ai" and (p == null or f.team != p.team))


## Orders for the player's fighter.
func swipe() -> bool:
	var p = player()
	return p != null and not is_over() and p.swipe()


func dodge(dir: Vector2) -> bool:
	var p = player()
	if p == null or is_over() or not p.dodge(dir):
		return false
	_pending.append({"type": "dodge", "id": p.id})
	return true



## One frame: `move` is the player's stick (length <= 1).
func step(dt: float, move: Vector2) -> Array[Dictionary]:
	dt = clampf(dt, 0.0, MAX_DT)
	var events: Array[Dictionary] = _pending.duplicate()
	_pending.clear()
	if is_over():
		move = Vector2.ZERO
	var all := fighters().filter(func(f) -> bool: return not f.gone)
	for f in all:
		var was_down: bool = f.is_down()
		var was_fleeing: bool = f.state == "flee"
		var m := move if f.control == "player" else Vector2.ZERO
		if f.control == "ai":
			m = FighterAI.think(f, self, dt, rng)
		var v: Vector2 = f.step(dt, m, events)
		if f.control == "ai":
			FighterAI.after_step(f, self)
		if f.state == "flee":
			_flee_move(f, v * dt, events)
		else:
			_move(f, v * dt, all)
		if f.is_down() and not was_down:
			events.append({"type": "down", "id": f.id})
		if f.state == "flee" and not was_fleeing:
			_start_flee(f)
			events.append({"type": "flee", "id": f.id})
	_resolve_hits(all, events)
	_check_end(events)
	return events


## A fleeing fighter heads for the nearest edge of the arena, away from
## whoever hit it if that edge is a tie.
func _start_flee(f) -> void:
	var to_edge := {
		Vector2.LEFT: f.pos.x - bounds.position.x,
		Vector2.RIGHT: bounds.end.x - f.pos.x,
		Vector2.UP: f.pos.y - bounds.position.y,
		Vector2.DOWN: bounds.end.y - f.pos.y,
	}
	var best := Vector2.ZERO
	var best_score := INF
	for d: Vector2 in to_edge:
		# Never back through the one that hit it.
		var score: float = to_edge[d] - d.dot(f.retreat_dir) * 40.0
		if score < best_score:
			best_score = score
			best = d
	f.retreat_dir = best


## Fleeing ignores the edges and the bushes; off the arena it is gone.
func _flee_move(f, delta: Vector2, events: Array[Dictionary]) -> void:
	f.pos += delta
	if not bounds.grow(FLED_PX).has_point(f.pos) and not f.gone:
		f.gone = true
		events.append({"type": "fled", "id": f.id})


## Lose: the player is down (she backs off). Win: every AI foe has fled.
func _check_end(events: Array[Dictionary]) -> void:
	if is_over():
		return
	var p = player()
	if p != null and p.is_down():
		outcome = "lose"
		var away := Vector2.ZERO
		for f in foes():
			if not f.gone:
				away += (p.pos - f.pos).normalized()
		p.retreat_dir = away.normalized() if away.length() > 0.01 else Vector2(-p.facing, 0)
		events.append({"type": "end", "outcome": outcome})
		return
	var fs := foes()
	if not fs.is_empty() and fs.all(func(f) -> bool: return f.state == "flee" or f.gone or f.is_down()):
		outcome = "win"
		events.append({"type": "end", "outcome": outcome})


## Swipes in their active frames hit every fighter of the other team whose
## hurtbox they touch, once per swipe.
func _resolve_hits(all: Array, events: Array[Dictionary]) -> void:
	for a in all:
		if a.state != "active":
			continue
		var c: Vector2 = a.hit_center()
		var r: float = a.fstat("swipe_radius")
		for t in all:
			if t == a or t.team == a.team or a.hit_ids.has(t.id) or t.is_out():
				continue
			if not circle_hits_rect(c, r, t.hurtbox()):
				continue
			a.hit_ids.append(t.id)
			var before: int = t.health
			var dmg: int = a.swipe_damage()
			var dir: Vector2 = t.pos - a.pos
			if dir.length() < 0.01:
				dir = a.aim
			if not t.take_hit(dmg, dir, a.id):
				continue
			a.last_hit = t.id
			events.append({"type": "hit", "by": a.id, "id": t.id, "damage": dmg,
				"full": a.swing_meter >= 1.0, "pos": t.pos,
				"reset": t.health > before})
			# Part C: an ally's lucky hit cuts a wind-up short (rolled only
			# for swipes that can, so other fights keep their dice).
			var chance: float = a.fstat("interrupt_chance")
			if t.state == "windup" and chance > 0.0 and rng.randf() < chance and t.interrupt():
				events.append({"type": "interrupt", "by": a.id, "id": t.id})
			if t.is_down():
				events.append({"type": "down", "id": t.id})
			elif t.state == "flee":
				_start_flee(t)
				events.append({"type": "flee", "id": t.id})


static func circle_hits_rect(c: Vector2, r: float, rect: Rect2) -> bool:
	var nearest := Vector2(clampf(c.x, rect.position.x, rect.end.x), clampf(c.y, rect.position.y, rect.end.y))
	return nearest.distance_squared_to(c) <= r * r


## Moves `f` by `delta`, axis by axis in short steps, stopping at the
## arena's edge, solids and other fighters' feet (a dodge hops past them).
func _move(f, delta: Vector2, all: Array) -> void:
	if delta == Vector2.ZERO:
		return
	var steps := maxi(1, ceili(delta.length() / MAX_STEP_PX))
	for i in steps:
		_axis(f, Vector2(delta.x / steps, 0.0), all)
		_axis(f, Vector2(0.0, delta.y / steps), all)


func _axis(f, d: Vector2, all: Array) -> void:
	if d == Vector2.ZERO:
		return
	var fp: Vector2 = f.footprint()
	var next: Vector2 = f.pos + d
	next.x = clampf(next.x, bounds.position.x + fp.x / 2.0, bounds.end.x - fp.x / 2.0)
	next.y = clampf(next.y, bounds.position.y + fp.y, bounds.end.y)
	var r := feet_rect(next, fp)
	for s in solids:
		if s.intersects(r):
			_stop(f, d)
			return
	if f.state != "dodge":
		var here := feet_rect(f.pos, fp)
		for o in all:
			if o == f or o.is_out() or o.state == "dodge":
				continue
			var orect := feet_rect(o.pos, o.footprint())
			# Already overlapping (a spawn, a dodge landing): let them part.
			if orect.intersects(r) and not orect.intersects(here):
				_stop(f, d)
				return
	f.pos = next


func _stop(f, d: Vector2) -> void:
	if d.x != 0.0:
		f.vel.x = 0.0
	else:
		f.vel.y = 0.0


static func feet_rect(feet: Vector2, fp: Vector2) -> Rect2:
	return Rect2(feet.x - fp.x / 2.0, feet.y - fp.y, fp.x, fp.y)
