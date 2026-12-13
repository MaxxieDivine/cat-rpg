extends "res://tests/test_base.gd"
## The combat sandbox's ally (Part C), headless: Wick's brain in
## scripts/core/fighter_ai.gd ("ally") and what it changes in combat.gd.
## Numbers come from data/combat.json.

const Combat := preload("res://scripts/core/combat.gd")
const Fighter := preload("res://scripts/core/fighter.gd")
const FighterAI := preload("res://scripts/core/fighter_ai.gd")
const World := preload("res://scripts/core/world.gd")
const JsonData := preload("res://scripts/core/json_data.gd")

const DT := 1.0 / 60.0


func _arena():
	return World.new(JsonData.load_dict("res://data/combat_arena.json"), JsonData.load_dict("res://data/tuning.json"))


## Fern and Wick against the fox (the default fight), or without the fox.
func _fight(fox := true):
	var c = Combat.new({}, _arena())
	c.enabled["fern"] = true
	c.enabled["wick"] = true
	c.enabled["fox"] = fox
	c.enabled["dummy"] = false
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


func _feet_overlap(a, b) -> bool:
	return Combat.feet_rect(a.pos, a.footprint()).intersects(Combat.feet_rect(b.pos, b.footprint()))


## The patient player of test_fox.gd: dodges the bite at the end of its
## tell when it's coming for her, swipes in the opening. Returns
## [seconds, Wick's hits, the fox's wind-ups at Wick].
func _patient(c, limit: float = 90.0) -> Array:
	var fox = c.fighter("fox")
	var fern = c.player()
	var t := 0.0
	var wick_hits := 0
	var at_wick := 0
	var was := ""
	while t < limit and not c.is_over():
		var mv := Vector2.ZERO
		var to: Vector2 = fox.pos - fern.pos
		if fox.state == "windup" and fox.target == "fern" and fox.state_t > fox.fstat("windup_s") - 0.08:
			c.dodge(-to)
		elif fox.ai_state in ["RECOVER", "BACK OFF"]:
			if to.length() > 22.0:
				mv = to.normalized()
			elif fern.meter_full():
				fern.aim = to.normalized()
				c.swipe()
		for e in c.step(DT, mv):
			if e["type"] == "hit" and e["by"] == "wick":
				wick_hits += 1
		if fox.state == "windup" and was != "windup" and fox.target == "wick":
			at_wick += 1
		was = fox.state
		t += DT
	return [t, wick_hits, at_wick]


func test_wick_is_ferns_ally_in_the_default_fight() -> void:
	var c = Combat.new({}, _arena())
	var wick = c.fighter("wick")
	var fern = c.player()
	var kind: Dictionary = JsonData.load_dict(Combat.PATH)["kinds"]["wick"]
	check(c.is_enabled("wick") and c.is_enabled("fern") and c.is_enabled("fox"), "Fern and Wick against the fox by default")
	check_eq(wick.control, "ai", "Wick thinks for himself")
	check_eq(str(wick.stat("brain")), "ally", "with the ally's brain")
	check_eq(wick.team, fern.team, "on Fern's side")
	for k in ["follow_px", "follow_slack_px", "spot_px", "strike_range", "swipe_cooldown_s", "interrupt_chance", "low_health", "keep_away_px", "retreat_s", "retreat_speed"]:
		check(Fighter.STATS.has(k), "%s is a fighter stat (so the node exports it)" % k)
		check_eq(float(wick.stat(k)), float(kind[k]), "Wick's %s comes from combat.json" % k)
	check(int(wick.stat("swipe_damage")) * 3 <= int(fern.stat("swipe_damage")), "his swipe is weak next to Fern's")
	check(wick.fstat("swipe_cooldown_s") > 0.0, "and on a cooldown")
	check(wick.fstat("interrupt_chance") > 0.0 and wick.fstat("interrupt_chance") < 0.5, "a small chance to interrupt")
	check(c.fighter("fox").fstat("interrupt_chance") == 0.0 and fern.fstat("interrupt_chance") == 0.0, "only Wick interrupts")


