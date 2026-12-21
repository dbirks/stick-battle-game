# Battle v3 Game-Feel & Audio Report (2026-12-20)

What this report covers: the owner's v3 request to transform the game from "wooden, stiff" into a lively, tactile, joyful 3D stick-army shooter ([plan](../plan-v3-feel.md), [ADR-0018](../adr/0018-game-feel-polish-and-audio.md)). Creative direction came from a one-shot Gemini Neon brainstorm; code went to local `pi-orch` workers (Mistral 5 Nano heavy, Qwen 4 for audio/truth, Muse Glimmer for truth-checked visual reviews). The orchestrator owned ADR-0018, the plan/contract, briefs, mesh winding fix, `battle.gd` audio wiring, commits, verification, and deploy coordination.

Zero changes were made to `game/simulation/battle/`. Code under test: commit `8db5d7d` (`ed0179a` Wave 1, `db0effc` Wave 2, `8db5d7d` v3.1 polish).

## Deterministic suite (`env -u LLMC_API_KEY make check` at `8db5d7d`)

Exited **0**:
- GDScript unit tests: **175 passed, 0 failed** (up from 143 in v2; adds `test_battle_audio.gd` + expanded view tests).
- Harness tests (pytest): **182 passed in 25.84s** (adds `test_battle_shots.py`, 10/10).
- Battle scenarios: **13 scenarios, each ×2, identical final hashes to v2**:
  - `battle_alive_cap` `aae8a5e119bd`, `battle_boss` `404098edc8ea`, `battle_brute` `6d554f498df6`, `battle_cap` `45e9cb331200`, `battle_enemy_div` `9e9b1a457b43`, `battle_gate_add` `62557affed99`, `battle_gate_mul` `4fc56219869c`, `battle_gate_once` `395a86224b9e`, `battle_melee` `375971169491`, `battle_pickup` `e333122dd1ea`, `battle_restart` `d9b7986dcfd1`, `battle_straddle` `ed1f45aa222f`, `battle_zero_defeat` `9fc391fbf6ff`.
- Replays: M0 replay identical (3 seeds × 212 steps); battle replay identical (3 seeds × 3000 ticks).
- Release web export: clean, bundling `battle_audio.gd`, `stick.gdshader`, `stick_death.gdshader`, `gate_panel.gdshader`, and `prop_sway.gdshader`.
- Web smoke: **2 passed** (Chromium touch + keyboard), **1 skipped** (WebKit host libraries missing).

## Key fixes caught in review

1. **Inside-out character winding** (`game/view3d/stick_mesh.gd`): `_tube`, `_box`, and `_sphere` `ring == 0` were wound CCW, making limbs/armor render hollow under `cull_back`. Fixed with a CW `_tri()` helper and verified in a dedicated front-facing close-up (`artifacts/v3-winding-check.png`).
2. **Mint horizon gap & hard road cutoff** (`v3-arena-polish`): extended terrain skirts to `±90 m` × `z=-235 m` with rolling foothills and valley fog blend.
3. **Oversized `GateSparkles` squares** (`v31-gates-fx`): Godot 4's `BILLBOARD_PARTICLES` normalized `0.16 m` quads to `1.0 m` solid squares. Switched to `BILLBOARD_DISABLED` with a cached 32×32 soft star `ImageTexture`.
4. **Distant pickup ballooning / occlusion** (`v3-gates`, `v31-gates-fx`): removed `no_depth_test` and switched pickup labels to world-sized (`fixed_size = false`), replaced `●` heavy glyph with `◆`, and added bobbing 3D beacons.
5. **Chalk-white hit flash on giants** (`v31-chars-flash`): softened `stick.gdshader` flash blend to `0.45`, added warm armor rim + gold crown emission, darkened contact shadows (`0.42`), and enlarged big-enemy health bars.

## Truth-checked visual reviews (Muse Glimmer)

- **Expanded truth JSON (`harness/battle_shots.py`)**: now includes `groups[].{kind, hp_total, x_m}`, `boss_hp`, `weapon`, `weapon_ticks`, and `pickups[]`, plus `--fixture` for live boss/brute/giant/pickup captures.
- [First review (db0effc)](battle-visual-review-v3.md): verified HUD/badges/toasts/live `rifle → spread` collection; flagged `GateSparkles` squares, distant `heavy` ballooning in `shot-00350`, and big-enemy readability in `shot-00650`.
- [Second review (8db5d7d)](battle-visual-review-v31.md): **all 3 issues confirmed fixed**, **all 5 live shots match truth 100%** (including live brute/giant/boss + crown + HP bars and live `rifle → spread` weapon switch with `SPREAD SHOT!` banner). Minor cosmetic notes: `÷2` in `shot-00650` reads slightly tight at 540×960.

## GPU performance (`make perf-web` ×3 at `8db5d7d`)

Heavy scenario: 1000 allies, twenty 200-enemy groups + brutes + giants + strip. Mobile Chromium on Intel HD 630 (ANGLE, OpenGL ES 3.2):

| Run | Mean fps | p5 / worst | Sim ms | View ms | Load (1, 5, 15 min) |
|---|---|---|---|---|---|
| 1 | **53.3** | 43.3 | 3.466 | 7.141 | 7.6, 8.4, 6.7 |
| 2 | **53.5** | 44.8 | 3.428 | 6.949 | 5.2, 7.6, 6.5 |
| 3 | **53.5** | 43.3 | 3.348 | 6.924 | 4.3, 7.0, 6.4 |

