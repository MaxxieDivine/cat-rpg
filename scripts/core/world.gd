extends RefCounted
## One area (the camp meadow, the Hunting Grounds...): player movement,
## collision and interaction. Plain data, no
## Nodes, so it runs and tests headless. The view calls step() every frame with
## the input it read and interact() when the player presses interact; both
## return events (Dictionaries with a "type") for the view to show.
## While a conversation runs (begin_talk() .. end_talk()) the player can't
## move and the NPC being talked to stops; the two face each other.
## preload() this script; no class_name.
##
## Positions are "feet" positions in world pixels: the bottom-centre of a
## sprite. Footprints are small rects at the feet used for collision.
##
## Hunting (an area with prey_spots has a `hunt`, scripts/core/hunt.gd): a
## crouch flag in step() slows Fern to hunt_tuning.crouch_speed; pounce()
## leaps her in leap_s to the nearest mouse in range (crouched, carrying
## nothing), control locked; landing catches it (player_state.carried_item =
## "mouse", a short "catch" pause) or misses (it runs, a "stumble" pause).
## Carrying, interact delivers it to the fresh-catch pile (+1), gives it to a
## cat with a `gift` line (Sorrel), or with nothing in focus eats it.
##
## Areas: each area is one JSON file like data/world.json (the camp), listed
## in data/areas.json. An area has named `spawns` ({"pos", "facing"}) and
## `exits` ({"id", "rect", "to" (area id), "spawn" (spawn name there)}).
## Walking into an exit gives an "exit" event once; an exit only fires after
## Fern has stood clear of every exit (so arriving next to one, or on one,
## can never bounce her straight back). place_at_spawn() moves her.
##
## Camp landmarks: `spots` are things Fern can look at (the Leader's Rock, the
## leader's den): interact shows their strings.json line ("message" event).
## They take part in focus like the pile (nearest wins). A prop may be
## `"solid": false` (no collider) and `lift` px (drawn that far above its
## pos, which stays its y-sort point). A `perch`ed NPC stands up on something
## (the leader on the rock): drawn at pos, y-sorted `perch` px lower, never
## solid. NPCs without a dialogue file can't be talked to (no focus).
## `markers` (name -> point) and `zones` (name -> rect) are named places for
## later systems (Clan meetings): MeetingSpot, DeputySpot, GatherArea.
## A prop may list `solids` ([x, y, w, h] relative to its pos) instead of
## its footprint (the den clump: walls either side of its entrance). A spot
## may have a `label` (strings.json key shown with its prompt) and `enter`
## (an exit id: interact goes through that exit, like walking into it).
##
## Borders (Hunting Grounds 2): `stream` ({"points", "width", "bank",
## "solid_inset", "solid_step"}) is a strip of water along a polyline that
## runs left to right; colliders every solid_step px keep Fern on her side.
## `territory` ({"side": "north", "ramp", "plants"}) marks the far side as
## another Clan's ground: the painter uses its grass ramp there, and a line
## of plants (bracken) grows along the far bank (decor).
##
## Patrols: an NPC may be sent somewhere (send_npc(): it walks there in a
## straight line, then waits; `home` = back to where it started, and its own
## behaviour again) or follow Fern (follow(): `mode` "follow", follow_gap px
## apart along the trail of points she walked, `_trail`). Cats that walk
## like this aren't solid and can't be talked to. add_follower() adds a cat
## that isn't in this area's file (a patrol mate in the Hunting Grounds),
## right behind Fern.
##
## Scent marking (border patrols): `scent_spots` ({"id", "pos"}) are places
## along the border. Only the ones the running patrol wants (scent_wanted:
## id -> marked) show and take focus (focus id SCENT_PREFIX + id, kind
## "scent", nearest wins like the rest) while unmarked; interact leaves a
## mark: Fern is busy for mark_s, then a "scent" event names the spot.
##
## Dens (C.2): an area file with "interior" (den settings) and "door" is a
## room built by scripts/core/den_layout.gd: walls, the doorway exit, the
## "inside" and "nest" spawns, nests, the "Your nest." spot, decor slots
## (`interior` keeps the whole layout for the view). apply_interior()
## rebuilds it from new settings (the den_interior.gd Inspector exports).
##
## Stepping stones (the river crossing): a layout's `stones` (see
## scripts/core/stones.gd) are hop spots across a stream. The stone a hop
## would reach takes focus (STONE_PREFIX + id, kind "stone") when Fern stands
## on a stone or by a bank stone and aims at it (`aim`, the last way the stick
## pushed); interact hops there with the pounce leap. On a water stone the
## stick only aims. Landing on a stone with a "find" gives a "found" event.

const JsonData := preload("res://scripts/core/json_data.gd")
const CampDamage := preload("res://scripts/core/camp_damage.gd")
const Hunt := preload("res://scripts/core/hunt.gd")
const HuntTuning := preload("res://scripts/core/hunt_tuning.gd")
const PlayerState := preload("res://scripts/core/player_state.gd")
const DenLayout := preload("res://scripts/core/den_layout.gd")
const Stones := preload("res://scripts/core/stones.gd")
## What Fern carries after a catch (player_state.carried_item).
const MOUSE := "mouse"
const WORLD_PATH := "res://data/world.json"
const TUNING_PATH := "res://data/tuning.json"
## Longest distance the player moves in one collision sub-step (px).
const MAX_STEP_PX := 2.0
## Longest frame we simulate; slower frames are slowed down, not skipped.
const MAX_DT := 0.1

## Area id and display name (data/areas.json, the area file's "id" / "name").
var id := ""
var display_name := ""
var size := Vector2(480, 270)
## Where the player's footprint may be.
var bounds := Rect2()
var background := Color("#6fb35a")
## How far past the meadow's edge the forest is drawn and the camera may go
## (world px). The camera limits are the world grown by this.
var border := 0.0
## Art keys for the baked meadow floor and the forest tile around it.
var ground_art := ""
var forest_art := ""
## Worn path: polylines (world px) and their width.
var path_lines: Array[PackedVector2Array] = []
var path_width := 10.0
## The pond: {"art", "pos" (centre), "size", "rect" (solid), "lap_radius"}
## or empty.
var pond: Dictionary = {}
## Tall-grass blades Fern walks through. Each: {"art", "pos", "flip"}.
var tall_grass: Array[Dictionary] = []
var tall_grass_patches: Array[Rect2] = []

var player_pos := Vector2.ZERO
var player_vel := Vector2.ZERO
var player_footprint := Vector2(12, 5)
## 1 = facing right, -1 = facing left.
var facing := 1
var running := false
## Distance walked, for the view's walk animation.
var distance := 0.0

