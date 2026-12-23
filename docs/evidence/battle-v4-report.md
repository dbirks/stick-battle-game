# Battle v4 report (2026-12-23)

The owner asked for:
- a faster game ("things come out quicker");
- more organic movement;
- louder sound, and a fix for sound effects not playing;
- new branding (PWA, site image, loading screen);
- a fix for the game "playing itself" once the army grows ("them just mowing through people").

Two `pi-orch` workers ran at a time (Mistral 5 Nano, Qwen 4). The orchestrator wrote the simulation changes and ADRs, reviewed and integrated each worker's diff, and made every commit. Task log: [swarm-log.md](swarm-log.md#battle-v4-faster-louder-organic-fairer-2026-12-23).

Every number below comes from a command that ran. The code under test is `980ccd8` unless stated.

## What changed

| Area | Commit | Decision |
|---|---|---|
| Faster pacing: march 90 → 150, waves every 50 ticks (was 90), groups lead by 100 (was 240), faster enemies | 5408d60 | [ADR-0019](../adr/0019-faster-pacing-march-speed.md) |
| Branding: original icon, loading splash, social image; PWA manifest and offline page; iOS `audioSession` set to "playback" | 09a5a6e | — |
| Organic crowd: per-soldier jostle, cadence, step bob, height and yaw variety, rank-ripple lean, weaving enemies | febb973 | — |
| Louder audio: every clip normalised to a 0.95 peak, master limiter, combo pitch rise, 3-layer procedural war-drum music | 58b32a7 | — |
| Difficulty follows the wave and the army: enemy hp +15 %/wave, wave budget grows with the army, bad gates scale with army size, ×3 gates from wave 4; new `idle` policy | aed435d | [ADR-0020](../adr/0020-difficulty-follows-army.md) |
| HUD: combo banner, army milestones with confetti, saved best score | 8eee73c | — |
| Gate badges lift above gate panels; × gates shimmer gold | 4c7dfbe | — |
| Truth JSON: boss max hp follows each boss group's wave | 3df6121 | ADR-0020 |
| Crowd perf: id-hash organic params, one hit-fx lookup per soldier | 980ccd8 | — |

## Deterministic suite

`env -u LLMC_API_KEY make check` at `980ccd8` exited 0:
- GDScript: 198 passed, 0 failed.
- pytest: 183 passed.
- PoC scenarios: 4 passed. Battle scenarios: 13 passed. Each ran twice with identical hashes, and all 13 battle hashes are unchanged from v3 (pacing defaults apply only to generated waves, not fixtures).
- Replay: M0 identical (3 seeds). Battle identical (3 seeds × 200 steps; finals 7da2ead45d71, 783f0a822fd1, a9c7fd3bfb67).
- Web smoke: Chromium touch and keyboard passed; WebKit skipped (host libraries missing).

## "The game plays itself": balance ladder

Before ADR-0020, the `idle` policy (never touches the screen) averaged 11.3 waves over 24,000 ticks and survived 2 of 6 seeds. After it, at 12,000 ticks over 6 seeds:

| Policy | Mean waves | Survived |
|---|---|---|
| idle | 1.17 | 0/6 |
| random | 0.67 | 0/6 |
| random-gate | 2.33 | 0/6 |
| scripted (gate-aware) | 8.5 | 4/6 |

Long scripted runs (seeds 1–3, 40,000 ticks) end in defeat at waves 9, 8 and 14. A big army no longer wins on its own, and skill still matters.

## Sound: what was wrong, and a wrong turn

**The wrong turn.**
- In-page `AnalyserNode` taps read 0 for Godot's audio nodes. I took that as silence and pushed c45c912, which switched web audio to stream playback.
- Recording Chromium's real output into a private PulseAudio null sink showed both modes audible: sample mode peaked at 0.45 and stream mode at 0.89.
- 39fdcec reverted the switch.

**The likely real causes.**
- The clips were quiet. v4 normalises them and adds a limiter.
- On iPhones, the silent switch mutes Web Audio. The page now sets `navigator.audioSession.type = "playback"` where the browser supports it.

No real phone has been tested.

## Performance

**Native profile** (heavy scenario, 1,200 ticks, measured by the v4-perf worker): crowd refresh 4.05 → 3.68 ms (p95 8.07 → 6.65). The organic motion itself costs about 0.5–0.6 ms of that.

**Web, heavy scenario** (1,000 allies, mobile Chromium, Intel HD 630). The host was shared with other projects, at load 4–6. Runs alternated between builds; a third round during a load spike (8.7–13.9) was discarded.

| Build | Run 1 fps | Run 2 fps | view ms |
|---|---|---|---|
| v3.2 (55f9ef7) | 49.8 | 51.7 | 6.9 / 6.5 |
| v4 before perf (3df6121) | 47.0 | 47.0 | 7.9 / 8.2 |
| v4 (980ccd8) | 43.6 | 48.7 | 8.7 / 7.7 |

v4 costs about 1–1.5 ms more view time per frame than v3.2 at 1,000 soldiers. On this busy host it runs below the 50 fps target ([ADR-0011](../adr/0011-gpu-browser-perf-testing.md)). That target was met at v3.2 when the host was quiet. Smaller armies are unaffected.

## Limitations

- No real-phone test (audio, PWA install, touch feel).
- Heavy-scene web fps is below target on a contended host. A follow-up could reduce or skip organic jostle above a few hundred soldiers.
- The 200 ms audio boot-synth bound passed in every full run here, but it was flaky before the music build was split up, and it could still flake under very heavy load.
- The "WAVE n" banner briefly overlaps the gate area.
