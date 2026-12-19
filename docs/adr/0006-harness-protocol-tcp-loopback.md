# ADR-0006: Harness bridge is an in-game loopback JSON-lines server, not an MCP

- Status: Proposed
- Date: 2026-12-19
- Owner / reviewers: orchestrator; independent reviewer before Accepted
- Related: `docs/contracts/poc.md` (protocol v1), docs/research.md (MCP candidates), ADR-0002
- Implementation verification: Not started

## Context and problem

The Python harness must reset with a seed and fixture, step exact ticks, inject input through the same path a finger uses, read player-visible observations and privileged state, and take screenshots, natively and headless, with several isolated instances in parallel. AGENTS.md asks to compare the MCP candidates, and failing that to use the Godot CLI plus a simple adapter.

## Options considered

- A Godot MCP server (OREBRON, Satellite of Love, Stagehand): built for an LLM client, not a Python test runner. Exact stepping, touch and editor-less use are each covered by a different candidate and none is verified on 4.7.2. It is also a third-party addon inside the game.
- stdin/stdout to a SceneTree script: no port, but blocking reads stall rendering, so no screenshots.
- A dev-only autoload that listens on `127.0.0.1:<port>`, one client, token-gated `hello`, newline JSON. It is enabled only by user args, and in harness mode the sim ticks only on `step`.

## Decision and rationale

Choose the loopback server as the baseline bridge (protocol v1 in the contract). It gives exact ticks, a real input path (`Input.parse_input_event`), works in both `--headless` and rendered runs, and gives each worker its own port, token and `--user-data-dir` for isolation. The MCP comparison is still owed per AGENTS.md. It runs as a separate time-boxed evaluation and can only add a tool on top of this baseline, never replace the deterministic path.

## Consequences and risks

- A debug port exists in dev builds. Mitigations: loopback bind only, random per-run token, disabled unless both args are given, and the release export excludes `dev/` (to verify in the web export task).
- We own ~200 lines of bridge code and its tests.
- Rendered-mode screenshots need a display. Xvfb or the host Wayland session must be validated.

## Verification and acceptance criteria

- [ ] Python adapter drives a headless instance: hello, reset, step, observe, get_state, quit, with bad token, out-of-range ticks and an unknown cmd rejected.
- [ ] The same seed and action trace gives identical state hashes on repeated runs.
- [ ] Rendered run gives a nonblank screenshot showing the player at the observed x.
- [ ] Without harness args, no port opens (checked with `ss -ltn`).
- [x] MCP comparison recorded: [docs/evidence/mcp-bakeoff.md](../evidence/mcp-bakeoff.md). OREBRON@ff65bf1 fails to connect on 4.7.2 without a shim; Stagehand@a7c8a7a passes screenshot/touch/isolation but has no exact step; Satellite needs the editor. No MCP adopted for Milestone 0.
