extends GdTest
## Worker `soa-melee`: front-row pairing and attacks on hand-built state (contract "Melee").
## Slot choice keeps tests independent of the exact Formation.cols_for value:
## FRONT_SLOT is always in the front row (cols_for(n) >= 1) and BACK_SLOT is never
## in it (cols_for caps at MAX_COLS = 18).
## Soldiers are struct-of-arrays (ADR-0015): each army is one Troops, indexes follow
## add order, and a soldier is addressed by index (ids stay unique, index_of finds one).

const FRONT_SLOT: int = 0
const BACK_SLOT: int = 99

func _allies() -> Troops:
	return Troops.new(BattleRules.ALLY, -1)

func _foes(group_id: int) -> Troops:
	return Troops.new(BattleRules.ENEMY, group_id)

func _add_ally(t: Troops, p_id: int, p_x: int, p_hp: int, p_slot: int = FRONT_SLOT) -> void:
	var i: int = t.add(p_id, p_x, Melee.ALLY_FOE_Z, p_hp)
	var slot: PackedInt32Array = t.slot
	slot[i] = p_slot
	t.slot = slot

func _add_foe(t: Troops, p_id: int, p_x: int, p_hp: int, p_slot: int = FRONT_SLOT,
		p_kind: int = BattleRules.GRUNT) -> void:
	var i: int = t.add(p_id, p_x, Melee.ENEMY_FOE_Z, p_hp, p_kind)
	var slot: PackedInt32Array = t.slot
	slot[i] = p_slot
	t.slot = slot

func _group(p_id: int, soldiers: Troops, p_kind: int = BattleRules.GRUNT) -> EnemyGroup:
	var g: EnemyGroup = EnemyGroup.new(p_id, soldiers.x[0], BattleRules.CONTACT_Z, 0, 0, p_kind)
	g.engaged = true
	g.soldiers = soldiers
	return g

func _state(allies: Troops, groups: Array[EnemyGroup]) -> BattleState:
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
	var allies: Troops = _allies()
	_add_ally(allies, 1, 5000, 30)
	var foes: Troops = _foes(10)
	_add_foe(foes, 2, 5000, 100)
	return _state(allies, [_group(10, foes)])

func _kind_duel_state(p_kind: int, p_ally_hp: int, p_foe_hp: int) -> BattleState:
	var allies: Troops = _allies()
	_add_ally(allies, 2, 5000, p_ally_hp)
	var foes: Troops = _foes(10)
	_add_foe(foes, 1, 5000, p_foe_hp, FRONT_SLOT, p_kind)
	return _state(allies, [_group(10, foes, p_kind)])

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
	var allies: Troops = st.allies
	var foes: Troops = st.groups[0].soldiers
	assert_eq(allies.hp[allies.index_of(1)], 0, "ally dies on the 3rd enemy hit (tick 68)")
	assert_eq(foes.hp[foes.index_of(2)], 70, "enemy took exactly 3 ally hits (100 - 3 * 10)")
	assert_eq(allies.foe[allies.index_of(1)], 2, "pair persisted to the end")
	assert_eq(foes.foe[foes.index_of(2)], 1, "pair persisted to the end")

func test_cd_counts_down_after_a_hit() -> void:
	var st: BattleState = _duel_state()
	_run(st, 2)
	var allies: Troops = st.allies
	var foes: Troops = st.groups[0].soldiers
	assert_eq(allies.cd[allies.index_of(1)], 29, "ally cd counts down from 30")
	assert_eq(foes.cd[foes.index_of(2)], 32, "enemy cd counts down from 33")

func test_out_of_range_does_not_attack() -> void:
	var allies: Troops = _allies()
	_add_ally(allies, 1, 5000, 30)
	var foes: Troops = _foes(10)
	_add_foe(foes, 2, 5000, 100)
	var fz: PackedInt32Array = foes.z
	fz[0] = Melee.ENEMY_FOE_Z + Melee.REACH + 1
	foes.z = fz
	var st: BattleState = _state(allies, [_group(10, foes)])
	var hits: Array[Dictionary] = _run(st, 1)
	assert_eq(hits.size(), 0, "no hits beyond the reach")
	assert_eq(allies.cd[allies.index_of(1)], 0, "cd stays 0 when there is nothing to count down")
	assert_eq(foes.cd[foes.index_of(2)], 0, "cd stays 0 when there is nothing to count down")
	assert_eq(allies.foe[allies.index_of(1)], 2, "pairing still happens out of range")