All 3 runs pass the ≥50 fps target, with a tighter `p5` floor than v2 (43.3–44.8 vs 33.4–40.8).

*(Note: `view_ms_mean` rose from ~4.3 ms in v2 to ~6.9 ms because of the extra contact shadow, muzzle, spark, dust, and dynamic shader layers; a future optimization pass could push mean FPS back toward 57+ if desired.)*

## Procedural PCM audio

- `game/audio/battle_audio.gd`: 13 boot-time synthesized 16-bit mono PCM `AudioStreamWAV` clips (`22050 Hz`, total synth **41.6 ms**, 10-player polyphonic pool, per-clip cooldowns, deterministic LCG pitch jitter, zero external files, zero threads). Wired in `game/scenes/battle.gd` `PARTS` and paired with HUD `SFX`/`OFF` `MuteButton`.

## Limitations & follow-ups

- Real-phone audio/touch testing not yet performed (only Chromium mobile emulation). WebKit skipped (host libs missing).
- **Web font glyph gap (pre-existing from v2, spotted in live `artifacts/web/shots/playing.png`):** the WebAssembly export has no OS fallback font for `♟` (`U+265F`), so `ArmyLabel` renders a `[265F]` tofu box and 3D badges leave a blank gap beside the count on web. Follow-up: replace the Unicode glyph with a tiny procedural stick-figure `ImageTexture` icon.
- Optional future pass: trim ~2 ms from `crowd_view.gd` buffer loops to raise Intel HD 630 mean fps from ~53.5 back to ~57+; widen `÷` dot spacing slightly on mid-range gate labels.

## Deployment

- CI built `ghcr.io/dbirks/stick-battle-game:sha-8db5d7d` (`sha256:8c05c02bc469a7f8f98d4b23d33a83f5c5167304e83499ea9dea1f2757b87c29`, run `50676985109` success).
- `home-k8s` rolled it out to https://stick-battle-game.beluga-wyvern.ts.net in commit `e694ac47`; `/healthz` returned `200`, and live `index.pck` matches the local export byte-for-byte (**238980 bytes**).
- Live smoke (`SBG_WEB_URL=https://stick-battle-game.beluga-wyvern.ts.net uv run --project harness pytest -q -rs harness/web/test_web_smoke.py`): **2 passed** (Chromium touch + keyboard), **1 skipped** (WebKit host libraries missing).

## v3.2 update: zero missing WebAssembly glyphs, weapon sprites, meadow life & CrowdView perf

Testing `ThemeDB.fallback_font` with `allow_system_fallback = false` (matching WASM) revealed 4 missing glyphs: `U+265F` (`♟`), `U+2192` (`→`), `U+22D4` (`⋔`), and `U+25C6` (`◆`). (`×`, `÷`, `−` are embedded.)

- **HUD (`v32-hud-icons`):** replaced `♟` with a cached procedural 32×32 running stick-figure `TextureRect` (`ArmyIcon`), switched gate toasts from `→` to `=`, and added `test_all_hud_glyphs_exist_in_embedded_font()`.
- **3D badges & pickups (`v32-gate-icons`):** replaced `♟` with a cached procedural stick-figure `Sprite3D` (`BadgeGlyph`), replaced all 4 pickup icons with crisp dark-outlined procedural 48×48 weapon `Sprite3D` textures (rifle/rapid/spread/heavy), and added `test_all_gate_view_glyphs_exist_in_embedded_font()`.
- **Meadow life (`v32-arena-life`):** added 96 scrolling roadside wildflowers and 28 swaying hillside pine silhouettes (2 extra MultiMeshes).
- **CrowdView perf (`v32-crowd-perf`):** reused event/decay scratch containers, O(1) monotonic spawn pop-in detection (removed per-frame 1000-entry `Dictionary` rebuild), pre-filled shadow buffer; native `refresh_ms` dropped **~33%** (`4.34–4.55 → 2.78–3.07 ms`) and WebAssembly `view_ms_mean` dropped from `6.92–7.14 ms` to **`5.59–5.79 ms`**.
- **Checks:** `env -u LLMC_API_KEY make check` exited **0** (GD **180/180**, pytest **182/182**, 13 battle scenarios ×2 identical hashes, replays identical, web smoke **2 passed, 1 skipped**). `make perf-web` ×3 (Intel HD 630): **52.9 / 52.9 / 53.2 fps mean** (`p5` **44.7 / 42.2 / 44.9**). Verified visually in `artifacts/web/shots/{playing,enemies,defeat}.png`: zero missing glyphs.
- **Deployment:** CI built `ghcr.io/dbirks/stick-battle-game:sha-55f9ef7` (`sha256:c7fa5508cdb67508a6874ce5d410ba43c46bb1a974600cb1aa2abd3f0b7d5eba`, run `50702243248` green). `home-k8s` rolled it out to https://stick-battle-game.beluga-wyvern.ts.net in commit `00a64eea`; `/healthz` returned `200`, live `index.pck` matches local (**246772 bytes**), and live touch+keyboard smoke passed (**2 passed, 1 skipped** WebKit).
