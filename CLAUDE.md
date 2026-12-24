# CLAUDE.md

A Godot 4 (GDScript) browser RPG about a young cat, Fern, in a forest tribe. It runs from GitHub Pages on a phone (touch, landscape) and a PC (keyboard, gamepad).

## Read first
- **`docs/STATUS.md`**: what is built, what is next, open bugs, phone checks and decisions. **Every PR updates it** (see "Working agreement").
- **`docs/milestones/<name>.md`**: the spec of the milestone being built, copied from Max's planning project when it starts, with a status and handoff block at the top.
- **`docs/systems/<system>.md`**: how each built system works (index below). Read the one you are about to change.

## Goal and core loop
**"Keep the tribe fed":** leave camp, hunt with patience, carry prey home, the pile feeds the tribe, sleep, repeat. Story beats and later features add more to do inside this loop.

Max plans milestones in a separate claude.ai project and builds them here one part at a time. Each part ends with something playable and is finished and tested before the next starts.

## Design rules (decided in the planning project)
- **Words:** say "tribe" and "tribemate", never "Clan" (decided 2026-11-29). Say "fresh-catch", not "fresh-kill". Write our own names and ceremony lines, never the books'.
- **Needs:** hunger and thirst cause no debuffs. At 0 you pass out and wake in camp, losing carried prey.
- **Hunting** is a patience mini game, not combat. Prey never fights back.
- **Combat** is real-time with pause (decided 2026-12-07; it replaced the turn-based plan). Nobody dies: fights end by fleeing or backing off.
- **Patrols** come in two kinds only: hunting and border.
- **Getting caught** sends you somewhere (the prisoner den), never to a game-over screen.

## Where the build notes live
Each system's build notes are in `docs/systems/`. **Read the file before you change that system, and update it in the same commit.** When a note says "see X", X is one of these sections:

- `docs/systems/pipeline.md`: "Milestone 0 checklist (build these, in this order, small commits)"
- `docs/systems/dialogue.md`: "Milestone 2: dialogue (how it fits together)"; "Dialogue files"
- `docs/systems/atmosphere.md`: "Milestone 3: a place (how it fits together)"; "Palette and generated art"
- `docs/systems/audio.md`: "Audio"
- `docs/systems/needs.md`: "Needs: hunger, thirst, the fresh-catch pile, the pond"
- `docs/systems/areas.md`: "Areas and passing out"
- `docs/systems/hunting.md`: "Hunting: crouch, mice, pounce, carry"
- `docs/systems/cats.md`: "Animated cats"
- `docs/systems/names.md`: "Player name and the Name Editor"
- `docs/systems/camp-and-dens.md`: "Camp landmarks"; "Dens"
- `docs/systems/patrols.md`: "Patrols"
- `docs/systems/story.md`: "Story"
- `docs/systems/rescuing-wick.md`: "Rescuing Wick (night stealth mission)"
- `docs/systems/rogue-raid.md`: "The rogue raid (A: the meeting, the meal, bedtime; B: the night raid; C: driving them out; D: rebuilding the dens; E: paths, pile, finishing)"
- `docs/systems/combat.md`: "Combat sandbox"
- `docs/systems/river-crossing.md`: "River crossing (stepping stones)"
- `docs/systems/gallery.md`: "Gallery (areas and cats)"
- `docs/systems/gathering.md`: "The Gathering trip" (the call, the tribe following, walk-and-talk bubbles, stop talks)
- `docs/systems/studio.md`: "Cat Studio (our own pixel art and animation tool)"
- `docs/systems/playtester.md`: "The playtester" (a bot that plays scenarios like a player and reports)
- `docs/milestones/built.md`: "Milestones" (the old list of every milestone's question and scope)

## One-time setup (the human does these)
1. Create the GitHub repo (public if you want free Pages) and give Claude access to it.
2. Repo **Settings > Pages > Build and deployment > Source: GitHub Actions.** Without this the deploy job fails.
3. For cloud Claude sessions: the environment's network must reach `github.com` and `objects.githubusercontent.com` (Godot downloads come from GitHub releases).
4. After the first green run, bookmark the Pages URL (`https://<user>.github.io/<repo>/`) on your phone.

## Setup (every Claude session)
Run `tools/setup_godot.sh` before tests (`tools/setup_godot.sh --web` before a local web export). It installs the exact Godot version CI uses (read from `.github/workflows/ci.yml`) into `~/.local/bin` only when it is missing, so it is safe to run every time. Add `~/.local/bin` to `PATH` if `godot` is not found.

## Web build settings (locked in)
- **Compatibility renderer only.** It's the only renderer Godot's web export supports; don't build lighting or effects that need Forward+/Mobile.
- **Threads off** (no-threads templates, Godot 4.3+). GitHub Pages can't send the cross-origin isolation headers threaded builds need.
- **Particles: `CPUParticles2D`, never `GPUParticles2D`** (e.g. for fireflies). More reliable in browsers, especially on phones.
- **The world renders into a small `SubViewport`, stretch aspect "expand" with integer scaling.** k (device pixels per world pixel, the **camera zoom**, `game.gd` `pick_zoom()`) is, on auto, the whole number whose view height lies in `view.rows` (135..180) and is closest to `view.target_rows` (160): the 2424x1080 phone gets k = 7 (154 rows), 1920x1080 also 7, 1280x720 gets 5. `Settings.camera_zoom` 1 / 2 / 3 instead uses that many times the largest k at which the 480x270 base view (`view.base`) fits (1 = the Milestone 3 view). The view then grows to fill the screen at that k (`view.max`, 1280x720, is only a sanity cap no real screen reaches): **no letterbox, no dead margins**. The camera eases after Fern (`view.camera_follow`) on whole world pixels, rounding its *offset* from her, so she never jitters a pixel against the screen. Wider screens see more meadow, never a blurry or uneven pixel. The `Camera2D` (top-left anchored, whole pixels) is limited to `world.camera_bounds()` = the meadow (`world.json` size, 720x405) grown by `border` (72 px of tree line and forest); a view bigger than that is centred, and the forest tile is drawn `FOREST_REACH` further out, so even a 32:9 or 5:4 screen shows forest, never flat colour (tests: `test_camera_limits_cover_every_view`, `test_no_dead_margins_on_odd_screens`). Fill cost stays tiny on phones. The dialogue box draws at its own whole scale in its own SubViewport (not the world's k: zooming never changes the UI); touch controls, the hud and corner buttons draw at full resolution on top, in UI units. None of the UI lives in the world's SubViewport, so the camera can't move or scale it.
- **Fullscreen:** the tap/click/key that starts the game calls `ScreenMetrics.request_fullscreen()` from inside the input handler (browsers allow it nowhere else), then locks orientation to landscape; failures are ignored. A small corner button (`fullscreen_button.gd`) does the same and hides while fullscreen or when launched from the home screen. iPhone Safari has no fullscreen for web pages: there the button is hidden and players use Add to Home Screen.
- **PWA on:** manifest with `display: fullscreen`, `orientation: landscape`, icons baked by `make_art.gd`; iPhone home-screen meta tags in `html/head_include`. `build_web.sh` **replaces Godot's service worker** with `tools/web/service_worker.js`: Godot's serves `index.html` cache-first and only updates after every tab closes, which would show the previous build after each push. Ours is network-first, revalidates the page, takes over immediately and caches only the offline page.

## Foundation rules (keep these from day one)
- **Logic is plain data, separate from Nodes.** Game state lives in `RefCounted` classes under `scripts/core/` with no Nodes, so it runs and tests headless. The view sends commands, the core validates and mutates state and returns events; the view only shows them.
- **One seeded RNG** in the game state for anything that affects gameplay. Never `randf()`/`randi()` in rules. Cosmetic randomness in the view is fine.
- **Content is JSON** in `data/` (strings, tuning, later: content). Prefer changing data over code. Tests read expected values from `data/` instead of hard-coding them.
- **Art is referenced by key** through `AssetCatalog`. Missing art shows a placeholder and never crashes, so content can land before art.
- **Core scripts use `preload` constants, not `class_name`**, so the tests run without an editor import step.
- **Compatibility renderer, no-threads web export**: the most reliable setup for phone browsers.
- **One command runs every headless test** and exits non-zero on any failure.

## Input and layout rules (PC + phone browser)
- **Landscape only**, base view 480x270 (expands on wider screens, see above). Portrait shows the "rotate your phone" overlay and pauses the game.
- **PC: keyboard** (WASD/arrows move, Shift trots, C/Ctrl crouches, E/Space/Enter interacts, Space/E pounces when a mouse is in range; a gamepad works too: shoulder crouches, South interacts / pounces). Actions are registered in `scripts/view/game_input.gd`, the one place that merges keyboard, gamepad and touch into a move vector + run + interact.
- **Phone: touch controls** (`scripts/view/touch_controls.gd`), shown only on touch devices and hidden while a keyboard is used or a conversation is open. The joystick base jumps to wherever the left thumb lands (left half); pushing past `stick_trot` trots. The paw button (right) interacts and lights up when something is in range. Crouch (toggle) / Pounce / Eat buttons sit next to it (see "Hunting").
- **No double events:** `emulate_mouse_from_touch` stays on so ordinary UI buttons (title, fullscreen) work by touch. The touch controls read only `InputEventScreenTouch`/`Drag` and ignore mouse events. Game-screen nodes ignore mouse events, except the dialogue box, which takes touches *and* real mouse clicks but drops emulated ones (`event.device == InputEvent.DEVICE_ID_EMULATION`). Never handle both for the same widget otherwise.
- **Browsers need a tap first** for audio and fullscreen: the game starts on the title screen. Fullscreen/orientation-lock calls must happen inside an input handler (`ScreenMetrics.toggle_fullscreen`).
- **Build / fps overlay:** always on the title screen (check the build SHA there); in the game only while `Settings.debug_overlay` is on: on by default in debug builds, off in release builds (the Pages build). F3 or three taps within a second in the top-left corner toggle it; `?debug=1` turns it on. In the game it also shows the area and spawn, each mouse's state and alert, and the helpers: H / T (hunger / thirst -> 5), M (a mouse at the nearest prey spot), N (the Name Editor), F1 (scene select; the title screen always has a "Scene select" button).
- **Corner buttons** (fullscreen, volume) sit `ui.button_inset` (12) UI units inside the safe area, clear of rounded screen corners. The safe area comes from `env(safe-area-inset-*)` on web (where `DisplayServer.get_display_safe_area()` only reports the whole screen) and from `get_display_safe_area()` on native mobile (`screen_metrics.gd`).
- **Touch targets at least 48 CSS px**, kept `edge_margin` (data/tuning.json) inside the safe area, away from edges, notches and gesture bars. The world may draw under notches; controls, text and the fullscreen button never do. Everything re-lays out on resize, including mid-touch when the browser enters fullscreen.
- **Pixel art stays crisp**: nearest filtering, whole-number scaling, positions snapped to whole pixels.
- No pinch zoom, no browser scrolling: the canvas owns the whole page.

## Structure
- `data/*.json`: content, strings and tuning (`assets.json`, `strings.json`, `tuning.json`, `world.json` = camp layout, `hunting_grounds.json` / `hunting_grounds_2.json` = the Hunting Grounds layouts, `river_crossing.json` = the stepping-stone test area, `areas.json` = area id -> layout file, `speakers.json`, `state.json` = flag/bond/expression registry, `palette.json` = every meadow colour, `audio.json` = sounds by name, `perf.json` = performance budgets, `patrols.json` = patrol rules, `story.json` = story beats; `build.json` is generated, never committed)
- `data/playtests/*.json`: playtester scenarios and `config.json` thresholds (see "The playtester")
- `data/anim_recipes/*.json`: recipes for cat animations built from existing frames (see "Animated cats")
- `data/anim_requests.json`: animations Max asked for, three versions each, to pick from in the gallery (see "Gallery")
- `data/anim_ideas.json`: Cat Studio's Generate list (ideas, their poses, animations kept for the game; see "Cat Studio")
- `data/dialogue/*.json`: one conversation per file (see "Dialogue files"; `naming.json` is the naming offer)
- `data/dens/*.json`: den areas (template settings + door; see "Dens")
- `data/cutscenes/*.json`: cutscenes (steps; see "Story" and "Rescuing Wick")
- `data/scene_select.json`: scene select presets and test `screens` (dev tool; see "Rescuing Wick", "Combat sandbox", "Gallery (areas and cats)", "Cat Studio")
- `data/combat.json`, `data/combat_arena.json`: the combat sandbox (see "Combat sandbox")
- `docs/STATUS.md`: what's built, next, open bugs, phone checks, decisions (updated by every PR)
- `docs/milestones/*.md`: milestone specs with status and handoff notes (`combat-sandbox.md`, `gathering-trip.md`; `built.md` = the old milestone list)
- `docs/systems/*.md`: how each built system works (index in "Where the build notes live")
- `data/names/*.json`: the name word lists, blocklist and naming config (see "Player name and the Name Editor")
- `art/`: PNGs referenced by key (generated, except `art/cats/` and `meow_vfx.png` from the CC0 Pet Cats Pack); `fonts/`: the dialogue font and its license; `audio/`: music, ambience, sfx, ui (all generated; each credited in `CREDITS.md`); `shaders/`: `sway.gdshader`, `pond.gdshader` (keys `shader.*`)
- `scripts/core/`: headless logic: `world.gd` (movement, collision, focus, pacing NPCs, talk lock, props / tree line / pond / path / tall grass / flowers; the seeded RNG), `day_cycle.gd` (afternoon -> dusk -> night), `needs.gd` (hunger / thirst), `areas.gd` (areas.json), `travel.gd` (fades, passing out), `den_layout.gd` (a den's room from its settings), `player_state.gd` (area, carried item), `gait.gd` (paw beats for footsteps), `hunt.gd` (mice), `patrol.gd` (patrols), `story.gd` (story beats), `cutscene.gd` (cutscene steps), `meal.gd` (the tribe's meal after the rogue meeting), `camp_damage.gd` (damage states), `raid_drive.gd` (the raid's courage meter), `rebuild.gd` (rebuilding the camp), `chatter.gd` (walk-and-talk lines), `scene_presets.gd` (scene select), `gallery.gd` (the gallery's area and cat lists), `studio.gd` (Cat Studio's cats, animations, crops and colours), `anim_gen.gd` (Cat Studio's Generate: animations drafted from a cat's idle frame, Keep / Toss), `anim_recipe.gd` (draws an animation from a recipe: frames, moved parts), `anim_requests.gd` (requested animations in three versions, picks), `stones.gd` (stepping stones: hops across water), `fighter.gd` / `combat.gd` / `fighter_ai.gd` (the combat sandbox), `hunt_tuning.gd`, `names.gd`, `name_picker.gd`, `game_state.gd`, `dialogue.gd`, `dialogue_validator.gd`, `typewriter.gd`, `asset_catalog.gd`, `game_strings.gd` (text from `strings.json`), `json_data.gd`. No Nodes.
- `scripts/autoload/`: `game_state.gd` (`GameState`), `dialogue_manager.gd` (`DialogueManager`), `needs.gd` (`Needs`), `player.gd` (`Player`), `hunting.gd` (`Hunting`), `patrols.gd` (`Patrols`), `story.gd` (`Story`): thin Nodes around the core; `app_focus.gd` (`AppFocus`): pause + mute while backgrounded; `settings.gd` (`Settings`): view settings hooks, no screen yet: `camera_zoom` (0 auto, 1-3), `text_scale` (1, 2), `footsteps` ("" / soft / classic), `debug_overlay`; `changed` re-lays out the app. On web the URL sets them (`?zoom=2&text=1&debug=1&steps=classic`); `app.tscn`'s root exports `zoom_override` / `text_scale_override` for the Inspector, and the running game screen's `zoom_override` can be changed from the remote inspector.
- `scripts/view/`: `app.gd` (screens, rotate overlay, build/fps label and its toggle, fullscreen button), `fullscreen_button.gd`, `title.gd`, `game.gd` (SubViewport + overlays, talking, camera framing), `world_view.gd` (draws the world in layers, sway, life, grade, paw prompt), `npc.gd`, `cat_anim.gd` (animated cat sprite), `dialogue_box.gd`, `name_editor.gd`, `scene_select.gd` (dev menu), `gallery.gd` (the gallery: area and cat tiles), `studio.gd` (Cat Studio: the animation viewer and Generate), `combat_sandbox.gd` + `fighter_view.gd` (the combat sandbox), `needs_hud.gd` (hunger / thirst bars), `fresh_catch_pile.gd`, `den_interior.gd` (the den template), `damageable.gd` (a wreckable thing's node), `checklist.gd` (the rebuild checklist), `speech_bubbles.gd` (walk-and-talk bubbles), `voice.gd`, `sound.gd` (music, ambience, SFX, UI), `volume_button.gd`, `touch_controls.gd`, `game_input.gd`, `rotate_overlay.gd`, `screen_metrics.gd`
- `scenes/`: `app.tscn` is the main scene (its children are built in code); `npc.tscn` the reusable NPC; `fresh_catch_pile.tscn` the pile; `area_exit.tscn` an exit (Inspector: target area / spawn); `den_interior.tscn` the den template (Inspector: size, floor colour, walls, nests)
- `tests/`: `run_tests.gd` (runner, `SUITES` list), `test_base.gd`, `test_*.gd` suites (incl. `test_art.gd`, `test_audio.gd`, `test_day_cycle.gd`, `test_cats.gd`), `*_smoke.gd` real-scene tests (`app_smoke.gd` incl. time of day and odd screens, `dialogue_smoke.gd`, `needs_smoke.gd`, `travel_smoke.gd`, `hunting_smoke.gd`, `perf_smoke.gd`; `test_areas.gd`, `test_river.gd`, `test_hunt.gd`)
- `tools/`: `setup_godot.sh`, `build_web.sh` (`BUILD_SHA=x` overrides the label for local update tests), `run_tests.sh`, `validate_dialogue.gd`, `recolor_cats.gd` (placeholder cats recoloured from another cat's sheets), `compose_anim.gd` (new cat animations from existing frames, recipes in `data/anim_recipes/`), `preview_requests.gd` (pictures of every open animation request, for Claude to check), `make_art.gd` (bakes every PNG in `art/` but the cats: cow and paw prompt from character grids, icons from Fern's idle frame, everything else via `art/painters.gd` from `palette.json`), `import_cats.gd` (copies the cat sheets `cats.json` names out of the Pet Cats Pack), `make_audio.gd` (synthesises every file in `audio/`), `make_portraits.gd` (dialogue portraits from `art/portraits/src/`), `perf_probe.gd`, `web/service_worker.js`, `playtest.sh` + `playtest/` (the playtester: `playtest.gd` runner and bot, `pathfinder.gd`, `observer.gd`, `report.gd`)
- `.github/workflows/ci.yml`, `export_presets.cfg` (includes `data/anim_recipes/*.json`, `data/dialogue/*.json`, `data/names/*.json`, `data/dens/*.json`, `data/cutscenes/*.json`), `default_bus_layout.tres` (Music, Ambience, SFX, Voice, UI, Footsteps), `CREDITS.md` (every audio file, the font, the art)

## Running tests
```sh
tools/setup_godot.sh                                            # once per session
godot --headless --path . --import || true                      # first run / after adding art
tools/run_tests.sh                                              # all tests; non-zero exit on any failure or script error
```
`tools/run_tests.sh` wraps `godot --headless --path . --script res://tests/run_tests.gd` and also fails when Godot prints `SCRIPT ERROR`: a test that crashes mid-way would otherwise be reported as PASS. CI runs it twice: headless, then under `xvfb-run` so the pixel checks (game view in day, dusk, night and with the box open at phone and desktop size, the dialogue box with a line and with choices, edge pixels on odd screens) really run; the screenshots are uploaded as the `screenshots` artifact. `godot --headless --path . --script res://tools/validate_dialogue.gd` validates the dialogue files on its own. With a display (`xvfb-run -a tools/run_tests.sh -- --shots=<dir>`) the smoke tests also save phone and desktop screenshots. **Look at them** before saying a visual change works. Headless runs have no renderer, so smoke tests must skip pixel checks (not fail) when `DisplayServer.get_name() == "headless"`.

Arguments for the runner go after `--` (`-- --shots=<dir>`, `-- --only=<substring>`). Smoke tests fake DPR, safe-area insets, touch and fullscreen through `ScreenMetrics.override_dpr` / `override_insets_css` / `override_touch` / `override_fullscreen` (requests are then only counted in `fullscreen_requests`, never sent to the OS), drive touch with `InputEventScreenTouch`/`Drag` and keys with `Input.action_press`; with a display they also check that the on-screen world is the SubViewport image scaled by exactly k (every world pixel covers k x k device pixels of its colour).

Add `test_*` methods to a suite (register new suites in `SUITES`). Each test records failures instead of stopping, and the runner prints `PASS`/`FAIL` per test.

To try the web build locally: `tools/setup_godot.sh --web && tools/build_web.sh && python3 -m http.server -d build/web 8000`, then open it in a headless Chromium (Playwright) at a phone viewport and a desktop viewport and screenshot both. Real multi-touch needs CDP `Input.dispatchTouchEvent`. Web builds publish `window.catRpgStats` (fps, low, logic_ms, screen, player position, view_size, dialogue text shown so far, speaker, choices, voice_blips, flags, bonds, time_of_day, phase, music, volume) for scripted checks. Stats refresh twice a second: drive the cat with short key pulses, not long holds.

**Playtester:** `xvfb-run -a tools/playtest.sh -- --out=<dir>` plays every scenario in `data/playtests/` like a player (stick and interact only, reading every line) and writes `report.md` with screenshots: bubbles cut off, followers behind or in a heap, talk spots missed, control taken, getting stuck. CI runs it on every PR (report in the run summary, never fails the build). After building a story beat, add or extend a scenario for it and read the report (see "The playtester").

**Performance:** the corner shows fps and the lowest fps of the last half second. 60 fps can only be confirmed on the real phone. Headless Chromium uses a software GPU and is far slower, so don't read its fps. `logic_ms` (in `catRpgStats`) and `tools/perf_probe.gd` measure our own per-frame script cost; if a phone is slow while `logic_ms` is small, the cost is rendering or the browser.

## Working agreement
- **Check every feature against the design rules and the current milestone's question.** Ask before building something neither covers.
- **Every PR updates `docs/STATUS.md`** in the same branch: move finished work to Done (date, PR, what was verified), say what's next, add any new bug or decision, and mark whether a phone check is still open. Keep it to about one page; history belongs in git.
- **Decisions from Max's planning project** arrive as a line at the start of a session. Add each to the Decisions list in `docs/STATUS.md` (and to "Design rules" above if it is a lasting rule), then apply it.
- Small, focused commits with clear messages. Run the tests before every push. Never skip or delete a failing test to get green.
- When something is done, say how it was verified (tests, screenshots, the live URL and build SHA). If something wasn't checked, say so.
- Keep this file short and current: rules, setup and structure only. A system's build notes go in its `docs/systems/` file, updated in the same commit as the change.
- Tabs for indentation; typed GDScript where inference works.
- **Public repo**: never commit secrets, keys, tokens or personal info.

## Known pitfalls (learned the hard way)
- **Phones cache old builds.** That's why the build label and the `?v=<sha>` cache-busting exist. If the label shows an old SHA, reload; if it still does, the cache-busting rewrite broke.
- **Threaded web exports fail on GitHub Pages** (no cross-origin isolation headers). Always use the no-threads templates.
- **Blurry pixel art** comes from non-integer scale, linear filtering, or sub-pixel positions. Check all three.
- **iOS Safari safe areas** are only reported with `viewport-fit=cover` in the viewport meta.
- **Double taps on touch**: touch-to-mouse emulation plus a touch handler gives two events per tap.
- **`class_name` in core scripts** breaks headless tests on a fresh checkout (no import cache). Use `preload`.
- **The first headless run needs `--import`** or new PNGs won't load.
- **Controls snap to whole UI units** (`gui/common/snap_controls_to_pixels`). At DPR 2-3 that's a fraction of a device pixel off, which shifts pixel art by a row. Draw pixel art with `Sprite2D`, not `TextureRect`.
- **`set_anchors_preset()` keeps old offsets**; for nodes built in code use `set_anchors_and_offsets_preset()`.
- **GDScript keeps running after a runtime error**, so the runner can't see a crashed test. That's why CI runs `tools/run_tests.sh`.
- **`Performance.TIME_PROCESS` isn't per-frame script time**; measure with timestamps (see `app.gd` / `perf_probe.gd`).
- **Godot's PWA service worker is cache-first**: with it, every push shows the *previous* build once (or until all tabs close). Keep `build_web.sh`'s swap to `tools/web/service_worker.js`.
- **Fullscreen and orientation lock only work during a "user activation"**, and on phones a touch only counts when the finger **lifts** (`touchend`), while Godot delivers the touch when it lands. `request_fullscreen()` therefore requests at once only if `navigator.userActivation.isActive`, otherwise arms one-shot `touchend`/`click`/`keydown` listeners that request synchronously. iPhone Safari/Chrome don't support fullscreen for pages at all; the title then suggests Add to Home Screen.
- **`JavaScriptBridge.eval` returns JS booleans as 1/0**, not `"true"`. Use `ScreenMetrics.js_bool()`. (Comparing to `"true"` once hid the fullscreen button in every browser.)
- **Headless Chromium is lenient about fullscreen**: it grants it on touch-down, never resizes the page, and Playwright's `page.evaluate` counts as a user gesture. Test the no-activation path with CDP `Runtime.evaluate` and `userGesture: false`; test the resize in Godot smoke tests (`_resize`). `window.catRpgStats.fullscreen_button` shows whether the button is up.
- **Pixelify Sans has an "fi" ligature that reads as an "A"** ("first" -> "Arst"). The dialogue box wraps the font in a `FontVariation` with `liga` off; keep it.
- **Labels reshape while typing** with the default `visible_characters_behavior`, so words jump to the next line mid-word. The box uses `VC_CHARS_AFTER_SHAPING`.
- **The tap that opens or closes the dialogue box must not count twice.** The box ignores taps in the frame it opened, swallows the taps it uses (`set_input_as_handled`) and is added after the touch controls so it sees taps first (`_input` runs on later siblings first).
- **`get_image()` copies the texture**: never call it per frame (NPC head offsets are cached in `npc.gd`, sprite feet rows in `world_view.gd`).
- **Fonts are rasterised at the window's oversampling** (DPR), not at the size a SubViewport draws them. In the box viewport that gave smeared glyphs; the box sets `oversampling = 1.0` and antialiasing off on the font. Pixelify Sans is only pixel-exact at 12 px.
- **In a `canvas_item` fragment shader, `COLOR` already holds texture x modulate.** Sampling `TEXTURE` again and multiplying squares the colours (the pond went navy).
- **A `SubViewport` that is never displayed doesn't render** with the default update mode; set `render_target_update_mode` (the box: `UPDATE_ALWAYS` while open, `UPDATE_DISABLED` once closed).
- **Labels draw a pixel or two wider than `Font.get_string_size()`**: the choice rows add 2 px of slack.
- **`CanvasModulate` darkens everything in its canvas**, fireflies and prompts included: anything that must glow at night goes on the Overlay `CanvasLayer` (`follow_viewport_enabled`).
- **`json.dump(indent=...)` from Python explodes `world.json`** into one value per line; keep its compact one-entry-per-line style when editing it by script.
