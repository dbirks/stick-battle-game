# ADR-0003: Vendor pstack in the repo and run a Claude Code orchestrator over local pi workers

- Status: Accepted (2026-12-19; exercised through Milestone 0)
- Date: 2026-12-19
- Owner / reviewers: Claude Code orchestrator; owner reviews
- Related: [ADR-0001](0001-poteto-and-adrs.md), [.agents/VENDORED.md](../../.agents/VENDORED.md), pi-orch skill (`~/.agents/skills/pi-orch`, user-level, not in this repo)
- Supersedes / superseded by: none. Resolves the "setup pending" part of ADR-0001.
- Implementation verification: Verified, see [swarm log](../evidence/swarm-log.md) and [M0 test report](../evidence/m0-test-report.md)

## Context and problem

ADR-0001 requires the "POTETO stack" but left its source open. The owner identified it as **pstack**, Lauren Tan's (@poteto) skill library in [cursor/plugins](https://github.com/cursor/plugins/tree/main/pstack), MIT, v0.15.51. Two questions follow:

1. How to install it so Claude Code (orchestrator) and pi (workers) both find the skills.
2. pstack assumes its subagents are frontier models spawned with Cursor's `Task` (Claude Code's `Agent`). The owner wants the code written by a fleet of local models driven through the **pi** harness: 4-5 × Mistral 5 Nano, 2-3 × Qwen 4, 1 × Muse Glimmer. pstack does not cover that fleet.

## Options considered

- **`/plugin install pstack@cursor-plugins`** (user-level). Official, auto-updatable. But it lives outside the repo, so a pi worker or another clone can't see it, and the version isn't pinned with the code.
- **Vendor the generated `harness/pstack/claude-code/` tree into `.agents/`** with `.claude/skills` and `.claude/agents` symlinks. Pinned to a commit, visible to Claude Code and to any Agent Skills harness that reads `.agents/skills` (pi does). Costs about 7.6 MB and needs a manual refresh.
- **A third-party port (pi-pstack, pstack-claude, ...)**. Not the upstream the owner pointed to, and its drift is unreviewed.
- **For workers: Claude subagents only** (pstack default). Simplest, but ignores the owner's local-model fleet.
- **For workers: pi workers on local models, dispatched with the existing user-level `pi-orch` CLI** (tmux, one brief per worker, a fixed report block, `PIORCH_MODEL` set per dispatch).

## Decision and rationale

1. Vendor the upstream Claude Code tree unmodified into `.agents/` at commit `37a77f7`. Record source and commit in `.agents/VENDORED.md`. Project adaptations live in this ADR and in `AGENTS.md`, never as edits to vendored files.
2. Claude Code is the single orchestrator. It runs `poteto-mode` playbooks and owns design, contracts, briefs, review, ADRs, verification and commits. Workers never touch git (pi-orch rule).
3. pstack's code-writing roles (`swarm workers`, playbook code delegates) map to **pi-orch dispatches**. Review, judgment and design panels (`interrogate`, `arena`, final verification) may still use Claude `Agent` subagents, so a weak worker is never the only check on its own work.
4. Fleet mix (owner direction 2026-12-19: a mix, not fixed roles). The orchestrator picks per brief, weighted by share of dispatches:

| Share | Model (`collective/david-birks/...`) | Notes |
|---|---|---|
| Majority (~60%+) | `mistral-5-nano-95b-a7b` | Default for code generation. 1M context, image input, 3 s smoke |
| Second (~25-30%) | `qwen4-35b-a3b` | Text-only, 262k context, 13 s smoke. Good second opinion or retry arm |
| Occasional (~10%) | `muse-glimmer-1-5-30b` | Image input, 131k context. Used less often, e.g. screenshot review or a third arm |

Concurrency starts around `PIORCH_MAX=5` (owner allows more) and goes up or down based on machine load (8 cores, 15 GB) and collective latency, measured per wave. Each worker owns a disjoint file set; Godot instances get their own port, user-data dir and run directory (AGENTS.md testing rules).

## Consequences and risks

- pi loads all 60 vendored skill descriptions into every worker's prompt. On small models that costs context and may distract. Revisit trigger: workers invoking pstack skills unprompted or briefs drifting. Mitigation then: launch workers with skills disabled, or move the vendored tree so only Claude Code reads it.
- pstack's model-role rule (`~/.claude/rules/pstack-models.md`, written by `/pstack:setup-pstack`) is user-level and Claude-only. It does not describe the pi fleet. This ADR is the fleet's source of truth.
- Cursor-only steps (Bugbot, Automations, cloud agents) are skipped per `.agents/docs/harness/claude-code.md`.
- Local models are weaker than the pstack defaults. Briefs must be concrete and the orchestrator must review every diff. A failed worker is a policy failure, not evidence about the code.
- Refreshing pstack is manual. Re-copy the tree from a newer commit and update `VENDORED.md`.

## Verification and acceptance criteria

- [x] Vendored tree byte-identical to upstream `harness/pstack/claude-code/` at `37a77f7` (`diff -r`, empty apart from `VENDORED.md`).
- [x] `.claude/skills` lists 60 skills through the symlink.
- [x] Each fleet model answered a one-line `pi -p` prompt (2026-12-19: Mistral 3 s, Muse 3 s, Qwen 13 s).
- [x] Dispatch log shows the Mistral-majority mix: Mistral 9, Qwen 4, Glimmer 1 of 14 dispatches (64% / 29% / 7%) (docs/evidence/swarm-log.md).
- [x] Every fleet model completed at least one brief through pi-orch that was reviewed and committed (commits listed in the swarm log).
- [x] Workers run with `pi --no-skills` (`tools/pi-worker`) and get pstack's `worker.md` through the brief rules. No worker needed a pstack skill; small-model prompts stay on the brief.
