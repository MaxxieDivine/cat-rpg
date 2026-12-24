extends Node
## Autoload "Story": story beats (scripts/core/story.gd) on top of
## GameState's flags. game.gd calls border_marked() when a border patrol's
## last spot is marked, absent() as it fills an area with cats, and
## goal_text() for the hud; Patrols asks blocks_patrols() and absent()
## before the deputy picks a patrol. The game screen calls reset() on a new
## game.

signal changed

const StoryCore := preload("res://scripts/core/story.gd")
const GameStrings := preload("res://scripts/core/game_strings.gd")

var story := StoryCore.new()
## Part A's coin flip: the odds that sneaking from the rogue camp's log goes
## unseen (data/story.json rescue.lucky_chance; reset() copies it back).
## Tune it live in the remote Inspector (root > Story).
@export_range(0.0, 1.0, 0.05) var lucky_chance := 0.5:
	set(v):
		story.lucky_chance = clampf(v, 0.0, 1.0)
	get:
		return story.lucky_chance


## The raid's courage meter (data/story.json raid.courage; reset() copies it
## back). Tune them live in the remote Inspector (root > Story).
@export var courage_per_cat := 0.012:
	set(v):
		story.drive.per_cat = maxf(0.0, v)
	get:
		return story.drive.per_cat
@export var courage_crowd := 1.2:
	set(v):
		story.drive.crowd = maxf(0.0, v)
	get:
		return story.drive.crowd
@export var hiss_drop := 0.28:
	set(v):
		story.drive.hiss_drop = clampf(v, 0.0, 1.0)
	get:
		return story.drive.hiss_drop
@export var hiss_cooldown := 1.2:
	set(v):
		story.drive.hiss_cooldown = maxf(0.0, v)
	get:
		return story.drive.hiss_cooldown


func reset() -> void:
	story.reset()
	changed.emit()


## Rescuing Wick (Part A): see scripts/core/story.gd.
func rescue_pending() -> bool:
	return story.rescue_pending(GameState.state)


func is_night() -> bool:
	return story.is_night(GameState.state)


func can_rest() -> bool:
	return story.can_rest(GameState.state)


## The rogue raid, Part A: see scripts/core/story.gd.
func meeting_due() -> bool:
	return story.meeting_due(GameState.state)


func meeting_area() -> String:
	return story.meeting_area()


func meeting_cutscene() -> String:
	return story.meeting_cutscene()


func meal_time() -> bool:
	return story.meal_time(GameState.state)


func meal_config() -> Dictionary:
	return story.meal_config()


func meeting_prey(base: int, most: int) -> int:
	return story.meeting_prey(base, most)


func npc_ate(id: String) -> void:
	story.npc_ate(id)


func fern_ate(from_pile: bool) -> void:
	var was: bool = bool(GameState.get_flag("meal_eaten"))
	story.fern_ate(GameState.state, from_pile)
	if not was:
		GameState.changed.emit()
		changed.emit()


## The raid, Part B: see scripts/core/story.gd.
func raid_on() -> bool:
	return story.raid_on(GameState.state)


func raid_waking() -> bool:
	return story.raid_waking(GameState.state)


func raid_ready() -> bool:
	return story.raid_ready(GameState.state)


func start_raid() -> void:
	story.start_raid(GameState.state)
	GameState.changed.emit()
	changed.emit()


func raid_cutscene(which: String) -> String:
	return story.raid_cutscene(which)


func rogues() -> Array:
	return story.rogues()


## The raid, Part C: see scripts/core/story.gd.
func dens() -> Array:
	return story.dens()


func den(den_id: String) -> Dictionary:
	return story.den(den_id)


func wake_den(den_id: String) -> bool:
	var ok: bool = story.wake_den(GameState.state, den_id)
	if ok:
		GameState.changed.emit()
		changed.emit()
	return ok


func awake_cats() -> Array[String]:
	return story.awake_cats(GameState.state)


func all_woken() -> bool:
	return story.all_woken(GameState.state)


func driving() -> bool:
	return story.driving(GameState.state)


func guards() -> Dictionary:
	return story.guards()


var drive:
	get:
		return story.drive


## The rebuild, Part D: see scripts/core/story.gd and rebuild.gd.
var rebuild:
	get:
		return story.rebuild


func rebuild_config() -> Dictionary:
	return story.rebuild_config()


func rebuild_meeting_due() -> bool:
	return story.rebuild_meeting_due(GameState.state)


func rebuilding() -> bool:
	return story.rebuilding(GameState.state)


## Part E: the deputy's hunting patrol while the pile still wants prey
## (cats the story has taken away left out), or {}.
func rebuild_patrol() -> Dictionary:
	var gone: Array = []
	for id in rebuild_config().get("patrol", {}).get("mates", []):
		if absent(str(id)):
			gone.append(str(id))
	return story.rebuild_patrol(GameState.state, gone)


