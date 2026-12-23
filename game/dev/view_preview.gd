extends Node3D
## Dev-only preview for view workers (contract "View"). Builds a sample battle state by hand,
## or runs the real sim with --live, mounts whichever view3d parts exist, and can save a screenshot.
## Args after `--`: --shot=<abs png path> --ticks=<n> --live --seed=<n> --frenzy

const PARTS: Array[String] = ["res://view3d/arena_view.gd", "res://view3d/crowd_view.gd", "res://view3d/gate_view.gd", "res://view3d/hud.gd"]

var world := BattleWorld.new()
var views: Array[Node] = []
var shot_path: String = ""
var frames: int = 0
var live: bool = false
var frenzy: bool = false  # --frenzy: hold state.frenzy_ticks up (ADR-0021 look review)

func _ready() -> void:
	var ticks: int = 0
	var seed: int = 1
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_path = a.get_slice("=", 1)
		elif a.begins_with("--ticks="):
			ticks = int(a.get_slice("=", 1))
		elif a.begins_with("--seed="):
			seed = int(a.get_slice("=", 1))
		elif a == "--live":
			live = true
		elif a == "--frenzy":
			frenzy = true
	if live:
		world.reset(seed, {"allies": 40})
		for i: int in ticks:
			world.step()
	else:
		_sample(world.state)
	for path: String in PARTS:
		if ResourceLoader.exists(path):
			var node: Node = (load(path) as GDScript).new()
			add_child(node)
			node.call("bind", world)
			views.append(node)
	if get_viewport().get_camera_3d() == null:
		var cam := Camera3D.new()
		cam.fov = 55.0
		cam.position = Vector3(0, 9, 12)
		cam.rotation_degrees = Vector3(-30, 0, 0)
		add_child(cam)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-55, -30, 0)
		add_child(sun)
	print("PREVIEW allies=%d groups=%s strips=%d bullets=%d" % [world.state.allies.size(), str(world.state.groups.map(func(g: EnemyGroup) -> int: return g.soldiers.size())), world.state.strips.size(), world.state.bullets.size()])

func _process(_delta: float) -> void:
	var events: Array[Dictionary] = []
	if frenzy:
		world.state.frenzy_ticks = BattleRules.FRENZY_TICKS
	if live and world.state.phase == "running":
		events = world.step()
	for v: Node in views:
		v.call("refresh", events)
	frames += 1
	if not shot_path.is_empty() and frames == 30:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot_path)
		print("SHOT ", shot_path)
		get_tree().quit(0)

## A hand-built mid-battle state: a big ally squad, one engaged group in melee, one approaching group, a strip, bullets.
static func _sample(s: BattleState) -> void:
	s.allies = Troops.new(BattleRules.ALLY, -1)
	s.squad_x = 5000
	var cols: int = 12
	for i: int in 96:
		s.allies.add(s.new_id(), 5000 + (2 * (i % cols) - (cols - 1)) * BattleRules.HALF_SPACING, -(i / cols) * BattleRules.SPACING, BattleRules.ALLY_HP)
	var near := EnemyGroup.new(s.new_id(), 5200, BattleRules.CONTACT_Z, 90, 0)
	near.engaged = true
	for i: int in 48:
		near.soldiers.add(s.new_id(), 5200 + (2 * (i % 10) - 9) * BattleRules.HALF_SPACING, BattleRules.CONTACT_Z + (i / 10) * BattleRules.SPACING, BattleRules.ENEMY_HP)
	for i: int in 10:
		near.soldiers.foe[i] = s.allies.id[i + 1]
		s.allies.foe[i + 1] = near.soldiers.id[i]
		near.soldiers.z[i] = BattleRules.CONTACT_Z / 2 + BattleRules.MELEE_GAP
		s.allies.z[i + 1] = BattleRules.CONTACT_Z / 2 - BattleRules.MELEE_GAP
	s.groups.append(near)
	var far := EnemyGroup.new(s.new_id(), 3000, 26000, 110, 0)
	for i: int in 80:
		far.soldiers.add(s.new_id(), 3000 + (2 * (i % 11) - 10) * BattleRules.HALF_SPACING, 26000 + (i / 11) * BattleRules.SPACING, BattleRules.ENEMY_HP)
	s.groups.append(far)
	# v2 (ADR-0016): big enemies with partial health, a boss, a pickup pad and an active weapon.
	var brutes := EnemyGroup.new(s.new_id(), 7000, 9000, 110, 0, BattleRules.BRUTE)
	for i: int in 6:
		var off: Vector2i = Formation.slot_offset(i, 6, BattleRules.KIND_SIZE[BattleRules.BRUTE])
		var b: int = brutes.soldiers.add(s.new_id(), 7000 + off.x, 9000 + off.y, BattleRules.KIND_HP[BattleRules.BRUTE], BattleRules.BRUTE)
		brutes.soldiers.hp[b] = BattleRules.KIND_HP[BattleRules.BRUTE] * (6 - i) / 6
	s.groups.append(brutes)
	var giants := EnemyGroup.new(s.new_id(), 3500, 17000, 90, 0, BattleRules.GIANT)
	for i: int in 2:
		var off: Vector2i = Formation.slot_offset(i, 2, BattleRules.KIND_SIZE[BattleRules.GIANT])
		giants.soldiers.add(s.new_id(), 3500 + off.x, 17000 + off.y, 700, BattleRules.GIANT)
	s.groups.append(giants)
	var boss := EnemyGroup.new(s.new_id(), 6000, 24000, 80, 0, BattleRules.BOSS)
	boss.soldiers.add(s.new_id(), 6000, 24000, 1800, BattleRules.BOSS)
	s.groups.append(boss)
	s.pickups.append(Pickup.new(s.new_id(), 6000, 7000, BattleRules.SPREAD))
	s.weapon = BattleRules.HEAVY
	s.weapon_ticks = 450
	s.strips.append(GateStrip.make(s.new_id(), 12000, 0, [["add", 12], ["mul", 2]]))
	s.strips.append(GateStrip.make(s.new_id(), 34000, 0, [["sub", 8], ["div", 2], ["add", 6]]))
	for i: int in 40:
		s.bullets.add(s.new_id(), 3500 + (i * 157) % 3000, 1500 + (i * 997) % 20000, s.allies.id[i])
