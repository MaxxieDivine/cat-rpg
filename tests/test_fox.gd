extends "res://tests/test_base.gd"
## The combat sandbox's fox (Part B), headless: scripts/core/fighter_ai.gd
## and the end of a fight in combat.gd. Numbers come from data/combat.json.

const Combat := preload("res://scripts/core/combat.gd")
const Fighter := preload("res://scripts/core/fighter.gd")
const FighterAI := preload("res://scripts/core/fighter_ai.gd")
const World := preload("res://scripts/core/world.gd")
const JsonData := preload("res://scripts/core/json_data.gd")

const DT := 1.0 / 60.0


func _arena():
	return World.new(JsonData.load_dict("res://data/combat_arena.json"), JsonData.load_dict("res://data/tuning.json"))


## Fern and the fox alone (Part B's 1v1), or with Wick too.
func _fight(wick := false):
	var c = Combat.new({}, _arena())
	c.enabled["fern"] = true
	c.enabled["fox"] = true
	c.enabled["dummy"] = false
	c.enabled["wick"] = wick
	c.reset()
	return c


func _run(c, seconds: float, move: Vector2 = Vector2.ZERO) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for i in ceili(seconds / DT):
		all.append_array(c.step(DT, move))
	return all


## Steps until `cond` holds (true) or `seconds` pass (false).
func _until(c, cond: Callable, seconds: float = 10.0, move: Vector2 = Vector2.ZERO, events: Array = []) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		events.append_array(c.step(DT, move))
		t += DT
	return cond.call()


func _of(events: Array, type: String) -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == type)


func test_the_fox_is_in_the_default_fight_with_its_numbers() -> void:
	var c = Combat.new({}, _arena())
	var fox = c.fighter("fox")
	var kind: Dictionary = JsonData.load_dict(Combat.PATH)["kinds"]["fox"]
	check(c.is_enabled("fox") and c.is_enabled("fern"), "Fern and the fox are in by default")
	check(not c.is_enabled("dummy"), "the dummy is out by default")
	check_eq(fox.control, "ai", "the fox thinks for itself")
	check_eq(str(fox.stat("brain")), "fox", "with the fox's brain")
	check_eq(fox.art, "fox", "drawn with the fox sheets")
	for k in ["windup_s", "strike_range", "recover_s", "lunge_px", "flee_below", "backoff_px", "aim_lock_s"]:
		check(Fighter.STATS.has(k), "%s is a fighter stat (so the node exports it)" % k)
		check_eq(float(fox.stat(k)), float(kind[k]), "the fox's %s comes from combat.json" % k)
	check(fox.fstat("windup_s") >= 0.4, "a wind-up long enough to react to")
	check(fox.fstat("recover_s") >= fox.fstat("windup_s"), "an opening at least as long as the tell")


func test_it_targets_the_closest_cat_or_whoever_hit_it_last() -> void:
	var c = _fight(true)
	var fox = c.fighter("fox")
	var fern = c.player()
	var wick = c.fighter("wick")
	fern.pos = fox.pos - Vector2(60, 0)
	wick.pos = fox.pos - Vector2(120, 0)
	check_eq(FighterAI.pick_target(fox, c).id, "fern", "the closest cat")
	wick.pos = fox.pos + Vector2(40, 10)
	check_eq(FighterAI.pick_target(fox, c).id, "wick", "now Wick is closer")
	fox.last_hit_by = "fern"
	check_eq(FighterAI.pick_target(fox, c).id, "fern", "whoever hit it last comes first")
	fern.health = 0
	fern.state = "down"
	check_eq(FighterAI.pick_target(fox, c).id, "wick", "but not once they're down")
	# The dummy never counts.
	var c2 = _fight()
	c2.enabled["dummy"] = true
	c2.fighter("dummy").team = "cats"
	c2.fighter("dummy").pos = c2.fighter("fox").pos - Vector2(20, 0)
	check_eq(FighterAI.pick_target(c2.fighter("fox"), c2).id, "fern", "a dummy is never a target")


func test_it_chases_into_range_then_winds_up() -> void:
	var c = _fight()
	var fox = c.fighter("fox")
	var fern = c.player()
	var d0: float = fox.pos.distance_to(fern.pos)
	_run(c, 0.3)
	check_eq(fox.ai_state, "CHASE", "it comes for Fern")
	check(fox.pos.distance_to(fern.pos) < d0, "closer")
	check(_until(c, func() -> bool: return fox.ai_state == "WINDUP", 6.0), "then winds up")
	check(fox.pos.distance_to(fern.pos) <= fox.fstat("strike_range") + 1.0, "in striking range (%.1f)" % fox.pos.distance_to(fern.pos))
	check_eq(fox.state, "windup", "the tell is the swipe's wind-up")
	var at: Vector2 = fox.pos
	_run(c, fox.fstat("windup_s") * 0.5)
	check(fox.pos.distance_to(at) < 0.5, "it holds still in the tell")
	check_eq(fox.ai_state, "WINDUP", "still winding up halfway")