func rebuild_done_due() -> bool:
	return story.rebuild_done_due(GameState.state)


func finish_rebuild() -> void:
	story.finish_rebuild(GameState.state)
	GameState.changed.emit()
	changed.emit()


## One press on a clear spot (see rebuild.gd press()).
func clear_press(id: String, kind: String, needed: int) -> Dictionary:
	var r: Dictionary = story.rebuild.press(GameState.state, id, kind, needed)
	GameState.changed.emit()
	changed.emit()
	return r


## Prey reached the pile while rebuilding (see rebuild.gd add_prey()).
func rebuild_prey() -> bool:
	if not rebuilding():
		return false
	var full: bool = story.rebuild.add_prey(GameState.state)
	GameState.changed.emit()
	changed.emit()
	return full


## Drops `item` at a den's repair spot (see rebuild.gd deliver()).
func deliver_material(key: String, item: String) -> String:
	var r: String = story.rebuild.deliver(GameState.state, key, item)
	if r != "not_needed" and r != "none":
		GameState.changed.emit()
		changed.emit()
	return r


func bedtime() -> bool:
	return story.bedtime(GameState.state)


func sleep_message_key() -> String:
	return story.sleep_message_key(GameState.state)


func raid() -> Dictionary:
	return story.raid()


func rest() -> void:
	story.rest(GameState.state)
	GameState.changed.emit()
	changed.emit()


func sneaking() -> bool:
	return story.sneaking(GameState.state)


func fate() -> String:
	return story.fate()


func finish_rescue() -> void:
	story.finish_rescue(GameState.state)
	GameState.changed.emit()
	changed.emit()


func escape_placeholder() -> void:
	story.escape_placeholder(GameState.state)
	GameState.changed.emit()
	changed.emit()


func rescue() -> Dictionary:
	return story.rescue()


func prison_area() -> String:
	return story.prison_area()


func night_cutscene(which: String) -> String:
	return story.night_cutscene(which)


func border_marked(mates: Array) -> bool:
	var went := story.border_marked(GameState.state, mates)
	if went:
		GameState.changed.emit()
		changed.emit()
	return went


## Whether cat `id` is away (from area `area`, if given).
func absent(id: String, area: String = "") -> bool:
	return story.absent(GameState.state, id, area)


func camp_area() -> String:
	return story.camp_area()


func can_hide() -> bool:
	return story.can_hide(GameState.state)


func cutscene_path() -> String:
	return story.cutscene_path()


func investigating() -> bool:
	return story.investigating(GameState.state)


func blocks_patrols() -> bool:
	return story.blocks_patrols(GameState.state)


## The story goal ("Investigate the rogue scent by the river."), or "".
func goal_text() -> String:
	var key := story.goal_key(GameState.state)
	if key == "":
		return ""
	var text := GameState.format_text(GameStrings.text(key))
	var counts: Dictionary = story.goal_counts(GameState.state)
	for k: String in counts:
		text = text.replace("{%s}" % k, str(counts[k]))
	return text


func rogue_npc() -> String:
	return story.rogue_npc()


func leave_plan() -> Dictionary:
	return story.leave_plan(GameState.get_flag("rogue_choice"))


func trail(area_id: String, area_size: Vector2) -> Array[Vector2]:
	if area_id != story.rogue_area():
		return [] as Array[Vector2]
	return story.trail(GameState.state, area_size)


func way_mark(area_id: String) -> Vector2:
	return story.way_mark(GameState.state) if area_id == story.rogue_area() else Vector2.INF


## The Gathering trip (2.17): see scripts/core/story.gd.
func gathering() -> Dictionary:
	return story.gathering()


func gathering_due() -> bool:
	return story.gathering_due(GameState.state)


func gathering_on() -> bool:
	return story.gathering_on(GameState.state)


func tribe_waiting() -> bool:
	return story.tribe_waiting(GameState.state)


func on_trip() -> bool:
	return story.on_trip(GameState.state)


func leave_camp() -> bool:
	var started: bool = story.leave_camp(GameState.state)
	if started:
		GameState.changed.emit()
		changed.emit()
	return started


## The cats going to the Gathering, minus any the story keeps away.
func trip_tribe() -> Array[String]:
	var gone: Array = []
	for id in story.gathering().get("tribe", []):
		if absent(str(id)):
			gone.append(str(id))
	return story.trip_tribe(gone)


func trip_arrow(area_id: String, exits: Array) -> Vector2:
	return story.trip_arrow(GameState.state, area_id, exits)


## The story part of a save (GameState.save_data() holds the flags).
func save_data() -> Dictionary:
	return story.save_data()


func load_save_data(d: Dictionary) -> void:
	story.load_save_data(d)
	changed.emit()
