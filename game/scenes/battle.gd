extends Node3D
## Composes the authoritative BattleWorld, the shared InputController and the view3d parts
## (docs/contracts/battle.md "Scene API"). The view never writes game state.

const PARTS: Array[String] = ["res://view3d/arena_view.gd", "res://view3d/crowd_view.gd", "res://view3d/gate_view.gd", "res://view3d/hud.gd", "res://audio/battle_audio.gd"]
## Fixed fixtures selectable by `?scenario=` (web) or `--scenario=` (native).
## heavy (v2): 1000 allies under a sustained stream of 200-soldier groups, held at the
## alive-enemy cap, plus brutes and giants (ADR-0011 perf, ADR-0015 target).
## defeat: one soldier against a fast group, for a deterministic defeat -> Retry check.
const SCENARIOS: Dictionary = {
	"heavy": {"allies": 1000, "waves": [{"events": [
		{"t": 0, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 60, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 120, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 180, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 240, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 300, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 360, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 420, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 480, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 540, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 600, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 660, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 720, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 780, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 840, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 900, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 960, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 1020, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 1080, "kind": "group", "count": 200, "x": 2500, "speed": 150},
		{"t": 1140, "kind": "group", "count": 200, "x": 7500, "speed": 150},
		{"t": 300, "kind": "group", "count": 12, "x": 5000, "speed": 110, "enemy": "brute"},
		{"t": 600, "kind": "group", "count": 6, "x": 5000, "speed": 90, "enemy": "giant"},
		{"t": 0, "kind": "strip", "panels": [["add", 5], ["mul", 2]]},
	]}]},
	"defeat": {"allies": 1, "waves": [{"events": [
		{"t": 0, "kind": "group", "count": 60, "x": 5000, "speed": 150},
	]}]},
}

var world: BattleWorld = BattleWorld.new()
var input_controller: InputController
var harness_mode: bool = false:
	set(value):
		harness_mode = value
		if value:
			_set_screen("playing")
var seed: int = 1

var _views: Array[Node] = []
var _hud: Node
var _screen: String = "start"
var _frame_events: Array[Dictionary] = []
var _fixture: Dictionary = {}
var _perf: bool = false
var _perf_frames: int = 0
var _perf_time: float = 0.0
var _perf_sim_usec: int = 0
var _perf_ticks: int = 0
var _perf_view_usec: int = 0


func _ready() -> void:
	Engine.physics_ticks_per_second = 60
	input_controller = get_node("InputController") as InputController
	input_controller.target_changed.connect(_on_target_changed)
	var scenario: String = _scenario_name()
	if SCENARIOS.has(scenario):
		_fixture = (BattleWorld.parse_fixture(SCENARIOS[scenario]) as Dictionary).get("fixture", {})
		_perf = true
	world.reset(seed, _fixture)
	for path: String in PARTS:
		if ResourceLoader.exists(path):
			var node: Node = (load(path) as GDScript).new()
			add_child(node)
			node.call("bind", world)
			_views.append(node)
			if node.has_signal("start_pressed"):
				_hud = node
				node.connect("start_pressed", _on_start)
				node.connect("retry_pressed", _on_retry)
	_set_screen("playing" if (_perf or harness_mode) else "start")


func _physics_process(_delta: float) -> void:
	if harness_mode or _screen != "playing":
		return
	var started: int = Time.get_ticks_usec()
	_frame_events.append_array(advance_ticks(1))
	_perf_sim_usec += Time.get_ticks_usec() - started
	_perf_ticks += 1


## v7 perf: catch-up steps per frame. At a healthy frame rate a slow frame may catch up only a few
## ticks (no hitch snowball); on a chronically slow device (< SLOW_FPS) it catches up fully so the
## game keeps time. Real time only: the harness steps exact ticks.
const CATCHUP_STEPS: int = 3
const SLOW_CATCHUP_STEPS: int = 8
const SLOW_FPS: float = 20.0


func _process(delta: float) -> void:
	var fps: float = Engine.get_frames_per_second()
	Engine.max_physics_steps_per_frame = SLOW_CATCHUP_STEPS if fps > 0.0 and fps < SLOW_FPS else CATCHUP_STEPS
	var view_started: int = Time.get_ticks_usec()
	for v: Node in _views:
		v.call("refresh", _frame_events)
	_perf_view_usec += Time.get_ticks_usec() - view_started
	_frame_events = []
	if _screen == "playing" and world.state.phase == "defeat" and not harness_mode:
		_set_screen("result")
	if _perf:
		_perf_frames += 1
		_perf_time += delta
		if _perf_time >= 1.0:
			print("PERF fps=%.1f sim_ms=%.3f allies=%d enemies=%d view_ms=%.3f" % [_perf_frames / _perf_time, _perf_sim_usec / 1000.0 / maxi(_perf_ticks, 1), world.state.allies.size(), world.state.alive_enemy_count(), _perf_view_usec / 1000.0 / maxi(_perf_frames, 1)])
			_perf_view_usec = 0
			_perf_frames = 0
			_perf_time = 0.0
			_perf_sim_usec = 0
			_perf_ticks = 0


