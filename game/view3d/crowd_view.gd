class_name CrowdView
extends Node3D
## Read-only, instanced renderer for the battle's soldiers and cosmetic effects.
## Simulation state is only read; all effect randomness is deterministic integer hashing.

const FIGURE_SCALE: float = 0.48
const FIGURE_HEIGHT: float = 1.88 * FIGURE_SCALE
const HIT_FLASH_FRAMES: int = 6
const RECOIL_FRAMES: int = 6
const POP_IN_FRAMES: int = 14
const DEATH_LIFETIME: float = 0.6
const MAX_DEATHS: int = 64
const MAX_SPARKS: int = 128
const SPARK_FRAMES: int = 6
const SPARK_SIZE_START: float = 0.12
const SPARK_SIZE_END: float = 0.32
const SPARK_HEIGHT: float = 0.6
const MAX_MUZZLES: int = 64
const MUZZLE_FRAMES: int = 3
const MUZZLE_SIZE: float = 0.34
const MUZZLE_HEIGHT: float = 0.58
const MUZZLE_FORWARD: float = 0.45
const MAX_DUST: int = 48
const DUST_FRAMES: int = 12
const DUST_ALPHA: float = 0.36
const ALLY_COLOR: Color = Color("#2f7dff")
const ENEMY_COLOR: Color = Color("#ff3b3b")
const ENEMY_ARMOR_COLOR: Color = Color("#8c2020")
const BULLET_COLOR: Color = Color("#fff176")
const BULLET_RAPID_COLOR: Color = Color("#38bdf8")
const BULLET_SPREAD_COLOR: Color = Color("#60a5fa")
const BULLET_HEAVY_COLOR: Color = Color("#ff7043")
const BULLET_LASER_COLOR: Color = Color("#22d3ee")
const BULLET_LASER_MAGENTA_COLOR: Color = Color("#f472b6")
const BULLET_ROCKET_COLOR: Color = Color("#fb7185")
const BULLET_HEAVY_DAMAGE: int = 40
const BULLET_HEAVY_SCALE: float = 1.55
const BULLET_HEIGHT: float = 0.55
const MUZZLE_RIFLE_COLOR: Color = Color("#fff59d")
const MUZZLE_RAPID_COLOR: Color = Color("#67e8f9")
const MUZZLE_SPREAD_COLOR: Color = Color("#93c5fd")
const MUZZLE_HEAVY_COLOR: Color = Color("#ff9800")
const MUZZLE_LASER_COLOR: Color = Color("#22d3ee")
const MUZZLE_ROCKET_COLOR: Color = Color("#fb7185")
const SHADOW_COLOR: Color = Color(0.06, 0.05, 0.08, 0.42)
const SHADOW_WIDTH: float = 0.56
const SHADOW_DEPTH: float = 0.40
const SHADOW_Y: float = 0.025
const DUST_COLOR: Color = Color("#d8c7a8")
const HEALTH_BAR_WIDTH: float = 0.78
const HEALTH_BAR_HEIGHT: float = 0.16
const HEALTH_BAR_GAP: float = 0.32
const HEALTH_FULL_COLOR: Color = Color("#66bb6a")
const HEALTH_LOW_COLOR: Color = Color("#ef5350")
const SPARK_START_COLOR: Color = Color("#fff9c4")
const SPARK_END_COLOR: Color = Color("#ff8f00")
const SPARK_MELEE_START_COLOR: Color = Color("#e0ffff")
const SPARK_MELEE_END_COLOR: Color = Color("#67e8f9")
const SPARK_SHIELD_START_COLOR: Color = Color("#e0ffff")
const SPARK_SHIELD_END_COLOR: Color = Color("#22d3ee")
const SHIELD_COLOR: Color = Color("#67e8f9")
const SHIELD_STEEL_COLOR: Color = Color("#a7b8c9")
const SHIELD_BOX_SIZE: Vector3 = Vector3(0.82, 1.55, 0.10)
const BOMBER_COLOR: Color = Color("#f97316")
const BOMBER_DARK_COLOR: Color = Color("#27211f")
const BOMBER_BOMB_RADIUS: float = 0.28
const BOMBER_LEAN: float = 0.24
const ROCKET_TRAIL_COLOR: Color = Color("#a8a29e")
const SQUAD_LEAN_SMOOTHING: float = 0.35
const JOSTLE_X: float = 0.10
const JOSTLE_Z: float = 0.14
const LEAN_HISTORY_SIZE: int = 32
const HASH_SALT: int = 0x9E3779B9
## ADR-0022 crowd clash presentation. These are view-only distances/times; the
## simulation remains integer and authoritative.
const CLASH_FRONT_ROWS: int = 2
const CLASH_PRESS: float = 0.20
const CLASH_PRESS_BOB: float = 0.035
const CLASH_BACK_JOSTLE_X: float = 0.055
const CLASH_BACK_JOSTLE_Z: float = 0.075
const CLASH_SURGE_TICKS: int = 24
const CLASH_SURGE_DISTANCE: float = 0.55
const CLASH_KILL_WINDOW_TICKS: int = 30
const CLASH_FX_INTERVAL_TICKS: int = 2
const MAX_CLASH_RINGS: int = 16
const CLASH_RING_LIFETIME: float = 0.45
## TAU / 256: the jostle phases are multiples of this, and a multiply by the
## constant beats a divide by 256.0 per soldier (differs by <= 1 ulp).
const PHASE_UNIT: float = TAU / 256.0
## Row-major floats per instance: 12 transform + 4 color + 4 custom data.
const SOLDIER_FLOATS: int = 20
## Quad instances: 12 transform + 4 color.
const QUAD_FLOATS: int = 16
## ADR-0021 Blitz: gunners, shells and FRENZY.
const GUNNER_COLOR: Color = Color("#665a7a")  # dark purple-grey: reads as artillery, not red grunts
const GUNNER_CROUCH_SCALE: float = 0.72  # gunners stand crouched: lower height scale
const GUNNER_TUBE_LENGTH: float = 0.55
const GUNNER_TUBE_THICKNESS: float = 0.13
## Shoulder height of the crouched size-2 gunner (~1.30 m tall): 0.42 was knee height.
const GUNNER_TUBE_HEIGHT: float = 0.95
const GUNNER_TUBE_FORWARD: float = 0.28
const GUNNER_TUBE_COLOR: Color = Color("#332c40")
## Shader armor tier for gunners. The stick shader hides pauldrons/horns/crown
## below the 0.3/0.6/0.9 thresholds, so 0.25 wears no decorations (kind/3 gave
## gunners 1.33 and a full Boss crown); the stride mix still eases the crouched
## walk a little: mix(1.0, 0.58, 0.25) ~= 0.9.
const GUNNER_TIER: float = 0.25
const MAX_SHELL_LANES: int = BattleRules.MAX_SHELLS
const LANE_WIDTH: float = 0.96  # BLAST_R * 2 in view metres
const LANE_Y: float = 0.03
const IMPACT_DEPTH: float = 0.9  # BLAST_DEPTH in view metres (z 0 .. -900)
const WARN_BAR_Z: float = -3.0  # bright bar at sim z +3000, visible above the player's thumb
const WARN_BAR_DEPTH: float = 0.45
const HAZARD_SCROLL_SPEED: float = 0.55
const HAZARD_YELLOW: Color = Color("#ffd600")
const HAZARD_BLACK: Color = Color("#151515")
## Red-orange chevrons on the white warning bar: plain yellow vanished onto the
## yellow/black hazard stripes it sits on.
const WARN_CHEVRON_COLOR: Color = Color("#ff4a1c")
const SHELL_ORB_COLOR: Color = Color("#fffde7")
const SHELL_ORB_RADIUS: float = 0.3
const SHELL_ARC_HEIGHT: float = 4.0
const SHELL_TRAIL_COLOR: Color = Color("#fff59d")
const SHELL_CHARGE_COLOR: Color = Color("#fff9c4")
const BURST_COLOR_START: Color = Color("#fff9c4")
const BURST_COLOR_END: Color = Color("#ff8f00")
const MAX_BURSTS: int = 8
const BURST_LIFETIME: float = 0.35
## Torso-height billboarded flash plus a wide bright ring: a burst buried under
## the crowd at ground level was nearly invisible in review screenshots.
const BURST_FLASH_HEIGHT: float = 0.9
const BURST_FLASH_START: float = 0.7
const BURST_FLASH_GROWTH: float = 1.2
const BURST_FLASH_HIT_GROWTH: float = 2.2
const BURST_RING_START: float = 0.6
const BURST_RING_GROWTH: float = 1.9
## Ground reticle under a flying shell: shrinks and darkens as it lands.
const RETICLE_Y: float = 0.05
const RETICLE_SIZE_START: float = 0.8
const RETICLE_SIZE_END: float = 0.35
const RETICLE_ALPHA_START: float = 0.2
const RETICLE_ALPHA_END: float = 0.6
const RETICLE_COLOR: Color = Color(0.05, 0.04, 0.07)
## A shell whose gunner died while aiming is removed with shell_cancel; its
## lane fades out over this short window instead of vanishing instantly.
const CANCEL_FADE_TIME: float = 0.25
const FRENZY_EASE_TIME: float = 0.2

var ally_mm: MultiMesh
var enemy_mm: MultiMesh
var bullet_mm: MultiMesh
var death_mm: MultiMesh
var health_mm: MultiMesh
var spark_mm: MultiMesh
var shadow_mm: MultiMesh
var muzzle_mm: MultiMesh
var dust_mm: MultiMesh
var shield_mm: MultiMesh
var bomb_mm: MultiMesh
var fuse_mm: MultiMesh
var rocket_trail_mm: MultiMesh
var ally_instance: MultiMeshInstance3D
var enemy_instance: MultiMeshInstance3D
var bullet_instance: MultiMeshInstance3D
var death_instance: MultiMeshInstance3D
var health_instance: MultiMeshInstance3D
var spark_instance: MultiMeshInstance3D
var shadow_instance: MultiMeshInstance3D
var muzzle_instance: MultiMeshInstance3D
var dust_instance: MultiMeshInstance3D
var shield_instance: MultiMeshInstance3D
var bomb_instance: MultiMeshInstance3D
var fuse_instance: MultiMeshInstance3D
var rocket_trail_instance: MultiMeshInstance3D
var death_effects: Array[Dictionary] = []
var spark_effects: Array[Dictionary] = []
var muzzle_effects: Array[Dictionary] = []
var dust_effects: Array[Dictionary] = []
var clash_ring_effects: Array[Dictionary] = []
## ADR-0021: gunner tubes, shell lanes/orbs/markers and burst rings (fixed pools).
## frenzy_glow eases 0..1 while state.frenzy_ticks > 0 (tests read it).
var frenzy_glow: float = 0.0
var burst_effects: Array[Dictionary] = []
var tube_instance: MultiMeshInstance3D
var lane_instance: MultiMeshInstance3D
var marker_instance: MultiMeshInstance3D
var warn_instance: MultiMeshInstance3D
var orb_instance: MultiMeshInstance3D
var trail_instance: MultiMeshInstance3D
var charge_instance: MultiMeshInstance3D
var reticle_instance: MultiMeshInstance3D
var ring_instance: MultiMeshInstance3D
var flash_instance: MultiMeshInstance3D
var tube_mm: MultiMesh
var lane_mm: MultiMesh
var marker_mm: MultiMesh
var warn_mm: MultiMesh
var orb_mm: MultiMesh
var trail_mm: MultiMesh
var charge_mm: MultiMesh
var reticle_mm: MultiMesh
var ring_mm: MultiMesh
var flash_mm: MultiMesh

var _world: BattleWorld
var _ally_material: ShaderMaterial
var _last_squad_lean_shader: float = -999.0
var _last_ally_cols_shader: int = -1
var _last_surge_shader: float = -999.0
var _last_frenzy_shader: float = -999.0
var _lean_active_frames: int = 0
var _lean_history_dirty: bool = true
## id -> packed effect frames: hit-flash in bits 0-7, recoil in bits 8-15
## (both expire after 6 refreshes; an expired part reads as 0). One lookup
## per soldier replaces the separate flash and recoil dictionary probes.
var _hit_fx: Dictionary = {}
var _spawn_pops: Dictionary = {}
## Soldier ids are strictly monotonically increasing (BattleState.new_id, never
## reused), so any ally with id greater than this is a fresh spawn: O(1)
## pop-in detection with no per-frame id-set rebuild.
var _max_seen_ally_id: int = -1
## Reused per-frame containers: event buckets and decay expiry lists.
var _evt_killed: Dictionary = {}
var _evt_gate_losses: Dictionary = {}
var _evt_hit_targets: Dictionary = {}
var _evt_melee_targets: Dictionary = {}
var _evt_shot_owners: Dictionary = {}
var _evt_clash_kills: Dictionary = {}
var _expired_ids: Array[int] = []
var _initialized: bool = false
var _prev_squad_x: int = 0
var _squad_lean: float = 0.0
var _lateral_delta: float = 0.0
var _time: float = 0.0
var _lean_history: PackedFloat32Array = PackedFloat32Array()
var _lean_history_cursor: int = 0
var _dust_frame: int = 0
var _team_bases: Array[PackedFloat32Array] = []
var _team_colors: Array[PackedFloat32Array] = []
var _enemy_bases: Array[PackedFloat32Array] = []
var _enemy_colors: Array[PackedFloat32Array] = []
var _shadow_bases: Array[PackedFloat32Array] = []
var _bullet_basis: PackedFloat32Array = PackedFloat32Array()
var _bullet_basis_rapid: PackedFloat32Array = PackedFloat32Array()
var _bullet_basis_spread: PackedFloat32Array = PackedFloat32Array()
var _bullet_basis_heavy: PackedFloat32Array = PackedFloat32Array()
var _bullet_basis_laser: PackedFloat32Array = PackedFloat32Array()
var _bullet_basis_rocket: PackedFloat32Array = PackedFloat32Array()
var _scratch_ally: PackedFloat32Array = PackedFloat32Array()
var _scratch_enemy: PackedFloat32Array = PackedFloat32Array()
var _scratch_bullets: PackedFloat32Array = PackedFloat32Array()
var _scratch_health: PackedFloat32Array = PackedFloat32Array()
var _scratch_sparks: PackedFloat32Array = PackedFloat32Array()
var _scratch_deaths: PackedFloat32Array = PackedFloat32Array()
var _scratch_shadows: PackedFloat32Array = PackedFloat32Array()
var _scratch_muzzles: PackedFloat32Array = PackedFloat32Array()
var _scratch_dust: PackedFloat32Array = PackedFloat32Array()
var _scratch_shields: PackedFloat32Array = PackedFloat32Array()
var _scratch_bombs: PackedFloat32Array = PackedFloat32Array()
var _scratch_fuses: PackedFloat32Array = PackedFloat32Array()
var _scratch_rocket_trails: PackedFloat32Array = PackedFloat32Array()
var _scratch_tubes: PackedFloat32Array = PackedFloat32Array()
var _scratch_lanes: PackedFloat32Array = PackedFloat32Array()
var _scratch_markers: PackedFloat32Array = PackedFloat32Array()
var _scratch_warns: PackedFloat32Array = PackedFloat32Array()
var _scratch_orbs: PackedFloat32Array = PackedFloat32Array()
var _scratch_trails: PackedFloat32Array = PackedFloat32Array()
var _scratch_charges: PackedFloat32Array = PackedFloat32Array()
var _scratch_reticles: PackedFloat32Array = PackedFloat32Array()
var _scratch_rings: PackedFloat32Array = PackedFloat32Array()
var _scratch_flashes: PackedFloat32Array = PackedFloat32Array()
## Shell id -> lane far end (the gunner's z at aim time) and pulse phase, the
## lane x (squad_x at aim time) and the gunner's x (shell_aim from_x). Lanes of
## cancelled aiming shells fade out here for CANCEL_FADE_TIME seconds.
var _shell_lane_z: Dictionary = {}
var _shell_lane_x: Dictionary = {}
var _shell_gunner_x: Dictionary = {}
var _shell_pulse: Dictionary = {}
var _cancelling_lanes: Array[Dictionary] = []
var _lane_material: StandardMaterial3D
var _lane_scroll: float = 0.0
## Reused x/z visual offsets, shared by soldiers and their shadows. The
## jostle oscillators and static per-id variety are derived straight from the
## id hash every frame: a position-keyed parameter cache thrashes whenever a
## death shifts the slot order (heavy-scenario probe: ~360 re-caches/frame).
var _organic_offsets: PackedFloat32Array = PackedFloat32Array()
## Leading floats of _scratch_shadows already holding the constant ally
## shadow pattern (basis, ground height, colour); only x/z change per frame.
var _shadow_const_filled: int = 0
var _prev_ally_ids: PackedInt32Array = PackedInt32Array()
var _prev_ally_xs: PackedInt32Array = PackedInt32Array()
var _prev_ally_zs: PackedInt32Array = PackedInt32Array()
var _prev_enemy_ids: PackedInt32Array = PackedInt32Array()
var _prev_enemy_xs: PackedInt32Array = PackedInt32Array()
var _prev_enemy_zs: PackedInt32Array = PackedInt32Array()
var _prev_enemy_kinds: PackedInt32Array = PackedInt32Array()
var _prev_ally_count: int = 0
var _prev_enemy_count: int = 0
var _prev_ally_lookup: PackedInt32Array = PackedInt32Array()
var _prev_enemy_lookup: PackedInt32Array = PackedInt32Array()
var _event_indices: Array[int] = []
var _ally_static: Dictionary = {}
var _enemy_static: Dictionary = {}
var _death_recycle: Array[Dictionary] = []
var _spark_recycle: Array[Dictionary] = []
var _muzzle_recycle: Array[Dictionary] = []
var _dust_recycle: Array[Dictionary] = []
var _ring_recycle: Array[Dictionary] = []
var _burst_recycle: Array[Dictionary] = []
var _cancel_recycle: Array[Dictionary] = []
## ADR-0022 view state. Kill history is a 30-tick ring, so density follows the
## last half second of simulation time rather than rendered frame rate.
var _clash_active: bool = false
var _prev_clash_active: bool = false
var _events_clash: bool = false
var _events_blast: bool = false
var _clash_contact_x: int = BattleRules.START_X
var _clash_contact_z: int = BattleRules.CONTACT_Z / 2
var _clash_min_x: int = 0
var _clash_max_x: int = 0
var _clash_overlap: bool = false
var _clash_kill_ticks: PackedInt32Array = PackedInt32Array()
var _clash_kill_counts: PackedInt32Array = PackedInt32Array()
var _last_clash_fx_tick: int = -1
var _surge_start_tick: int = -1
var _surge_amount: float = 0.0