## Each: {"id", "art", "frames", "pos", "footprint", "talk_radius",
## "dialogue" (file path), "behavior" (sit / lie / pace / stand), "facing",
## "rect", and for pacers "path", "speed", "pause", "moving", "distance"}
var npcs: Array[Dictionary] = []
## Least gap (world px, x / y) between two NPCs' zones (footprint, or the
## whole pacing loop) and Fern's start: side-view cats are wider than their
## footprints, so closer than this their sprites overlap.
var npc_spacing := Vector2(24, 16)
## Flat decals under everything (Sorrel's sunny spot, the den, the trail
## out of an exit). Each: {"art", "pos" (centre), "flip"}
var ground: Array[Dictionary] = []
## id of the NPC the player is talking to, or "".
var talk_id := ""
## Each: {"art", "pos", "rect", "type", "flip", "shadow", "sway",
## "rustle", and for trees "canopy" + "canopy_offset"}. world.json "props"
## first (in order), then the generated tree line.
var props: Array[Dictionary] = []
## Each: {"art", "pos"}; cosmetic, placed with the seeded RNG.
var decor: Array[Dictionary] = []
## Collision rects (npc and prop footprints). Rebuilt when an NPC moves.
var solids: Array[Rect2] = []
var _prop_solids: Array[Rect2] = []
## What the player can interact with right now: an NPC id, PILE_ID (the
## fresh-catch pile), POND_ID, or "". The nearest one in range wins.
var focus_id := ""
const PILE_ID := "fresh_catch"
const POND_ID := "pond"
## Things to look at: each {"id", "rect", "talk_radius", "prompt" (where the
## paw prompt goes), "message" (strings.json key)}. Their ids are focus ids.
var spots: Array[Dictionary] = []
## Named points and rects (world px) for later systems: world.json
## "markers" (name -> [x, y]) and "zones" (name -> [x, y, w, h]).
var markers: Dictionary = {}
var zones: Dictionary = {}
## Things that can be wrecked here (layout "damageables": {"id", "kind",
## "at"}); their look comes from the layout through
## scripts/core/camp_damage.gd apply(), is_damaged() says which are now.
var damageables: Array[Dictionary] = []
## A den's room (den_layout.gd build()), or empty outdoors.
var interior: Dictionary = {}
var _den_tuning: Dictionary = {}
var _door: Dictionary = {}
## The fresh-catch pile: {"id", "art", "pos", "footprint", "rect",
## "talk_radius", "prey", "max", "shadow"} or empty. It never refills by
## itself: hunting is the only way (deliver()).
var pile: Dictionary = {}
## How close to the water's edge Fern must be to drink (world px).
var drink_radius := 12.0
## What Fern is busy doing ("eat", "drink" or ""), and seconds left. She
## can't move meanwhile.
var action := ""
var action_t := 0.0
## How long the current action lasts in all (for progress rings).
var action_total := 0.0
## Things Fern can pick up and carry home (the rebuild: layout "pickups":
## {"id", "item", "pos", "hold_s", "talk_radius"}); only those in
## `pickups_wanted` (id -> true; game.gd fills it) show and take focus.
## Focus id "pickup:<id>", kind "pickup". hold_s > 0: an action ("peel")
## that the player keeps the paw held for (cancel_peel() if let go).
var pickups: Array[Dictionary] = []
var pickups_wanted: Dictionary = {}
const PICKUP_PREFIX := "pickup:"
var _peeling := ""
## Places to clear while rebuilding (Part E; layout "clear_spots": {"id",
## "kind" (debris / scratch), "pos", "size", "presses", "talk_radius"});
## only those in `clear_wanted` (id -> presses done; game.gd fills it) take
## focus (id "clear:<id>", kind "clear"). Interact is an action ("drag"
## for debris, drag_s; "smooth" for scratched ground, smooth_s per press),
## then a "clear" event names the spot; game.gd counts it (rebuild.gd).
var clear_spots: Array[Dictionary] = []
var clear_wanted: Dictionary = {}
const CLEAR_PREFIX := "clear:"
var drag_s := 0.8
var smooth_s := 0.4
var _clearing := ""
## Pieces of the camp the rebuild takes away (props and ground decals with a
## layout "piece": debris, claw marks, bones): ids gone now (remove_piece():
## not drawn, not solid) and how much of each is still showing (0..1; the
## claw marks fade as the ground is smoothed). The view reads both.
var pieces_gone: Dictionary = {}
var piece_alpha: Dictionary = {}
## What Fern can carry and which of it is prey (tuning.json "carry").
var prey_items: Array = ["mouse"]
var eat_s := 1.6
var drink_s := 1.6
## Mice here (null in an area without prey_spots), and the shared hunting
## numbers (game.gd swaps in the Hunting autoload's, for the Inspector).
var hunt = null
var hunt_tuning = HuntTuning.new()
## Fern's carried item lives here (game.gd passes the Player autoload's).
var player_state = PlayerState.new()
## Crouched (stalking) this frame.
var crouching := false
## The leap of a pounce: {"from", "to", "t", "mouse"} or {}; a hop has
## "stone" (its target), "dur" and "height" in place of "mouse".
var leap: Dictionary = {}
## Stepping stones (null without "stones" in the layout).
var stones = null
const STONE_PREFIX := "stone:"
## The way Fern last aimed (the last stick direction): hops go that way.
var aim := Vector2.RIGHT
var _hunt_filled := false
## Named places Fern can appear: name -> {"pos", "facing"}. "start" is
## world.json's player.start.
var spawns: Dictionary = {}
## Each: {"id", "rect", "to", "spawn", "when"}. Walking into one gives an
## "exit" event. One with a "when" (flag -> value) is only there while
## `conditions` match it (a story-only exit), checked live.
var exits: Array[Dictionary] = []
## Something with matches(cond: Dictionary) -> bool (GameState's core):
## exits and spots with a "when" are open while it matches (game.gd sets
## it; null = every "when" counts as open, for tools and plain tests).
## Areas.load_world() also leaves out NPCs whose "when" doesn't match.
var conditions = null
## Story marks for the view: a trail of scent rings (world px) and a
## bobbing arrow (INF = none). game.gd sets them from the Story autoload.
var trail_marks: Array[Vector2] = []
## Lines Fern can't cross ("Too risky. Find somewhere to hide."): each
## {"rect", "message" (strings.json key), "when"}. Walking into one stops
## her and gives a "message" event (at most every barrier_every s).
var barriers: Array[Dictionary] = []
## Walk-and-talk spots (layout "talks"): each {"id", "rect", "when",
## "only_when", "lines" ([{"speaker", "text"}]: speech bubbles while Fern
## keeps walking, scripts/core/chatter.gd) or "cutscene" (a path: a stop
## talk in the dialogue box)}. talk_at_player() finds the one she is in;
## game.gd plays each once (Story.talks_done).
var talks: Array[Dictionary] = []
var barrier_every := 2.0
var _barrier_t := 0.0
var _barrier_hit := ""
## Layout "on_arrive": {"message", "when"} (or a list of them: the first
## open one counts, arrival()): game.gd says it on arrival.
var arrive_message: Dictionary = {}
var arrive_messages: Array = []
## Fern is hiding (a cutscene watched from cover): crouched, no control.
var hiding := false
## The story's night (flag "night", set by game.gd): the view tints the
## area dark blue. A stand-in until real day / night lighting.
var is_night := false
## A cutscene walks Fern here (INF = not walking): straight, no colliders.
var walk_to := Vector2.INF
var walk_speed_px := 30.0
var way_mark := Vector2.INF
var way_facing := 1
## False until Fern stands clear of every exit (set again on each exit).
var exits_armed := true
## Where prey will appear (next milestone): each {"id", "pos"}.
var prey_spots: Array[Dictionary] = []
## Optional colour grade for this area (palette.json grade keys ->
## colours), over the palette's own: the Hunting Grounds is more golden.
var grade: Dictionary = {}
## Gaps in the generated tree line: each [x, y, radius] (world px).
var tree_gaps: Array[Vector3] = []
## A stream along a polyline (left to right): {"points"
## (PackedVector2Array), "width", "bank"}, or empty. Solid all along.
var stream: Dictionary = {}
## Which side of the stream is another Clan's ("north"), or "" (no border).
var border_side := ""

## Places to scent-mark: each {"id", "pos", "rect", "talk_radius"}.
var scent_spots: Array[Dictionary] = []
## The running border patrol's spots here: id -> true once marked (game.gd
## fills it from the Patrols autoload). Others don't show.
var scent_wanted: Dictionary = {}
const SCENT_PREFIX := "scent:"
var mark_s := 1.2
var _marking := ""
## Fern's recent path (oldest first), for cats that follow her.
var _trail: Array[Vector2] = []
## Patrol mates' spacing along it and top speed (game.gd sets them from
## data/patrols.json).
var follow_gap := 20.0
var follow_speed := 150.0
var home_speed := 45.0
## NPCs that finished leaving this frame, and their events for step().
var _left: Array[String] = []
var _left_events: Array[Dictionary] = []
const TRAIL_STEP := 2.0
const TRAIL_MAX := 200

var walk_speed := 70.0
var run_speed := 125.0
var accel := 900.0
var decel := 1200.0

## The one RNG for anything world-related. Seeded from data, so a given
## world.json always gives the same world.
var rng := RandomNumberGenerator.new()


func _init(world_data: Dictionary = {}, tuning_data: Dictionary = {}) -> void:
	if world_data.is_empty():
		world_data = JsonData.load_dict(WORLD_PATH)
	if tuning_data.is_empty():
		tuning_data = JsonData.load_dict(TUNING_PATH)
	_load(world_data, tuning_data)


