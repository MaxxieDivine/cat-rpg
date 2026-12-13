extends RefCounted
## One fighter in the combat sandbox (scripts/core/combat.gd): Fern, Wick,
## the fox and the moss dummy all use this, with different numbers
## (data/combat.json "kinds"). Plain data, no Nodes. preload(), no class_name.
##
## States: "idle" / "move", "windup" -> "active" -> "recover" (a swipe; it
## only hurts during "active"), "dodge" (a hop with invulnerable frames),
## "hitstun" (hit: no control), "down" (0 health; not dead: the player
## backs off along `retreat_dir` for `retreat_s`, then lies low; an ally
## walks to the arena's edge the same way and sits out, Part C), "flee" (an
## AI fighter at `flee_below` of its health: it runs off the arena's edge,
## can't be hit, and is `gone` once out of sight; Part B).
##
## Specials (Part D, the player's: Fern), each paid for with a segment of
## the fight's shared gauge (combat.gd): "rake" (Raking claws: she stands
## still for `rake_s` while `rake_hits` strikes land ahead of her) and
## "pounce" (a leap of up to `pounce_range_px` at her foe over `pounce_s`,
## can't be hit in the air) -> "land" (the heavy hit on landing, then
## `pounce_recover_s` standing: her opening). A hit in "rake" or "land"
## puts her in hitstun like any other (the rake is cut short).
##
## The attack meter (Secret of Mana): empty after every swipe, full again
## after `meter_refill_s`. A swipe before it's full still lands, for less
## (`weak_damage` of the damage at an empty meter, rising to all of it along
## meter ^ `meter_curve`: steep enough that mashing does less per second
## than waiting for a full meter).

## Every tunable number, with its default (data/combat.json "defaults" and
## each kind override these; fighter_view.gd exports them all).
const STATS := {
	"max_health": 100,
	"move_speed": 70.0,
	"accel": 900.0,
	"decel": 1200.0,
	"footprint": [12, 5],
	"hurtbox": [22, 12],
	"swipe_damage": 10,
	"weak_damage": 0.2,
	"meter_curve": 2.0,
	"swipe_reach": 12.0,
	"swipe_radius": 10.0,
	"windup_s": 0.08,
	"active_s": 0.1,
	"recover_s": 0.18,
	"swipe_step_px": 3.0,
	"meter_refill_s": 0.9,
	"buffer_s": 0.2,
	"dodge_px": 34.0,
	"dodge_s": 0.28,
	"iframes_from_s": 0.0,
	"iframes_to_s": 0.2,
	"dodge_cooldown_s": 0.45,
	"dodge_height_px": 6.0,
	"knockback_px": 8.0,
	"knock_s": 0.12,
	"hitstun_s": 0.22,
	"invuln_s": 0.3,
	"flash_s": 0.12,
	"weight": 1.0,
	"immortal": false,
	"anchored": false,
	"home_speed": 20.0,
	# Part B, the AI (scripts/core/fighter_ai.gd). "brain": "" = none, "fox", "ally".
	"brain": "",
	"strike_range": 30.0,
	"aim_lock_s": 0.2,
	"lunge_px": 0.0,
	"backoff_px": 0.0,
	"backoff_speed": 50.0,
	"rest_min_s": 0.2,
	"rest_max_s": 0.6,
	"flee_below": 0.0,
	"flee_speed": 110.0,
	"retreat_s": 1.0,
	"retreat_speed": 24.0,
	# Part C, an ally ("brain": "ally": Wick). He stays `follow_px` behind the
	# player (moving again once `follow_slack_px` off), stands `spot_px` from
	# his foe on the far side from the player, swipes when within
	# `strike_range`, at most every `swipe_cooldown_s`, and each hit has
	# `interrupt_chance` of cutting a foe's wind-up short. At `low_health` of
	# his health he keeps `keep_away_px` from foes and stops attacking.
	"follow_px": 24.0,
	"follow_slack_px": 10.0,
	"spot_px": 22.0,
	"swipe_cooldown_s": 0.0,
	"interrupt_chance": 0.0,
	"low_health": 0.0,
	"keep_away_px": 64.0,
	# Part D, the special gauge (combat.gd) and the player's specials. Each
	# point of swipe damage this fighter lands fills `gauge_per_damage` of a
	# gauge segment (Fern the most, Wick a little; specials fill nothing).
	# `special_1` / `special_2`: the specials its actions cast ("rake",
	# "pounce", "" = none); each costs `special_cost` segments.
	"gauge_per_damage": 0.0,
	"special_1": "",
	"special_2": "",
	"special_cost": 1,
	# Raking claws: `rake_hits` strikes of `rake_damage` spread over
	# `rake_s`, each a circle `rake_reach` ahead, `rake_radius` wide,
	# pushing `rake_knock_px`. She stands still while it plays.
	"rake_s": 0.8,
	"rake_hits": 4,
	"rake_damage": 7,
	"rake_reach": 13.0,
	"rake_radius": 13.0,
	"rake_knock_px": 3.0,
	# Pounce: a leap of up to `pounce_range_px` at her foe (landing
	# `pounce_gap_px` short of its feet), `pounce_height_px` high over
	# `pounce_s`, can't be hit in the air; on landing a hit of
	# `pounce_damage` (a circle `pounce_radius` wide, `swipe_reach` ahead)
	# pushing `pounce_knock_px` that cuts a wind-up short, then
	# `pounce_recover_s` standing.
	"pounce_range_px": 80.0,
	"pounce_gap_px": 20.0,
	"pounce_s": 0.4,
	"pounce_height_px": 10.0,
	"pounce_damage": 24,
	"pounce_radius": 16.0,
	"pounce_knock_px": 16.0,
	"pounce_recover_s": 0.35,
}

