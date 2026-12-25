export const meta = {
  name: 'stick-foundation-and-sims',
  description: 'Seven teams in separate worktrees build the shared kit, the shell and three mode simulations, each reviewed and fixed',
  phases: [
    { title: 'Build', detail: 'kit crowd, roads, UI, audio; knot, trek, tug sims' },
    { title: 'Review', detail: 'independent reviewer per stage' },
    { title: 'Fix', detail: 'fix what the reviewer proved' },
  ],
}

const REPO = '/home/user/stick-battle-game'
const BASE = args.base
const GODOT = `${REPO}/.tools/godot/4.7.2/godot`
const KICK = `Read ${REPO}/.agents/skills/poteto-mode/worker.md before anything else.`

const head = (t) => `${KICK}

GOAL OF THE WHOLE RUN: the owner found the stick-army runner "a little bit boring" and asked for bold new directions. We are building three new game modes (Roadknot Rally, Switchback Hunt, Tug of Gates) on a shared kit behind a mode-select shell (docs/adr/0024-modes-shell-and-kit.md). Quality bar: something a person would enjoy looking at and playing on a phone, not a grey box.

YOUR WORKTREE: ${t.wt} (branch ${t.branch}, based on ${BASE}). cd there first. Every file you read, write, run and commit is inside it. Never touch ${REPO} itself or another worktree, never push, merge or rebase.
GODOT: ${GODOT} (absolute path; it is not in the worktree). First command: ${GODOT} --headless --path game --import
READ FIRST (binding): docs/contracts/modes.md${t.spec ? `, then ${t.spec}` : ''}.
`

const RULES = `
WORKING RULES:
- Typed GDScript everywhere. Comments say why, not what.
- Run only your own tests (--filter=<your file prefix>). Do not run the whole suite, make check, exports or web tests. Keep rendered (xvfb) runs to a handful and short: the machine has 4 cores shared with six other workers. Never leave a Godot process running.
- Look at every screenshot you take with the Read tool and say what you saw.
- Commit your work to your branch in small commits (git add only your paths). Uncommitted work is lost.
- Write a short README.md in your folder that tells the next worker exactly how to use what you built (public API with one example each, commands to run).
`

const BUILD_SCHEMA = { type: 'object', properties: {
  status: { type: 'string', enum: ['PASS', 'ISSUES', 'BLOCKED'] },
  summary: { type: 'string' },
  commits: { type: 'array', items: { type: 'string' } },
  commands: { type: 'array', items: { type: 'string' } },
  screenshots: { type: 'array', items: { type: 'string' } },
  defects: { type: 'array', items: { type: 'string' } },
  api_notes: { type: 'string' },
}, required: ['status', 'summary', 'commits', 'commands', 'screenshots', 'defects', 'api_notes'] }

const REVIEW_SCHEMA = { type: 'object', properties: {
  verdict: { type: 'string', enum: ['PASS', 'ISSUES'] },
  issues: { type: 'array', items: { type: 'object', properties: {
    severity: { type: 'string', enum: ['blocker', 'major', 'minor'] },
    where: { type: 'string' }, problem: { type: 'string' }, fix: { type: 'string' } },
    required: ['severity', 'where', 'problem', 'fix'] } },
  praise: { type: 'string' },
}, required: ['verdict', 'issues', 'praise'] }

