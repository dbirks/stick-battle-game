# Switchback Hunt

**Pitch:** You march a snaking column up a forked mountain trail while a red horde walks the same map behind you, and every gate you take, it gets too.

## Core loop (what the thumb does second by second, and the decision it is making)
- **Thumb down anywhere, drag:** a virtual stick. The column marches, and the stick direction picks the branch at the next junction. The chosen signpost glows and a dotted line previews the next 12 m.
- **Lift thumb:** halt and brace. The front ranks fire three times as fast, but the hunter keeps coming.
- **Flick backwards:** about-face. The tail becomes the head, used to leave dead ends or to turn and fight.
- **Hold thumb still on a watch ring:** plant a picket.

Every few seconds the thumb decides which fork to take (reward, length, patrol timing, and what the gate hands the hunter) and whether to march or brace.

## Rules
All numbers are provisional, to be tuned by bot.
1. **Map:** a seeded graph of 16 rows with 2-3 junctions per row and edges of 8-16 m (1000 units = 1 m). It has 4-6 dead-end spurs, 2 one-way ledges, 2 rope bridges and 3 watch rings. Camp is at the bottom, the Beacon at the top.
2. **Column:** starts at 12, cap 120, two abreast, 400 units between ranks, speed 40 units/tick. Soldiers physically occupy the trail behind the head, so 60 soldiers is a 12 m body.
3. **Hunter:** a red column of 30 leaves camp at tick 600 at speed 34. It re-paths by shortest legal route to your head whenever either of you reaches a junction, and gains +1 every 180 ticks.
4. **Gates:** arches on edges with +5..+40, −5..−20, ×2, ×3, ÷2 or ÷3. Each has two lamps and fires once for blue and once for the first red column through. Division floors; red has a minimum of 1.
5. **Patrols:** red columns of 4-20 pace fixed loops at speed 20. They also trigger gates, using up the red lamp.
6. **Fire:** the front 3 ranks (6 soldiers) shoot the nearest red within 9 m ahead along the trail. Each deals 1 damage per 60 ticks marching or per 20 braced. Grunts have 3 hp, brutes 12. Column size adds bodies, not guns.
7. **Melee:** wherever opposing soldiers are within 500 units, one dies on each side every 12 ticks. A patrol crossing a junction bites the middle of your column.
8. **Rope bridge:** a shortcut that collapses once the first column's tail clears it. **Ledge:** one-way. The hunter must route around both.
9. **Relic** (at a spur end): 4 soldiers become porters, who march at the tail and do not shoot. Each relic is worth 100 at the Beacon.
10. **Picket:** holding still for 40 ticks on a watch ring leaves 6 soldiers as a tower. It fires at the braced rate in a 7 m radius and blocks the trail until killed.
11. **Win:** break the Beacon garrison (40 grunts and 2 brutes). Score is survivors ×10, plus relics, plus seconds under par. The next trek is longer with a bigger hunter. **Lose:** the column reaches 0. Retry is instant, on the same seed or a new one.

## What is on screen
- **Top HUD:** a blue count pill, then the centred **gap meter** ("HUNTER 61 · 7 s", pulsing under 4 s), then the relic count.
- **3D view:** a north-up camera pitched about 55°, never rotating, so stick direction equals world direction. The head sits 35% up the screen, with two rows visible ahead and one behind so you see the horde arrive.
- **Trails and gates:** pale ribbon trails on dark heather. Gate arches carry big numerals and blue and red lamps. The highlighted branch shows a forecast: "you 24→48 · it 61→122".
- **Units:** count badges float over every column. Deaths are individual ragdoll pops.
- **Right edge:** a 56 px ribbon minimap of the whole trek with a blue dot, a red dot, patrol ticks, and burnt bridges crossed out.
- **Bottom quarter:** an empty thumb zone. The stick ring appears under the thumb and a "BRACED" stamp shows on release.

