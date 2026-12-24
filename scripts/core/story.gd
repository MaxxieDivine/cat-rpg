extends RefCounted
## Story beats: plain data, no Nodes; the Story autoload
## (scripts/autoload/story.gd) holds one. Settings: data/story.json. The
## story's state is GameState flags (data/state.json), so dialogue branches
## on it and it is saved with the flags; this class only adds the counts
## the flags can't hold (border patrols marked) and the rules that read them.
## preload(), no class_name.
##
## "The rogue and the missing Wick", Part A:
##   border_marked()  a border patrol is fully marked: once enough border
##                    patrols have been, Wick goes missing (wick_missing),
##                    unless he is out on that patrol
##   (the deputy's report then tells the news: rogue_news, data/dialogue/rook.json)
##   absent()         Wick isn't in any area while he is missing
##   goal_key()       "Investigate the rogue scent by the river."
##   blocks_patrols() no patrol offers while the investigation runs
##
## Part B, the rogue by the river (data/dialogue/slate.json):
##   the rogue (rogue.npc) stands in rogue.area while rogue_news is set and
##   rogue_met isn't (his layout entry's "when"); talking sets rogue_choice
##   and rogue_met; leave_plan() says how he goes; the story exit
##   (rogue.exit, "when" rogue_met) is open from then on
##   trail() / way_mark() the scent trail (threaten) or the arrow (bribe)
##   goal_key()       "Follow the rogue."
##
## Part C, the rogue camp (rogue.camp_area, data/rogue_camp.json):
##   Wick is there (absent() everywhere else); hiding behind the log
##   (can_hide()) plays the cutscene (rogue.cutscene) that sets
##   rogue_camp_found; goal_key() "Get back to camp and warn the deputy.";
##   telling the deputy sets rogue_warned (data/dialogue/rook.json): the
##   investigation is over. Wick stays where he is.
##
## Rescuing Wick, Part A (data/story.json "rescue"):
##   telling the deputy also sets told_rook: goal "Rest in the apprentices'
##   den." and no patrols until the rescue is over (rescue set)
##   can_rest() / rest()   sleeping in her nest wakes Fern at night (flag night)
##   sneaking()            night, rescue not settled: the rogue camp's log
##                         lets her watch (log_watched), then sneak: fate()
##                         flips the coin (lucky_chance, own seeded RNG)
##   lucky = the lucky cutscene ends with rescue = rescued and finish_rescue()
##   (Wick home, morning); caught = rescue = captured, the prisoner den;
##   escape_placeholder() walking out of it (Part A stand-in for Part D).

##
## The rogue raid and rebuilding camp, Part A (data/story.json "raid"):
##   meeting_due()   home with Wick (rescue = rescued) and no meeting yet:
##                   in meeting_area the meeting cutscene plays (sets
##                   rogue_meeting)
##   meal_time()     after the meeting, before bed: the tribe eats
##                   (scripts/core/meal.gd); meal_taken / meal_done keep its
##                   progress; meeting_prey() stocks the pile
##   fern_ate()      Fern ate (meal_eaten): goal "Eat something, then rest."
##                   -> "Rest in the apprentices' den."
##   can_rest() / rest()   bedtime: sleeping in her nest sets raid_night
##                   and night
##
## Part B, the night raid (data/story.json "raid"):
##   raid_waking()   asleep on the raid night: the wake cutscene (crash,
##                   shake, "A crash outside...") sets raid = woken
##   start_raid()    stepping out into camp (raid = woken): raid = outside,
##                   rogues_in_camp, every raid.damage id damaged
##                   (scripts/core/camp_damage.gd, saved as camp_damage)
##   absent()        the tribe (raid.asleep) is asleep in its dens
##   the shove cutscene (any rogue) sets raid = shoved: "Wake the tribe!"

