# ADR-0005: Minimal in-repo GDScript test runner for Milestone 0

- Status: Proposed
- Date: 2026-12-19
- Owner / reviewers: orchestrator
- Related: `game/tests/run_tests.gd`, `game/tests/gd_test.gd`, docs/research.md
- Implementation verification: In progress

## Context and problem

Milestone 0 needs GDScript unit tests with a reliable CLI exit status. docs/architecture-and-harness.md says to choose GUT or gdUnit4 after checking versions.

## Options considered

- GUT: mature, CLI documented. A vendored addon that must match Godot 4.7, plus extra surface for pi workers to learn.
- gdUnit4: rich assertions and mocking, larger addon, its own CLI wrapper.
- A ~50-line runner in the repo: `godot --headless -s res://tests/run_tests.gd` runs every `test_*` method of `res://tests/test_*.gd` (each extends `GdTest`) and exits 0 only when every test passed and at least one ran.

## Decision and rationale

Use the in-repo runner for Milestone 0. The tests needed now are pure simulation and input assertions, and the runner has no version coupling and nothing to install. The heavy end-to-end checks live in the Python harness (ADR-0006), not in GDScript. Revisit trigger: we need mocking, scene doubles, async waits or JUnit output, at which point adopt GUT or gdUnit4 in a superseding ADR.

## Consequences and risks

Few assertion helpers (`assert_true`, `assert_eq`). No async tests. A script that fails to load counts as a failure.

## Verification and acceptance criteria

- [x] Smoke test passes, exit 0. Deliberate failure prints `FAIL ...` and exits 1 (2026-12-19).
- [ ] Wave 1 simulation and input tests run under it.
