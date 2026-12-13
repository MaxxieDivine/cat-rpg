extends "res://tests/test_base.gd"
## The combat sandbox's special gauge and Fern's specials (Part D),
## headless: combat.gd's gauge, special(), the cut-in hook, and the rake /
## pounce states in fighter.gd. Numbers come from data/combat.json.

const Combat := preload("res://scripts/core/combat.gd")
const Fighter := preload("res://scripts/core/fighter.gd")
const World := preload("res://scripts/core/world.gd")
const JsonData := preload("res://scripts/core/json_data.gd")

const DT := 1.0 / 60.0


func _arena():
	return World.new(JsonData.load_dict("res://data/combat_arena.json"), JsonData.load_dict("res://data/tuning.json"))


## A fight with the fighters in `who` (ids) switched on, everyone else off.
func _fight(who: Array, data: Dictionary = {}):
	var c = Combat.new(data, _arena())
	for f in c.roster:
		c.enabled[f.id] = who.has(f.id)
	c.reset()
	return c


func _data() -> Dictionary:
	return JsonData.load_dict(Combat.PATH)


func _run(c, seconds: float, move: Vector2 = Vector2.ZERO) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for i in ceili(seconds / DT):
		all.append_array(c.step(DT, move))
	return all


func _until(c, cond: Callable, seconds: float = 10.0, events: Array = []) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		events.append_array(c.step(DT, Vector2.ZERO))
		t += DT
	return cond.call()


func _of(events: Array, type: String) -> Array:
	return events.filter(func(e: Dictionary) -> bool: return e["type"] == type)


## Fern right next to the dummy, facing it.
func _at_dummy(data: Dictionary = {}):
	var c = _fight(["fern", "dummy"], data)
	var fern = c.player()
	var dummy = c.fighter("dummy")
	fern.pos = dummy.pos - Vector2(18, 0)
	fern.aim = Vector2.RIGHT
	fern.facing = 1
	return c


func test_the_gauge_and_specials_come_from_data() -> void:
	var d := _data()
	var c = _fight(["fern", "wick", "fox"])
	var fern = c.player()
	var g: Dictionary = d["gauge"]
	check_eq(c.segments, int(g["segments"]), "the gauge has combat.json's segments")
	check_eq(c.segments, 2, "two to start, as the spec says")
	check_near(c.gauge, float(g["start"]), 0.0001, "and starts at its 'start'")
	check_eq(float(d.get("cutin_s", -1)), 0.0, "the cut-in is off by default")
	check_eq(fern.special_for(1), "rake", "special_1 is Raking claws")
	check_eq(fern.special_for(2), "pounce", "special_2 is Pounce")
	check_eq(c.fighter("wick").special_for(1), "", "Wick has no specials of his own yet (Part E)")
	check_eq(c.fighter("fox").special_for(1), "", "nor the fox")
	for k in ["gauge_per_damage", "special_cost", "rake_s", "rake_hits", "rake_damage", "pounce_range_px", "pounce_s", "pounce_damage", "pounce_recover_s"]:
		check(Fighter.STATS.has(k), "%s is a fighter stat (so the node exports it)" % k)
		check(d["defaults"].has(k), "and combat.json's defaults list %s" % k)
	check_eq(int(fern.stat("special_cost")), 1, "a special costs one segment")
	var wick = c.fighter("wick")
	check(fern.fstat("gauge_per_damage") > 0.0 and wick.fstat("gauge_per_damage") > 0.0, "both cats' hits fill it")
	# Per swipe, Fern's hits fill it far more than Wick's.
	var hers: float = fern.fstat("swipe_damage") * fern.fstat("gauge_per_damage")
	var his: float = wick.fstat("swipe_damage") * wick.fstat("gauge_per_damage")
	check(hers >= his * 3.0, "a full swipe of Fern's fills at least 3x one of Wick's (%.3f vs %.3f)" % [hers, his])
	check(c.fighter("fox").fstat("gauge_per_damage") == 0.0, "the fox's bites fill nothing")