## The specials there are (Part D); the names and cut-ins are in strings.json
## combat.special_<id>.
const SPECIALS := ["rake", "pounce"]

var id := ""
var kind := ""
## "cats" or "foes": swipes only hurt the other team.
var team := ""
## "player" (Fern: the actions move her), "ai" (Parts B / C), "none".
var control := "none"
## The art to draw (a cats.json cat, "dummy", or "box" until it has art).
var art := ""
var stats: Dictionary = {}

var home := Vector2.ZERO
var home_facing := 1
var pos := Vector2.ZERO
var vel := Vector2.ZERO
## The direction swipes go (8-way from the stick, never zero).
var aim := Vector2.RIGHT
## Which way the sprite looks: 1 right, -1 left.
var facing := 1
var health := 100
var state := "idle"
## Seconds spent in the current state.
var state_t := 0.0
## 0..1: how charged the next swipe is.
var meter := 1.0
## The meter when the swipe in progress started (its damage).
var swing_meter := 1.0
var dodge_dir := Vector2.ZERO
var dodge_cd := 0.0
## Invulnerable after a hit (seconds left).
var invuln_t := 0.0
var flash_t := 0.0
var knock_vel := Vector2.ZERO
var knock_t := 0.0
## Who this swipe already hit (one hit per target per swipe).
var hit_ids: Array[String] = []
## A swipe / dodge pressed during another action, tried again for
## `buffer_s` ("" = none).
var buffered := ""
var buffer_t := 0.0
## What an AI fighter is doing (the debug label shows it). Parts B / C.
var ai_state := ""
## The last fighter that hit this one (the fox's target choice, Part B).
var last_hit_by := ""
## The last fighter this one hit (the player's target, for her ally, Part C).
var last_hit := ""
## An ally's swipe cooldown (seconds left; fighter_ai.gd, Part C).
var ai_cd := 0.0
## The AI's target (a fighter id, "" = none) and its clock (fighter_ai.gd).
var target := ""
var ai_t := 0.0
## How long the AI waits before its next approach (rolled from the fight's
## seeded RNG).
var ai_wait := 0.0
## Where a down player backs off to / a fleeing fighter runs (unit vector).
var retreat_dir := Vector2.ZERO
## A fleeing fighter that ran off the arena: out of the fight.
var gone := false
## The special in progress ("rake" / "pounce", "" = none; Part D) and how
## many of its hits have been dealt (combat.gd deals them).
var special := ""
var special_n := 0
## A pounce's leap: where it started and where it lands.
var leap_from := Vector2.ZERO
var leap_to := Vector2.ZERO


