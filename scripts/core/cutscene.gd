extends RefCounted
## A cutscene: a list of steps (data/cutscenes/<id>.json) played one after
## another while the player watches. Plain data, no Nodes; game.gd runs one
## and shows what it says. preload(), no class_name.
##
## File: {"id", "steps": [...]}. Each step is one of:
##   {"camera": [x, y] | "player", "s": seconds}  the camera glides there
##       (smoothstep) and the scene waits until it arrives; "player" glides
##       back to following Fern, and the scene's camera hold ends there.
##   {"move": npc id or "fern", "to": [x, y], "speed": px/s, "wait": true}
##       the cat walks there (World.send_npc(); Fern: World.walk_player(),
##       straight through anything); waits until it arrives unless "wait"
##       is false.
##   {"pose": npc id, "rest": anim, "behavior": "stand"}  changes a cat's
##       resting pose / behaviour (Wick getting up).
##   {"face": npc id or "fern", "dir": 1 | -1}  turns a cat.
##   {"say": speaker id, "text": "...", "expression": "neutral"}  a line in
##       the dialogue box; waits for advance() (a tap or Interact).
##   {"place": npc id, "at": [x, y], "facing": 1 | -1}  puts a cat there at
##       once (it waits there).
##   {"gather": [npc ids], "zone": zone name, "toward": marker name,
##       "fern": true, "speed": px/s}  gathers the tribe: each cat (and Fern
##       with "fern") walks to its own slot in the world's zone (rows from
##       the side nearest the marker, centre out: gather_slots(); Fern takes
##       the first), then all turn to the marker. Waits until all are there.
##       Reused by every tribe meeting (the raid's Parts A and D, 3.2).
##   {"leave": npc id, "to": [[x, y], ...], "speed": px/s}  the cat walks
##       that route and out of the area (World.leave_npc(); doesn't wait).
##   {"home": [npc ids]}  those cats walk back to where they started and are
##       themselves again (World.send_home(); doesn't wait).
##   {"assign": [ids]}  marks cats ("fern" too) as picked for a job (event
##       "assign": game.gd shows the circled patrol icon over them).
##   {"sound": name}  plays an sfx (data/audio.json; event "sound").
##   {"shake": seconds}  shakes the screen (event "shake").
##   {"wait": seconds}  a pause.
## A move's "to" may be a cat's id instead of a point: there, plus
## "offset" [x, y] (x away from the cat on Fern's side). A face's "dir" may
## be a cat's id: towards it. bind() fills "$name" strings (the rogue Fern
## leapt at: "$target").
##   {"set": {flag: value}}  writes GameState flags.
## A file may also have "then": what game.gd does when the scene ends
## ({"area", "spawn", "message" (strings.json key), "lie", "wake"}: a fade
## there, scripts/core/travel.gd scene()).
## No skipping in v1: lines advance one by one; everything else runs by
## itself.
##
## Events from start() / step() / advance(): {"type": "line", "speaker",
## "expression", "text", "choices": []} (show it), {"type": "line_done"}
## (close the box: the next step isn't a line), {"type": "end"}.

const JsonData := preload("res://scripts/core/json_data.gd")
const STEP_KINDS := ["camera", "move", "face", "say", "wait", "set", "pose", "place", "gather", "sound", "shake", "leave", "home", "assign"]
## Slot spacing in a gather zone (world px: across, row to row).
const GATHER_GAP := Vector2(26, 18)

var id := ""
var steps: Array = []
## What happens after the last step (see above), or {}.
var then: Dictionary = {}
## Index of the step running now (-1 before start, steps.size() when done).
var index := -1
var world
## Something with apply_set() (GameState's core), for "set" steps.
var state
## The line waiting for advance(), or {}.
var line: Dictionary = {}
var _wait := 0.0
var _moving := ""
## The gather step's walkers (npc ids, "fern") and the point they face.
var _gathering: Array[String] = []
var _gather_face := Vector2.INF
## The camera: where it glides from / to (INF = following Fern) and how
## far along (0..1). camera_point() is INF while Fern is followed.
var _cam_from := Vector2.INF
var _cam_to := Vector2.INF
var _cam_t := 1.0
var _cam_s := 0.0
var _cam_now := Vector2.INF
var _follow := Vector2.ZERO


