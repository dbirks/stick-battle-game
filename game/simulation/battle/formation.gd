class_name Formation extends RefCounted
## Worker `formation`: squad movement, enemy march, slots, soldier movement (contract "Formation").

static func cols_for(n: int) -> int:
	return 1

## (off_x, row * SPACING) for slot i of n soldiers.
static func slot_offset(i: int, n: int) -> Vector2i:
	return Vector2i.ZERO

static func move_squad(state: BattleState) -> void:
	pass

static func march_groups(state: BattleState) -> void:
	pass

static func assign_slots(state: BattleState) -> void:
	pass

static func move_soldiers(state: BattleState) -> void:
	pass