func _load(w: Dictionary, t: Dictionary) -> void:
	if w.has("damageables") and not w.has("_damage_applied"):
		# Nothing wrecked: intact looks, no debris (Areas.load_world applies
		# GameState's camp damage before this).
		w = CampDamage.new().apply(w)
	var p: Dictionary = t.get("player", {})
	walk_speed = float(p.get("walk_speed", walk_speed))
	run_speed = float(p.get("run_speed", run_speed))
	accel = float(p.get("accel", accel))
	decel = float(p.get("decel", decel))
	if t.has("hunt"):
		hunt_tuning = HuntTuning.new(t["hunt"])
	var nd: Dictionary = t.get("needs", {})
	eat_s = float(nd.get("eat_s", eat_s))
	mark_s = float(t.get("patrol", {}).get("mark_s", mark_s))
	drag_s = float(t.get("rebuild", {}).get("drag_s", drag_s))
	smooth_s = float(t.get("rebuild", {}).get("smooth_s", smooth_s))
	prey_items = t.get("carry", {}).get("prey", prey_items)
	drink_s = float(nd.get("drink_s", drink_s))

	id = str(w.get("id", ""))
	display_name = str(w.get("name", id))
	grade = w.get("grade", {})
	size = _vec(w.get("size", [480, 270]))
	var margin := float(w.get("edge_margin", 0))
	bounds = Rect2(Vector2(margin, margin), size - Vector2(margin, margin) * 2.0)
	background = Color(str(w.get("background", "#6fb35a")))
	border = float(w.get("border", 0))
	ground_art = str(w.get("ground_art", ""))
	forest_art = str(w.get("forest_art", ""))
	var pth: Dictionary = w.get("path", {})
	path_width = float(pth.get("width", path_width))
	for line in pth.get("lines", []):
		var pts := PackedVector2Array()
		for pt in line:
			pts.append(_vec(pt))
		path_lines.append(pts)

	var pl: Dictionary = w.get("player", {})
	player_pos = _vec(pl.get("start", [size.x / 2, size.y / 2]))
	player_footprint = _vec(pl.get("footprint", [12, 5]))
	spawns["start"] = {"pos": player_pos, "facing": int(pl.get("facing", 1))}
	var sp: Dictionary = w.get("spawns", {})
	for n: String in sp:
		spawns[n] = {"pos": _vec(sp[n].get("pos", [0, 0])), "facing": int(sp[n].get("facing", 1))}
	for e: Dictionary in w.get("exits", []):
		var r: Array = e.get("rect", [0, 0, 0, 0])
		exits.append({"id": str(e.get("id", "")), "rect": Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])),
			"to": str(e.get("to", "")), "spawn": str(e.get("spawn", "")), "when": e.get("when", {})})
	for ps: Dictionary in w.get("prey_spots", []):
		prey_spots.append({"id": str(ps.get("id", "")), "pos": _vec(ps.get("pos", [0, 0]))})
	for g in w.get("tree_line", {}).get("gaps", []):
		tree_gaps.append(Vector3(float(g[0]), float(g[1]), float(g[2])))

	for n: Dictionary in w.get("npcs", []):
		npcs.append(_make_npc(n))
	npc_spacing = _vec(w.get("npc_spacing", [24, 16]))
	_space_npcs()

	var types: Dictionary = w.get("prop_types", {})
	for pr: Dictionary in w.get("props", []):
		_add_prop(pr, types)
	_add_tree_line(w.get("tree_line", {}), types)
	var pd: Dictionary = w.get("pond", {})
	if not pd.is_empty():
		var c := _vec(pd.get("pos", [0, 0]))
		var sz := _vec(pd.get("size", [32, 16]))
		var inset := _vec(pd.get("footprint_inset", [4, 4]))
		pond = {"art": str(pd.get("art", "")), "pos": c, "size": sz,
			"rect": Rect2(c - sz / 2.0 + inset, sz - inset * 2.0),
			"lap_radius": float(pd.get("lap_radius", 40))}
		drink_radius = float(pd.get("drink_radius", drink_radius))
		_prop_solids.append(pond["rect"])
	_load_stream(w.get("stream", {}), w.get("territory", {}))
	if w.has("stones"):
		stones = Stones.new(w["stones"], t.get("hop", {}))
	var fc: Dictionary = w.get("fresh_catch", {})
	if not fc.is_empty():
		var fpos := _vec(fc.get("pos", [0, 0]))
		var ffp := _vec(fc.get("footprint", [18, 5]))
		var most := int(fc.get("max", 5))
		pile = {"id": PILE_ID, "art": str(fc.get("art", "")), "pos": fpos, "footprint": ffp,
			"rect": footprint_rect(fpos, ffp), "talk_radius": float(fc.get("talk_radius", 22)),
			"max": most, "prey": clampi(int(fc.get("prey", most)), 0, most),
			"shadow": str(fc.get("shadow", ""))}
		_prop_solids.append(pile["rect"])
	for sp_d: Dictionary in w.get("spots", []):
		var r: Array = sp_d.get("rect", [0, 0, 0, 0])
		var rect := Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		spots.append({"id": str(sp_d.get("id", "")), "rect": rect,
			"talk_radius": float(sp_d.get("talk_radius", 10)),
			"prompt": _vec(sp_d.get("prompt", [rect.get_center().x, rect.position.y])),
			"message": str(sp_d.get("message", "")),
			"label": str(sp_d.get("label", "")), "enter": str(sp_d.get("enter", "")),
			"event": str(sp_d.get("event", "")), "at": _vec(sp_d.get("at", [rect.get_center().x, rect.position.y])),
			"when": sp_d.get("when", {}), "only_when": sp_d.get("only_when", {})})
	for b: Dictionary in w.get("barriers", []):
		var br: Array = b.get("rect", [0, 0, 0, 0])
		barriers.append({"rect": Rect2(float(br[0]), float(br[1]), float(br[2]), float(br[3])),
			"message": str(b.get("message", "")), "when": b.get("when", {}), "only_when": b.get("only_when", {})})
	for tk: Dictionary in w.get("talks", []):
		var tr: Array = tk.get("rect", [0, 0, 0, 0])
		talks.append({"id": str(tk.get("id", "")), "rect": Rect2(float(tr[0]), float(tr[1]), float(tr[2]), float(tr[3])),
			"when": tk.get("when", {}), "only_when": tk.get("only_when", {}),
			"lines": tk.get("lines", []), "cutscene": str(tk.get("cutscene", ""))})
	var oa: Variant = w.get("on_arrive", {})
	arrive_messages = oa if oa is Array else ([oa] if not (oa as Dictionary).is_empty() else [])
	arrive_message = arrive_messages[0] if not arrive_messages.is_empty() else {}
	for ss: Dictionary in w.get("scent_spots", []):
		var spos := _vec(ss.get("pos", [0, 0]))
		scent_spots.append({"id": str(ss.get("id", "")), "pos": spos,
			"rect": Rect2(spos - Vector2(8, 2), Vector2(16, 4)), "talk_radius": float(ss.get("talk_radius", 14))})
	for pk: Dictionary in w.get("pickups", []):
		var ppos := _vec(pk.get("pos", [0, 0]))
		pickups.append({"id": str(pk.get("id", "")), "item": str(pk.get("item", "")), "pos": ppos,
			"rect": Rect2(ppos - Vector2(6, 2), Vector2(12, 4)), "talk_radius": float(pk.get("talk_radius", 12)),
			"hold_s": float(pk.get("hold_s", 0.0))})
	for cs: Dictionary in w.get("clear_spots", []):
		var cpos := _vec(cs.get("pos", [0, 0]))
		clear_spots.append({"id": str(cs.get("id", "")), "kind": str(cs.get("kind", "debris")), "pos": cpos,
			"rect": footprint_rect(cpos, _vec(cs.get("size", [16, 6]))), "talk_radius": float(cs.get("talk_radius", 10)),
			"presses": maxi(1, int(cs.get("presses", 1)))})
	var mk: Dictionary = w.get("markers", {})
	for n: String in mk:
		markers[n] = _vec(mk[n])
	for dm: Dictionary in w.get("damageables", []):
		damageables.append({"id": str(dm.get("id", "")), "kind": str(dm.get("kind", "")), "at": _vec(dm.get("at", [0, 0]))})
	var zn: Dictionary = w.get("zones", {})
	for n: String in zn:
		var r: Array = zn[n]
		zones[n] = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	_rebuild_solids()

	for g: Dictionary in w.get("ground", []):
		ground.append({"art": str(g.get("art", "")), "pos": _vec(g.get("pos", [0, 0])), "flip": bool(g.get("flip", false)), "piece": str(g.get("piece", ""))})

	var tg: Dictionary = w.get("tall_grass", {})
	rng.seed = int(tg.get("seed", 0))
	for patch: Dictionary in tg.get("patches", []):
		var r: Array = patch.get("rect", [0, 0, 0, 0])
		var rect := Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		tall_grass_patches.append(rect)
		for i in int(patch.get("count", 0)):
			# Denser in the middle: average two samples.
			var pos := Vector2(
				(rng.randf_range(rect.position.x, rect.end.x) + rng.randf_range(rect.position.x, rect.end.x)) / 2.0,
				rng.randf_range(rect.position.y, rect.end.y)).round()
			tall_grass.append({"art": str(tg.get("art", "")), "pos": pos, "flip": rng.randf() < 0.5})

	# Flowers grow in clusters (denser near the centre), never on the path.
	var fl: Dictionary = w.get("flowers", {})
	rng.seed = int(fl.get("seed", 0))
	for cl: Dictionary in fl.get("clusters", []):
		var centre := _vec(cl.get("pos", [0, 0]))
		var radius := float(cl.get("radius", 10))
		var colors: Array = cl.get("colors", ["yellow"])
		for i in int(cl.get("count", 0)):
			var pos := (centre + Vector2.from_angle(rng.randf() * TAU) * radius * sqrt(rng.randf()) * rng.randf_range(0.5, 1.0)).round()
			var col: String = colors[rng.randi_range(0, colors.size() - 1)]
			if _decor_spot_ok(pos):
				decor.append({"art": "decor.flower_" + col, "pos": pos})

	var d: Dictionary = w.get("decor", {})
	rng.seed = int(d.get("seed", 0))
	var items: Dictionary = d.get("items", {})
	for art: String in items:
		for i in int(items[art]):
			var pos := Vector2(rng.randi_range(4, int(size.x) - 4), rng.randi_range(8, int(size.y) - 2))
			if _decor_spot_ok(pos):
				decor.append({"art": art, "pos": pos})
	_scatter(w.get("scatter", {}), types)
	if not prey_spots.is_empty():
		hunt = Hunt.new(prey_spots, tall_grass_patches, int(w.get("hunt_seed", 1)), hunt_tuning)
	if w.has("interior"):
		_den_tuning = t.get("den", {})
		_door = w.get("door", {})
		border = float(_den_tuning.get("border", 40))
		apply_interior(w["interior"])
		place_at_spawn("start")
	exits_armed = not _on_exit()
	_update_focus()


## The stream (colliders along it) and the border's line of plants on the
## far bank.
func _load_stream(st: Dictionary, bd: Dictionary) -> void:
	if st.is_empty():
		return
	var pts := PackedVector2Array()
	for pt in st.get("points", []):
		pts.append(_vec(pt))
	if pts.size() < 2:
		return
	stream = {"points": pts, "width": float(st.get("width", 14)), "bank": float(st.get("bank", 3))}
	var half: float = stream["width"] / 2.0 - float(st.get("solid_inset", 2))
	var stp := maxf(2.0, float(st.get("solid_step", 8)))
	var x := pts[0].x
	while x < pts[pts.size() - 1].x:
		var y := stream_y(x + stp / 2.0)
		_prop_solids.append(Rect2(x - 0.5, y - half, stp + 1.0, half * 2.0))
		x += stp
	border_side = str(bd.get("side", ""))
	var pl: Dictionary = bd.get("plants", {})
	if border_side == "" or pl.is_empty():
		return
	var r := RandomNumberGenerator.new()
	r.seed = int(pl.get("seed", 0))
	var every := maxf(2.0, float(pl.get("every", 9)))
	var jit := float(pl.get("jitter", 3))
	var px := 2.0
	while px < size.x - 2.0:
		var bx := roundf(px + r.randf_range(-jit, jit))
		var by: float = stream_y(bx) - stream["width"] / 2.0 - float(pl.get("offset", 4)) - r.randf_range(0.0, jit)
		decor.append({"art": str(pl.get("art", "")), "pos": Vector2(bx, roundf(by))})
		px += every


## The stream's centre y at x (INF without a stream; clamped at its ends).
func stream_y(x: float) -> float:
	if stream.is_empty():
		return INF
	var pts: PackedVector2Array = stream["points"]
	if x <= pts[0].x:
		return pts[0].y
	for i in range(pts.size() - 1):
		if x <= pts[i + 1].x:
			var u := (x - pts[i].x) / maxf(0.001, pts[i + 1].x - pts[i].x)
			return lerpf(pts[i].y, pts[i + 1].y, u)
	return pts[pts.size() - 1].y


## Whether `p` is in the stream's water or on its bank (`grow` px of slack).
func in_stream(p: Vector2, grow: float = 0.0) -> bool:
	if stream.is_empty():
		return false
	return absf(p.y - stream_y(p.x)) <= stream["width"] / 2.0 + grow


## Whether `p` is past the border (on the far side of the stream).
func beyond_border(p: Vector2) -> bool:
	if border_side != "north" or stream.is_empty():
		return false
	return p.y < stream_y(p.x)


## True inside a den (no sky, no wind, earth underfoot).
func is_indoors() -> bool:
	return not interior.is_empty()


## (Re)builds this den's room from `settings` (den_layout.gd): size, walls,
## the doorway exit, spawns, nests, spots, markers, the trail. Fern stays
## where she is if she still fits, else goes to the "inside" spawn.
func apply_interior(settings: Dictionary) -> void:
	interior = DenLayout.build(settings, _den_tuning, _door)
	size = interior["size"]
	bounds = Rect2(Vector2.ZERO, size)
	_prop_solids = []
	for r: Rect2 in interior["walls"]:
		_prop_solids.append(r)
	for pr: Dictionary in props:
		if pr["solid"]:
			_prop_solids.append(pr["rect"])
	exits = [interior["exit"]]
	spawns = interior["spawns"].duplicate(true)
	spots = []
	for sp: Dictionary in interior["spots"]:
		var d: Dictionary = sp.duplicate()
		d["label"] = ""
		d["enter"] = ""
		d["event"] = ""
		spots.append(d)
	for n: String in interior["markers"]:
		markers[n] = interior["markers"][n]
	path_lines = []
	var pts := PackedVector2Array()
	for pt in interior["trail"]:
		pts.append(_vec(pt))
	path_lines.append(pts)
	path_width = interior["trail_width"]
	# Den cats lying in their nests ("nest": index in the layout's npcs).
	var nests: Array = interior["nests"]
	for npc in npcs:
		var ni := int(npc.get("nest", -1))
		if ni >= 0 and ni < nests.size():
			npc["pos"] = nests[ni]["pos"]
			npc["rect"] = footprint_rect(npc["pos"], npc["footprint"])
	_rebuild_solids()
	var pr := player_rect()
	if not bounds.encloses(pr) or solids.any(func(r: Rect2) -> bool: return r.intersects(pr)):
		place_at_spawn("inside")
	_update_focus()


