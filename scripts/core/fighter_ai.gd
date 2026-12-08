extends RefCounted
## The combat sandbox's AI (Combat sandbox milestone, Part B: the fox).
## Plain data, no Nodes; combat.gd calls think() for every fighter with
## control "ai" and moves it by what it returns, like the player's stick.
## Randomness only from the fight's seeded RNG. preload(), no class_name.
##
## The fox ("brain": "fox"), a small state machine (`ai_state`, shown on the
## debug label):
##   IDLE     no one to fight.
##   CHASE    walks at its target (whoever hit it last if still in the
##            fight, else the closest cat) until it is `strike_range` away.
##   WINDUP   the tell: it stops and crouches for `windup_s`. It turns to
##            follow the target, except for the last `aim_lock_s`.
##   BITE     the lunge: `lunge_px` along that aim over `active_s` (the
##            active frames: a dodge's invulnerable frames avoid it).
##   RECOVER  `recover_s` standing still: the opening. It can't attack.
##   BACK OFF walks `backoff_px` straight away from the target.
##   WAIT     a short pause (`rest_min_s`..`rest_max_s`), then CHASE again.
##   HIT      in hitstun (only if its `hitstun_s` > 0: the fox has none,
##            so swipes never cancel a bite).
##   FLEE     at `flee_below` of its health it runs off the arena (fighter.gd
##            flee(), combat.gd lets it through the edge): the fight is won.

## The fighter's move for this frame (length <= 1), after updating its
## state. `c` is the fight (combat.gd), `rng` its seeded RandomNumberGenerator.
static func think(f, c, dt: float, rng: RandomNumberGenerator) -> Vector2:
	match str(f.stat("brain")):
		"fox":
			return _fox(f, c, dt, rng)
	return Vector2.ZERO


## Whoever hit `f` last if they're still in the fight, else the closest
## fighter of the other team that can fight back (not the dummy).
static func pick_target(f, c):
	var last = c.fighter(f.last_hit_by) if f.last_hit_by != "" else null
	if last != null and _fair_game(f, last, c):
		return last
	var best = null
	var best_d := INF
	for o in c.fighters():
		if not _fair_game(f, o, c):
			continue
		var d: float = f.pos.distance_squared_to(o.pos)
		if d < best_d:
			best_d = d
			best = o
	return best


static func _fair_game(f, o, c) -> bool:
	return o != f and c.is_enabled(o.id) and o.team != f.team and not o.is_out() and o.control != "none"


static func _fox(f, c, dt: float, rng: RandomNumberGenerator) -> Vector2:
	if f.is_out():
		if f.state == "flee":
			f.ai_state = "FLEE"
		return Vector2.ZERO
	f.ai_t += dt
	if f.state == "hitstun":
		f.ai_state = "HIT"
		return Vector2.ZERO
	var t = pick_target(f, c)
	f.target = t.id if t != null else ""
	# The swipe states drive WINDUP / BITE / RECOVER.
	match f.state:
		"windup":
			_go(f, "WINDUP")
			if t != null and f.state_t < f.fstat("windup_s") - f.fstat("aim_lock_s"):
				_aim_at(f, t.pos)
			return Vector2.ZERO
		"active":
			_go(f, "BITE")
			return Vector2.ZERO
		"recover":
			_go(f, "RECOVER")
			return Vector2.ZERO
	if t == null:
		_go(f, "IDLE")
		return Vector2.ZERO
	match f.ai_state:
		"RECOVER":
			# The bite's recovery just ended: step back.
			_go(f, "BACK OFF")
			return _back_off(f, t)
		"BACK OFF":
			var speed := maxf(1.0, f.fstat("backoff_speed"))
			if f.ai_t >= f.fstat("backoff_px") / speed:
				_go(f, "WAIT")
				f.ai_wait = rng.randf_range(f.fstat("rest_min_s"), maxf(f.fstat("rest_min_s"), f.fstat("rest_max_s")))
				_face(f, t.pos)
				return Vector2.ZERO
			return _back_off(f, t)
		"WAIT":
			_face(f, t.pos)
			if f.ai_t < f.ai_wait:
				return Vector2.ZERO
	# CHASE: walk up to striking range, then wind up.
	_go(f, "CHASE")
	var to: Vector2 = t.pos - f.pos
	if to.length() <= f.fstat("strike_range"):
		_aim_at(f, t.pos)
		if f.swipe():
			_go(f, "WINDUP")
		return Vector2.ZERO
	return to.normalized()


## Away from the target, at `backoff_speed` (as a share of its move speed),
## still facing it.
static func _back_off(f, t) -> Vector2:
	var away: Vector2 = f.pos - t.pos
	if away.length() < 0.01:
		away = Vector2(-f.facing, 0)
	var k := clampf(f.fstat("backoff_speed") / maxf(1.0, f.fstat("move_speed")), 0.0, 1.0)
	return away.normalized() * k


static func _go(f, s: String) -> void:
	if f.ai_state != s:
		f.ai_state = s
		f.ai_t = 0.0


static func _aim_at(f, p: Vector2) -> void:
	var d: Vector2 = p - f.pos
	if d.length() < 0.01:
		return
	f.aim = d.normalized()
	_face(f, p)


static func _face(f, p: Vector2) -> void:
	if absf(p.x - f.pos.x) > 0.5:
		f.facing = 1 if p.x > f.pos.x else -1


## After the fighter's own step: the label catches up with the swipe
## states, and backing off keeps facing the target
## (fighter.gd turns a walking fighter the way it walks).
static func after_step(f, c) -> void:
	# The label follows the swipe states the same frame they change.
	match f.state:
		"windup":
			_go(f, "WINDUP")
		"active":
			_go(f, "BITE")
		"recover":
			_go(f, "RECOVER")
	if f.ai_state in ["BACK OFF", "WAIT"] and f.target != "":
		var t = c.fighter(f.target)
		if t != null:
			_face(f, t.pos)
