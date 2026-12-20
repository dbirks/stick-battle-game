# ADR-0018: View-only game-feel overhaul, opaque cel-rim crowd shaders, and procedural PCM audio

- Status: Accepted (2026-12-20)
- Date: 2026-12-20
- Owner / reviewers: orchestrator (Gemini Helium); creative brainstorm by Gemini Neon (one-shot); visual review by Muse Glimmer
- Related tasks, decisions and implementation commits: [plan-v3-feel.md](../plan-v3-feel.md), ADR-0009, ADR-0010, ADR-0011, ADR-0015, ADR-0016, ADR-0017; commits `ed0179a`, `db0effc`, `8db5d7d`
- Implementation verification: Verified 2026-12-20 at `8db5d7d` ([v3 report](../evidence/battle-v3-report.md))

## Context and problem

Battle v2 is functionally complete and deployed, hitting 57.7 fps mean on Intel HD 630 with 1000 allies. However, the owner reports the game feels "wooden, stiff" and asked for creative polish to make it feel alive, tactile, and joyful. Inspection of `game/view3d/` and live screenshots (`artifacts/shots-v2e/`) shows:

1. Living soldiers share a transparent shader (`blend_mix` + `ALPHA = tint.a`), losing Early-Z rejection on Intel HD 630 and giving zero cel/rim separation.
2. Soldiers are 5 straight cylinders with no guns, bent knees/elbows, lean, recoil, spawn pop-in, contact shadows, or distinct enemy armor/crowns.
3. `shot` and `gate_loss` events have no visual feedback; deaths hinge forward rigidly and shrink bosses to grunt scale.
4. Distant weapon pickups use `no_depth_test = true`, drawing directly on top of closer gate panels and hiding gate math.
5. Gate panels are flat translucent boxes, the start screen covers the live 3D world with an 88%-opaque dark rectangle, and the game is completely silent.

## Options considered

- **Add juice inside the simulation** (hitstop ticks, ragdoll physics, momentum). Rejected: risks breaking deterministic integer hashes, balance, and replay invariants when every needed event (`shot`, `hit`, `melee_hit`, `kill`, `gate`, `gate_loss`, `pickup`, `engage`, `group_destroyed`, `wave_start`, `wave_cleared`, `defeat`) already exists.
- **Asset-based audio and rigged GLTF characters**. Rejected: increases download size, import complexity, and breaks the zero-external-asset procedural setup.
- **View-only polish + procedural PCM `AudioStreamWAV` + split opaque/death shaders**. Keeps `game/simulation/battle/` 100% untouched, runs cleanly on Godot 4.7.2 Compatibility (GLES3/WebGL2) single-threaded web export, and improves GPU fillrate on Intel HD 630.

## Decision and rationale

1. **Zero simulation changes.** All feel upgrades live in `game/view3d/`, `game/audio/`, and one line in `game/scenes/battle.gd` (`PARTS`).
2. **Split crowd shaders.** `stick.gdshader` becomes opaque (Early-Z, 2-band cel wrap, Fresnel rim, knee/elbow bend via `UV.y`, `squad_lean` uniform, recoil on `.y < 0`, spawn pop-in/armor tier on `.w`). `stick_death.gdshader` handles alpha fade only for the ≤64 dying figures.
3. **Distinct procedural silhouettes.** `StickMesh.build_ally()` adds a visor band and carbine (`part 6`); `StickMesh.build_enemy()` adds a charger pose, glowing eyes, and an armor/helm/crown kit (`part 7`) scaled by enemy kind.
4. **Depth-tested 3D pickup beacons.** Remove `no_depth_test = true` from pickup pads and labels so closer gate panels always stay legible; elevate pickups into bobbing 3D beacons above full-lane pads.
5. **Procedural Web-safe synth SFX.** `game/audio/battle_audio.gd` synthesizes 16-bit mono PCM `AudioStreamWAV` clips once at boot (no `AudioStreamGenerator` threads/crackles), played through a bounded polyphonic pool with per-event cooldowns and pitch jitter, toggled via a HUD `MuteButton`.
6. **Live truth JSON expansion.** `harness/battle_shots.py` adds enemy `kind`, active `weapon`, `weapon_ticks`, and `pickups` to `shot-*.json` so Muse Glimmer can verify live brute/giant/boss/pickup frames against sim truth.

## Consequences and risks

- `test_crowd_view.gd` exact buffer checks and `test_gate_view.gd` pickup `no_depth_test` assertion must be intentionally updated to match the new contract.
- `test_web_smoke.py` checks `_START_BOX` (`max(mean) <= 110`, `bright >= 40`), `_ally_centroid` (blue dominance), and `_enemy_count` (red pixels). Keeping the styled `StartButton` dark-navy with cyan rim, allies vibrant blue, and enemies vibrant red keeps mobile web smoke clean.
- Extra MultiMeshes (shadows, muzzle flashes, dust, gate sparkles) add draw calls; GPU performance must be re-measured with `make perf-web` and stay ≥50 fps mean.

## Verification and acceptance criteria

- [x] `env -u LLMC_API_KEY make check` exits 0 at `8db5d7d` with identical simulation hashes to v2 (GD 175/175, pytest 182/182, 13 battle scenarios ×2, replays identical, web smoke 2 passed / 1 WebKit skipped).
- [x] `make perf-web` (3 runs on Intel HD 630, Chromium ANGLE) stays ≥50 fps mean on the 1000-ally heavy scenario: 53.3 / 53.5 / 53.5 fps mean (p5 43.3 / 44.8 / 43.3).
- [x] Live `harness.battle_shots` captures include verified brute/giant/boss/pickup frames with expanded truth JSON, reviewed twice by Muse Glimmer ([v3](battle-visual-review-v3.md), [v3.1](../evidence/battle-visual-review-v31.md)): all 3 v3 issues fixed and all truth numbers match.
- [x] Web build smoke passes touch + keyboard checks with no console errors; procedural SFX verified by 10/10 unit tests (`boot synth 41.6 ms`, 13 clips) and clean browser boot.
