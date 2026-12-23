# ADR-0021: Blitz rules: escalating pace, enemies that dodge and shoot, living gates, FRENZY

- Status: Accepted (2026-12-23). Evidence: [battle-v5-report.md](../evidence/battle-v5-report.md)
- Date: 2026-12-23
- Owner / reviewers: orchestrator (Claude Code). Independent design review: agy, Gemini Neon High ([review](../evidence/plan-v5-review-neon.md)).
- Related: ADR-0014, ADR-0016, ADR-0019, ADR-0020; [plan](../plan-v5-blitz.md); [contract](../contracts/battle.md)

## Context

Owner (2026-12-23), after v4: "it needs to be faster, and harder. more challenging, more fun … take liberties and design something fun."

v4 diagnosis:
- The player decides only which gate to steer into, then watches.
- Enemies can't be dodged or out-played.
- The pace is flat.
- The combo is only cosmetic.

The Neon review also found a v4 regression, and I measured it at `36721a6` (seeds 1–3, 6000 ticks each). There were **0 enemy gate crossings** against 5–17 for allies. ADR-0019 made strips march at 150 while enemies move at 130–150, so an enemy spawned behind a strip never catches it. That breaks the core requirement that both teams use gates.

## Decision

### All games (constants in `BattleRules`)
- **Steering:** `SQUAD_SPEED` 140 → 185, `SOLDIER_SPEED` 200 → 250. Thumbs need to dodge.
- **Formation width:** `MAX_COLS` 18 → 14. A full army is 5850 wide instead of 7650, so it can still steer to the edge panels and dodge.
- **Enemy speed cap:** `ENEMY_MAX_SPEED` 150 → 320. The bullet sweep window `[z - 320, z + 1200]` still covers every enemy step.
- **New enemy kind 4, `gunner`:**

  | Stat | Value |
  |---|---|
  | hp | 240 (scaled by `kind_hp`) |
  | melee damage | 10 |
  | melee interval | 45 |
  | size | 2 |
  | extra hit radius | 300 |
  | group cap | 4 |

  - **Movement:** a gunner group marches until `GUNNER_STAND_Z` (22000) and stops there. It never engages. Each tick at stand-off it drifts toward `squad_x` by at most `GUNNER_DRIFT` (20), then takes the usual width clamp.
  - **Aim:** a gunner at stand-off aims when `(tick + id * 7) % GUNNER_INTERVAL == 0` (180), while fewer than `MAX_SHELLS` (8) shells exist. Groups go in order, then soldiers in index order.
  - **Shell:** each aim creates a shell with a new id at the gunner's x and z, `fuse = SHELL_FUSE` (30), and emits `shell_aim {id, x, z, owner}`. The lane x is fixed from then on.
- **Shells:** `Shells.update` runs after `Fire.update` and before `remove_dead`. Existing shells are processed in id order, and new aims come after:
  - If `fuse > 0`: `fuse -= 1`; on reaching 0, emit `shell_launch {id}`.
  - Otherwise: `z -= SHELL_SPEED` (260). Once `z <= ALLY_FRONT_Z`, the shell bursts. Every ally with `|x - shell.x| <= BLAST_R` (480) and `z >= ALLY_FRONT_Z - BLAST_DEPTH` (900) loses `SHELL_DMG` (30) hp. The burst emits `shell_burst {id, x, hits}`, and the shell is removed.
  - Deaths go through `remove_dead` as usual.
- **Gate panel options (fixture opt-in, generated in blitz):**
  - **Slide:** a strip `slide: [amp, period]` moves the inner panel boundaries by a triangle wave over `age = tick - strip.spawn_tick`:
    - `p = age % period`, `half = period / 2`, `v = p if p < half else period - p`;
    - `offset = -amp + 2 * amp * v / half`.
    - Crossing uses `panel_index(x - offset)`. The offset freezes at the tick of the first ally crossing (`strip.frozen_offset`), so deep armies are not betrayed by their back rows.
  - **Flip:** a panel `alt: [op, n], flip: period, flip_offset: k` shows `op` when `((t - spawn_tick + k) / period) % 2 == 0`, otherwise `alt`.
    - Enemies use the current tick.
    - Allies use `strip.ally_cross_tick`, the tick of the first ally crossing.
    - The `gate` event reports the op and n actually applied.
  - **Golden:** a panel `golden: true` works for one team only. The first team to cross claims it (`gate_claim {strip, panel, team}`). For the other team it is shattered: its gate event has `added 0`, no removals, and `"shattered": true`.
