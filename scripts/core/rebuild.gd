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
##
## Part E: the paths and the ground are cleared spot by spot (a layout's
## "clear_spots", kind debris / scratch): press() counts a press on one
## (debris takes one, scratched ground a few); a jobs row with a "kind"
## counts its spots done, and once all `total` are, its "damage" id is
## repaired. add_prey() counts prey brought to the pile (row "prey"; the
## pile's damage is repaired at its total). all_done(): every den whole and
## every row full, so the finishing scene can play.

var config: Dictionary = {}
## den id -> {item: n brought}
var brought: Dictionary = {}
## "area:pickup id" taken already (they don't come back)
var taken: Array[String] = []
## Part E: presses on each clear spot so far (id -> n), the spots done
## (id -> kind), prey brought to the pile while rebuilding.
var presses: Dictionary = {}
var cleared: Dictionary = {}
var prey_brought := 0


func _init(cfg: Dictionary = {}) -> void:
	config = cfg
	reset()


func reset() -> void:
	brought.clear()
	taken.clear()
	presses.clear()
	cleared.clear()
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
		if id == "prey":
			row["n"] = mini(prey_brought, int(j.get("total", 0)))
			row["total"] = int(j.get("total", 0))
		elif j.has("kind"):
			row["n"] = cleared_of(str(j["kind"]))
			row["total"] = int(j.get("total", 0))
		else:
			row["n"] = total_brought(id)
			row["total"] = int(j.get("total", total_needed(id)))
		out.append(row)
	return out


# --- Part E: the paths, the ground, the pile


## The jobs row for `id` ({} if none).
func job(id: String) -> Dictionary:
	for j: Dictionary in config.get("jobs", []):
		if str(j.get("id", "")) == id:
			return j
	return {}


## The jobs row whose spots are of `kind` ({} if none).
func job_of_kind(kind: String) -> Dictionary:
	for j: Dictionary in config.get("jobs", []):
		if str(j.get("kind", "")) == kind:
			return j
	return {}


func presses_on(id: String) -> int:
	return int(presses.get(id, 0))


func is_cleared(id: String) -> bool:
	return cleared.has(id)


## Clear spots of `kind` done so far.
func cleared_of(kind: String) -> int:
	var n := 0
	for id: String in cleared:
		if cleared[id] == kind:
			n += 1
	return n


## One press on clear spot `id` (of `kind`, done after `needed` presses).
## {"n" (presses so far), "of" (needed), "done" (this press cleared it),
## "job_done" (and that was the job's last spot: its damage repaired)}.
func press(state, id: String, kind: String, needed: int) -> Dictionary:
	needed = maxi(1, needed)
	if id == "" or is_cleared(id):
		return {"n": presses_on(id), "of": needed, "done": false, "job_done": false}
	presses[id] = presses_on(id) + 1
	var out := {"n": presses[id], "of": needed, "done": false, "job_done": false}
	if presses[id] < needed:
		return out
	cleared[id] = kind
	out["done"] = true
	var j := job_of_kind(kind)
	if not j.is_empty() and cleared_of(kind) >= int(j.get("total", 0)):
		state.damage.repair(str(j.get("damage", "")))
		out["job_done"] = true
	return out


## Prey still wanted on the pile.
func prey_left() -> int:
	return maxi(0, int(job("prey").get("total", 0)) - prey_brought)


## Prey reached the pile while rebuilding. True when that filled the job
## (the pile's damage is repaired then).
func add_prey(state) -> bool:
	if prey_left() <= 0:
		return false
	prey_brought += 1
	if prey_left() > 0:
		return false
	state.damage.repair(str(job("prey").get("damage", "")))
	return true


## Every den whole and every checklist row full.
func all_done(state) -> bool:
	if not all_whole(state):
		return false
	for r: Dictionary in jobs():
		if int(r["n"]) < int(r["total"]):
			return false
	return true


func save_data() -> Dictionary:
	return {"brought": brought.duplicate(true), "taken": taken.duplicate(), "presses": presses.duplicate(), "cleared": cleared.duplicate(), "prey_brought": prey_brought}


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
	var p: Dictionary = d.get("presses", {})
	for id in p:
		presses[str(id)] = maxi(0, int(p[id]))
	var c: Dictionary = d.get("cleared", {})
	for id in c:
		cleared[str(id)] = str(c[id])
	prey_brought = maxi(0, int(d.get("prey_brought", 0)))
