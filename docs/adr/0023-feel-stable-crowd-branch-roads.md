# ADR-0023: Feel: stable crowd spots, flowing columns, physical branch roads, new enemies and weapons

- Status: Accepted (verification below)
- Date: 2026-12-25
- Owner / reviewers: orchestrator (Claude Code); agy (Gemini Neon) second opinion; pi workers (qwen4, mistral-5-nano)
- Related: owner feedback 2026-12-25; ADR-0022 (forks), ADR-0014 (per-soldier gates), ADR-0015 (SoA), ADR-0016 (kinds/weapons)
- Implementation verification: verified at 6da383a, see docs/evidence/battle-v7-report.md

## Context and problem

Owner feedback on v6: the forks are "just signs"; they want actual physical forks in the road that you have to stay on,
the crowd to behave more like Pikmin ("weird shuffling from left to right when people get killed"), per-soldier gate
results that read right (half the group through x2, half through /3), new weapons, new enemies, less lag.

Cause of the shuffle: `Troops.compact` keeps survivors in order and `Formation.assign_slots` re-slots by index, so one
death shifts every later soldier one slot: whole rows slide sideways at once. That also hides per-soldier gate splits,
because survivors reshuffle right after a split.

## Decision (blitz games; plain fixtures keep v6 rules unless noted)

As built (after agy neon plan review `docs/evidence/plan-v7-review-neon.md` and implementation review
`docs/evidence/plan-v7-impl-review-neon.md`; exact rules in the contract section "Feel (ADR-0023)"):

1. **Stable spots, column-wise.** `Troops.compact_cols`: each column closes up forward in order; only a column
   longer than the even layout gives its back-most soldier to a short column's tail. Nobody slides sideways; at most
   one evening move per removal. (The first proposal, back soldiers filling holes, pulled runners from the back into
   the front row: rejected on review.)
2. **Rows and flow.** Ally rows compress so the army stays about 13.5 m deep; back rows step sideways slower
   (`max(130, 250 - row * 8)`), so the crowd streams when it steers.
3. **Physical branch roads.** At the fork the army enters the branch road of its sign: squeezed shoulder to shoulder
   (column spacing 300), clamped to that road (a 1.2 m grass median nobody stands on), 75 m long, rejoining at least
   8 m before the next fork. Gate strips and pickups that meet the army on its branch are built on that road only
   (each road has its own gates; soldiers on other roads pass beside them). The view draws raised grass islands with
   kerbs, hedges and rocks, per-branch edge lines, nose and rejoin wedges; the roads not taken dim.
4. **SHIELD** (rifle-class bullets do half; heavy, laser, rocket punch through; never evade) and **BOMBER** (charges
   the army, explodes on contact; shot down, it chain-explodes on nearby enemies).
5. **LASER** (pierces 3 more soldiers) and **ROCKET** (splash 20 within 9.5 m), in pickups and ARMORY.
6. **Per-soldier gates read right.** Results were already per soldier (ADR-0014); with stable spots the split stays
   visible, and each panel floats its own net result (+N over x2, -N over /3).
7. **Performance.** Sim: layout cache, settled-soldier skip, in-place compaction, melee index of paired soldiers only
   (heavy melee 0.75 -> 0.17 ms native). Physics catch-up capped at 3 steps per frame. View: fewer allocations and
   cached HUD/shader state.
8. Balance: CLASH_ALLY 25 -> 30 to absorb shields/bombers; scripted ladder 9.5 waves (v6 9.67).

## Consequences and risks

Blitz scenario and replay hashes change (fire/clash target order). The squeeze makes very large armies deep columns
for a few seconds. New kinds extend every kind table (`KIND_*`), views and harness kind names.

## Verification

Unit tests per rule; scenarios for stable spots, branch squeeze/clamp, bomber blast, shield, laser pierce, rocket
splash; ladder (fights stay short, scripted ~9-10 waves); perf-web A/B vs v6 and v5; screenshots of a branch road,
gate split, new enemies and weapons; make check; live deploy.