static var _radial_texture_cache: ImageTexture
static var _hazard_texture_cache: ImageTexture
static var _warn_texture_cache: ImageTexture
static var _ring_texture_cache: ImageTexture
static var _spark_basis_cache: Dictionary = {}
static var _clash_spark_basis_cache: Dictionary = {}
static var _dust_basis_cache: Dictionary = {}


func bind(world: BattleWorld) -> void:
	_world = world
	_hit_fx.clear()
	_spawn_pops.clear()
	_max_seen_ally_id = -1
	_shadow_const_filled = 0
	death_effects.clear()
	spark_effects.clear()
	muzzle_effects.clear()
	dust_effects.clear()
	_initialized = false
	_prev_squad_x = world.state.squad_x
	_squad_lean = 0.0
	_lateral_delta = 0.0
	_time = 0.0
	_reset_lean_history()
	_dust_frame = 0
	_shell_lane_z.clear()
	_shell_lane_x.clear()
	_shell_gunner_x.clear()
	_shell_pulse.clear()
	_cancelling_lanes.clear()
	_lane_scroll = 0.0
	frenzy_glow = 0.0
	_clear_previous()
	_reset_clash_state()
	_init_constants()
	_clear_instances()
	var ally_mesh: ArrayMesh = StickMesh.build_ally()
	var enemy_mesh: ArrayMesh = StickMesh.build_enemy()
	_ally_material = _stick_material(0.0, false)
	var enemy_material: ShaderMaterial = _stick_material(1.0, false)
	var death_material: ShaderMaterial = _stick_material(0.0, true)
	ally_instance = _make_instance("Allies", ally_mesh, _ally_material, true, true)
	enemy_instance = _make_instance("Enemies", enemy_mesh, enemy_material, true, true)
	# One clean death mesh is intentional: the death shader supplies alpha fading.
	death_instance = _make_instance("Deaths", ally_mesh, death_material, true, true)
	ally_mm = ally_instance.multimesh
	enemy_mm = enemy_instance.multimesh
	death_mm = death_instance.multimesh
	var quad: QuadMesh = QuadMesh.new()
	var plain_material: StandardMaterial3D = _quad_material(false, false, false)
	health_instance = _make_instance("HealthBars", quad, plain_material, true, false)
	spark_instance = _make_instance("Sparks", quad, plain_material, true, false)
	shadow_instance = _make_instance("Shadows", quad, _quad_material(true, false, true), true, false)
	muzzle_instance = _make_instance("Muzzles", quad, _quad_material(true, true, true), true, false)
	dust_instance = _make_instance("Dust", quad, _quad_material(true, false, true), true, false)
	# ADR-0023 equipment is separate instanced geometry, so the common stick
	# mesh remains one draw call for every enemy kind.
	var shield_mesh: BoxMesh = BoxMesh.new()
	shield_mesh.size = SHIELD_BOX_SIZE
	var shield_material: StandardMaterial3D = _quad_material(false, false, false)
	shield_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	shield_material.metallic = 0.78
	shield_material.roughness = 0.24
	shield_material.emission_enabled = true
	shield_material.emission = SHIELD_COLOR
	shield_material.emission_energy_multiplier = 0.18
	shield_instance = _make_instance("ShieldEquipment", shield_mesh, shield_material, true, false)
	var bomb_mesh: SphereMesh = SphereMesh.new()
	bomb_mesh.radius = BOMBER_BOMB_RADIUS
	bomb_mesh.height = BOMBER_BOMB_RADIUS * 2.0
	bomb_mesh.radial_segments = 8
	bomb_mesh.rings = 4
	var bomb_material: StandardMaterial3D = _quad_material(false, false, false)
	bomb_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	bomb_material.roughness = 0.48
	bomb_instance = _make_instance("BomberBombs", bomb_mesh, bomb_material, true, false)
	fuse_instance = _make_instance("BomberFuses", quad, _quad_material(true, true, true), true, false)
	rocket_trail_instance = _make_instance("RocketTrails", quad, _quad_material(true, false, true), true, false)
	var tube_mesh: BoxMesh = BoxMesh.new()
	tube_mesh.size = Vector3(GUNNER_TUBE_THICKNESS, GUNNER_TUBE_THICKNESS, GUNNER_TUBE_LENGTH)
	tube_instance = _make_instance("GunnerTubes", tube_mesh, _quad_material(false, false, false), true, false)
	# Ground hazard quads disable the depth draw like shadows and dust do: at
	# llvmpipe's depth precision a 3 cm ground offset z-fights away past ~25 m.
	_lane_material = _quad_material(false, false, true)
	_lane_material.albedo_texture = _hazard_texture()
	# Tile the hazard texture along the lane depth instead of stretching it once.
	_lane_material.uv1_scale = Vector3(1.0, 20.0, 1.0)
	lane_instance = _make_instance("ShellLanes", quad, _lane_material, true, false)
	var glow_material: StandardMaterial3D = _quad_material(true, true, true)
	marker_instance = _make_instance("ImpactMarkers", quad, glow_material, true, false)
	var warn_material: StandardMaterial3D = _quad_material(false, false, true)
	warn_material.albedo_texture = _warn_texture()
	warn_instance = _make_instance("ShellWarnBars", quad, warn_material, true, false)
	trail_instance = _make_instance("ShellTrails", quad, _quad_material(true, true, false), true, false)
	charge_instance = _make_instance("ShellCharges", quad, _quad_material(true, true, false), true, false)
	reticle_instance = _make_instance("ShellReticles", quad, _quad_material(true, false, true), true, false)
	var ring_material: StandardMaterial3D = _quad_material(false, true, true)
	ring_material.albedo_texture = _ring_texture()
	ring_instance = _make_instance("BurstRings", quad, ring_material, true, false)
	flash_instance = _make_instance("BurstFlashes", quad, _quad_material(true, true, true), true, false)
	var orb_mesh: SphereMesh = SphereMesh.new()
	orb_mesh.radius = SHELL_ORB_RADIUS
	orb_mesh.height = SHELL_ORB_RADIUS * 2.0
	orb_mesh.radial_segments = 8
	orb_mesh.rings = 4
	var orb_material: StandardMaterial3D = StandardMaterial3D.new()
	orb_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb_material.albedo_color = Color.WHITE
	orb_material.vertex_color_use_as_albedo = true
	orb_instance = _make_instance("ShellOrbs", orb_mesh, orb_material, true, false)
	health_mm = health_instance.multimesh
	spark_mm = spark_instance.multimesh
	shadow_mm = shadow_instance.multimesh
	muzzle_mm = muzzle_instance.multimesh
	dust_mm = dust_instance.multimesh
	shield_mm = shield_instance.multimesh
	bomb_mm = bomb_instance.multimesh
	fuse_mm = fuse_instance.multimesh
	rocket_trail_mm = rocket_trail_instance.multimesh
	tube_mm = tube_instance.multimesh
	lane_mm = lane_instance.multimesh
	marker_mm = marker_instance.multimesh
	warn_mm = warn_instance.multimesh
	orb_mm = orb_instance.multimesh
	trail_mm = trail_instance.multimesh
	charge_mm = charge_instance.multimesh
	reticle_mm = reticle_instance.multimesh
	ring_mm = ring_instance.multimesh
	flash_mm = flash_instance.multimesh
	var bullet_mesh: CapsuleMesh = CapsuleMesh.new()
	bullet_mesh.radius = 0.05
	bullet_mesh.height = 0.7
	bullet_mesh.radial_segments = 8
	bullet_mesh.rings = 3
	var bullet_material: StandardMaterial3D = StandardMaterial3D.new()
	bullet_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bullet_material.albedo_color = Color.WHITE
	bullet_material.vertex_color_use_as_albedo = true
	bullet_material.emission_enabled = true
	bullet_material.emission = Color.WHITE
	bullet_material.emission_energy_multiplier = 0.35
	bullet_instance = _make_instance("Bullets", bullet_mesh, bullet_material, true, false)
	bullet_mm = bullet_instance.multimesh
	var no_events: Array[Dictionary] = []
	refresh(no_events)


func _init_constants() -> void:
	_team_bases = [_basis_floats(BattleRules.ALLY)]
	_team_colors = [PackedFloat32Array([ALLY_COLOR.r, ALLY_COLOR.g, ALLY_COLOR.b, ALLY_COLOR.a])]
	_enemy_bases.clear()
	_enemy_colors.clear()
	for kind: int in BattleRules.KIND_SIZE.size():
		var basis: Basis = Basis(Vector3.UP, PI).scaled(
			Vector3.ONE * (FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind])))
		_enemy_bases.append(_basis_to_floats(basis))
		var color: Color
		if kind == BattleRules.GUNNER:
			color = GUNNER_COLOR
		elif kind == BattleRules.SHIELD:
			color = SHIELD_STEEL_COLOR
		elif kind == BattleRules.BOMBER:
			color = BOMBER_COLOR
		elif kind < BattleRules.BRUTE:
			color = ENEMY_COLOR
		else:
			color = ENEMY_ARMOR_COLOR
		_enemy_colors.append(PackedFloat32Array([color.r, color.g, color.b, color.a]))
	_shadow_bases.clear()
	_shadow_bases.append(_flat_basis_floats(SHADOW_WIDTH, SHADOW_DEPTH))
	for kind: int in BattleRules.KIND_SIZE.size():
		var size: float = float(BattleRules.KIND_SIZE[kind])
		_shadow_bases.append(_flat_basis_floats(SHADOW_WIDTH * size, SHADOW_DEPTH * size))
	var bullet_basis: Basis = Basis(Vector3.RIGHT, PI * 0.5)
	_bullet_basis = _basis_to_floats(bullet_basis)
	_bullet_basis_rapid = _basis_to_floats(bullet_basis * Basis.from_scale(Vector3(0.45, 1.65, 0.45)))
	_bullet_basis_spread = _basis_to_floats(bullet_basis * Basis.from_scale(Vector3(1.25, 0.65, 1.25)))
	_bullet_basis_heavy = _basis_to_floats(bullet_basis * Basis.from_scale(Vector3.ONE * BULLET_HEAVY_SCALE))
	_bullet_basis_laser = _basis_to_floats(bullet_basis * Basis.from_scale(Vector3(0.28, 3.8, 0.28)))
	_bullet_basis_rocket = _basis_to_floats(bullet_basis * Basis.from_scale(Vector3(1.45, 1.15, 1.45)))


func _stick_material(is_enemy: float, death: bool) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load("res://view3d/stick_death.gdshader" if death else "res://view3d/stick.gdshader") as Shader
	material.set_shader_parameter("is_enemy", is_enemy)
	if not death:
		material.set_shader_parameter("squad_lean", 0.0)
		material.set_shader_parameter("lean_history", _lean_history)
		material.set_shader_parameter("lean_cursor", 0)
		material.set_shader_parameter("ally_cols", 1)
	return material


func _quad_material(textured: bool, additive: bool, depth_never: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if textured:
		material.albedo_texture = _radial_texture()
	if additive:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if depth_never:
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return material


static func _radial_texture() -> ImageTexture:
	if _radial_texture_cache != null:
		return _radial_texture_cache
	var image: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 1.0, 1.0, 0.0))
	for y: int in 32:
		for x: int in 32:
			var nx: float = (float(x) + 0.5) / 16.0 - 1.0
			var ny: float = (float(y) + 0.5) / 16.0 - 1.0
			var distance: float = sqrt(nx * nx + ny * ny)
			var alpha: float = clampf(1.0 - distance, 0.0, 1.0)
			alpha = alpha * alpha * (3.0 - 2.0 * alpha)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	_radial_texture_cache = ImageTexture.create_from_image(image)
	return _radial_texture_cache


func _make_instance(node_name: String, mesh: Mesh, material: Material, colors: bool, custom: bool) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.custom_aabb = AABB(Vector3(-20.0, -3.0, -120.0), Vector3(40.0, 15.0, 160.0))
	mm.instance_count = 0
	mm.visible_instance_count = 0
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = material
	add_child(node)
	return node


func _clear_instances() -> void:
	if ally_instance != null:
		ally_instance.free()
	if enemy_instance != null:
		enemy_instance.free()
	if bullet_instance != null:
		bullet_instance.free()
	if death_instance != null:
		death_instance.free()
	if health_instance != null:
		health_instance.free()
	if spark_instance != null:
		spark_instance.free()
	if shadow_instance != null:
		shadow_instance.free()
	if muzzle_instance != null:
		muzzle_instance.free()
	if dust_instance != null:
		dust_instance.free()
	if shield_instance != null:
		shield_instance.free()
	if bomb_instance != null:
		bomb_instance.free()
	if fuse_instance != null:
		fuse_instance.free()
	if rocket_trail_instance != null:
		rocket_trail_instance.free()
	if tube_instance != null:
		tube_instance.free()
	if lane_instance != null:
		lane_instance.free()
	if marker_instance != null:
		marker_instance.free()
	if warn_instance != null:
		warn_instance.free()
	if orb_instance != null:
		orb_instance.free()
	if trail_instance != null:
		trail_instance.free()
	if charge_instance != null:
		charge_instance.free()
	if reticle_instance != null:
		reticle_instance.free()
	if ring_instance != null:
		ring_instance.free()
	if flash_instance != null:
		flash_instance.free()
	ally_instance = null
	enemy_instance = null
	bullet_instance = null
	death_instance = null
	health_instance = null
	spark_instance = null
	shadow_instance = null
	muzzle_instance = null
	dust_instance = null
	shield_instance = null
	bomb_instance = null
	fuse_instance = null
	rocket_trail_instance = null
	tube_instance = null
	lane_instance = null
	marker_instance = null
	warn_instance = null
	orb_instance = null
	trail_instance = null
	charge_instance = null
	reticle_instance = null
	ring_instance = null
	flash_instance = null
	ally_mm = null
	enemy_mm = null
	bullet_mm = null
	death_mm = null
	health_mm = null
	spark_mm = null
	shadow_mm = null
	muzzle_mm = null
	dust_mm = null
	shield_mm = null
	bomb_mm = null
	fuse_mm = null
	rocket_trail_mm = null
	tube_mm = null
	lane_mm = null
	marker_mm = null
	warn_mm = null
	orb_mm = null
	trail_mm = null
	charge_mm = null
	reticle_mm = null
	ring_mm = null
	flash_mm = null


func refresh(events: Array[Dictionary]) -> void:
	if _world == null:
		return
	_decay_hit_fx()
	_decay_spawn_pops()
	var delta: float = _frame_delta()
	_time += delta
	# Age old effects before adding this frame's events, so a new effect gets its full lifetime.
	_advance_effects(death_effects, DEATH_LIFETIME, delta, _death_recycle)
	_advance_sparks()
	_advance_muzzles()
	_advance_dust()
	_advance_bursts(delta)
	_advance_clash_rings(delta)
	_advance_cancelling(delta)
	_update_squad_lean()
	_update_frenzy(delta)
	_update_clash(events)
	_update_clash_shader()
	_process_events(events)
	_emit_clash_fx(events)
	_emit_marching_dust()
	_write_allies(ally_mm)
	_write_enemies(enemy_mm)
	_write_special_equipment()
	_write_gunner_tubes(tube_mm)
	_write_shells(delta)
	_write_shadows(shadow_mm)
	_write_health_bars(health_mm)
	_write_bullets(_world.state.bullets)
	_write_rocket_trails()
	_write_deaths()
	_write_sparks()
	_write_muzzles()
	_write_dust()
	_write_bursts()
	_cache_previous()


