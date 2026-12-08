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
## Events: {"type": "swipe", "id", "full"} (a swipe's active frames start),
## {"type": "hit", "by", "id", "damage", "full", "pos", "reset"} (reset: the
## dummy went back to full), {"type": "dodge", "id"}, {"type": "down", "id"}.

const Fighter := preload("res://scripts/core/fighter.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const PATH := "res://data/combat.json"
## Longest move in one go (world px): nothing tunnels through a thin solid.
const MAX_STEP_PX := 2.0
const MAX_DT := 0.1

var data: Dictionary = {}
## Every fighter in the roster (enabled or not), in roster order.
var roster: Array = []
## id -> enabled.
var enabled: Dictionary = {}
var bounds := Rect2(0, 0, 400, 240)
var solids: Array[Rect2] = []
## Events from orders given between steps (a dodge).
var _pending: Array[Dictionary] = []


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


## Orders for the player's fighter.
func swipe() -> bool:
	var p = player()
	return p != null and p.swipe()


func dodge(dir: Vector2) -> bool:
	var p = player()
	if p == null or not p.dodge(dir):
		return false
	_pending.append({"type": "dodge", "id": p.id})
	return true



## One frame: `move` is the player's stick (length <= 1).
func step(dt: float, move: Vector2) -> Array[Dictionary]:
	dt = clampf(dt, 0.0, MAX_DT)
	var events: Array[Dictionary] = _pending.duplicate()
	_pending.clear()
	var all := fighters()
	for f in all:
		var was_down: bool = f.is_down()
		var m := move if f.control == "player" else Vector2.ZERO
		var v: Vector2 = f.step(dt, m, events)
		_move(f, v * dt, all)
		if f.is_down() and not was_down:
			events.append({"type": "down", "id": f.id})
	_resolve_hits(all, events)
	return events


## Swipes in their active frames hit every fighter of the other team whose
## hurtbox they touch, once per swipe.
func _resolve_hits(all: Array, events: Array[Dictionary]) -> void:
	for a in all:
		if a.state != "active":
			continue
		var c: Vector2 = a.hit_center()
		var r: float = a.fstat("swipe_radius")
		for t in all:
			if t == a or t.team == a.team or a.hit_ids.has(t.id) or t.is_down():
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
			events.append({"type": "hit", "by": a.id, "id": t.id, "damage": dmg,
				"full": a.swing_meter >= 1.0, "pos": t.pos,
				"reset": t.health > before})
			if t.is_down():
				events.append({"type": "down", "id": t.id})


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
			if o == f or o.is_down() or o.state == "dodge":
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
