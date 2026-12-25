# Tug of Gates

**Pitch:** "Three lanes, red against blue, and the gate in the middle of each lane only helps whoever has pushed the fight past it."

Nothing here is prototyped; every number is a provisional starting value.

## Core loop (what the thumb does second by second, and the decision it is making)
- Your reserve pen at the bottom fills by itself (3 soldiers/s, cap 40; overflow is wasted, so the thumb never rests).
- **Touch** a lane mouth: a squad starts forming there. **Hold** to grow it (5 + 1 per 2 ticks, up to the reserve). **Drag** sideways to move it to another lane. **Release** to launch. Drag down into the pen to cancel.
- Each second you decide three things: which lane, how big, and now or later. Small squads love `+N` gates, big squads love `×N`, and a lane holding a `÷2` is one you defend deep so red has to walk through it.

## Rules
1. Three lanes, length 12000. Blue base at 0, red at 12000. One gate per lane at 6000.
2. Squads march 20/tick (10 s end to end). Same-team squads that touch in a lane merge (lane cap 120 per team).
3. Within 2500 of an enemy squad, a squad halts and up to 8 soldiers fire (10 damage per 30 ticks, soldier hp 30). Within 300 it is melee: up to 8 pairs, 15 damage per 30 ticks. The 8-wide cap means one fat lane has staying power but three lanes have three times the guns.
4. A lane's **front** is the midpoint of the two lead squads. Ground behind it is painted in your colour.
5. **Gates** apply once per squad as it crosses, to either team: `+6..+14`, `×2` (`×3` from rung 3), `−4..−10`, `÷2` (rounds up). Each has 3 charges. It re-rolls when spent or after 900 ticks, with the next value shown 120 ticks ahead. Only the side whose front is past the gate walks through it, so good gates reward pushing and bad gates punish it.
6. Each soldier reaching the enemy end removes 1 from that wall (30 hp, shared by all lanes). Wall at 0 loses.
7. Comebacks:
   - **Home ground:** muster interval is 20 ticks minus 2 per lane where the front is in your home third.
   - **Rally:** every 30 soldiers you lose arms a Banner. Your next squad has double hp and ignores `−` and `÷` gates.
   - Defenders' reinforcements also arrive sooner because the front is closer to home.
8. Regulation is 150 s. Then **Flood**: both musters double until a wall falls. Hard stop at 240 s: higher wall wins, then territory.
9. Red is a seeded commander on the same rules and the same command shape (`lane, pressed`). Its forming squad is visible at the top, so you can read it. Ladder of personalities (Rusher, Hoarder, Gate Hog, Mirror), +10% muster per rung. Score is the rung reached. Lose and retry is instant.

## What is on screen
Fixed camera behind and above the blue base, whole field visible, no scrolling. Top to bottom:
- **Top bar:** red wall pips, clock, and a tug rope bar (total territory, blue against red) that slides as the fronts move.
- **Red end:** red pen and its forming squad, swelling with a number.
- **Field:** three lanes in perspective. Territory paint with a glowing chevron at each front. One gate arch per lane showing the op, three charge pips, and the next value fading in. One count badge per team per lane, riding on the lead blob.
- **Blue end:** wall bar, the pen full of idle stick figures, three lane mouths, and the Rally banner filling up.
- **Thumb zone:** the bottom 320 px, split into three lane columns.

Feedback:
- `+12` or `÷2` pops off the squad as it crosses, and figures visibly spawn or vanish.
- Each kill is one figure falling.
- The lane edge pulses when red enters your home third.
- Wall chips fly; a wall break gets 12 ticks of view-only slow motion.
- Music pitch follows the rope bar.

## The first 90 seconds
- **0-5 s:** Gates read `+10 | ×2 | −6`. Reserve is 12. Tap left twice: two 5-squads walk through `+10` and become 15 each.
- **5-15 s:** Red dumps 25 down the middle. You hold 1 s and send 20 to meet it short of the gate. First firefight, figures drop on both sides.
- **15-30 s:** Left front is past mid and paint spreads. The last `+10` charge goes, and it re-rolls to `÷2`. Now your left reinforcements would be halved, so you stop feeding left and let it sag back.
- **30-50 s:** Red marches through its own right-lane `−6` to press you. You hold at the home third and its squads arrive already thinned. First breach attempt dies at your wall with 3 chips lost.
- **50-70 s:** Middle rolls `×2` with 3 charges. You bank the reserve to 40, shove the middle front past the gate with a 15, then launch 25. It becomes 50 and rolls into red's wall: 11 damage.
- **70-90 s:** Red's Banner is armed from its losses and a flagged squad forms on the left. You split 10/10/20 to hold, your own Banner arms, and you save it for Flood.

## Why it is fun
- The gate map re-rolls every few seconds, so the best lane keeps moving and there is always a fresh read.
- Deliberately giving ground to pull red through a `÷2` feels clever. Banking 40 for a `×2` feels greedy.
- You can lose a lane without losing the war, and Rally makes the last 30 seconds swingy without being free.
- Clip moments: a 40 becoming 80 through the arch, a Banner squad walking through a `÷2` untouched, a wall falling at 1 hp each.
- Matches are short and the next commander plays differently, so "one more go" is cheap.

## Simulation data shape
- `LaneRules`: constants only.
- `LaneState`: `tick, seed, rng, phase`, plus per team `wall, reserve, muster_cd, losses, banner_ready, forming_lane, forming_ticks`.
- `Squads` (struct of `PackedInt32Array`): `id, team, lane, pos, count, dmg_carry, cd, flags, last_gate`.
- `gates[3]`: `id, op, n, charges, reroll_at, next_op, next_n`.
- `front[3]`, `events`.
- The view derives individual figures from `count` and kill events; the sim stays aggregate.

Tick order: commands (player and commander) → form or launch → muster → gate timers → move and merge → gate crossings → fire and melee → kills → breaches → rally → fronts → phase.

## Build slices
1. **Sim core:** `game/simulation/lanewar/{rules,state,squads,world}.gd`, `game/tests/test_lanewar_core.gd`, canonical hash.
2. **Gates and rally:** `lanewar/{gates,rally}.gd`, `test_lanewar_gates.gd`.
3. **Commander and ladder:** `lanewar/{commander,ladder}.gd`, `game/dev/lanewar_batch.gd` (headless AI against AI).
4. **Field view:** `game/view_lanewar/{field_view,squad_crowd,gate_arch,fx}.gd`, reusing the stick MultiMesh shader.
5. **Input, HUD, scene:** `game/view_lanewar/{lane_input,hud}.gd`, `game/scenes/lanewar.{tscn,gd}`, result and retry.
6. **Audio, then crossroads (stretch):** `lanewar_audio.gd`; tappable signposts at midfield that divert both teams' squads to the neighbouring lane.

## Risks and how to de-risk in a day
- **Snowball or stalemate.** Run 500 seeded AI-against-AI matches; require a median length of 120-180 s and at least 2 rope-bar lead changes.
- **Hold-to-size feels fiddly on a thumb.** Grey-box it in 2D and compare against "tap = 10, hold = all".
- **A single-lane strategy dominates.** A scripted mono-lane policy must lose to a balanced one more than 60% of the time.
- **Clutter at 540 px.** Take a harness screenshot at maximum crowds; the budget is two badges per lane.
- **Drawn figures drift from sim counts.** Test that the view's figure count equals `count` every tick.