func _init(spec: Dictionary = {}, kind_stats: Dictionary = {}) -> void:
	id = str(spec.get("id", ""))
	kind = str(spec.get("kind", id))
	team = str(spec.get("team", "foes"))
	control = str(spec.get("control", "none"))
	stats = STATS.duplicate(true)
	for k: String in kind_stats:
		if k != "art" and k != "_note":
			stats[k] = kind_stats[k]
	art = str(spec.get("art", kind_stats.get("art", "box")))
	home = _vec(spec.get("pos", [0, 0]))
	home_facing = 1 if int(spec.get("facing", 1)) >= 0 else -1
	ai_state = "IDLE" if control == "ai" else ""
	reset()


## Back to full health at its start, doing nothing.
func reset() -> void:
	pos = home
	vel = Vector2.ZERO
	facing = home_facing
	aim = Vector2(facing, 0)
	health = max_health()
	_enter("idle")
	meter = 1.0
	swing_meter = 1.0
	dodge_cd = 0.0
	invuln_t = 0.0
	flash_t = 0.0
	knock_vel = Vector2.ZERO
	knock_t = 0.0
	hit_ids.clear()
	buffered = ""
	buffer_t = 0.0
	last_hit_by = ""
	last_hit = ""
	ai_cd = 0.0
	target = ""
	ai_t = 0.0
	ai_wait = 0.0
	retreat_dir = Vector2.ZERO
	gone = false
	special = ""
	special_n = 0
	leap_from = Vector2.ZERO
	leap_to = Vector2.ZERO
	if control == "ai":
		ai_state = "IDLE"


func stat(n: String) -> Variant:
	return stats.get(n, STATS.get(n))


func fstat(n: String) -> float:
	return float(stat(n))


func max_health() -> int:
	return maxi(1, int(stat("max_health")))


func footprint() -> Vector2:
	return _vec(stat("footprint"))


## The fighter's body for hits: a box round its feet (world px).
func hurtbox() -> Rect2:
	var s := _vec(stat("hurtbox"))
	return Rect2(pos - Vector2(s.x / 2.0, s.y * 0.75), s)


## The swipe's reach: a circle ahead of the feet along `aim`.
func hit_center() -> Vector2:
	return pos + aim * fstat("swipe_reach")


func is_swiping() -> bool:
	return state in ["windup", "active", "recover"]


## Doing a special (Part D): raking, in a pounce's leap or landing.
func is_special() -> bool:
	return state in ["rake", "pounce", "land"]


## In the air (a dodge or a pounce): passes over others' feet.
func airborne() -> bool:
	return state == "dodge" or state == "pounce"


## The special an action casts: `slot` 1 or 2 ("" = none).
func special_for(slot: int) -> String:
	return str(stat("special_%d" % slot))


## Free to start a special now: standing, moving or in a swipe's recovery.
func can_special() -> bool:
	return not is_out() and (can_act() or state == "recover")


func is_down() -> bool:
	return state == "down"


## Down, fleeing or gone: out of the fight (no hits, not a target).
func is_out() -> bool:
	return state == "down" or state == "flee" or gone


## At or under its flee threshold (`flee_below` of its health; 0 = never).
func should_flee() -> bool:
	var below := fstat("flee_below")
	return below > 0.0 and float(health) <= float(max_health()) * below


## Can take a new order (swipe or dodge) now.
func can_act() -> bool:
	return state in ["idle", "move"]


func invulnerable() -> bool:
	return invuln_t > 0.0 or state == "pounce" or _dodge_iframes()


## In a dodge's invulnerable frames.
func _dodge_iframes() -> bool:
	return state == "dodge" and state_t >= fstat("iframes_from_s") and state_t < fstat("iframes_to_s")


## The damage scale of a swipe started with the meter at `m` (0..1).
func damage_scale(m: float) -> float:
	var weak := clampf(fstat("weak_damage"), 0.0, 1.0)
	return lerpf(weak, 1.0, pow(clampf(m, 0.0, 1.0), maxf(0.1, fstat("meter_curve"))))


