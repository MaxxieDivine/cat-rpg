extends RefCounted
## Stepping stones across water (the river crossing): which stone a hop goes
## to, which one Fern stands on, and the small finds left on some of them.
## Plain data, no Nodes; world.gd owns one when its layout has "stones".
## preload() this script; no class_name.
##
## A layout's "stones" is a list of {"id", "pos", "bank"?, "find"?, "art"?}:
## - a water stone sits in the river, inside its colliders, so Fern can only
##   get onto it by hopping; while she stands on one (`perch`) the stick aims
##   instead of walking;
## - a bank stone ("bank": true) sits on land at the water's edge: Fern hops
##   off it when she stands within `board_px`, and walks on after landing on it;
## - "find" (an item name) is picked up the first time she lands there.
## A hop can only reach stones within `reach` px of the stone it leaves from,
## and goes to the one nearest the aim (inside a cone of `cone_deg` either
## side), so she can never land in the water or outside the level.
## Tuning comes from tuning.json "hop".

var list: Array[Dictionary] = []
var reach := 44.0
var board_px := 14.0
var cone_deg := 60.0
var hop_s := 0.4
var hop_height := 9.0
## The water stone Fern stands on ("" on land or in the air).
var perch := ""
## item -> true once found (game.gd fills it from GameState flags).
var found: Dictionary = {}


func _init(stones: Array = [], tuning: Dictionary = {}) -> void:
	reach = float(tuning.get("reach", reach))
	board_px = float(tuning.get("board_px", board_px))
	cone_deg = float(tuning.get("cone_deg", cone_deg))
	hop_s = float(tuning.get("hop_s", hop_s))
	hop_height = float(tuning.get("height", hop_height))
	for s: Dictionary in stones:
		var p: Array = s.get("pos", [0, 0])
		list.append({
			"id": str(s.get("id", "")),
			"pos": Vector2(float(p[0]), float(p[1])),
			"bank": bool(s.get("bank", false)),
			"find": str(s.get("find", "")),
			"art": str(s.get("art", "")),
		})


func by_id(id: String) -> Dictionary:
	for s in list:
		if s["id"] == id and id != "":
			return s
	return {}


func is_perched() -> bool:
	return perch != ""


## The stone Fern would hop from: the one she stands on, or a bank stone she
## stands next to (within board_px). {} when there is none.
func anchor(feet: Vector2) -> Dictionary:
	if perch != "":
		return by_id(perch)
	var best: Dictionary = {}
	var best_d := INF
	for s in list:
		if not s["bank"]:
			continue
		var d: float = feet.distance_to(s["pos"])
		if d <= board_px and d < best_d:
			best = s
			best_d = d
	return best


## Stones one hop from `from` (within reach), never `from` itself. From a
## bank stone only water stones count (no hopping along the bank).
func neighbours(from: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if from.is_empty():
		return out
	for s in list:
		if s["id"] == from["id"]:
			continue
		if from["bank"] and s["bank"]:
			continue
		if (from["pos"] as Vector2).distance_to(s["pos"]) <= reach:
			out.append(s)
	return out


## The stone a hop from `feet` towards `aim` would land on, or {}.
func target(feet: Vector2, aim: Vector2) -> Dictionary:
	if aim.length() < 0.1:
		return {}
	var from := anchor(feet)
	var best: Dictionary = {}
	var best_a := deg_to_rad(cone_deg)
	for s in neighbours(from):
		var to: Vector2 = s["pos"] - feet
		if to.length() < 0.5:
			continue
		var a := absf(aim.angle_to(to))
		if a <= best_a:
			best = s
			best_a = a
	return best


## Fern landed on `id`: she stands on it (water) or walks on (bank). Returns
## the item she finds there, or "".
func land(id: String) -> String:
	var s := by_id(id)
	if s.is_empty():
		perch = ""
		return ""
	perch = "" if s["bank"] else id
	var item: String = s["find"]
	if item != "" and not found.get(item, false):
		found[item] = true
		return item
	return ""
