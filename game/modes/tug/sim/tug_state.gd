class_name TugState extends RefCounted
## All Tug of Gates state. Subsystems mutate it in tick order; the view only reads it.
## Per-team values are 2-element columns indexed by TugRules.BLUE / TugRules.RED; per-lane values
## are 3-element columns; squads are struct-of-arrays, one column entry per squad, in launch order.

var seed: int = 0
var rng_gates: Xorshift32
## A second stream, so the commander's dice never shift the gate rolls of a seed.
var rng_cmd: Xorshift32
var tick: int = 0  # ticks played in this match; the clock
var run_ticks: int = 0  # ticks played in earlier matches of this run (ladder)
var phase: String = "running"
var rung: int = 0
var flood: bool = false
var result: Dictionary = {}
var next_id: int = 1
var events: Array[Dictionary] = []
var pending: Array[Dictionary] = []  # blue commands waiting for the next step

## Per team.
var wall: PackedInt32Array = PackedInt32Array([TugRules.WALL_HP, TugRules.WALL_HP])
var reserve: PackedInt32Array = PackedInt32Array([0, 0])  # the pen, forming squad included
var muster_acc: PackedInt32Array = PackedInt32Array([0, 0])  # hundredths of a muster tick
var forming_lane: PackedInt32Array = PackedInt32Array([-1, -1])
var forming_count: PackedInt32Array = PackedInt32Array([0, 0])
var forming_age: PackedInt32Array = PackedInt32Array([0, 0])
var losses: PackedInt32Array = PackedInt32Array([0, 0])  # soldiers killed in this match (rally)
var banners_earned: PackedInt32Array = PackedInt32Array([0, 0])
var banners_used: PackedInt32Array = PackedInt32Array([0, 0])
var wasted: PackedInt32Array = PackedInt32Array([0, 0])  # musters lost to a full pen, this match
var reached: PackedInt32Array = PackedInt32Array([0, 0])  # soldiers through the enemy wall, whole run
var last_breach_lane: PackedInt32Array = PackedInt32Array([-1, -1])  # by attacking team
## The gate crossing of the squad whose soldier last went through the wall: [op, n, before, after].
var last_breach_gate: Array[PackedInt32Array] = [PackedInt32Array([-1, 0, 0, 0]), PackedInt32Array([-1, 0, 0, 0])]

## Squads.
var sq_id: PackedInt32Array = PackedInt32Array()
var sq_team: PackedInt32Array = PackedInt32Array()
var sq_lane: PackedInt32Array = PackedInt32Array()
var sq_pos: PackedInt32Array = PackedInt32Array()
var sq_count: PackedInt32Array = PackedInt32Array()
var sq_front_hp: PackedInt32Array = PackedInt32Array()  # hp left on the soldier taking the hits
var sq_tough: PackedInt32Array = PackedInt32Array()  # Banner soldiers left (double hp), front first
var sq_flags: PackedInt32Array = PackedInt32Array()
var sq_cd: PackedInt32Array = PackedInt32Array()  # ticks until the next volley or melee round
var sq_siege: PackedInt32Array = PackedInt32Array()  # ticks spent on the current wall breach
var sq_mode: PackedInt32Array = PackedInt32Array()  # TugRules.MODE_*: what it did this tick
var sq_gate_op: PackedInt32Array = PackedInt32Array()  # its own gate crossing, -1 before one
var sq_gate_n: PackedInt32Array = PackedInt32Array()
var sq_gate_before: PackedInt32Array = PackedInt32Array()
var sq_gate_after: PackedInt32Array = PackedInt32Array()

## Gates, one per lane.
var gate_op: PackedInt32Array = PackedInt32Array([0, 0, 0])
var gate_n: PackedInt32Array = PackedInt32Array([0, 0, 0])
var gate_charges: PackedInt32Array = PackedInt32Array([0, 0, 0])
var gate_reroll_at: PackedInt32Array = PackedInt32Array([0, 0, 0])  # tick the next gate takes over
var gate_next_op: PackedInt32Array = PackedInt32Array([-1, -1, -1])  # -1 until the preview starts
var gate_next_n: PackedInt32Array = PackedInt32Array([0, 0, 0])
var gate_rerolls: int = 0