## Random fill for an area: decor (tufts, flowers) and small props (rocks)
## inside rects, never on the path, a collider, an exit or a spawn point.
## world.json "scatter": {"seed", "areas": [{"rect": [x, y, w, h],
## "decor": {art key: count}, "props": {prop type: count}}]}. Important
## things are placed by hand in "props"; this only fills in.
func _scatter(sc: Dictionary, types: Dictionary) -> void:
	if sc.is_empty():
		return
	rng.seed = int(sc.get("seed", 0))
	for a: Dictionary in sc.get("areas", []):
		var r: Array = a.get("rect", [0, 0, size.x, size.y])
		var rect := Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		var items: Dictionary = a.get("decor", {})
		for art: String in items:
			for i in int(items[art]):
				var pos := _random_in(rect)
				if _decor_spot_ok(pos) and not _near_solid(Rect2(pos - Vector2(2, 2), Vector2(4, 3))):
					decor.append({"art": art, "pos": pos})
		var props_in: Dictionary = a.get("props", {})
		for kind: String in props_in:
			var fp := _vec(types.get(kind, {}).get("footprint", [8, 4]))
			for i in int(props_in[kind]):
				# A few tries per prop; a crowded rect just gets fewer.
				for attempt in 8:
					var pos := _random_in(rect)
					var fr := footprint_rect(pos, fp)
					if _decor_spot_ok(pos) and not on_path(pos, fp.x / 2.0 + 2.0) and not _near_solid(fr.grow(10.0)) and _clear_of_paths_in(fr.grow(12.0)):
						_add_prop({"type": kind, "pos": [pos.x, pos.y], "flip": rng.randf() < 0.5}, types)
						break
	_rebuild_solids()


func _random_in(rect: Rect2) -> Vector2:
	return Vector2(rng.randf_range(rect.position.x, rect.end.x), rng.randf_range(rect.position.y, rect.end.y)).round()


func _near_solid(r: Rect2) -> bool:
	for s in _prop_solids:
		if s.intersects(r):
			return true
	for npc in npcs:
		if npc_zone(npc).intersects(r):
			return true
	return false


## Clear of exits and spawn points (so nothing ever blocks the way in or out).
func _clear_of_paths_in(r: Rect2) -> bool:
	for e in exits:
		if (e["rect"] as Rect2).grow(16.0).intersects(r):
			return false
	for n: String in spawns:
		if footprint_rect(spawns[n]["pos"], player_footprint).grow(16.0).intersects(r):
			return false
	return true


## Puts Fern at spawn `name`, standing still and facing its way. Exits stay
## quiet until she has stepped clear of them. False (and nothing moves) if
## there is no such spawn.
func place_at_spawn(name: String) -> bool:
	if not spawns.has(name):
		return false
	player_pos = spawns[name]["pos"]
	player_vel = Vector2.ZERO
	running = false
	facing = 1 if int(spawns[name]["facing"]) >= 0 else -1
	talk_id = ""
	action = ""
	action_t = 0.0
	_marking = ""
	leap = {}
	exits_armed = not _on_exit()
	reset_trail()
	_update_focus()
	return true


## The exit Fern's footprint touches, or {}.
## Whether barrier `b` stands now: its "when" matches (or there are no
## conditions), and its "only_when" (if any) matches real conditions
## (a barrier tools and plain tests never meet: "stay in camp").
func barrier_up(b: Dictionary) -> bool:
	var only: Dictionary = b.get("only_when", {})
	if not only.is_empty() and (conditions == null or not conditions.matches(only)):
		return false
	return is_open(b)


## The arrival line that counts now (the first open "on_arrive"), or {}.
func arrival() -> Dictionary:
	for a: Dictionary in arrive_messages:
		if is_open(a):
			return a
	return {}


## Walks Fern (a cutscene) straight to `to` at `speed` px/s, through
## anything; walking() is true until she is there.
func walk_player(to: Vector2, speed: float) -> void:
	walk_to = to
	walk_speed_px = maxf(1.0, speed)


func walking() -> bool:
	return walk_to != Vector2.INF


func _step_walk(dt: float) -> void:
	var next := player_pos.move_toward(walk_to, walk_speed_px * dt)
	var d := next - player_pos
	if absf(d.x) > 0.001:
		facing = 1 if d.x > 0.0 else -1
	player_vel = d / maxf(dt, 0.0001)
	distance += d.length()
	player_pos = next
	_record_trail()
	if player_pos.distance_to(walk_to) < 0.5:
		player_pos = walk_to
		walk_to = Vector2.INF
		player_vel = Vector2.ZERO


## Whether an exit or spot with a "when" is there now (see `conditions`).
func is_open(entry: Dictionary) -> bool:
	# "only_when": only with real conditions that match (tools and plain
	# tests never meet it: the raid's wake spots).
	var only: Dictionary = entry.get("only_when", {})
	if not only.is_empty() and (conditions == null or not conditions.matches(only)):
		return false
	var cond: Dictionary = entry.get("when", {})
	return cond.is_empty() or conditions == null or conditions.matches(cond)


## The first open walk-and-talk spot Fern stands in whose id isn't in
## `done` (an id -> anything Dictionary or an Array of ids), or {}.
func talk_at_player(done: Variant = []) -> Dictionary:
	for t in talks:
		if (t["rect"] as Rect2).has_point(player_pos) and is_open(t) and not done.has(t["id"]):
			return t
	return {}


func exit_at_player() -> Dictionary:
	var pr := player_rect()
	for e in exits:
		if is_open(e) and (e["rect"] as Rect2).intersects(pr):
			return e
	return {}


func _on_exit() -> bool:
	return not exit_at_player().is_empty()


func _check_exits(events: Array[Dictionary]) -> void:
	var e := exit_at_player()
	if e.is_empty():
		exits_armed = true
		return
	if exits_armed and not is_talking() and not is_busy():
		exits_armed = false
		events.append({"type": "exit", "id": e["id"], "to": e["to"], "spawn": e["spawn"]})


## An NPC from a layout "npcs" entry (see _load()).
func _make_npc(n: Dictionary) -> Dictionary:
	var npc := {
		"id": str(n.get("id", "")),
		"art": str(n.get("art", "")),
		"frames": int(n.get("frames", 1)),
		"pos": _vec(n.get("pos", [0, 0])),
		"footprint": _vec(n.get("footprint", [16, 6])),
		"talk_radius": float(n.get("talk_radius", 22)),
		"dialogue": str(n.get("dialogue", "")),
		"behavior": str(n.get("behavior", "stand")),
		"facing": int(n.get("facing", 1)),
		"gift": str(n.get("gift", "")),
		"perch": float(n.get("perch", 0)),
		"rest": str(n.get("rest", "")),
		"nest": int(n.get("nest", -1)),
		# A cat Fern can walk up to that isn't for talking: interact
		# gives this event (the raid's rogues: "shove").
		"event": str(n.get("event", "")),
		# Cosmetic, for the view: something in its mouth (an art key),
		# and its work fx ("fern" bits, "dirt" clods).
		"carry": str(n.get("carry", "")),
		"work": str(n.get("work", "")),
		# Cosmetic: its own fidgets instead of its cat's (cats.json).
		"fidgets": n.get("fidgets", []),
		"fidget_after_s": float(n.get("fidget_after_s", -1.0)),
		"moving": false,
		"distance": 0.0,
	}
	var path: Array[Vector2] = []
	for pt in n.get("path", []):
		path.append(_vec(pt))
	if not path.is_empty():
		npc["path"] = path
		npc["pos"] = path[0]
		npc["leg"] = 1 % path.size()
		npc["speed"] = float(n.get("speed", 16))
		npc["pause"] = float(n.get("pause", 0.8))
		npc["wait"] = npc["pause"]
	npc["rect"] = footprint_rect(npc["pos"], npc["footprint"])
	return npc


## Adds an NPC from a layout entry while the area runs (a cat woken by the
## raid; its "pos", or `at`). Not spaced. Returns it ({} if the id is taken).
func add_npc(entry: Dictionary, at: Vector2 = Vector2.INF) -> Dictionary:
	if not npc_by_id(str(entry.get("id", ""))).is_empty():
		return {}
	var npc := _make_npc(entry)
	if at != Vector2.INF:
		npc.erase("path")
		npc["pos"] = at
		npc["rect"] = footprint_rect(at, npc["footprint"])
	npcs.append(npc)
	_rebuild_solids()
	return npc


func _add_prop(pr: Dictionary, types: Dictionary) -> void:
	var spec: Dictionary = types.get(str(pr.get("type", "")), {}).duplicate()
	spec.merge(pr, true)
	var prop := {
		"type": str(spec.get("type", "")),
		"art": str(spec.get("art", "")),
		"pos": _vec(spec.get("pos", [0, 0])),
		"flip": bool(spec.get("flip", false)),
		"shadow": str(spec.get("shadow", "")),
		"sway": str(spec.get("sway", "")),
		"rustle": bool(spec.get("rustle", false)),
		"trunk": bool(spec.get("trunk", true)),
		"solid": bool(spec.get("solid", true)),
		"lift": float(spec.get("lift", 0)),
		"piece": str(spec.get("piece", "")),
	}
	if spec.has("canopy"):
		prop["canopy"] = str(spec["canopy"])
		prop["canopy_offset"] = _vec(spec.get("canopy_offset", [0, 0]))
	prop["rect"] = footprint_rect(prop["pos"], _vec(spec.get("footprint", [16, 6])))
	props.append(prop)
	if spec.has("solids"):
		for r: Array in spec["solids"]:
			_prop_solids.append(Rect2(prop["pos"] + Vector2(float(r[0]), float(r[1])), Vector2(float(r[2]), float(r[3]))))
	elif prop["solid"]:
		_prop_solids.append(prop["rect"])
		prop["solid_rects"] = [prop["rect"]]


