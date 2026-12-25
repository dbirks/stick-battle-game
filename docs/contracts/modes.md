# Modes, shell and kit contract (ADR-0024)

Shared contract for every worker on the multi-mode game. The orchestrator owns this file and the mode specs in `docs/modes/`. Workers read them and never edit them. If something is wrong or unclear, say so in your report and take the most literal reading.

## Layout

```
game/kit/sim/road_graph.gd        RoadGraph (exists, tested)
game/kit/view/                    StickCrowd, KitFx, RoadView (3D helpers)
game/kit/ui/                      UiTokens, widgets, UiRunHud, UiResultCard, fonts/
game/kit/audio/                   KitAudio (procedural sound)
game/kit/nav.gd, modes.gd, profile.gd   KitNav, KitModes, KitProfile
game/kit/tests/test_*.gd          kit tests
game/kit/dev/                     galleries and previews (not exported)
game/shell/                       title and mode select (main scene)
game/modes/<id>/<id>_mode.tscn    a mode's scene; root script <id>_mode.gd
game/modes/<id>/sim/              integer simulation, plus <id>_bots.gd (command-only bots; shipped so --auto works in any build)
game/modes/<id>/view/             3D view, HUD glue, input
game/modes/<id>/tests/test_<id>_*.gd
game/modes/<id>/dev/              batch sweeps, previews (not exported)
```

Mode ids: `classic` (Blitz Road, the existing runner at `res://scenes/battle.tscn`), `knot` (Roadknot Rally), `trek` (Switchback Hunt), `tug` (Tug of Gates). Every `class_name` a mode adds starts with its id in PascalCase (`KnotWorld`, `TrekHud`, `TugRules`); kit classes start with `Kit`, `Ui`, `Road` or `Stick`. Test files are named `test_<id>_*.gd` (`test_kit_*.gd` in the kit) so no two folders share a file name.

## Simulation rules (every mode)

- One authoritative simulation per mode in `sim/`. `RefCounted` classes only: no `Node`, no floats, no engine RNG or clock, nothing from `view/`. Randomness is `Xorshift32` (`game/simulation/xorshift32.gd`) seeded from the run seed. One tick is 1/60 s. Lengths are integers with 1000 units = 1 m.
- Never divide a negative integer; write formulas so dividends are non-negative.
- Soldiers in bulk are struct-of-arrays (`PackedInt32Array` columns) or aggregate counts. In hot loops copy a column to a typed local, work on the local, and assign it back (packed arrays are copy-on-write values).
- The world class (`<Id>World`) has exactly this surface:

```gdscript
func reset(seed: int, fixture: Dictionary = {}) -> void
func command(cmd: Dictionary) -> void        # the mode's whole action space; invalid commands are ignored
func step() -> Array[Dictionary]             # advances one tick; returns that tick's events {"type", "tick", ...}
func canonical() -> Dictionary               # every value that affects the future, JSON-safe, stable key order
func state_hash() -> String                  # sha256 of JSON.stringify(canonical(), "", true)
static func parse_fixture(value: Variant) -> Dictionary   # {"fixture": Dictionary} or {"error": String}
var state                                    # plain typed state object the view reads
```

- Commands set intent that persists until changed (for example a steering vector); `step()` consumes intent. Bots and the input layer both speak commands, so there is one action space.
- Same seed, fixture and command-per-tick sequence must give the same `state_hash()` on every run. Each mode has a test that plays 600+ ticks twice with scripted commands and compares hashes at several ticks.
- Fixed budgets: enemy strength comes from the seed, the map and the clock, never from the player's current army size.
- The sim fills the HUD's data: `func hud() -> Dictionary` on the world (or state) returns only player-visible integers and strings. The view never computes game numbers.
- Outcome: `state.phase` is `"running"`, `"won"` or `"lost"`. When it leaves `"running"`, `state.result` is a `RunResult` dictionary (see "UI kit").

## Mode scene API (`<id>_mode.gd`, root of `<id>_mode.tscn`)

