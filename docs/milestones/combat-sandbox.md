# Milestone: Combat sandbox (real-time with pause)

## Status and handoff (read this first)

- **Part A: done** (PR #32, merged and deployed, merge commit `85fc310`). The sandbox, fighter basics, Fern's move / swipe / dodge and the moss dummy. How it is built is in CLAUDE.md, "Combat sandbox".
- **Part B: done.** The fox: `scripts/core/fighter_ai.gd` (its state machine), flee / back-off endings in `combat.gd` and `fighter.gd`, the end panel in `combat_sandbox.gd`, fox art (a recolour of Fern's sheets). How it is built is in CLAUDE.md, "Combat sandbox".
- **Part C: done** (2026-12-13). Wick's ally AI: `fighter_ai.gd` `_ally()` (`"brain": "ally"`), Wick in the default roster. How it is built is in `docs/systems/combat.md`.
- **Part D: done** (2026-12-13). The shared special gauge (2 segments) and Fern's Raking claws and Pounce, with a cut-in hook (off). How it is built is in `docs/systems/combat.md`.
- **Part E: next.** Commanding Wick. Start here.

### Notes for Part E (from building Part D)
- **The gauge is already shared:** `combat.gauge` (segments, `combat.segments`), `can_afford(f)` checks `special_cost` of a fighter, `fill_gauge()`. Wick's commands spend from the same gauge; give his kind `special_cost` (or a per-special cost) and grey his menu items with `can_afford(wick)`.
- **Specials are fighter states:** `fighter.start_special(which, at, bounds, solids)` and the states `rake` / `pounce` / `land` in `fighter.gd`, hits dealt in `combat._resolve_specials()` with `_special_hit(... interrupts)`. Tackle can be a new state on the same pattern (run to the target, then a hit with a big `knock_px` and `interrupts` true); Distract a state that sets the fox's `last_hit_by` to "wick" every frame for a few seconds (its `pick_target()` already follows that).
- **`special_1` / `special_2` are per-fighter stats** naming specials; `combat.special(slot)` only casts the *player's*. Part E needs a `command(id, which)` that casts on Wick (his AI must not cast on its own: `_ally()` still only swipes).
- **Pausing:** `combat.is_frozen()` / `freeze_t` is the cut-in's full freeze of the core; the command menu can instead use the sandbox's `set_paused()` (stops `combat.step()`), as the Part C note says.
- **Touch room:** the phone now has Rake above Dodge and Pounce above the paw; a Wick button needs a new slot (e.g. left of Rake, or in the top bar).

### Notes for Part D (from building Part C, kept for reference)
- **Gauge from hits:** every `hit` event names `by`; Fern's and Wick's hits can feed the gauge from there (Wick: `by == "wick"`). `fighter.last_hit` is the foe a fighter hit last.
- **Wick never does more than swipe** on his own, as E4 wants: `_ally()` only ever calls `swipe()`. His specials (Part E) can be new AI states that the command menu starts.
- **Interrupts already exist:** `fighter.interrupt()` (wind-up -> recovery) and the `interrupt` event. Tackle (E2) can reuse it; it is what Wick's `interrupt_chance` rolls today.
- **Pausing:** the sandbox's `set_paused()` stops `combat.step()`; nothing in the core needs to change for a full-pause menu.

### Notes for Part C (from building Part B, kept for reference)
- **Where the AI lives:** `fighter_ai.gd` `think()` dispatches on the fighter's `brain` stat (`"fox"` now). Give Wick `"brain": "ally"` in `kinds.wick` and add `_ally()`; combat.gd already calls `think()` / `after_step()` for every `control == "ai"` fighter and moves it by the returned stick, like the player.
- **Target choice already matters:** the fox's `pick_target()` prefers `last_hit_by` if that fighter is still in the fight, else the closest cat. Wick hitting it will pull it onto him with no extra work.
- **The fox never flinches** (`hitstun_s` 0) so mashing can't cancel its bite. C3's optional "interrupt the wind-up" needs its own rule (e.g. an `interrupt_chance` stat rolled on `rng` when Wick hits during `windup`), not hitstun.
- **Endings:** `combat._check_end()`: "lose" only when the *player* is down; Wick down must not end the fight. "win" = every AI foe (`foes()`: AI fighters on the other team from the player) fled / gone. Wick at 0 currently enters `down` and stands where he fell; C1's "retreats to the edge" can reuse `retreat_dir` (fighter.gd `down` already walks along it for `retreat_s`).
- **Randomness:** `combat.rng` (seeded by combat.json `seed`, restarted by `reset()`); `test_the_same_fight_plays_the_same_from_a_reset` guards it.
- **Fleeing fighters** ignore bounds and solids (`_flee_move`) and others' feet; `is_out()` (down / flee / gone) is what "not in the fight" means everywhere.
- **Tuning:** a patient player (dodge at the end of the tell, one full swipe per opening) beats the fox in ~26 s without being bitten; standing still loses in ~20 s (`test_a_patient_player_wins_and_a_still_one_loses`).

---

Goal: a standalone test scene where the only thing you can do is fight. Fern and Wick take on a fox in real time. Fern does most of the work. Wick fights on his own with weak basic swipes, and he only uses his specials when you order him to. Ordering him pauses or slows the fight so you can pick a move.

Captured from a design talk on Dec 7, 2026.

**This replaces the turn-based plan.** The "Combat decision: turn-based" section in `feature-ideas.md` and Phase 5 of the roadmap were written around turn-based fights. Once this sandbox proves the real-time version, those need rewriting. What carries over: body-language tells, no death (fights end by fleeing or giving up), mercy and scars, and fight rules kept separate from the visuals.

**References:** Secret of Mana (attack meter that refills after each swing, ring menu that freezes time), FF7 Remake (allies fill their gauge slowly on their own and shine when you give orders; slow-time command menu; shoulder-button shortcut to an ally's menu), Guardians of the Galaxy (you only play the leader; teammates hold their own and you call their specials).

**Not part of the story.** The sandbox is its own scene, reached from the scene select menu (A1 in `milestone-rescuing-wick.md`). Later it can grow into the Training Hollow from 4.3 (mentor sparring).

**Controls are actions, not buttons.** Everything is built on these actions: `move`, `swipe`, `dodge`, `special_1`, `special_2`, `command_wick`. Map them to touch (joystick plus on-screen buttons, for phone testing) and keyboard from the start. A controller can come later for almost nothing. The target platform isn't decided yet, and this keeps it open.

This is size **L**, so it's split into five parts. Finish and test each part before the next. Each part ends with something you can play.

---

## Part A: The sandbox and Fern's moves (size M) (done)

### A1. The sandbox scene
- A plain flat clearing with a few edge bushes or rocks so you can't walk off. Gray-box art is fine.
- Opens from the scene select menu as **"Combat sandbox"**.
- **Reset button** (and a key on PC, for example R): puts everyone back at full health in their starting spots.
- **Spawn settings** as data: who's in the fight (Fern, Wick, fox) and where they start. Each fighter can be switched on or off, so you can test Fern alone.
- **Debug label** over each fighter: health, and for AI fighters their current state (for example `FOLLOW`, `WINDUP`). A toggle hides it.

### A2. Fighter basics (shared by everyone)
One fighter setup that Fern, Wick and the fox all use, with different numbers:
- Health, move speed, facing.
- **Hitbox and hurtbox:** an attack only hurts during its active frames.
- **Getting hit:** a short flash, a small knockback and a brief stun (hitstun). Nobody can be hit-locked forever (short invulnerability after a hit).
- All numbers exported in the Inspector so they're quick to tune.

### A3. Fern: move, swipe, dodge
- **Move:** eight directions, same feel as the overworld cat.
- **Swipe:** a short paw swipe in the facing direction. After each swipe, an **attack meter** refills (Secret of Mana style). Swiping before it's full still works but does less damage. This keeps mashing from paying off.
- **Dodge:** a quick hop in the move direction with a few invulnerable frames, then a short cooldown. Reuse the pounce feel from hunting if it fits.

### A4. Training dummy
- A **moss dummy** that stands still, takes hits, shows numbers and never dies (it resets). Lets you tune swipe range and damage without anything fighting back.

### Done when (Part A)
- I can open the sandbox from scene select and reset it at any time.
- Fern moves, swipes and dodges on both touch and keyboard.
- Swiping before the meter refills does less damage, and I can see the meter.
- Hits flash, knock back a little and show damage on the dummy.
- I can turn fighters on and off and change numbers without touching code.

---

## Part B: The fox (opponent AI) (size M) (done)

### B1. The AI loop
A small state machine. Keep it this simple:
1. **Pick a target:** whoever hit it last, otherwise the closest cat.
2. **Approach:** walk to striking range.
3. **Wind-up:** a clear tell (crouch, tail flick, a short shake) that lasts long enough to react to. This is the body-language idea from the old plan.
4. **Attack:** a lunge bite.
5. **Recover:** a short opening where it's vulnerable, then back off a few steps.
6. Repeat.

### B2. Readable and fair
- Wind-up length, attack range and recovery time are all exported values.
- Dodging during the bite's active frames avoids it completely.
- The fox doesn't attack again during its recovery, so there's always an opening.

### B3. How the fight ends
- **Fox at low health:** it **flees** off the edge. You win.
- **Fern at 0 health:** she **backs off** (a short "you retreat" line). You lose. No death.
- After either ending, a simple panel: **Again** (reset) or **Back** (scene select).

### Done when (Part B)
- The fox chases, winds up with a tell I can learn, bites, then leaves an opening.
- I can win a 1v1 by dodging the bite and swiping during the opening.
- Winning makes the fox flee; losing makes Fern retreat. Both end in the Again/Back panel.
- The debug label shows the fox's state as it changes.

---

## Part C: Wick joins (ally AI) (size M)

### C1. The AI loop
Same kind of state machine as the fox, with different goals:
1. **Follow:** stay a short distance from Fern when nothing's happening.
2. **Engage:** go after the fox (Fern's target if she has one, otherwise the closest enemy).
3. **Basic swipe:** on a cooldown. Very low damage. He's there to keep the fox busy.
4. **Back off:** at low health he keeps his distance and stops attacking.
5. **Down:** at 0 health he retreats to the edge of the clearing and sits out the fight. Not dead.

### C2. Spacing
- Wick picks a spot **around the fox, away from Fern**, so they aren't stacked on top of each other. Start with "opposite side of the fox from Fern."
- He doesn't walk through Fern.

### C3. Splitting the fox's attention
- The fox's target choice (B1) now matters. Wick hitting it can pull its attention, which gives Fern openings.
- Optional: Wick's swipe has a small chance to **interrupt** the fox's wind-up (exported value). Even his weak hits feel useful.

### Done when (Part C)
- Wick follows me when the fox is off, and joins in when the fight starts.
- His swipes barely hurt, but the fox sometimes turns on him and gives me openings.
- He doesn't stand on top of me.
- At low health he backs off; at 0 he sits out, and the fight can still be won.

---

## Part D: Specials and the shared gauge (size M)

### D1. The gauge
- A **special gauge** in segments (start with 2, like FF7's ATB bars).
- **Fern's hits fill it the most.** Wick's swipes fill a little. It fills a tiny bit over time too (tune or remove).
- Open question: one shared gauge for both cats, or one each? Start with **one shared gauge**, so every special is a choice between using it yourself and giving it to Wick. Easy to split later.

### D2. Fern's specials (2 to start)
Placeholder moves, rename freely:
- **Raking claws:** a flurry of swipes in front of you. High damage, you stand still while it plays.
- **Pounce:** leap to the target and land a heavy hit. Reuses the hunting pounce.
- Each costs one gauge segment. Cast from the `special_1` and `special_2` actions directly, with no menu.

### D3. Hooks for the cut-in
- Leave a hook to play a short cut-in before a special. The cut-in prototype in `feature-ideas.md` (Dec 7) can drop in here later. Keep it off or very short by default so fights stay fast.

### Done when (Part D)
- The gauge fills as I fight, mostly from my own hits.
- I can spend a segment on either of Fern's specials, and they feel stronger than swiping.
- I can't use a special without a full segment, and it's clear why.

---

## Part E: Commanding Wick (real-time with pause) (size M)

### E1. The command menu
- Pressing `command_wick` **pauses or slows** the fight (exported: full pause or slow-mo, and how slow). Start with a **full pause**.
- A small menu over Wick with his 2 specials, greyed out if the gauge isn't full enough.
- Pick a move → time resumes → Wick runs to the target and does it.
- Cancel closes the menu with nothing spent.

### E2. Wick's specials (2 to start)
Picked to help Fern rather than to outshine her:
- **Tackle:** charges the fox and knocks it back hard, interrupting whatever it was doing.
- **Distract:** yowls and circles, pulling the fox's attention onto Wick for a few seconds.
- Each costs one gauge segment.

### E3. Quick command (optional)
- A shortcut that orders Wick's last-used special without opening the menu (FF7's shoulder-button idea). Useful on keyboard and controller; skip on touch if there's no room.

### E4. Wick only does specials when told
- His AI never uses a special on its own. If you never press `command_wick`, he only does basic swipes.

### Done when (Part E)
- Opening the command menu pauses the fight, and I can pick one of Wick's specials.
- Wick runs over and does it, and the gauge goes down.
- Tackle interrupts the fox; Distract gives me a few safe seconds.
- Ordering Wick at the right moment clearly makes the fight easier.
- Works on touch and on keyboard.

---

## Open questions
- **One shared gauge or one each?** Starting with shared (D1).
- **Full pause or slow-mo** when commanding? Starting with full pause; slow-mo stays an option.
- **Can you switch to playing as Wick** (FF7 style), or only give orders (Guardians style)? Leaving it out for now.
- **Do stances survive?** The old attack/dodge/block triangle may be replaced by real-time dodging. Block could come back as a held button later.
- **Mercy:** when the fox is about to flee, can you choose to let it go or chase it off? Hooks into reputation (6.1).
- **Target platform:** touch, keyboard or controller. The action-based controls keep this open.

## Later (not in this milestone)
- Second enemy type and fights with 2+ enemies.
- Bram as a third cat, and choosing who's in the patrol.
- Cut-in animations for specials.
- Moving fights out of the sandbox and into the map (old 5.4: visible enemies, start a fight on contact).
- Fights against the rogue guards from the Wick rescue.
- Rewriting Phase 5 of the roadmap and the combat section of `feature-ideas.md`.
