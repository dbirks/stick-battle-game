# Implementation Review: Battle v6 "Crossroads" (ADR-0022)

**Reviewer:** Gemini Neon (read-only code & screenshot audit; no code edited, no git/Godot/browser run)
**Reviewed:** `game/simulation/battle/{clash,route_fork,waves,formation,battle_state,battle_world,gates,pickups,pickup,enemy_group,fire,rules}.gd`, `game/tests/test_crossroads.gd`, `docs/contracts/battle.md`, `game/view3d/{hud,gate_view,arena_view,crowd_view}.gd`, and `artifacts/v6-{fix,fx,hud}-*.png`.

**Verdict:** The sim is cleanly engineered and crushed the wave-9 stalemate (max engagement `2,956 → 338` ticks; p90 `1,243 → 98`), and route choices genuinely pay off (`11.5` vs `9.3` waves). **However, there are 5 real sim/view-contract bugs, 5 clear visual/UX defects visible in the screenshots, and a balance over-correction (`CLASH_ALLY = 30` is too generous).**

---

## 1. Sim Bugs & Determinism Risks (exact `file:line`)

1. **Fast wave clears silently SKIP the next wave's fork** — `game/simulation/battle/waves.gd:11-22`
   - `_spawn_fork` only runs inside `Waves.update` *after* the `if state.wave_tick == -1:` early return, and only when `not _strip_too_close(state)`.
   - **Failing case:** You kill a wave's last enemy within ~40–60 ticks of its last strip spawning (`_strip_too_close` is still true). On that tick, `pending` is empty, `_spawn_fork` is skipped, and `Waves.check_clear` immediately sets `wave_tick = -1`, `gap_remaining = 30`. During the entire 30-tick gap, lines 19–22 never run, and at `gap_remaining == 0` `state.fork` is still `null` — so `_start_wave` launches the next wave with `wave_route = -1`, skipping the fork entirely!
   - **Fix:** Spawn the fork (or wait for `_strip_too_close` to clear) during `wave_tick == -1` before allowing `_start_wave` when `state.forks and state.route == -1 and state.wave >= BattleRules.FORK_FROM_WAVE`.

2. **Frozen strips still resolve crossings during a stopped clash** — `game/simulation/battle/gates.gd:26-34`
   - `Gates.update` sets `road = state.road_speed()` (`0` while clashing), then STILL calls `_resolve_strip(state, strip)` every tick.
   - **Failing case:** A strip is frozen at `z = 1200` (behind the clash line) or `z = -900` (mid-ally-army) when Clash starts. As front-row soldiers die and rear rows step forward across the stationary strip — or as incoming enemies march through `z = 1200` to merge — the frozen gate keeps mutating both armies mid-clash! (Worse, if `host.kind` was promoted to `BOSS`, `KIND_GROUP_CAP[BOSS] = 4` clamps gate math.)
   - **Fix:** Return immediately at the top of `Gates.update` (and `Pickups.update`) when `state.clashing()` is true.

3. **`bounty_id` is orphaned (never paid, never cleared) if the BOUNTY target dies to a gate** — `game/simulation/battle/gates.gd:204-213` & `battle_state.gd:103-105`
   - `_pay_bounty()` only runs in `BattleState.remove_dead()`. If a player herds the BOUNTY Brute/Giant/Boss into a `sub`/`div` gate, `Gates._apply_panels` compacts it directly (`gate_loss`), leaving `state.bounty_id` stuck on a dead ID in `canonical()` and paying 0 bounty!
   - **Fix:** In `Gates._apply_panels`, if `enemy and state.bounty_id != -1 and gone.has(state.bounty_id)`, trigger `state._pay_bounty()` (or at minimum clear `bounty_id = -1`, though paying out rewards smart gate-herding!).

4. **Allies killed by Clash still fire posthumous bullets on the same tick** — `game/simulation/battle/fire.gd:192-234` (with `battle_world.gd:41-46`)
   - Step 7b (`Clash.update`) drops unpaired allies in rows 1–3 (`foe == -1`) to `hp = 0`, while Step 10 (`remove_dead`) hasn't run yet. Step 9 (`Fire._fire_allies`) never checks `allies.hp[i] > 0`, so Clash-killed corpses still shoot!
   - **Fix:** Check `if hp[i] <= 0: continue` in `_fire_allies` (just like `Shells._aim` fixed for dead gunners).

