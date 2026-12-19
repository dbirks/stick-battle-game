# Godot MCP bake-off (time-boxed)

Date: 2026-12-19 UTC. Engine: Godot 4.7.2 stable (`ed1daf0bf`). Fixture: a scratch Node2D circle moving +1 px per physics frame; rendered runs used Xvfb. All clones, builds, fixtures, logs, and screenshots were under `/tmp/claude-1000/mcp-eval/`; no user MCP config or global package install was changed.

Status meanings: **PASS** = observed for the stated scope; **FAIL** = observed failure or missing required capability; **NOT TRIED** = not runtime-tested (including documentation-only claims). A PASS never includes the diagnostic OREBRON shim as a clean candidate result.

## Pinned candidates and setup

| Candidate | Commit SHA | Latest release | License | Stated Godot support | Last commit | Runtime | Observed setup |
|---|---|---|---|---|---|---|---|
| OREBRON/godot-mcp | `ff65bf18f128dbf471336b9710b9ddfe468ca7ce` | none (latest-release API 404) | no LICENSE file / API 404 | README: 4.4+; claims testing on 4.7.2 | 2026-12-10T08:06:38+03:00 | Go binary + GDScript addon | `go build` -> `orebron_build_elapsed=4.151 s` (cached modules; initial downloads extra) |
| satelliteoflove/godot-mcp | `aba039476b37749b63e1c6e2e7deae67a35f73c8` | `godot-mcp-v4.3.0` | MIT | README: 4.5+ | 2026-11-16T16:09:50-05:00 | Node 20+ + GDScript editor addon | `npm install --ignore-scripts --no-audit --no-fund` -> `added 174 packages in 14s`; `dist` absent |
| mrf/godot-stagehand | HEAD `a7c8a7acb764c4140c446af0dd3bc86d60d7282b` | `v0.5.3` (tag `97387c01cbaf3843c1712a7ed47c7d823755e910`) | MIT | docs: 4.3–4.7 | 2026-11-22T16:16:54-08:00 | Go binary + GDScript addon | HEAD `go build` -> `33.517 s`; HEAD `setup` -> `0.036 s` |

Satellite's package scripts (`build`: `tsc && npm run build-info && npm run copy-addon`) are required to produce `dist`; I did not run them. Its install docs require an editor addon, so it was not one of the two runtime candidates. Satellite's `godot-mcp-v4.3.0` tag is `d25dfbb1684e890c4f24ec8e761126aa1e907c3d`, not HEAD; no runtime claim is made for either.

## Commands (full invocations; call lists and logs are in scratch)

- **O1 (unmodified OREBRON):** `MCP_EVAL_USER_DIR=/tmp/claude-1000/mcp-orebron-Gdh73O xvfb-run -a -s '-screen 0 1280x1024x24' python3 /tmp/claude-1000/mcp-eval/mcp_driver.py --command '/tmp/claude-1000/mcp-eval/godot-mcp-orebron -project /tmp/claude-1000/mcp-eval/fixture -godot /tmp/claude-1000/mcp-eval/godot-wrapper.sh -tools project,game' --calls /tmp/claude-1000/mcp-eval/orebron-calls.json --log /tmp/claude-1000/mcp-eval/orebron-run.log`
- **O2 (diagnostic only):** `MCP_EVAL_USER_DIR=/tmp/claude-1000/mcp-orebron-compat-HmjMY9 xvfb-run -a -s '-screen 0 1280x1024x24' python3 /tmp/claude-1000/mcp-eval/mcp_driver.py --command '/tmp/claude-1000/mcp-eval/godot-mcp-orebron -project /tmp/claude-1000/mcp-eval/fixture -godot /tmp/claude-1000/mcp-eval/godot-orebron-compat-wrapper.py -tools project,game' --calls /tmp/claude-1000/mcp-eval/orebron-calls.json --log /tmp/claude-1000/mcp-eval/orebron-compat.log`
- **S1 (Stagehand rendered, HEAD build):** `MCP_EVAL_USER_DIR=/tmp/claude-1000/mcp-stagehand-head-driver-UdDJGM TMPDIR=/tmp/claude-1000 xvfb-run -a -s '-screen 0 1280x1024x24' python3 /tmp/claude-1000/mcp-eval/mcp_driver.py --command '/tmp/claude-1000/mcp-eval/godot-stagehand-head' --calls /tmp/claude-1000/mcp-eval/stagehand-head-calls.json --log /tmp/claude-1000/mcp-eval/stagehand-head-run.log --timeout 90`
- **S2 (Stagehand isolation, HEAD build):** `MCP_EVAL_USER_DIR=/tmp/claude-1000/mcp-stagehand-head-isolation-driver-5DLCSP TMPDIR=/tmp/claude-1000 python3 /tmp/claude-1000/mcp-eval/mcp_driver.py --command '/tmp/claude-1000/mcp-eval/godot-stagehand-head' --calls /tmp/claude-1000/mcp-eval/stagehand-head-isolation-calls.json --log /tmp/claude-1000/mcp-eval/stagehand-head-isolation.log --timeout 90`