func test_five_allies_vs_three_enemies_pairs_three() -> void:
	# Front row (slot 0): allies at x 5000/6000/7000, enemies at 5000/5500/6500.
	# Back row (slot 99): two more allies, never paired.
	var allies: Troops = _allies()
	# Arrays deliberately unsorted: pairing must sort by (x, id).
	_add_ally(allies, 2, 5000, 30)
	_add_ally(allies, 1, 7000, 30)
	_add_ally(allies, 3, 6000, 30)
	_add_ally(allies, 4, 4000, 30, BACK_SLOT)
	_add_ally(allies, 5, 8000, 30, BACK_SLOT)
	var foes: Troops = _foes(10)
	_add_foe(foes, 13, 5500, 30)
	_add_foe(foes, 11, 6500, 30)
	_add_foe(foes, 12, 5000, 30)
	var st: BattleState = _state(allies, [_group(10, foes)])
	var hits: Array[Dictionary] = _run(st, 1)
	assert_eq(allies.foe[allies.index_of(2)], 12, "leftmost ally pairs leftmost enemy")
	assert_eq(allies.foe[allies.index_of(3)], 13, "middle ally pairs middle enemy")
	assert_eq(allies.foe[allies.index_of(1)], 11, "rightmost ally pairs rightmost enemy")
	assert_eq(allies.foe[allies.index_of(4)], -1, "back-row ally left unpaired")
	assert_eq(allies.foe[allies.index_of(5)], -1, "back-row ally left unpaired")
	assert_eq(foes.foe[foes.index_of(12)], 2, "enemy side of the pair set")
	assert_eq(foes.foe[foes.index_of(13)], 3, "enemy side of the pair set")
	assert_eq(foes.foe[foes.index_of(11)], 1, "enemy side of the pair set")
	# Targets on the contact line at the partners' mid_x.
	assert_eq(allies.tx[allies.index_of(2)], 5000, "ally tx = mid_x (5000+5000)/2")
	assert_eq(allies.tz[allies.index_of(2)], 150, "ally tz = CONTACT_Z/2 - MELEE_GAP")
	assert_eq(foes.tx[foes.index_of(12)], 5000, "enemy tx = mid_x")
	assert_eq(foes.tz[foes.index_of(12)], 450, "enemy tz = CONTACT_Z/2 + MELEE_GAP")
	assert_eq(allies.tx[allies.index_of(3)], 5750, "ally tx = mid_x (6000+5500)/2")
	assert_eq(allies.tx[allies.index_of(1)], 6750, "ally tx = mid_x (7000+6500)/2")
	assert_eq(allies.tx[allies.index_of(4)], 4000, "unpaired ally keeps its target")
	assert_eq(allies.tz[allies.index_of(4)], Melee.ALLY_FOE_Z, "unpaired ally keeps its target")
	assert_eq(hits.size(), 6, "all three pairs trade on tick 0")

func test_second_group_does_not_pair_twice() -> void:
	var allies: Troops = _allies()
	_add_ally(allies, 1, 5000, 30)
	var g10: Troops = _foes(10)
	_add_foe(g10, 11, 5000, 30)
	var g11: Troops = _foes(11)
	_add_foe(g11, 12, 5000, 30)
	# Group 11 is listed first on purpose: pairing must still run in id order.
	var st: BattleState = _state(allies, [_group(11, g11), _group(10, g10)])
	var hits: Array[Dictionary] = _run(st, 1)
	assert_eq(allies.foe[allies.index_of(1)], 11, "ally pairs with the lower-id group first")
	assert_eq(g10.foe[g10.index_of(11)], 1, "lower-id group's soldier paired")
	assert_eq(g11.foe[g11.index_of(12)], -1, "second group's soldier stays unpaired")
	assert_eq(hits.size(), 2, "only the paired soldiers trade")