5. **Boss Bar & Boss sky mood still break on merged mixed-kind groups** — `game/view3d/hud.gd:2020`, `game/view3d/arena_view.gd:187`, `game/simulation/battle/clash.gd:75-78`
   - Both `hud.gd:2020` (`_update_boss_bar`) and `arena_view.gd:187` (`_boss_alive`) still filter by `group.kind == BattleRules.BOSS`, directly contradicting the contract note (`battle.md:400`).
   - **Failing cases:** (a) Boss merges into 100 grunts → `into.kind` stays `GRUNT` → Boss health bar vanishes while the Boss is alive. (b) Boss merges into 3 grunts → `into.kind` becomes `BOSS` → `hud.gd` counts every grunt as 3,000+ max HP (`BOSS 3180 / 12000`) AND `formation.gd:56` stops closing the horde laterally because `KIND_TRACK_SPEED[BOSS] == 0`!
   - **Fix:** Scan `soldiers.kind[i] == BattleRules.BOSS` in `hud.gd` and `arena_view.gd`; in `formation.gd:56`, close any engaged mixed group (or any group with `mixed or KIND_TRACK_SPEED[g.kind] > 0`).

6. **Determinism risks (minor, worth sealing):**
   - `arena_view.gd:260` (`_scroll_units += elapsed * _world.state.road_speed()`) smears multi-tick batches across a clash start/end (if `advance_ticks(N)` crosses a clash boundary, `elapsed` uses the final tick's speed). Safe at 1 tick/frame; keep tests 1-tick-stepped or track integer `scroll_z` in state.
   - `RouteFork.route_index_at` (`route_fork.gd:16`) is clean non-negative integer math, **but** at `114+` allies `squad_x` is clamped to `[2925, 7075]`, leaving only **`408` units (`22 px` on a 540px phone!)** to hit outer lanes on a 3-way fork (`[0, 3333)` / `[6666, 10000)`). Map `squad_x` across the clamped playable range `[half_w, TRACK_W - half_w]` so each of the 3 lanes gets a full 33% of thumb travel.

---

## 2. Earlier Top-5 Checklist (vs `docs/contracts/battle.md` Crossroads)

1. **Clash + Road-Stop + simultaneous pool math + `clash_pool` reset:** **4/5.** Simultaneous pools, reset on clash end, paused `wave_tick`/fork/road, active `Shells`/timers all landed cleanly. *Left over:* `Gates.update` still resolves parked strips during clash; `CLASH_ALLY = 30` is 2× too high.
2. **Safe Horde Merge (3 mixed-kind traps):** **3.5/5.** Two-pass march→merge, road-width guard (`clash.gd:75`), and `EnemyGroup.hit_kind()` in `fire.gd:65,480` all landed! *Left over:* `hud.gd:2020` and `arena_view.gd:187` missed per-soldier Boss checks; `into.kind = BOSS` disables `CLOSE_SPEED`.
3. **Forks + rebalanced 5 routes:** **4/5.** All 5 rebalanced routes landed almost verbatim, and spawning the fork at the tail of the previous wave is a super slick solution to the dead-road gap! *Left over:* fast wave clear skips forks (`waves.gd:19`), and `bounty_id` leaks on `gate_loss`.
4. **"CENTER BREAK" + Clash HUD bar:** **3/5.** The Clash Tug-of-War HUD bar + `+N JOIN THE FIGHT` line landed and reads great (`v6-hud-clash.png`, `v6-hud-merge.png`). "CENTER BREAK" (active alignment bonus during stopped clashes) was not implemented.
5. **6-seed ladder & wave 8–10 ramp:** **Measured & proves forks matter**, but difficulty swung too easy (see Section 4).

---

## 3. Visual & UX Problems Visible in the Screenshots

1. **Fork sign text overflows its boards & breaks on 3-way forks (`v6-fix-fork.png`, `v6-fix-fork-near.png`, `v6-fx-clash-reviewed.png`):**
   - `BOUNTY` overflows horizontally past both edges of its purple board, touching the `RICH` board.
   - `RICH` wraps `"moving / gates, / gold, / more foes"` onto 4 cramped lines, spilling `"more foes"` off the bottom edge of the yellow board.
   - On 3-way forks (`v6-fx-clash-reviewed.png`), the 4-line hints shrink into an unreadable vertical smear.
   - **Fix:** Tighten copy to punchy 2-line tags (e.g. `GOLD + SLIDE / +FOES`, `BOSS: +TROOPS`, `2× GUN / +BRUTES`, `FRENZY START / GUNNERS!`, `SOFT GATES / -FOES`) and clamp label width with a tighter `FORK_LABEL_CHAR_WIDTH` safety margin.

2. **Beige fork divider triangle stabs straight through the army (`v6-fix-fork-near.png`, `v6-hud-route.png`, `v6-hud-next.png`):**
   - `_fork_divider_mesh` (`gate_view.gd:2270`) projects a long sharp beige wedge forward toward the camera; as you cross the fork, it slices visibly right through the middle of your soldiers (and lingers behind them during the post-crossing flash!). Shorten it to a crisp road line between the posts or fade it out once `fork.z <= 1200`.

3. **Ghost Clash Bar lingers at `YOU 113 | 0 VS` after clash ends (`v6-fx-breakthrough-final.png`):**
   - After winning a clash, the meter stays visible while sliding out with enemy count `0` and `VS` jammed against the right border over empty air. Freeze the last non-zero ratio (or swap to `"BREAKTHROUGH!"` / fast 0.2 s hide) once `not clashing()`.

4. **HUD banner collisions & off-center clash fights (`v6-fx-clash-reviewed.png`, `v6-hud-route.png`, `v6-hud-merge.png`):**
   - In `v6-fx-clash-reviewed.png`, `HOLD THE LINE!` lands dead-center over the approaching 3-way fork signs and front gate row, hiding both.
   - In `v6-hud-route.png`, `RICH ROAD!` + un-outlined low-contrast hint text + `SPEED UP! SPEED 106%` pile up together in mid-screen, and the chosen `RICH` sign flashes solid white.
   - In `v6-fx-clash-final-crop.png`, the blue army is centered-left while the red horde is right-offset (because `CLOSE_SPEED = 60` takes ~1 s to align), leaving half the blue army staring at empty road during a 1.6 s clash. Bump `CLOSE_SPEED` to `110–130` so clashing armies slam face-to-face fast!
   - In `v6-fx-breakthrough-final-crop.png`, two adjacent enemy group badges overlap (`[stick][stick]37`).

5. **Wins worth keeping:** The 5 route biome themes (`v6-fix-theme-*.png`, especially AMBUSH dusk and BOUNTY twilight — only ARMORY is a bit close to SAFE and could use cooler steel-gray road tint), the compact top-left/top-right route chips (`AMBUSH`, `NEXT: RICH`), the Clash Meter + `+2 JOIN THE FIGHT` line (`v6-hud-merge.png`), and the fixed v5 Flip-Gate `next ÷2` sub-label + red timer bar (`v6-fx-breakthrough-final.png`) all look sharp!

---

## 4. Balance Analysis (Ladder: `11.5` with routes / `9.3` without / `1.5` idle / `1.17` random-gate)

- **Great news:** Engagement duration (`max 338`, `p90 ~98`) completely killed the 45-second stalemate, `idle` (`1.5`) and `random-gate` (`1.17`) die right on target, and route selection adds a meaningful **`+2.2` waves** (`9.3 → 11.5`).
- **Over-correction problem:** A scripted bot **without route choice** already averages **`9.3` waves**, and with route choice averages **`11.5` waves**, while p90 clashes end in just **`1.6 s`** (`98` ticks) — barely enough time to feel the road stop and battle it out.
- **Why it swung too easy:** Four player-favoring changes stacked simultaneously:
  1. **`CLASH_ALLY = 30` vs `KIND_CLASH[GRUNT] = 10`** (3:1 damage edge per soldier — double the `15` recommended in the design review!). Even at wave 12 (`H_e = 63`), allies still win equal-count clashes by `1.43×` (`0.30/63 > 0.10/30`), and FRENZY (`45`) melts hordes in < 1 second.
  2. **`HP_GROWTH_PCT` dropped `15 → 10`** AND **`ARMY_BUDGET_WAVES` capped at `5`**.
  3. **Stacking free FRENZIES** from `AMBUSH` (`360` ticks) and `BOUNTY` (`240` ticks + `+33%` troops) + `ARMORY` `1800`-tick weapons.
- **Concrete re-tuning targets (adjust 2 knobs, re-run ladder):**
  - Lower **`CLASH_ALLY` from `30` → `20`** (`30` in FRENZY). That puts p90 clashes around `~150–210` ticks (`2.5–3.5 s` — punchy and tense, max still `< 500` ticks) and makes late-wave enemy hordes genuinely threatening when counts are close.
  - Bump **`HP_GROWTH_PCT` from `10` → `12`** (or `ARMY_BUDGET_WAVES` `5 → 7`). Aim for: `scripted` (no routes) `~6.5–7.5` waves, `scripted` (with routes) `~8.5–10` waves, and verify no single fork route is picked `> 45%` of the time when offered.

---

## Top 5 Most Valuable Changes Left (in Order)

1. **Fix the 4 sim bugs (`waves.gd`, `gates.gd`, `fire.gd`, `battle_state.gd`):**
   - Prevent fast wave clears from skipping forks (`waves.gd:11-22`).
   - Skip `Gates.update` / `Pickups.update` resolving while `state.clashing()` (`gates.gd:26`).
   - Handle `state.bounty_id` in `Gates._apply_panels` when the BOUNTY target dies to `sub`/`div`.
   - Guard `allies.hp[i] > 0` in `Fire._fire_allies` so Clash-killed allies stop firing posthumous bullets.

2. **Fix mixed-kind Boss checks & clash closing (`hud.gd`, `arena_view.gd`, `formation.gd`):**
   - Scan `soldiers.kind[i] == BattleRules.BOSS` in `hud.gd:2020` and `arena_view.gd:187` so Boss Bar & mood work accurately after merges.
   - Allow engaged `mixed` groups to keep closing (`formation.gd:56`) and raise `CLOSE_SPEED` `60 → 120` so clashing armies align face-to-face immediately.

3. **Clean up fork signs, 3-way thumb fairness, and HUD clash polish (`gate_view.gd`, `route_fork.gd`, `hud.gd`):**
   - Shorten fork hints to 2 crisp lines so `BOUNTY`/`RICH` never overflow boards and 3-way forks stay readable at 540×960.
   - Shorten/hide `_fork_divider_mesh` before it stabs through the army.
   - Map `RouteFork.route_index_at` across the army's clamped `[half_w, TRACK_W - half_w]` range so outer 3-way routes get a full 33% of thumb travel at `114+` allies (not 22 px).
   - Freeze last ratio (or snap-hide) on the Clash Bar after clash win instead of displaying `0 VS`, and give `route_hint` a dark outline + stop `HOLD THE LINE!` / `SPEED UP!` from covering forks and route banners.

4. **Re-tune Clash & late-wave difficulty (`rules.gd`, ladder verification):**
   - Drop `CLASH_ALLY` `30 → 20` and raise `HP_GROWTH_PCT` `10 → 12` (or `ARMY_BUDGET_WAVES` `5 → 7`) so clashes feel weighty (~2.5–3.5 s p90) and `scripted` lands around ~7 without routes / ~9–10 with routes.

5. **Optional polish: add "CENTER BREAK" (+25% clash push when aligned within `±800` of `host.x`) & cooler steel tint for ARMORY theme:**
   - Gives the player an active one-finger goal *inside* road-stopped clashes (align center vs sidestep gunner shells) and makes ARMORY visually distinct from SAFE.