const TEAMS = [
  { key: 'kit-crowd', stages: [{ key: 'build', owns: 'game/kit/view/stick_crowd.gd, game/kit/view/stick_crowd*.gdshader, game/kit/view/kit_fx.gd, game/kit/view/kit_badge3d.gd (plus helper files with those prefixes), game/kit/view/README_crowd.md, game/kit/dev/crowd_gallery.gd + .tscn, game/kit/tests/test_kit_crowd*.gd, game/kit/tests/test_kit_fx*.gd',
    task: `YOUR PART: the kit's 3D figure layer: StickCrowd, KitFx and KitBadge3D, as described in the contract section "Kit: view".
- Read game/view3d/stick_mesh.gd, game/view3d/stick.gdshader and skim game/view3d/crowd_view.gd for how the existing runner draws 1000 animated sticks (MultiMesh, vertex-shader animation, bulk buffer writes, GL Compatibility renderer, web). You may call StickMesh's builders or write a new mesh builder of your own; do not edit files outside your paths.
- StickCrowd must be generic: it knows nothing about any game. Per figure: position, yaw (figures face any direction; roads run every way), scale, colour, pose (IDLE, WALK, SHOOT, MELEE, CARRY, CHEER at least), phase, flash. Give figures a chunky toy silhouette with a dark outline or rim so blue (#2F7DFF) reads on grass and red (#F0433A) reads on a dirt road when a 1 m figure is only 18 to 40 px tall. Support a per-figure "kind" look for at least: plain soldier, brute (bigger, armoured), flag-bearer (carries a tall team flag), carrier (arms up). A hat or marker MultiMesh is fine.
- Death pops from a capped pool; KitFx tracers, sparks, dust, ground rings, floating text with merging; KitBadge3D count badges and gate signs (op, value, charge pips, optional two lamps) using the kit font at game/kit/ui/fonts/Fredoka-700.ttf.
- crowd_gallery scene: a ground plane, a north-up camera pitched about 55 degrees, 300 figures in mixed poses, kinds and both team colours walking in a few conga lines, with badges, a gate sign, tracers and a few pops; supports -- --shot=<abs png> --shot-ticks=<n>. Take screenshots at 540x960 and iterate on the look until it has charm and reads at a glance.
- Tests: buffer size and contents for N figures, pool caps, pose and kind packing, no growth of node count per frame, text merge.` }] },
  { key: 'kit-roads', stages: [{ key: 'build', owns: 'game/kit/view/road_view.gd, game/kit/view/road_*.gdshader, game/kit/view/kit_camera.gd, game/kit/view/README_roads.md, game/kit/dev/road_gallery.gd + .tscn, game/kit/tests/test_kit_road_view*.gd, game/kit/tests/test_kit_camera*.gd',
    task: `YOUR PART: the kit's world layer: RoadView and KitCamera, as described in the contract section "Kit: view". Read game/kit/sim/road_graph.gd first (it exists and is tested). Skim game/view3d/arena_view.gd, arena_scenery.gd and arena_ground.gdshader to see how the existing runner builds a procedural low-poly landscape that works in the GL Compatibility renderer on web.
- RoadView.build(graph, style) draws any RoadGraph as a charming low-poly diorama: ribbon roads about 1.6 m wide with a darker edge and soft shoulders, round junction pads, a textured ground (procedural shader, no image files), scattered trees, rocks and tufts that never sit on a road or pad, a sky and a warm key light with soft shadows or blob shadows. Styles: at least "meadow" (green, dirt roads) and "heath" (dark heather, pale trails, for a mountain map). set_time_of_day(0..1) shifts light and sky from noon to orange dusk to night blue.
- Node markers by kind are the modes' job; give a helper to place a simple marker mesh (camp tent, stump platform, ring, crate spot) at a node.
- highlight_edge, set_edge_broken (a visible gap with dangling rope ends), dashed_route(edges, color) (a dashed line slightly above the road along a list of edges, cheap to update every few frames), a glow for a selected branch.
- KitCamera: north-up, pitch about 55 degrees, never rotates. follow(target, dt) with smoothing and a target screen height (default 35% up the screen), frame_rect(min, max) to fit a whole map in portrait, world_to_screen, screen_to_ground, and screen_dir_to_sim(Vector2) -> Vector2i that turns a drag vector into a sim direction (screen up is sim +z).
- Draw-call budget: at most 20 for the whole diorama (MultiMesh or merged meshes). A map is about 14 x 30 m with 16 nodes and 20 roads.
- road_gallery scene: builds a sample knot (bottom camp, top camp, two routes, two dead-end spurs, a diagonal bridge), shows a highlighted edge, a broken edge and a dashed route; supports -- --shot=<abs png> --shot-ticks=<n> --style=<name> --tod=<0..1> --follow=<node id>. Take screenshots at 540x960 of the whole map and of a follow view, in both styles and at dusk, and iterate until it looks like a place you want to walk through.
- Tests: mesh exists per edge, scenery keeps off roads, dashed route segment count, camera maths (screen_dir_to_sim up is +z; world_to_screen round trip), draw-call or node-count ceiling.` }] },
  { key: 'kit-ui', stages: [
    { key: 'build', owns: 'everything under game/kit/ui/ (the fonts folder exists; keep it), game/kit/dev/ui_gallery.gd + .tscn, game/kit/tests/test_kit_ui*.gd',
      task: `YOUR PART: the UI kit, as described in the contract section "Kit: UI". Design source: docs/evidence/design-panel-2026-12-25/pitch-ui-ux.md (read it; build its thin slice: tokens, the widgets the contract lists, UiRunHud, UiResultCard, briefing and pause sheets). The existing runner HUD at game/view3d/hud.gd shows how this repo builds Controls in code and honours the display safe area; do not edit it.
- Canvas is 540x960 with stretch mode canvas_items and aspect expand, so layouts must anchor: top bands to the top, the thumb zone to the bottom, and the world window grows on tall phones.
- UiTokens holds every colour, size and the two Fredoka fonts (load the .ttf files; set them through a Theme so every widget picks them up). Chunky, toy-like, high contrast: 4 px Ink borders, a 6 px lip under pressables that collapses on press, pills and cards with the radii in the contract, digits that do not jitter when they change.
- Every widget is one small script with a plain data API (set_value, set_text, set_enabled...) and no knowledge of any game. Icons are _draw strokes.
- UiRunHud.apply(frame) accepts a Dictionary with optional keys so each mode fills only what it has: tug (0..1000), left_badge {count, team, label}, right_badge {...}, objective {text, cur, max}, timer {text, urgent}, chip {text, tone}, hearts {cur, max}, segments [{label, value, color}], toasts via push_toast(text, tone), actions [{id, text, enabled, hold, badge}]. Document the final keys in game/kit/ui/README.md with one worked example.
- UiResultCard renders the RunResult dictionary in the contract. Make it the best screen in the game: headline slam, a plain cause sentence, three medals with thresholds printed, stats, a timeline strip with marks, the next-medal line, RETRY largest, MENU beside it.
- ui_gallery scene: with -- --page=<widgets|hud|result|briefing|pause> it shows that page with realistic sample data over a mid-tone gradient standing in for a game world, and saves -- --shot=<abs png>. Take a screenshot of every page at 540x960 and also the hud page at 390x844 (--resolution 390x844), look at each, and iterate until the type is crisp, nothing overlaps or clips, and it has real charm.
- Tests: tokens present, hit targets at least 72 px, apply() with missing keys does not error, result card accepts a minimal and a full RunResult, signals fire on press (simulate with the button's pressed signal or _gui_input).` },
    { key: 'shell', owns: 'game/kit/nav.gd, game/kit/modes.gd, game/kit/profile.gd, everything under game/shell/, game/project.godot (only run/main_scene), game/view3d/hud.gd and game/scenes/battle.gd (only the minimal MENU hook described below), harness/web/test_web_smoke.py (only the URL), game/kit/tests/test_kit_nav*.gd, game/tests/test_shell*.gd',
      task: `YOUR PART: the shell (title and mode select), KitNav, KitModes and KitProfile, as described in the contract sections "Kit: navigation and profile" and "Shell". The UI kit was just built in this same worktree: read game/kit/ui/README.md and use its widgets and tokens for everything.
- res://shell/shell.tscn becomes run/main_scene in game/project.godot. Title "Stick Battle" with a lively 2D backdrop drawn in _draw (a blue and a red parade of little stick figures marching along forked roads toward each other; do not depend on game/kit/view/, which other workers are still building). PLAY opens mode select; a sound toggle; the best medal per mode from KitProfile.
- Mode select ("Crossroads"): four signboard cards in a vertical scroll or snap carousel that fits one thumb: Roadknot Rally (knot), Switchback Hunt (trek), Tug of Gates (tug), Blitz Road (classic, scene res://scenes/battle.tscn). Each card: name, a three-verb line, minutes, best medal, and a small _draw diagram that hints at the mode (a knot of roads; a zig-zag trail with a red chaser; three lanes with a gate; a straight road with gate strips). Taglines and verbs come from docs/modes/*.md. A mode whose scene does not exist yet (knot, trek, tug today) shows SOON and does not open; this must switch on by itself when the scene file appears (KitModes.available).
- Deep links: ?mode=<id> on web (JavaScriptBridge, as game/scenes/battle.gd reads ?scenario=) and --mode=<id> after -- natively open that mode at once through KitNav. Query strings must keep working inside the mode (classic reads ?scenario=).
- Classic integration, minimal: the runner's start screen and result screen each gain a MENU button (kit style is fine, any free corner) that calls KitNav.open_menu. Nothing else in the runner changes; its existing tests must still pass (run --filter=test_hud and --filter=test_battle_world to check).
- harness/web/test_web_smoke.py: make the pages it opens land on the runner as before by adding mode=classic to its URLs (keep ?scenario= working alongside). Do not run the web tests.
- Tests: KitModes registry and availability, KitProfile round trip with a temp path and with a corrupt file, KitNav.requested_mode parsing from a given arg list, shell builds without errors and lists four cards.
- Screenshots (xvfb, 540x960): the title, the mode select at rest and scrolled. Add -- --shot=<abs png> --page=<title|modes> to the shell for this. Iterate until it looks like a game you want to start.` },
  ] },
  { key: 'kit-audio', stages: [{ key: 'build', owns: 'everything under game/kit/audio/, game/kit/tests/test_kit_audio*.gd',
    task: `YOUR PART: KitAudio, as described in the contract section "Kit: audio". Read game/audio/battle_audio.gd for how this repo synthesises PCM AudioStreamWAV clips (helpers, limiter, incremental builds that avoid boot hitches on web, player pool, cooldowns); write a compact new implementation in your folder, do not edit that file.
- Sounds should be short, soft and toy-like, pleasant on phone speakers at low volume, and distinct from each other: a plucky tap, a rising confirm, a woody step, a light pew, a thud hit, a cartoon pop for a stick dying, a bright two-note chime for a good gate, a sour buzz for a bad gate, a stake-in-ground thunk for plant, a two-tone whistle, a coin pickup, a deliver jingle, a wave horn, an alarm pulse, win and lose stingers, a medal ding, a soft tick.
- A music bed: a light loop of 8 to 16 seconds (marimba-like plucks over a soft drum) in 2 or 3 layers; set_intensity(0..1) fades layers in. Built incrementally across frames, never on an event frame.
- KitProfile (game/kit/profile.gd) is being written by another worker: read sound_on / music_on through a null-safe lookup so your code works before it exists (default on), and expose set_sound_enabled / set_music_enabled for the shell to call.
- Tests: every clip name builds to a non-empty stream within its length cap, peak level under clipping, cooldown blocks a second play inside the window, pool is bounded, play of an unknown name is a no-op without errors. Also write game/kit/audio/dev_render.gd, a headless script that writes every clip and 16 s of the music bed to WAV files under an output folder given by --out=, run it once, and report clip durations and peak/RMS per clip (you cannot hear them; check the numbers are sane and the waveforms are not silent or clipped).` }] },
  { key: 'knot-sim', spec: 'docs/modes/knot.md and its source pitch docs/evidence/design-panel-2026-12-25/pitch-unifier.md', id: 'knot', Id: 'Knot', sim: true },
  { key: 'trek-sim', spec: 'docs/modes/trek.md and its source pitch docs/evidence/design-panel-2026-12-25/pitch-paths.md', id: 'trek', Id: 'Trek', sim: true },
  { key: 'tug-sim', spec: 'docs/modes/tug.md and its source pitch docs/evidence/design-panel-2026-12-25/pitch-lane-war.md', id: 'tug', Id: 'Tug', sim: true },
].map(t => ({ ...t, wt: `/home/user/wt/${t.key}`, branch: `team/${t.key}` }))

