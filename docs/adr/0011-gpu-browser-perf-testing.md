# ADR-0011: Measure web performance in Chromium on the host GPU

- Status: Accepted (2026-12-20)
- Date: 2026-12-20
- Related: ADR-0009, ADR-0010, [3D spike](../evidence/3d-spike.md)
- Implementation verification: Verified 2026-12-20, [battle test report](../evidence/battle-test-report.md).

## Context

The spike showed that CPU rasterizers (llvmpipe, SwiftShader) are 5-8× too slow to judge 3D performance: 7.5 fps where the real GPU gave 55. The host has an Intel HD Graphics 630 (Kaby Lake GT2). No phone is attached.

## Decision

- `harness/web/perf.py` launches the Playwright Chromium with `--enable-gpu --ignore-gpu-blocklist --use-angle=gl-egl`.
- It runs a 390×844 @3× mobile context against the release web export, and checks that `WEBGL_debug_renderer_info` names the Intel GPU. If it doesn't, the result is labelled `invalid`, never pass.
- It plays a named heavy scenario through a URL query (the scene reads `?scenario=heavy` only in web builds, from fixed fixture data). The game reports per-second FPS and the simulation's ms per tick to the console. The test records the mean, the p5 and the worst second after a 5 s warm-up.
- Target: mean of at least 50 fps in the heaviest scenario, at a 300-ally cap and two large enemy groups in melee and fire.
- Results go into the test report with host load, Chromium version, renderer string and commit.
- Correctness tests (touch smoke, screenshots) stay on the CPU renderer, which is deterministic enough.

## Alternatives

- Real phones: the true target, but not attached. They stay a follow-up, through the deployed URL.
- The `--use-angle=vulkan` backend: measured at 34-43 fps against 55 for gl-egl on this GPU, so gl-egl is the more favourable and more stable choice.

## Consequences and risks

- An Intel iGPU from 2017 is a stand-in, not proof of phone performance.
- The host is shared, with a load average around 10-30. Runs record the load, and a failing result is re-run once before being trusted.

## Verification

- [x] `make perf-web` prints the renderer, the FPS stats, the simulation ms per tick and the view ms per frame (added 0ba6e4c), and exits 0 only at or above target. It exited 1 (BELOW-TARGET) on 9 contended runs and 0 on the final ones; full history in the [report](../evidence/battle-test-report.md#gpu-performance).

Lesson: the host is shared, and its load moves the result by more than most code changes. Every result records load; compare builds only at similar load or with interleaved A/B runs.