func on_restart() -> void:
	_hit_fx.clear()
	_spawn_pops.clear()
	_max_seen_ally_id = -1
	_shadow_const_filled = 0
	death_effects.clear()
	spark_effects.clear()
	muzzle_effects.clear()
	dust_effects.clear()
	_initialized = false
	_squad_lean = 0.0
	_lateral_delta = 0.0
	_time = 0.0
	_reset_lean_history()
	_dust_frame = 0
	_shell_lane_z.clear()
	_shell_lane_x.clear()
	_shell_gunner_x.clear()
	_shell_pulse.clear()
	_cancelling_lanes.clear()
	frenzy_glow = 0.0
	burst_effects.clear()
	if _world != null:
		_prev_squad_x = _world.state.squad_x
	if _ally_material != null:
		_ally_material.set_shader_parameter("squad_lean", 0.0)
		_ally_material.set_shader_parameter("frenzy_glow", 0.0)
		_ally_material.set_shader_parameter("surge", 0.0)
	_clear_previous()
	_reset_clash_state()


func _clear_previous() -> void:
	_prev_ally_count = 0
	_prev_enemy_count = 0
	if not _prev_ally_lookup.is_empty():
		_prev_ally_lookup.fill(-1)
	if not _prev_enemy_lookup.is_empty():
		_prev_enemy_lookup.fill(-1)
	_event_indices.clear()
	_ally_static.clear()
	_enemy_static.clear()
	_last_squad_lean_shader = -999.0
	_last_ally_cols_shader = -1
	_last_surge_shader = -999.0
	_last_frenzy_shader = -999.0
	_lean_active_frames = 0
	_lean_history_dirty = true


func _reset_clash_state() -> void:
	_clash_active = _world != null and _world.state.clashing()
	_prev_clash_active = false
	_events_clash = _clash_active
	_clash_contact_x = _world.state.squad_x if _world != null else BattleRules.START_X
	_clash_contact_z = BattleRules.CONTACT_Z / 2
	_clash_min_x = 0
	_clash_max_x = 0
	_clash_overlap = false
	_clash_kill_ticks.resize(CLASH_KILL_WINDOW_TICKS)
	_clash_kill_ticks.fill(-1)
	_clash_kill_counts.resize(CLASH_KILL_WINDOW_TICKS)
	_clash_kill_counts.fill(0)
	_last_clash_fx_tick = -1
	_surge_start_tick = -1
	_surge_amount = 0.0
	clash_ring_effects.clear()
	if _ally_material != null:
		_ally_material.set_shader_parameter("surge", 0.0)


## Observe the transition before writing this frame. A kill on the last clash
## tick still belongs to the clash even though remove_dead has already removed
## its group and clashing() is now false.
func _update_clash(events: Array[Dictionary]) -> void:
	var current: bool = _world.state.clashing()
	_events_clash = _clash_active or current
	_record_clash_kills(events)
	if _clash_active and not current and not _world.state.allies.is_empty():
		_surge_start_tick = _world.state.tick
		_spawn_clash_ring(_clash_contact_x, _clash_contact_z, 1.0)
	_clash_active = current
	if current:
		_update_clash_contact()
	_update_surge()


func _update_surge() -> void:
	if _surge_start_tick < 0:
		_surge_amount = 0.0
		return
	var elapsed: int = _world.state.tick - _surge_start_tick
	if elapsed < 0 or elapsed >= CLASH_SURGE_TICKS:
		_surge_start_tick = -1
		_surge_amount = 0.0
		return
	var progress: float = float(elapsed) / float(CLASH_SURGE_TICKS)
	# A non-zero opening pose makes the surge readable on the transition frame;
	# the tail returns exactly to zero after 0.4 s at 60 simulation ticks/s.
	_surge_amount = (1.0 - progress) * sin(PI * (0.12 + 0.88 * progress))


func _update_clash_shader() -> void:
	if _ally_material != null and absf(_surge_amount - _last_surge_shader) > 0.000001:
		_ally_material.set_shader_parameter("surge", _surge_amount)
		_last_surge_shader = _surge_amount


## Find the actual overlap of the two front rows. Only this O(front width)
## pass feeds the contact-line effects; the full armies are already walked by
## the regular MultiMesh writers.
func _update_clash_contact() -> void:
	var allies: Troops = _world.state.allies
	var ally_cols: int = Formation.cols_for(allies.size())
	var ally_front: int = mini(ally_cols, allies.size())
	var ally_min: int = BattleRules.TRACK_W
	var ally_max: int = 0
	var ally_front_z: int = BattleRules.ALLY_FRONT_Z
	if ally_front > 0:
		ally_front_z = allies.z[0]
		ally_min = allies.x[0]
		ally_max = allies.x[0]
		for i: int in range(1, ally_front):
			ally_min = mini(ally_min, allies.x[i])
			ally_max = maxi(ally_max, allies.x[i])
	var enemy_min: int = BattleRules.TRACK_W
	var enemy_max: int = 0
	var enemy_front_z: int = BattleRules.CONTACT_Z
	var found_enemy: bool = false
	for group: EnemyGroup in _world.state.groups:
		if not group.engaged:
			continue
		var soldiers: Troops = group.soldiers
		var cols: int = Formation.cols_for(soldiers.size())
		var front: int = mini(cols, soldiers.size())
		if front <= 0:
			continue
		if not found_enemy:
			enemy_front_z = soldiers.z[0]
			found_enemy = true
		var group_min: int = soldiers.x[0]
		var group_max: int = soldiers.x[0]
		for i: int in range(1, front):
			group_min = mini(group_min, soldiers.x[i])
			group_max = maxi(group_max, soldiers.x[i])
		enemy_min = mini(enemy_min, group_min)
		enemy_max = maxi(enemy_max, group_max)
	_clash_contact_z = clampi((ally_front_z + enemy_front_z) / 2,
			BattleRules.ALLY_FRONT_Z, BattleRules.CONTACT_Z)
	if ally_front <= 0 or not found_enemy:
		_clash_overlap = false
		return
	var overlap_min: int = maxi(ally_min, enemy_min)
	var overlap_max: int = mini(ally_max, enemy_max)
	_clash_overlap = overlap_min <= overlap_max
	if _clash_overlap:
		_clash_min_x = overlap_min
		_clash_max_x = overlap_max
		_clash_contact_x = (overlap_min + overlap_max) / 2
	else:
		# Keep a useful old contact position for the breakthrough ring even if
		# the last frame's fronts did not overlap.
		_clash_contact_x = clampi(_world.state.squad_x, ally_min, ally_max)


func _record_clash_kills(events: Array[Dictionary]) -> void:
	if not _events_clash:
		return
	var now: int = _world.state.tick
	var oldest: int = now - CLASH_KILL_WINDOW_TICKS + 1
	for event: Dictionary in events:
		if String(event.get("type", "")) != "kill":
			continue
		var event_tick: int = int(event.get("tick", now))
		if event_tick < oldest or event_tick > now:
			continue
		var slot: int = event_tick % CLASH_KILL_WINDOW_TICKS
		if _clash_kill_ticks[slot] != event_tick:
			_clash_kill_ticks[slot] = event_tick
			_clash_kill_counts[slot] = 0
		_clash_kill_counts[slot] += 1


func _recent_clash_kills() -> int:
	var now: int = _world.state.tick
	var oldest: int = now - CLASH_KILL_WINDOW_TICKS + 1
	var total: int = 0
	for i: int in CLASH_KILL_WINDOW_TICKS:
		var event_tick: int = _clash_kill_ticks[i]
		if event_tick >= oldest and event_tick <= now:
			total += _clash_kill_counts[i]
		elif event_tick >= 0:
			_clash_kill_ticks[i] = -1
			_clash_kill_counts[i] = 0
	return total


func _ensure_lookup_capacity() -> void:
	var required: int = maxi(1024, _world.state.next_id + 1)
	var old_size: int = _prev_ally_lookup.size()
	if old_size >= required and _prev_enemy_lookup.size() >= required:
		return
	var new_size: int = maxi(required, maxi(1024, old_size * 2))
	_prev_ally_lookup.resize(new_size)
	_prev_enemy_lookup.resize(new_size)
	for i: int in range(old_size, new_size):
		_prev_ally_lookup[i] = -1
		_prev_enemy_lookup[i] = -1


func _cache_previous() -> void:
	_ensure_lookup_capacity()
	var allies: Troops = _world.state.allies
	var ally_ids: PackedInt32Array = allies.id
	var ally_xs: PackedInt32Array = allies.x
	var ally_zs: PackedInt32Array = allies.z
	var ally_count: int = allies.size()
	for i: int in _prev_ally_count:
		_prev_ally_lookup[_prev_ally_ids[i]] = -1
	if _prev_ally_ids.size() < ally_count:
		_prev_ally_ids.resize(ally_count)
		_prev_ally_xs.resize(ally_count)
		_prev_ally_zs.resize(ally_count)
	for i: int in ally_count:
		_prev_ally_ids[i] = ally_ids[i]
		_prev_ally_xs[i] = ally_xs[i]
		_prev_ally_zs[i] = ally_zs[i]
		_prev_ally_lookup[ally_ids[i]] = i
	_prev_ally_count = ally_count
	var enemy_count: int = 0
	for group: EnemyGroup in _world.state.groups:
		enemy_count += group.soldiers.size()
	for i: int in _prev_enemy_count:
		_prev_enemy_lookup[_prev_enemy_ids[i]] = -1
	if _prev_enemy_ids.size() < enemy_count:
		_prev_enemy_ids.resize(enemy_count)
		_prev_enemy_xs.resize(enemy_count)
		_prev_enemy_zs.resize(enemy_count)
		_prev_enemy_kinds.resize(enemy_count)
	var offset: int = 0
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var ids: PackedInt32Array = soldiers.id
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var kinds: PackedInt32Array = soldiers.kind
		for i: int in soldiers.size():
			_prev_enemy_ids[offset] = ids[i]
			_prev_enemy_xs[offset] = xs[i]
			_prev_enemy_zs[offset] = zs[i]
			_prev_enemy_kinds[offset] = kinds[i]
			_prev_enemy_lookup[ids[i]] = offset
			offset += 1
	_prev_enemy_count = enemy_count
	_prev_clash_active = _clash_active


func _basis_floats(team: int) -> PackedFloat32Array:
	var yaw: float = 0.0 if team == BattleRules.ALLY else PI
	var basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * FIGURE_SCALE)
	return _basis_to_floats(basis)


static func _basis_to_floats(basis: Basis) -> PackedFloat32Array:
	return PackedFloat32Array([
		basis.x.x, basis.y.x, basis.z.x, 0.0,
		basis.x.y, basis.y.y, basis.z.y, 0.0,
		basis.x.z, basis.y.z, basis.z.z, 0.0,
	])


static func _flat_basis_floats(width: float, depth: float) -> PackedFloat32Array:
	var basis: Basis = Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(width, depth, 1.0))
	return _basis_to_floats(basis)


static func _spark_basis(index: int, denominator: int, clash: bool = false) -> PackedFloat32Array:
	var cache: Dictionary = _clash_spark_basis_cache if clash else _spark_basis_cache
	if cache.has(index):
		var cached: PackedFloat32Array = cache[index]
		return cached
	var basis: PackedFloat32Array = _basis_to_floats(
			Basis(Vector3.BACK, TAU * float(index) / float(denominator)))
	cache[index] = basis
	return basis


static func _dust_basis(size: float, vertical: bool, behind: bool) -> PackedFloat32Array:
	var key: int = int(round(size * 100000.0)) * 4 + (2 if vertical else 0) + (1 if behind else 0)
	if _dust_basis_cache.has(key):
		var cached: PackedFloat32Array = _dust_basis_cache[key]
		return cached
	var basis: PackedFloat32Array = _basis_to_floats(
			Basis.from_scale(Vector3(0.44 * size, 0.44 * size, 1.0))) if vertical \
			else _flat_basis_floats(0.18 * size, 0.12 * size)
	_dust_basis_cache[key] = basis
	return basis


func _grow_plain(scratch: PackedFloat32Array, needed: int) -> PackedFloat32Array:
	if scratch.size() != needed:
		scratch.resize(needed)
	return scratch


static func _set_counts(mm: MultiMesh, allocated: int, visible: int) -> void:
	if mm.instance_count != allocated:
		mm.instance_count = allocated
	if mm.visible_instance_count != visible:
		mm.visible_instance_count = visible


func _reset_lean_history() -> void:
	if _lean_history.size() != LEAN_HISTORY_SIZE:
		_lean_history.resize(LEAN_HISTORY_SIZE)
	_lean_history.fill(0.0)
	_lean_history_cursor = 0
	_lean_active_frames = 0
	_lean_history_dirty = true


func _update_squad_lean() -> void:
	var current_x: int = _world.state.squad_x
	var dx: float = float(current_x - _prev_squad_x) / 1000.0
	_lateral_delta = dx
	var target: float = clampf(dx, -0.35, 0.35)
	_squad_lean = lerpf(_squad_lean, target, SQUAD_LEAN_SMOOTHING)
	_prev_squad_x = current_x
	if _lean_history.size() != LEAN_HISTORY_SIZE:
		_reset_lean_history()
	var input_moving: bool = absf(dx) > 0.000001
	if input_moving:
		_lean_active_frames = LEAN_HISTORY_SIZE
	var history_updated: bool = false
	if _lean_history_dirty or _lean_active_frames > 0:
		_lean_history[_lean_history_cursor] = _squad_lean
		_lean_history_cursor = (_lean_history_cursor + 1) % LEAN_HISTORY_SIZE
		_lean_active_frames = maxi(0, _lean_active_frames - 1)
		_lean_history_dirty = false
		history_updated = true
	elif not input_moving:
		_squad_lean = 0.0
	if _ally_material != null:
		if absf(_squad_lean - _last_squad_lean_shader) > 0.000001:
			_ally_material.set_shader_parameter("squad_lean", _squad_lean)
			_last_squad_lean_shader = _squad_lean
		if history_updated:
			_ally_material.set_shader_parameter("lean_history", _lean_history)
			_ally_material.set_shader_parameter("lean_cursor", _lean_history_cursor)
		var ally_cols: int = Formation.cols_for(_world.state.allies.size())
		if ally_cols != _last_ally_cols_shader:
			_ally_material.set_shader_parameter("ally_cols", ally_cols)
			_last_ally_cols_shader = ally_cols


static func _id_hash(id: int, salt: int) -> int:
	return (id * 2654435761 + salt) & 0xFFFFFFFF


func _jostle(id: int) -> Vector2:
	var h: int = _id_hash(id, 0)
	var r1: float = 0.6 + float(h & 255) * (0.8 / 255.0)
	var r2: float = 0.6 + float((h >> 8) & 255) * (0.8 / 255.0)
	var p1: float = TAU * float((h >> 16) & 255) / 256.0
	var p2: float = TAU * float((h >> 24) & 255) / 256.0
	return Vector2(JOSTLE_X * sin(_time * r1 + p1), JOSTLE_Z * sin(_time * r2 + p2))


## View-space push toward the contact line. The z clamp keeps paired fronts
## from crossing the contact line when a melee pair is already close.
func _clash_offset(id: int, row: int, enemy: bool, z: int) -> Vector2:
	if not _clash_active:
		return Vector2.ZERO
	var h: int = _id_hash(id, HASH_SALT)
	var phase: float = PHASE_UNIT * float((h >> 16) & 255)
	var t: float = float(_world.state.tick) / 60.0
	if row >= CLASH_FRONT_ROWS:
		return Vector2(
			CLASH_BACK_JOSTLE_X * sin(t * 3.1 + phase),
			CLASH_BACK_JOSTLE_Z * cos(t * 2.7 + phase * 1.3))
	var frontness: float = 1.0 - float(row) * 0.35
	var pulse: float = 0.5 + 0.5 * sin(t * TAU * 2.0 + phase)
	var press: float = CLASH_PRESS * (0.65 + 0.35 * pulse) * frontness
	var bob: float = CLASH_PRESS_BOB * sin(t * TAU * 3.0 + phase) * frontness
	var offset: Vector2 = Vector2(
		0.025 * sin(t * TAU * 1.5 + phase),
		(-press if not enemy else press) + bob)
	var base_z: float = -float(z) / 1000.0
	var contact_z: float = -float(BattleRules.CONTACT_Z) / 2000.0
	var desired_z: float = base_z + offset.y
	if not enemy:
		desired_z = maxf(desired_z, contact_z - 0.02)
	else:
		desired_z = minf(desired_z, contact_z + 0.02)
	offset.y = desired_z - base_z
	return offset


## Local -Z is forward for both mesh orientations (the enemy basis is yawed).
func _clash_lean(id: int, row: int) -> float:
	if not _clash_active or row >= CLASH_FRONT_ROWS:
		return 0.0
	var h: int = _id_hash(id, HASH_SALT)
	var phase: float = PHASE_UNIT * float((h >> 16) & 255)
	var t: float = float(_world.state.tick) / 60.0
	var frontness: float = 1.0 - float(row) * 0.35
	return -0.22 * frontness * (0.8 + 0.2 * sin(t * TAU * 2.0 + phase))


func _charge_weave(id: int) -> float:
	var h: int = _id_hash(id, 0)
	var p1: float = TAU * float((h >> 16) & 255) / 256.0
	return 0.18 * sin(_time * 2.2 + p1)


func _enemy_offset(id: int, kind: int, foe: int, engaged: bool) -> Vector2:
	var offset: Vector2 = _jostle(id)
	if kind >= BattleRules.BRUTE:
		offset *= 0.5
	elif kind == BattleRules.GRUNT and foe < 0 and not engaged:
		offset.x += _charge_weave(id)
	return offset


static func _height_scale(id: int) -> float:
	var h: int = _id_hash(id, HASH_SALT)
	return 0.94 + float((h >> 21) & 255) * (0.12 / 255.0)