func test_ferns_hits_fill_the_gauge_by_their_damage() -> void:
	var c = _at_dummy()
	c.data["gauge"] = {"segments": 2, "start": 0, "per_second": 0}
	c.reset()
	var fern = c.player()
	fern.pos = c.fighter("dummy").pos - Vector2(18, 0)
	check(c.swipe(), "a full swipe")
	var ev := _run(c, 0.4)
	var hits := _of(ev, "hit")
	check_eq(hits.size(), 1, "lands on the dummy")
	var dmg := int(hits[0]["damage"])
	check_near(c.gauge, dmg * fern.fstat("gauge_per_damage"), 0.0001, "the gauge grew by damage x gauge_per_damage")
	var after_full: float = c.gauge
	# A weak swipe (empty meter) fills less.
	_run(c, 0.1)
	c.gauge = 0.0
	fern.meter = 0.0
	check(c.swipe(), "a weak swipe")
	ev = _run(c, 0.4)
	hits = _of(ev, "hit")
	check(hits.size() == 1 and int(hits[0]["damage"]) < dmg, "lands for less")
	check(c.gauge < after_full, "and fills less (%.3f < %.3f)" % [c.gauge, after_full])


func test_it_fills_by_segments_creeps_up_and_stops_full() -> void:
	var c = _at_dummy()
	var per_s := float(_data()["gauge"]["per_second"])
	_run(c, 2.0)
	check_near(c.gauge, per_s * 2.0, 0.01, "it creeps up by per_second with a foe about")
	var alone = _fight(["fern"])
	_run(alone, 2.0)
	check_near(alone.gauge, 0.0, 0.0001, "but not with nobody to fight")
	# Swipe the dummy until it's full: a "segment" event for each segment.
	var fern = c.player()
	var ev: Array = []
	var t := 0.0
	while t < 40.0 and c.gauge < float(c.segments):
		if fern.meter_full() and fern.can_act():
			c.swipe()
		ev.append_array(c.step(DT, Vector2.ZERO))
		t += DT
	check_near(c.gauge, float(c.segments), 0.0001, "full after enough swipes (%.1f s)" % t)
	var segs := _of(ev, "segment")
	check_eq(segs.size(), c.segments, "one 'segment' event per segment")
	check_eq(int(segs[-1]["n"]), c.segments, "the last says the gauge is full")
	check(t < 15.0, "a few seconds of good swipes fill it (%.1f s)" % t)
	_run(c, 2.0)
	for i in 6:
		_run(c, 1.0)
		if fern.meter_full():
			c.swipe()
	check_near(c.gauge, float(c.segments), 0.0001, "it never goes past full")


func test_no_special_without_a_full_segment() -> void:
	var c = _at_dummy()
	var fern = c.player()
	c.gauge = 0.95
	var hp: int = c.fighter("dummy").health
	check(not c.special(1), "Raking claws needs a full segment")
	var ev := c.step(DT, Vector2.ZERO)
	var denied := _of(ev, "special_denied")
	check_eq(denied.size(), 1, "and says why")
	check(denied.size() == 1 and denied[0]["why"] == "gauge" and denied[0]["special"] == "rake", "not enough gauge, for the rake")
	check(not fern.is_special() and fern.state in ["idle", "move"], "nothing happens")
	check(c.gauge >= 0.95, "nothing is spent")
	check(not c.special(2), "Pounce too")
	check(_of(c.step(DT, Vector2.ZERO), "special_denied").size() == 1, "also says why")
	_run(c, 1.0)
	check_eq(c.fighter("dummy").health, hp, "the dummy wasn't touched")