##
## Part C, waking the tribe and driving them out (data/story.json "raid"):
##   dens()          the three dens to wake (flag, spot, line, cats, mouth)
##   wake_den()      a den is woken (its flag): its cats join in
##   drive           courage per rogue (scripts/core/raid_drive.gd; saved)
##   driving()       anyone is up: Fern hisses instead of being told she's alone
##   the last rogue (Slate) leaves once the others have and every den is up:
##   driven_cutscene (raid = driven -> settled: Rook and Bram guard the
##   entrance); sleeping then wakes Fern in the morning (raid = morning)
##
## Part D, rebuilding (data/story.json "rebuild"):
##   rebuild_meeting_due()   the morning after: the meeting plays in camp
##                           (raid = rebuild)
##   rebuilding()            the checklist, pickups and repair spots are on
##   rebuild                 scripts/core/rebuild.gd (saved)
##
## Part E, finishing the rebuild (data/story.json "rebuild"):
##   rebuild_patrol()        while prey is still wanted, the deputy's
##                           hunting patrol (mates, the prey left as its goal)
##   rebuild_done_due()      every den whole, every checklist row full: the
##                           finishing scene plays in camp (raid = rebuilt,
##                           camp_rebuilt)
##   finish_rebuild()        every raid damage id repaired
##
## The Gathering trip, 2.17 (data/story.json "gathering", flag gathering):
##   gathering_due()     camp_rebuilt, no call yet: Larch's full-moon call
##                       plays in camp (gathering = called, night)
##   tribe_waiting()     called: the whole tribe waits at the camp entrance
##   on_trip()           out: the tribe follows Fern into every outdoor area
##   leave_camp()        leaving through the entrance while called: out
##   tribe_sent          the tribe has walked to the entrance (saved; later
##                       loads put them straight there)
##   talks_done          walk-and-talk spots already played ("area:id", saved)

const JsonData := preload("res://scripts/core/json_data.gd")
const RaidDrive := preload("res://scripts/core/raid_drive.gd")
const Rebuild := preload("res://scripts/core/rebuild.gd")
const CONFIG_PATH := "res://data/story.json"

var config: Dictionary = {}
## Border patrols marked in full this game (counted when the last spot is
## marked, so the one that reaches the deputy counts).
var border_patrols := 0
## Odds that sneaking from the log goes unseen (Part A's coin flip).
var lucky_chance := 0.5
## The coin flip's own seeded RNG (gameplay randomness, saved).
var rng := RandomNumberGenerator.new()
## The meal after the rogue meeting: prey taken from the pile so far
## (cats and Fern) and the cats that have eaten.
var meal_taken := 0
var meal_done: Array[String] = []
## Driving the rogues out of camp (Part C).
var drive = RaidDrive.new()
## Rebuilding the camp (Part D).
var rebuild = Rebuild.new()
## The Gathering trip: the tribe has walked to the camp entrance.
var tribe_sent := false
## Walk-and-talk spots already played this game ("area:id").
var talks_done: Array[String] = []


func _init(cfg: Dictionary = {}) -> void:
	config = cfg if not cfg.is_empty() else JsonData.load_dict(CONFIG_PATH)
	reset()


func reset() -> void:
	border_patrols = 0
	meal_taken = 0
	meal_done.clear()
	drive.configure(raid().get("courage", {}))
	drive.reset(rogues())
	rebuild.config = rebuild_config()
	rebuild.reset()
	tribe_sent = false
	talks_done.clear()
	lucky_chance = clampf(float(rescue().get("lucky_chance", 0.5)), 0.0, 1.0)
	rng.seed = int(rescue().get("seed", 1))


func rescue() -> Dictionary:
	return config.get("rescue", {})


func rogue() -> Dictionary:
	return config.get("rogue", {})


func raid() -> Dictionary:
	return config.get("raid", {})


## Home with Wick and the tribe hasn't met about the rogues yet.
func meeting_due(state) -> bool:
	return state.get_flag("rescue") == "rescued" and not bool(state.get_flag("rogue_meeting"))


func meeting_area() -> String:
	return str(raid().get("meeting_area", "camp"))


func meeting_cutscene() -> String:
	return str(raid().get("meeting_cutscene", ""))


## After the meeting, before bed: the tribe eats.
func meal_time(state) -> bool:
	return bool(state.get_flag("rogue_meeting")) and not bool(state.get_flag("raid_night"))


func meal_config() -> Dictionary:
	return raid().get("meal", {})


## How many prey the pile holds during the meal: at least every eater plus
## the reserve kept for Fern (`base` = the layout's prey, `most` = its max),
## minus what has been taken since.
func meeting_prey(base: int, most: int) -> int:
	var cfg := meal_config()
	var eaters := 0
	for g in cfg.get("groups", []):
		eaters += (g as Array).size()
	var stocked := mini(most, maxi(base, eaters + int(cfg.get("reserve", 2))))
	return maxi(0, stocked - meal_taken)


