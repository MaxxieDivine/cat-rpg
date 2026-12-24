extends SceneTree
## The playtester: plays scenarios from data/playtests/*.json in the real
## game the way a player would (a gamepad stick and the interact button, no
## teleporting), watches the game's own numbers while it plays, and writes a
## short report with screenshots.
##   tools/playtest.sh                                  # every scenario, headless (numbers only)
##   xvfb-run -a tools/playtest.sh -- --out=<dir>       # with screenshots
## Options after --: --out=<dir> (default user://playtest), --only=<scenario id
## substring>, --style=walk|trot (only that style), --screen=desktop|phone.
## How it works and how to add a scenario: docs/systems/playtester.md.

const Pathfinder := preload("res://tools/playtest/pathfinder.gd")
# Loaded once the autoloads exist (they use GameState, Needs, Story).
var Observer
var Report
const ScreenMetrics := preload("res://scripts/view/screen_metrics.gd")
const JsonData := preload("res://scripts/core/json_data.gd")

const DIR := "res://data/playtests"
const MAIN_SCENE := "res://scenes/app.tscn"
const SCREENS := {
	"desktop": {"size": Vector2i(1280, 720), "dpr": 1.0, "insets": [0.0, 0.0, 0.0, 0.0], "touch": false},
	"phone": {"size": Vector2i(923, 411), "dpr": 2.625, "insets": [0.0, 0.0, 0.0, 30.0], "touch": true},
}
const MOVES := ["move_left", "move_right", "move_up", "move_down"]
## Every step a scenario can use (docs/systems/playtester.md).
const STEPS := ["scenes", "idle", "wait", "go", "talk", "turn_back"]
## What a "go" step can head for.
const TARGETS := ["arrow", "exit", "marker", "npc", "pos"]

var cfg: Dictionary
var out_dir := ""
var screen := "desktop"
var app: Control
var g: Control
var obs
var pf
var _pf_world = null
var run_dir := ""
var shots: Array[Dictionary] = []
var _shot_t := 0.0
var _shot_pending := ""
var _shot_delay := 0.0
var _read: Dictionary = {}  # the dialogue line being read: {text, ready_t, pressed_t}
var _naming_t := 0.0
var trot := false


func _initialize() -> void:
	_run.call_deferred()


func headless() -> bool:
	return DisplayServer.get_name() == "headless"


