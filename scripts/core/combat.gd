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
##
## Part D, the special gauge and the player's specials. One gauge for the
## whole team (`gauge`, 0..`segments`; data "gauge"): every point of swipe
## damage a cat lands fills its `gauge_per_damage` of a segment (Fern the
## most, Wick a little), and it creeps up by `per_second` while there's a
## foe to fight. special(1 / 2) casts the player's `special_1` / `special_2`
## for `special_cost` segments: Raking claws ("rake") or Pounce ("pounce",
## a leap at the foe she hit last, else the closest; it cuts a wind-up
## short). Without a full segment nothing is spent: {"type":
## "special_denied", "id", "special", "why": "gauge"}. Pressed mid-swipe or
## mid-hop it waits `buffer_s`. The cut-in hook: data "cutin_s" > 0 freezes
## the whole fight that long before the special starts (0 = off).
## More events: {"type": "special", "id", "special"} (cast, gauge spent),
## {"type": "cutin", "id", "special", "s"}, {"type": "land", "id", "pos"}
## (a pounce lands), {"type": "segment", "n"} (the gauge filled another
## segment); a special's "hit" carries "special": its id.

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
## Part D: the team's special gauge, in segments (0..`segments`).
var gauge := 0.0
var segments := 2
## The cut-in: seconds the fight stays frozen, and the special waiting for
## it ({"slot", "which"}).
var freeze_t := 0.0
var _queued: Dictionary = {}
## A special pressed while busy: its slot (0 = none) and seconds left.
var _special_slot := 0
var _special_t := 0.0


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
	segments = maxi(1, int(gauge_data().get("segments", 2)))
	gauge = _gauge_start()


func gauge_data() -> Dictionary:
	return data.get("gauge", {})


func _gauge_start() -> float:
	return clampf(float(gauge_data().get("start", 0.0)), 0.0, float(segments))


## Whole segments ready to spend.
func gauge_segments() -> int:
	return floori(gauge + 0.0001)


## Seconds the fight freezes for a special's cut-in (0 = off).
func cutin_s() -> float:
	return maxf(0.0, float(data.get("cutin_s", 0.0)))


func is_frozen() -> bool:
	return freeze_t > 0.0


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
	gauge = _gauge_start()
	freeze_t = 0.0
	_queued.clear()
	_special_slot = 0
	_special_t = 0.0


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
	if p == null or is_over() or is_frozen() or not p.dodge(dir):
		return false
	_pending.append({"type": "dodge", "id": p.id})
	return true


## Casts the player's special in `slot` (1 or 2) for `special_cost`
## segments of the gauge. Without them nothing is spent and a
## "special_denied" event says why; while she's busy (mid-swipe, mid-hop,
## hit) it waits `buffer_s`. True if it was cast (or its cut-in began).
func special(slot: int) -> bool:
	var p = player()
	if p == null or is_over() or is_frozen() or p.is_out():
		return false
	var which: String = p.special_for(slot)
	if which == "":
		return false
	if not can_afford(p):
		_pending.append({"type": "special_denied", "id": p.id, "special": which, "why": "gauge"})
		return false
	if not p.can_special():
		_special_slot = slot
		_special_t = p.fstat("buffer_s")
		return false
	_special_slot = 0
	gauge -= float(p.stat("special_cost"))
	_pending.append({"type": "special", "id": p.id, "special": which})
	if cutin_s() > 0.0:
		freeze_t = cutin_s()
		_queued = {"slot": slot, "which": which}
		_pending.append({"type": "cutin", "id": p.id, "special": which, "s": freeze_t})
		return true
	_begin_special(p, which)
	return true


## The gauge holds `special_cost` whole segments for `f`.
func can_afford(f) -> bool:
	return gauge + 0.0001 >= float(f.stat("special_cost"))


func _begin_special(f, which: String) -> void:
	var at := Vector2.INF
	if which == "pounce":
		var t = pounce_target(f)
		if t != null:
			at = t.pos
	f.start_special(which, at, bounds, solids)


## Who a pounce leaps at: the foe she hit last if still in the fight, else
## the closest fighter of the other team (the dummy too), or null.
func pounce_target(f):
	var last = fighter(f.last_hit) if f.last_hit != "" else null
	if last != null and _targetable(f, last):
		return last
	var best = null
	var best_d := INF
	for o in fighters():
		if not _targetable(f, o):
			continue
		var d: float = f.pos.distance_squared_to(o.pos)
		if d < best_d:
			best_d = d
			best = o
	return best


func _targetable(f, o) -> bool:
	return o != f and is_enabled(o.id) and o.team != f.team and not o.is_out()


## Fills the gauge by `amount` segments (capped), with a "segment" event
## for each whole segment it reaches.
func fill_gauge(amount: float, events: Array[Dictionary]) -> void:
	if amount <= 0.0:
		return
	var before := gauge_segments()
	gauge = minf(float(segments), gauge + amount)
	for n in range(before + 1, gauge_segments() + 1):
		events.append({"type": "segment", "n": n})



