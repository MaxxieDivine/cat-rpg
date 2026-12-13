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
## Once the fight is over (the player backed off) it leaves everyone be.
##
## The ally ("brain": "ally": Wick, Part C), on the player's team:
##   FOLLOW   no foe to fight (or the fight is over): he stays `follow_px`
##            behind the player, moving again once `follow_slack_px` off.
##   ENGAGE   goes after the player's target (the foe she hit last) if it's
##            still in the fight, else the closest foe that fights back (never
##            the dummy). He heads for a spot `spot_px` from it on the far
##            side from the player, steering round her and the foe, and
##            swipes when within `strike_range` with a full meter, at most
##            every `swipe_cooldown_s`. Each hit has `interrupt_chance` of
##            cutting the foe's wind-up short (combat.gd).
##   SWIPE    his swipe (weak: Wick's `swipe_damage` is tiny).
##   BACK OFF at `low_health` of his health: keeps `keep_away_px` from the
##            foe and never attacks.
##   HIT      in hitstun.
##   SIT OUT  at 0 health: down, not dead. He walks to the nearest edge of
##            the arena away from the foes (`retreat_s` at `retreat_speed`)
##            and sits out the rest of the fight. The fight goes on.

## The fighter's move for this frame (length <= 1), after updating its
## state. `c` is the fight (combat.gd), `rng` its seeded RandomNumberGenerator.
static func think(f, c, dt: float, rng: RandomNumberGenerator) -> Vector2:
	match str(f.stat("brain")):
		"fox":
			return _fox(f, c, dt, rng)
		"ally":
			return _ally(f, c, dt)
	return Vector2.ZERO


## Whoever hit `f` last if they're still in the fight, else the closest
## fighter of the other team that can fight back (not the dummy).
static func pick_target(f, c):
	var last = c.fighter(f.last_hit_by) if f.last_hit_by != "" else null
	if last != null and _fair_game(f, last, c):
		return last
	return _closest(f, c)


## The player's target (the foe she hit last) if still in the fight, else
## the closest foe that can fight back: who an ally goes after.
static func ally_target(f, c):
	var lead = c.player()
	var hers = c.fighter(lead.last_hit) if lead != null and lead.last_hit != "" else null
	if hers != null and _fair_game(f, hers, c):
		return hers
	return _closest(f, c)


static func _closest(f, c):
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
	var t = null if c.is_over() else pick_target(f, c)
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


static func _ally(f, c, dt: float) -> Vector2:
	f.ai_cd = maxf(0.0, f.ai_cd - dt)
	var lead = c.player()
	if f.is_out():
		if f.is_down() and f.ai_state != "SIT OUT":
			# Just went down: off to the edge, away from the foes.
			f.ai_state = "SIT OUT"
			f.ai_t = 0.0
			f.target = ""
			f.retreat_dir = _sit_out_dir(f, c)
		return Vector2.ZERO
	f.ai_t += dt
	if f.state == "hitstun":
		_go(f, "HIT")
		return Vector2.ZERO
	if f.is_swiping():
		_go(f, "SWIPE")
		return Vector2.ZERO
	var foe = null if c.is_over() else ally_target(f, c)
	f.target = foe.id if foe != null else ""
	if foe == null:
		return _follow(f, lead)
	if f.fstat("low_health") > 0.0 and float(f.health) <= float(f.max_health()) * f.fstat("low_health"):
		_go(f, "BACK OFF")
		return _keep_away(f, foe, c)
	_go(f, "ENGAGE")
	var to: Vector2 = foe.pos - f.pos
	if to.length() <= f.fstat("strike_range") and f.ai_cd <= 0.0 and f.meter_full() and f.can_act():
		_aim_at(f, foe.pos)
		if f.swipe():
			f.ai_cd = f.fstat("swipe_cooldown_s")
			_go(f, "SWIPE")
			return Vector2.ZERO
	var spot := _flank_spot(f, foe, lead, c)
	var d: Vector2 = spot - f.pos
	if d.length() < 2.0:
		return _make_room(f, lead, Vector2.ZERO)
	var mv := _steer(f, d, [lead, foe]) * clampf(d.length() / 10.0, 0.4, 1.0)
	return _make_room(f, lead, mv)


## FOLLOW: `follow_px` behind the player (the way she isn't facing), a
## little lower so they don't line up; moves only once `follow_slack_px`
## off, then all the way.
static func _follow(f, lead) -> Vector2:
	_go(f, "FOLLOW")
	if lead == null:
		return Vector2.ZERO
	var spot: Vector2 = lead.pos + Vector2(-lead.facing * f.fstat("follow_px"), 6.0)
	var d: Vector2 = spot - f.pos
	var walking: bool = f.state == "move"
	if d.length() < 2.0 or (not walking and d.length() <= f.fstat("follow_slack_px")):
		return _make_room(f, lead, Vector2.ZERO)
	var mv := _steer(f, d, [lead]) * clampf(d.length() / 12.0, 0.35, 1.0)
	return _make_room(f, lead, mv)