## Fronts and territory (rule 4).
var front: PackedInt32Array = PackedInt32Array([TugRules.GATE_POS, TugRules.GATE_POS, TugRules.GATE_POS])
var territory: int = 500  # blue share of the field, 0..1000
var lead_side: int = 0  # who led the territory last: -1 red, 1 blue, 0 nobody yet
var lead_changes: int = 0

## Red commander memory (rule 9).
var commander_on: bool = true
var cmd_size: int = 0  # the size its forming squad is growing to
var cmd_wait: int = 0  # ticks before its next attack
var cmd_home: int = 0  # the Hoarder's lane
var cmd_cursor: int = 0  # the Rusher's next lane
var red_script: Array[Dictionary] = []  # fixture: scripted red commands instead of the commander
var red_script_at: int = 0

## Result card material: territory once a second, marks, the best gate blue walked through.
var timeline: PackedInt32Array = PackedInt32Array()
var marks: Array = []
var best_gate: PackedInt32Array = PackedInt32Array([-1, 0, 0, 0])  # [op, n, before, after]


func new_id() -> int:
	var id: int = next_id
	next_id += 1
	return id


func emit(type: String, fields: Dictionary = {}) -> void:
	var event: Dictionary = {"type": type, "tick": tick}
	event.merge(fields)
	events.append(event)


func squad_count() -> int:
	return sq_id.size()


## Appends a squad and returns its index. A Banner squad is all double-hp soldiers.
func add_squad(team: int, lane: int, pos: int, count: int, banner: bool = false) -> int:
	var hp: int = TugRules.SOLDIER_HP * (TugRules.BANNER_HP_MULT if banner else 1)
	sq_id.append(new_id())
	sq_team.append(team)
	sq_lane.append(lane)
	sq_pos.append(pos)
	sq_count.append(count)
	sq_front_hp.append(hp)
	sq_tough.append(count if banner else 0)
	sq_flags.append(TugRules.FLAG_BANNER if banner else 0)
	sq_cd.append(0)
	sq_siege.append(0)
	sq_mode.append(TugRules.MODE_MARCH)
	sq_gate_op.append(-1)
	sq_gate_n.append(0)
	sq_gate_before.append(0)
	sq_gate_after.append(0)
	return sq_id.size() - 1


## Drops squads with no soldiers left, keeping the order of the rest.
func remove_empty() -> void:
	var n: int = sq_id.size()
	var w: int = 0
	for r: int in n:
		if sq_count[r] <= 0:
			continue
		if w != r:
			sq_id[w] = sq_id[r]; sq_team[w] = sq_team[r]; sq_lane[w] = sq_lane[r]
			sq_pos[w] = sq_pos[r]; sq_count[w] = sq_count[r]; sq_front_hp[w] = sq_front_hp[r]
			sq_tough[w] = sq_tough[r]; sq_flags[w] = sq_flags[r]; sq_cd[w] = sq_cd[r]
			sq_siege[w] = sq_siege[r]; sq_mode[w] = sq_mode[r]; sq_gate_op[w] = sq_gate_op[r]
			sq_gate_n[w] = sq_gate_n[r]; sq_gate_before[w] = sq_gate_before[r]
			sq_gate_after[w] = sq_gate_after[r]
		w += 1
	if w == n:
		return
	sq_id.resize(w); sq_team.resize(w); sq_lane.resize(w); sq_pos.resize(w); sq_count.resize(w)
	sq_front_hp.resize(w); sq_tough.resize(w); sq_flags.resize(w); sq_cd.resize(w)
	sq_siege.resize(w); sq_mode.resize(w); sq_gate_op.resize(w); sq_gate_n.resize(w)
	sq_gate_before.resize(w); sq_gate_after.resize(w)


## Index of the team's most advanced squad in the lane, or -1. Ties go to the older squad.
func lead(team: int, lane: int) -> int:
	var best: int = -1
	var best_adv: int = -1
	for i: int in sq_id.size():
		if sq_team[i] != team or sq_lane[i] != lane or sq_count[i] <= 0:
			continue
		var adv: int = TugRules.advance(team, sq_pos[i])
		if adv > best_adv:
			best_adv = adv
			best = i
	return best


