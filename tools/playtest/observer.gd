extends RefCounted
## Watches the running game while the bot plays and keeps the numbers the
## report is made of: control taken, dialogue lines and how long they held
## Fern, walk-and-talk bubbles, followers' places in line, area changes,
## needs and script time. It only reads the game; it never changes it.

var cfg: Dictionary
var g: Control  # the game screen (scripts/view/game.gd)
var app: Control

var t := 0.0  # play time (game seconds) since the run started
var area := ""
var events: Array[Dictionary] = []

# Control taken (cutscene, conversation, fade, Name Editor).
var locked := false
var _lock_start := 0.0
var _lock_had_text := false
var locks: Array[Dictionary] = []

# Conversations / cutscenes.
var scenes: Array[Dictionary] = []
var _scene: Dictionary = {}
var _line: Dictionary = {}

# Speech bubbles.
var bubbles: Array[Dictionary] = []
var _bubble: Dictionary = {}
var _pending := 0  # bubble lines still to come (while a talk runs)

# Followers, per area: id -> {max_lag, lag_s, worst_s, worst_at, offscreen_s, stalled_s}.
var follow: Dictionary = {}
var _lag_run: Dictionary = {}
# Cats standing on top of each other, per area: {max_cats, s, worst_s}.
var heaps: Dictionary = {}
var _heap_run := 0.0

# Area changes.
var transitions: Array[Dictionary] = []
var _fade: Dictionary = {}
var areas_seen: Array[String] = []
var talks_missed: Array[Dictionary] = []

var needs_start := Vector2i.ZERO
var needs_end := Vector2i.ZERO
var logic_ms_max := 0.0
var _logic_sum := 0.0
var _logic_n := 0
var free_s := 0.0
var walked_px := 0.0
var _last_pos := Vector2.INF
var shots_wanted: Array[String] = []


func _init(config: Dictionary, game: Control, app_: Control) -> void:
	cfg = config
	g = game
	app = app_
	area = str(g.world.id)
	areas_seen.append(area)
	needs_start = Vector2i(Needs.hunger(), Needs.thirst())


func body() -> float:
	return float(cfg.get("body_px", 23))


func note(kind: String, text: String, extra: Dictionary = {}) -> void:
	var ev := {"t": snappedf(t, 0.1), "area": area, "kind": kind, "text": text}
	ev.merge(extra)
	events.append(ev)


func is_locked() -> bool:
	return g.travel.busy() or g.in_cutscene() or g.is_talking() or g.naming()


func sample(dt: float) -> void:
	t += dt
	var w = g.world
	# Area changes and the fade between.
	var fading: bool = g.travel.busy()
	if fading and _fade.is_empty():
		_fade = {"from": area, "t": t, "followers": w.followers().size(), "missed": _open_talks(), "walking": _walking_npcs(), "pending": _pending}
		# A line may carry on after the fade (the game decides): the bubble
		# record stays open and is judged when the fade is over.
		if not _bubble.is_empty():
			_bubble["left"] = area
	if str(w.id) != area:
		area = str(w.id)
		if not areas_seen.has(area):
			areas_seen.append(area)
		_last_pos = Vector2.INF
	if not fading and not _fade.is_empty():
		var tr := {"from": _fade["from"], "to": area, "t": snappedf(_fade["t"], 0.1), "fade_s": snappedf(t - _fade["t"], 0.1), "followers_before": _fade["followers"], "followers_after": w.followers().size()}
		transitions.append(tr)
		note("area", "%s -> %s (fade %.1f s)" % [tr["from"], area, tr["fade_s"]])
		var gone := "Fern left %s" % str(tr["from"]).replace("_", " ")
		var b = g.get("bubbles")
		var still: bool = b != null and b.showing() and not _bubble.is_empty() and _bubble["text"] == b.text()
		if not _bubble.is_empty() and not still:
			_end_bubble(gone)
		elif _bubble.is_empty() and int(_fade["pending"]) > 0 and not (b != null and g.chatter.is_running()):
			_pending = int(_fade["pending"])
			_unshown(gone)
		if tr["from"] != area:
			for id in _fade["missed"]:
				talks_missed.append({"area": tr["from"], "id": id})
				note("finding", "talk spot '%s' in %s never played: Fern left without walking through it" % [id, tr["from"].replace("_", " ")], {"level": "warn", "at_area": tr["from"]})
			if not (_fade["walking"] as Array).is_empty():
				note("finding", "Fern left %s while %s %s still walking to %s spot" % [tr["from"].replace("_", " "), ", ".join((_fade["walking"] as Array).map(func(id): return GameState.get_cat_name(id) if GameState.get_cat_name(id) != "" else str(id).capitalize())), "was" if _fade["walking"].size() == 1 else "were", "their"], {"level": "warn", "at_area": tr["from"], "who": _fade["walking"]})
		if tr["from"] != area and tr["followers_after"] < tr["followers_before"]:
			note("finding", "%d of %d followers didn't arrive in %s" % [tr["followers_before"] - tr["followers_after"], tr["followers_before"], area.replace("_", " ")], {"level": "warn"})
		_fade = {}
	# Control.
	var now_locked := is_locked()
	if now_locked and not locked:
		_lock_start = t
		_lock_had_text = false
	if now_locked and (g.is_talking() or g.fade_message.visible):
		_lock_had_text = true
	if not now_locked and locked:
		var l := {"t": snappedf(_lock_start, 0.1), "s": snappedf(t - _lock_start, 0.1), "area": area, "had_text": _lock_had_text}
		locks.append(l)
	locked = now_locked
	if not locked:
		free_s += dt
	_sample_scene()
	_sample_bubble(dt)
	if not locked:
		_sample_followers(dt)
	# Distance Fern actually walked.
	if _last_pos != Vector2.INF and not fading:
		var d: float = _last_pos.distance_to(w.player_pos)
		if d < 40.0:
			walked_px += d
	_last_pos = w.player_pos
	if "logic_ms" in app:
		var lm: float = app.logic_ms
		logic_ms_max = maxf(logic_ms_max, lm)
		_logic_sum += lm
		_logic_n += 1


