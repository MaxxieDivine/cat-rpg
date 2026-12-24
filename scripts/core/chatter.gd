extends RefCounted
## Walk-and-talk lines: short lines that pop up one after another as speech
## bubbles over the cats saying them, while Fern keeps walking. Plain data,
## no Nodes; game.gd runs one and speech_bubbles.gd draws it. preload(), no
## class_name.
##
## A layout's `talks` (world.gd) start it: start(lines) with
## [{"speaker", "text"}, ...]. Each line shows for base_s + per_char_s per
## character (at least min_s, at most max_s), then a gap_s pause before the
## next. Numbers: tuning.json "chatter".
##
## Events from step(): {"type": "bubble", "speaker", "text", "s"} (show it
## for s seconds), {"type": "bubble_end"} (hide it), {"type": "end"} (the
## last line is done).

var base_s := 1.4
var per_char_s := 0.055
var min_s := 1.8
var max_s := 4.5
var gap_s := 0.25

## Lines still to say (the one showing is first).
var lines: Array = []
## The line showing now ({"speaker", "text"}) or {}.
var current: Dictionary = {}
## Seconds left on the line showing, or of the gap after it.
var _t := 0.0
var _in_gap := false


func _init(cfg: Dictionary = {}) -> void:
	configure(cfg)


func configure(cfg: Dictionary) -> void:
	base_s = float(cfg.get("base_s", base_s))
	per_char_s = float(cfg.get("per_char_s", per_char_s))
	min_s = float(cfg.get("min_s", min_s))
	max_s = float(cfg.get("max_s", max_s))
	gap_s = float(cfg.get("gap_s", gap_s))


## How long a line stays up (seconds).
func seconds_for(text: String) -> float:
	return clampf(base_s + per_char_s * text.length(), min_s, max_s)


func is_running() -> bool:
	return not current.is_empty() or not lines.is_empty()


## Starts saying `new_lines` ([{"speaker", "text"}]), dropping any still
## waiting. Returns the first bubble's events.
func start(new_lines: Array) -> Array[Dictionary]:
	lines = new_lines.duplicate()
	current = {}
	_in_gap = false
	_t = 0.0
	return _next()


## Stops at once (a new area, a conversation that matters more).
func stop() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not current.is_empty():
		out.append({"type": "bubble_end"})
	lines.clear()
	current = {}
	_in_gap = false
	return out


func step(dt: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_running():
		return out
	_t -= dt
	if _t > 0.0:
		return out
	if not _in_gap:
		out.append({"type": "bubble_end"})
		lines.pop_front()
		current = {}
		if lines.is_empty():
			out.append({"type": "end"})
			return out
		_in_gap = true
		_t = gap_s
		return out
	_in_gap = false
	out.append_array(_next())
	return out


func _next() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if lines.is_empty():
		return out
	current = lines[0]
	var text := str(current.get("text", ""))
	_t = seconds_for(text)
	out.append({"type": "bubble", "speaker": str(current.get("speaker", "")), "text": text, "s": _t})
	return out