static func _hashed_yaw(id: int) -> float:
	var h: int = _id_hash(id, HASH_SALT)
	return (float((h >> 13) & 255) / 255.0 - 0.5) * 0.20


static func pack_cadence(phase: float, bucket: int) -> float:
	return fposmod(phase, 1.0) + float(clampi(bucket, 0, 7))


static func _pack_soldier_cadence(id: int) -> float:
	var phase: float = float((id * 37) % 100) / 100.0
	var bucket: int = (_id_hash(id, HASH_SALT) >> 10) & 7
	return pack_cadence(phase, bucket)


func _process_events(events: Array[Dictionary]) -> void:
	# Reused member buckets: cleared only when they still hold last frame's data.
	if not _evt_killed.is_empty():
		_evt_killed.clear()
	if not _evt_gate_losses.is_empty():
		_evt_gate_losses.clear()
	if not _evt_hit_targets.is_empty():
		_evt_hit_targets.clear()
	if not _evt_melee_targets.is_empty():
		_evt_melee_targets.clear()
	if not _evt_shot_owners.is_empty():
		_evt_shot_owners.clear()
	if not _evt_clash_kills.is_empty():
		_evt_clash_kills.clear()
	_events_blast = false
	for event: Dictionary in events:
		var event_type: String = String(event.get("type", ""))
		if event_type == "hit" or event_type == "melee_hit":
			var target: int = int(event.get("target", event.get("id", -1)))
			if target >= 0:
				_hit_fx[target] = HIT_FLASH_FRAMES | (int(_hit_fx.get(target, 0)) & 0xFF00)
				if event_type == "hit":
					_evt_hit_targets[target] = int(_evt_hit_targets.get(target, 0)) + 1
				else:
					_evt_melee_targets[target] = int(_evt_melee_targets.get(target, 0)) + 1
		elif event_type == "kill":
			var id: int = int(event.get("id", -1))
			if id >= 0:
				_evt_killed[id] = int(event.get("team", BattleRules.ALLY))
				if _events_clash or _events_blast:
					_evt_clash_kills[id] = true
		elif event_type == "gate_loss":
			var id: int = int(event.get("id", -1))
			if id >= 0:
				_evt_gate_losses[id] = int(event.get("team", BattleRules.ALLY))
		elif event_type == "shot":
			var owner: int = int(event.get("owner", -1))
			if owner >= 0:
				_hit_fx[owner] = (int(_hit_fx.get(owner, 0)) & 0xFF) | (RECOIL_FRAMES << 8)
				_evt_shot_owners[owner] = true
		elif event_type == "bomb":
			_events_blast = true
			var bomb_z: int = BattleRules.CONTACT_Z
			var bomb_group: EnemyGroup = _world.state.find_group(int(event.get("group", -1)))
			if bomb_group != null:
				bomb_z = bomb_group.z
			var bomb_x: int = int(event.get("x", BattleRules.START_X))
			_spawn_burst_effect(bomb_x, int(event.get("hits", 0)), bomb_z, 1.8, "bomb")
			_spawn_blast_dust(bomb_x, bomb_z, 10, 1.5)
			_request_screen_shake(0.18)
		elif event_type == "bomb_chain":
			_events_blast = true
			var chain_x: int = int(event.get("x", BattleRules.START_X))
			var chain_z: int = int(event.get("z", BattleRules.CONTACT_Z))
			_spawn_burst_effect(chain_x, int(event.get("hits", 0)), chain_z, 0.85, "bomb_chain")
			_spawn_blast_dust(chain_x, chain_z, 4, 0.8)
		elif event_type == "splash":
			_events_blast = true
			var splash_x: int = int(event.get("x", BattleRules.START_X))
			var splash_z: int = int(event.get("z", BattleRules.CONTACT_Z))
			_spawn_burst_effect(splash_x, int(event.get("hits", 0)), splash_z, 0.65, "splash")
			_spawn_blast_dust(splash_x, splash_z, 3, 0.55)
		elif event_type == "shell_burst":
			_spawn_burst_effect(int(event.get("x", BattleRules.START_X)), int(event.get("hits", 0)),
					0, 1.0, "shell")
		elif event_type == "shell_aim":
			var aim_id: int = int(event.get("id", -1))
			if aim_id >= 0:
				# Seed the lane's far end at the gunner's z (not the first rendered
				# z, which a frame skip could have moved mid-track) and remember the
				# gunner's x for the charge glow; the lane itself sits at the shell's x.
				_shell_lane_z[aim_id] = int(event.get("z", BattleRules.GUNNER_STAND_Z))
				_shell_gunner_x[aim_id] = int(event.get("from_x", event.get("x", BattleRules.START_X)))
		elif event_type == "shell_cancel":
			var cancel_id: int = int(event.get("id", -1))
			if cancel_id >= 0 and _shell_lane_z.has(cancel_id):
				# The gunner died while aiming: fade the lane out quickly.
				var effect: Dictionary = _take_effect(_cancel_recycle)
				effect["x"] = int(_shell_lane_x.get(cancel_id, _world.state.squad_x))
				effect["far_z"] = int(_shell_lane_z[cancel_id])
				effect["age"] = 0.0
				_cancelling_lanes.append(effect)
				_shell_lane_z.erase(cancel_id)
				_shell_lane_x.erase(cancel_id)
				_shell_gunner_x.erase(cancel_id)
	if not _evt_killed.is_empty():
		_spawn_deaths(_evt_killed, false)
	if not _evt_gate_losses.is_empty():
		_spawn_deaths(_evt_gate_losses, true)
	if not _evt_hit_targets.is_empty() or not _evt_melee_targets.is_empty():
		_spawn_sparks(_evt_hit_targets, _evt_melee_targets)
	if not _evt_shot_owners.is_empty():
		_spawn_muzzles(_evt_shot_owners)


func _spawn_deaths(events: Dictionary, gate_loss: bool) -> void:
	_event_indices.clear()
	for key: Variant in events:
		var id: int = int(key)
		var lookup_index: int = _lookup_index(_prev_ally_lookup, id)
		if lookup_index >= 0:
			_event_indices.append(lookup_index)
	_event_indices.sort()
	for index: int in _event_indices:
		var id: int = _prev_ally_ids[index]
		var clash: bool = not gate_loss and _evt_clash_kills.has(id)
		_spawn_death(id, _prev_ally_xs[index], _prev_ally_zs[index], int(events[id]), BattleRules.GRUNT, gate_loss, clash)
	_event_indices.clear()
	for key: Variant in events:
		var id: int = int(key)
		var lookup_index: int = _lookup_index(_prev_enemy_lookup, id)
		if lookup_index >= 0:
			_event_indices.append(lookup_index)
	_event_indices.sort()
	for index: int in _event_indices:
		var id: int = _prev_enemy_ids[index]
		var kind: int = clampi(_prev_enemy_kinds[index], 0, BattleRules.KIND_SIZE.size() - 1)
		var clash: bool = not gate_loss and _evt_clash_kills.has(id)
		_spawn_death(id, _prev_enemy_xs[index], _prev_enemy_zs[index], int(events[id]), kind, gate_loss, clash)
	_event_indices.clear()


func _spawn_death(id: int, x: int, z: int, team: int, kind: int, gate_loss: bool,
		clash: bool = false) -> void:
	while death_effects.size() >= MAX_DEATHS:
		_pop_effect(death_effects, _death_recycle)
	var side: float = -1.0 if id % 2 == 0 else 1.0
	var kick: float = 0.45 + float((id * 13) % 7) * 0.08
	var peak_h: float = 0.85 + float((id * 17) % 11) * 0.05
	if gate_loss:
		peak_h = 0.65 + float((id * 17) % 7) * 0.08
		kick *= 0.65
	var direction: float = 1.0 if team == BattleRules.ALLY else -1.0
	var drift: float = (0.35 + float((id * 7) % 5) * 0.1) * direction
	var clash_knockback: bool = clash and not gate_loss
	if clash_knockback:
		# Simulation knock-back is ally -Z / enemy +Z. View z is negated by
		# _map_position(), so the stored view drift has the opposite sign.
		var sim_back: float = -1.0 if team == BattleRules.ALLY else 1.0
		direction = -sim_back
		drift = (0.85 + float((id * 7) % 5) * 0.12) * direction
		peak_h = 1.0 + float((id * 17) % 7) * 0.06
		kick *= 1.15
		if kind >= BattleRules.BRUTE and kind <= BattleRules.BOSS:
			# Heavy bodies have a low, fast slam instead of a long floaty arc.
			peak_h = 0.24 + float((id * 17) % 5) * 0.04
			drift *= 0.55
	var pitch_direction: float = 1.0 if id % 2 == 0 else -1.0
	var pitch: float = (1.2 + float((id * 11) % 5) * 0.3) * pitch_direction
	var roll: float = (0.9 + float((id * 19) % 5) * 0.25) * -pitch_direction
	if clash_knockback:
		pitch *= 1.35
		roll *= 1.25
	var effect: Dictionary = _take_effect(_death_recycle)
	effect["id"] = id
	effect["position"] = _map_position(x, z)
	effect["team"] = team
	effect["kind"] = kind
	effect["age"] = 0.0
	effect["phase"] = float((id * 37) % 100) / 100.0
	effect["gate_loss"] = gate_loss
	effect["clash"] = clash_knockback
	effect["vx"] = side * kick
	effect["vz"] = drift
	effect["peak_h"] = peak_h
	effect["pitch"] = pitch
	effect["roll"] = roll
	death_effects.append(effect)
	if clash_knockback and kind >= BattleRules.BRUTE and kind <= BattleRules.BOSS:
		_spawn_clash_ring(x, z, 0.42 * float(BattleRules.KIND_SIZE[kind]))


func _spawn_sparks(hit_targets: Dictionary, melee_targets: Dictionary) -> void:
	_collect_spark_indices(hit_targets, melee_targets, _prev_ally_lookup)
	for index: int in _event_indices:
		var id: int = _prev_ally_ids[index]
		if hit_targets.has(id):
			for _n: int in int(hit_targets[id]):
				_spawn_burst(id, _prev_ally_xs[index], _prev_ally_zs[index], BattleRules.GRUNT, false)
		if melee_targets.has(id):
			for _n: int in int(melee_targets[id]):
				_spawn_burst(id, _prev_ally_xs[index], _prev_ally_zs[index], BattleRules.GRUNT, true)
	_collect_spark_indices(hit_targets, melee_targets, _prev_enemy_lookup)
	for index: int in _event_indices:
		var id: int = _prev_enemy_ids[index]
		var kind: int = clampi(_prev_enemy_kinds[index], 0, BattleRules.KIND_SIZE.size() - 1)
		if hit_targets.has(id):
			for _n: int in int(hit_targets[id]):
				_spawn_burst(id, _prev_enemy_xs[index], _prev_enemy_zs[index], kind, false)
		if melee_targets.has(id):
			for _n: int in int(melee_targets[id]):
				_spawn_burst(id, _prev_enemy_xs[index], _prev_enemy_zs[index], kind, true)
	_event_indices.clear()


func _collect_spark_indices(hit_targets: Dictionary, melee_targets: Dictionary, lookup: PackedInt32Array) -> void:
	_event_indices.clear()
	for key: Variant in hit_targets:
		var id: int = int(key)
		var lookup_index: int = _lookup_index(lookup, id)
		if lookup_index >= 0:
			_event_indices.append(lookup_index)
	for key: Variant in melee_targets:
		var id: int = int(key)
		var lookup_index: int = _lookup_index(lookup, id)
		if not hit_targets.has(id) and lookup_index >= 0:
			_event_indices.append(lookup_index)
	_event_indices.sort()


static func _lookup_index(lookup: PackedInt32Array, id: int) -> int:
	if id < 0 or id >= lookup.size():
		return -1
	return lookup[id]


func _spawn_burst(id: int, x: int, z: int, kind: int, melee: bool) -> void:
	var streak_count: int = 2 + id % 2
	var position: Vector3 = _map_position(x, z)
	position.y = SPARK_HEIGHT * float(BattleRules.KIND_SIZE[kind])
	for streak: int in streak_count:
		while spark_effects.size() >= MAX_SPARKS:
			_pop_effect(spark_effects, _spark_recycle)
		var hash_value: int = (id * 37 + streak * 29 + (17 if melee else 0)) % 360
		var angle: float = TAU * float(hash_value) / 360.0
		var offset: Vector3 = Vector3(cos(angle), sin(angle), float(streak) * 0.002) * 0.035
		var basis: PackedFloat32Array = _spark_basis(hash_value, 360)
		var effect: Dictionary = _take_effect(_spark_recycle)
		effect["position"] = position + offset
		effect["frames"] = 0
		effect["basis"] = basis
		effect["melee"] = melee
		effect["shield"] = kind == BattleRules.SHIELD and not melee
		effect["clash"] = false
		spark_effects.append(effect)


func _spawn_muzzles(owners: Dictionary) -> void:
	var soldiers: Troops = _world.state.allies
	var ids: PackedInt32Array = soldiers.id
	var xs: PackedInt32Array = soldiers.x
	var zs: PackedInt32Array = soldiers.z
	var weapon: int = clampi(_world.state.weapon, 0, BattleRules.WEAPON_NAMES.size() - 1)
	var fire_count: int = mini(soldiers.size(), BattleRules.FIRE_ROWS * Formation.cols_for(soldiers.size()))
	for i: int in fire_count:
		if owners.has(ids[i]):
			_spawn_muzzle(xs[i], zs[i], weapon)


func _spawn_muzzle(x: int, z: int, weapon: int) -> void:
	while muzzle_effects.size() >= MAX_MUZZLES:
		_pop_effect(muzzle_effects, _muzzle_recycle)
	var position: Vector3 = _map_position(x, z)
	position.y = MUZZLE_HEIGHT
	position.z -= MUZZLE_FORWARD
	var effect: Dictionary = _take_effect(_muzzle_recycle)
	effect["position"] = position
	effect["frames"] = 0
	effect["weapon"] = weapon
	muzzle_effects.append(effect)


func _decay_hit_fx() -> void:
	if _hit_fx.is_empty():
		return
	_expired_ids.clear()
	for key: Variant in _hit_fx:
		var packed: int = int(_hit_fx[key])
		var flash: int = packed & 0xFF
		var recoil: int = packed >> 8
		if flash > 0:
			flash -= 1
		if recoil > 0:
			recoil -= 1
		if flash == 0 and recoil == 0:
			_expired_ids.append(int(key))
		else:
			_hit_fx[key] = flash | (recoil << 8)
	for id: int in _expired_ids:
		_hit_fx.erase(id)
	_expired_ids.clear()


func _decay_spawn_pops() -> void:
	if _spawn_pops.is_empty():
		return
	_expired_ids.clear()
	for key: Variant in _spawn_pops:
		var id: int = int(key)
		var remaining: int = int(_spawn_pops[key]) - 1
		if remaining <= 0:
			_expired_ids.append(id)
		else:
			_spawn_pops[key] = remaining
	for id: int in _expired_ids:
		_spawn_pops.erase(id)
	_expired_ids.clear()


func _take_effect(pool: Array[Dictionary]) -> Dictionary:
	if pool.is_empty():
		return {}
	var effect: Dictionary = pool.pop_back()
	return effect


func _recycle_effect(effect: Dictionary, pool: Array[Dictionary]) -> void:
	pool.append(effect)


func _remove_effect(effects: Array[Dictionary], index: int, pool: Array[Dictionary]) -> void:
	var effect: Dictionary = effects[index]
	effects.remove_at(index)
	_recycle_effect(effect, pool)


func _pop_effect(effects: Array[Dictionary], pool: Array[Dictionary]) -> void:
	var effect: Dictionary = effects.pop_front()
	_recycle_effect(effect, pool)


func _write_quad_transform(buffer: PackedFloat32Array, offset: int, basis: PackedFloat32Array, origin: Vector3) -> void:
	buffer[offset + 0] = basis[0]
	buffer[offset + 1] = basis[1]
	buffer[offset + 2] = basis[2]
	buffer[offset + 3] = origin.x
	buffer[offset + 4] = basis[4]
	buffer[offset + 5] = basis[5]
	buffer[offset + 6] = basis[6]
	buffer[offset + 7] = origin.y
	buffer[offset + 8] = basis[8]
	buffer[offset + 9] = basis[9]
	buffer[offset + 10] = basis[10]
	buffer[offset + 11] = origin.z


func _write_basis_transform(buffer: PackedFloat32Array, offset: int, basis: Basis, origin: Vector3) -> void:
	buffer[offset + 0] = basis.x.x
	buffer[offset + 1] = basis.y.x
	buffer[offset + 2] = basis.z.x
	buffer[offset + 3] = origin.x
	buffer[offset + 4] = basis.x.y
	buffer[offset + 5] = basis.y.y
	buffer[offset + 6] = basis.z.y
	buffer[offset + 7] = origin.y
	buffer[offset + 8] = basis.x.z
	buffer[offset + 9] = basis.y.z
	buffer[offset + 10] = basis.z.z
	buffer[offset + 11] = origin.z