## A cat took its prey from the pile.
func npc_ate(id: String) -> void:
	if not meal_done.has(id):
		meal_done.append(id)
	meal_taken += 1


## Fern ate during the meal (`from_pile`: one prey fewer on the pile).
func fern_ate(state, from_pile: bool) -> void:
	if from_pile:
		meal_taken += 1
	state.set_flag("meal_eaten", true)


## The raid night is on (asleep, or the rogues are in camp). Over for good
## once the camp is rebuilt (the Gathering trip's night is another night).
func raid_on(state) -> bool:
	return bool(state.get_flag("raid_night")) and bool(state.get_flag("night")) and not bool(state.get_flag("camp_rebuilt"))


## Asleep in her nest and the raid hasn't woken her yet.
func raid_waking(state) -> bool:
	return raid_on(state) and state.get_flag("raid") == null


## Woken, still in her den: stepping into camp starts the raid.
func raid_ready(state) -> bool:
	return raid_on(state) and state.get_flag("raid") == "woken"


## Fern steps outside: the rogues are at work and everything is wrecked.
func start_raid(state) -> void:
	state.set_flag("raid", "outside")
	state.set_flag("rogues_in_camp", true)
	for id in raid().get("damage", []):
		state.damage.damage(str(id))


func raid_cutscene(which: String) -> String:
	return str(raid().get(which + "_cutscene", ""))


## The rogues in camp (npc ids).
func rogues() -> Array:
	return raid().get("rogues", [])


## The dens to wake: [{"id", "flag", "spot", "line", "cats", "mouth"}].
func dens() -> Array:
	return raid().get("dens", [])


func den(den_id: String) -> Dictionary:
	for d: Dictionary in dens():
		if d["id"] == den_id or d.get("spot", "") == den_id:
			return d
	return {}


## The den cat `id` sleeps in, or {}.
func den_of(id: String) -> Dictionary:
	for d: Dictionary in dens():
		if (d.get("cats", []) as Array).has(id):
			return d
	return {}


func woken_count(state) -> int:
	var n := 0
	for d: Dictionary in dens():
		if bool(state.get_flag(str(d["flag"]))):
			n += 1
	return n


func all_woken(state) -> bool:
	return woken_count(state) >= dens().size()


## Wakes den `den_id` (an id or its spot). False if unknown or already up.
func wake_den(state, den_id: String) -> bool:
	var d := den(den_id)
	if d.is_empty() or bool(state.get_flag(str(d["flag"]))):
		return false
	state.set_flag(str(d["flag"]), true)
	return true


## Tribe cats out of their dens now (npc ids).
func awake_cats(state) -> Array[String]:
	var out: Array[String] = []
	for d: Dictionary in dens():
		if bool(state.get_flag(str(d["flag"]))):
			for id in d.get("cats", []):
				out.append(str(id))
	return out


## The tribe is driving the rogues out (someone is up, rogues in camp).
func driving(state) -> bool:
	return state.get_flag("raid") == "shoved" and bool(state.get_flag("rogues_in_camp")) and woken_count(state) > 0


func rebuild_config() -> Dictionary:
	return config.get("rebuild", {})


## The morning after the raid, the tribe hasn't met about rebuilding yet.
func rebuild_meeting_due(state) -> bool:
	return state.get_flag("raid") == "morning"


## The camp is being rebuilt.
func rebuilding(state) -> bool:
	return state.get_flag("raid") == "rebuild"


## The hunting patrol the deputy offers while the pile still wants prey
## (Part E): {"kind", "mates", "prey_goal", "marks"} or {} when none.
## `absent`: cat ids that can't go.
func rebuild_patrol(state, absent: Array = []) -> Dictionary:
	if not rebuilding(state) or rebuild.prey_left() <= 0:
		return {}
	var mates: Array[String] = []
	for id in rebuild_config().get("patrol", {}).get("mates", []):
		if not absent.has(str(id)):
			mates.append(str(id))
	return {"kind": "hunting", "mates": mates, "prey_goal": rebuild.prey_left(), "marks": []}


## Every job of the rebuild is done: the finishing scene is due.
func rebuild_done_due(state) -> bool:
	return rebuilding(state) and rebuild.all_done(state)


