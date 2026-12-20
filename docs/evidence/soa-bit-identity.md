# Struct-of-arrays refactor: bit-identity evidence (ADR-0015)

Reference: commit 0ac9b37 (object soldiers), built in a clean worktree. Candidate: the SoA tree (Troops/Shots columns, converted by workers soa-formation, soa-melee, soa-fire, soa-gates, soa-views plus the orchestrator's state layer).

Tool: `game/dev/trace_hash.gd`. It steers toward the best gate, SHA-256 hashes every tick's events, and prints a state-hash checkpoint every 1000 ticks. Runs: seeds 1-5 × 12000 ticks (waves 14-16, gates, melee, fire) and the heavy scenario × 3000 ticks.

Result: `diff` of the two outputs is empty: all 63 checkpoints, 5 event-stream hashes, 6 final states identical.

```
TRACE seed=1 tick=12000 phase=running wave=16 allies=297 kills=4074 events=47590 events_sha=1e3a26a4e21b0dcb state=bd9eb3dee9f3a5d2
TRACE seed=2 tick=12000 phase=running wave=15 allies=288 kills=3668 events=45729 events_sha=7871e74a50b6108b state=69672290b0ba16fc
TRACE seed=3 tick=12000 phase=running wave=15 allies=261 kills=3393 events=37923 events_sha=307417af26b95b85 state=a282f505d868a215
TRACE seed=4 tick=12000 phase=running wave=14 allies=81 kills=2595 events=31468 events_sha=1886fda59eab8986 state=b9775faa48569f1e
TRACE seed=5 tick=12000 phase=running wave=16 allies=300 kills=3698 events=44499 events_sha=24402c32e006e6a6 state=332d3f4e6b3e29e5
TRACE seed=1 tick=3000 phase=running wave=2 allies=300 kills=2932 events=26828 events_sha=009a5d2c14147c8c state=7338485aab7bbaf9
```

Also at the SoA tree: `env -u LLMC_API_KEY make check` exit 0: GD 92/92, pytest 151, all 9 battle scenario final hashes equal the pre-refactor values (alive_cap c40a8208264a … zero_defeat 6f108a39d513), replays identical, web smoke passed.

Speed (native, heavy scenario, 1500 ticks): 2.425 → 1.342 ms per tick (1.8×). Fire 1.310 → 0.846, move_soldiers 0.360 → 0.173, assign_slots 0.302 → 0.159, remove_dead 0.386 → 0.102.
