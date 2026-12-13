extends Node2D
## Draws one fighter of the combat sandbox (scripts/core/fighter.gd), y-sorted
## with the arena's bushes and rocks (its origin is the fighter's feet).
## Shows state only: the cat's animation (walk / run by distance, a lunge
## frame while swiping, the stretched run frame mid-dodge with the sprite
## lifted off its shadow), claw marks during a swipe's active frames, a
## white flash when hit, a see-through body while a dodge can't be hit, and
## the attack meter under the player's feet while it refills.
## Art: a cats.json cat (Fern, Wick, the fox: a placeholder recolour of
## Fern's sheets), "dummy" (the moss dummy, drawn here from the palette:
## gray-box art) or "box" (a placeholder block).
##
## The fox (Part B): its wind-up is the tell, low in the crouch of its
## stretch sheet, and for the last `aim_lock_s` (when the bite's aim is set)
## it shakes a whole pixel side to side; the bite is the stretched run frame
## with the claw marks as teeth; the recovery stands flat-footed; backing
## off walks backwards facing its target; fleeing runs. A downed player
## walks backwards while she backs off, then lies low. A fleeing fighter
## that is `gone` is hidden.
##
## Specials (Part D): Raking claws swaps between two run frames on every
## strike with a bigger set of claw marks each time; Pounce holds the
## stretched run frame, lifted `pounce_height_px` at the top of the leap and
## see-through (it can't be hit), and lands on the flat-footed frame with a
## wide claw mark.
##
## Inspector: every number in fighter.gd STATS shows under "Fighter stats"
## (remote Inspector: Game > ... > Sorted > Fighter_<id>); changing one
## changes the fighter at once.

const CatAnim := preload("res://scripts/view/cat_anim.gd")
const Fighter := preload("res://scripts/core/fighter.gd")
const AssetCatalog := preload("res://scripts/core/asset_catalog.gd")
const JsonData := preload("res://scripts/core/json_data.gd")

var fighter
var cat: CatAnim
var shadow: Sprite2D
var body: Node2D
var fx: Node2D
## The player's fighter shows its meter under its feet.
var show_meter := false
var _pal: Dictionary = {}
var _dist := 0.0


func setup(f, palette: Dictionary) -> void:
	fighter = f
	_pal = palette
	name = "Fighter_" + str(f.id)
	shadow = Sprite2D.new()
	shadow.name = "Shadow"
	shadow.texture = AssetCatalog.texture("shadow.s")
	shadow.centered = false
	shadow.offset = -(shadow.texture.get_size() / 2.0).floor()
	add_child(shadow)
	body = Node2D.new()
	body.name = "Body"
	add_child(body)
	if CatAnim.has_cat(f.art):
		cat = CatAnim.new()
		cat.name = "Cat"
		body.add_child(cat)
		cat.setup(f.art)
	else:
		body.draw.connect(_draw_block)
	fx = Node2D.new()
	fx.name = "Claws"
	fx.draw.connect(_draw_fx)
	add_child(fx)
	sync(0.0)


func sync(dt: float) -> void:
	var f = fighter
	position = f.pos.round()
	var lift := roundf(f.lift_px())
	body.position = Vector2(shake(), -lift)
	visible = not f.gone
	var flash: bool = f.flash_t > 0.0
	var see_through: bool = (f.state == "dodge" and f.invulnerable()) or f.state == "pounce"
	body.modulate = Color(3.0, 3.0, 3.0) if flash else Color(1, 1, 1, 0.55 if see_through else 1.0)
	_dist += (f.vel.length() if f.state not in ["down", "flee"] else _speed(f)) * dt
	if cat != null:
		cat.flip_h = f.facing < 0
		match f.state:
			"dodge":
				cat.hold("run", 2)
			"windup":
				if f.fstat("lunge_px") > 0.0 and cat.has_anim("stretch"):
					# The bite's tell: crouched low, ready to spring.
					cat.hold("stretch", 2)
				else:
					cat.hold("run", 0)
			"flee":
				cat.show_stride("run", _dist)
			"active":
				cat.hold("run", 2)
			"recover":
				cat.hold("run", 1)
			"hitstun":
				cat.hold("idle", 0)
			"rake":
				cat.hold("run", 2 if f.special_n % 2 == 1 else 1)
			"pounce":
				cat.hold("run", 2)
			"land":
				cat.hold("run", 1)
			"down":
				if _speed(f) > 0.0:
					# Backing off: walking backwards, still facing the foe.
					cat.flip_h = f.retreat_dir.x > 0.0
					cat.show_stride("walk", _dist)
				else:
					cat.hold("stretch" if cat.has_anim("stretch") else cat.rest, 2)
			_:
				if f.vel.length() >= 4.0:
					cat.show_stride("walk", _dist)
				else:
					cat.play(cat.rest)
					cat.step(dt)
	else:
		body.queue_redraw()
	fx.queue_redraw()


