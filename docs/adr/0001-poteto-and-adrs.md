# ADR-0001: POTETO stack and durable architecture records

- Status: Accepted (owner-selected workflow; setup completed 2026-12-19, see ADR-0003)
- Date: 2026-12-19
- Owner: Project owner / coding agent swarm
- Implementation verification: Verified through Milestone 0 (ADR-0003, docs/evidence/swarm-log.md).

> Update 2026-12-19: the owner identified the stack as pstack ([cursor/plugins](https://github.com/cursor/plugins/tree/main/pstack)). It is vendored in `.agents/`. Install and swarm topology are recorded in [ADR-0003](0003-pstack-vendoring-and-swarm.md).

## Context

The long-term goal is to use this small game to develop a reusable agentic game-development workflow. The owner explicitly wants the POTETO stack (P-O-T-E-T-O, also referred to as Pystack) driving the development-agent swarm, and architecture decision records created as work proceeds.

## Options

- A purpose-built orchestration framework maintained in this project: flexible but unnecessary duplication and scope.
- Ad hoc uncoordinated agents: fast to begin but conflicts, opaque decisions and inconsistent verification.
- Owner-selected POTETO stack with a versioned ADR log and isolated task ownership.

## Decision

Use POTETO for design/task planning, agent swarm coordination, implementation, test/review workflow and integration once its skills are supplied. Maintain this ADR log incrementally. The owner specifically plans to set up the agent skills later; no specific package, repository, syntax or install procedure is asserted today. Keep the game, regression suite and model-independent test paths self-contained; POTETO is development coordination, not a shipped dependency.

## Consequences

Agents must read the supplied skills, respect task ownership and validation, write ADRs for significant choices, and surface missing configuration. Avoid silently selecting a different orchestration stack or inventing its syntax. Model-based fast playtest controllers are independent of the development swarm.

## Verification

Owner confirms exact POTETO skill source/configuration. Repository contains approved skills and instructions; the first milestone is assigned and reviewed through that workflow. ADRs link design rationale and actual test evidence. The public game runs with all development/model services offline. None of these implementation checks have run yet.