func test_raking_claws_spends_a_segment_and_beats_a_swipe() -> void:
	var c = _at_dummy()
	var fern = c.player()
	var dummy = c.fighter("dummy")
	c.gauge = 1.5
	var at: Vector2 = fern.pos
	check(c.special(1), "cast with a segment in the gauge")
	check_near(c.gauge, 0.5, 0.0001, "one segment spent")
	check_eq(fern.state, "rake", "she rakes")
	var ev: Array = []
	var still := true
	var t := 0.0
	while fern.state == "rake" and t < 3.0:
		ev.append_array(c.step(DT, Vector2.RIGHT))
		if fern.pos.distance_to(at) > 0.01:
			still = false
		t += DT
	check(still, "standing still while it plays, even with the stick held")
	check_near(t, fern.fstat("rake_s"), 0.05, "for rake_s")
	check_eq(_of(ev, "special").size(), 1, "one 'special' event")
	var hits := _of(ev, "hit").filter(func(e: Dictionary) -> bool: return e.get("special", "") == "rake")
	check_eq(hits.size(), int(fern.stat("rake_hits")), "every strike lands (no invulnerability between them)")
	var total := 0
	for h in hits:
		total += int(h["damage"])
	check(total >= int(fern.stat("swipe_damage")) * 2, "much more than a full swipe (%d vs %d)" % [total, int(fern.stat("swipe_damage"))])
	check(c.gauge <= 0.5 + float(_data()["gauge"]["per_second"]) * 2.0, "specials fill no gauge (%.3f)" % c.gauge)
	check(fern.can_act(), "free again afterwards")
	check(dummy.health > 0, "the dummy is still a dummy")


func test_a_hit_cuts_the_rake_short() -> void:
	var c = _fight(["fern", "fox"])
	var fern = c.player()
	var fox = c.fighter("fox")
	fox.pos = fern.pos + Vector2(60, 0)
	c.gauge = 1.0
	# Wait for the fox's bite to be on its way, then rake.
	check(_until(c, func() -> bool: return fox.state == "windup", 6.0), "the fox winds up")
	fern.aim = (fox.pos - fern.pos).normalized()
	check(c.special(1), "Fern rakes into the bite")
	var ev: Array = []
	_until(c, func() -> bool: return fern.state != "rake", 2.0, ev)
	var bitten := _of(ev, "hit").filter(func(e: Dictionary) -> bool: return e["id"] == "fern")
	check(bitten.size() >= 1, "the bite still lands: the fox doesn't flinch")
	check(fern.state != "rake" and fern.special == "", "and her rake stops")
	var strikes := _of(ev, "hit").filter(func(e: Dictionary) -> bool: return e.get("special", "") == "rake")
	check(strikes.size() < int(fern.stat("rake_hits")), "before every strike landed (%d)" % strikes.size())


func test_pounce_leaps_at_the_fox_and_lands_a_heavy_hit() -> void:
	var c = _fight(["fern", "fox"])
	var fern = c.player()
	var fox = c.fighter("fox")
	fox.stats["move_speed"] = 0.0
	fox.pos = fern.pos + Vector2(70, 10)
	fern.aim = Vector2.LEFT
	c.gauge = 1.0
	var from: Vector2 = fern.pos
	check(c.special(2), "Pounce cast")
	check_near(c.gauge, 0.0, 0.0001, "one segment spent")
	check_eq(fern.state, "pounce", "she leaps")
	check(fern.invulnerable(), "can't be hit in the air")
	check(fern.leap_to.distance_to(fox.pos) < fern.leap_from.distance_to(fox.pos), "at the fox, though she faced away")
	var top := 0.0
	var ev: Array = []
	var t := 0.0
	while fern.state == "pounce" and t < 2.0:
		ev.append_array(c.step(DT, Vector2.ZERO))
		top = maxf(top, fern.lift_px())
		t += DT
	check_near(t, fern.fstat("pounce_s"), 0.05, "in the air for pounce_s")
	check(top >= fern.fstat("pounce_height_px") * 0.8, "high in the air (%.1f px)" % top)
	ev.append_array(c.step(DT, Vector2.ZERO))
	check_eq(_of(ev, "land").size(), 1, "she lands")
	var d: float = fern.pos.distance_to(fox.pos)
	check(d <= fern.fstat("pounce_gap_px") + 6.0, "right beside the fox (%.1f px)" % d)
	check(fern.pos.distance_to(from) > 40.0, "a real leap (%.1f px)" % fern.pos.distance_to(from))
	var hits := _of(ev, "hit").filter(func(e: Dictionary) -> bool: return e.get("special", "") == "pounce")
	check_eq(hits.size(), 1, "and lands one hit")
	check(hits.size() == 1 and int(hits[0]["damage"]) == int(fern.stat("pounce_damage")), "for pounce_damage")
	check(fern.fstat("pounce_damage") >= fern.fstat("swipe_damage") * 2.0, "much more than a swipe")
	check_eq(fern.state, "land", "then she stands for a moment")
	_run(c, fern.fstat("pounce_recover_s") + 0.05)
	check(fern.can_act() or fern.state == "hitstun", "and is free again")