## How fast a fighter that combat.gd moves without `vel` (backing off,
## fleeing) is going, for its stride.
static func _speed(f) -> float:
	if f.state == "flee":
		return f.fstat("flee_speed")
	if f.state == "down" and f.retreat_dir != Vector2.ZERO and f.state_t < f.fstat("retreat_s"):
		return f.fstat("retreat_speed")
	return 0.0


## The tell's shake: a whole pixel side to side (every 0.05 s) for the last
## `aim_lock_s` of a bite's wind-up; 0 otherwise.
func shake() -> float:
	var f = fighter
	if f == null or f.state != "windup" or f.fstat("lunge_px") <= 0.0:
		return 0.0
	if f.state_t < f.fstat("windup_s") - f.fstat("aim_lock_s"):
		return 0.0
	return 1.0 if int(f.state_t / 0.05) % 2 == 0 else -1.0


func _color(key: String, i: int = -1, fallback: String = "#ff00ff") -> Color:
	var v: Variant = _pal.get(key, fallback)
	if v is Array:
		v = v[clampi(i, 0, v.size() - 1)] if i >= 0 else v[v.size() / 2]
	return Color(str(v))


## The moss dummy: a bark post with a cross-bar, wrapped in moss. Or a
## placeholder block for a fighter with no art yet.
func _draw_block() -> void:
	var f = fighter
	var ink := _color("ink")
	if f.art == "dummy":
		var bark: Array = [_color("bark", 0), _color("bark", 1), _color("bark", 2)]
		var leaf: Array = [_color("leaf", 0), _color("leaf", 1), _color("leaf", 2), _color("leaf", 3), _color("leaf", 4)]
		# Post and cross-bar.
		body.draw_rect(Rect2(-3, -26, 6, 26), ink)
		body.draw_rect(Rect2(-2, -25, 4, 25), bark[1])
		body.draw_rect(Rect2(-2, -25, 1, 25), bark[2])
		body.draw_rect(Rect2(-10, -19, 20, 4), ink)
		body.draw_rect(Rect2(-9, -18, 18, 2), bark[1])
		body.draw_rect(Rect2(-9, -18, 18, 1), bark[2])
		# Moss: a fat bundle on the post, a cap on top, tufts at the foot.
		body.draw_rect(Rect2(-7, -15, 14, 12), ink)
		body.draw_rect(Rect2(-6, -16, 12, 14), ink)
		body.draw_rect(Rect2(-6, -15, 12, 12), leaf[2])
		body.draw_rect(Rect2(-5, -15, 5, 5), leaf[3])
		body.draw_rect(Rect2(-4, -14, 2, 2), leaf[4])
		body.draw_rect(Rect2(1, -7, 5, 4), leaf[1])
		body.draw_rect(Rect2(-5, -6, 2, 2), leaf[1])
		body.draw_rect(Rect2(-4, -30, 8, 5), ink)
		body.draw_rect(Rect2(-3, -29, 6, 3), leaf[3])
		body.draw_rect(Rect2(-2, -29, 2, 1), leaf[4])
		body.draw_rect(Rect2(-7, -2, 4, 2), leaf[1])
		body.draw_rect(Rect2(3, -2, 5, 2), leaf[0])
		return
	var hb: Rect2 = Rect2(-f.hurtbox().size.x / 2.0, -f.hurtbox().size.y * 1.5, f.hurtbox().size.x, f.hurtbox().size.y * 1.5)
	body.draw_rect(hb.grow(1), ink)
	body.draw_rect(hb, Color("#c8733a") if f.kind == "fox" else _color("stone", 1))
	body.draw_rect(Rect2(hb.position + Vector2(f.facing * 4 + hb.size.x / 2.0 - 1, 2), Vector2(2, 2)), ink)