## One frame: `move` is the player's stick (length <= 1).
func step(dt: float, move: Vector2) -> Array[Dictionary]:
	dt = clampf(dt, 0.0, MAX_DT)
	var events: Array[Dictionary] = _pending.duplicate()
	_pending.clear()
	if is_frozen():
		# The cut-in: nothing moves until it's over, then the special starts.
		freeze_t -= dt
		if freeze_t <= 0.0:
			freeze_t = 0.0
			var p0 = player()
			if p0 != null and not _queued.is_empty():
				_begin_special(p0, str(_queued["which"]))
			_queued.clear()
		return events
	if is_over():
		move = Vector2.ZERO
	_step_special_buffer(dt, events)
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
	_resolve_specials(all, events)
	if not is_over() and _has_foe():
		fill_gauge(float(gauge_data().get("per_second", 0.0)) * dt, events)
	_check_end(events)
	return events


## A special pressed while she was busy goes off once she's free (or is
## dropped after `buffer_s`).
func _step_special_buffer(dt: float, events: Array[Dictionary]) -> void:
	if _special_slot == 0:
		return
	_special_t -= dt
	var p = player()
	if _special_t <= 0.0 or p == null or is_over() or p.is_out():
		_special_slot = 0
		return
	if p.can_special():
		var slot := _special_slot
		_special_slot = 0
		special(slot)
		events.append_array(_pending)
		_pending.clear()


## Someone on the other side from the player is still in the fight.
func _has_foe() -> bool:
	var p = player()
	if p == null:
		return false
	return fighters().any(func(f) -> bool: return f.team != p.team and not f.is_out())


## The specials' hits: each of the rake's strikes as it comes due, and the
## pounce's landing (Part D).
func _resolve_specials(all: Array, events: Array[Dictionary]) -> void:
	for a in all:
		if a.state == "rake" and a.special == "rake":
			var due: int = a.rake_due()
			while a.special_n < due and a.state == "rake":
				a.special_n += 1
				_special_hit(a, all, a.fstat("rake_radius"), int(a.stat("rake_damage")), a.fstat("rake_knock_px"), false, events)
		elif a.state == "land" and a.special == "pounce" and a.special_n == 0:
			a.special_n = 1
			_special_hit(a, all, a.fstat("pounce_radius"), int(a.stat("pounce_damage")), a.fstat("pounce_knock_px"), true, events)


## One hit of a special on every fighter of the other team in its circle.
## Specials fill no gauge; `interrupts` cuts a wind-up short.
func _special_hit(a, all: Array, radius: float, damage: int, knock: float, interrupts: bool, events: Array[Dictionary]) -> void:
	var c: Vector2 = a.special_center()
	for t in all:
		if t == a or t.team == a.team or t.is_out():
			continue
		if not circle_hits_rect(c, radius, t.hurtbox()):
			continue
		var before: int = t.health
		var dir: Vector2 = t.pos - a.pos
		if dir.length() < 0.01:
			dir = a.aim
		var was_windup: bool = t.state == "windup"
		if not t.take_hit(damage, dir, a.id, knock, true):
			continue
		a.last_hit = t.id
		events.append({"type": "hit", "by": a.id, "id": t.id, "damage": damage,
			"full": true, "pos": t.pos, "reset": t.health > before, "special": a.special})
		if interrupts and was_windup and t.interrupt():
			events.append({"type": "interrupt", "by": a.id, "id": t.id})
		_after_hit(t, events)


## A hit that put its target down or to flight says so.
func _after_hit(t, events: Array[Dictionary]) -> void:
	if t.is_down():
		events.append({"type": "down", "id": t.id})
	elif t.state == "flee":
		_start_flee(t)
		events.append({"type": "flee", "id": t.id})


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
			# Part D: the team's swipes fill the special gauge.
			var p = player()
			if p != null and a.team == p.team:
				fill_gauge(float(dmg) * a.fstat("gauge_per_damage"), events)
			events.append({"type": "hit", "by": a.id, "id": t.id, "damage": dmg,
				"full": a.swing_meter >= 1.0, "pos": t.pos,
				"reset": t.health > before})
			# Part C: an ally's lucky hit cuts a wind-up short (rolled only
			# for swipes that can, so other fights keep their dice).
			var chance: float = a.fstat("interrupt_chance")
			if t.state == "windup" and chance > 0.0 and rng.randf() < chance and t.interrupt():
				events.append({"type": "interrupt", "by": a.id, "id": t.id})
			_after_hit(t, events)


static func circle_hits_rect(c: Vector2, r: float, rect: Rect2) -> bool:
	var nearest := Vector2(clampf(c.x, rect.position.x, rect.end.x), clampf(c.y, rect.position.y, rect.end.y))
	return nearest.distance_squared_to(c) <= r * r


## Moves `f` by `delta`, axis by axis in short steps, stopping at the
## arena's edge, solids and other fighters' feet (a dodge or a pounce
## passes over them).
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
	if not f.airborne():
		var here := feet_rect(f.pos, fp)
		for o in all:
			if o == f or o.is_out() or o.airborne():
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
