class_name Pickup extends RefCounted
## A weapon pickup lying on the road (ADR-0016): covers [x0, x1), moves toward -z like a strip.

var id: int
var z: int
var x0: int
var x1: int
var weapon: int
var ticks: int = BattleRules.WEAPON_TICKS  # ADR-0022: ARMORY pickups last ARMORY_WEAPON_TICKS

func _init(p_id: int, p_z: int, p_x: int, p_weapon: int) -> void:
	id = p_id
	z = p_z
	x0 = clampi(p_x - BattleRules.PICKUP_W / 2, 0, BattleRules.TRACK_W)
	x1 = clampi(p_x + BattleRules.PICKUP_W / 2, 0, BattleRules.TRACK_W)
	weapon = p_weapon

func row() -> Array:
	if ticks != BattleRules.WEAPON_TICKS:
		return [id, z, x0, x1, weapon, ticks]
	return [id, z, x0, x1, weapon]
