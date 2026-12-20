# 3D crowd spike (2026-12-20)

Throwaway feasibility check, not game code. Results: [docs/evidence/3d-spike.md](../../docs/evidence/3d-spike.md). Workers can use `stick.gdshader` and `_stick_mesh()` as a reference. Not imported by `game/`.

Run natively: `xvfb-run -a .tools/godot/4.7.2/godot --path spikes/3d-crowd -- --allies=150 --enemies=300 --shot`
