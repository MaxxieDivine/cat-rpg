extends RefCounted
## Damage states: which wreckable things (dens, the fresh-catch pile, the
## paths, the ground) are damaged. Plain data, no Nodes; GameState's core
## owns one (`damage`) and saves it as "camp_damage", the one place damage
## lives. The rogue raid (Part B) damages, the rebuild (Parts D / E) repairs;
## base building can reuse both. preload(), no class_name.
##
## A layout (world.json format) says what each damage id looks like:
##   "damageables": [{"id", "kind" (den / pile / paths / ground), "at": [x, y]}]
##       the registry (the view puts a Damageable node at "at")
##   a prop's "damage": {"id", "art", "solids"?}  its damaged look (art, and
##       optionally other solids) while that id is damaged
##   "only_damaged": id on a prop, a ground decal or a decor item: there only
##       while that id is damaged (debris on the paths, claw marks, scraps);
##       "only_intact": id the other way round
##   fresh_catch "damage": id  the pile is empty while that id is damaged
## apply() turns a layout into what it looks like now, before World is built.

## id -> "damaged" (anything not listed is intact).
var states: Dictionary = {}


func is_damaged(id: String) -> bool:
	return states.get(id, "") == "damaged"


func damage(id: String) -> void:
	if id != "":
		states[id] = "damaged"


func repair(id: String) -> void:
	states.erase(id)


func damaged_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in states:
		if is_damaged(id):
			out.append(id)
	out.sort()
	return out


func clear() -> void:
	states.clear()


func save_data() -> Dictionary:
	return states.duplicate()


func load_save_data(d: Dictionary) -> void:
	states.clear()
	for id in d:
		if str(d[id]) == "damaged":
			states[str(id)] = "damaged"


## Every damage id a layout knows (its "damageables").
static func ids_in(layout: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for d: Dictionary in layout.get("damageables", []):
		out.append(str(d.get("id", "")))
	return out


## A copy of `layout` as it looks with this damage: damaged looks swapped
## in, damaged-only things kept or dropped, an emptied pile.
func apply(layout: Dictionary) -> Dictionary:
	var out := layout.duplicate(true)
	if not out.has("damageables"):
		return out
	out["_damage_applied"] = true
	for key in ["props", "ground"]:
		var kept: Array = []
		for item: Dictionary in out.get(key, []):
			if not _shown(item):
				continue
			var dm: Variant = item.get("damage")
			if dm is Dictionary and is_damaged(str(dm.get("id", ""))):
				if dm.has("art"):
					item["art"] = dm["art"]
				if dm.has("solids"):
					item["solids"] = dm["solids"]
			kept.append(item)
		out[key] = kept
	var fc: Dictionary = out.get("fresh_catch", {})
	if not fc.is_empty() and is_damaged(str(fc.get("damage", ""))):
		fc["prey"] = 0
	return out


func _shown(item: Dictionary) -> bool:
	if item.has("only_damaged") and not is_damaged(str(item["only_damaged"])):
		return false
	if item.has("only_intact") and is_damaged(str(item["only_intact"])):
		return false
	return true
