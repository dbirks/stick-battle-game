# Divide and Hold

**Pitch:** "The enemy walks through math gates on the way to your camp, and you throw the switches so they walk through the bad ones, but your own sticks have to walk the same roads."

## Core loop (what the thumb does second by second, and the decision it is making)
The whole road network is on screen. The thumb does two things:
- **Tap a switch** to flip a fork. A dotted red line redraws the enemy route and the "arrives as" number at camp changes at once (`24 → ÷2 → 12 → −8 → 4`). Decision: which gate do I spend on which red group?
- **Press a pad, drag to another pad, release** to send sticks. Holding at the source dials the count up (12 per second); a flick under 150 ms sends all. Decision: how many sticks leave the guns to crew a switch, drink a ×2 before red does, or block a lane?

Every second is a trade between shooting, switching and growing, with the same few sticks.

## Rules
1. **Map:** a fixed graph. Spawn → fork J1 → forks J2 and J3 → four lower lanes → camp. Six gated edges, three switches, six post pads (one per edge, just past its gate), plus camp.
2. **Gates:** each gated edge carries one sign: `+N`, `−N`, `×N` or `÷N` (division rounds up; minus clamps at 0). A gate applies to the head count of ANY squad crossing it, red or blue, in either direction.
3. **Charges:** every gate has 2 charges per wave, shown as pips. One crossing spends one. A spent gate is grey and does nothing. Charges are shared by both teams.
4. **Switches:** a fork sends reds down the edge its arrow points to. You may flip it only while its pad holds a crew of 3 or more. A flip takes 45 ticks and is locked while a squad is on the fork.
5. **Posts:** sticks on a pad shoot reds on their edge: 1 damage per stick every 40 ticks. Cap 30 per pad.
6. **Blue squads** walk the roads along the shortest path, shoot at half rate, and melee any red squad they meet on an edge: one stick lost on each side every 20 ticks.
7. **Reds:** grunt (3 hp), brute (12 hp, slow), raider (3 hp, leaves the road to melee the first post it passes, 1 for 1).
8. **Camp:** start with 20 sticks and 10 lanterns. Reds reaching camp melee the reserve 1 for 1; each red left over snuffs one lantern. A cleared wave adds `4 + wave` recruits.
9. **Waves:** 10 waves of 4 to 6 red groups, about 22 s each, with a 5 s forecast between waves in which all gates reroll and recharge.
10. **Lose** at 0 lanterns. **Win** by clearing wave 10, then endless. **Score:** kills + 2 per red removed by a gate + 5 per lantern.

## What is on screen
- **Top strip (60 px):** `WAVE 3/10`, ten lantern pips, score.
- **Board (about 760 px):** fixed tilted top-down low-poly 3D, no scrolling. Red spawn arch at the top, forks drawn as wide Y roads, camp fire at the bottom. Each gate is a tall coloured arch with its sign in 40 px text and two pips. Each switch is a fat painted arrow on the road plus a lever. Each pad is a 72 px disc with a count badge.
- **Route preview:** the dotted red line and a running chain of numbers at each gate, ending in a large `INCOMING 4` over the camp. Green when the reserve covers it, red when lanterns will die.
- **Thumb feedback:** a rubber band from source to target pad, with the dialled count above the thumb.
- **Bottom (140 px):** camp reserve count, large. During the forecast, a banner with the next wave's group sizes.
- Sticks that a gate removes pop into numbered puffs; sticks that it adds drop from the arch.

## The first 90 seconds
- **0-5 s:** forecast. Left fork is `−6`, right fork is `×2`. The switch already points right. `INCOMING 24` glows red.
- **5 s:** drag 3 sticks from camp to the J1 pad. They walk up the road.
- **11 s:** crew arrives; tap J1. Route snaps left: `12 → −6 → 6`. Flick 12 sticks to the left post.
- **18 s:** group 1 crosses `−6`; six sticks pop. The post shoots the rest. First pip gone.
- **24 s:** group 2 takes the second charge. The gate goes grey; group 3 will arrive whole.
- **27 s:** send 8 blues up through the unused `×2`. They arrive as 16 and spend a charge red can no longer have.
- **33 s:** flip J1 right; group 3 walks through the half-spent `×2` and doubles to 24. The 16 fresh sticks meet it on the edge; a brawl with losses on both sides.
- **45 s:** wave 2 forecast. Gates reroll: the post you stacked now sits behind a `÷3`. Pulling those sticks back through it costs two thirds of them. Leave them or lose them?
- **60-90 s:** raiders appear and chew the J1 crew down to 2. The switch freezes mid-wave, pointing at the `+10`.

## Why it is fun
- **Tension:** the same sticks shoot, switch, block and grow. Every commitment has geography, because retreating means walking through signs.
- **Shared gates:** "drink the ×2 before they do" and "save the last −15 for the brutes" are readable plans.
- **Clips:** a 40-strong column hits `÷4` then `−10` and arrives as nothing; a late flip sends a boss group into your own drained gate; a 3-stick crew saves the run.
- **One more go:** the forecast shows exactly why you lost.

## Simulation data shape
- `MapDef`: `nodes[{id, kind, x, y}]`, `edges[{a, b, len, gate_pos, pad}]`.
- `Gate {edge, op, val, charges}`; `Switch {node, out, crew, busy}`; `Post {pad, count, cooldown}`.
- `Squad {id, team, kind, count, front_hp, edge, pos, dir, dest, cooldown, crossed}` with position as an integer along the edge.
- `Camp {reserve, lanterns}`; `Wave {index, queue[{tick, kind, count}]}`; xorshift32 state.
- Tick order: commands → spawns → switch timers → move (reds then blues, by id) and route at forks → gate crossings → post and squad fire (target = nearest by pos, then id) → melee and raiders → arrivals at pads and camp → cleanup, wave and end checks → events and state hash.

## Build slices
1. **Sim core:** `game/simulation/holdout/{rules,map_def,world,squad}.gd`, `game/tests/test_holdout_world.gd`. Movement, gates, charges, switches, camp.
2. **Combat and waves:** `game/simulation/holdout/{combat,wave_gen}.gd`, `game/tests/test_holdout_combat.gd`.
3. **Board view:** `game/view_holdout/{board,sticks,gate_signs}.gd`, `game/scenes/holdout.tscn`. Reuses the stick MultiMesh shader read-only.
4. **Input and preview:** `game/input/holdout_input.gd`, `game/view_holdout/route_preview.gd`, built on a pure `predict_route()` in the sim.
5. **HUD, juice, audio:** `game/view_holdout/hud.gd`, `game/audio/holdout_sfx.gd`.
6. **Bots and balance:** `harness/holdout/`. Never-flip, turtle, gate-farming and greedy policies with a win-rate sweep.

## Risks and how to de-risk in a day
- **Pads too small for a thumb:** build a flat grey-box of the graph at 540x960 first; require 72 px pads and snap within 90 px.
- **Too slow or too frantic:** the bot sweep must show never-flip losing by wave 4 and greedy reaching wave 7 or later.
- **Turtle or farm exploits:** the turtle and gate-farming bots must score below greedy; charges and raiders are the levers.
- **Hold-to-dial feels sluggish:** test with flick-sends-all only; keep the dial if it survives one playtest.
- **Board unreadable:** take one harness screenshot mid-wave and check that every number can be read at phone size.

No files were edited. The pitch reuses, read-only, `/home/user/stick-battle-game/game/simulation/xorshift32.gd` and the existing stick shader in `/home/user/stick-battle-game/game/view3d/`.