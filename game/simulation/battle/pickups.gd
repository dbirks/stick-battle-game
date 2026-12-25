class_name Pickups extends RefCounted
## Weapon pickups move toward the ally line and resolve once (contract "Pickups",
## tick-order step 5b). All positions and timers remain integers.

static func update(state: BattleState) -> void:
	if state.pickups.is_empty() or state.clashing():
		return
	var allies: Troops = state.allies
	var xs: PackedInt32Array = allies.x
	var cols: int = state.ally_cols()
	var front_x: PackedInt32Array = PackedInt32Array()
	# Slots are renumbered in step 6, after this update; use current army indices.
	var hps: PackedInt32Array = allies.hp
	for i: int in mini(cols, allies.size()):
		if hps[i] > 0:
			front_x.append(xs[i])
	var kept: Array[Pickup] = []
	var road: int = state.road_speed()  # ADR-0022: 0 while clashing
	for pickup: Pickup in state.pickups:
		pickup.z -= road
		if pickup.z > BattleRules.ALLY_FRONT_Z:
			kept.append(pickup)
			continue
		var taken: bool = false
		for x: int in front_x:
			if x >= pickup.x0 and x < pickup.x1:
				taken = true
				break
		if taken:
			state.weapon = pickup.weapon
			state.weapon_ticks = pickup.ticks
		state.emit("pickup", {"id": pickup.id, "weapon": pickup.weapon, "taken": taken})
	state.pickups = kept