func test_the_bite_follows_until_the_aim_locks_then_lunges() -> void:
	var c = _fight()
	var fox = c.fighter("fox")
	var fern = c.player()
	check(_until(c, func() -> bool: return fox.state == "windup", 6.0), "a wind-up")
	# Early on it turns with Fern.
	fern.pos += Vector2(0, 12)
	c.step(DT, Vector2.ZERO)
	var early: Vector2 = fox.aim
	check(early.y > 0.1, "it follows Fern during the tell (%s)" % early)
	_until(c, func() -> bool: return fox.state_t >= fox.fstat("windup_s") - fox.fstat("aim_lock_s") + DT, 2.0)
	var locked: Vector2 = fox.aim
	fern.pos += Vector2(0, -24)
	c.step(DT, Vector2.ZERO)
	check(fox.aim.is_equal_approx(locked), "the aim is set for the last aim_lock_s")
	var start: Vector2 = fox.pos
	check(_until(c, func() -> bool: return fox.state == "active", 1.0), "the bite")
	check_eq(fox.ai_state, "BITE", "labelled BITE")
	_until(c, func() -> bool: return fox.state != "active", 1.0)
	check(fox.pos.distance_to(start) >= fox.fstat("lunge_px") * 0.5, "it lunged (%.1f px)" % fox.pos.distance_to(start))


func test_the_bite_hurts_fern_and_only_in_its_active_frames() -> void:
	var c = _fight()
	var fox = c.fighter("fox")
	var fern = c.player()
	var events: Array = []
	check(_until(c, func() -> bool: return fox.state == "windup", 6.0, Vector2.ZERO, events), "a wind-up")
	check(_of(events, "hit").is_empty(), "no hit before the bite")
	check_eq(fern.health, fern.max_health(), "unhurt in the tell")
	events.clear()
	_until(c, func() -> bool: return fox.state == "recover", 2.0, Vector2.ZERO, events)
	var hits := _of(events, "hit")
	check_eq(hits.size(), 1, "one bite, one hit")
	if hits.size() == 1:
		check_eq(hits[0]["by"], "fox", "by the fox")
		check_eq(int(hits[0]["damage"]), int(fox.stat("swipe_damage")), "for its full damage")
	check_eq(fern.health, fern.max_health() - int(fox.stat("swipe_damage")), "Fern lost it")


func test_dodging_in_the_active_frames_avoids_the_bite() -> void:
	var c = _fight()
	var fox = c.fighter("fox")
	var fern = c.player()
	check(_until(c, func() -> bool: return fox.state == "windup", 6.0), "a wind-up")
	_until(c, func() -> bool: return fox.state_t >= fox.fstat("windup_s") - 0.03, 2.0)
	# Dodging straight into the bite: only the invulnerable frames save her.
	check(c.dodge(fox.pos - fern.pos), "Fern dodges")
	var events: Array = []
	_until(c, func() -> bool: return fox.state == "recover", 2.0, Vector2.ZERO, events)
	check(_of(events, "hit").is_empty(), "the bite misses completely")
	check_eq(fern.health, fern.max_health(), "no damage")


func test_the_recovery_is_an_opening_then_it_backs_off_and_comes_again() -> void:
	var c = _fight()
	var fox = c.fighter("fox")
	var fern = c.player()
	check(_until(c, func() -> bool: return fox.state == "recover", 8.0), "a bite's recovery")
	check_eq(fox.ai_state, "RECOVER", "labelled RECOVER")
	check(not fox.swipe(), "it can't attack during its recovery")
	var at: Vector2 = fox.pos
	_run(c, fox.fstat("recover_s") * 0.8)
	check(fox.pos.distance_to(at) < 3.0, "it stands still (open to a swipe)")
	check(_until(c, func() -> bool: return fox.ai_state == "BACK OFF", 1.0), "then backs off")
	var d0: float = fox.pos.distance_to(fern.pos)
	_run(c, 0.2)
	check(fox.pos.distance_to(fern.pos) > d0, "away from Fern")
	check_eq(fox.facing, 1 if fern.pos.x > fox.pos.x else -1, "still facing her")
	check(_until(c, func() -> bool: return fox.ai_state == "WAIT", 2.0), "a short pause")
	check(_until(c, func() -> bool: return fox.ai_state == "CHASE", 2.0), "and it comes again")


func test_swipes_hurt_it_but_dont_cancel_the_bite() -> void:
	var c = _fight()
	var fox = c.fighter("fox")
	var fern = c.player()
	check(_until(c, func() -> bool: return fox.state == "windup", 6.0), "a wind-up")
	fern.aim = (fox.pos - fern.pos).normalized()
	c.swipe()
	var events: Array = []
	_until(c, func() -> bool: return fox.state != "windup", 2.0, Vector2.ZERO, events)
	check(_of(events, "hit").any(func(e) -> bool: return e["id"] == "fox"), "the swipe hurt it")
	check_eq(fox.state, "active", "the bite still comes")


