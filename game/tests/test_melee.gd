extends GdTest
## Worker `melee`: front-row pairing and attacks on hand-built state (contract "Melee").
## Slot choice keeps tests independent of the exact Formation.cols_for value:
## FRONT_SLOT is always in the front row (cols_for(n) >= 1) and BACK_SLOT is never
## in it (cols_for caps at MAX_COLS = 18).

const FRONT_SLOT: int = 0
const BACK_SLOT: int = 99

func _ally(p_id: int, p_x: int, p_hp: int, p_slot: int = FRONT_SLOT) -> BSoldier:
	var s: BSoldier = BSoldier.new(p_id, BattleRules.ALLY, p_x, Melee.ALLY_FOE_Z, p_hp, -1)
	s.slot = p_slot
	return s

func _foe(p_id: int, p_x: int, p_hp: int, p_group: int, p_slot: int = FRONT_SLOT) -> BSoldier:
	var s: BSoldier = BSoldier.new(p_id, BattleRules.ENEMY, p_x, Melee.ENEMY_FOE_Z, p_hp, p_group)
	s.slot = p_slot
	return s

func _group(p_id: int, soldiers: Array[BSoldier]) -> EnemyGroup:
	var g: EnemyGroup = EnemyGroup.new(p_id, soldiers[0].x, BattleRules.CONTACT_Z, 0, 0)
	g.engaged = true
	g.soldiers = soldiers
	return g

func _state(allies: Array[BSoldier], groups: Array[EnemyGroup]) -> BattleState:
	var st: BattleState = BattleState.new()
	st.allies = allies
	st.groups = groups
	return st

## Runs `ticks` melee ticks (state.tick set to i before each update) and
## returns the melee_hit events collected across all of them.
func _run(st: BattleState, ticks: int) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	for i: int in ticks:
		st.tick = i
		st.events = []
		Melee.update(st)
		for e: Dictionary in st.events:
			if e["type"] == "melee_hit":
				hits.append(e)
	return hits

func _duel_state() -> BattleState:
	# Ally hp 30 / enemy damage 10: the ally dies after exactly 3 enemy hits.
	# Enemy hp 100 so it outlives the ally (ally needs 10 hits to kill it).
	var ally: BSoldier = _ally(1, 5000, 30)
	var foe: BSoldier = _foe(2, 5000, 100, 10)
	return _state([ally], [_group(10, [foe])])

func test_duel_trades_on_intervals() -> void:
	var st: BattleState = _duel_state()
	var hits: Array[Dictionary] = _run(st, 70)
	var ally_ticks: Array[int] = []
	var foe_ticks: Array[int] = []
	for e: Dictionary in hits:
		if e["attacker"] == 1:
			ally_ticks.append(e["tick"])
		else:
			foe_ticks.append(e["tick"])
	# cd is set to the interval on the attack tick, then counts down one per
	# tick, so the next attack lands interval + 1 ticks later.
	assert_eq(ally_ticks, [0, 31, 62], "ally hit ticks (ALLY_ATTACK_INTERVAL 30)")
	assert_eq(foe_ticks, [0, 34, 68], "enemy hit ticks (ENEMY_ATTACK_INTERVAL 33)")
	assert_eq(hits.size(), 6, "six hits total: 3 per side")
	var ally: BSoldier = st.allies[0]
	var foe: BSoldier = st.groups[0].soldiers[0]
	assert_eq(ally.hp, 0, "ally dies on the 3rd enemy hit (tick 68)")
	assert_eq(foe.hp, 70, "enemy took exactly 3 ally hits (100 - 3 * 10)")
	assert_eq(ally.foe_id, 2, "pair persisted to the end")
	assert_eq(foe.foe_id, 1, "pair persisted to the end")

func test_cd_counts_down_after_a_hit() -> void:
	var st: BattleState = _duel_state()
	_run(st, 2)
	var ally: BSoldier = st.allies[0]
	var foe: BSoldier = st.groups[0].soldiers[0]
	assert_eq(ally.cd, 29, "ally cd counts down from 30")
	assert_eq(foe.cd, 32, "enemy cd counts down from 33")

func test_out_of_range_does_not_attack() -> void:
	var ally: BSoldier = _ally(1, 5000, 30)
	var foe: BSoldier = _foe(2, 5000, 100, 10)
	foe.z = Melee.ENEMY_FOE_Z + Melee.REACH + 1
	var st: BattleState = _state([ally], [_group(10, [foe])])
	var hits: Array[Dictionary] = _run(st, 1)
	assert_eq(hits.size(), 0, "no hits beyond the reach")
	assert_eq(ally.cd, 0, "cd stays 0 when there is nothing to count down")
	assert_eq(foe.cd, 0, "cd stays 0 when there is nothing to count down")
	assert_eq(ally.foe_id, 2, "pairing still happens out of range")

