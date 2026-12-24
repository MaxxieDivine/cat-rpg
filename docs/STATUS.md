# Status

Updated 2026-12-23 · main at `22cfcbb` (PR #45) · live at https://maxxiedivine.github.io/cat-rpg/

This is the one place that says what's built and what's next. Every PR updates it. After each merged part, Max pastes it into the planning project as `claude/status.md`. Roadmap numbers (1.2, C.1, 2.14) are from the planning project's roadmap.

## Now
**The Gathering trip, 2.17: setting out** (in review). Spec and handoff for the whole trip (2.17, 2.18, 2.18b): `docs/milestones/gathering-trip.md`; how 2.17 is built: `docs/systems/gathering.md`.

## Next up
1. The Gathering trip, 2.18: the stream, the drinking stop and Violet across the water; then 2.18b, the Meeting Path and the rim. Violet is built but not placed: her NPC entry goes in with 2.18.
2. Cat Studio: Max tries Generate (PR #47) and says which kept animations go in the game for everyone (Claude adds them to `kept` in `data/anim_ideas.json`); Max has more tweak ideas. The pixel editor (old stage 2) waits: Max wants generation first.
3. The Gathering itself (2.19 to 2.21): the Great Hollow, Fern's warrior name, the Vex reveal. Its spec is still only in the planning project; direction notes are in `docs/planning/gathering-and-beyond.md`.
4. Combat sandbox, Part E: commanding Wick (the pause menu and his specials). Spec and handoff notes: `docs/milestones/combat-sandbox.md`.

## Done (newest first)
| Date | What | PR | Roadmap |
| --- | --- | --- | --- |
| 2026-12-24 | Animation requests: Max asks Claude for an animation, Claude makes versions A, B and C, and the gallery's Animations tab shows them side by side with a Pick button each (first set: Fern's Tail-up hello and Bat at a leaf). Recipes can now move the tail, the front paw, the head and the eye on every standing cat. New requests reach the live gallery from the `anim-requests` branch without a merge; the pick is told to Claude in chat. Tests pass headless and with a display; phone and small phone screenshots checked. The live file hasn't been read by a real browser yet | #50 | (new) |
| 2026-12-24 | Playtester (`tools/playtest.sh`, `docs/systems/playtester.md`): a bot plays scenarios from Scene select presets with a stick and the interact button, reads every line, and reports bubbles cut off or never shown, talk spots missed, followers behind or in a heap, getting stuck, control taken, with screenshots. Walking and trotting. CI runs it on every push and PR (report on the run summary, never fails the build). Scenarios: camp walk, Gathering setting out (walking and trotting). 514 tests pass headless; camp walk screenshots checked; Gathering run checked locally on PR #46's branch | #48 | (tool) |
| 2026-12-24 | Gathering trip walk fixes (found by playing it with the playtester from PR #48): the tribe's speech bubbles carry on into the next area instead of being cut off when Fern walks out; a stop talk waits for the line being said and the rest of the chat plays after it; the tribe no longer piles onto Fern when she stops just inside an area; the tribe walks to the entrance a little faster than Fern so it's there before she leaves. Playtester rerun walking and trotting: every bubble shows in full, followers keep their places. Tests pass headless and with a display | #49 | 2.17 (fix) |
| 2026-12-23 | Cat Studio, Generate: a Generate button lists animations the cat could use (Drink, Sniff, Peer); Generate animation drafts one from the cat's idle frame in its own colours and plays it; Keep makes it one of the cat's animations on that device (the Studio lists it, the game can play it: Fern drinks with it at the pond), Toss drops it. 517 tests pass headless; studio tests with a display, phone and small phone screenshots checked | #47 | (new) |
| 2026-12-23 | Gathering trip 2.17, setting out: right after Larch's rebuild scene he calls the tribe to tonight's Gathering (Max's lines), a fade to night, the whole tribe (Larch, Rook, Wick, Bram, Sorrel) walks to the camp entrance ("Meet the others at the camp entrance.") and follows Fern out ("Head to the Gathering.", an arrow by the next exit). New and reusable: walk-and-talk speech bubbles over the cats while Fern keeps walking, and a stop talk in the Hunting Grounds (the Gathering, the truce, the four tribes) with the tribe gathered round Larch. Hunting Grounds 2 says "To be continued" for now. Scene select: Gathering: leaving camp, Gathering: Hunting Grounds. Tests pass headless and with a display; desktop and phone screenshots checked | #46 | 2.17 |
| 2026-12-23 | Cat Studio, stage 1 (Scene select > Cat Studio): every cat's animations frame by frame, big and crisp, with onion skin, a feet line, a pixel grid, Play / Pause / step / Slow, a frame strip and the colours each frame uses; says where each animation's frames come from (pack, recolour, recipe). Landscape, like the game. Tests pass headless and with a display; phone, small phone and desktop screenshots checked | #45 | (new) |
| 2026-12-22 | New cat animations from existing frames, for review: `tools/compose_anim.gd` (recipes in `data/anim_recipes/`, whole-pixel moves only, never writes over pack art) and Fern's test stalk, pounce and tail flick; the gallery's new Animations tab plays each beside the animations it was made from (Slow, Previous / Next). Nothing in the game plays them yet; the fox doesn't have them yet. Tests pass headless; gallery screenshots checked with a display | #44 | (new) |
| 2026-12-22 | Raid E: drag the 4 pieces of debris off the paths and smooth 3 patches of scratched ground (3 presses each, the claw marks fade); new checklist row "Ground smoothed"; Rook offers a hunting patrol for the pile (Bram and Wick, five prey; any prey on the pile counts, it fills, the rogues' bones go); with everything done Larch's closing line under the rock, `camp_rebuilt`, nothing wrecked. Scene select: Rebuild: last jobs, Camp rebuilt. 480 tests pass headless; desktop and phone screenshots checked | #43 | 2.16 |
| 2026-12-21 | River crossing (test scene): Scene select > "River crossing (test)". A wide river with stepping stones; aim with the stick and press interact to hop (the pounce leap), landing only on stones, so no falling and no wading in. One fork: the wrong branch ends at a gravel bar with a sprig of catmint (a one-time find, flag `found_catmint`, ready for a future item system). Not on the way anywhere yet, no exits. 464 tests pass headless and with a display; desktop and phone screenshots checked | #42 | (new) |
| 2026-12-20 | Gallery (Scene select > Gallery): Areas tab with a picture tile of every outdoor area (tap to walk around it, a Gallery button to come back) and Cats tab with every named cat (tap for its page: animations, portrait, Hear voice, Previous / Next). Lists come from the data, so new areas and cats show up by themselves. Tests pass headless and with a display; phone and desktop screenshots checked | #41 | (new) |
| 2026-12-17 | Violet, Fern's friend from the Tribe of Rustling Leaves: lilac recolour of Wick (idle, walk, meow), soft muffled voice, bond, `talked_violet`, first conversation (met on the way to the Gathering). Not placed in any area yet; placeholder portrait until Max paints one. First cat made with the add-a-cat skill. Tests pass headless; screenshots checked with her placed in camp for a local check only | #40 | 2.19 (part) |
| 2026-12-13 | Combat sandbox D: one shared special gauge (2 segments; Fern's hits fill it most, Wick's a little, a slow creep over time) and Fern's specials for one segment each: Raking claws (U / pad Y / Rake button: 4 strikes, standing still) and Pounce (I / pad B / Pounce button: a leap at the fox, a heavy hit that cuts its bite's wind-up short). "Gauge not full" when it can't pay. Cut-in hook, off. Also fixes the night raid touch test, which failed now and then with a display because Slate could pace out of reach during its screenshot. 452 tests pass headless and with a display; desktop and phone screenshots checked | #39 | (new) |
| 2026-12-13 | Combat sandbox C: Wick fights beside Fern on his own (follows, flanks the fox, weak swipes that can interrupt its bite, backs off when hurt, sits out at 0). 435 tests pass headless and with a display; phone screenshot checked | #37 | (new) |
| 2026-12-11 | Wording: every line the player sees says tribe, tribemate and fresh-catch | #36 | (fix) |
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
- **P1, goal arrow:** doesn't turn toward goals behind Fern or in another area.
- **P3, prey not drawn in Fern's mouth** (reported 2026-12-07 during the rebuild). On 2026-12-22 the carried mouse did show in a desktop screenshot, but it is small and close to Fern's colour, so it may be hard to see on a phone. Max, check it there. "Paths can't be cleared" from the same report is fixed by raid E.

## Combat: what Max found (2026-12-11)
Max played the fox fight: **fine as it is for now**, not urgent. Improvements for later:
- Movement and attacks don't feel as fluid as wanted.
- The fox's bite sometimes feels too accurate.
- Dodge could become a dodge-and-roll, with its own animation.

## Phone checks still open
These sessions ended without seeing the build on a real phone. Max, tick off what you've already checked.
- [ ] Gathering trip 2.17: Scene select > Gathering: leaving camp; walk into the tribe with the joystick and read the bubbles, walk out, read the Hunting Grounds bubbles, tap through the stop talk (or start from Camp rebuilt for Larch's call)
- [ ] Cat Studio: Scene select > Cat Studio; flip through a few cats and animations, pause and step through Fern's tail flick, try the frame strip and the Onion skin / Feet line / Grid toggles
- [ ] Cat Studio Generate: on Fern, tap Generate, pick Drink, Generate animation; Toss it, generate again and Keep it; then drink at the camp pond and watch her use it
- [ ] Animation requests: Scene select > Gallery > Animations; compare A, B and C of Tail-up hello and Bat at a leaf, tap Pick, tell Claude the letters
- [ ] Animations tab: Scene select > Gallery > Animations; flip through stalk, pounce and tail flick, try Slow
- [ ] Raid E: Scene select > Rebuild: last jobs; clear a path and smooth a patch with the paw button, take Rook's patrol, bring prey to the pile, finish for Larch's line
- [ ] River crossing (test): hop across with the joystick and paw button, take the wrong branch for the catmint, hop back
- [ ] Gallery: open Scene select > Gallery, tap an area and the Gallery button to come back, flip through the cats and try Hear voice
- [ ] Violet: nothing to see in the game yet; check her look, name plate and voice on a phone once she's placed on the trip
- [ ] Combat sandbox D, specials: fill the gauge on the fox, try Rake in its opening and Pounce into its tell, and tap a dim button to see "Gauge not full"
- [ ] Combat sandbox C, Wick as an ally (PR #37): play a few fights with Wick in
- [x] Combat sandbox A and B (`3888eac`): played by Max, see above
- [ ] Raid D (`93775d7`)
- [ ] Scene select button on the title (`f1e3808`)
- [ ] Rogue story C (`e24eb4f`)
- [ ] Patrols (`bf19df3`)
- [ ] Apprentices' den (`2e9581b`)
- [ ] Patient hunting (`59656e2`)
- [ ] Mobile readability pass (`3897468`)

## Decisions
- 2026-12-24: New animations come from requests in chat, three versions each, picked in the gallery (Max; instead of a private page or an AI button in the game). Choices Max can change: versions show on the Animations tab, not in Cat Studio; the pick is said in chat because a device's pick can't reach Claude; new requests are read from the `anim-requests` branch so only the picked one needs a merge.
- 2026-12-23: Cat Studio generates before it edits (Max, on a call): pick from a list, Generate, then Keep or Toss; editing comes later. Kept animations are saved on the device and made from the idle frame when needed; Claude makes one permanent by adding it to `kept` in `data/anim_ideas.json`.
- 2026-12-23: Gathering trip 2.17 choices Max can change: Larch's call plays right after his rebuild scene, then a fade straight to night (no afternoon in between); the tribe walks in the order Larch, Rook, Wick, Bram, Sorrel behind Fern; bubbles show one line at a time, about 2 to 4 seconds each, and each talk plays once; the stop talk gathers the tribe below Larch on the path; Hunting Grounds 2 ends this part with a "To be continued" line. The "Camp rebuilt" preset now leads straight into the call.
- 2026-12-23: Cat Studio is our own tool, built in the game (no PixelLab or other paid tool; Max, 2026-12-22). Stage 1 first. Choices Max can change: it's landscape like the rest of the game; it lists every cat in cats.json, extras (fox, sleepers, captives, rogues) included; every animation loops in it, one-shots too; buttons are tap-only and keys drive it directly.
- 2026-12-22: New cat animations are built from the frames we have first (Max's plan); Fern's stalk, pounce and tail flick are for review in the gallery only. Step 5 of the plan (recolours for the cats sharing Fern's frames, i.e. the fox; docs) waits on Max's yes. Choices Max can change: the Animations tab shows animations in place (no travel), Slow is a quarter speed.
- 2026-12-22: Raid E choices Max can change: dragging debris aside or smoothing works with something in Fern's mouth (paws); debris "counts as a branch" by giving Fern a branch to carry when her mouth is empty and a den still needs one; scratched ground is 3 patches of 2 claw marks, 3 presses each, with its own checklist row; any prey on the pile counts, not only prey from Rook's patrol; the bones go with the first prey; Larch gathers the tribe again for his line.
- 2026-12-21: Platforming is a mini-game for getting around, not a skill test. The river crossing is plain aim-and-hop (no timing) and its first find is catmint; both are defaults until the customer weighs in. It is a test scene in Scene select until it has a place on the map.
- 2026-12-20: The gallery shows outdoor areas only (dens left out) and only named cats (those with a speaker entry; sleepers, captives, rogue placeholders and the fox left out). Visiting an area starts a fresh game there with no story flags.
- 2026-12-17: Fern meets Violet on the way to the Gathering (not on a border patrol), then again in the Great Hollow. Where on the trip is part of the trip plan. Her voice blips are soft and muffled.
- 2026-12-13: Part D choices Max can change: one shared gauge (as the spec starts); the gauge fills by damage, so weak swipes fill less; specials fill nothing; Pounce interrupts the fox's wind-up and Fern can't be bitten mid-leap; a bite cuts the rake short; the cut-in hook is off.
- 2026-12-11: Planning lives in the claude.ai project; status lives here. Build notes moved from CLAUDE.md to `docs/systems/`.
- 2026-12-07: Combat is real-time with pause, not turn-based. The planning roadmap's Phase 5 still needs rewriting to match.
- 2026-12-07: The introduction ends at the Gathering, where Larch gives Fern her warrior name. Four tribes: Flowing Streams (ours, Larch), Rustling Leaves (Storm), Flapping Wings (Moth), Stealthy Paws (Sleek).
- 2026-11-29: "Tribe" and "tribemate", never "Clan".
- 2026-11-29: After the rescue the rogues raid at night; the tribe drives them out of the camp, not the territory.
- 2026-11-23: Patrols come in two kinds only: hunting and border.
