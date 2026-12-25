# Roadknot Rally (`knot`): mode spec

Binding spec for the `knot` workers. Source pitch: [unifier](../evidence/design-panel-2026-12-25/pitch-unifier.md), with grafts from the paths, tower-defense and pikmin pitches. Where this file and the pitch differ, this file wins. Shared rules: [modes contract](../contracts/modes.md). Every number is a starting value in `KnotRules` to be tuned by the bot sweep; the rules themselves are fixed.

**Pitch:** you lead a conga line of stick soldiers around a knot of roads. Every stick is following you, planted as a tower, or hauling loot home, and red walks the same roads through the same math gates.

## The thumb

- **Drag** anywhere in the world window: a floating stick. The flag-bearer walks its road in the direction that best matches the drag; at a junction `RoadGraph.pick_edge` picks the road. The camera never rotates, so up the screen is north. Dragging against the road turns the column around.
- **Lift**: the column halts and **braces**: it fires at twice the rate.
- **PLANT** button (thumb zone, left): enabled while the flag stands within `PLANT_REACH` of a junction that has room. One press plants 5 followers there as a post.
- **RALLY** button (thumb zone, right), press and hold: a whistle ring grows from the flag at `WHISTLE_GROW` per tick up to `WHISTLE_MAX`. Every post the ring touches packs up and runs to the flag. You stand still while whistling.
- Hauling is automatic: walking the flag over a crate with enough followers peels carriers off.

## Rules

