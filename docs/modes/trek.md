# Switchback Hunt (`trek`): mode spec

Binding spec for the `trek` workers. Source pitch: [paths](../evidence/design-panel-2026-12-25/pitch-paths.md), simplified after the builder judge's objections. Where this file and the pitch differ, this file wins. Shared rules: [modes contract](../contracts/modes.md). Numbers are starting values in `TrekRules`, tuned by the bot sweep; the rules are fixed.

**Pitch:** you march a snaking column up a forked mountain trail while a red horde walks the same map behind you, and every gate you take, it gets too.

## The thumb

- **Drag** anywhere: a floating stick. The column marches along its trail in the direction that best matches the drag; `RoadGraph.pick_edge` picks the branch at a junction. The camera never rotates: up the screen is north. Dragging back down the trail turns the column around. The branch the stick currently selects glows from 2500 units before the junction and shows the forecast.
- **Lift**: halt and **brace**: the front ranks fire three times as fast. The hunter keeps coming.
- **PLANT** button (thumb zone, left): enabled at a watch ring junction with at least 8 in the column; leaves 6 as a picket.
- Standing on a recruit patch plucks recruits; no button.

## Rules

1. **Map.** A seeded layered `RoadGraph`: 12 rows, rows 4500 to 6500 units apart, 2 or 3 junctions per row (camp row and Beacon row have 1), spread across a 12000-wide map with jitter. Every junction links to 1 or 2 junctions in the next row (edges never cross; every junction is reachable from camp and reaches the Beacon). Extras drawn from the seed: 2 **rope bridges** (an extra diagonal edge skipping a row, never the only way up), 3 **watch rings** (junction kind), 3 **recruit patches** (junction kind, on junctions that are not on the shortest camp-to-Beacon route), 2 or 3 **patrols**. A validator rejects a map with a fork narrower than 35 degrees, and the generator retries with the next RNG draw.
2. **Columns.** Every column is an aggregate band: `team`, `role`, `count`, `front_hp`, a road position (`edge`, `pos`), heading, speed. The sim treats a column as its head point. The view draws the body trailing along the path the head walked (the world keeps the head's last 64 (edge, direction) steps for it). Player: starts 12, cap 150, speed 40.
3. **Gates.** One arch on most row-to-row edges at mid-edge: `+5..+40`, `−5..−20`, `×2`, `×3`, `÷2`, `÷3`, drawn so each fork offers different trades. Each gate has two lamps: it fires once for blue (the player column) and once for the first red column through, hunter or patrol. Floors; never below 1. Per row at least one edge has a gate that helps and the rows alternate which side it is on, so the best line weaves.
4. **Hunter.** A red column of 30 leaves camp at tick 600, speed 34, and gains 1 every 180 ticks. It heads for the player's head by the shortest legal route, re-deciding at each junction and whenever the player passes a junction. It takes gates on the way (red lamp). `TrekWorld.forecast(edge)` is pure: for a candidate edge it returns `{"you_before", "you_after", "it_before", "it_after"}` assuming the hunter follows you through it. The **gap** is the hunter's road distance to your head divided by its speed, in seconds.
5. **Patrols.** Red columns of 4 to 16 pace back and forth along one edge at speed 20. They trigger red lamps and fight what they meet.
6. **Fire.** The front 6 soldiers shoot the nearest red column within 9000 units by road distance: 1 damage each per 60 ticks marching, per 20 braced. Grunt 3 hp, brute 12 hp. Column size adds bodies, not guns. Pickets fire at the braced rate at 7000.
7. **Melee.** Opposing columns within 500 by road distance stop and trade: every 12 ticks each side kills one of the other (a brute takes 4 such hits). Each death emits `kill` with a road position.
8. **Rope bridge.** Collapses when the first column to step on it leaves it (its edge is blocked and the tables rebuilt). The hunter must go around.
9. **Recruit patch.** While the player's head is within 600 of the patch junction and halted, one recruit joins every 12 ticks, 14 per patch. Stopping is the price: the gap meter keeps falling.
10. **Picket.** PLANT at a watch ring leaves 6 as a static blue column that blocks the trail: red columns must kill it to pass. It never rejoins.
11. **Beacon.** The top node holds a garrison: a static red column of 40 grunts and 2 brutes (`BEACON_PRICE`). The top bar prints `ARMY 24 / BEACON 44`. **Win:** garrison at 0. **Lose:** the player column at 0.
12. **Stages.** A win offers NEXT TREK: stage `s + 1` keeps the survivors, makes a new map from `seed + s`, adds 1 row, and scales the hunter start (`30 + 15 s`) and the Beacon price (`44 + 20 s`). Score = `stage * 500 + survivors * 10 + max(0, par − seconds)`, par 150 s per stage. Medals at 400 / 900 / 1600. The run's result card shows on a loss or when the player chooses FINISH after a win.
13. **Result cause:** "The hunter (61) caught your 9 at the third fork, 1:42", "The Beacon garrison held: 44 against your 17", "Beacon lit at 2:05 with 23 survivors".
14. A new threat about every 30 s: hunter appears (0:10), first patrol (about 0:25), first rope bridge, first `÷` row, the Beacon.

## HUD data (`TrekWorld.hud()`)

`army`, `hunter` (count, 0 before it leaves), `gap_ticks` (−1 before it leaves), `beacon_price`, `stage`, `rows_left`, `braced`, `can_plant`, `plucking` (left on the patch, −1 when not on one), `forecast` (for the selected branch, or null), `phase`.

Screen, top to bottom: tug bar (army against hunter); status band: blue count left, **gap meter** centre ("HUNTER 61 · 7 s", pulsing under 4 s, "HUNTER LEAVES IN 6 s" before it starts), `BEACON 44` right, pause; the world with the head about 35% up the screen, two rows visible ahead and one behind, count badges on every column, arches with numerals and two lamps, the forecast on the highlighted branch ("you 24→48 · it 61→122"), a BRACED stamp over the column on lift; a 56 px ribbon minimap on the right edge (blue dot, red dot, patrol ticks, broken bridges crossed out); PLANT button.

## Events

`hunter_start`, `gate` {gate, team, op, n, before, after}, `shot` {from, to, n}, `melee` {a, b}, `kill` {team, column, edge, pos, kind}, `bridge_down` {edge}, `pluck` {node, left}, `plant` {node}, `picket_lost` {node}, `patrol_dead` {column}, `stage_won` {stage, survivors}, `won`, `lost`.

## Simulation shape (`game/modes/trek/sim/`)

`trek_rules.gd`, `trek_map_gen.gd` (generator and validator), `trek_state.gd` (columns as packed columns, gates, node kinds, blocked edges, head trail, scalars, `canonical()`), `trek_world.gd` (reset, command, step, hud, forecast), plus `trek_combat.gd` and `trek_pursuit.gd` as needed.

Commands: `{"type": "steer", "x": int, "z": int}` (`(0, 0)` is lift), `{"type": "plant"}`, `{"type": "next_stage"}` (only after a stage win).

Tick order: commands, player move, hunter decision and move, patrols, gate crossings (column id order), bridges, pluck and plant, fire, melee, hunter growth, win or lose, events.

## Bots and acceptance (`game/modes/trek/dev/trek_batch.gd`, headless)

Seeds 1..40, stage 0 only, table of win rate, median end tick, median survivors.

- `idle`: loses on every seed between 0:20 and 1:00.
- `greedy` (always the branch with the best gate for itself, never braces, never plucks): wins at most 25%.
- `sprinter` (shortest route, ignores everything): wins at most 10% (the Beacon price stops it).
- `planner` (picks branches by the forecast ratio of its count to the hunter's, eats a `÷` when the hunter is at least twice its size, plucks while the gap is above 8 s, braces at long straights, plants at rings): wins 50% to 75%, median win between 1:30 and 2:45.

Tune numbers only; report the final table and what changed.

## Fun checklist

The gap meter visibly drives decisions; at least two forks per run where the forecast makes the "worse for me" branch correct; a rope bridge that drops in front of the hunter; plucking with the gap running down; a final brace at the Beacon that is winnable only with enough bodies.