## Where an ally stands to fight `foe`: `spot_px` from it, on the far side
## from the player (his own side if she's on top of it), turned up to 90
## degrees if the far side is off the arena or in a bush.
static func _flank_spot(f, foe, lead, c) -> Vector2:
	var away: Vector2 = foe.pos - lead.pos if lead != null else Vector2.ZERO
	if away.length() < 1.0:
		away = f.pos - foe.pos
	if away.length() < 0.01:
		away = Vector2(-foe.facing, 0)
	away = away.normalized()
	var r: float = f.fstat("spot_px")
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var p: Vector2 = foe.pos + away.rotated(turn * PI / 3.0) * r
		if _standable(f, p, c):
			return p
	return foe.pos + away * r


## Inside the arena (room for his feet) and clear of the bushes and rocks.
static func _standable(f, p: Vector2, c) -> bool:
	var fp: Vector2 = f.footprint()
	var inner := Rect2(c.bounds.position + Vector2(fp.x / 2.0 + 2.0, fp.y + 2.0), c.bounds.size - Vector2(fp.x + 4.0, fp.y + 4.0))
	if not inner.has_point(p):
		return false
	var feet: Rect2 = c.feet_rect(p, fp).grow(2.0)
	for s: Rect2 in c.solids:
		if s.intersects(feet):
			return false
	return true


## The way towards `want`, bent round anyone in `avoid` standing in the way
## (so Wick never walks into Fern or through the fox). Length 1.
static func _steer(f, want: Vector2, avoid: Array) -> Vector2:
	var dir := want.normalized()
	for o in avoid:
		if o == null or o == f or o.is_out():
			continue
		var rel: Vector2 = o.pos - f.pos
		var ahead := rel.dot(dir)
		if ahead <= 0.0 or ahead > want.length() + 4.0:
			continue
		var r: float = (f.footprint().x + o.footprint().x) / 2.0 + 8.0
		var side: Vector2 = rel - dir * ahead
		if side.length() >= r or rel.length() > r * 2.5:
			continue
		var perp := Vector2(-dir.y, dir.x)
		if perp.dot(side) > 0.0:
			perp = -perp
		dir = (dir + perp * (1.5 - side.length() / r)).normalized()
	return dir


## Steps aside when the player is right on top of him, so she never has to
## push past.
static func _make_room(f, lead, mv: Vector2) -> Vector2:
	if lead == null or lead.is_out():
		return mv
	var rel: Vector2 = f.pos - lead.pos
	var room: float = (f.footprint().x + lead.footprint().x) / 2.0 + 6.0
	if rel.length() >= room:
		return mv
	var push := rel.normalized() if rel.length() > 0.01 else Vector2(0, 1)
	return (mv + push * (1.0 - rel.length() / room) * 1.5).limit_length(1.0)


## BACK OFF: away from the foe until `keep_away_px` off, bending along the
## arena's edge instead of walking into it; then stands, watching it.
static func _keep_away(f, foe, c) -> Vector2:
	var away: Vector2 = f.pos - foe.pos
	if away.length() >= f.fstat("keep_away_px"):
		return Vector2.ZERO
	if away.length() < 0.01:
		away = Vector2(-foe.facing, 0)
	var best := Vector2.ZERO
	var best_d := -INF
	for turn: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2]:
		var dir: Vector2 = away.normalized().rotated(turn)
		var p: Vector2 = f.pos + dir * 16.0
		if not _standable(f, p, c):
			continue
		var dist := p.distance_to(foe.pos)
		if dist > best_d + 2.0:
			best_d = dist
			best = dir
	return best


## Where a downed ally walks to sit out: the nearest edge of the arena,
## not one towards the foes.
static func _sit_out_dir(f, c) -> Vector2:
	var from_foes := Vector2.ZERO
	for o in c.fighters():
		if o.team != f.team and o.control == "ai" and not o.is_out():
			var a: Vector2 = f.pos - o.pos
			if a.length() > 0.01:
				from_foes += a.normalized()
	var to_edge := {
		Vector2.LEFT: f.pos.x - c.bounds.position.x,
		Vector2.RIGHT: c.bounds.end.x - f.pos.x,
		Vector2.UP: f.pos.y - c.bounds.position.y,
		Vector2.DOWN: c.bounds.end.y - f.pos.y,
	}
	var best := Vector2.LEFT
	var best_score := INF
	for d: Vector2 in to_edge:
		var score: float = to_edge[d] - d.dot(from_foes.normalized()) * 80.0
		if score < best_score:
			best_score = score
			best = d
	return best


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
	if str(f.stat("brain")) == "ally":
		_ally_after_step(f, c)
		return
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


## An ally after his step: SWIPE the frame a swipe starts, and standing
## still (or backing off) he faces the foe, or the way the player faces.
static func _ally_after_step(f, c) -> void:
	if f.is_out():
		return
	if f.is_swiping():
		_go(f, "SWIPE")
		return
	var t = c.fighter(f.target) if f.target != "" else null
	if f.ai_state == "BACK OFF" and t != null:
		_face(f, t.pos)
	elif f.vel.length() < 4.0:
		if f.ai_state == "ENGAGE" and t != null:
			_face(f, t.pos)
		elif f.ai_state == "FOLLOW" and c.player() != null:
			f.facing = c.player().facing
