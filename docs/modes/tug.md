# Tug of Gates (`tug`): mode spec

Binding spec for the `tug` workers. Source pitch: [lane-war](../evidence/design-panel-2026-12-25/pitch-lane-war.md), which is detailed and mostly adopted as written. Where this file and the pitch differ, this file wins. Shared rules: [modes contract](../contracts/modes.md). Numbers are starting values in `TugRules`, tuned by the batch; the rules are fixed.

**Pitch:** three lanes, red against blue, and the gate in the middle of each lane helps or hurts whoever walks through it.

## The thumb

- The reserve pen at the bottom fills by itself (1 soldier every 20 ticks, cap 40; overflow is wasted).
- **Touch** a lane column in the thumb zone: a squad starts forming at that lane's mouth with 5 soldiers. **Hold** to grow it (1 more every 2 ticks, up to the reserve). **Drag sideways** to move the forming squad to another lane. **Release** to launch it. **Drag down** onto the pen to cancel (the soldiers return).
- A quick tap launches 5 (or the whole reserve if smaller). The forming squad's badge shows its size and, when the lane's gate would apply, the size after it: `12 → 24`.

## Rules

1. Three lanes of length 12000. Blue base at 0, red base at 12000. One gate per lane at 6000.
2. Squads are aggregate: `team`, `lane`, `pos`, `count`, `front_hp`, flags. They march 20 per tick. Same-team squads that touch in a lane merge (lane cap 120 per team; the excess waits behind).
3. **Fire.** A squad within 2500 of the nearest enemy squad in its lane halts and up to 8 soldiers fire: 10 damage each per 30 ticks. Soldier hp 30. **Melee** within 300: up to 8 pairs, 15 damage each per 30 ticks. Each death emits `kill` with lane and position.
4. A lane's **front** is the midpoint between the two lead squads (the lead squad's position against an empty lane; 6000 when the lane is empty). Ground behind a front is painted in its owner's colour.
5. **Gates** apply once to each squad as it crosses 6000, either team, plain crossing: `+6..+14`, `×2` (`×3` from rung 3), `−4..−10`, `÷2` (rounds up; never below 1). Each has 3 charges. A spent gate, or one older than 900 ticks, re-rolls from the RNG; the next value shows 120 ticks ahead on the arch. The three lanes never show the same op at once after a re-roll when avoidable.
6. **Walls.** Each soldier reaching the enemy end removes 1 from that wall (30 hp each, one wall per team shared by all lanes) and is spent.
7. **Comebacks.** Home ground: the muster interval drops by 2 ticks per lane whose front is in your home third. Rally: every 30 soldiers you lose arms a Banner; your next launched squad has double hp and ignores `−` and `÷` gates.
8. **Clock.** Regulation 150 s. Then Flood: both musters double until a wall falls. Hard stop at 240 s: higher wall wins, then more painted territory, then blue.
9. **Red commander.** A seeded AI that uses the same command shape and the same reserve rules as the player. Its forming squad is visible at the top with its swelling count. Personalities by rung: 0 Recruit (random lane, small squads), 1 Rusher (many small squads), 2 Hoarder (banks to 30, one lane), 3 Gate Hog (chases `×` and `+`, avoids `−` and `÷`), 4+ Mirror (matches the player's strongest lane, +10% muster per rung above 4).
10. **Ladder.** A win offers NEXT RUNG against the next commander; a loss ends the run. Score = `rung * 300 + wall hp left * 5 + (soldiers reaching the red wall)`. Medals at 300 / 900 / 1500. The result card shows on a loss or on FINISH after a win.
11. **Result cause:** "Rusher broke your wall at 2:31 through the right lane", "You broke Hoarder's wall at 1:58, 40 → 80 through a ×2".
12. A new thing about every 30 s inside a match: first re-roll, first `÷`, first Banner, Flood.

## HUD data (`TugWorld.hud()`)

`time_left`, `flood` (bool), `wall_blue`, `wall_red`, `reserve`, `reserve_cap`, `forming` (lane, count, after_gate or −1), `red_forming` (lane, count), `banner_ready`, `banner_progress` (0..30), `territory` (0..1000 blue share), `rung`, `commander` (name), per lane `front`, `gate` (op, n, charges, next_op, next_n, reroll_in), `blue_count`, `red_count`, `phase`.

Screen, top to bottom: tug rope bar driven by `territory`; status band: blue wall hp left, clock centre (FLOOD in Gold when on), red wall hp right, pause; the commander's name and its forming squad at the far end; the field: a fixed camera behind and above the blue base with the whole field in view, three lanes in perspective, territory paint with a chevron at each front, one arch per lane (op, three pips, next value fading in), one count badge per team per lane; the blue pen with idle figures and the Banner filling; the thumb zone: the bottom 300 px split into three lane columns that light under the thumb.

## Events

`launch` {team, lane, count, banner}, `merge` {team, lane}, `gate` {lane, team, squad, op, n, before, after, charges_left}, `gate_reroll` {lane, op, n}, `shot` {lane, from_team, n}, `melee` {lane}, `kill` {team, lane, pos}, `breach` {team, lane, n, wall_left}, `banner` {team}, `flood`, `won`, `lost`.

## Simulation shape (`game/modes/tug/sim/`)

`tug_rules.gd`, `tug_state.gd` (squads as packed columns, gates, per-team scalars, `canonical()`), `tug_world.gd` (reset, command, step, hud), `tug_commander.gd` (red AI and the personalities), plus `tug_gates.gd` and `tug_combat.gd` as needed.

Commands (blue; the commander issues the same shape for red inside the world): `{"type": "form", "lane": 0..2}` (start or move the forming squad), `{"type": "launch"}`, `{"type": "cancel"}`, `{"type": "next_rung"}`.

Tick order: commands (player, then commander), forming growth, muster, gate timers and re-rolls, move and merge, gate crossings, fire and melee, kills, breaches, rally, fronts and territory, clock and phase, events.

## Bots and acceptance (`game/modes/tug/dev/tug_batch.gd`, headless)

Blue bots against rung 0..4 commanders, seeds 1..40 each, table of blue win rate, median match length, median lead changes of `territory` across 500.

- `idle` blue: loses every match before 150 s.
- `mono` (everything down one lane as soon as it has 10): wins at most 40% against rung 2 and above.
- `balanced` (reads gates: small squads into `+`, banks for `×`, starves a `÷` lane and defends it deep): wins at least 70% at rung 0, 45% to 65% at rung 2, 25% to 50% at rung 4.
- Across all `balanced` matches: median length 110 to 190 s, median lead changes at least 2, and no match reaches the 240 s hard stop on more than 10% of seeds.

Tune numbers only; report the final table and what changed.

## Fun checklist

The reserve is never comfortably idle; the gate map changes the best lane several times a match; a held `×2` launch is a visible swell of figures; a lane can be lost without losing the match; Flood ends matches loudly; every count on screen equals the sim count.
