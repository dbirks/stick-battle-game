class_name EnemyGroup extends RefCounted
## An enemy squad marching toward -z (contract "Data").

var id: int
var x: int
var z: int
var speed: int
var engaged: bool = false
var wave: int
var soldiers: Array[BSoldier] = []

func _init(p_id: int, p_x: int, p_z: int, p_speed: int, p_wave: int) -> void:
	id = p_id
	x = p_x
	z = p_z
	speed = p_speed
	wave = p_wave

func canonical() -> Dictionary:
	var rows: Array = []
	for s: BSoldier in soldiers:
		rows.append(s.row())
	return {"id": id, "x": x, "z": z, "speed": speed, "engaged": engaged, "wave": wave, "soldiers": rows}