func test_pounce_cuts_the_foxs_wind_up_short() -> void:
	var c = _fight(["fern", "fox"])
	var fern = c.player()
	var fox = c.fighter("fox")
	fox.pos = fern.pos + Vector2(60, 0)
	check(_until(c, func() -> bool: return fox.state == "windup", 6.0), "the fox winds up")
	c.gauge = 1.0
	check(c.special(2), "Fern pounces into the tell")
	var ev: Array = []
	_until(c, func() -> bool: return fern.state != "pounce", 2.0, ev)
	ev.append_array(c.step(DT, Vector2.ZERO))
	var cut := _of(ev, "interrupt")
	check_eq(cut.size(), 1, "the pounce interrupts the wind-up")
	check(cut.size() == 1 and cut[0]["by"] == "fern", "by Fern")
	check_eq(fox.state, "recover", "the fox is left open")
	var bitten := _of(ev, "hit").filter(func(e: Dictionary) -> bool: return e["id"] == "fern")
	check_eq(bitten.size(), 0, "and Fern isn't bitten")


func test_pounce_with_nobody_about_leaps_ahead_inside_the_arena() -> void:
	var c = _fight(["fern"])
	var fern = c.player()
	c.gauge = 1.0
	fern.aim = Vector2.LEFT
	fern.pos = Vector2(c.bounds.position.x + 30.0, fern.pos.y)
	check(c.special(2), "Pounce with no foe")
	_until(c, func() -> bool: return fern.state != "pounce", 2.0)
	check(c.bounds.has_point(fern.pos), "lands inside the arena")
	for s: Rect2 in c.solids:
		check(not s.intersects(Combat.feet_rect(fern.pos, fern.footprint())), "not in a bush or rock")


func test_specials_wait_for_a_swipe_or_hop_to_finish() -> void:
	var c = _at_dummy()
	var fern = c.player()
	c.gauge = 2.0
	check(c.swipe(), "a swipe")
	c.step(DT, Vector2.ZERO)
	check(not c.special(1), "a special pressed in the wind-up doesn't start at once")
	check_near(c.gauge, 2.0, 0.0001, "nothing spent yet")
	var ev: Array = []
	_until(c, func() -> bool: return fern.state == "rake", 1.0, ev)
	check_eq(fern.state, "rake", "it goes off as soon as the swipe lets it")
	check_eq(_of(ev, "special").size(), 1, "once")
	check_near(c.gauge, 1.0, 0.01, "one segment spent")
	_until(c, func() -> bool: return fern.can_act(), 2.0)
	check(c.special(1), "from standing it starts at once")
	_until(c, func() -> bool: return fern.can_act(), 2.0)
	# A special pressed long before she's free is dropped.
	c.gauge = 1.0
	fern.stats["hitstun_s"] = 2.0
	fern.take_hit(1, Vector2.LEFT, "dummy")
	c.special(1)
	_run(c, 2.2)
	check(fern.state != "rake", "a press long gone doesn't go off later")
	check_near(c.gauge, 1.0, 0.03, "and spends nothing")


func test_no_specials_once_the_fight_is_over_and_reset_empties_the_gauge() -> void:
	var c = _fight(["fern", "fox"])
	var fern = c.player()
	c.gauge = 2.0
	fern.health = 1
	fern.take_hit(5, Vector2.LEFT, "fox")
	c.step(DT, Vector2.ZERO)
	check(c.is_over(), "Fern is down: the fight is lost")
	check(not c.special(1) and not c.special(2), "no specials after the end")
	check_near(c.gauge, 2.0, 0.0001, "nothing spent")
	c.reset()
	check_near(c.gauge, float(_data()["gauge"]["start"]), 0.0001, "reset puts the gauge back to its start")