func _static_data_for_id(id: int, enemy: bool, kind: int) -> PackedFloat32Array:
	var cache: Dictionary = _enemy_static if enemy else _ally_static
	var cache_key: int = id * 8 + kind if enemy else id
	if cache.has(cache_key):
		var cached: PackedFloat32Array = cache[cache_key]
		return cached
	var h1: int = _id_hash(id, HASH_SALT)
	var hashed_yaw: float = (float((h1 >> 13) & 255) / 255.0 - 0.5) * 0.20
	var cy: float = cos(hashed_yaw)
	var sy: float = sin(hashed_yaw)
	var data: PackedFloat32Array = PackedFloat32Array()
	data.resize(SOLDIER_FLOATS)
	var color: PackedFloat32Array
	if enemy:
		cy = -cy
		sy = -sy
		var base_scale: float = FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind])
		var y_scale: float = 1.0
		if kind == BattleRules.GRUNT:
			y_scale = 0.94 + float((h1 >> 21) & 255) * (0.12 / 255.0)
		if kind == BattleRules.GUNNER:
			y_scale *= GUNNER_CROUCH_SCALE
		data[0] = cy * base_scale
		data[2] = sy * base_scale
		data[5] = base_scale * y_scale
		data[8] = -sy * base_scale
		data[10] = cy * base_scale
		color = _enemy_colors[kind]
		data[19] = _enemy_tier(kind)
	else:
		var y_scale: float = FIGURE_SCALE * (0.94 + float((h1 >> 21) & 255) * (0.12 / 255.0))
		data[0] = cy * FIGURE_SCALE
		data[2] = sy * FIGURE_SCALE
		data[5] = y_scale
		data[8] = -sy * FIGURE_SCALE
		data[10] = cy * FIGURE_SCALE
		color = _team_colors[BattleRules.ALLY]
	data[12] = color[0]
	data[13] = color[1]
	data[14] = color[2]
	data[15] = color[3]
	data[16] = float((id * 37) % 100) / 100.0 + float((h1 >> 10) & 7)
	cache[cache_key] = data
	return data


func _write_allies(mm: MultiMesh) -> void:
	var soldiers: Troops = _world.state.allies
	var ids: PackedInt32Array = soldiers.id
	var xs: PackedInt32Array = soldiers.x
	var zs: PackedInt32Array = soldiers.z
	var foes: PackedInt32Array = soldiers.foe
	var count: int = soldiers.size()
	var cols: int = Formation.cols_for(count)
	var needed: int = count * SOLDIER_FLOATS
	var scratch: PackedFloat32Array = _grow_plain(_scratch_ally, needed)
	var required_offsets: int = count * 2
	if _organic_offsets.size() < required_offsets:
		_organic_offsets.resize(required_offsets)
	_set_counts(mm, count, count)
	var color: PackedFloat32Array = _team_colors[BattleRules.ALLY]
	var has_fx: bool = not _hit_fx.is_empty()
	var has_pops: bool = not _spawn_pops.is_empty()
	var organic_offsets: PackedFloat32Array = _organic_offsets
	var motion_time: float = float(_world.state.tick) / 60.0 if _clash_active else _time
	var offset: int = 0
	for i: int in count:
		var id: int = ids[i]
		var row: int = i / cols
		var clash_rewrite: bool = (_clash_active or _prev_clash_active) and row < CLASH_FRONT_ROWS
		var slot_changed: bool = i >= _prev_ally_count or _prev_ally_ids[i] != id
		# Inline _jostle() from the id hash; shadows reuse these exact offsets.
		var h0: int = _id_hash(id, 0)
		var jx: float = JOSTLE_X * sin(motion_time * (0.6 + float(h0 & 255) * (0.8 / 255.0))
				+ PHASE_UNIT * float((h0 >> 16) & 255))
		var jz: float = JOSTLE_Z * sin(motion_time * (0.6 + float((h0 >> 8) & 255) * (0.8 / 255.0))
				+ PHASE_UNIT * float((h0 >> 24) & 255))
		if _clash_active:
			var push: Vector2 = _clash_offset(id, row, false, zs[i])
			jx += push.x
			jz += push.y
		if _surge_amount > 0.0:
			jz -= _surge_amount * CLASH_SURGE_DISTANCE
		organic_offsets[i * 2] = jx
		organic_offsets[i * 2 + 1] = jz
		var rewrite_static: bool = slot_changed or clash_rewrite
		if slot_changed and not clash_rewrite:
			var static_data: PackedFloat32Array = _static_data_for_id(id, false, BattleRules.GRUNT)
			for j: int in SOLDIER_FLOATS:
				scratch[offset + j] = static_data[j]
		elif rewrite_static:
			var h1: int = _id_hash(id, HASH_SALT)
			var hashed_yaw: float = (float((h1 >> 13) & 255) / 255.0 - 0.5) * 0.20
			var cy: float = cos(hashed_yaw)
			var sy: float = sin(hashed_yaw)
			var y_scale: float = FIGURE_SCALE * (0.94 + float((h1 >> 21) & 255) * (0.12 / 255.0))
			var lean: float = _clash_lean(id, row) if clash_rewrite else 0.0
			if absf(lean) > 0.0001:
				var lean_basis: Basis = Basis(Vector3.UP, hashed_yaw) * Basis(Vector3.RIGHT, lean) \
						* Basis.from_scale(Vector3(FIGURE_SCALE, y_scale, FIGURE_SCALE))
				_write_basis_transform(scratch, offset, lean_basis, Vector3.ZERO)
			else:
				scratch[offset + 0] = cy * FIGURE_SCALE
				scratch[offset + 1] = 0.0
				scratch[offset + 2] = sy * FIGURE_SCALE
				scratch[offset + 4] = 0.0
				scratch[offset + 5] = y_scale
				scratch[offset + 6] = 0.0
				scratch[offset + 7] = 0.0
				scratch[offset + 8] = -sy * FIGURE_SCALE
				scratch[offset + 9] = 0.0
				scratch[offset + 10] = cy * FIGURE_SCALE
			scratch[offset + 12] = color[0]
			scratch[offset + 13] = color[1]
			scratch[offset + 14] = color[2]
			scratch[offset + 15] = color[3]
			scratch[offset + 16] = float((id * 37) % 100) / 100.0 + float((h1 >> 10) & 7)
		scratch[offset + 3] = float(xs[i] - BattleRules.START_X) * 0.001 + jx
		scratch[offset + 11] = -float(zs[i]) * 0.001 + jz
		var fx: int = int(_hit_fx.get(id, 0)) if has_fx else 0
		var attack: float = 0.0
		if _clash_active:
			attack = 1.0
		elif foes[i] >= 0:
			attack = 1.0
		elif (fx >> 8) > 0:
			attack = -float(fx >> 8) / float(RECOIL_FRAMES)
		scratch[offset + 17] = attack
		var flash: float = float(fx & 0xFF) / float(HIT_FLASH_FRAMES)
		scratch[offset + 18] = flash
		# The first snapshot establishes the starting squad without a spawn hop.
		# Ids never reuse, so id > _max_seen_ally_id is exactly "newly spawned";
		# such a soldier starts at full pop progress (POP_IN_FRAMES / POP_IN_FRAMES).
		var pop: float = 0.0
		if id > _max_seen_ally_id:
			if _initialized:
				_spawn_pops[id] = POP_IN_FRAMES
				pop = 1.0
			_max_seen_ally_id = id
		elif has_pops and _spawn_pops.has(id):
			pop = float(int(_spawn_pops[id])) / float(POP_IN_FRAMES)
		scratch[offset + 19] = pop
		offset += SOLDIER_FLOATS
	_organic_offsets = organic_offsets
	_initialized = true
	mm.buffer = scratch
	_scratch_ally = scratch


func _write_enemies(mm: MultiMesh) -> void:
	var count: int = 0
	for group: EnemyGroup in _world.state.groups:
		count += group.soldiers.size()
	var needed: int = count * SOLDIER_FLOATS
	var scratch: PackedFloat32Array = _grow_plain(_scratch_enemy, needed)
	_set_counts(mm, count, count)
	var has_fx: bool = not _hit_fx.is_empty()
	var last_kind: int = _enemy_bases.size() - 1
	var ally_count: int = _world.state.allies.size()
	var required_offsets: int = (ally_count + count) * 2
	if _organic_offsets.size() < required_offsets:
		_organic_offsets.resize(required_offsets)
	var organic_offsets: PackedFloat32Array = _organic_offsets
	var motion_time: float = float(_world.state.tick) / 60.0 if _clash_active else _time
	var enemy_index: int = 0
	var offset: int = 0
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var ids: PackedInt32Array = soldiers.id
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var foes: PackedInt32Array = soldiers.foe
		var kinds: PackedInt32Array = soldiers.kind
		var group_weaving: bool = not group.engaged
		var group_clash: bool = _clash_active and group.engaged
		var cols: int = Formation.cols_for(soldiers.size())
		for i: int in soldiers.size():
			var id: int = ids[i]
			var kind: int = clampi(kinds[i], 0, last_kind)
			var row: int = i / cols
			var clash_rewrite: bool = (_clash_active or _prev_clash_active) and group.engaged \
					and row < CLASH_FRONT_ROWS
			var cache_index: int = ally_count + enemy_index
			var enemy_slot: int = enemy_index
			var slot_changed: bool = enemy_slot >= _prev_enemy_count \
					or _prev_enemy_ids[enemy_slot] != id or _prev_enemy_kinds[enemy_slot] != kind
			# Inline _enemy_offset() from the id hash; shadows reuse these offsets.
			var h0: int = _id_hash(id, 0)
			var weave_phase: float = PHASE_UNIT * float((h0 >> 16) & 255)
			var jx: float = JOSTLE_X * sin(motion_time * (0.6 + float(h0 & 255) * (0.8 / 255.0)) + weave_phase)
			var jz: float = JOSTLE_Z * sin(motion_time * (0.6 + float((h0 >> 8) & 255) * (0.8 / 255.0))
					+ PHASE_UNIT * float((h0 >> 24) & 255))
			if kind >= BattleRules.BRUTE:
				jx *= 0.5
				jz *= 0.5
			elif kind == BattleRules.GRUNT and foes[i] < 0 and group_weaving:
				jx += 0.18 * sin(motion_time * 2.2 + weave_phase)
			if group_clash:
				var push: Vector2 = _clash_offset(id, row, true, zs[i])
				jx += push.x
				jz += push.y
			organic_offsets[cache_index * 2] = jx
			organic_offsets[cache_index * 2 + 1] = jz
			enemy_index += 1
			var flash: float = 0.0
			if has_fx:
				flash = float(int(_hit_fx.get(id, 0)) & 0xFF) / float(HIT_FLASH_FRAMES)
			var rewrite_static: bool = kind >= BattleRules.BRUTE or slot_changed or clash_rewrite
			if slot_changed and not clash_rewrite and kind < BattleRules.BRUTE:
				var static_data: PackedFloat32Array = _static_data_for_id(id, true, kind)
				for j: int in SOLDIER_FLOATS:
					scratch[offset + j] = static_data[j]
			elif rewrite_static:
				var h1: int = _id_hash(id, HASH_SALT)
				var hashed_yaw: float = (float((h1 >> 13) & 255) / 255.0 - 0.5) * 0.20
				var cy: float = -cos(hashed_yaw)
				var sy: float = -sin(hashed_yaw)
				var kind_size: float = float(BattleRules.KIND_SIZE[kind])
				var base_scale: float = FIGURE_SCALE * kind_size
				var xz_scale: float = 1.0
				var y_scale: float = 1.0
				if kind >= BattleRules.BRUTE and flash > 0.0:
					xz_scale = 1.0 + flash * 0.10
					y_scale = 1.0 - flash * 0.06
				elif kind == BattleRules.GRUNT:
					y_scale = 0.94 + float((h1 >> 21) & 255) * (0.12 / 255.0)
				if kind == BattleRules.GUNNER:
					# ADR-0021: gunners crouch, reading as heavy artillery at a glance.
					y_scale *= GUNNER_CROUCH_SCALE
				var x_scale: float = base_scale * xz_scale
				var y_scale_final: float = base_scale * y_scale
				var lean: float = _clash_lean(id, row) if group_clash and row < CLASH_FRONT_ROWS else 0.0
				if kind == BattleRules.BOMBER:
					lean = BOMBER_LEAN + 0.06 * sin(motion_time * 7.0 + float(id % 11))
				if absf(lean) > 0.0001:
					var lean_basis: Basis = Basis(Vector3.UP, PI + hashed_yaw) * Basis(Vector3.RIGHT, lean) \
							* Basis.from_scale(Vector3(x_scale, y_scale_final, x_scale))
					_write_basis_transform(scratch, offset, lean_basis, Vector3.ZERO)
				else:
					scratch[offset + 0] = cy * x_scale
					scratch[offset + 1] = 0.0
					scratch[offset + 2] = sy * x_scale
					scratch[offset + 4] = 0.0
					scratch[offset + 5] = y_scale_final
					scratch[offset + 6] = 0.0
					scratch[offset + 7] = 0.0
					scratch[offset + 8] = -sy * x_scale
					scratch[offset + 9] = 0.0
					scratch[offset + 10] = cy * x_scale
				var color: PackedFloat32Array = _enemy_colors[kind]
				scratch[offset + 12] = color[0]
				scratch[offset + 13] = color[1]
				scratch[offset + 14] = color[2]
				scratch[offset + 15] = color[3]
				scratch[offset + 16] = float((id * 37) % 100) / 100.0 + float((h1 >> 10) & 7)
				scratch[offset + 19] = _enemy_tier(kind)
			scratch[offset + 3] = float(xs[i] - BattleRules.START_X) * 0.001 + jx
			scratch[offset + 11] = -float(zs[i]) * 0.001 + jz
			scratch[offset + 17] = 1.0 if group_clash or foes[i] >= 0 else 0.0
			scratch[offset + 18] = flash
			offset += SOLDIER_FLOATS
	_organic_offsets = organic_offsets
	mm.buffer = scratch
	_scratch_enemy = scratch


## ADR-0023: tower shields, backpack bombs and their fuse lights share one
## pass over the enemy SoA. All three outputs are pooled MultiMesh buffers.
func _write_special_equipment() -> void:
	var shield_count: int = 0
	var bomber_count: int = 0
	for group: EnemyGroup in _world.state.groups:
		var kinds: PackedInt32Array = group.soldiers.kind
		for i: int in kinds.size():
			if kinds[i] == BattleRules.SHIELD:
				shield_count += 1
			elif kinds[i] == BattleRules.BOMBER:
				bomber_count += 1
	var shield_scratch: PackedFloat32Array = _grow_plain(_scratch_shields, shield_count * QUAD_FLOATS)
	var bomb_scratch: PackedFloat32Array = _grow_plain(_scratch_bombs, bomber_count * QUAD_FLOATS)
	var fuse_scratch: PackedFloat32Array = _grow_plain(_scratch_fuses, bomber_count * QUAD_FLOATS)
	_set_counts(shield_mm, shield_count, shield_count)
	_set_counts(bomb_mm, bomber_count, bomber_count)
	_set_counts(fuse_mm, bomber_count, bomber_count)
	var ally_count: int = _world.state.allies.size()
	var enemy_index: int = 0
	var shield_offset: int = 0
	var bomb_offset: int = 0
	var fuse_offset: int = 0
	var organic_offsets: PackedFloat32Array = _organic_offsets
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var ids: PackedInt32Array = soldiers.id
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var kinds: PackedInt32Array = soldiers.kind
		for i: int in soldiers.size():
			var kind: int = kinds[i]
			var cache_index: int = ally_count + enemy_index
			var jx: float = organic_offsets[cache_index * 2]
			var jz: float = organic_offsets[cache_index * 2 + 1]
			var equipment_scale: float = FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind])
			var equipment_origin: Vector3 = Vector3.ZERO
			if kind == BattleRules.SHIELD:
				equipment_origin = Vector3(
					float(xs[i] - BattleRules.START_X) / 1000.0 + jx,
					0.82 * equipment_scale,
					-float(zs[i]) / 1000.0 + jz + 0.38 * equipment_scale)
				var shield_basis: Basis = Basis.from_scale(Vector3.ONE * equipment_scale)
				_write_basis_transform(shield_scratch, shield_offset, shield_basis, equipment_origin)
				var shield_color: Color = SHIELD_COLOR if ids[i] % 3 == 0 else SHIELD_STEEL_COLOR
				shield_scratch[shield_offset + 12] = shield_color.r
				shield_scratch[shield_offset + 13] = shield_color.g
				shield_scratch[shield_offset + 14] = shield_color.b
				shield_scratch[shield_offset + 15] = 1.0
				shield_offset += QUAD_FLOATS
			elif kind == BattleRules.BOMBER:
				equipment_origin = Vector3(
					float(xs[i] - BattleRules.START_X) / 1000.0 + jx,
					1.05 * equipment_scale,
					-float(zs[i]) / 1000.0 + jz - 0.34 * equipment_scale)
				var bomb_basis: Basis = Basis.from_scale(Vector3.ONE * equipment_scale)
				_write_basis_transform(bomb_scratch, bomb_offset, bomb_basis, equipment_origin)
				bomb_scratch[bomb_offset + 12] = BOMBER_DARK_COLOR.r
				bomb_scratch[bomb_offset + 13] = BOMBER_DARK_COLOR.g
				bomb_scratch[bomb_offset + 14] = BOMBER_DARK_COLOR.b
				bomb_scratch[bomb_offset + 15] = 1.0
				bomb_offset += QUAD_FLOATS
				var phase: float = bomber_fuse_phase(ids[i], zs[i], _world.state.tick)
				var blink: float = 0.5 + 0.5 * sin(TAU * phase)
				var fuse_size: float = 0.20 * equipment_scale * (0.75 + 0.35 * blink)
				var fuse_origin: Vector3 = Vector3(equipment_origin.x, 1.38 * equipment_scale,
						equipment_origin.z - 0.05 * equipment_scale)
				_write_billboard_quad(fuse_scratch, fuse_offset, fuse_size, fuse_origin)
				var fuse_color: Color = Color("#ffd166").lerp(Color("#ff4d00"), blink)
				fuse_color.a = 0.25 + 0.75 * blink
				fuse_scratch[fuse_offset + 12] = fuse_color.r
				fuse_scratch[fuse_offset + 13] = fuse_color.g
				fuse_scratch[fuse_offset + 14] = fuse_color.b
				fuse_scratch[fuse_offset + 15] = fuse_color.a
				fuse_offset += QUAD_FLOATS
			enemy_index += 1
	shield_mm.buffer = shield_scratch
	bomb_mm.buffer = bomb_scratch
	fuse_mm.buffer = fuse_scratch
	_scratch_shields = shield_scratch
	_scratch_bombs = bomb_scratch
	_scratch_fuses = fuse_scratch


