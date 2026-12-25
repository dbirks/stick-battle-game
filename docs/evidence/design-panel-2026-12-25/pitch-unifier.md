# Roadknot Rally

**Pitch:** You lead a conga line of stick soldiers around a knot of roads, and every stick is either following you, planted as a tower, or hauling loot home, while red walks the same roads through the same math gates.

## Core loop
- **Drag** (floating stick, anywhere): the flag-bearer walks the road graph toward your thumb; drag direction picks the branch at a junction. Decision: which gate, crate or red band to meet.
- **Tap**: plant 5 followers on the junction you stand on. They are now a tower. Decision: how much of the army stops being mobile.
- **Hold still**: a whistle ring grows from the flag; planted sticks and haulers it touches run back to you. Decision: which defence to strip to fund the push.
- Walking over a crate peels off carriers automatically.

## Rules
1. The map is a graph of 12-16 junctions and about 20 roads (512-1024 units long), blue camp at the bottom, red camp at the top.
2. Everything alive is a **band**: team, count, position on one road. Blue kinds: FOLLOW (6 units/tick), POST (planted, max 30 per junction), HAUL (3), REJOIN (8). Start with 12 followers.
3. **Gates** sit on roads: +N, -N, xN, /N, with 1-3 charge pips. Any band of either team that crosses spends a pip and takes the math (floor, /N never below 1, blue capped at 200). At zero pips the gate collapses: gates are a race, never a farm.
4. **Crates** sit on junctions: value V 4-12, weight W = V/2. If the flag passes with W or more followers, W peel off and haul it to camp. Delivery spawns V recruits as a POST at camp. Haulers cross gates too; below W carriers the crate stalls.
5. **Fire**: each stick deals 1 damage every 30 ticks to the front enemy within 384 units along the road. Posts fire every 20 ticks at range 512, every 10 on a stump junction. Blue stick 2 HP, grunt 2, brute 8.
6. **Melee**: touching bands trade blows every 12 ticks, front 6 sticks per side, 1 damage each.
7. **Red**: wave k leaves the red camp at tick 600 + 1200k with 6 + 4k grunts (a brute every third wave), speed 3, by shortest path to blue camp. At each junction a band re-decides: if the flag is within 2 roads, it chases the flag. Bands never turn mid-road.
8. Each red stick entering blue camp removes 1 of 20 hearts. The red camp has 120 HP and 10 guards.
9. **Win**: red camp at 0 HP. **Lose**: 0 hearts or 0 blue sticks. From 4:00, waves come every 5 s and ignore the flag, so runs end by about 5:00. Stars for winning under 2:30 and 3:30.

## What is on screen
Fixed tilted camera over a low-poly diorama; the whole knot is always visible.
- **Top 8%:** clock, next-wave chip ("14 in 6s"), red camp HP bar.
- **Middle 72%:** the map. Ribbon roads, the flag trailing a visible conga line, a count badge on every band, gates showing op and pips. Red's planned route is a dashed line that swings toward you, with a bark, the moment it scents the flag. Approaching a gate, your badge previews "17 > 34".
- **Bottom 20%:** thumb zone with camp hearts and one segmented **army bar**, WITH YOU / POSTED / HAULING: the whole economy at a glance.

## The first 90 seconds
- 0:00 Drag up. Twelve sticks snake out of camp.
- 0:04 Swing left through +8: 20.
- 0:08 Cross a V6 crate: 3 carry it home (6 recruits guard camp by 0:22), 17 follow.
- 0:10 Horn. Six reds leave; their dashed route runs through a 1-pip x2 on the middle road.
- 0:14 You take the x2 first: 34, gate collapses. The reds arrive undoubled and melt in lane fire.
- 0:30 Tap twice on the right-hand stump: 10 planted, 24 with you.
- 0:50 Wave 3: 14 reds and a brute. You stand beyond the /2 on the right road. The dashed line swings to you; they cross, become 7, and walk into the stump.
- 1:05 You run the left road to the red camp and chew off 40 HP.
- 1:10 Wave 4 spawns in your face. Hold the whistle: the stump crew sprints up to you, leaving camp to 6 recruits. Commit or fall back.

## Why it is fun
One resource, three jobs, always pulling against each other. Gates are contested: burn a x2 before red reaches it, or be the bait that walks red into a /2. Clips: stealing a multiplier a second ahead of a wave; luring 30 reds through -20; a stalled crate rescued by a whistle; a raze on the last heart. One more go: star times, and the sense that planting five fewer would have won.

## Simulation data shape
- `Graph` (static): node x, y, kind; road a, b, len; next-hop and distance tables.
- `Bands` (struct of arrays): team, kind, unit, count, front_hp, road, pos, dir, cooldown, crate.
- `Gates`: road, pos, op, value, charges. `Crates`: place, value, weight, state.
- `Flag`: road, pos, steer, whistle radius. Scalars: tick, wave, hearts, red HP, RNG state.
- **Tick order:** input, plant/whistle, spawn, red junction choice, move (by band id), gate crossings, crate pickup/delivery, fire, melee, camp damage, cleanup/merge, win/lose, events and state hash.

## Build slices
1. `game/simulation/roadknot/graph.gd`, `maps.gd`, `steer.gd`: three hand-written maps, path tables, steering.
2. `world.gd`, `bands.gd`, `gates.gd`, `crates.gd`: movement, gates, hauling, tick order, hash.
3. `combat.gd`, `red_brain.gd`, `waves.gd`: fire, melee, scent rule, schedule.
4. `game/view_roadknot/`: diorama, roads, MultiMesh conga lines, gates, crates.
5. `game/scenes/roadknot.tscn`, `gesture.gd`, `roadknot_hud.gd`: gesture classifier, army bar, audio.
6. `harness/` scenarios: scripted deathball, turtle and split-army bots.

## Risks and how to de-risk in a day
- **Graph steering feels fiddly.** Grey-box slice 1 in flat 2D; compare relative drag with tap-a-junction, keep whichever a thumb drives blind.
- **Tap, hold and drag get confused.** Unit-test the classifier on recorded touch traces.
- **One dominant strategy.** Deathball and turtle bots must lose map 1 by 4:00 and the split bot must win; tune until so.
- **Sticks too small at 540x960.** Screenshot 150 sticks on day one; badges carry the truth.