## Trees all round the meadow, so the edge is a wood, not a cliff: a row
## along the top (Fern walks in front of the trunks), and rows just past the
## bottom, left and right edges whose canopies hang over the meadow.
func _add_tree_line(tl: Dictionary, types: Dictionary) -> void:
	if tl.is_empty():
		return
	var r := RandomNumberGenerator.new()
	r.seed = int(tl.get("seed", 0))
	var spacing := float(tl.get("spacing", 30))
	var jitter := float(tl.get("jitter", 6))
	var kinds: Array = tl.get("types", [])
	if kinds.is_empty():
		return
	var spots: Array[Vector2] = []
	var x := -spacing
	while x <= size.x + spacing:
		spots.append(Vector2(x, float(tl.get("top_y", 8))))
		spots.append(Vector2(x + spacing / 2.0, float(tl.get("bottom_y", size.y + 30))))
		x += spacing
	var y := spacing / 2.0
	while y <= size.y + spacing:
		spots.append(Vector2(float(tl.get("left_x", -16)), y))
		spots.append(Vector2(float(tl.get("right_x", size.x + 16)), y + spacing / 3.0))
		y += spacing
	for p in spots:
		var j := Vector2(r.randf_range(-jitter, jitter), r.randf_range(-jitter, jitter) * 0.5)
		# Only the top row stands in the meadow; the others are canopies
		# over the forest floor (no trunk, no shadow).
		var inside := p.y >= 0.0 and p.y < size.y and p.x >= 0.0 and p.x <= size.x
		if _in_tree_gap(p):
			continue
		_add_prop({"type": kinds[r.randi_range(0, kinds.size() - 1)], "pos": [roundf(p.x + j.x), roundf(p.y + j.y)], "flip": r.randf() < 0.5, "trunk": inside}, types)


## Inside one of tree_line "gaps" (where a path leaves the area).
func _in_tree_gap(p: Vector2) -> bool:
	for g in tree_gaps:
		if p.distance_to(Vector2(g.x, g.y)) <= g.z:
			return true
	return false


func _decor_spot_ok(p: Vector2) -> bool:
	if on_path(p, 2.0) or in_stream(p, 3.0):
		return false
	if not pond.is_empty() and Rect2(pond["pos"] - pond["size"] / 2.0, pond["size"]).grow(3).has_point(p):
		return false
	if not pile.is_empty() and Rect2(pile["pos"] - Vector2(16, 16), Vector2(32, 18)).has_point(p):
		return false
	return true


## Whether `p` is on the worn path (`grow` px of slack).
func on_path(p: Vector2, grow: float = 0.0) -> bool:
	var half := path_width / 2.0 + grow
	for line in path_lines:
		for i in range(line.size() - 1):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])) <= half:
				return true
	return false


## What Fern is standing on: "path" or "grass" (footstep sounds).
func surface() -> String:
	return "path" if is_indoors() or on_path(player_pos) else "grass"


## Whether Fern's feet are in a tall-grass patch.
func in_tall_grass() -> bool:
	for r in tall_grass_patches:
		if r.has_point(player_pos):
			return true
	return false


## Index into props of a rustly prop (bush) Fern is brushing against, or -1.
func brushing_prop() -> int:
	var pr := player_rect().grow(2.0)
	for i in props.size():
		if props[i]["rustle"] and pr.intersects(props[i]["rect"]):
			return i
	return -1


## Distance from Fern to the pond's water edge (INF without a pond).
func pond_distance() -> float:
	if pond.is_empty():
		return INF
	return distance_to_rect(pond["rect"])


## The area the camera may show: the meadow plus the forest border.
## The ground an NPC can stand on: its footprint, or its whole pacing loop.
func npc_zone(npc: Dictionary) -> Rect2:
	var r: Rect2 = footprint_rect(npc["pos"], npc["footprint"])
	for pt: Vector2 in npc.get("path", []):
		r = r.merge(footprint_rect(pt, npc["footprint"]))
	return r


## True when zones `a` and `b` are at least npc_spacing apart on x or on y.
func zones_apart(a: Rect2, b: Rect2) -> bool:
	var dx := maxf(a.position.x - b.end.x, b.position.x - a.end.x)
	var dy := maxf(a.position.y - b.end.y, b.position.y - a.end.y)
	return dx >= npc_spacing.x or dy >= npc_spacing.y


## Keeps NPCs from spawning on top of each other (or of Fern): an NPC too
## close to one placed before it moves sideways, a little further each try,
## and a warning names it so world.json can be fixed.
func _space_npcs() -> void:
	var taken: Array[Rect2] = [footprint_rect(player_pos, player_footprint)]
	for npc in npcs:
		if int(npc.get("nest", -1)) >= 0:
			continue  # a den cat in its nest (placed by apply_interior)
		var shift := Vector2.ZERO
		var tries := 0
		while tries < 40 and not taken.all(func(r: Rect2) -> bool: return zones_apart(_shifted_zone(npc, shift), r)):
			tries += 1
			shift = Vector2(8.0 * ceili(tries / 2.0) * (1 if tries % 2 == 1 else -1), 0)
		if shift != Vector2.ZERO and tries < 40:
			push_warning("world.json: NPC '%s' too close to another; moved %s" % [npc["id"], shift])
			npc["pos"] += shift
			if npc.has("path"):
				var moved: Array[Vector2] = []
				for pt: Vector2 in npc["path"]:
					moved.append(pt + shift)
				npc["path"] = moved
			npc["rect"] = footprint_rect(npc["pos"], npc["footprint"])
		taken.append(npc_zone(npc))


func _shifted_zone(npc: Dictionary, shift: Vector2) -> Rect2:
	var r := npc_zone(npc)
	r.position += shift
	return r


func camera_bounds() -> Rect2:
	return Rect2(Vector2.ZERO, size).grow(border)


static func footprint_rect(feet: Vector2, fp: Vector2) -> Rect2:
	return Rect2(feet.x - fp.x / 2.0, feet.y - fp.y, fp.x, fp.y)


## The part of the world a camera of `view_size` shows: centred on the
## player, clamped to camera_bounds() (the meadow plus the forest border:
## the camera limits). If the view is bigger than that on an axis, it is
## centred (the forest is drawn further out, so it still fills the view).
## Whole pixels, so pixel art stays crisp.
## `center` (world px) overrides the point to centre on (the view frames a
## conversation above the dialogue box with it).
## `whole` = false leaves the position unrounded (game.gd rounds it itself).
func camera_rect(view_size: Vector2, center: Vector2 = Vector2.INF, whole: bool = true) -> Rect2:
	if center == Vector2.INF:
		center = player_pos - Vector2(0, player_footprint.y * 2.0)
	var top_left := center - view_size / 2.0
	var lim := camera_bounds()
	for axis in 2:
		if view_size[axis] >= lim.size[axis]:
			top_left[axis] = lim.position[axis] + (lim.size[axis] - view_size[axis]) / 2.0
		else:
			top_left[axis] = clampf(top_left[axis], lim.position[axis], lim.end[axis] - view_size[axis])
	return Rect2(top_left.floor() if whole else top_left, view_size)


func player_rect() -> Rect2:
	return footprint_rect(player_pos, player_footprint)


func speed() -> float:
	return player_vel.length()


## Advances the world by dt seconds. `move` is the wanted direction; its
## length (0..1) scales speed, so a half-pushed stick walks slowly. `crouch`
## stalks at hunt_tuning.crouch_speed (no trotting).
func step(dt: float, move: Vector2, run: bool, crouch: bool = false) -> Array[Dictionary]:
	dt = clampf(dt, 0.0, MAX_DT)
	var events: Array[Dictionary] = []
	if is_talking() or is_busy() or is_leaping():
		move = Vector2.ZERO
		run = false
	crouching = (crouch or hiding) and not is_talking()
	if move.length() > 0.1:
		aim = move.normalized()
	if stones != null and stones.is_perched():
		# On a stone in the water: the stick only aims.
		if absf(move.x) > 0.01:
			facing = 1 if move.x > 0.0 else -1
		move = Vector2.ZERO
		run = false
		crouching = false
		player_vel = Vector2.ZERO
		var was := focus_id
		_update_focus()
		if focus_id != was:
			events.append({"type": "focus", "id": focus_id})
	if hiding:
		move = Vector2.ZERO
		run = false
	if crouching:
		run = false
	if is_busy():
		action_t = maxf(0.0, action_t - dt)
		if action_t <= 0.0:
			events.append({"type": "action_done", "action": action})
			if action == "mark" and _marking != "":
				scent_wanted[_marking] = true
				events.append({"type": "scent", "id": _marking})
				_marking = ""
			if action == "peel" and _peeling != "":
				events.append_array(_pick_up(pickup_by_id(_peeling)))
				_peeling = ""
			if (action == "drag" or action == "smooth") and _clearing != "":
				var cs := clear_by_id(_clearing)
				events.append({"type": "clear", "id": _clearing, "kind": cs.get("kind", ""), "pos": cs.get("pos", player_pos)})
				_clearing = ""
			action = ""
			_update_focus()
	_step_npcs(dt)
	events.append_array(_left_events)
	_left_events.clear()
	if is_leaping():
		_step_leap(dt, events)
		_step_hunt(dt, true, events)
		return events
	if walking():
		_step_walk(dt)
		return events
	if move.length() > 1.0:
		move = move.normalized()
	running = run and move.length() > 0.0
	var top := run_speed if running else walk_speed
	if crouching:
		top = hunt_tuning.crouch_speed
	var target := move * top
	var rate := accel if target.length() > 0.0 else decel
	player_vel = player_vel.move_toward(target, rate * dt)
	if absf(move.x) > 0.01:
		facing = 1 if move.x > 0.0 else -1

	var travel := player_vel * dt
	var steps := maxi(1, ceili(travel.length() / MAX_STEP_PX))
	var before := player_pos
	for i in steps:
		_move_axis(Vector2(travel.x / steps, 0.0))
		_move_axis(Vector2(0.0, travel.y / steps))
	distance += before.distance_to(player_pos)
	_record_trail()

	var old_focus := focus_id
	_update_focus()
	if focus_id != old_focus:
		events.append({"type": "focus", "id": focus_id})
	_check_exits(events)
	_barrier_t = maxf(0.0, _barrier_t - dt)
	if _barrier_hit != "":
		if _barrier_t <= 0.0:
			events.append({"type": "message", "key": _barrier_hit, "barrier": true})
			_barrier_t = barrier_every
		_barrier_hit = ""
	_step_hunt(dt, speed() >= hunt_tuning.still_speed, events)
	return events


func _step_hunt(dt: float, moving: bool, events: Array[Dictionary]) -> void:
	if hunt == null:
		return
	hunt.tuning = hunt_tuning
	if not _hunt_filled:
		_hunt_filled = true
		events.append_array(hunt.fill(player_pos))
	events.append_array(hunt.step(dt, {"pos": player_pos, "moving": moving, "crouched": crouching}))


# --- Hunting


func is_leaping() -> bool:
	return not leap.is_empty()


func carrying() -> String:
	return player_state.carried_item if player_state != null else ""


## Carrying prey (eaten, given, put on the pile), not a building material.
func carrying_prey() -> bool:
	return carrying() != "" and prey_items.has(carrying())