The Stagehand wrapper only added the required fresh `--user-data-dir`; it did not change Stagehand or the addon. O2 additionally translated OREBRON's positional scene argument to Godot 4.7.2's `--scene`; therefore O2 is not a clean PASS.

## Candidate × criterion

| Candidate | Criterion | Status | One-line evidence (command -> observed output) |
|---|---|---|---|
| OREBRON | Launch and cleanup | PASS | O1 `game_run` -> `status.running=true, pid=4059395`; `game_stop` -> `stopped=true` (process only; bridge remained `waiting`). |
| OREBRON | Real nonblank screenshot | FAIL | O1 `game_screenshot` -> `GAME_NOT_CONNECTED`; O2 diagnostic -> `image/png`, decoded 320x240, `colors=2 mean=0.479372 stddev=0.0302907`. |
| OREBRON | Exact frame stepping | FAIL | O1 `game_time(step,5)` -> `GAME_NOT_CONNECTED`; O2 diagnostic reset to x=40 then two 5-frame steps -> `Vector2(45, 120)` both times. |
| OREBRON | Touch/drag input | FAIL | O1 `tools/list` -> 17 tools; `game_input` schema has action/key/mouse only, no touch/drag (runtime touch NOT TRIED). |
| OREBRON | Works without editor | FAIL | O1 `project_info` -> `editor.connected=false`, but live `game_time` -> `GAME_NOT_CONNECTED`; O2 works only with the CLI shim. |
| OREBRON | Per-instance isolation | NOT TRIED | Only one game per server was tested; random port/token are documented, but two-instance port and user-dir isolation are unverified. |
| Satellite | Launch and cleanup | NOT TRIED | Editor-dependent architecture; no editor/game runtime launch was attempted. |
| Satellite | Real nonblank screenshot | NOT TRIED | No editor screenshot or game screenshot was attempted. |
| Satellite | Exact frame stepping | NOT TRIED | README/docs claim freeze/step, but no Godot runtime step was attempted. |
| Satellite | Touch/drag input | NOT TRIED | Input docs describe actions/keys/relative mouse, not absolute touch; no touch runtime test. |
| Satellite | Works without editor | FAIL | `docs/architecture.md` requires server ↔ editor addon ↔ game; no editor was available. |
| Satellite | Per-instance isolation | NOT TRIED | Docs describe one client per editor; no isolation run. |
| Stagehand | Launch and cleanup | PASS | S1 `godot_launch` -> engine `4.7.2-stable`, `pid=134174`, `port=9186`; `godot_disconnect` -> `disconnected=true`; PID was stopped. |
| Stagehand | Real nonblank screenshot | PASS | S1 `godot_screenshot` -> `image/png`; decoded 320x240 PNG, `identify` -> `colors=2 mean=0.479372 stddev=0.0302907`. |
| Stagehand | Exact frame stepping | FAIL | S1 `tools/list` -> 32 tools with no exact-step tool; `docs/tools.md` says replay is wall-clock, not frame-perfect (runtime step NOT TRIED). |
| Stagehand | Touch/drag input | PASS | S1 `godot_touch` begin/move/end -> `success=true`; `Main.touch_events=3`, `last_touch_position=Vector2(100,140)`. |
| Stagehand | Works without editor | PASS | S1 `godot_launch` (no editor started) -> `engine_version=4.7.2-stable (official)`; `godot_get_tree` -> live `/root/Main/Circle`. |
| Stagehand | Per-instance isolation | PASS | S2 two launches -> ports `9736`/`9252`, distinct user dirs `...userdata-4112254580`/`...userdata-916391732`; both `connected=true`, disconnects succeeded, PIDs stopped. |

## Diagnosis and recommendation

A direct Godot 4.7.2 CLI check loaded `res://main.tscn` when OREBRON supplied the harness as a positional scene; adding `--scene res://.godot/godot_mcp/run/harness.tscn` loaded the harness. This explains O1's `GAME_NOT_CONNECTED` and is a pinned-commit compatibility failure, not a fixture parse error.

**No MCP needed for Milestone 0, because** OREBRON's pinned commit does not connect on Godot 4.7.2 without an evaluation-only CLI shim; Stagehand passes screenshot, native touch/drag, editor-less launch, and isolation checks but has no exact frame-step tool; and Satellite remains editor-dependent and untested at runtime. No candidate covers all required criteria, so the ADR-0006 deterministic loopback baseline remains the smallest appropriate choice. Stagehand could be reconsidered later only for visual/touch workflows, not as a replacement for exact stepping.

## Limitations / unverified

- Satellite was documentation/schema inspected only; its install scripts were not run.
- OREBRON two-instance isolation and native touch were not verified; O2 is diagnostic, not an adoption result.
- Stagehand exact stepping was not runtime-tested because the tool is absent; native MCP touch was tested in the fixture, not in a mobile browser.
- All launched Godot/MCP PIDs were checked stopped; other workers' processes were left untouched.