static func bomber_fuse_phase(id: int, z: int, tick: int) -> float:
	var proximity: float = clampf(1.0 - float(z) / float(BattleRules.SPAWN_Z), 0.0, 1.0)
	return fposmod(float(tick) * (0.035 + 0.12 * proximity) + float(id % 7) * 0.11, 1.0)


## One soft smoke puff per rocket, following the projectile rather than the
## currently equipped weapon. The buffer is reused like every other pool.
func _write_rocket_trails() -> void:
	var bullets: Shots = _world.state.bullets
	var count: int = 0
	for i: int in bullets.size():
		if i < bullets.splash.size() and bullets.splash[i] > 0:
			count += 1
	var scratch: PackedFloat32Array = _grow_plain(_scratch_rocket_trails, count * QUAD_FLOATS)
	_set_counts(rocket_trail_mm, count, count)
	var offset: int = 0
	for i: int in bullets.size():
		if i >= bullets.splash.size() or bullets.splash[i] <= 0:
			continue
		var pulse: float = 0.82 + 0.18 * sin(float(_world.state.tick) * 0.4 + float(i))
		var origin: Vector3 = Vector3(
			float(bullets.x[i] - BattleRules.START_X) / 1000.0,
			BULLET_HEIGHT - 0.08, -float(bullets.z[i]) / 1000.0 + 0.38)
		_write_billboard_quad(scratch, offset, 0.34 * pulse, origin)
		var color: Color = ROCKET_TRAIL_COLOR
		color.a = 0.42
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	rocket_trail_mm.buffer = scratch
	_scratch_rocket_trails = scratch


func _write_shadows(mm: MultiMesh) -> void:
	var allies: Troops = _world.state.allies
	var ally_count: int = allies.size()
	var enemy_count: int = 0
	for group: EnemyGroup in _world.state.groups:
		enemy_count += group.soldiers.size()
	var count: int = ally_count + enemy_count
	var scratch: PackedFloat32Array = _grow_plain(_scratch_shadows, count * QUAD_FLOATS)
	_set_counts(mm, count, count)
	var ally_xs: PackedInt32Array = allies.x
	var ally_zs: PackedInt32Array = allies.z
	var ally_basis: PackedFloat32Array = _shadow_bases[0]
	# Ally shadows share one constant pattern (basis, ground height, colour); only
	# x/z change per frame. Enemy slots are rewritten in full because a slot's
	# kind shifts when groups die. Slots this frame's enemy writes may clobber
	# lose their pre-filled constants, so cap the pre-filled span at the ally area.
	var ally_slots: int = ally_count * QUAD_FLOATS
	var prefilled: int = mini(_shadow_const_filled, scratch.size())
	if enemy_count > 0 and prefilled > ally_slots:
		prefilled = ally_slots
	var offset: int = 0
	var shadow_r: float = SHADOW_COLOR.r
	var shadow_g: float = SHADOW_COLOR.g
	var shadow_b: float = SHADOW_COLOR.b
	var shadow_a: float = SHADOW_COLOR.a
	var organic_offsets: PackedFloat32Array = _organic_offsets
	for i: int in ally_count:
		if offset >= prefilled:
			scratch[offset + 0] = ally_basis[0]
			scratch[offset + 1] = ally_basis[1]
			scratch[offset + 2] = ally_basis[2]
			scratch[offset + 4] = ally_basis[4]
			scratch[offset + 5] = ally_basis[5]
			scratch[offset + 6] = ally_basis[6]
			scratch[offset + 7] = SHADOW_Y
			scratch[offset + 8] = ally_basis[8]
			scratch[offset + 9] = ally_basis[9]
			scratch[offset + 10] = ally_basis[10]
			scratch[offset + 12] = shadow_r
			scratch[offset + 13] = shadow_g
			scratch[offset + 14] = shadow_b
			scratch[offset + 15] = shadow_a
		scratch[offset + 3] = float(ally_xs[i] - BattleRules.START_X) * 0.001 + organic_offsets[i * 2]
		scratch[offset + 11] = -float(ally_zs[i]) * 0.001 + organic_offsets[i * 2 + 1]
		offset += QUAD_FLOATS
	_shadow_const_filled = ally_slots
	var enemy_index: int = 0
	var ally_count_shifted: bool = ally_count != _prev_ally_count
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var kinds: PackedInt32Array = soldiers.kind
		for i: int in soldiers.size():
			var kind: int = clampi(kinds[i], 0, BattleRules.KIND_SIZE.size() - 1)
			var basis: PackedFloat32Array = _shadow_bases[kind + 1]
			var offset_index: int = (ally_count + enemy_index) * 2
			var rewrite_slot: bool = ally_count_shifted or enemy_index >= _prev_enemy_count
			if not rewrite_slot:
				rewrite_slot = kinds[i] != _prev_enemy_kinds[enemy_index]
			enemy_index += 1
			if rewrite_slot:
				scratch[offset + 0] = basis[0]
				scratch[offset + 1] = basis[1]
				scratch[offset + 2] = basis[2]
				scratch[offset + 4] = basis[4]
				scratch[offset + 5] = basis[5]
				scratch[offset + 6] = basis[6]
				scratch[offset + 7] = SHADOW_Y
				scratch[offset + 8] = basis[8]
				scratch[offset + 9] = basis[9]
				scratch[offset + 10] = basis[10]
				scratch[offset + 12] = shadow_r
				scratch[offset + 13] = shadow_g
				scratch[offset + 14] = shadow_b
				scratch[offset + 15] = shadow_a
			scratch[offset + 3] = float(xs[i] - BattleRules.START_X) * 0.001 + organic_offsets[offset_index]
			scratch[offset + 11] = -float(zs[i]) * 0.001 + organic_offsets[offset_index + 1]
			offset += QUAD_FLOATS
	mm.buffer = scratch
	_scratch_shadows = scratch


func _write_health_bars(mm: MultiMesh) -> void:
	var count: int = 0
	for group: EnemyGroup in _world.state.groups:
		var kinds: PackedInt32Array = group.soldiers.kind
		for i: int in group.soldiers.size():
			if kinds[i] >= BattleRules.BRUTE:
				count += 1
	var scratch: PackedFloat32Array = _grow_plain(_scratch_health, count * QUAD_FLOATS)
	_set_counts(mm, count, count)
	var offset: int = 0
	for group: EnemyGroup in _world.state.groups:
		var soldiers: Troops = group.soldiers
		var kinds: PackedInt32Array = soldiers.kind
		var xs: PackedInt32Array = soldiers.x
		var zs: PackedInt32Array = soldiers.z
		var hps: PackedInt32Array = soldiers.hp
		for i: int in soldiers.size():
			var kind: int = kinds[i]
			if kind < BattleRules.BRUTE:
				continue
			var size: float = float(BattleRules.KIND_SIZE[kind])
			var fraction: float = clampf(float(hps[i]) / float(BattleRules.kind_hp(kind, group.wave)), 0.0, 1.0)
			var bar_width: float = HEALTH_BAR_WIDTH * size
			var bar_height: float = HEALTH_BAR_HEIGHT * size
			var origin: Vector3 = Vector3(
				float(xs[i] - BattleRules.START_X) / 1000.0 - bar_width * (1.0 - fraction) * 0.5,
				(FIGURE_HEIGHT + HEALTH_BAR_GAP) * size, -float(zs[i]) / 1000.0)
			scratch[offset + 0] = bar_width * fraction
			scratch[offset + 1] = 0.0
			scratch[offset + 2] = 0.0
			scratch[offset + 3] = origin.x
			scratch[offset + 4] = 0.0
			scratch[offset + 5] = bar_height
			scratch[offset + 6] = 0.0
			scratch[offset + 7] = origin.y
			scratch[offset + 8] = 0.0
			scratch[offset + 9] = 0.0
			scratch[offset + 10] = 1.0
			scratch[offset + 11] = origin.z
			var color: Color = HEALTH_LOW_COLOR.lerp(HEALTH_FULL_COLOR, fraction)
			scratch[offset + 12] = color.r
			scratch[offset + 13] = color.g
			scratch[offset + 14] = color.b
			scratch[offset + 15] = color.a
			offset += QUAD_FLOATS
	mm.buffer = scratch
	_scratch_health = scratch


func _write_bullets(bullets: Shots) -> void:
	var xs: PackedInt32Array = bullets.x
	var zs: PackedInt32Array = bullets.z
	var dmgs: PackedInt32Array = bullets.dmg
	var ids: PackedInt32Array = bullets.id
	var pierces: PackedInt32Array = bullets.pierce
	var splashes: PackedInt32Array = bullets.splash
	var armors: PackedInt32Array = bullets.armor
	var count: int = bullets.size()
	var scratch: PackedFloat32Array = _grow_plain(_scratch_bullets, count * QUAD_FLOATS)
	_set_counts(bullet_mm, count, count)
	var weapon: int = clampi(_world.state.weapon, 0, BattleRules.WEAPON_NAMES.size() - 1)
	var offset: int = 0
	for i: int in count:
		var heavy: bool = dmgs[i] >= BULLET_HEAVY_DAMAGE
		var bullet_weapon: int = weapon
		# Shots carry their own weapon properties; the active pickup may already
		# have changed while an older projectile is still in flight.
		if i < pierces.size() and pierces[i] > 0:
			bullet_weapon = BattleRules.LASER
		elif i < splashes.size() and splashes[i] > 0:
			bullet_weapon = BattleRules.ROCKET
		elif i < armors.size() and armors[i] == 100 \
				and dmgs[i] == BattleRules.WEAPON_DAMAGE[BattleRules.LASER]:
			bullet_weapon = BattleRules.LASER
		elif heavy:
			bullet_weapon = BattleRules.HEAVY
		elif bullet_weapon == BattleRules.HEAVY:
			bullet_weapon = BattleRules.RIFLE
		var basis: PackedFloat32Array = _bullet_basis
		var color: Color = BULLET_COLOR
		if bullet_weapon == BattleRules.RAPID:
			basis = _bullet_basis_rapid
			color = BULLET_RAPID_COLOR
		elif bullet_weapon == BattleRules.SPREAD:
			basis = _bullet_basis_spread
			color = BULLET_SPREAD_COLOR
		elif bullet_weapon == BattleRules.HEAVY:
			basis = _bullet_basis_heavy
			color = BULLET_HEAVY_COLOR
		elif bullet_weapon == BattleRules.LASER:
			basis = _bullet_basis_laser
			color = BULLET_LASER_COLOR if (ids[i] & 1) == 0 else BULLET_LASER_MAGENTA_COLOR
		elif bullet_weapon == BattleRules.ROCKET:
			basis = _bullet_basis_rocket
			color = BULLET_ROCKET_COLOR
		var origin: Vector3 = Vector3(
			float(xs[i] - BattleRules.START_X) / 1000.0, BULLET_HEIGHT, -float(zs[i]) / 1000.0)
		_write_quad_transform(scratch, offset, basis, origin)
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	bullet_mm.buffer = scratch
	_scratch_bullets = scratch


func _advance_effects(effects: Array[Dictionary], lifetime: float, delta: float, pool: Array[Dictionary]) -> void:
	var index: int = effects.size() - 1
	while index >= 0:
		var age: float = float(effects[index]["age"]) + delta
		if age < lifetime:
			effects[index]["age"] = age
		else:
			_remove_effect(effects, index, pool)
		index -= 1


func _write_deaths() -> void:
	var count: int = death_effects.size()
	var scratch: PackedFloat32Array = _grow_plain(_scratch_deaths, count * SOLDIER_FLOATS)
	_set_counts(death_mm, count, count)
	var offset: int = 0
	for effect: Dictionary in death_effects:
		var progress: float = clampf(float(effect["age"]) / DEATH_LIFETIME, 0.0, 1.0)
		var team: int = int(effect["team"])
		var kind: int = clampi(int(effect["kind"]), 0, BattleRules.KIND_SIZE.size() - 1)
		var origin: Vector3 = effect["position"]
		origin.x += float(effect["vx"]) * progress
		origin.z += float(effect["vz"]) * progress
		origin.y += 4.0 * progress * (1.0 - progress) * float(effect["peak_h"])
		var yaw: float = 0.0 if team == BattleRules.ALLY else PI
		var tumble: Basis = Basis.from_euler(Vector3(
			float(effect["pitch"]) * progress, yaw, float(effect["roll"]) * progress))
		var shrink: float = 1.0 - (0.55 if bool(effect["gate_loss"]) else 0.18) * progress
		var size: float = FIGURE_SCALE * float(BattleRules.KIND_SIZE[kind]) * shrink
		var basis: Basis = tumble.scaled(Vector3.ONE * size)
		_write_basis_transform(scratch, offset, basis, origin)
		var color: Color = ALLY_COLOR if team == BattleRules.ALLY else _death_color(kind)
		color.a = 1.0 - progress
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		scratch[offset + 16] = float(effect["phase"])
		scratch[offset + 17] = 1.0 if bool(effect.get("clash", false)) else 0.0
		scratch[offset + 18] = 0.0
		scratch[offset + 19] = _enemy_tier(kind) if team == BattleRules.ENEMY else 0.0
		offset += SOLDIER_FLOATS
	death_mm.buffer = scratch
	_scratch_deaths = scratch


func _advance_sparks() -> void:
	var index: int = spark_effects.size() - 1
	while index >= 0:
		var frames: int = int(spark_effects[index]["frames"]) + 1
		if frames < SPARK_FRAMES:
			spark_effects[index]["frames"] = frames
		else:
			_remove_effect(spark_effects, index, _spark_recycle)
		index -= 1


func _write_sparks() -> void:
	var count: int = spark_effects.size()
	var scratch: PackedFloat32Array = _grow_plain(_scratch_sparks, count * QUAD_FLOATS)
	_set_counts(spark_mm, count, count)
	var offset: int = 0
	for effect: Dictionary in spark_effects:
		var progress: float = clampf(float(effect["frames"]) / float(SPARK_FRAMES), 0.0, 1.0)
		var size: float = SPARK_SIZE_START + (SPARK_SIZE_END - SPARK_SIZE_START) * progress
		if bool(effect.get("clash", false)):
			size *= 1.8
		var width: float = size * 0.22
		var basis: PackedFloat32Array = effect["basis"]
		var origin: Vector3 = effect["position"]
		scratch[offset + 0] = basis[0] * size
		scratch[offset + 1] = basis[1] * width
		scratch[offset + 2] = basis[2]
		scratch[offset + 3] = origin.x
		scratch[offset + 4] = basis[4] * size
		scratch[offset + 5] = basis[5] * width
		scratch[offset + 6] = basis[6]
		scratch[offset + 7] = origin.y
		scratch[offset + 8] = basis[8] * size
		scratch[offset + 9] = basis[9] * width
		scratch[offset + 10] = basis[10]
		scratch[offset + 11] = origin.z
		var color: Color
		if bool(effect["melee"]):
			color = SPARK_MELEE_START_COLOR.lerp(SPARK_MELEE_END_COLOR, progress)
		elif bool(effect.get("shield", false)):
			color = SPARK_SHIELD_START_COLOR.lerp(SPARK_SHIELD_END_COLOR, progress)
		else:
			color = SPARK_START_COLOR.lerp(SPARK_END_COLOR, progress)
		color.a = 1.0 - progress
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	spark_mm.buffer = scratch
	_scratch_sparks = scratch


func _advance_muzzles() -> void:
	var index: int = muzzle_effects.size() - 1
	while index >= 0:
		var frames: int = int(muzzle_effects[index]["frames"]) + 1
		if frames < MUZZLE_FRAMES:
			muzzle_effects[index]["frames"] = frames
		else:
			_remove_effect(muzzle_effects, index, _muzzle_recycle)
		index -= 1