func pickup_by_id(pid: String) -> Dictionary:
	for pk in pickups:
		if pk["id"] == pid and pid != "":
			return pk
	return {}


func clear_by_id(cid: String) -> Dictionary:
	for cs in clear_spots:
		if cs["id"] == cid and cid != "":
			return cs
	return {}


## Takes the camp's piece `piece` away (debris dragged aside, smoothed
## ground, the bones by the pile): its props and decals are no longer drawn
## (the view hides them) and no longer solid; a clear spot of that id no
## longer wants clearing.
func remove_piece(piece: String) -> void:
	if piece == "" or pieces_gone.has(piece):
		return
	pieces_gone[piece] = true
	piece_alpha[piece] = 0.0
	clear_wanted.erase(piece)
	for pr: Dictionary in props:
		if pr.get("piece", "") == piece:
			for r in pr.get("solid_rects", []):
				_prop_solids.erase(r)
			pr["solid_rects"] = []
	_rebuild_solids()
	_update_focus()


## How much of piece `piece` still shows (0..1): a scratch fades as it is
## smoothed.
func set_piece_alpha(piece: String, a: float) -> void:
	piece_alpha[piece] = clampf(a, 0.0, 1.0)


## Fern takes pickup `pk` in her mouth: it's gone from the ground.
func _pick_up(pk: Dictionary) -> Array[Dictionary]:
	if pk.is_empty():
		return []
	player_state.carried_item = pk["item"]
	pickups_wanted.erase(pk["id"])
	_update_focus()
	return [{"type": "pickup", "id": pk["id"], "item": pk["item"], "pos": pk["pos"]}]


## The player let go of the paw while peeling: nothing taken.
func cancel_peel() -> bool:
	if action != "peel":
		return false
	action = ""
	action_t = 0.0
	_peeling = ""
	_update_focus()
	return true


## The mouse a pounce would go for now ({} if none): crouched, carrying
## nothing, not mid-leap / talk / meal, a mouse within pounce_range.
func pounce_target() -> Dictionary:
	if hunt == null or not crouching or carrying() != "" or is_talking() or is_busy() or is_leaping():
		return {}
	return hunt.pounce_target(player_pos)


func can_pounce() -> bool:
	return not pounce_target().is_empty()


## Leaps at the nearest mouse in range. Lands where the mouse is (or as near
## as the colliders allow) after leap_s; see _step_leap().
func pounce() -> Array[Dictionary]:
	var m := pounce_target()
	if m.is_empty():
		return []
	var to := _landing_spot(m["pos"])
	leap = {"from": player_pos, "to": to, "t": 0.0, "mouse": m["id"]}
	player_vel = Vector2.ZERO
	running = false
	if absf(to.x - player_pos.x) >= 1.0:
		facing = 1 if to.x > player_pos.x else -1
	return [{"type": "pounce", "id": m["id"], "to": to}]


## How high Fern is in her leap (world px, 0 on the ground).
func leap_height() -> float:
	if not is_leaping():
		return 0.0
	var u := clampf(leap["t"] / maxf(0.01, float(leap.get("dur", hunt_tuning.leap_s))), 0.0, 1.0)
	return float(leap.get("height", hunt_tuning.leap_height)) * 4.0 * u * (1.0 - u)


## Where on the line to `target` Fern can land without standing in a collider.
func _landing_spot(target: Vector2) -> Vector2:
	var from := player_pos
	for i in range(10, -1, -1):
		var p := from.lerp(target, i / 10.0)
		var r := footprint_rect(p, player_footprint)
		if bounds.encloses(r) and not solids.any(func(s: Rect2) -> bool: return s.intersects(r)):
			return p
	return from


func _step_leap(dt: float, events: Array[Dictionary]) -> void:
	leap["t"] += dt
	var u := clampf(leap["t"] / maxf(0.01, float(leap.get("dur", hunt_tuning.leap_s))), 0.0, 1.0)
	var before := player_pos
	player_pos = (leap["from"] as Vector2).lerp(leap["to"], u)
	distance += before.distance_to(player_pos)
	if u < 1.0:
		return
	if leap.has("stone"):
		_land_hop(events)
		return
	var id: int = leap["mouse"]
	leap = {}
	var caught: bool = hunt != null and hunt.land(id)
	if caught:
		player_state.carried_item = MOUSE
		_begin_action("catch", hunt_tuning.catch_s, player_pos + Vector2(facing, 0))
		events.append({"type": "catch", "id": id})
	else:
		_begin_action("stumble", hunt_tuning.stumble_s, player_pos + Vector2(facing, 0))
		events.append({"type": "miss", "id": id})
	_update_focus()


## Hops to stepping stone `id` (if a hop from where Fern is can reach it):
## the pounce leap, hop_s long; control is locked until she lands.
func hop(id: String) -> Array[Dictionary]:
	if stones == null or is_talking() or is_busy() or is_leaping():
		return []
	var st: Dictionary = stones.by_id(id)
	if st.is_empty() or not stones.neighbours(stones.anchor(player_pos)).has(st):
		return []
	var to: Vector2 = st["pos"]
	leap = {"from": player_pos, "to": to, "t": 0.0, "stone": id, "dur": stones.hop_s, "height": stones.hop_height}
	stones.perch = ""
	player_vel = Vector2.ZERO
	running = false
	if absf(to.x - player_pos.x) >= 1.0:
		facing = 1 if to.x > player_pos.x else -1
	focus_id = ""
	return [{"type": "hop", "id": id, "to": to}]


func _land_hop(events: Array[Dictionary]) -> void:
	var id: String = leap["stone"]
	player_pos = leap["to"]
	leap = {}
	var item: String = stones.land(id)
	events.append({"type": "hop_land", "id": id, "pos": player_pos, "bank": not stones.is_perched()})
	if item != "":
		events.append({"type": "found", "item": item, "id": id})
	_update_focus()


## Eats what Fern carries (the phone's Eat button; interact with nothing in
## focus does the same): +hunger like a bite from the pile.
func eat_carried(needs = null) -> Array[Dictionary]:
	if not carrying_prey() or is_talking() or is_busy() or is_leaping():
		return []
	if needs != null and needs.is_full():
		return [{"type": "message", "key": "needs.not_hungry"}]
	player_state.carried_item = ""
	if needs != null:
		needs.eat()
	_begin_action("eat", eat_s, player_pos + Vector2(facing, 0))
	return [{"type": "eat", "carried": true}]


## The player pressed interact, on whatever has focus:
## - an NPC: starts talking; a "talk" event with its dialogue file.
## - the fresh-catch pile: eats one prey ("eat", needs.eat()), or a
##   "message" (strings.json key) when the pile is empty or Fern is full.
## - the pond: drinks ("drink", needs.drink()); it never runs out.
## Eating and drinking face the thing and lock movement for eat_s / drink_s.
## `needs` is a scripts/core/needs.gd (null: eat / drink change nothing).
func interact(needs = null) -> Array[Dictionary]:
	if is_talking() or is_busy() or is_leaping():
		return []
	if focus_id.begins_with(STONE_PREFIX):
		return hop(focus_id.trim_prefix(STONE_PREFIX))
	if focus_id.begins_with(CLEAR_PREFIX):
		# Dragging debris aside or smoothing the ground: Fern's paws, so
		# carrying something doesn't stop her.
		var cs := clear_by_id(focus_id.trim_prefix(CLEAR_PREFIX))
		_clearing = cs["id"]
		var kind := "drag" if cs["kind"] == "debris" else "smooth"
		_begin_action(kind, drag_s if kind == "drag" else smooth_s, cs["pos"])
		return [{"type": "clearing", "id": cs["id"], "kind": cs["kind"], "pos": cs["pos"]}]
	if focus_id.begins_with(PICKUP_PREFIX):
		var pk := pickup_by_id(focus_id.trim_prefix(PICKUP_PREFIX))
		if carrying() != "":
			return [{"type": "message", "key": "rebuild.mouth_full"}]
		if float(pk["hold_s"]) > 0.0:
			_peeling = pk["id"]
			_begin_action("peel", pk["hold_s"], pk["pos"])
			return [{"type": "peeling", "id": pk["id"], "pos": pk["pos"]}]
		_begin_action("drop", 0.3, pk["pos"])
		return _pick_up(pk)
	if carrying() != "" and not carrying_prey():
		# A building material: only a repair spot takes it.
		if focus_id == PILE_ID:
			return [{"type": "message", "key": "rebuild.not_prey"}]
		var mspot := spot_by_id(focus_id)
		if not mspot.is_empty() and mspot["event"] != "":
			return [{"type": mspot["event"], "spot": mspot["id"], "at": mspot["at"]}]
		if focus_id == "":
			return []
	if carrying_prey():
		var gift := npc_by_id(focus_id)
		if focus_id == PILE_ID:
			return _deliver()
		if not gift.is_empty() and gift["gift"] != "":
			player_state.carried_item = ""
			begin_talk(gift["id"])
			end_talk()
			_begin_action("drop", 0.4, gift["pos"])
			return [{"type": "give", "id": gift["id"]}, {"type": "message", "key": gift["gift"]}]
		if focus_id == "":
			return eat_carried(needs)
	if focus_id.begins_with(SCENT_PREFIX):
		var ss := scent_by_id(focus_id.trim_prefix(SCENT_PREFIX))
		_marking = ss["id"]
		_begin_action("mark", mark_s, ss["pos"])
		return [{"type": "marking", "id": ss["id"], "pos": ss["pos"]}]
	if focus_id == PILE_ID:
		if needs != null and needs.is_full():
			return [{"type": "message", "key": "needs.not_hungry"}]
		if pile["prey"] <= 0:
			return [{"type": "message", "key": "needs.pile_empty"}]
		pile["prey"] -= 1
		if needs != null:
			needs.eat()
		_begin_action("eat", eat_s, pile["pos"])
		return [{"type": "eat", "prey": pile["prey"]}, {"type": "pile", "prey": pile["prey"]}]
	var spot := spot_by_id(focus_id)
	if not spot.is_empty() and spot["event"] != "":
		# A story spot (hide behind the log): game.gd acts on it.
		return [{"type": spot["event"], "spot": spot["id"], "at": spot["at"]}]
	if not spot.is_empty() and spot["enter"] != "":
		# A doorway: go in, as if walking into its exit.
		for e: Dictionary in exits:
			if e["id"] == spot["enter"]:
				exits_armed = false
				player_vel = Vector2.ZERO
				return [{"type": "exit", "id": e["id"], "to": e["to"], "spawn": e["spawn"]}]
	if not spot.is_empty():
		if absf(spot["prompt"].x - player_pos.x) >= 2.0:
			facing = 1 if spot["prompt"].x > player_pos.x else -1
		return [{"type": "message", "key": spot["message"], "spot": spot["id"]}]
	if focus_id == POND_ID:
		if needs != null:
			needs.drink()
		_begin_action("drink", drink_s, pond_point())
		return [{"type": "drink", "pos": pond_point()}]
	var npc := npc_by_id(focus_id)
	if not npc.is_empty() and str(npc.get("event", "")) != "":
		player_vel = Vector2.ZERO
		return [{"type": npc["event"], "id": npc["id"], "pos": npc["pos"]}]
	if npc.is_empty() or npc["dialogue"] == "":
		return []
	begin_talk(npc["id"])
	return [{"type": "talk", "id": npc["id"], "dialogue": npc["dialogue"]}]