func test_with_no_fox_he_follows_fern_and_stops_when_she_does() -> void:
	var c = _fight(false)
	var wick = c.fighter("wick")
	var fern = c.player()
	_run(c, 1.5)
	check_eq(wick.ai_state, "FOLLOW", "nothing to fight: he follows")
	check(wick.pos.distance_to(fern.pos) <= wick.fstat("follow_px") + wick.fstat("follow_slack_px") + 2.0, "close to Fern (%.1f)" % wick.pos.distance_to(fern.pos))
	# Fern walks right across the arena; he keeps up behind her.
	var ok := true
	for i in 150:
		c.step(DT, Vector2.RIGHT)
		if _feet_overlap(wick, fern):
			ok = false
	check(ok, "never on top of her while following")
	_run(c, 1.5)
	var d: float = wick.pos.distance_to(fern.pos)
	check(d <= wick.fstat("follow_px") + wick.fstat("follow_slack_px") + 2.0, "caught up after she stops (%.1f)" % d)
	check(wick.pos.x < fern.pos.x, "behind her (she faces right)")
	var at: Vector2 = wick.pos
	_run(c, 1.0)
	check(wick.pos.distance_to(at) < 1.0, "and stands still while she does")
	check_eq(wick.facing, fern.facing, "looking where she looks")
	# Now she turns round and walks back the way she came: he gets out of her way.
	ok = true
	for i in 180:
		c.step(DT, Vector2.LEFT)
		if _feet_overlap(wick, fern):
			ok = false
	check(ok, "steps round her when she turns back")
	_run(c, 1.5)
	check(wick.pos.x > fern.pos.x, "behind her again (she faces left)")


func test_he_ignores_the_dummy() -> void:
	var c = _fight(false)
	c.enabled["dummy"] = true
	c.reset()
	var events := _run(c, 4.0)
	check_eq(c.fighter("wick").ai_state, "FOLLOW", "the moss dummy isn't a foe worth fighting")
	check(not _of(events, "hit").any(func(e) -> bool: return e["by"] == "wick"), "he never swipes it")


func test_he_joins_the_fight_from_the_far_side_of_the_fox() -> void:
	var c = _fight()
	var wick = c.fighter("wick")
	var fern = c.player()
	var fox = c.fighter("fox")
	c.step(DT, Vector2.ZERO)
	check_eq(wick.ai_state, "ENGAGE", "the fight starts: he goes for the fox")
	check_eq(wick.target, "fox", "aiming for it")
	var events: Array = []
	check(_until(c, func() -> bool: return wick.state == "active", 6.0, Vector2.ZERO, events), "he swipes")
	check_eq(wick.ai_state, "SWIPE", "labelled SWIPE")
	_until(c, func() -> bool: return not wick.is_swiping(), 1.0, Vector2.ZERO, events)
	var hits := _of(events, "hit").filter(func(e) -> bool: return e["by"] == "wick")
	check_eq(hits.size(), 1, "and lands it on the fox")
	if hits.size() == 1:
		check_eq(hits[0]["id"], "fox", "on the fox")
		check_eq(int(hits[0]["damage"]), int(wick.stat("swipe_damage")), "for a little (a full meter)")
	# Give him time to get to his spot while Fern stands to the fox's left.
	c.reset()
	fern.pos = Vector2(150, 128)
	fox.pos = Vector2(200, 128)
	fox.home = fox.pos
	var far := 0
	var samples := 0
	for i in 240:
		c.step(DT, Vector2.ZERO)
		if i > 90 and not wick.is_out() and fox.ai_state != "FLEE":
			samples += 1
			if (wick.pos - fox.pos).dot(fern.pos - fox.pos) < 0.0:
				far += 1
	check(samples > 0 and far >= samples * 0.7, "mostly on the far side of the fox from Fern (%d of %d)" % [far, samples])


func test_his_swipes_are_weak_and_on_a_cooldown() -> void:
	var c = _fight()
	var wick = c.fighter("wick")
	var fox = c.fighter("fox")
	var starts: Array[float] = []
	var t := 0.0
	var dmg := 0
	while t < 12.0:
		for e in c.step(DT, Vector2.ZERO):
			if e["type"] == "swipe" and e["id"] == "wick":
				starts.append(t)
			if e["type"] == "hit" and e["by"] == "wick":
				dmg += int(e["damage"])
		t += DT
	check(starts.size() >= 3, "he keeps swiping (%d)" % starts.size())
	for i in range(1, starts.size()):
		check(starts[i] - starts[i - 1] >= wick.fstat("swipe_cooldown_s") - 0.02, "no faster than his cooldown (%.2f s)" % (starts[i] - starts[i - 1]))
	check(dmg <= int(fox.max_health() * 0.25), "a few swipes barely hurt the fox (%d of %d)" % [dmg, fox.max_health()])