func _write_muzzles() -> void:
	var count: int = muzzle_effects.size()
	var scratch: PackedFloat32Array = _grow_plain(_scratch_muzzles, count * QUAD_FLOATS)
	_set_counts(muzzle_mm, count, count)
	var offset: int = 0
	for effect: Dictionary in muzzle_effects:
		var progress: float = clampf(float(effect["frames"]) / float(MUZZLE_FRAMES), 0.0, 1.0)
		var weapon: int = clampi(int(effect["weapon"]), 0, BattleRules.WEAPON_NAMES.size() - 1)
		var size: float = MUZZLE_SIZE * (1.0 + progress * 0.25)
		if weapon == BattleRules.HEAVY:
			size *= 1.5
		# FRENZY (ADR-0021): muzzle flashes read bigger while the army glows.
		size *= 1.0 + 0.5 * frenzy_glow
		var origin: Vector3 = effect["position"]
		scratch[offset + 0] = size
		scratch[offset + 1] = 0.0
		scratch[offset + 2] = 0.0
		scratch[offset + 3] = origin.x
		scratch[offset + 4] = 0.0
		scratch[offset + 5] = size
		scratch[offset + 6] = 0.0
		scratch[offset + 7] = origin.y
		scratch[offset + 8] = 0.0
		scratch[offset + 9] = 0.0
		scratch[offset + 10] = 1.0
		scratch[offset + 11] = origin.z
		var color: Color = MUZZLE_RIFLE_COLOR
		if weapon == BattleRules.RAPID:
			color = MUZZLE_RAPID_COLOR
		elif weapon == BattleRules.SPREAD:
			color = MUZZLE_SPREAD_COLOR
		elif weapon == BattleRules.HEAVY:
			color = MUZZLE_HEAVY_COLOR
		elif weapon == BattleRules.LASER:
			color = MUZZLE_LASER_COLOR
		elif weapon == BattleRules.ROCKET:
			color = MUZZLE_ROCKET_COLOR
		color.a = 1.0 - progress
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	muzzle_mm.buffer = scratch
	_scratch_muzzles = scratch


func _advance_dust() -> void:
	var index: int = dust_effects.size() - 1
	while index >= 0:
		var frames: int = int(dust_effects[index]["frames"]) + 1
		if frames < DUST_FRAMES:
			dust_effects[index]["frames"] = frames
		else:
			_remove_effect(dust_effects, index, _dust_recycle)
		index -= 1


## ADR-0022 contact-line brawl FX. The fixed dust/spark pools are shared with
## the older effects; no nodes or per-soldier effect objects are created here.
func _emit_clash_fx(events: Array[Dictionary]) -> void:
	if not _clash_active or not _clash_overlap:
		return
	var now: int = _world.state.tick
	if now == _last_clash_fx_tick and events.is_empty():
		return
	if _last_clash_fx_tick >= 0 and now != _last_clash_fx_tick \
			and now - _last_clash_fx_tick < CLASH_FX_INTERVAL_TICKS:
		return
	_last_clash_fx_tick = now
	var recent: int = _recent_clash_kills()
	var heat: float = clampf(float(recent) / 24.0, 0.0, 1.0)
	var dust_count: int = 3 + int(heat * 8.0)
	var spark_count: int = 2 + int(heat * 8.0)
	var span: int = maxi(0, _clash_max_x - _clash_min_x)
	for n: int in dust_count:
		var h: int = _id_hash(now * 131 + n * 37, HASH_SALT)
		var x: int = _clash_min_x + h % (span + 1)
		var z_offset: int = int((h >> 8) & 255) % 161 - 80
		var z: int = clampi(_clash_contact_z + z_offset, BattleRules.ALLY_FRONT_Z, BattleRules.CONTACT_Z)
		_emit_dust(x, z, 0.75 + 0.45 * heat, false, true)
	for n: int in spark_count:
		var h: int = _id_hash(now * 197 + n * 53, HASH_SALT)
		var x: int = _clash_min_x + h % (span + 1)
		var z_offset: int = int((h >> 16) & 255) % 121 - 60
		var z: int = clampi(_clash_contact_z + z_offset, BattleRules.ALLY_FRONT_Z, BattleRules.CONTACT_Z)
		_spawn_clash_spark(x, z, n)


func _spawn_clash_spark(x: int, z: int, salt: int) -> void:
	while spark_effects.size() >= MAX_SPARKS:
		_pop_effect(spark_effects, _spark_recycle)
	var h: int = _id_hash(x + _world.state.tick * 17 + salt * 31, HASH_SALT)
	var position: Vector3 = _map_position(x, z)
	position.y = 0.35 + float((h >> 8) & 255) / 255.0 * 0.35
	var effect: Dictionary = _take_effect(_spark_recycle)
	effect["position"] = position
	effect["frames"] = 0
	effect["basis"] = _spark_basis(h & 255, 256, true)
	effect["melee"] = false
	effect["clash"] = true
	spark_effects.append(effect)


func _spawn_clash_ring(x: int, z: int, size: float) -> void:
	while clash_ring_effects.size() >= MAX_CLASH_RINGS:
		_pop_effect(clash_ring_effects, _ring_recycle)
	var position: Vector3 = _map_position(x, z)
	position.y = 0.06
	var effect: Dictionary = _take_effect(_ring_recycle)
	effect["position"] = position
	effect["age"] = 0.0
	effect["size"] = size
	clash_ring_effects.append(effect)
	# A ring alone is hidden by the crowd at gameplay distance; a few rising
	# puffs make the same impact readable without adding another draw pool.
	var spread: int = int(180.0 * size)
	for n: int in 3:
		var h: int = _id_hash(x + z + n * 97, HASH_SALT)
		var px: int = x + int(h & 255) * spread / 255 - spread / 2
		var pz: int = z + int((h >> 8) & 255) * spread / 255 - spread / 2
		pz = clampi(pz, BattleRules.ALLY_FRONT_Z, BattleRules.CONTACT_Z)
		_emit_dust(px, pz, 0.65 + size * 0.35, false, true)


func _advance_clash_rings(delta: float) -> void:
	var index: int = clash_ring_effects.size() - 1
	while index >= 0:
		var age: float = float(clash_ring_effects[index]["age"]) + delta
		if age < CLASH_RING_LIFETIME:
			clash_ring_effects[index]["age"] = age
		else:
			_remove_effect(clash_ring_effects, index, _ring_recycle)
		index -= 1


func _emit_marching_dust() -> void:
	_dust_frame += 1
	var allies: Troops = _world.state.allies
	if not allies.is_empty():
		var interval: int = 3 if absf(_lateral_delta) > 0.05 else 6
		if _dust_frame % interval == 0:
			var cols: int = mini(Formation.cols_for(allies.size()), allies.size())
			_emit_dust(allies.x[0], allies.z[0], 1.0, true)
			if cols > 1:
				_emit_dust(allies.x[cols - 1], allies.z[cols - 1], 1.0, true)
	if _dust_frame == 1 or _dust_frame % 8 == 0:
		for group: EnemyGroup in _world.state.groups:
			var soldiers: Troops = group.soldiers
			var xs: PackedInt32Array = soldiers.x
			var zs: PackedInt32Array = soldiers.z
			var kinds: PackedInt32Array = soldiers.kind
			for i: int in soldiers.size():
				var kind: int = kinds[i]
				if kind >= BattleRules.GIANT:
					_emit_dust(xs[i], zs[i], float(BattleRules.KIND_SIZE[kind]), false)


func _emit_dust(x: int, z: int, size: float, behind: bool, vertical: bool = false) -> void:
	while dust_effects.size() >= MAX_DUST:
		_pop_effect(dust_effects, _dust_recycle)
	var position: Vector3 = _map_position(x, z)
	var basis: PackedFloat32Array
	var drift: Vector3
	var alpha: float = DUST_ALPHA
	if vertical:
		# A camera-facing puff stays visible above the crowded contact line.
		position.y = 0.16 + 0.08 * size
		drift = Vector3(0.0, 0.18, 0.03)
		alpha = 0.62
	else:
		position.y = 0.035
		if behind:
			position.z += 0.22 * size
		drift = Vector3(0.0, 0.12, 0.08 if behind else 0.0)
	basis = _dust_basis(size, vertical, behind)
	var effect: Dictionary = _take_effect(_dust_recycle)
	effect["position"] = position
	effect["frames"] = 0
	effect["basis"] = basis
	effect["drift"] = drift
	effect["alpha"] = alpha
	dust_effects.append(effect)


func _write_dust() -> void:
	var count: int = dust_effects.size()
	var scratch: PackedFloat32Array = _grow_plain(_scratch_dust, count * QUAD_FLOATS)
	_set_counts(dust_mm, count, count)
	var offset: int = 0
	for effect: Dictionary in dust_effects:
		var progress: float = clampf(float(effect["frames"]) / float(DUST_FRAMES), 0.0, 1.0)
		var expansion: float = 1.0 + progress * 0.8
		var basis: PackedFloat32Array = effect["basis"]
		var origin: Vector3 = effect["position"] + effect["drift"] * progress
		_write_quad_transform(scratch, offset, basis, origin)
		scratch[offset + 0] *= expansion
		scratch[offset + 1] *= expansion
		scratch[offset + 2] *= expansion
		scratch[offset + 4] *= expansion
		scratch[offset + 5] *= expansion
		scratch[offset + 6] *= expansion
		scratch[offset + 8] *= expansion
		scratch[offset + 9] *= expansion
		scratch[offset + 10] *= expansion
		var color: Color = DUST_COLOR
		color.a = float(effect.get("alpha", DUST_ALPHA)) * (1.0 - progress)
		scratch[offset + 12] = color.r
		scratch[offset + 13] = color.g
		scratch[offset + 14] = color.b
		scratch[offset + 15] = color.a
		offset += QUAD_FLOATS
	dust_mm.buffer = scratch
	_scratch_dust = scratch


## FRENZY (ADR-0021): allies glow bright gold-yellow (#ffbe0b); eases over ~0.2 s.
func _update_frenzy(delta: float) -> void:
	var target: float = 1.0 if _world.state.frenzy_ticks > 0 else 0.0
	var step: float = delta / FRENZY_EASE_TIME
	if frenzy_glow < target:
		frenzy_glow = minf(frenzy_glow + step, target)
	elif frenzy_glow > target:
		frenzy_glow = maxf(frenzy_glow - step, target)
	if _ally_material != null and absf(frenzy_glow - _last_frenzy_shader) > 0.000001:
		_ally_material.set_shader_parameter("frenzy_glow", frenzy_glow)
		_last_frenzy_shader = frenzy_glow


func _advance_bursts(delta: float) -> void:
	var index: int = burst_effects.size() - 1
	while index >= 0:
		var age: float = float(burst_effects[index]["age"]) + delta
		if age < BURST_LIFETIME:
			burst_effects[index]["age"] = age
		else:
			_remove_effect(burst_effects, index, _burst_recycle)
		index -= 1


func _spawn_burst_effect(x: int, hits: int, z: int = 0, size: float = 1.0,
		kind: String = "shell") -> void:
	while burst_effects.size() >= MAX_BURSTS:
		_pop_effect(burst_effects, _burst_recycle)
	var effect: Dictionary = _take_effect(_burst_recycle)
	effect["x"] = x
	effect["z"] = z
	effect["hits"] = hits
	effect["size"] = size
	effect["kind"] = kind
	effect["age"] = 0.0
	burst_effects.append(effect)


func _spawn_blast_dust(x: int, z: int, count: int, size: float) -> void:
	for n: int in count:
		var h: int = _id_hash(x + z + n * 97, HASH_SALT)
		var spread: int = int(420.0 * size)
		var px: int = x + int(h & 255) * spread / 255 - spread / 2
		var pz: int = z + int((h >> 8) & 255) * spread / 255 - spread / 2
		_emit_dust(px, pz, size, false, true)


## ArenaView owns the actual chase-camera shake. CrowdView only requests it
## for the new bomber event, keeping camera policy in one place.
func _request_screen_shake(amount: float) -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	for child: Node in parent.get_children():
		if child != self and child.has_method("_add_shake"):
			child.call("_add_shake", amount)
			return


func _prune_shell_maps(shells: ShellList) -> void:
	var ids: PackedInt32Array = shells.id
	for key: Variant in _shell_lane_z.keys():
		var alive: bool = false
		for i: int in ids.size():
			if ids[i] == int(key):
				alive = true
				break
		if not alive:
			_shell_lane_z.erase(int(key))
			_shell_lane_x.erase(int(key))
			_shell_gunner_x.erase(int(key))
			_shell_pulse.erase(int(key))


## Flat ground quad: width along X, depth along Z, constant basis columns.
func _write_flat_quad(buffer: PackedFloat32Array, offset: int, width: float, depth: float,
		origin: Vector3) -> void:
	buffer[offset + 0] = width
	buffer[offset + 1] = 0.0
	buffer[offset + 2] = 0.0
	buffer[offset + 3] = origin.x
	# Row-major basis rows matching _flat_basis_floats: local X -> +X*width,
	# local Y -> -Z*depth, local Z (normal) -> +Y.
	buffer[offset + 4] = 0.0
	buffer[offset + 5] = 0.0
	buffer[offset + 6] = 1.0
	buffer[offset + 7] = origin.y
	buffer[offset + 8] = 0.0
	buffer[offset + 9] = -depth
	buffer[offset + 10] = 0.0
	buffer[offset + 11] = origin.z


## Camera-facing vertical quad (normal +Z, no roll): burst flashes stand at
## torso height above the crowd instead of lying buried under it.
func _write_billboard_quad(buffer: PackedFloat32Array, offset: int, size: float,
		origin: Vector3) -> void:
	buffer[offset + 0] = size
	buffer[offset + 1] = 0.0
	buffer[offset + 2] = 0.0
	buffer[offset + 3] = origin.x
	buffer[offset + 4] = 0.0
	buffer[offset + 5] = size
	buffer[offset + 6] = 0.0
	buffer[offset + 7] = origin.y
	buffer[offset + 8] = 0.0
	buffer[offset + 9] = 0.0
	buffer[offset + 10] = size
	buffer[offset + 11] = origin.z


func _death_color(kind: int) -> Color:
	var packed: PackedFloat32Array = _enemy_colors[kind]
	return Color(packed[0], packed[1], packed[2], packed[3])


## Armor tier per enemy kind for the stick shader. Brute/giant/boss sit at
## 1/3, 2/3 and 1.0, tripping the pauldron/horn/crown thresholds; gunners get a
## low tier that trips none of them but still eases the stride.
static func _enemy_tier(kind: int) -> float:
	if kind == BattleRules.GUNNER or kind == BattleRules.SHIELD or kind == BattleRules.BOMBER:
		return GUNNER_TIER
	return float(kind) / 3.0


## Lane pulse proximity: 0 while the shell still sits at the gunner line, 1 at
## the army. Drives how fast the hazard lane pulses.
static func lane_proximity(z: int, far_z: int) -> float:
	return clampf(1.0 - float(z) / maxf(float(far_z), 1.0), 0.0, 1.0)


## ADR-0021: one stubby tube per gunner soldier on its shoulder, aimed at the
## squad. Only gunner groups are iterated; shells and other soldiers are untouched.
func _write_gunner_tubes(mm: MultiMesh) -> void:
	var count: int = 0
	for group: EnemyGroup in _world.state.groups:
		var kinds: PackedInt32Array = group.soldiers.kind
		for i: int in group.soldiers.size():
			if kinds[i] == BattleRules.GUNNER:
				count += 1
	var scratch: PackedFloat32Array = _grow_plain(_scratch_tubes, count * QUAD_FLOATS)
	_set_counts(mm, count, count)
	if count > 0:
		var squad_x: int = _world.state.squad_x
		var offset: int = 0
		for group: EnemyGroup in _world.state.groups:
			var soldiers: Troops = group.soldiers
			var xs: PackedInt32Array = soldiers.x
			var zs: PackedInt32Array = soldiers.z
			var kinds: PackedInt32Array = soldiers.kind
			for i: int in soldiers.size():
				if kinds[i] != BattleRules.GUNNER:
					continue
				var yaw: float = atan2(float(squad_x - xs[i]), float(zs[i]))
				var sin_yaw: float = sin(yaw)
				var cos_yaw: float = cos(yaw)
				var origin: Vector3 = Vector3(
						float(xs[i] - BattleRules.START_X) / 1000.0 + sin_yaw * GUNNER_TUBE_FORWARD,
						GUNNER_TUBE_HEIGHT,
						-float(zs[i]) / 1000.0 + cos_yaw * GUNNER_TUBE_FORWARD)
				var basis: Basis = Basis(Vector3.UP, yaw)
				# The BoxMesh already carries the tube size: scale it once, not twice
				# (the duplicate Basis.from_scale shrank tubes to sub-pixel).
				_write_basis_transform(scratch, offset, basis, origin)
				scratch[offset + 12] = GUNNER_TUBE_COLOR.r
				scratch[offset + 13] = GUNNER_TUBE_COLOR.g
				scratch[offset + 14] = GUNNER_TUBE_COLOR.b
				scratch[offset + 15] = GUNNER_TUBE_COLOR.a
				offset += QUAD_FLOATS
	mm.buffer = scratch
	_scratch_tubes = scratch


