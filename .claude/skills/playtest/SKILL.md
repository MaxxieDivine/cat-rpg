---
name: playtest
description: Use after building or changing a story beat, an area, followers, speech bubbles, dialogue or anything a player walks through in the cat-rpg Godot game, and when asked to playtest a build or a pull request. Runs the playtester bot (plays like a player, reads every line) and reads its report.
---

# Playtest a cat-rpg build

The playtester plays scenarios from `data/playtests/` in the real game with a stick and the interact button, and writes a report. Full notes: `docs/systems/playtester.md`.

1. `tools/setup_godot.sh`, then `godot --headless --path . --import || true` on a fresh checkout.
2. If the change has no scenario yet, add one: copy `data/playtests/gathering_setting_out.json`, start from the Scene select preset just before the beat, and write the steps a player would take (`scenes`, `go` to the arrow / an exit / a marker / a cat, `talk`, `turn_back`, `idle`). Give it both styles (`walk`, `trot`) when cats follow Fern.
3. Run it with screenshots: `xvfb-run -a tools/playtest.sh -- --out=/tmp/pt --only=<id>` (headless without `xvfb-run` gives the numbers only).
4. Read `/tmp/pt/report.md` and look at each run's `contact_sheet.png`. Warnings to take seriously: bubble lines cut off or never shown, talk spots never played, followers behind their place or in a heap, Fern stuck, a step that didn't finish.
5. Say what you fixed and what you left, in the PR and `docs/STATUS.md`. The bot can't judge fun: anything about feel goes to Max as a question, not a verdict.
