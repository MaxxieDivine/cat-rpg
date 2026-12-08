extends "res://tests/test_base.gd"
## The combat sandbox's core (Part A): scripts/core/combat.gd and fighter.gd,
## headless. Numbers come from data/combat.json. Part A's tests fight the
## dummy (the fox out); the fox's AI (Part B) is tests/test_fox.gd.

const Combat := preload("res://scripts/core/combat.gd")
const Fighter := preload("res://scripts/core/fighter.gd")
const World := preload("res://scripts/core/world.gd")
const JsonData := preload("res://scripts/core/json_data.gd")

const DT := 1.0 / 60.0


func _arena():
	return World.new(JsonData.load_dict("res://data/combat_arena.json"), JsonData.load_dict("res://data/tuning.json"))


## Part A's setup: Fern and the dummy, the fox out (it fights back now).
func _combat():
	var c = Combat.new({}, _arena())
	c.enabled["dummy"] = true
	c.enabled["fox"] = false
	c.enabled["wick"] = false
	c.reset()
	return c


func _run(c, seconds: float, move: Vector2 = Vector2.ZERO) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for i in ceili(seconds / DT):
		all.append_array(c.step(DT, move))
	return all


func _hits(events: Array[Dictionary]) -> Array[Dictionary]:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == "hit")


## Fern right next to the dummy, facing it.
func _face_dummy(c) -> void:
	var fern = c.player()
	var dummy = c.fighter("dummy")
	fern.pos = dummy.pos - Vector2(16, 0)
	fern.aim = Vector2.RIGHT
	fern.facing = 1


func test_roster_and_switching_fighters() -> void:
	var c = Combat.new({}, _arena())
	var data := JsonData.load_dict(Combat.PATH)
	check_eq(c.roster.size(), data["fighters"].size(), "every roster entry is a fighter")
	for spec: Dictionary in data["fighters"]:
		check_eq(c.is_enabled(spec["id"]), bool(spec.get("enabled", true)), "%s starts as the data says" % spec["id"])
	check_eq(c.player().id, "fern", "Fern is the player's fighter")
	c.set_enabled("dummy", true)
	check(c.fighters().any(func(f) -> bool: return f.id == "dummy"), "the dummy is in")
	c.set_enabled("dummy", false)
	check(not c.is_enabled("dummy"), "switched out")
	check(c.fighters().all(func(f) -> bool: return f.id != "dummy"), "out of the fight")
	c.set_enabled("fox", true)
	c.set_enabled("wick", true)
	check_eq(c.fighters().size(), 3, "Fern, Wick and the fox")
	c.set_enabled("dummy", false)
	c.set_enabled("wick", false)
	c.set_enabled("fox", false)
	check_eq(c.fighters().size(), 1, "Fern alone")
	_run(c, 0.5, Vector2.RIGHT)
	check(c.player().pos.x > c.player().home.x, "Fern alone still moves")


func test_kinds_change_the_numbers() -> void:
	var c = _combat()
	var data := JsonData.load_dict(Combat.PATH)
	var wick = c.fighter("wick")
	check_eq(int(wick.stat("swipe_damage")), int(data["kinds"]["wick"]["swipe_damage"]), "Wick's weak swipe")
	check_eq(wick.max_health(), int(data["kinds"]["wick"]["max_health"]), "Wick's health")
	check_eq(c.player().fstat("move_speed"), float(data["defaults"]["move_speed"]), "Fern uses the defaults")
	check(bool(c.fighter("dummy").stat("immortal")), "the dummy never dies")
	for k: String in Fighter.STATS:
		check(data["defaults"].has(k), "combat.json defaults list %s" % k)


func test_fern_moves_in_eight_directions_and_stops_at_the_edge() -> void:
	var c = _combat()
	c.set_enabled("dummy", false)
	var fern = c.player()
	var start: Vector2 = fern.pos
	_run(c, 0.5, Vector2(1, 1).normalized())
	check(fern.pos.x > start.x and fern.pos.y > start.y, "diagonal")
	check_near(fern.aim.angle(), PI / 4.0, 0.01, "aims down-right")
	_run(c, 0.4, Vector2(-0.2, -1.0))
	check_near(fern.aim.angle(), -PI / 2.0, 0.01, "nearly up snaps to up")
	check_eq(fern.facing, -1, "faces left (some left in the stick)")
	_run(c, 8.0, Vector2.LEFT)
	check(fern.pos.x >= c.bounds.position.x, "never leaves the arena")
	check(fern.pos.x < start.x - 60, "walked a long way left")
	# The edge props are solid.
	for s in c.solids:
		check(not s.intersects(Combat.feet_rect(fern.pos, fern.footprint())), "not inside a bush or rock")