## ADR-0021: fixed pools of MAX_SHELLS lanes, orbs, rings, markers and reticles,
## written straight from the shell SoA list. No per-soldier work, no per-frame
## allocation. A lane sits at the shell's x (squad_x at aim time) and runs from
## the gunner's z (seeded by shell_aim, or GUNNER_STAND_Z) down to the army.
func _write_shells(delta: float) -> void:
	var shells: ShellList = _world.state.shells
	var count: int = shells.size()
	if _shell_lane_z.size() != count:
		_prune_shell_maps(shells)
	var ids: PackedInt32Array = shells.id
	var xs: PackedInt32Array = shells.x
	var zs: PackedInt32Array = shells.z
	var fuses: PackedInt32Array = shells.fuse
	var lane_scratch: PackedFloat32Array = _grow_plain(_scratch_lanes, MAX_SHELL_LANES * QUAD_FLOATS)
	var marker_scratch: PackedFloat32Array = _grow_plain(_scratch_markers, MAX_SHELL_LANES * QUAD_FLOATS)
	var warn_scratch: PackedFloat32Array = _grow_plain(_scratch_warns, MAX_SHELL_LANES * QUAD_FLOATS)
	var orb_scratch: PackedFloat32Array = _grow_plain(_scratch_orbs, MAX_SHELL_LANES * QUAD_FLOATS)
	var trail_scratch: PackedFloat32Array = _grow_plain(_scratch_trails, MAX_SHELL_LANES * QUAD_FLOATS)
	var charge_scratch: PackedFloat32Array = _grow_plain(_scratch_charges, MAX_SHELL_LANES * QUAD_FLOATS)
	var reticle_scratch: PackedFloat32Array = _grow_plain(_scratch_reticles, MAX_SHELL_LANES * QUAD_FLOATS)
	var lane_offset: int = 0
	var marker_offset: int = 0
	var warn_offset: int = 0
	var orb_offset: int = 0
	var trail_offset: int = 0
	var charge_offset: int = 0
	var reticle_offset: int = 0
	var flying: int = 0
	var aiming: int = 0
	var stand_z: float = float(BattleRules.GUNNER_STAND_Z)
	var fuse_total: float = float(BattleRules.SHELL_FUSE)
	for i: int in count:
		var id: int = ids[i]
		var z: int = zs[i]
		var x_view: float = float(xs[i] - BattleRules.START_X) / 1000.0
		if not _shell_lane_z.has(id):
			# First sight without a shell_aim event (frame skip or preview jump):
			# the lane still reaches back to the gunner line, never to the shell's
			# current z, so it cannot start halfway down the track.
			_shell_lane_z[id] = BattleRules.GUNNER_STAND_Z
		_shell_lane_x[id] = xs[i]
		var aim_z: int = int(_shell_lane_z[id])
		# The pulse accelerates with the shell's CURRENT z closing on the army.
		var proximity: float = lane_proximity(z, aim_z)
		# Alpha pulses faster as the shell gets closer to the army.
		var phase: float = fposmod(float(_shell_pulse.get(id, 0.0))
				+ (1.2 + 3.8 * proximity) * delta, 1.0)
		_shell_pulse[id] = phase
		var pulse: float = 0.5 + 0.5 * sin(TAU * phase)
		# Hazard lane: gunner z down to the front line, stripes scroll toward it.
		var lane_depth: float = maxf(float(aim_z) / 1000.0, 0.5)
		_write_flat_quad(lane_scratch, lane_offset, LANE_WIDTH, lane_depth,
				Vector3(x_view, LANE_Y, -float(aim_z) / 2000.0))
		lane_scratch[lane_offset + 12] = 1.0
		lane_scratch[lane_offset + 13] = 1.0
		lane_scratch[lane_offset + 14] = 1.0
		lane_scratch[lane_offset + 15] = 0.45 + 0.5 * pulse
		lane_offset += QUAD_FLOATS
		# Impact-zone marker (z 0 .. -900): bright and pulsing, visible above the thumb.
		_write_flat_quad(marker_scratch, marker_offset, LANE_WIDTH * 1.15, IMPACT_DEPTH * 1.2,
				Vector3(x_view, 0.035, IMPACT_DEPTH * 0.5))
		marker_scratch[marker_offset + 12] = 1.0
		marker_scratch[marker_offset + 13] = 0.85
		marker_scratch[marker_offset + 14] = 0.15
		marker_scratch[marker_offset + 15] = 0.55 + 0.45 * pulse
		marker_offset += QUAD_FLOATS
		# White warning bar with red-orange chevrons across the lane at sim z +3000.
		# Full constant alpha: a pulsing alpha blended the white back into the
		# yellow/black stripes; the pulse lives on the lane and marker instead.
		_write_flat_quad(warn_scratch, warn_offset, LANE_WIDTH * 1.1, WARN_BAR_DEPTH,
				Vector3(x_view, 0.045, WARN_BAR_Z))
		warn_scratch[warn_offset + 12] = 1.0
		warn_scratch[warn_offset + 13] = 1.0
		warn_scratch[warn_offset + 14] = 1.0
		warn_scratch[warn_offset + 15] = 1.0
		warn_offset += QUAD_FLOATS
		if fuses[i] > 0:
			# Charging glow at the GUNNER (shell_aim from_x) while the fuse burns
			# down; the lane x is squad_x at aim time, so the glow cannot use it.
			var charge_progress: float = 1.0 - float(fuses[i]) / fuse_total
			var charge_size: float = 0.3 + 0.3 * charge_progress
			var gunner_x: int = int(_shell_gunner_x.get(id, xs[i]))
			_write_flat_quad(charge_scratch, charge_offset, charge_size, charge_size,
					Vector3(float(gunner_x - BattleRules.START_X) / 1000.0,
							GUNNER_TUBE_HEIGHT, -float(z) / 1000.0 + 0.35))
			charge_scratch[charge_offset + 12] = SHELL_CHARGE_COLOR.r
			charge_scratch[charge_offset + 13] = SHELL_CHARGE_COLOR.g
			charge_scratch[charge_offset + 14] = SHELL_CHARGE_COLOR.b
			charge_scratch[charge_offset + 15] = (0.35 + 0.65 * charge_progress) * (0.6 + 0.4 * pulse)
			charge_offset += QUAD_FLOATS
			aiming += 1
		else:
			# Flying orb on its 0..4 m arc, with a short additive trail behind it
			# and a ground reticle that shrinks and darkens as the shell lands.
			var progress: float = clampf(1.0 - float(z) / stand_z, 0.0, 1.0)
			var y: float = SHELL_ARC_HEIGHT * sin(PI * progress)
			var z_view: float = -float(z) / 1000.0
			orb_scratch[orb_offset + 0] = 1.0
			orb_scratch[orb_offset + 5] = 1.0
			orb_scratch[orb_offset + 10] = 1.0
			orb_scratch[orb_offset + 3] = x_view
			orb_scratch[orb_offset + 7] = y
			orb_scratch[orb_offset + 11] = z_view
			orb_scratch[orb_offset + 12] = SHELL_ORB_COLOR.r
			orb_scratch[orb_offset + 13] = SHELL_ORB_COLOR.g
			orb_scratch[orb_offset + 14] = SHELL_ORB_COLOR.b
			orb_scratch[orb_offset + 15] = 1.0
			orb_offset += QUAD_FLOATS
			_write_flat_quad(trail_scratch, trail_offset, 0.3, 1.2, Vector3(x_view, y, z_view - 0.5))
			trail_scratch[trail_offset + 12] = SHELL_TRAIL_COLOR.r
			trail_scratch[trail_offset + 13] = SHELL_TRAIL_COLOR.g
			trail_scratch[trail_offset + 14] = SHELL_TRAIL_COLOR.b
			trail_scratch[trail_offset + 15] = 0.45
			trail_offset += QUAD_FLOATS
			var reticle_size: float = lerpf(RETICLE_SIZE_START, RETICLE_SIZE_END, progress)
			_write_flat_quad(reticle_scratch, reticle_offset, reticle_size, reticle_size,
					Vector3(x_view, RETICLE_Y, z_view))
			reticle_scratch[reticle_offset + 12] = RETICLE_COLOR.r
			reticle_scratch[reticle_offset + 13] = RETICLE_COLOR.g
			reticle_scratch[reticle_offset + 14] = RETICLE_COLOR.b
			reticle_scratch[reticle_offset + 15] = lerpf(RETICLE_ALPHA_START, RETICLE_ALPHA_END, progress)
			reticle_offset += QUAD_FLOATS
			flying += 1
	# Cancelled aiming shells keep their lane for a short fade-out.
	var lane_visible: int = count
	for effect: Dictionary in _cancelling_lanes:
		if lane_visible >= MAX_SHELL_LANES:
			break
		var fade: float = clampf(1.0 - float(effect["age"]) / CANCEL_FADE_TIME, 0.0, 1.0)
		var far_z: int = int(effect["far_z"])
		_write_flat_quad(lane_scratch, lane_offset, LANE_WIDTH, maxf(float(far_z) / 1000.0, 0.5),
				Vector3(float(int(effect["x"]) - BattleRules.START_X) / 1000.0, LANE_Y,
						-float(far_z) / 2000.0))
		lane_scratch[lane_offset + 12] = 1.0
		lane_scratch[lane_offset + 13] = 1.0
		lane_scratch[lane_offset + 14] = 1.0
		lane_scratch[lane_offset + 15] = 0.8 * fade
		lane_offset += QUAD_FLOATS
		lane_visible += 1
	# The stripe texture scrolls toward the army only while a lane is visible.
	if lane_visible > 0:
		_lane_scroll = fposmod(_lane_scroll + delta * HAZARD_SCROLL_SPEED, 1.0)
		_lane_material.uv1_offset = Vector3(0.0, _lane_scroll, 0.0)
	# Fixed pools: instance_count stays at MAX_SHELLS; only the visible span moves.
	_set_counts(lane_mm, MAX_SHELL_LANES, lane_visible)
	lane_mm.buffer = lane_scratch
	_scratch_lanes = lane_scratch
	_set_counts(marker_mm, MAX_SHELL_LANES, count)
	marker_mm.buffer = marker_scratch
	_scratch_markers = marker_scratch
	_set_counts(warn_mm, MAX_SHELL_LANES, count)
	warn_mm.buffer = warn_scratch
	_scratch_warns = warn_scratch
	_set_counts(orb_mm, MAX_SHELL_LANES, flying)
	orb_mm.buffer = orb_scratch
	_scratch_orbs = orb_scratch
	_set_counts(trail_mm, MAX_SHELL_LANES, flying)
	trail_mm.buffer = trail_scratch
	_scratch_trails = trail_scratch
	_set_counts(charge_mm, MAX_SHELL_LANES, aiming)
	charge_mm.buffer = charge_scratch
	_scratch_charges = charge_scratch
	_set_counts(reticle_mm, MAX_SHELL_LANES, flying)
	reticle_mm.buffer = reticle_scratch
	_scratch_reticles = reticle_scratch


func _advance_cancelling(delta: float) -> void:
	var index: int = _cancelling_lanes.size() - 1
	while index >= 0:
		var age: float = float(_cancelling_lanes[index]["age"]) + delta
		if age < CANCEL_FADE_TIME:
			_cancelling_lanes[index]["age"] = age
		else:
			_remove_effect(_cancelling_lanes, index, _cancel_recycle)
		index -= 1


## shell_burst: a wide bright shockwave ring on the ground plus a torso-height
## billboarded flash, so a burst reads above the crowd instead of buried under
## it; a burst that hit allies flashes bigger.
func _write_bursts() -> void:
	var count: int = burst_effects.size()
	var ring_capacity: int = MAX_BURSTS + MAX_CLASH_RINGS
	var ring_scratch: PackedFloat32Array = _grow_plain(_scratch_rings, ring_capacity * QUAD_FLOATS)
	var flash_scratch: PackedFloat32Array = _grow_plain(_scratch_flashes, MAX_BURSTS * QUAD_FLOATS)
	var ring_offset: int = 0
	var flash_offset: int = 0
	for effect: Dictionary in burst_effects:
		var progress: float = clampf(float(effect["age"]) / BURST_LIFETIME, 0.0, 1.0)
		var kind: String = String(effect.get("kind", "shell"))
		var effect_size: float = float(effect.get("size", 1.0))
		var origin_z: float = IMPACT_DEPTH * 0.5 if kind == "shell" \
				else -float(int(effect.get("z", 0))) / 1000.0
		var origin: Vector3 = Vector3(
				float(int(effect["x"]) - BattleRules.START_X) / 1000.0, 0.05, origin_z)
		var ring_size: float = (BURST_RING_START + BURST_RING_GROWTH * progress) * effect_size
		_write_flat_quad(ring_scratch, ring_offset, ring_size, ring_size, origin)
		var start_color: Color = BURST_COLOR_START
		var end_color: Color = BURST_COLOR_END
		if kind == "bomb":
			start_color = Color("#ff8a1a")
			end_color = Color("#ff3d00")
		elif kind == "bomb_chain":
			start_color = Color("#ffb020")
			end_color = Color("#ff4d00")
		elif kind == "splash":
			start_color = Color("#f0abfc")
			end_color = Color("#fb7185")
		var color: Color = start_color.lerp(end_color, progress)
		color.a = (1.0 - progress) * 0.95
		ring_scratch[ring_offset + 12] = color.r
		ring_scratch[ring_offset + 13] = color.g
		ring_scratch[ring_offset + 14] = color.b
		ring_scratch[ring_offset + 15] = color.a
		ring_offset += QUAD_FLOATS
		var hits: int = int(effect["hits"])
		var flash_size: float = (BURST_FLASH_START + (BURST_FLASH_HIT_GROWTH
				if hits > 0 else BURST_FLASH_GROWTH) * progress) * effect_size
		_write_billboard_quad(flash_scratch, flash_offset, flash_size,
				Vector3(origin.x, BURST_FLASH_HEIGHT, origin.z))
		var flash_color: Color = Color(1.0, 0.98, 0.85).lerp(end_color, progress)
		if kind != "shell":
			flash_color = start_color.lerp(end_color, progress)
		flash_color.a = (1.0 - progress) * (1.0 - progress) * (0.95 if hits > 0 else 0.75)
		flash_scratch[flash_offset + 12] = flash_color.r
		flash_scratch[flash_offset + 13] = flash_color.g
		flash_scratch[flash_offset + 14] = flash_color.b
		flash_scratch[flash_offset + 15] = flash_color.a
		flash_offset += QUAD_FLOATS
	for effect: Dictionary in clash_ring_effects:
		var progress: float = clampf(float(effect["age"]) / CLASH_RING_LIFETIME, 0.0, 1.0)
		var ring_size: float = float(effect["size"]) * (0.65 + 1.8 * progress)
		_write_flat_quad(ring_scratch, ring_offset, ring_size, ring_size, effect["position"])
		var color: Color = DUST_COLOR
		color.a = (1.0 - progress) * 0.65
		ring_scratch[ring_offset + 12] = color.r
		ring_scratch[ring_offset + 13] = color.g
		ring_scratch[ring_offset + 14] = color.b
		ring_scratch[ring_offset + 15] = color.a
		ring_offset += QUAD_FLOATS
	_set_counts(ring_mm, ring_capacity, ring_offset / QUAD_FLOATS)
	ring_mm.buffer = ring_scratch
	_scratch_rings = ring_scratch
	_set_counts(flash_mm, MAX_BURSTS, count)
	flash_mm.buffer = flash_scratch
	_scratch_flashes = flash_scratch


## Diagonal yellow/black hazard stripes for shell lanes (static cache).
static func _hazard_texture() -> ImageTexture:
	if _hazard_texture_cache != null:
		return _hazard_texture_cache
	var image: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y: int in 64:
		for x: int in 64:
			image.set_pixel(x, y, HAZARD_YELLOW if (((x + y) >> 4) & 1) == 0 else HAZARD_BLACK)
	_hazard_texture_cache = ImageTexture.create_from_image(image)
	return _hazard_texture_cache


## White bar with red-orange chevrons for the shell warning: high contrast
## against the yellow/black hazard lane it sits on (review: yellow-on-yellow
## was invisible). Chevron rows repeat along the bar depth.
static func _warn_texture() -> ImageTexture:
	if _warn_texture_cache != null:
		return _warn_texture_cache
	var image: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	for y: int in 64:
		for x: int in 64:
			var dx: float = absf(float(x) - 31.5)
			# Thick bands: thin chevrons average away to pink under mip filtering
			# at gameplay distance.
			if fposmod(float(y) + 0.9 * dx, 24.0) < 9.0:
				image.set_pixel(x, y, WARN_CHEVRON_COLOR)
	_warn_texture_cache = ImageTexture.create_from_image(image)
	return _warn_texture_cache


## Soft annulus for burst shockwave rings (static cache).
static func _ring_texture() -> ImageTexture:
	if _ring_texture_cache != null:
		return _ring_texture_cache
	var image: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color(1.0, 1.0, 1.0, 0.0))
	for y: int in 64:
		for x: int in 64:
			var nx: float = (float(x) + 0.5) / 32.0 - 1.0
			var ny: float = (float(y) + 0.5) / 32.0 - 1.0
			var r: float = sqrt(nx * nx + ny * ny)
			var alpha: float = smoothstep(0.58, 0.74, r) * (1.0 - smoothstep(0.84, 1.0, r))
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	_ring_texture_cache = ImageTexture.create_from_image(image)
	return _ring_texture_cache


func _map_position(x: int, z: int) -> Vector3:
	return Vector3(float(x - BattleRules.START_X) / 1000.0, 0.0, -float(z) / 1000.0)


func _frame_delta() -> float:
	var delta: float = get_process_delta_time()
	return delta if delta > 0.0 else 1.0 / 60.0
