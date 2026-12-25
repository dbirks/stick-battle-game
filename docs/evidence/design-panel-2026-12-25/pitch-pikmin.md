# Sundown Haul

**Pitch:** You lead a little parade of hat-wearing stick figures, fling them at treasure and monsters, and try to get everything (and everyone) back to the wagon before the sun goes down.

## Core loop (what the thumb does second by second, and the decision it is making)
One verb does almost everything: **toss a hat at it.**
- **Drag** (relative joystick, anywhere): the leader walks and the crowd snakes behind. Decision: which trail, how far from the wagon dare I go.
- **Tap a thing**: the next follower of the active hat arcs onto it. **Hold on a thing**: a stream, one toss per 8 ticks. Decision: how many to commit, and which hat.
- **Hold still on empty ground**: a whistle ring grows from the leader; every blue inside drops its job and runs back. Decision: bail out before the swat, or abandon a haul to save the crowd.
- **Tap a hat chip** in the bottom tray to change the active hat.

Every second is allocation: 20 hats, six jobs, a sinking sun.

## Rules
1. Map: a meadow 10 m x 30 m, wagon at the bottom, red gate at the top, joined by a **trail graph** (about 9 nodes, 2 forks). The leader walks anywhere; carriers and red raiders walk trails only.
2. Three hats. **Hardhat** (yellow, flat): carry strength 3, breaks rubble, slow. **Spike** (red cone): 3x melee damage, immune to ember patches. **Float** (blue ring): crosses water, tossed 9 m instead of 6 m, fastest carrier.
3. Recruits are hats lying in the grass in clumps of 3 to 8. Stand within 1.2 m and one pops up every 10 ticks. Standing still is the price.
4. Treasure has weight W and value V: coin 1/1, crate 5/8, bell 10/20, idol 20/50. A floating label shows `strength/W`. At W it lifts; up to 2W it moves proportionally faster.
5. **Wardens** (300 hp) sit on the best treasure. Latched hats bash for 10 per 30 ticks. The warden raises an arm for 30 ticks, then swats 2 latched hats dead. Whistle them off in time.
6. **Raids**: from 0:30, every 15 s, 4+2k red sticks march the trails to the wagon. Each steals 3 value and runs home; kill it and the loot drops as coins. Hats tossed onto bare trail stand guard (radius 1.5 m) and fight 1:1.
7. Dead reds are carryable (weight 2); at the wagon each becomes 2 new hats.
8. **Signposts** at forks steer both carriers and raiders. Toss a hat at one to flip it.
9. **Arithmetic arches** on trails (+4, x2, /2): the first party through, blue or red, takes the effect and the arch burns out. Crowd cap 100.
10. The day is 180 s (10800 ticks). Dusk warning at 150 s. At sundown every hat outside the wagon ring is lost.
11. Win: wagon value >= toll (30); stars at 30/60/100. Score = value + surviving hats. Lose: toll missed.

## What is on screen
- **Top:** a sun sliding along an arc to the horizon; the sky and lighting shift to orange at dusk. Beside it `42 / 30` with three star pips.
- **Middle:** tilted (about 55 degree) follow camera, leader in the lower third so targets sit above the thumb. Trails are pale ribbons; signposts are big arrows; arches glow until used.
- **Labels in world:** `7/10` rings over treasure (green and chevrons when over-staffed), warden hp pips and a red wind-up arc, raid count over each red party, "+2 hats" popping at the wagon.
- **Bottom tray:** three hat chips with counts, the active one raised; an "away 6" badge for hats not following.
- Every loss is one visible stick flopping, with a soft minus tick on its chip.

## The first 90 seconds
- 0:00 Five Hardhats. A clump of hats in the grass ahead; stand, pop, pop, pop: 9.
- 0:10 A crate reads `0/5`. Two taps, it lifts at `6/5` and trundles down the trail.
- 0:25 A pond with a bell on an island. Float hats lie nearby; pluck 4, hold on the bell, it reads `4/10`. Not enough. Leave it or find more?
- 0:30 Horn: a raid of 4 leaves the red gate. Its trail passes the **x2** arch.
- 0:38 Toss one hat at the fork signpost. The raid now turns down the **/2** trail: 4 becomes 2.
- 0:45 Park 3 Spikes on the trail; they finish the 2. Carry the bodies home: +4 hats.
- 1:00 Warden on an idol. Stream 10 on, arm rises, whistle, all leap off, swat hits dirt, stream again.
- 1:25 Your crate team walks through the **x2** you saved: 6 carriers become 12, and the crate sprints.

## Why it is fun
- Plate-spinning: three hauls in motion, a raid inbound, a warden half dead, and the sky turning orange.
- The whistle dodge is a clean skill beat with an obvious tell.
- Signposts and arches make one flip help or hurt both teams. Sending reds into /2 also reroutes your own bell.
- The dusk gamble: the idol is at `18/20`, forty seconds left, eleven hats still out.
- Clip moments: a doubled carry team sprinting an idol past a raid; the last hat diving into the ring as the light dies.
- One more go: same seed, better route, third star.

## Simulation data shape
- `leader {x, z, active_hat, whistle_r}`
- `hats` packed arrays: `x, z, type, state (BURIED, FOLLOW, FLY, LATCH, CARRY, GUARD, IDLE, DEAD), target, hp, timer`
- `things`: `kind (TREASURE, WARDEN, SIGNPOST, ARCH, RUBBLE), x, z, weight, value, hp, strength, edge, edge_pos, used`
- `reds`: `x, z, hp, edge, edge_pos, loot, party`
- `graph`: `nodes[], edges[], fork_choice[]`
- `day {tick, wagon_value, lcg_state, events[]}`

Tick order: command, leader move, whistle, toss launch, landings and job assignment, follow steering, pluck, carry advance on graph, arches, raid spawn and march, combat, wagon deliveries and conversions, day clock and dusk cull, events and state hash.

## Build slices
1. **Crowd core**: `game/simulation/haul/{rules,world,hats}.gd` and tests. Leader, follow, toss, whistle, pluck, hash.
2. **Haul and day**: `simulation/haul/{things,graph,map_gen,day}.gd`. Carry on trails, wagon, sun, dusk, seeded maps.
3. **Reds**: `simulation/haul/{reds,combat,arches}.gd`. Wardens, raids, guards, signposts, arches.
4. **View**: `game/view_haul/`. MultiMesh sticks plus a hat MultiMesh, terrain, trails, toss arcs, dusk lighting.
5. **Input and HUD**: `game/input/haul_gesture.gd` (drag, tap, hold classifier to commands), `view_haul/hud/`. Tray, sun arc, labels, result card.
6. **Scene, audio, harness**: `game/scenes/haul.tscn`, procedural audio cues, fixtures and a scripted bot policy.

## Risks and how to de-risk in a day
- **Gesture ambiguity (drag vs tap vs hold).** Build slice 5's classifier first against grey boxes, replay recorded traces, and tune the 12-tick / 20-px thresholds on a real phone.
- **Thumb hides targets.** Relative drag, leader low on screen, 1.2 m tap snap. Check with harness screenshots at 540x960.
- **Too many systems.** Slices 1 and 2 alone must be fun (toss, haul, sunset). Playtest that before reds exist.
- **Hat readability at phone size.** Hat is 40% of figure height and tints the whole body. Screenshot 60 mixed hats.
- **Pacing.** Run the bot over 20 seeds and tune so a naive route lands near 30 and a clever one near 100.