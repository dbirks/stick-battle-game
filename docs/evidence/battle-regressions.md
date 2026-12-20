# Battle planted-regression evidence

Date: 2026-12-20. Godot 4.7.2-stable, Linux. Each plant was applied in an isolated git worktree at the stated commit (never in the main tree), then `make test-gd` and `make scenarios` were run. Make exits 2 when a recipe fails. Script: the orchestrator's scratch `plant.sh`; the plants are reproduced exactly below.

| Plant | Change | `make test-gd` | `make scenarios` |
|---|---|---|---|
| gate applied twice | `gates.gd`: `strip.ally_crossed = true` replaced by `pass` | exit 2 | exit 2 |
| negative count | `gates.gd`: `maxi(0, count - n)` replaced by `count - n` | exit 2 | exit 2 |
| duplicate kill | `battle_state.gd`: enemy `kill` emitted twice in `remove_dead` | exit 0 at 6ca8ec0; exit 2 at 09bc7c5 (`test_every_death_emits_exactly_one_kill`) | exit 2 |

Control run (no plant) at the same commit: both exit 0.

Two checks were added because a plant got through:
- negative count passed the scenarios at first (array sizes cannot go negative). The scenario invariant now re-derives every gate result from the contract math (commit 4874218).
- duplicate kill passed `make test-gd`. `test_every_death_emits_exactly_one_kill` now fails on it: "no soldier dies twice: expected 0, got 42" and "kills equals enemy kill events: expected 42, got 84". It passes on the real code (5/5 in `--filter=battle_world`).

## Output at 6ca8ec0

```
HEAD 6ca8ec0f2f64
=== CONTROL (no plant)
make test-gd exit=0
make scenarios exit=0
=== PLANT gate-twice (game/simulation/battle/gates.gd)
 1 file changed, 1 insertion(+), 1 deletion(-)
make test-gd exit=2
FAIL test_gates.gd:test_ally_multiply_crosses_once expected true: ally crossing marked
FAIL test_gates.gd:test_ally_multiply_crosses_once no repeated ally gate: expected 20, got 300
FAIL test_gates.gd:test_ally_multiply_crosses_once no repeated gate event: expected 1, got 9
make scenarios exit=2
FAIL battle_cap: step 1 expect: event gate count 101 != expected 1
FAIL battle_gate_add: step 2 expect: allies 300 != expected 17
=== PLANT negative-count (game/simulation/battle/gates.gd)
 1 file changed, 1 insertion(+), 1 deletion(-)
make test-gd exit=2
FAIL test_formation.gd:test_slot_order_invariant_holds_in_play engine/script error: Out of bounds get index '-1' (on base: 'Array[BSoldier]') (res://simulation/battle/gates.gd:92) 
FAIL test_gates.gd:test_apply_op_math sub floor: expected 0, got -3
FAIL test_gates.gd:test_zero_counts_destroy_or_defeat engine/script error: Out of bounds get index '-1' (on base: 'Array[BSoldier]') (res://simulation/battle/gates.gd:92) 
make scenarios exit=2
FAIL battle_zero_defeat: step 2 invariant: gate (6, 0, -1) -10: 5 -> -5, contract says 0
FAIL battle_zero_defeat: step 2 invariant: gate (6, 0, -1) -10: 5 -> -5, contract says 0
=== PLANT duplicate-kill (game/simulation/battle/battle_state.gd)
 1 file changed, 1 insertion(+)
make test-gd exit=0
RESULT passed=83 failed=0
make scenarios exit=2
FAIL battle_melee: step 0 expect: event kill count 66 != expected 33
FAIL battle_melee: step 0 expect: event kill count 66 != expected 33
worktree clean after plants
```

## Final run at 09bc7c5

All three plants make both `make test-gd` and `make scenarios` exit 2; the control exits 0.

```
HEAD 09bc7c587dfd
=== CONTROL (no plant)
make test-gd exit=0
make scenarios exit=0
=== PLANT gate-twice (game/simulation/battle/gates.gd)
 1 file changed, 1 insertion(+), 1 deletion(-)
make test-gd exit=2
FAIL test_gates.gd:test_ally_multiply_crosses_once expected true: ally crossing marked
FAIL test_gates.gd:test_ally_multiply_crosses_once no repeated ally gate: expected 20, got 300
FAIL test_gates.gd:test_ally_multiply_crosses_once no repeated gate event: expected 1, got 9
make scenarios exit=2
FAIL battle_cap: step 1 expect: event gate count 101 != expected 1
FAIL battle_gate_add: step 2 expect: allies 300 != expected 17
=== PLANT negative-count (game/simulation/battle/gates.gd)
 1 file changed, 1 insertion(+), 1 deletion(-)
make test-gd exit=2
FAIL test_battle_world.gd:test_allies_reach_a_gate_before_the_first_fight engine/script error: Out of bounds get index '-1' (on base: 'Array[BSoldier]') (res://simulation/battle/ga
FAIL test_gates.gd:test_apply_op_math sub floor: expected 0, got -3
FAIL test_gates.gd:test_zero_counts_destroy_or_defeat engine/script error: Out of bounds get index '-1' (on base: 'Array[BSoldier]') (res://simulation/battle/gates.gd:110) 
make scenarios exit=2
FAIL battle_zero_defeat: step 2 invariant: gate (6, 0, -1) -10: 5 -> -5, contract says 0
FAIL battle_zero_defeat: step 2 invariant: gate (6, 0, -1) -10: 5 -> -5, contract says 0
=== PLANT duplicate-kill (game/simulation/battle/battle_state.gd)
 1 file changed, 1 insertion(+)
make test-gd exit=2
FAIL test_battle_world.gd:test_every_death_emits_exactly_one_kill no soldier dies twice: expected 0, got 42
FAIL test_battle_world.gd:test_every_death_emits_exactly_one_kill kills equals enemy kill events: expected 42, got 84
RESULT passed=91 failed=1
make scenarios exit=2
FAIL battle_melee: step 0 expect: event kill count 66 != expected 33
FAIL battle_melee: step 0 expect: event kill count 66 != expected 33
worktree clean after plants
```