func test_swipe_only_hurts_during_its_active_frames() -> void:
	var c = _combat()
	var fern = c.player()
	var dummy = c.fighter("dummy")
	_face_dummy(c)
	var hp: int = dummy.health
	check(c.swipe(), "swipe starts")
	check_eq(fern.state, "windup", "wind-up first")
	var ev := c.step(DT, Vector2.ZERO)
	check(_hits(ev).is_empty(), "no hit in the wind-up")
	check_eq(dummy.health, hp, "unhurt in the wind-up")
	var all := _run(c, fern.fstat("windup_s") + 0.02)
	check(all.any(func(e: Dictionary) -> bool: return e["type"] == "swipe"), "active frames start (swipe event)")
	var hits := _hits(all)
	check_eq(hits.size(), 1, "one hit per swipe")
	if not hits.is_empty():
		check_eq(hits[0]["damage"], int(fern.stat("swipe_damage")), "a full-meter swipe does full damage")
		check(hits[0]["full"], "marked full")
	check_eq(dummy.health, hp - int(fern.stat("swipe_damage")), "the dummy lost it")
	_run(c, fern.fstat("active_s") + 0.1)
	check_eq(dummy.health, hp - int(fern.stat("swipe_damage")), "still one hit")
	# Out of reach: a whiff.
	_run(c, 1.5)
	fern.pos = dummy.pos - Vector2(80, 0)
	hp = dummy.health
	c.swipe()
	check(_hits(_run(c, 0.5)).is_empty(), "too far: no hit")
	check_eq(dummy.health, hp, "unhurt")
	# The other way round: aimed away.
	_face_dummy(c)
	fern.aim = Vector2.LEFT
	c.swipe()
	check(_hits(_run(c, 0.5)).is_empty(), "aimed away: no hit")


func test_the_meter_makes_mashing_weak() -> void:
	var c = _combat()
	var fern = c.player()
	var dummy = c.fighter("dummy")
	_face_dummy(c)
	check(fern.meter_full(), "full at the start")
	c.swipe()
	check_eq(fern.meter, 0.0, "empty after a swipe")
	var first := _hits(_run(c, fern.fstat("windup_s") + fern.fstat("active_s") + fern.fstat("recover_s") + 0.02))
	check(fern.meter > 0.0 and not fern.meter_full(), "refilling (%s)" % fern.meter)
	# Right away again: weak.
	c.swipe()
	var second := _hits(_run(c, fern.fstat("windup_s") + fern.fstat("active_s") + 0.02))
	check(not first.is_empty() and not second.is_empty(), "both land")
	if not first.is_empty() and not second.is_empty():
		check(second[0]["damage"] < first[0]["damage"], "the early swipe does less (%s < %s)" % [second[0]["damage"], first[0]["damage"]])
		check(not second[0]["full"], "not full")
		check(second[0]["damage"] >= 1, "but something")
	check_near(fern.damage_scale(0.0), fern.fstat("weak_damage"), 0.001, "an empty meter does weak_damage")
	check_near(fern.damage_scale(1.0), 1.0, 0.001, "a full one all of it")
	# Waiting refills it.
	_run(c, fern.fstat("meter_refill_s") + 0.3)
	check(fern.meter_full(), "full again after meter_refill_s")
	# Mashing for 3 s does less than timing full swipes.
	c.reset()
	_face_dummy(c)
	var mashed := 0
	for i in 180:
		if i % 4 == 0:
			c.swipe()
		for h in _hits(c.step(DT, Vector2.ZERO)):
			mashed += int(h["damage"])
	c.reset()
	_face_dummy(c)
	var timed := 0
	for i in 180:
		if fern.meter_full():
			c.swipe()
		for h in _hits(c.step(DT, Vector2.ZERO)):
			timed += int(h["damage"])
	check(timed > mashed, "timing beats mashing (%d > %d)" % [timed, mashed])
	check(dummy.health > 0, "the dummy stands")


