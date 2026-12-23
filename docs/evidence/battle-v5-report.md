# Battle v5 "Blitz" report (2026-12-23)

The owner asked for a game that is "faster, and harder. more challenging, more fun", and said to "take liberties and design something fun" and to get a second opinion from agy with the Neon model.

**How it was built**
- Plan: [plan-v5-blitz.md](../plan-v5-blitz.md).
- Decision: [ADR-0021](../adr/0021-blitz-rules.md).
- Two independent reviews by agy (Gemini 4 Neon High):
  - of the plan: [plan-v5-review-neon.md](plan-v5-review-neon.md);
  - of the implementation: [plan-v5-impl-review-neon.md](plan-v5-impl-review-neon.md).
- Workers: two `pi-orch` workers at a time (Mistral 5 Nano, Qwen 4). Task log: [swarm-log.md](swarm-log.md#battle-v5-blitz-2026-12-23).

Every number below comes from a command that ran. The code under test is `cf1da7b`.

## What changed for the player

- **Escalating pace.**
  - March speed starts at 150 and rises by 10 each wave, up to 250. Each new speed shows a "SPEED UP!" callout, and the music pitch follows it.
  - Waves start every 30 ticks after a clear (was 50).
  - Enemies outpace the road, so they cross gates again. In v4 they never did.
- **Enemies that dodge.** Unengaged groups steer around the army's fire lanes toward their own side. When they make contact, they close in toward the middle of the army.
- **Gunners and shells.**
  - From wave 2, purple-grey gunners stop at mid-range and stand about 2.2 m to the side of the army.
  - They lob shells at where the army is. A yellow and black danger lane and a white warning bar above your thumb show where each shell will land.
  - You have about 0.5 s of aim plus the flight time to step out of the lane. Kill a gunner while it is aiming and its shell is cancelled.
- **Living gates.**
  - Panels slide side to side.
  - Flip panels alternate between a good op and ÷2, with a timer bar.
  - Golden panels belong to whichever team reaches them first. If the enemy steals one, it shatters for you.
  - From wave 4, some strips have two bad panels.
- **Streak and FRENZY.**
  - Good gate choices and "BAITED!" sabotages fill 4 pips. Baiting means herding a horde into a bad gate until a quarter of it is lost; a bad gate choice resets the pips.
  - Four pips set off FRENZY for 4 s: the army glows gold, moves faster and fires 25 % faster for 50 % more damage, and a horn plays.

## Deterministic suite

`env -u LLMC_API_KEY make check` at `cf1da7b`:

| Part | Result |
|---|---|
| GDScript | 251 passed, 0 failed (`test_blitz.gd`: 30) |
| pytest | 196 passed |
| Scenarios | 22 passed, each twice with identical hashes, including the new `battle_gunner`, `battle_slide`, `battle_flip`, `battle_golden` and `battle_frenzy` |
| Replay, M0 | identical, 3 seeds |
| Replay, Battle | identical, 3 seeds × 200 steps; finals 1cbd5d71adb6, c36b5097d3fd, c6b6e8e6702b |
| Web smoke | Chromium touch and keyboard passed; WebKit skipped (missing host libraries) |

The web smoke did not pass first time. During the full run, another project's headless browsers held the host at load 50, and both Chromium screenshots timed out after 30 s. `make test-web` alone, at load 14, passed (2 passed, 1 skipped).

Each scenario's description shows the arithmetic behind its expected counts. The rewritten `battle_gunner` passed on its first run.

## Difficulty ladder

6 seeds, 12,000 ticks (200 s).

| Policy | v4 waves | v5 waves | v5 survived |
|---|---|---|---|
| random | 0.67 | 1.00 | 0/6 |
| idle (never touches) | 1.17 | 2.33 | 0/6 |
| random-gate | 2.33 | 1.50 | 0/6 |
| scripted | 8.5 (gate-aware) | 6.17 (dodges shells, reads living gates, hunts gunners) | 1/6 |

Waves are much shorter. With the scripted player, waves 1–4 start about every 520–600 ticks (9–10 s), against about 1,000+ in v4. That player dies between waves 4 and 8 on 5 of 6 seeds.

The ladder changed v5 three times:
- **Pursuit dropped.** In the first design, enemies chased the army. That made "idle" better: 4.33 waves, because the hordes walked into the guns. Evasion replaced it, and idle dropped to 1.83.
- **Closing added.** After evasion, hordes reached the army outside every fire lane, and late waves stalled for 30–70 s of side melee (seed 3, wave 8: 4,050 ticks). Engaged hordes now close toward the middle of the army at 60 units a tick. This raised idle to 2.33, a little above the target of 2, and was accepted because idle still dies on every seed.
- **Gunner post moved.** The implementation review found gunners drifting into the rifles. They now hold a post to the side.

## Second opinions (agy, Gemini 4 Neon High)

**Plan review.** It found that v4 enemies never crossed gates, which made the both-teams gate mechanic dead. It also proposed relative enemy speeds, a streak meter instead of score multipliers, and a shell cap.

**Implementation review.** Every simulation finding was fixed, each with a regression test:
- dead gunners still aimed;
- gunners walked into the rifles;
- a stolen golden gate still counted toward the streak;
- sabotage never counted for big groups;
- FRENZY was one tick short;
- cornered enemies crossed the army;
- some strips could have every panel bad.

It also found these view bugs, all fixed by the two view workers:
- boss crowns on gunners;
- invisible gunner tubes;
- upright speed lines;
- clobbered HUD banners;
- a yellow-on-yellow warning bar;
- hard-to-read flip labels;
- washed-out FRENZY tint.

## Performance

Heavy web scenario (1,000 allies, mobile Chromium, HD 630), alternating builds at host load 6–10:

| Build | Run 1 fps | Run 2 fps | view ms (mean) |
|---|---|---|---|
| v4 (36721a6) | 49.9 | 46.3 | 7.15 / 8.97 |
| v5 (cf1da7b) | 49.2 | 49.7 | 7.82 / 7.24 |

v5 is level with v4. With 4 gunners and 5 shells, the native crowd refresh went from 2.24 to 2.17 ms (measured by the crowd-fix worker).

## Limitations

- No real-phone test of the new controls, sound or FRENZY feel.
- Idle reaches 2.33 waves against a target of 2.
- The 4 s FRENZY length and the 0.5 s aim warning were tuned against bots, not people.
- WebKit was not tested.
