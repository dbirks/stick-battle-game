class_name BSoldier extends RefCounted
## One soldier. Positions in track units (contract "Data").

var id: int
var team: int
var x: int
var z: int
var hp: int
var cd: int = 0
var slot: int = 0
var tx: int
var tz: int
var group_id: int = -1
var foe_id: int = -1

func _init(p_id: int, p_team: int, p_x: int, p_z: int, p_hp: int, p_group_id: int = -1) -> void:
	id = p_id
	team = p_team
	x = p_x
	z = p_z
	tx = p_x
	tz = p_z
	hp = p_hp
	group_id = p_group_id

func row() -> Array:
	return [id, x, z, hp, cd, slot, foe_id]