func logic_ms_avg() -> float:
	return _logic_sum / maxi(1, _logic_n)


func _sample_scene() -> void:
	var in_scene: bool = g.in_cutscene() or g.is_talking()
	if in_scene and _scene.is_empty():
		_scene = {"t": t, "area": area, "lines": [], "silent_s": 0.0, "kind": "cutscene" if g.in_cutscene() else "talk"}
	if _scene.is_empty():
		return
	var box = g.dialogue
	if box.is_open:
		var text := GameState.format_text(str(box.line.get("text", "")))
		if _line.is_empty() or _line["text"] != text:
			_finish_line()
			_line = {"t": t, "speaker": str(box.line.get("speaker", "")), "text": text, "typed_s": -1.0, "choices": (box.line.get("choices", []) as Array).size()}
		if _line["typed_s"] < 0.0 and not box.is_typing():
			_line["typed_s"] = t - _line["t"]
			if (_scene["lines"] as Array).is_empty():
				shots_wanted.append("scene")  # each scene's first line, typed out
	elif not _line.is_empty():
		_finish_line()
	if not in_scene:
		_finish_line()
		_scene["s"] = t - _scene["t"]
		if _scene["lines"].is_empty():
			_scene["first"] = ""
		else:
			_scene["first"] = _scene["lines"][0]["text"]
		scenes.append(_scene)
		_scene = {}


func _finish_line() -> void:
	if _line.is_empty() or _scene.is_empty():
		_line = {}
		return
	_line["held_s"] = snappedf(t - _line["t"], 0.1)
	_line["typed_s"] = snappedf(maxf(0.0, _line["typed_s"]), 0.1)
	(_scene["lines"] as Array).append(_line)
	_line = {}


func line_open() -> bool:
	return not _line.is_empty()


func _sample_bubble(dt: float) -> void:
	var b = g.get("bubbles")
	if b == null:
		return
	var showing: bool = b.showing()
	if is_locked():
		if (g.in_cutscene() or g.is_talking()) and not g.chatter.is_running():
			_unshown("a scene started")
			_end_bubble("a scene started")
		return  # paused under a scene or fade
	_pending = g.chatter.lines.size() if g.chatter.is_running() else 0
	if showing and not _bubble.is_empty() and (_bubble["text"] != b.text() or _bubble["speaker"] != b.speaker):
		_end_bubble("")
	if showing and _bubble.is_empty():
		_bubble = {"t": t, "area": area, "speaker": str(b.speaker), "text": str(b.text()), "shown_s": 0.0, "visible_s": 0.0, "offscreen_s": 0.0, "far_s": 0.0, "max_dist": 0.0, "cut": false, "unheard": 0}
		shots_wanted.append("bubble_%s" % b.speaker)
	if _bubble.is_empty():
		return
	if not showing:
		_end_bubble("")
		return
	_bubble["unheard"] = maxi(0, g.chatter.lines.size() - 1)
	_bubble["shown_s"] += dt
	if b.visible:
		_bubble["visible_s"] += dt
	var npc: Dictionary = g.world.npc_by_id(_bubble["speaker"])
	var at: Vector2 = g.world.player_pos if npc.is_empty() else npc["pos"]
	if not g.camera_rect.has_point(at):
		_bubble["offscreen_s"] += dt
	var d: float = at.distance_to(g.world.player_pos) / body()
	_bubble["max_dist"] = maxf(_bubble["max_dist"], d)
	if d > float(cfg.get("bubble_far_body", 5.0)):
		_bubble["far_s"] += dt


## Lines of a talk that stopped between two bubbles never showed.
func _unshown(why: String) -> void:
	var n := _pending
	if not _bubble.is_empty():
		# A line still up counts itself; if it is cut, the cut finding says the rest.
		var whole: bool = _bubble["shown_s"] + 0.15 >= g.chatter.seconds_for(_bubble["text"])
		n = _pending - 1 if whole else 0
	if n > 0:
		note("finding", "%d bubble line%s never showed because %s" % [n, "" if n == 1 else "s", why], {"level": "warn"})
		_pending = 0


