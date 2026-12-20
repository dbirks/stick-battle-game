class_name GatePanel extends RefCounted
## One gate in a strip: covers [x0, x1) of the track and applies op n.

var x0: int
var x1: int
var op: String
var n: int

func _init(p_x0: int, p_x1: int, p_op: String, p_n: int) -> void:
	x0 = p_x0
	x1 = p_x1
	op = p_op
	n = p_n

func row() -> Array:
	return [x0, x1, op, n]
