# Status

Updated 2026-12-11 · main at `3888eac` (PR #34) · live at https://maxxiedivine.github.io/cat-rpg/

This is the one place that says what's built and what's next. Every PR updates it. After each merged part, Max pastes it into the planning project as `claude/status.md`. Roadmap numbers (1.2, C.1, 2.14) are from the planning project's roadmap.

## Now
**Combat sandbox, Part C: Wick's ally AI.** Spec and handoff notes: `docs/milestones/combat-sandbox.md`.

## Next up
1. Combat sandbox Parts D (special gauge, Fern's specials) and E (commanding Wick).
2. Raid Part E (roadmap 2.16): clear debris, smooth scratched ground, restock the pile, Larch's closing line, `camp_rebuilt`.
3. The Gathering (2.17 to 2.21): the trip, the Great Hollow, Violet, Fern's warrior name, the Vex reveal. Its spec is still only in the planning project.

## Done (newest first)
| Date | What | PR | Roadmap |
| --- | --- | --- | --- |
| 2026-12-08 | Combat sandbox B: the fox AI, flee / back-off endings | #34 | (new) |
| 2026-12-08 | Combat sandbox A: arena, fighter basics, Fern's moves, moss dummy | #32 | (new) |
| 2026-12-03 | Raid D: rebuilding meeting, materials, den repairs | #30 | 2.15 |
| 2026-11-28 to 12-03 | Real portraits: Fern, Slate, Vex, Wick, Rook, Bram, Sorrel, Larch | #25, #26, #31 | (new) |
| 2026-11-29 to 12-01 | Raid A to C: meeting and meal, night raid, driving the rogues out | #27 to #29 | 2.12 to 2.14 |
| 2026-11-28 | Rescuing Wick A: scene select, rest, night trip, coin flip, prisoner den | #23, #24 | 2.8 |
| 2026-11-27 | Footsteps on a cat's gait | #21, #22 | polish P2 |
| 2026-11-25 to 11-26 | Rogue story A to C: news, the rogue by the river, the rogue camp | #18 to #20 | 2.5 to 2.7 |
| 2026-11-23 | Patrols: Hunting Grounds 2, deputy patrols, border marking | #17 | 2.2 to 2.4 |
| 2026-11-22 | Pause and mute when the app is in the background | #16 | (new) |
| 2026-11-21 | Camp landmarks: Leader's Rock, deputy's spot, apprentices' den | #14, #15 | C.1, C.2 |
| 2026-11-21 | Name Editor: rename any cat, rank symbols (testing feature) | #12, #13 | (new) |
| 2026-11-20 | Hunting Grounds, passing out, patient hunting | #10, #11 | 1.1, 1.2 |
| 2026-11-19 | Needs v1, mobile readability pass, animated cats | #7 to #9 | 0.2, 0.3 |
| 2026-11-11 | Vertical slice: meadow, dialogue, atmosphere, fullscreen, installable | #1 to #6 | 0.1 |

## Skipped for now
- **Rescuing Wick B to D (2.9 to 2.11):** cover and quiet movement, guards with sight cones, escaping the prisoner den. A coin flip still decides the rescue, and the prisoner den ends in "To be continued".
- **Phase 1 basics:** 1.3 tribe hunger (only the scripted raid meal exists), 1.4 day end, 1.5 save and load (only `save_data()` hooks), C.3 other dens (only the warriors' den entrance), C.4 Sunning Rock.

## Open bugs and polish
- **"Clan" wording:** about a dozen player-facing lines still say "Clan" or "clanmates" (`rook.json`, `slate.json`, `naming.json`, `rogue_camp.json`, `night_caught.json`, `strings.json`, `state.json`), and `hunt.delivered` says "Fresh-kill for the Clan." Fix to "tribe" and "fresh-catch".
- **P1, goal arrow:** doesn't turn toward goals behind Fern or in another area.
- **P3, prey not drawn in Fern's mouth** (reported 2026-12-07 during the rebuild). "Paths can't be cleared" in the same report is raid Part E, which isn't built yet.

## Combat: what Max found (2026-12-11)
Max played the fox fight: **fine as it is for now**, not urgent. Improvements for later:
- Movement and attacks don't feel as fluid as wanted.
- The fox's bite sometimes feels too accurate.
- Dodge could become a dodge-and-roll, with its own animation.

## Phone checks still open
These sessions ended without seeing the build on a real phone. Max, tick off what you've already checked.
- [x] Combat sandbox A and B (`3888eac`): played by Max, see above
- [ ] Raid D (`93775d7`)
- [ ] Scene select button on the title (`f1e3808`)
- [ ] Rogue story C (`e24eb4f`)
- [ ] Patrols (`bf19df3`)
- [ ] Apprentices' den (`2e9581b`)
- [ ] Patient hunting (`59656e2`)
- [ ] Mobile readability pass (`3897468`)

## Decisions
- 2026-12-11: Planning lives in the claude.ai project; status lives here. Build notes moved from CLAUDE.md to `docs/systems/`.
- 2026-12-07: Combat is real-time with pause, not turn-based. The planning roadmap's Phase 5 still needs rewriting to match.
- 2026-12-07: The introduction ends at the Gathering, where Larch gives Fern her warrior name. Four tribes: Flowing Streams (ours, Larch), Rustling Leaves (Storm), Flapping Wings (Moth), Stealthy Paws (Sleek).
- 2026-11-29: "Tribe" and "tribemate", never "Clan".
- 2026-11-29: After the rescue the rogues raid at night; the tribe drives them out of the camp, not the territory.
- 2026-11-23: Patrols come in two kinds only: hunting and border.
