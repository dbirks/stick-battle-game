# Battle v5 "Blitz" design (proposed, 2026-12-23)

Owner feedback after v4: "it needs to be faster, and harder. more challenging, more fun … take liberties and design something fun."

## Diagnosis of v4

- **Too little to do.** The player's only decision is which gate to steer into, once every 80 ticks or so. Between gates you hold still and watch.
- **No threat to react to.** Enemies walk straight at you and melee. You can't dodge, flank or outplay them; the army's size decides the fight.
- **Speed is flat.** Wave 10 feels like wave 1, only with bigger numbers.
- **Gates are solved.** The good panel is always readable at a glance, and the boundaries never move.
- **No reward for playing well.** The combo banner is cosmetic: the sim never rewards a streak.

## Design pillars

1. **Always something to react to.** At any moment there is a gate to line up, a shell to dodge or a gunner to hunt.
2. **Tension between greed and safety.** The best gate, the gunner you must line up with to kill, and the incoming shell lane pull your finger in different directions.
3. **It gets faster.** Each wave is visibly quicker, until it is frantic.
4. **Skill pays out.** A streak of good gates triggers FRENZY, a big and loud power spike.

All rules stay integer, deterministic and in the sim (one authoritative implementation). Fixtures keep their behaviour and hashes: every new rule is either generated-only or opt-in per fixture event, and new canonical keys appear only when non-default.

## Features

### 1. Escalating march (generated games)
- `march_speed = min(MARCH_START + MARCH_RAMP * wave, MARCH_MAX)`, set at each generated wave start: 160 + 12/wave, capped at 280.
  - At 280, a strip takes about 3.2 s from spawn to the army.
- `WAVE_GAP` 50 → 30.
- Grunt speed `130 + min(3w, 15) + rng % 6`, capped at `ENEMY_MAX_SPEED` (150, part of the bullet hit window).
- View: speed lines and a small camera FOV kick that scale with `march_speed`, and a "SPEED UP" pip each wave.

### 2. Gunners: enemies that shoot back (new kind 4, from wave 2)
- **Stats:** hp 60 (scaled by `kind_hp`), size 1, melee damage 10, speed 140, group cap 24.
- **Movement:** a gunner group marches until `GUNNER_STAND_Z` (16000), then stops (never engages). There it drifts toward `squad_x` by at most `GUNNER_DRIFT` (25) per tick, so you cannot hide from it.
- **Firing:** each gunner fires a shell when `(tick + id * 7) % GUNNER_INTERVAL == 0` (150 ticks, about 2.5 s), at most `MAX_SHELLS` (40) live.
- **Shells:** a shell flies straight down its own x lane at `SHELL_SPEED` (260/tick), about 1 s from stand-off to the army. Its lane is fixed when fired: **dodge by moving**.
  - When a shell reaches `ALLY_FRONT_Z`, it bursts. Every ally with `|x - shell.x| <= BLAST_R` (700) and `z >= -BLAST_DEPTH` (1400) takes `SHELL_DMG` (30, one rifleman). That is up to about 3 columns × 4 rows.
  - With no ally in range it is a "miss" and is removed.
- **Killing gunners:** they are at range 16000, well inside `FIRE_RANGE`, so the army kills them only by lining up under them. That is the core tension: line up to kill, step aside to dodge.
- **Count:** `min(24, 2 + w / 2 + army / 150)`, so a huge army also faces more shells.
- **Telegraph:** a red ground lane and a muzzle flash at fire time; a whistle; a blast ring and flying bodies on impact.

### 3. Sliding gates (from wave 3)
- A strip may carry `slide = [amp, period]`. Its panel boundaries shift by a triangle wave `offset(age)` in `[-amp, amp]`. The outer panels still run to the track edges; only the inner boundaries move.
- Crossing uses `panel_index(x - offset)` at the tick of crossing.
- Generated: `amp = min(2600, 900 + 200 * (w - 3))`, `period = 200 - min(80, 8 * (w - 3))` ticks.
- View: the panels physically slide.

### 4. Nastier gates (from wave 3)
- A 3-panel strip has a 1-in-3 chance of **two bad panels and one good**.
- **Mystery gate (from wave 2, at most one strip per wave):** one panel is `hidden`, drawn as a "?" until an ally crosses.
  - Its op is drawn at spawn: ×3, ÷3, +(10 + 4w) or −(10 + 4w + army / 4), equal chances.
  - Sim behaviour is unchanged; `hidden` is serialised only when true.

### 5. FRENZY (skill reward)
- **Streak:** on the first ally crossing of a strip, the panel under `squad_x` decides. A good op (add, mul) adds 1 to `state.streak`; a bad op (sub, div) resets it to 0.
- **Trigger:** at streak 3, `frenzy_ticks = FRENZY_TICKS` (360, 6 s), the streak resets, and a `frenzy` event fires.
- **Effect:** during frenzy the weapon's fire interval is halved (rounded up) and shells are ignored (the army is "charging").
- View and audio: a hot orange army tint, the music's brass layer, a horn, and a big banner. The HUD combo banner follows the sim streak instead of its own count.

## Balance targets (6 seeds, 12,000 ticks, measured, not assumed)
| Policy | Target |
|---|---|
| idle | dies by wave 2 |
| random / random-gate | at most wave 3 |
| scripted (gate-aware, plus a new dodge/hunt rule) | mean 6–10 waves, some seeds survive |

A v5 run should feel twice as fast by wave 8, and a skilled player should reach a wave 10+ boss.

## Work split (two pi workers at a time)
| Task | Owner | Files |
|---|---|---|
| Sim: all five features, contract, tests, scenarios `battle_gunner`, `battle_slide`, `battle_frenzy`, `battle_mystery` | orchestrator | `game/simulation/battle/*`, contract, ADR-0021 |
| Gunners, shells, blasts, frenzy tint | qwen | `crowd_view.gd` (+ test) |
| Sliding and mystery gates, speed and frenzy banners, streak HUD | mistral | `gate_view.gd`, `hud.gd` (+ tests) |
| Speed lines and FOV kick | mistral | `arena_view.gd` (+ test) |
| Shell whistle, blast, frenzy horn, music tempo by `march_speed` | qwen | `battle_audio.gd` (+ test) |
| Protocol mirror, truth JSON, scripted dodge/hunt policy | qwen | `harness/*` |

## Risks
- **Perf:** shells are few, and a blast scans allies only on burst ticks. The view adds at most 40 shells and lanes.
- **Unfair deaths:** shells must be readable on a phone at 280 march speed, so lanes appear at fire time, about 1 s ahead of impact.
- **Stalemate:** drift means gunners always come to you, and frenzy ignores shells.
- **Frustration at speed:** if the ladder shows scripted below 5 waves, the march cap comes down to 240 first.