static func load_file(path: String) -> Dictionary:
	return JsonData.load_dict(path)


func _init(data: Dictionary = {}) -> void:
	id = str(data.get("id", ""))
	steps = data.get("steps", [])
	then = data.get("then", {})


func is_running() -> bool:
	return index >= 0 and index < steps.size()


func is_done() -> bool:
	return index >= steps.size()


## Starts the scene in `w` (a World), writing flags to `st`. `follow` is
## the camera's centre right now (where it glides from).
func start(w, st, follow: Vector2) -> Array[Dictionary]:
	world = w
	state = st
	_follow = follow
	_cam_now = Vector2.INF
	index = -1
	return _next()


## Where the camera should centre (world px), or INF to follow Fern as
## usual. `follow` = where following would put it this frame.
func camera_point() -> Vector2:
	return _cam_now


## Advances time. `follow` = where the camera would centre following Fern.
func step(dt: float, follow: Vector2) -> Array[Dictionary]:
	_follow = follow
	var ev: Array[Dictionary] = []
	if not is_running():
		return ev
	_step_camera(dt)
	var s: Dictionary = steps[index]
	if s.has("camera"):
		if _cam_t >= 1.0:
			if _cam_to == Vector2.INF:
				_cam_now = Vector2.INF
			ev.append_array(_next())
	elif s.has("move"):
		if _moving == "fern":
			if not world.walking():
				ev.append_array(_next())
		else:
			var npc: Dictionary = world.npc_by_id(_moving)
			if npc.is_empty() or str(npc.get("mode", "")) != "goto":
				ev.append_array(_next())
	elif s.has("gather"):
		if _gathered():
			_face_gathered()
			ev.append_array(_next())
	elif s.has("wait"):
		_wait -= dt
		if _wait <= 0.0:
			ev.append_array(_next())
	return ev


## The player read the line: on to the next step.
func advance() -> Array[Dictionary]:
	if line.is_empty():
		return []
	line = {}
	return _next()


func _step_camera(dt: float) -> void:
	if _cam_t >= 1.0:
		if _cam_to != Vector2.INF:
			_cam_now = _cam_to
		return
	_cam_t = minf(1.0, _cam_t + dt / maxf(0.01, _cam_s))
	var k := _cam_t * _cam_t * (3.0 - 2.0 * _cam_t)
	var to := _follow if _cam_to == Vector2.INF else _cam_to
	_cam_now = _cam_from.lerp(to, k)


