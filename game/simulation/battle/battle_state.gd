class_name BattleState extends RefCounted
## All battle state. Subsystems mutate it in tick order; the view only reads it.

var tick: int = 0
var seed: int = 0
var rng: Xorshift32
var phase: String = "running"
var wave: int = 0
var wave_tick: int = -1
var gap_remaining: int = 0
var next_id: int = 1
var squad_x: int = BattleRules.START_X
var target_x: int = -1
var allies: Troops = Troops.new(BattleRules.ALLY, -1)
var groups: Array[EnemyGroup] = []
var bullets: Shots = Shots.new()
var strips: Array[GateStrip] = []
var pickups: Array[Pickup] = []
var weapon: int = BattleRules.RIFLE
## ADR-0019: z decrease per tick of strips and pickups. GATE_SPEED for fixtures, GEN_MARCH_SPEED otherwise.
var march_speed: int = BattleRules.GATE_SPEED
## ADR-0021: blitz rules (generated games, or a fixture with "blitz": true): march ramp,
## relative enemy speed, evasion, streak and FRENZY.
var blitz: bool = false
var streak: int = 0  # consecutive good gates (and sabotages) toward FRENZY; blitz only
var frenzy_ticks: int = 0  # ticks of FRENZY left; blitz only
var shells: ShellList = ShellList.new()  # gunner shells (ADR-0021)
## ADR-0022 Crossroads (blitz only): clash pool remainders (centi-hp), the route fork on the road
## (null when none) and the route of the current wave (-1 before the fork is crossed or without forks).
var clash_ally_pool: int = 0
var clash_enemy_pool: int = 0
var forks: bool = false  # generated blitz games (or a fixture with "forks": true) have route forks
var fork: RouteFork = null
var route: int = -1  # picked at the last fork, consumed when the next wave starts
var wave_route: int = -1  # the route of the running wave
## ADR-0023 branch road: the sign index the army took (-1 when on the main road), the number of signs
## of that fork and the remaining branch length (moves with the road; the branch rejoins at <= 0).
var branch: int = -1
var branch_k: int = 0
var branch_z: int = 0
var branch_run: int = 0  # ADR-0023: distance marched since entering the branch (the split is that far behind)
var bounty_id: int = -1  # soldier id of the BOUNTY boss of this wave, -1 if none
var weapon_ticks: int = 0  # ticks left on a pickup weapon; at 0 the army has the rifle
var kills: int = 0
var ally_losses: int = 0
var fixture_waves: Array = []
var pending: Array[Dictionary] = []
var wave_group_ids: Array[int] = []
var events: Array[Dictionary] = []

## ADR-0022: the road stops while a blitz group is engaged (gunners never engage).
func clashing() -> bool:
	if not blitz:
		return false
	for g: EnemyGroup in groups:
		if g.engaged:
			return true
	return false

## ADR-0022: the fork sign the army heads for (see RouteFork.route_index_at), -1 without a fork.
func fork_index() -> int:
	if fork == null:
		return -1
	return fork.route_index_at(squad_x, ally_half_w())

## ADR-0023: the ally formation's columns (squeezed while in a branch road).
func ally_cols() -> int:
	var c: int = Formation.cols_for(allies.size())
	if branch != -1:
		c = mini(c, BattleState.branch_cols(branch_k))
	return c

## ADR-0023: ally column spacing (shoulder to shoulder in a branch road).
func ally_col_sp() -> int:
	return BattleRules.BRANCH_COL_SPACING if branch != -1 else BattleRules.SPACING

## ADR-0023: ally row spacing; blitz rows compress so the army stays about MAX_ARMY_DEPTH deep.
func ally_row_sp() -> int:
	if not blitz:
		return BattleRules.SPACING
	var cols: int = ally_cols()
	var rows: int = (allies.size() + cols - 1) / cols
	return clampi(BattleRules.MAX_ARMY_DEPTH / maxi(1, rows), BattleRules.ROW_SP_MIN, BattleRules.SPACING)

## Half the ally formation's width (squad_x to the outer column).
func ally_half_w() -> int:
	return (ally_cols() - 1) * ally_col_sp() / 2