## The team's squads in the lane, most advanced first (ties: older first).
func order(team: int, lane: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for i: int in sq_id.size():
		if sq_team[i] != team or sq_lane[i] != lane or sq_count[i] <= 0:
			continue
		var adv: int = TugRules.advance(team, sq_pos[i])
		var at: int = out.size()
		out.append(i)
		while at > 0 and TugRules.advance(team, sq_pos[out[at - 1]]) < adv:
			out[at] = out[at - 1]
			at -= 1
		out[at] = i
	return out


## Soldiers the team has on the field in the lane (the forming squad is still in the pen).
func lane_count(team: int, lane: int) -> int:
	var total: int = 0
	for i: int in sq_id.size():
		if sq_team[i] == team and sq_lane[i] == lane:
			total += sq_count[i]
	return total


func field_count(team: int) -> int:
	var total: int = 0
	for i: int in sq_id.size():
		if sq_team[i] == team:
			total += sq_count[i]
	return total


## Banners armed and not yet carried by a launch.
func banners(team: int) -> int:
	return banners_earned[team] - banners_used[team]


## Lanes whose front stands in the team's home third (rule 7, home ground).
func home_lanes(team: int) -> int:
	var n: int = 0
	for lane: int in TugRules.LANES:
		if TugRules.advance(team, front[lane]) < TugRules.HOME_THIRD:
			n += 1
	return n


## Seconds on the clock: to the end of regulation, then to the hard stop.
func time_left() -> int:
	var limit: int = TugRules.HARD_STOP_TICKS if flood else TugRules.REGULATION_TICKS
	return (maxi(limit - tick, 0) + TugRules.TICKS_PER_SECOND - 1) / TugRules.TICKS_PER_SECOND


func squad_row(i: int) -> Array:
	return [sq_id[i], sq_team[i], sq_lane[i], sq_pos[i], sq_count[i], sq_front_hp[i], sq_tough[i],
		sq_flags[i], sq_cd[i], sq_siege[i], sq_mode[i], sq_gate_op[i], sq_gate_n[i],
		sq_gate_before[i], sq_gate_after[i]]


func gate_row(lane: int) -> Array:
	return [gate_op[lane], gate_n[lane], gate_charges[lane], gate_reroll_at[lane],
		gate_next_op[lane], gate_next_n[lane]]


## Every value that affects the future, JSON-safe. Squad rows are
## [id, team, lane, pos, count, front_hp, tough, flags, cd, siege, mode, gate_op, gate_n,
## gate_before, gate_after]; gate rows are [op, n, charges, reroll_at, next_op, next_n].
func canonical() -> Dictionary:
	var squads: Array = []
	for i: int in sq_id.size():
		squads.append(squad_row(i))
	var gates: Array = []
	for lane: int in TugRules.LANES:
		gates.append(gate_row(lane))
	return {
		"schema": TugRules.SCHEMA,
		"seed": seed,
		"rng_gates": rng_gates.state,
		"rng_cmd": rng_cmd.state,
		"tick": tick,
		"run_ticks": run_ticks,
		"phase": phase,
		"rung": rung,
		"flood": flood,
		"next_id": next_id,
		"pending": pending.duplicate(true),
		"wall": Array(wall),
		"reserve": Array(reserve),
		"muster_acc": Array(muster_acc),
		"forming_lane": Array(forming_lane),
		"forming_count": Array(forming_count),
		"forming_age": Array(forming_age),
		"losses": Array(losses),
		"banners_earned": Array(banners_earned),
		"banners_used": Array(banners_used),
		"wasted": Array(wasted),
		"reached": Array(reached),
		"last_breach_lane": Array(last_breach_lane),
		"last_breach_gate": [Array(last_breach_gate[0]), Array(last_breach_gate[1])],
		"squads": squads,
		"gates": gates,
		"gate_rerolls": gate_rerolls,
		"front": Array(front),
		"territory": territory,
		"lead_side": lead_side,
		"lead_changes": lead_changes,
		"commander_on": commander_on,
		"cmd": [cmd_size, cmd_wait, cmd_home, cmd_cursor],
		"red_script": red_script.duplicate(true),
		"red_script_at": red_script_at,
		"timeline": Array(timeline),
		"marks": marks.duplicate(true),
		"best_gate": Array(best_gate),
		"result": result.duplicate(true),
	}