## Runs instant steps until one that waits; returns their events.
func _next() -> Array[Dictionary]:
	var ev: Array[Dictionary] = []
	var was_line := false
	while true:
		index += 1
		if index >= steps.size():
			_cam_now = Vector2.INF
			ev.append({"type": "end"})
			return ev
		var s: Dictionary = steps[index]
		if s.has("say"):
			line = {"type": "line", "speaker": str(s["say"]), "expression": str(s.get("expression", "neutral")),
				"text": _format(str(s.get("text", ""))), "choices": [] as Array[String], "node": "%s_%d" % [id, index], "conversation": id}
			ev.append(line)
			return ev
		if not was_line:
			was_line = true
			ev.append({"type": "line_done"})
		if s.has("set"):
			state.apply_set(s["set"])
		elif s.has("sound"):
			ev.append({"type": "sound", "name": str(s["sound"])})
		elif s.has("home"):
			for id in s["home"]:
				world.send_home(str(id))
		elif s.has("assign"):
			ev.append({"type": "assign", "ids": s["assign"]})
		elif s.has("leave"):
			var route: Array = []
			for pt in s.get("to", []):
				route.append(Vector2(float(pt[0]), float(pt[1])))
			world.leave_npc(str(s["leave"]), route, float(s.get("speed", 40)))
		elif s.has("shake"):
			ev.append({"type": "shake", "s": float(s["shake"])})
		elif s.has("face"):
			var d := 1
			if s.get("dir") is String:
				var whom: Dictionary = world.npc_by_id(str(s["dir"]))
				var from: Vector2 = world.player_pos
				if str(s["face"]) != "fern":
					from = world.npc_by_id(str(s["face"])).get("pos", from)
				d = 1 if whom.get("pos", from).x >= from.x else -1
			else:
				d = 1 if int(s.get("dir", 1)) >= 0 else -1
			if str(s["face"]) == "fern":
				world.facing = d
			else:
				var npc: Dictionary = world.npc_by_id(str(s["face"]))
				if not npc.is_empty():
					npc["facing"] = d
		elif s.has("camera"):
			_cam_from = _cam_now if _cam_now != Vector2.INF else _follow
			var c: Variant = s["camera"]
			_cam_to = Vector2(float(c[0]), float(c[1])) if c is Array else Vector2.INF
			_cam_s = float(s.get("s", 1.0))
			_cam_t = 0.0
			_cam_now = _cam_from
			return ev
		elif s.has("pose"):
			var who: Dictionary = world.npc_by_id(str(s["pose"]))
			if not who.is_empty():
				if s.has("rest"):
					who["rest"] = str(s["rest"])
				if s.has("behavior"):
					who["behavior"] = str(s["behavior"])
		elif s.has("place"):
			var at := Vector2(float(s["at"][0]), float(s["at"][1]))
			world.place_npc(str(s["place"]), at, int(s.get("facing", 0)))
		elif s.has("gather"):
			if _start_gather(s):
				return ev
		elif s.has("move"):
			_moving = str(s["move"])
			var to := _move_target(s)
			if _moving == "fern":
				world.walk_player(to, float(s.get("speed", 30)))
			elif not world.send_npc(_moving, to, false, float(s.get("speed", 30))):
				continue
			if not bool(s.get("wait", true)):
				continue
			return ev
		elif s.has("wait"):
			_wait = float(s["wait"])
			return ev
	return ev


## Fills {player_name} / {name_<cat>} (state's format_text(), as the
## dialogue core does).
func _format(text: String) -> String:
	return state.format_text(text) if state != null and state.has_method("format_text") else text


## Where a move step goes: a point, or a cat ("to": id) plus "offset".
func _move_target(s: Dictionary) -> Vector2:
	if s["to"] is Array:
		return Vector2(float(s["to"][0]), float(s["to"][1]))
	var whom: Dictionary = world.npc_by_id(str(s["to"]))
	var at: Vector2 = whom.get("pos", world.player_pos)
	var off := Vector2.ZERO
	if s.get("offset") is Array:
		off = Vector2(float(s["offset"][0]), float(s["offset"][1]))
	var mover: Vector2 = world.player_pos if str(s["move"]) == "fern" else world.npc_by_id(str(s["move"])).get("pos", at)
	var side := 1.0 if mover.x >= at.x else -1.0
	return (at + Vector2(off.x * side, off.y)).round()


## A copy of cutscene `data` with every "$name" string in `vars` filled in
## ({"$target": "slate"}).
static func bind(data: Dictionary, vars: Dictionary) -> Dictionary:
	return _bind(data, vars)


static func _bind(v: Variant, vars: Dictionary) -> Variant:
	if v is String and vars.has(v):
		return vars[v]
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(_bind(x, vars))
		return out
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _bind(v[k], vars)
		return out
	return v


