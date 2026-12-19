# Milestone 0 test report

Date: 2026-12-19. Host: shared Linux x86_64 (Arch), 8 cores, 15 GB RAM, load average 11-38 from other projects during the runs. No display; rendered runs use Xvfb (xorg-server-xvfb 21.1.26, Mesa 26.3.1 llvmpipe).

Versions: Godot 4.7.2.stable.official.ed1daf0bf (SHA-512 verified, ADR-0004), web templates `web_nothreads_*` 4.7.2, uv 0.13.10, harness Python 3.13.16, pytest 9.2.0, Playwright 1.66.1 (Chromium). Repository object format is SHA-256, so `git_sha` values in run summaries are 64 hex.

Everything below was run by the orchestrator at the commits named. Raw run outputs live in the git-ignored `artifacts/` and are reproducible with the commands shown.

## Milestone 0 gates

| Gate | Result | Evidence |
|---|---|---|
| Clean import, no blocking errors | PASS | `make import`: 0 error lines (61f26a6). |
| Native process launches and stops reliably | PASS | 89 harness tests incl. real-Godot launches, reconnect, idle timeout, oversize line, crash/timeout paths (`make test-py`, twice in a row). Every runner/scenario/replay run below launches and closes its own process group. |
| Nonblank screenshot, known position/score observable | PASS | Rendered run `runner --policy scripted --seeds 4 --rendered --screenshot-every-decisions 15`; independent review (docs/evidence/visual-review.md): drawn figure x matched recorded `player_x` within 1 px in 3 of 3 shots, score labels matched. |
| Real input moves stickman; bounds respected; score changes exactly once | PASS | Actions go through `Input.parse_input_event` → `InputController` (the touch path). `poc_bounds` (clamp at 0.0 and 1.0, release holds), `poc_collect` (exactly one `collect`, score 1), `poc_miss`; GDScript `test_catch`, `test_catch_radius_edge`, `test_movement`. |
| Restart resets tick, score and inputs | PASS | `poc_restart` (reset → tick 0, score 0, target -1, player 0.5, then hash equals the first run's), `test_main_scene_and_restart` (RestartButton → tick 0, score 0, target -1, seed 2), web test taps Restart (score 0, figure centered). |
| Same seed/actions reproduce canonical checkpoints | PASS | `make scenarios` (`--repeat 2`, identical hash sequences); `harness.replay` of the 20-seed scripted run at a8afe22: 20/20 seeds, 212 steps each, identical; pinned values in `test_poc_world.gd` (xorshift32(1) first five values recomputed independently in Python; reset(42)+schedule hash `428fcc2d…3b80`). |
| Intentional regression detected with evidence and exit status | PASS | Two planted bugs in an isolated worktree. `CATCH_RADIUS := 500`: `make test-gd` exit 2, `FAIL test_poc_world.gd:test_catch_radius_edge … expected 1, got 0`. `score += 2`: `harness.scenario` exit 1, `FAIL poc_collect … field score expected 1 actual 2`. Both pass again after the revert. Also: the runner itself was caught passing a test that errored, and fixed (78ab81e). |
| Mobile-sized web build boots, touch drag, restart, no crash | PASS (Chromium) | `make test-web`: single-threaded export (console: `Emscripten 4.0.20, single-threaded`), 390×844 @3x mobile context, CDP `Input.dispatchTouchEvent` drags move the figure left then right, a coin is caught (score label changes), Restart tap resets; no console errors or page errors. WebKit SKIPPED: host lacks system libraries (`playwright install-deps` needs sudo). Real phone: not tested. 5 of 5 consecutive passes at load avg 22-25 after the flake fix (61f26a6). |
| No model endpoint or debug bridge needed for public play; test infra excluded | PASS | `env -u LLMC_API_KEY make check` exit 0 (61f26a6). Release pck: 0 hits for `harness_server`, `run_tests`, test files; `dev_loader` ships but only loads `dev/` when present. Without harness args no listening socket (`ss -ltnp`). |
| Reproducible setup, commands and evidence committed | PASS | `make setup` / `make check` / `make policies` (README Quick start); this report. |
| POTETO (pstack) skills verified; swarm workflow with isolated ownership | PASS | ADR-0003, docs/evidence/swarm-log.md (14 dispatches, disjoint file ownership per contract table, Mistral 9 / Qwen 4 / Glimmer 1). |
| Significant choices recorded in ADRs with evidence | PASS | ADR-0003…0007, each with verification boxes linked here. |

## Policy comparison (agent loop)

Seeds 1-20, 10 coins per seed (200 coins per row), native headless, exact stepping, one decision per 6 ticks. "Commit" is the code at launch (the two long live runs' `summary.json` `git_sha` shows the HEAD at the end, a runner bug fixed in 65dde69; launch commits are from the run logs).

| Policy | Commit | Caught / 200 | Catch rate | Fallback decisions | Notes |
|---|---|---|---|---|---|
| random | a8afe22 | 35 | 0.175 | n/a | Same result at 157acbd, so deterministic across those builds. |
| scripted (moves under the coin) | a8afe22 | 200 | 1.000 | n/a | Replay of all 20 seeds identical. |
| decision, guided prompt, live model | 45261d0 | 200 | 1.000 | 0 of 4240 | 4241 calls, 1 transient failure recovered by the retry. `model_unavailable` on 0 seeds. |
| decision-raw (no verdicts, no `track`), live model | c7a5062 | 184 | 0.920 | 0 of 4240 | 4240 calls, 0 failures. 19 of 20 seeds caught 9 or 10 coins (seed 3 caught 8). |
| decision, model unreachable (`SYSTEMONE_URL` → closed port) | a8afe22 | 200 | 1.000 | 4240 of 4240 | All 20 seeds flagged `model_unavailable`; `model_catch_rate` null. This is the scripted fallback, not a model result. |

How to read it. The guided prompt offers a `track` option and labels every option "would catch / would miss", so its 1.000 mostly measures that the model follows labels; it equals the scripted baseline by design (ADR-0007). The raw ablation measures the model's own reasoning from positions and arrival times: 0.920 against 0.175 for random. Most misses have one cause: in 13 of the 16 the model chose `stay` with the coin 616-670 units away, just outside the 600-unit radius, because the prompt prints positions to 2 decimals (for example player 0.716 shows as "0.72" and coin 0.7826 as "0.78"), so the gap reads as within 0.06. The other 3 were a lane choice (`far_left` = 0.10) for coins at 0.17-0.19. Follow-up: give 3 decimals or the explicit distance in the raw prompt.

Decision latency, measured separately with nothing else of ours on the endpoint (commit 65dde69, seeds 21-23, 636 calls, 0 failures): p50 277 ms, p75 288 ms, p90 1361 ms, p95 2350 ms, max 6266 ms; 83% of calls take 236-300 ms and 17% take over 1 s, which looks like queueing on the shared collective. The two 20-seed runs saw the same shape (p50 284 / 254 ms, p95 2402 / 2384 ms). Exact stepping hides latency in the native harness; real-time browser play at 10 decisions per second would not keep up.

Reproduce: `make policies` (all three, needs `LLMC_API_KEY`), or `uv run --project harness python -m harness.runner --policy decision-raw --seeds 1-20 --out artifacts/runs/<name>`.

## Independent review

A read-only reviewer (Claude) audited the bridge, determinism, test integrity and labelling at 5c821f5: no blocker, six should-fix findings, all fixed with tests (cc55944, c7a5062, 6b7fb35); details in ADR-0006. Muse Glimmer reviewed the screenshots (docs/evidence/visual-review.md); its one finding was fixed (03c7dd7).

## Known limitations

- WebKit and a real phone are untested; Chromium mobile emulation only.
- Web input timing is real-time (wall clock), unlike the exact-step native harness; the web test's catch check needed a structural fix for host load.
- Determinism is proven on this pinned build and host only (ADR-0002); no cross-platform claim.
- Decision-model latency was measured on a shared collective endpoint and host; see the note under the policy table.
- The MCP bridges were evaluated but none adopted (docs/evidence/mcp-bakeoff.md).
