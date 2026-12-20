# 3D feasibility spike

Date: 2026-12-20. Godot 4.7.2-stable, Compatibility renderer (WebGL2 on the web), single-threaded web export. Source: `spikes/3d-crowd/`.

## Question

Can a portrait mobile-browser game draw a 3D chase-camera battlefield with hundreds of animated stick figures, using no external art and the current pinned engine and renderer?

## Setup

- Each stick figure is one procedural mesh: cylinder limbs and a sphere head, 132 triangles. A UV channel marks which body part each vertex belongs to.
- Each team is drawn from one `MultiMesh`, colored per instance. Instance custom data holds the animation phase, an attack state and a hit flash.
- A vertex shader animates the run cycle, the attack pose and the bob, so there is no skeleton and no CPU animation cost.
- The scene also has a perspective chase camera behind the army, directional light, fog, a green track, and two translucent 3D gates with `Label3D` numbers ("+12", "x2").

![spike screenshot](img/3d-spike.png)

(Native, Xvfb llvmpipe, 540×960, 150 allies and 300 enemies.)

## Measurements

| Run | Renderer | Figures | FPS |
|---|---|---|---|
| Native, Xvfb | llvmpipe (CPU) | 10 | 21 |
| Native, Xvfb | llvmpipe (CPU) | 450 | 7-10 |
| Web, Chromium headless, 390×844 @3× mobile context | SwiftShader (CPU) | 450 | 7.5 |
| Same, `--use-angle=gl-egl` | Intel HD Graphics 630 (KBL GT2) | 450 | 38-58, mostly 55-58 |
| Same, `--use-angle=vulkan` | Intel HD Graphics 630 | 450 | 34-43 |
| Same, `--use-angle=gl-egl` | Intel HD Graphics 630 | 1000 | 52-57 |

The host load average was 22-29 from other projects throughout.

## Conclusions

1. 3D works on the pinned engine and renderer with no external art. ADR-0004 needs no change.
2. Instanced crowds are cheap: going from 450 to 1000 figures cost nothing measurable. The limit is pixel fill at 3× DPR, not the number of figures.
3. CPU renderers (llvmpipe, SwiftShader) are 5-8× too slow to judge performance. GPU performance checks must use Chromium with `--enable-gpu --ignore-gpu-blocklist --use-angle=gl-egl` on the host's Intel GPU. Correctness tests can stay on CPU rendering.
4. A 2017 desktop integrated GPU is a reasonable stand-in for a mid-range phone, but not proof. A real phone test against the deployed URL is still needed.

## Not tested

Particles, shadows (left off; blob shadows planned), MSAA cost, a real phone, iOS Safari, audio.