func _run() -> void:
	var focus: Node = root.get_node_or_null("AppFocus")
	if focus != null:
		focus.enabled = false
	var only := ""
	var only_style := ""
	out_dir = ProjectSettings.globalize_path("user://playtest")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--style="):
			only_style = arg.trim_prefix("--style=")
		elif arg.begins_with("--screen="):
			screen = arg.trim_prefix("--screen=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	Observer = load("res://tools/playtest/observer.gd")
	Report = load("res://tools/playtest/report.gd")
	cfg = JsonData.load_dict(DIR.path_join("config.json"))
	var results: Array[Dictionary] = []
	for sc in scenarios():
		if only != "" and not str(sc["id"]).contains(only):
			continue
		for st in sc.get("styles", ["walk"]):
			if only_style != "" and st != only_style:
				continue
			print("playtest: %s (%s)" % [sc["id"], st])
			var r: Dictionary = await _play(sc, str(st))
			results.append(r)
			print("playtest:   %s" % r.get("summary", r.get("status", "")))
	Report.write(out_dir, results, cfg, {"screen": screen, "shots": not headless(), "build": _build_label()})
	print("playtest: report at %s" % out_dir.path_join("report.md"))
	quit(0)


func scenarios() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var files := DirAccess.get_files_at(DIR)
	files.sort()
	for f in files:
		if not f.ends_with(".json") or f == "config.json":
			continue
		var d := JsonData.load_dict(DIR.path_join(f))
		if d.is_empty():
			continue
		d["file"] = f
		out.append(d)
	return out


func _build_label() -> String:
	var info := JsonData.load_dict("res://data/build.json")
	var sha := str(info.get("sha", ""))
	if sha == "":
		sha = OS.get_environment("GITHUB_SHA").left(7)
	return sha if sha != "" else "local"


# ---------------------------------------------------------------- one run

func _play(sc: Dictionary, style: String) -> Dictionary:
	var result := {"id": sc["id"], "label": sc.get("label", sc["id"]), "style": style, "preset": sc.get("preset", ""), "steps": [], "shots": []}
	trot = style == "trot"
	shots = []
	_shot_t = 0.0
	_shot_pending = ""
	_read = {}
	run_dir = out_dir.path_join("%s-%s" % [sc["id"], style])
	await _open_app()
	var preset := str(sc.get("preset", ""))
	for need in [preset] + Array(sc.get("requires_presets", [])):
		if need != "" and not _has_preset(str(need)):
			result["status"] = "skipped"
			result["summary"] = "Skipped: this build has no scene select preset '%s' (%s)." % [need, sc.get("requires_note", "not built yet")]
			_close_app()
			return result
	if not headless():
		DirAccess.make_dir_recursive_absolute(run_dir)
	if preset != "":
		g.jump_to(preset)
	await _frames(3)
	obs = Observer.new(cfg, g, app)
	obs.note("start", "%s (%s), preset %s" % [result["label"], style, preset])
	_shoot("start")
	var ok := true
	for step: Dictionary in sc.get("steps", []):
		var t0: float = obs.t
		var r: Dictionary = await _do(step)
		r["do"] = str(step.get("do", ""))
		r["what"] = str(step.get("say", _describe(step)))
		r["t"] = snappedf(t0, 0.1)
		r["s"] = snappedf(obs.t - t0, 0.1)
		(result["steps"] as Array).append(r)
		if not r.get("ok", false):
			obs.note("finding", "step '%s' didn't finish: %s" % [r["what"], r.get("why", "")], {"level": "fail"})
			ok = false
			_shoot("stopped")
			await _frames(2)
			break
	_shoot("end")
	await _frames(2)
	await _take_pending_shot(true)
	obs.finish()
	_release()
	result["status"] = "done" if ok else "stopped"
	result["obs"] = Report.collect(obs)
	result["shots"] = shots
	result["summary"] = "%s in %s, %d findings" % [result["status"], Report.clock(obs.t), Report.findings(result, cfg).size()]
	if not headless() and not shots.is_empty():
		_contact_sheet()
	_close_app()
	return result


func _has_preset(id: String) -> bool:
	var data := JsonData.load_dict("res://data/scene_select.json")
	for p: Dictionary in data.get("presets", []):
		if str(p.get("id", "")) == id:
			return true
	return false


func _open_app() -> void:
	var s: Dictionary = SCREENS.get(screen, SCREENS["desktop"])
	ScreenMetrics.override_dpr = s["dpr"]
	ScreenMetrics.override_insets_css = s["insets"]
	ScreenMetrics.override_touch = 1 if s["touch"] else 0
	ScreenMetrics.override_fullscreen = 0
	_auto("Settings").debug_overlay = false
	root.size = Vector2i((Vector2(s["size"]) * float(s["dpr"])).round())
	await process_frame
	app = (load(MAIN_SCENE) as PackedScene).instantiate()
	root.add_child(app)
	await _frames(2)
	app.start_game()
	await _frames(2)
	g = app.game
	_pf_world = null


func _close_app() -> void:
	_release()
	_auto("DialogueManager").stop()
	root.remove_child(app)
	app.free()
	app = null
	g = null
	for n in ["Story", "Patrols"]:
		var node := root.get_node_or_null(n)
		if node != null and node.has_method("reset"):
			node.reset()
	_auto("Settings").reset()
	_auto("Player").state.carried_item = ""


func _auto(n: String) -> Node:
	return root.get_node(n)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# ---------------------------------------------------------------- the tick

## One frame of play: the observer samples, the reader handles dialogue,
## screenshots are taken.
func _tick() -> void:
	await process_frame
	var dt := clampf(g.get_process_delta_time(), 0.0, 0.1)
	obs.sample(dt)
	_reader(dt)
	if not obs.is_locked():
		_shot_t += dt
		if _shot_t >= float(cfg.get("shot_every_s", 5.0)):
			_shot_t = 0.0
			_shoot("walk")
	if _shot_pending == "" and not obs.shots_wanted.is_empty():
		_shoot(obs.shots_wanted.pop_front())
	await _take_pending_shot(false, dt)


## A patient reader: lets each line finish typing, reads it
## (read_pad_s + characters / read_cps), then presses interact. Choices: the
## first one (the default selection).
func _reader(dt: float) -> void:
	if g.naming():
		_naming_t += dt
		if _naming_t > 1.5:
			_naming_t = 0.0
			obs.note("info", "the Name Editor opened; the bot pressed Escape")
			_key(KEY_ESCAPE)
		return
	_naming_t = 0.0
	if not g.is_talking():
		_read = {}
		return
	_release()
	var box = g.dialogue
	var text := str(box.line.get("text", ""))
	if _read.get("text", null) != text:
		_read = {"text": text, "ready_t": -1.0, "pressed_t": -1.0}
	if box.is_typing():
		return
	if _read["ready_t"] < 0.0:
		_read["ready_t"] = obs.t
	var need: float = float(cfg.get("read_pad_s", 0.6)) + str(_auto("GameState").format_text(text)).length() / float(cfg.get("read_cps", 16.0))
	if obs.t - _read["ready_t"] < need:
		return
	if _read["pressed_t"] < 0.0 or obs.t - _read["pressed_t"] > 1.0:
		_read["pressed_t"] = obs.t
		_key(KEY_E)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		root.push_input(ev)


func _release() -> void:
	for a in MOVES + ["run"]:
		if InputMap.has_action(a):
			Input.action_release(a)


## Pushes the stick toward `dir` (analog, like a gamepad).
func _push(dir: Vector2, run: bool) -> void:
	var d := dir.normalized() if dir.length() > 0.001 else Vector2.ZERO
	var vals := {"move_left": maxf(0.0, -d.x), "move_right": maxf(0.0, d.x), "move_up": maxf(0.0, -d.y), "move_down": maxf(0.0, d.y)}
	for a in MOVES:
		if vals[a] > 0.05:
			Input.action_press(a, vals[a])
		else:
			Input.action_release(a)
	if run and d != Vector2.ZERO:
		Input.action_press("run")
	else:
		Input.action_release("run")


# ---------------------------------------------------------------- steps

func _describe(step: Dictionary) -> String:
	match str(step.get("do", "")):
		"go":
			var to: Dictionary = step.get("to", {})
			var what := "the arrow" if to.get("arrow", false) else str(to.values()[0]) if not to.is_empty() else "?"
			return "walk to %s%s" % [what, (" until %s" % step["until_area"]) if step.has("until_area") else ""]
		"talk":
			return "talk to %s" % step.get("npc", "")
		"scenes":
			return "play through what starts by itself"
		"idle":
			return "stand still %s s" % step.get("s", 3)
		"turn_back":
			return "turn back for %s s" % step.get("s", 2)
	return str(step.get("do", ""))


func _do(step: Dictionary) -> Dictionary:
	match str(step.get("do", "")):
		"scenes":
			return await _scenes(float(step.get("max_s", 120)))
		"idle", "wait":
			var until: float = obs.t + float(step.get("s", 3))
			_release()
			while obs.t < until:
				await _tick()
			return {"ok": true}
		"go":
			return await _go(step)
		"talk":
			return await _talk(step)
		"turn_back":
			return await _turn_back(float(step.get("s", 2)))
	return {"ok": false, "why": "unknown step '%s'" % step.get("do", "")}


## Waits for anything that runs by itself (cutscenes, conversations, fades)
## to finish, until control has been back for settle_s.
func _scenes(max_s: float) -> Dictionary:
	var t0: float = obs.t
	var free := 0.0
	_release()
	while obs.t - t0 < max_s:
		await _tick()
		free = 0.0 if obs.is_locked() else free + g.get_process_delta_time()
		if free >= float(cfg.get("settle_s", 1.0)):
			return {"ok": true}
	return {"ok": false, "why": "still not in control after %d s" % int(max_s)}


func _pathfinder():
	if _pf_world != g.world or pf == null:
		pf = Pathfinder.new(g.world)
		_pf_world = g.world
	return pf


## Where a "to" spec points now (INF if nowhere).
func _target(to: Dictionary) -> Dictionary:
	var w = g.world
	if to.get("arrow", false):
		if w.way_mark == Vector2.INF:
			return {}
		return _exit_target(_nearest_exit(w.way_mark))
	if to.has("exit"):
		for e: Dictionary in w.exits:
			if str(e["id"]) == str(to["exit"]):
				return _exit_target(e)
		return {}
	if to.has("marker"):
		if w.markers.has(str(to["marker"])):
			return {"pos": w.markers[str(to["marker"])], "exit": false}
		return {}
	if to.has("npc"):
		var npc: Dictionary = w.npc_by_id(str(to["npc"]))
		return {} if npc.is_empty() else {"pos": npc["pos"], "exit": false, "near": float(to.get("near", 16))}
	if to.has("pos"):
		return {"pos": Vector2(to["pos"][0], to["pos"][1]), "exit": false}
	return {}


func _nearest_exit(p: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	for e: Dictionary in g.world.exits:
		if not g.world.is_open(e):
			continue
		var d := (e["rect"] as Rect2).get_center().distance_to(p)
		if d < best_d:
			best_d = d
			best = e
	return best


func _exit_target(e: Dictionary) -> Dictionary:
	if e.is_empty():
		return {}
	return {"pos": (e["rect"] as Rect2).get_center(), "exit": true, "id": e["id"]}


## Walks there like a player: plans a way round solids, pushes the stick
## along it, notices when Fern is stuck. With an exit (or the arrow), done
## once the next area has loaded (or `until_area` has).
func _go(step: Dictionary) -> Dictionary:
	var to: Dictionary = step.get("to", {})
	var until_area := str(step.get("until_area", ""))
	var max_s := float(step.get("max_s", 90))
	var t0: float = obs.t
	var start_area := str(g.world.id)
	var route: Array[Vector2] = []
	var planned_for := Vector2.INF
	var stuck := 0.0
	var stuck_notes := 0
	var last_pos: Vector2 = g.world.player_pos
	var sidestep := 0.0
	var side := Vector2.ZERO
	var run := bool(step.get("trot", trot))
	while obs.t - t0 < max_s:
		await _tick()
		var w = g.world
		if str(w.id) != start_area and not g.travel.busy():
			if until_area == "" or str(w.id) == until_area:
				_release()
				return {"ok": true}
			start_area = str(w.id)
			route = []
		if obs.is_locked():
			_release()
			route = []
			stuck = 0.0
			last_pos = w.player_pos
			continue
		var tgt := _target(to)
		if tgt.is_empty():
			_release()
			if to.get("arrow", false) and obs.t - t0 > 4.0:
				return {"ok": false, "why": "no arrow to follow in %s" % w.id}
			continue
		var goal: Vector2 = tgt["pos"]
		var near := float(tgt.get("near", 5.0))
		if not tgt["exit"] and w.player_pos.distance_to(goal) <= near:
			_release()
			return {"ok": true}
		var dt: float = g.get_process_delta_time()
		if route.is_empty() or planned_for.distance_to(goal) > 10.0:
			route = _pathfinder().route(w.player_pos, goal)
			planned_for = goal
			if route.is_empty():
				route = [goal]
		while route.size() > 1 and w.player_pos.distance_to(route[0]) < 3.0:
			route.remove_at(0)
		var aim: Vector2 = route[0] - w.player_pos
		if route.size() == 1 and tgt["exit"]:
			aim = goal - w.player_pos  # walk on into the exit
		if sidestep > 0.0:
			sidestep -= dt
			aim = side
		_push(aim, run)
		# Stuck: pushing but not moving.
		var moved: float = w.player_pos.distance_to(last_pos)
		last_pos = w.player_pos
		if aim.length() > 1.0 and moved < 0.2:
			stuck += dt
		else:
			stuck = maxf(0.0, stuck - dt)
		if stuck > float(cfg.get("stuck_s", 1.0)):
			stuck = 0.0
			stuck_notes += 1
			if stuck_notes == 1:
				obs.note("finding", "Fern stopped moving while the stick was pushed, at (%d, %d)" % [w.player_pos.x, w.player_pos.y], {"level": "warn"})
				_shoot("stuck")
			pf = Pathfinder.new(w)  # NPCs move: plan again with them where they are
			route = []
			side = Vector2(-aim.y, aim.x).normalized() * (1.0 if stuck_notes % 2 == 0 else -1.0)
			sidestep = 0.5
	_release()
	return {"ok": false, "why": "didn't get there in %d s (in %s)" % [int(max_s), g.world.id]}


func _talk(step: Dictionary) -> Dictionary:
	var npc := str(step.get("npc", ""))
	var r := await _go({"to": {"npc": npc, "near": float(step.get("near", 18))}, "max_s": step.get("max_s", 60)})
	if not r["ok"]:
		return r
	# Face them and press interact, like a player would.
	var t0: float = obs.t
	while not obs.is_locked() and obs.t - t0 < 3.0:
		var at: Vector2 = g.world.npc_by_id(npc).get("pos", g.world.player_pos)
		_push(at - g.world.player_pos, false)
		await _tick()
		_release()
		_key(KEY_E)
		await _tick()
	if not obs.is_locked():
		return {"ok": false, "why": "pressing interact next to %s started nothing" % npc}
	return await _scenes(float(step.get("max_s", 120)))


## Walks back the way she came for a moment (players look around), then
## the next step carries on.
func _turn_back(s: float) -> Dictionary:
	var dir := Vector2(-g.world.facing, 0)
	var until: float = obs.t + s
	while obs.t < until:
		if obs.is_locked():
			_release()
		else:
			_push(dir, trot)
		await _tick()
	_release()
	return {"ok": true}


# ---------------------------------------------------------------- shots

func _shoot(label: String) -> void:
	if headless() or _shot_pending != "":
		return
	if shots.size() >= int(cfg.get("max_shots", 30)):
		return
	_shot_pending = label
	_shot_delay = float(cfg.get("shot_delay_s", 0.4)) if label.begins_with("bubble") else 0.0


func _take_pending_shot(force: bool, dt: float = 0.0) -> void:
	if _shot_pending == "" or headless():
		return
	_shot_delay -= dt
	if _shot_delay > 0.0 and not force:
		return
	var label := _shot_pending
	_shot_pending = ""
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var name := "%02d_%s.png" % [shots.size() + 1, label]
	img.save_png(run_dir.path_join(name))
	shots.append({"file": name, "label": label, "t": snappedf(obs.t, 0.1), "area": obs.area})


## Every screenshot of a run on one page (third size, four across).
func _contact_sheet() -> void:
	var cols := 4
	var thumbs: Array[Image] = []
	for s in shots:
		var img := Image.load_from_file(run_dir.path_join(s["file"]))
		if img == null:
			continue
		img.resize(img.get_width() / 3, img.get_height() / 3, Image.INTERPOLATE_NEAREST)
		thumbs.append(img)
	if thumbs.is_empty():
		return
	var tw := thumbs[0].get_width()
	var th := thumbs[0].get_height()
	var rows := ceili(thumbs.size() / float(cols))
	var sheet := Image.create(cols * (tw + 4) + 4, rows * (th + 4) + 4, false, thumbs[0].get_format())
	sheet.fill(Color("#1d1a22"))
	for i in thumbs.size():
		sheet.blit_rect(thumbs[i], Rect2i(0, 0, tw, th), Vector2i(4 + (i % cols) * (tw + 4), 4 + (i / cols) * (th + 4)))
	sheet.save_png(run_dir.path_join("contact_sheet.png"))
