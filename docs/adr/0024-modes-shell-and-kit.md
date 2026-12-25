# ADR-0024: Several game modes behind one shell, on a shared kit

- Status: Proposed (2026-12-25)
- Date: 2026-12-25
- Owner / reviewers: Claude Code orchestrator; owner reviews
- Related: [design panel](../evidence/design-panel-2026-12-25/README.md), [modes contract](../contracts/modes.md), [ADR-0002](0002-web-game-and-simulation-boundary.md), [ADR-0003](0003-pstack-vendoring-and-swarm.md), [ADR-0009](0009-3d-presentation.md)
- Supersedes / superseded by: narrows the "one runner" assumption in docs/game-design.md; supersedes nothing accepted
- Implementation verification: pending (see the checklist)

## Context and problem

The owner played the v7 runner and called it "a little bit boring" (2026-12-25, speech). The new direction, in the owner's words: be inventive, "I'm not attached to any part of this", design out the UI, "walk across these different paths", and three tastes: Pikmin, tower defense, and red-versus-blue lane shooters. "We can take this several different directions."

The runner has one verb (slide), no destination, and a 2,496-line HUD on top of it. A design panel of eight blind pitches and three judges ([evidence](../evidence/design-panel-2026-12-25/README.md)) agreed on the diagnosis and warned about the cure: several half-built modes that each rebuild the same missing foundations.

## Options considered

- **Repair the runner only** (the fun-doctor pitch). Cheapest. Still the straight road the owner is bored of.
- **One new game** (the unifier pitch alone). Coherent, but a single bet on an untested thumb control, and it ignores "several directions".
- **Several modes, each a separate project.** Maximum freedom; every mode pays again for crowd rendering, HUD, menus and audio.
- **Several modes behind one shell, on a shared kit** (chosen).

## Decision and rationale

1. **A shell and mode select.** The main scene becomes a title and mode-select screen. Each mode is a standalone scene under `game/modes/<id>/` with one small API ([contract](../contracts/modes.md)). `?mode=<id>` (web) and `--mode=<id>` (native) open a mode directly, so the existing harness, web smoke and perf runs keep working against the runner.
2. **A shared kit** under `game/kit/`: `RoadGraph` (integer road network), `StickCrowd` (generic MultiMesh stick renderer), `RoadView` (ribbon roads and a diorama), a UI kit (tokens, widgets, run HUD, result card), procedural audio, and navigation/profile helpers. Modes may not grow private copies of these.
3. **Three new modes**, chosen for distinct feelings on shared parts:
   - **Roadknot Rally** (`knot`): lead a conga line around a knot of roads; every stick follows, is planted as a tower, or hauls loot; red walks the same roads through the same gates. Path-walking, Pikmin and tower defense as one system.
   - **Switchback Hunt** (`trek`): march up a forked trail while a red hunter column follows and inherits every gate you take.
   - **Tug of Gates** (`tug`): three lanes, red against blue, a gate at the middle of each.
   - The runner stays as **Blitz Road** (`classic`), unchanged in rules.
4. **Laws for every new mode** (from the panel): a destination with a printed price; fixed enemy budgets per seed (no scaling with the player's army); every gate a trade for both teams; one finger; a result card that names the cause of a loss.
5. **Heritage kept:** integer fixed-tick simulation separate from the view (ADR-0002), arithmetic gates that affect both teams, visible individual losses, no runtime AI or network. "Shoot the gate to flip it" stays rejected.
6. **Heritage changed, by owner direction:** "enemies march toward the player from above" and "one runner" no longer bind new modes. Planting sticks as towers is unit placement inside a run, not the base-building meta the roadmap excludes; that exclusion stands.
7. **One bundled font:** Fredoka (SIL OFL 1.1, `game/kit/ui/fonts/`), the first imported asset. Everything else stays procedural.
8. **Swarm for this work:** this session runs in a cloud container where the pi worker fleet of ADR-0003 is not installed. Workers are Claude subagents dispatched by the orchestrator through workflow scripts, each in its own git worktree and branch with pstack's `worker.md` as the first line of every brief. ADR-0003 stands for local sessions.

## Consequences and risks

- **Breadth before proof** (all three judges). No person has had a thumb on any new mode. Mitigation: every mode ships a headless bot sweep with win-rate bands and a screenshot review; steering uses the same `RoadGraph.pick_edge` everywhere so one fix reaches both road modes. A human playtest is still owed and is the first follow-up.
- The kit is new shared surface. A kit change can break three modes; kit tests run in `make test-gd`.
- The 2,496-line runner HUD is not ported to the kit. It gains only a way back to the menu.
- Web export size grows by the font (about 100 kB) and the new scripts.

## Verification and acceptance criteria

- [ ] `make test-gd` passes with kit and mode tests discovered from `game/kit/tests` and `game/modes/*/tests`.
- [ ] Existing battle scenarios and replays are bit-identical (no rule change to the runner).
- [ ] Each new mode: deterministic (same seed and commands give the same state hash twice), a bot sweep inside its bands, playable start to result with one pointer, screenshots reviewed at 540x960.
- [ ] Shell: title, mode select, deep links, back to menu from every mode; web export boots to the shell and each mode opens in mobile Chromium.
- [ ] Release export excludes `dev/` and `tests/` folders of the kit and of every mode.
