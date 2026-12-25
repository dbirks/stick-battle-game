# Echo Company

**Pitch:** You fight the same 35-second battle five times, and every earlier attempt marches beside you as a ghost army repeating exactly what your thumb did.

## Core loop
- Thumb down on one of three start pads: 10 sticks march up that road, auto-firing.
- Drag left/right: line up gate panels, aim the firing column, slide through a crossroads onto the next road.
- Lift thumb: the squad halts and holds ground, still firing. The clock keeps running.
- Loop ends, 1 s rewind, the world resets, your recorded inputs become Echo N.
- The decision every second: which job does *this* life do, and which do I leave to a past or future me?

## Rules
1. Valley: 3 parallel roads (9000 wide, 144000 long) split by medians, open at 3 crossroads windows.
2. A loop is 2100 ticks. Squads march 90/tick while the thumb is down, 0 when lifted or in melee.
3. Up to 5 loops. Loop k simulates from tick 0 with k-1 echo traces plus live input. Echoes replay *inputs*, not outcomes: they shoot, recruit, clash and die for real. A trace that runs out keeps marching at its last x.
4. Gates are fixed in the world, apply per soldier to both teams, and have finite charges: `+12` is a pool of 12 recruits for whoever arrives first; `x2 [20]` doubles the next 20 soldiers through; `-15` kills the next 15; `/2 [30]` removes every second one of the next 30. Spent gates go grey.
5. Reds: 5 groups per road (existing kinds), about 70 soldiers a road, pre-placed along it, identical every loop, marching down at 60/tick.
6. Banner (your camp) HP 60: each red reaching the bottom deals 1. Banner at 0 is a rout and ends the loop early. Two open roads rout you before the wall; one barely does not.
7. Core (red fort) HP 1500: each blue soldier at the top wall deals 1 per 30 ticks. Core at 0 in any loop wins. Medal by loops used: 3 gold, 4 silver, 5 bronze.
8. Core standing after loop 5 loses. Retry clears echoes instantly, same seed.
9. Live squad dead: the sim fast-forwards 4x to the loop end. Squad cap 150.

## What is on screen
- Top: Core HP bar with number; five loop pips (filled for echoes, pulsing for live); a shrinking loop clock.
- Playfield: high chase camera, about 55 degrees, all three roads visible, live squad in the lower third. Live squad saturated blue; echoes pale cyan with numbered pennants.
- Gates: one huge operator glyph and a charge bar that drains stick by stick.
- Count badge over every squad. An echo's badge grows a delta chip (`-7`) when its count differs from what it had at this tick originally: the paradox tell.
- Right edge: three-line valley minimap. Bottom: Banner HP; start pads between loops.
- Audio: every echo adds one procedural instrument layer; loop 5 is the full band.

## The first 90 seconds
- 0:00 Tap the middle pad. Loop 1/5. Take `+12` over `x2 [20]`: 22 sticks.
- 0:15 First crossroads. You lose 3 in a clash while reds pour down both empty side roads.
- 0:24 Banner 60 to 0. "ROUTED. You can't be everywhere. Yet." Rewind.
- 0:26 Loop 2, left pad. Echo 1 retakes the middle.
- 0:33 Lift your thumb before a `-15` mine. Eighteen reds walk into it; three stagger out and are shot. Thumb down.
- 0:44 Crossroads: Echo 1 is about to lose those 3 again. Slide over and shred the group together (its badge: `+3`), but your front rank drains the `x2` it relied on (badge: `-11`).
- 1:00 Right road leaks, Banner survives on 6. Four seconds of siege: Core 1500 to 1280.
- 1:03 Loop 3, right pad. Three armies abreast; a third drum layer comes in.

## Why it is fun
- Every life is short and overloaded, and your teammates cannot adapt.
- Each recording is a tower you placed by performing it.
- One more go: a bronze win shows which life was wasteful; gold needs three clean ones.
- Clips: five armies hitting the wall on the same beat; halting one step short while 40 reds delete themselves on a mine; stealing your past self's doubling and watching that echo get eaten.

## Simulation data shape
- `Trace`: packed `(tick, x, held)` change triples.
- `Squad`: id, live flag, x, z, weapon, trace cursor, soldier arrays (x, z, hp), per-second count checkpoints.
- `Gate`: road, z, x0, x1, op, value, charges. `RedGroup`: kind, x, z, hp array, state.
- `Loop`: tick, banner_hp, core_hp, rng, events. `Run`: seed, traces, loop index, results.
- Tick order: inputs (echoes by id, then live); move squads with median clamp; move reds; gate crossings (squads by id, then reds); fire and bullets; melee pairs; Banner and Core damage; deaths and events; end-of-loop check.

## Build slices
1. `game/simulation/echo/` (`rules.gd`, `world.gd`, `squad.gd`, `gates.gd`): one loop driven by K traces, headless tests.
2. `game/simulation/echo/run.gd`, `trace.gd`: record, reset, replay, win/lose; hash test "an undisturbed echo reproduces its original states".
3. `game/simulation/echo/level_gen.gd` plus fixtures: seeded valley, three tuned seeds.
4. `game/view_echo/`: valley, crowd MultiMesh reuse, charge-bar gates, camera.
5. `game/view_echo/hud.gd`, rewind transition, layered audio.
6. `game/scenes/echo.tscn` and a harness scenario: scripted 5-loop policy with 540x960 screenshots.

## Risks and how to de-risk in a day
- **"Why is there another me?"** Loop 1 is tuned to rout at about 24 s under that caption. Day one: slices 1 and 2 with a flat 2D debug draw.
- **Echo divergence feels unfair.** The delta chip shows the cause; test with a stolen-gate fixture.
- **Three roads at 540 px.** Two panels per road, glyph-only gates; screenshot check before polish.
- **Five replays drag.** New road each life, early routs, 4x fast-forward; scripted session must finish under 3:15.
- **Tuning.** Sweep Banner, Core and red totals headlessly until a greedy policy wins on loops 3 to 5.