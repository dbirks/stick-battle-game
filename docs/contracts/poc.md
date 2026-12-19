# Milestone 0 POC contract (v1, canonical schema 2)

Shared contract for every worker. Orchestrator owns this file; workers read it and never edit it. Decisions behind it: ADR-0004 (engine pin), ADR-0005 (tests), ADR-0006 (harness protocol), ADR-0007 (decision policy).

## Game rules (authoritative implementation: `game/simulation/poc_world.gd`)

All gameplay quantities are integers. One tick = 1/60 s. Nothing in the simulation reads wall-clock time, Godot physics, or Godot's RNG.

| Constant | Value | Meaning |
|---|---|---|
| `WIDTH` | 10000 | arena width in units; x in `[0, WIDTH]` |
| `HEIGHT` | 10000 | collectible spawn height; player row is y = 0 |
| `PLAYER_SPEED` | 120 | max x units the player moves per tick |
| `FALL_SPEED` | 100 | collectible y units per tick (100 ticks to land) |
| `CATCH_RADIUS` | 600 | caught when `abs(player_x - collectible_x) <= CATCH_RADIUS` at landing |
| `SPAWN_MIN_X`, `SPAWN_MAX_X` | 500, 9500 | spawn x range, inclusive |
| `SPAWN_GAP` | 30 | ticks between one resolution and the next spawn |
| `COLLECTIBLES_PER_RUN` | 10 | run is over after this many collectibles resolve |
| `START_X` | 5000 | player x after reset |

Every spawn is reachable: the farthest move, 9000 units, takes 75 ticks and a fall takes 100 ticks.

Tick order inside `step()`:

1. If `over`, do nothing except `tick += 1`.
2. Apply the latest command: `target_x` (int units or `-1` for none). Move `player_x` toward it by at most `PLAYER_SPEED`, clamped to `[0, WIDTH]`.
3. If a collectible is active: `y -= FALL_SPEED`. If `y <= 0`, resolve it: caught → `score += 1`, event `collect`; else `misses += 1`, event `miss`. Deactivate it, `resolved += 1`, set `gap_remaining = SPAWN_GAP`. If `resolved == COLLECTIBLES_PER_RUN`, `over = true`, event `run_over`.
4. Else, if not over: if `gap_remaining > 0` decrement it; when it is 0, spawn: x from the fixture list if one is given (index `spawned`; once the list is used up, fall back to the RNG), else `SPAWN_MIN_X + rng.next() % (SPAWN_MAX_X - SPAWN_MIN_X + 1)`; `y = HEIGHT`; `spawned += 1`; event `spawn`.
5. `tick += 1`.

After `reset`, `gap_remaining = 0`, so the first spawn happens on the first tick.

RNG: xorshift32 on an int masked to 32 bits (`x ^= x << 13; x ^= x >> 17; x ^= x << 5`, mask `0xFFFFFFFF` after each shift-xor). Seed `0` maps to `0x9E3779B9`. The state is part of the canonical state.

### API

```gdscript
class_name PocWorld extends RefCounted
func reset(seed: int, fixture: Dictionary = {}) -> void   # fixture keys: "player_x": int, "spawn_xs": Array[int]
func set_target_x(target_x: int) -> void                  # -1 clears; clamped to [0, WIDTH]
func step() -> Array[Dictionary]                          # events emitted this tick
func canonical() -> Dictionary                            # see below
func state_hash() -> String                               # sha256 of JSON.stringify(canonical(), "", true)
```

Canonical state (schema 2, keys exactly these):
`{"schema":2,"tick","seed","rng","player_x","target_x","coll_active","coll_x","coll_y","score","misses","spawned","resolved","gap_remaining","over","fixture_remaining"}`. `fixture_remaining` is the array of fixture spawn xs not yet used (empty without a fixture), so equal hashes imply equal futures. Inactive collectible: `coll_active=false, coll_x=-1, coll_y=-1`.

Events: `{"type":"spawn"|"collect"|"miss"|"run_over","tick":int, ...}`; `spawn`/`collect`/`miss` also carry `"x":int`.

## Input (one controller for humans and the harness)

`game/input/input_controller.gd` (`class_name InputController extends Node`) turns `InputEventScreenTouch`, `InputEventScreenDrag`, `InputEventMouseButton` (left) and `InputEventMouseMotion` (while held) into `target_x` units: `round(clamp(event_x / visible_width, 0, 1) * WIDTH)`. On touch press or drag it sets the target. On release it holds the current position (`target_x = -1`). Signal: `target_changed(target_x: int)`. Touches in the top bar (y < 80 px, the restart button) are ignored.

## Scene (`game/scenes/main.tscn`, `game/scenes/main.gd`)

Portrait base viewport 540×960, stretch mode `canvas_items`, aspect `expand`. `main.gd` owns one `PocWorld` and one `InputController`. Outside harness mode it runs `world.step()` in `_physics_process` (60 ticks per second). It draws with `_draw()`: background, a stick figure at the player x near the bottom, the falling collectible, a score label `"Score N / 10"`, and a Restart button top right. Restart calls `world.reset(seed)` with the next seed, clears the held input, and redraws. A run-over overlay shows `"Run over: N / 10"` with Restart. Node names, used by tests: `World` is not a node; the UI nodes are `ScoreLabel` (Label), `RestartButton` (Button), `GameOverLabel` (Label).

