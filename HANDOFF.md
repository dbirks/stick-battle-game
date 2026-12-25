# Handoff: multi-mode build, paused 2026-12-25

**No new game mode is playable yet.** The game still boots into the old runner and plays as it did before. This branch adds the design for three new modes and unfinished parts of the code for them. Work was stopped partway through the first build round at the owner's request.

Branch: `claude/loving-darwin-oqacwv`. Everything is on it; there is no other branch to find. No pull request is open.

## What the owner asked for

The runner was "a little bit boring". Be inventive, nothing is sacred, design out the UI. They want to "walk across these different paths", and they like Pikmin, tower defense, and red-versus-blue straight-line shooters.

The plan: a title and mode-select screen, three new modes on shared code, and the old runner kept as "Blitz Road".

| Mode | Id | Idea | Spec |
|---|---|---|---|
| Roadknot Rally | `knot` | Lead a line of sticks around a knot of roads; plant them as towers, haul loot | [knot.md](docs/modes/knot.md) |
| Switchback Hunt | `trek` | March up forked trails while a red column follows and takes every gate you take | [trek.md](docs/modes/trek.md) |
| Tug of Gates | `tug` | Three lanes, red against blue, a gate in the middle of each | [tug.md](docs/modes/tug.md) |

## Read in this order

1. `AGENTS.md`
2. [docs/contracts/modes.md](docs/contracts/modes.md): folders, APIs, naming, commands. Binding.
3. The spec of the mode you are working on. Binding.
4. [docs/handoff/build-briefs.js](docs/handoff/build-briefs.js): the full task text for each part below. It is a record of the workflow script that was stopped. Read the `task:` and `owns:` text; ignore its worktree paths, which are gone.
5. [ADR-0024](docs/adr/0024-modes-shell-and-kit.md) (Proposed) for why, and the [design panel](docs/evidence/design-panel-2026-12-25/README.md) for the ideas behind it.

## State of each part

"Loads" means Godot parses the script. It does not mean the thing works or looks right. **Nobody has looked at any of the new visuals, and nobody has reviewed any of the seven in-progress parts.**

| Part | Exists | Missing |
|---|---|---|
| Road network `game/kit/sim/road_graph.gd` | **Done**, 6 tests pass | - |
| Test bridge `pointer` action | Code on both sides; 5 Python tests pass | Never run against a live game |
| Audio `game/kit/audio/` | `kit_audio.gd` (all clips and 3 music layers) and `dev_render.gd`. Clips were rendered to WAV and measured, never heard | Tests, README, someone listening to it |
| UI kit `game/kit/ui/` | Tokens, icons, 14 widgets, `ui_sheet.gd`, `ui_result_card.gd`, Fredoka fonts | **`UiRunHud`** (every mode needs it), briefing and pause screens, gallery scene, tests, README |
| Stick crowd `game/kit/view/stick_crowd*` | Renderer, mesh, shaders | Tests, README, any screenshot |
| World effects | Three `kit_fx_*.gdshader` files only | `kit_fx.gd` (`KitFx`) and `kit_badge3d.gd` (`KitBadge3D`) |
| Roads `game/kit/view/road_*` | `kit_camera.gd` and 8 shaders | **`road_view.gd`** (`RoadView`), gallery, tests, README |
| `knot` sim | `knot_rules.gd`, `knot_maps.gd` (3 maps) | State, world, combat, red AI, tests, bots |
| `trek` sim | `trek_rules.gd`, `trek_map_gen.gd` (**broken, see below**) | State, world, combat, pursuit, tests, bots |
| `tug` sim | `tug_rules.gd`, `tug_state.gd` | World, commander AI, gates, combat, tests, bots |
| Shell, `KitNav`, `KitModes`, `KitProfile` | Nothing | All of it, plus the MENU button in the runner |
| 3D view, touch input and scene for each mode | Nothing | All of it. This is what makes a mode playable, and it has no written brief beyond the contract and specs |

## Known problems

1. **The `trek` map generator never succeeds.** In the last probe 100 of 100 seeds fell back to the plain two-column ladder, taking about 0.54 s per map. The fallback has no rope bridges, watch rings or recruit patches in the sample seen. Cause not diagnosed. Start by printing what `TrekMapGen.validate()` returns for rejected maps; it returns the reason as a string.
2. **`game/kit/dev/crowd_gallery.gd` does not parse**, because it uses `KitFx` and `KitBadge3D`, which do not exist. It is dev-only, has no `.tscn`, and is not exported.
3. **Files may stop mid-thought.** The authors were interrupted. Read a file in full before building on it.
4. `game/kit/audio/dev_render.gd` is a dev tool that sits outside a `dev/` folder, so it ships in the web export. Harmless; move it to `game/kit/dev/`.
5. The browser smoke test must open the runner with `?mode=classic` once the shell becomes the main scene. Not needed until then.

## Checked at this commit

- `make test-gd`: 342 passed, 0 failed. Only 6 of those cover new code (the road network).
- `make export-web`: succeeds; test and dev folders are not in the package.
- `test_pointer_action.py`, `test_protocol_battle.py` and `test_smoke.py` pass.

Not run: the rest of `make test-py`, `make scenarios`, `make replay-check`, `make test-web`. The runner's rules were not edited, so no change is expected, but that is not proof.

## What to do next

Finish **one** mode end to end before starting another. All three design judges warned that several half-built modes is the likeliest way this fails. Tug of Gates is the suggested first one: the builder judge rated it the cheapest and safest, it has a fixed camera, and it does not need `RoadView`.

One task at a time. Each is done only when its check passes.

1. **Write `game/kit/view/kit_fx.gd` and `kit_badge3d.gd`**, then `crowd_gallery.tscn`. Brief: `kit-crowd`. Check: take a 540x960 screenshot of the gallery and look at it. Blue and red sticks must be readable at a glance.
2. **Write `game/kit/ui/ui_run_hud.gd`** with the briefing and pause sheets, and `ui_gallery`. Brief: `kit-ui`. Check: a screenshot of each gallery page with nothing clipped or overlapping, plus tests.
3. **Finish the `tug` simulation**: `tug_world.gd`, gates, combat, commander. Brief: `simStages`, `core`. Check: one test per numbered rule in the spec, and the same seed gives the same `state_hash()` twice.
4. **Bots and balance for `tug`**. Brief: `simStages`, `bots`. Check: the win-rate table in the spec. Change numbers in `tug_rules.gd`, not rules.
5. **Make `tug` playable**: `tug_mode.tscn`, the lane view, touch input, HUD and result card. Follow "Mode scene API" in the contract. Check: play a match from start to result with one pointer, and look at screenshots of the start, mid-match and result.
6. **Build the shell** and the runner's MENU button. Brief: `kit-ui`, stage `shell`. Check: `make test-gd`, `make export-web`, then `make test-web`.
7. **Stop and have the owner play it on a phone.** No person has tried any of this. Their reaction should decide what comes next.
8. Then `knot` (needs `road_view.gd` first), then `trek` (fix the map generator first).

## Commands

```bash
make setup
```

```bash
.tools/godot/4.7.2/godot --headless --path game --import
```

```bash
.tools/godot/4.7.2/godot --headless --path game -s res://tests/run_tests.gd -- --filter=test_road_graph
```

Run the import again whenever you add a `class_name`, or Godot will not find it. The screenshot command is in the contract under "Tools and commands".