## Ends the bubble record. A line shown for less than the game meant
## (chatter.seconds_for) was cut off; `why` says by what.
func _end_bubble(why: String) -> void:
	if _bubble.is_empty():
		return
	var meant: float = g.chatter.seconds_for(_bubble["text"])
	_bubble["meant_s"] = snappedf(meant, 0.1)
	_pending = 0
	if _bubble["shown_s"] + 0.15 < meant:
		_bubble["cut"] = true
		if why == "" and _bubble.has("left"):
			why = "Fern left %s" % str(_bubble["left"]).replace("_", " ")
		_bubble["why"] = why if why != "" else "it ended early"
	else:
		_bubble["unheard"] = 0
	for k in ["shown_s", "visible_s", "offscreen_s", "far_s", "max_dist"]:
		_bubble[k] = snappedf(_bubble[k], 0.1)
	bubbles.append(_bubble)
	_bubble = {}


func _sample_followers(dt: float) -> void:
	var w = g.world
	var ids: Array = w.followers()
	if ids.is_empty():
		return
	_sample_heap(dt, ids)
	var per: Dictionary = follow.get(area, {})
	var cam: Rect2 = g.camera_rect
	var lag_body := float(cfg.get("lag_body", 2.0))
	for i in ids.size():
		var id := str(ids[i])
		var npc: Dictionary = w.npc_by_id(id)
		var slot: Vector2 = w.trail_point(w.follow_gap * (i + 1))
		var lag: float = (npc["pos"] as Vector2).distance_to(slot) / body()
		var s: Dictionary = per.get(id, {"max_lag": 0.0, "lag_s": 0.0, "worst_s": 0.0, "worst_at": 0.0, "offscreen_s": 0.0, "dist_sum": 0.0, "n": 0, "max_dist": 0.0})
		s["max_lag"] = maxf(s["max_lag"], lag)
		var dist: float = (npc["pos"] as Vector2).distance_to(w.player_pos) / body()
		s["dist_sum"] += dist
		s["n"] += 1
		s["max_dist"] = maxf(s["max_dist"], dist)
		if not cam.has_point(npc["pos"]):
			s["offscreen_s"] += dt
		var key := "%s:%s" % [area, id]
		if lag > lag_body:
			s["lag_s"] += dt
			_lag_run[key] = float(_lag_run.get(key, 0.0)) + dt
			if _lag_run[key] > s["worst_s"]:
				s["worst_s"] = _lag_run[key]
				s["worst_at"] = t
				if _lag_run[key] >= float(cfg.get("lag_min_s", 1.0)) and not s.get("shot", false):
					s["shot"] = true
					shots_wanted.append("lag_%s" % id)
		else:
			_lag_run[key] = 0.0
		per[id] = s
	follow[area] = per


## Followers (and Fern) whose sprites overlap another's (feet closer than
## heap_px [x, y]) count as a heap; heap_cats or more for heap_min_s is a finding.
func _sample_heap(dt: float, ids: Array) -> void:
	var w = g.world
	var pts: Array[Vector2] = [w.player_pos]
	for id in ids:
		pts.append(w.npc_by_id(str(id))["pos"])
	var near: Vector2 = Vector2(cfg.get("heap_px", [16, 8])[0], cfg.get("heap_px", [16, 8])[1])
	var n := 0
	for i in pts.size():
		for j in pts.size():
			if i != j and absf(pts[i].x - pts[j].x) < near.x and absf(pts[i].y - pts[j].y) < near.y:
				n += 1
				break
	var h: Dictionary = heaps.get(area, {"max_cats": 0, "s": 0.0, "worst_s": 0.0})
	if n >= int(cfg.get("heap_cats", 3)):
		h["max_cats"] = maxi(h["max_cats"], n)
		h["s"] += dt
		_heap_run += dt
		if _heap_run > h["worst_s"]:
			h["worst_s"] = _heap_run
		if _heap_run >= float(cfg.get("heap_min_s", 1.5)) and not h.get("shot", false):
			h["shot"] = true
			shots_wanted.append("heap")
	else:
		_heap_run = 0.0
	heaps[area] = h


## Walk-and-talk spots here that are open and haven't played yet.
func _open_talks() -> Array[String]:
	var out: Array[String] = []
	var w = g.world
	if not ("talks" in w):
		return out
	for tk: Dictionary in w.talks:
		if w.is_open(tk) and not Story.story.talk_done(w.id, tk["id"]):
			out.append(str(tk["id"]))
	return out


## Cats here (not following Fern) still walking somewhere.
func _walking_npcs() -> Array[String]:
	var out: Array[String] = []
	for npc: Dictionary in g.world.npcs:
		var mode := str(npc.get("mode", ""))
		if npc.get("moving", false) and mode != "follow" and mode != "":
			out.append(str(npc["id"]))
	return out


func finish() -> void:
	_end_bubble("the run ended")
	_finish_line()
	needs_end = Vector2i(Needs.hunger(), Needs.thirst())