func advance_ticks(n: int) -> Array[Dictionary]:
	var all_events: Array[Dictionary] = []
	for _i: int in n:
		all_events.append_array(world.step())
	if harness_mode:
		_frame_events.append_array(all_events)
	return all_events


func restart(new_seed: int = -1) -> void:
	seed = seed + 1 if new_seed == -1 else new_seed
	world.reset(seed, _fixture)
	input_controller.clear()
	world.set_target_x(-1)
	_frame_events = []
	for v: Node in _views:
		if v.has_method("on_restart"):
			v.call("on_restart")
	if harness_mode or _screen != "start":
		_set_screen("playing")


func observation() -> Dictionary:
	var s: BattleState = world.state
	var size: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(540, 960)

	var groups: Array = []
	for g: EnemyGroup in s.groups:
		groups.append({"id": g.id, "count": g.soldiers.size(), "x": _norm(g.x, BattleRules.TRACK_W), "z": _norm(g.z, BattleRules.SPAWN_Z),
			"engaged": g.engaged, "kind": BattleRules.KIND_NAMES[g.kind]})
	var strips: Array = []
	for st: GateStrip in s.strips:
		# ADR-0021: what the player sees now: slid boundaries, the op showing on a flip panel, golden state.
		var offset: int = st.offset_at(s.tick)
		var panels: Array = []
		var k: int = st.panels.size()
		for j: int in k:
			var p: GatePanel = st.panels[j]
			var x0: int = p.x0 + (offset if j > 0 else 0)
			var x1: int = p.x1 + (offset if j < k - 1 else 0)
			var act: Array = st.active_op(j, BattleRules.ALLY, s.tick)
			var row: Dictionary = {"x0": _norm(clampi(x0, 0, BattleRules.TRACK_W), BattleRules.TRACK_W),
				"x1": _norm(clampi(x1, 0, BattleRules.TRACK_W), BattleRules.TRACK_W), "op": String(act[0]), "n": int(act[1])}
			if p.flip_period > 0:
				row["flip"] = true
			if p.golden:
				row["golden"] = true
				row["claimed"] = p.claimed_team
			panels.append(row)
		var strip_row: Dictionary = {"id": st.id, "z": _norm(st.z, BattleRules.SPAWN_Z), "panels": panels, "ally_crossed": st.ally_crossed}
		if st.slide_amp > 0:
			strip_row["sliding"] = true
		strips.append(strip_row)
	var shells: Array = []
	for i: int in s.shells.size():
		shells.append({"x": _norm(s.shells.x[i], BattleRules.TRACK_W), "z": _norm(s.shells.z[i], BattleRules.SPAWN_Z), "fuse": s.shells.fuse[i]})
	var fork_obs: Variant = null
	if s.fork != null:
		var routes: Array[String] = []
		for route_id: int in s.fork.routes:
			routes.append(BattleRules.ROUTE_NAMES[route_id])
		fork_obs = {"z": _norm(s.fork.z, BattleRules.SPAWN_Z), "routes": routes}
	return {
		"tick": s.tick, "viewport": [int(size.x), int(size.y)], "phase": s.phase, "wave": s.wave,
		"kills": s.kills, "ally_losses": s.ally_losses, "over": s.phase == "defeat",
		"allies": {"count": s.allies.size(), "x": _norm(s.squad_x, BattleRules.TRACK_W), "half_width": _norm(s.ally_half_w(), BattleRules.TRACK_W)},
		"groups": groups, "strips": strips, "shells": shells,
		"streak": s.streak, "frenzy_ticks": s.frenzy_ticks,
		"clashing": s.clashing(), "fork": fork_obs,
		"route": _route_name(s.route), "wave_route": _route_name(s.wave_route),
		"bounty": s.bounty_id != -1,
		"branch": _branch_obs(s),
		"branch_z": _norm(s.branch_z, BattleRules.SPAWN_Z) if s.branch != -1 else null,
	}


## ADR-0023: the branch road the army is on ([x0, x1] normalized, the reachable track) or null.
func _branch_obs(s: BattleState) -> Variant:
	if s.branch == -1:
		return null
	var span: Vector2i = BattleState.branch_span(s.branch, s.branch_k)
	return [_norm(span.x, BattleRules.TRACK_W), _norm(span.y, BattleRules.TRACK_W)]


func _route_name(route: int) -> Variant:
	if route < 0:
		return null
	return BattleRules.ROUTE_NAMES[route]


func _norm(v: int, d: int) -> float:
	return snappedf(float(v) / float(d), 0.0001)


func _set_screen(name: String) -> void:
	_screen = name
	if _hud != null:
		_hud.call("show_screen", name)


func _on_start() -> void:
	_set_screen("playing")


func _on_retry() -> void:
	restart()
	_set_screen("playing")


func _on_target_changed(target_x: int) -> void:
	if _screen == "playing":
		world.set_target_x(target_x)


func _scenario_name() -> String:
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('scenario') || ''", true)
		return String(q) if q != null else ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--scenario="):
			return a.get_slice("=", 1)
	return ""
