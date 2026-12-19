# ADR-0006: Harness bridge is an in-game loopback JSON-lines server, not an MCP

- Status: Accepted (2026-12-19)
- Date: 2026-12-19
- Owner / reviewers: orchestrator; independent read-only Claude reviewer (2026-12-19)
- Related: `docs/contracts/poc.md` (protocol v1), docs/research.md (MCP candidates), ADR-0002
- Implementation verification: Verified, see [M0 test report](../evidence/m0-test-report.md)

## Context and problem

The Python harness must reset with a seed and fixture, step exact ticks, inject input through the same path a finger uses, read player-visible observations and privileged state, and take screenshots, natively and headless, with several isolated instances in parallel. AGENTS.md asks to compare the MCP candidates, and failing that to use the Godot CLI plus a simple adapter.

## Options considered

- A Godot MCP server (OREBRON, Satellite of Love, Stagehand): built for an LLM client, not a Python test runner. Exact stepping, touch and editor-less use are each covered by a different candidate and none is verified on 4.7.2. It is also a third-party addon inside the game.
- stdin/stdout to a SceneTree script: no port, but blocking reads stall rendering, so no screenshots.
- A dev-only autoload that listens on `127.0.0.1:<port>`, one client, token-gated `hello`, newline JSON. It is enabled only by user args, and in harness mode the sim ticks only on `step`.

## Decision and rationale

Choose the loopback server as the baseline bridge (protocol v1 in the contract). It gives exact ticks, a real input path (`Input.parse_input_event`), works in both `--headless` and rendered runs, and gives each worker its own port, token and `--user-data-dir` for isolation. The MCP comparison is still owed per AGENTS.md. It runs as a separate time-boxed evaluation and can only add a tool on top of this baseline, never replace the deterministic path.

## Consequences and risks

- A debug port exists in dev builds. Mitigations: loopback bind only; per-run random token passed by environment (not argv); 2 s hello timeout; 64 KiB line cap; screenshots only inside the run's artifact dir; the release export excludes `dev/`.
- We own ~200 lines of bridge code and its tests.
- Rendered-mode screenshots need a display. Xvfb or the host Wayland session must be validated.

## Verification and acceptance criteria

- [x] Python adapter drives a headless instance (hello/reset/step/observe/get_state/quit); ticks 0 → `bad_request`, unknown cmd → `unsupported`, wrong token closes (bridge smoke + `harness/tests/test_godot_native.py`).
- [x] Identical state hashes on repeat: `make replay-check` (3 seeds × 212 steps identical), `make scenarios` (`--repeat 2`).
- [x] Rendered run (Xvfb, llvmpipe) screenshots match recorded `player_x` within 1 px (independent review: docs/evidence/visual-review.md).
- [x] Without harness args no listening socket (`ss -ltnp` for the Godot pid empty). The bridge loads through `boot/dev_loader.gd` only with args and only if `dev/` exists; the release pck has 0 hits for `harness_server`.
- [x] MCP comparison recorded: [docs/evidence/mcp-bakeoff.md](../evidence/mcp-bakeoff.md). OREBRON@ff65bf1 fails to connect on 4.7.2 without a shim; Stagehand@a7c8a7a passes screenshot/touch/isolation but has no exact step; Satellite needs the editor. No MCP adopted for Milestone 0.

## Independent review (2026-12-19)

A read-only reviewer found no blocker and six should-fix issues, each with a reproduction: the bridge stopped accepting clients after the first disconnect (no `poll()`), an idle client blocked everyone, the pre-hello buffer was unbounded (256 MB grew memory to 383 MB), the token was visible in `ps`, screenshot paths accepted `res://`, `user://` and `/etc`, and fallback-only `decision-raw` runs and timeouts were not labelled as failures. All were fixed with tests in cc55944 and c7a5062; the canonical-state gap (remaining fixture spawns not hashed) in 6b7fb35. Verified: the same 89 harness tests pass twice in a row, including real-Godot reconnect, idle-timeout, oversize-line and `/proc/<pid>/cmdline` checks.