## Damage of the swipe in progress (whole points, at least 1).
func swipe_damage() -> int:
	return maxi(1, roundi(fstat("swipe_damage") * damage_scale(swing_meter)))


func meter_full() -> bool:
	return meter >= 1.0


## Starts a swipe if free, else remembers it for `buffer_s`. True if it began.
func swipe() -> bool:
	if is_out() or state == "hitstun" or not _can_attack():
		return false
	if not can_act():
		buffered = "swipe"
		buffer_t = fstat("buffer_s")
		return false
	swing_meter = meter
	meter = 0.0
	hit_ids.clear()
	_enter("windup")
	return true


## Hops along `dir` (or back, away from `aim`, if it is zero). Works from a
## swipe's recovery too. True if it began.
func dodge(dir: Vector2) -> bool:
	if is_out() or state == "hitstun" or fstat("dodge_px") <= 0.0:
		return false
	if not (can_act() or state == "recover"):
		# Mid-swipe or mid-hop: try again as soon as it's over.
		buffered = "dodge"
		buffer_t = fstat("buffer_s")
		return false
	if dodge_cd > 0.0:
		return false
	dodge_dir = dir.normalized() if dir.length() > 0.01 else -aim
	if absf(dodge_dir.x) > 0.01 and dir.length() > 0.01:
		facing = 1 if dodge_dir.x > 0.0 else -1
	vel = Vector2.ZERO
	_enter("dodge")
	return true


## 0..1 height of the dodge hop (cosmetic: the sprite rises, the shadow
## stays).
func hop() -> float:
	if state != "dodge":
		return 0.0
	var k := clampf(state_t / maxf(0.01, fstat("dodge_s")), 0.0, 1.0)
	return sin(k * PI)


## How high off the ground the fighter is (world px, cosmetic): a dodge's
## hop or a pounce's leap.
func lift_px() -> float:
	if state == "pounce":
		var k := clampf(state_t / maxf(0.01, fstat("pounce_s")), 0.0, 1.0)
		return 4.0 * k * (1.0 - k) * fstat("pounce_height_px")
	return hop() * fstat("dodge_height_px")


## Starts the special `which` (Part D; combat.gd checks and spends the
## gauge first). A pounce leaps at `at` (a foe's feet; Vector2.INF = none:
## straight ahead), up to `pounce_range_px`, landing `pounce_gap_px` short
## and inside `bounds`, clear of `solids`. True if it began.
func start_special(which: String, at: Vector2 = Vector2.INF, bounds: Rect2 = Rect2(), solids: Array = []) -> bool:
	if not can_special() or not which in SPECIALS:
		return false
	buffered = ""
	buffer_t = 0.0
	vel = Vector2.ZERO
	special = which
	special_n = 0
	hit_ids.clear()
	if which == "rake":
		_enter("rake")
		return true
	# Pounce.
	var dir := aim
	var reach := fstat("pounce_range_px")
	if at != Vector2.INF and at.distance_to(pos) > 0.5:
		dir = (at - pos).normalized()
		reach = minf(reach, maxf(0.0, at.distance_to(pos) - fstat("pounce_gap_px")))
	aim = _eight(dir) if at == Vector2.INF else dir
	if absf(dir.x) > 0.01:
		facing = 1 if dir.x > 0.0 else -1
	leap_from = pos
	leap_to = _landing(pos, pos + dir * reach, bounds, solids)
	_enter("pounce")
	return true


## The farthest point on the way from `from` to `to` where the feet fit
## inside `bounds` (if any) and clear of `solids` (as hunting's pounce).
func _landing(from: Vector2, to: Vector2, bounds: Rect2, solids: Array) -> Vector2:
	var fp := footprint()
	for i in range(10, -1, -1):
		var p := from.lerp(to, i / 10.0)
		var r := Rect2(p.x - fp.x / 2.0, p.y - fp.y, fp.x, fp.y)
		if bounds.has_area() and not bounds.encloses(r):
			continue
		if solids.any(func(s: Rect2) -> bool: return s.intersects(r)):
			continue
		return p
	return from