1. **Map.** A `RoadGraph` of 12 to 16 junctions and about 20 roads, 3000 to 9000 units long, about 14000 wide and 30000 tall: taller than the screen. Blue camp is the bottom node, red camp the top node. Three hand-written maps in `knot_maps.gd`; the seed picks the map (`seed % 3`) and draws gate values and crate values from per-map slot lists, so two seeds on one map differ. Every map has at least two disjoint routes between the camps, two dead-end spurs holding crates, and one "stump" junction on high ground (a strong tower spot).
2. **Bands.** Everything alive is a band: `team`, `kind`, `count`, `front_hp`, a road position (`edge`, `pos`) and a heading. Blue kinds: `COLUMN` (the flag's followers, exactly one, may be empty), `POST` (planted on a junction), `HAUL` (carrying a crate to camp), `REJOIN` (running to the flag), `GARRISON` (the camp's own post). Red kinds: `RAID` (marching), `GUARD` (the red camp's post). Bands of the same team and kind that meet on a road merge. Start: 12 in the column at the blue camp. Blue cap 200 across all kinds.
3. **Speeds** (units per tick): column 60, rejoin 90, haul 30, raid 34, brute raid 26.
4. **Gates** sit on roads at a fixed position: `+N`, `−N`, `×N`, `÷N`, each with 1 to 3 charge pips. A `COLUMN` or `RAID` band whose position crosses a live gate spends one pip and takes the math on its whole count (floor; `÷` and `−` never take a band below 1; blue capped). At zero pips the gate collapses and is gone. `HAUL`, `REJOIN` and posts never trigger gates. Each map has 6 to 8 gate slots; every route between the camps passes at least one good and one bad gate, so a gate is always a race or a trade for both teams.
5. **Crates** sit on junctions (mostly spur ends): value `V` in 4..12, weight `W = V / 2`. When the flag reaches the junction with at least `W` followers, `W` of them become a `HAUL` band and walk to the blue camp by the shortest route. On arrival the crate pays `V` recruits and the `W` carriers into the camp `GARRISON`. A haul band wiped out on the way drops the crate back at its home junction. The world label on a crate reads `followers/W` and turns Mint when you have enough.
6. **Garrison.** The blue camp's garrison is a post with no size limit. It defends the camp. Rallying at the camp (ring touches the camp node) collects all but 4 of it.
7. **Posts.** A junction holds at most 30 planted sticks. A post fires at any red band within `POST_RANGE` 5000 by road distance: up to 10 shooters, 1 damage each every 20 ticks (every 12 on a stump). A raid that reaches a post's junction must fight it in melee before it can pass.
8. **Column fire.** The front 8 followers fire at the nearest red band within `FIRE_RANGE` 4500 by road distance: 1 damage each every 30 ticks marching, every 15 braced.
9. **Melee.** Opposing bands within `MELEE_REACH` 400 by road distance stop and trade: every 12 ticks each side deals `min(6, its count)` damage to the other's front. Hit points: blue stick 2, grunt 2, brute 8. A band tracks `count` and `front_hp` and loses whole sticks from the front. Each stick that dies emits a `kill` event with its road position so the view pops one figure.
10. **Red waves.** Wave `k` (0-based) leaves the red camp at tick `600 + 1200 * k` with `6 + 4 * k` grunts, plus one brute per wave from wave 2 on every third wave (`k % 3 == 2`). A raid walks the shortest route to the blue camp. **Lure:** at each junction it re-decides; if the flag is within `LURE_DIST` 9000 by road distance it heads for the flag instead. It never turns mid-road. `KnotWorld.predict_route(raid)` is a pure function returning the edges it would take from here and the count after each gate on them; the view draws it as a dashed red line with the chain `14 → ÷2 → 7` and the HUD shows the next wave's arrival count.
11. **Hearts.** Each red stick that enters the blue camp removes 1 of 20 hearts (the raid fights the garrison first).
12. **Red camp.** 120 hp behind 10 guards (a post that fights like a raid and regrows 1 guard every 300 ticks up to 10). With the guards dead, a column in melee reach of the red camp deals `min(12, count)` damage to it every 30 ticks.
13. **The day.** A sun crosses the sky in 14400 ticks (4:00). Dusk starts at 10800 (3:00): the light turns orange and waves come every 600 ticks. After sundown waves come every 300 ticks and ignore the lure.
14. **Win:** red camp at 0 hp. **Lose:** 0 hearts, or no blue sticks left anywhere. Score = `hearts * 10 + blue sticks left + max(0, (14400 − tick) / 60)` on a win, `red camp damage dealt` on a loss. Medals at score 150 / 250 / 350 (tune so a clean win before dusk is gold).
15. **Result.** `cause` names what ended the run from the last few events: "Wave 6 (22 raiders) broke through an empty camp at 2:51", "Your column of 9 died in the red camp's guard at 1:40", "Red camp razed at 2:12 with 14 hearts".

## HUD data (`KnotWorld.hud()`)

`time_left`, `sun` (0..1000), `hearts`, `red_hp`, `red_hp_max`, `with_you`, `posted`, `hauling`, `garrison`, `next_wave_in` (ticks), `next_wave_count`, `next_wave_arrives_as` (after predicted gates), `can_plant`, `whistle_r`, `braced`, `objective` ("RAZE THE RED CAMP"), `phase`.

Screen, top to bottom: tug bar (blue sticks against red sticks alive); status band with hearts left, a sun arc in the centre, red camp hp right, pause; next-wave chip under it ("WAVE 3 · 14 → 7 in 6 s"); the world with the flag about 35% up the screen, count badges on every band, gate signs with pips, the `17 → 34` forecast on a gate the column is approaching, the dashed red route; a 56 px ribbon minimap on the right edge (all bands as dots, gates as ticks); above the buttons one segmented army bar WITH YOU / POSTED / HAULING / CAMP; PLANT and RALLY buttons.

## Events

`wave` {k, count}, `gate` {gate, team, band, op, n, before, after, pips_left}, `gate_gone` {gate}, `plant` {node, count}, `rally` {node, count}, `haul_start` {crate, count}, `deliver` {crate, value}, `haul_lost` {crate}, `shot` {from_band, to_band, n}, `melee` {a, b}, `kill` {team, band, edge, pos, kind}, `heart` {left}, `camp_hit` {hp}, `lure` {band}, `dusk`, `night`, `won`, `lost`.

## Simulation shape (`game/modes/knot/sim/`)

`knot_rules.gd` (constants), `knot_maps.gd` (three maps as data: nodes, edges, gate slots, crate slots, stump node), `knot_state.gd` (bands as packed columns, gates, crates, flag steer, scalars, `canonical()`), `knot_world.gd` (reset, command, step, hud, predict_route), and one file per system as needed (`knot_move.gd`, `knot_combat.gd`, `knot_red.gd`).

Commands: `{"type": "steer", "x": int, "z": int}` (a direction; `(0, 0)` is lift), `{"type": "plant"}`, `{"type": "whistle", "on": bool}`.

Tick order: commands, plant and whistle, wave spawn, red junction decisions, movement (band id order), gate crossings, crate pickup and delivery, fire, melee, camp damage and hearts, cleanup and merges, day clock, win or lose, events.

## Bots and acceptance (`game/modes/knot/dev/knot_batch.gd`, headless)

Bots speak commands only. Run each over seeds 1..30 and print a table (win rate, median end tick, median score).

- `idle` (never moves): loses on every seed, after tick 2400 (the garrison holds the first waves) and before sundown.
- `deathball` (walks straight to the red camp, never plants or hauls): wins on at most 30% of seeds.
- `turtle` (plants everything near camp, never attacks): never wins; survives to dusk on at least half the seeds.
- `split` (takes a good gate, plants 10 on the stump, hauls one crate, lures a wave through a bad gate, then attacks): wins on at least 60% of seeds, median end between 2:00 and 3:45.

If a band cannot be met, tune `KnotRules` numbers (not the rules) and say what changed and why. Report the final table.

## Fun checklist (what the critic will look for)

A fork decision at least every 8 seconds of walking; a visible reason to plant (waves that leak past an empty junction); a visible reason to go home (garrison count growing from deliveries); at least one moment per run where luring a raid through a `÷` or `−` gate is clearly the best play and the forecast chain shows it before it happens; individual sticks visibly dying; the sun and dusk light.