## Whether damage id `id` is wrecked now (GameState's camp damage, through
## `conditions`; with none, everything is intact).
func is_damaged(dmg_id: String) -> bool:
	return conditions != null and "damage" in conditions and conditions.damage.is_damaged(dmg_id)


func is_talking() -> bool:
	return talk_id != ""


## Eating or drinking (movement locked).
func is_busy() -> bool:
	return action != ""


## "npc", "pile", "pond", "spot" or "" for what has focus.
func focus_kind() -> String:
	if focus_id == "":
		return ""
	if focus_id == PILE_ID:
		return "pile"
	if focus_id == POND_ID:
		return "pond"
	if focus_id.begins_with(SCENT_PREFIX):
		return "scent"
	if focus_id.begins_with(PICKUP_PREFIX):
		return "pickup"
	if focus_id.begins_with(STONE_PREFIX):
		return "stone"
	if focus_id.begins_with(CLEAR_PREFIX):
		return "clear"
	if not spot_by_id(focus_id).is_empty():
		return "spot"
	return "npc"


func scent_by_id(sid: String) -> Dictionary:
	for ss in scent_spots:
		if ss["id"] == sid and sid != "":
			return ss
	return {}


## Which of this area's scent spots the patrol wants: `wanted` = id ->
## marked (true) or not (false).
func set_scent_wanted(wanted: Dictionary) -> void:
	scent_wanted = wanted.duplicate()
	_update_focus()


func spot_by_id(sid: String) -> Dictionary:
	for sp in spots:
		if sp["id"] == sid and sid != "":
			return sp
	return {}


## True for NPCs Fern can walk up to and talk to (a dialogue file, not
## perched up on something).
static func talkable(npc: Dictionary) -> bool:
	return (npc["dialogue"] != "" or str(npc.get("event", "")) != "") and npc.get("perch", 0.0) <= 0.0 and str(npc.get("mode", "")) == ""


## The point on the pond's water edge nearest Fern (world px).
func pond_point() -> Vector2:
	if pond.is_empty():
		return Vector2.ZERO
	var r: Rect2 = pond["rect"]
	return Vector2(clampf(player_pos.x, r.position.x, r.end.x), clampf(player_pos.y, r.position.y, r.end.y))


func _begin_action(kind: String, seconds: float, toward: Vector2) -> void:
	action = kind
	action_t = maxf(0.01, seconds)
	action_total = action_t
	player_vel = Vector2.ZERO
	running = false
	if absf(toward.x - player_pos.x) >= 2.0:
		facing = 1 if toward.x > player_pos.x else -1


## Drops the carried mouse on the fresh-catch pile (+1), unless it's full.
func _deliver() -> Array[Dictionary]:
	if pile["prey"] >= pile["max"]:
		return [{"type": "message", "key": "hunt.pile_full"}]
	player_state.carried_item = ""
	pile["prey"] += 1
	_begin_action("drop", 0.4, pile["pos"])
	return [{"type": "deliver", "prey": pile["prey"]}, {"type": "pile", "prey": pile["prey"]}]


## Locks movement, stops the cat and the NPC, and turns them to face each other.
func begin_talk(id: String) -> void:
	var npc := npc_by_id(id)
	if npc.is_empty():
		return
	talk_id = id
	player_vel = Vector2.ZERO
	running = false
	npc["moving"] = false
	facing = 1 if npc["pos"].x >= player_pos.x else -1
	npc["facing"] = -facing


func end_talk() -> void:
	talk_id = ""


## Wick-style pacing: walk the path's points in a loop, pausing at each.
## A pacer waits instead of walking into the player, and stands still while
## being talked to.
func _step_npcs(dt: float) -> void:
	var moved := false
	for npc in npcs:
		match str(npc.get("mode", "")):
			"follow":
				moved = _step_follower(npc, dt) or moved
				continue
			"goto", "wait":
				moved = _step_goto(npc, dt) or moved
				continue
			"leave":
				moved = _step_leave(npc, dt) or moved
				continue
		if not npc.has("path"):
			continue
		npc["moving"] = false
		if npc["id"] == talk_id:
			continue
		if npc["wait"] > 0.0:
			npc["wait"] = maxf(0.0, npc["wait"] - dt)
			continue
		var path: Array[Vector2] = npc["path"]
		var target: Vector2 = path[npc["leg"]]
		var pos: Vector2 = npc["pos"]
		var next := pos.move_toward(target, npc["speed"] * dt)
		var r := footprint_rect(next, npc["footprint"])
		if r.intersects(player_rect().grow(1.0)):
			continue
		if absf(next.x - pos.x) > 0.001:
			npc["facing"] = 1 if next.x > pos.x else -1
		npc["distance"] += pos.distance_to(next)
		npc["pos"] = next
		npc["rect"] = r
		npc["moving"] = true
		moved = true
		if next.is_equal_approx(target):
			npc["pos"] = target
			npc["leg"] = (npc["leg"] + 1) % path.size()
			npc["wait"] = npc["pause"]
	if moved:
		_rebuild_solids()
	for id in _left:
		remove_npc(id)
		_left_events.append({"type": "npc_left", "id": id})
	_left.clear()


# --- Patrol mates


## Sends NPC `id` along `route` (world px points, straight legs) at
## `speed` px/s, then out of the area: it is removed and step() gives an
## "npc_left" event. Not solid, not talkable meanwhile. A story beat: the
## rogue walking (or running) off. False if no such NPC.
func leave_npc(id: String, route: Array, speed: float) -> bool:
	var npc := npc_by_id(id)
	if npc.is_empty() or route.is_empty():
		return false
	var pts: Array[Vector2] = []
	for p in route:
		pts.append(p if p is Vector2 else _vec(p))
	npc["mode"] = "leave"
	npc["route"] = pts
	npc["leave_speed"] = speed
	_rebuild_solids()
	return true


## Whether NPC `id` is walking out of the area.
func is_leaving(id: String) -> bool:
	return str(npc_by_id(id).get("mode", "")) == "leave"


func _step_leave(npc: Dictionary, dt: float) -> bool:
	var route: Array[Vector2] = npc["route"]
	var pos: Vector2 = npc["pos"]
	var next := pos.move_toward(route[0], float(npc["leave_speed"]) * dt)
	if absf(next.x - pos.x) > 0.001:
		npc["facing"] = 1 if next.x > pos.x else -1
	npc["distance"] += pos.distance_to(next)
	npc["pos"] = next
	npc["rect"] = footprint_rect(next, npc["footprint"])
	npc["moving"] = true
	if next.distance_to(route[0]) < 0.5:
		route.remove_at(0)
		if route.is_empty():
			_left.append(npc["id"])
	return true


## Sends NPC `id` walking (straight) to `to`; it waits there. `then_home`:
## once there it is itself again (sits, paces...). False if no such NPC.
## `speed` (px/s, 0 = the usual) sets how fast (a cutscene's walk).
func send_npc(id: String, to: Vector2, then_home: bool = false, speed: float = 0.0) -> bool:
	var npc := npc_by_id(id)
	if npc.is_empty():
		return false
	if not npc.has("home"):
		npc["home"] = npc["pos"]
	npc["mode"] = "goto"
	npc["goto"] = to
	npc["then_home"] = then_home
	npc["goto_speed"] = speed
	if npc["pos"].distance_to(to) < 0.5:
		_arrive(npc)
	_rebuild_solids()
	return true


## Sends NPC `id` back where it started (its own behaviour again there).
func send_home(id: String) -> bool:
	var npc := npc_by_id(id)
	if npc.is_empty():
		return false
	var home: Vector2 = npc.get("home", npc["path"][0] if npc.has("path") else npc["pos"])
	return send_npc(id, home, true)


## Puts NPC `id` at `at` waiting (already arrived).
func place_npc(id: String, at: Vector2, face: int = 0) -> bool:
	var npc := npc_by_id(id)
	if npc.is_empty():
		return false
	if not npc.has("home"):
		npc["home"] = npc["pos"]
	npc["pos"] = at
	npc["rect"] = footprint_rect(at, npc["footprint"])
	npc["mode"] = "wait"
	npc["goto"] = at
	npc["then_home"] = false
	if face != 0:
		npc["facing"] = face
	_rebuild_solids()
	return true


func _step_goto(npc: Dictionary, dt: float) -> bool:
	if npc["mode"] == "wait":
		return false
	var pos: Vector2 = npc["pos"]
	var to: Vector2 = npc["goto"]
	var spd := home_speed if npc.get("then_home", false) else follow_speed * 0.5
	if float(npc.get("goto_speed", 0.0)) > 0.0:
		spd = float(npc["goto_speed"])
	var next := pos.move_toward(to, spd * dt)
	if absf(next.x - pos.x) > 0.001:
		npc["facing"] = 1 if next.x > pos.x else -1
	npc["distance"] += pos.distance_to(next)
	npc["pos"] = next
	npc["rect"] = footprint_rect(next, npc["footprint"])
	npc["moving"] = true
	if next.distance_to(to) < 0.5:
		_arrive(npc)
	return true


func _arrive(npc: Dictionary) -> void:
	npc["pos"] = npc["goto"]
	npc["rect"] = footprint_rect(npc["pos"], npc["footprint"])
	npc["moving"] = false
	if npc.get("then_home", false):
		npc["mode"] = ""
		npc.erase("goto")
		if npc.has("path"):
			npc["leg"] = 1 % (npc["path"] as Array).size()
			npc["wait"] = npc["pause"]
	else:
		npc["mode"] = "wait"