func test_his_hits_pull_the_fox_onto_him() -> void:
	var c = _fight()
	var wick = c.fighter("wick")
	var fox = c.fighter("fox")
	check(_until(c, func() -> bool: return fox.last_hit_by == "wick", 8.0), "Wick hits the fox")
	check_eq(FighterAI.pick_target(fox, c).id, "wick", "it turns on him")
	check(_until(c, func() -> bool: return fox.state == "windup" and fox.target == "wick", 6.0), "and winds up at him")
	check_eq(wick.target, "fox", "while he keeps at it")


func test_his_hit_can_cut_the_foxs_wind_up_short() -> void:
	var c = _fight()
	var wick = c.fighter("wick")
	var fox = c.fighter("fox")
	var fern = c.player()
	wick.stats["interrupt_chance"] = 1.0
	# The fox winds up at Fern; Wick is right behind it, ready.
	fern.pos = fox.pos - Vector2(26, 0)
	wick.pos = fox.pos + Vector2(20, 0)
	check(_until(c, func() -> bool: return fox.state == "windup", 3.0), "a wind-up")
	fox.state_t = 0.0
	wick.ai_cd = 0.0
	wick.meter = 1.0
	var events: Array = []
	_until(c, func() -> bool: return fox.state != "windup", 1.0, Vector2.ZERO, events)
	check_eq(_of(events, "interrupt").size(), 1, "an interrupt event")
	check_eq(fox.state, "recover", "the fox goes straight into its opening")
	check(not _of(events, "swipe").any(func(e) -> bool: return e["id"] == "fox"), "no bite came")
	check_eq(fern.health, fern.max_health(), "Fern unhurt")
	# Fern's own swipes never interrupt (they don't roll the dice either).
	var c2 = _fight()
	var fox2 = c2.fighter("fox")
	var fern2 = c2.player()
	c2.enabled["wick"] = false
	c2.reset()
	check(_until(c2, func() -> bool: return fox2.state == "windup", 6.0), "a wind-up")
	fern2.aim = (fox2.pos - fern2.pos).normalized()
	c2.swipe()
	var ev2: Array = []
	_until(c2, func() -> bool: return fox2.state != "windup", 1.0, Vector2.ZERO, ev2)
	check(_of(ev2, "interrupt").is_empty() and fox2.state == "active", "Fern's swipe hurts but the bite still comes")
	# And with the chance at 0, Wick's never do.
	var c3 = _fight()
	c3.fighter("wick").stats["interrupt_chance"] = 0.0
	var ev3 := _run(c3, 20.0)
	check(_of(ev3, "interrupt").is_empty(), "no interrupts at a 0 chance")


func test_at_low_health_he_backs_off_and_stops_attacking() -> void:
	var c = _fight()
	var wick = c.fighter("wick")
	var fox = c.fighter("fox")
	var fern = c.player()
	wick.health = int(floorf(wick.max_health() * wick.fstat("low_health")))
	wick.pos = fox.pos + Vector2(-20, 14)
	fern.pos = Vector2(60, 60)
	c.step(DT, Vector2.ZERO)
	check_eq(wick.ai_state, "BACK OFF", "labelled BACK OFF")
	var d0: float = wick.pos.distance_to(fox.pos)
	var events := _run(c, 1.0)
	check(wick.pos.distance_to(fox.pos) > d0 + 10.0, "he puts room between them (%.1f -> %.1f)" % [d0, wick.pos.distance_to(fox.pos)])
	events.append_array(_run(c, 5.0))
	check(not _of(events, "swipe").any(func(e) -> bool: return e["id"] == "wick"), "and never swipes")
	check(wick.health > 0 or wick.ai_state == "SIT OUT", "still in it, or sitting out")