```gdscript
var world                                    # the <Id>World
var harness_mode: bool = false               # true: no self-ticking, no intro; ticks only through advance_ticks
var seed: int = 1
func advance_ticks(n: int) -> Array[Dictionary]
func restart(new_seed: int = -1) -> void     # -1: seed + 1
func observation() -> Dictionary             # what the player can see, normalised 0..1 where it is a position
```

- The scene runs standalone (`godot --path game --scene res://modes/<id>/<id>_mode.tscn`) and from the shell.
- It steps the world once per `_physics_process` while playing (60 Hz) and refreshes views in `_process`, passing the events gathered since the last frame. Views never write game state.
- Input: one finger. The scene's `_unhandled_input` accepts `InputEventScreenTouch`/`InputEventScreenDrag` (index 0 only) and left mouse press/motion/release, and forwards viewport positions to the mode's input object (`<Id>Input`, a `RefCounted`: `pointer_down(pos)`, `pointer_move(pos)`, `pointer_up(pos)`), which turns gestures into world commands. Kit buttons are `Control`s and consume their own presses, so a press on a button never reaches the world. Keyboard is optional sugar, never required.
- Flow: the mode opens on a short briefing overlay (goal, danger, thumb hint; tap to start; skipped in `harness_mode`), plays, then shows the kit result card with RETRY and MENU. PAUSE is a kit icon button, top right. MENU calls `KitNav.open_menu(self)`.
- Start and retry are instant: no loading screen, no fade longer than 0.25 s.
- Cmdline user args (native, after `--`): `--seed=<n>`, `--auto` (the mode's built-in demo bot plays, for screenshots), `--shot=<abs png path>` with `--shot-ticks=<n>` (advance n ticks with exact stepping, render 3 frames, save, quit). On web `?seed=` works the same way. These let a worker take a reproducible screenshot with one command.

## Kit: RoadGraph (`game/kit/sim/road_graph.gd`, exists)

Nodes (`node_x`, `node_z`, `node_kind`), straight undirected edges (`edge_a`, `edge_b`, `edge_len`), `adj`. `build_tables(blocked)` then `dist`, `next_edge`, `route`, `dist_to_node`, `path_dist`, `first_node_toward`, `pick_edge(node, dir_x, dir_z, exclude_edge)` for thumb steering, `edge_point(edge, pos)`, `canonical()`. Read the file; it is short. Both road modes use it for every distance and steering decision.

## Kit: view (`game/kit/view/`)

World to view: `X = x / 1000.0`, `Z = -z / 1000.0`, `Y` up. So north (+z in the sim) is away from the camera (-Z), and a drag up the screen is a walk north.

- **`StickCrowd`** (`stick_crowd.gd`, `class_name StickCrowd extends Node3D`): a generic stick-figure renderer. One MultiMesh, figures animated in the vertex shader, written through `multimesh.buffer` in bulk. API (final names may differ; the kit file is the reference):
  - `begin(count)`, then per figure `put(i, pos: Vector3, yaw: float, scale: float, color: Color, pose: int, phase: float, flash: float)`, then `commit()`. Poses at least: `IDLE`, `WALK`, `SHOOT`, `MELEE`, `CARRY` (arms up), `CHEER`.
  - `pop(pos, color, scale)`: a short tumble-and-fade death at that spot from a capped pool (64).
  - Figures have a chunky readable silhouette at 540x960 when 1 m tall figures are 18-40 px high; an outline or rim so blue reads on green and red reads on brown; optional per-figure hat/marker selected by `pose` high bits or a second small MultiMesh (for brutes, flag-bearers, carriers).
  - Capacity 1200 figures, no per-frame allocation, one draw call per MultiMesh.
- **`KitFx`** (`kit_fx.gd`): pooled world effects in bulk: tracers (from, to, color), hit sparks, dust puffs, expanding ground rings, and floating world text (`+12`, `−30`) with merge of same-kind text inside 15 ticks. Caps on everything.
- **`RoadView`** (`road_view.gd`, `class_name RoadView extends Node3D`): draws a `RoadGraph` as a diorama: `build(graph, style)` makes ribbon road meshes with soft edges, round junction pads, a ground plane, scattered low-poly scenery (trees, rocks, tufts) that never sits on a road, sky and light. `highlight_edge(edge, color, amount)`, `set_edge_broken(edge)`, `dashed_route(edges, color)` for forecast lines. `KitCamera` helper: north-up, pitched about 55 degrees, never rotates; `follow(pos)` with smoothing, or `frame_rect(rect)` for a fixed whole-map view; exposes `world_to_screen` and `screen_dir_to_world` (a drag vector to a sim direction).
- **`KitBadge3D`**: a billboarded count badge (team token plus digits) and a gate sign (op, value, charge pips) drawn with the kit font; readable at the distances the cameras use.

## Kit: UI (`game/kit/ui/`)

One rule: colour says who, shape says what happened.

- **Tokens** (`ui_tokens.gd`, `class_name UiTokens`): Ink `#101522`, Slate `#1C2540`, Fog `#8A93A6`, Paper `#F6F1E4`, Blue `#2F7DFF`, Red `#F0433A`, Gold `#FFD166`, Mint `#3DDC97`, Violet `#9B6BFF`. Radius 14 for cards, 22 for pills; 4 px Ink border; 6 px darker lip under every pressable. Type sizes 56 / 36 / 24 / 18 / 14. Font: Fredoka 700 for numbers and headings, 500 for body (`fonts/`), 4 px Ink outline on any text over the world. Minimum hit target 72x72 px on the 540x960 canvas.
- **Widgets** (one file each, built from `Control`, `StyleBoxFlat` and `_draw`; icons are `_draw` strokes, not font glyphs): `UiChunkButton` (420x88 and 200x72; lip collapses on press), `UiIconButton` (72x72: pause, back, gear, sound), `UiCountBadge` (team token and digits, punches on change), `UiTugBar` (blue against red), `UiObjectiveChip` (text plus `cur / max`), `UiTimerRing`, `UiToastLane` (one visible, queue of 3), `UiSegmentBar` (labelled segments, for an army split), `UiMedal`, `UiStatRow`, `UiTimelineStrip`, `UiSheet` (bottom sheet for pause and briefing), `UiHeartRow`.
- **`UiRunHud`** (`class_name UiRunHud extends CanvasLayer`): the in-run frame every new mode uses. Bands: safe inset, tug bar, status band (left badge, centre objective chip, right badge, pause), toast lane, world window (the mode's own world-anchored things), thumb zone (0-3 action buttons along the bottom, each with `set_enabled`, optional hold behaviour and a count label). `apply(frame: Dictionary)` takes the world's `hud()` dictionary; the diff against the last frame drives punches and floaters. `show_briefing(lines)`, `show_pause()`, `show_result(result)`. Signals: `start_pressed`, `pause_pressed`, `resume_pressed`, `retry_pressed`, `menu_pressed`, `action_pressed(id)`, `action_released(id)`.
- **`RunResult`** (a plain `Dictionary` the sim builds): `{"outcome": "won" | "lost", "headline": String, "cause": String, "score": int, "medal": 0..3, "medal_thresholds": [int, int, int], "next_medal": String, "stats": [[label, value], ...] (up to 4), "timeline": PackedInt32Array or Array of ints (one sample per second, at most 360), "timeline_marks": [[second, label], ...]}`. `cause` is one plain sentence naming what ended the run ("The hunter caught you at 1:42 with 61 to your 9"). `UiResultCard` renders it: headline, cause, medals with printed thresholds, stats counting up, timeline strip, next-medal line, RETRY (largest) and MENU.
- Motion: three curves only (arrive with a small overshoot, leave, punch on value change). Screen changes take under 0.25 s. Losses drain toward Fog with a down chevron; gains flash toward Paper with an up chevron.
- A gallery scene `game/kit/dev/ui_gallery.tscn` shows every widget and a sample run HUD and result card, and saves a screenshot with `--shot=`.

## Kit: audio (`game/kit/audio/kit_audio.gd`, `class_name KitAudio extends Node`)

Procedural 16-bit PCM `AudioStreamWAV` clips built once (no files, no generator threads), a bounded player pool, per-clip cooldowns. `play(name, pitch = 1.0)`. Clips at least: `tap`, `confirm`, `back`, `step`, `shot`, `hit`, `pop` (a stick dies), `gate_good`, `gate_bad`, `plant`, `whistle`, `pickup`, `deliver`, `horn` (wave), `alarm`, `win`, `lose`, `medal`, `tick`. A light looping music bed with an `intensity` 0..1 the mode sets. Respects `KitProfile.sound_on()` / `music_on()`. Never synthesises on an event frame.

## Kit: navigation and profile

- `KitModes` (`modes.gd`): the registry. `KitModes.all()` returns dictionaries `{"id", "title", "tagline", "verbs": [3 strings], "minutes", "scene", "color", "medal_labels"}`; `KitModes.find(id)`; `available(id)` is `ResourceLoader.exists(scene)`.
- `KitNav` (`nav.gd`): `static func open_menu(from: Node)`, `open_mode(from: Node, id: String)`, both through `get_tree().change_scene_to_file` so the opened scene is `current_scene` (the harness bridge relies on that). `KitNav.requested_mode()` reads `?mode=` / `--mode=`.
- `KitProfile` (`profile.gd`): `user://profile.cfg` through `ConfigFile`: best score and medal per mode (`best(id)`, `report(id, score, medal)`), `sound_on`, `music_on`, setters. Safe when the file is missing or unreadable.

## Shell (`game/shell/`)

`res://shell/shell.tscn` is the main scene. Title ("Stick Battle") over a live diorama of marching sticks; PLAY opens mode select: one signboard card per mode (name, three verbs, minutes, best medal, a small `_draw` diagram), cards for unavailable modes read "SOON" and do not open. Sound toggle. `?mode=<id>` or `--mode=<id>` opens that mode at once. The classic runner gets a MENU button on its start and result screens and nothing else changes in it.

## Tools and commands

- Godot: `/home/user/stick-battle-game/.tools/godot/4.7.2/godot` (call it `$GODOT`). It is not inside worktrees; use the absolute path.
- First thing in a fresh worktree: `$GODOT --headless --path game --import` (also after adding any `class_name`).
- Tests: `$GODOT --headless --path game -s res://tests/run_tests.gd -- --filter=<substring of file:method>`. The runner finds `res://tests`, `res://kit/tests` and `res://modes/*/tests`. A test file `extends GdTest` and uses `assert_true(cond, msg)` and `assert_eq(actual, expected, msg)`; methods named `test_*`. The runner fails a test on any engine or script error, so tests must not trigger errors on purpose.
- Rendered run and screenshot (software GL, a few frames per second; keep it short): `xvfb-run -a -s '-screen 0 1280x1024x24' $GODOT --path game --resolution 540x960 --scene <res:// scene> -- --shot=<abs png> --shot-ticks=<n> [--auto] [--seed=<n>]`. Look at your screenshots with the Read tool. A screenshot nobody looked at is not evidence.
- The machine has 4 cores shared by every worker. Run one Godot at a time per worker, prefer headless tests, and never leave a Godot process running.
- Typed GDScript throughout: explicit types on variables, parameters and returns. Warnings about untyped declarations count as defects.
- Comments say why, not what. No commented-out code.

## Workers and git

Each worker has its own git worktree and branch, named in its brief. Work only there, only on the paths the brief gives you, and commit to that branch with small `type(scope): subject` commits (`git add` only your paths). Do not push, merge, rebase or touch another worktree. Do not edit `game/project.godot`, `Makefile`, `docs/` or anything under `game/kit/` unless the brief says you own it. If you need something from a file you do not own, say so in the report.

Reports end with `PASS`, `ISSUES` or `BLOCKED`, then evidence: the exact commands run with their last result line, the screenshot paths you looked at and what you saw in them, the commit ids, and every known defect or shortcut. Never report a check you did not run.
