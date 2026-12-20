class_name Bullet extends RefCounted

var id: int
var x: int
var z: int
var z0: int
var owner_id: int

func _init(p_id: int, p_x: int, p_z: int, p_owner_id: int) -> void:
	id = p_id
	x = p_x
	z = p_z
	z0 = p_z
	owner_id = p_owner_id

func row() -> Array:
	return [id, x, z, z0, owner_id]