## Cats in `ids` follow Fern, in that order (nearest first). Cats not in
## this area are skipped (add_follower() them).
func follow(ids: Array) -> void:
	var i := 0
	for id in ids:
		var npc := npc_by_id(str(id))
		if npc.is_empty():
			continue
		if not npc.has("home"):
			npc["home"] = npc["pos"]
		npc["mode"] = "follow"
		npc["follow"] = i
		i += 1
	_rebuild_solids()


## Every NPC walking a patrol (following, sent somewhere, waiting) is
## itself again where it stands (the patrol is over and we're not in camp).
func stop_following() -> void:
	for npc in npcs:
		if str(npc.get("mode", "")) != "":
			npc["mode"] = ""
	_rebuild_solids()


## Adds patrol mate `id` (not part of this area's file) right behind Fern,
## following her. `spec`: {"art", "footprint"}.
func add_follower(id: String, spec: Dictionary = {}) -> Dictionary:
	if not npc_by_id(id).is_empty():
		follow(followers() + [id])
		return npc_by_id(id)
	var n := followers().size()
	var at := _behind(n + 1)
	var npc := {
		"id": id, "art": str(spec.get("art", "")), "frames": 1, "pos": at,
		"footprint": spec.get("footprint", Vector2(16, 5)), "talk_radius": 0.0,
		"dialogue": "", "behavior": "sit", "facing": facing, "gift": "",
		"perch": 0.0, "moving": false, "distance": 0.0, "mode": "follow",
		"follow": n, "visitor": true,
	}
	npc["rect"] = footprint_rect(at, npc["footprint"])
	npcs.append(npc)
	_rebuild_solids()
	return npc


## Patrol mates following Fern, nearest first.
func followers() -> Array:
	var f: Array = npcs.filter(func(n: Dictionary) -> bool: return str(n.get("mode", "")) == "follow")
	f.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["follow"]) < int(b["follow"]))
	return f.map(func(n: Dictionary) -> String: return n["id"])


## A spot `n` follow gaps behind Fern (away from where she faces), clear of
## colliders, inside the bounds and not on top of the cats already placed
## nearer her (follow places 0..n-2), else her own spot.
func _behind(n: int) -> Vector2:
	# Straight behind if there is room; just in from an edge, the nearest
	# free spot to it in rows above and below her, so a big group doesn't
	# stand in one heap.
	var ideal := player_pos - Vector2(facing * follow_gap * n, 0)
	if _spot_free(ideal, n):
		return ideal
	var best := player_pos
	var best_d := INF
	for row in [0, 1, -1, 2, -2, 3, -3]:
		for k in range(0, n + 1):
			var p := player_pos + Vector2(-facing * follow_gap * k * 0.75, row * 12.0)
			if p.distance_to(player_pos) < 10.0:
				continue
			var d := p.distance_to(ideal)
			if d < best_d and _spot_free(p, n):
				best = p
				best_d = d
	return best


## Whether a follower may stand at `p`: inside the bounds, clear of props,
## and its sprite not over Fern's or an earlier follower's (place < n-1).
func _spot_free(p: Vector2, n: int) -> bool:
	var r := footprint_rect(p, player_footprint)
	if not bounds.encloses(r) or _prop_solids.any(func(s: Rect2) -> bool: return s.intersects(r)):
		return false
	var others: Array[Vector2] = [player_pos]
	for npc in npcs:
		if str(npc.get("mode", "")) == "follow" and int(npc.get("follow", 0)) < n - 1:
			others.append(npc["pos"])
	for o in others:
		if absf(o.x - p.x) < 16.0 and absf(o.y - p.y) < 8.0:
			return false
	return true


## Starts Fern's trail afresh (on arriving): a straight line behind her, so
## followers placed there stand still.
func reset_trail() -> void:
	_trail = []
	for i in range(4, 0, -1):
		_trail.append(_behind(i))
	_trail.append(player_pos)
	# Followers stay where they were put until she walks off.
	for npc in npcs:
		if str(npc.get("mode", "")) == "follow":
			npc["settled"] = true


func _record_trail() -> void:
	if _trail.is_empty() or _trail[_trail.size() - 1].distance_to(player_pos) >= TRAIL_STEP:
		_trail.append(player_pos)
		if _trail.size() > TRAIL_MAX:
			_trail.remove_at(0)


## The point `d` px back along Fern's trail (its oldest point if shorter).
func trail_point(d: float) -> Vector2:
	if _trail.is_empty():
		return player_pos
	var at: Vector2 = player_pos
	var left := d
	for i in range(_trail.size() - 1, -1, -1):
		var seg := at.distance_to(_trail[i])
		if seg >= left:
			return at.move_toward(_trail[i], left)
		left -= seg
		at = _trail[i]
	return at


## How far back Fern's trail reaches (px).
func trail_length() -> float:
	var total := 0.0
	var at: Vector2 = player_pos
	for i in range(_trail.size() - 1, -1, -1):
		total += at.distance_to(_trail[i])
		at = _trail[i]
	return total


func _step_follower(npc: Dictionary, dt: float) -> bool:
	var back := follow_gap * (int(npc.get("follow", 0)) + 1)
	var to := trail_point(back)
	var pos: Vector2 = npc["pos"]
	var d := pos.distance_to(to)
	npc["moving"] = false
	# Fern standing still and this cat already near its place (just arrived
	# beside her at an edge, or caught up): it waits where it stands, so the
	# group doesn't close up into one heap on her; it falls in once she walks.
	if player_vel.length() < 1.0 and npc.get("settled", false) and pos.distance_to(player_pos) <= back + follow_gap:
		d = 0.0
	if player_vel.length() >= 1.0:
		npc["settled"] = false
	elif d < 3.0 or trail_length() < back - 0.5:
		npc["settled"] = true
	if d < 1.0:
		# Waiting: face Fern.
		if absf(player_pos.x - pos.x) >= 2.0:
			npc["facing"] = 1 if player_pos.x > pos.x else -1
		return false
	var spd := clampf(d * 5.0, 12.0, follow_speed)
	var next := pos.move_toward(to, spd * dt)
	if absf(next.x - pos.x) > 0.05:
		npc["facing"] = 1 if next.x > pos.x else -1
	npc["distance"] += pos.distance_to(next)
	npc["pos"] = next
	npc["rect"] = footprint_rect(next, npc["footprint"])
	npc["moving"] = true
	return true


func _rebuild_solids() -> void:
	solids = []
	for npc in npcs:
		if npc.get("perch", 0.0) <= 0.0 and str(npc.get("mode", "")) == "":
			solids.append(npc["rect"])
	solids.append_array(_prop_solids)


## Takes cat `id` out of this area (a story beat: Wick is missing). Call it
## before a WorldView is built for the world. False if it isn't here.
func remove_npc(id: String) -> bool:
	for i in npcs.size():
		if npcs[i]["id"] == id:
			npcs.remove_at(i)
			_rebuild_solids()
			if focus_id == id:
				focus_id = ""
			return true
	return false


func npc_by_id(id: String) -> Dictionary:
	for npc in npcs:
		if npc["id"] == id and id != "":
			return npc
	return {}


## Distance from the player's footprint to a rect (0 when touching).
func distance_to_rect(r: Rect2) -> float:
	var pr := player_rect()
	var dx := maxf(0.0, maxf(r.position.x - pr.end.x, pr.position.x - r.end.x))
	var dy := maxf(0.0, maxf(r.position.y - pr.end.y, pr.position.y - r.end.y))
	return Vector2(dx, dy).length()


func _move_axis(delta: Vector2) -> void:
	if delta == Vector2.ZERO:
		return
	var next := player_pos + delta
	var r := footprint_rect(next, player_footprint)
	if not bounds.encloses(r):
		# Slide along the edge instead of stopping short of it.
		next.x = clampf(next.x, bounds.position.x + player_footprint.x / 2.0, bounds.end.x - player_footprint.x / 2.0)
		next.y = clampf(next.y, bounds.position.y + player_footprint.y, bounds.end.y)
		r = footprint_rect(next, player_footprint)
		if delta.x != 0.0:
			player_vel.x = 0.0
		else:
			player_vel.y = 0.0
	for s in solids:
		if s.intersects(r):
			if delta.x != 0.0:
				player_vel.x = 0.0
			else:
				player_vel.y = 0.0
			return
	for b in barriers:
		if barrier_up(b) and (b["rect"] as Rect2).intersects(r) and not (b["rect"] as Rect2).intersects(player_rect()):
			if delta.x != 0.0:
				player_vel.x = 0.0
			else:
				player_vel.y = 0.0
			_barrier_hit = b["message"]
			return
	player_pos = next


func _update_focus() -> void:
	if hiding:
		focus_id = ""  # watching from cover: nothing to interact with
		return
	var best := ""
	var best_d := INF
	for npc in npcs:
		if not talkable(npc):
			continue
		var d := distance_to_rect(npc["rect"])
		if d <= npc["talk_radius"] and d < best_d:
			best = npc["id"]
			best_d = d
	if not pile.is_empty():
		var d := distance_to_rect(pile["rect"])
		if d <= pile["talk_radius"] and d < best_d:
			best = PILE_ID
			best_d = d
	if not pond.is_empty():
		var d := distance_to_rect(pond["rect"])
		if d <= drink_radius and d < best_d:
			best = POND_ID
			best_d = d
	for sp in spots:
		if not is_open(sp):
			continue
		var d := distance_to_rect(sp["rect"])
		if d <= sp["talk_radius"] and d < best_d:
			best = sp["id"]
			best_d = d
	for pk in pickups:
		if not pickups_wanted.has(pk["id"]):
			continue
		var d := distance_to_rect(pk["rect"])
		if d <= pk["talk_radius"] and d < best_d:
			best = PICKUP_PREFIX + str(pk["id"])
			best_d = d
	for cs in clear_spots:
		if not clear_wanted.has(cs["id"]) or pieces_gone.has(cs["id"]):
			continue
		var d := distance_to_rect(cs["rect"])
		if d <= cs["talk_radius"] and d < best_d:
			best = CLEAR_PREFIX + str(cs["id"])
			best_d = d
	for ss in scent_spots:
		if scent_wanted.get(ss["id"], true):
			continue  # not this patrol's, or marked already
		var d := distance_to_rect(ss["rect"])
		if d <= ss["talk_radius"] and d < best_d:
			best = SCENT_PREFIX + str(ss["id"])
			best_d = d
	if stones != null and not is_leaping() and (best == "" or stones.is_perched()):
		var st: Dictionary = stones.target(player_pos, aim)
		best = "" if st.is_empty() else STONE_PREFIX + str(st["id"])
	focus_id = best


static func _vec(v: Variant) -> Vector2:
	if v is Array and v.size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return Vector2.ZERO