## The camp is whole: every raid damage id repaired (the jobs have mended
## them one by one; this makes sure).
func finish_rebuild(state) -> void:
	for id in raid().get("damage", []):
		state.damage.repair(str(id))


## Cat id -> marker name for the guards after the quick talk.
func guards() -> Dictionary:
	return raid().get("guards", {})


## Bedtime after the meal (sleeping sets raid_night).
func bedtime(state) -> bool:
	return meal_time(state)


## The cat who goes missing ("wick").
func missing_cat() -> String:
	return str(rogue().get("missing", "wick"))


## A border patrol with `mates` has marked its last spot. Returns true when
## this makes the missing cat go missing (and sets wick_missing in `state`,
## a scripts/core/game_state.gd).
func border_marked(state, mates: Array) -> bool:
	border_patrols += 1
	if state.get_flag("wick_missing"):
		return false
	if border_patrols < int(rogue().get("after_border_patrols", 1)):
		return false
	# He can't go missing from a patrol Fern is leading: wait for the next.
	if mates.has(missing_cat()):
		return false
	state.set_flag("wick_missing", true)
	return true


## Whether cat `id` is away from area `area` now (the missing cat is only
## in the rogue camp).
func absent(state, id: String, area: String = "") -> bool:
	if raid_on(state) and area == meeting_area():
		if (raid().get("asleep", []) as Array).has(id):
			if state.get_flag("raid") == "settled":
				return not guards().has(id)
			var den := den_of(id)
			return den.is_empty() or not bool(state.get_flag(str(den["flag"])))
		if rogues().has(id) and drive.gone.has(id):
			return true
	if area != "" and area == camp_area():
		return false
	return id == missing_cat() and bool(state.get_flag("wick_missing"))


## The rogue investigation is running (the deputy told the news, and
## hasn't been warned about the rogue camp yet).
func investigating(state) -> bool:
	return bool(state.get_flag("rogue_news")) and not bool(state.get_flag("rogue_warned"))


## The rogue camp's area id.
func camp_area() -> String:
	return str(rogue().get("camp_area", "rogue_camp"))


## The cutscene file played from hiding.
func cutscene_path() -> String:
	return str(rogue().get("cutscene", ""))


## Hiding behind the log plays the cutscene (once: until the camp is found).
func can_hide(state) -> bool:
	return bool(state.get_flag("rogue_met")) and not bool(state.get_flag("rogue_camp_found"))


## The deputy hands out no patrols while the story needs Fern elsewhere
## (the investigation, then until the rescue is settled).
func blocks_patrols(state) -> bool:
	return investigating(state) or rescue_pending(state) or meeting_due(state) or meal_time(state) or raid_on(state) or rebuild_meeting_due(state) or rebuilding(state) or gathering_due(state) or gathering_on(state)


## Fern told the deputy and the rescue isn't settled yet.
func rescue_pending(state) -> bool:
	return bool(state.get_flag("told_rook")) and state.get_flag("rescue") == null


## The night flag (the night tint over every area).
func is_night(state) -> bool:
	return bool(state.get_flag("night"))


## Sleeping in her nest now ends the day: before the rescue (wakes her at
## night), at bedtime after the rogue meeting, or after the raid.
func can_rest(state) -> bool:
	return (rescue_pending(state) and not is_night(state)) or bedtime(state) or (raid_on(state) and state.get_flag("raid") == "settled")


## She slept: the middle of the night (the rescue), or the raid night.
func rest(state) -> void:
	if raid_on(state) and state.get_flag("raid") == "settled":
		state.set_flag("raid", "morning")
		state.set_flag("night", false)
		return
	if bedtime(state):
		state.set_flag("raid_night", true)
		state.set_flag("night", true)
		return
	state.set_flag("night", true)


## The line on black for sleeping now (a strings.json key).
func sleep_message_key(state) -> String:
	if raid_on(state) and state.get_flag("raid") == "settled":
		return str(raid().get("rest_message", "story.raid_rest"))
	if bedtime(state):
		return str(raid().get("sleep_message", "story.raid_placeholder"))
	return str(rescue().get("sleep_message", "story.sleep_message"))


## Out at night to get Wick (until caught or home).
func sneaking(state) -> bool:
	return rescue_pending(state) and is_night(state)


## The coin flip when she leaves the log: "lucky" or "caught".
func fate() -> String:
	return "lucky" if rng.randf() < lucky_chance else "caught"