## Seconds between two of the rake's strikes, and when strike `i` lands.
func rake_interval() -> float:
	return fstat("rake_s") / maxf(1.0, fstat("rake_hits"))


func rake_strike_at(i: int) -> float:
	return (float(i) + 0.5) * rake_interval()


## The rake's strikes due by now (combat.gd deals each once).
func rake_due() -> int:
	if state != "rake":
		return 0
	var n := int(stat("rake_hits"))
	var due := 0
	for i in n:
		if state_t >= rake_strike_at(i):
			due = i + 1
	return due


## Where the special's hits land (a circle ahead along `aim`).
func special_center() -> Vector2:
	if special == "rake":
		return pos + aim * fstat("rake_reach")
	return pos + aim * fstat("swipe_reach")


## Takes a hit of `damage` pushed along `dir` from `by`. Returns false if
## invulnerable (no hit). An immortal fighter (the dummy) is back to full
## when it would reach 0.
## `pierce` (a special's strikes): ignores the brief invulnerability after
## a hit (not a dodge's), so every strike of a rake lands.
func take_hit(damage: int, dir: Vector2, by: String, knock_px: float = -1.0, pierce: bool = false) -> bool:
	if is_out() or _dodge_iframes() or state == "pounce":
		return false
	if invuln_t > 0.0 and not pierce:
		return false
	health -= damage
	last_hit_by = by
	if is_special():
		special = ""
	flash_t = fstat("flash_s")
	invuln_t = fstat("invuln_s")
	var knock_s := maxf(0.01, fstat("knock_s"))
	var weight := maxf(0.1, fstat("weight"))
	var push := fstat("knockback_px") if knock_px < 0.0 else knock_px
	knock_vel = dir.normalized() * push / knock_s / weight
	knock_t = knock_s
	buffered = ""
	if health <= 0:
		if bool(stat("immortal")):
			health = max_health()
		else:
			health = 0
			if should_flee():
				flee(dir)
			else:
				_enter("down")
			return true
	if should_flee():
		flee(dir)
		return true
	if fstat("hitstun_s") > 0.0 and control != "none":
		_enter("hitstun")
	return true


## Cuts a wind-up short: straight into the recovery (an ally's lucky hit,
## Part C). True if there was a wind-up to cut.
func interrupt() -> bool:
	if state != "windup":
		return false
	_enter("recover")
	return true


## Runs: out of the fight, off the arena (combat.gd picks the way and
## drops the edges for it). `away` = the hit that did it.
func flee(away: Vector2) -> void:
	retreat_dir = away.normalized() if away.length() > 0.01 else Vector2(-facing, 0)
	buffered = ""
	vel = Vector2.ZERO
	if control == "ai":
		ai_state = "FLEE"
	_enter("flee")


