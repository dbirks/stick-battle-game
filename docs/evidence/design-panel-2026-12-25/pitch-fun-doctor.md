# Fortbreaker Run

**Pitch:** "You get three minutes to grow a stick army big enough to pour through a fort gate that costs 320 soldiers, and every gate on the way is a trade."

Design only: nothing was built or run, and every number below is a starting value to tune.

## Diagnosis
1. **No destination.** Waves are endless and the only ending is zero. The HUD shows Wave and Kills, so the army count has nothing to be compared against.
2. **Decisions are solved long before they resolve.** A strip is visible for 360 ticks (54000 / 150); crossing the track takes 54 (10000 / 185). The thumb answers in one second, then waits five.
3. **Gates are a colour test.** The generator draws "good panels plus one bad", so green beats red every time.
4. **Growth is cancelled.** Wave budget adds `army * (1 + w) / 8` and sub panels add `army / 4`, so a bigger army buys bigger enemies. `base_300.png` shows 40 soldiers; `base_1500.png` shows 8.
5. **The climax is hands-off.** A clash stops the road and two pools drain while you watch.
6. **Unreadable at 540 px.** In `base_1500.png` the labels collide (`+11×2÷2`), fork subtitles are tiny, the left branch is empty asphalt, and the army is a small blob.
7. **Variety arrives late.** Bombers come at wave 3, shields at 4, giants and the boss at 5.

## Prescriptions (ranked)
1. **A fort with a price.** Three stages of 3300 ticks each end at a fort costing 60 / 150 / 320 soldiers. Soldiers pour in at 20 per second and the surplus carries on. Arrive short and the run ends with "SHORT BY 14".
2. **Delete the rubber band.** Enemy budgets are fixed per stage and seed, so every soldier gained stays gained.
3. **Every strip is a trade.** Panel widths are 50 / 30 / 20 %, with the best op on the narrowest. Crossing is already per soldier, so a 14-column army (5850 wide) cannot fit a 2000-wide ×3 and must choose who gets it.
4. **Size has weight.** Squad speed becomes `clamp(260 - n / 2, 110, 250)`, march 220, strips every 150 ticks: one committed decision every 2.5 s, and big armies must commit early.
5. **Lure reds through bad gates.** Hunter groups steer toward your x at 60 per tick, with a dotted path showing the panel they will cross. Park behind a ÷3 and they are cut: "SABOTAGE −18".
6. **Playable clash.** Only overlapping columns melee; your free columns keep firing at ×2. Sliding off-centre trades melee losses for flank fire. Hard cap 240 ticks.
7. **Roadside nests and raids.** Curb towers (200 hp) shell you. Hug that curb within 800 units for 30 ticks and 10 soldiers peel off, raze it in 180 ticks and return with +15.
8. **Forks you can read.** Signs show icons and two numbers ("+60 / 3 nests"). Branches run a whole stage with their own look (bridge, canyon, village). Two forks give four routes.
9. **One new threat every 30 s.** Shield wall at 0:30, bombers at 1:00, nests at 1:30, giants at 2:15, boss on the last fort.
10. **Readable and loud.** Only the nearest strip gets a large label, plus a live preview ("→ 84") above the panel under you. The camera pulls back 30 % by 300 soldiers; the fort breach plays in view-only slow motion.
11. **A reason to retry.** Instant same-seed retry, a personal-best marker at each fort, and a date-derived daily seed with no network.

## What is on screen
- **Top bar:** `ARMY 84 / NEED 150`, with the difference in green or red.
- **Progress ribbon:** icons for the upcoming beats and the fort.
- **Upper half:** the road ahead, at most two strips, hunter paths, the fort growing on the horizon.
- **Lower third:** the army with a large count badge. Curb rings fill while a raid arms.
- **Feedback:** rising text in the op's colour, with losses flung off as individual sticks.
- **Result card:** survivors, medal, seed, RETRY.

## The first 90 seconds
- **0:00** 20 soldiers, NEED 60. The first strip is wide +8 against narrow ×2; all 20 fit the ×2, giving 40.
- **0:10** Hunters lock on. You sit behind a ÷2 and they halve.
- **0:20** A wide +10 against a narrow ×2 guarded by 12 reds; you take the fight and reach 70.
- **0:30** A shield wall. You offset so four columns flank it.
- **0:45** A left-curb nest; a raid leaves you ten short during a bomber pass.
- **0:55** Fort one: 60 soldiers pour in, the gate bursts, 31 carry over.
- **1:00** A fork: BRIDGE "+90 / 5 columns wide" against VILLAGE "+40 / 3 nests".
- **1:30** On the bridge, a long column and bombers. Shoot them early to chain.

## Why it is fun
- The count is a budget against a visible price, so every gate has a consequence you can calculate.
- A big army is powerful and clumsy, which keeps the challenge.
- Clip moments: reds marched through their own ÷3, a raid party rejoining a beat before the fort, clearing a gate by one.
- "SHORT BY 14" on a known seed pulls the retry.

## Simulation data shape
New module `game/simulation/fort/`, reusing `Troops`, `Shots` and `Formation`.
- `FortState`: `tick, seed, rng, phase (run|siege|won|lost), stage, dist, march_speed, squad_x, target_x, allies, groups, bullets, strips, nests, raids, fort_need, fort_paid, best[3], events`.
- `Beat {at_dist, kind, params}`: the whole stage is generated at stage start, so signs and the ribbon show the truth.
- `Nest {id, side, z, hp, cd}` and `Raid {nest, count, ticks_left}`.
- **Tick order:** move squad; advance `dist` and spawn due beats; march groups and steer hunters; gates; raids; slots; overlap clash; move soldiers; fire and nest shells; remove dead; siege drain and stage or phase change; `tick += 1`.

## Build slices
1. **Core:** `fort_rules.gd`, `fort_state.gd`, `fort_world.gd`, `stage_script.gd`, `siege.gd`, tests.
2. **Gates and hunters:** `fort_gates.gd`, `hunters.gd`, tests.
3. **Fights:** `overlap_clash.gd`, `nests.gd`, `raids.gd`, tests.
4. **World view:** `game/view_fort/fort_arena.gd`, `fort_crowd.gd` (branches, bridge, fort, camera).
5. **HUD and scene:** `game/view_fort/fort_hud.gd`, `game/scenes/fort.tscn`.
6. **Balance harness:** `harness/fort_scenario.py`, with a greedy and a random bot over 200 seeds.

## Risks and how to de-risk in a day
- **Snowball or dead runs without the rubber band.** Run the bot sweep; tune until greedy wins 40 to 60 % and random under 5 %.
- **Heavy steering feels sluggish.** Compare three speed curves in a phone-sized fixture; fall back to a floor of 140.
- **Accidental raids.** Keep the 30-tick dwell and ring, and test with a recorded drag trace.
- **Label clutter returns.** Review harness screenshots with two strips and a fork on screen.
- **Scope.** Cut raids first, then the overlap clash; the fort price and traded gates are the core.