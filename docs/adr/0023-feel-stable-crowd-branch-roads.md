# ADR-0023: Feel: stable crowd spots, flowing columns, physical branch roads, new enemies and weapons

- Status: Proposed
- Date: 2026-12-25
- Owner / reviewers: orchestrator (Claude Code); agy (Gemini Neon) second opinion; pi workers (qwen4, mistral-5-nano)
- Related: owner feedback 2026-12-25; ADR-0022 (forks), ADR-0014 (per-soldier gates), ADR-0015 (SoA), ADR-0016 (kinds/weapons)
- Implementation verification: Not started

## Context and problem

Owner feedback on v6: the forks are "just signs"; they want actual physical forks in the road that you have to stay on,
the crowd to behave more like Pikmin ("weird shuffling from left to right when people get killed"), per-soldier gate
results that read right (half the group through x2, half through /3), new weapons, new enemies, less lag.

Cause of the shuffle: `Troops.compact` keeps survivors in order and `Formation.assign_slots` re-slots by index, so one
death shifts every later soldier one slot: whole rows slide sideways at once. That also hides per-soldier gate splits,
because survivors reshuffle right after a split.

## Decision (blitz games; plain fixtures keep v6 rules unless noted)

1. **Stable spots (fill from the back).** In blitz, removal (deaths, sub/div) keeps every survivor whose index is below
   the new size where it is; the holes are filled by the survivors at the back (the last ones fill the first holes).
   Index stays slot, so only the back soldiers walk forward into gaps; nobody slides sideways. `Troops.compact` returns
   the old->new index map so Gates keeps its crosser bookkeeping.
2. **Flowing columns.** In blitz, a soldier's lateral step is `max(FLOW_MIN, SOLDIER_SPEED - row * FLOW_DROP)`, so back
   rows trail the front when the army steers, like a stream. Forward/back steps are unchanged.
3. **Physical branch roads.** When the army crosses a fork it enters the branch road of the route it took:
   `state.branch` (sign index), `state.branch_k` (2 or 3 signs) and `state.branch_z` (remaining branch length, starts at
   `BRANCH_LEN`, moves down with the road). While in a branch the ally formation squeezes to
   `branch_cols = (TRACK_W / k - BRANCH_MARGIN) / SPACING + 1` columns (`BattleState.ally_cols()`) and `squad_x` is
   clamped inside the branch `[x0 + half, x1 - half]` (x0 = i * TRACK_W / k): the army funnels into a column and has
   to stay on its road. At `branch_z <= 0` the branch rejoins the main road and the formation widens again.
   The view draws the split: grass medians between the branch roads from the fork's z to `fork z + BRANCH_LEN`.
4. **New enemies.** SHIELD (bullets do a quarter damage; break them in a clash or with heavy weapons) and BOMBER (fast,
   never evades, explodes on contact: `BOMB_DMG` to allies within `BOMB_R` of its x in the front `BOMB_DEPTH`, then dies;
   shoot them first).
5. **New weapons.** LASER (pierces: a bullet keeps going after a hit, up to `pierce` extra hits) and ROCKET (splash:
   `SPLASH_DMG` to soldiers of the hit group within `SPLASH_R`). Shots gain `pierce` and `splash` columns (canonical row
   gains them only when non-zero).
6. **Per-soldier gates read right.** Gate results already are per soldier (ADR-0014); with stable spots the split is
   visible. The view shows a per-panel result popup at each panel crossed (+N on x2, -N on /3).
7. **Performance.** Profile view frame spikes and reduce them (target p5 frame time at or better than v5).

## Consequences and risks

Blitz scenario and replay hashes change (fire/clash target order). The squeeze makes very large armies deep columns
for a few seconds. New kinds extend every kind table (`KIND_*`), views and harness kind names.

## Verification

Unit tests per rule; scenarios for stable spots, branch squeeze/clamp, bomber blast, shield, laser pierce, rocket
splash; ladder (fights stay short, scripted ~9-10 waves); perf-web A/B vs v6 and v5; screenshots of a branch road,
gate split, new enemies and weapons; make check; live deploy.