## Moves the clocks on by `dt`; `move` is the wanted direction (length <= 1).
## Returns the velocity to move by this frame (combat.gd does the moving and
## colliding). Events go in `events`.
func step(dt: float, move: Vector2, events: Array[Dictionary]) -> Vector2:
	state_t += dt
	dodge_cd = maxf(0.0, dodge_cd - dt)
	invuln_t = maxf(0.0, invuln_t - dt)
	flash_t = maxf(0.0, flash_t - dt)
	var refill := fstat("meter_refill_s")
	if not is_swiping() or state == "recover":
		meter = 1.0 if refill <= 0.0 else minf(1.0, meter + dt / refill)
	if buffer_t > 0.0:
		buffer_t -= dt
		if buffer_t <= 0.0:
			buffered = ""
	if move.length() > 1.0:
		move = move.normalized()
	if state == "active" and fstat("lunge_px") > 0.0:
		# The bite: a lunge along `aim` over the active frames.
		var lunge := aim * fstat("lunge_px") / maxf(0.01, fstat("active_s"))
		if state_t >= fstat("active_s"):
			_enter("recover")
			return _knock(dt)
		return lunge + _knock(dt)

	var want := Vector2.ZERO
	match state:
		"idle", "move":
			want = move * fstat("move_speed")
			if move.length() > 0.01:
				aim = _eight(move)
				if absf(move.x) > 0.01:
					facing = 1 if move.x > 0.0 else -1
			_enter_soft("move" if move.length() > 0.01 else "idle")
		"windup":
			if state_t >= fstat("windup_s"):
				_enter("active")
				events.append({"type": "swipe", "id": id, "full": swing_meter >= 1.0})
		"active":
			if state_t >= fstat("active_s"):
				_enter("recover")
		"recover":
			if state_t >= fstat("recover_s"):
				_enter("idle")
		"dodge":
			var total := maxf(0.01, fstat("dodge_s"))
			if state_t >= total:
				dodge_cd = fstat("dodge_cooldown_s")
				_enter("idle")
			else:
				# Fast off the mark, easing out: the whole path is dodge_px.
				var k := state_t / total
				return dodge_dir * fstat("dodge_px") * 2.0 * (1.0 - k) / total + _knock(dt)
		"hitstun":
			if state_t >= fstat("hitstun_s"):
				_enter("idle")
		"rake":
			# Standing still while the strikes land (combat.gd deals them).
			vel = Vector2.ZERO
			if state_t >= fstat("rake_s"):
				special = ""
				_enter("idle")
			return _knock(dt)
		"pounce":
			var total_p := maxf(0.01, fstat("pounce_s"))
			if state_t >= total_p:
				# Lands: combat.gd deals the hit, then she recovers.
				_enter("land")
				events.append({"type": "land", "id": id, "pos": leap_to})
				return (leap_to - pos) / maxf(dt, 0.001)
			return (leap_to - leap_from) / total_p
		"land":
			vel = Vector2.ZERO
			if state_t >= fstat("pounce_recover_s"):
				special = ""
				_enter("idle")
			return _knock(dt)
		"down":
			# Backs off a few steps (the player), then lies low.
			if retreat_dir != Vector2.ZERO and state_t < fstat("retreat_s"):
				return retreat_dir * fstat("retreat_speed") + _knock(dt)
			return _knock(dt)
		"flee":
			if absf(retreat_dir.x) > 0.01:
				facing = 1 if retreat_dir.x > 0.0 else -1
			return retreat_dir * fstat("flee_speed")
	var rate := fstat("accel") if want.length() > 0.0 else fstat("decel")
	vel = vel.move_toward(want, rate * dt)
	var out := vel
	if state == "active" and state_t <= dt + 0.0001:
		# A small step into the swipe.
		out += aim * fstat("swipe_step_px") / maxf(dt, 0.001)
	if bool(stat("anchored")) and knock_t <= 0.0 and state != "dodge":
		# Springs back to its spot (the dummy).
		var back := home - pos
		out = back.limit_length(fstat("home_speed") * dt) / maxf(dt, 0.001) if back.length() > 0.25 else Vector2.ZERO
	out += _knock(dt)
	if can_act() and buffered != "":
		var b := buffered
		buffered = ""
		buffer_t = 0.0
		if b == "swipe":
			swipe()
		elif b == "dodge":
			dodge(move)
	return out


func _knock(dt: float) -> Vector2:
	if knock_t <= 0.0:
		return Vector2.ZERO
	knock_t -= dt
	var v := knock_vel
	if knock_t <= 0.0:
		knock_vel = Vector2.ZERO
	return v


func _can_attack() -> bool:
	return fstat("swipe_damage") > 0.0 or fstat("swipe_reach") > 0.0


func _enter(s: String) -> void:
	state = s
	state_t = 0.0


## Idle <-> move without restarting the clock's meaning.
func _enter_soft(s: String) -> void:
	if state != s:
		state = s


## The nearest of the eight directions.
static func _eight(v: Vector2) -> Vector2:
	var a := snappedf(v.angle(), PI / 4.0)
	return Vector2.from_angle(a)


static func _vec(a: Variant) -> Vector2:
	return Vector2(float(a[0]), float(a[1])) if a is Array and a.size() >= 2 else Vector2.ZERO
