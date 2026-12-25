# Mode specs (ADR-0024)

Status 2026-12-25: design only. No mode is built yet.

| Mode | Id | Spec | Source pitch |
|---|---|---|---|
| Roadknot Rally | `knot` | [knot.md](knot.md) (written) | [unifier](../evidence/design-panel-2026-12-25/pitch-unifier.md) |
| Switchback Hunt | `trek` | [trek.md](trek.md) (written) | [paths](../evidence/design-panel-2026-12-25/pitch-paths.md) |
| Tug of Gates | `tug` | [tug.md](tug.md) (written) | [lane-war](../evidence/design-panel-2026-12-25/pitch-lane-war.md) |
| Blitz Road | `classic` | [battle contract](../contracts/battle.md) (the existing runner) | - |

Next steps, in order:

1. Done: all three specs are written.
2. Build the kit described in [the modes contract](../contracts/modes.md): `StickCrowd`, `KitFx`, `RoadView`, the UI kit, `KitAudio`, `KitNav` / `KitModes` / `KitProfile`, then the shell. Only `RoadGraph` and the Fredoka font exist today.
3. Build the three modes on the kit, each with its bot sweep and a screenshot review.
4. Add a generic pointer action to the harness bridge (it only knows `target_x` today) and point the web smoke at `?mode=classic`.