func test_the_cut_in_hook_freezes_the_fight_first() -> void:
	var d := _data()
	d["cutin_s"] = 0.5
	var c = _fight(["fern", "fox"], d)
	var fern = c.player()
	var fox = c.fighter("fox")
	_run(c, 0.3)
	c.gauge = 1.0
	check(c.special(1), "cast with the cut-in on")
	var fox_at: Vector2 = fox.pos
	var ev := c.step(DT, Vector2.ZERO)
	var cut := _of(ev, "cutin")
	check_eq(cut.size(), 1, "a 'cutin' event")
	check(cut.size() == 1 and cut[0]["special"] == "rake" and is_equal_approx(float(cut[0]["s"]), 0.5), "naming the special and how long")
	check(c.is_frozen(), "the fight is frozen")
	_run(c, 0.3)
	check(fox.pos.distance_to(fox_at) < 0.01, "nothing moves")
	check(fern.state != "rake", "the rake hasn't started")
	check(not c.special(2) and not c.dodge(Vector2.LEFT), "no orders mid cut-in")
	_run(c, 0.3)
	check(not c.is_frozen(), "then it's over")
	check_eq(fern.state, "rake", "and the rake starts")
	var plain = _fight(["fern", "fox"])
	plain.gauge = 1.0
	plain.special(1)
	check(not plain.is_frozen() and plain.player().state == "rake", "with cutin_s 0 it starts at once")


## The patient player of test_fox.gd, plus specials: Pounce into the
## fox's tell when it can, else rakes in the opening.
func _patient(c, use_specials: bool, limit: float = 90.0) -> Array:
	var fox = c.fighter("fox")
	var fern = c.player()
	var t := 0.0
	var cast := 0
	var bitten := 0
	while t < limit and not c.is_over():
		var mv := Vector2.ZERO
		var to: Vector2 = fox.pos - fern.pos
		if use_specials and fox.state == "windup" and fox.target == "fern" and c.can_afford(fern) and fern.can_special() and fox.state_t < fox.fstat("windup_s") - fern.fstat("pounce_s") - 0.02:
			if c.special(2):
				cast += 1
		elif fox.state == "windup" and fox.target == "fern" and fox.state_t > fox.fstat("windup_s") - 0.08:
			c.dodge(-to)
		elif fox.ai_state in ["RECOVER", "BACK OFF"]:
			if to.length() > 22.0:
				mv = to.normalized()
			elif use_specials and c.can_afford(fern) and fern.can_special():
				fern.aim = to.normalized()
				if c.special(1):
					cast += 1
			elif fern.meter_full():
				fern.aim = to.normalized()
				c.swipe()
		for e in c.step(DT, mv):
			if e["type"] == "hit" and e["id"] == "fern":
				bitten += 1
		t += DT
	return [t, cast, bitten]


func test_specials_make_the_fox_fight_shorter() -> void:
	var with = _fight(["fern", "wick", "fox"])
	var a := _patient(with, true)
	check_eq(with.outcome, "win", "a patient Fern with specials wins")
	check(int(a[1]) >= 2, "she gets to use a few in one fight (%d)" % int(a[1]))
	var without = _fight(["fern", "wick", "fox"])
	var b := _patient(without, false)
	check_eq(without.outcome, "win", "without them she wins too")
	check(float(a[0]) < float(b[0]), "but specials win it sooner (%.1f s vs %.1f s)" % [float(a[0]), float(b[0])])
	print("     fox fight with Wick: %.1f s with %d specials, %.1f s without" % [float(a[0]), int(a[1]), float(b[0])])


func test_the_same_fight_with_specials_plays_the_same() -> void:
	var c = _fight(["fern", "wick", "fox"])
	var a := _patient(c, true)
	var hp_a: Array = [c.player().health, c.fighter("wick").health, c.gauge]
	c.reset()
	var b := _patient(c, true)
	check_eq(b, a, "same time, specials and bites from a reset")
	check_eq([c.player().health, c.fighter("wick").health, c.gauge], hp_a, "same health and gauge")
