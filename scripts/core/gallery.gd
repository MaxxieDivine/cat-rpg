extends RefCounted
## The gallery (scripts/view/gallery.gd): what it shows, read from the data
## the game already has, so a new area or cat appears with no gallery edit.
## Plain data, no Nodes. preload(), no class_name.
##
## Areas: every outdoor area in data/areas.json (a layout with a "size";
## dens have an "interior" and are left out), in walking order: the start
## area (camp) first, then out through each area's exits in the order the
## layout lists them, then any area no exit reaches, by id.
## Cats: every cat with both a speaker (data/speakers.json, its name, colour,
## portrait and voice) and animations (data/cats.json), in speakers.json
## order. Unnamed extras (sleepers, captives, the rogue placeholders, the
## fox) have no speaker entry and stay out.
## New animations: every cats.json anim built by tools/compose_anim.gd (it
## has a "recipe"), with the anims its recipe takes frames from, so the
## Animations tab can play new and old side by side.

const JsonData := preload("res://scripts/core/json_data.gd")
const Areas := preload("res://scripts/core/areas.gd")
const SPEAKERS_PATH := "res://data/speakers.json"
const CATS_PATH := "res://data/cats.json"

var _areas
var _speakers: Dictionary
var _cats: Dictionary


func _init(areas = null, speakers: Dictionary = {}, cats: Dictionary = {}) -> void:
	_areas = areas if areas != null else Areas.new()
	_speakers = speakers if not speakers.is_empty() else JsonData.load_dict(SPEAKERS_PATH)
	_cats = cats if not cats.is_empty() else JsonData.load_dict(CATS_PATH)


## True for an area Fern walks around in (not a den).
static func is_outdoor(d: Dictionary) -> bool:
	return d.has("size") and not d.has("interior")


## [{"id", "name", "size" (Vector2), "ground_art"}] in walking order.
func areas() -> Array[Dictionary]:
	var data := {}
	for id in _areas.ids():
		var d: Dictionary = _areas.area_data(id)
		if is_outdoor(d):
			data[id] = d
	var order: Array[String] = []
	var queue: Array[String] = []
	var start: String = _areas.start_area()
	if data.has(start):
		queue.append(start)
	while not queue.is_empty():
		var id: String = queue.pop_front()
		if order.has(id):
			continue
		order.append(id)
		for e: Dictionary in data[id].get("exits", []):
			var to := str(e.get("to", ""))
			if data.has(to) and not order.has(to) and not queue.has(to):
				queue.append(to)
	var rest: Array[String] = []
	for id: String in data:
		if not order.has(id):
			rest.append(id)
	rest.sort()
	order.append_array(rest)
	var out: Array[Dictionary] = []
	for id in order:
		var d: Dictionary = data[id]
		var s: Array = d.get("size", [480, 270])
		out.append({
			"id": id,
			"name": str(d.get("name", id)),
			"size": Vector2(float(s[0]), float(s[1])),
			"ground_art": str(d.get("ground_art", "")),
		})
	return out


## [{"id", "name" (may hold a {name_<id>} placeholder: GameState.format_text
## fills it), "color", "portrait" (art key or ""), "voice", "anims" (names,
## resting pose first)}] in speakers.json order.
func cats() -> Array[Dictionary]:
	var specs: Dictionary = _cats.get("cats", {})
	var out: Array[Dictionary] = []
	for id: String in _speakers:
		if id.begins_with("_") or not specs.has(id):
			continue
		var sp: Dictionary = _speakers[id]
		var anims: Array[String] = []
		for n: String in specs[id].get("anims", {}):
			anims.append(n)
		if anims.is_empty():
			continue
		out.append({
			"id": id,
			"name": str(sp.get("name", id)),
			"color": str(sp.get("color", "#808080")),
			"portrait": str(sp.get("portrait", "")),
			"voice": sp.get("voice", {}),
			"anims": anims,
		})
	return out


## [{"id" ("<cat>.<anim>"), "cat", "anim", "name" (the cat's speaker name,
## may hold a {name_<id>} placeholder), "sources" (anim names the recipe
## takes frames from, in the order it first uses them)}], cats.json order.
func new_anims() -> Array[Dictionary]:
	var specs: Dictionary = _cats.get("cats", {})
	var out: Array[Dictionary] = []
	for id: String in specs:
		var anims: Dictionary = specs[id].get("anims", {})
		for n: String in anims:
			var a: Dictionary = anims[n]
			if not a.has("recipe"):
				continue
			var sources: Array[String] = []
			var recipe := JsonData.load_dict(str(a["recipe"]))
			for step: Dictionary in recipe.get("steps", []):
				var from := str(step.get("from", ""))
				if from != "" and anims.has(from) and not sources.has(from):
					sources.append(from)
			out.append({
				"id": "%s.%s" % [id, n],
				"cat": id,
				"anim": n,
				"name": str(_speakers.get(id, {}).get("name", id.capitalize())),
				"sources": sources,
			})
	return out