## Claw marks over the swipe's reach while it can hurt (and a moment
## after), and the attack meter under the player's feet.
func _draw_fx() -> void:
	var f = fighter
	var paper := Color(str(_pal.get("ui", {}).get("paper", "#f6eedb")))
	if f.state == "active" or (f.state == "recover" and f.state_t < 0.05):
		var c: Vector2 = (f.hit_center() - f.pos).round() + Vector2(0, -6)
		var along: Vector2 = f.aim.orthogonal()
		var k: float = clampf(f.state_t / maxf(0.01, f.fstat("active_s")), 0.0, 1.0) if f.state == "active" else 1.0
		var half: float = maxf(3.0, f.fstat("swipe_radius") * 0.8)
		var col := paper if f.swing_meter >= 1.0 else Color(paper, 0.6)
		for i in 3:
			var off: Vector2 = f.aim * float(i - 1) * 3.0
			var a: Vector2 = (c + off - along * half).round()
			var b: Vector2 = (c + off + along * half * (2.0 * k - 1.0)).round()
			fx.draw_line(a, b, col, 1.0, false)
	_draw_special_fx(paper)
	if show_meter and not f.meter_full() and not f.is_down():
		var w := 16.0
		var y := 3.0
		fx.draw_rect(Rect2(-w / 2.0 - 1.0, y - 1.0, w + 2.0, 4.0), _color("ink"))
		fx.draw_rect(Rect2(-w / 2.0, y, w, 2.0), Color(str(_pal.get("ui", {}).get("bar_back", "#3a3446"))))
		fx.draw_rect(Rect2(-w / 2.0, y, floorf(w * f.meter), 2.0), Color(str(_pal.get("butterfly", ["#f6d25a"])[0])))


## The specials' claw marks: a big set for each of the rake's strikes (for
## a moment after it lands) and a wide one where a pounce lands.
func _draw_special_fx(paper: Color) -> void:
	var f = fighter
	var since := -1.0
	var r := 0.0
	if f.state == "rake" and f.special_n > 0:
		since = f.state_t - f.rake_strike_at(f.special_n - 1)
		r = f.fstat("rake_radius")
	elif f.state == "land":
		since = f.state_t
		r = f.fstat("pounce_radius")
	if since < 0.0 or since > 0.1:
		return
	var c: Vector2 = (f.special_center() - f.pos).round() + Vector2(0, -6)
	var along: Vector2 = f.aim.orthogonal()
	# Alternate strikes slash the other way.
	var tilt := 1.0 if f.special_n % 2 == 1 or f.state == "land" else -1.0
	for i in 4:
		var off: Vector2 = f.aim * float(i - 1.5) * 3.0
		var a: Vector2 = (c + off - along * r * 0.9 + f.aim * tilt * 3.0).round()
		var b: Vector2 = (c + off + along * r * 0.9 - f.aim * tilt * 3.0).round()
		fx.draw_line(a, b, paper, 1.0, false)


# --- Inspector: the fighter's numbers ("Fighter stats").


func _get_property_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"name": "Fighter stats", "type": TYPE_NIL, "usage": PROPERTY_USAGE_CATEGORY}]
	for k: String in Fighter.STATS:
		var d: Variant = Fighter.STATS[k]
		var t := TYPE_FLOAT
		if d is String:
			t = TYPE_STRING
		elif d is bool:
			t = TYPE_BOOL
		elif d is int:
			t = TYPE_INT
		elif d is Array:
			t = TYPE_VECTOR2
		out.append({"name": k, "type": t, "usage": PROPERTY_USAGE_DEFAULT})
	return out


func _get(property: StringName) -> Variant:
	var k := str(property)
	if fighter == null or not Fighter.STATS.has(k):
		return null
	var v: Variant = fighter.stat(k)
	if Fighter.STATS[k] is String:
		return str(v)
	if Fighter.STATS[k] is Array:
		return Vector2(float(v[0]), float(v[1]))
	if Fighter.STATS[k] is bool:
		return bool(v)
	if Fighter.STATS[k] is int:
		return int(v)
	return float(v)


func _set(property: StringName, value: Variant) -> bool:
	var k := str(property)
	if fighter == null or not Fighter.STATS.has(k):
		return false
	if value is Vector2:
		value = [value.x, value.y]
	fighter.stats[k] = value
	if k == "max_health":
		fighter.health = mini(fighter.health, fighter.max_health())
	return true
