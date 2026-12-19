# Research notes and candidate tooling

Documentary research only. No package from this list has been installed, executed, benchmarked or security-audited for this project. Candidate claims are from linked documentation, not tested guarantees. Confirm exact versions, maintenance, licenses and local compatibility in milestone 0. Use version-pinned releases and matching Godot export templates rather than unpinned latest. Never expose debug services publicly.

## Genre and design inspiration

- [Last War: Survival App Store developer response](https://apps.apple.com/ng/app/last-war-survival/id6448786147?platform=iphone&see-all=reviews) describes arcade shooting/gate missions alongside base building.
- [Mob Control](https://play.google.com/store/apps/details?id=com.vincentb.MobControl) demonstrates crowd multiplication.
- [Crowd Evolution](https://play.google.com/store/apps/details?id=com.questbytelabs.crowdevolution) illustrates mathematical gates as genre mechanics.
- [ASA discussion of misleading gameplay advertising](https://www.asa.org.uk/news/don-t-hate-the-player-hate-the-game-play-misleading-gameplay-in-videogame-ads.html) supports the motivation to build a self-contained actual game, not an unrelated game behind an ad.
- [GDC Designing the Five Second Game](https://www.gdcvault.com/play/1015616/Designing-the-Five-Second): easy entry, a core loop with depth. Genre examples are inspiration only, never exact copies.

## Godot official references

- [GDScript reference](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html) and [static typing](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/static_typing.html).
- [Web export](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html): WebAssembly/WebGL2, Compatibility renderer, single-thread export, limitations on Godot 4 C# web export, mobile cautions.
- [CLI](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html): headless/import/export, user arguments following --, fixed fps options.
- [Physics](https://docs.godotengine.org/en/stable/tutorials/physics/physics_introduction.html) explicitly warns of non-determinism; [seeded RNG](https://docs.godotengine.org/en/stable/classes/class_randomnumbergenerator.html) provides repeatable sequences but algorithm/version changes are possible.
- [Viewport capture](https://docs.godotengine.org/en/stable/tutorials/rendering/viewports.html): render then capture texture image, not in true headless mode. [Multiple resolutions](https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html), [screen drag](https://docs.godotengine.org/en/stable/classes/class_inputeventscreendrag.html), [MultiMeshInstance2D](https://docs.godotengine.org/en/stable/classes/class_multimeshinstance2d.html).
- [External editor LSP/DAP](https://docs.godotengine.org/en/stable/tutorials/editor/external_editor.html), [scene organization](https://docs.godotengine.org/en/stable/tutorials/best_practices/scene_organization.html).

## Three MCP candidates (documentation comparison; not tested)

| Feature | [OREBRON](https://github.com/OREBRON/godot-mcp) | [Satellite of Love](https://github.com/satelliteoflove/godot-mcp) | [Godot Stagehand](https://github.com/mrf/godot-stagehand) |
|---|---|---|---|
| Game run and screenshots | Documented, rendered window required | Documented, via editor | Documented, rendered window required |
| Time control | Exact physics frame stepping claimed | Freeze, step, step-until | Wall-clock replay; frame-perfect not claimed |
| Input | Actions, key, mouse move/click | Actions, keys, joystick, relative mouse | Touch/drag, coordinate input, actions |
| Live state | Node tree/properties, waits | State digest/custom watch | Node selectors/properties, assertions |
| Editor requirement | Runtime tools can work without editor | Editor bridge | Standalone game and addon |
| Regression | GUT/gdUnit4, export and logs | Custom scenarios, use extra runner | CLI JSON scenarios, JUnit/artifacts/diffs |
| Concurrency | Process/session separation claimed; verify | Single client per editor documented | Multiple isolated launches supported; avoid shared game |
| Caveat | True native touch not documented | No absolute pointer position in documented input; editor needed | Pre-1.0 beta; replay timing is not exact |

Initial preference: evaluate OREBRON for editor-less exact-step native control; Stagehand for touch and declarative visual regression; Satellite if editor introspection is critical. Use only one necessary native bridge at first. CLI + small fixture harness remains a fallback; browser Playwright is independent. Do not install everything preemptively.

Key follow-up docs:
- [OREBRON README/tool tables](https://github.com/OREBRON/godot-mcp)
- [Satellite time control](https://github.com/satelliteoflove/godot-mcp/blob/main/docs/tools/game-time.md), [tools overview](https://github.com/satelliteoflove/godot-mcp/blob/main/docs/README.md). [Minimal Godot MCP](https://github.com/ryanmazzolini/minimal-godot-mcp) offers LSP/DAP diagnostics alongside other tooling if needed.
- Stagehand [tool reference](https://github.com/mrf/godot-stagehand/blob/main/docs/tools.md), [CLI scenarios](https://github.com/mrf/godot-stagehand/blob/main/docs/cli.md), [configuration](https://github.com/mrf/godot-stagehand/blob/main/docs/configuration.md), [security](https://github.com/mrf/godot-stagehand/blob/main/docs/security.md). Explicitly labels wall-clock replay approximate and release activation opt-in. Treat scenario files as executable code, keep unsafe mode disabled by default.
- [GUT command line](https://github.com/bitwes/Gut/blob/main/documentation/docs/Command-Line.md), [gdUnit4](https://github.com/godot-gdunit-labs/gdUnit4), [gdtoolkit](https://github.com/Scony/godot-gdscript-toolkit).

## Browser and rendering

- [Playwright mobile emulation](https://playwright.dev/python/docs/emulation), [screenshots](https://playwright.dev/python/docs/screenshots), [Touchscreen](https://playwright.dev/python/docs/api/class-touchscreen) (tap-only convenience API), [CDP session](https://playwright.dev/python/docs/api/class-cdpsession), [Chromium dispatchTouchEvent](https://chromedevtools.github.io/devtools-protocol/tot/Input/#method-dispatchTouchEvent). Simulate actual touch drags in browser rather than assume mouse-only coverage. Test Chromium plus WebKit, actual device where available.
- [Playwright Linux CI](https://playwright.dev/python/docs/ci): virtual display Xvfb for headed browser operations. A native Godot rendered session can also use a real display or compatible virtual display; validate drivers, renderer, capture. Godot --headless doesn't render. Headless *browser* can render a web canvas, depending on build and graphics setup.

## Agent research

- [Voyager (2023)](https://arxiv.org/abs/2305.16291), [project](https://voyager.minedojo.org/): task curriculum and reusable executable skills, feedback and validation. Inspiration for model planner + skill registry, not a required dependency.
- [TITAN (2025)](https://arxiv.org/abs/2509.22170), [full paper](https://arxiv.org/html/2509.22170v1): testing with state abstraction, action prioritization, reflection and bug oracles. Reported results in two evaluated commercial MMORPGs are not a guarantee for our game; potential false alarms motivate deterministic confirmation.
- [SAGE (2025, revised 2026)](https://arxiv.org/abs/2512.00560): LLM-guided exploration, regression suite selection and changed-version prioritization. Inspiration for record/replay and risk-based test prioritizing; no need to train RL for first implementation.
- [Gymnasium Env](https://gymnasium.farama.org/api/env/) and [vector environments](https://gymnasium.farama.org/api/vector/): reset, step, observations/actions, terminated/truncated, independent parallel sessions. Borrow conventions; don't require importing Gymnasium for the simple initial harness.
- [Godot RL Agents](https://github.com/edbeeching/godot_rl_agents) supports learning policies and interfaces with Python; consider later only if the decision-model adapter and heuristics are insufficient.
- [vLLM structured outputs](https://docs.vllm.ai/en/stable/features/structured_outputs/) are one possible self-hosted model-provider feature if the existing backend supports it; do not assume vLLM or any particular local model is installed. Validate JSON regardless of provider.

## Tool bake-off

Run identical POC scenarios on a clean Linux project with pinned versions. Measure successful launch/cleanup, real screenshot, input-to-state response, paused/step repeatability, scenario reset, headless run, failed assertion exit code, logging, web export, browser touch path, setup time and isolation. Keep evidence and limitations in a short report. Select the least infrastructure necessary. A working CLI fallback is better than delaying game development for an elaborate MCP evaluation.