const simStages = (t) => [
  { key: 'core', owns: `everything under game/modes/${t.id}/sim/ and game/modes/${t.id}/tests/, plus game/modes/${t.id}/README.md`,
    task: `YOUR PART: the complete simulation of the ${t.id} mode, exactly as the spec says: every rule, the tick order, the commands, the events, hud(), canonical(), state_hash(), parse_fixture, the RunResult with a truthful cause sentence, and the pure forecast/prediction function the spec names. ${t.id === 'tug' ? '' : 'Use RoadGraph (game/kit/sim/road_graph.gd, read it) for every distance, route and steering decision. '}Read game/simulation/battle/battle_world.gd and troops.gd for this repo's style of integer, deterministic, struct-of-arrays simulation, and game/simulation/xorshift32.gd for randomness.
- Fixtures: parse_fixture accepts small hand-built situations (a tiny map or lane state, given counts, a gate) so each rule can be tested in a few ticks without playing a whole run.
- Tests (game/modes/${t.id}/tests/test_${t.id}_*.gd): one or more focused tests per numbered rule in the spec, using fixtures; counts never negative; caps hold; determinism (the same seed and scripted commands give the same state_hash at ticks 100, 600 and 1500 on two fresh worlds, and a different seed gives a different hash); a full scripted run reaches "won" or "lost" and produces a RunResult with every field; the forecast/prediction function matches what then happens when the situation is played out.
- Performance: a tick with the busiest plausible state must take well under 1 ms; say what you measured.
- The README lists commands, the state fields a view will read (with units), every event with its fields, and the hud() keys, so the view worker can start without reading your code.` },
  { key: 'bots', owns: `game/modes/${t.id}/sim/${t.id}_bots.gd, game/modes/${t.id}/dev/, game/modes/${t.id}/sim/${t.id}_rules.gd (numbers only), tests for the bots, and the README`,
    task: `YOUR PART: the bots and the balance of the ${t.id} mode. The simulation was just built in this worktree (read game/modes/${t.id}/README.md and the sim).
- game/modes/${t.id}/sim/${t.id}_bots.gd: the bots the spec names under "Bots and acceptance", each a small object with next_commands(world) -> Array[Dictionary] that speaks only the mode's commands. One of them (the strongest) is also the demo bot the mode scene will use for --auto.
- game/modes/${t.id}/dev/${t.id}_batch.gd: a headless SceneTree script (run with ${GODOT} --headless --path game -s res://modes/${t.id}/dev/${t.id}_batch.gd -- --seeds=1-30 --bot=<name|all>) that plays whole runs and prints the table the spec asks for, plus per-run lines with seed, outcome, end tick, score and the cause sentence.
- Then tune: run the sweep, compare with the spec's bands, and change numbers in ${t.id}_rules.gd (never the rules) until every band holds. Work like an experimenter: change one thing, rerun, keep a short log of what each change did. If a band cannot hold without a rule change, stop tuning that band and report exactly why with the numbers.
- Read 5 full runs of the strongest bot as a story (print a compact event timeline) and answer honestly in your report: is there a real decision every few seconds, does the spec's "Fun checklist" happen, and where does the run go flat? Propose up to 3 number or content changes for flat stretches and apply the ones that keep the bands.
- Keep every sim test passing (--filter=test_${t.id}_); update a test only when a tuned number changed its expected value, never to hide a rule break.
- Add the final table and the tuning log to the README.` },
]