## Columns that fit the narrowest branch road of a k-way fork (a middle one loses half a median on each side).
static func branch_cols(k: int) -> int:
	return maxi(1, (BattleRules.TRACK_W / k - BattleRules.BRANCH_MEDIAN_W - BattleRules.BRANCH_MARGIN)
		/ BattleRules.BRANCH_COL_SPACING + 1)

## [x0, x1) of branch road i of k: its share of the track (i*W/k .. (i+1)*W/k) minus half a median at
## each inner border.
static func branch_span(i: int, k: int) -> Vector2i:
	var half_m: int = BattleRules.BRANCH_MEDIAN_W / 2
	var x0: int = i * BattleRules.TRACK_W / k + (half_m if i > 0 else 0)
	var x1: int = (i + 1) * BattleRules.TRACK_W / k - (half_m if i < k - 1 else 0)
	return Vector2i(x0, x1)

## Per-tick z step of strips, pickups and the fork: 0 while clashing (ADR-0022).
func road_speed() -> int:
	return 0 if clashing() else march_speed

func new_id() -> int:
	var id: int = next_id
	next_id += 1
	return id

func emit(type: String, fields: Dictionary = {}) -> void:
	var event: Dictionary = {"type": type, "tick": tick}
	event.merge(fields)
	events.append(event)

func set_defeat() -> void:
	if phase != "defeat":
		phase = "defeat"
		emit("defeat")

func alive_enemy_count() -> int:
	var n: int = 0
	for g: EnemyGroup in groups:
		n += g.soldiers.size()
	return n

func find_group(group_id: int) -> EnemyGroup:
	for g: EnemyGroup in groups:
		if g.id == group_id:
			return g
	return null

## Tick-order step 10: the only place damaged soldiers leave. Each emits `kill` exactly once.
## Kill events: allies in index order, then each group in group order, soldiers in index order.
func remove_dead() -> void:
	if not _any_dead():
		return
	if blitz:
		_bomber_chain()
	var dead_ids: Dictionary = {}
	_remove_dead_from(allies, dead_ids)
	var kept_groups: Array[EnemyGroup] = []
	for g: EnemyGroup in groups:
		_remove_dead_from(g.soldiers, dead_ids)
		if g.soldiers.is_empty():
			emit("group_destroyed", {"group": g.id})
		else:
			kept_groups.append(g)
	groups = kept_groups
	if not dead_ids.is_empty():
		clear_foes(allies, dead_ids)
		for g: EnemyGroup in groups:
			clear_foes(g.soldiers, dead_ids)
	if bounty_id != -1 and dead_ids.has(bounty_id):
		pay_bounty()
	if allies.is_empty():
		set_defeat()

## ADR-0022: the BOUNTY boss died; recruits join at the back of the army (gate = last strip crossed).
func pay_bounty() -> void:
	bounty_id = -1
	var n: int = mini(maxi(BattleRules.BOUNTY_ALLIES, allies.size() / 3), BattleRules.ARMY_CAP - allies.size())
	if not allies.is_empty():
		frenzy_ticks = BattleRules.FRENZY_TICKS
		streak = 0
		emit("frenzy", {"ticks": frenzy_ticks})
	if allies.is_empty() or n <= 0:
		emit("bounty", {"allies": 0})
		return
	var gate_id: int = allies.gate[allies.size() - 1]
	var back_z: int = allies.z[allies.size() - 1]
	for i: int in n:
		allies.add(new_id(), squad_x, back_z, BattleRules.ALLY_HP, BattleRules.GRUNT, gate_id)
	emit("bounty", {"allies": n})

## ADR-0023: a bomber shot down before it reached the army (its group is above CONTACT_Z) explodes
## on the enemies around it: BOMB_CHAIN_DMG to every living enemy within BOMB_CHAIN_R (x and z).
## One pass: chained deaths do not chain again.
func _bomber_chain() -> void:
	var blasts: Array[Vector2i] = []
	for g: EnemyGroup in groups:
		if g.z <= BattleRules.CONTACT_Z:
			continue
		var t: Troops = g.soldiers
		for i: int in t.size():
			if t.hp[i] <= 0 and t.kind[i] == BattleRules.BOMBER:
				blasts.append(Vector2i(t.x[i], t.z[i]))
	if blasts.is_empty():
		return
	for b: Vector2i in blasts:
		var hits: int = 0
		for g: EnemyGroup in groups:
			var t: Troops = g.soldiers
			var hp: PackedInt32Array = t.hp
			var changed: bool = false
			for i: int in hp.size():
				if hp[i] > 0 and absi(t.x[i] - b.x) <= BattleRules.BOMB_CHAIN_R and absi(t.z[i] - b.y) <= BattleRules.BOMB_CHAIN_R:
					hp[i] -= BattleRules.BOMB_CHAIN_DMG
					hits += 1
					changed = true
			if changed:
				t.hp = hp
		emit("bomb_chain", {"x": b.x, "z": b.y, "hits": hits})