## The cutscene for hiding at the log at night, or for a fate.
func night_cutscene(which: String) -> String:
	return str(rescue().get(which + "_cutscene", ""))


## The lucky cutscene ended: Wick is home, the night is over.
func finish_rescue(state) -> void:
	state.set_flag("rescue", "rescued")
	state.set_flag("wick_missing", false)
	state.set_flag("night", false)


## Part A stand-in: walking out of the prisoner den goes home ("to be
## continued"), morning.
func escape_placeholder(state) -> void:
	state.set_flag("rescue", "escaped")
	state.set_flag("night", false)


func prison_area() -> String:
	return str(rescue().get("prison_area", "prisoner_den"))


## The story goal for the hud (a strings.json key), or "".
func goal_key(state) -> String:
	if tribe_waiting(state):
		return str(gathering().get("goal_meet", "story.goal_meet"))
	if on_trip(state):
		return str(gathering().get("goal_trip", "story.goal_trip"))
	if rebuilding(state):
		return str(rebuild_config().get("goal", "story.goal_rebuild"))
	if raid_on(state):
		match state.get_flag("raid"):
			"woken":
				return str(raid().get("goal_outside", "story.goal_outside"))
			"outside":
				return str(raid().get("goal_stop", "story.goal_stop"))
			"shoved":
				if all_woken(state):
					return str(raid().get("goal_driven", "story.goal_driven"))
				return str(raid().get("goal_wake", "story.goal_wake_tribe"))
			"settled":
				return str(raid().get("goal_rest", "story.goal_rest"))
		return ""
	if meal_time(state):
		if bool(state.get_flag("meal_eaten")):
			return str(raid().get("goal_rest", "story.goal_rest"))
		return str(raid().get("goal_eat", "story.goal_eat"))
	if sneaking(state):
		return str(rescue().get("goal_rescue", "story.goal_rescue"))
	if rescue_pending(state):
		return str(rescue().get("goal_rest", "story.goal_rest"))
	if bool(state.get_flag("rogue_warned")):
		return ""
	if bool(state.get_flag("rogue_camp_found")):
		return str(rogue().get("goal_warn", "story.goal_warn"))
	if bool(state.get_flag("rogue_met")):
		return str(rogue().get("goal_follow", "story.goal_follow"))
	if investigating(state):
		return str(rogue().get("goal_investigate", "story.goal_investigate"))
	return ""


## The rogue's id ("slate").
func rogue_npc() -> String:
	return str(rogue().get("npc", "slate"))


## The rogue's area ("hunting_grounds_2").
func rogue_area() -> String:
	return str(rogue().get("area", ""))


## Where the rogue stands, then the way he leaves (world px).
func rogue_route() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p in rogue().get("route", []):
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


## How the rogue goes once Fern is done talking (choice = rogue_choice):
## {"mode": "walk" / "run" / "stay", "speed", "route" (without where he
## stands)}. "stay" (bribed): he keeps eating the prey.
func leave_plan(choice: Variant) -> Dictionary:
	var route := rogue_route()
	route = route.slice(1)
	match choice:
		"threaten":
			return {"mode": "run", "speed": float(rogue().get("run_speed", 110)), "route": route}
		"bribe":
			return {"mode": "stay", "speed": 0.0, "route": []}
	return {"mode": "walk", "speed": float(rogue().get("walk_speed", 24)), "route": route}


