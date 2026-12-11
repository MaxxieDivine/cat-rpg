# Dialogue

How this part of the game is built. Moved out of CLAUDE.md on 2026-12-11; section names in "see ..." references are the same as before. Update this file in the same commit when you change this system.

## Milestone 2: dialogue (how it fits together)
- **Core (headless, preload):** `scripts/core/game_state.gd` (flags + bonds), `dialogue.gd` (runs one conversation node by node), `dialogue_validator.gd`, `typewriter.gd` (cps, pauses, blip counting). The **autoloads** `GameState` and `DialogueManager` (`scripts/autoload/`, registered in `project.godot`) are thin Nodes around them; tests use the core classes directly. The game screen calls `GameState.reset()` when it starts (a new game).
- **Registries:** `data/state.json` lists every flag (`bool`, or `string` with its `values`), the cats that have bonds (`bonds`, each starts at 0) and the `expressions` (neutral/happy/sad/annoyed). `data/speakers.json` has each speaker's name, colour (portrait + name plate), `side` (`fern` is `right`) and voice (`pitch`, `volume_db`, `blip_ms`). A new flag or speaker goes in these first or validation fails.
- **NPCs:** `world.json` `npcs` entries have `id` (= speaker id), `art`, `frames`, `pos` (or a pacing `path` + `speed` + `pause`), `footprint`, `talk_radius` (22), `behavior` (`sit`/`lie`/`pace`/`stand`) and `dialogue` (file path). `scenes/npc.tscn` (`scripts/view/npc.gd`) is the reusable NPC scene; its exports (id, display name, voice pitch, dialogue file, ...) are filled from those files. NPCs keep `npc_spacing` (world.json, [24, 16] px on x or y) between their zones (footprint, or the whole pacing loop) and from Fern's start: `world.gd` moves one that is too close sideways on load and warns (`test_npcs_in_world_json_keep_their_spacing` keeps world.json clean). Keep NPC feet at world y <= ~235: below that, the camera (limited to the world edge) can't lift them above the dialogue box at view.max (a smoke test checks every NPC).
- **Talking:** Interact next to the nearest talkable NPC in range (it gets the bobbing paw print) calls `World.interact()`, which locks movement, stops the NPC and turns both to face each other, then `DialogueManager.start(file)`. While the box is open the touch controls hide, a tap anywhere advances, and the camera eases so both cats sit above the box.
- **Dialogue box** (`scripts/view/dialogue_box.gd`): see Milestone 3 below. Interact finishes the line, then advances; a blinking arrow marks a finished line. Choices appear after the line has typed out. Font: Pixelify Sans (`fonts/`, SIL OFL, license in `fonts/PixelifySans-OFL.txt`), looked up by key `font.dialogue`.
- **Voice** (`scripts/view/voice.gd`): generated tones (no audio files), one every `blip_every` (2) characters, pitch +- `pitch_jitter` (5%), on the `Voice` bus (`default_bus_layout.tres`). Created by the game screen, so nothing plays before tap-to-start.

## Dialogue files
One JSON file per conversation in `data/dialogue/` (`bram.json`, `sorrel.json`, `wick.json`):
```json
{
	"start": "start",
	"nodes": {
		"start": {"branch": [
			{"if": {"talked_wick": true}, "next": "repeat"},
			{"next": "hello"}
		]},
		"hello": {"speaker": "wick", "expression": "happy", "text": "Well, hi.", "choices": [
			{"text": "Eat it.", "next": "kept", "set": {"vole": "kept"}, "bond": {"wick": 1}},
			{"text": "Bring it to Sorrel.", "next": "shared", "set": {"vole": "shared"}}
		]},
		"kept": {"speaker": "wick", "text": "Our secret.", "set": {"talked_wick": true}, "end": true}
	}
}
```
- A **line** node has `speaker` (a speakers.json id: name plate, voice, portrait side), `text`, optional `expression` (default `neutral`) and exactly one of `next` (node id), `choices` (1-3, each `text` + `next` + optional `set`/`bond`/`if`: a choice with an `if` shows only while it matches, at least one has none) or `"end": true`.
- A **branch** node has only `branch` (plus optional `set`/`bond`): entries are checked in order, the first whose `if` matches wins (`if` = flag -> value, all must match; `null` = string flag unset; unset bools are `false`). The last entry has no `if`: the fallback.
- An **await** node has only `await` (a screen, e.g. `name_editor`), `next` (confirmed) and `cancel` (cancelled), plus optional `set`/`bond`: the conversation waits while game.gd shows that screen.
- Text and choices may use `{player_name}`, `{name_<cat id>}` and state.json `text_vars` (`{patrol_mates}`); the validator rejects others.
- `set` writes flags (`{"vole": "kept"}`), `bond` changes bonds (`{"wick": 1}`). A node's apply when it is entered (so put `talked_x` on the last line), a choice's when it is picked.
- Repeat lines: the `start` node is a branch on `talked_<cat>`; the full conversation sets it on its last line.
- Fern's own choice is echoed as a `fern` line (shown on the right) before the reply.
- **Validation** (`tools/validate_dialogue.gd`, a CI step, and `tests/test_dialogue_files.gd`) fails on: missing start/next targets, unreachable nodes, unknown flags, values, speakers, bond cats, expressions or fields, more than 3 choices, a line without exactly one exit, a branch without a final fallback (or entries after it), and nodes that can never reach an end.