## Slots for `n` cats in `zone` (world px): rows of as many as fit
## GATHER_GAP apart, the first row along the zone's top (nearest the rock),
## each row centred and filled centre out. The first slot is Fern's when
## she gathers too.
static func gather_slots(zone: Rect2, n: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var cols := maxi(1, int(zone.size.x / GATHER_GAP.x))
	var row := 0
	while out.size() < n:
		var c := mini(cols, n - out.size())
		var y := zone.position.y + GATHER_GAP.y * 0.5 + GATHER_GAP.y * row
		var xs: Array[float] = []
		for i in c:
			xs.append(zone.get_center().x + (float(i) - float(c - 1) * 0.5) * GATHER_GAP.x)
		var cx := zone.get_center().x
		xs.sort_custom(func(a: float, b: float) -> bool: return absf(a - cx) < absf(b - cx) or (absf(a - cx) == absf(b - cx) and a < b))
		for x in xs:
			out.append(Vector2(roundf(x), roundf(minf(y, zone.end.y))))
		row += 1
	return out


## Starts a gather step; false if nobody has anywhere to walk.
func _start_gather(s: Dictionary) -> bool:
	_gathering.clear()
	var zone: Variant = world.zones.get(str(s.get("zone", "GatherArea")))
	if not zone is Rect2:
		return false
	_gather_face = world.markers.get(str(s.get("toward", "")), Vector2.INF)
	var who: Array[String] = []
	if bool(s.get("fern", false)):
		who.append("fern")
	for id in s["gather"]:
		if not world.npc_by_id(str(id)).is_empty():
			who.append(str(id))
	var slots := gather_slots(zone, who.size())
	var speed := float(s.get("speed", 40))
	for i in who.size():
		if who[i] == "fern":
			world.walk_player(slots[i], speed)
		else:
			world.send_npc(who[i], slots[i], false, speed)
		_gathering.append(who[i])
	return not _gathering.is_empty()


func _gathered() -> bool:
	for id in _gathering:
		if id == "fern":
			if world.walking():
				return false
		elif str(world.npc_by_id(id).get("mode", "")) == "goto":
			return false
	return true


## Everyone gathered turns to the marker (the leader on the rock).
func _face_gathered() -> void:
	if _gather_face == Vector2.INF:
		return
	for id in _gathering:
		if id == "fern":
			world.facing = 1 if _gather_face.x >= world.player_pos.x else -1
		else:
			var npc: Dictionary = world.npc_by_id(id)
			if not npc.is_empty():
				npc["facing"] = 1 if _gather_face.x >= npc["pos"].x else -1


## Problems with a cutscene file (for tests): unknown step kinds, speakers
## not in `speakers`, unknown flags (`st`, GameState's core).
static func check(data: Dictionary, speakers: Dictionary, st) -> Array[String]:
	var errs: Array[String] = []
	var list: Variant = data.get("steps")
	if not list is Array or (list as Array).is_empty():
		errs.append("no steps")
		return errs
	for i in list.size():
		var s: Dictionary = list[i]
		# ("wait": false inside a move step is its option, not a step.)
		var kinds: Array = STEP_KINDS.filter(func(k): return s.has(k) and not (k == "wait" and s.has("move")))
		if kinds.size() != 1:
			errs.append("step %d: needs exactly one of %s (has %s)" % [i, STEP_KINDS, kinds])
			continue
		if s.has("say") and not speakers.has(str(s["say"])):
			errs.append("step %d: unknown speaker '%s'" % [i, s["say"]])
		if s.has("say") and str(s.get("text", "")).strip_edges() == "":
			errs.append("step %d: no text" % i)
		if s.has("set"):
			for f: String in s["set"]:
				if not st.is_valid_value(f, s["set"][f]):
					errs.append("step %d: bad flag %s = %s" % [i, f, s["set"][f]])
		if s.has("move") and not ((s.get("to") is Array and (s["to"] as Array).size() == 2) or s.get("to") is String):
			errs.append("step %d: move needs \"to\": [x, y] or a cat" % i)
		if s.has("place") and not (s.get("at") is Array and (s["at"] as Array).size() == 2):
			errs.append("step %d: place needs \"at\": [x, y]" % i)
		if s.has("gather") and not (s["gather"] is Array and s.has("zone")):
			errs.append("step %d: gather needs a list of cats and a \"zone\"" % i)
	return errs