func test_hits_flash_knock_back_and_stun() -> void:
	var c = _combat()
	c.set_enabled("fox", true)
	c.set_enabled("dummy", false)
	var fern = c.player()
	var fox = c.fighter("fox")
	# Basics only: no brain, and stunned by hits (the real fox has neither).
	fox.stats["brain"] = ""
	fox.stats["hitstun_s"] = 0.22
	fern.pos = fox.pos - Vector2(20, 0)
	fern.aim = Vector2.RIGHT
	var x0: float = fox.pos.x
	c.swipe()
	var hits := _hits(_run(c, fern.fstat("windup_s") + 0.03))
	check_eq(hits.size(), 1, "hit the fox")
	check(fox.flash_t > 0.0, "it flashes")
	check_eq(fox.state, "hitstun", "it's stunned")
	check(fox.invulnerable(), "briefly invulnerable")
	_run(c, fox.fstat("knock_s") + 0.05)
	check(fox.pos.x > x0 + 1.0, "knocked back (%s -> %s)" % [x0, fox.pos.x])
	check(fox.pos.x < x0 + fox.fstat("knockback_px") + 1.0, "a little")
	_run(c, fox.fstat("hitstun_s") + fox.fstat("invuln_s"))
	check(fox.state != "hitstun", "the stun ends")
	check(not fox.invulnerable(), "and so does the invulnerability")


func test_nobody_is_hit_locked() -> void:
	var f = Fighter.new({"id": "t", "control": "ai"}, {})
	check(f.take_hit(5, Vector2.RIGHT, "x"), "first hit lands")
	check(not f.take_hit(5, Vector2.RIGHT, "x"), "second at once doesn't")
	check(f.fstat("invuln_s") >= f.fstat("hitstun_s"), "invulnerable at least as long as stunned")
	var events: Array[Dictionary] = []
	var t := 0.0
	while f.state == "hitstun" and t < 2.0:
		f.step(DT, Vector2.ZERO, events)
		t += DT
	check(t < 1.0, "the stun ends")


func test_dodge_hops_with_invulnerable_frames_then_cools_down() -> void:
	var c = _combat()
	c.set_enabled("dummy", false)
	var fern = c.player()
	var x0: float = fern.pos.x
	check(c.dodge(Vector2.RIGHT), "dodge")
	check_eq(fern.state, "dodge", "dodging")
	c.step(DT, Vector2.RIGHT)
	check(fern.invulnerable(), "invulnerable early in the hop")
	check(not fern.take_hit(10, Vector2.LEFT, "fox"), "a hit misses")
	check_eq(fern.health, fern.max_health(), "unhurt")
	check(fern.hop() > 0.0, "off the ground")
	_run(c, fern.fstat("dodge_s"))
	check_near(fern.pos.x - x0, fern.fstat("dodge_px"), 3.0, "hopped dodge_px")
	check(fern.state != "dodge", "landed")
	check(fern.dodge_cd > 0.0, "cooling down")
	check(not c.dodge(Vector2.RIGHT), "no dodge while cooling down")
	_run(c, fern.fstat("dodge_cooldown_s") + 0.05)
	check(c.dodge(Vector2.ZERO), "ready again")
	var aim: Vector2 = fern.aim
	var p: Vector2 = fern.pos
	_run(c, fern.fstat("dodge_s") + 0.02)
	check((fern.pos - p).dot(aim) < 0.0, "no direction: hops back")
	# After the iframes it can be hit (a late hit still lands).
	c.reset()
	c.dodge(Vector2.UP)
	_run(c, fern.fstat("iframes_to_s") + 0.02)
	check(fern.state == "dodge" or fern.fstat("iframes_to_s") >= fern.fstat("dodge_s"), "still mid-hop")
	check(not fern.invulnerable(), "past the iframes")


func test_dodge_cancels_a_swipes_recovery_and_inputs_buffer() -> void:
	var c = _combat()
	var fern = c.player()
	c.swipe()
	_run(c, fern.fstat("windup_s") + fern.fstat("active_s") + 0.02)
	check_eq(fern.state, "recover", "recovering")
	check(c.dodge(Vector2.DOWN), "dodge out of the recovery")
	c.reset()
	c.swipe()
	_run(c, fern.fstat("windup_s") + fern.fstat("active_s") + 0.02)
	check(not c.swipe(), "a second swipe in the recovery waits")
	check_eq(fern.buffered, "swipe", "buffered")
	_run(c, fern.fstat("recover_s") + 0.02)
	check(fern.is_swiping(), "and comes out right after (buffered)")
	# A press long before the end is dropped (buffer_s).
	c.reset()
	c.swipe()
	c.swipe()
	_run(c, fern.fstat("windup_s") + fern.fstat("active_s") + fern.fstat("recover_s") + 0.05)
	check(not fern.is_swiping(), "an early second press is forgotten")
	# A dodge pressed while cooling down isn't kept for later.
	c.reset()
	c.dodge(Vector2.RIGHT)
	_run(c, fern.fstat("dodge_s") + 0.02)
	c.dodge(Vector2.RIGHT)
	_run(c, fern.fstat("dodge_cooldown_s") + 0.1)
	check(fern.state != "dodge", "no late dodge after the cooldown")