func test_at_zero_he_sits_out_at_the_edge_and_the_fight_goes_on() -> void:
	var c = _fight()
	var wick = c.fighter("wick")
	var fox = c.fighter("fox")
	var fern = c.player()
	wick.health = 1
	fox.last_hit_by = "wick"
	var events: Array = []
	check(_until(c, func() -> bool: return wick.is_down(), 12.0, Vector2.ZERO, events), "the fox bites him down")
	check_eq(wick.health, 0, "at 0")
	check_eq(c.outcome, "", "the fight goes on")
	check(_of(events, "end").is_empty(), "no end event")
	c.step(DT, Vector2.ZERO)
	check_eq(wick.ai_state, "SIT OUT", "labelled SIT OUT")
	_run(c, wick.fstat("retreat_s") + 0.5)
	var b: Rect2 = c.bounds
	var edge := minf(minf(wick.pos.x - b.position.x, b.end.x - wick.pos.x), minf(wick.pos.y - b.position.y, b.end.y - wick.pos.y))
	check(edge < 30.0, "he walked to the edge of the clearing (%.1f px from it)" % edge)
	var at: Vector2 = wick.pos
	_run(c, 2.0)
	check(wick.pos.distance_to(at) < 0.5, "and sits there")
	check(wick.is_out() and not wick.take_hit(10, Vector2.RIGHT, "fox"), "out of the fight: nothing can hit him")
	check(fox.target == "fern" or fox.ai_state in ["BACK OFF", "WAIT", "RECOVER"], "the fox turns to Fern")
	# Fern can still win alone.
	fox.health = int(floorf(fox.max_health() * fox.fstat("flee_below"))) + 2
	var r := _patient(c, 40.0)
	check_eq(c.outcome, "win", "and Fern still wins (%.1f s)" % r[0])
	check(wick.is_down(), "with Wick sitting out")


func test_with_wick_a_patient_fern_wins_and_he_draws_some_bites() -> void:
	var c = _fight()
	var fern = c.player()
	var wick = c.fighter("wick")
	var r := _patient(c)
	check_eq(c.outcome, "win", "Fern and Wick win (%.1f s, Wick %d hits)" % [r[0], r[1]])
	check(r[0] < 60.0, "in under a minute")
	check(r[1] >= 2, "Wick got some swipes in (%d)" % r[1])
	check(r[2] >= 1, "the fox turned on him at least once (%d)" % r[2])
	check(fern.health > fern.max_health() / 2, "Fern hardly hurt (%d)" % fern.health)
	# After the win he goes back to following her.
	_run(c, 2.0)
	check_eq(wick.ai_state if not wick.is_out() else "FOLLOW", "FOLLOW", "back to following once the fox is gone")


func test_he_never_stands_on_fern() -> void:
	var c = _fight()
	var wick = c.fighter("wick")
	var fern = c.player()
	var fox = c.fighter("fox")
	var overlaps := 0
	var close := 0
	var t := 0.0
	# Fern circles the fox while it fights.
	while t < 20.0 and not c.is_over():
		var to: Vector2 = fox.pos - fern.pos
		var mv: Vector2 = Vector2(-to.y, to.x).normalized() * 0.6 if to.length() < 50.0 else to.normalized()
		c.step(DT, mv)
		if not wick.is_out():
			if _feet_overlap(wick, fern):
				overlaps += 1
			if wick.pos.distance_to(fern.pos) < 12.0:
				close += 1
		t += DT
	check_eq(overlaps, 0, "his feet never on hers")
	check(close < 30, "hardly ever right against her (%d frames)" % close)


func test_once_fern_backs_off_the_fight_stops_for_wick_too() -> void:
	var c = _fight()
	var wick = c.fighter("wick")
	var fox = c.fighter("fox")
	var fern = c.player()
	fern.health = 1
	# The fox only turns on Fern after Wick's hits stop pulling it away.
	check(_until(c, func() -> bool: return c.is_over(), 45.0), "the fight ends")
	check_eq(c.outcome, "lose", "lost")
	_run(c, 1.0)
	check_eq(fox.ai_state, "IDLE", "the fox leaves them be")
	var hp: int = wick.health
	var events := _run(c, 3.0)
	check(_of(events, "hit").is_empty(), "nobody swipes after the end")
	check_eq(wick.health, hp, "Wick isn't bitten after it")
	check(wick.is_out() or wick.ai_state == "FOLLOW", "he goes back to Fern (%s)" % wick.ai_state)


func test_the_same_fight_with_wick_plays_the_same_from_a_reset() -> void:
	var c = _fight()
	var wick = c.fighter("wick")
	var fox = c.fighter("fox")
	var log_a: Array = []
	for i in 900:
		c.step(DT, Vector2.ZERO)
		log_a.append(wick.ai_state + str(wick.pos.round()) + fox.ai_state + str(fox.pos.round()))
	c.reset()
	var log_b: Array = []
	for i in 900:
		c.step(DT, Vector2.ZERO)
		log_b.append(wick.ai_state + str(wick.pos.round()) + fox.ai_state + str(fox.pos.round()))
	check_eq(log_a, log_b, "the seeded RNG starts over (interrupts included)")