func test_five_allies_vs_three_enemies_pairs_three() -> void:
	# Front row (slot 0): allies at x 5000/6000/7000, enemies at 5000/5500/6500.
	# Back row (slot 99): two more allies, never paired.
	var a1: BSoldier = _ally(1, 7000, 30)
	var a2: BSoldier = _ally(2, 5000, 30)
	var a3: BSoldier = _ally(3, 6000, 30)
	var a4: BSoldier = _ally(4, 4000, 30, BACK_SLOT)
	var a5: BSoldier = _ally(5, 8000, 30, BACK_SLOT)
	var e1: BSoldier = _foe(11, 6500, 30, 10)
	var e2: BSoldier = _foe(12, 5000, 30, 10)
	var e3: BSoldier = _foe(13, 5500, 30, 10)
	# Arrays deliberately unsorted: pairing must sort by (x, id).
	var st: BattleState = _state([a2, a1, a3, a4, a5], [_group(10, [e3, e1, e2])])
	var hits: Array[Dictionary] = _run(st, 1)
	assert_eq(a2.foe_id, 12, "leftmost ally pairs leftmost enemy")
	assert_eq(a3.foe_id, 13, "middle ally pairs middle enemy")
	assert_eq(a1.foe_id, 11, "rightmost ally pairs rightmost enemy")
	assert_eq(a4.foe_id, -1, "back-row ally left unpaired")
	assert_eq(a5.foe_id, -1, "back-row ally left unpaired")
	assert_eq(e2.foe_id, 2, "enemy side of the pair set")
	assert_eq(e3.foe_id, 3, "enemy side of the pair set")
	assert_eq(e1.foe_id, 1, "enemy side of the pair set")
	# Targets on the contact line at the partners' mid_x.
	assert_eq(a2.tx, 5000, "ally tx = mid_x (5000+5000)/2")
	assert_eq(a2.tz, 150, "ally tz = CONTACT_Z/2 - MELEE_GAP")
	assert_eq(e2.tx, 5000, "enemy tx = mid_x")
	assert_eq(e2.tz, 450, "enemy tz = CONTACT_Z/2 + MELEE_GAP")
	assert_eq(a3.tx, 5750, "ally tx = mid_x (6000+5500)/2")
	assert_eq(a1.tx, 6750, "ally tx = mid_x (7000+6500)/2")
	assert_eq(a4.tx, 4000, "unpaired ally keeps its target")
	assert_eq(a4.tz, Melee.ALLY_FOE_Z, "unpaired ally keeps its target")
	assert_eq(hits.size(), 6, "all three pairs trade on tick 0")

func test_second_group_does_not_pair_twice() -> void:
	var ally: BSoldier = _ally(1, 5000, 30)
	var s10: BSoldier = _foe(11, 5000, 30, 10)
	var s11: BSoldier = _foe(12, 5000, 30, 11)
	# Group 11 is listed first on purpose: pairing must still run in id order.
	var st: BattleState = _state([ally], [_group(11, [s11]), _group(10, [s10])])
	var hits: Array[Dictionary] = _run(st, 1)
	assert_eq(ally.foe_id, 11, "ally pairs with the lower-id group first")
	assert_eq(s10.foe_id, 1, "lower-id group's soldier paired")
	assert_eq(s11.foe_id, -1, "second group's soldier stays unpaired")
	assert_eq(hits.size(), 2, "only the paired soldiers trade")

func test_dead_soldier_does_not_attack_same_tick() -> void:
	# The enemy has the lower id, so it acts first and kills the 10 hp ally
	# before the ally's turn in the same tick's id order.
	var foe: BSoldier = _foe(1, 5000, 100, 10)
	var ally: BSoldier = _ally(2, 5000, 10)
	var st: BattleState = _state([ally], [_group(10, [foe])])
	var hits: Array[Dictionary] = _run(st, 1)
	assert_eq(ally.hp, 0, "ally killed on tick 0")
	assert_eq(foe.hp, 100, "the dead ally dealt no damage afterwards")
	assert_eq(hits.size(), 1, "only one hit")
	assert_eq(hits[0]["attacker"], 1, "the hit came from the enemy")
	assert_eq(hits[0]["target"], 2, "the hit targeted the ally")

func test_two_runs_give_identical_events() -> void:
	var hits_a: Array[Dictionary] = _run(_duel_state(), 80)
	var hits_b: Array[Dictionary] = _run(_duel_state(), 80)
	assert_eq(hits_a.size(), hits_b.size(), "same number of hits")
	for i: int in hits_a.size():
		assert_eq(hits_a[i], hits_b[i], "hit %d identical across runs" % i)
## Orchestrator regression: assign_slots resets targets every tick; live pairs must keep the contact line.
func test_pairs_hold_contact_line_through_reslotting() -> void:
	var st: BattleState = _duel_state()
	st.squad_x = 5000
	for i: int in 40:
		st.tick = i
		st.events = []
		Formation.assign_slots(st)
		Melee.update(st)
		Formation.move_soldiers(st)
	var ally: BSoldier = st.allies[0]
	var foe: BSoldier = st.groups[0].soldiers[0]
	assert_eq(ally.foe_id, foe.id, "still paired")
	assert_eq(ally.tz, Melee.ALLY_FOE_Z, "ally target stays on the contact line")
	assert_eq(foe.tz, Melee.ENEMY_FOE_Z, "enemy target stays on the contact line")
	assert_eq(ally.z, Melee.ALLY_FOE_Z, "ally stands on the contact line")
