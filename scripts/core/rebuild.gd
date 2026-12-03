extends RefCounted
## Rebuilding the camp after the raid (the rogue raid, Part D; Part E adds
## the paths and the pile): what each torn den still needs, what has been
## brought, which pickups have been taken. Plain data, no Nodes; the Story
## core owns one (`rebuild`), saved in Story.save_data(). Settings:
## data/story.json "rebuild". preload(), no class_name.
##
## dens: [{"id", "damage" (camp damage id), "flag" (set when whole), "spot"
##   (its repair spot), "needs": {item: n}}]
## deliver(state, spot or den id, item) -> "placed" | "whole" (that was the
##   last thing: its damage repaired, its flag set) | "not_needed" | "none"
## jobs(): the checklist rows [{"id", "label", "n", "total"}]

var config: Dictionary = {}
## den id -> {item: n brought}
var brought: Dictionary = {}
## "area:pickup id" taken already (they don't come back)
var taken: Array[String] = []
## Part E counts (shown on the checklist now).
var paths_cleared := 0
var prey_brought := 0


func _init(cfg: Dictionary = {}) -> void:
	config = cfg
	reset()


func reset() -> void:
	brought.clear()
	taken.clear()
	paths_cleared = 0
	prey_brought = 0


func dens() -> Array:
	return config.get("dens", [])


## The den with id or repair spot `key`, or {}.
func den(key: String) -> Dictionary:
	for d: Dictionary in dens():
		if d["id"] == key or d.get("spot", "") == key:
			return d
	return {}


func brought_of(den_id: String, item: String) -> int:
	return int(brought.get(den_id, {}).get(item, 0))


## What den `key` still needs: {item: n} (only items it still needs).
func needs_left(key: String) -> Dictionary:
	var d := den(key)
	var out := {}
	for item: String in d.get("needs", {}):
		var left := int(d["needs"][item]) - brought_of(d["id"], item)
		if left > 0:
			out[item] = left
	return out


func is_whole(state, key: String) -> bool:
	var d := den(key)
	return not d.is_empty() and bool(state.get_flag(str(d["flag"])))


func all_whole(state) -> bool:
	for d: Dictionary in dens():
		if not bool(state.get_flag(str(d["flag"]))):
			return false
	return true


## Fern drops `item` at den `key`'s repair spot.
func deliver(state, key: String, item: String) -> String:
	var d := den(key)
	if d.is_empty() or item == "":
		return "none"
	if not needs_left(key).has(item):
		return "not_needed"
	if not brought.has(d["id"]):
		brought[d["id"]] = {}
	brought[d["id"]][item] = brought_of(d["id"], item) + 1
	if not needs_left(key).is_empty():
		return "placed"
	state.set_flag(str(d["flag"]), true)
	state.damage.repair(str(d.get("damage", "")))
	return "whole"


func is_taken(area: String, id: String) -> bool:
	return taken.has("%s:%s" % [area, id])


func take(area: String, id: String) -> void:
	if not is_taken(area, id):
		taken.append("%s:%s" % [area, id])


## Total of `item` all dens need.
func total_needed(item: String) -> int:
	var n := 0
	for d: Dictionary in dens():
		n += int(d.get("needs", {}).get(item, 0))
	return n


func total_brought(item: String) -> int:
	var n := 0
	for d: Dictionary in dens():
		n += brought_of(d["id"], item)
	return n


## The checklist rows, in data order.
func jobs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for j: Dictionary in config.get("jobs", []):
		var id := str(j["id"])
		var row := {"id": id, "label": str(j.get("label", id))}
		match id:
			"paths":
				row["n"] = paths_cleared
				row["total"] = int(j.get("total", 0))
			"prey":
				row["n"] = prey_brought
				row["total"] = int(j.get("total", 0))
			_:
				row["n"] = total_brought(id)
				row["total"] = int(j.get("total", total_needed(id)))
		out.append(row)
	return out


func save_data() -> Dictionary:
	return {"brought": brought.duplicate(true), "taken": taken.duplicate(), "paths_cleared": paths_cleared, "prey_brought": prey_brought}


func load_save_data(d: Dictionary) -> void:
	reset()
	var b: Dictionary = d.get("brought", {})
	for id: String in b:
		if not den(id).is_empty():
			brought[id] = {}
			for item: String in b[id]:
				brought[id][item] = maxi(0, int(b[id][item]))
	for t in d.get("taken", []):
		taken.append(str(t))
	paths_cleared = maxi(0, int(d.get("paths_cleared", 0)))
	prey_brought = maxi(0, int(d.get("prey_brought", 0)))