## The scent trail he left when he bolted: points every trail_every px
## along his route, inside the area (`area_size`). Empty unless Fern
## threatened him and the trail is still worth following.
func trail(state, area_size: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not following(state) or state.get_flag("rogue_choice") != "threaten":
		return out
	var route := rogue_route()
	var every := float(rogue().get("trail_every", 34))
	var left := every * 0.6
	for i in range(1, route.size()):
		var a := route[i - 1]
		var b := route[i]
		var seg := a.distance_to(b)
		var d := left
		while d <= seg:
			var p := a.lerp(b, d / seg)
			if p.x > 8.0 and p.x < area_size.x - 8.0 and p.y > 8.0 and p.y < area_size.y - 8.0:
				out.append(p)
			d += every
		left = d - seg
	return out


## Where the arrow pointing out of the territory goes (bribed), or INF.
func way_mark(state) -> Vector2:
	if not following(state) or state.get_flag("rogue_choice") != "bribe":
		return Vector2.INF
	var p: Array = rogue().get("way_mark", [])
	return Vector2(float(p[0]), float(p[1])) if p.size() >= 2 else Vector2.INF


## Fern met the rogue and should follow him out of the territory (until
## she has found the rogue camp).
func following(state) -> bool:
	return bool(state.get_flag("rogue_met")) and not bool(state.get_flag("rogue_camp_found"))


## The numbers the goal line shows ({n} / {total}): dens woken, or rogues
## driven out once every den is up.
func goal_counts(state) -> Dictionary:
	if state.get_flag("raid") == "shoved" and raid_on(state):
		if all_woken(state):
			return {"n": drive.gone.size(), "total": rogues().size()}
		return {"n": woken_count(state), "total": dens().size()}
	return {}


func gathering() -> Dictionary:
	return config.get("gathering", {})


## The camp is rebuilt and Larch hasn't called the tribe to the Gathering.
func gathering_due(state) -> bool:
	return bool(state.get_flag("camp_rebuilt")) and state.get_flag("gathering") == null


## The Gathering trip has started (called, or on the way).
func gathering_on(state) -> bool:
	return state.get_flag("gathering") != null


## Larch has called the tribe: they wait at the camp entrance for Fern.
func tribe_waiting(state) -> bool:
	return state.get_flag("gathering") == "called"


## The tribe is on the way to the Gathering, following Fern.
func on_trip(state) -> bool:
	return state.get_flag("gathering") == "out"


## Fern leaves camp through the entrance: the trip is on. True if this
## started it.
func leave_camp(state) -> bool:
	if not tribe_waiting(state):
		return false
	state.set_flag("gathering", "out")
	return true


## The cats who go (everybody at the camp), in walking order (nearest Fern
## first). `absent`: ids the story keeps away.
func trip_tribe(absent: Array = []) -> Array[String]:
	var out: Array[String] = []
	for id in gathering().get("tribe", []):
		if not absent.has(str(id)):
			out.append(str(id))
	return out


## Where the arrow points in area `area_id` (beside the exit to take next),
## or INF. `exits`: that area's exits ({"id", "rect": Rect2}).
func trip_arrow(state, area_id: String, exits: Array) -> Vector2:
	if not (tribe_waiting(state) or on_trip(state)):
		return Vector2.INF
	var want := str(gathering().get("next_exit", {}).get(area_id, ""))
	if want == "":
		return Vector2.INF
	var back := float(gathering().get("arrow_back", 18))
	for e: Dictionary in exits:
		if str(e.get("id", "")) == want:
			var r: Rect2 = e["rect"]
			return Vector2(r.position.x - back, r.get_center().y).round()
	return Vector2.INF


## Walk-and-talk spot `id` in `area_id` has played (or not).
func talk_done(area_id: String, id: String) -> bool:
	return talks_done.has(area_id + ":" + id)


func mark_talk(area_id: String, id: String) -> void:
	if not talk_done(area_id, id):
		talks_done.append(area_id + ":" + id)


## What a save file keeps of the story beyond the flags.
## TODO(save): the save milestone (1.5) writes this next to
## GameState.save_data() and calls load_save_data() on load.
func save_data() -> Dictionary:
	return {"border_patrols": border_patrols, "rng_state": str(rng.state), "meal_taken": meal_taken, "meal_done": meal_done.duplicate(), "drive": drive.save_data(), "rebuild": rebuild.save_data(), "gathering": {"sent": tribe_sent, "talks": talks_done.duplicate()}}


func load_save_data(d: Dictionary) -> void:
	border_patrols = maxi(0, int(d.get("border_patrols", 0)))
	if d.has("rng_state"):
		rng.state = int(str(d["rng_state"]))
	meal_taken = maxi(0, int(d.get("meal_taken", 0)))
	meal_done.clear()
	for id in d.get("meal_done", []):
		meal_done.append(str(id))
	drive.reset(rogues())
	drive.load_save_data(d.get("drive", {}))
	rebuild.load_save_data(d.get("rebuild", {}))
	var gd: Variant = d.get("gathering", {})
	if gd is Dictionary:
		tribe_sent = bool(gd.get("sent", false))
		talks_done.clear()
		for t in gd.get("talks", []):
			talks_done.append(str(t))
