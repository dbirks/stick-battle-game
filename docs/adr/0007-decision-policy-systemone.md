# ADR-0007: Decision policy over the LLM Collective System One endpoint

- Status: Proposed
- Date: 2026-12-19
- Owner / reviewers: orchestrator; owner
- Related: docs/architecture-and-harness.md (model adapter boundary), ADR-0006
- Implementation verification: Not started

## Context and problem

The owner hosts `nemotron-3-5-decision-8b` on the LLM Collective and wants the playtest agent loop built around it. Observed 2026-12-19: it only answers `POST /v1/systemone`. It takes text `state` and typed questions (`choice` with criteria, `noul`, `score`) and returns probabilities and a confidence (one probe: about 0.3 s, 408 input tokens). It takes no pixels. One probe preferred `+3` over `x2` for a 10-soldier squad, so it should not do arithmetic.

## Options considered

- Ask for a continuous `target_x`: the endpoint has no free-form output.
- Discretize: the harness renders player-visible state as text, offers a small set of named move options, and states each option's consequence (for example "reaches the landing point 12 ticks early"). The model picks one, and the harness maps it to a bounded action for a short chunk of ticks.
- Skip the model and use only heuristics: fails the owner's goal.

## Decision and rationale

Discretize. Policy interface: `decide(observation) -> Action`, with `Action` validated against the contract (`move` with `target_x` in [0,1], or `release`) and held for a fixed chunk (default 6 ticks, so 10 decisions per simulated second). Options are 5 lanes plus `stay`, each with precomputed reachability from player-visible values and public speed constants only. The endpoint URL, model id and key come from env (`LLMC_API_KEY`, optional `SYSTEMONE_URL`, `SYSTEMONE_MODEL`), never from Git. Timeouts are 3 s per call, with bounded retries and a circuit breaker. When the model is unavailable, the policy falls back to a declared deterministic fallback and the run is labelled `model_unavailable`, never counted as a model success. Each decision logs the request digest, probabilities, latency and chosen action.

## Consequences and risks

- Precomputed consequences put "intelligence" in the prompt. The baseline comparison (random, scripted-optimal, decision) shows how much the model adds.
- Real-time browser play at 10 Hz depends on latency. Native exact stepping hides it.
- The decision model's prompting is unproven. Prompt changes are versioned and logged.

## Verification and acceptance criteria

- [ ] Unit tests with a fake endpoint: option rendering, action validation, timeout leading to fallback and the label.
- [ ] With the endpoint down (bad URL), every test and the full POC scenario pass using the fallback.
- [ ] Live run: success rate (collectibles caught out of 10, over at least 20 seeds) for random, scripted and decision policies, plus decision latency p50/p95, in the committed test report.