func test_dead_soldier_does_not_attack_same_tick() -> void:
	# The enemy has the lower id, so it acts first and kills the 10 hp ally
	# before the ally's turn in the same tick's id order.
	var foes: Troops = _foes(10)
	_add_foe(foes, 1, 5000, 100)
	var allies: Troops = _allies()
	_add_ally(allies, 2, 5000, 10)
	var st: BattleState = _state(allies, [_group(10, foes)])
	var hits: Array[Dictionary] = _run(st, 1)
	assert_eq(allies.hp[allies.index_of(2)], 0, "ally killed on tick 0")
	assert_eq(foes.hp[foes.index_of(1)], 100, "the dead ally dealt no damage afterwards")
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
	var allies: Troops = st.allies
	var foes: Troops = st.groups[0].soldiers
	assert_eq(allies.foe[allies.index_of(1)], foes.id[foes.index_of(2)], "still paired")
	assert_eq(allies.tz[allies.index_of(1)], Melee.ALLY_FOE_Z, "ally target stays on the contact line")
	assert_eq(foes.tz[foes.index_of(2)], Melee.ENEMY_FOE_Z, "enemy target stays on the contact line")
	assert_eq(allies.z[allies.index_of(1)], Melee.ALLY_FOE_Z, "ally stands on the contact line")

func test_brute_kills_full_hp_ally_in_one_hit() -> void:
	# KIND_DAMAGE[BRUTE] = 30, so the 30 hp ally takes 30 - 30 = 0 damage.
	var st: BattleState = _kind_duel_state(BattleRules.BRUTE, 30, 300)
	var hits: Array[Dictionary] = _run(st, 1)
	assert_eq(st.allies.hp[st.allies.index_of(2)], 0, "one brute hit kills a full-hp ally")
	assert_eq(hits.size(), 1, "the dead ally cannot counterattack")
	assert_eq(hits[0]["attacker"], 1, "the brute made the hit")
	assert_eq(st.groups[0].soldiers.cd[st.groups[0].soldiers.index_of(1)], 45,
		"brute cooldown is KIND_INTERVAL[BRUTE] = 45")

func test_brute_uses_45_tick_kind_interval() -> void:
	# Three brute hits deal 3 * 30 = 90: 1000 - 90 = 910 ally hp remaining.
	# cd = 45 is set on tick 0, ticks 1..45 count it down, and the next attack
	# is tick 46; the same 45-tick cooldown gives attacks on ticks 46 and 92.
	# The ally's unchanged 10 damage on ticks 0, 31 and 62 leaves 1000 - 30 = 970.
	var st: BattleState = _kind_duel_state(BattleRules.BRUTE, 1000, 1000)
	var hits: Array[Dictionary] = _run(st, 93)
	var brute_ticks: Array[int] = []
	for e: Dictionary in hits:
		if e["attacker"] == 1:
			brute_ticks.append(e["tick"])
	assert_eq(brute_ticks, [0, 46, 92], "brute attacks after each 45-tick cooldown")
	assert_eq(st.allies.hp[st.allies.index_of(2)], 910, "three brute hits deal 90 damage")
	assert_eq(st.groups[0].soldiers.hp[st.groups[0].soldiers.index_of(1)], 970,
		"ally damage remains unchanged")

func test_giant_hit_deals_60_damage() -> void:
	# KIND_DAMAGE[GIANT] = 60: 100 - 60 = 40 ally hp remaining.
	# The ally then counters for 10: 1000 - 10 = 990 enemy hp remaining.
	var st: BattleState = _kind_duel_state(BattleRules.GIANT, 100, 1000)
	var hits: Array[Dictionary] = _run(st, 1)
	assert_eq(hits.size(), 2, "giant hit and ally counterattack")
	assert_eq(hits[0]["attacker"], 1, "the giant acts first by soldier id")
	assert_eq(hits[0]["target"], 2, "the giant targets the ally")
	assert_eq(st.allies.hp[st.allies.index_of(2)], 40, "giant deals exactly 60 damage")
	assert_eq(st.groups[0].soldiers.hp[st.groups[0].soldiers.index_of(1)], 990,
		"ally counterattack still deals 10")
	assert_eq(st.groups[0].soldiers.cd[st.groups[0].soldiers.index_of(1)], 60,
		"giant cooldown is KIND_INTERVAL[GIANT] = 60")