- **Wave gap:** `WAVE_GAP` 50 → 30.

### Blitz games (`state.blitz`: every generated game, or a fixture with `"blitz": true`)
- **Escalating march:** at each generated wave start, `march_speed = min(150 + 10 * w, 250)`.
- **Enemies outpace the road:** a generated group's speed is `march_speed + rel`, clamped to `ENEMY_MAX_SPEED`.
  - `rel`: grunt `30 + rng % 26`; brute 20; giant 15; boss 10; gunner 25.
  - Enemies therefore catch and cross strips again.
- **Evasion (changed from the review's pursuit; see "Measured during implementation"):** while an unengaged non-gunner group has `TRACK_STOP_Z (4000) < z <= TRACK_START_Z (56000)` and sits inside the army's fire lanes, it slides out. "Inside" means `|g.x - squad_x| < army_half + group_half + EVADE_MARGIN (600)`.
  - It moves toward its own side by at most `KIND_TRACK_SPEED[kind]` per tick (grunt 38, brute 22, giant 12, boss 0). It takes the other side only if its own side has no room.
  - An army that stands still lets enemies through. You hunt them, and you herd them into bad gates.
- **Streak and FRENZY:** in blitz only, `state.streak` and `state.frenzy_ticks` are serialised.
  - **Gate judging:** on the tick of a strip's first ally crossing, the panel holding the most crossers decides. A tie goes to the panel under `squad_x` when it is one of the tied panels, otherwise to the lowest index.
  - **Streak:** while `frenzy_ticks == 0`, a good op (add or mul) adds 1 and emits `streak {streak}`. A bad op resets the streak to 0, emitting the event only if it was above 0.
  - **Sabotage:** an enemy group losing at least 25 % of its soldiers to a sub or div panel adds 1 to the streak, once per strip, and emits `gate_sabotage {strip, group, removed}`.
  - **FRENZY:** at streak 4, `frenzy_ticks = 240`, the streak resets, and `frenzy {ticks}` is emitted. During FRENZY:
    - fire interval × 3/4 (at least 1);
    - bullet damage × 3/2;
    - squad speed 250.
  - Shells still hurt during FRENZY. `frenzy_end` is emitted when it runs out. The timer counts down at the start of `Fire.update`.
- **Generated recipe** (`waves.gd` is the authoritative draw order):
  - **Strip count and timing:** `3 + min(3, w / 2)` strips at `t = 20 + si * max(52, 84 - 3w)`.
  - **Gunners:** from wave 2, `min(4, 1 + w / 3)` gunners at t = 80.
  - **Two bad panels:** from wave 4, a 1-in-3 chance that the good panel of a 3-panel strip becomes a `sub` panel.
  - **Slide:** from wave 3, each strip has a 1-in-2 chance of `slide = [min(1300, 600 + 100 (w - 3)), max(130, 200 - 8 (w - 3))]`.
  - **Flip:** from wave 2, one strip's first good panel becomes a flip panel: `mul 3` (wave 3+) or `add 12 + 4w`, alternating with `div 2`, with `flip = max(60, 100 - 4w)`.
  - **Golden:** from wave 2, with a 1-in-2 chance, another strip's strongest good panel becomes golden: `mul 3`, or `add × 3/2`.

New canonical keys appear only when not default, so non-blitz fixtures without the new options keep their behaviour. Their hashes may still change through the global constants above. Hashes are compared between repeat runs, not pinned.

### Implementation review fixes (2026-12-23, [review](../evidence/plan-v5-impl-review-neon.md))
- Dead gunners never aim. Killing a gunner that is still aiming cancels its shell (`shell_cancel`).
- **Gunner posts:** gunners hold a post `GUNNER_OFFSET` (2200) to their own side of the squad, instead of drifting into the rifles, and lob each shell at `squad_x` at aim time. You keep moving to dodge, and step aside to hunt.
- A stolen golden panel neither credits nor resets the streak.
- Sabotage is judged on a group's losses summed over all its rows on a strip. Before, a 40-grunt group losing half its soldiers on a `÷2` panel never counted.
- **FRENZY:** fire is buffed for exactly `FRENZY_TICKS` ticks; the countdown now runs after firing.
- **Evasion:** a cornered group hugs its own wall instead of crossing the army.
- **Two-bad strips:** never the flip or golden strip, so no strip can turn all-bad. Fixture add/sub n may reach 1000, since a generated sub grows with the army.

- **Closing (measured 2026-12-23):** hordes that evaded to the side reached contact out of every fire lane and ground through melee one front row at a time. Scripted wave 8 on seed 3 took 4050 ticks. An engaged blitz group now closes toward `squad_x` at `CLOSE_SPEED` (60), so evasion shapes the approach and the fight happens in front of the guns.

## Alternatives (from the review)
- **Blind "?" mystery gates:** rejected as slot-machine luck with hidden forced losses. Flip gates are readable instead.
- **Shell immunity during FRENZY:** rejected; it flips gunners between unfair and irrelevant.
- **Halving the fire interval for FRENZY:** rejected. It doubles live bullets (perf), so the damage multiplier is used instead.
- **24-gunner swarms with a 700 blast radius:** undodgeable for a wide army; capped at 4 gunners with a 480 radius instead.
- **Raising march speed only:** leaves strip cadence flat and enemies moonwalking. Cadence and relative enemy speed fix both.

## Risks
- **Measured during implementation:** with pursuit as reviewed, the idle policy lasted *longer* (4.33 waves over 6 seeds, against 2.50 without pursuit). Chasing enemies walked into the army's forward fire, and pursuers took the same gate as a stationary player. Evasion gives idle 1.83 waves.
- **Readability at speed:** shell lanes must not be red-on-red. Hazard lanes are yellow and black.
- **Perf at 1000 allies:** at most 8 shells, and a burst scans allies once.
- **Balance:** measured with the policy ladder below, not assumed.

## Verification (ladder at the commit adding "closing"; 6 seeds, 12000 ticks)

| Policy | Mean waves | Survived |
|---|---|---|
| random | 1.00 | 0/6 |
| idle | 2.33 | 0/6 |
| random-gate | 1.50 | 0/6 |
| scripted (dodge, gates, hunt) | 6.17 | 1/6 |

Before closing, scripted reached 7.5 waves and survived 4/6, but late waves stalled for 30–70 s in side melee. Idle is a little above the 2-wave target.

## Verification checklist (checked at cf1da7b)
- [x] GDScript tests for every rule: `game/tests/test_blitz.gd`, 30 tests, including one per implementation-review fix and one for closing.
- [x] New scenarios `battle_gunner`, `battle_slide`, `battle_flip`, `battle_golden` and `battle_frenzy` pass twice with identical hashes. `battle_gunner` was rewritten for lobbed lanes.
- [x] Enemies cross gates in generated games (`test_blitz` guard; v4 had 0 crossings).
- [~] Ladder: random 1.00 and random-gate 1.50 are within target, and scripted 6.17 is in the 6–10 band. Idle reaches 2.33 against a target of 2. Accepted as is: idle still dies on every seed.
- [x] `make check`: test-gd 251/251, pytest 196, 22 scenarios repeat-identical, replays identical. test-web first timed out on screenshots while another project's browsers held the host at load 50, then passed on a rerun at load 14 (2 passed; WebKit skipped for missing host libraries).
- [x] `make perf-web` alternated with `36721a6`: v4 49.9 / 46.3 fps, v5 49.2 / 49.7 fps (heavy, 1000 allies, HD 630).