func _remove_dead_from(t: Troops, dead_ids: Dictionary) -> void:
	if not t.any_dead():
		return
	var hp: PackedInt32Array = t.hp
	var keep := PackedByteArray()
	keep.resize(hp.size())
	var ally: bool = t.team == BattleRules.ALLY
	for i: int in hp.size():
		if hp[i] <= 0:
			var sid: int = t.id[i]
			dead_ids[sid] = true
			if ally:
				ally_losses += 1
			else:
				kills += 1
			emit("kill", {"id": sid, "team": t.team})
		else:
			keep[i] = 1
	if blitz:
		t.compact_cols(keep, ally_cols() if ally else Formation.cols_for(hp.size()))  # ADR-0023 stable spots
	else:
		t.compact(keep)

## Sets foe = -1 for every soldier of t whose foe id is in gone_ids.
static func clear_foes(t: Troops, gone_ids: Dictionary) -> void:
	var foe: PackedInt32Array = t.foe
	var changed: bool = false
	for i: int in foe.size():
		if foe[i] != -1 and gone_ids.has(foe[i]):
			foe[i] = -1
			changed = true
	if changed:
		t.foe = foe

func _any_dead() -> bool:
	if allies.any_dead():
		return true
	for g: EnemyGroup in groups:
		if g.soldiers.any_dead():
			return true
	return false

func canonical() -> Dictionary:
	var ally_rows: Array = allies.rows()
	var group_rows: Array = []
	for g: EnemyGroup in groups:
		group_rows.append(g.canonical())
	var bullet_rows: Array = bullets.rows()
	var strip_rows: Array = []
	for st: GateStrip in strips:
		strip_rows.append(st.canonical())
	var pickup_rows: Array = []
	for pk: Pickup in pickups:
		pickup_rows.append(pk.row())
	var out: Dictionary = {
		"schema": 4, "tick": tick, "seed": seed, "rng": rng.state, "phase": phase,
		"wave": wave, "wave_tick": wave_tick, "gap_remaining": gap_remaining, "next_id": next_id,
		"squad_x": squad_x, "target_x": target_x, "kills": kills, "ally_losses": ally_losses,
		"allies": ally_rows, "groups": group_rows, "bullets": bullet_rows, "strips": strip_rows,
		"pickups": pickup_rows, "weapon": weapon, "weapon_ticks": weapon_ticks,
		"pending": pending.duplicate(true), "fixture_waves": fixture_waves.duplicate(true),
		"wave_group_ids": wave_group_ids.duplicate(),
	}
	# ADR-0019: only a non-default march speed is serialised, so fixture hashes are unchanged.
	if march_speed != BattleRules.GATE_SPEED:
		out["march_speed"] = march_speed
	# ADR-0021: new keys only when not default, so plain fixtures keep their shape.
	if blitz:
		out["blitz"] = true
		out["streak"] = streak
		out["frenzy_ticks"] = frenzy_ticks
	if not shells.is_empty():
		out["shells"] = shells.rows()
	# ADR-0022: Crossroads keys only when not default.
	if clash_ally_pool != 0 or clash_enemy_pool != 0:
		out["clash_pool"] = [clash_ally_pool, clash_enemy_pool]
	if forks:
		out["forks"] = true
		out["route"] = route
		out["wave_route"] = wave_route
	if fork != null:
		out["fork"] = fork.row()
	if branch != -1:
		out["branch"] = [branch, branch_k, branch_z, branch_run]
	if bounty_id != -1:
		out["bounty_id"] = bounty_id
	return out
