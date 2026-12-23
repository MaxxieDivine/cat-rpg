# The playtester

How the automated playtester works (added 2026-12-23). Update this file in the same commit when you change it.

## What it is
A bot that plays the real game the way a player would and writes a short report. It is not a test: it never fails a build over what it finds, and it can't tell whether something is fun (people do that). It answers "does this seem to work, and how long does it take?" for the systems every story beat leans on.

- **Plays like a player:** opens the real app (`scenes/app.tscn`) at desktop size (or phone, `--screen=phone`), starts at a Scene select preset, then only pushes an analog stick (`Input.action_press` with strength, like a gamepad) and presses interact (E). It never teleports Fern or sets flags. It plans a way round solids with `tools/playtest/pathfinder.gd` (A* on a 4 px grid, using `world.gd`'s own collision rules), so it walks round props like a person would, and it follows the goal arrow like a player.
- **Reads every line:** a patient reader. It waits for each line to finish typing, then reads it (`read_pad_s` + characters / `read_cps`) before pressing on, and picks the first choice. Times it reports for scenes therefore include reading at that pace; "Longest typing" is the game's own part.
- **Two styles:** `walk` and `trot` (Shift held while moving), so escort pacing is checked at both speeds.

## What it watches (`tools/playtest/observer.gd`)
Every frame, without changing the game:
- **Control taken:** stretches where a cutscene, conversation, fade or the Name Editor holds Fern; stretches with nothing to read.
- **Conversations and cutscenes:** each line's speaker, time to type and time it held Fern; lines per scene.
- **Speech bubbles:** each line's speaker, how long it showed against how long the game meant (`chatter.seconds_for`); **cut off** if shorter, and by what (Fern left the area, a scene started), with the lines of that talk that never showed; time the speaker was off screen; distance from Fern.
- **Walk-and-talk spots** that were open but never played because Fern left the area without passing through them.
- **Followers:** each one's distance from its place in line (its spot on Fern's trail, `follow_gap` x place) in body lengths, how long it stayed behind, time off screen, average distance from Fern; whether every follower arrived in each new area; **heaps** (three or more of Fern and her followers with sprites on top of each other); cats still walking to their spot when Fern left an area.
- **Getting stuck:** pushing the stick for `stuck_s` without moving (screenshot, then it plans again and sidesteps).
- **Fades**, hunger and thirst at start and end, script time per frame (`app.logic_ms`).

Thresholds live in `data/playtests/config.json` (a body length is 23 px, Fern's walk frame nose to tail).

## Running it
```sh
tools/playtest.sh                                   # every scenario, headless: numbers only
xvfb-run -a tools/playtest.sh -- --out=/tmp/pt      # with screenshots
tools/playtest.sh -- --only=gathering --style=trot  # one scenario, one style
```
It writes `report.md` (findings first, details folded), `report.json` (every number) and, with a display, one folder per run with screenshots: every `shot_every_s` of free play, each bubble line, the first time a follower falls behind, a heap, getting stuck, and `contact_sheet.png` with them all. `tools/playtest.sh` fails only on a script error.

**CI** runs it on every push and pull request (after the tests, under xvfb, `continue-on-error`): the report goes in the run's summary page and the screenshots in the `screenshots` artifact under `playtest/`.

## Scenarios (`data/playtests/<id>.json`)
One file per scenario, named after its id: `id`, `label`, `preset` (a Scene select preset), `styles` (`walk`, `trot`), optional `requires_presets` + `requires_note` (skipped, not failed, on builds that don't have that story point yet), and `steps`, played in order (a step that doesn't finish stops the run and is reported):
- `{"do": "scenes"}`: let whatever starts by itself play (lines are read), until control has been back `settle_s`.
- `{"do": "go", "to": {...}, "until_area": "<id>", "max_s": 90}`: walk there. `to` is one of `{"arrow": true}` (the exit nearest the goal arrow), `{"exit": "<id>"}`, `{"marker": "<name>"}`, `{"npc": "<id>"}`, `{"pos": [x, y]}`. With an exit or the arrow it is done once the next area (or `until_area`) has loaded; conversations and scenes on the way are read as they come.
- `{"do": "talk", "npc": "<id>"}`: walk up to them, press interact, read it all.
- `{"do": "turn_back", "s": 2}`: walk back the way she came for a moment (players look around; checks followers when Fern doubles back).
- `{"do": "idle", "s": 3}`: stand still (followers settle, bubbles go on).
- Any step can have `"say"`: how the report names it.

Scenarios now: `camp_walk` (a plain day: talk to Bram, walk to Larch's rock, out to the Hunting Grounds and back) and `gathering_setting_out` (from "Camp rebuilt": Larch's call, follow the arrow out with the tribe, through the Hunting Grounds and its stop talk, turn back once, on to Hunting Grounds 2; walking and trotting; needs the Gathering trip 2.17).

**When you build a story beat**, add or extend a scenario that plays it from its preset the way a player would, run it, and read the report before asking Max to try it. Add new kinds of checks to the observer and report (and `tests/test_playtest.gd`) rather than to one scenario.

## Tests
`tests/test_playtest.gd`: every scenario uses known steps, targets and presets; the config has every threshold; the route finder plans a walkable way across camp; the report turns numbers into the right findings. The playtester itself isn't in `tools/run_tests.sh` (it is slow and never fails a build).
