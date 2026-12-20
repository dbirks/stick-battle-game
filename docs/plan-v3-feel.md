# Plan: Battle v3 Game-Feel Overhaul (2026-12-20)

Owner ask: *"Right now, it feels kind of wooden, stiff. Just be creative with this man, and feel free to go."*
Grounded in live screenshots (`artifacts/shots-v2e/`), code review, and a one-shot creative brainstorm from Gemini Neon ([ADR-0018](adr/0018-game-feel-polish-and-audio.md)).

**Hard constraint:** Zero edits to `game/simulation/battle/`. Deterministic hashes, rules, and balance stay 100% identical.

## Identity: "Sunlit Painted-Toy / Cel-Rim" Stick Army

Crisp sunlit diorama feel instead of flat CAD primitives: 2-band warm-key/cool-shadow cel shading, bright Fresnel rim lights, distinct ally carbines/visors and enemy armor/horns/crowns, grounded contact shadows, dynamic camera banking & FOV punch, wave-driven sky shifts (crisp blue → golden hour → sunset boss skies), holographic chevron gates, marching dust, flying tumble deaths, and crisp procedural PCM synth SFX.

## Wave 1 (6 disjoint parallel `pi-orch` workers)

| Slug | Model | Owned files | Deliverable |
|---|---|---|---|
| `v3-characters` | `mistral-5-nano-95b-a7b:high` | `game/view3d/stick_mesh.gd`, `game/view3d/stick.gdshader`, `game/view3d/stick_death.gdshader` | Opaque cel-rim `stick.gdshader` + transparent `stick_death.gdshader`; `build_ally()` (carbine + visor) and `build_enemy()` (charger + armor/horns/crown kit by tier); knee/elbow bend, `squad_lean`, recoil kick, spawn pop-in bounce. Keeps `StickMesh.build()` alias intact until Wave 2 switches CrowdView. |
| `v3-gates` | `mistral-5-nano-95b-a7b:high` | `game/view3d/gate_view.gd`, `game/view3d/gate_panel.gdshader`, `game/tests/test_gate_view.gd` | Animated chevron/scanline gate shader + crossing shockwave & elastic pop + burst sparkle pool; **fix pickup `no_depth_test` bug** (pickups never hide closer gate panels) + bobbing 3D pickup beacon mesh; cubic eased passed-gate collapse; updated `test_gate_view.gd`. |
| `v3-arena` | `mistral-5-nano-95b-a7b:high` | `game/view3d/arena_view.gd`, `game/view3d/arena_ground.gdshader`, `game/view3d/arena_geometry.gd`, `game/view3d/arena_scenery.gd`, `game/view3d/prop_sway.gdshader`, `game/tests/test_arena_view.gd` | Camera lateral banking roll, dynamic FOV breathing/punch, richer bounded shakes, wave sky/sun mood shift, worn wheel tracks & curb AO on dirt road, wind-swaying trees + bushes/pennants/distant horizon ridge so road never ends abruptly in a square. |
| `v3-audio` | `qwen4-35b-a3b:high` | `game/audio/battle_audio.gd`, `game/tests/test_battle_audio.gd` | Boot-time 16-bit mono PCM `AudioStreamWAV` synth (10+ SFX: rifle/rapid/spread/heavy, hit, good/bad gate, pickup chord, engage/boss horn, wave fanfare, defeat sting) + 10-player pool with cooldowns & pitch jitter. |
| `v3-hud` | `mistral-5-nano-95b-a7b:high` | `game/view3d/hud.gd`, `game/tests/test_hud.gd` | Live-diorama sunlit start screen (dark-navy cyan-bordered `StartButton` stays web-smoke compatible!), army count pop/flash, pulsing `BossBar` on hit, weapon-colored `WeaponBar` + pickup callout banner, wave banner, subtle edge `ScreenFlash`, and `MuteButton`. |
| `v3-truth` | `qwen4-35b-a3b:high` | `harness/battle_shots.py`, `harness/tests/test_battle_shots.py` | Expand `truth(state)` JSON with `groups[].kind`, `weapon`, `weapon_ticks`, `pickups[]`, and support `--fixture` or late ticks so we can capture live truth-checked brute/giant/boss/pickup frames. |

## Wave 2 (after Wave 1 lands)

| Slug | Model | Owned files | Deliverable |
|---|---|---|---|
| `v3-crowd` | `mistral-5-nano-95b-a7b:high` | `game/view3d/crowd_view.gd`, `game/tests/test_crowd_view.gd` | Switch to `build_ally()`/`build_enemy()` & `stick_death.gdshader`; `squad_lean`, per-soldier shot recoil, ally spawn pop-in, enemy armor tier; contact shadows MultiMesh, muzzle flash pool, 4 weapon tracer styles, directional spark bursts, big-enemy hit squash, flying tumble deaths (preserving `KIND_SIZE`!) + `gate_loss` bursts, marching dust puffs. |
| orchestrator | Gemini Helium | `game/scenes/battle.gd` | Wire `"res://audio/battle_audio.gd"` into `PARTS`; full test/build/perf integration. |

## Wave 3 (Verification, Visual Review & Polish)

- Live truth-checked frames via `harness.battle_shots` including early battle, mid-battle with pickup & gate crossing, and late wave with brute/giant/boss + health bars + boss bar.
- Visual review by `muse-glimmer-1-5-30b:high` checking screenshots against truth JSON AND judging "alive/tactile vs wooden/stiff".
- Fix any polish issues found.
- `env -u LLMC_API_KEY make check` (exit 0), `make perf-web` (3 runs, ≥50 fps mean), commit + push, deploy via `home-k8s` agent (`t1`) if appropriate, live touch+keyboard smoke.
