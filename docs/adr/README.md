# Architecture decision records

Record consequential decisions incrementally as the POTETO-coordinated development swarm works. The goal is a durable, readable history that another agent or human can audit, not a bureaucratic checklist for every code edit.

## Workflow

1. Before a significant change, copy the template into the next available numbered file: NNNN-short-title.md. Coordinate ownership and independent review through POTETO once its skills are configured.
2. Start as Proposed. Establish constraints, alternatives, rationale, expected consequences and how the decision will be verified; distinguish user requirements from assumptions.
3. When a choice is approved, mark Accepted, link issue/task and relevant checks/commits. Record whether implementation and verification are still outstanding. Rejected choices stay documented when valuable. 
4. If a decision changes, write a new ADR and mark the earlier record Superseded, linking both. Do not silently rewrite accepted history.
5. Keep the index current. Link ADRs from affected docs and implementation tasks.

Record choices such as engine/version/renderer, deterministic simulation and tick semantics, shared gate behavior, test and MCP tools, harness protocol, model boundary, input/observation policies, storage/export and performance architecture. Routine bug fixes and obvious local implementation details do not require ADRs unless they change these commitments.

## Index

- [0001 – POTETO stack and durable architecture records](0001-poteto-and-adrs.md) — Accepted process requirement; source and install settled in 0003.
- [0002 – Godot, deterministic simulation and offline runtime](0002-web-game-and-simulation-boundary.md) — Accepted; verified by Milestone 0.
- [0003 – Vendor pstack and run a Claude Code orchestrator over local pi workers](0003-pstack-vendoring-and-swarm.md) — Accepted; exercised through Milestone 0.
- [0004 – Pin Godot 4.7.2-stable](0004-godot-4-7-2-pin.md) — Accepted; verified.
- [0005 – Minimal in-repo GDScript test runner](0005-in-repo-gdscript-test-runner.md) — Accepted; verified.
- [0006 – Loopback JSON-lines harness bridge](0006-harness-protocol-tcp-loopback.md) — Accepted; independently reviewed.
- [0007 – Decision policy over System One](0007-decision-policy-systemone.md) — Accepted; measured.
- [0008 – Web build as a static nginx image on GHCR](0008-container-image-ghcr.md) — Accepted; deployed on home-k8s.
- [0009 – 3D presentation over a ground-plane deterministic simulation](0009-3d-presentation.md) — Accepted.
- [0010 – Instanced procedural crowds with shader animation](0010-instanced-crowd-rendering.md) — Accepted.
- [0011 – Measure web performance in Chromium on the host GPU](0011-gpu-browser-perf-testing.md) — Accepted.
- [0012 – Nemotron chooses gates, once per strip](0012-battle-gate-chooser.md) — Accepted.
- [0013 – Cap the number of enemies alive at once](0013-alive-enemy-cap.md) — Accepted.
- [0014 – Gates apply per soldier](0014-per-soldier-gates.md) — Accepted.
- [0015 – Struct-of-arrays soldiers, army cap 1000](0015-soa-simulation.md) — Accepted.
- [0016 – Enemy types and weapon pickups as data](0016-enemy-types-and-weapons.md) — Accepted.
- [0017 – Only the front ranks fire](0017-front-ranks-fire.md) — Accepted.
- [0018 – View-only game-feel overhaul, opaque cel-rim shaders, and procedural PCM audio](0018-game-feel-polish-and-audio.md) — Accepted; verified at `8db5d7d`.
- [0019 – Faster pacing: per-game march speed and a tighter generated-wave schedule](0019-faster-pacing-march-speed.md) — Accepted.
- [0020 – Difficulty follows the wave and the player's army](0020-difficulty-follows-army.md) — Accepted.
- [0021 – Blitz rules: escalating pace, enemies that dodge and shoot, living gates, FRENZY](0021-blitz-rules.md) — Accepted.
- [0022 – Crossroads: clashes that stop the road, merged hordes, route forks](0022-crossroads-clash-forks.md) — Accepted.
- [0023 – Feel: stable crowd spots and branch roads](0023-feel-stable-crowd-branch-roads.md) — Accepted.
- [0024 – Several game modes behind one shell, on a shared kit](0024-modes-shell-and-kit.md) — Proposed; design and `RoadGraph` only.
- [ADR template](template.md).