## The first 90 seconds
- **0 s:** 12 blues. The first fork offers ×2 on the left and +10 on the right. The forecast shows ×2 gives the hunter 60, so you take +10 and have 22.
- **10 s:** a horn sounds and a red dot appears on the ribbon. The gap is 10 s.
- **20 s:** a patrol of 6 paces ahead. You lift and brace; four drop, two reach you, and you are at 20. The gap is 6 s.
- **35 s:** a relic spur 9 m deep. You go in, about-face and come out with the horde on screen. The gap is 2 s.
- **45 s:** you cross a rope bridge and it drops under the hunter's nose. It turns for the long way round and the gap is 14 s.
- **60 s:** a ÷2 gate. You have 20 and the hunter has 52. You eat it on purpose: you go to 10 and it will go to 26. Just past it is a +20.
- **75 s:** at a watch ring you plant 6.
- **90 s:** the picket shoots 9 and trades 6. You about-face on a long straight and brace into what is left.

## Why it is fun
- The gap meter is constant dread, and every reward is shared with the thing chasing you.
- Additive gates favour the smaller side, and ÷ and − gates are weapons if you dare eat them first. So the best route changes with the ratio between you and the hunter.
- Clip moments: halving a horde of 120 by sacrificing half of your 9; a bridge collapsing under the hunter's nose; a patrol cutting your column in two at a crossroads; a last-rank volley at the Beacon with the hunter 1 s out.
- One more go: the results screen replays both trails on the map, so the wrong fork is obvious.

## Simulation data shape
- `TrekMap`: `nodes[] {x, z, kind}` and `edges[] {a, b, len, flags(ONEWAY|ROPE|BROKEN), gate_op, gate_val, gate_pos, lamps}`.
- `Column` (shared by player, hunter, patrols and pickets): `{team, role, count, front_hp, edge, t, dir, speed, trail: PackedInt32Array(edge<<1|dir), route[], fire_cd, melee_cd}`.
- `TrekInput {held, stick_x, stick_y, still_ticks}`, `relics[]`, `events[]`, `tick`, `seed`.
- Tick order:
  1. Input sets the head's intent.
  2. Move the player.
  3. Re-path and move the hunter; move patrols.
  4. Gate crossings, in column-id order.
  5. Bridges and ledges.
  6. Fire.
  7. Melee.
  8. Relics and pickets.
  9. Hunter growth, then win/lose.
  10. Canonical hash.

## Build slices
1. **Map** (`game/simulation/trek/trek_rules.gd`, `trek_map.gd`, `map_gen.gd`): the seeded generator plus a validator that the Beacon is reachable and forks are at least 50° apart.
2. **Column kinematics** (`simulation/trek/column.gd`, `steer.gd`): trail walking, junction choice by integer dot product, about-face, and tests.
3. **World tick** (`simulation/trek/trek_world.gd`, `pursuit.gd`, `combat.gd`): hunter pathing, gates, fire, melee, bridges, win/lose and the hash.
4. **View** (`game/view_trek/*.gd`, `game/scenes/trek.tscn`): ribbon meshes, MultiMesh columns, arches and the camera.
5. **HUD and input** (`game/view_trek/hud/*.gd`, `game/input/trek_input.gd`): the stick, gap meter, forecast labels, minimap and trail replay.
6. **Bots and extras** (`game/tests/trek/`, `harness/scenarios/trek_*.py`): greedy and planner bots over 200 seeds, then relics and pickets.

## Risks and how to de-risk in a day
- **Fork steering is ambiguous under a thumb.** Grey-box slices 1-2 in flat 2D. Lock the choice 1.5 m before the junction and iterate on the signpost preview first.
- **The hunter is trivial or unfair.** Run headless bot sweeps and assert bands: the greedy bot wins under 20%, the planner 50-70%. Tune only speed and growth.
- **Clutter at 540 px.** Allow at most 3 branches and show the forecast only on the highlighted one.
- **Scope.** The first playable is gates, hunter, one patrol type, the rope bridge and the Beacon. Relics and pickets wait for slice 6.