`main.gd` public API (the bridge and tests call these; nothing else reaches into the scene):

```gdscript
var world: PocWorld
var input_controller: InputController      # child node named "InputController"
var harness_mode: bool = false             # true: _physics_process does not step; ticks only via advance_ticks
var seed: int                              # seed of the current run; first run uses 1
func advance_ticks(n: int) -> Array[Dictionary]   # world.step() n times, returns all events, refreshes labels and redraws
func restart(new_seed: int = -1) -> void   # -1 → seed + 1; resets world, sets target -1, hides GameOverLabel
func observation() -> Dictionary           # the player-visible observation defined under "Harness protocol"
```

`InputController` also exposes `func process_event(event: InputEvent, visible_size: Vector2) -> void` (pure mapping, emits `target_changed`). Its `_input` calls it with `get_viewport().get_visible_rect().size`. `main.gd` connects `target_changed` to `world.set_target_x`.

Normalized player-visible values for observers: `x_norm = x / WIDTH`, `y_norm = y / HEIGHT`.

## Harness protocol v1 (dev only, `game/dev/harness_server.gd`)

Loaded by `game/boot/dev_loader.gd` (autoload `DevLoader`) only when `--harness-port` is given and `res://dev/harness_server.gd` exists; release exports exclude `dev/`. Enabled only with the user arg `-- --harness-port=<N>` and the environment variable `SBG_HARNESS_TOKEN=<T>` (never on the command line, where `ps` shows it). Optional env `SBG_HARNESS_ARTIFACT_DIR=<absolute dir>`: the only directory `screenshot` may write into. Otherwise the bridge opens nothing. It listens on `127.0.0.1:<N>` only, one client, newline-delimited UTF-8 JSON. The first message must be `hello` with the right token within 2 s of connecting, or the connection closes. Any line longer than 65536 bytes closes the connection. A closed client frees the slot for the next one (the server polls client status every frame). In harness mode the scene does not tick on its own: ticks happen only through `step`.

Every request: `{"id": int, "cmd": str, ...}`. Every response: `{"id": same, "ok": bool, ...}` or `{"id", "ok": false, "error": {"kind": "bad_request"|"unsupported"|"internal", "message": str}}`.

| cmd | request fields | response fields |
|---|---|---|
| `hello` | `token` | `protocol: 1`, `engine` (Godot version string), `capabilities: {state, exact_step, reset, touch, pixels}` (`pixels` false under `--headless`) |
| `reset` | `seed: int`, `fixture?: {player_x?, spawn_xs?}` | `observation` |
| `step` | `action: null \| {"kind":"move","target_x":float 0..1} \| {"kind":"release"}`, `ticks: int 1..600` | `observation`, `events` (all events in those ticks), `state_hash` |
| `observe` | — | `observation` |
| `get_state` | — | `state` (canonical), `state_hash` |
| `screenshot` | `path: str` (absolute filesystem path ending `.png`, inside `SBG_HARNESS_ARTIFACT_DIR` after normalization; `res://`, `user://` and anything else → `bad_request`; no artifact dir → `unsupported`) | `path`, `width`, `height`; `unsupported` when headless |
| `quit` | — | `ok` then the process exits 0 |

`step` delivers the action through the real input path: it builds an `InputEventScreenTouch` (pressed) or `InputEventScreenDrag` at pixel `x = target_x * visible_width`, `y = 0.85 * visible_height`, calls `Input.parse_input_event` then `Input.flush_buffered_events()`, so `InputController` sets the target exactly as a finger would. `release` sends an unpressed `InputEventScreenTouch`. Then it runs `world.step()` `ticks` times. `screenshot` waits for `RenderingServer.frame_post_draw` before reading the viewport texture.

Observation (player-visible only): `{"tick", "viewport": [w, h], "player_x": x_norm, "collectible": null | {"x": x_norm, "y": y_norm}, "score", "misses", "remaining": COLLECTIBLES_PER_RUN - resolved, "over": bool}`. Floats rounded to 4 decimals. Under `--headless` the visible rect is 960×960 (the headless display server ignores `--resolution`); all gameplay values are normalized, so this does not change behaviour.

## File ownership (wave 1)

| Path | Owner |
|---|---|
| `game/project.godot`, `game/tests/run_tests.gd`, `docs/**`, `Makefile` | orchestrator |
| `game/simulation/**`, `game/tests/test_poc_world.gd` | worker `sim` |
| `game/input/**`, `game/scenes/**`, `game/tests/test_input_controller.gd`, `game/tests/test_main_scene.gd` | worker `scene` |
| `game/dev/**` | worker `bridge` |
| `harness/protocol.py` | orchestrator |
| `harness/adapters/**`, `harness/tests/test_godot_native.py` | worker `adapter` |
| `harness/policies/**`, `harness/observation_text.py`, `harness/tests/test_policies.py` | worker `policies` |

## Commands

- Godot: `.tools/godot/4.7.2/godot` (install with `tools/install-godot.sh`).
- GDScript tests: `make test-gd` → `godot --headless --path game -s res://tests/run_tests.gd`; exit code 0 only if every test passed.
- Python: `uv run --project harness pytest harness/tests`.
