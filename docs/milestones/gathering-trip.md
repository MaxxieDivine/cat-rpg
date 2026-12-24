# Milestone: The Gathering trip (2.17, 2.18, 2.18b)

Copied from the planning project's "Gathering trip plan" (rev 7, settled with Max on 2026-12-17). The trip replaces Part A and Part B of the Dec 7 Gathering milestone: no platforming, no fight, about 3 minutes, the whole tribe walking together and talking.

## Status and handoff (read this first)
- **2.17 Setting out with the whole tribe: built, in review** (this PR). How it is built: `docs/systems/gathering.md`.
- **2.18 The stream and Violet across the water: next.**
- **2.18b The Meeting Path and the rim:** after 2.18.

### Notes for 2.18 (from building 2.17)
- **Talks are data:** add a `talks` entry to `hunting_grounds_2.json` with `"when": {"gathering": "out"}`: `lines` for bubbles, `cutscene` for the stop talk. The stop talk can gather the tribe the same way (a marker + a zone in the layout, the gather step).
- **The arrow:** add `"hunting_grounds_2": "<new exit id>"` to story.json `gathering.next_exit`.
- **Replace** Hunting Grounds 2's `on_arrive` ("To be continued...") once the new exit exists.
- **Drinking at the stream:** today only the camp pond gives water (`world.pond`); the stream needs its own drink spot.
- **Violet's tribe on the far bank:** NPCs with a `path` and a `when`, tinted; she can speak in a bubble (a `talks` line with speaker `violet`, but a bubble only shows over a cat in the area, so she must be an NPC there).
- **Bubble speakers** must be in the area (followers count); lines are kept to 48 characters by `test_talk_lines_are_real_and_short`.

## The trip
- Max's (Dec 17): get to the Gathering fairly quickly. Walk a couple of areas together, with some conversation, meet Violet on the way, then the Gathering. Platforming gets its own sandbox after the Gathering.
- Max's: an easygoing walk. Hunger and thirst keep running, and the route passes water where tribemates drink.
- Max's: the tension comes from the talks: things are changing, the rogues are becoming a problem, and the tribes might have to work together, which will be hard because they're so different. No sign of the rogues on the way; the tribe half expects them at the Gathering.
- Max's: everybody at the camp goes, and the camp is left as it is.
- Suggestions taken: no fight on the way; night tint; no saving partway (save and load isn't built); walk-and-talk bubbles plus one stop talk per area; the goal "Head to the Gathering" with the arrow on the next exit; the group never crosses another tribe's land.
- Route: Hunting Grounds (the Gathering, the truce, how different the four tribes are) -> Hunting Grounds 2 (a drinking stop at the stream, the rogues, Violet's tribe across the water) -> the Meeting Path (new, small: Violet walks with Fern, Storm and Larch greet stiffly) -> the rim of the Great Hollow.

## 2.17 Setting out with the whole tribe (M)
- After `camp_rebuilt`, Larch's full-moon line plays (Max's draft), the night tint comes on, and the goal reads "Meet the others at the camp entrance."
- Every camp cat walks to the patrol meeting spot and follows Fern out, reusing patrol following.
- Walk-and-talk lines (new, reusable): talk spots in an area's layout; bubbles over the speaking cats while she keeps walking.
- One stop talk per area: the dialogue box with portraits, control handed back after.
- Hunting Grounds at night: the first talk. Goal "Head to the Gathering", the arrow on the next exit.
- Scene select: "Gathering: leaving camp".
- Done when: Larch's line plays after the rebuild and the whole tribe follows me out; bubbles appear over the right cats as I walk, and walking never stops for them; the stop talk in the Hunting Grounds plays and hands control back; it all works on phone, keyboard and gamepad.

## 2.18 The stream and Violet across the water (S-M)
- Hunting Grounds 2 at night with a drinking stop: tribemates drink at the stream's edge, Fern drinks there with the paw prompt (the stream needs a drink spot).
- The second talk at the water: the rogues, from the rescue and the raid to whether they'll keep growing.
- Violet's tribe walks the far bank toward the same place (tinted cats on a route), and Violet calls over to Fern in a bubble.
- A new exit along our bank toward the Meeting Path; the old trail to the rogue camp stays.
- Done when: the tribe stops to drink and I can drink too; Violet's tribe walks past and Violet calls to me; the second talk plays and the new exit takes the tribe onward; phone, keyboard and gamepad.

## 2.18b The Meeting Path and the rim (S-M)
- A new small area where the tribes' paths join below the Hollow (use the add-area skill).
- Violet's group crosses over; Violet joins the cats following Fern for the third talk (her tribe's side, whether the tribes could ever work together). Storm and Larch greet each other, a little stiffly.
- At the top, a short cutscene pans over the Hollow under the full moon. Larch: "Stay close. And remember, no claws tonight." Violet runs ahead: "I'll save you a spot. Find me down there!"
- Hands off to 2.19 (the Great Hollow); until then an "End of the trip" card is fine. Scene select: "Gathering: the Meeting Path".
- Done when: I walk from Hunting Grounds 2 into the Meeting Path with the tribe; Violet walks with me and the third talk plays; the rim cutscene plays and Violet runs ahead; phone, keyboard and gamepad.