func test_it_flees_at_low_health_and_the_fight_is_won() -> void:
	var c = _fight()
	var fox = c.fighter("fox")
	var fern = c.player()
	var flee_at := int(floorf(fox.max_health() * fox.fstat("flee_below")))
	fox.health = flee_at + 5
	fox.state = "recover"
	fox.ai_state = "RECOVER"
	fern.pos = fox.pos - Vector2(16, 0)
	fern.aim = Vector2.RIGHT
	fern.facing = 1
	c.swipe()
	var events: Array = []
	check(_until(c, func() -> bool: return c.is_over(), 1.0, Vector2.ZERO, events), "the fight ends")
	check_eq(c.outcome, "win", "won")
	check_eq(fox.state, "flee", "the fox runs")
	check_eq(fox.ai_state, "FLEE", "labelled FLEE")
	check(fox.health > 0, "not down: it runs off")
	check_eq(_of(events, "flee").size(), 1, "a flee event")
	check_eq(_of(events, "end").size(), 1, "one end event")
	check(not fox.take_hit(10, Vector2.RIGHT, "fern"), "it can't be hit while running")
	check(_until(c, func() -> bool: return fox.gone, 6.0, Vector2.ZERO, events), "it runs off the edge of the arena")
	check_eq(_of(events, "fled").size(), 1, "a fled event")
	check(not c.bounds.has_point(fox.pos), "out of the arena")
	check(not c.swipe(), "no more orders once it's over")
	c.reset()
	check_eq(c.outcome, "", "reset starts a new fight")
	check(not fox.gone and fox.state == "idle" and fox.health == fox.max_health(), "the fox is back")


func test_fern_at_zero_backs_off_and_the_fight_is_lost() -> void:
	var c = _fight()
	var fox = c.fighter("fox")
	var fern = c.player()
	fern.health = 1
	var events: Array = []
	check(_until(c, func() -> bool: return c.is_over(), 10.0, Vector2.ZERO, events), "the fight ends")
	check_eq(c.outcome, "lose", "lost")
	check(fern.is_down() and fern.health == 0, "Fern is down, not dead")
	check_eq(_of(events, "end").size(), 1, "one end event")
	var d0: float = fern.pos.distance_to(fox.pos)
	_run(c, fern.fstat("retreat_s"))
	check(fern.pos.distance_to(fox.pos) > d0 + 5.0, "she backs off from the fox (%.1f -> %.1f)" % [d0, fern.pos.distance_to(fox.pos)])
	var at: Vector2 = fern.pos
	_run(c, 1.0)
	check(fern.pos.distance_to(at) < 0.5, "then lies low")
	check_eq(fox.ai_state, "IDLE", "the fox leaves her be")
	check(not c.dodge(Vector2.LEFT), "no more orders")


func test_a_patient_player_wins_and_a_still_one_loses() -> void:
	# Standing still: the fox bites again and again.
	var c = _fight()
	check(_until(c, func() -> bool: return c.is_over(), 60.0), "a still Fern's fight ends")
	check_eq(c.outcome, "lose", "she loses")
	# Dodging the bite at the end of the tell and swiping in the opening.
	c = _fight()
	var fox = c.fighter("fox")
	var fern = c.player()
	var t := 0.0
	var swipes := 0
	while t < 90.0 and not c.is_over():
		var mv := Vector2.ZERO
		var to: Vector2 = fox.pos - fern.pos
		if fox.state == "windup" and fox.state_t > fox.fstat("windup_s") - 0.08:
			c.dodge(-to)
		elif fox.ai_state in ["RECOVER", "BACK OFF"]:
			if to.length() > 22.0:
				mv = to.normalized()
			elif fern.meter_full():
				fern.aim = to.normalized()
				if c.swipe():
					swipes += 1
		c.step(DT, mv)
		t += DT
	check_eq(c.outcome, "win", "she wins (%.1f s, %d swipes, Fern %d hp)" % [t, swipes, fern.health])
	check(fern.health > fern.max_health() / 2, "without taking much (%d)" % fern.health)
	check(t < 60.0, "in under a minute (%.1f s)" % t)


func test_the_same_fight_plays_the_same_from_a_reset() -> void:
	var c = _fight()
	var fox = c.fighter("fox")
	var log_a: Array = []
	for i in 600:
		c.step(DT, Vector2.ZERO)
		log_a.append(fox.ai_state + str(fox.pos.round()))
	c.reset()
	var log_b: Array = []
	for i in 600:
		c.step(DT, Vector2.ZERO)
		log_b.append(fox.ai_state + str(fox.pos.round()))
	check_eq(log_a, log_b, "the seeded RNG starts over")
	var waits: Array = []
	c.reset()
	for i in 1800:
		c.step(DT, Vector2.ZERO)
		if fox.ai_state == "WAIT" and not waits.has(fox.ai_wait):
			waits.append(fox.ai_wait)
	check(waits.size() >= 2, "the pauses before each approach vary (%s)" % [waits])
	for w in waits:
		check(w >= fox.fstat("rest_min_s") - 0.001 and w <= fox.fstat("rest_max_s") + 0.001, "within rest_min_s..rest_max_s")