const stagesOf = (t) => t.sim ? simStages(t) : t.stages

async function runStage(t, s) {
  const label = `${t.key}:${s.key}`
  const build = await agent(`${head(t)}\nYOU OWN (edit nothing else): ${s.owns}\n\n${s.task}\n${RULES}\nREPORT: status PASS only if everything you built works and your own tests pass at your last commit; ISSUES if something is unfinished (list it in defects); BLOCKED only if you could not proceed. api_notes: the handful of calls the next worker needs.`,
    { label: `build ${label}`, phase: 'Build', schema: BUILD_SCHEMA })
  if (!build) return { stage: s.key, build: null }
  const review = await agent(`${head(t)}\nYou are an INDEPENDENT REVIEWER of the stage "${label}". Do not edit or commit anything. The builder owned: ${s.owns}\nThe builder's task was:\n${s.task}\n\nThe builder's own report (claims, not facts): ${JSON.stringify(build)}\n\nDo this:\n1. git log --oneline ${BASE}..HEAD and read the code the stage added (git diff ${BASE}..HEAD -- <its paths>), in full where it is logic.\n2. Run its tests yourself (--filter on its test prefix) and any gallery, batch or preview command it documents; for anything visual take fresh screenshots at 540x960 and LOOK at them.\n3. Check the work against docs/contracts/modes.md${t.spec ? ' and the spec, rule by rule' : ''}: missing pieces, rule mistakes, wrong numbers in the HUD data, nondeterminism (floats, engine RNG, dictionary iteration order that changes results), per-frame allocation in hot paths, untyped code, things that will break a web export (threads, missing files, dev-only classes referenced from shipped code).\n4. For visual work judge as a demanding art director looking at a phone: is it readable in half a second, is there hierarchy, does it have charm, does anything overlap, clip or look like a debug view? Say exactly what to change (sizes, colours, positions).\n5. For simulation work try to break it: odd fixtures, zero counts, caps, simultaneous events, and read the bot table sceptically.\nReport every issue you can prove with where (file:line or screenshot path), the problem with evidence, and a concrete fix. severity: blocker = wrong or broken for a player or the next worker; major = clearly worse than it should be; minor = polish. verdict PASS only when there is no blocker or major issue.\nWORKING RULES: targeted tests only, short rendered runs, never leave Godot running; 4 shared cores.`,
    { label: `review ${label}`, phase: 'Review', schema: REVIEW_SCHEMA })
  const todo = review ? review.issues.filter(i => i.severity !== 'minor') : []
  const minor = review ? review.issues.filter(i => i.severity === 'minor') : []
  if (!review || (!todo.length && !minor.length)) return { stage: s.key, build, review, fix: null }
  const fix = await agent(`${head(t)}\nYOU OWN (edit nothing else): ${s.owns}\n\nYOUR PART: a fix round on the stage "${label}". The original task was:\n${s.task}\n\nAn independent reviewer proved these issues. Fix every blocker and major one at its root, and each minor one that takes a few minutes:\n${JSON.stringify(review.issues, null, 1)}\n\nFor each issue: reproduce it first, fix it, add or adjust a test where it is logic, and for visual issues retake the screenshot and look at it. If you disagree with an issue, say why with evidence instead of changing code.\n${RULES}\nREPORT: status PASS only if every blocker and major issue is fixed and your tests pass at your last commit; list anything left in defects, each with the reviewer's issue it came from.`,
    { label: `fix ${label}`, phase: 'Fix', schema: BUILD_SCHEMA })
  return { stage: s.key, build, review, fix }
}

const results = await parallel(TEAMS.map(t => async () => {
  const out = []
  for (const s of stagesOf(t)) {
    const r = await runStage(t, s)
    out.push(r)
    if (!r.build || r.build.status === 'BLOCKED') { log(`${t.key}:${s.key} blocked; later stages of this team skipped`); break }
  }
  log(`${t.key} done`)
  return { team: t.key, branch: t.branch, worktree: t.wt, stages: out }
}))
return results