func test_the_dummy_never_dies_and_stays_put() -> void:
	var c = _combat()
	var dummy = c.fighter("dummy")
	dummy.health = 3
	_face_dummy(c)
	c.swipe()
	var hits := _hits(_run(c, 0.3))
	check_eq(hits.size(), 1, "hit")
	check_eq(dummy.health, dummy.max_health(), "back to full instead of dying")
	check(not dummy.is_down(), "not down")
	if not hits.is_empty():
		check(hits[0]["reset"], "the event says it reset")
	check(dummy.pos.x > dummy.home.x, "knocked back a little")
	_run(c, 3.0)
	check(dummy.pos.distance_to(dummy.home) < 1.0, "springs back to its spot")
	check_eq(dummy.state, "idle", "never stunned (it does nothing)")


func test_swipes_never_hurt_teammates_and_fighters_dont_overlap() -> void:
	var c = _combat()
	c.set_enabled("wick", true)
	c.set_enabled("dummy", false)
	var fern = c.player()
	var wick = c.fighter("wick")
	fern.pos = wick.pos - Vector2(16, 0)
	fern.aim = Vector2.RIGHT
	c.swipe()
	check(_hits(_run(c, 0.4)).is_empty(), "Wick is on Fern's team")
	check_eq(wick.health, wick.max_health(), "unhurt")
	# Walking into him stops at his feet.
	c.reset()
	fern.pos = wick.pos - Vector2(30, 0)
	_run(c, 1.5, Vector2.RIGHT)
	check(not Combat.feet_rect(fern.pos, fern.footprint()).intersects(Combat.feet_rect(wick.pos, wick.footprint())), "stops at his feet")
	# A dodge hops past.
	c.reset()
	fern.pos = wick.pos - Vector2(16, 0)
	fern.dodge_cd = 0.0
	c.dodge(Vector2.RIGHT)
	_run(c, fern.fstat("dodge_s") + 0.05)
	check(fern.pos.x > wick.pos.x, "dodged past him")


func test_reset_puts_everyone_back() -> void:
	var c = _combat()
	var fern = c.player()
	var dummy = c.fighter("dummy")
	_run(c, 0.6, Vector2.UP)
	_face_dummy(c)
	c.swipe()
	_run(c, 0.4)
	check(dummy.health < dummy.max_health(), "hurt")
	fern.health = 10
	c.reset()
	check_eq(fern.pos, fern.home, "Fern at her start")
	check_eq(fern.health, fern.max_health(), "full health")
	check_eq(dummy.health, dummy.max_health(), "the dummy too")
	check_eq(fern.state, "idle", "doing nothing")
	check(fern.meter_full(), "meter full")


func test_fern_at_zero_is_down_not_dead() -> void:
	var f = Fighter.new({"id": "fern", "control": "player"}, {})
	f.health = 5
	f.take_hit(10, Vector2.RIGHT, "fox")
	check_eq(f.health, 0, "no less than 0")
	check(f.is_down(), "down")
	check(not f.swipe(), "no swiping when down")
	check(not f.dodge(Vector2.RIGHT), "no dodging")
	f.reset()
	check(not f.is_down() and f.health == f.max_health(), "reset brings her back")


func test_the_arena_has_edges_to_stop_at() -> void:
	var a = _arena()
	check(a.solids.size() >= 8, "bushes, rocks and trunks round the edge (%d)" % a.solids.size())
	var c = Combat.new({}, a)
	for f in c.roster:
		var r := Combat.feet_rect(f.pos, f.footprint())
		check(a.bounds.encloses(r), "%s starts inside" % f.id)
		for s in a.solids:
			check(not s.intersects(r), "%s starts clear of solids" % f.id)
