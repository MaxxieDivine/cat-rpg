extends SceneTree
## Runs every suite in SUITES. Exit code is non-zero if any test fails.
##   godot --headless --path . --script res://tests/run_tests.gd
##   xvfb-run -a godot --path . --script res://tests/run_tests.gd -- --shots=<dir>
## Optional: --only=<substring> runs matching tests only (test or suite file name).

const SUITES := [
	"res://tests/test_assets.gd",
	"res://tests/test_data.gd",
	"res://tests/test_world.gd",
	"res://tests/test_needs.gd",
	"res://tests/test_areas.gd",
	"res://tests/test_river.gd",
	"res://tests/test_hunt.gd",
	"res://tests/test_day_cycle.gd",
	"res://tests/test_art.gd",
	"res://tests/test_cats.gd",
	"res://tests/test_audio.gd",
	"res://tests/test_gait.gd",
	"res://tests/test_dialogue.gd",
	"res://tests/test_dialogue_files.gd",
	"res://tests/test_typewriter.gd",
	"res://tests/test_names.gd",
	"res://tests/test_camp.gd",
	"res://tests/test_den.gd",
	"res://tests/test_patrol.gd",
	"res://tests/test_story.gd",
	"res://tests/test_rescue.gd",
	"res://tests/test_raid.gd",
	"res://tests/test_raid_night.gd",
	"res://tests/test_raid_drive.gd",
	"res://tests/test_rebuild.gd",
	"res://tests/test_rebuild_finish.gd",
	"res://tests/test_gathering.gd",
	"res://tests/test_combat.gd",
	"res://tests/test_fox.gd",
	"res://tests/test_wick.gd",
	"res://tests/test_specials.gd",
	"res://tests/test_app_focus.gd",
	"res://tests/test_gallery.gd",
	"res://tests/test_studio.gd",
	"res://tests/test_anim_gen.gd",
	"res://tests/test_anim_requests.gd",
	"res://tests/test_playtest.gd",
	"res://tests/app_smoke.gd",
	"res://tests/dialogue_smoke.gd",
	"res://tests/needs_smoke.gd",
	"res://tests/travel_smoke.gd",
	"res://tests/hunting_smoke.gd",
	"res://tests/name_editor_smoke.gd",
	"res://tests/camp_smoke.gd",
	"res://tests/den_smoke.gd",
	"res://tests/patrol_smoke.gd",
	"res://tests/story_smoke.gd",
	"res://tests/rescue_smoke.gd",
	"res://tests/raid_smoke.gd",
	"res://tests/raid_night_smoke.gd",
	"res://tests/raid_drive_smoke.gd",
	"res://tests/rebuild_smoke.gd",
	"res://tests/rebuild_finish_smoke.gd",
	"res://tests/gathering_smoke.gd",
	"res://tests/combat_smoke.gd",
	"res://tests/gallery_smoke.gd",
	"res://tests/studio_smoke.gd",
	"res://tests/footsteps_smoke.gd",
	"res://tests/perf_smoke.gd",
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# A window losing focus (xvfb) must not pause the tree mid-test;
	# test_app_focus.gd turns it back on for its own tests.
	var focus: Node = root.get_node_or_null("AppFocus")
	if focus != null:
		focus.enabled = false
	var shots := ""
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)

	var passed := 0
	var failed := 0
	for path in SUITES:
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			print("FAIL %s (could not load: parse error?)" % path)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_") or (only != "" and not name.contains(only) and not path.get_file().contains(only)):
				continue
			var suite: RefCounted = script.new()
			suite.tree = self
			suite.shots_dir = shots
			suite.before_each()
			await suite.call(name)
			suite.after_each()
			var label := "%s::%s" % [path.get_file().get_basename(), name]
			if suite.failures.is_empty():
				print("PASS ", label)
				passed += 1
			else:
				print("FAIL ", label)
				for f in suite.failures:
					print("     - ", f)
				failed += 1
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
