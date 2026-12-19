# Milestone 0 swarm log (ADR-0003 evidence)

Orchestrator: Claude Code running pstack `/pstack:poteto-mode` (multi-phase plan, then autonomous run). Workers: pi through `pi-orch`, launched by `tools/pi-worker` (`pi --no-skills`), each with a brief plus the shared rules (pstack `worker.md`, project rules). Workers never ran git. The orchestrator reviewed every diff, re-ran each worker's checks, and committed one verified unit at a time. Shared contract: [docs/contracts/poc.md](../contracts/poc.md), whose ownership table gave each worker a disjoint file set.

## Dispatches (2026-12-19, local time)

| Wave | Task | Model (`collective/david-birks/…:high`) | Result | Commit |
|---|---|---|---|---|
| 1 | sim: PocWorld + 11 tests | qwen4-35b-a3b | done | 9d954fc |
| 1 | scene: InputController, main scene, UI | mistral-5-nano-95b-a7b | done; orchestrator fixed the test runner it exposed | 78ab81e |
| 1 | bridge: loopback harness server | mistral-5-nano-95b-a7b | done | f8a9527 |
| 1 | adapter: protocol v1 client + fake server | mistral-5-nano-95b-a7b | done | dbe9b43 |
| 1 | policies: random, scripted, decision | qwen4-35b-a3b | done | 0e28e33 |
| 1 | mcp-eval: MCP bake-off | mistral-5-nano-95b-a7b | done | 9b98137 |
| 2 | runner + replay | mistral-5-nano-95b-a7b | done | 45261d0 |
| 2 | web export + mobile touch test | mistral-5-nano-95b-a7b | blocked on orchestrator-owned `project.godot` (ETC2/ASTC); orchestrator fixed and verified | 157acbd |
| 2 | scenario runner + fixtures | qwen4-35b-a3b | done | 5719fd6 |
| 2 | visual review of screenshots | muse-glimmer-1-5-30b | done; found a misleading duplicate screenshot, fixed | 03c7dd7 |
| 3 | decision-raw ablation | mistral-5-nano-95b-a7b | done | 1c716d8 |

Mix: Mistral Nano 7 of 11 (64%), Qwen 4 3 of 11 (27%), Muse Glimmer 1 of 11 (9%), matching ADR-0003's target. Peak concurrency was 6 workers, on a shared 8-core host whose load average reached 38 from other projects.

## What the orchestrator did itself, and why

- Contract, shared Python types (`harness/protocol.py`), project skeleton, test runner, Makefile, ADRs: pivotal glue that every worker imports.
- Runner hardening (commit 78ab81e): tests ran in `_init` with no live tree, and a runtime script error left a test passing. Found while reviewing the scene worker's workaround.
- `boot/dev_loader.gd`: release exports must exclude `dev/`, which a static autoload would break.
- Two one-line fixes after review: a headless viewport note, and the web test's duplicate `catch.png`.

## Lessons

- The workers' NOTES were the most valuable part of their reports: the sim worker corrected an off-by-one in the brief; the scene worker surfaced the runner flaw; the web worker refused to weaken a preset to pass.
- Never trust a report alone. Each worker's checks were re-run here; one claim ("real Godot test ran") looked impossible and turned out true because another worker's files had already landed.
- `--no-skills` kept the small models' prompts to the brief. None of them needed pstack skills.
