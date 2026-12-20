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
var allies: Array[BSoldier] = []
var groups: Array[EnemyGroup] = []
var bullets: Array[Bullet] = []
var strips: Array[GateStrip] = []
var kills: int = 0
var ally_losses: int = 0
var fixture_waves: Array = []
var pending: Array[Dictionary] = []
var wave_group_ids: Array[int] = []
var events: Array[Dictionary] = []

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
func remove_dead() -> void:
	if not _any_dead():
		return
	var dead_ids: Dictionary = {}
	var survivors: Array[BSoldier] = []
	for s: BSoldier in allies:
		if s.hp <= 0:
			dead_ids[s.id] = true
			ally_losses += 1
			emit("kill", {"id": s.id, "team": BattleRules.ALLY})
		else:
			survivors.append(s)
	allies = survivors
	var kept_groups: Array[EnemyGroup] = []
	for g: EnemyGroup in groups:
		var alive: Array[BSoldier] = []
		for s: BSoldier in g.soldiers:
			if s.hp <= 0:
				dead_ids[s.id] = true
				kills += 1
				emit("kill", {"id": s.id, "team": BattleRules.ENEMY})
			else:
				alive.append(s)
		g.soldiers = alive
		if alive.is_empty():
			emit("group_destroyed", {"group": g.id})
		else:
			kept_groups.append(g)
	groups = kept_groups
	if not dead_ids.is_empty():
		for s: BSoldier in allies:
			if dead_ids.has(s.foe_id):
				s.foe_id = -1
		for g: EnemyGroup in groups:
			for s: BSoldier in g.soldiers:
				if dead_ids.has(s.foe_id):
					s.foe_id = -1
	if allies.is_empty():
		set_defeat()

func _any_dead() -> bool:
	for s: BSoldier in allies:
		if s.hp <= 0:
			return true
	for g: EnemyGroup in groups:
		for s: BSoldier in g.soldiers:
			if s.hp <= 0:
				return true
	return false

func canonical() -> Dictionary:
	var ally_rows: Array = []
	for s: BSoldier in allies:
		ally_rows.append(s.row())
	var group_rows: Array = []
	for g: EnemyGroup in groups:
		group_rows.append(g.canonical())
	var bullet_rows: Array = []
	for b: Bullet in bullets:
		bullet_rows.append(b.row())
	var strip_rows: Array = []
	for st: GateStrip in strips:
		strip_rows.append(st.canonical())
	return {
		"schema": 3, "tick": tick, "seed": seed, "rng": rng.state, "phase": phase,
		"wave": wave, "wave_tick": wave_tick, "gap_remaining": gap_remaining, "next_id": next_id,
		"squad_x": squad_x, "target_x": target_x, "kills": kills, "ally_losses": ally_losses,
		"allies": ally_rows, "groups": group_rows, "bullets": bullet_rows, "strips": strip_rows,
		"pending": pending.duplicate(true), "fixture_waves": fixture_waves.duplicate(true),
		"wave_group_ids": wave_group_ids.duplicate(),
	}
